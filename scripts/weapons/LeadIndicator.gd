extends Node3D
class_name LeadIndicator
## Точка упреждения для маркера HUD. Решение задачи перехвата:
##   |P_t + V_t*t - P_s| = V_b*t   (цель движется равномерно, пуля — без падения)
## затем одна итерация учёта падения пули: точка цели при t + поправка на
## гравитационный провал пули за время полёта (0.5*g*t² вниз от линии прицела
## компенсируется подъёмом точки наведения на ту же величину).
## Скорость/позиция цели: get_state()["velocity"] AircraftController, иначе
## RigidBody3D.linear_velocity, иначе global_position. Скорость стрелка берётся
## так же; начальная скорость пули — из WeaponData носителя или дефолт 800 м/с.
##
## ВАЛИДНОСТЬ (выбранный контракт): get_lead_point() возвращает Vector3.INF,
## если решения нет: цель вне max_range_m, вне конуса aim_cone_deg от носа
## стрелка, или перехвата не существует (цель уходит быстрее пули).
## Диапазон/конус по умолчанию берутся из WeaponData.marker_max_range_m /
## marker_cone_deg (flight), если ресурс задан; экспорты — фолбэк.
## is_valid(target) дублирует проверку для вызывающих, которым INF неудобен.
## HUD/LeadMarker обязан не рисовать маркер при INF (проверка is_finite()).

const DEFAULT_MUZZLE_VELOCITY_MS := 800.0
const GRAVITY_MS2 := 9.81

@export var max_range_m: float = 800.0 # дальше пуля ШКАС теряет убойность; маркер не нужен
@export var aim_cone_deg: float = 12.0 # полуугол конуса прицеливания вокруг носа
@export var muzzle_velocity_ms: float = DEFAULT_MUZZLE_VELOCITY_MS # переопределяется WeaponData, если есть
@export var shooter: Node3D = null # если не задан — родитель (самолёт игрока)

var _last_valid: bool = false
var _last_target: Node3D = null


## Точка перехвата в мировых координатах или Vector3.INF при невалидности.
func get_lead_point(target: Node3D) -> Vector3:
	if target == null or not is_instance_valid(target):
		_last_valid = false
		return Vector3.INF
	var s_pos := _shooter_position()
	var s_vel := _node_velocity(_shooter_node())
	var t_pos := target.global_position
	var t_vel := _node_velocity(target)
	var rel := t_pos - s_pos
	var dist := rel.length()
	if dist < 0.01 or dist > _effective_max_range():
		_last_valid = false
		_last_target = target
		return Vector3.INF
	# Конус: цель должна быть перед носом стрелка.
	var fwd := _shooter_forward()
	if fwd != Vector3.ZERO and dist > 0.001:
		var cos_limit := cos(deg_to_rad(_effective_cone_deg()))
		if fwd.dot(rel / dist) < cos_limit:
			_last_valid = false
			_last_target = target
			return Vector3.INF

	var vb := _effective_muzzle_velocity() # скорость пули относительно стрелка
	var v_rel := t_vel - s_vel # скорость цели относительно стрелка
	# |rel + v_rel*t| = vb*t  →  (v_rel²-vb²)t² + 2(rel·v_rel)t + rel² = 0
	var a := v_rel.length_squared() - vb * vb
	var b := 2.0 * rel.dot(v_rel)
	var c := rel.length_squared()
	var t := _solve_time(a, b, c)
	if t < 0.0 or not is_finite(t):
		_last_valid = false
		_last_target = target
		return Vector3.INF
	# Итерация падения: за t пуля падает на 0.5*g*t²; целимся выше, чтобы пуля
	# пришла в точку цели. Одна поправка достаточна (t мало меняется от неё).
	var drop := 0.5 * GRAVITY_MS2 * t * t
	var aim_point := t_pos + t_vel * t
	aim_point.y += drop
	_last_valid = true
	_last_target = target
	return aim_point


## Дублирует проверку валидности без расчёта точки (для HUD/логики).
func is_valid(target: Node3D) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var p := get_lead_point(target)
	return p.is_finite()


## Время полёта пули до точки перехвата (сек) или -1, если перехвата нет.
func get_flight_time(target: Node3D) -> float:
	if target == null or not is_instance_valid(target):
		return -1.0
	var s_pos := _shooter_position()
	var s_vel := _node_velocity(_shooter_node())
	var t_pos := target.global_position
	var t_vel := _node_velocity(target)
	var rel := t_pos - s_pos
	var vb := _effective_muzzle_velocity()
	var v_rel := t_vel - s_vel
	var a := v_rel.length_squared() - vb * vb
	var b := 2.0 * rel.dot(v_rel)
	var c := rel.length_squared()
	return _solve_time(a, b, c)


func _solve_time(a: float, b: float, c: float) -> float:
	# Положительный корень квадратного уравнения перехвата; при a≈0 — линейный.
	if absf(a) < 0.000001:
		if absf(b) < 0.000001:
			return -1.0
		var t := -c / b
		return t if t >= 0.0 else -1.0
	var disc := b * b - 4.0 * a * c
	if disc < 0.0:
		return -1.0
	var sq := sqrt(disc)
	var t1 := (-b - sq) / (2.0 * a)
	var t2 := (-b + sq) / (2.0 * a)
	var best := -1.0
	for t in [t1, t2]:
		if t >= 0.0 and (best < 0.0 or t < best):
			best = t
	return best


func _shooter_node() -> Node3D:
	if shooter != null and is_instance_valid(shooter):
		return shooter
	var p := get_parent()
	while p != null:
		if p is Node3D:
			return p as Node3D
		p = p.get_parent()
	return self


func _shooter_position() -> Vector3:
	var s := _shooter_node()
	return s.global_position if s != null else global_position


func _shooter_forward() -> Vector3:
	var s := _shooter_node()
	if s == null:
		return Vector3.ZERO
	# Нос — как в WeaponSystem: к средней точке дул, иначе -Z.
	var acc := Vector3.ZERO
	var cnt := 0
	for mname in ["MuzzleCowlL", "MuzzleCowlR", "MuzzleWingL", "MuzzleWingR"]:
		for n in s.find_children(mname, "Node3D", true, false):
			var cand := n as Node3D
			if cand != null:
				acc += cand.global_position
				cnt += 1
				break
	if cnt > 0:
		var nose: Vector3 = acc / float(cnt)
		var d: Vector3 = nose - s.global_position
		d.y = 0.0
		if d.length() > 0.01:
			return d.normalized()
	return -s.global_transform.basis.z.normalized()


func _node_velocity(node: Node3D) -> Vector3:
	if node == null or not is_instance_valid(node):
		return Vector3.ZERO
	if node is RigidBody3D:
		return (node as RigidBody3D).linear_velocity
	if node.has_method("get_state"):
		var st: Variant = node.call("get_state")
		if st is Dictionary and (st as Dictionary).has("velocity"):
			var v: Variant = (st as Dictionary)["velocity"]
			if v is Vector3:
				return v as Vector3
	# Родитель-самолёт (LeadIndicator может висеть на AircraftController).
	var p := node.get_parent()
	while p != null:
		if p is RigidBody3D:
			return (p as RigidBody3D).linear_velocity
		if p.has_method("get_state"):
			var st2: Variant = p.call("get_state")
			if st2 is Dictionary and (st2 as Dictionary).has("velocity"):
				var v2: Variant = (st2 as Dictionary)["velocity"]
				if v2 is Vector3:
					return v2 as Vector3
		p = p.get_parent()
	return Vector3.ZERO


func _weapon_resource() -> Resource:
	var s := _shooter_node()
	if s != null:
		for prop in ["data", "weapon_data", "weapon"]:
			var res: Variant = s.get(prop)
			if res is Resource:
				return res as Resource
	return null


func _effective_max_range() -> float:
	var res := _weapon_resource()
	if res != null:
		var v: Variant = res.get("marker_max_range_m")
		if (v is float or v is int) and float(v) > 0.0:
			return float(v)
	return max_range_m


func _effective_cone_deg() -> float:
	var res := _weapon_resource()
	if res != null:
		var v: Variant = res.get("marker_cone_deg")
		if (v is float or v is int) and float(v) > 0.0:
			return float(v)
	return aim_cone_deg


func _effective_muzzle_velocity() -> float:
	# WeaponData носителя имеет приоритет над экспортом.
	var s := _shooter_node()
	if s != null:
		for prop in ["data", "weapon_data", "weapon"]:
			var res: Variant = s.get(prop)
			if res is Resource:
				for fname in ["muzzle_velocity_ms", "muzzle_velocity", "bullet_velocity_ms"]:
					var v: Variant = (res as Resource).get(fname)
					if (v is float or v is int) and float(v) > 0.0:
						return float(v)
	return muzzle_velocity_ms

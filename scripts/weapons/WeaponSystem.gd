extends Node3D
class_name WeaponSystem
## Огонь из 4 дул ШКАС (MuzzleCowlL/R, MuzzleWingL/R в визуале GLB).
## Мировые позиции/направления дул берутся ИЗ УЗЛОВ каждый выстрел (не хардкод):
## позиция — global_position узла; направление — от дулы к точке сведения
## (центр самолёта + forward * convergence_m), forward — по вектору носа
## (от корня к средней точке дул), т.к. локальный -Z дул после импорта GLB
## может не смотреть в нос (см. tools/check_glb.gd WARN).
## Темп/скорость/боезапас/convergence — из WeaponData (ресурс AircraftController.data),
## с дефолтами канона WT при отсутствии ресурса: 1800 выстр/мин, 800 м/с, 3100, 300 м.
## Пули — пул Bullet под корнем сцены (не под самолётом: иначе пул уезжал бы с ним).

signal ammo_changed(remaining: int)
signal fired

const MUZZLE_NAMES: Array[String] = ["MuzzleCowlL", "MuzzleCowlR", "MuzzleWingL", "MuzzleWingR"]
const DEFAULT_FIRE_RATE_RPM := 1800.0
const DEFAULT_MUZZLE_VELOCITY_MS := 800.0
const DEFAULT_AMMO_TOTAL := 3100
const DEFAULT_CONVERGENCE_M := 300.0
const DEFAULT_BULLET_DAMAGE := 12.0
const POOL_SIZE := 256

@export var data: Resource = null # WeaponData (если не задан — читается из AircraftController.data)
@export var pool_size: int = POOL_SIZE
@export var bullet_damage: float = DEFAULT_BULLET_DAMAGE

var ammo_remaining: int = DEFAULT_AMMO_TOTAL
var _firing: bool = false
var _external_driven: bool = false
var _has_command_prop: bool = false
var _fire_acc: float = 0.0
var _muzzles: Array[Node3D] = []
var _pool: Array[Bullet] = []
var _pool_cursor: int = 0
var _controller: Node = null


func _ready() -> void:
	_controller = _find_controller()
	_has_command_prop = _detect_command_prop()
	_resolve_muzzles()
	# Пул строится отложенно: add_child в current_scene из _ready даёт
	# 'Parent node is busy setting up children' при запуске одной WeaponsRig.
	call_deferred("_build_pool")
	ammo_remaining = _ammo_total()
	ammo_changed.emit(ammo_remaining)


func _exit_tree() -> void:
	for b in _pool:
		if is_instance_valid(b):
			b.deactivate()


## Вкл/выкл огня (вызывается владельцем по FlightCommand.fire или напрямую).
## После первого явного вызова автоподхват FlightCommand отключается.
func set_firing(on: bool) -> void:
	_external_driven = true
	_firing = on
	if on:
		_fire_acc = 0.0


func is_firing() -> bool:
	return _firing


func get_ammo() -> int:
	return ammo_remaining


func get_ammo_remaining() -> int:
	return ammo_remaining


## Боезапас для HUD: AircraftController.get_state() дополняется ключом
## "ammo" самим flight (см. запрос weapons в #43); до этого HUD может
## читать get_ammo()/get_ammo_remaining() с этого узла напрямую.


func _physics_process(delta: float) -> void:
	if not _external_driven:
		_firing = _command_fire()
	if not _firing:
		return
	var rpm := _fire_rate_rpm()
	# fire_rate_rpm — суммарный темп установки (канон WT: залп 0.29 кг/с ≈ 30 выстр/с
	# на все 4 ствола, боезапас 3100 ≈ 103 с непрерывного огня). Залп из всех дул
	# тратит N патронов, поэтому интервал между залпами = 60/rpm * N_дул.
	var volley_interval := 60.0 / maxf(rpm, 1.0) * float(maxi(_muzzles.size(), 1))
	_fire_acc += delta
	while _fire_acc >= volley_interval:
		_fire_acc -= volley_interval
		_fire_volley()


func _fire_volley() -> void:
	if ammo_remaining <= 0:
		_firing = false
		return
	if _muzzles.is_empty():
		_resolve_muzzles()
	var speed := _muzzle_velocity_ms()
	var conv := _convergence_m()
	var drag := _field(_weapon_data(), ["projectile_drag_k"], Bullet.DRAG_K)
	var life_s := _field(_weapon_data(), ["projectile_lifetime_s"], Bullet.MAX_LIFE_S)
	var origin := global_position
	var fwd := _aircraft_forward()
	var converge_point: Vector3 = origin + fwd * conv
	for muzzle in _muzzles:
		if ammo_remaining <= 0:
			break
		if muzzle == null or not is_instance_valid(muzzle):
			continue
		var from: Vector3 = muzzle.global_position
		var dir: Vector3 = (converge_point - from).normalized()
		if dir == Vector3.ZERO:
			dir = fwd
		var bullet := _next_bullet()
		if bullet == null:
			break
		bullet.launch(from, dir, speed, _shooter_node(), bullet_damage, drag, life_s)
		ammo_remaining -= 1
		ammo_changed.emit(ammo_remaining)
	fired.emit()


func _next_bullet() -> Bullet:
	if _pool.is_empty():
		_build_pool()
	for i in _pool.size():
		_pool_cursor = (_pool_cursor + 1) % _pool.size()
		var b: Bullet = _pool[_pool_cursor]
		if b != null and is_instance_valid(b) and not b.active:
			return b
	return null


func _build_pool() -> void:
	var host := _pool_host()
	if host == null:
		return
	var n := int(_field(_weapon_data(), ["projectile_pool_size"], float(pool_size)))
	if n <= 0:
		n = pool_size
	for i in n:
		var b := Bullet.new()
		b.name = "Bullet_%d" % i
		host.add_child(b)
		_pool.append(b)


func _pool_host() -> Node:
	var tree := get_tree()
	if tree == null:
		return null
	var root := tree.current_scene
	if root != null:
		return root
	return tree.root


func _shooter_node() -> Node3D:
	if _controller != null and _controller is Node3D:
		return _controller as Node3D
	var p := get_parent()
	while p != null:
		if p is Node3D:
			return p as Node3D
		p = p.get_parent()
	return self


func _find_controller() -> Node:
	var cur: Node = self
	while cur != null:
		if cur.has_method("get_state") and cur.get("data") != null:
			return cur
		cur = cur.get_parent()
	return null


func _resolve_muzzles() -> void:
	_muzzles.clear()
	var root_node := _shooter_node()
	if root_node == null:
		return
	for mname in MUZZLE_NAMES:
		var found: Node3D = null
		for n in root_node.find_children(mname, "Node3D", true, false):
			var cand := n as Node3D
			if cand != null and cand.get_class() == "Node3D":
				found = cand
				break
			if found == null:
				found = cand
		if found != null:
			_muzzles.append(found)


## Автоподхват FlightCommand.fire с AircraftController (если владелец не зовёт set_firing).
func _detect_command_prop() -> bool:
	if _controller == null:
		return false
	for p in _controller.get_property_list():
		if String(p.get("name", "")) == "command":
			return true
	return false


func _command_fire() -> bool:
	if _controller == null or not _has_command_prop:
		return false
	var cmd: Variant = _controller.get("command")
	if cmd == null or not (cmd is Object):
		return false
	var f: Variant = (cmd as Object).get("fire")
	return f is bool and bool(f)


## Нос самолёта: от корня к средней точке дул (знак не зависит от импорта GLB).
func _aircraft_forward() -> Vector3:
	var root_node := _shooter_node()
	var origin: Vector3 = root_node.global_position if root_node != null else global_position
	if _muzzles.is_empty():
		_resolve_muzzles()
	if not _muzzles.is_empty():
		var acc := Vector3.ZERO
		var cnt := 0
		for m in _muzzles:
			if m != null and is_instance_valid(m):
				acc += m.global_position
				cnt += 1
		if cnt > 0:
			var nose: Vector3 = acc / float(cnt)
			var d: Vector3 = nose - origin
			d.y = 0.0
			if d.length() > 0.01:
				return d.normalized()
	# Фолбэк: -Z корня (Godot-конвенция).
	var basis_z: Vector3 = -root_node.global_transform.basis.z if root_node != null else Vector3.FORWARD
	return basis_z.normalized()


func _weapon_data() -> Resource:
	if data != null:
		return data
	if _controller != null:
		var d: Variant = _controller.get("data")
		if d is Resource:
			return d as Resource
	# AircraftController может держать WeaponData отдельным свойством.
	var root_node := _shooter_node()
	if root_node != null:
		for prop in ["weapon_data", "weapon", "weapons"]:
			var v: Variant = root_node.get(prop)
			if v is Resource:
				return v as Resource
	return null


func _field(res: Resource, names: Array[String], fallback: float) -> float:
	if res == null:
		return fallback
	for n in names:
		var v: Variant = res.get(n)
		if v is float or v is int:
			var f := float(v)
			if f > 0.0:
				return f
	return fallback


func _fire_rate_rpm() -> float:
	return _field(_weapon_data(), ["fire_rate_rpm", "rate_of_fire_rpm", "rpm"], DEFAULT_FIRE_RATE_RPM)


func _muzzle_velocity_ms() -> float:
	return _field(_weapon_data(), ["muzzle_velocity_ms", "muzzle_velocity", "bullet_velocity_ms"], DEFAULT_MUZZLE_VELOCITY_MS)


func _convergence_m() -> float:
	return _field(_weapon_data(), ["convergence_m", "convergence", "convergence_distance_m"], DEFAULT_CONVERGENCE_M)


func _ammo_total() -> int:
	var f := _field(_weapon_data(), ["ammo_total", "ammo", "rounds_total", "total_ammo"], float(DEFAULT_AMMO_TOTAL))
	return int(f)

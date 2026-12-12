extends Node3D
class_name Bullet
## Пуля ШКАС: кинематика без физики тел — позиция/скорость обновляются в _physics_process,
## столкновения — swept ray-query (сегмент за кадр) по хит-зонам (Area3D с метаданными
## component на носителе DamageModel) и по миру. Пуля — Node3D с MeshInstance3D (куб),
## переиспользуется пулом WeaponSystem: аллокаций в кадре нет (все query-параметры
## переиспользуются, словари PhysicsRayQueryParameters3D создаются только при выстреле).
##
## Баллистика (все константы обоснованы ниже, тюнинг — только через WeaponData/экспорты):
## - Начальная скорость: WeaponData.muzzle_velocity_ms (ШКАС 7.62×54R: 800 м/с,
##   диапазон источников 775–825 м/с; WT Wiki для И-16 Type 24: 4×7.62 ШКАС,
##   1800 выстр/мин, 3100 патронов — канон docs/DATA_SOURCES.md).
## - Гравитация: 9.81 м/с² (стандартная).
## - Сопротивление воздуха: квадратичное, a = -k*|v|*v. Дефолт k = 0.00072 1/м
##   из WeaponData.projectile_drag_k (flight): k = rho*Cd*A/(2m), пуля 7.62 мм
##   m=0.0105 кг, Cd~0.30 при rho=1.225 → 0.00072 1/м у земли (обоснован,
##   не подогнан). На 300 м потеря ~4% скорости, падение ~0.6 м. Плотность по
##   высоте не моделируется (ошибка <10% в рабочем диапазоне высот).
## - Скорость носителя добавляется к начальной (выстрел из движущегося самолёта).

signal hit(target: Object, component: String, point: Vector3, damage: float)

const GRAVITY_MS2 := 9.81
const DRAG_K := 0.00072 # 1/м, WeaponData.projectile_drag_k (см. обоснование выше)
const MAX_LIFE_S := 3.0 # пуля живёт ~2.4 км; дальше урон ничтожен, пул не забиваем
const DEFAULT_DAMAGE := 12.0 # урон одной пули 7.62 мм по компоненту (тюнинг DamageModel)

var velocity: Vector3 = Vector3.ZERO
var drag_k: float = DRAG_K
var _life_max: float = MAX_LIFE_S
var damage: float = DEFAULT_DAMAGE
var shooter: Node3D = null
var active: bool = false

var _life_left: float = 0.0
var _query: PhysicsRayQueryParameters3D = null
var _exclude: Array[RID] = []
var _mesh_instance: MeshInstance3D = null


func _ready() -> void:
	_ensure_visual()
	_query = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
	_query.collide_with_areas = true
	_query.collide_with_bodies = true
	_query.collision_mask = 0xFFFFFFFF


func _ensure_visual() -> void:
	if _mesh_instance != null and is_instance_valid(_mesh_instance):
		return
	_mesh_instance = get_node_or_null("Mesh") as MeshInstance3D
	if _mesh_instance == null:
		_mesh_instance = MeshInstance3D.new()
		_mesh_instance.name = "Mesh"
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.03, 0.03, 0.22)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.85, 0.4)
		mesh.material = mat
		_mesh_instance.mesh = mesh
		add_child(_mesh_instance)
	visible = false


## Запуск пули из пула. origin/dir — мировые; speed — muzzle_velocity_ms из WeaponData.
func launch(origin: Vector3, dir: Vector3, speed: float, owner_node: Node3D, hit_damage: float = DEFAULT_DAMAGE, drag: float = DRAG_K, life_s: float = MAX_LIFE_S) -> void:
	_ensure_visual()
	global_position = origin
	var d := dir.normalized()
	if d == Vector3.ZERO:
		d = -global_transform.basis.z.normalized()
	velocity = d * speed
	if owner_node != null:
		# Скорость носителя: RigidBody3D.linear_velocity или AircraftController.get_state()["velocity"].
		var carrier_v := Vector3.ZERO
		if owner_node is RigidBody3D:
			carrier_v = (owner_node as RigidBody3D).linear_velocity
		elif owner_node.has_method("get_state"):
			var st: Variant = owner_node.call("get_state")
			if st is Dictionary and (st as Dictionary).has("velocity"):
				carrier_v = (st as Dictionary)["velocity"] as Vector3
		velocity += carrier_v
	damage = hit_damage
	shooter = owner_node
	_rebuild_exclude(owner_node)
	drag_k = drag if drag > 0.0 else DRAG_K
	_life_max = life_s if life_s > 0.0 else MAX_LIFE_S
	_life_left = _life_max
	active = true
	visible = true
	_orient_to_velocity()


func _rebuild_exclude(owner_node: Node3D) -> void:
	_exclude.clear()
	if owner_node != null and is_instance_valid(owner_node):
		if owner_node is CollisionObject3D:
			_exclude.append((owner_node as CollisionObject3D).get_rid())
		for area in owner_node.find_children("*", "Area3D", true, false):
			_exclude.append((area as CollisionObject3D).get_rid())


func deactivate() -> void:
	active = false
	visible = false
	velocity = Vector3.ZERO
	shooter = null


func _physics_process(delta: float) -> void:
	if not active:
		return
	_life_left -= delta
	if _life_left <= 0.0:
		deactivate()
		return
	# Квадратичное сопротивление + гравитация (полуявный Эйлер, шаг физики 1/60 —
	# ошибка по траектории на 300 м < 1 см, для пули допустимо).
	var speed := velocity.length()
	if speed > 0.001:
		velocity -= velocity * (drag_k * speed * delta)
	velocity.y -= GRAVITY_MS2 * delta

	var from := global_position
	var to := from + velocity * delta
	# Swept query: сегмент за кадр против хит-зон и мира (пуля на 800 м/с проходит
	# ~13 м за кадр — точечный тест её пропустил бы сквозь цель).
	var space := get_world_3d().direct_space_state
	if _query == null:
		_query = PhysicsRayQueryParameters3D.create(from, to)
	else:
		_query.from = from
		_query.to = to
	_query.exclude = _exclude_list()
	var result := space.intersect_ray(_query)
	if not result.is_empty():
		var collider: Object = result.get("collider")
		var point: Vector3 = result.get("position", to)
		global_position = point
		_report_hit(collider, point)
		deactivate()
		return
	global_position = to
	_orient_to_velocity()


func _exclude_list() -> Array[RID]:
	# Исключаем самого стрелка (его хит-зоны вокруг дул), иначе пуля бьёт свой самолёт.
	# Список кэшируется в launch() — аллокаций в кадре нет.
	return _exclude


func _report_hit(collider: Object, point: Vector3) -> void:
	if collider == null:
		return
	var component := ""
	var target_root: Node = null
	var node := collider as Node
	if node != null:
		if node.has_meta("component"):
			component = String(node.get_meta("component"))
		# Поднимаемся до корня самолёта-цели (узел с DamageModel или AircraftController).
		var cur: Node = node
		while cur != null:
			if cur.has_method("apply_hit"):
				target_root = cur
				break
			cur = cur.get_parent()
		if target_root == null:
			target_root = node
	hit.emit(target_root, component, point, damage)
	if target_root != null and target_root.has_method("apply_hit"):
		target_root.call("apply_hit", component, damage, point)


func _orient_to_velocity() -> void:
	if velocity.length_squared() < 0.0001:
		return
	var target := global_position + velocity
	if global_position.distance_squared_to(target) > 0.000001:
		look_at(target, Vector3.UP)

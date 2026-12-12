extends Node3D
class_name DamageModel
## Компонентное здоровье самолёта. Компоненты:
##   engine, wing_l, wing_r, tail, elevator, rudder, aileron_l, aileron_r, gear, pilot
## Хит-зоны строятся в _ready как Area3D-дети по именам визуальных узлов GLB
## (WingCenter/WingPanel*/WingTip*, Fuselage*, HStab*, Fin, Prop, FlapL/R,
## AileronL/R, Elevator, Rudder, GearL/R, GearTail, Cowl* — см. build_i16.py),
## каждая с метаданными component и collision_mask=0 (только query, без физики тел).
## Зоны синхронизируются с визуалом каждый физический кадр (пивоты рулей/шасси
## двигаются контроллером полёта — зона обязана следовать за узлом).
##
## Множители для FlightModel (читаются опционально через get_node_or_null):
##   engine_power_mult(), lift_mult(), control_mult(axis), drag_mult()
## apply_hit(component, damage, point) — точка входа пуль (Bullet) и FlightModel
## (signal damaged с компонентом "airframe" при перегрузках).
## Критический урон крупного компонента (крыло/хвост/стойка) → отрыв визуала:
## узел компонента отделяется как RigidBody3D с инерцией носителя, зоны компонента
## отключаются, множители падают физически (без clamp-«стен» — только физика).
## damaged пробрасывается в AircraftController, если он есть (сигнал с тем же именем).

signal damaged(component: String, amount: float)
signal component_destroyed(component: String)
signal component_detached(component: String)

const COMPONENTS: Array[String] = [
	"engine", "wing_l", "wing_r", "tail", "elevator", "rudder",
	"aileron_l", "aileron_r", "gear", "pilot",
]
# HP компонентов: пуля ШКАС наносит DEFAULT_DAMAGE=12 (Bullet). Крыло И-16 —
# деревянно-металлическая конструкция; 1000 HP ≈ 83 попадания в одну панель —
# намеренно живуче для аркадной читаемости боя на 300 м (залп 4×ШКАС ≈ 120 выстр/с).
const DEFAULT_HP: Dictionary = {
	"engine": 600.0,
	"wing_l": 1000.0,
	"wing_r": 1000.0,
	"tail": 700.0,
	"elevator": 300.0,
	"rudder": 300.0,
	"aileron_l": 250.0,
	"aileron_r": 250.0,
	"gear": 400.0,
	"pilot": 120.0,
}
# Узлы GLB → компонент. Порядок важен: более специфичные имена проверяются первыми
# (Aileron* раньше Wing*, Elevator раньше HStab*, Rudder раньше Fin).
const NODE_TO_COMPONENT: Dictionary = {
	"AileronL": "aileron_l",
	"AileronR": "aileron_r",
	"Elevator": "elevator",
	"Rudder": "rudder",
	"FlapL": "wing_l",
	"FlapR": "wing_r",
	"GearL": "gear",
	"GearR": "gear",
	"GearTail": "gear",
	"Prop": "engine",
	"CowlTop": "engine",
	"CowlBottom": "engine",
	"CowlSideL": "engine",
	"CowlSideR": "engine",
	"EngineCrankcase": "engine",
	"FuselageEngineMount": "engine",
	"HStab": "tail",
	"Fin": "tail",
	"WingCenter": "wing_l", # центр-крыло делим пополам по урону через wing_l/wing_r в _split_center
	"WingPanelL": "wing_l",
	"WingPanelR": "wing_r",
	"WingTipL": "wing_l",
	"WingTipR": "wing_r",
	"FuselageCockpit": "pilot",
	"FuselageMid": "pilot",
	"FuselageRear1": "tail",
	"FuselageRear2": "tail",
	"FuselageTail": "tail",
	"BellyPan": "engine",
	"SpineFairing": "tail",
}
# Компоненты, чей визуал отрывается при полном разрушении.
const DETACHABLE: Array[String] = ["wing_l", "wing_r", "tail", "gear"]
# Корневые узлы визуала для отрыва (пивоты/панели GLB).
const DETACH_NODES: Dictionary = {
	"wing_l": ["WingPanelL", "WingTipL", "FlapL", "AileronL"],
	"wing_r": ["WingPanelR", "WingTipR", "FlapR", "AileronR"],
	"tail": ["HStab", "Fin", "Elevator", "Rudder"],
	"gear": ["GearL", "GearR", "GearTail"],
}

@export var hp_scale: float = 1.0

var _health: Dictionary = {}
var _max_health: Dictionary = {}
var _destroyed: Dictionary = {}
var _detached: Dictionary = {}
var _zones: Array[Area3D] = []
var _zone_by_component: Dictionary = {}
var _controller: Node = null
var _smoke: GPUParticles3D = null
var _sparks: GPUParticles3D = null
var _fire: GPUParticles3D = null
var _smoke_timer: float = 0.0


func _ready() -> void:
	for c in COMPONENTS:
		_max_health[c] = float(DEFAULT_HP.get(c, 300.0)) * hp_scale
		_health[c] = _max_health[c]
		_destroyed[c] = false
		_detached[c] = false
	_controller = _find_controller()
	_build_hit_zones()
	_build_particles()
	if _controller != null and _controller.has_signal("damaged"):
		# Не дублируем: наш damaged пробрасывается вручную в apply_hit.
		pass


func _physics_process(delta: float) -> void:
	_sync_zones()
	_update_particles(delta)


# ------------------------------------------------------------------ публичный API

## Точка входа урона: component — имя компонента (или "" = по точке/зоне),
## damage — урон пули, point — мировая точка попадания (для искр/дыма).
func apply_hit(component: String, damage: float, point: Vector3) -> void:
	if damage <= 0.0:
		return
	var comp := component
	if comp == "" or not _health.has(comp):
		comp = _component_at_point(point)
	if comp == "" or not _health.has(comp):
		comp = "engine"
	if bool(_destroyed.get(comp, false)):
		return
	_health[comp] = maxf(0.0, float(_health[comp]) - damage)
	damaged.emit(comp, damage)
	_forward_to_controller(comp, damage)
	_spawn_hit_fx(point, comp)
	if float(_health[comp]) <= 0.0 and not bool(_destroyed[comp]):
		_destroyed[comp] = true
		component_destroyed.emit(comp)
		if comp in DETACHABLE and not bool(_detached.get(comp, false)):
			_detached[comp] = true
			_detach_component_visual(comp)
			component_detached.emit(comp)
			_disable_zones(comp)


## Текущее здоровье компонента [0..1] (1 = цел).
func health_fraction(component: String) -> float:
	if not _max_health.has(component):
		return 1.0
	var mx := float(_max_health[component])
	if mx <= 0.0:
		return 0.0
	return clampf(float(_health[component]) / mx, 0.0, 1.0)


func is_destroyed(component: String) -> bool:
	return bool(_destroyed.get(component, false))


func is_detached(component: String) -> bool:
	return bool(_detached.get(component, false))


## Мощность двигателя: 1 = цел, 0 = разрушен (кубическая кривая по здоровью).
func engine_power_mult() -> float:
	return _curve("engine")


## Подъёмная сила: среднее крыльев; оторванное крыло = подъёмной силы нет с той стороны.
func lift_mult() -> float:
	var l := _curve("wing_l")
	var r := _curve("wing_r")
	if bool(_detached.get("wing_l", false)):
		l = 0.0
	if bool(_detached.get("wing_r", false)):
		r = 0.0
	return clampf((l + r) * 0.5, 0.0, 1.0)


## Эффективность рулей: "pitch" | "roll" | "yaw".
func control_mult(axis: String) -> float:
	match axis:
		"pitch":
			var e := _curve("elevator")
			if bool(_detached.get("tail", false)):
				e = 0.0
			return clampf(e, 0.0, 1.0)
		"roll":
			var al := _curve("aileron_l")
			var ar := _curve("aileron_r")
			if bool(_detached.get("wing_l", false)):
				al = 0.0
			if bool(_detached.get("wing_r", false)):
				ar = 0.0
			return clampf((al + ar) * 0.5, 0.0, 1.0)
		"yaw":
			var rd := _curve("rudder")
			if bool(_detached.get("tail", false)):
				rd = 0.0
			return clampf(rd, 0.0, 1.0)
	return 1.0


## Лобовое сопротивление: разрушенные/оторванные части только добавляют сопротивление.
func drag_mult() -> float:
	var m := 1.0
	m += (1.0 - _curve("engine")) * 0.25
	m += (1.0 - _curve("tail")) * 0.20
	if bool(_detached.get("wing_l", false)) or bool(_detached.get("wing_r", false)):
		m += 0.35
	if bool(_detached.get("tail", false)):
		m += 0.30
	if bool(_detached.get("gear", false)):
		m += 0.10
	return m


# ------------------------------------------------------------------ хит-зоны

func _build_hit_zones() -> void:
	var root_node := _aircraft_root()
	if root_node == null:
		return
	for node_name in NODE_TO_COMPONENT.keys():
		var comp := String(NODE_TO_COMPONENT[node_name])
		var visuals: Array[Node] = []
		for n in root_node.find_children(String(node_name), "Node3D", true, false):
			visuals.append(n)
		# Точное имя узла (find_children матчит паттерн) — оставляем только точные совпадения.
		var exact: Array[Node] = []
		for v in visuals:
			if String(v.name) == String(node_name):
				exact.append(v)
		for v in exact:
			_add_zone_for_visual(v, comp)
	# Панели WingUnder*/HStabTip*/CowlBlist* и прочие суффиксные узлы — по префиксу.
	_add_prefix_zones(root_node)


func _add_prefix_zones(root_node: Node3D) -> void:
	var prefixes: Dictionary = {
		"WingUnderL": "wing_l", "WingUnderR": "wing_r",
		"HStabTip": "tail", "HStabUnder": "tail",
		"CowlBlist": "engine", "GunFairingCowl": "engine",
		"FlapSurfaceL": "wing_l", "FlapSurfaceR": "wing_r",
		"AileronSurfaceL": "aileron_l", "AileronSurfaceR": "aileron_r",
		"ElevatorSurface": "elevator", "ElevatorTip": "elevator",
		"RudderSurface": "rudder",
		"FinStar": "tail",
		"GearL_": "gear", "GearR_": "gear",
		"TailStrut": "gear", "TailWheel": "gear",
		"Blade": "engine", "SpinnerStep": "engine",
		"Exhaust": "engine", "OilCoolerScoop": "engine",
	}
	for n in root_node.find_children("*", "Node3D", true, false):
		var nm := String(n.name)
		for prefix in prefixes.keys():
			if nm.begins_with(String(prefix)):
				_add_zone_for_visual(n, String(prefixes[prefix]))
				break


func _add_zone_for_visual(visual: Node, component: String) -> void:
	var v3 := visual as Node3D
	if v3 == null:
		return
	var zone := Area3D.new()
	zone.name = "HitZone_" + String(visual.name)
	# Слой 2 (бит 2): ray-query пули (маска 0xFFFFFFFF, collide_with_areas)
	# не попадает в объекты со слоем 0 — зоны обязаны быть на слое.
	zone.collision_layer = 2
	zone.collision_mask = 0
	zone.monitoring = false
	zone.monitorable = true
	zone.set_meta("component", component)
	zone.set_meta("visual_node", visual)
	var shape := CollisionShape3D.new()
	shape.shape = _box_for_visual(v3)
	zone.add_child(shape)
	# Зона — ребёнок DamageModel (не визуала): отрыв визуала не уносит зону,
	# а отключение при разрушении — явное (_disable_zones).
	add_child(zone)
	_place_zone(zone, v3)
	_zones.append(zone)
	if not _zone_by_component.has(component):
		_zone_by_component[component] = []
	(_zone_by_component[component] as Array).append(zone)


func _box_for_visual(visual: Node3D) -> BoxShape3D:
	var box := BoxShape3D.new()
	var mesh_inst := visual as MeshInstance3D
	if mesh_inst != null and mesh_inst.mesh != null:
		var aabb := mesh_inst.get_aabb()
		box.size = Vector3(maxf(aabb.size.x, 0.05), maxf(aabb.size.y, 0.05), maxf(aabb.size.z, 0.05))
		return box
	# Пивот (Node3D без меша): размер по детям-мешам.
	var acc := AABB()
	var has := false
	for mi in visual.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m == null or m.mesh == null:
			continue
		var local_aabb: AABB = visual.global_transform.affine_inverse() * m.global_transform * m.get_aabb() if visual.is_inside_tree() and m.is_inside_tree() else m.get_aabb()
		if not has:
			acc = local_aabb
			has = true
		else:
			acc = acc.merge(local_aabb)
	if has:
		box.size = Vector3(maxf(acc.size.x, 0.05), maxf(acc.size.y, 0.05), maxf(acc.size.z, 0.05))
		return box
	box.size = Vector3(0.4, 0.4, 0.4)
	return box


func _place_zone(zone: Area3D, visual: Node3D) -> void:
	if visual == null or not is_instance_valid(visual):
		return
	# Позиция — мировая визуала; ориентация — только базис самолёта (без вращения
	# пивота руля/пропа: иначе зона винта вращалась бы с лопастями).
	var root_node := _aircraft_root()
	var basis := Basis.IDENTITY
	if root_node != null:
		basis = root_node.global_transform.basis
	zone.global_transform = Transform3D(basis, visual.global_position)


func _sync_zones() -> void:
	for zone in _zones:
		if zone == null or not is_instance_valid(zone):
			continue
		if not zone.monitorable:
			continue
		var visual: Variant = zone.get_meta("visual_node")
		if visual is Node3D and is_instance_valid(visual):
			_place_zone(zone, visual as Node3D)


func _disable_zones(component: String) -> void:
	var list: Variant = _zone_by_component.get(component)
	if list is Array:
		for z in (list as Array):
			if z is Area3D and is_instance_valid(z):
				(z as Area3D).set_deferred("monitorable", false)


func _component_at_point(point: Vector3) -> String:
	# Фолбэк, если пуля не дала компонент: ближайшая включённая зона к точке.
	var best := ""
	var best_d := INF
	for zone in _zones:
		if zone == null or not is_instance_valid(zone) or not zone.monitorable:
			continue
		var d := zone.global_position.distance_squared_to(point)
		if d < best_d:
			best_d = d
			best = String(zone.get_meta("component", ""))
	return best


# ------------------------------------------------------------------ отрыв

func _detach_component_visual(component: String) -> void:
	var root_node := _aircraft_root()
	if root_node == null:
		return
	var names: Variant = DETACH_NODES.get(component)
	if not (names is Array):
		return
	var carrier_v := Vector3.ZERO
	var carrier_w := Vector3.ZERO
	if root_node is RigidBody3D:
		carrier_v = (root_node as RigidBody3D).linear_velocity
		carrier_w = (root_node as RigidBody3D).angular_velocity
	for node_name in (names as Array):
		var target: Node3D = null
		for n in root_node.find_children(String(node_name), "Node3D", true, false):
			if String(n.name) == String(node_name):
				target = n as Node3D
				break
		if target == null:
			continue
		_reparent_as_rigid_body(target, carrier_v, carrier_w)


func _reparent_as_rigid_body(visual: Node3D, carrier_v: Vector3, carrier_w: Vector3) -> void:
	var parent := visual.get_parent()
	if parent == null:
		return
	var world_t := visual.global_transform
	var rb := RigidBody3D.new()
	rb.name = String(visual.name) + "_Detached"
	rb.collision_layer = 0
	rb.collision_mask = 0
	rb.freeze = false
	rb.can_sleep = true
	rb.mass = 8.0
	rb.linear_velocity = carrier_v + Vector3(randf_range(-1.5, 1.5), randf_range(-2.0, 0.5), randf_range(-1.5, 1.5))
	rb.angular_velocity = carrier_w + Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	var shape := CollisionShape3D.new()
	shape.shape = _box_for_visual(visual)
	rb.add_child(shape)
	parent.add_child(rb)
	rb.global_transform = world_t
	# Переносим видимых детей визуала под RigidBody3D с сохранением мировых трансформов.
	var children := visual.get_children()
	for child in children:
		if child is Node3D:
			var ct := (child as Node3D).global_transform
			visual.remove_child(child)
			rb.add_child(child)
			(child as Node3D).global_transform = ct
	visual.visible = false
	visual.set_meta("detached", true)


# ------------------------------------------------------------------ эффекты

func _build_particles() -> void:
	_smoke = _make_particles("Smoke", Color(0.35, 0.34, 0.32), 24.0, 0.55)
	_sparks = _make_particles("Sparks", Color(1.0, 0.72, 0.25), 90.0, 0.35)
	_fire = _make_particles("Fire", Color(0.95, 0.42, 0.16), 40.0, 0.45)
	_smoke.emitting = false
	_sparks.emitting = false
	_fire.emitting = false


func _make_particles(pname: String, color: Color, speed: float, lifetime: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = pname
	p.amount = 24
	p.lifetime = lifetime
	p.one_shot = false
	p.explosiveness = 0.0
	p.visibility_aabb = AABB(Vector3(-8, -8, -8), Vector3(16, 16, 16))
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.14, 0.14, 0.14)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mesh.material = mat
	var quad := mesh
	var pm := ParticleProcessMaterial.new()
	pm.particle_flag_disable_z = false
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = speed * 0.4
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, 2.0, 0) # дым/огонь всплывают, искры летят по инерции (гравитация мала)
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	var draw_pass := quad
	p.draw_pass_1 = draw_pass
	p.process_material = pm
	add_child(p)
	return p


func _spawn_hit_fx(point: Vector3, component: String) -> void:
	# Искры — всегда при попадании; дым — при уроне двигателя/большом уроне; огонь — при разрушении.
	if _sparks != null:
		_sparks.global_position = point
		_sparks.restart()
		_sparks.emitting = true
	if component == "engine" or component == "pilot":
		if _smoke != null:
			_smoke.global_position = point
			_smoke.emitting = true
	if bool(_destroyed.get(component, false)):
		if _fire != null:
			_fire.global_position = point
			_fire.emitting = true


func _update_particles(delta: float) -> void:
	_smoke_timer -= delta
	# Постоянный дым из повреждённого двигателя.
	var engine_h := health_fraction("engine")
	if _smoke != null:
		var should_smoke := engine_h < 0.6 and not bool(_destroyed.get("engine", false))
		_smoke.emitting = should_smoke
		if should_smoke:
			_smoke.global_position = _engine_world_pos()
	var fire_should := bool(_destroyed.get("engine", false)) or bool(_destroyed.get("pilot", false))
	if _fire != null:
		_fire.emitting = fire_should
		if fire_should:
			_fire.global_position = _engine_world_pos()


func _engine_world_pos() -> Vector3:
	var root_node := _aircraft_root()
	if root_node == null:
		return global_position
	for n in root_node.find_children("EngineCrankcase", "Node3D", true, false):
		var c := n as Node3D
		if c != null:
			return c.global_position
	return root_node.global_position


# ------------------------------------------------------------------ служебное

func _curve(component: String) -> float:
	# Кубическая кривая: урон сначала почти не влияет, затем резко (как реальная
	# потеря несущей способности/мощности при разрушении структуры).
	var f := health_fraction(component)
	return clampf(f * f * (3.0 - 2.0 * f), 0.0, 1.0)


func _find_controller() -> Node:
	var cur: Node = self
	while cur != null:
		if cur.has_method("get_state") and cur.has_signal("damaged"):
			return cur
		cur = cur.get_parent()
	return null


func _forward_to_controller(component: String, amount: float) -> void:
	if _controller == null or not is_instance_valid(_controller):
		_controller = _find_controller()
	if _controller != null and _controller.has_signal("damaged"):
		_controller.emit_signal("damaged", component, amount)


func _aircraft_root() -> Node3D:
	if _controller != null and _controller is Node3D:
		return _controller as Node3D
	var p := get_parent()
	while p != null:
		if p is Node3D:
			return p as Node3D
		p = p.get_parent()
	return self

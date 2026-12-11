class_name GunController
extends Node3D
## Gun controller (SPEC Rev.3 §7.1, M3-owned). Consumes ControlInput.fire
## (LMB) and fires ALL FOUR ShKAS muzzles simultaneously (parallel choice,
## documented in WeaponData) from physical muzzle transforms, converged at
## WeaponData.convergence_m. Recoil-free (aircraft guns). Muzzle flash =
## short-lived pooled box flash (no textures). Projectiles are pooled
## BallisticProjectile bodies — no per-shot instantiation.
##
## ATTACH API FOR M5 (integration):
##   var guns := GunController.new()
##   guns.data = load("res://data/weapons/shkas_762.tres")  # WeaponData
##   guns.shooter = flight_model_node   # FlightModel (velocity_world,
##                                      # position_world(), forward_world(),
##                                      # get_muzzle_transforms())
##   guns.shooter_id = <unique int per aircraft>
##   player_root.add_child(guns)
##   # each physics tick: guns.update_fire(control_input)  (or leave
##   # auto_drive_from_input = true and assign guns.input_source)
##   # targets for hit tests: guns.set_targets([{pos, vel, radius}, ...])
##   #   or guns.register_target_node(node3d) for FlightModel nodes/AI.
##   # hits: signal projectile_hit(target_index, distance_m, shooter_id);
##   #       guns.hit_count / guns.last_hit_distance_m pollable.
## FlightModel.get_muzzle_transforms() supplies world pos per muzzle name;
## when nodes are absent (headless) it falls back to CG + forward, and this
## controller then offsets from the CG by WeaponData muzzle offsets rotated
## into world space, so the four origins stay physically distinct in tests.
## Gun direction is always aircraft forward converged to the convergence
## point — never the glb muzzle node -Z (it points down in Godot space).

signal projectile_hit(target_index: int, distance_m: float, shooter_id: int)
signal projectile_ground_hit(shooter_id: int)
signal volley_fired(origin_count: int)

const ZERO: float = 0.0
const ONE: float = 1.0
## Muzzle-node positions within this squared distance of the CG are the
## FlightModel headless fallback (no mesh nodes) — use rotated offsets.
const MUZZLE_NODE_EPS2: float = 0.000001
const FLASH_UP_PARALLEL_DOT: float = 0.99
const HALF: float = 0.5

@export var data: WeaponData
## FlightModel node (duck-typed: velocity_world, position_world(),
## forward_world(), get_muzzle_transforms()). Plain var (not @export):
## the duck-typed FlightModel type is not an exportable built-in here.
## Null = static bench gun at this node's transform (headless tests too).
var shooter: Node3D
@export var shooter_id: int = -1
## Optional ControlInput provider: a Node exposing get_control_input().
## Plain var (duck-typed Object is not exportable). When set and
## auto_drive_from_input is true, _physics_process polls it.
var input_source: Object
@export var auto_drive_from_input: bool = false

var ammo_remaining_per_gun: int = -1
var shots_fired_total: int = 0
var hit_count: int = 0
var last_hit_distance_m: float = -ONE
var last_volley_origins: Array = []
var last_volley_dirs: Array = []

var _pool: Array = []
var _flash_pool: Array = []
var _flash_age: Array = []
var _fire_cooldown_s: float = ZERO
var _targets: Array = []
var _target_nodes: Array = []
var _initialized: bool = false

func _ready() -> void:
	_ensure_initialized()

## Lazy init so headless tests can drive the controller out-of-tree
## (_ready never fires there); in-game _ready runs it on tree entry.
func _ensure_initialized() -> void:
	if _initialized:
		return
	if data == null:
		data = WeaponData.new()
	ammo_remaining_per_gun = data.ammo_per_gun if data.ammo_enabled else -1
	_build_pool()
	_initialized = true

func _build_pool() -> void:
	if not _pool.is_empty():
		return
	for i in data.projectile_pool_size:
		var p := BallisticProjectile.new()
		p.data = data
		add_child(p)
		_pool.append(p)
	for i in data.muzzle_flash_pool_size:
		_flash_pool.append(_make_flash())
		_flash_age.append(data.muzzle_flash_lifetime_s)

func _make_flash() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = data.muzzle_flash_size_m
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = data.muzzle_flash_color
	box.material = mat
	mi.mesh = box
	mi.visible = false
	add_child(mi)
	return mi

## Register a target aircraft node (FlightModel or any Node3D with
## velocity_world / position_world()). Its live state is snapshotted every
## tick into the hit-test target list with WeaponData.target_hit_radius_m.
func register_target_node(node: Node3D) -> void:
	if node != null and not _target_nodes.has(node):
		_target_nodes.append(node)

func unregister_target_node(node: Node3D) -> void:
	_target_nodes.erase(node)

## Direct target list override: Array of {pos: Vector3, vel: Vector3,
## radius: float} in world space. Used by tests and by M5 AI wiring.
func set_targets(targets: Array) -> void:
	_targets = targets.duplicate()

func clear_targets() -> void:
	_targets.clear()
	_target_nodes.clear()

## Live target snapshot for projectile hit tests (registered nodes win;
## explicit set_targets list otherwise).
func targets_snapshot() -> Array:
	if not _target_nodes.is_empty():
		var out: Array = []
		for n in _target_nodes:
			if n == null or not is_instance_valid(n):
				continue
			out.append({
				"pos": _node_position(n),
				"vel": _node_velocity(n),
				"radius": data.target_hit_radius_m,
			})
		return out
	return _targets.duplicate()

## Per-tick driver: call from the aircraft controller's physics step with
## the current ControlInput (M5 wires this). Also safe headless: call
## update_fire(input, dt) manually in tests. Returns projectiles spawned.
func update_fire(input: ControlInput) -> int:
	_ensure_initialized()
	var dt: float = data.physics_dt_s
	_fire_cooldown_s -= dt
	# Step live projectiles first (hits register before new spawns).
	var targets: Array = targets_snapshot()
	for p in _pool:
		var proj: BallisticProjectile = p
		if proj.active:
			proj.step_sim(targets)
			if proj.hit_registered and not proj.get_meta("hit_reported", false):
				proj.set_meta("hit_reported", true)
				hit_count += 1
				last_hit_distance_m = proj.hit_distance_m
				projectile_hit.emit(proj.hit_target_index, proj.hit_distance_m, proj.shooter_id)
			elif proj.ground_hit and not proj.get_meta("ground_reported", false):
				proj.set_meta("ground_reported", true)
				projectile_ground_hit.emit(proj.shooter_id)
	_update_flashes(dt)
	if input == null or not input.fire:
		return 0
	if _fire_cooldown_s > ZERO:
		return 0
	if data.ammo_enabled and ammo_remaining_per_gun <= 0:
		return 0
	return _fire_volley()

func _physics_process(_delta: float) -> void:
	if auto_drive_from_input and input_source != null and input_source.has_method("get_control_input"):
		update_fire(input_source.call("get_control_input"))

## Fire one simultaneous volley from all muzzles. Public for tests/M5
## scripted fire; normal play goes through update_fire(ControlInput).
func fire_volley() -> int:
	_ensure_initialized()
	return _fire_volley()

func _fire_volley() -> int:
	var origins: Array = muzzle_origins_world()
	var dirs: Array = muzzle_dirs_world(origins)
	var shooter_vel: Vector3 = shooter_velocity_world()
	var spawned: int = 0
	last_volley_origins = origins.duplicate()
	last_volley_dirs = dirs.duplicate()
	for i in origins.size():
		var proj: BallisticProjectile = _next_free_projectile()
		if proj == null:
			break
		proj.set_meta("hit_reported", false)
		proj.set_meta("ground_reported", false)
		proj.launch(origins[i], dirs[i], shooter_vel, data, shooter_id, i)
		spawned += 1
		shots_fired_total += 1
		if data.ammo_enabled:
			ammo_remaining_per_gun -= 1
		_show_flash(origins[i], dirs[i])
	_fire_cooldown_s = data.fire_interval_s()
	if spawned > 0:
		volley_fired.emit(spawned)
	return spawned

## World-space muzzle origins (4 distinct physical points). Prefers
## FlightModel.get_muzzle_transforms() node positions; falls back to
## CG + rotated WeaponData offsets so headless benches stay honest.
func muzzle_origins_world() -> Array:
	var out: Array = []
	var node_positions: Dictionary = {}
	if shooter != null and shooter.has_method("get_muzzle_transforms"):
		var mt: Dictionary = shooter.call("get_muzzle_transforms")
		for key in mt:
			var entry: Dictionary = mt[key]
			node_positions[key] = entry["pos"]
	var cg: Vector3 = shooter_position_world()
	var basis: Basis = shooter_basis_world()
	for i in data.muzzle_count():
		var name: String = data.muzzle_names[i] if i < data.muzzle_names.size() else ""
		if node_positions.has(name) and (node_positions[name] as Vector3).distance_squared_to(cg) > MUZZLE_NODE_EPS2:
			out.append(node_positions[name])
		else:
			out.append(cg + basis * data.muzzle_offset_for(i))
	return out

## Converged fire directions: every muzzle aims at the convergence point
## (CG + forward * convergence_m). With no shooter (bench), forward is
## this node's -Z and CG is this node's global position.
func muzzle_dirs_world(origins: Array) -> Array:
	var converge_point: Vector3 = shooter_position_world() + shooter_forward_world() * data.convergence_m
	var out: Array = []
	for o in origins:
		out.append(BallisticMath.convergence_dir(o, converge_point))
	return out

func shooter_position_world() -> Vector3:
	if shooter != null and shooter.has_method("position_world"):
		return shooter.call("position_world")
	if shooter != null:
		return shooter.global_position if shooter.is_inside_tree() else shooter.position
	return global_position if is_inside_tree() else position

func shooter_velocity_world() -> Vector3:
	if shooter != null and "velocity_world" in shooter:
		return shooter.velocity_world
	return Vector3.ZERO

func shooter_forward_world() -> Vector3:
	if shooter != null and shooter.has_method("forward_world"):
		return shooter.call("forward_world")
	if shooter != null:
		var sb: Basis = shooter.global_transform.basis if shooter.is_inside_tree() else shooter.transform.basis
		return -sb.z.normalized()
	var my_basis: Basis = global_transform.basis if is_inside_tree() else transform.basis
	return -my_basis.z.normalized()

func shooter_basis_world() -> Basis:
	if shooter != null and shooter.has_method("get_muzzle_transforms"):
		# FlightModel keeps authoritative basis internally; recover it from
		# forward/up via node transform when inside the tree, else identity
		# rotated by forward. Tests set node basis explicitly.
		if shooter.is_inside_tree():
			return shooter.global_transform.basis
		var f: Vector3 = shooter_forward_world()
		if f.length_squared() > MUZZLE_NODE_EPS2:
			return Basis.looking_at(f, Vector3.UP)
	return global_transform.basis if is_inside_tree() else transform.basis

func _node_position(n: Node) -> Vector3:
	if n.has_method("position_world"):
		return n.call("position_world")
	return (n as Node3D).global_position if (n as Node3D).is_inside_tree() else (n as Node3D).position

func _node_velocity(n: Node) -> Vector3:
	if "velocity_world" in n:
		return n.velocity_world
	return Vector3.ZERO

func _next_free_projectile() -> BallisticProjectile:
	for p in _pool:
		var proj: BallisticProjectile = p
		if not proj.active:
			return proj
	return null

func active_projectile_count() -> int:
	var c: int = 0
	for p in _pool:
		if (p as BallisticProjectile).active:
			c += 1
	return c

func _show_flash(origin: Vector3, dir: Vector3) -> void:
	for i in _flash_pool.size():
		if float(_flash_age[i]) >= data.muzzle_flash_lifetime_s:
			var mi: MeshInstance3D = _flash_pool[i]
			_flash_age[i] = ZERO
			if is_inside_tree():
				mi.global_position = origin + dir * data.muzzle_flash_size_m.z * HALF
				if dir.length_squared() > MUZZLE_NODE_EPS2:
					var up_hint: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) <= FLASH_UP_PARALLEL_DOT else Vector3.RIGHT
					mi.global_transform.basis = Basis.looking_at(dir, up_hint)
			mi.visible = true
			return

func _update_flashes(dt: float) -> void:
	for i in _flash_pool.size():
		if float(_flash_age[i]) < data.muzzle_flash_lifetime_s:
			_flash_age[i] = float(_flash_age[i]) + dt
			if float(_flash_age[i]) >= data.muzzle_flash_lifetime_s:
				(_flash_pool[i] as MeshInstance3D).visible = false

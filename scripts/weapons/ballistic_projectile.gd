class_name BallisticProjectile
extends Node3D
## Pooled ballistic projectile (SPEC Rev.3 §7.2). Force-integrated body:
## semi-implicit Euler at WeaponData.physics_dt_s with integration_substeps
## substeps, gravity + quadratic drag via BallisticMath (the same code path
## the lead solver uses). Tracer = small elongated box (M1 cubic canon,
## flat color, no textures). No per-shot allocation: GunController owns a
## pool and reuses these nodes. GunController drives step_sim() each physics
## tick (with the live target list); headless tests drive it directly.

const ZERO: float = 0.0
const ONE: float = 1.0
const EPS_VEL2: float = 0.000001
const UP_PARALLEL_DOT: float = 0.99
## Pre-data fallback visuals (pool nodes created before launch assign data);
## sized from WeaponData defaults so no bare tunables live in logic.
const FALLBACK_TRACER_SIZE: Vector3 = Vector3(0.03, 0.03, 0.9)
const FALLBACK_TRACER_COLOR: Color = Color(1.0, 0.75, 0.25, 1.0)

var data: WeaponData
var active: bool = false
var pos: Vector3 = Vector3.ZERO
var vel: Vector3 = Vector3.ZERO
var prev_pos: Vector3 = Vector3.ZERO
var spawn_pos: Vector3 = Vector3.ZERO
var age_s: float = ZERO
var shooter_id: int = -1
var muzzle_index: int = -1
var hit_registered: bool = false
var hit_target_index: int = -1
var hit_distance_m: float = -ONE
var ground_hit: bool = false

var _mesh_instance: MeshInstance3D

func _ready() -> void:
	_ensure_visual()

func _ensure_visual() -> void:
	if _mesh_instance != null:
		return
	_mesh_instance = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = data.tracer_size_m if data != null else FALLBACK_TRACER_SIZE
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = data.tracer_color if data != null else FALLBACK_TRACER_COLOR
	box.material = mat
	_mesh_instance.mesh = box
	add_child(_mesh_instance)
	visible = false

## (Re)spawn from a physical muzzle. vel = shooter vel + dir * muzzle speed
## (velocity inheritance, SPEC §7.2/§7.3). Safe to call on a pooled node.
func launch(origin: Vector3, dir: Vector3, shooter_vel: Vector3, weapon: WeaponData, p_shooter_id: int = -1, p_muzzle_index: int = -1) -> void:
	data = weapon
	_ensure_visual()
	pos = origin
	prev_pos = origin
	spawn_pos = origin
	vel = BallisticMath.initial_velocity(shooter_vel, dir, weapon)
	age_s = ZERO
	shooter_id = p_shooter_id
	muzzle_index = p_muzzle_index
	hit_registered = false
	hit_target_index = -1
	hit_distance_m = -ONE
	ground_hit = false
	active = true
	_sync_visual()

## One fixed tick of integration (substeps inside). Headless tests drive
## this directly with WeaponData.physics_dt_s — identical to the game path.
## targets: Array of {pos, vel, radius} (world, current). Target motion
## within the tick is linear (pos + vel*dt). Returns true while still
## flying; false when despawned (age, range, play-area exit, ground, hit).
## Hit/ground state stays readable after despawn.
func step_sim(targets: Array = []) -> bool:
	if not active or data == null:
		return false
	prev_pos = pos
	var substeps: int = maxi(data.integration_substeps, 1)
	var sub_dt: float = data.physics_dt_s / float(substeps)
	for s in substeps:
		var step_start_pos: Vector3 = pos
		var result: Array = BallisticMath.integrate_step(pos, vel, sub_dt, data)
		pos = result[0]
		vel = result[1]
		age_s += sub_dt
		# Segment-segment closest approach over this substep vs moving
		# targets, so fast projectiles cannot tunnel through the sphere.
		# Targets are CURRENT positions at tick start (GunController
		# snapshots them per tick); substep segments advance linearly.
		for ti in targets.size():
			var tgt: Dictionary = targets[ti]
			var t_pos: Vector3 = tgt["pos"]
			var t_vel: Vector3 = tgt["vel"]
			var t_rad: float = tgt["radius"]
			var t_seg_a: Vector3 = t_pos + t_vel * (float(s) * sub_dt)
			var t_seg_b: Vector3 = t_pos + t_vel * (float(s + 1) * sub_dt)
			var seg: Array = BallisticMath.segment_segment_closest(
				step_start_pos, pos, t_seg_a, t_seg_b)
			if float(seg[0]) <= t_rad and (hit_distance_m < ZERO or float(seg[0]) < hit_distance_m):
				hit_registered = true
				hit_target_index = ti
				hit_distance_m = float(seg[0])
		if hit_registered:
			active = false
			_sync_visual()
			return false
		if pos.y <= data.ground_y_m:
			ground_hit = true
			active = false
			_sync_visual()
			return false
	if age_s >= data.projectile_lifetime_s:
		active = false
	elif pos.distance_to(spawn_pos) >= data.projectile_max_range_m:
		active = false
	elif not _inside_despawn_volume(pos):
		active = false
	_sync_visual()
	return active

## PlayArea expanded by WeaponData.projectile_despawn_margin_m (SPEC §7.2
## "3 s max or beyond PlayArea+1000"). PlayArea is M2-owned, read-only here.
func _inside_despawn_volume(p: Vector3) -> bool:
	var m: float = data.projectile_despawn_margin_m
	var lim_xz: float = PlayArea.HALF_EXTENT_XZ + m
	return absf(p.x) <= lim_xz and absf(p.z) <= lim_xz and p.y >= data.ground_y_m - m and p.y <= PlayArea.MAX_ALTITUDE + m

func _sync_visual() -> void:
	if _mesh_instance == null:
		return
	visible = active
	if not active:
		return
	if is_inside_tree():
		global_position = pos
		if vel.length_squared() > EPS_VEL2:
			var dir: Vector3 = vel.normalized()
			var up_hint: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) <= UP_PARALLEL_DOT else Vector3.RIGHT
			global_transform.basis = Basis.looking_at(dir, up_hint)
	else:
		position = pos

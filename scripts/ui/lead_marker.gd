class_name LeadMarker
extends Control
## Lead marker (SPEC Rev.3 §7.3, M3-owned): iterative intercept solve with
## relative motion (shooter + target), gravity term and drag_time_factor,
## projected to screen as a minimal WT-style circle (drawn, no textures).
## The math is BallisticMath.solve_intercept — the SAME code path that
## integrates projectiles — so the marker predicts where shots actually go.
##
## ATTACH API FOR M5:
##   var marker := LeadMarker.new()
##   marker.data = load("res://data/weapons/shkas_762.tres")  # WeaponData
##   marker.shooter = flight_model_node    # position_world()/velocity_world
##   marker.camera = camera_3d             # for unproject_position
##   hud.add_child(marker)                 # full-rect Control
##   marker.set_targets([{pos, vel}, ...]) # or register_target_node(node)
##   marker.set_active_target_index(i)     # optional manual override
## Headless tests use the static helpers (solve_for / pick_target /
## smooth_step) without a tree or camera — identical math.

signal target_switched(target_index: int)

const ZERO: float = 0.0
const ONE: float = 1.0
const EPS_LEN2: float = 0.000001
const HALF: float = 0.5
const ARC_SEGMENTS: int = 48

@export var data: WeaponData
@export var shooter: Node3D
@export var camera: Camera3D

var active_target_index: int = -1
var aim_point_world: Vector3 = Vector3.ZERO
var fire_dir: Vector3 = Vector3.ZERO
var time_of_flight_s: float = ZERO
var marker_visible_now: bool = false
var screen_pos: Vector2 = Vector2.ZERO
var hit_flash_timer_s: float = ZERO

var _targets: Array = []
var _target_nodes: Array = []
var _smoothed_screen: Vector2 = Vector2.ZERO
var _has_smoothed: bool = false
var _manual_target: bool = false

func _ready() -> void:
	if data == null:
		data = WeaponData.new()
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func register_target_node(node: Node3D) -> void:
	if node != null and not _target_nodes.has(node):
		_target_nodes.append(node)

func set_targets(targets: Array) -> void:
	_targets = targets.duplicate()

func set_active_target_index(index: int) -> void:
	_manual_target = index >= 0
	active_target_index = index
	_has_smoothed = false

func clear_targets() -> void:
	_targets.clear()
	_target_nodes.clear()
	_manual_target = false
	active_target_index = -1
	marker_visible_now = false
	queue_redraw()

## Flash the marker in the hit color (M5 wires projectile_hit -> here).
## data is guaranteed by _ready/_process lazy init paths; guard anyway.
func flash_hit() -> void:
	if data == null:
		data = WeaponData.new()
	hit_flash_timer_s = data.marker_hit_flash_s
	queue_redraw()

func _process(delta: float) -> void:
	if data == null:
		data = WeaponData.new()
	if hit_flash_timer_s > ZERO:
		hit_flash_timer_s -= delta
	update_marker(delta)
	queue_redraw()

## One marker update: pick target, solve intercept, project, smooth.
## Frame-rate independent: smoothing uses exp(-dt/tau) (SPEC §7.3).
## Snap-on-target-switch: smoothing state resets when the target changes.
func update_marker(delta: float) -> bool:
	var targets: Array = targets_snapshot()
	var ps: Vector3 = shooter_position_world()
	var vs: Vector3 = shooter_velocity_world()
	var fwd: Vector3 = shooter_forward_world()
	var picked: int = pick_target(ps, fwd, targets, data, active_target_index if _manual_target else -2)
	if picked != active_target_index:
		active_target_index = picked
		_has_smoothed = false
		target_switched.emit(picked)
	marker_visible_now = false
	if picked < 0 or picked >= targets.size():
		return false
	var tgt: Dictionary = targets[picked]
	var sol: Dictionary = BallisticMath.solve_intercept(ps, vs, tgt["pos"], tgt["vel"], data)
	if sol.is_empty():
		return false
	aim_point_world = sol["aim_point"]
	fire_dir = sol["dir"]
	time_of_flight_s = sol["time_of_flight"]
	if camera == null or not camera.is_inside_tree():
		# Headless/no-camera: world solution still valid; screen pos unset.
		marker_visible_now = true
		return true
	if camera.is_position_behind(aim_point_world):
		return false
	var sp: Vector2 = camera.unproject_position(aim_point_world)
	screen_pos = smooth_step(_smoothed_screen, sp, delta, data.marker_smooth_tau_s, _has_smoothed)
	_smoothed_screen = screen_pos
	_has_smoothed = true
	marker_visible_now = true
	return true

func _draw() -> void:
	if not marker_visible_now or data == null:
		return
	var col: Color = data.marker_hit_flash_color if hit_flash_timer_s > ZERO else data.marker_color
	var c: Vector2 = screen_pos
	var r: float = data.marker_circle_radius_px
	var w: float = data.marker_line_width_px
	draw_arc(c, r, ZERO, TAU, ARC_SEGMENTS, col, w, true)
	# Four ticks (WT pipper style), drawn lines only — no textures.
	var gap: float = data.marker_tick_gap_px
	var tick_end: float = r + gap + data.marker_tick_length_px
	draw_line(c + Vector2(-tick_end, 0), c + Vector2(-r - gap, 0), col, w, true)
	draw_line(c + Vector2(r + gap, 0), c + Vector2(tick_end, 0), col, w, true)
	draw_line(c + Vector2(0, -tick_end), c + Vector2(0, -r - gap), col, w, true)
	draw_line(c + Vector2(0, r + gap), c + Vector2(0, tick_end), col, w, true)
	draw_circle(c, w * HALF, col)

## --- Static, headless-testable helpers (single math source) ---

## Nearest target inside the nose cone and marker range (SPEC §7.3 step 4:
## nearest AI within 60deg cone of nose and <2500 m). manual_index >= 0
## forces that target (still range-checked). Returns -1 when none.
static func pick_target(ps: Vector3, fwd: Vector3, targets: Array, data: WeaponData, manual_index: int = -2) -> int:
	if manual_index >= 0:
		if manual_index < targets.size():
			var mp: Vector3 = targets[manual_index]["pos"]
			if mp.distance_to(ps) <= data.marker_max_range_m:
				return manual_index
		return -1
	var f: Vector3 = fwd.normalized() if fwd.length_squared() > EPS_LEN2 else Vector3.FORWARD
	var cos_limit: float = cos(data.marker_cone_deg * data.deg_to_rad)
	var best: int = -1
	var best_dist: float = data.marker_max_range_m
	for i in targets.size():
		var tp: Vector3 = targets[i]["pos"]
		var to_t: Vector3 = tp - ps
		var dist: float = to_t.length()
		if dist > data.marker_max_range_m or dist < EPS_LEN2:
			continue
		if to_t.normalized().dot(f) < cos_limit:
			continue
		if dist < best_dist:
			best_dist = dist
			best = i
	return best

## Frame-rate-independent exponential smoothing (snap when !has_prev).
static func smooth_step(prev: Vector2, next: Vector2, dt: float, tau_s: float, has_prev: bool) -> Vector2:
	if not has_prev or tau_s <= ZERO:
		return next
	var a: float = ONE - exp(-maxf(dt, ZERO) / tau_s)
	return prev.lerp(next, a)

## Full solve convenience for tests/M5: {index, dir, aim_point, tof} or {}.
static func solve_for(ps: Vector3, vs: Vector3, fwd: Vector3, targets: Array, data: WeaponData, manual_index: int = -2) -> Dictionary:
	var idx: int = pick_target(ps, fwd, targets, data, manual_index)
	if idx < 0:
		return {}
	var tgt: Dictionary = targets[idx]
	var sol: Dictionary = BallisticMath.solve_intercept(ps, vs, tgt["pos"], tgt["vel"], data)
	if sol.is_empty():
		return {}
	sol["index"] = idx
	return sol

func targets_snapshot() -> Array:
	if not _target_nodes.is_empty():
		var out: Array = []
		for n in _target_nodes:
			if n == null or not is_instance_valid(n):
				continue
			out.append({"pos": _node_position(n), "vel": _node_velocity(n)})
		return out
	return _targets.duplicate()

func shooter_position_world() -> Vector3:
	if shooter != null and shooter.has_method("position_world"):
		return shooter.call("position_world")
	if shooter != null:
		return shooter.global_position
	return Vector3.ZERO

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
	return Vector3.FORWARD

func _node_position(n: Node) -> Vector3:
	if n.has_method("position_world"):
		return n.call("position_world")
	return (n as Node3D).global_position if (n as Node3D).is_inside_tree() else (n as Node3D).position

func _node_velocity(n: Node) -> Vector3:
	if "velocity_world" in n:
		return n.velocity_world
	return Vector3.ZERO

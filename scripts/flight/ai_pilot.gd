class_name AiPilot
extends Node
## Numerical epsilon guard (true constant, not a tunable).
const EPS_SPEED: float = 0.001
## AI pilot framework (SPEC Rev.3 В§9, M2-owned; M5 instantiates 2 instances).
## The only writer of AI ControlInput: PD seek toward seeded waypoints inside
## PlayArea bounds, reusing the mouse-aim chase (mouse_aim_dir = desired,
## mouse_aim_active = true). No combat AI. Safety invariants (Gate G20):
## never exits is_inside(p, AI_MARGIN*0.5), never below 150 m, no NaN, no
## ground hit; overrides toward center/climb are counted and must stay 0.

@export var tuning: FlightTuning
@export var seed_value: int = 42

var waypoint: Vector3 = Vector3.ZERO
var safety_overrides: int = 0
var _rng := RandomNumberGenerator.new()
var _initialized: bool = false

func _ready() -> void:
	_ensure_init()

func _ensure_init() -> void:
	if _initialized:
		return
	if tuning == null:
		tuning = FlightTuning.new()
	_rng.seed = seed_value
	_initialized = true
	_pick_waypoint()

func _pick_waypoint() -> void:
	var lim: float = PlayArea.HALF_EXTENT_XZ - PlayArea.AI_MARGIN
	waypoint = Vector3(
		_rng.randf_range(-lim, lim),
		_rng.randf_range(PlayArea.AI_MIN_ALT, PlayArea.AI_MAX_ALT),
		_rng.randf_range(-lim, lim))

func build_input(model: FlightModel, dt: float) -> ControlInput:
	_ensure_init()
	var inp := ControlInput.new()
	if model == null:
		return inp
	var pos: Vector3 = model.position_world()
	var to_wp: Vector3 = waypoint - pos
	# safety invariants first (SPEC Rev.3 В§9): override toward center/climb
	var margin: float = PlayArea.AI_MARGIN * tuning.ai_safety_margin_factor
	var unsafe: bool = false
	if not PlayArea.is_inside(pos, margin):
		unsafe = true
	if pos.y < tuning.ai_min_altitude_m:
		unsafe = true
	# predictive: descending toward the floor within the lookahead horizon
	var predicted_y: float = pos.y + model.velocity_world.y * tuning.ai_safety_lookahead_s
	if predicted_y < tuning.ai_min_altitude_m:
		unsafe = true
	if unsafe:
		safety_overrides += 1
		var safe_target: Vector3 = Vector3(0.0, clampf(pos.y + tuning.ai_safety_climb_m, tuning.ai_min_altitude_m, PlayArea.AI_MAX_ALT), 0.0)
		var to_safe: Vector3 = safe_target - pos
		if to_safe.length_squared() > EPS_SPEED:
			inp.mouse_aim_dir = to_safe.normalized()
		else:
			inp.mouse_aim_dir = Vector3.UP
	else:
		if to_wp.length() < tuning.ai_waypoint_reached_m:
			_pick_waypoint()
			to_wp = waypoint - pos
		if to_wp.length_squared() > EPS_SPEED:
			inp.mouse_aim_dir = to_wp.normalized()
		else:
			inp.mouse_aim_dir = model.forward_world()
	inp.mouse_aim_active = true
	inp.throttle = tuning.ai_throttle
	inp.wep = false
	inp.fire = false
	inp.flap_cycle_pressed = false
	inp.gear_toggle_pressed = false
	# gear up after spawn climb-out (SPEC Rev.3 В§9): toggle once above limit-safe speed/alt
	if model.gear_state == FlightModel.GearState.DOWN and pos.y > PlayArea.AI_MIN_ALT:
		inp.gear_toggle_pressed = true
	# bank limit 35deg is enforced inside FlightModel mouse-aim bank clamp
	# (tuning.mouse_aim_bank_max_rad); AI additionally caps yaw demand via dir.
	return inp


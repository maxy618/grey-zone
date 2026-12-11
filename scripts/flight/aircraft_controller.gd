class_name AircraftController
extends Node3D
## Numerical epsilon guard (true constant, not a tunable).
const EPS_LEN2: float = 0.000001
## Integration owner (SPEC Rev.3 В§4): plain Node3D + manual velocity via
## FlightModel. Builds ControlInput from devices (player) or from an
## AiPilot (AI), then steps the model at the fixed physics tick. FlightModel
## never reads Input; only this controller (player builder) and AiPilot
## construct ControlInput. Brakes (B) are controller-internal ground decel.

@export var data: AircraftData
@export var tuning: FlightTuning
@export var model_path: NodePath
@export var use_player_input: bool = true
@export var ai_pilot: Node

var model: FlightModel
var current_input: ControlInput
var _throttle: float = 0.0

func _ready() -> void:
	if data == null:
		data = AircraftData.new()
	if tuning == null:
		tuning = FlightTuning.new()
	model = get_node_or_null(model_path) as FlightModel
	if model == null:
		if has_node("FlightModel"):
			model = get_node("FlightModel") as FlightModel
	if model != null:
		model.data = data
		model.tuning = tuning
	current_input = ControlInput.new()
	_throttle = 0.0

func set_throttle_wheel(notches: float) -> void:
	_throttle = clampf(_throttle + notches * tuning.throttle_wheel_step, 0.0, 1.0)

func get_throttle() -> float:
	return _throttle

func build_player_input(camera: Camera3D = null) -> ControlInput:
	var inp := ControlInput.new()
	var pitch_key: float = 0.0
	if Input.is_action_pressed("pitch_up"):
		pitch_key = 1.0
	elif Input.is_action_pressed("pitch_down"):
		pitch_key = -1.0
	if data != null and data.invert_pitch:
		inp.pitch = pitch_key
	else:
		inp.pitch = -pitch_key
	if Input.is_action_pressed("roll_left"):
		inp.roll = -1.0
	elif Input.is_action_pressed("roll_right"):
		inp.roll = 1.0
	if Input.is_action_pressed("yaw_left"):
		inp.yaw = -1.0
	elif Input.is_action_pressed("yaw_right"):
		inp.yaw = 1.0
	inp.throttle = _throttle
	inp.wep = Input.is_action_pressed("wep")
	inp.fire = Input.is_action_pressed("fire")
	inp.flap_cycle_pressed = Input.is_action_just_pressed("flaps")
	inp.gear_toggle_pressed = Input.is_action_just_pressed("gear")
	var freelook: bool = Input.is_action_pressed("freelook")
	inp.mouse_aim_active = not freelook
	if model != null:
		if camera != null:
			inp.mouse_aim_dir = compute_mouse_aim_dir(camera, model.global_position)
		else:
			inp.mouse_aim_dir = model.forward_world()
	return inp

## Camera-direction reticle seam (SPEC Rev.3 В§5, M5 consumes): world-space
## desired direction from the camera ray through the mouse position,
## target point at tuning.mouse_aim_target_distance_m from the aircraft.
func compute_mouse_aim_dir(camera: Camera3D, aircraft_pos: Vector3) -> Vector3:
	if camera == null:
		return Vector3.FORWARD
	var mouse_pos: Vector2 = camera.get_viewport().get_mouse_position()
	var from: Vector3 = camera.project_ray_origin(mouse_pos)
	var dir: Vector3 = camera.project_ray_normal(mouse_pos)
	var target: Vector3 = from + dir * tuning.mouse_aim_target_distance_m
	var aim: Vector3 = target - aircraft_pos
	if aim.length_squared() < EPS_LEN2:
		return Vector3.FORWARD
	return aim.normalized()

func _physics_process(dt: float) -> void:
	if model == null:
		return
	if use_player_input:
		current_input = build_player_input()
	else:
		if ai_pilot != null and ai_pilot.has_method("build_input"):
			current_input = ai_pilot.call("build_input", model, dt)
		else:
			current_input = ControlInput.new()
	if model.on_ground:
		model.braking = Input.is_action_pressed("brakes") if use_player_input else false
	model.step(current_input, dt)


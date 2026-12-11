class_name PlayerInputBuilder
extends RefCounted
## Numerical epsilon guard (true constant, not a tunable).
const EPS_LEN2: float = 0.000001
## Player device-input builder (SPEC Rev.3 В§5). M5 registers the InputMap
## actions (pitch_up/pitch_down/roll_left/roll_right/yaw_left/yaw_right/wep/
## fire/freelook/flaps/gear/brakes/throttle_wheel_up/throttle_wheel_down);
## this builder converts devices into ControlInput and owns wheel-throttle
## accumulation (0..1, persists). Device input never enters FlightModel.
## The project.godot scaffold (M2) registers the same actions so headless
## tests and the QA tool run without M5; M5 owns the final registration.

var throttle: float = 0.0
var tuning: FlightTuning

func _init(t: FlightTuning = null) -> void:
	tuning = t if t != null else FlightTuning.new()

func apply_wheel(notches: float) -> float:
	throttle = clampf(throttle + notches * tuning.throttle_wheel_step, 0.0, 1.0)
	return throttle

func build(data: AircraftData, camera: Camera3D, aircraft_pos: Vector3, aircraft_forward: Vector3) -> ControlInput:
	var inp := ControlInput.new()
	var pitch_key: float = 0.0
	if Input.is_action_pressed("pitch_up"):
		pitch_key = 1.0
	elif Input.is_action_pressed("pitch_down"):
		pitch_key = -1.0
	# WT default invert_pitch=true: W (pitch_up) = nose-up demand (SPEC Rev.3 В§5).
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
	# wheel accumulation (SPEC Rev.3 В§5): +/-0.05 per notch, controller-owned.
	if Input.is_action_just_pressed("throttle_wheel_up"):
		apply_wheel(1.0)
	if Input.is_action_just_pressed("throttle_wheel_down"):
		apply_wheel(-1.0)
	inp.throttle = throttle
	inp.wep = Input.is_action_pressed("wep")
	inp.fire = Input.is_action_pressed("fire")
	inp.flap_cycle_pressed = Input.is_action_just_pressed("flaps")
	inp.gear_toggle_pressed = Input.is_action_just_pressed("gear")
	var freelook: bool = Input.is_action_pressed("freelook")
	inp.mouse_aim_active = not freelook
	if camera != null:
		inp.mouse_aim_dir = compute_aim_dir(camera, aircraft_pos)
	else:
		inp.mouse_aim_dir = aircraft_forward
	return inp

## Camera-direction reticle seam (SPEC Rev.3 В§5): ray through mouse position,
## target point at tuning.mouse_aim_target_distance_m from the aircraft.
func compute_aim_dir(camera: Camera3D, aircraft_pos: Vector3) -> Vector3:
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


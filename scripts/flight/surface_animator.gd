class_name SurfaceAnimator
extends Node3D
## Numerical epsilon guard (true constant, not a tunable).
const EPS_TAU: float = 0.001
## Godot-side surface animation (SPEC Rev.3 В§6.2/В§6.3). Finds pivots by name
## under the imported glb instance; missing pivot = push_error (Gate G6),
## never silent skip. Drives rotations per В§6.2 from ControlInput + model
## state each physics frame. Max deflections from FlightTuning + AircraftData
## flap degrees. Flutter adds deflection noise (binding revision В§4.5);
## separated surfaces are detached (hidden) permanently in this scope.

@export var model_root: NodePath
@export var tuning: FlightTuning

var _prop: Node3D
var _flap_l: Node3D
var _flap_r: Node3D
var _ail_l: Node3D
var _ail_r: Node3D
var _elevator: Node3D
var _rudder: Node3D
var _gear_l: Node3D
var _gear_r: Node3D
var _gear_tail: Node3D

var _pitch_smooth: float = 0.0
var _roll_smooth: float = 0.0
var _yaw_smooth: float = 0.0
var _flap_smooth_deg: float = 0.0
var _prop_angle: float = 0.0
var _time_s: float = 0.0

const DEG_TO_RAD: float = 0.0174532925
const TWO_PI: float = 6.28318530718

func _ready() -> void:
	if tuning == null:
		tuning = FlightTuning.new()
	var root: Node = get_node_or_null(model_root)
	if root == null:
		root = self
	_prop = _find_pivot(root, "Prop")
	_flap_l = _find_pivot(root, "FlapL")
	_flap_r = _find_pivot(root, "FlapR")
	_ail_l = _find_pivot(root, "AileronL")
	_ail_r = _find_pivot(root, "AileronR")
	_elevator = _find_pivot(root, "Elevator")
	_rudder = _find_pivot(root, "Rudder")
	_gear_l = _find_pivot(root, "GearL")
	_gear_r = _find_pivot(root, "GearR")
	_gear_tail = _find_pivot(root, "GearTail")

func _find_pivot(root: Node, pivot_name: String) -> Node3D:
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.name == pivot_name:
			return n as Node3D
		for c in n.get_children():
			stack.append(c)
	push_error("SurfaceAnimator: missing pivot '" + pivot_name + "' under " + str(root) + " (SPEC Rev.3 В§6.3 / Gate G6)")
	return null

func animate(demands: Dictionary, dt: float) -> void:
	_time_s += dt
	var k: float = 1.0 - exp(-dt / maxf(tuning.surface_smooth_tau_s, EPS_TAU))
	# hinge limits (binding note 3): demands clamped to [-1,1] and deflections
	# clamped to named max degrees вЂ” no over-rotation into interpenetration.
	_pitch_smooth += (clampf(float(demands.get("pitch", 0.0)), -1.0, 1.0) - _pitch_smooth) * k
	_roll_smooth += (clampf(float(demands.get("roll", 0.0)), -1.0, 1.0) - _roll_smooth) * k
	_yaw_smooth += (clampf(float(demands.get("yaw", 0.0)), -1.0, 1.0) - _yaw_smooth) * k
	_flap_smooth_deg += (clampf(float(demands.get("flap_deg", 0.0)), 0.0, tuning.flap_max_deg) - _flap_smooth_deg) * k
	var flutter: float = float(demands.get("flutter_strength", 0.0))
	var separated: bool = bool(demands.get("surface_separated", false))
	var shake: float = 0.0
	if flutter > 0.0:
		shake = sin(_time_s * tuning.prop_max_rev_s * TWO_PI) * flutter * tuning.flutter_shake_amplitude
	var ail_max: float = tuning.aileron_max_deg * DEG_TO_RAD
	var el_max: float = tuning.elevator_max_deg * DEG_TO_RAD
	var rud_max: float = tuning.rudder_max_deg * DEG_TO_RAD
	var ail_defl: float = clampf(_roll_smooth, -1.0, 1.0) * ail_max
	var el_defl: float = clampf(_pitch_smooth, -1.0, 1.0) * el_max
	var rud_defl: float = clampf(_yaw_smooth, -1.0, 1.0) * rud_max
	if _ail_l != null:
		_ail_l.rotation.x = (-_roll_smooth * ail_max + shake * DEG_TO_RAD * tuning.flutter_shake_deg_scale) if not separated else _ail_l.rotation.x
		_ail_l.visible = not separated
	if _ail_r != null:
		_ail_r.rotation.x = (_roll_smooth * ail_max - shake * DEG_TO_RAD * tuning.flutter_shake_deg_scale) if not separated else _ail_r.rotation.x
		_ail_r.visible = not separated
	if _elevator != null:
		_elevator.rotation.x = (_pitch_smooth * el_max + shake * DEG_TO_RAD * tuning.flutter_shake_deg_scale) if not separated else _elevator.rotation.x
		_elevator.visible = not separated
	if _rudder != null:
		_rudder.rotation.y = (_yaw_smooth * rud_max + shake * DEG_TO_RAD * tuning.flutter_shake_deg_scale) if not separated else _rudder.rotation.y
		_rudder.visible = not separated
	var flap_rad: float = _flap_smooth_deg * DEG_TO_RAD
	if _flap_l != null:
		_flap_l.rotation.x = flap_rad
		_flap_l.visible = not separated
	if _flap_r != null:
		_flap_r.rotation.x = flap_rad
		_flap_r.visible = not separated
	# prop spin about local Z (Godot longitudinal axis, SPEC Rev.3 В§6.2)
	var throttle: float = clampf(float(demands.get("throttle", 0.0)), 0.0, 1.0)
	var rev_s: float = lerpf(tuning.prop_idle_rev_s, tuning.prop_max_rev_s, throttle)
	_prop_angle += rev_s * TWO_PI * dt
	if _prop != null:
		_prop.rotation.z = _prop_angle
	# gear: GearL +90 / GearR -90 retract (SPEC Rev.3 В§6.2); tailwheel static.
	var gear_down: bool = bool(demands.get("gear_down", true))
	var gear_target: float = 0.0 if gear_down else tuning.gear_retract_deg * DEG_TO_RAD
	if _gear_l != null:
		_gear_l.rotation.z = lerpf(_gear_l.rotation.z, gear_target, k)
	if _gear_r != null:
		_gear_r.rotation.z = lerpf(_gear_r.rotation.z, -gear_target, k)
	# GearTail is fixed (no animation, SPEC Rev.3 В§6.2).


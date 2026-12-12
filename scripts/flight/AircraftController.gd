class_name AircraftController
extends Node3D
## Root of Aircraft.tscn. Owns: the FlightModel child (physics), the GLB
## visual pivots (found by name under VisualRoot), and the public contract
## used by every other worker:
##   - export var data: AircraftData
##   - var command: FlightCommand (set by the owner: InputRouter for the
##     player, TargetPilot for AI targets; read-only here)
##   - get_state() -> Dictionary (velocity, ias_kmh, mach, altitude_m,
##     g_force, aoa_deg, throttle, wep_active, engine_temp, flaps_state,
##     gear_down, speed_ms)
##   - signals damaged(component, amount), destroyed
##   - get_muzzle_transforms() -> {name: {pos, dir}} for the weapons worker
##
## Axis rule (coordinator): the GLB importer puts the nose on +Z; the
## VisualRoot node in Aircraft.tscn is rotated 180 deg about Y, so in
## aircraft space forward = -Z (Godot standard) and left/right mirror.
## Muzzle fire direction is ALWAYS the aircraft forward (-basis.z), never
## the GLB muzzle nodes' local -Z (which points down in the raw import).
##
## Visual pivot signs (after the Y-180 visual root, local rotations):
##   Prop: rotation.z spins about the longitudinal axis.
##   FlapL/R: rotation.x = +flap_rad (trailing edge down).
##   Elevator: rotation.x = -pitch * max (nose-up demand = TE up).
##   AileronL/R: roll right -> L up (+x rot), R down (-x rot).
##   Rudder: rotation.y = -yaw * max (yaw right = TE right).
##   GearL/R: rotation.z retracts inward (+90 L / -90 R in GLB space,
##   mirrored here after Y-180: L -90, R +90 times gear_up_amount).

signal damaged(component: String, amount: float)
signal destroyed

const DEG_TO_RAD: float = 0.0174532925
const TWO_PI: float = 6.28318530718
const EPS_TAU: float = 0.001
## Engine temp display mapping: normalized heat 0..1 -> degC (cruise ~85,
## redline ~120). Display only; physics uses the normalized value.
const TEMP_CRUISE_C: float = 85.0
const TEMP_SPAN_C: float = 60.0

@export var data: AircraftData
## Owner sets this every frame (InputRouter / TargetPilot). FlightModel
## only reads it; the controller forwards it unchanged.
var command: FlightCommand
## Brakes (owner convention: set true while braking on the ground).
var braking: bool = false
## Set false to step the model manually (headless tests).
var auto_step_in_physics: bool = true

var model: FlightModel
var weapon_data: WeaponData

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
var _visual_root: Node3D

var _pitch_smooth: float = 0.0
var _roll_smooth: float = 0.0
var _yaw_smooth: float = 0.0
var _prop_angle: float = 0.0
var _time_s: float = 0.0
var _destroyed_emitted: bool = false

func _ready() -> void:
	if data == null:
		data = AircraftData.new()
	model = get_node_or_null("FlightModel") as FlightModel
	if model == null:
		model = FlightModel.new()
		model.name = "FlightModel"
		add_child(model)
	model.data = data
	model.set_physics_process(false)
	model.command = command
	if not model.damaged.is_connected(_on_model_damaged):
		model.damaged.connect(_on_model_damaged)
	_visual_root = get_node_or_null("FlightModel/VisualRoot") as Node3D
	if _visual_root == null:
		_visual_root = get_node_or_null("VisualRoot") as Node3D
	_find_pivots()
	# DamageModel (weapons worker) may exist as a sibling; forward its
	# damaged signals if it exposes them (optional, guarded). It lives
	# under WeaponsRig since the weapons integration, so search
	# recursively instead of direct-child only.
	var dm: Node = find_child("DamageModel", true, false)
	if dm != null and dm.has_signal("damaged"):
		dm.connect("damaged", _on_damage_model_damaged)
	if dm != null and dm.has_signal("destroyed"):
		dm.connect("destroyed", _on_damage_model_destroyed)

func _physics_process(dt: float) -> void:
	if model == null:
		return
	model.command = command
	model.braking = braking
	_time_s += dt
	if auto_step_in_physics:
		model.step(command, dt)
	_sync_root_transform()
	_update_visuals(dt)

## Manual single step (tests / owners that drive physics themselves).
func step_physics(dt: float) -> void:
	if model == null:
		return
	model.command = command
	model.braking = braking
	model.step(command, dt)
	_sync_root_transform()
	_update_visuals(dt)

## The Aircraft root must follow the model: consumers (TargetPilot,
## ChaseCamera, HUD) read the ROOT global_position/basis, while the
## FlightModel child owns the simulated state. Copy model state to the
## root every tick (integration fix, verifier #32).
func _sync_root_transform() -> void:
	if model == null:
		return
	global_transform = Transform3D(model.basis_xform(), model.position_world())

func get_state() -> Dictionary:
	if model == null:
		return {
			"velocity": Vector3.ZERO, "ias_kmh": 0.0, "mach": 0.0,
			"altitude_m": 0.0, "g_force": 1.0, "aoa_deg": 0.0,
			"throttle": 0.0, "wep_active": false, "engine_temp": 0.0,
			"flaps_state": 0, "gear_down": true, "speed_ms": 0.0,
			"fuel_l": 0.0, "fuel_empty": true,
		}
	var throttle: float = 0.0
	if command != null:
		throttle = clampf(command.throttle, 0.0, 1.0)
	return {
		"velocity": model.velocity_world,
		"ias_kmh": model.ias_kmh,
		"mach": model.mach,
		"altitude_m": maxf(model.position_world().y, 0.0),
		"g_force": model.load_factor_g,
		"aoa_deg": rad_to_deg(model.aoa_rad),
		"throttle": throttle,
		"wep_active": model.wep_active,
		"engine_temp": TEMP_CRUISE_C + model.heat * TEMP_SPAN_C,
		"flaps_state": model.flap_state,
		"gear_down": model.gear_down,
		"speed_ms": model.velocity_world.length(),
		"ammo": _ammo_remaining(),
		"on_ground": model.on_ground,
		"fuel_l": model.fuel_l,
		"fuel_empty": model.fuel_empty,
	}

## Ammunition remaining from WeaponSystem (weapons worker), -1 if absent.
## HUD reads get_state()["ammo"] first (coordinator #43/#44).
func _ammo_remaining() -> int:
	var ws: Node = find_child("WeaponSystem", true, false)
	if ws == null:
		return -1
	if ws.has_method("get_ammo_remaining"):
		return int(ws.call("get_ammo_remaining"))
	if ws.has_method("get_ammo"):
		return int(ws.call("get_ammo"))
	var v: Variant = ws.get("ammo_remaining")
	if v != null:
		return int(v)
	return -1

## World muzzle transforms for WeaponSystem: positions from the GLB muzzle
## nodes (after the Y-180 visual root), direction = aircraft forward.
## Falls back to WeaponData local offsets when nodes are missing.
func get_muzzle_transforms() -> Dictionary:
	var out: Dictionary = {}
	var fwd: Vector3 = Vector3.FORWARD
	if model != null:
		fwd = model.forward_world()
	var names: Array = ["MuzzleCowlL", "MuzzleCowlR", "MuzzleWingL", "MuzzleWingR"]
	for i in range(names.size()):
		var key: String = names[i]
		var node: Node3D = _find_node_by_name(key) as Node3D
		if node != null:
			out[key] = {"pos": node.global_position, "dir": fwd}
		else:
			var off: Vector3 = Vector3.ZERO
			if weapon_data != null:
				off = weapon_data.muzzle_offset_for(i)
			elif data != null:
				pass
			var origin: Vector3 = global_position
			var basis: Basis = global_transform.basis
			if model != null:
				origin = model.position_world()
				basis = model.global_transform.basis
			out[key] = {"pos": origin + basis * off, "dir": fwd}
	return out

func _find_pivots() -> void:
	var root: Node = _visual_root if _visual_root != null else self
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
	var found: Node = _find_node_by_name(pivot_name)
	if found == null:
		push_warning("AircraftController: pivot '" + pivot_name + "' not found under visual root")
		return null
	return found as Node3D

func _find_node_by_name(node_name: String) -> Node:
	var stack: Array = []
	if _visual_root != null:
		stack.append(_visual_root)
	else:
		stack.append(self)
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.name == node_name and n is Node3D:
			# Skip VehicleWheel3D impostors sharing the gear names.
			if n is VehicleWheel3D:
				continue
			return n
		for c in n.get_children():
			stack.append(c)
	return null

func _update_visuals(dt: float) -> void:
	if model == null or data == null:
		return
	var k: float = 1.0 - exp(-dt / maxf(data.surface_smooth_tau_s, EPS_TAU))
	_pitch_smooth += (model.surface_pitch - _pitch_smooth) * k
	_roll_smooth += (model.surface_roll - _roll_smooth) * k
	_yaw_smooth += (model.surface_yaw - _yaw_smooth) * k
	var flutter: float = model.flutter_strength
	var shake: float = 0.0
	if flutter > 0.0:
		shake = sin(_time_s * data.prop_max_rev_s * TWO_PI) * flutter * data.flutter_shake_amplitude * data.flutter_shake_deg_scale * DEG_TO_RAD
	var ail_max: float = data.aileron_max_deg * DEG_TO_RAD
	var el_max: float = data.elevator_max_deg * DEG_TO_RAD
	var rud_max: float = data.rudder_max_deg * DEG_TO_RAD
	if _ail_l != null:
		_ail_l.rotation.x = _roll_smooth * ail_max + shake
	if _ail_r != null:
		_ail_r.rotation.x = -_roll_smooth * ail_max - shake
	if _elevator != null:
		_elevator.rotation.x = -_pitch_smooth * el_max + shake
	if _rudder != null:
		_rudder.rotation.y = -_yaw_smooth * rud_max
	var flap_rad: float = model.flap_deg_current * DEG_TO_RAD
	if _flap_l != null:
		_flap_l.rotation.x = flap_rad
	if _flap_r != null:
		_flap_r.rotation.x = flap_rad
	# Prop spin about the longitudinal axis (local Z of the pivot).
	_prop_angle += model.prop_rev_s * TWO_PI * dt
	if _prop != null:
		_prop.rotation.z = _prop_angle
	# Gear retracts inward when gear is up (transit 0=down, 1=up travel done
	# is stored as gear_transit 0=up..1=down in the model; invert here).
	var gear_up_amount: float = 1.0 - model.gear_transit
	if _gear_l != null:
		_gear_l.rotation.z = -gear_up_amount * (PI * 0.5)
	if _gear_r != null:
		_gear_r.rotation.z = gear_up_amount * (PI * 0.5)
	# GearTail is fixed on the Type 24 (static pivot, never animated).

func _on_damage_model_damaged(component: String, amount: float) -> void:
	damaged.emit(component, amount)

func _on_damage_model_destroyed() -> void:
	_emit_destroyed()

func _emit_destroyed() -> void:
	if not _destroyed_emitted:
		_destroyed_emitted = true
		destroyed.emit()

## Called by FlightModel damage path via connection in _ready (model emits
## its own `damaged`; the controller re-emits so owners listen in one place).
func _on_model_damaged(component: String, amount: float) -> void:
	damaged.emit(component, amount)

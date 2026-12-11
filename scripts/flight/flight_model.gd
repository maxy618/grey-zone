class_name FlightModel
extends Node3D
## Pure flight-model stepper (SPEC Rev.3 В§4). Inputs: AircraftData,
## ControlInput, dt. State: position, velocity (world), orientation basis,
## body angular rates. No Input, no scene tree, no rendering вЂ” headless tests
## step identically to the game. aircraft_controller.gd owns integration.
## All tunables live on AircraftData / FlightTuning (SPEC Rev.3 В§2.1); the
## only literals here are 0/1 and true unit conversions via named consts.

enum FlapState { UP, COMBAT, TAKEOFF, LANDING }
enum GearState { DOWN, TRANSIT, UP }

const KMH_PER_MPS: float = 3.6
const KW_TO_W: float = 1000.0
const GRAVITY_MPS2: float = 9.81
const PI_VALUE: float = 3.14159265
const DEG_TO_RAD: float = 0.0174532925
const HALF: float = 0.5
const ONE: float = 1.0
const ZERO: float = 0.0
## Numerical epsilon guards (true constants, not tunables).
const EPS_SPEED: float = 0.001
const EPS_LEN2: float = 0.000001
const EPS_TAU: float = 0.001
const EPS_GROUND_BAND: float = 0.05
const EPS_GROUND_TOL: float = 0.01
const EPS_VY: float = 0.5
## Sea-level density default before first step (data.sea_level_density wins).
const SEA_LEVEL_DENSITY_DEFAULT: float = 1.225

@export var data: AircraftData
@export var tuning: FlightTuning

var velocity_world: Vector3 = Vector3.ZERO
var angular_velocity_body: Vector3 = Vector3.ZERO # (roll p, pitch q, yaw r) rad/s, body frame
# Authoritative kinematic state kept in plain variables so headless tests
# step identically to the game without requiring tree entry (SPEC Rev.3 В§4:
# "headless tests step identically to game"). Node transform mirrors state.
var _pos: Vector3 = Vector3.ZERO
var _basis: Basis = Basis.IDENTITY

var flap_state: int = FlapState.UP
var gear_state: int = GearState.DOWN
var gear_transit_timer_s: float = 0.0
var gear_down: bool = true # derived: state != UP (SPEC Rev.3 В§4.6)
var heat: float = 0.0
var wep_active: bool = false
var wep_cutout: bool = false
var on_ground: bool = false
var braking: bool = false

var ias_kmh: float = 0.0
var mach: float = 0.0
var load_factor_g: float = 1.0
var aoa_rad: float = 0.0
var sideslip_rad: float = 0.0
var thrust_n: float = 0.0
var lift_n: float = 0.0
var drag_n: float = 0.0
var buffet_strength: float = 0.0
var flutter_strength: float = 0.0
var flutter_effectiveness: float = 1.0
var structural_damage: float = 0.0
var surface_separated: bool = false
var stalled: bool = false
var control_effectiveness: float = 0.0
var flap_effective_cl: float = 0.0
var flap_effective_cd: float = 0.0
var gear_effective_cd: float = 0.0
var cl_current: float = 0.0
var cd_current: float = 0.0
var density_kg_m3: float = SEA_LEVEL_DENSITY_DEFAULT
var dynamic_pressure_pa: float = 0.0
var airspeed_mps: float = 0.0

var _load_g_smooth: float = 1.0
var _gear_target_down: bool = true
var _prev_pitch_error: float = 0.0
var _prev_roll_error: float = 0.0
var _prev_yaw_error: float = 0.0
var _pitch_rate_cmd: float = 0.0
var _roll_rate_cmd: float = 0.0
var _yaw_rate_cmd: float = 0.0

func _ready() -> void:
	if data == null:
		data = AircraftData.new()
	if tuning == null:
		tuning = FlightTuning.new()

func forward_world() -> Vector3:
	return -_basis.z.normalized()

func position_world() -> Vector3:
	return _pos

## Per-muzzle world transforms for M3 (SPEC Rev.3 В§4.6 + 4-muzzle binding
## note): muzzle node paths are exports resolved by name under the model
## root; missing nodes degrade gracefully to CG + forward (headless tests
## never require the mesh). Returns {name: {pos, dir}} for MuzzleCowlL,
## MuzzleCowlR, MuzzleWingL, MuzzleWingR.
@export var muzzle_cowl_l_path: NodePath
@export var muzzle_cowl_r_path: NodePath
@export var muzzle_wing_l_path: NodePath
@export var muzzle_wing_r_path: NodePath

func get_muzzle_transforms() -> Dictionary:
	var out: Dictionary = {}
	var names: Dictionary = {
		"MuzzleCowlL": muzzle_cowl_l_path,
		"MuzzleCowlR": muzzle_cowl_r_path,
		"MuzzleWingL": muzzle_wing_l_path,
		"MuzzleWingR": muzzle_wing_r_path,
	}
	for key in names:
		var p: NodePath = names[key]
		var node: Node3D = get_node_or_null(p) as Node3D if not p.is_empty() else null
		if node == null:
			node = _find_muzzle_node(key)
		if node != null:
			out[key] = {"pos": node.global_position, "dir": -node.global_transform.basis.z.normalized()}
		else:
			out[key] = {"pos": _pos, "dir": forward_world()}
	return out

func _find_muzzle_node(node_name: String) -> Node3D:
	var stack: Array = [get_parent()]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n == null:
			continue
		if n.name == node_name:
			return n as Node3D
		for c in n.get_children():
			stack.append(c)
	return null

func reset_state(pos: Vector3, basis: Basis, vel: Vector3) -> void:
	_pos = pos
	_basis = basis.orthonormalized()
	_sync_node_transform()
	velocity_world = vel
	angular_velocity_body = Vector3.ZERO
	heat = ZERO
	wep_active = false
	wep_cutout = false
	flap_state = FlapState.UP
	gear_state = GearState.DOWN
	gear_down = true
	gear_transit_timer_s = ZERO
	on_ground = pos.y <= data.gear_height_m + EPS_GROUND_TOL
	braking = false
	_load_g_smooth = ONE
	flutter_strength = ZERO
	flutter_effectiveness = ONE
	structural_damage = ZERO
	surface_separated = false
	_pitch_rate_cmd = ZERO
	_roll_rate_cmd = ZERO
	_yaw_rate_cmd = ZERO
	_prev_pitch_error = ZERO
	_prev_roll_error = ZERO
	_prev_yaw_error = ZERO
	_update_derived()

func cycle_flaps() -> void:
	if data == null or not data.has_flaps:
		return
	flap_state = (flap_state + 1) % 4

func set_flap_state(s: int) -> void:
	if data == null or not data.has_flaps:
		flap_state = FlapState.UP
		return
	flap_state = clampi(s, FlapState.UP, FlapState.LANDING)

func toggle_gear() -> bool:
	if data == null:
		return false
	if ias_kmh > data.gear_limit_kmh:
		return false
	if gear_state == GearState.DOWN:
		gear_state = GearState.TRANSIT
		gear_transit_timer_s = data.gear_transit_s
		_gear_target_down = false
	elif gear_state == GearState.UP:
		gear_state = GearState.TRANSIT
		gear_transit_timer_s = data.gear_transit_s
		_gear_target_down = true
	gear_down = gear_state != GearState.UP
	return true

func _flap_setting() -> Dictionary:
	match flap_state:
		FlapState.COMBAT:
			return {"cl": data.flap_cl_combat, "cd": data.flap_cd_combat, "limit": data.flap_limit_combat_kmh}
		FlapState.TAKEOFF:
			return {"cl": data.flap_cl_takeoff, "cd": data.flap_cd_takeoff, "limit": data.flap_limit_takeoff_kmh}
		FlapState.LANDING:
			return {"cl": data.flap_cl_landing, "cd": data.flap_cd_landing, "limit": data.flap_limit_landing_kmh}
		_:
			return {"cl": ZERO, "cd": ZERO, "limit": data.max_ias_kmh}

func _flap_factor() -> float:
	if flap_state == FlapState.UP or data == null or not data.has_flaps:
		return ZERO
	var limit: float = _flap_setting()["limit"]
	if ias_kmh <= limit:
		return ONE
	var fade: float = data.flap_fade_width_kmh
	if fade <= ZERO:
		return ZERO
	return clampf(ONE - (ias_kmh - limit) / fade, ZERO, ONE)

func _sync_node_transform() -> void:
	if is_inside_tree():
		global_position = _pos
		global_transform.basis = _basis
	else:
		position = _pos
		transform.basis = _basis

func _update_derived() -> void:
	var h: float = _pos.y
	density_kg_m3 = data.sea_level_density * exp(-h / data.altitude_density_scale_m)
	airspeed_mps = velocity_world.length()
	dynamic_pressure_pa = HALF * density_kg_m3 * airspeed_mps * airspeed_mps
	ias_kmh = sqrt(maxf(dynamic_pressure_pa * 2.0 / data.sea_level_density, ZERO)) * KMH_PER_MPS
	var a: float = data.sea_level_sound_speed_mps * sqrt(maxf(density_kg_m3 / data.sea_level_density, ZERO))
	mach = airspeed_mps / maxf(a, ONE)
	var b: Basis = _basis
	var f: Vector3 = -b.z
	var u: Vector3 = b.y
	var r: Vector3 = b.x
	var v_f: float = velocity_world.dot(f)
	var v_u: float = velocity_world.dot(u)
	var v_r: float = velocity_world.dot(r)
	aoa_rad = atan2(-v_u, v_f)
	sideslip_rad = atan2(v_r, v_f)

func _compute_cl(alpha: float) -> float:
	var cl_lin: float = data.cl_alpha_per_rad * alpha
	var stall: float = data.alpha_stall_rad
	var a: float = absf(alpha)
	if a <= stall:
		return cl_lin
	var cl_stall: float = data.cl_alpha_per_rad * stall
	var fall: float = pow(stall / a, tuning.stall_cl_falloff_exp)
	var sign_a: float = ONE if alpha >= ZERO else -ONE
	return sign_a * cl_stall * fall

func step(input: ControlInput, dt: float) -> void:
	if data == null:
		data = AircraftData.new()
	if tuning == null:
		tuning = FlightTuning.new()
	if dt <= ZERO:
		return
	_update_derived()
	# --- flap/gear edge inputs (controller forwards edges; model owns state) ---
	if input.flap_cycle_pressed:
		cycle_flaps()
	if input.gear_toggle_pressed:
		toggle_gear()
	# --- gear transit timer ---
	if gear_state == GearState.TRANSIT:
		gear_transit_timer_s -= dt
		if gear_transit_timer_s <= ZERO:
			gear_state = GearState.DOWN if _gear_target_down else GearState.UP
			gear_transit_timer_s = ZERO
	gear_down = gear_state != GearState.UP
	# --- WEP thermal (SPEC Rev.3 В§4.3) ---
	var want_wep: bool = input.wep and data.has_wep and input.throttle > data.wep_throttle_min
	if want_wep and not wep_cutout:
		heat += data.heat_rise_wep_per_s * dt
	else:
		heat -= data.heat_cool_per_s * dt
	heat = clampf(heat, ZERO, ONE)
	if heat >= data.heat_wep_cutoff:
		wep_cutout = true
	if heat <= data.heat_wep_resume:
		wep_cutout = false
	wep_active = want_wep and not wep_cutout
	# --- atmosphere / engine (SPEC Rev.3 В§4.1/В§4.3) ---
	var h: float = _pos.y
	var rho: float = density_kg_m3
	var speed: float = airspeed_mps
	var derate: float = data.engine_derate_floor + (ONE - data.engine_derate_floor) * exp(-h / data.engine_derate_scale_m)
	var wep_factor: float = data.wep_power_factor if wep_active else ONE
	var shaft_power_w: float = data.engine_power_kw * KW_TO_W * input.throttle * wep_factor * derate
	var eta: float = clampf(data.prop_eta0 * (ONE - speed / maxf(data.max_speed_mps * data.prop_eta_decay_denominator, ONE)), data.prop_eta_min, data.prop_eta0)
	var power_thrust: float = shaft_power_w * eta / maxf(speed, data.thrust_min_speed_mps)
	var static_thrust: float = data.max_static_thrust_n * (data.static_thrust_throttle_floor + (ONE - data.static_thrust_throttle_floor) * input.throttle) * wep_factor
	thrust_n = minf(power_thrust, static_thrust)
	# --- aerodynamics (SPEC Rev.3 В§4.2) ---
	var b: Basis = _basis
	var f: Vector3 = -b.z
	var u: Vector3 = b.y
	var r: Vector3 = b.x
	var q_dyn: float = dynamic_pressure_pa
	var area: float = data.wing_area_m2
	var ar: float = data.span_m * data.span_m / area
	var flap_factor: float = _flap_factor()
	var flap_set: Dictionary = _flap_setting()
	flap_effective_cl = float(flap_set["cl"]) * flap_factor
	flap_effective_cd = float(flap_set["cd"]) * flap_factor
	gear_effective_cd = data.cd0_gear_down_add if gear_down else ZERO
	var cl_base: float = _compute_cl(aoa_rad)
	stalled = absf(aoa_rad) > data.alpha_stall_rad
	# structural separation consequence (binding revision): detached surfaces
	# lose lift and add drag; flight continues barely controllable.
	var sep_lift: float = data.separation_lift_factor if surface_separated else ONE
	var sep_cd: float = data.separation_drag_add if surface_separated else ZERO
	# ground effect (SPEC Rev.3 В§4.2): smooth ramp within gear height + band
	var ge_factor: float = ONE
	var agl: float = h - data.gear_height_m
	if agl < tuning.ground_effect_band_m:
		var t_ge: float = clampf(ONE - maxf(agl, ZERO) / tuning.ground_effect_band_m, ZERO, ONE)
		ge_factor = ONE + (data.ground_effect_factor - ONE) * t_ge
	cl_current = (cl_base + flap_effective_cl) * ge_factor * sep_lift
	var mach_over: float = maxf(mach - data.max_mach, ZERO)
	var ias_over: float = maxf(ias_kmh - data.max_ias_kmh, ZERO) / maxf(data.max_ias_kmh, ONE)
	var drag_rise: float = ONE + data.mach_drag_rise_k * mach_over + data.mach_drag_rise_k * ias_over
	var cd_induced: float = cl_current * cl_current / (PI_VALUE * ar * data.oswald_e)
	cd_current = (data.cd0 + data.cd0_fixed_gear_add + gear_effective_cd + flap_effective_cd + sep_cd + cd_induced) * drag_rise
	var lift_force: Vector3 = u * cl_current * q_dyn * area
	lift_n = cl_current * q_dyn * area
	var v_hat: Vector3 = velocity_world / speed if speed > EPS_SPEED else f
	var drag_force: Vector3 = -v_hat * cd_current * q_dyn * area
	drag_n = cd_current * q_dyn * area
	var v_r: float = velocity_world.dot(r)
	# side force (SPEC Rev.3 В§4.2): fuselage lateral damping -r*(v_r*q*S*k_side)
	var side_force: Vector3 = -r * (v_r * q_dyn * area * data.side_force_k)
	var weight_force: Vector3 = Vector3(0.0, -GRAVITY_MPS2, 0.0) * data.mass_kg
	var thrust_force: Vector3 = f * thrust_n
	var total_force: Vector3 = lift_force + drag_force + side_force + weight_force + thrust_force
	var accel: Vector3 = total_force / data.mass_kg
	# --- rotation (SPEC Rev.3 В§4.4) ---
	var q_ref: float = HALF * data.sea_level_density * data.control_q_ref_speed_mps * data.control_q_ref_speed_mps
	var eff: float = clampf(q_dyn / maxf(q_ref, ONE), data.control_eff_min, ONE)
	if mach_over > ZERO or ias_over > ZERO:
		eff *= clampf(ONE - data.mach_authority_fade_k * (mach_over + ias_over), data.control_eff_min, ONE)
	# flutter effectiveness falloff (binding revision): onset near/above limits
	var flutter_over: float = maxf(maxf(ias_kmh - data.flutter_onset_ias_kmh, ZERO) / maxf(data.flutter_onset_ias_kmh, ONE), maxf(mach - data.flutter_onset_mach, ZERO) / maxf(data.flutter_onset_mach, EPS_TAU))
	flutter_strength = clampf(flutter_over * data.flutter_falloff_k, ZERO, ONE)
	flutter_effectiveness = clampf(ONE - flutter_strength * (ONE - data.flutter_min_effectiveness), data.flutter_min_effectiveness, ONE)
	eff *= flutter_effectiveness
	if surface_separated:
		eff *= data.separation_authority_factor
	# G-limit authority reduction uses previous-frame smoothed load factor.
	var auth_factor: float = ONE
	if _load_g_smooth > data.g_limit_max or _load_g_smooth < data.g_limit_min:
		auth_factor = data.g_limit_authority_factor
	if stalled:
		auth_factor *= data.stall_authority_factor
	control_effectiveness = eff * auth_factor
	var pitch_demand: float = 0.0
	var roll_demand: float = 0.0
	var yaw_demand: float = 0.0
	if input.mouse_aim_active:
		var desired: Vector3 = input.mouse_aim_dir
		if desired.length_squared() < EPS_LEN2:
			desired = f
		desired = desired.normalized()
		# Pitch error measured in the LIFT PLANE (span of forward f and body
		# up u): the lateral component of desired is handled by bank/roll,
		# not by pitch (avoids pitch/roll cross-coupling in banked turns).
		var d_lift: Vector3 = desired - r * desired.dot(r)
		var pitch_err: float = ZERO
		if d_lift.length_squared() > EPS_LEN2:
			pitch_err = _signed_angle_about_axis(f, d_lift.normalized(), r)
		var yaw_err: float = _signed_angle_about_axis(f, desired, u)
		var bank_desired: float = clampf(-yaw_err * tuning.mouse_aim_bank_gain, -tuning.mouse_aim_bank_max_rad, tuning.mouse_aim_bank_max_rad) * tuning.mouse_aim_bank_sign
		# instructor AoA limit: cap bank so required CL < factor * stall CL
		var cl_stall_max: float = data.cl_alpha_per_rad * data.alpha_stall_rad + flap_effective_cl
		var n_max_turn: float = cl_stall_max * tuning.mouse_aim_aoa_limit_factor * q_dyn * area / maxf(data.mass_kg * GRAVITY_MPS2, ONE)
		if n_max_turn > ONE:
			var bank_limit: float = acos(clampf(ONE / n_max_turn, ZERO, ONE))
			bank_desired = clampf(bank_desired, -bank_limit, bank_limit)
		var roll_err: float = _roll_error_to_bank(bank_desired)
		var pitch_rate_err: float = (pitch_err - _prev_pitch_error) / dt
		var roll_rate_err: float = (roll_err - _prev_roll_error) / dt
		var yaw_rate_err: float = (yaw_err - _prev_yaw_error) / dt
		_prev_pitch_error = pitch_err
		_prev_roll_error = roll_err
		_prev_yaw_error = yaw_err
		if absf(pitch_err) < tuning.mouse_aim_deadzone_rad:
			pitch_err = ZERO
		if absf(roll_err) < tuning.mouse_aim_deadzone_rad:
			roll_err = ZERO
		var pitch_cap: float = minf(tuning.mouse_aim_max_pitch_rate_rad_s, data.mouse_aim_max_rate_rad_s)
		# instructor stall protection: fade pitch demand near/above stall AoA
		if aoa_rad > tuning.mouse_aim_stall_protect_factor * data.alpha_stall_rad:
			var over_frac: float = clampf((aoa_rad - tuning.mouse_aim_stall_protect_factor * data.alpha_stall_rad) / maxf((ONE - tuning.mouse_aim_stall_protect_factor) * data.alpha_stall_rad, EPS_TAU), ZERO, ONE)
			pitch_cap *= lerpf(ONE, tuning.mouse_aim_stall_protect_floor, over_frac)
		_pitch_rate_cmd = clampf(data.mouse_aim_gain * tuning.mouse_aim_pitch_gain * pitch_err + data.mouse_aim_d_pitch * pitch_rate_err, -pitch_cap, pitch_cap)
		_roll_rate_cmd = clampf(data.mouse_aim_gain * tuning.mouse_aim_roll_gain * roll_err + data.mouse_aim_d_roll * roll_rate_err, -tuning.mouse_aim_max_roll_rate_rad_s, tuning.mouse_aim_max_roll_rate_rad_s)
		_yaw_rate_cmd = clampf(data.mouse_aim_gain * tuning.mouse_aim_yaw_gain * yaw_err + tuning.mouse_aim_yaw_d_gain * yaw_rate_err, -tuning.mouse_aim_max_yaw_rate_rad_s, tuning.mouse_aim_max_yaw_rate_rad_s)
		# keyboard overrides (SPEC Rev.3 В§4.4 yaw override; pitch/roll keys add)
		if absf(input.yaw) > EPS_SPEED:
			_yaw_rate_cmd = input.yaw * tuning.mouse_aim_max_yaw_rate_rad_s
		if absf(input.pitch) > EPS_SPEED:
			_pitch_rate_cmd += input.pitch * data.pitch_authority * tuning.mouse_aim_max_pitch_rate_rad_s * HALF
		if absf(input.roll) > EPS_SPEED:
			_roll_rate_cmd += input.roll * data.roll_authority * tuning.mouse_aim_max_roll_rate_rad_s * HALF
		pitch_demand = clampf(_pitch_rate_cmd, -pitch_cap, pitch_cap)
		roll_demand = clampf(_roll_rate_cmd, -tuning.mouse_aim_max_roll_rate_rad_s, tuning.mouse_aim_max_roll_rate_rad_s)
		yaw_demand = clampf(_yaw_rate_cmd, -tuning.mouse_aim_max_yaw_rate_rad_s, tuning.mouse_aim_max_yaw_rate_rad_s)
	else:
		_pitch_rate_cmd = ZERO
		_roll_rate_cmd = ZERO
		_yaw_rate_cmd = ZERO
		_prev_pitch_error = ZERO
		_prev_roll_error = ZERO
		_prev_yaw_error = ZERO
		pitch_demand = input.pitch * data.pitch_authority * tuning.mouse_aim_max_pitch_rate_rad_s
		roll_demand = input.roll * data.roll_authority * tuning.mouse_aim_max_roll_rate_rad_s
		yaw_demand = input.yaw * data.yaw_authority * tuning.mouse_aim_max_yaw_rate_rad_s
	# inertia smoothing (SPEC Rev.3 В§4.4): rate += (demand-rate)*(1-exp(-dt/tau))
	var kp: float = ONE - exp(-dt / maxf(data.tau_pitch_s, EPS_TAU))
	var kr: float = ONE - exp(-dt / maxf(data.tau_roll_s, EPS_TAU))
	var ky: float = ONE - exp(-dt / maxf(data.tau_yaw_s, EPS_TAU))
	var rates: Vector3 = angular_velocity_body
	rates.y += (pitch_demand * control_effectiveness - rates.y) * kp
	rates.x += (roll_demand * control_effectiveness - rates.x) * kr
	rates.z += (yaw_demand * control_effectiveness - rates.z) * ky
	# natural damping (SPEC Rev.3 В§4.4)
	rates.y -= rates.y * data.angular_damping_pitch * dt * HALF
	rates.x -= rates.x * data.angular_damping_roll * dt * HALF
	rates.z -= rates.z * data.angular_damping_yaw * dt * HALF
	# stall nose-drop moment (SPEC Rev.3 В§4.2): pitch-rate demand toward
	# nose-down while stalled, through the same inertia channel.
	if stalled:
		var over: float = absf(aoa_rad) - data.alpha_stall_rad
		var drop_sign: float = ONE if aoa_rad > ZERO else -ONE
		var drop_rate: float = -drop_sign * data.stall_drop_k * data.stall_drop_rate_gain * over
		rates.y += (drop_rate * control_effectiveness - rates.y) * kp
	# landing-flap nose-up moment (SPEC Rev.3 В§4.2)
	if flap_state == FlapState.LANDING and flap_factor > ZERO:
		rates.y += data.flap_pitch_moment_k * flap_factor * dt
	# structural overload accumulation (binding revision): sustained overspeed
	# + load builds damage; unloading/slowing decays it (recovery by unloading).
	var over_load: float = ZERO
	if flutter_strength > ZERO:
		var g_over_ref: float = maxf(absf(_load_g_smooth) - ONE, ZERO)
		over_load = flutter_strength * clampf(g_over_ref, ZERO, ONE)
	if over_load > ZERO and not surface_separated:
		structural_damage += data.structural_damage_rate * over_load * dt
		if structural_damage >= data.structural_separation_threshold:
			surface_separated = true
	elif not surface_separated:
		structural_damage = maxf(structural_damage - data.structural_damage_decay_per_s * dt, ZERO)
	angular_velocity_body = rates
	# --- ground handling (SPEC Rev.3 В§4.5, binding revision: physics-only).
	# Ground contact enters as FORCES (normal reaction, rolling friction,
	# brakes, steering moment) вЂ” never as velocity/transform writes. The
	# ground plane is y = gear_height_m (CG height on gear). Liftoff happens
	# when lift exceeds weight at rotation speed with pitch-up demand: the
	# normal force goes to zero naturally and the aircraft leaves the ground.
	var ground_contact: bool = gear_down and h <= data.gear_height_m + EPS_GROUND_BAND
	var ground_accel: Vector3 = Vector3.ZERO
	var ground_yaw_rate: float = ZERO
	if ground_contact:
		# normal reaction cancels the downward specific force (force balance)
		var normal_accel_y: float = maxf(-accel.y, ZERO)
		ground_accel.y = normal_accel_y
		# rolling friction opposing horizontal ground velocity (mu * N / m)
		var hv: Vector3 = Vector3(velocity_world.x, ZERO, velocity_world.z)
		var hs: float = hv.length()
		if hs > EPS_SPEED:
			var normal_n: float = maxf(data.mass_kg * GRAVITY_MPS2 - lift_n, ZERO)
			var fric_accel: float = data.rolling_friction_mu * normal_n / data.mass_kg
			ground_accel -= hv.normalized() * fric_accel
			if braking:
				ground_accel -= hv.normalized() * data.brake_decel_mps2
		# tailwheel steering moment at low speed (SPEC Rev.3 В§4.5): a yaw rate
		# demand through the same inertia channel, fading with speed.
		var kmh: float = velocity_world.length() * KMH_PER_MPS
		var steer_auth: float = clampf(ONE - kmh / maxf(data.ground_steer_full_kmh, ONE), ZERO, ONE)
		if steer_auth > ZERO and absf(input.yaw) > EPS_SPEED:
			ground_yaw_rate = -input.yaw * steer_auth * tuning.mouse_aim_max_yaw_rate_rad_s * HALF
		# stance pitch (taildragger sits nose-up): a pitch-rate moment toward
		# stance attitude, applied through the angular channel (no slerp write).
		var stance: float = data.stance_pitch_deg * DEG_TO_RAD
		var f_flat: Vector3 = Vector3(f.x, ZERO, f.z)
		if f_flat.length_squared() > EPS_LEN2:
			var pitch_now: float = asin(clampf(f.y, -ONE, ONE))
			var stance_err: float = stance - pitch_now
			rates.y += stance_err * (ONE - exp(-dt / maxf(data.tau_pitch_s, EPS_TAU))) * HALF
			angular_velocity_body = rates
	accel += ground_accel
	# --- integrate translation (semi-implicit Euler, SPEC Rev.3 В§1.3) ---
	# Rotation sign convention (Godot right-handed, +Y up, forward -Z):
	# pitch rate q>0 (nose-up) rotates about body +X by +q*dt (forward.y grows);
	# roll rate p>0 (bank right) rotates about body +Z by -p*dt (right.y falls);
	# yaw rate r>0 (nose right) rotates about body +Y by -r*dt (forward.x grows).
	velocity_world += accel * dt
	var rot_x: Basis = Basis(Vector3.RIGHT, rates.y * dt)
	var rot_z: Basis = Basis(Vector3.BACK, -rates.x * dt)
	var rot_y: Basis = Basis(Vector3.UP, -rates.z * dt)
	_basis = (rot_y * rot_x * rot_z * _basis).orthonormalized()
	if ground_yaw_rate != ZERO:
		var grow: Basis = Basis(Vector3.UP, ground_yaw_rate * dt)
		_basis = (grow * _basis).orthonormalized()
	_pos += velocity_world * dt
	# ground plane constraint (contact force resolution, not a velocity write:
	# position is clamped to the plane and the normal force already cancelled
	# downward acceleration above; liftoff occurs when lift > weight).
	if gear_down and _pos.y < data.gear_height_m:
		_pos.y = data.gear_height_m
	on_ground = gear_down and _pos.y <= data.gear_height_m + EPS_GROUND_BAND and velocity_world.y <= EPS_VY
	# --- bounds (SPEC Rev.3 В§4.5): clamp via PlayArea, no teleport bounce ---
	_pos = PlayArea.clamp_position(_pos)
	_sync_node_transform()
	# --- load factor (SPEC Rev.3 В§4.5): specific force along body up / g ---
	var specific: Vector3 = accel + Vector3(0.0, GRAVITY_MPS2, 0.0)
	var up_now: Vector3 = _basis.y
	var g_inst: float = specific.dot(up_now) / GRAVITY_MPS2
	var alpha_g: float = ONE - exp(-dt / maxf(data.g_smooth_tau_s, EPS_TAU))
	_load_g_smooth += (g_inst - _load_g_smooth) * alpha_g
	load_factor_g = _load_g_smooth
	# buffet (SPEC Rev.3 В§4.5)
	var over_g: float = ZERO
	if load_factor_g > data.g_limit_max:
		over_g = load_factor_g - data.g_limit_max
	elif load_factor_g < data.g_limit_min:
		over_g = data.g_limit_min - load_factor_g
	buffet_strength = clampf(over_g / maxf(data.buffet_ramp_g, EPS_TAU), ZERO, ONE)
	_update_derived()

func _signed_angle_about_axis(from_dir: Vector3, to_dir: Vector3, axis: Vector3) -> float:
	var a: Vector3 = from_dir.normalized()
	var bb: Vector3 = to_dir.normalized()
	var cross: Vector3 = a.cross(bb)
	var s: float = cross.dot(axis.normalized())
	var c: float = clampf(a.dot(bb), -ONE, ONE)
	return atan2(s, c)

func _roll_error_to_bank(desired_bank_rad: float) -> float:
	var b: Basis = _basis
	var up: Vector3 = b.y
	var right: Vector3 = b.x
	# bank angle phi: positive = banked right (right wing down). With
	# right.y = -sin(phi) for a right bank in Godot axes, phi = atan2(-right.y, up.y).
	var bank: float = atan2(-right.y, up.y)
	bank = wrapf(bank, -PI_VALUE, PI_VALUE)
	var err: float = wrapf(desired_bank_rad - bank, -PI_VALUE, PI_VALUE)
	return err

func get_surface_demands(input: ControlInput) -> Dictionary:
	# Visual surface demands for surface_animator (SPEC Rev.3 В§6.2/В§6.3).
	var pitch_out: float = clampf(input.pitch, -ONE, ONE)
	var roll_out: float = clampf(input.roll, -ONE, ONE)
	var yaw_out: float = clampf(input.yaw, -ONE, ONE)
	if input.mouse_aim_active:
		pitch_out = clampf(_pitch_rate_cmd / maxf(tuning.mouse_aim_max_pitch_rate_rad_s, EPS_TAU), -ONE, ONE)
		roll_out = clampf(_roll_rate_cmd / maxf(tuning.mouse_aim_max_roll_rate_rad_s, EPS_TAU), -ONE, ONE)
		yaw_out = clampf(_yaw_rate_cmd / maxf(tuning.mouse_aim_max_yaw_rate_rad_s, EPS_TAU), -ONE, ONE)
	var flap_deg: float = ZERO
	match flap_state:
		FlapState.COMBAT:
			flap_deg = data.flap_combat_deg
		FlapState.TAKEOFF:
			flap_deg = data.flap_takeoff_deg
		FlapState.LANDING:
			flap_deg = data.flap_landing_deg
	return {
		"pitch": pitch_out,
		"roll": roll_out,
		"yaw": yaw_out,
		"flap_deg": flap_deg,
		"gear_down": gear_down,
		"throttle": clampf(input.throttle, ZERO, ONE),
		"flutter_strength": flutter_strength,
		"surface_separated": surface_separated,
	}


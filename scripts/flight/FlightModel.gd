class_name FlightModel
extends Node3D
## Pure flight-model stepper. Input: AircraftData + FlightCommand (built by
## the owner: InputRouter for the player, TargetPilot for AI targets).
## This node NEVER reads Input and never touches the GLB visual pivots;
## AircraftController owns visuals and forwards `command` here.
##
## Physics (all tunables on AircraftData; only 0/1 and unit conversions are
## literals here):
##   - Lift from a nonlinear polar: linear CL(alpha) to alpha_stall, then a
##     post-stall falloff; beyond stall the nose drops (pitch moment) and
##     buffet shakes. Flap CL/CD adds fade out above each flap IAS limit.
##   - Drag: parasitic cd0 (+ gear/flap adds, + separation add) + induced
##     CL^2/(pi*AR*e) + soft Mach-rise above max_mach. Speed is NEVER
##     clamped: WT limits are soft (flutter, drag rise, authority loss,
##     structural damage accumulation -> `damaged("airframe", ...)`).
##   - Prop thrust from the shaft-power curve (altitude lapse above the
##     rated altitude, WEP factor, overheat derate) through the prop
##     efficiency shape, capped by static thrust at low speed.
##   - Control moments proportional to dynamic pressure, integrated through
##     the inertia tensor with angular damping; DamageModel multipliers
##     (optional sibling node) scale power/lift/controls when present.
##   - Ground model: taildragger stance, rolling friction, brakes flag,
##     tailwheel steering at low speed, liftoff when lift exceeds weight.
##
## State is kept in plain variables (_pos/_basis/velocity_world) so headless
## tests step identically to the game; the node transform mirrors state.
## Sign convention (Godot, +Y up, forward -Z): pitch rate q>0 = nose up
## (rotation about +X), roll rate p>0 = bank right (rotation about -Z),
## yaw rate r>0 = nose right (rotation about -Y). FlightCommand pitch>0 is
## nose-up demand, roll>0 is bank-right demand, yaw>0 is nose-right demand.

signal damaged(component: String, amount: float)

const KMH_PER_MPS: float = 3.6
const KW_TO_W: float = 1000.0
const GRAVITY_MPS2: float = 9.81
const PI_VALUE: float = 3.14159265
const DEG_TO_RAD: float = 0.0174532925
const HALF: float = 0.5
const ONE: float = 1.0
const ZERO: float = 0.0
const EPS_SPEED: float = 0.001
const EPS_LEN2: float = 0.000001
const EPS_TAU: float = 0.001
const EPS_GROUND_BAND: float = 0.05
const EPS_VY: float = 0.5
const SEA_LEVEL_DENSITY_DEFAULT: float = 1.225

@export var data: AircraftData
## Owner-set each frame (input worker / TargetPilot). Read-only here.
var command: FlightCommand
## Brakes are controller-internal (owner sets before stepping). Default off.
var braking: bool = false

var velocity_world: Vector3 = Vector3.ZERO
var angular_velocity_body: Vector3 = Vector3.ZERO # (roll p, pitch q, yaw r) rad/s
var _pos: Vector3 = Vector3.ZERO
var _basis: Basis = Basis.IDENTITY

var flap_state: int = 0 # 0=combat, 1=takeoff, 2=landing (command-driven)
var gear_down: bool = true # commanded gear state (transit tracked separately)
var gear_transit: float = 0.0 # 0=up, 1=down (animated)
var gear_target_down: bool = true
var heat: float = 0.0
var wep_active: bool = false
var wep_cutout: bool = false
var overheated: bool = false
var on_ground: bool = false
## Fuel state (litres). Empty tank -> engine produces no power (physics,
## not a scripted kill): thrust decays to a glide.
var fuel_l: float = 0.0
var fuel_empty: bool = false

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
## Visual demands for AircraftController (surface deflections -1..1 etc.).
var surface_pitch: float = 0.0
var surface_roll: float = 0.0
var surface_yaw: float = 0.0
var flap_deg_current: float = 0.0
var prop_rev_s: float = 0.0

var _load_g_smooth: float = 1.0
var _ground_heading: float = 0.0
var _ground_heading_init: bool = false
## Exposed basis rows for headless tests (global_transform needs tree entry).
var basis_x: Vector3:
	get:
		return _basis.x
var basis_y: Vector3:
	get:
		return _basis.y
var basis_z: Vector3:
	get:
		return _basis.z

## Full basis for owners that mirror the model transform (controller root).
func basis_xform() -> Basis:
	return _basis
var _flap_deg_smooth: float = 0.0
var _damage_emit_accum: float = 0.0
var _damage_model: Node = null
var _damage_model_checked: bool = false

func _ready() -> void:
	if data == null:
		data = AircraftData.new()
	_pos = global_position
	_basis = global_transform.basis.orthonormalized()

func forward_world() -> Vector3:
	return -_basis.z.normalized()

func position_world() -> Vector3:
	return _pos

## Test/headless entry: place the aircraft with explicit state.
func reset_state(pos: Vector3, basis: Basis, vel: Vector3) -> void:
	_pos = pos
	_basis = basis.orthonormalized()
	velocity_world = vel
	angular_velocity_body = Vector3.ZERO
	_load_g_smooth = 1.0
	load_factor_g = 1.0
	structural_damage = 0.0
	surface_separated = false
	heat = 0.0
	wep_cutout = false
	overheated = false
	wep_active = false
	fuel_l = data.fuel_capacity_l if data != null else 700.0
	fuel_empty = fuel_l <= ZERO
	_damage_emit_accum = 0.0
	_sync_node_transform()
	_update_derived()

func _sync_node_transform() -> void:
	global_transform = Transform3D(_basis, _pos)

## Optional DamageModel (weapons worker): sibling node named "DamageModel"
## under the Aircraft root (parent of this node) or under this node.
## Since the weapons integration it lives under WeaponsRig, so the
## search is recursive from the Aircraft root (parent).
func _find_damage_model() -> Node:
	if _damage_model_checked:
		return _damage_model
	_damage_model_checked = true
	var parent: Node = get_parent()
	if parent != null:
		_damage_model = parent.find_child("DamageModel", true, false)
	if _damage_model == null:
		_damage_model = get_node_or_null("DamageModel")
	return _damage_model

func _dm_power_mult() -> float:
	var dm: Node = _find_damage_model()
	if dm != null and dm.has_method("engine_power_mult"):
		return clampf(float(dm.call("engine_power_mult")), ZERO, ONE)
	return ONE

func _dm_lift_mult() -> float:
	var dm: Node = _find_damage_model()
	if dm != null and dm.has_method("lift_mult"):
		return clampf(float(dm.call("lift_mult")), ZERO, ONE)
	return ONE

func _dm_control_mult(axis: String) -> float:
	var dm: Node = _find_damage_model()
	if dm != null and dm.has_method("control_mult"):
		return clampf(float(dm.call("control_mult", axis)), ZERO, ONE)
	return ONE

func _dm_drag_mult() -> float:
	var dm: Node = _find_damage_model()
	if dm != null and dm.has_method("drag_mult"):
		return clampf(float(dm.call("drag_mult")), ZERO, ONE * 4.0)
	return ONE

## ISA troposphere density (kg/m^3) at altitude h (clamped below sea level
## to sea-level density; no negative altitudes in this sim's ground plane).
func density_at(h: float) -> float:
	var hh: float = maxf(h, ZERO)
	var t: float = data.isa_sea_level_temp_k - data.isa_lapse_rate_k_m * hh
	t = maxf(t, ONE)
	var exponent: float = GRAVITY_MPS2 / (287.05 * data.isa_lapse_rate_k_m)
	return data.sea_level_density * pow(t / data.isa_sea_level_temp_k, exponent - ONE)

func sound_speed_at(h: float) -> float:
	var hh: float = maxf(h, ZERO)
	var t: float = data.isa_sea_level_temp_k - data.isa_lapse_rate_k_m * hh
	return data.sea_level_sound_speed_mps * sqrt(maxf(t, ONE) / data.isa_sea_level_temp_k)

func _physics_process(dt: float) -> void:
	step(command, dt)

## One fixed physics step. `cmd` may be null (treated as neutral/idle).
func step(cmd: FlightCommand, dt: float) -> void:
	if data == null:
		data = AircraftData.new()
	if dt <= ZERO:
		return
	var pitch_in: float = ZERO
	var roll_in: float = ZERO
	var yaw_in: float = ZERO
	var throttle: float = ZERO
	var wep_req: bool = false
	if cmd != null:
		pitch_in = clampf(cmd.pitch, -ONE, ONE)
		roll_in = clampf(cmd.roll, -ONE, ONE)
		yaw_in = clampf(cmd.yaw, -ONE, ONE)
		throttle = clampf(cmd.throttle, ZERO, ONE)
		wep_req = cmd.wep
		flap_state = clampi(cmd.flaps, 0, 2)
		gear_target_down = cmd.gear_down

	# --- atmosphere / airspeed frame ---
	var altitude: float = maxf(_pos.y, ZERO)
	density_kg_m3 = density_at(altitude)
	var speed: float = velocity_world.length()
	airspeed_mps = speed
	var rho: float = density_kg_m3
	var q: float = HALF * rho * speed * speed
	dynamic_pressure_pa = q
	var sound: float = sound_speed_at(altitude)
	mach = speed / maxf(sound, ONE)
	ias_kmh = speed * sqrt(maxf(rho / data.sea_level_density, ZERO)) * KMH_PER_MPS

	var fwd: Vector3 = forward_world()
	var up: Vector3 = _basis.y
	var right: Vector3 = _basis.x

	# --- angles: AoA / sideslip from velocity in body frame ---
	var vel_body: Vector3 = _basis.transposed() * velocity_world
	aoa_rad = ZERO
	sideslip_rad = ZERO
	if speed > EPS_SPEED:
		# forward is -Z: alpha = atan2(-vy_body, -vz_body) (nose-up positive)
		aoa_rad = atan2(-vel_body.y, -vel_body.z)
		sideslip_rad = atan2(vel_body.x, -vel_body.z)

	# --- flap / gear animated state (correct transit speeds) ---
	var flap_target_deg: float = _flap_target_deg()
	var flap_step: float = data.flap_rate_deg_s * dt
	_flap_deg_smooth = move_toward(_flap_deg_smooth, flap_target_deg, flap_step)
	flap_deg_current = _flap_deg_smooth
	var gear_rate: float = dt / maxf(data.gear_transit_s, EPS_TAU)
	if gear_target_down:
		gear_transit = minf(gear_transit + gear_rate, ONE)
	else:
		gear_transit = maxf(gear_transit - gear_rate, ZERO)
	gear_down = gear_target_down

	# --- flap aero effectiveness (fades above IAS limit; soft, no clamp) ---
	var flap_cl_full: float = _flap_cl_for_state(flap_state)
	var flap_cd_full: float = _flap_cd_for_state(flap_state)
	var flap_limit: float = _flap_limit_for_state(flap_state)
	var flap_fade: float = ONE
	if ias_kmh > flap_limit:
		flap_fade = clampf(ONE - (ias_kmh - flap_limit) / maxf(data.flap_fade_width_kmh, ONE), ZERO, ONE)
	var flap_travel: float = ONE
	if flap_target_deg > ZERO:
		flap_travel = clampf(_flap_deg_smooth / flap_target_deg, ZERO, ONE)
	flap_effective_cl = flap_cl_full * flap_fade * flap_travel
	flap_effective_cd = flap_cd_full * flap_travel
	gear_effective_cd = data.cd0_gear_down_add * gear_transit

	# --- nonlinear polar with stall ---
	var alpha_eff: float = aoa_rad - data.alpha_zero_lift_rad
	var cl_lin: float = data.cl_alpha_per_rad * alpha_eff + flap_effective_cl
	stalled = alpha_eff > data.alpha_stall_rad
	var cl_max: float = data.cl_alpha_per_rad * (data.alpha_stall_rad - data.alpha_zero_lift_rad) + flap_effective_cl
	var cl_val: float = cl_lin
	if stalled:
		var over: float = alpha_eff - data.alpha_stall_rad
		var falloff: float = ONE / (ONE + pow(maxf(over, ZERO) / maxf(data.alpha_stall_rad, EPS_TAU), data.stall_falloff_exp) * HALF)
		cl_val = cl_max * falloff
	var lift_mult: float = _dm_lift_mult()
	if surface_separated:
		lift_mult *= data.separation_lift_factor
	cl_current = cl_val * lift_mult

	# --- drag build-up ---
	var wing_area: float = data.wing_area_m2
	var aspect: float = (data.span_m * data.span_m) / maxf(wing_area, EPS_LEN2)
	var cd_induced: float = (cl_val * cl_val) / maxf(PI_VALUE * aspect * data.oswald_e, EPS_LEN2)
	var cd_parasitic: float = data.cd0 + gear_effective_cd + flap_effective_cd
	if surface_separated:
		cd_parasitic += data.separation_drag_add
	# Soft Mach drag rise above max_mach (drag grows; speed never clamped).
	var mach_over: float = maxf(mach - data.max_mach, ZERO)
	var cd_mach: float = data.mach_drag_rise_k * mach_over * mach_over
	cd_current = cd_parasitic + cd_induced + cd_mach
	var drag_mag: float = q * wing_area * cd_current * _dm_drag_mult()
	drag_n = drag_mag
	var lift_mag: float = q * wing_area * cl_current
	lift_n = lift_mag

	# Ground effect: lift grows near the ground (band above gear height).
	var ground_gear_h: float = data.gear_height_m
	if _pos.y < ground_gear_h + data.ground_effect_band_m and speed > EPS_SPEED:
		var ge_t: float = clampf((_pos.y - ground_gear_h) / maxf(data.ground_effect_band_m, EPS_LEN2), ZERO, ONE)
		var ge_mult: float = lerpf(data.ground_effect_factor, ONE, ge_t)
		lift_mag *= ge_mult
		lift_n = lift_mag

	# --- engine: shaft power curve, WEP, thermal model ---
	_update_thermal(dt, wep_req, throttle)
	var shaft_kw: float = _shaft_power_kw(altitude, throttle)
	# Fuel burn proportional to shaft power drawn (WEP/altitude lapse
	# included); idle flow while the engine runs at closed throttle.
	if not fuel_empty:
		var burn_lph: float = data.fuel_idle_lph + data.fuel_burn_lph_at_rated * (shaft_kw / maxf(data.engine_power_kw, ONE))
		fuel_l = maxf(fuel_l - burn_lph * dt / 3600.0, ZERO)
		fuel_empty = fuel_l <= ZERO
	var v_ref: float = data.max_speed_rated_kmh / KMH_PER_MPS
	var eta: float = data.prop_eta0 * (ONE - speed / maxf(data.prop_eta_decay_denominator * v_ref, ONE))
	eta = clampf(eta, data.prop_eta_min, ONE)
	var thrust_power_w: float = eta * shaft_kw * KW_TO_W
	var thrust: float = ZERO
	var power_frac: float = clampf(shaft_kw / maxf(data.engine_power_kw, ONE), ZERO, ONE * 1.5)
	var static_cap: float = data.max_static_thrust_n * power_frac * _dm_power_mult()
	if speed > EPS_SPEED:
		# Prop thrust: P/V curve, capped by static thrust at low speed.
		thrust = minf(thrust_power_w / speed, static_cap)
	else:
		thrust = static_cap
	thrust_n = thrust
	prop_rev_s = lerpf(data.prop_idle_rev_s, data.prop_max_rev_s, throttle) if throttle > ZERO else data.prop_idle_rev_s * throttle

	# --- soft-limit consequences: flutter, buffet, damage (never clamp) ---
	_update_soft_limits(dt, pitch_in, roll_in, yaw_in)

	# --- forces -> acceleration (world) ---
	var accel: Vector3 = Vector3(0.0, -GRAVITY_MPS2, 0.0)
	if speed > EPS_SPEED:
		var vel_dir: Vector3 = velocity_world / speed
		# Lift perpendicular to airflow, toward body up (sign follows CL).
		var lift_dir: Vector3 = up - vel_dir * up.dot(vel_dir)
		if lift_dir.length_squared() > EPS_LEN2:
			lift_dir = lift_dir.normalized()
			accel += lift_dir * (lift_mag / data.mass_kg)
		accel -= vel_dir * (drag_mag / data.mass_kg)
		# Fuselage side force: damp sideslip (weathercock stability).
		var side_accel: float = -sideslip_rad * q * data.side_force_k / data.mass_kg
		accel += right * side_accel * HALF
	accel += fwd * (thrust_n / data.mass_kg)

	# --- ground handling (taildragger) ---
	var ground_accel: Vector3 = Vector3.ZERO
	var ground_yaw_rate: float = ZERO
	var was_on_ground: bool = on_ground
	if gear_transit > HALF and _pos.y <= ground_gear_h + EPS_GROUND_BAND:
		# Normal force cancels the downward component while in contact.
		if accel.y < ZERO:
			# Lift-off check: contact holds only while lift < weight share.
			var lift_vertical: float = lift_mag * maxf(up.y, ZERO)
			if lift_vertical < data.mass_kg * GRAVITY_MPS2 * (ONE - EPS_SPEED):
				accel.y = ZERO
				on_ground = true
			else:
				on_ground = false
		else:
			on_ground = false
		if on_ground:
			# Rolling friction opposes horizontal motion.
			var vh: Vector3 = Vector3(velocity_world.x, ZERO, velocity_world.z)
			var vh_len: float = vh.length()
			if vh_len > EPS_SPEED:
				var mu: float = data.rolling_friction_mu
				if braking:
					mu = maxf(mu, data.brake_decel_mps2 / GRAVITY_MPS2)
				var fric: float = mu * GRAVITY_MPS2
				var decel: float = minf(fric * dt, vh_len)
				ground_accel = -vh / vh_len * (decel / dt)
			# Tailwheel steering: yaw authority at low speed.
			var kmh_h: float = vh_len * KMH_PER_MPS
			var steer_auth: float = clampf(ONE - kmh_h / maxf(data.ground_steer_full_kmh, ONE), ZERO, ONE)
			if steer_auth > ZERO and absf(yaw_in) > EPS_SPEED:
				ground_yaw_rate = yaw_in * steer_auth * data.max_yaw_rate_rad_s * HALF
	else:
		on_ground = false
	accel += ground_accel

	# --- rotation dynamics: moments prop. to q, inertia channel + damping ---
	var rates: Vector3 = angular_velocity_body
	var q_ref: float = HALF * data.sea_level_density * data.control_q_ref_speed_mps * data.control_q_ref_speed_mps
	var q_ratio: float = clampf(q / maxf(q_ref, ONE), ZERO, ONE * 2.0)
	var eff: float = control_effectiveness
	var dm_pitch: float = _dm_control_mult("pitch")
	var dm_roll: float = _dm_control_mult("roll")
	var dm_yaw: float = _dm_control_mult("yaw")
	# Desired rates from surface demands (direct stick mode).
	var q_des: float = pitch_in * data.max_pitch_rate_rad_s * q_ratio * eff * dm_pitch
	var p_des: float = roll_in * data.max_roll_rate_rad_s * q_ratio * eff * dm_roll
	var r_des: float = yaw_in * data.max_yaw_rate_rad_s * q_ratio * eff * dm_yaw
	# Directional stability: weathercock yaw toward the velocity vector
	# (nose follows the airflow in a turn; beta>0 when the nose lags).
	# Dihedral: sideslip rolls the aircraft wings-level (low wing lifts).
	var sin_beta: float = sin(sideslip_rad)
	r_des += sin_beta * data.weathercock_k * q_ratio * eff
	p_des -= sin_beta * cl_current * data.dihedral_k * q_ratio * eff
	# Stall nose-drop: pitch moment pushes nose down beyond alpha_stall.
	if stalled:
		var over_rad: float = alpha_eff - data.alpha_stall_rad
		q_des -= data.stall_drop_k * over_rad * q_ratio * eff
	# Landing-flap nose-up moment (only while flaps are actually deflected;
	# scaled by travel so cruise with combat flaps stays near-neutral).
	if flap_effective_cl > ZERO:
		q_des += data.flap_pitch_moment_k * flap_effective_cl * q_ratio * eff * HALF
	# Pitch damping toward trim AoA: the stabilizer resists pitch-rate and
	# holds a mild nose-up trim (trim_alpha), so hands-off flight settles
	# instead of diverging. Trim AoA is where CL balances level flight at
	# the reference speed; the stick adds rate demand on top of trim.
	var trim_alpha: float = data.alpha_zero_lift_rad + (data.alpha_stall_rad - data.alpha_zero_lift_rad) * 0.18
	var pitch_err: float = trim_alpha - alpha_eff
	# On the ground the flight trim must not fight the stance hold: the
	# stabilizer does not hold AoA against the gear. Skip trim+damping
	# while in contact so stance (and the pilot) own pitch.
	if not on_ground:
		q_des += pitch_err * data.pitch_trim_gain * q_ratio * eff
		q_des -= rates.y * data.pitch_damping_rate * q_ratio
	# Stick demand is rate-based; trim/damping must not fight a held stick
	# (they only shape hands-off behavior). Blend trim out with stick.
	var stick_blend: float = clampf(absf(pitch_in) * 2.0, ZERO, ONE)
	q_des = lerpf(q_des, pitch_in * data.max_pitch_rate_rad_s * q_ratio * eff * dm_pitch, stick_blend)
	# Approach desired rates through inertia time constants.
	var kp: float = ONE - exp(-dt / maxf(data.tau_roll_s, EPS_TAU))
	var kq: float = ONE - exp(-dt / maxf(data.tau_pitch_s, EPS_TAU))
	var kr: float = ONE - exp(-dt / maxf(data.tau_yaw_s, EPS_TAU))
	rates.x += (p_des - rates.x) * kp
	rates.y += (q_des - rates.y) * kq
	rates.z += (r_des - rates.z) * kr
	# Angular damping (natural stability), scaled by dynamic pressure.
	rates.x -= rates.x * data.angular_damping_roll * q_ratio * dt * HALF
	rates.y -= rates.y * data.angular_damping_pitch * q_ratio * dt * HALF
	rates.z -= rates.z * data.angular_damping_yaw * q_ratio * dt * HALF
	# Ground stance: settle to taildragger pitch while rolling.
	if on_ground:
		var stance: float = data.stance_pitch_deg * DEG_TO_RAD
		var f_flat: Vector3 = Vector3(fwd.x, ZERO, fwd.z)
		if f_flat.length_squared() > EPS_LEN2:
			var pitch_now: float = asin(clampf(fwd.y, -ONE, ONE))
			# Ground rotation: above rotate_start the held attitude eases
			# from stance toward the rotation AoA (tail up, nose up for
			# liftoff) instead of unloading the wing at stance AoA.
			var rot_t: float = clampf((ias_kmh - data.rotate_start_kmh) / maxf(data.rotate_full_kmh - data.rotate_start_kmh, ONE), ZERO, ONE)
			var pitch_target: float = lerpf(stance, data.rotate_aoa_deg * DEG_TO_RAD, rot_t)
			var stance_err: float = pitch_target - pitch_now
			# Strong stance hold: on the ground the taildragger attitude
		# must win over the flight trim term, or the nose settles to
		# trim AoA (~2 deg), AoA collapses and liftoff needs 230+ km/h
		# (probe: 798 m run at heading -X with zero sticks).
			rates.y += stance_err * (ONE - exp(-dt / maxf(data.tau_pitch_s, EPS_TAU))) * data.stance_hold_gain
		# Roll/yaw hold on the ground: the gear keeps the wings level and
		# the nose on heading unless the pilot commands otherwise. Without
		# this, any roll-rate leak integrates into a growing bank on the
		# runway (coordinator diag: 51 deg bank at f=900 with zero sticks).
		var bank_now: float = atan2(-right.y, up.y)
		var bank_hold: float = clampf(-bank_now * data.ground_bank_hold_gain, -ONE, ONE)
		rates.x += bank_hold * data.max_roll_rate_rad_s * q_ratio * (ONE - exp(-dt / maxf(data.tau_roll_s, EPS_TAU)))
		rates.x *= ONE - clampf(data.ground_roll_damping * dt, ZERO, ONE)
		var heading_now: float = atan2(-fwd.x, -fwd.z)
		if _ground_heading_init:
			var head_err: float = wrapf(_ground_heading - heading_now, -PI_VALUE, PI_VALUE)
			rates.z += clampf(head_err * data.ground_heading_hold_gain, -ONE, ONE) * data.max_yaw_rate_rad_s * q_ratio * (ONE - exp(-dt / maxf(data.tau_yaw_s, EPS_TAU)))
	angular_velocity_body = rates
	# Visual surface demands follow the (possibly damaged) effectiveness.
	surface_pitch = clampf(pitch_in * eff * dm_pitch, -ONE, ONE)
	surface_roll = clampf(roll_in * eff * dm_roll, -ONE, ONE)
	surface_yaw = clampf(yaw_in * eff * dm_yaw, -ONE, ONE)
	if stalled:
		surface_pitch = clampf(surface_pitch - data.stall_drop_k * (alpha_eff - data.alpha_stall_rad), -ONE, ONE)

	# --- integrate translation + rotation (semi-implicit Euler) ---
	velocity_world += accel * dt
	# Body-axis rotation (post-multiply): pitch about body RIGHT (+q = nose
	# up), roll about body BACK with sign flipped (Basis(BACK,+a) banks
	# LEFT in Godot handedness, so p>0 bank-right needs -p), yaw about
	# body UP with sign flipped (r>0 = nose right). World-axis
	# premultiplication swapped pitch/roll at yawed headings (Main spawn
	# heading -X: pitch demand rolled the aircraft, roll demand pitched).
	var rot_x: Basis = Basis(Vector3.RIGHT, rates.y * dt)
	var rot_z: Basis = Basis(Vector3.BACK, -rates.x * dt)
	var rot_y: Basis = Basis(Vector3.UP, -rates.z * dt)
	_basis = (_basis * rot_y * rot_x * rot_z).orthonormalized()
	if ground_yaw_rate != ZERO:
		var grow: Basis = Basis(Vector3.UP, ground_yaw_rate * dt)
		_basis = (grow * _basis).orthonormalized()
	_pos += velocity_world * dt
	# Ground plane: gear keeps the CG at gear height while in contact.
	if gear_transit > HALF and _pos.y < ground_gear_h:
		_pos.y = ground_gear_h
		if velocity_world.y < ZERO:
			velocity_world.y = ZERO
	on_ground = gear_transit > HALF and _pos.y <= ground_gear_h + EPS_GROUND_BAND and velocity_world.y <= EPS_VY
	if on_ground and not _ground_heading_init:
		_ground_heading = atan2(-forward_world().x, -forward_world().z)
		_ground_heading_init = true
	elif not on_ground:
		_ground_heading_init = false
	_sync_node_transform()

	# --- load factor (specific force along body up / g), smoothed ---
	var specific: Vector3 = accel + Vector3(0.0, GRAVITY_MPS2, 0.0)
	var g_inst: float = specific.dot(_basis.y) / GRAVITY_MPS2
	var alpha_g: float = ONE - exp(-dt / maxf(data.g_smooth_tau_s, EPS_TAU))
	_load_g_smooth += (g_inst - _load_g_smooth) * alpha_g
	load_factor_g = _load_g_smooth
	_update_derived()

func _update_soft_limits(dt: float, _pitch_in: float, _roll_in: float, _yaw_in: float) -> void:
	# Flutter: onset near max IAS / Mach; effectiveness falls off softly.
	var flutter: float = ZERO
	if ias_kmh > data.flutter_onset_ias_kmh:
		flutter = maxf(flutter, (ias_kmh - data.flutter_onset_ias_kmh) / maxf(data.max_ias_kmh - data.flutter_onset_ias_kmh, ONE))
	if mach > data.flutter_onset_mach:
		flutter = maxf(flutter, (mach - data.flutter_onset_mach) / maxf(data.max_mach - data.flutter_onset_mach, EPS_SPEED))
	flutter = clampf(flutter, ZERO, ONE)
	flutter_strength = flutter
	var eff: float = ONE
	if flutter > ZERO:
		eff = clampf(ONE - flutter * data.flutter_falloff_k, data.flutter_min_effectiveness, ONE)
	flutter_effectiveness = eff
	# Mach authority fade above max_mach.
	var mach_over: float = maxf(mach - data.max_mach, ZERO)
	if mach_over > ZERO:
		eff *= clampf(ONE - mach_over * data.mach_authority_fade_k, data.flutter_min_effectiveness, ONE)
	# G-limit authority loss + buffet.
	var over_g: float = ZERO
	if load_factor_g > data.g_limit_max:
		over_g = load_factor_g - data.g_limit_max
	elif load_factor_g < data.g_limit_min:
		over_g = data.g_limit_min - load_factor_g
	buffet_strength = clampf(over_g / maxf(data.buffet_ramp_g, EPS_TAU), ZERO, ONE)
	if over_g > ZERO:
		eff *= data.g_limit_authority_factor
	# Stall authority loss.
	if stalled:
		eff *= data.stall_authority_factor
	# Separation (structural failure) authority loss.
	if surface_separated:
		eff *= data.separation_authority_factor
	control_effectiveness = clampf(eff, data.control_eff_min, ONE)

	# Structural damage: accumulates under sustained overspeed / over-G /
	# flap+gear overspeed; decays when back inside limits. Emits damaged().
	var stress: float = ZERO
	stress += flutter
	if ias_kmh > data.max_ias_kmh:
		stress += clampf((ias_kmh - data.max_ias_kmh) / maxf(data.max_ias_kmh, ONE) * 4.0, ZERO, ONE)
	if mach > data.max_mach:
		stress += clampf((mach - data.max_mach) * 4.0, ZERO, ONE)
	stress += buffet_strength
	var flap_limit: float = _flap_limit_for_state(flap_state)
	if ias_kmh > flap_limit + data.flap_fade_width_kmh:
		stress += HALF
	if gear_transit > ZERO and ias_kmh > data.gear_limit_kmh + data.flap_fade_width_kmh:
		stress += HALF
	stress = clampf(stress, ZERO, ONE * 2.0)
	if stress > ZERO:
		var dmg: float = stress * data.structural_damage_rate * dt
		structural_damage = minf(structural_damage + dmg, data.structural_separation_threshold * 1.5)
		_damage_emit_accum += dmg
		if _damage_emit_accum >= 0.05:
			damaged.emit("airframe", _damage_emit_accum)
			_damage_emit_accum = ZERO
	else:
		structural_damage = maxf(structural_damage - data.structural_damage_decay_per_s * dt, ZERO)
	if structural_damage >= data.structural_separation_threshold and not surface_separated:
		surface_separated = true
		damaged.emit("airframe", structural_damage)

func _update_thermal(dt: float, wep_req: bool, throttle: float) -> void:
	var want_wep: bool = wep_req and throttle >= data.wep_throttle_min
	if wep_cutout:
		overheated = true
		if heat <= data.heat_wep_resume:
			wep_cutout = false
			overheated = false
	wep_active = want_wep and not wep_cutout
	if wep_active:
		heat = minf(heat + data.heat_rise_wep_per_s * dt, ONE)
		if heat >= data.heat_wep_cutoff:
			heat = data.heat_wep_cutoff
			wep_cutout = true
			overheated = true
			wep_active = false
	else:
		# Cool toward cruise temperature (faster when throttle is closed).
		var target: float = data.heat_cruise_temp * (ONE - throttle * HALF)
		if heat > target:
			heat = maxf(heat - data.heat_cool_per_s * dt, target)
		elif heat < target:
			heat = minf(heat + data.heat_cool_per_s * dt * HALF, target)

func _shaft_power_kw(altitude: float, throttle: float) -> float:
	if fuel_empty:
		return ZERO
	var power: float = data.engine_power_kw * clampf(throttle, ZERO, ONE)
	if altitude > data.engine_rated_altitude_m:
		var dh: float = altitude - data.engine_rated_altitude_m
		var lapse: float = data.engine_derate_floor + (ONE - data.engine_derate_floor) * exp(-dh / maxf(data.engine_derate_scale_m, ONE))
		power *= lapse
	if wep_active:
		power *= data.wep_power_factor
	if overheated:
		power *= data.heat_overheat_power_factor
	power *= _dm_power_mult()
	return power

func _flap_target_deg() -> float:
	match flap_state:
		0:
			return data.flap_combat_deg
		1:
			return data.flap_takeoff_deg
		2:
			return data.flap_landing_deg
	return data.flap_combat_deg

func _flap_cl_for_state(state: int) -> float:
	match state:
		0:
			return data.flap_cl_combat
		1:
			return data.flap_cl_takeoff
		2:
			return data.flap_cl_landing
	return data.flap_cl_combat

func _flap_cd_for_state(state: int) -> float:
	match state:
		0:
			return data.flap_cd_combat
		1:
			return data.flap_cd_takeoff
		2:
			return data.flap_cd_landing
	return data.flap_cd_combat

func _flap_limit_for_state(state: int) -> float:
	match state:
		0:
			return data.flap_limit_combat_kmh
		1:
			return data.flap_limit_takeoff_kmh
		2:
			return data.flap_limit_landing_kmh
	return data.flap_limit_combat_kmh

func _update_derived() -> void:
	# Refresh cached IAS/Mach after integration (get_state reads these).
	var altitude: float = maxf(_pos.y, ZERO)
	density_kg_m3 = density_at(altitude)
	var speed: float = velocity_world.length()
	airspeed_mps = speed
	dynamic_pressure_pa = HALF * density_kg_m3 * speed * speed
	mach = speed / maxf(sound_speed_at(altitude), ONE)
	ias_kmh = speed * sqrt(maxf(density_kg_m3 / data.sea_level_density, ZERO)) * KMH_PER_MPS

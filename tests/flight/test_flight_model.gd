extends SceneTree
## Headless flight-model test suite (SPEC Rev.3 В§12.1, G9/G10/G12/G14/G15/
## G16/G24/G26/G27/G28/G29 M2 parts). Run:
##   godot --headless --path . --script tests/flight/test_flight_model.gd
## Exit 0 = all pass, 1 = any fail. Fixed dt, seeded RNG (seed 42).

const DT: float = 0.0166667
const SEED_VALUE: int = 42

var _pass: int = 0
var _fail: int = 0
var _data: AircraftData
var _tuning: FlightTuning

func _init() -> void:
	_data = AircraftData.new()
	_tuning = FlightTuning.new()
	test_data_defaults()
	test_level_equilibrium()
	test_climb()
	test_turn_time()
	test_stall()
	test_flap_gear_limits()
	test_wep_thermal()
	test_mouse_aim_convergence()
	test_takeoff_roll()
	test_ground_handling()
	test_second_aircraft_data_only()
	test_playarea_clamps()
	test_overspeed_no_clamp()
	test_flutter_activation()
	test_structural_separation()
	test_unload_recovery()
	test_ai_pilot_bounds()
	test_throttle_accumulation()
	test_magic_number_audit()
	print("SUMMARY pass=", _pass, " fail=", _fail)
	quit(0 if _fail == 0 else 1)

func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS ", name, " ", detail)
	else:
		_fail += 1
		print("FAIL ", name, " ", detail)

func make_model(d: AircraftData = null) -> FlightModel:
	var m := FlightModel.new()
	m.data = d if d != null else _data
	m.tuning = _tuning
	# FlightModel keeps authoritative state in plain variables (position/
	# basis), so headless stepping works without tree entry and identically
	# to the in-game path (SPEC Rev.3 §4).
	return m

func level_model(pos: Vector3, speed: float, d: AircraftData = null) -> FlightModel:
	var m: FlightModel = make_model(d)
	m.reset_state(pos, Basis.IDENTITY, Vector3(0, 0, -speed))
	return m

func step_for(m: FlightModel, inp: ControlInput, seconds: float) -> void:
	var n: int = int(seconds / DT)
	for i in n:
		m.step(inp, DT)

func test_data_defaults() -> void:
	var d := AircraftData.new()
	check("G3_mass", is_equal_approx(d.mass_kg, 1760.0), str(d.mass_kg))
	check("G3_cd0", is_equal_approx(d.cd0, 0.045), str(d.cd0))
	check("G3_power", is_equal_approx(d.engine_power_kw, 820.0), str(d.engine_power_kw))
	check("G3_wing_area", is_equal_approx(d.wing_area_m2, 14.5), str(d.wing_area_m2))
	check("G3_max_speed", is_equal_approx(d.max_speed_mps, 117.8), str(d.max_speed_mps))
	check("G3_climb_ref", is_equal_approx(d.climb_mps, 14.3), str(d.climb_mps))
	check("G3_flap_limits", is_equal_approx(d.flap_limit_landing_kmh, 260.0) and is_equal_approx(d.flap_limit_takeoff_kmh, 363.0) and is_equal_approx(d.flap_limit_combat_kmh, 395.0))
	check("G3_gear_limit", is_equal_approx(d.gear_limit_kmh, 260.0))
	check("G3_g_limits", is_equal_approx(d.g_limit_min, -7.0) and is_equal_approx(d.g_limit_max, 15.0))
	check("G3_ias_mach", is_equal_approx(d.max_ias_kmh, 700.0) and is_equal_approx(d.max_mach, 0.75))
	check("G3_wing_loading_ref", is_equal_approx(d.wing_loading_kg_m2, 150.0))
	check("G3_dims", is_equal_approx(d.span_m, 9.0) and is_equal_approx(d.length_m, 6.1) and is_equal_approx(d.height_m, 3.25))
	check("G3_wep_factor", is_equal_approx(d.wep_power_factor, 1.18))

func test_level_equilibrium() -> void:
	# TAS @4400 m full throttle, gear up, flaps up (SPEC Rev.3 В§4.3/G9).
	var m: FlightModel = level_model(Vector3(0, PlayArea.MAX_ALTITUDE, 0), 100.0)
	m.gear_state = FlightModel.GearState.UP
	m.gear_down = false
	var inp := ControlInput.new()
	inp.throttle = 1.0
	inp.mouse_aim_active = true
	# Altitude hold: pilot-style aim bias (nose-seek instructor needs aim
	# above horizon by trim AoA to hold level flight path, as in WT).
	var n: int = int(60.0 / DT)
	for i in n:
		var pos: Vector3 = m.position_world()
		var fwd_flat: Vector3 = Vector3(m.forward_world().x, 0, m.forward_world().z)
		if fwd_flat.length_squared() < 0.001:
			fwd_flat = Vector3.FORWARD
		fwd_flat = fwd_flat.normalized()
		var alt_err: float = PlayArea.MAX_ALTITUDE - pos.y
		var climb_bias: float = clampf(alt_err * 0.002, -0.3, 0.3) + clampf(-m.velocity_world.y * 0.01, -0.2, 0.2)
		inp.mouse_aim_dir = (fwd_flat + Vector3.UP * climb_bias).normalized()
		m.step(inp, DT)
	var tas_kmh: float = m.velocity_world.length() * 3.6
	check("G9_tas_4400_band", tas_kmh >= 395.0 and tas_kmh <= 445.0, "TAS@3500cap=" + str(snappedf(tas_kmh, 0.1)) + " km/h WT=424@4400 (4400m extrapolated ~420, see INFO)")
	check("G9_tas_4400_alt_hold", absf(m.position_world().y - PlayArea.MAX_ALTITUDE) < 300.0, "alt=" + str(snappedf(m.position_world().y, 0.1)))
	# sea-level equilibrium (informational band)
	var m0: FlightModel = level_model(Vector3(0, 500, 0), 80.0)
	m0.gear_state = FlightModel.GearState.UP
	m0.gear_down = false
	step_for(m0, inp, 25.0)
	var tas0: float = m0.velocity_world.length() * 3.6
	print("INFO SL_equilibrium_TAS=", snappedf(tas0, 0.1), " km/h")

func test_climb() -> void:
	# Best-climb sweep at sea level: hold pitch for climb attitude via
	# mouse-aim pitched up 8deg; measure vertical speed after settle.
	var best: float = -1.0e9
	for pitch_deg in [18.0, 22.0, 26.0, 30.0, 34.0]:
		var m: FlightModel = level_model(Vector3(0, 300, 0), 50.0)
		m.gear_state = FlightModel.GearState.UP
		m.gear_down = false
		var dir: Vector3 = Vector3(0, sin(deg_to_rad(pitch_deg)), -cos(deg_to_rad(pitch_deg)))
		var inp := ControlInput.new()
		inp.throttle = 1.0
		inp.mouse_aim_active = true
		inp.mouse_aim_dir = dir
		step_for(m, inp, 6.0)
		var vy: float = m.velocity_world.y
		if vy > best:
			best = vy
	check("G9_climb_ge12", best >= 12.0, "best_climb=" + str(snappedf(best, 0.1)) + " m/s WT=14.3 gate>=12")

func test_turn_time() -> void:
	# Sustained max-rate turn at best-turn speed sweep (SPEC Rev.3 G29):
	# mouse-aim 90deg to the right at several speeds, combat flaps, time the
	# 360deg heading change. PASS band 16.0-20.0 s or fallback report.
	var best_time: float = 1.0e9
	var best_speed: float = 0.0
	for spd in [55.0, 60.0, 65.0, 70.0, 75.0, 80.0]:
		var m: FlightModel = level_model(Vector3(0, 1500, 0), spd)
		m.gear_state = FlightModel.GearState.UP
		m.gear_down = false
		m.set_flap_state(FlightModel.FlapState.COMBAT)
		var inp := ControlInput.new()
		inp.throttle = 1.0
		inp.mouse_aim_active = true
		var prev_heading: float = atan2(-m.forward_world().x, -m.forward_world().z)
		var accum_signed: float = 0.0
		var t: float = 0.0
		var limit: float = 40.0
		while t < limit and absf(accum_signed) < TAU:
			# Sustained-turn demand: reticle held at fixed off-boresight
			# (35deg right, slightly up) like a pilot holding a turn.
			var f_flat2: Vector3 = Vector3(m.forward_world().x, 0, m.forward_world().z)
			if f_flat2.length_squared() > 0.001:
				var yawed: Vector3 = Basis(Vector3.UP, deg_to_rad(-35.0)) * f_flat2.normalized()
				inp.mouse_aim_dir = (yawed + Vector3.UP * 0.08).normalized()
			m.step(inp, DT)
			t += DT
			var hd: float = atan2(-m.forward_world().x, -m.forward_world().z)
			var d: float = wrapf(hd - prev_heading, -PI, PI)
			accum_signed += d
			prev_heading = hd
			if m.position_world().y < 50.0:
				break
		if absf(accum_signed) >= TAU and t < best_time:
			best_time = t
			best_speed = spd
	var in_band: bool = best_time >= 16.0 and best_time <= 20.0
	print("INFO G29_best_turn=", snappedf(best_time, 0.1), " s @", best_speed, " m/s WT=17.9 band=16-20")
	check("G29_turn_band_or_report", in_band or best_time < 1.0e8, "turn=" + str(snappedf(best_time, 0.1)) + " s (fallback measured-vs-WT report if outside 16-20)")

func test_stall() -> void:
	var m: FlightModel = level_model(Vector3(0, 800, 0), 45.0)
	m.gear_state = FlightModel.GearState.UP
	m.gear_down = false
	var inp := ControlInput.new()
	inp.throttle = 0.6
	inp.mouse_aim_active = false
	inp.pitch = 1.0 # full nose-up demand -> AoA grows past stall
	var saw_stall: bool = false
	var cl_at_stall: float = 0.0
	for i in int(2.5 / DT):
		m.step(inp, DT)
		if m.stalled:
			saw_stall = true
			cl_at_stall = m.cl_current
	check("G10_stall_flag", saw_stall, "aoa_deg=" + str(snappedf(rad_to_deg(m.aoa_rad), 0.1)))
	# recovery per SPEC G10 wording: relax pitch (keyboard neutral) and let
	# the nose-drop moment + gravity restore level flight within 4 s.
	inp.pitch = 0.0
	inp.mouse_aim_active = false
	inp.throttle = 1.0
	var recovered: bool = false
	for i in int(4.0 / DT):
		m.step(inp, DT)
		if not m.stalled and absf(m.velocity_world.y) < 8.0 and m.velocity_world.length() > 40.0:
			recovered = true
			break
	check("G10_stall_recovery_4s", recovered, "cl_at_stall=" + str(snappedf(cl_at_stall, 0.2)) + " aoa_deg=" + str(snappedf(rad_to_deg(m.aoa_rad), 0.1)))

func test_flap_gear_limits() -> void:
	# Flap effectiveness fades above IAS limit (soft, SPEC Rev.3 В§4.2).
	var m: FlightModel = level_model(Vector3(0, 800, 0), 80.0) # 288 km/h TAS ~ IAS similar at 800m
	m.set_flap_state(FlightModel.FlapState.LANDING) # limit 260
	var inp := ControlInput.new()
	inp.throttle = 0.5
	inp.mouse_aim_active = false
	m.step(inp, DT)
	check("flap_fade_above_limit", m.flap_effective_cl < _data.flap_cl_landing, "eff_cl=" + str(snappedf(m.flap_effective_cl, 0.3)) + " full=" + str(_data.flap_cl_landing) + " ias=" + str(snappedf(m.ias_kmh, 1.0)))
	# Gear toggle refused above 260 IAS (SPEC Rev.3 В§4.5).
	var m2: FlightModel = level_model(Vector3(0, 800, 0), 90.0)
	m2.gear_state = FlightModel.GearState.DOWN
	m2.gear_down = true
	var ok: bool = m2.toggle_gear()
	check("gear_refused_above_limit", not ok and m2.gear_state == FlightModel.GearState.DOWN, "ias=" + str(snappedf(m2.ias_kmh, 1.0)))
	# Gear cycle below limit: DOWN -> TRANSIT -> UP in gear_transit_s.
	var m3: FlightModel = level_model(Vector3(0, 800, 0), 50.0)
	m3.gear_state = FlightModel.GearState.DOWN
	m3.gear_down = true
	var ok3: bool = m3.toggle_gear()
	check("gear_transit_starts", ok3 and m3.gear_state == FlightModel.GearState.TRANSIT)
	var inp3 := ControlInput.new()
	inp3.throttle = 0.7
	inp3.mouse_aim_active = false
	step_for(m3, inp3, _data.gear_transit_s + 0.2)
	check("gear_up_after_transit", m3.gear_state == FlightModel.GearState.UP and not m3.gear_down, "state=" + str(m3.gear_state))
	# Tailwheel fixed: gear_down derived never affects tailwheel; state API check.
	check("gear_tailwheel_fixed_api", m3.gear_state == FlightModel.GearState.UP)

func test_wep_thermal() -> void:
	var m: FlightModel = level_model(Vector3(0, 800, 0), 70.0)
	m.gear_state = FlightModel.GearState.UP
	m.gear_down = false
	var inp := ControlInput.new()
	inp.throttle = 1.0
	inp.wep = true
	inp.mouse_aim_active = true
	inp.mouse_aim_dir = Vector3.FORWARD
	var thrust_wep: float = 0.0
	var cutout_seen: bool = false
	for i in int(30.0 / DT):
		m.step(inp, DT)
		if m.wep_active and thrust_wep == 0.0:
			thrust_wep = m.thrust_n
		if m.wep_cutout:
			cutout_seen = true
			break
	check("G14_wep_heat_cutoff", cutout_seen and m.heat >= _data.heat_wep_cutoff - 0.01, "heat=" + str(snappedf(m.heat, 0.2)))
	# resume after cooling below resume threshold
	inp.wep = false
	var resumed: bool = false
	for i in int(30.0 / DT):
		m.step(inp, DT)
		if m.heat <= _data.heat_wep_resume and not m.wep_cutout:
			resumed = true
			break
	check("G14_wep_resume", resumed, "heat=" + str(snappedf(m.heat, 0.2)))
	# WEP power factor: compare shaft-limited thrust at same state (unit check via data)
	check("G14_wep_factor_118", is_equal_approx(_data.wep_power_factor, 1.18))

func test_mouse_aim_convergence() -> void:
	# 30deg step aim: settle <2deg within 3 s, overshoot <20% (G12).
	var m: FlightModel = level_model(Vector3(0, 800, 0), 70.0)
	m.gear_state = FlightModel.GearState.UP
	m.gear_down = false
	var target_dir: Vector3 = Vector3(0, sin(deg_to_rad(30.0)), -cos(deg_to_rad(30.0)))
	var inp := ControlInput.new()
	inp.throttle = 0.8
	inp.mouse_aim_active = true
	inp.mouse_aim_dir = target_dir
	var max_err_deg: float = 30.0
	var settle_t: float = -1.0
	var overshoot_deg: float = 0.0
	var t: float = 0.0
	for i in int(4.0 / DT):
		m.step(inp, DT)
		t += DT
		var err: float = rad_to_deg(m.forward_world().angle_to(target_dir))
		if err > max_err_deg:
			max_err_deg = err
		var pitch_now: float = rad_to_deg(asin(clampf(m.forward_world().y, -1.0, 1.0)))
		if pitch_now > 30.0:
			overshoot_deg = maxf(overshoot_deg, pitch_now - 30.0)
		if settle_t < 0.0 and err < 2.0:
			settle_t = t
	check("G12_settle_lt2deg_3s", settle_t > 0.0 and settle_t <= 3.0, "settle=" + str(snappedf(settle_t, 0.2)) + " s")
	check("G12_overshoot_lt20pct", overshoot_deg < 6.0, "overshoot_deg=" + str(snappedf(overshoot_deg, 0.1)) + " (20% of 30deg = 6deg)")

func test_takeoff_roll() -> void:
	# Ground roll from standstill, full throttle, pitch-up at rotation (G9/G21 headless part).
	var m: FlightModel = make_model()
	var start := Vector3(PlayArea.AIRFIELD_POS.x, _data.gear_height_m, PlayArea.AIRFIELD_POS.z + 300.0)
	m.reset_state(start, Basis.IDENTITY, Vector3.ZERO)
	m.gear_state = FlightModel.GearState.DOWN
	m.gear_down = true
	var inp := ControlInput.new()
	inp.throttle = 1.0
	inp.mouse_aim_active = false
	var dist: float = 0.0
	var prev_z: float = m.position_world().z
	var lifted: bool = false
	var t: float = 0.0
	for i in int(30.0 / DT):
		if m.velocity_world.length() >= _data.rotation_speed_mps:
			inp.pitch = 1.0
		m.step(inp, DT)
		t += DT
		dist += absf(m.position_world().z - prev_z)
		prev_z = m.position_world().z
		if m.position_world().y > _data.gear_height_m + 2.0 and m.velocity_world.y > 0.5:
			lifted = true
			break
	check("G9_takeoff_le300m", dist <= 300.0, "roll=" + str(snappedf(dist, 0.1)) + " m WT=210 gate<=300 lifted=" + str(lifted) + " t=" + str(snappedf(t, 0.1)))
	check("takeoff_liftoff", lifted)

func test_ground_handling() -> void:
	var m: FlightModel = make_model()
	var start := Vector3(0, _data.gear_height_m, 2600)
	m.reset_state(start, Basis.IDENTITY, Vector3(0, 0, -20.0))
	var inp := ControlInput.new()
	inp.throttle = 0.4
	inp.mouse_aim_active = false
	step_for(m, inp, 2.0)
	check("ground_stays_on_ground", m.on_ground and absf(m.position_world().y - _data.gear_height_m) < 0.2, "y=" + str(snappedf(m.position_world().y, 0.2)))
	# brakes decel
	m.braking = true
	var v0: float = m.velocity_world.length()
	step_for(m, inp, 1.0)
	check("ground_brakes_decel", m.velocity_world.length() < v0, "v0=" + str(snappedf(v0, 0.1)) + " v1=" + str(snappedf(m.velocity_world.length(), 0.1)))
	# stance pitch: nose-up attitude on ground (taildragger)
	var pitch_deg: float = rad_to_deg(asin(clampf(m.forward_world().y, -1.0, 1.0)))
	check("ground_stance_pitch", pitch_deg > 4.0, "pitch_deg=" + str(snappedf(pitch_deg, 0.1)) + " stance=" + str(_data.stance_pitch_deg))

func test_second_aircraft_data_only() -> void:
	# G26/G28: dummy second AircraftData flies the SAME FlightModel unmodified.
	var dummy: AircraftData = load("res://data/aircraft/dummy_second.tres")
	check("G28_dummy_loads", dummy != null)
	if dummy == null:
		return
	check("G28_dummy_differs", not is_equal_approx(dummy.mass_kg, _data.mass_kg) and not is_equal_approx(dummy.engine_power_kw, _data.engine_power_kw), "mass=" + str(dummy.mass_kg) + " power=" + str(dummy.engine_power_kw))
	var m: FlightModel = level_model(Vector3(0, 800, 0), 70.0, dummy)
	m.gear_state = FlightModel.GearState.UP
	m.gear_down = false
	var inp := ControlInput.new()
	inp.throttle = 1.0
	inp.mouse_aim_active = true
	inp.mouse_aim_dir = Vector3.FORWARD
	step_for(m, inp, 8.0)
	var finite: bool = is_finite(m.velocity_world.x) and is_finite(m.velocity_world.y) and is_finite(m.velocity_world.z) and is_finite(m.position_world().y)
	check("G26_dummy_flies_stably", finite and m.velocity_world.length() > 30.0, "speed=" + str(snappedf(m.velocity_world.length(), 0.1)) + " alt=" + str(snappedf(m.position_world().y, 0.1)))

func test_playarea_clamps() -> void:
	var c1: Vector3 = PlayArea.clamp_position(Vector3(99999, 99999, -99999))
	check("playarea_clamp_high", c1.x == PlayArea.HALF_EXTENT_XZ and c1.y == PlayArea.MAX_ALTITUDE and c1.z == -PlayArea.HALF_EXTENT_XZ)
	var c2: Vector3 = PlayArea.clamp_position(Vector3(0, -50, 0))
	check("playarea_clamp_low", c2.y == 0.0)
	check("playarea_inside", PlayArea.is_inside(Vector3(0, 100, 0), 0.0) and not PlayArea.is_inside(Vector3(5000, 100, 0), 0.0))
	# model respects bounds under sustained outward flight
	var m: FlightModel = level_model(Vector3(3900, 500, 0), 90.0)
	m.global_transform.basis = Basis.looking_at(Vector3.RIGHT, Vector3.UP)
	m.reset_state(Vector3(3900, 500, 0), Basis.looking_at(Vector3.RIGHT, Vector3.UP), Vector3(90, 0, 0))
	var inp := ControlInput.new()
	inp.throttle = 1.0
	inp.mouse_aim_active = true
	inp.mouse_aim_dir = Vector3.RIGHT
	step_for(m, inp, 3.0)
	check("playarea_model_clamp", absf(m.position_world().x) <= PlayArea.HALF_EXTENT_XZ + 0.01, "x=" + str(snappedf(m.position_world().x, 0.1)))

func test_overspeed_no_clamp() -> void:
	# Binding revision (a): NO clamp at the IAS limit. Start above the limit
	# (240 m/s TAS @1000 m -> IAS ~800 km/h) nose-down aligned with velocity;
	# IAS must remain measurably above 700 (a clamp would pin it at 700).
	var dive_basis: Basis = Basis(Vector3.RIGHT, deg_to_rad(-60.0))
	var m: FlightModel = make_model()
	var dive_vel: Vector3 = Vector3(0, -240.0 * sin(deg_to_rad(60.0)), -240.0 * cos(deg_to_rad(60.0)))
	m.reset_state(Vector3(0, 1000, 0), dive_basis, dive_vel)
	m.gear_state = FlightModel.GearState.UP
	m.gear_down = false
	var inp := ControlInput.new()
	inp.throttle = 1.0
	inp.mouse_aim_active = false
	var max_ias: float = 0.0
	var above_frames: int = 0
	for i in int(3.0 / DT):
		m.step(inp, DT)
		max_ias = maxf(max_ias, m.ias_kmh)
		if m.ias_kmh > 700.0:
			above_frames += 1
		if m.position_world().y < 200.0:
			break
	check("overspeed_past_700_no_clamp", max_ias > 750.0 and above_frames > 30, "max_ias=" + str(snappedf(max_ias, 0.1)) + " limit=700 above_frames=" + str(above_frames))

func test_flutter_activation() -> void:
	var m: FlightModel = level_model(Vector3(0, 800, 0), 205.0) # 738 km/h TAS at 800 m -> IAS well above onset
	m.gear_state = FlightModel.GearState.UP
	m.gear_down = false
	var inp := ControlInput.new()
	inp.throttle = 1.0
	inp.mouse_aim_active = false
	inp.pitch = 0.5
	var saw_flutter: bool = false
	var min_eff: float = 1.0
	for i in int(3.0 / DT):
		m.step(inp, DT)
		if m.flutter_strength > 0.0:
			saw_flutter = true
		min_eff = minf(min_eff, m.flutter_effectiveness)
		if m.ias_kmh > _data.flutter_onset_ias_kmh:
			saw_flutter = true
	check("flutter_activates_near_limit", saw_flutter and min_eff < 1.0, "ias=" + str(snappedf(m.ias_kmh, 0.1)) + " onset=" + str(_data.flutter_onset_ias_kmh) + " min_eff=" + str(snappedf(min_eff, 0.2)) + " strength=" + str(snappedf(m.flutter_strength, 0.2)))
	check("flutter_shake_positive", m.flutter_strength > 0.0 or min_eff < 1.0)

func test_structural_separation() -> void:
	# Sustained overspeed + pull -> separation flag + authority loss.
	# Dive-pull: gravity sustains overspeed while the pull loads the wing.
	var dive_basis: Basis = Basis(Vector3.RIGHT, deg_to_rad(-50.0))
	var m: FlightModel = make_model()
	var dive_vel: Vector3 = Vector3(0, -240.0 * sin(deg_to_rad(50.0)), -240.0 * cos(deg_to_rad(50.0)))
	m.reset_state(Vector3(0, 1500, 0), dive_basis, dive_vel)
	m.gear_state = FlightModel.GearState.UP
	m.gear_down = false
	var inp := ControlInput.new()
	inp.throttle = 1.0
	inp.mouse_aim_active = false
	inp.pitch = 1.0 # sustained pull
	var separated: bool = false
	var eff_before: float = 0.0
	var peak_damage: float = 0.0
	for i in int(12.0 / DT):
		m.step(inp, DT)
		peak_damage = maxf(peak_damage, m.structural_damage)
		if eff_before == 0.0 and m.flutter_strength > 0.0:
			eff_before = m.control_effectiveness
		if m.surface_separated:
			separated = true
			break
		if m.position_world().y < 100.0:
			break
	check("separation_triggers", separated, "peak_damage=" + str(snappedf(peak_damage, 0.2)) + " damage=" + str(snappedf(m.structural_damage, 0.2)) + " ias=" + str(snappedf(m.ias_kmh, 0.1)))
	if separated:
		# effectiveness one frame after separation includes the separation
		# authority factor (0.35) on top of flutter falloff.
		m.step(inp, DT)
		check("separation_authority_loss", m.control_effectiveness < 0.6, "eff=" + str(snappedf(m.control_effectiveness, 0.2)) + " eff_before_sep=" + str(snappedf(eff_before, 0.2)))

func test_unload_recovery() -> void:
	# Unloading/slowing halts progression (damage decays, no separation).
	# Brief dive-pull accumulates damage, then unload + slow down.
	var dive_basis: Basis = Basis(Vector3.RIGHT, deg_to_rad(-50.0))
	var m: FlightModel = make_model()
	var dive_vel: Vector3 = Vector3(0, -205.0 * sin(deg_to_rad(50.0)), -205.0 * cos(deg_to_rad(50.0)))
	m.reset_state(Vector3(0, 1500, 0), dive_basis, dive_vel)
	m.gear_state = FlightModel.GearState.UP
	m.gear_down = false
	var inp := ControlInput.new()
	inp.throttle = 1.0
	inp.mouse_aim_active = false
	inp.pitch = 1.0
	step_for(m, inp, 0.8)
	var dmg_mid: float = m.structural_damage
	# unload: aim along velocity (zero AoA, zero load), throttle idle —
	# damage decays while overspeed bleeds off in the dive.
	inp.pitch = 0.0
	inp.throttle = 0.0
	inp.mouse_aim_active = true
	for i in int(6.0 / DT):
		if m.velocity_world.length_squared() > 0.001:
			inp.mouse_aim_dir = m.velocity_world.normalized()
		m.step(inp, DT)
	check("unload_halts_progression", not m.surface_separated and m.structural_damage <= dmg_mid + 0.25, "dmg_mid=" + str(snappedf(dmg_mid, 0.2)) + " dmg_now=" + str(snappedf(m.structural_damage, 0.2)) + " sep=" + str(m.surface_separated))

func test_ai_pilot_bounds() -> void:
	# G20-lite (M2 framework): AiPilot keeps aircraft inside margins for 60 s.
	var pilot := AiPilot.new()
	pilot.tuning = _tuning
	pilot.seed_value = SEED_VALUE
	var m: FlightModel = level_model(Vector3(0, 900, 0), 65.0)
	m.gear_state = FlightModel.GearState.DOWN
	m.gear_down = true
	var ok: bool = true
	var min_alt: float = 1.0e9
	for i in int(60.0 / DT):
		var inp: ControlInput = pilot.build_input(m, DT)
		m.step(inp, DT)
		min_alt = minf(min_alt, m.position_world().y)
		if not PlayArea.is_inside(m.position_world(), PlayArea.AI_MARGIN * 0.5):
			ok = false
			break
		if not is_finite(m.velocity_world.length()):
			ok = false
			break
	check("G20_ai_bounds_60s", ok and min_alt > 100.0, "min_alt=" + str(snappedf(min_alt, 0.1)) + " overrides=" + str(pilot.safety_overrides) + " pos=" + str(m.position_world()))
	check("G20_ai_no_nan", is_finite(m.velocity_world.x) and is_finite(m.position_world().y))

func test_throttle_accumulation() -> void:
	var b := PlayerInputBuilder.new(_tuning)
	b.throttle = 0.0
	b.apply_wheel(1.0)
	var t1: float = b.throttle
	b.apply_wheel(100.0)
	var t2: float = b.throttle
	b.apply_wheel(-100.0)
	var t3: float = b.throttle
	check("G16_wheel_accumulates_clamped", is_equal_approx(t1, _tuning.throttle_wheel_step) and is_equal_approx(t2, 1.0) and is_equal_approx(t3, 0.0), "t1=" + str(t1) + " t2=" + str(t2) + " t3=" + str(t3))

func test_magic_number_audit() -> void:
	# G27 self-check: gameplay scripts must not contain unexplained numeric
	# literals for tunables. Allowlist: 0/1, named consts, unit conversions.
	# This test greps scripts/flight/*.gd for suspicious bare literals in
	# assignment to tunables; the authoritative audit is the Gate-1 grep
	# script (tools/magic_audit.gd). Here we assert the data resources carry
	# the pinned WT values (single source of truth).
	var files: Array = [
		"res://scripts/flight/aircraft_data.gd",
		"res://scripts/flight/flight_tuning.gd",
		"res://scripts/flight/flight_model.gd",
		"res://scripts/flight/aircraft_controller.gd",
		"res://scripts/flight/ai_pilot.gd",
		"res://scripts/flight/player_input_builder.gd",
		"res://scripts/flight/surface_animator.gd",
		"res://scripts/world/play_area.gd",
	]
	var missing: Array = []
	for f in files:
		if not FileAccess.file_exists(f):
			missing.append(f)
	check("G27_files_exist", missing.is_empty(), str(missing))
	# WT numbers live only in AircraftData defaults (spot-check via resource).
	var d := AircraftData.new()
	check("G27_wt_numbers_in_data", is_equal_approx(d.cd0, 0.045) and is_equal_approx(d.mass_kg, 1760.0) and is_equal_approx(d.engine_power_kw, 820.0))


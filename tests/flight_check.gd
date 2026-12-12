extends SceneTree
## Headless flight calibration check (flight worker).
## Run: Godot --headless --path . -s res://tests/flight_check.gd
## (or --script). Prints measured numbers for tuning against WT RB canon:
##   level speed @4400 m -> 424 km/h TAS
##   climb (max ROC at sea level, full throttle) -> 14.3 m/s
##   sustained level turn (360 deg) -> 17.9 s
##   takeoff run (gear down, takeoff flaps, full throttle) -> 210 m
## Plus contract smoke checks: get_state keys, soft limits (no speed clamp),
## WEP thermal cutoff, stall nose-drop, muzzle transforms, pivot presence.
##
## The sims drive FlightModel directly with synthetic FlightCommands via a
## tiny PD autopilot (pitch to hold speed/altitude, roll to bank), exactly
## like TargetPilot will. No Input, no scene tree physics needed.

const DT: float = 1.0 / 60.0
const KMH_PER_MPS: float = 3.6

var _data: Resource
var _failures: int = 0

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	_data = load("res://resources/i16_type24.tres") as Resource
	if _data == null:
		_data = load("res://resources/AircraftData.gd").new()
		print("FLIGHT_CHECK WARN: tres load failed, using defaults")
	print("FLIGHT_CHECK begin cd0=", _data.cd0, " power_kw=", _data.engine_power_kw,
		" flap_cd_combat=", _data.flap_cd_combat)
	_test_level_speed_4400()
	_test_climb()
	_test_turn()
	_test_takeoff()
	_test_contracts()
	_test_soft_limits()
	_test_wep_thermal()
	_test_stall()
	_test_fuel()
	print("FLIGHT_CHECK done failures=", _failures)
	quit(_failures)

func _check(name: String, ok: bool, detail: String) -> void:
	print(("PASS " if ok else "FAIL ") + name + " " + detail)
	if not ok:
		_failures += 1

func _make_model(pos: Vector3, basis: Basis, vel: Vector3) -> Node3D:
	var m: Node3D = load("res://scripts/flight/FlightModel.gd").new()
	m.data = _data
	m.set_physics_process(false)
	root.add_child(m)
	m.reset_state(pos, basis, vel)
	return m

func _cmd() -> RefCounted:
	var c: RefCounted = load("res://scripts/input/FlightCommand.gd").new()
	c.throttle = 1.0
	c.flaps = 0
	c.gear_down = false
	return c

## PD pitch to hold target speed: faster than target -> pitch up
## (trade speed for altitude); slower -> pitch down (dive to gain).
func _pitch_for_speed(m: Node3D, target_ms: float, gain: float = 0.02) -> float:
	var err: float = m.velocity_world.length() - target_ms
	return clampf(err * gain, -1.0, 1.0)

## Pitch demand to hold a target AoA (deg): nose-up when below target.
func _pitch_for_aoa(m: Node3D, target_deg: float, gain: float = 0.06) -> float:
	var err: float = target_deg - rad_to_deg(float(m.get("aoa_rad")))
	return clampf(err * gain, -1.0, 1.0)

## Pitch demand to hold altitude via vertical-speed feedback (gentle).
func _pitch_for_altitude(m: Node3D, target_alt: float) -> float:
	var alt_err: float = target_alt - float(m.call("position_world").y)
	var vy: float = float(m.get("velocity_world").y)
	return clampf(alt_err * 0.0015 - vy * 0.015, -0.3, 0.3)

func _test_level_speed_4400() -> void:
	# Hands-off trim flight (pitch=0): the aircraft settles at its trim
	# speed/altitude band; measure TAS after settling. This is the WT
	# "max speed at altitude" condition (full throttle, level).
	var m: Node3D = _make_model(Vector3(0, 4400, 0), Basis.IDENTITY, Vector3(0, 0, -100))
	var cmd: RefCounted = _cmd()
	var last_speed: float = 0.0
	for i in range(60 * 60):
		cmd.pitch = _pitch_for_altitude(m, 4400.0)
		m.step(cmd, DT)
		last_speed = m.velocity_world.length()
	var tas_kmh: float = last_speed * KMH_PER_MPS
	var alt: float = m.position_world().y
	print("LEVEL4400 tas_kmh=", snappedf(tas_kmh, 0.1), " alt=", snappedf(alt, 0.1),
		" ias_kmh=", snappedf(m.ias_kmh, 0.1), " mach=", snappedf(m.mach, 0.3))
	_check("level_424_at_4400", absf(tas_kmh - 424.0) < 25.0 and absf(alt - 4400.0) < 250.0,
		"tas=" + str(snappedf(tas_kmh, 1.0)) + " target=424")
	m.queue_free()

func _test_climb() -> void:
	# Max ROC: sweep Vy candidates, measure steady vertical speed at SL.
	var best_roc: float = -1.0
	var best_vy: float = 0.0
	for vy_kmh in [170.0, 190.0, 210.0, 230.0, 250.0]:
		var vy: float = vy_kmh / KMH_PER_MPS
		var m: Node3D = _make_model(Vector3(0, 300, 0), Basis.IDENTITY, Vector3(0, 0, -vy))
		var cmd: RefCounted = _cmd()
		var y0: float = 0.0
		var t0: float = 0.0
		for i in range(60 * 20):
			# Climb at Vy: pitch to hold speed at Vy. Nose-up bias is
			# small; the speed error term dominates (unlike AoA-hold,
			# which zooms and stalls). AoA guard caps the nose-up demand.
			var spd: float = float(m.get("velocity_world").length())
			var aoa_now: float = rad_to_deg(float(m.get("aoa_rad")))
			var pitch: float = clampf(0.12 + (spd - vy) * 0.02, -0.5, 0.7)
			if aoa_now > 11.0:
				pitch = clampf(pitch - (aoa_now - 11.0) * 0.10, -0.5, 0.7)
			cmd.pitch = pitch
			m.step(cmd, DT)
			if i == 60 * 8:
				y0 = m.position_world().y
				t0 = float(i) * DT
		var roc: float = (m.position_world().y - y0) / maxf(float(60 * 20) * DT - t0, DT)
		if roc > best_roc:
			best_roc = roc
			best_vy = vy_kmh
		print("CLIMB vy_kmh=", vy_kmh, " roc=", snappedf(roc, 2), " alt_end=", snappedf(m.position_world().y, 0.0))
		m.queue_free()
	print("CLIMB best roc=", snappedf(best_roc, 2), " at vy_kmh=", best_vy, " target=14.3")
	_check("climb_14_3", absf(best_roc - 14.3) < 3.5, "roc=" + str(snappedf(best_roc, 2)))

func _test_turn() -> void:
	# Sustained level turn: bank 68 deg, AoA-hold pitch with altitude
	# trim, time 360 deg of heading. Heading from the VELOCITY vector
	# (the flight path), not the nose. (55 deg bank at 55 m/s gives
	# ~27 s by t = 2*pi*V/(g*tan(phi)); the WT 17.9 s figure is the
	# steep-bank sustained turn at ~230 km/h.)
	var m: Node3D = _make_model(Vector3(0, 800, 0), Basis.IDENTITY, Vector3(0, 0, -55))
	var cmd: RefCounted = _cmd()
	var turn_time: float = -1.0
	var prev_heading: float = 0.0
	var accum: float = 0.0
	var target_bank: float = deg_to_rad(68.0)
	for i in range(60 * 60):
		var vel: Vector3 = m.velocity_world
		var heading: float = atan2(-vel.x, -vel.z)
		if i > 0:
			var dh: float = wrapf(heading - prev_heading, -PI, PI)
			if i > 60 * 3:
				accum += absf(dh)
		prev_heading = heading
		# Roll PD toward bank (right turn): rate demand from bank error.
		# FlightCommand.roll is a RATE demand in this model (p_des), so a
		# P-controller on bank angle with moderate gain holds the bank.
		var up: Vector3 = m.get("basis_y")
		var right: Vector3 = m.get("basis_x")
		var bank: float = atan2(-right.y, up.y)
		var bank_err: float = wrapf(target_bank - bank, -PI, PI)
		cmd.roll = clampf(bank_err * 1.2, -0.7, 0.7)
		# Pitch: AoA-hold (12 deg target) with altitude trim. A pure
		# altitude PD either saturates (weak gains) or lets the aircraft
		# accelerate out of the turn (strong gains); AoA-hold + alt trim
		# keeps the sustained-turn condition the WT figure assumes
		# (probe: bank 68 deg -> 18.1 s, alt loss ~60 m).
		var aoa_now: float = rad_to_deg(float(m.get("aoa_rad")))
		var pitch_cmd: float = clampf((12.0 - aoa_now) * 0.08, -0.6, 0.9)
		var alt_err: float = 800.0 - float(m.position_world().y)
		var vy_now: float = float(m.velocity_world.y)
		cmd.pitch = clampf(pitch_cmd + alt_err * 0.004 - vy_now * 0.03, -0.6, 0.95)
		m.step(cmd, DT)
		if accum >= TAU and turn_time < 0.0:
			turn_time = float(i - 60 * 3) * DT
			break
	print("TURN time=", snappedf(turn_time, 2), " target=17.9 speed=", snappedf(m.velocity_world.length() * KMH_PER_MPS, 0.0),
		" alt=", snappedf(m.position_world().y, 0.0), " accum_deg=", snappedf(rad_to_deg(accum), 0))
	_check("turn_17_9", turn_time > 0.0 and absf(turn_time - 17.9) < 4.5, "t=" + str(snappedf(turn_time, 2)))
	m.queue_free()

func _test_takeoff() -> void:
	# Runway roll: gear down, takeoff flaps, full throttle, pitch up at speed.
	var stance: Basis = Basis(Vector3.RIGHT, deg_to_rad(_data.stance_pitch_deg))
	var m: Node3D = _make_model(Vector3(0, _data.gear_height_m, 0), stance, Vector3.ZERO)
	var cmd: RefCounted = _cmd()
	cmd.flaps = 1
	cmd.gear_down = true
	var liftoff_dist: float = -1.0
	var start_pos: Vector3 = m.position_world()
	for i in range(60 * 20):
		var spd: float = m.velocity_world.length()
		cmd.pitch = 1.0 if spd > 38.0 else 0.0
		m.step(cmd, DT)
		if not m.on_ground and m.position_world().y > _data.gear_height_m + 0.5:
			liftoff_dist = (m.position_world() - start_pos).length()
			break
	print("TAKEOFF dist=", snappedf(liftoff_dist, 0.0), " target=210 speed=", snappedf(m.velocity_world.length() * KMH_PER_MPS, 0.0))
	_check("takeoff_210", liftoff_dist > 0.0 and absf(liftoff_dist - 210.0) < 70.0, "d=" + str(snappedf(liftoff_dist, 0.0)))
	m.queue_free()

func _test_contracts() -> void:
	var scene: PackedScene = load("res://scenes/aircraft/Aircraft.tscn") as PackedScene
	_check("aircraft_scene_loads", scene != null, "")
	if scene == null:
		return
	var ac: Node3D = scene.instantiate() as Node3D
	root.add_child(ac)
	var cmd: RefCounted = _cmd()
	ac.command = cmd
	ac.step_physics(DT)
	var st: Dictionary = ac.get_state()
	var keys: Array = ["velocity", "ias_kmh", "mach", "altitude_m", "g_force", "aoa_deg",
		"throttle", "wep_active", "engine_temp", "flaps_state", "gear_down", "speed_ms"]
	var missing: Array = []
	for k in keys:
		if not st.has(k):
			missing.append(k)
	_check("get_state_keys", missing.is_empty(), "missing=" + str(missing))
	_check("state_types", st["velocity"] is Vector3 and st["flaps_state"] is int and st["gear_down"] is bool,
		"vel=" + str(st["velocity"]) + " flaps=" + str(st["flaps_state"]))
	var muzzles: Dictionary = ac.get_muzzle_transforms()
	var mnames: Array = ["MuzzleCowlL", "MuzzleCowlR", "MuzzleWingL", "MuzzleWingR"]
	var mmissing: Array = []
	for n in mnames:
		if not muzzles.has(n):
			mmissing.append(n)
	_check("muzzles_present", mmissing.is_empty(), "missing=" + str(mmissing) + " cowlL=" + str(muzzles.get("MuzzleCowlL", {})))
	# Pitch pivots exist (controller warns if missing; check via tree search).
	var pivots: Array = ["Prop", "FlapL", "FlapR", "AileronL", "AileronR", "Elevator", "Rudder", "GearL", "GearR", "GearTail"]
	var pmissing: Array = []
	for p in pivots:
		if _find_named(ac, p) == null:
			pmissing.append(p)
	_check("pivots_present", pmissing.is_empty(), "missing=" + str(pmissing))
	ac.queue_free()

func _find_named(root: Node, node_name: String) -> Node:
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.name == node_name and n is Node3D and not (n is VehicleWheel3D):
			return n
		for c in n.get_children():
			stack.append(c)
	return null

func _test_soft_limits() -> void:
	# Overspeed dive: speed must NOT be clamped; damage must accumulate.
	# Steep 75-deg dive from 5000 m: terminal IAS passes 700 km/h (soft
	# limit = flutter/drag/damage, never a clamp). Pitch holds AoA ~0
	# (nose on the velocity vector) via AoA feedback.
	var dive: Basis = Basis(Vector3.RIGHT, deg_to_rad(-75.0))
	var vel: Vector3 = Vector3(0, -sin(deg_to_rad(75.0)), -cos(deg_to_rad(75.0))) * 190.0
	var m: Node3D = _make_model(Vector3(0, 5000, 0), dive, vel)
	var cmd: RefCounted = _cmd()
	cmd.throttle = 0.0
	var max_ias: float = 0.0
	for i in range(60 * 20):
		cmd.pitch = clampf(_pitch_for_aoa(m, 0.0, 0.06), -0.6, 0.6)
		m.step(cmd, DT)
		max_ias = maxf(max_ias, m.ias_kmh)
		if m.position_world().y < 300.0:
			break
	print("SOFTLIMIT max_ias=", snappedf(max_ias, 0.0), " damage=", snappedf(m.structural_damage, 2),
		" flutter=", snappedf(m.flutter_strength, 2))
	_check("no_speed_clamp", max_ias > 700.0, "max_ias=" + str(snappedf(max_ias, 0.0)))
	_check("overspeed_damage", m.structural_damage > 0.0, "dmg=" + str(snappedf(m.structural_damage, 2)))
	m.queue_free()

func _test_wep_thermal() -> void:
	var m: Node3D = _make_model(Vector3(0, 500, 0), Basis.IDENTITY, Vector3(0, 0, -60))
	var cmd: RefCounted = _cmd()
	cmd.wep = true
	var saw_wep: bool = false
	var saw_cutout: bool = false
	for i in range(60 * 30):
		m.step(cmd, DT)
		if m.wep_active:
			saw_wep = true
		if m.wep_cutout:
			saw_cutout = true
			break
	print("WEP saw_active=", saw_wep, " saw_cutout=", saw_cutout, " heat=", snappedf(m.heat, 2))
	_check("wep_thermal_cutout", saw_wep and saw_cutout, "heat=" + str(snappedf(m.heat, 2)))
	m.queue_free()

func _test_stall() -> void:
	# Pull hard at low speed: AoA must exceed stall and nose must drop.
	var m: Node3D = _make_model(Vector3(0, 600, 0), Basis.IDENTITY, Vector3(0, 0, -42))
	var cmd: RefCounted = _cmd()
	cmd.pitch = 1.0
	var max_aoa: float = 0.0
	var saw_stall: bool = false
	for i in range(60 * 6):
		m.step(cmd, DT)
		max_aoa = maxf(max_aoa, rad_to_deg(m.aoa_rad))
		if m.stalled:
			saw_stall = true
		if m.position_world().y < 100.0:
			break
	print("STALL saw=", saw_stall, " max_aoa_deg=", snappedf(max_aoa, 1))
	_check("stall_breaks", saw_stall, "max_aoa=" + str(snappedf(max_aoa, 1)))
	m.queue_free()

func _test_fuel() -> void:
	# Fuel burn: 60 s at full throttle from a full tank; print litres used.
	# Then drain the tank: engine must produce no thrust (physics glide).
	var m: Node3D = _make_model(Vector3(0, 800, 0), Basis.IDENTITY, Vector3(0, 0, -55))
	var cmd: RefCounted = _cmd()
	var fuel0: float = float(m.get("fuel_l"))
	for i in range(60 * 60):
		m.step(cmd, DT)
	var used_60s: float = fuel0 - float(m.get("fuel_l"))
	print("FUEL60 used_l=", snappedf(used_60s, 0.1), " left_l=", snappedf(float(m.get("fuel_l")), 0.1),
		" capacity_l=", snappedf(fuel0, 0.1))
	_check("fuel_burn_60s", used_60s > 3.0 and used_60s < 15.0, "used=" + str(snappedf(used_60s, 0.1)))
	m.set("fuel_l", 0.0)
	m.set("fuel_empty", true)
	for i in range(30):
		m.step(cmd, DT)
	var thrust_empty: float = float(m.get("thrust_n"))
	print("FUEL_EMPTY thrust_n=", int(thrust_empty), " fuel_empty=", m.get("fuel_empty"))
	_check("fuel_empty_no_thrust", thrust_empty <= 0.01 and bool(m.get("fuel_empty")), "thrust=" + str(int(thrust_empty)))
	m.queue_free()

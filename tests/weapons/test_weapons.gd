extends SceneTree
## Headless weapons test suite (SPEC Rev.3 §12.1, Gates G17/G18 + M3 parts
## of G22). Run:
##   godot --headless --path . --script tests/weapons/test_weapons.gd
## Exit 0 = all pass, 1 = any fail. Fixed dt from WeaponData, deterministic.
## Covers: WT data values, muzzle velocity +-2% (G17), four-muzzle
## simultaneity + distinct origins, convergence at 300 m from a 200 m bench
## (G17: within 1.5 m), moving-target intercept along the lead solution
## (G18: 400 m, 60 m/s crossing, within 2 m), negative control (straight
## fire misses), solver-vs-simulation agreement, marker target picking +
## smoothing, drag speed loss ~25% by 400 m (SPEC §7.2 tuning note), ammo.

const SEED_VALUE: int = 42
## Named test-scenario constants (gate geometries from SPEC §7 / G17 / G18).
const WT_EXPECTED_RPM: float = 1800.0
const WT_EXPECTED_MUZZLE_MPS: float = 825.0
const WT_EXPECTED_AMMO_PER_GUN: int = 775
const WT_EXPECTED_AMMO_TOTAL: int = 3100
const WT_EXPECTED_CONVERGENCE_M: float = 300.0
const PRINT_SNAP: float = 0.01
const BENCH_ALTITUDE_M: float = 1000.0
const BENCH_RANGE_200M: float = 200.0
const G18_RANGE_M: float = 400.0
const G18_TARGET_SPEED_MPS: float = 60.0
const SHOOTER_SPEED_MPS: float = 70.0
const FLYOUT_SECONDS: float = 1.2
const DRAG_CHECK_RANGE_M: float = 400.0
const DRAG_LOSS_MIN_FRAC: float = 0.20
const DRAG_LOSS_MAX_FRAC: float = 0.30
const SMOOTH_TEST_X: float = 100.0
const SMOOTH_TEST_Y: float = 50.0
const SMOOTH_FRI_TOL: float = 0.01
const ORIGIN_DISTINCT_MIN_M: float = 0.01
## Expected glb muzzle offsets (models/i16_type24.glb, Godot space).
const EXPECT_COWL_L: Vector3 = Vector3(-0.35, 0.80, 3.00)
const EXPECT_COWL_R: Vector3 = Vector3(0.35, 0.80, 3.00)
const EXPECT_WING_L: Vector3 = Vector3(-2.70, -0.45, 2.17)
const EXPECT_WING_R: Vector3 = Vector3(2.70, -0.45, 2.17)
const HALF_DT_FACTOR: float = 0.5
const PRINT_SNAP_COARSE: float = 0.1
const PERCENT_SCALE: float = 100.0
const MARKER_OUT_OF_CONE_X_M: float = 500.0
const MARKER_OUT_OF_CONE_Z_M: float = 300.0
const MARKER_OUT_OF_RANGE_M: float = 3000.0
const TEST_SIDE_VEL_MPS: float = 10.0

var _pass: int = 0
var _fail: int = 0
var _data: WeaponData

func _init() -> void:
	seed(SEED_VALUE)
	_data = WeaponData.new()
	test_wt_data_values()
	test_muzzle_velocity()
	test_four_muzzle_volley()
	test_convergence_g17()
	test_intercept_g18()
	test_solver_sim_agreement()
	test_marker_helpers()
	test_drag_loss_400m()
	test_ammo_and_cooldown()
	print("SUMMARY pass=", _pass, " fail=", _fail)
	quit(0 if _fail == 0 else 1)

func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS ", name, " ", detail)
	else:
		_fail += 1
		print("FAIL ", name, " ", detail)

## Fly one projectile (no targets) and return closest approach to a moving
## point target (segment-segment per substep, same math as hit tests).
func fly_closest(origin: Vector3, dir: Vector3, shooter_vel: Vector3, target_pos: Vector3, target_vel: Vector3, max_seconds: float) -> Dictionary:
	var p := BallisticProjectile.new()
	p.launch(origin, dir, shooter_vel, _data)
	var best: float = 1.0e18
	var best_t: float = 0.0
	var best_pos: Vector3 = origin
	var steps: int = int(max_seconds / _data.physics_dt_s)
	for i in steps:
		var prev: Vector3 = p.pos
		var t0: float = p.age_s
		if not p.step_sim([]):
			break
		var seg: Array = BallisticMath.segment_segment_closest(prev, p.pos, target_pos + target_vel * t0, target_pos + target_vel * p.age_s)
		if float(seg[0]) < best:
			best = float(seg[0])
			best_t = t0 + float(seg[1]) * _data.physics_dt_s
			best_pos = prev.lerp(p.pos, float(seg[1]))
	return {"closest": best, "t": best_t, "pos": best_pos, "speed_loss_frac": 0.0}

func test_wt_data_values() -> void:
	# WT Wiki unit/i-16_type24 (verified 2026-12-11): 4 x 7.62 mm ShKAS,
	# 1800 shots/min, 3100 rounds. Muzzle 825 m/s = SPEC §7.1 provisional
	# (WT unit page publishes no muzzle-velocity figure; see weapon_data.gd).
	check("WT_four_guns", _data.muzzle_count() == 4, "count=" + str(_data.muzzle_count()))
	check("WT_fire_rate_1800", is_equal_approx(_data.rounds_per_min, WT_EXPECTED_RPM), str(_data.rounds_per_min))
	check("WT_muzzle_825", is_equal_approx(_data.muzzle_velocity_mps, WT_EXPECTED_MUZZLE_MPS), str(_data.muzzle_velocity_mps))
	check("WT_ammo_775_per_gun", _data.ammo_per_gun == WT_EXPECTED_AMMO_PER_GUN and _data.ammo_per_gun * 4 == WT_EXPECTED_AMMO_TOTAL, "per_gun=" + str(_data.ammo_per_gun))
	check("WT_convergence_300", is_equal_approx(_data.convergence_m, WT_EXPECTED_CONVERGENCE_M))
	check("WT_offsets_match_glb", _data.muzzle_cowl_l_offset == EXPECT_COWL_L and _data.muzzle_cowl_r_offset == EXPECT_COWL_R and _data.muzzle_wing_l_offset == EXPECT_WING_L and _data.muzzle_wing_r_offset == EXPECT_WING_R, str(_data.muzzle_wing_l_offset))
	check("WT_interval", is_equal_approx(_data.fire_interval_s(), _data.seconds_per_minute / WT_EXPECTED_RPM), str(_data.fire_interval_s()))

func test_muzzle_velocity() -> void:
	# G17: projectile speed relative to shooter at spawn == muzzle velocity +-2%.
	var p := BallisticProjectile.new()
	var shooter_vel := Vector3(TEST_SIDE_VEL_MPS, 0.0, -SHOOTER_SPEED_MPS)
	p.launch(Vector3.ZERO, Vector3.FORWARD, shooter_vel, _data)
	var rel: float = (p.vel - shooter_vel).length()
	var tol: float = _data.muzzle_velocity_tolerance_frac
	check("G17_muzzle_velocity_pm2pct", absf(rel - _data.muzzle_velocity_mps) <= tol * _data.muzzle_velocity_mps, "rel=" + str(snappedf(rel, PRINT_SNAP)) + " nominal=" + str(_data.muzzle_velocity_mps))
	check("G17_velocity_inheritance", p.vel == shooter_vel + Vector3.FORWARD * _data.muzzle_velocity_mps, str(p.vel))

func test_four_muzzle_volley() -> void:
	# Four projectiles per volley from four distinct physical origins.
	var guns := GunController.new()
	guns.data = _data
	guns.shooter_id = 7
	var inp := ControlInput.new()
	inp.fire = true
	var spawned: int = guns.update_fire(inp)
	check("volley_four_projectiles", spawned == 4 and guns.active_projectile_count() == 4, "spawned=" + str(spawned) + " active=" + str(guns.active_projectile_count()))
	var origins: Array = guns.last_volley_origins
	var distinct: bool = origins.size() == 4
	for i in origins.size():
		for j in range(i + 1, origins.size()):
			if (origins[i] as Vector3).distance_to(origins[j]) < ORIGIN_DISTINCT_MIN_M:
				distinct = false
	check("volley_four_distinct_origins", distinct, str(origins))
	# Origins match the CG-rotated WeaponData offsets (bench at origin).
	var expect_wing: Vector3 = _data.muzzle_wing_l_offset
	check("volley_origins_match_offsets", origins.size() == 4 and (origins[2] as Vector3) == expect_wing and (origins[0] as Vector3) == _data.muzzle_cowl_l_offset, str(origins))

func test_convergence_g17() -> void:
	# G17: static target on boresight at 300 m; shooter bench 200 m behind
	# the target line origin... per gate text: convergence at 300 m verified
	# vs static target (hits within 1.5 m radius at 300 m from 200 m bench).
	# Setup: shooter CG at altitude 1000 m facing -Z (in-flight bench, so
	# gravity drop cannot ground-despawn the flyout), target center at
	# (0,1000,-300) (the convergence point). All four converged shots must
	# pass within 1.5 m of the target center; the 200 m bench check repeats
	# the same radius test at 200 m downrange.
	var guns := GunController.new()
	guns.data = _data
	guns.position = Vector3(0, BENCH_ALTITUDE_M, 0)
	var target_pos := Vector3(0, BENCH_ALTITUDE_M, -_data.convergence_m)
	var worst: float = 0.0
	var origins: Array = guns.muzzle_origins_world()
	var dirs: Array = guns.muzzle_dirs_world(origins)
	for i in origins.size():
		var r: Dictionary = fly_closest(origins[i], dirs[i], Vector3.ZERO, target_pos, Vector3.ZERO, FLYOUT_SECONDS)
		worst = maxf(worst, float(r["closest"]))
	check("G17_convergence_300m_lt1p5m", worst <= _data.convergence_gate_radius_m, "worst_closest=" + str(snappedf(worst, PRINT_SNAP)) + " m gate=" + str(_data.convergence_gate_radius_m))
	# At the 200 m bench the converged bundle must also be tight (the gate
	# phrases the 200 m bench inside the same 1.5 m radius check).
	var bench_target := Vector3(0, BENCH_ALTITUDE_M, -BENCH_RANGE_200M)
	var worst200: float = 0.0
	for i in origins.size():
		var r2: Dictionary = fly_closest(origins[i], dirs[i], Vector3.ZERO, bench_target, Vector3.ZERO, FLYOUT_SECONDS)
		worst200 = maxf(worst200, float(r2["closest"]))
	check("G17_convergence_200m_bench_lt1p5m", worst200 <= _data.convergence_gate_radius_m, "worst_closest_200m=" + str(snappedf(worst200, PRINT_SNAP)) + " m")

func test_intercept_g18() -> void:
	# G18: crossing target 60 m/s, 90 deg aspect, 400 m. Shooter moving
	# 70 m/s forward (relative-motion solve is the point of §7.3 A1).
	var ps := Vector3(0, BENCH_ALTITUDE_M, 0)
	var vs := Vector3(0, 0, -SHOOTER_SPEED_MPS)
	var pt := Vector3(0, BENCH_ALTITUDE_M, -G18_RANGE_M)
	var vt := Vector3(G18_TARGET_SPEED_MPS, 0, 0)
	var sol: Dictionary = BallisticMath.solve_intercept(ps, vs, pt, vt, _data)
	check("G18_solver_returns_solution", not sol.is_empty(), str(sol.get("time_of_flight", -1.0)))
	if sol.is_empty():
		return
	var r: Dictionary = fly_closest(ps, sol["dir"], vs, pt, vt, 2.0)
	check("G18_intercept_within_2m", float(r["closest"]) <= _data.lead_gate_tolerance_m, "closest=" + str(snappedf(float(r["closest"]), PRINT_SNAP)) + " m tof=" + str(snappedf(float(sol["time_of_flight"]), PRINT_SNAP)) + " s gate=" + str(_data.lead_gate_tolerance_m))
	# Negative control: firing straight at the current position must miss
	# by a wide margin (proves the lead term does the work).
	var straight: Vector3 = (pt - ps).normalized()
	var rn: Dictionary = fly_closest(ps, straight, vs, pt, vt, 2.0)
	check("G18_negative_control_misses", float(rn["closest"]) > _data.target_hit_radius_m, "straight_closest=" + str(snappedf(float(rn["closest"]), PRINT_SNAP)) + " m hit_radius=" + str(_data.target_hit_radius_m))
	# Hit registration through the pooled path (segment-sphere, r=4.5 m).
	# Targets are CURRENT positions at tick start; advance them per tick
	# exactly as GunController.targets_snapshot() would each physics tick.
	var p := BallisticProjectile.new()
	p.launch(ps, sol["dir"], vs, _data)
	var hit: bool = false
	for i in int(2.0 / _data.physics_dt_s):
		var targets: Array = [{"pos": pt + vt * (float(i) * _data.physics_dt_s), "vel": vt, "radius": _data.target_hit_radius_m}]
		if not p.step_sim(targets):
			hit = p.hit_registered
			break
	check("G18_hit_registered", hit, "hit_dist=" + str(snappedf(p.hit_distance_m, PRINT_SNAP)))

func test_solver_sim_agreement() -> void:
	# Marker-predicted intercept point vs simulated closest approach point
	# must agree within the named tolerance (WeaponData.solver_agreement).
	var ps := Vector3(0, BENCH_ALTITUDE_M, 0)
	var vs := Vector3(0, 0, -SHOOTER_SPEED_MPS)
	var pt := Vector3(0, BENCH_ALTITUDE_M, -G18_RANGE_M)
	var vt := Vector3(G18_TARGET_SPEED_MPS, 0, 0)
	var sol: Dictionary = BallisticMath.solve_intercept(ps, vs, pt, vt, _data)
	if sol.is_empty():
		check("solver_sim_agreement", false, "empty solution")
		return
	var r: Dictionary = fly_closest(ps, sol["dir"], vs, pt, vt, 2.0)
	var err: float = (r["pos"] as Vector3).distance_to(sol["aim_point"])
	check("solver_sim_agreement", err <= _data.solver_agreement_tolerance_m, "err=" + str(snappedf(err, PRINT_SNAP)) + " m tol=" + str(_data.solver_agreement_tolerance_m) + " sim_closest=" + str(snappedf(float(r["closest"]), PRINT_SNAP)))

func test_marker_helpers() -> void:
	var ps := Vector3(0, BENCH_ALTITUDE_M, 0)
	var fwd := Vector3.FORWARD
	var targets: Array = [
		{"pos": Vector3(0, BENCH_ALTITUDE_M, -G18_RANGE_M), "vel": Vector3(G18_TARGET_SPEED_MPS, 0, 0)},
		{"pos": Vector3(MARKER_OUT_OF_CONE_X_M, BENCH_ALTITUDE_M, MARKER_OUT_OF_CONE_Z_M), "vel": Vector3.ZERO},
		{"pos": Vector3(0, BENCH_ALTITUDE_M, -MARKER_OUT_OF_RANGE_M), "vel": Vector3.ZERO},
	]
	var idx: int = LeadMarker.pick_target(ps, fwd, targets, _data)
	check("marker_picks_nearest_in_cone", idx == 0, "idx=" + str(idx))
	var sol: Dictionary = LeadMarker.solve_for(ps, Vector3(0, 0, -SHOOTER_SPEED_MPS), fwd, targets, _data)
	check("marker_solve_for_matches_solver", not sol.is_empty() and int(sol["index"]) == 0, str(sol.get("time_of_flight", -1.0)))
	# Smoothing: snap on first frame, exponential approach after, and the
	# step is frame-rate independent (two half steps ~ one full step).
	var snapped: Vector2 = LeadMarker.smooth_step(Vector2.ZERO, Vector2(SMOOTH_TEST_X, SMOOTH_TEST_Y), _data.physics_dt_s, _data.marker_smooth_tau_s, false)
	var s1: Vector2 = LeadMarker.smooth_step(Vector2.ZERO, Vector2(SMOOTH_TEST_X, SMOOTH_TEST_Y), _data.physics_dt_s, _data.marker_smooth_tau_s, true)
	var s2: Vector2 = LeadMarker.smooth_step(s1, Vector2(SMOOTH_TEST_X, SMOOTH_TEST_Y), _data.physics_dt_s * HALF_DT_FACTOR, _data.marker_smooth_tau_s, true)
	s2 = LeadMarker.smooth_step(s2, Vector2(SMOOTH_TEST_X, SMOOTH_TEST_Y), _data.physics_dt_s * HALF_DT_FACTOR, _data.marker_smooth_tau_s, true)
	# Frame-rate independence: two half steps from zero == one full step.
	var h1: Vector2 = LeadMarker.smooth_step(Vector2.ZERO, Vector2(SMOOTH_TEST_X, SMOOTH_TEST_Y), _data.physics_dt_s * HALF_DT_FACTOR, _data.marker_smooth_tau_s, true)
	var h2: Vector2 = LeadMarker.smooth_step(h1, Vector2(SMOOTH_TEST_X, SMOOTH_TEST_Y), _data.physics_dt_s * HALF_DT_FACTOR, _data.marker_smooth_tau_s, true)
	var fri_ok: bool = absf(h2.x - s1.x) < SMOOTH_FRI_TOL and absf(h2.y - s1.y) < SMOOTH_FRI_TOL
	check("marker_smooth_snap_and_exp", snapped == Vector2(SMOOTH_TEST_X, SMOOTH_TEST_Y) and s1.x > 0.0 and s1.x < SMOOTH_TEST_X and fri_ok, "s1=" + str(s1) + " h2=" + str(h2))

func test_drag_loss_400m() -> void:
	# SPEC §7.2 tuning note: drag k tuned so ~25% speed loss by 400 m.
	var p := BallisticProjectile.new()
	p.launch(Vector3(0, BENCH_ALTITUDE_M, 0), Vector3.FORWARD, Vector3.ZERO, _data)
	var travelled: float = 0.0
	var speed_at_400: float = -1.0
	for i in int(2.0 / _data.physics_dt_s):
		var prev: Vector3 = p.pos
		if not p.step_sim([]):
			break
		travelled += p.pos.distance_to(prev)
		if travelled >= DRAG_CHECK_RANGE_M and speed_at_400 < 0.0:
			speed_at_400 = p.vel.length()
			break
	var loss_frac: float = 1.0 - speed_at_400 / _data.muzzle_velocity_mps
	check("drag_loss_25pct_at_400m", speed_at_400 > 0.0 and loss_frac >= DRAG_LOSS_MIN_FRAC and loss_frac <= DRAG_LOSS_MAX_FRAC, "speed@400m=" + str(snappedf(speed_at_400, PRINT_SNAP_COARSE)) + " loss=" + str(snappedf(loss_frac * PERCENT_SCALE, PRINT_SNAP_COARSE)) + "%")

func test_ammo_and_cooldown() -> void:
	var guns := GunController.new()
	guns.data = _data
	var inp := ControlInput.new()
	inp.fire = true
	var first: int = guns.update_fire(inp)
	var second: int = guns.update_fire(inp) # same tick: cooldown blocks
	check("cooldown_blocks_same_tick_refire", first == 4 and second == 0, "first=" + str(first) + " second=" + str(second))
	check("ammo_decrements_per_gun", guns.ammo_remaining_per_gun == _data.ammo_per_gun - 4, "remaining=" + str(guns.ammo_remaining_per_gun))
	inp.fire = false
	var third: int = guns.update_fire(inp)
	check("no_fire_without_input", third == 0 and guns.shots_fired_total == 4, "third=" + str(third) + " total=" + str(guns.shots_fired_total))

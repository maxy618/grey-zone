class_name WeaponData
extends Resource
## ShKAS 7.62 mm weapon data (SPEC Rev.3 §7.1, M3-owned). WT Wiki canonical
## (https://wiki.warthunder.com/unit/i-16_type24, verified 2026-12-11):
## 4 x 7.62 mm ShKAS, fire rate 1800 shots/min, ammunition 3100 rounds.
## Muzzle velocity: the WT unit page publishes no muzzle-velocity figure;
## 825 m/s is the SPEC §7.1 provisional value (ShKAS ball 7.62x54R class),
## kept per SPEC until WT publishes one — structure/math unchanged either way.
## Every tunable for weapons lives here (SPEC §2.1 zero magic numbers);
## scripts/weapons/*.gd contain no bare tunables, only 0/1 and named consts.

## --- WT / SPEC ballistics (locked game values) ---
@export var muzzle_velocity_mps: float = 825.0
@export var rounds_per_min: float = 1800.0
@export var projectile_mass_kg: float = 0.0105
## Quadratic drag k in a = -k*|v|*v (SPEC §7.2). Tuned so speed loss by
## 400 m is ~25%: v(x) = v0*exp(-k*x) => k = ln(1/0.75)/400.
@export var projectile_drag_k: float = 0.0007192051811294521
@export var convergence_m: float = 300.0
@export var weapon_gravity_factor: float = 1.0
## Drag time-of-flight correction for the lead solver (SPEC §7.3 step 3,
## range 1.05-1.20). Tuned against the §7.2 integration: 1.16 puts the
## simulated closest approach at 0.07 m for the G18 geometry (400 m,
## 60 m/s crossing) — see tests/weapons/test_weapons.gd evidence.
@export var drag_time_factor: float = 1.16
@export var projectile_lifetime_s: float = 3.0
@export var projectile_max_range_m: float = 2500.0
## PlayArea extent + margin where projectiles despawn (SPEC §7.2 life rule).
@export var projectile_despawn_margin_m: float = 1000.0
@export var ground_y_m: float = 0.0
## Fixed integration tick and substeps (SPEC §7.2 semi-implicit Euler).
@export var physics_dt_s: float = 0.0166667
@export var integration_substeps: int = 2
## Lead-solver fixed-point iteration (SPEC §7.3 step 3: >=8 passes or |dt|<1e-4).
@export var solver_max_iterations: int = 24
@export var solver_tolerance_s: float = 0.0001
@export var solver_min_iterations: int = 8

## --- Four physical muzzles (SPEC §7.1 discrepancy: text names only the two
## cowl guns; the M1 model exposes FOUR muzzle nodes — all four ship here).
## Offsets are aircraft-local (Godot: +X right, +Y up, -Z forward), measured
## from models/i16_type24.glb muzzle nodes MuzzleCowlL/R (x=+-0.35, y=0.80,
## z=3.00) and MuzzleWingL/R (x=+-2.70, y=-0.45, z=2.17); verified in-engine
## via tests/weapons/probe_muzzles.gd. NOTE: the glb muzzle nodes' own -Z
## axis points DOWN in Godot space (Blender-export artifact), so gun
## direction is the aircraft forward (-basis.z), never the node -Z.
@export var muzzle_cowl_l_offset: Vector3 = Vector3(-0.35, 0.80, 3.00)
@export var muzzle_cowl_r_offset: Vector3 = Vector3(0.35, 0.80, 3.00)
@export var muzzle_wing_l_offset: Vector3 = Vector3(-2.70, -0.45, 2.17)
@export var muzzle_wing_r_offset: Vector3 = Vector3(2.70, -0.45, 2.17)
## Canonical muzzle order (parallel fire): cowl L/R, then wing L/R.
@export var muzzle_names: PackedStringArray = ["MuzzleCowlL", "MuzzleCowlR", "MuzzleWingL", "MuzzleWingR"]
## Optional per-aircraft override: gun_offsets[i] replaces muzzle_names[i]'s
## offset when non-empty (new aircraft = new WeaponData, zero code change).
@export var gun_offsets: Array[Vector3] = []

## --- Ammunition (WT: 3100 rounds total = 775 per gun). Trivial to carry:
## GunController decrements per shot and stops firing at zero.
@export var ammo_per_gun: int = 775
@export var ammo_enabled: bool = true

## --- Fire control ---
## Parallel, not alternating: WT ShKAS installations fire all barrels
## together (synchronized through the prop arc, SPEC §7.1); alternating
## would halve the burst mass the WT page implies. Documented choice.
@export var fire_all_guns_simultaneously: bool = true
## Muzzle-velocity gate tolerance (G17: +-2%).
@export var muzzle_velocity_tolerance_frac: float = 0.02
## Convergence gate radius at the convergence point (G17: 1.5 m).
@export var convergence_gate_radius_m: float = 1.5
## Lead end-to-end gate (SPEC §7.3 step 5 / G18: within 2 m).
@export var lead_gate_tolerance_m: float = 2.0
## Solver-vs-simulation agreement tolerance for the marker test (named here
## so the test never hard-codes it; stricter than the 2 m gate).
@export var solver_agreement_tolerance_m: float = 0.75

## --- Hit detection (SPEC §7.2: segment-sphere, r=4.5 m at CG) ---
@export var target_hit_radius_m: float = 4.5

## --- Tracer / muzzle-flash visuals (M1 cubic canon: boxes, flat colors) ---
## Tracer box size (x, y thickness; z length along velocity), meters.
@export var tracer_size_m: Vector3 = Vector3(0.03, 0.03, 0.9)
@export var tracer_color: Color = Color(1.0, 0.75, 0.25, 1.0)
## Muzzle flash box size and lifetime, seconds (short-lived box, no texture).
@export var muzzle_flash_size_m: Vector3 = Vector3(0.22, 0.22, 0.5)
@export var muzzle_flash_lifetime_s: float = 0.045
@export var muzzle_flash_color: Color = Color(1.0, 0.85, 0.4, 1.0)
## Projectile pool preallocation (no per-shot instantiation storms, §7.2).
@export var projectile_pool_size: int = 256
@export var muzzle_flash_pool_size: int = 16

## --- Lead marker (SPEC §7.3 step 4) ---
@export var marker_max_range_m: float = 2500.0
@export var marker_cone_deg: float = 60.0
## Frame-rate-independent smoothing time constant, seconds (exp decay).
@export var marker_smooth_tau_s: float = 0.08
@export var marker_circle_radius_px: float = 14.0
@export var marker_tick_length_px: float = 6.0
@export var marker_tick_gap_px: float = 3.0
@export var marker_line_width_px: float = 2.0
@export var marker_color: Color = Color(0.35, 1.0, 0.45, 0.95)
@export var marker_hit_flash_color: Color = Color(1.0, 0.45, 0.25, 1.0)
@export var marker_hit_flash_s: float = 0.18

## --- True constants (allowed literals, SPEC §2.1) ---
@export var gravity_mps2: float = 9.81
@export var pi_value: float = 3.14159265
@export var deg_to_rad: float = 0.0174532925
@export var seconds_per_minute: float = 60.0

func gravity_vector() -> Vector3:
	return Vector3(0.0, -gravity_mps2, 0.0) * weapon_gravity_factor

func fire_interval_s() -> float:
	return seconds_per_minute / maxf(rounds_per_min, 1.0)

func muzzle_offset_for(index: int) -> Vector3:
	if index >= 0 and index < gun_offsets.size():
		return gun_offsets[index]
	match index:
		0:
			return muzzle_cowl_l_offset
		1:
			return muzzle_cowl_r_offset
		2:
			return muzzle_wing_l_offset
		3:
			return muzzle_wing_r_offset
	return Vector3.ZERO

func muzzle_count() -> int:
	if gun_offsets.size() > 0:
		return gun_offsets.size()
	return muzzle_names.size()

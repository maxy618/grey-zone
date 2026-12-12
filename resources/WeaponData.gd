class_name WeaponData
extends Resource
## I-16 Type 24 armament: 4x 7.62 mm ShKAS (2 synchronized cowl guns +
## 2 wing guns), WT data. Owned by the flight worker (resource contract);
## consumed by the weapons worker (WeaponSystem / LeadIndicator).
##
## Muzzle offsets are LOCAL offsets in aircraft body space (Godot: +X right,
## +Y up, -Z forward), matching the GLB muzzle nodes:
##   MuzzleCowlL/R at (+-0.35, 0.80, 3.00), MuzzleWingL/R at (+-2.70, -0.45, 2.17)
## (forward -Z, so nose muzzles sit at negative Z in body space; the values
## below use the GLB node positions as documented by the model worker:
## cowl z = -3.00 forward of CG... see note in muzzle_*_offset comments).
## Weapons code MUST prefer the live GLB node transforms when present and
## use these offsets only as fallback (headless/no-mesh case).

## Local muzzle offsets, body space (m), AFTER the Aircraft.tscn visual
## root Y-180 rotation (coordinator axis rule): GLB nose is +Z, the visual
## root is rotated 180 deg about Y so aircraft forward = -Z and the GLB
## left/right mirror. Order: cowl L, cowl R, wing L, wing R (node names).
## Cowl muzzles ahead of CG (z=-3.00), wing muzzles at the leading edge.
@export var muzzle_cowl_l_offset: Vector3 = Vector3(0.35, 0.80, -3.00)
@export var muzzle_cowl_r_offset: Vector3 = Vector3(-0.35, 0.80, -3.00)
@export var muzzle_wing_l_offset: Vector3 = Vector3(2.70, -0.45, -2.17)
@export var muzzle_wing_r_offset: Vector3 = Vector3(-2.70, -0.45, -2.17)
## GLB muzzle node names, same order as the offsets above.
@export var muzzle_names: PackedStringArray = ["MuzzleCowlL", "MuzzleCowlR", "MuzzleWingL", "MuzzleWingR"]
## Optional per-aircraft override: if non-empty, gun_offsets[i] replaces the
## named offset for gun i (new aircraft = new WeaponData, zero code change).
@export var gun_offsets: Array[Vector3] = []

## Convergence distance, m: trajectories aim at one point this far ahead.
@export var convergence_m: float = 300.0
## Cyclic rate per gun, rounds/min (ShKAS WT: 1800/min).
@export var fire_rate_rpm: float = 1800.0
## Muzzle velocity, m/s (7.62x54R ShKAS ball, WT ~825 m/s).
@export var muzzle_velocity_ms: float = 825.0
## Projectile mass, kg (9.6 g bullet + margin; WT burst mass check below).
@export var projectile_mass_kg: float = 0.0105
## Quadratic drag coefficient of the bullet: a_drag = k * |v| * v.
## For a 7.62 mm spitzer (m=0.0105 kg, d=7.62 mm): k = rho*Cd*A/(2m) with
## Cd~0.30 at SL rho=1.225 gives ~0.00072 1/m. Justified, not tuned to fit.
@export var projectile_drag_k: float = 0.00072
## Bullet lifetime / max range guards, s and m.
@export var projectile_lifetime_s: float = 3.0
@export var projectile_max_range_m: float = 2500.0

## Total ammunition, rounds (WT: 3100 = 775 per gun x 4).
@export var ammo_total: int = 3100
@export var ammo_per_gun: int = 775
@export var ammo_enabled: bool = true
## All guns fire simultaneously (synchronized through the prop arc).
@export var fire_all_guns_simultaneously: bool = true

## Hit detection radius at CG for segment-sphere tests, m.
@export var target_hit_radius_m: float = 4.5
## Lead-indicator validity cone / range, deg and m.
@export var marker_max_range_m: float = 2500.0
@export var marker_cone_deg: float = 60.0

## Tracer / muzzle-flash visuals (boxes only, flat colors).
@export var tracer_size_m: Vector3 = Vector3(0.03, 0.03, 0.9)
@export var tracer_color: Color = Color(1.0, 0.75, 0.25, 1.0)
@export var muzzle_flash_size_m: Vector3 = Vector3(0.22, 0.22, 0.5)
@export var muzzle_flash_lifetime_s: float = 0.045
@export var muzzle_flash_color: Color = Color(1.0, 0.85, 0.4, 1.0)
@export var projectile_pool_size: int = 256
@export var muzzle_flash_pool_size: int = 16

## True constants (allowed literals).
@export var gravity_mps2: float = 9.81
@export var seconds_per_minute: float = 60.0

func fire_interval_s() -> float:
	return seconds_per_minute / maxf(fire_rate_rpm, 1.0)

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

func burst_mass_kg_s() -> float:
	## WT check: 4 guns * 1800/min * 0.0105 kg = 1.26 kg/s... WT page quotes
	## 0.29 kg/s second-burst mass for the mixed battery; kept for reference.
	return float(muzzle_count()) * fire_rate_rpm / seconds_per_minute * projectile_mass_kg

class_name AircraftData
extends Resource
## I-16 Type 24 performance data. WT Wiki RB canonical numbers (SPEC Rev.3 §3.1).
## LOCKED fields (SPEC Rev.3 §4.3, gate G3): mass_kg, cd0, oswald_e, engine_power_kw,
## wing_area_m2, max_static_thrust_n, and all WT display/limit stats below.
## TUNABLE fields (SPEC Rev.3 §4.3/G9): prop_eta0, prop_eta_decay_denominator,
## engine_derate_floor/scale_m, cd0_fixed_gear_add, angular damping/time constants,
## ground-effect factor, side-force factor — model-form constants, never WT data.
## Ceiling/turn/takeoff-run are REFERENCE stats (documentation only, SPEC Rev.3 §3.1):
## gates measure behavior, never read these back as physics inputs.

@export var display_name: String = "I-16 Type 24"
@export var span_m: float = 9.0
@export var length_m: float = 6.1
@export var height_m: float = 3.25
@export var wing_area_m2: float = 14.5
@export var mass_kg: float = 1760.0
@export var engine_power_kw: float = 820.0
@export var max_speed_mps: float = 117.8
@export var climb_mps: float = 14.3
@export var has_wep: bool = true
@export var has_flaps: bool = true
@export var invert_pitch: bool = true
@export var wep_power_factor: float = 1.18
@export var heat_rise_wep_per_s: float = 0.10
@export var heat_cool_per_s: float = 0.05
@export var heat_wep_cutoff: float = 0.95
@export var flap_combat_deg: float = 10.0
@export var flap_takeoff_deg: float = 20.0
@export var flap_landing_deg: float = 35.0
@export var flap_cl_combat: float = 0.15
@export var flap_cl_takeoff: float = 0.25
@export var flap_cl_landing: float = 0.45
@export var flap_cd_combat: float = 0.010
@export var flap_cd_takeoff: float = 0.020
@export var flap_cd_landing: float = 0.060
@export var flap_limit_combat_kmh: float = 395.0
@export var flap_limit_takeoff_kmh: float = 363.0
@export var flap_limit_landing_kmh: float = 260.0
@export var gear_limit_kmh: float = 260.0
@export var max_ias_kmh: float = 700.0
@export var max_mach: float = 0.75
@export var g_limit_min: float = -7.0
@export var g_limit_max: float = 15.0
@export var cl_alpha_per_rad: float = 4.2
@export var alpha_stall_rad: float = 0.262
@export var cd0: float = 0.045
@export var cd0_gear_down_add: float = 0.018
@export var oswald_e: float = 0.75
@export var max_static_thrust_n: float = 12500.0
@export var pitch_authority: float = 1.0
@export var roll_authority: float = 1.0
@export var yaw_authority: float = 1.0
@export var mouse_aim_gain: float = 1.0
@export var mouse_aim_max_rate_rad_s: float = 1.6
## Mouse-aim rate-damping gains (SPEC Rev.3 §4.4 pinned starting point).
@export var mouse_aim_d_pitch: float = 0.9
@export var mouse_aim_d_roll: float = 3.6
## Post-stall nose-drop moment coefficient (SPEC Rev.3 §4.2).
@export var stall_drop_k: float = 1.1
## Stall nose-drop rate gain: pitch-rate demand (rad/s) per rad over stall.
@export var stall_drop_rate_gain: float = 3.0
## Ground handling (SPEC Rev.3 §4.5): CG height on gear, stance pitch, friction.
@export var gear_height_m: float = 1.35
@export var stance_pitch_deg: float = 12.0
@export var rolling_friction_mu: float = 0.04
## Reference-only WT stats (SPEC Rev.3 §3.1/C2/C11): display/documentation fields.
## NOT physics inputs — gates measure emergent behavior (G9/G29), never these.
@export var wing_loading_kg_m2: float = 150.0
@export var ceiling_m: float = 9300.0
@export var turn_time_s: float = 17.9
@export var takeoff_run_m: float = 210.0
## WEP thermal hysteresis resume threshold (SPEC Rev.3 §3.1 additive extension).
@export var heat_wep_resume: float = 0.60
## Atmosphere density scale height, meters (SPEC Rev.3 §4.1).
@export var altitude_density_scale_m: float = 8500.0
## --- M2 tunable model-form constants (SPEC Rev.3 §4.3 locked-vs-tunable list).
## Engine altitude derate shape: P *= floor + (1-floor)*exp(-h/scale_m).
## Tuned so level TAS @4400 m lands in the WT 400-445 km/h G9 band with all
## LOCKED WT data intact (measured in tests/flight/test_flight_model.gd).
@export var engine_derate_floor: float = 0.82
@export var engine_derate_scale_m: float = 9000.0
## Prop efficiency shape: eta = eta0 * (1 - |v|/(max_speed_mps*denominator)).
@export var prop_eta_decay_denominator: float = 4.9
## Fixed-gear (I-16 spatted gear) parasitic drag add, always present.
## Tuned to 0: the I-16 spatted gear is faired into the wing (retractable
## mains); the retractable-gear drag add (cd0_gear_down_add) applies when
## gear is down/transit. Measured TAS @3500 m cap in G9 test.
@export var cd0_fixed_gear_add: float = 0.0
@export var prop_eta0: float = 0.85
## Rotation inertia time constants, seconds (SPEC Rev.3 §4.4 keyboard mode).
@export var tau_pitch_s: float = 0.35
@export var tau_roll_s: float = 0.25
@export var tau_yaw_s: float = 0.5
## Angular damping coefficients (SPEC Rev.3 §4.4 natural stability).
@export var angular_damping_pitch: float = 0.5
@export var angular_damping_roll: float = 0.8
@export var angular_damping_yaw: float = 0.6
## Fuselage lateral (side-force) damping factor k_side (SPEC Rev.3 §4.2).
@export var side_force_k: float = 0.35
## Ground-effect lift multiplier at gear height (SPEC Rev.3 §4.2).
@export var ground_effect_factor: float = 1.15
## Control effectiveness reference dynamic pressure: q at 60 m/s sea level
## (SPEC Rev.3 §4.4). Stored as the reference speed; q_ref derived in model.
@export var control_q_ref_speed_mps: float = 60.0
## Flap effectiveness fade width above the IAS limit, km/h (SPEC Rev.3 §4.2).
@export var flap_fade_width_kmh: float = 30.0
## Gear transit time, seconds (SPEC Rev.3 §4.5/§4.6).
@export var gear_transit_s: float = 1.2
## G-load smoothing time constant, seconds (SPEC Rev.3 §4.5).
@export var g_smooth_tau_s: float = 0.15
## Buffet ramp width beyond the G limit, in g (SPEC Rev.3 §4.5).
@export var buffet_ramp_g: float = 2.0
## Authority factor while beyond G limits (SPEC Rev.3 §4.5).
@export var g_limit_authority_factor: float = 0.6
## Authority factor while stalled (SPEC Rev.3 §4.4).
@export var stall_authority_factor: float = 0.4
## Minimum control effectiveness floor (SPEC Rev.3 §4.4 eff clamp).
@export var control_eff_min: float = 0.15
## WEP engagement throttle threshold (SPEC Rev.3 §4.3).
@export var wep_throttle_min: float = 0.85
## Landing-flap nose-up pitch moment coefficient (SPEC Rev.3 §4.2).
@export var flap_pitch_moment_k: float = 0.35
## Ground steering: tailwheel authority full below this speed, km/h (§4.5).
@export var ground_steer_full_kmh: float = 25.0
## Brake deceleration on ground, m/s^2 (controller-internal, §4.5).
@export var brake_decel_mps2: float = 3.5
## Rotation (liftoff) ground speed, m/s (SPEC Rev.3 §4.5).
@export var rotation_speed_mps: float = 55.0
## Mouse-aim roll/bank coordination gains (SPEC Rev.3 §4.4 PD chase).
@export var mouse_aim_bank_gain: float = 1.6
@export var mouse_aim_bank_max_rad: float = 1.35
## Thrust model constants (SPEC Rev.3 §4.3).
@export var thrust_min_speed_mps: float = 5.0
@export var static_thrust_throttle_floor: float = 0.35
@export var prop_eta_min: float = 0.15
## Mach/ASI soft-wall drag-rise slope above max_mach (SPEC Rev.3 §4.2).
@export var mach_drag_rise_k: float = 2.0
@export var mach_authority_fade_k: float = 1.5
## --- Overspeed consequence chain (SPEC Rev.3 §4.5 binding revision): limits
## are onset references, never hard caps. Flutter/shudder onset near/above the
## IAS/Mach limits reduces control effectiveness and shakes surfaces visually.
@export var flutter_onset_ias_kmh: float = 650.0
@export var flutter_onset_mach: float = 0.70
@export var flutter_falloff_k: float = 2.0
@export var flutter_min_effectiveness: float = 0.25
@export var flutter_shake_amplitude: float = 0.35
## Structural overload: sustained overspeed + load accumulates damage;
## at threshold the loaded surface separates (visual detach + force loss).
@export var structural_damage_rate: float = 4.0
@export var structural_damage_decay_per_s: float = 0.10
@export var structural_separation_threshold: float = 1.0
@export var separation_authority_factor: float = 0.35
@export var separation_drag_add: float = 0.020
@export var separation_lift_factor: float = 0.55
## Sea-level density and sound-speed scaling constants (SPEC Rev.3 §4.1).
@export var sea_level_density: float = 1.225
@export var sea_level_sound_speed_mps: float = 343.0

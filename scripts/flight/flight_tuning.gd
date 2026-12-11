class_name FlightTuning
extends Resource
## Shared flight-model tuning that is NOT per-aircraft (SPEC Rev.3 §2.1):
## mouse-aim chase gains, instructor smoothing, ground-effect band, AI pilot
## parameters, player-input accumulation rates. Per-aircraft WT numbers and
## per-aircraft model-form constants live on AircraftData; world bounds live
## on PlayArea. This resource is the single home for cross-aircraft feel.

@export var mouse_aim_pitch_gain: float = 1.8
@export var mouse_aim_yaw_gain: float = 1.5
@export var mouse_aim_roll_gain: float = 2.2
@export var mouse_aim_pitch_d_gain: float = 0.9
@export var mouse_aim_roll_d_gain: float = 3.6
@export var mouse_aim_yaw_d_gain: float = 1.2
@export var mouse_aim_max_pitch_rate_rad_s: float = 1.6
@export var mouse_aim_max_roll_rate_rad_s: float = 2.6
@export var mouse_aim_max_yaw_rate_rad_s: float = 0.9
@export var mouse_aim_bank_gain: float = 1.6
@export var mouse_aim_bank_max_rad: float = 1.35
@export var mouse_aim_bank_sign: float = 1.0
## Instructor AoA limit: bank demand capped so required CL stays below this
## fraction of stall CL (WT instructor does not stall the aircraft in turns).
@export var mouse_aim_aoa_limit_factor: float = 0.92
## Instructor stall protection: pitch demand fades above this fraction of
## stall AoA, to this floor (WT instructor does not stall in mouse-aim).
@export var mouse_aim_stall_protect_factor: float = 0.8
@export var mouse_aim_stall_protect_floor: float = 0.2
@export var mouse_aim_deadzone_rad: float = 0.002
@export var mouse_aim_target_distance_m: float = 3000.0
## Ground-effect band height above gear height, meters (SPEC Rev.3 §4.2).
@export var ground_effect_band_m: float = 3.0
## Stall CL falloff exponent (SPEC Rev.3 §4.2 post-stall sqrt falloff).
@export var stall_cl_falloff_exp: float = 0.5
## Throttle wheel accumulation per notch (SPEC Rev.3 §5).
@export var throttle_wheel_step: float = 0.05
## AI pilot parameters (SPEC Rev.3 §9).
@export var ai_throttle: float = 0.72
@export var ai_waypoint_reached_m: float = 300.0
@export var ai_bank_limit_rad: float = 0.61
@export var ai_min_altitude_m: float = 150.0
@export var ai_safety_margin_m: float = 250.0
@export var ai_spawn_speed_mps: float = 65.0
@export var ai_safety_lookahead_s: float = 2.0
@export var ai_safety_climb_m: float = 200.0
@export var ai_safety_margin_factor: float = 0.5
## Flutter visual shake scale, degrees per unit strength (surface animator).
@export var flutter_shake_deg_scale: float = 10.0
@export var flutter_shake_amplitude: float = 0.35
## Surface animator smoothing time constant, seconds (SPEC Rev.3 §6.3).
@export var surface_smooth_tau_s: float = 0.08
## Prop visual spin: revolutions per second at idle and at full throttle (§6.3).
@export var prop_idle_rev_s: float = 8.0
@export var prop_max_rev_s: float = 45.0
## Max visual surface deflections, degrees (SPEC Rev.3 §6.2).
@export var aileron_max_deg: float = 25.0
@export var elevator_max_deg: float = 25.0
@export var rudder_max_deg: float = 25.0
@export var flap_max_deg: float = 35.0
@export var gear_retract_deg: float = 90.0
## Fixed physics tick, seconds (SPEC Rev.3 §1.3).
@export var physics_dt_s: float = 0.0166667
## Unit-conversion named constants (true constants, allowed literals §2.1).
@export var kmh_per_mps: float = 3.6
@export var kw_to_w: float = 1000.0
@export var gravity_mps2: float = 9.81
@export var pi_value: float = 3.14159265

class_name AircraftData
extends Resource
## I-16 Type 24 flight data (M-63 engine). Single source of truth for every
## physics parameter: FlightModel reads ONLY this resource (plus true unit
## conversion constants in the model). No unexplained literals in code.
##
## WT RB canonical stats (War Thunder Wiki, I-16 Type 24):
##   max speed 424 km/h @ 4400 m (series 467 / 424 / 496 / 441 recorded in
##   max_speed_series_note), climb 14.3 m/s, turn 17.9 s, ceiling 9300 m,
##   takeoff run 210 m, flaps IAS landing/takeoff/combat 260/363/395 km/h,
##   gear 260 km/h, limits -7/+15 G, max IAS 700 km/h, Mach 0.75,
##   length 6.1 m, span 9.0 m. Engine M-63 (1100 hp takeoff = 820 kW spec).
##
## CALIBRATION (see tests/flight_check.gd, which prints measured values):
## The WT stats above are the targets; the physics inputs below are tuned so
## the emergent behavior matches them in this model form:
##   - Level speed 424 km/h TAS @ 4400 m and climb 14.3 m/s @ sea level fix
##     the pair (cd0, engine_power_kw) given the prop-efficiency shape
##     eta(V) = prop_eta0 * (1 - V/(prop_eta_decay_denominator * V_ref)).
##     Solved analytically: cd0 = 0.025, rated shaft power @ SL = 464 kW.
##     (The 820 kW figure is the M-63 takeoff rating; the WT in-game rated
##     curve that reproduces BOTH WT stats in this model form is lower, so
##     engine_power_kw here is the calibrated rated value and
##     engine_takeoff_power_kw documents the factory spec.)
##   - Turn 17.9 s and takeoff run 210 m are emergent (CLmax, flap lift,
##     static thrust); flight_check measures them and the knobs are
##     cl_alpha_per_rad / alpha_stall_rad / flap_cl_* / max_static_thrust_n.
## Reference-only WT stats (ceiling_m, turn_time_s, takeoff_run_m,
## max_speed_*_kmh) are documentation: the model never reads them back.

# --- Identity / geometry (WT) ---
@export var display_name: String = "I-16 Type 24"
@export var span_m: float = 9.0
@export var length_m: float = 6.1
@export var height_m: float = 3.25
@export var wing_area_m2: float = 14.5
@export var mass_kg: float = 1760.0
## Moment-of-inertia tensor (diagonal, body axes: x roll, y pitch, z yaw),
## kg*m^2. Estimated from mass * (radius of gyration)^2 for a 6.1 m fighter:
## roll ~ m*(span/4)^2*0.35, pitch/yaw ~ m*(length/4)^2. Tunable feel knobs.
@export var inertia_kg_m2: Vector3 = Vector3(850.0, 2100.0, 2300.0)
## Center-of-gravity height above ground on gear, m (taildragger stance).
@export var gear_height_m: float = 1.35
## Nose-up stance pitch on the tailwheel, degrees.
@export var stance_pitch_deg: float = 12.0

# --- Engine M-63: power by altitude, WEP, thermal limit ---
## Calibrated rated shaft power at sea level, kW (100% throttle, no WEP).
## See calibration note above: reproduces 424 km/h @4400 m + 14.3 m/s climb.
@export var engine_power_kw: float = 464.0
## Factory M-63 takeoff rating, kW (1100 hp). Documentation only.
@export var engine_takeoff_power_kw: float = 820.0
## Supercharger rated altitude, m: full power up to here, then lapses.
@export var engine_rated_altitude_m: float = 4400.0
## Power lapse above rated altitude: P *= floor + (1-floor)*exp(-dh/scale).
@export var engine_derate_floor: float = 0.45
@export var engine_derate_scale_m: float = 4500.0
## WEP shaft-power multiplier while WEP is engaged (and throttle high).
@export var wep_power_factor: float = 1.18
## Minimum throttle for WEP to engage.
@export var wep_throttle_min: float = 0.85
## Engine temperature model, normalized 0..1 (get_state().engine_temp).
## WEP heats at heat_rise_wep_per_s, normal running cools toward cruise temp.
@export var heat_rise_wep_per_s: float = 0.10
@export var heat_cool_per_s: float = 0.06
@export var heat_cruise_temp: float = 0.35
## At/above this temperature WEP auto-cuts (overheat) until heat_wep_resume.
@export var heat_wep_cutoff: float = 0.95
@export var heat_wep_resume: float = 0.60
## Power loss factor while overheated (post-cutoff derate).
@export var heat_overheat_power_factor: float = 0.55
## Fuel: capacity, litres (I-16 type 24 internal tanks ~700 l).
@export var fuel_capacity_l: float = 700.0
## Fuel burn rate at rated sea-level power, litres/hour (full throttle,
## no WEP). Actual burn scales with shaft power drawn, so WEP and
## altitude lapse are reflected automatically.
@export var fuel_burn_lph_at_rated: float = 320.0
## Fuel flow at idle (throttle 0 but engine running), litres/hour.
@export var fuel_idle_lph: float = 25.0
## Static (zero-speed) thrust at rated sea-level power, N. Prop disc loading
## of the 2.8 m VISh prop; tuned so the takeoff run lands near 210 m.
@export var max_static_thrust_n: float = 10500.0
## Prop efficiency shape: eta = prop_eta0 * (1 - V/(denominator * V_ref)),
## floored at prop_eta_min. V_ref = max_speed_rated_ms (424 km/h @4400 m).
@export var prop_eta0: float = 0.80
@export var prop_eta_decay_denominator: float = 4.2
@export var prop_eta_min: float = 0.15
## Below this airspeed thrust uses the static-thrust cap instead of P/V.
@export var thrust_min_speed_mps: float = 5.0

# --- Aero polar (nonlinear, with stall) ---
## Lift-curve slope, per radian (linear region).
@export var cl_alpha_per_rad: float = 4.6
## Stall angle of attack, radians (~15 deg). CLmax = slope * alpha_stall.
@export var alpha_stall_rad: float = 0.262
## Post-stall CL falloff exponent shape: CL *= 1/(1+over^exp) style blend.
@export var stall_falloff_exp: float = 0.5
## Post-stall nose-drop: pitch moment coefficient per rad beyond stall.
@export var stall_drop_k: float = 1.1
## Zero-lift angle offset, radians (reflex/camber): CL = slope*(alpha-a0).
@export var alpha_zero_lift_rad: float = -0.035
## Parasitic drag coefficient, clean (gear up, flaps up). Cruise parasitic
## total = cd0 + flap_cd_combat = 0.025 (the calibrated value, see header).
@export var cd0: float = 0.019
## Oswald efficiency for induced drag CDi = CL^2/(pi*AR*e).
@export var oswald_e: float = 0.75
## Extra parasitic drag with gear down (or in transit, scaled).
@export var cd0_gear_down_add: float = 0.018
## Side-force (fuselage lateral damping) factor.
@export var side_force_k: float = 0.35
## Ground-effect lift multiplier at gear height.
@export var ground_effect_factor: float = 1.15
## Height band above gear height where ground effect fades, m.
@export var ground_effect_band_m: float = 3.0

# --- Flaps (WT IAS limits; states 0=combat, 1=takeoff, 2=landing) ---
@export var flap_combat_deg: float = 10.0
@export var flap_takeoff_deg: float = 20.0
@export var flap_landing_deg: float = 35.0
@export var flap_cl_combat: float = 0.12
@export var flap_cl_takeoff: float = 0.25
@export var flap_cl_landing: float = 0.45
@export var flap_cd_combat: float = 0.006
@export var flap_cd_takeoff: float = 0.020
@export var flap_cd_landing: float = 0.060
@export var flap_limit_combat_kmh: float = 395.0
@export var flap_limit_takeoff_kmh: float = 363.0
@export var flap_limit_landing_kmh: float = 260.0
## IAS width above the flap limit where flap effectiveness fades out.
@export var flap_fade_width_kmh: float = 30.0
## Landing-flap nose-up pitch moment coefficient.
@export var flap_pitch_moment_k: float = 0.35
## Pitch trim gain: stabilizer restoring rate demand per rad of AoA error
## from trim AoA (hands-off stability; stick demand adds on top).
@export var pitch_trim_gain: float = 2.2
## Pitch-rate damping coefficient (rate demand opposing pitch rate).
@export var pitch_damping_rate: float = 0.9
## Flap transit rate, deg/s (visual + aero effectiveness ramp).
@export var flap_rate_deg_s: float = 25.0

# --- Gear ---
@export var gear_limit_kmh: float = 260.0
## Gear transit time, seconds (full travel).
@export var gear_transit_s: float = 1.2
## Rolling friction coefficient on ground (runway).
@export var rolling_friction_mu: float = 0.04
## Brake deceleration, m/s^2 (ground, when braking requested via command
## owner convention: brakes are controller-internal; see FlightModel).
@export var brake_decel_mps2: float = 3.5
## Tailwheel steering authority full below this speed, km/h.
@export var ground_steer_full_kmh: float = 25.0
## Ground roll hold: bank-angle restoring gain on the runway (gear keeps
## wings level; stick demand adds on top). Prevents bank divergence.
@export var ground_bank_hold_gain: float = 2.5
## Ground roll-rate damping per second while in contact.
@export var ground_roll_damping: float = 3.0
## Ground heading hold gain (nose tracking on the runway roll).
@export var ground_heading_hold_gain: float = 1.5

# --- WT soft limits (NEVER hard clamps: vibration/drag/authority/damage) ---
@export var max_ias_kmh: float = 700.0
@export var max_mach: float = 0.75
@export var g_limit_min: float = -7.0
@export var g_limit_max: float = 15.0
## Flutter/shudder onset near limits (below the redline, km/h and Mach).
@export var flutter_onset_ias_kmh: float = 650.0
@export var flutter_onset_mach: float = 0.70
## Control-effectiveness falloff per unit overspeed beyond onset.
@export var flutter_falloff_k: float = 2.0
@export var flutter_min_effectiveness: float = 0.25
## Mach drag-rise slope above max_mach (soft wall: drag, never a clamp).
@export var mach_drag_rise_k: float = 2.0
@export var mach_authority_fade_k: float = 1.5
## Buffet ramp width beyond the G limit, g.
@export var buffet_ramp_g: float = 2.0
## Authority factor while beyond G limits.
@export var g_limit_authority_factor: float = 0.6
## Authority factor while stalled.
@export var stall_authority_factor: float = 0.4
## Minimum control effectiveness floor.
@export var control_eff_min: float = 0.15
## Structural damage accumulation rate per second at full overspeed.
@export var structural_damage_rate: float = 4.0
## Damage decay per second while back inside limits.
@export var structural_damage_decay_per_s: float = 0.10
## Damage at which a loaded surface separates (authority/lift loss).
@export var structural_separation_threshold: float = 1.0
@export var separation_authority_factor: float = 0.35
@export var separation_drag_add: float = 0.020
@export var separation_lift_factor: float = 0.55
## Visual flutter shake amplitude (surface deflection noise scale).
@export var flutter_shake_amplitude: float = 0.35

# --- Rotation dynamics (inertia channel; moments prop. to dynamic pressure) ---
## Reference dynamic pressure for full control authority: q at 60 m/s SL.
@export var control_q_ref_speed_mps: float = 60.0
## Angular damping coefficients (1/s at reference q, scaled by q).
@export var angular_damping_pitch: float = 0.5
@export var angular_damping_roll: float = 0.8
@export var angular_damping_yaw: float = 0.6
## Weathercock (directional) stability: yaw moment toward the velocity
## vector, proportional to sin(sideslip) * q-ratio. Without it the nose
## lags in a banked turn and sideslip diverges (probe: beta -> 90 deg).
@export var weathercock_k: float = 1.2
## Dihedral effect: roll moment proportional to sin(sideslip) * CL — the
## low wing in a sideslip lifts, rolling wings-level. Stabilizes bank.
@export var dihedral_k: float = 0.8
## Ground stance hold gain: how strongly the taildragger attitude
## (stance_pitch_deg) is enforced against the flight trim term while
## rolling on the ground. 1.0 = full correction per tau_pitch.
@export var stance_hold_gain: float = 2.5
## Ground rotation: above rotate_start_kmh the held pitch target eases
## from stance toward rotate_aoa_deg (pilot raises the tail and rotates
## for liftoff), reaching it at rotate_full_kmh. Without it the wing
## unloads at stance AoA, lift ~ weight, and the aircraft porpoises
## along the runway instead of lifting off (live Main probe).
@export var rotate_start_kmh: float = 90.0
@export var rotate_full_kmh: float = 135.0
@export var rotate_aoa_deg: float = 15.0
## Max commanded angular rates at full deflection + reference q, rad/s.
@export var max_pitch_rate_rad_s: float = 1.6
@export var max_roll_rate_rad_s: float = 2.6
@export var max_yaw_rate_rad_s: float = 0.9
## Inertia time constants, s (rate approach smoothing, keyboard-direct mode).
@export var tau_pitch_s: float = 0.35
@export var tau_roll_s: float = 0.25
@export var tau_yaw_s: float = 0.50
## G-load smoothing time constant, s.
@export var g_smooth_tau_s: float = 0.15

# --- Atmosphere ---
@export var sea_level_density: float = 1.225
@export var sea_level_sound_speed_mps: float = 343.0
## Exponential density scale height fallback if ISA formula unused. The
## model uses the ISA troposphere formula; this documents the scale.
@export var altitude_density_scale_m: float = 8500.0
## ISA lapse rate, K/m (troposphere).
@export var isa_lapse_rate_k_m: float = 0.0065
@export var isa_sea_level_temp_k: float = 288.15

# --- Prop / surface visuals (consumed by AircraftController) ---
@export var prop_idle_rev_s: float = 8.0
@export var prop_max_rev_s: float = 45.0
@export var aileron_max_deg: float = 25.0
@export var elevator_max_deg: float = 25.0
@export var rudder_max_deg: float = 25.0
@export var surface_smooth_tau_s: float = 0.08
@export var flutter_shake_deg_scale: float = 10.0

# --- Reference-only WT stats (documentation; never physics inputs) ---
@export var max_speed_rated_kmh: float = 424.0
@export var max_speed_rated_alt_m: float = 4400.0
@export var max_speed_series_note: String = "WT series 467/424/496/441 km/h"
@export var climb_mps: float = 14.3
@export var ceiling_m: float = 9300.0
@export var turn_time_s: float = 17.9
@export var takeoff_run_m: float = 210.0

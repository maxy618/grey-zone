# WT_AUDIT — War Thunder mechanics audit vs grey-zone (I-16 Type 24)

Date: 2026-12-11. Scope: audit + document only. No game code was modified by this audit.
Canonical column: **RB** (SPEC Rev.3 §0.1). Our numbers are code defaults in
`scripts/flight/aircraft_data.gd` / `flight_tuning.gd` / `scripts/weapons/weapon_data.gd` /
`scripts/camera/camera_config.gd` / `scripts/ui/hud_config.gd` (the `.tres` files in `data/`
carry almost no overrides — `data/aircraft/i16_type24.tres` sets only `display_name`,
`data/flight_tuning.tres` is an empty override).

## Sources and honesty rules

- WT unit stats: https://wiki.warthunder.com/unit/i-16_type24 (fetched live, lines 70–185).
  Published RB values used below: max speed **424 km/h @ 4400 m**, rate of climb **14.3 m/s**,
  turn time **17.9 s**, max altitude **9,300 m**, takeoff run **210 m**, engine **M-63**,
  length 6.1 m, span 9 m, wing loading 150 kg/m², base weight 1.76 t (RB column),
  max IAS **700 km/h**, Mach limit **0.75**, G limit **≈ −7/+15**, flap IAS limits
  **L/T/C 260/363/395 km/h**, gear limit **260 km/h**, armament **4 × 7.62 mm ShKAS**,
  ammunition **3,100 rounds**, fire rate **1,800 shots/min**, one-second burst mass **0.29 kg**.
  Page prose: the M-63 "is prone to quick overheating" (no WEP minutes published).
- WT weapon page: https://wiki.warthunder.com/collections/weapon/7_62mm_shkas — vehicle list
  only; no muzzle velocity / projectile mass / penetration table published there.
- WT mechanics index: https://wiki.warthunder.com/mechanics (77 articles, article feed) and
  https://wiki.warthunder.com/mechanics/236-hud (cockpit HUD designs). The current WT Wiki has
  **no dedicated numeric Mouse Aim / Instructor / overheating / flight-model article**
  (old `/Mouse_aim`, `/Instructor`, `/Flight_model`, `/Overheating` URLs return 404;
  `/controls` is a category listing). Where WT publishes no number, this audit says
  "WT unpublished" and describes only qualitative behavior. Community numbers are never
  presented as WT-published.
- Our measured behavior: headless suite `tests/flight/test_flight_model.gd` (52 pass / 0 fail,
  Godot 4.7.2) — measured values quoted below come from that run. Visual evidence:
  `qa/evidence/gameplay/m5_v02/`, `m5_v03/`.

Verdict key: **MATCH** = same behavior/values. **DIFFERS-FIX** = must fix (physics, controls,
frequently used important functions, anything affecting flight feel or combat).
**DIFFERS-OK** = acceptable for the minimalist cubic scope (intentionally omitted features,
SPEC-locked deviations, or WT-unpublished model-form choices).

---

## 1. Flight physics and performance

### 1.1 Lift / drag / stall / AoA model — DIFFERS-OK

- **WT:** no published CL-alpha, stall AoA, CD0 or polar on the unit page. Qualitative:
  stall = AoA beyond critical with lift loss, buffet, wing drop; flaps raise CL and drag.
- **Ours:** `flight_model.gd:238-239` alpha/beta from body-frame velocity. Linear CL to stall
  (`flight_model.gd:241-250`), `cl_alpha_per_rad = 4.2` (`aircraft_data.gd:45`),
  `alpha_stall_rad = 0.262` = 15.0° (`aircraft_data.gd:46`), post-stall falloff
  `(stall/|alpha|)^0.5` (`flight_tuning.gd:33`). CLstall = 1.10. Drag
  (`flight_model.gd:324-325`): CD0 0.045 + gear add 0.018 when down + flap CD + separation CD +
  induced `CL²/(π·AR·e)`, AR = 81/14.5 = 5.59, e = 0.75 → induced factor 0.0759.
  Side force (`flight_model.gd:333`) k_side 0.35. Stall nose-drop (`flight_model.gd:433-437`).
- **Verdict:** DIFFERS-OK. WT publishes no polar to match; linear + sqrt-falloff is a legitimate
  minimalist model-form. CLstall 1.10 is lowish but it is a tunable, not WT data. No fix.

### 1.2 Turn time — DIFFERS-FIX (P0)

- **WT RB:** 17.9 s.
- **Ours (measured):** **29.1 s @ 80 m/s** (combat flaps, mouse-aim sweep, `test_flight_model.gd:140-172`).
  That is +63% too slow. The prior flag (29.1 vs 17.9) is **confirmed**.
- **Root cause:** instructor AoA cap `mouse_aim_aoa_limit_factor = 0.92` (`flight_tuning.gd:23`)
  limits bank so required CL stays below 0.92 × stall CL (`flight_model.gd:374-379`); stall-protect
  fades pitch demand above 0.8 × stall AoA (`flight_tuning.gd:26`, `flight_model.gd:393-395`).
  At 80 m/s this caps sustained load to ≈2.5 g before drag/energy bleed. WT's instructor permits
  pulling to about stall AoA in a max turn.
- **Fix:** `flight_tuning.gd:23` `mouse_aim_aoa_limit_factor` 0.92 → 1.15–1.30;
  `flight_tuning.gd:26` `mouse_aim_stall_protect_factor` 0.8 → 0.95; optionally
  `aircraft_data.gd:46` `alpha_stall_rad` 0.262 → 0.30 (CLstall 1.10 → 1.26). Re-run the turn sweep;
  target the 16–20 s band (`test_flight_model.gd:170`). If still >20 s, raise combat flap CL
  0.15 → 0.25 (`aircraft_data.gd:31`, tunable model-form). Do **not** touch locked WT fields
  (mass 1760 kg, CD0 0.045, power 820 kW, wing area 14.5 m²).
- **Test honesty:** `test_flight_model.gd:172` passes on *any* finite time
  (`in_band or best_time < 1.0e8`) — G29 currently cannot fail. Tighten it to fail outside 16–20 s
  (or emit an explicit FAIL-report) as part of the fix.

### 1.3 Climb and energy retention — DIFFERS-OK (watch item)

- **WT RB:** climb 14.3 m/s; max speed 424 km/h @ 4400 m.
- **Ours (measured):** best climb **21.3 m/s** (+49% vs WT); TAS @3500 m cap **407.6 km/h**
  (gate band 395–445 PASS, `test_flight_model.gd:105`); sea-level equilibrium TAS 367.3 km/h;
  takeoff roll **272.0 m** vs WT 210 m (gate ≤300 PASS).
- **Verdict:** TAS = MATCH within gate (4400 m is unreachable: `PlayArea.MAX_ALTITUDE` = 3500 m).
  Climb excess is the flip side of the derate/eta tuning used to hit the TAS band
  (`aircraft_data.gd:81-90`); SPEC §4.3 consciously accepts climb slack (gate ≥12 m/s).
  DIFFERS-OK for scope, but if the turn fix (§1.2) is applied, re-measure climb — do not
  "fix" climb by lowering the derate floor without re-checking TAS.

### 1.4 Throttle / WEP model and overheating — DIFFERS-FIX timescale (P0), factor DIFFERS-OK

- **WT:** WEP = emergency power above 100% throttle with a thermal model (heat builds through
  colour zones over minutes-scale timers; prolonged red = power loss / engine damage).
  No WEP time or power % published for the I-16 Type 24; only "prone to quick overheating".
- **Ours:** `wep_power_factor = 1.18` (`aircraft_data.gd:24`); WEP engages only when
  throttle > 0.85 (`aircraft_data.gd:121`, `flight_model.gd:273`). Heat: rise 0.10/s, cool 0.05/s,
  cutoff 0.95, resume 0.60 (`aircraft_data.gd:25-27,74`; `flight_model.gd:274-283`).
  **Time to cutoff from cold = 9.5 s** of continuous WEP; cool-down 0.95→0.60 = 7 s.
  Overheat = binary WEP cutout, no engine damage.
- **Verdict:** 9.5 s is roughly 20–50× faster than WT's minutes-scale thermal timers — WEP becomes
  a 10-second burst instead of a climb/combat mode. **DIFFERS-FIX (timescale).** The 1.18 factor and
  the binary cutout (vs WT graduated damage) are DIFFERS-OK for minimalist scope.
- **Fix:** `aircraft_data.gd:25` `heat_rise_wep_per_s` 0.10 → 0.002–0.004 (≈4–8 min to cutoff) and
  `aircraft_data.gd:26` `heat_cool_per_s` 0.05 → 0.001–0.002 (keep ≈2:1 ratio). Keep cutoff/resume
  hysteresis. `test_wep_thermal` steps only 30 s (`test_flight_model.gd:243`) — extend it or inject
  heat directly.

### 1.5 Propeller / engine response — MATCH (qualitative), numbers DIFFERS-OK

- **WT:** no published prop RPM, spool time or static thrust. RB throttle response is effectively
  immediate; auto prop pitch.
- **Ours:** altitude derate `0.82 + 0.18·exp(−h/9000)` (`aircraft_data.gd:81-82`,
  `flight_model.gd:288`); prop eta `0.85·(1 − v/(117.8·4.9))` clamped [0.15, 0.85]
  (`aircraft_data.gd:84,90,136`); thrust = min(power thrust, static 12,500 N × throttle curve)
  (`flight_model.gd:292-294`). No spool lag — thrust responds the same tick as throttle.
- **Verdict:** MATCH in feel. The flat derate floor (0.82) is high for a naturally aspirated M-63
  but SPEC §4.3 explicitly sanctions retuning the derate shape to hit the TAS band with locked
  data intact. DIFFERS-OK, documented in-code. No fix.

### 1.6 Overspeed flutter → structural separation (no hard caps) — MATCH architecture

- **WT:** max IAS 700 km/h, Mach 0.75 published. Qualitative: past the limit → violent shake →
  surface separation if sustained; no speed clamp. No published onset/timer.
- **Ours:** no clamp verified (measured max IAS 814.5 km/h, 179 frames above 700,
  `test_flight_model.gd:393`). Drag rise above Mach/IAS limits (`flight_model.gd:321-325`),
  authority fade (`flight_model.gd:341-342`), flutter onset 650 km/h IAS / 0.70 Mach
  (`aircraft_data.gd:143-144`), effectiveness floor 0.25 (`flight_model.gd:344-347`).
  Structural damage accumulates only with flutter **and** |G| > 1 (`flight_model.gd:443-452`),
  then separation: lift ×0.55, CD +0.020, authority ×0.35 (`aircraft_data.gd:153-155`).
- **Verdict:** MATCH architecture — soft wall + flutter + separation with no hard cap is exactly
  WT-like. Onset numbers are DIFFERS-OK (WT unpublished). Optional: strengthen
  `test_flutter_activation` (it currently passes weakly, `test_flight_model.gd:410-413`).

### 1.7 Flap / gear limits and effects — limits MATCH, effects DIFFERS-OK

- **WT:** flap IAS limits L/T/C 260/363/395 km/h, gear 260 km/h. Qualitative: exceeding flap
  limit forces flaps up / rips them off; combat flaps are maneuvering flaps.
- **Ours:** limits exact (`aircraft_data.gd:37-40`). Effectiveness fades linearly to zero over
  30 km/h above the limit (`aircraft_data.gd:107`, `flight_model.gd:204-213`) instead of ripping
  off — SPEC §4.2 locked scope decision ("no flap structural failure"). ΔCL 0.15/0.25/0.45,
  ΔCD 0.010/0.020/0.060 (`aircraft_data.gd:31-36`); landing-flap nose-up moment
  (`flight_model.gd:439-440`). Gear toggle **refused** above 260 km/h IAS
  (`flight_model.gd:177-191`), transit 1.2 s (`aircraft_data.gd:109`), drag add 0.018 while down.
- **Verdict:** limits MATCH exactly. Fade-vs-rip and gear refusal are DIFFERS-OK (documented scope).
  No fix. (Optional later: `flap_fade_width_kmh` 30 → 10 for a sharper WT-like cutoff.)

### 1.8 Inertia / G limits — G limits MATCH, inertia model DIFFERS-OK

- **WT:** G limit ≈ −7/+15 published. No published inertia tensors or rotation rates.
  Qualitative: heavy controls at speed; pilot blackout at high G.
- **Ours:** G limits exact (`aircraft_data.gd:43-44`); smoothed load factor tau 0.15 s
  (`aircraft_data.gd:111`, `flight_model.gd:516-521`); beyond limits → buffet ramp 2 g and
  authority ×0.6 (`aircraft_data.gd:113,115`). No structural break from G alone (separation only
  via the overspeed chain, §1.6). Inertia: no tensor — first-order rate lag
  tau_pitch/roll/yaw = 0.35/0.25/0.5 s (`aircraft_data.gd:92-94`) + damping
  (`flight_model.gd:420-430`; note effective damping is half the nominal — `* HALF * dt`).
  Control effectiveness ∝ q clamped [0.15, 1] (`flight_model.gd:339-340`).
- **Verdict:** G limits MATCH. Lag+damping as a tensor stand-in, no blackout, no G-break:
  DIFFERS-OK minimalist scope. No fix.

### 1.9 Physics-only motion — MATCH

- **Ours:** plain Node3D + manual velocity; controller steps the model at fixed physics dt
  (`aircraft_controller.gd:93-108`); semi-implicit Euler (`flight_model.gd:497,505`); ground
  contact enters as forces (`flight_model.gd:460-491`) plus a documented position-clamp
  (`flight_model.gd:509-510`). Camera never drives physics.
- **Verdict:** MATCH with SPEC §0.4 ("real world object, never camera-attached, never
  kinematic-on-rails"). No fix.

---

## 2. Controls, instructor / mouse-aim, camera, surface visuals

### 2.1 Mouse-aim sight presentation — DIFFERS-OK (SPEC-locked), WT-visual gap noted

- **WT:** a movable mouse circle is the setpoint; the aircraft nose crosshair trails it;
  distance from nose crosshair to circle ∝ demand. The circle stays where the mouse was left.
- **Ours:** aim = absolute OS-cursor ray through the mouse position, target point 3000 m ahead
  (`aircraft_controller.gd:81-91`, `flight_tuning.gd:29`); the HUD pipper is screen-center
  (`hud.gd:268-280`). There is no aim circle at the mouse point and no nose crosshair — the only
  aim indicator is the visible OS cursor.
- **Verdict:** DIFFERS-OK per SPEC §5 lock (central reticle + cursor ray). The math works; the
  WT-style feedback visuals are missing. Optional post-Rev.3 polish: draw an aim circle at the
  projected mouse-ray point and a nose pipper at the forward projection in `hud.gd` (math unchanged).

### 2.2 Instructor response / smoothing / authority — MATCH qualitatively

- **WT:** smooth lagged chase, demand saturates at screen edge, no snap. Exact gains/caps/tau
  **unpublished** — do not invent them.
- **Ours:** PD rate commands — pitch gain 1.8 / D 0.9, roll 2.2 / D 3.6, yaw 1.5 / D 1.2
  (`flight_tuning.gd:9-14`); caps pitch 1.6 rad/s, roll 2.6 rad/s, yaw 0.9 rad/s
  (`flight_tuning.gd:15-17`); deadzone 0.002 rad (`flight_tuning.gd:28`); inertia lag then damping
  (`aircraft_data.gd:92-98`, `flight_model.gd:420-430`); no integral term. Convergence gate:
  30° step settles <2° in ≤3 s, overshoot <20% (`test_flight_model.gd:263-289`, measured settle 2.6 s).
- **Verdict:** MATCH qualitatively (lagged PD chase with caps and damping). Numbers cannot be
  matched to WT because WT does not publish them. DIFFERS-OK. No fix beyond §1.2.

### 2.3 Nose pointing vs velocity vector, coordination, stall protection — MATCH qualitatively

- **WT:** instructor points the **nose** at the circle (velocity vector lags by AoA), coordinates
  rudder in turns, limits AoA so mouse-aim alone will not stall/spin; deliberate stall needs
  keyboard override.
- **Ours:** nose seeks aim direction; pitch error measured in the lift plane
  (`flight_model.gd:365-371`), coordinated turn via bank demand + yaw PD (`flight_model.gd:372-398`),
  AoA bank cap and stall-protect fade (`flight_model.gd:374-379,393-395` — see §1.2 for the
  too-conservative values), stalled authority ×0.4 + nose-drop (`flight_model.gd:433-437`).
  Rudder coordination is via yaw PD + side-force weathervane (`flight_model.gd:333`), not active
  sideslip damping.
- **Verdict:** MATCH — closest WT analog in the build. Only the §1.2 cap values need fixing.

### 2.4 Keyboard pitch/roll/yaw and mixing — DIFFERS-OK (SPEC-locked)

- **WT stock preset:** A/D roll, Q/E rudder; W/S are throttle in the stock preset (pitch override
  is a rebind / FRC). Keyboard inputs override the instructor.
- **Ours (SPEC §5-locked):** W/S pitch with `invert_pitch = true` ⇒ W = nose-up after mapping
  (`aircraft_controller.gd:48-55`; keys in `project.godot:26-55`). Keyboard-only mode = direct
  rate demands at the §2.2 caps (`flight_model.gd:416-418`). Mixing: yaw key **overrides**,
  pitch/roll keys **add half authority** (`flight_model.gd:400-405`).
- **Verdict:** W/S-pitch differs from WT stock but is SPEC-locked ⇒ DIFFERS-OK. Mixing semantics
  MATCH WT override behavior. No fix.

### 2.5 Wheel throttle — DIFFERS-OK (SPEC-locked)

- **WT:** wheel = continuous throttle axis 0–100% (+WEP zone by pushing past 100%); step size
  preset-dependent and unpublished.
- **Ours:** ±0.05 per notch, persistent 0..1, clamped (`flight_tuning.gd:35`,
  `aircraft_controller.gd:39-40`, `main.gd:250-253`). No >1 WEP zone (Shift is the WEP key, §2.6).
  Note: `player_input_builder.gd` duplicates this logic but is **dead code in live play**
  (only tests use it; `main.gd`/`aircraft_controller.gd` own the live path).
- **Verdict:** DIFFERS-OK. Optional cleanup: delete/merge `PlayerInputBuilder` to prevent drift.

### 2.6 Shift WEP input — DIFFERS-OK (SPEC-locked)

- **WT:** no dedicated WEP key by default — WEP is throttle pushed past 100%.
- **Ours:** separate level-triggered bool (`control_input.gd:11`, `project.godot:56-60`),
  effective only with `has_wep` and throttle > 0.85 (`flight_model.gd:273`).
- **Verdict:** DIFFERS-OK per SPEC §0.1/§5 lock ("Shift = WEP"). The thermal timescale is the
  real problem — see §1.4.

### 2.7 RMB zoom-forward — MATCH (hold-to-zoom feel)

- **WT:** zoom camera (stock Z / wheel axis; RMB is a common rebind), hold-or-toggle by preset;
  aim/flight unaffected.
- **Ours:** RMB hold (`project.godot:66-70`) → FOV 70°→38° + dolly ×0.55, tau 0.12 s
  (`camera_config.gd:21-26`, `chase_camera.gd:84-89`). Zoom narrows FOV so the same cursor
  position means a smaller aim angle — WT-like, acceptable.
- **Verdict:** MATCH. No fix.

### 2.8 C free-look — DIFFERS-FIX (minor, P1)

- **WT:** hold C → mouse-look around the aircraft; flight path and guns unchanged; the instructor
  keeps flying toward the pre-C aim point; release returns behind the aircraft.
- **Ours:** C (`project.godot:71-75`) sets `mouse_aim_active = false`
  (`aircraft_controller.gd:69-70`). The camera freezes the aim direction for its blend
  (`main.gd:242-248`), but the **model stops chasing it** — rates decay to keyboard demands
  (zero with no keys), so attitude holds while velocity continues. Orbit clamps ±170°/±80°,
  0.22°/px, return tau 0.40 s (`camera_config.gd:28-33`).
- **Verdict:** DIFFERS-FIX (minor). During a long free-look the aircraft drifts off the WT
  "keep flying to the circle" behavior.
- **Fix:** in `aircraft_controller.gd:69-75`, while freelook is held keep `mouse_aim_active = true`
  with the frozen direction (`main.gd` already stores `_frozen_aim_dir`); keyboard branch only on
  actual keys. Add/extend the G21 freelook check.

### 2.9 Third-person chase camera (default view) — MATCH; FOV convention/collision DIFFERS-OK

- **WT:** third-person chase is the default air view (cockpit optional); lagged follow behind/above,
  world-level horizon, camera pulls in for terrain.
- **Ours (current code, verified):** `main.gd:142-151` builds `ChaseCamera` with `current = true`;
  there is no cockpit camera anywhere in `scripts/`/`scenes/`. The m5_v02 "cockpit-first-person"
  evidence was the Model sibling not following the physics node — fixed by `ModelFollower`
  (`scripts/integration/model_follower.gd`). Framing: distance 9.5 m, height 2.8 m, position
  tau 0.12 s, orientation tau 0.20 s, look-ahead 30 m blended toward aim (`camera_config.gd:9-19`,
  `chase_camera.gd:122-137`); world-up horizon (`chase_camera.gd:81-82`). FOV 70° is **vertical**
  (Godot) — not 1:1 comparable to WT's figure. Collision = ground clamp y ≥ 1.0 m only
  (`chase_camera.gd:108-110`); no terrain pull-in (consistent with the SPEC §8 no-collider policy).
- **Verdict:** default view now MATCHES WT (the earlier flag is resolved in current code).
  FOV convention and no-collision are DIFFERS-OK. Optional later: raycast pull-in once colliders exist.

### 2.10 Control-surface visual deflections — ranges MATCH, gear rate DIFFERS-FIX (P1)

- **WT:** elevator ≈20–30° up / 15–20° down, ailerons ≈15–25° differential, rudder ≈20–30°
  (real-aircraft-typical; per-aircraft FM values unpublished); travel compresses at high speed.
- **Ours:** symmetric ±25° elevator/aileron/rudder, flap max 35° (`flight_tuning.gd:55-58`),
  per-setting flaps 10/20/35° (`aircraft_data.gd:28-30`), gear retract 90°
  (`flight_tuning.gd:59`); smoothing tau 0.08 s (`flight_tuning.gd:50`,
  `surface_animator.gd:66-72`); prop idle 8 → max 45 rev/s (`flight_tuning.gd:52-53`).
  **Defect:** the gear visual lerps with the 0.08 s tau (≈90% in ~0.18 s) while the physics
  transit is 1.2 s (`aircraft_data.gd:109`) — visual/physics mismatch against SPEC §4.5
  ("1.2 s linear"). No compression-based deflection reduction (authority fades in the model instead).
- **Verdict:** ranges MATCH typical WT; gear rate DIFFERS-FIX.
- **Fix:** `surface_animator.gd:109-115` — drive gear angle linearly over `data.gear_transit_s`,
  synced to the model's gear state/transit timer, instead of the tau-lerp.

### 2.11 Input smoothing / deadzone / saturation — DIFFERS-OK

- **WT:** per-device axis deadzone/nonlinearity/multiplier are configurable; stock defaults unpublished.
- **Ours:** InputMap deadzone 0.2 on all actions (`project.godot`) — inert for digital keys/buttons,
  and no analog bindings exist yet. Mouse-aim deadzone 0.002 rad (§2.2). Saturation: ControlInput
  ±1 clamped, rate caps (§2.2), throttle clamped 0..1. Visible absolute cursor aiming
  (`main.gd:23,56`) saturates at the FOV half-angle at the window edge (WT's relative circle does not).
- **Verdict:** MATCH functionally for a keyboard-only build. DIFFERS-OK. Revisit only if
  gamepad/joystick support is added.

---

## 3. Weapons, lead indicator, HUD, ground handling, AI

### 3.1 Gun ballistics — MATCH structure; ROF semantics + spread DIFFERS-FIX (P1)

- **WT:** 4 × ShKAS, 1,800 shots/min, 3,100 rounds, one-second burst mass 0.29 kg
  (unit page). Muzzle velocity / projectile mass / drag are **not published** on the WT weapon
  page (`collections/weapon/7_62mm_shkas` is a vehicle list only). Convergence is player-set
  (300 m is a common low-tier choice; no published default).
- **Ours:** muzzle velocity 825 m/s (`weapon_data.gd:13`, SPEC-provisional, correctly documented
  at `weapon_data.gd:6-9`), 1,800 rounds/min (`:14`), projectile mass 0.0105 kg (`:15`),
  quadratic drag k tuned for ≈25% speed loss by 400 m (`:18`), convergence 300 m (`:19`),
  gravity factor 1.0 (`:20`), 775 rounds/gun = 3,100 (`:59`). Four physical muzzles
  (`weapon_data.gd:47-50`), all fired simultaneously per interval (`gun_controller.gd:185-207`),
  converged to CG + forward × 300 m (`gun_controller.gd:233-238`). Projectiles inherit shooter
  velocity, integrate gravity + quadratic drag (`ballistic_math.gd:52-64`), segment-sphere hit
  test r = 4.5 m (`weapon_data.gd:78`).
- **Verdict:** MATCH on ammo, 4-muzzle convergence, gravity/drag structure, velocity inheritance.
  Muzzle velocity 825 m/s = DIFFERS-OK (WT unpublished; SPEC-provisional).
- **DIFFERS-FIX 1 — ROF/burst-mass arithmetic (needs a coordinator decision, then a one-line fix):**
  WT burst mass 0.29 kg/s with a realistic ~0.0097 kg round implies 1,800/min is the **combined**
  rate (≈450/min/gun). Ours treats 1,800 as **per-gun** and fires all four in parallel:
  7,200 rounds/min = 120/s → at 0.0105 kg that is 1.26 kg/s, 4.3× WT's 0.29 kg/s.
  `projectile_mass_kg` is also dead (defined at `weapon_data.gd:15`, never read — drag uses k).
  Continuous-fire endurance differs accordingly: ours 3,100 ÷ 120/s ≈ 26 s vs ≈103 s at the
  combined rate. **Fix:** decide explicitly in `WeaponData` — recommended: treat 1,800/min as the
  combined volley rate (volley interval = 60/1800 with 4 projectiles per volley), or keep per-gun
  1,800 and set projectile mass to 0.29·60/(1800·4) = 0.00242 kg with a comment. Either way, do not
  leave the mass field dead.
- **DIFFERS-FIX 2 — zero dispersion:** no spread anywhere (`grep spread|dispersion` in `scripts/`
  = 0 hits); every round flies exactly along the converged direction. WT guns have an accuracy/
  dispersion stat (value unpublished). **Fix if WT parity is wanted:** add `WeaponData.spread_rad`
  (playtest-tuned, explicitly *not* claimed as a WT value) + per-projectile random cone offset in
  `GunController._fire_volley`; keep the lead-solver centerline unchanged. If perfect accuracy is
  accepted for Rev.3 scope, record it as a DIFFERS-OK waiver instead.

### 3.2 LMB fire input — MATCH

- **WT:** LMB fires primary armament (standard mapping).
- **Ours:** LMB action (`project.godot:61-65`) → `ControlInput.fire` (`control_input.gd:12`) →
  `main.gd:254-256` → `GunController.update_fire` gated on fire + cooldown + ammo
  (`gun_controller.gd:167-173`). AI never fires (`ai_pilot.gd:76`).
- **Verdict:** MATCH. No fix.

### 3.3 Lead indicator — MATCH to SPEC/WT-AB; DIFFERS-OK vs WT-RB (SPEC-locked)

- **WT:** RB air has **no** lead indicator (manual estimation / tracers only); AB has an automatic
  constant-velocity lead pipper. SPEC §0.5 deliberately requires a working marker in our
  RB-canonical build — a locked deviation, not a bug.
- **Ours:** iterative intercept solver with relative motion, shooter-velocity inheritance, gravity
  drop term and a scalar drag time correction 1.16 (`ballistic_math.gd:24-49`,
  `weapon_data.gd:25`); ≥8 fixed-point iterations, tolerance 1e-4 (`weapon_data.gd:35-37`).
  Marker picks the nearest target inside a 60° nose cone < 2,500 m, projects to screen, smooths
  with tau 0.08 s (`lead_marker.gd:91-122,146-168`). Same math path as projectile integration (G18).
- **Verdict:** MATCH to SPEC §7.3 / WT-AB behavior. DIFFERS-OK vs WT-RB (SPEC lock — do not "fix"
  it away). Caveats, both DIFFERS-OK: solver uses the scalar 1.16 drag correction rather than full
  drag integration (SPEC-sanctioned, G18-verified); marker solves from CG and ignores per-muzzle
  convergence offset (negligible at 300 m, ±2.7 m wing-gun offset at 100 m). No fix for Rev.3.

### 3.4 HUD / instruments — MATCH core; three additive gaps + confirmed overlap bug (P1)

- **WT:** IAS primary speed readout (TAS toggleable in Options), throttle %, WEP overheat
  warnings, compass/heading tape, stall buffet cues.
- **Ours:** IAS integer (`hud.gd:199,207`; IAS computed correctly at `flight_model.gd:228`),
  ALT m, VS m/s, THR % + bar, WEP HEAT bar (warn 0.60 / crit 0.85, `hud_config.gd:47-48`),
  FLAP/GEAR lamps, ammo per gun, compass tape ±30° at 7 px/deg (`hud.gd:282-311`),
  central pipper (`hud.gd:268-280`), bounds/OVERLOAD warnings (`hud.gd:222-226`).
- **Verdict:** MATCH on IAS/ALT/VS/throttle/compass/pipper/ammo/lamps. Three minor DIFFERS-FIX
  (all additive HUD-only, data already exists):
  1. **No TAS readout** — add TAS km/h = `airspeed_mps × 3.6` label in `hud.gd` (WT allows IAS/TAS toggle).
  2. **No WEP time-to-cutoff** — add seconds-to-cutoff = (0.95 − heat) / `heat_rise_wep_per_s` while
     `wep_active` (values at `aircraft_data.gd:25,27`; note §1.4 retunes the rate — compute from data, not literals).
  3. **No stall/AoA warning** — `model.stalled` exists (`flight_model.gd:309`) but HUD never reads it;
     add a "STALL" branch in `hud.gd` `_refresh` (priority: below bounds warning, above OVERLOAD).
- **HUD overlap (m5_v02 flag) — CONFIRMED, DIFFERS-FIX (P1 layout bug, still in current code):**
  `qa/evidence/gameplay/m5_v02/01_spawn.png` and `m5_v03/01_spawn.png` both show the bottom-right
  cluster garbled (labels/bars stacked on one rect) and the left numbers tight/overlapping.
  Root cause: in `hud.gd` `_build`, left labels correctly go to `_panel_box(_left_panel)`
  (`hud.gd:93-95`), but the right cluster is parented directly to the `PanelContainer`
  (`hud.gd:99-107`) — a PanelContainer fits only its one VBox child (`hud.gd:132-136`), so all
  nine right controls fight for the same rect. The code even documents this (`hud.gd:139-142`)
  and `_panel_box` exists; the right side just doesn't use it.
  **Fix:** `hud.gd:99-107` — replace every `_right_panel` argument with `_panel_box(_right_panel)`
  (9 call sites). Re-capture the spawn frame to verify; if the left panel still looks tight,
  check VBox separation / label minimum sizes at capture resolution.
  (Also visible in m5_v03 spawn: the aircraft itself is out of frame at spawn — camera framing at
  spawn, separate from HUD parenting; worth one capture-tool check.)

### 3.5 Ground handling / takeoff / landing — MATCH structure; dead rotation field DIFFERS-FIX (P1)

- **WT:** takeoff run 210 m published; no rotation-speed or tailwheel numbers published
  (ground-loop/torque behavior is emergent).
- **Ours:** gear height 1.35 m, stance pitch 12°, rolling friction mu 0.04
  (`aircraft_data.gd:64-66`); brakes 3.5 m/s² on B (`aircraft_data.gd:127`,
  `aircraft_controller.gd:106-107`); tailwheel steering fading 25→0 km/h
  (`aircraft_data.gd:125`, `flight_model.gd:478-481`); stance moment (`flight_model.gd:484-490`);
  gear blocked above 260 km/h IAS, 1.2 s transit (§1.7). Measured takeoff roll 272 m (§1.3).
  Player spawns airborne (`main.gd:198-200`); runway takeoff happens after a landing (SPEC C5).
- **Verdict:** MATCH structure. DIFFERS-FIX: `rotation_speed_mps = 55.0` (`aircraft_data.gd:129`)
  is **dead** (never read) and liftoff is ungated — pitch-up works at any ground speed through the
  0.15 effectiveness floor, despite the comment at `flight_model.gd:457-459` claiming a rotation gate.
  **Fix:** either wire it (scale pitch demand by `clamp(ground_speed/55)` while `ground_contact`)
  or delete the field and fix the comment. Wiring is recommended (prevents 5 m/s "takeoffs").
- Crash/belly handling: none (gear-up contact sinks to y=0 via PlayArea clamp and keeps "flying").
  DIFFERS-OK for Rev.3 (SPEC locks out the damage model; waiver recorded). No ground-loop/P-factor:
  DIFFERS-OK (WT emergent, unpublished). Verify tailwheel steer sign on video (yaw-right key →
  nose-right on ground; `flight_model.gd:481` uses a negative sign).

### 3.6 AI target behavior — MATCH; dead bank-limit field DIFFERS-FIX (P1)

- **WT:** no AI flight-model spec (WT AI flies the same FM).
- **Ours:** exactly 2 AI on the same `AircraftData` + `FlightModel` (`main.gd:80-140`), driven only
  through `ControlInput` (`ai_pilot.gd:39-84`) reusing the instructor chase — AI cannot exceed the
  player envelope, so lead math against them stays honest. Throttle 0.72, never fires, flaps stay up,
  gear raised once after spawn (`ai_pilot.gd:74-81`). Seeded waypoints inside PlayArea with
  altitude/bounds safety overrides (`ai_pilot.gd:32-64`).
- **Verdict:** MATCH to SPEC §9. DIFFERS-FIX (minor): `ai_bank_limit_rad = 0.61` (≈35°, SPEC §9)
  is **never read** (`flight_tuning.gd:39`); the real AI bank cap is the shared
  `mouse_aim_bank_max_rad = 1.35` rad ≈ 77° (`flight_tuning.gd:19`, `flight_model.gd:373`), so AI
  targets bank far harder than the intended gentle target flight.
  **Fix:** wire the existing field — e.g. in `AiPilot.build_input`, blend `mouse_aim_dir` toward
  current forward when bank exceeds 0.61 rad, or add a per-aircraft bank-max override consumed at
  `flight_model.gd:373`. Also `ai_safety_margin_m` (`flight_tuning.gd:41`) is dead (code uses
  `AI_MARGIN × factor`, `ai_pilot.gd:47`) — delete it or use it.

---

## 4. Prioritized fix list

### P0 — flight-feel / physics / controls blockers

1. **Turn time 29.1 s → WT 17.9 s (DIFFERS-FIX).** `flight_tuning.gd:23`
   `mouse_aim_aoa_limit_factor` 0.92 → 1.15–1.30; `flight_tuning.gd:26`
   `mouse_aim_stall_protect_factor` 0.8 → 0.95; optionally `aircraft_data.gd:46`
   `alpha_stall_rad` 0.262 → 0.30. Re-run `test_turn_time` sweep, target 16–20 s.
   Tighten `test_flight_model.gd:172` so G29 actually fails outside the band.
2. **WEP overheat timescale 9.5 s → minutes (DIFFERS-FIX).** `aircraft_data.gd:25`
   `heat_rise_wep_per_s` 0.10 → 0.002–0.004; `aircraft_data.gd:26` `heat_cool_per_s`
   0.05 → 0.001–0.002. Extend `test_wep_thermal` beyond its current 30 s window.

### P1 — important missing / wrong functions

3. **Free-look should keep chasing the frozen aim (DIFFERS-FIX, §2.8).**
   `aircraft_controller.gd:69-75`: keep `mouse_aim_active = true` with `_frozen_aim_dir` while C held.
4. **Gear visual rate desync (DIFFERS-FIX, §2.10).** `surface_animator.gd:109-115`: linear drive
   over `data.gear_transit_s` synced to model state.
5. **Gun ROF semantics vs WT burst mass (DIFFERS-FIX, §3.1).** Decide combined vs per-gun 1,800/min
   in `WeaponData`; recommended: combined volley rate. Remove the dead `projectile_mass_kg` or wire it.
6. **HUD right-cluster overlap (DIFFERS-FIX, §3.4).** `hud.gd:99-107`: parent right controls to
   `_panel_box(_right_panel)`; re-capture spawn frame.
7. **HUD additive readouts (DIFFERS-FIX minor, §3.4).** TAS label, WEP seconds-to-cutoff label,
   STALL warning from `model.stalled` — all in `hud.gd`, data already exists.
8. **Rotation-speed gate (DIFFERS-FIX, §3.5).** Wire `rotation_speed_mps` (55) into ground pitch
   authority or delete field + fix `flight_model.gd:457-459` comment.
9. **AI bank limit dead field (DIFFERS-FIX minor, §3.6).** Wire `ai_bank_limit_rad` (0.61) in
   `AiPilot.build_input` or at `flight_model.gd:373`; delete/use dead `ai_safety_margin_m`.
10. **Gun dispersion (DIFFERS-FIX or waiver, §3.1).** Add `WeaponData.spread_rad` + per-shot cone in
    `GunController._fire_volley`, or record a DIFFERS-OK waiver for perfect accuracy.

### P2 — polish

11. WT-style aim circle + nose pipper visuals (`hud.gd`, math unchanged) — §2.1.
12. Remove/merge dead `PlayerInputBuilder` duplication — §2.5.
13. Strengthen `test_flutter_activation` to hold IAS > 650 km/h — §1.6.
14. Camera terrain pull-in once colliders exist — §2.9.
15. Verify tailwheel steer sign on ground video — §3.5.
16. Check spawn framing (aircraft out of frame in m5_v03 spawn capture) — §3.4.

### Explicitly DIFFERS-OK (do not "fix" — minimalist scope / SPEC locks / WT unpublished)

- No tank-style engine shutoff, mixture, prop pitch, supercharger gears, radiators/MEC,
  manual engine controls (WT RB auto-manages these; omitted by design).
- No damage model: no pilot blackout, no G-break, no flap rip-off, no engine damage on overheat
  (binary WEP cutout instead), no fuel/ammo fire — SPEC Rev.2 scope.
- W/S pitch, wheel-only throttle, Shift = WEP key (SPEC §5 locks vs WT stock preset).
- Central pipper + absolute cursor ray instead of WT movable circle (SPEC §5 lock; visuals P2).
- Polar/inertia/derate/eta model-form constants (WT publishes none of these).
- FOV 70° vertical vs WT convention; no camera collision (no-collider map policy).
- Climb 21.3 vs 14.3 m/s (SPEC-accepted slack; re-measure after the turn fix, do not chase blindly).

## Appendix — source map

| Topic | WT source | Our source |
|---|---|---|
| Unit stats, limits, armament | https://wiki.warthunder.com/unit/i-16_type24 | `aircraft_data.gd`, `weapon_data.gd:3-8` |
| ShKAS collection | https://wiki.warthunder.com/collections/weapon/7_62mm_shkas | `weapon_data.gd`, `data/weapons/shkas_762.tres` |
| Mechanics index / HUD article | https://wiki.warthunder.com/mechanics , https://wiki.warthunder.com/mechanics/236-hud | `hud.gd`, `hud_config.gd` |
| Controls category | https://wiki.warthunder.com/controls | `project.godot` [input], `aircraft_controller.gd` |
| Measured behavior | — | `tests/flight/test_flight_model.gd`, `qa/evidence/gameplay/m5_v02|v03/` |

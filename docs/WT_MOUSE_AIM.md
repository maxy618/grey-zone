# War Thunder Mouse-Aim Control — Research & Target Design

> **Scope:** aircraft mouse-aim in War Thunder (WT), mapped to grey-zone (Godot).
> Same principles apply to ground vehicles (turret/camera follow the aim point);
> ships are excluded per tasking. This is a research + normative-design document.
> It does **not** change game code.
>
> **User complaint answered:** our white crosshair was glued to screen center;
> in WT you move a circle (the aim marker) like a joystick from center in any
> direction, the camera follows it and the aircraft turns toward it — the circle
> leads, aircraft + camera follow. In ours, the camera rotated around and the
> aircraft then turned after the camera.
>
> **Normative addendum (user, 2026-12-12):** two-circle semantics are normative —
> (1) player aim circle (mouse virtual joystick) vs aircraft circle (actual
> nose/velocity direction); the aircraft converges its circle onto the player's
> **only through physics** (instructor → control surfaces, within authority,
> smooth/inertial, no magnetic snap/teleport), yet responsive enough for brisk
> mouse control; (2) keyboard WASD has **higher priority**: while held, the
> aircraft ignores mouse-circle divergence and follows keys; on release it
> smoothly re-converges to the mouse circle (no jerks on either transition).
> Both rules are encoded as named tunables in §6.

---

## 0. TL;DR — the model in one paragraph

In WT **Mouse Aim** the mouse does not rotate the camera 1:1. The mouse moves a
**virtual aim point (white circle)** on screen. That point defines a desired
direction in the world. An onboard autopilot — the **Instructor** — continuously
computes pitch/roll/yaw surface commands to rotate the aircraft's nose (and,
through flight physics, its velocity vector) toward that desired direction,
subject to the airframe's real authority: turn-rate caps, G/AoA limits, inertia
and damping. The chase camera is tethered to the aircraft and **lags behind**
both the aim point and the nose, so on screen you see three things with a
consistent ordering: **aim circle (leads) → nose pipper (follows through
physics) → camera frame (follows the nose with lag)**. Free-look (`C`) decouples
the camera from the aim point entirely. Keyboard pitch/roll/yaw keys override
the Instructor while held. Zoom scales mouse sensitivity down so fine aim stays
possible at narrow FOV. Nothing snaps: every transition is rate-limited and
smoothed, which is exactly why it feels like flying a heavy aircraft rather
than orbiting a camera.

WT publishes **no numeric internal values** for instructor gains, smoothing
rates, camera lag constants, or aim-circle geometry. Every such number below
is marked **WT unpublished**; the only published numbers are the user-facing
setting ranges in §2. Our tunables (§6) are therefore *starting points to tune
by feel*, derived from the bird reference implementation (§4) and WT's
published setting semantics — never presented as WT's internal constants.

---

## 1. Sources & citation policy

Every WT claim carries a URL. Search-result summaries are treated as pointers;
directly fetched wiki pages are the primary evidence. Where WT publishes no
value, the doc says so explicitly instead of inventing one.

| # | Source | URL | What it evidences |
|---|--------|-----|-------------------|
| S1 | WT Wiki — Setting up control axis and sensitivity (Wiki Team) | https://wiki.warthunder.com/controls/4785-setting-up-control-axis-and-sensitivity | Dead zone, nonlinearity (1–2.5 typical), multiplier, sensitivity-as-response-time semantics |
| S2 | WT Wiki — Controls index (14 articles) | https://wiki.warthunder.com/controls | Article catalogue; confirms no dedicated "Mouse Aim"/"Instructor" mechanics page exists on the current wiki (both guessed URLs 404 — verified by fetch) |
| S3 | WT forums / community guides via search (mouse-aim mechanics, instructor AoA limiting, keyboard override, free-look separation, zoom sensitivity, wobble fix) | see inline citations in §2 | Circle-leads/instructor-follows model; AoA/stall protection; keyboard override + snap-back; `C` free-look decoupling; separate aim/camera/zoom sensitivity sliders |
| S4 | bird reference implementation (local, `D:\bird`) | `src/engine/Input.js`, `src/engine/CameraRig.js`, `src/locomotion/FlightModel.js`, `src/ui/HUD.js` | Exact virtual-stick algorithm + parameters (§4) — a *technique reference*, not WT internals |
| S5 | grey-zone current code | file:line citations in §5 | Gap analysis against the live tree (re-read after the parallel M5 `AimDirector` rework landed) |

**Honest negative finding:** there is no official WT wiki page titled
"Mouse Aim" or "Instructor" describing the algorithm (both
`https://wiki.warthunder.com/Mouse_aim` and
`https://wiki.warthunder.com/Instructor` return 404; the Controls index lists
14 articles, none of them a mouse-aim mechanics spec — S2). WT's internal
gains/rates/lags are **WT unpublished**. Community/forums sources (S3) agree
on the *model* (circle → instructor → surfaces; camera follows aircraft) but
publish no internal constants either.

---

## 2. (a) WT mouse-aim model, step by step

### 2.1 Input → aim point on screen

- Moving the mouse moves a **white circle cursor** on screen. It is the
  destination point you command the aircraft to fly toward; the aircraft's
  guns/nose are shown by a separate crosshair/pipper. The Instructor
  "continuously tries to bridge the gap between your aircraft's current
  heading and your mouse cursor" (S3).
- The circle is **not** the OS cursor and is **not** clamped to screen pixels
  in the way a desktop cursor is: it is a virtual aim point whose screen
  offset from center encodes a desired direction. Yank the mouse far and the
  HUD shows short perpendicular tick marks indicating maximum deflection —
  i.e. the aim point saturates at a maximum commanded deflection rather than
  wrapping or flipping (S3). *Exact saturation geometry: WT unpublished.*
- Mouse Aim is the default aircraft scheme in Arcade/Realistic; the separate
  **Mouse Joystick** mode (virtual stick inside a boundary circle, instructor
  off) is a different mode used mainly for Simulator — do not confuse the two
  (S3). Our target design (§6) implements **Mouse Aim** semantics (circle
  leads, instructor converges), borrowing only the *bounded-stick input
  technique* from bird/Mouse-Joystick-style implementations.

### 2.2 Aim point → desired direction

- The aim point defines a world-space desired direction (a ray/direction from
  the aircraft through the aim point). The Instructor's job is to make the
  aircraft point there: it "calculates how much to use the ailerons,
  elevators, and rudder to get your aircraft to point where you are looking"
  (S3). You never command surfaces directly in Mouse Aim.
- Convergence is **through physics only**: bank + pitch (and coordinated yaw)
  within the airframe's authority. The nose cannot teleport to the circle;
  it chases it at the aircraft's achievable turn rate. This is the core of
  the normative two-circle rule (§6.1).

### 2.3 Desired direction → Instructor → control surfaces

- The Instructor is a fly-by-wire/autopilot layer between input and flight
  model: it coordinates aileron/elevator/rudder, trims, and compensates for
  damage/asymmetry (S3).
- **Authority limits (why it feels like a real aircraft):**
  - It prevents unrecoverable stalls/spins by **limiting angle of attack**:
    as AoA approaches the critical value it progressively refuses more
    elevator, dampening pitch authority instead of letting the wing stall
    (S3).
  - It caps bank/G demand so required lift stays below stall CL; in tight
    turns it may refuse full elevator ("slugging", limited snap turns) —
    peak maneuverability is traded for stability (S3).
  - At high speed, control compression and correction-loop fighting can
    produce wobble/jitter if sensitivity is mis-set (S3) — see §2.6.
  - Ground-avoidance / auto gear-flap / auto-trim helpers exist and can be
    toggled in settings (S3); they are *not* part of the aim loop proper.
- *Instructor gains, PID rates, AoA margins: WT unpublished.*

### 2.4 Camera follow / lag (camera follows aircraft, never leads)

- The third-person camera is **tethered to the aircraft's physical
  orientation**, not to raw mouse deltas. As the aircraft rolls/pitches to
  chase the circle, the camera drags/eases along with it (S3).
- WT builds permanent camera smoothing/inertia ("ease-in/ease-out"): the
  camera takes a fraction of a second to accelerate to mouse speed and to
  stop. Setting camera smoothing to 0 minimizes but does not remove the
  underlying engine delay (S3). *Lag constants: WT unpublished.*
- Consequence for feel: on screen the aim circle is always *ahead* of the
  nose pipper during a maneuver, and the nose is ahead of where the camera
  frame center is settling. That visible ordering — circle leads, nose
  follows, camera trails — is the WT signature the user asked for.

### 2.5 Zoom scaling

- WT has a **separate "Sensitivity in zoom"** setting: mouse sensitivity
  while zoomed (RMB / gunner sight) is scaled independently, typically set
  much lower (community ranges ~20–40%) for precise micro-adjustment (S3).
- Aim sensitivity, free-look camera speed, and zoom sensitivity are three
  distinct sliders — changing one does not scale the others (S3). Our design
  mirrors this with separate named tunables (§6.4).

### 2.6 Sensitivity, nonlinearity, deadzone (published semantics)

From the official wiki guide (S1) — these definitions are WT-published:

- **Sensitivity = response time.** At 100% the virtual stick/surfaces are in
  sync with input; reducing sensitivity introduces lag/delay in both
  deflection *and* return-to-neutral. Minimum sensitivity = very slow,
  delayed feedback. (S1, "Setting sensitivity")
- **Nonlinearity** reshapes the response curve: values >1 reduce sensitivity
  near center (fine aim) while preserving edge authority. WT states typical
  pitch/roll/yaw nonlinearity ranges **1 to 2.5**; 1.0 = fully linear (S1,
  "Nonlinearity").
- **Dead zone** = radius around center where movement is ignored; larger
  values suppress center oscillation/drift (S1, "Dead zone").
- **Multiplier** scales total surface deflection (1.0 = 100% at full stick;
  <1 caps authority and can prevent stall in tight turns) (S1, "Multiplier").
- Community wobble fix consistent with S1: keep sensitivity at 100% (no
  artificial lag → no pilot-induced oscillation) and use nonlinearity
  ~1.5–2.0 for a precise center (S3). Lowering sensitivity to calm wobble
  backfires because the lag makes pilots over-correct (S3).

*Mouse Aim circle speed / aim-sensitivity mapping to screen motion: WT
unpublished (only the % slider exists in UI; community aim-sensitivity
ranges ~15–30% are preference, not spec — S3).*

### 2.7 Free-look (`C`) separation from aim

- Holding `C` (free-look) moves **only the camera**; the aim point / flight
  command stays where it was. WT treats free-look speed as its own setting
  ("Camera mouse look speed") (S3).
- While `C` is held, mouse motion does not shift the instructor's target —
  this is also the standard technique to stop the instructor "snap-back"
  after keyboard maneuvers (S3, §2.8).
- On release the camera returns to chase; the flight command never changed
  during the look-around (S3).

### 2.8 Keyboard mixing — keys override while held (verified)

**Verified: yes, WT keyboard pitch/roll input overrides mouse aim while
held.** Community/forums evidence (S3):

- "Pressing W/S (pitch) or A/D (roll) tells the game to bypass the mouse
  pointer and deflect the control surfaces directly" for as long as the keys
  are held; keyboard taps also grant slightly more authority than the mouse
  alone for snap maneuvers (S3).
- On release, the Instructor re-takes priority and flies toward the mouse
  circle again — players report an abrupt "snap-back" lurch if the cursor
  was left far deflected (S3). **WT's release transition is therefore *not*
  perfectly smooth in practice; our normative design (§6.3) deliberately
  improves on this with rate-limited re-convergence, per the user's
  addendum.** The doc records WT behavior honestly and the target design
  normatively.

### 2.9 Screen-edge behavior

- WT's aim point saturates at maximum deflection (tick marks at max
  deflection, §2.1) instead of flipping, wrapping, or getting stuck at the
  pixel edge (S3). The aircraft keeps turning at capped rate toward a
  saturated desired direction; as the nose/camera catch up, the circle's
  screen offset naturally shrinks. *Exact edge geometry: WT unpublished.*
- Contrast with bird's known bug (§4.3): bird's cursor-steer stick is derived
  from absolute cursor position, so at the physical screen edge the stick
  saturates *and* the underlying aim rotation stalls (cursor can't move
  further), breaking sustained turns. WT avoids this class of bug because
  the aim point is virtual (not the clamped OS cursor) and the desired
  direction persists until the aircraft converges.

### 2.10 Ground vehicles (same principle, briefly)

Tanks use the same "aim point leads, vehicle follows" idea for turret/camera:
turrets traverse toward the mouse-cursor direction (official wiki example:
multi-turret tanks fire all turrets that can bear on the cursor direction —
https://wiki.warthunder.com/mechanics/5392-how-to-shoot-on-multi-turreted-tanks).
Ships are out of scope per tasking.

---

## 3. (b) Why it feels realistic

1. **Inertia & limited authority.** The nose chases the circle at the
   airframe's real turn rate, with roll/pitch inertia and damping. A hard
   mouse flick commands a direction, not an instant orientation — the
   aircraft banks, pitches, and settles. Snap/teleport would feel like a
   camera orbit; rate-limited convergence feels like mass (S3, §2.3–2.4).
2. **Instructor as fly-by-wire.** Coordination (bank-to-turn, rudder),
   AoA limiting, stall protection and trim happen below the player's
   intent layer. The player flies *intent* ("point there"), the system
   flies *surfaces* — matching how the user describes WT ("circle leads,
   aircraft follows") (S3).
3. **Smoothing everywhere, but no dead lag.** Aim direction, surface
   response, and camera each have their own smoothing/lag stage (§2.4,
   §2.6). WT's published sensitivity semantics warn that *excess* lag causes
   wobble/PIO, while nonlinearity gives center precision without lag (S1,
   S3). Realism comes from *shaped* response, not delay.
4. **Velocity vector vs nose.** In a banked turn the velocity vector lags
   the nose (the aircraft points into the turn while momentum carries it
   along a wider arc; sideslip/AoA separate nose direction from flight
   path). Because WT integrates real aerodynamics, the flight-path marker
   and nose pipper visibly diverge in maneuvers — you steer the nose, the
   trajectory follows through physics. (Model-level consequence of §2.3;
   no WT numeric AoA/sideslip values published.)
5. **Camera as trailing witness.** The lagged chase camera (§2.4) sells
   weight: the world swings *after* the maneuver starts. A camera that
   leads (our old bug, §5) destroys this — it makes the aircraft look like
   it's chasing the view instead of the view chasing the aircraft.

---

## 4. (c) bird reference algorithm (exact parameters)

Reference: `D:\bird` (`src/engine/Input.js`, `src/engine/CameraRig.js`,
`src/locomotion/FlightModel.js`, `src/ui/HUD.js`). This is a *technique*
reference to translate into Godot — **do not copy code verbatim**.

### 4.1 Virtual stick state

- State: `virtX, virtY` (stick vector), `rawAimDir` (instant desired
  direction), `aimDir` (smoothed desired direction fed to flight model),
  `aimUp`, plus Euler cache `aimYaw/aimPitch` (`Input.js:12-24`).
- Stick radius **R = 0.55** (normalized units). Every write path clamps the
  stick vector to length ≤ 0.55 (`Input.js:100-104, 122-124, 189-195`).
- `rotateAim(yawDelta, pitchDelta)` rotates `rawAimDir` by yaw about
  `aimUp` then pitch about the recomputed right vector; in flat/grounded
  mode it uses yaw/pitch Euler with strict level horizon
  (`Input.js:198-220`).

### 4.2 Input modes

| Mode | Trigger | Behavior | Params |
|------|---------|----------|--------|
| Pointer-lock delta | pointer locked | Mouse deltas rotate aim directly (`sens = 0.0023 * zoomScale`); stick integrated from deltas and clamped to R=0.55 | `zoomScale = clamp(combatFov/86, 0.12, 1.0)` (`Input.js:94-104`) |
| Cursor-steer (no lock) | flight, not locked, not flat | Stick = absolute cursor offset from screen center: `scale = min(W,H)*0.34`, `vx=(cx-W/2)/scale*0.55`, clamped to R; **plus** small direct delta rotation (`0.0018 * zoomScale`) so the aim doesn't stall at edges | deadzone handled in `stepAim` (below) (`Input.js:115-130`) |
| Flat/grounded pan | grounded or weapon mode | Delta pan only, stick halved each event, level horizon enforced | `0.0032/0.0030 * zoomScale` (`Input.js:105-114`) |
| Touch drag | touch pointer | `moveAimVirtual(dx*0.0055*zoomScale, -dy*0.0055*zoomScale)` (stick-integrated) | `zoomScale` floor 0.18 (`Input.js:175-183`) |

### 4.3 `stepAim` — stick → aim rotation (the core loop)

Per frame (`Input.js:221-259`):

- Free-look / Alt-free / grounded: stick decays `exp(-8*dt)`; aim frozen
  w.r.t. stick (camera-only motion handled elsewhere).
- **Arrow-key aim:** yaw rate `2.2 rad/s`, pitch rate `1.9 rad/s`, scaled by
  `clamp(combatFov/86, 0.2, 1.0)`, applied via `rotateAim`.
- **Cursor-steer stick drive:** if `|v| > 0.08` (deadzone ≈ 0.08/0.55 ≈
  **14.5% of radius**; design intent documented as ~12% soft deadzone):
  `f = clamp((|v|-dead)/(0.55-dead), 0, 1)`, `rate = 2.4 * f^1.15 *
  clamp(combatFov/86, 0.18, 1.0) * dt`, applied along stick direction
  (pitch ×0.9). Response exponent **1.15** (mild nonlinearity).
- Pointer-lock mode: stick decays `exp(-2.8*dt)` (delta mode already rotated
  the aim directly).
- `aimUp` stabilization: slerp toward world-up-projected up at rate
  **3.2/s** (1.6/s when inverted), skipped near vertical (`|rawAimDir.y| ≥
  0.93`).
- **Final smoothing:** `aimDir.lerp(rawAimDir, 1-exp(-36*dt))` — rate
  **36/s** (≈28 ms time constant). This is the "responsive but never snapping"
  stage.

**Known edge bug (cursor-steer):** stick derives from absolute cursor
position, so at the physical screen edge the cursor stops, the stick
saturates at R, and sustained rotation relies only on the small bonus delta
term — turns feel stuck/broken at borders. WT avoids this (§2.9) because
its aim point is virtual and persistent. Our Godot design (§6.2) must use
**delta-integrated stick + saturation**, never absolute-cursor stick, or
must recenter/warp the cursor — delta integration is the robust choice.

### 4.4 Camera (`CameraRig.updateChase`, `CameraRig.js:57-137`)

- `smoothDir` lerps toward desired (aim override or aircraft forward) at
  rate **18/s** with aim override, **10.5/s** without — camera direction
  trails the aim/nose.
- Camera positioned behind `smoothDir` at `dist` (default 11, clamp 5–26),
  raised `dist*0.24`; look target = `playerPos + smoothDir*22`.
- Position damped at rate **24/s** (26/s in free-look); FOV damped 12/s.
- Free-look: orbit yaw/pitch from mouse deltas (`0.0048 / 0.0038` rad/px),
  pitch clamp ±1.25 rad; on release, `returning` blends back over ~0.22 s
  (`dt*4.5` decay). Ground floor smoothed separately (rate 5/s, +2 m margin).

### 4.5 Flight model consumption (`FlightModel.js:27-110`)

- Desired direction = `input.aimDir` (or yaw-only projection in level-flight
  mode). Target quaternion = lookAt(desired, aimUp) × rollOffset.
- Auto-bank: lateral error → bank demand clamped **±72°**, gain 1.48;
  rollOffset chases it at `dt*4.8`. Manual roll (A/D) rotates `rawAimDir`
  itself (rate `1.2 * agility`) so aim and aircraft stay coherent.
- Turn rate: `baseRate = 4.0 * agility` (agility clamped 0.48–1.62 from
  spec), pitch share ×1.6, yaw share ×(0.42 + 1.25·bankTurn); effective
  rate clamped to `[0.45, 1.85] × baseRate`; quaternion slerp
  `1-exp(-turnRate*dt)`. **This rate cap is the physics-only convergence**
  the normative model requires — no teleport, bounded chase.

### 4.6 HUD aim circle (`HUD.js:674-695`, `projectMarkers`)

- Two projected markers: `aim-circle` (desired direction projected to
  screen — the leader) and `nose-cross` (actual nose — the follower), plus
  lead/lock/target markers. Off-screen targets get an edge arrow clamped to
  an ellipse (`rx ≤ 0.42·W`, `ry ≤ 0.32·H`) — graceful edge behavior for
  *markers* (distinct from the stick edge bug above).

---

## 5. (d) Gap analysis vs grey-zone current implementation

> Re-read live on 2026-12-12 **after** the parallel M5 P0 rework landed an
> `AimDirector`. Line numbers below are current-tree. The rework fixed the
> headline complaint structurally; remaining gaps are listed as corrections
> in §7. (Pre-rework state is summarized in §5.1 for the record, since the
> user's complaint describes it.)

### 5.1 Pre-rework (the complained-about behavior)

- Crosshair glued to screen center: `hud.gd` drew a single central pipper
  (`center = canvas.size * HALF`) with no movable aim circle.
- Camera-led flight: `aircraft_controller.gd:81-91`
  `compute_mouse_aim_dir()` built the desired direction from the **camera
  ray through the OS mouse position** (`project_ray_origin/normal` +
  `mouse_aim_target_distance_m`), and `chase_camera.gd` looked along
  aircraft forward blended toward that ray. Moving the mouse rotated the
  camera frame first; the aircraft then turned after the camera. No virtual
  stick, no independent aim point, no two-circle semantics.

### 5.2 Current tree — what now matches the WT model

| WT requirement | grey-zone status | Evidence |
|---|---|---|
| Movable aim circle leads | ✅ `AimDirector` owns stick → `aim_dir`; HUD draws aim circle at `aim_circle_screen_pos` | `scripts/camera/aim_director.gd:75-130`; `scripts/ui/hud.gd:282-288` |
| Aircraft circle (nose) follows via physics | ✅ FlightModel instructor PD-chases `mouse_aim_dir` with rate caps, AoA/bank limits, inertia taus | `scripts/flight/flight_model.gd:360-408, 419-430`; gains in `scripts/flight/flight_tuning.gd:9-29` |
| Camera follows, never leads | ✅ `main.gd` stamps director aim onto input and camera; camera blends fwd+aim with orientation lag | `scripts/main.gd:247-274`; `scripts/camera/chase_camera.gd:129-155` |
| Free-look separation | ✅ Director freezes `aim_dir` in free-look; camera orbits; return tau | `aim_director.gd:110-113`; `chase_camera.gd:90-103` |
| Zoom-scaled sensitivity | ✅ Stick gain lerps to `stick_zoom_gain` by zoom blend | `aim_director.gd:105-107`; `camera_config.gd:55-56` |
| Edge saturation (no flip) | ✅ Stick magnitude clamped to 1.0 before curve; circle drawn at clamped pos | `aim_director.gd:91-94, 109` |
| Tunables as named data | ✅ Stick/camera values in `CameraConfig`; instructor gains in `FlightTuning`; HUD sizes in `HudConfig` | `camera_config.gd:45-62`; `flight_tuning.gd:9-29`; `hud_config.gd:31-38` |

### 5.3 Remaining gaps (normative corrections → §7 fix list)

1. **Absolute-cursor stick (bird edge bug reintroduced).**
   `aim_director.gd:86-90` derives stick from `get_mouse_position() -
   center`. At the physical screen edge the OS cursor stops, so the stick
   saturates and *stays* saturated only while the cursor is pinned at the
   edge — sustained turns depend on cursor position, exactly bird's bug
   (§4.3). WT's aim point is virtual/persistent (§2.9). **Fix:** delta-
   integrated stick (mouse-motion deltas accumulate into stick, clamped to
   radius), optionally with cursor recentering/warp. See §6.2.
2. **Aim derived from aircraft forward each tick (frame-coupled).**
   `aim_director.gd:115-124` computes desired = rotate(current aircraft
   forward, stick·max_deflection). The aim direction is therefore anchored
   to the *nose*, not an independent world-space aim point: as the nose
   chases, the desired direction moves with it (positive feedback / drift
   risk), unlike WT/bird where `rawAimDir` is an independent direction
   rotated by stick deltas. **Fix:** persistent `raw_aim_dir` rotated by
   stick *rates* (bird `rotateAim` technique), resynced to nose only on
   spawn/reset/free-look-return (§6.2).
3. **Keyboard priority is additive, not overriding (addendum violation).**
   `flight_model.gd:399-405`: yaw key *replaces* yaw cmd, but pitch/roll
   keys only *add* to the instructor cmd (×0.5 authority), still clamped by
   instructor caps. Normative rule: while pitch/roll/yaw keys are held, the
   aircraft **ignores mouse-circle divergence** and follows keys; on
   release it smoothly re-converges (§6.3). Current yaw-only override +
   additive pitch/roll does not implement this. Also no transition
   smoothing/blend on engage/release beyond the generic inertia taus.
4. **Dead controller ray path still live (dual source of truth).**
   `aircraft_controller.gd:69-75, 81-91` still computes camera-ray
   `mouse_aim_dir` every tick; `main.gd:257-259` overwrites it afterwards.
   Fragile ordering (physics-process order dependence) and a trap for
   future edits. **Fix:** remove/neutralize the ray path (director is the
   single source); keep `mouse_aim_active` semantics (§7).
5. **Nose pipper projection is fragile.**
   `hud.gd:293-298` projects `pos + fwd * aim_circle_radius_px * HALF`
   (≈8 m ahead) — a near point whose screen position swings wildly with
   camera distance/zoom and can sit far from the true nose direction
   marker. WT/bird project a *direction* (far point along forward, or
   angle-based offset). **Fix:** project `pos + fwd * nose_project_distance`
   with a named tunable (hundreds of meters), hide/clamp when behind.
6. **No pointer-lock delta mode.** Director is cursor-steer only. WT/bird
   support delta accumulation; without it, large/sustained deflections hit
   gap #1. Add delta mode (§6.2) — also enables consistent sensitivity
   independent of DPI/window size.
7. **Free-look stick decay uses aim smoothing rate.**
   `aim_director.gd:112` decays stick at `raw_aim_smooth_rate` (60/s) —
   effectively instant; bird uses `exp(-8*dt)` in free-look. Minor feel
   item; make it a named tunable (§6.4).
8. **Camera look blend is 50/50 fwd+aim.**
   `chase_camera.gd:137` averages forward and aim equally. WT camera trails
   the *aircraft* (aim influence indirect). With the director fixed (#2)
   this blend should be reduced/removed so the camera truly follows the
   nose and the circle visibly leads (§6.5). Flagged for playtest tuning,
   not a hard defect.

---

## 6. (e) Normative target design (Godot)

Zero magic constants: every value below is a named `@export` on
`CameraConfig` (stick/aim/camera) or `FlightTuning` (instructor/priority),
mirroring existing homes. Starting values are bird-derived (§4) — tune by
feel; they are **not** WT internals (WT unpublished, §1).

### 6.1 Two-circle semantics (normative)

- **Player aim circle** — screen position of the virtual stick end:
  `aim_circle_screen_pos = center + stick_vector * stick_radius_px`.
  Drawn by HUD every frame (existing `hud.gd` hook). This is the *only*
  mouse-driven visual; the OS cursor may be hidden (pointer-lock) or visible
  (cursor-steer) but never *is* the aim point.
- **Aircraft circle** — screen projection of the nose direction
  (`pos + forward * nose_project_distance_m`, named tunable). HUD draws it
  as the nose pipper.
- **Convergence rule:** the aircraft circle converges onto the player circle
  **only** via FlightModel instructor physics (§6.6): PD error → rate
  commands → caps → inertia taus → angular velocity → orientation. No code
  path may rotate the aircraft directly toward the aim point, snap the nose
  pipper, or teleport `aim_dir` onto the nose (except explicit reset/spawn
  resync). Responsiveness comes from gains/caps/taus, tuned brisk (§6.6).

### 6.2 Virtual-stick aim director (delta-integrated, edge-safe)

Replace absolute-cursor stick with bird's delta technique, translated:

```
state: stick: Vector2 (|stick| ≤ 1), raw_aim_dir: Vector3, aim_dir: Vector3
on mouse motion (not freelook):
    stick += delta_px * stick_delta_gain * zoom_scale   # zoom_scale from FOV/blend
    stick = clamp_length(stick, 1)
    # circle position derives from stick, never from OS cursor pos
on physics tick (not freelook, not keyboard-override):
    shaped = deadzone_rescale(stick) ^ stick_response_pow   # §6.4
    rotate raw_aim_dir by (shaped.x * stick_yaw_rate, -shaped.y * stick_pitch_rate) * dt * zoom_scale
    aim_dir = exp_smooth(aim_dir, raw_aim_dir, aim_smooth_rate)
```

- **Edge behavior:** stick saturates at radius and *persists* there while
  the player keeps pushing (delta accumulation); the desired direction
  keeps commanding a capped turn until the nose converges — no stall at
  pixel edge, no flip. Moving the mouse back reduces stick from saturation
  immediately. This matches WT §2.9 and fixes gap #1/#2.
- **Resync rules:** `raw_aim_dir = aim_dir = nose forward` only on spawn,
  reset, and (blended) free-look release — never per-tick from the nose.
- **Pointer-lock** is the preferred live mode (deltas unbounded); cursor-
  steer fallback accumulates deltas the same way (Godot `InputEventMouseMotion.relative`
  works without lock, but stops at window edge — acceptable degradation:
  stick holds last value, aircraft keeps converging; document it).
- Free-look: stick decays at named `freelook_stick_decay_rate`; `aim_dir`
  frozen (flight command held); camera orbits independently (§6.5).

### 6.3 Keyboard priority (normative, per addendum)

Priority order per tick: **free-look freeze > keyboard override > mouse aim**.

- While any of pitch/roll/yaw keys is held (`keyboard_override_active`):
  FlightModel ignores mouse-aim error terms entirely for the overridden
  axes and commands key rates directly (full key authority, still subject
  to airframe caps/inertia — no snap). Un-overridden axes keep mouse aim.
  (WT-verified behavior §2.8; our per-axis granularity is a deliberate
  refinement — WT appears to override as a whole, but per-axis is strictly
  more controllable and matches the addendum's "follows keys".)
- **Transitions smoothed:** engage/release pass through a blend weight
  `override_blend` approaching 1/0 at named `keyboard_blend_rate` (1/s,
  exp smoothing). Demand = lerp(mouse_demand, key_demand, blend) per axis.
  No jerks on either transition — this intentionally improves on WT's
  reported snap-back (§2.8).
- On release, re-convergence is just the normal instructor chase (§6.6)
  from wherever the keys left the nose — rate-limited, physics-only.
- Yaw keys: same rule (replace, don't add). Remove the current additive
  pitch/roll path (`flight_model.gd:402-405`).

### 6.4 Named tunables — stick & aim (`CameraConfig`)

Existing values kept; new/changed marked ★. Starting points from bird (§4).

| Tunable | Start | Meaning |
|---|---|---|
| `stick_radius_frac` | 0.55 | Stick radius as fraction of half min-viewport (circle draw radius) |
| `stick_deadzone_frac` | 0.12 | Deadzone fraction of stick radius (bird intent ~12%; stepAim uses 0.08/0.55≈0.145 — tune) |
| `stick_response_pow` | 1.15 | Response curve exponent (bird 1.15; WT nonlinearity analog, published range 1–2.5 S1) |
| `stick_delta_gain` ★ | tune | Stick units per mouse-delta pixel (delta mode) |
| `stick_yaw_rate_rad_s` ★ | ~2.4 | Max aim-direction yaw/pitch rotation rate at full stick (bird cursor-steer rate) |
| `stick_pitch_rate_scale` | 0.9 | Pitch rate relative to yaw (bird 0.9) |
| `stick_zoom_gain` | 0.55 | Stick gain at full zoom (existing) |
| `zoom_scale_floor` ★ | 0.18 | Floor for FOV-based zoom scale (bird 0.18–0.2) |
| `aim_smooth_rate` | 36.0 | `aimDir` exp smoothing rate 1/s (bird 36) |
| `raw_aim_smooth_rate` | 60.0 | Pre-filter rate (existing; or drop stage if unused) |
| `freelook_stick_decay_rate` ★ | 8.0 | Stick decay in free-look (bird `exp(-8dt)`) |
| `aim_max_deflection_deg` | 75.0 | **Deprecated** under persistent `raw_aim_dir` (no per-tick nose-relative cone); keep only if a hard cone vs nose is wanted — default off/remove |

### 6.5 Camera (`CameraConfig`, existing homes)

- Keep: `follow_tau_s 0.12`, `orientation_tau_s 0.20`, `look_ahead_m 6.0`,
  FOV 70→38, `zoom_tau_s 0.12`, free-look clamps ±170°/±80°, return tau 0.40.
- ★ Add `aim_blend_weight` (default small, e.g. 0.0–0.25, tune): weight of
  aim direction in camera look target vs pure nose follow. WT-faithful
  default: camera follows nose; circle leads visually. Playtest decides.
- Camera must never read OS mouse position; only `aim_dir` (frozen in
  free-look) and aircraft state.

### 6.6 Instructor convergence (`FlightTuning`, existing homes)

Keep the current PD + caps + inertia structure (`flight_model.gd:360-430`,
`flight_tuning.gd:9-29`) — it already implements physics-only convergence
with AoA/bank protection. Add:

| Tunable ★ | Meaning |
|---|---|
| `keyboard_blend_rate` | Override engage/release smoothing rate 1/s (§6.3) |
| `keyboard_pitch_authority` / `keyboard_roll_authority` / `keyboard_yaw_authority` | Key-command rates as fractions of axis caps (default 1.0 = full cap) |

Responsiveness check (brisk mouse control): full-stick step error should
converge nose→circle in roughly 0.5–1.5 s depending on airframe caps —
tune gains/caps/taus in `FlightTuning`/`AircraftData`, never by bypassing
the chase.

### 6.7 HUD

- Aim circle at director stick position (exists); nose pipper via far
  projection `nose_project_distance_m` ★ (named, e.g. 400 m), hidden when
  behind camera; center dot orientation-only (exists). Saturation ticks at
  full stick (WT §2.1) — optional polish, named sizes in `HudConfig`.

---

## 7. Concrete fix list for the main team

Ordered; each item cites the gap (§5.3) it closes. Research-only doc — this
list is the handoff, not code changes made here.

1. **Delta-integrated stick** in `AimDirector` (mouse-motion deltas →
   clamped stick; remove `get_mouse_position()`-derived stick). Add
   `stick_delta_gain`, `stick_yaw_rate_rad_s`, `stick_pitch_rate_scale`,
   `zoom_scale_floor` to `CameraConfig`. *(Gaps #1, #6; §6.2, §6.4.)*
2. **Persistent aim direction:** rotate `raw_aim_dir` by stick rates;
   resync to nose only on spawn/reset/free-look-release. Delete per-tick
   nose-relative desired computation and `aim_max_deflection_deg` cone.
   *(Gap #2; §6.2.)*
3. **Keyboard override semantics** in `FlightModel`: per-axis replace
   (not add) with `override_blend` smoothing (`keyboard_blend_rate` +
   per-axis authorities in `FlightTuning`); remove additive pitch/roll
   path. *(Gap #3; §6.3.)*
4. **Single source of truth:** remove camera-ray aim from
   `AircraftController.compute_mouse_aim_dir` path (director owns
   `mouse_aim_dir`); delete ordering hack in `main.gd` overwrite or make
   controller consume director directly. *(Gap #4.)*
5. **Nose pipper far projection** with `nose_project_distance_m` tunable;
   behind-camera hide. *(Gap #5; §6.1, §6.7.)*
6. **Free-look stick decay rate** as named tunable (start 8.0). *(Gap #7.)*
7. **Camera aim blend weight** tunable; default toward nose-follow; verify
   by playtest that circle visibly leads. *(Gap #8; §6.5.)*
8. **QA checks:** (a) hold mouse at screen edge → sustained capped turn, no
   stall/flip; (b) WASD hold → mouse divergence ignored, release →
   smooth re-convergence, no jerk either way; (c) `C` look-around → flight
   command frozen, smooth return; (d) zoom → finer stick, no circle jump;
   (e) full-stick flick → nose converges in ~0.5–1.5 s, camera trails.

---

## Appendix A — WT published numbers (only numbers WT actually publishes)

- Nonlinearity typical range **1–2.5** (1.0 = linear) — S1.
- Sensitivity semantics: 100% = instant sync; lower = lag both ways — S1.
- Multiplier 1.0 = 100% surface deflection at full stick — S1.
- Separate UI sliders exist for aim sensitivity, camera mouse-look speed,
  and sensitivity-in-zoom (community ranges in S3 are preferences, not spec).
- Everything else (instructor gains, camera lag, aim-circle geometry,
  smoothing rates): **WT unpublished**.

## Appendix B — bird parameter quick reference (for §6 tuning starts)

R=0.55 · deadzone 0.08 (≈14.5% of R; intent ~12%) · pow 1.15 · cursor-steer
rate 2.4 rad/s (pitch ×0.9) · arrow rates 2.2/1.9 rad/s · aim smoothing
36/s · free-look stick decay 8/s · lock decay 2.8/s · zoomScale
clamp(FOV/86, 0.12–0.2, 1.0) · camera smoothDir 18/s (aim) / 10.5/s ·
camera pos damp 24/s · turn baseRate 4.0·agility, clamp [0.45,1.85]× ·
auto-bank ±72°, gain 1.48. (Full citations §4.)

# Visual QA log

Append-only per SPEC Rev.3 §2 (one section per milestone; never edit
another milestone's section).

> **Mandatory pre-work:** every vehicle/object must follow
> [VEHICLE_PIPELINE.md](VEHICLE_PIPELINE.md) — research first
> (WT Wiki numbers + ≥10 reference photo sets + movable-element and
> physical-property inventory), then modelling, then this QA log.
> No vehicle section is opened here until the pipeline's research
> gate (§3/§5) passes; no vehicle is "done" until its §5 completeness
> checklist is verified against the reference pack and Godot evidence.

---

## M1 — Blender model (I-16 Type 24 cubic)

Date: 2026-12-12. Owner files: `models/blender/build_i16.py`,
`models/blender/i16_type24.blend`, `models/i16_type24.glb`.
Evidence: `qa/evidence/blender/i16_type24_v01/` (versioned, non-overwriting).

### Photo research (pre-refinement, SPEC §11)

≥10 photo sets/angles studied; full source list + angle coverage in
`qa/evidence/blender/i16_type24_v01/research_notes.md` (Wikipedia I-16,
Cybermodeler FHCAM Type 24 walkaround, Vintage Aviation News profile,
Tessitori structural pages, Airpages drawings, Eduard/ICM kit plans,
Outerzone/Scalemodels three-views). WT Wiki numbers canonical for
dimensions; photos visual reference only.

### Defects found in started model → fixes (v01)

- D1 Propeller asymmetric Ø2.98 m → symmetric Ø2.80 m, aligned tips.
- D2 Stub spinner cube → 3-step tapered spinner (nose tip y=-3.32).
- D3 Cowl 1.55 m wide (protruded past fuselage) → 1.46×1.36 m ring.
- D4 Fake wing-tip taper + ailerons into tip → real stepped tips,
  panels end ±4.14 m, ailerons end ±4.05 m; stabilizer tips stepped.
- D5 Cockpit too far forward → group shifted 0.25 m aft.
- D6 Wheels 0.56→0.62 m + gear doors added (Type 24 cue).
- All tunables hoisted to named top-of-script constants (SPEC §2.1).

### Measured results (Blender 5.3.1 headless build stdout)

```
I16_BBOX span=9.000 length=6.095 height=3.230   (targets 9.0/6.1/3.25, tol ±0.15 → G4 PASS)
I16_BBOX_MIN x=-4.500 y=-3.320 z=-1.680
I16_BBOX_MAX x=4.500 y=2.775 z=1.550
I16_PIVOT Prop/FlapL/FlapR/AileronL/AileronR/Elevator/Rudder/GearL/GearR/GearTail
  all present at SPEC §6.2 locations (see inspect_notes.md)
```

### Post-build inspection (Blender renders; Godot G6/G7 pending M2)

6-view sheet (front/rear/left/right/top/3-4 hero) + close-ups
(cowl+prop, cockpit, gear, tail) + 24-frame turntable video rendered
and visually inspected against the photos: silhouette correct, no
floating parts, boxes-only, flat materials, no textures.
Details: `qa/evidence/blender/i16_type24_v01/inspect_notes.md`.

Verdict: M1 Blender-side gates G4/G5 ready; G6/G7/G8 Godot-side
evidence completes when M2's QA capture tool exists (SPEC §2 A7 chain).

### M1 armament fix (v02, 2026-12-12) — D7

User-verified defect: v01 model had NO gun barrels (only a
GunsightPost). Root cause: **armament not researched upfront** in
v01. Research-first fix (WT Wiki unit/i-16_type24: offensive
armament = 4 × 7.62 mm ShKAS; photos: synchronized cowl blisters +
wing leading-edge guns) added boxes-only: 2 cowl barrel boxes under
new blister fairings on CowlTop (x=±0.35 m, tips y=−3.00, aft of prop
disc rear face −3.035 → clear the arc), 2 wing barrel boxes at the
leading edges (x=±2.70 m, tips y=−2.17), and 4 muzzle empties
(MuzzleCowlL/R, MuzzleWingL/R; local −Z = forward, verified in the
exported glb: Godot −Z). Evidence: `qa/evidence/blender/i16_type24_v02/`
(front/top/hero/cowl+wing-gun close-ups, research + inspect notes;
v01 untouched). Bbox identical to v01 (9.000/6.095/3.230, G4 PASS),
all 10 pivots unchanged. **SPEC §7.1 flag:** `gun_offsets` names only
the 2 cowl guns — model now exposes 4 muzzle points; SPEC touch-up
requested (M3 WeaponData should carry all four).

---

## M4 — Test map (cubic range)

Date: 2026-12-12. Owner files: `scripts/world/map_builder.gd`,
`scripts/world/map_data.gd`, `scenes/maps/test_map.tscn`,
`data/maps/test_range.tres`, `tools/map_qa_capture.gd`,
`tests/world/test_map.gd`. Evidence: `qa/evidence/gameplay/map_v01/`
(research), `map_v02/`, `map_v03/` (final captures + inspect notes).

### Research (pre-build, SPEC §11)

≥10 reference sets studied (small-airfield aerials, tower/hangar layouts,
village/field patchwork aerials, snow-ridge aerials) + M1 I-16 canon renders
inspected. Source list + §8 checklist: `map_v01/research_notes.md`.

### Built (SPEC Rev.3 §8 contract, seed 42)

- Ground 8000×8000 m plate, 250 m cells, 5-color seeded-hash palette.
- Roads 12 m at x/z = ±1000, ±2000 (SPEC §8) + 2 prompt diagonals.
- Airfield at `PlayArea.AIRFIELD_POS`: runway 800×45 m (PlayArea dims),
  threshold bars + centerline dashes, parallel taxiway + 2 connectors,
  apron, 2 hangars with big doors, control tower (shaft + glass cab).
- 3 settlements (SPEC centers), 52 houses total (12–20/cluster) with
  stepped-box pitched roofs + 1 tall block each.
- Vegetation: 566 trees in 40 seeded groves (trunk + 2 foliage boxes) +
  193 bushes; exclusion zones on runway/roads/settlements.
- Mountain ring: 312 stepped segments in the 3800→4000 band, 300–700 m
  heights (50 m quantization), snow band above 60% of max height.
- Merged per-color meshes: 31 surfaces / 48,708 triangles total.
- **Collision policy (SPEC §8 A10)**: NO colliders anywhere — fly-through
  simplification, ground handling is flight-model clamp/gear logic only.
  Asserted by headless test (`G19_no_colliders_flythrough`).

### Defects found in captures → fixes (v01→v03, see inspect_notes.md)

D1 hairline roads → contrast; D2 dark wall + floating snow → lighter rock,
lower snow line, wider top step; D3 sparse settlement → tighter radius,
brighter walls; D4/D9 distant airfield poses → closer poses; D5 overview
camera inside mountain band → inside-bounds pose; D6 harsh checkerboard →
softened palette; D8 centered snow steps hidden → flush inner face;
D10 murky shadow faces → ambient up. v03 accepted; known limitation:
shadow-side mountain faces read dark (flat-material look, documented).

### Verification

- Headless: `tests/world/test_map.gd` 28 PASS / 0 FAIL (G19: PlayArea dims,
  counts, determinism, zero colliders, spawn API). Magic audit clean.
- Windowed captures (6 poses × 3 versions) inspected per-PNG; v03 final.

Verdict: M4 map contract (§8/G19) ready for M5 wiring via
`scenes/maps/test_map.tscn` (see `MapBuilder` header for the attach API).

---

## M3 — Weapons & lead marker (ShKAS 7.62 mm)

Date: 2026-12-11. Owner files: `scripts/weapons/weapon_data.gd`,
`scripts/weapons/ballistic_math.gd`, `scripts/weapons/ballistic_projectile.gd`,
`scripts/weapons/gun_controller.gd`, `scripts/ui/lead_marker.gd`,
`data/weapons/shkas_762.tres`, `tests/weapons/test_weapons.gd`.
No textures: tracers and muzzle flash are flat-color boxes (M1 cubic canon);
the lead marker is drawn lines/circle (WT pipper style).

### WT values (canonical, verified this session)

Source: WT Wiki unit page https://wiki.warthunder.com/unit/i-16_type24
(fetched 2026-12-11) — Offensive armament: **4 × 7.62 mm ShKAS machine gun**,
Ammunition **3,100 rounds**, Fire rate **1,800 shots/min**.
`WeaponData` carries: `muzzle_velocity_mps = 825.0`,
`rounds_per_min = 1800.0`, `ammo_per_gun = 775` (3100 / 4).
**Muzzle velocity caveat:** the WT unit page and the WT ShKAS collection
page (https://wiki.warthunder.com/collections/weapon/7_62mm_shkas) publish
no muzzle-velocity figure; 825 m/s is the SPEC §7.1 provisional value for
the ShKAS-class 7.62×54R ball round, kept per SPEC until WT publishes one.
WT wins on conflict; structure/math do not change either way.

### SPEC §7.1 discrepancy (flagged, SPEC untouched)

SPEC §7.1 names only two cowl `gun_offsets` (x=±0.35 m). The M1 model
exposes **four** muzzles (v02 armament fix, pipeline §5 row 4): cowl
±0.35 m and wing ±2.70 m. `WeaponData` therefore carries all four offsets
(measured from `models/i16_type24.glb` nodes and verified in-engine):
MuzzleCowlL/R (∓0.35, 0.80, 3.00), MuzzleWingL/R (∓2.70, −0.45, 2.17),
Godot local space, −Z forward. **GLB axis note:** the muzzle nodes' own
−Z axis points DOWN in Godot space (probe-verified), so gun direction is
always aircraft forward converged to the convergence point, never node −Z.

### Design

- **Fire model:** LMB (`ControlInput.fire`) fires all four guns
  simultaneously (parallel choice — WT ShKAS installations fire all barrels
  together, synchronized through the prop arc per SPEC §7.1; alternating
  would halve burst mass). Recoil-free. Ammo 775/gun decrements per shot.
- **Convergence:** every muzzle aims at CG + forward × 300 m
  (`WeaponData.convergence_m`), applied per-muzzle from physical origins.
- **Ballistics (single source of truth):** `BallisticMath` is the one code
  path for both integration and the lead solver — same gravity factor
  (1.0 × 9.81), same quadratic drag `a = −k·|v|·v` with
  `k = ln(1/0.75)/400 ≈ 7.19205e-4` (≈25% speed loss by 400 m, SPEC §7.2),
  semi-implicit Euler at 1/60 s × 2 substeps. Projectile init inherits
  shooter velocity (SPEC §7.2/§7.3). Pooled (256), no per-shot allocation.
- **Lead marker:** SPEC §7.3 iterative intercept with relative motion
  (`(Vt−Vs)` term, minus-gravity aim-above term), `drag_time_factor = 1.16`
  tuned against the §7.2 flyout (in-spec range 1.05–1.20). Hidden behind
  camera / beyond 2500 m / outside 60° nose cone; snap-on-target-switch;
  frame-rate-independent exp smoothing (τ = 0.08 s). Drawn circle + 4 ticks,
  all sizes/colors from `WeaponData`.
- **Hits:** segment-segment closest approach per substep vs moving target
  spheres (r = 4.5 m at CG, SPEC §7.2) + ground despawn. No damage model
  (locked out of scope); hit = signal + marker flash.

### Test evidence (headless, deterministic, seed 42)

Runner: `Godot_v4.7.2-stable_win64_console.exe --headless --path d:\grey-zone
--script res://tests/weapons/test_weapons.gd` → **26/26 PASS, exit 0**,
identical on 3 consecutive runs (G24 pattern). Key measured numbers:

- G17 muzzle velocity: relative spawn speed 825.0 m/s (gate ±2%).
- G17 convergence: worst closest approach 0.79 m at 300 m, 1.02 m at the
  200 m bench (gate ≤1.5 m radius).
- G18 intercept (400 m, 60 m/s crossing, shooter 70 m/s): simulated
  closest approach 0.07 m (gate ≤2 m); negative control (straight fire)
  misses by 30.09 m; hit registered through the pooled path (3.28 m).
- Solver-vs-simulation agreement: 0.39 m (named tolerance 0.75 m).
- Drag: speed at 400 m = 616.8 m/s → 25.2% loss (SPEC §7.2 ≈25%).
- Four-muzzle volley: 4 projectiles from 4 distinct physical origins.
- Magic audit (G27 pattern over all M3 scripts + tests): 0 suspects;
  official `tools/magic_audit.gd` still PASS (exit 0). Flight suite
  regression: 52/52 PASS, exit 0.
- G22 (in-game shooting) remains for M5 windowed capture; the headless
  hit-registration path above is its pass signal.

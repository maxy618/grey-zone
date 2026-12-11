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

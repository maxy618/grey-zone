# I-16 Type 24 — Blender visual QA inspection notes (M1 v02, armament fix)

Model: `models/blender/build_i16.py` → `models/blender/i16_type24.blend` +
`models/i16_type24.glb`. Rendered headless Blender 5.3.1 (EEVEE),
960×720, ortho front/top + perspective hero/close-ups.

## Defect fixed (D7)

v01 shipped with NO gun barrels — only a GunsightPost. WT Wiki
unit/i-16_type24 offensive armament = 4 × 7.62 mm ShKAS (2 synchronized
cowl + 2 wing). **Root cause: armament not researched upfront in v01**
(§11 research covered silhouette/cockpit/gear but skipped the weapons
fit). Fix adds boxes-only barrels + fairings + 4 muzzle empties; no
existing geometry changed except the new parts.

## Measured bbox (build stdout, Gate G4) — UNCHANGED vs v01

```
I16_BBOX span=9.000 length=6.095 height=3.230
I16_BBOX_MIN x=-4.500 y=-3.320 z=-1.680
I16_BBOX_MAX x=4.500 y=2.775 z=1.550
I16_BBOX_DELTA span=0.000 length=-0.005 height=-0.020 tol=0.150
```

Targets (WT, SPEC §6.1): span 9.0, length 6.1, height 3.25, tol ±0.15.
**G4 PASS, deltas vs v01: 0.000 / 0.000 / 0.000** (barrels stay inside
the existing envelope: cowl tips y=-3.00 > nose tip -3.32; wing tips
y=-2.17 inside span/length; fairings below fin top z=1.55).

## Pivot verification (build stdout, SPEC §6.2) — all 10 unchanged

```
I16_PIVOT Prop     x=0.000 y=-3.020 z=0.100
I16_PIVOT FlapL    x=-1.550 y=-0.650 z=-0.450
I16_PIVOT FlapR    x= 1.550 y=-0.650 z=-0.450
I16_PIVOT AileronL x=-3.350 y=-0.650 z=-0.450
I16_PIVOT AileronR x= 3.350 y=-0.650 z=-0.450
I16_PIVOT Elevator x=0.000 y= 2.475 z=0.300
I16_PIVOT Rudder   x=0.000 y= 2.495 z=0.950
I16_PIVOT GearL    x=-1.050 y=-1.550 z=-0.500
I16_PIVOT GearR    x= 1.050 y=-1.550 z=-0.500
I16_PIVOT GearTail x= 0.000 y= 2.420 z=-0.020
```

## Muzzle points (build stdout; Blender: X right, Y aft, Z up)

```
I16_MUZZLE MuzzleCowlL x=-0.350 y=-3.000 z= 0.800 fwd=(0,-1,0)
I16_MUZZLE MuzzleCowlR x= 0.350 y=-3.000 z= 0.800 fwd=(0,-1,0)
I16_MUZZLE MuzzleWingL x=-2.700 y=-2.170 z=-0.450 fwd=(0,-1,0)
I16_MUZZLE MuzzleWingR x= 2.700 y=-2.170 z=-0.450 fwd=(0,-1,0)
```

Local -Z rotated -90° about X → Blender -Y (forward). After glTF Y-up
export (verified by parsing the .glb node list): Godot positions
MuzzleCowlL/R = (∓0.35, 0.80, 3.00), MuzzleWingL/R = (∓2.70, −0.45, 2.17),
rotation −90° about X ⇒ local −Z = Godot −Z (forward). ✔

## Checklist

- [x] Bbox within G4 tolerances, identical to v01 (above).
- [x] All 10 contract pivots present, locations unchanged.
- [x] 4 muzzle empties at barrel tips, forward = -Z after export.
- [x] Boxes-only audit: barrels/fairings/sleeves via cube primitive;
      no cylinders/discs; flat materials (Metal GearMetal barrels,
      DarkCowl fairings, OliveDark wing sleeves); zero textures.
- [x] Cowl barrels clear the prop disc: tips y=-3.00 vs blade rear
      face y=-3.035 (synchronized-gun geometry, visible in
      close_cowl_prop.png — barrel tips sit just behind the blade
      plane, fairings read as the photo cowl blisters).
- [x] Wing barrels ahead of LE at ±2.70 m, outside prop arc
      (view_top.png, close_winggun_l/r.png, view_hero34.png).
- [x] Silhouette vs references: front view shows twin cowl blisters
      flanking the prop hub line + wing barrels at the LE; top view
      shows both wing barrels + cowl fairings; no other silhouette
      change vs v01.
- [x] No floating parts: fairings overlap CowlTop, barrels overlap
      fairings/sleeves, sleeves overlap wing panels.

## Evidence files (this folder)

view_front.png, view_top.png, view_hero34.png, close_cowl_prop.png,
close_winggun_l.png, close_winggun_r.png, research_notes.md,
inspect_notes.md. (v01 folder untouched.)

## Handoff notes

- **SPEC §7.1 discrepancy (flagged for SPEC touch-up, not edited by
  M1):** §7.1 `gun_offsets` names only the two cowl guns (x=±0.35 m).
  The model now exposes FOUR muzzle points (cowl ±0.35 + wing ±2.70);
  M3's WeaponData should carry all four offsets (wing guns converge
  at convergence_m=300 like the cowl pair).
- Godot-side muzzle spawn (G17/G18) is M3-owned; Blender-side muzzle
  positions/orientation verified here.

# I-16 Type 24 — Blender visual QA inspection notes (M1 v01)

Model: `models/blender/build_i16.py` → `models/i16_type24.blend` +
`models/i16_type24.glb`. Rendered headless Blender 5.3.1 (EEVEE),
960×720, ortho 6-view sheet + perspective close-ups + turntable.

## Measured bbox (build stdout, Gate G4)

```
I16_BBOX span=9.000 length=6.095 height=3.230
I16_BBOX_MIN x=-4.500 y=-3.320 z=-1.680
I16_BBOX_MAX x=4.500 y=2.775 z=1.550
I16_BBOX_DELTA span=0.000 length=-0.005 height=-0.020 tol=0.150
```

Targets (WT, SPEC §6.1): span 9.0, length 6.1, height 3.25, tol ±0.15/axis.
**G4 PASS** (all deltas inside tolerance).

## Pivot verification (build stdout, SPEC §6.2)

```
I16_PIVOT Prop     x=0.000 y=-3.020 z=0.100
I16_PIVOT FlapL    x=-1.550 y=-0.650 z=-0.450
I16_PIVOT FlapR    x= 1.550 y=-0.650 z=-0.450
I16_PIVOT AileronL x=-3.350 y=-0.650 z=-0.450
I16_PIVOT AileronR x= 3.350 y=-0.650 z=-0.450
I16_PIVOT Elevator x= 0.000 y= 2.475 z= 0.300
I16_PIVOT Rudder   x= 0.000 y= 2.495 z= 0.950
I16_PIVOT GearL    x=-1.050 y=-1.550 z=-0.500
I16_PIVOT GearR    x= 1.050 y=-1.550 z=-0.500
I16_PIVOT GearTail x= 0.000 y= 2.420 z=-0.020
```

All 10 contract pivots present at SPEC §6.2 locations, rest rotation 0.

## Checklist

- [x] Bbox within G4 tolerances (above).
- [x] Pivot names exactly the §6.2 contract set; locations measured.
- [x] Boxes-only: every mesh created via cube primitive (8 verts);
      no cylinders/discs/spheres/cones; flat Principled materials,
      zero textures (G5 audit method: primitive_cube_add only).
- [x] No floating parts: all boxes overlap/touch the airframe in the
      6 views + close-ups (gear doors parented to gear pivots, blades
      rooted at hub offset 0.15 m inside spinner steps).
- [x] Silhouette vs photos (research_notes.md): stubby fuselage, cowl
      ring ≈ fuselage width, stepped spinner, symmetric Ø2.80 m prop,
      low wing with stepped tips, long ailerons ending before tip,
      aft open cockpit + windscreen, tailwheel, gear doors, red stars.
- [x] Top view: flap/aileron hinge gaps visible as separate surfaces;
      tip taper is real geometry (D4), stabilizer tips stepped.
- [x] Front/rear: gear stance symmetric, wheels on ground line,
      tailwheel visible under rear fuselage.
- [x] Close-ups: cowl+prop, cockpit, gear, tail rendered and inspected.

## Evidence files (this folder)

view_front.png, view_rear.png, view_left.png, view_right.png,
view_top.png, view_hero34.png, close_cowl_prop.png, close_cockpit.png,
close_gear.png, close_tail.png, turntable.mp4 (24 frames @8 fps,
turntable_frame_0001..0024.png), research_notes.md, inspect_notes.md.

## Known limits / handoff notes

- Godot-side hinge signs (G6/G7) are M2-owned per SPEC §6.2/§6.3 —
  Blender pivots verified here; Godot screenshots still required.
- Cubic style: rounded real tips/cowl become stepped boxes by design.

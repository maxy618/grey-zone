# M4 test map — inspect notes (v01 → v03)

Capture tool: `tools/map_qa_capture.tscn` (windowed Godot 4.7.2, RTX 3060),
6 poses from MapData QA tunables. All PNGs inspected via read_file.

## v01 defects → fixes

- D1 Roads read as hairlines at altitude (12 m SPEC width, dark-on-dark).
  Fix: road color lightened 0.22→0.34, diagonals 0.26→0.38 (width kept at
  SPEC §8 12 m).
- D2 Mountains read as dark wall; snow caps detached/floating. Fix: rock
  colors lightened (0.42/0.36 → 0.54/0.47), snow fraction 0.75→0.60, top
  step depth 0.40→0.55 of band.
- D3 Settlement too sparse/dark from pose. Fix: cluster radius 180→140 m,
  wall palette brightened, closer QA pose.
- D4 Airfield pose too far — hangars/tower unreadable. Fix: closer SE pose.
- D5 Overview camera at z=5200 sat inside the south mountain band. Fix:
  pose moved inside bounds (0,1500,3400).
- D6 Ground checkerboard contrast too harsh. Fix: palette greens brought
  closer together.
- D7 White notch bottom-left of v01 overview = sky past SE corner from the
  out-of-bounds pose. Fixed by D5 pose.

## v02 → v03 fixes

- D8 Snow steps centered in band hid snow behind base from inside. Fix:
  mid/top steps flush to inner face in map_builder.gd.
- D9 Airfield still distant. Fix: pose (300,60,3050) → hangars/tower/runway
  markings readable.
- D10 Shadow faces murky. Fix: ambient energy 0.6→0.75.

## v03 verdict (accepted)

- overview_1500m: full 8000×8000 plate, 250 m cell patchwork, road grid +
  diagonals, ring border with snow on sunlit side. ✓
- airfield_close: runway + threshold bars + centerline dashes, taxiway +
  connector, apron, 2 hangars, tower with glass cab all readable. ✓
- settlement_close: cubic houses with stepped roofs + tall block. ✓
- mountain_border / road_network / spawn_view: ring, grid, spawn vista
  verified. ✓
- Known limitation (accepted, documented): shadow-side (north-facing)
  mountain inner faces read dark grey; snow reads best on sunlit faces.
  Flat-material cubic look, no z-fighting observed (slabs stacked at
  distinct top heights 0.25/0.35/0.4/0.5/0.75 m), no floating boxes.

## Headless validation

- `tests/world/test_map.gd`: 28 PASS / 0 FAIL (G19 contract, determinism,
  zero-collider A10 assert, spawn API).
- Magic audit (tools/magic_audit.gd pattern): builder/QA scripts clean;
  MapData @export defaults are the allowed home; test asserts compare
  against SPEC-pinned values by design.
- Stats: 566 trees, 193 bushes, 52 houses, 3 tall blocks, 312 mountain
  segments, 31 surfaces (draw calls), 48,708 triangles.

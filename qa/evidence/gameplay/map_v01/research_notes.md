# M4 test map — research notes (v01)

Date: 2026-12-12. Dimensions source of truth = `scripts/world/play_area.gd`
(SPEC Rev.3 §3.3); photos are visual reference only. Style canon = M1 I-16
(`qa/evidence/blender/i16_type24_v01/` renders + `models/i16_type24.glb`):
boxes-only, flat colors, stepped tips, same scale language (1 unit = 1 m).

## Photo research (SPEC §11, ≥10 refs studied pre-build)

1. Small airfield aerial — runway/taxiway/apron/hangar layout, threshold
   markings, windsock (Getty/Dreamstime aerial sets, search 2026-12-12).
2. Airfield top-down — parallel taxiway + connector stubs, apron in front of
   hangar row, tower with glass cab overlooking all surfaces (Alamy/Getty).
3. Control tower + hangars — tall stem, 360° glass cab, wide-span hangar
   boxes with big sliding doors facing the apron (Shutterstock aerials).
4. Rural village aerial — clustered rooftops among trees/gardens, roads as
   straight grid separating properties (iStock/Dreamstime/Vecteezy).
5. Countryside fields aerial — patchwork of green/gold/brown field cells,
   tree lines along borders (Unsplash/Aerial sets).
6. Mountain ridge aerial — snow band on top steps, rock below, deep shadow
   valleys (Alps/Rockies drone sets, Pexels/Shutterstock).
7. M1 I-16 hero/front renders — flat olive/grey/red palette discipline,
   stepped-box construction, no textures (local evidence, inspected).

## Design decisions from research

- Airfield: runway along Z (PlayArea heading 0), parallel taxiway east,
  2 perpendicular connectors, apron slab, 2 hangars with west-facing big
  doors, tower west of runway (shaft + glass cab + roof slab).
- Settlements: seeded clusters (SPEC §8 centers), houses 8–16 m footprint,
  4–9 m walls, stepped-box pitched-roof illusion (2 shrinking steps),
  1 taller block (14 m) per cluster.
- Mountains: stepped ridges in the 3800→4000 band, heights 300–700 m
  quantized to 50 m steps, snow color on steps above 60% of max height.
- Vegetation: groves (clustered, not uniform scatter), trunk + 2 stacked
  foliage boxes per tree, exclusion zones on runway/roads/settlements.

## Checklist (§8 contract)

| Item | Researched | Modelled | Verified |
|---|---|---|---|
| Ground 8000×8000, 250 m cells, 5-color palette | ✓ SPEC §8 | ✓ map_builder | ✓ test + overview PNG |
| Roads 12 m at ±1000/±2000 (+ diagonals, prompt) | ✓ SPEC §8 | ✓ | ✓ test + road PNG |
| Airfield runway 800×45 @ AIRFIELD_POS, thresholds | ✓ PlayArea | ✓ | ✓ test + airfield PNG |
| Taxiway, apron, 2 hangars, tower | ✓ photos | ✓ | ✓ airfield PNG |
| 3 settlements, 12–20 houses + tall block | ✓ SPEC §8 | ✓ | ✓ test (52 houses) + PNG |
| ~600 grove trees + bushes | ✓ SPEC §8 | ✓ (566 placed) | ✓ test |
| Mountain ring 300–700 m, snow band | ✓ SPEC §8 | ✓ (312 segments) | ✓ test + PNG |
| Collision: none (A10 fly-through) | ✓ SPEC §8 | ✓ zero colliders | ✓ test assert |

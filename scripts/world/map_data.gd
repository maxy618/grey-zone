class_name MapData
extends Resource
## Cubic test-map configuration (SPEC Rev.3 §2.1, §8; M4-owned). Single home for
## every map tunable: zone palette, road geometry, airfield layout, settlement
## sizes/counts, vegetation density, mountain ring, lighting, QA camera poses.
## World bounds (extents, runway length/width, spawn position/speed, AI spawn
## altitude band) are NOT duplicated here — they are read from PlayArea
## (scripts/world/play_area.gd, M2-owned single source) by map_builder.gd.
## Collision policy (SPEC Rev.3 §8 A10): NO colliders on buildings/trees/
## mountains — aircraft fly through them (accepted Rev.2 simplification);
## ground handling is flight-model clamp/gear logic only. This resource
## therefore declares no collider fields; adding AABBs later is a future-rev
## hook via this config, not Rev.2 work.

## Deterministic layout seed (SPEC Rev.3 §8: seed 42).
@export var seed_value: int = 42

## --- Ground color zones (SPEC Rev.3 §8: 250 m cells, 5 flat greens/browns) ---
## Cell size in meters; the 8000 m plate is tiled by cells of this size.
@export var ground_cell_size_m: float = 250.0
## Flat slab thickness (top at y=0, box extends below) — avoids z-fighting
## with road/runway slabs stacked above it.
@export var ground_slab_thickness_m: float = 1.0
## Seeded-hash palette: 5 flat greens/browns chosen per cell by hash(cell).
@export var ground_zone_colors: Array[Color] = [
	Color(0.40, 0.54, 0.27),
	Color(0.44, 0.58, 0.30),
	Color(0.37, 0.50, 0.26),
	Color(0.50, 0.56, 0.32),
	Color(0.47, 0.44, 0.30),
]

## --- Roads (SPEC Rev.3 §8: dark grey strips 12 m wide at x/z = ±1000, ±2000) ---
@export var road_width_m: float = 12.0
## Slab top height above ground top (y=0) — stacked above ground slabs.
@export var road_slab_top_m: float = 0.25
@export var road_slab_thickness_m: float = 0.5
@export var road_color: Color = Color(0.34, 0.34, 0.35)
## Centerline offsets from origin (meters), both axes: ±1000, ±2000 (§8).
@export var road_offsets_m: Array[float] = [-2000.0, -1000.0, 1000.0, 2000.0]
## Prompt extension (diagonals): two diagonal roads across the map, drawn as
## rotated slabs. SPEC §8 does not forbid them; default ON per M4 brief.
@export var diagonal_roads_enabled: bool = true
@export var diagonal_road_color: Color = Color(0.38, 0.38, 0.39)

## --- Airfield (SPEC Rev.3 §8 at PlayArea.AIRFIELD_POS, heading 0 = -Z) ---
## Runway length/width come from PlayArea.RUNWAY_LENGTH_M / _WIDTH_M.
@export var runway_color: Color = Color(0.28, 0.28, 0.30)
## Runway slab top height (above ground top y=0).
@export var runway_slab_top_m: float = 0.5
@export var runway_slab_thickness_m: float = 1.0
## Threshold marking bars: flat white boxes at both runway ends.
@export var threshold_bar_color: Color = Color(0.92, 0.92, 0.90)
@export var threshold_bar_count: int = 4
@export var threshold_bar_width_m: float = 1.8
@export var threshold_bar_length_m: float = 30.0
@export var threshold_bar_gap_m: float = 2.0
@export var threshold_bar_inset_m: float = 20.0
@export var threshold_slab_top_m: float = 0.75
@export var threshold_slab_thickness_m: float = 0.5
## Centerline dashes along the runway.
@export var centerline_dash_length_m: float = 30.0
@export var centerline_dash_width_m: float = 1.2
@export var centerline_dash_gap_m: float = 20.0
@export var centerline_dash_inset_m: float = 60.0
## Taxiway: parallel slab east of the runway + perpendicular connectors.
@export var taxiway_color: Color = Color(0.32, 0.32, 0.34)
@export var taxiway_width_m: float = 15.0
## Distance from runway centerline to taxiway centerline (east, +X).
@export var taxiway_offset_m: float = 90.0
@export var taxiway_slab_top_m: float = 0.4
@export var taxiway_slab_thickness_m: float = 0.8
@export var taxiway_connector_count: int = 2
## Apron slab beside the taxiway (parking area in front of hangars).
@export var apron_color: Color = Color(0.38, 0.38, 0.40)
@export var apron_width_m: float = 120.0
@export var apron_length_m: float = 300.0
@export var apron_slab_top_m: float = 0.35
@export var apron_slab_thickness_m: float = 0.7
## Hangars: box buildings with big doors facing the apron (west face).
@export var hangar_count: int = 2
@export var hangar_width_m: float = 40.0
@export var hangar_depth_m: float = 30.0
@export var hangar_height_m: float = 12.0
@export var hangar_spacing_m: float = 70.0
@export var hangar_color: Color = Color(0.45, 0.47, 0.42)
@export var hangar_roof_color: Color = Color(0.35, 0.36, 0.33)
@export var hangar_door_color: Color = Color(0.25, 0.26, 0.24)
@export var hangar_door_width_m: float = 24.0
@export var hangar_door_height_m: float = 8.0
@export var hangar_door_thickness_m: float = 0.6
## Control tower: stacked boxes + glass cab, west of the runway mid-field.
@export var tower_shaft_width_m: float = 8.0
@export var tower_shaft_depth_m: float = 8.0
@export var tower_shaft_height_m: float = 18.0
@export var tower_cab_width_m: float = 12.0
@export var tower_cab_depth_m: float = 12.0
@export var tower_cab_height_m: float = 4.0
@export var tower_roof_height_m: float = 1.5
@export var tower_color: Color = Color(0.62, 0.60, 0.55)
@export var tower_glass_color: Color = Color(0.45, 0.65, 0.75)
@export var tower_roof_color: Color = Color(0.35, 0.36, 0.33)
## Tower offset from airfield center (west, north): (-120, -150).
@export var tower_offset_m: Vector2 = Vector2(-120.0, -150.0)

## --- Settlements (SPEC Rev.3 §8: 3 clusters, 12-20 houses each + 1 tall block) ---
## Cluster centers (XZ meters, seeded layout around each center).
@export var settlement_centers: Array[Vector2] = [
	Vector2(-1500.0, -1200.0),
	Vector2(1400.0, 800.0),
	Vector2(-900.0, 1800.0),
]
## Houses per cluster (inclusive range, seeded pick). SPEC §8: 12-20.
@export var settlement_house_count_min: int = 12
@export var settlement_house_count_max: int = 20
## House footprint range (meters, both axes independently seeded).
@export var house_footprint_min_m: float = 8.0
@export var house_footprint_max_m: float = 16.0
## Wall height range (meters). SPEC §8: 4-9 m.
@export var house_height_min_m: float = 4.0
@export var house_height_max_m: float = 9.0
## Stepped-box pitched-roof illusion: roof steps above the wall top.
@export var roof_step_count: int = 2
@export var roof_step_height_m: float = 1.2
@export var roof_step_inset_m: float = 1.5
## Taller block per cluster (1 per cluster, SPEC §8).
@export var tall_block_height_m: float = 14.0
@export var tall_block_footprint_m: float = 18.0
## Cluster scatter radius (meters from center, seeded uniform disc).
@export var settlement_radius_m: float = 140.0
## Muted flat palette for house walls (seeded pick per house).
@export var house_wall_colors: Array[Color] = [
	Color(0.78, 0.70, 0.58),
	Color(0.72, 0.64, 0.54),
	Color(0.66, 0.62, 0.54),
	Color(0.76, 0.66, 0.56),
	Color(0.68, 0.70, 0.66),
]
@export var house_roof_colors: Array[Color] = [
	Color(0.55, 0.32, 0.24),
	Color(0.48, 0.30, 0.24),
	Color(0.40, 0.38, 0.36),
	Color(0.52, 0.42, 0.30),
]

## --- Vegetation (SPEC Rev.3 §8: ~600 trees in seeded groves, trunk + 2 foliage) ---
@export var tree_count: int = 600
@export var grove_count: int = 40
@export var grove_radius_m: float = 120.0
## Exclusion half-extents around features (trees never spawn inside these).
@export var airfield_exclusion_half_m: Vector2 = Vector2(250.0, 600.0)
@export var settlement_exclusion_radius_m: float = 220.0
@export var road_exclusion_half_width_m: float = 20.0
@export var trunk_width_m: float = 0.4
@export var trunk_height_m: float = 2.0
@export var trunk_color: Color = Color(0.35, 0.26, 0.18)
@export var foliage_lower_size_m: float = 3.0
@export var foliage_lower_height_m: float = 2.5
@export var foliage_upper_size_m: float = 2.0
@export var foliage_upper_height_m: float = 2.0
@export var foliage_color: Color = Color(0.24, 0.42, 0.20)
@export var foliage_color_alt: Color = Color(0.30, 0.48, 0.24)
## Bushes: single low foliage boxes scattered with the groves.
@export var bush_count: int = 200
@export var bush_size_m: float = 1.6
@export var bush_height_m: float = 1.2

## --- Mountain ring (SPEC Rev.3 §8: |x|>=3800 or |z|>=3800, heights 300-700 m) ---
## Ring inner edge comes from PlayArea.MOUNTAIN_RING_AT; outer edge is the
## world bound PlayArea.HALF_EXTENT_XZ. Peaks are stepped box ridges.
@export var mountain_step_width_m: float = 100.0
@export var mountain_height_min_m: float = 300.0
@export var mountain_height_max_m: float = 700.0
## Heights are quantized to steps of this size (stepped-box silhouette).
@export var mountain_step_height_m: float = 50.0
## Snow-cap band: top steps at/above this fraction of peak height are snow.
@export var snow_cap_fraction: float = 0.60
@export var mountain_rock_color: Color = Color(0.54, 0.52, 0.50)
@export var mountain_rock_color_alt: Color = Color(0.47, 0.45, 0.43)
@export var snow_color: Color = Color(0.92, 0.94, 0.96)

## --- Water (SPEC Rev.3 §8 does not specify water: none built, fields kept ---
## --- as future-rev hooks only) ---
@export var water_enabled: bool = false
@export var water_color: Color = Color(0.25, 0.45, 0.65)

## --- Lighting / environment (map scene owns its sun + sky so QA captures ---
## --- and the M5 main scene both read correctly without a WorldEnvironment) ---
@export var sun_energy: float = 1.2
@export var sun_color: Color = Color(1.0, 0.97, 0.92)
@export var sun_elevation_deg: float = 50.0
@export var sun_azimuth_deg: float = -35.0
@export var sky_top_color: Color = Color(0.35, 0.55, 0.85)
@export var sky_horizon_color: Color = Color(0.75, 0.85, 0.95)
@export var ambient_light_color: Color = Color(0.55, 0.60, 0.70)
@export var ambient_light_energy: float = 0.75
## Camera far plane must cover the 8000 m diagonal from overview poses.
@export var camera_far_m: float = 20000.0

## --- QA capture poses (map_qa_capture.gd; positions in meters) ---
## Aerial overview from 1500 m (SPEC §8 G19: spawn + 1500 m overview).
@export var qa_overview_pos: Vector3 = Vector3(0, 1500, 3400)
@export var qa_overview_look: Vector3 = Vector3(0, 0, -600)
## Airfield close: from south-east looking north along the runway.
@export var qa_airfield_pos: Vector3 = Vector3(300, 60, 3050)
@export var qa_airfield_look: Vector3 = Vector3(120, 10, 2600)
## Settlement close (first cluster center).
@export var qa_settlement_pos: Vector3 = Vector3(-1280, 90, -980)
@export var qa_settlement_look: Vector3 = Vector3(-1500, 8, -1200)
## Mountain border close: low, looking at the north ring.
@export var qa_mountain_pos: Vector3 = Vector3(0, 220, 2600)
@export var qa_mountain_look: Vector3 = Vector3(0, 350, -3900)
## Road network: oblique over the center crossing.
@export var qa_roads_pos: Vector3 = Vector3(1800, 900, 1800)
@export var qa_roads_look: Vector3 = Vector3(0, 0, 0)
## Spawn view (player spawn altitude, looking north over the map).
@export var qa_spawn_pos: Vector3 = Vector3(0, 300, 2600)
@export var qa_spawn_look: Vector3 = Vector3(0, 150, -1000)

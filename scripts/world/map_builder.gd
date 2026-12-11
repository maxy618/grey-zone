class_name MapBuilder
extends Node3D
## Cubic test-map builder (SPEC Rev.3 §8, M4-owned). Builds the whole test
## range from a MapData resource + PlayArea constants into merged static box
## meshes (one SurfaceTool per color per group -> a handful of draw calls).
##
## M5 attach API (scenes/main.tscn wires this scene in):
##   - Instance res://scenes/maps/test_map.tscn (root MapBuilder, map_data
##     export pre-assigned to res://data/maps/test_range.tres). Build is
##     automatic in _ready(); call build() explicitly when instantiating
##     MapBuilder from code (idempotent).
##   - get_player_spawn_pos() / get_player_spawn_speed_mps(): airborne spawn
##     (PlayArea.PLAYER_SPAWN_POS / _SPEED_MPS), heading -Z (runway heading 0).
##   - get_runway_ground_spawn_pos(): south-threshold ground start for the
##     takeoff gate (y=0; M5 applies gear height from AircraftData).
##   - get_ai_spawn_positions(count): deterministic ring at PlayArea AI
##     altitude band midpoint, radius HALF_EXTENT-AI_MARGIN, heading center
##     (M5 orients aircraft toward map center).
##   - get_map_data(): the MapData in use. get_stats(): placed counts +
##     surface/triangle totals for headless asserts (tests/world/test_map.gd).
##
## Collision policy (SPEC Rev.3 §8 A10, Rev.2 simplification): NO colliders
## anywhere — buildings/trees/mountains are fly-through visuals; ground
## handling is flight-model clamp/gear logic only; mountains are the visual
## border backed by the PlayArea position clamp. Do not add colliders here
## without a SPEC revision (future-rev hook lives in MapData).

const HALF: float = 0.5
const FULL_ROUGHNESS: float = 1.0
const DEFAULT_MAP_DATA_PATH: String = "res://data/maps/test_range.tres"
const SQRT2: float = 1.41421356
const CELL_HASH_X_STRIDE: int = 31
const CELL_HASH_Z_STRIDE: int = 17
const CELL_HASH_SEED_STRIDE: int = 101
const MAX_SAMPLE_ATTEMPTS: int = 200
const TREE_SCALE_MIN: float = 0.8
const TREE_SCALE_MAX: float = 1.3
const MOUNTAIN_CONTROL_EVERY: int = 4
const MOUNTAIN_BASE_HEIGHT_FRACTION: float = 0.5
const MOUNTAIN_MID_HEIGHT_FRACTION: float = 0.3
const MOUNTAIN_MID_DEPTH_FRACTION: float = 0.7
const MOUNTAIN_TOP_DEPTH_FRACTION: float = 0.55
const HANGAR_ROOF_HEIGHT_M: float = 2.0
const HANGAR_ROOF_OVERHANG_M: float = 2.0
const SHADOW_MAX_DISTANCE_M: float = 6000.0
const AI_SPAWN_RING_PHASE_RAD: float = 0.78539816
const QUARTER: float = 0.25

const FACE_NORMALS: Array[Vector3] = [
	Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0),
	Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1),
]
## Quad corner indices, CCW seen from outside (normal = (b-a) x (c-a)).
## Corners: 0(-,-,-) 1(+,-,-) 2(+,+,-) 3(-,+,-) 4(-,-,+) 5(+,-,+) 6(+,+,+) 7(-,+,+)
const FACE_CORNERS: Array = [
	[1, 2, 6, 5], [0, 4, 7, 3], [3, 7, 6, 2],
	[0, 1, 5, 4], [4, 5, 6, 7], [1, 0, 3, 2],
]

@export var map_data: MapData

var _built: bool = false
var _rng := RandomNumberGenerator.new()
var _tools: Dictionary = {}
var _materials: Dictionary = {}
var _stats: Dictionary = {
	"trees_placed": 0, "bushes_placed": 0, "houses_placed": 0,
	"tall_blocks_placed": 0, "mountain_segments": 0,
	"surfaces": 0, "triangles": 0,
}

func _ready() -> void:
	build()

## Builds (or rebuilds after clear) the full map. Idempotent: a second call
## is a no-op unless the tree was cleared via clear_map().
func build() -> void:
	if _built:
		return
	_built = true
	var data: MapData = _ensure_data()
	_rng.seed = data.seed_value
	_reset_stats()
	_build_ground(data)
	_build_roads(data)
	_build_airfield(data)
	_build_settlements(data)
	_build_vegetation(data)
	_build_mountains(data)
	_build_lighting(data)

func clear_map() -> void:
	for child in get_children():
		child.queue_free()
	_built = false

func get_map_data() -> MapData:
	return _ensure_data()

func get_stats() -> Dictionary:
	return _stats.duplicate()

func get_player_spawn_pos() -> Vector3:
	return PlayArea.PLAYER_SPAWN_POS

func get_player_spawn_speed_mps() -> float:
	return PlayArea.PLAYER_SPAWN_SPEED_MPS

## Ground start at the south runway threshold (takeoff gate, SPEC §8/C5).
## y=0: M5 applies AircraftData gear height when placing the aircraft.
func get_runway_ground_spawn_pos() -> Vector3:
	var data: MapData = _ensure_data()
	var half_len: float = PlayArea.RUNWAY_LENGTH_M * HALF
	var z: float = PlayArea.AIRFIELD_POS.z + half_len - data.threshold_bar_inset_m
	return Vector3(PlayArea.AIRFIELD_POS.x, 0.0, z)

## Deterministic AI spawn ring (SPEC §9: alt band, heading toward center).
## M5 orients each aircraft toward Vector3.ZERO (map center) at spawn.
func get_ai_spawn_positions(count: int) -> Array[Vector3]:
	var data: MapData = _ensure_data()
	var out: Array[Vector3] = []
	var radius: float = PlayArea.HALF_EXTENT_XZ - PlayArea.AI_MARGIN
	var alt: float = (PlayArea.AI_SPAWN_ALT_MIN + PlayArea.AI_SPAWN_ALT_MAX) * HALF
	for i in count:
		var ang: float = AI_SPAWN_RING_PHASE_RAD + TAU * float(i) / float(maxi(count, 1))
		out.append(Vector3(cos(ang) * radius, alt, sin(ang) * radius))
	return out

func _ensure_data() -> MapData:
	if map_data == null:
		map_data = load(DEFAULT_MAP_DATA_PATH) as MapData
	return map_data

func _reset_stats() -> void:
	for k in _stats.keys():
		_stats[k] = 0

# --------------------------------------------------------------------------
# Merged-box plumbing: one SurfaceTool per color within the current group.
# --------------------------------------------------------------------------

func _begin_group() -> void:
	_tools.clear()

func _end_group(group_name: String, cast_shadow: bool) -> void:
	var idx: int = 0
	for color in _tools.keys():
		var st: SurfaceTool = _tools[color]
		var mesh: ArrayMesh = st.commit()
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.name = group_name + "_%d" % idx
		mi.mesh = mesh
		mi.material_override = _material_for(color)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_stats["surfaces"] = int(_stats["surfaces"]) + 1
		var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		_stats["triangles"] = int(_stats["triangles"]) + verts.size() / 3
		idx += 1
	_tools.clear()

func _material_for(color: Color) -> StandardMaterial3D:
	if _materials.has(color):
		return _materials[color]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = FULL_ROUGHNESS
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials[color] = m
	return m

func _tool_for(color: Color) -> SurfaceTool:
	if not _tools.has(color):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[color] = st
	return _tools[color]

## Adds one axis-aligned (or basis-rotated) box to the current group mesh.
func _add_box(color: Color, center: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	var st: SurfaceTool = _tool_for(color)
	var h: Vector3 = size * HALF
	var corners: Array[Vector3] = [
		center + basis * Vector3(-h.x, -h.y, -h.z),
		center + basis * Vector3(h.x, -h.y, -h.z),
		center + basis * Vector3(h.x, h.y, -h.z),
		center + basis * Vector3(-h.x, h.y, -h.z),
		center + basis * Vector3(-h.x, -h.y, h.z),
		center + basis * Vector3(h.x, -h.y, h.z),
		center + basis * Vector3(h.x, h.y, h.z),
		center + basis * Vector3(-h.x, h.y, h.z),
	]
	for f in FACE_CORNERS.size():
		st.set_normal(basis * FACE_NORMALS[f])
		var q: Array = FACE_CORNERS[f]
		st.add_vertex(corners[q[0]])
		st.add_vertex(corners[q[1]])
		st.add_vertex(corners[q[2]])
		st.add_vertex(corners[q[0]])
		st.add_vertex(corners[q[2]])
		st.add_vertex(corners[q[3]])

## Flat slab whose TOP sits at top_y (box extends downward by thickness).
func _add_slab(color: Color, center_xz: Vector2, size_xz: Vector2, top_y: float, thickness: float, basis: Basis = Basis.IDENTITY) -> void:
	_add_box(color, Vector3(center_xz.x, top_y - thickness * HALF, center_xz.y), Vector3(size_xz.x, thickness, size_xz.y), basis)

# --------------------------------------------------------------------------
# Ground: 8000x8000 plate of 250 m color-zone cells (SPEC §8, seed 42 hash).
# --------------------------------------------------------------------------

func _build_ground(data: MapData) -> void:
	_begin_group()
	var extent: float = PlayArea.HALF_EXTENT_XZ
	var cell: float = data.ground_cell_size_m
	var n: int = int((extent * 2.0) / cell)
	var palette: Array[Color] = data.ground_zone_colors
	for ix in n:
		for iz in n:
			var cx: float = -extent + cell * (float(ix) + HALF)
			var cz: float = -extent + cell * (float(iz) + HALF)
			var hash_v: int = ix * CELL_HASH_X_STRIDE + iz * CELL_HASH_Z_STRIDE + data.seed_value * CELL_HASH_SEED_STRIDE
			var color: Color = palette[absi(hash_v) % palette.size()]
			_add_slab(color, Vector2(cx, cz), Vector2(cell, cell), 0.0, data.ground_slab_thickness_m)
	_end_group("Ground", false)

# --------------------------------------------------------------------------
# Roads: dark strips at x/z = ±1000, ±2000 (SPEC §8) + optional diagonals.
# --------------------------------------------------------------------------

func _build_roads(data: MapData) -> void:
	_begin_group()
	var ring: float = PlayArea.MOUNTAIN_RING_AT
	var length: float = ring * 2.0
	for off in data.road_offsets_m:
		_add_slab(data.road_color, Vector2(0, off), Vector2(length, data.road_width_m), data.road_slab_top_m, data.road_slab_thickness_m)
		_add_slab(data.road_color, Vector2(off, 0), Vector2(data.road_width_m, length), data.road_slab_top_m, data.road_slab_thickness_m)
	if data.diagonal_roads_enabled:
		var diag_len: float = length * SQRT2
		var basis_a := Basis(Vector3.UP, PI / 4.0)
		var basis_b := Basis(Vector3.UP, -PI / 4.0)
		_add_slab(data.diagonal_road_color, Vector2.ZERO, Vector2(diag_len, data.road_width_m), data.road_slab_top_m, data.road_slab_thickness_m, basis_a)
		_add_slab(data.diagonal_road_color, Vector2.ZERO, Vector2(diag_len, data.road_width_m), data.road_slab_top_m, data.road_slab_thickness_m, basis_b)
	_end_group("Roads", false)

# --------------------------------------------------------------------------
# Airfield at PlayArea.AIRFIELD_POS: runway (PlayArea dims), thresholds,
# centerline, taxiway + connectors, apron, 2 hangars, control tower.
# --------------------------------------------------------------------------

func _build_airfield(data: MapData) -> void:
	_begin_group()
	var af: Vector3 = PlayArea.AIRFIELD_POS
	var rlen: float = PlayArea.RUNWAY_LENGTH_M
	var rwid: float = PlayArea.RUNWAY_WIDTH_M
	# Runway slab along Z (heading 0 = -Z).
	_add_slab(data.runway_color, Vector2(af.x, af.z), Vector2(rwid, rlen), data.runway_slab_top_m, data.runway_slab_thickness_m)
	# Threshold bars at both ends.
	var span: float = float(data.threshold_bar_count) * data.threshold_bar_width_m + float(maxi(data.threshold_bar_count - 1, 0)) * data.threshold_bar_gap_m
	for end_sign in [-1.0, 1.0]:
		var tz: float = af.z + end_sign * (rlen * HALF - data.threshold_bar_inset_m - data.threshold_bar_length_m * HALF)
		for i in data.threshold_bar_count:
			var bx: float = af.x - span * HALF + data.threshold_bar_width_m * HALF + float(i) * (data.threshold_bar_width_m + data.threshold_bar_gap_m)
			_add_slab(data.threshold_bar_color, Vector2(bx, tz), Vector2(data.threshold_bar_width_m, data.threshold_bar_length_m), data.threshold_slab_top_m, data.threshold_slab_thickness_m)
	# Centerline dashes.
	var dz: float = -rlen * HALF + data.centerline_dash_inset_m
	while dz < rlen * HALF - data.centerline_dash_inset_m:
		_add_slab(data.threshold_bar_color, Vector2(af.x, af.z + dz + data.centerline_dash_length_m * HALF), Vector2(data.centerline_dash_width_m, data.centerline_dash_length_m), data.threshold_slab_top_m, data.threshold_slab_thickness_m)
		dz += data.centerline_dash_length_m + data.centerline_dash_gap_m
	# Parallel taxiway east of the runway + perpendicular connectors.
	var twx: float = af.x + data.taxiway_offset_m
	_add_slab(data.taxiway_color, Vector2(twx, af.z), Vector2(data.taxiway_width_m, rlen), data.taxiway_slab_top_m, data.taxiway_slab_thickness_m)
	var conn_len: float = data.taxiway_offset_m - rwid * HALF - data.taxiway_width_m * HALF
	var conn_cx: float = af.x + (rwid * HALF + data.taxiway_offset_m - data.taxiway_width_m * HALF) * HALF
	for i in data.taxiway_connector_count:
		var frac: float = 0.0
		if data.taxiway_connector_count > 1:
			frac = float(i) / float(data.taxiway_connector_count - 1)
		var cz2: float = af.z - rlen * QUARTER + frac * rlen * HALF
		_add_slab(data.taxiway_color, Vector2(conn_cx, cz2), Vector2(conn_len, data.taxiway_width_m), data.taxiway_slab_top_m, data.taxiway_slab_thickness_m)
	# Apron east of the taxiway.
	var apron_cx: float = twx + data.taxiway_width_m * HALF + data.apron_width_m * HALF
	_add_slab(data.apron_color, Vector2(apron_cx, af.z), Vector2(data.apron_width_m, data.apron_length_m), data.apron_slab_top_m, data.apron_slab_thickness_m)
	# Hangars east of the apron, doors facing west (-X) onto the apron.
	var hangar_cx: float = apron_cx + data.apron_width_m * HALF + data.hangar_depth_m * HALF
	for i in data.hangar_count:
		var hz: float = af.z + (float(i) - float(data.hangar_count - 1) * HALF) * data.hangar_spacing_m
		_add_box(data.hangar_color, Vector3(hangar_cx, data.hangar_height_m * HALF, hz), Vector3(data.hangar_depth_m, data.hangar_height_m, data.hangar_width_m))
		_add_box(data.hangar_roof_color, Vector3(hangar_cx, data.hangar_height_m + HANGAR_ROOF_HEIGHT_M * HALF, hz), Vector3(data.hangar_depth_m + HANGAR_ROOF_OVERHANG_M, HANGAR_ROOF_HEIGHT_M, data.hangar_width_m + HANGAR_ROOF_OVERHANG_M))
		var door_x: float = hangar_cx - data.hangar_depth_m * HALF - data.hangar_door_thickness_m * HALF
		_add_box(data.hangar_door_color, Vector3(door_x, data.hangar_door_height_m * HALF, hz), Vector3(data.hangar_door_thickness_m, data.hangar_door_height_m, data.hangar_door_width_m))
	# Control tower west of the runway: shaft + glass cab + roof slab.
	var tx: float = af.x + data.tower_offset_m.x
	var tz2: float = af.z + data.tower_offset_m.y
	_add_box(data.tower_color, Vector3(tx, data.tower_shaft_height_m * HALF, tz2), Vector3(data.tower_shaft_width_m, data.tower_shaft_height_m, data.tower_shaft_depth_m))
	var cab_y: float = data.tower_shaft_height_m + data.tower_cab_height_m * HALF
	_add_box(data.tower_glass_color, Vector3(tx, cab_y, tz2), Vector3(data.tower_cab_width_m, data.tower_cab_height_m, data.tower_cab_depth_m))
	var roof_y: float = data.tower_shaft_height_m + data.tower_cab_height_m + data.tower_roof_height_m * HALF
	_add_box(data.tower_roof_color, Vector3(tx, roof_y, tz2), Vector3(data.tower_cab_width_m + HANGAR_ROOF_OVERHANG_M, data.tower_roof_height_m, data.tower_cab_depth_m + HANGAR_ROOF_OVERHANG_M))
	_end_group("Airfield", true)

# --------------------------------------------------------------------------
# Settlements: 3 seeded clusters, 12-20 houses + 1 tall block each (SPEC §8).
# Pitched-roof illusion via stepped boxes shrinking toward the ridge.
# --------------------------------------------------------------------------

func _build_settlements(data: MapData) -> void:
	_begin_group()
	for center in data.settlement_centers:
		var count: int = _rng.randi_range(data.settlement_house_count_min, data.settlement_house_count_max)
		# Taller block near the cluster center.
		var tall_pos: Vector2 = center + Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * data.settlement_radius_m * QUARTER
		var tall_color: Color = data.house_wall_colors[_rng.randi_range(0, data.house_wall_colors.size() - 1)]
		_add_box(tall_color, Vector3(tall_pos.x, data.tall_block_height_m * HALF, tall_pos.y), Vector3(data.tall_block_footprint_m, data.tall_block_height_m, data.tall_block_footprint_m))
		_add_box(data.house_roof_colors[_rng.randi_range(0, data.house_roof_colors.size() - 1)], Vector3(tall_pos.x, data.tall_block_height_m + HANGAR_ROOF_HEIGHT_M * HALF, tall_pos.y), Vector3(data.tall_block_footprint_m + HANGAR_ROOF_OVERHANG_M, HANGAR_ROOF_HEIGHT_M, data.tall_block_footprint_m + HANGAR_ROOF_OVERHANG_M))
		_stats["tall_blocks_placed"] = int(_stats["tall_blocks_placed"]) + 1
		for i in count:
			var pos: Vector2 = center + _disc_point(data.settlement_radius_m)
			var w: float = _rng.randf_range(data.house_footprint_min_m, data.house_footprint_max_m)
			var d: float = _rng.randf_range(data.house_footprint_min_m, data.house_footprint_max_m)
			var h: float = _rng.randf_range(data.house_height_min_m, data.house_height_max_m)
			var yaw: float = 0.0
			if _rng.randi_range(0, 1) == 1:
				yaw = PI / 2.0
			var basis := Basis(Vector3.UP, yaw)
			var wall: Color = data.house_wall_colors[_rng.randi_range(0, data.house_wall_colors.size() - 1)]
			var roof: Color = data.house_roof_colors[_rng.randi_range(0, data.house_roof_colors.size() - 1)]
			_add_box(wall, Vector3(pos.x, h * HALF, pos.y), Vector3(w, h, d), basis)
			for s in data.roof_step_count:
				var inset: float = data.roof_step_inset_m * float(s + 1)
				var sw: float = maxf(w - inset * 2.0, 1.0)
				var sd: float = maxf(d - inset * 2.0, 1.0)
				var sy: float = h + data.roof_step_height_m * float(s) + data.roof_step_height_m * HALF
				_add_box(roof, Vector3(pos.x, sy, pos.y), Vector3(sw, data.roof_step_height_m, sd), basis)
			_stats["houses_placed"] = int(_stats["houses_placed"]) + 1
	_end_group("Settlements", true)

func _disc_point(radius: float) -> Vector2:
	var ang: float = _rng.randf_range(0.0, TAU)
	var r: float = radius * sqrt(_rng.randf())
	return Vector2(cos(ang) * r, sin(ang) * r)

# --------------------------------------------------------------------------
# Vegetation: ~600 trees in seeded groves + bushes (SPEC §8). Trunk box +
# 2 stacked foliage boxes per tree; merged into the Vegetation meshes.
# --------------------------------------------------------------------------

func _build_vegetation(data: MapData) -> void:
	_begin_group()
	var inner: float = PlayArea.MOUNTAIN_RING_AT - data.grove_radius_m
	var grove_centers: Array[Vector2] = []
	var attempts: int = 0
	while grove_centers.size() < data.grove_count and attempts < MAX_SAMPLE_ATTEMPTS * data.grove_count:
		attempts += 1
		var p := Vector2(_rng.randf_range(-inner, inner), _rng.randf_range(-inner, inner))
		if not _is_excluded(p, data):
			grove_centers.append(p)
	var per_grove: int = data.tree_count / maxi(data.grove_count, 1)
	var placed_trees: int = 0
	for gi in grove_centers.size():
		var gc: Vector2 = grove_centers[gi]
		var n_trees: int = per_grove + (1 if gi < data.tree_count - per_grove * grove_centers.size() else 0)
		for t in n_trees:
			var p2: Vector2 = gc + _disc_point(data.grove_radius_m)
			if _is_excluded(p2, data):
				continue
			_place_tree(p2, data)
			placed_trees += 1
	_stats["trees_placed"] = placed_trees
	var placed_bushes: int = 0
	for b in data.bush_count:
		if grove_centers.is_empty():
			break
		var gc2: Vector2 = grove_centers[_rng.randi_range(0, grove_centers.size() - 1)]
		var p3: Vector2 = gc2 + _disc_point(data.grove_radius_m)
		if _is_excluded(p3, data):
			continue
		var col: Color = data.foliage_color if b % 2 == 0 else data.foliage_color_alt
		_add_box(col, Vector3(p3.x, data.bush_height_m * HALF, p3.y), Vector3(data.bush_size_m, data.bush_height_m, data.bush_size_m))
		placed_bushes += 1
	_stats["bushes_placed"] = placed_bushes
	_end_group("Vegetation", true)

func _place_tree(p: Vector2, data: MapData) -> void:
	var s: float = _rng.randf_range(TREE_SCALE_MIN, TREE_SCALE_MAX)
	var yaw: float = _rng.randf_range(0.0, TAU)
	var basis := Basis(Vector3.UP, yaw)
	_add_box(data.trunk_color, Vector3(p.x, data.trunk_height_m * s * HALF, p.y), Vector3(data.trunk_width_m * s, data.trunk_height_m * s, data.trunk_width_m * s), basis)
	var lower_y: float = data.trunk_height_m * s + data.foliage_lower_height_m * s * HALF
	_add_box(data.foliage_color, Vector3(p.x, lower_y, p.y), Vector3(data.foliage_lower_size_m * s, data.foliage_lower_height_m * s, data.foliage_lower_size_m * s), basis)
	var upper_y: float = lower_y + data.foliage_lower_height_m * s * HALF + data.foliage_upper_height_m * s * HALF
	_add_box(data.foliage_color_alt, Vector3(p.x, upper_y, p.y), Vector3(data.foliage_upper_size_m * s, data.foliage_upper_height_m * s, data.foliage_upper_size_m * s), basis)

## Feature exclusion test (SPEC §8: no trees on runway/roads/settlements).
func _is_excluded(p: Vector2, data: MapData) -> bool:
	var af: Vector3 = PlayArea.AIRFIELD_POS
	if absf(p.x - af.x) <= data.airfield_exclusion_half_m.x and absf(p.y - af.z) <= data.airfield_exclusion_half_m.y:
		return true
	for c in data.settlement_centers:
		if p.distance_to(c) < data.settlement_exclusion_radius_m:
			return true
	for off in data.road_offsets_m:
		if absf(p.x - off) < data.road_exclusion_half_width_m or absf(p.y - off) < data.road_exclusion_half_width_m:
			return true
	return false

# --------------------------------------------------------------------------
# Mountain ring: stepped box ridges in the MOUNTAIN_RING_AT..bounds band
# (SPEC §8: heights 300-700 m, no gap). Snow band on top steps.
# --------------------------------------------------------------------------

func _build_mountains(data: MapData) -> void:
	_begin_group()
	var ring: float = PlayArea.MOUNTAIN_RING_AT
	var bound: float = PlayArea.HALF_EXTENT_XZ
	var band: float = bound - ring
	var seg: float = data.mountain_step_width_m
	var snow_line: float = data.snow_cap_fraction * data.mountain_height_max_m
	# North/south edges: segments along X across the full width.
	_build_ridge_edge(data, Vector2(-bound, -ring - band * HALF), Vector2(1, 0), Vector2(0, -1), bound * 2.0, band, seg, snow_line)
	_build_ridge_edge(data, Vector2(-bound, ring + band * HALF), Vector2(1, 0), Vector2(0, 1), bound * 2.0, band, seg, snow_line)
	# East/west edges: segments along Z between the corners (no double-cover).
	var inner_span: float = ring * 2.0
	_build_ridge_edge(data, Vector2(-ring - band * HALF, -ring), Vector2(0, 1), Vector2(-1, 0), inner_span, band, seg, snow_line)
	_build_ridge_edge(data, Vector2(ring + band * HALF, -ring), Vector2(0, 1), Vector2(1, 0), inner_span, band, seg, snow_line)
	_end_group("Mountains", true)

## One straight ridge edge: `start` is the band-center start point, `along`
## the unit direction of travel, `outward` the unit depth direction.
## Heights follow seeded control values every MOUNTAIN_CONTROL_EVERY segments,
## linearly interpolated, then quantized to mountain_step_height_m.
func _build_ridge_edge(data: MapData, start: Vector2, along: Vector2, outward: Vector2, span: float, band: float, seg: float, snow_line: float) -> void:
	var nseg: int = int(span / seg)
	var controls: Array[float] = []
	var nctrl: int = nseg / MOUNTAIN_CONTROL_EVERY + 2
	for c in nctrl:
		controls.append(_rng.randf_range(data.mountain_height_min_m, data.mountain_height_max_m))
	for i in nseg:
		var f: float = float(i) / float(maxi(nseg - 1, 1))
		var cf: float = f * float(controls.size() - 1)
		var ci: int = mini(int(cf), controls.size() - 2)
		var h_raw: float = lerpf(controls[ci], controls[ci + 1], cf - float(ci))
		var h: float = clampf(snappedf(h_raw, data.mountain_step_height_m), data.mountain_height_min_m, data.mountain_height_max_m)
		var mid_pos: Vector2 = start + along * (seg * (float(i) + HALF))
		var along_is_x: bool = absf(along.x) > HALF
		var base_h: float = h * MOUNTAIN_BASE_HEIGHT_FRACTION
		var mid_h: float = h * MOUNTAIN_MID_HEIGHT_FRACTION
		var top_h: float = h - base_h - mid_h
		var mid_depth: float = band * MOUNTAIN_MID_DEPTH_FRACTION
		var top_depth: float = band * MOUNTAIN_TOP_DEPTH_FRACTION
		# Steps flush to the INNER face (band edge nearest the play area) so
		# snow caps sit visibly on the rock from inside the ring (v02 defect:
		# centered steps hid snow behind the base, caps read as floating).
		var mid_off: Vector2 = outward * (-band * HALF + mid_depth * HALF)
		var top_off: Vector2 = outward * (-band * HALF + top_depth * HALF)
		var base_col: Color = data.mountain_rock_color if i % 2 == 0 else data.mountain_rock_color_alt
		var mid_col: Color = data.snow_color if base_h + mid_h >= snow_line else base_col
		var top_col: Color = data.snow_color if h >= snow_line else base_col
		if along_is_x:
			_add_box(base_col, Vector3(mid_pos.x, base_h * HALF, mid_pos.y), Vector3(seg, base_h, band))
			_add_box(mid_col, Vector3(mid_pos.x + mid_off.x, base_h + mid_h * HALF, mid_pos.y + mid_off.y), Vector3(seg, mid_h, mid_depth))
			_add_box(top_col, Vector3(mid_pos.x + top_off.x, base_h + mid_h + top_h * HALF, mid_pos.y + top_off.y), Vector3(seg, top_h, top_depth))
		else:
			_add_box(base_col, Vector3(mid_pos.x, base_h * HALF, mid_pos.y), Vector3(band, base_h, seg))
			_add_box(mid_col, Vector3(mid_pos.x + mid_off.x, base_h + mid_h * HALF, mid_pos.y + mid_off.y), Vector3(mid_depth, mid_h, seg))
			_add_box(top_col, Vector3(mid_pos.x + top_off.x, base_h + mid_h + top_h * HALF, mid_pos.y + top_off.y), Vector3(top_depth, top_h, seg))
		_stats["mountain_segments"] = int(_stats["mountain_segments"]) + 1

# --------------------------------------------------------------------------
# Lighting: sun + sky owned by the map scene (M5 main scene inherits them
# when it instances test_map.tscn; no WorldEnvironment needed upstream).
# --------------------------------------------------------------------------

func _build_lighting(data: MapData) -> void:
	var el: float = deg_to_rad(data.sun_elevation_deg)
	var az: float = deg_to_rad(data.sun_azimuth_deg)
	var dir := Vector3(sin(az) * cos(el), -sin(el), -cos(az) * cos(el))
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.basis = Basis.looking_at(dir, Vector3.UP)
	sun.light_color = data.sun_color
	sun.light_energy = data.sun_energy
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = SHADOW_MAX_DISTANCE_M
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = data.sky_top_color
	sky_mat.sky_horizon_color = data.sky_horizon_color
	sky_mat.ground_horizon_color = data.sky_horizon_color
	sky_mat.ground_bottom_color = data.sky_horizon_color.darkened(HALF)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = data.ambient_light_color
	env.ambient_light_energy = data.ambient_light_energy
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

extends SceneTree
## Headless test-map contract suite (SPEC Rev.3 §8 / G19, M4-owned). Run:
##   godot --headless --path . --script tests/world/test_map.gd
## Exit 0 = all pass, 1 = any fail. Asserts: PlayArea dims honored (bounds,
## runway, spawn), MapData tunables single-sourced, element counts in SPEC
## ranges, merged-mesh draw-call budget, NO colliders (A10 fly-through),
## spawn API values, and deterministic rebuild (seed 42).

const MAP_SCENE_PATH: String = "res://scenes/maps/test_map.tscn"
const MAP_DATA_PATH: String = "res://data/maps/test_range.tres"
const EXPECTED_SETTLEMENTS: int = 3
const EXPECTED_HANGARS: int = 2
const EXPECTED_TALL_BLOCKS: int = 3
const EXPECTED_GROUND_CELLS: int = 1024
const EXPECTED_MOUNTAIN_SEGMENTS: int = 312
const MAX_SURFACES: int = 80
const MIN_TREES: int = 400
const MIN_HOUSES: int = 36
const MAX_HOUSES: int = 60
const EPS: float = 0.01

var _pass: int = 0
var _fail: int = 0

func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("PASS ", name, " ", detail)
	else:
		_fail += 1
		print("FAIL ", name, " ", detail)

func _init() -> void:
	var packed: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	check("G19_scene_loads", packed != null)
	if packed == null:
		print("SUMMARY pass=", _pass, " fail=", _fail)
		quit(1)
		return
	var map: MapBuilder = packed.instantiate() as MapBuilder
	check("G19_root_is_map_builder", map != null)
	if map == null:
		print("SUMMARY pass=", _pass, " fail=", _fail)
		quit(1)
		return
	# MapBuilder._ready builds when added to the tree; in a bare SceneTree
	# script we are not inside the tree, so build() is called explicitly.
	map.build()
	var data: MapData = map.get_map_data()
	check("G19_map_data_loaded", data != null)
	if data == null:
		print("SUMMARY pass=", _pass, " fail=", _fail)
		quit(1)
		return
	var stats: Dictionary = map.get_stats()
	print("INFO stats=", stats)

	# --- PlayArea contract (single source, not duplicated in MapData) ---
	check("G19_bounds_plate", absf(PlayArea.HALF_EXTENT_XZ - 4000.0) < EPS)
	var ground_meshes: Array = _children_named(map, "Ground")
	var ground_cells: int = 0
	for mi in ground_meshes:
		var arr: Array = (mi as MeshInstance3D).mesh.surface_get_arrays(0)
		ground_cells += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 36
	check("G19_ground_cells_32x32", ground_cells == EXPECTED_GROUND_CELLS, "cells=" + str(ground_cells))
	check("G19_cell_size_spec", is_equal_approx(data.ground_cell_size_m, 250.0))
	check("G19_ground_palette_5", data.ground_zone_colors.size() == 5)
	check("G19_runway_dims_from_playarea", is_equal_approx(PlayArea.RUNWAY_LENGTH_M, 800.0) and is_equal_approx(PlayArea.RUNWAY_WIDTH_M, 45.0))
	check("G19_airfield_pos", PlayArea.AIRFIELD_POS == Vector3(0, 0, 2600))
	check("G19_ring_at", is_equal_approx(PlayArea.MOUNTAIN_RING_AT, 3800.0))
	check("G19_seed_42", data.seed_value == 42)

	# --- Roads / airfield / settlements / vegetation / mountains ---
	check("G19_road_width_spec", is_equal_approx(data.road_width_m, 12.0))
	check("G19_road_offsets_spec", data.road_offsets_m.size() == 4 and is_equal_approx(data.road_offsets_m[0], -2000.0) and is_equal_approx(data.road_offsets_m[1], -1000.0) and is_equal_approx(data.road_offsets_m[2], 1000.0) and is_equal_approx(data.road_offsets_m[3], 2000.0), str(data.road_offsets_m))
	check("G19_hangars_2", data.hangar_count == EXPECTED_HANGARS)
	check("G19_settlements_3", data.settlement_centers.size() == EXPECTED_SETTLEMENTS)
	check("G19_tall_blocks_per_cluster", int(stats["tall_blocks_placed"]) == EXPECTED_TALL_BLOCKS, str(stats["tall_blocks_placed"]))
	var houses: int = int(stats["houses_placed"])
	check("G19_houses_in_spec_range", houses >= MIN_HOUSES and houses <= MAX_HOUSES, "houses=" + str(houses))
	var trees: int = int(stats["trees_placed"])
	check("G19_trees_near_600", trees >= MIN_TREES and trees <= data.tree_count, "trees=" + str(trees))
	check("G19_mountain_segments_ring", int(stats["mountain_segments"]) == EXPECTED_MOUNTAIN_SEGMENTS, str(stats["mountain_segments"]))
	check("G19_mountain_heights_spec", is_equal_approx(data.mountain_height_min_m, 300.0) and is_equal_approx(data.mountain_height_max_m, 700.0))
	check("G19_surfaces_budget", int(stats["surfaces"]) <= MAX_SURFACES, "surfaces=" + str(stats["surfaces"]))
	check("G19_groups_present", _children_named(map, "Ground").size() > 0 and _children_named(map, "Roads").size() > 0 and _children_named(map, "Airfield").size() > 0 and _children_named(map, "Settlements").size() > 0 and _children_named(map, "Vegetation").size() > 0 and _children_named(map, "Mountains").size() > 0)

	# --- Collision policy A10: absolutely no colliders in the map tree ---
	check("G19_no_colliders_flythrough", _count_colliders(map) == 0)

	# --- Spawn API (M5 attach contract) ---
	check("G19_player_spawn_pos", map.get_player_spawn_pos() == PlayArea.PLAYER_SPAWN_POS)
	check("G19_player_spawn_speed", is_equal_approx(map.get_player_spawn_speed_mps(), PlayArea.PLAYER_SPAWN_SPEED_MPS))
	var ground_spawn: Vector3 = map.get_runway_ground_spawn_pos()
	check("G19_runway_ground_spawn", is_equal_approx(ground_spawn.x, PlayArea.AIRFIELD_POS.x) and is_equal_approx(ground_spawn.y, 0.0) and ground_spawn.z > PlayArea.AIRFIELD_POS.z, str(ground_spawn))
	var ai_spawns: Array[Vector3] = map.get_ai_spawn_positions(2)
	var ai_ok: bool = ai_spawns.size() == 2
	for p in ai_spawns:
		if not PlayArea.is_inside(p, PlayArea.AI_MARGIN) or p.y < PlayArea.AI_SPAWN_ALT_MIN or p.y > PlayArea.AI_SPAWN_ALT_MAX:
			ai_ok = false
	check("G19_ai_spawn_ring", ai_ok, str(ai_spawns))

	# --- Determinism: rebuild produces identical stats ---
	map.clear_map()
	map.build()
	var stats2: Dictionary = map.get_stats()
	check("G19_deterministic_rebuild", stats2["trees_placed"] == stats["trees_placed"] and stats2["houses_placed"] == stats["houses_placed"] and stats2["mountain_segments"] == stats["mountain_segments"] and stats2["triangles"] == stats["triangles"], "tri2=" + str(stats2["triangles"]))

	print("SUMMARY pass=", _pass, " fail=", _fail)
	quit(0 if _fail == 0 else 1)

func _children_named(root: Node, prefix: String) -> Array:
	var out: Array = []
	for c in root.get_children():
		if c.name.begins_with(prefix) and c is MeshInstance3D:
			out.append(c)
	return out

func _count_colliders(node: Node) -> int:
	var n: int = 0
	if node is CollisionObject3D:
		n += 1
	for c in node.get_children():
		n += _count_colliders(c)
	return n

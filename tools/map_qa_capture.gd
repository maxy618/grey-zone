extends Node3D
## Map QA capture (SPEC Rev.3 §8/§11/§12.2, M4-owned). Loads the test map,
## poses cameras at the MapData QA poses (overview 1500 m, airfield,
## settlement, mountain border, roads, spawn), saves PNGs, quits.
## Runs WINDOWED (headless dummy rendering cannot capture). Usage:
##   godot --path . res://tools/map_qa_capture.tscn -- --out=qa/evidence/gameplay/map_v01
## Exit 0 = all captures saved, 1 = failure.

const MAP_SCENE_PATH: String = "res://scenes/maps/test_map.tscn"
const CAPTURE_FOV_DEG: float = 55.0
const FRAMES_TO_SETTLE: int = 3

var _out_dir: String = "res://qa_out/map"
var _saved: int = 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var packed: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if packed == null:
		push_error("map_qa_capture: cannot load " + MAP_SCENE_PATH)
		get_tree().quit(1)
		return
	var map: Node = packed.instantiate()
	add_child(map)
	var data: MapData = null
	if map.has_method("get_map_data"):
		data = map.call("get_map_data") as MapData
	if data == null:
		push_error("map_qa_capture: map has no MapData")
		get_tree().quit(1)
		return
	var cam := Camera3D.new()
	cam.far = data.camera_far_m
	cam.fov = CAPTURE_FOV_DEG
	add_child(cam)
	var poses: Array = [
		{"name": "overview_1500m", "pos": data.qa_overview_pos, "look": data.qa_overview_look},
		{"name": "airfield_close", "pos": data.qa_airfield_pos, "look": data.qa_airfield_look},
		{"name": "settlement_close", "pos": data.qa_settlement_pos, "look": data.qa_settlement_look},
		{"name": "mountain_border", "pos": data.qa_mountain_pos, "look": data.qa_mountain_look},
		{"name": "road_network", "pos": data.qa_roads_pos, "look": data.qa_roads_look},
		{"name": "spawn_view", "pos": data.qa_spawn_pos, "look": data.qa_spawn_look},
	]
	for pose in poses:
		cam.global_position = pose["pos"]
		cam.look_at(pose["look"], Vector3.UP)
		for i in FRAMES_TO_SETTLE:
			await get_tree().process_frame
		await _capture(str(pose["name"]))
	print("map_qa_capture done saved=", _saved, " out=", _out_dir)
	get_tree().quit(0 if _saved == poses.size() else 1)

func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var path: String = _out_dir + "/" + label + ".png"
	if img.save_png(path) == OK:
		_saved += 1
		print("map_qa_capture saved ", path)
	else:
		push_error("map_qa_capture failed to save " + path)

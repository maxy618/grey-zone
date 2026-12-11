extends Node3D
## QA capture tool (SPEC Rev.3 §12.2, M2-owned). Loads a target scene/model,
## poses cameras at pinned transforms, drives scripted input sequences, and
## saves PNGs to qa_out/ for Gates G7 (M1 model), G21/G22 (M5 in-game).
## Runs WINDOWED (headless dummy rendering cannot capture). Usage:
##   godot --path . res://tools/qa_capture.tscn -- --target=<scene> --out=qa_out/model
## With no args it captures the player aircraft scene from 6 pinned angles
## plus surface/gear extremes (G7 evidence path for M1).

var _out_dir: String = "res://qa_out"
var _target_path: String = "res://scenes/aircraft/player_aircraft.tscn"
var _frame: int = 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--target="):
			_target_path = a.trim_prefix("--target=")
		elif a.begins_with("--out="):
			_out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var packed: PackedScene = load(_target_path) as PackedScene
	if packed == null:
		push_error("qa_capture: cannot load target " + _target_path)
		get_tree().quit(1)
		return
	var inst: Node = packed.instantiate()
	add_child(inst)
	# pinned camera angles (front/side/top/rear/3-4 front/3-4 rear, SPEC §11)
	var angles: Array = [
		{"name": "front", "pos": Vector3(0, 1.5, -14), "look": Vector3(0, 1.2, 0)},
		{"name": "side", "pos": Vector3(14, 1.5, 0), "look": Vector3(0, 1.2, 0)},
		{"name": "top", "pos": Vector3(0, 16, 0.01), "look": Vector3(0, 1.0, 0)},
		{"name": "rear", "pos": Vector3(0, 1.5, 14), "look": Vector3(0, 1.2, 0)},
		{"name": "front34", "pos": Vector3(10, 4, -10), "look": Vector3(0, 1.2, 0)},
		{"name": "rear34", "pos": Vector3(-10, 4, 10), "look": Vector3(0, 1.2, 0)},
	]
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 50.0
	for ang in angles:
		cam.global_position = ang["pos"]
		cam.look_at(ang["look"], Vector3.UP)
		await get_tree().process_frame
		await get_tree().process_frame
		_capture(str(ang["name"]))
	# surface extremes + gear cycle (G7): drive animator demands directly
	var animator: Node = inst.find_child("SurfaceAnimator", true, false)
	if animator != null and animator.has_method("animate"):
		for pose in ["surfaces_full", "gear_up", "gear_down"]:
			var demands: Dictionary = {"pitch": 1.0, "roll": 1.0, "yaw": 1.0, "flap_deg": 35.0, "gear_down": true, "throttle": 0.3}
			if pose == "gear_up":
				demands["gear_down"] = false
			if pose == "gear_down":
				demands["gear_down"] = true
				demands["pitch"] = -1.0
			for i in 30:
				animator.call("animate", demands, 1.0 / 60.0)
			cam.global_position = Vector3(10, 4, -10)
			cam.look_at(Vector3(0, 1.2, 0), Vector3.UP)
			await get_tree().process_frame
			await get_tree().process_frame
			_capture(pose)
	print("qa_capture done frames=", _frame, " out=", _out_dir)
	get_tree().quit(0)

func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var path: String = _out_dir + "/" + label + ".png"
	img.save_png(path)
	_frame += 1
	print("qa_capture saved ", path)

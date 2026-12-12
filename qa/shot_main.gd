extends SceneTree

## Coordinator visual probe: runs Main with rendering, captures frames
## from the chase camera and from free positions. Usage:
##   godot --path . -s qa/shot_main.gd
## Saves PNGs into res://qa/coordinator/

const OUT_DIR := "res://qa/coordinator"
const WARMUP_FRAMES := 90
const SHOT_FRAMES := [150, 300, 600, 900]

var frame := 0
var done_shots := 0

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var packed: PackedScene = load("res://scenes/main/Main.tscn")
	var inst := packed.instantiate()
	root.add_child(inst)
	print("SHOT_PROBE main loaded")

func _process(_delta: float) -> bool:
	frame += 1
	if frame < WARMUP_FRAMES:
		return false
	if done_shots < SHOT_FRAMES.size() and frame >= SHOT_FRAMES[done_shots]:
		var img := root.get_texture().get_image()
		var path := "%s/main_f%d.png" % [OUT_DIR, frame]
		var err := img.save_png(path)
		print("SHOT_PROBE saved %s err=%d size=%s" % [path, err, img.get_size()])
		done_shots += 1
		if done_shots >= SHOT_FRAMES.size():
			quit(0)
			return true
	return false

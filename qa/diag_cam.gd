extends SceneTree

## Coordinator camera diagnostic: player vs camera transforms per 60 frames.
## Usage: godot --path . -s qa/diag_cam.gd

var frame := 0
var player: Node3D = null
var cam: Camera3D = null

func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/main/Main.tscn")
	var inst := packed.instantiate()
	root.add_child(inst)
	player = inst.get_node_or_null("Player")
	cam = inst.get_node_or_null("ChaseCamera")
	print("DIAGCAM player=", player, " cam=", cam, " current=", cam.current if cam else "?")

func _process(_delta: float) -> bool:
	frame += 1
	if frame % 60 == 0 and player and cam:
		var st: Dictionary = player.call("get_state") if player.has_method("get_state") else {}
		var pb := player.global_transform.basis
		var cb := cam.global_transform.basis
		var to_plane: Vector3 = player.global_position - cam.global_position
		var depth := to_plane.dot(-cb.z)
		var screen_pos := cam.unproject_position(player.global_position)
		print("DIAGCAM f=%d ppos=%s pfwd=%s pup=%s cpos=%s cfwd=%s cup=%s depth=%.1f screen=%s cur=%s spd=%.1f alt=%.1f" % [
			frame, player.global_position, -pb.z.normalized(), pb.y.normalized(),
			cam.global_position, -cb.z.normalized(), cb.y.normalized(),
			depth, screen_pos, cam.current,
			float(st.get("speed_ms", 0.0)), float(st.get("altitude_m", 0.0))])
	if frame >= 900:
		quit(0)
		return true
	return false

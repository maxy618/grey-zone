extends SceneTree

## Coordinator diagnostic probe: prints player state every 60 frames.
## Usage: godot --path . -s qa/diag_main.gd

var frame := 0
var player: Node3D = null
var cam: Camera3D = null

func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/main/Main.tscn")
	var inst := packed.instantiate()
	root.add_child(inst)
	player = inst.get_node_or_null("Player")
	cam = inst.get_node_or_null("ChaseCamera")
	print("DIAG player=", player, " cam=", cam)

func _process(_delta: float) -> bool:
	frame += 1
	if frame % 60 == 0 and player:
		var st: Dictionary = player.call("get_state") if player.has_method("get_state") else {}
		var b := player.global_transform.basis
		var cam_info := "nocam"
		if cam:
			var cb := cam.global_transform.basis
			cam_info = "campos=%s camfwd=%s camup=%s" % [cam.global_position, -cb.z.normalized(), cb.y.normalized()]
		print("DIAG f=%d pos=%s vel=%s spd=%.1f alt=%.1f ias=%.0f fwd=%s up=%s right=%s onground=%s %s" % [
			frame, player.global_position, st.get("velocity", Vector3.ZERO),
			float(st.get("speed_ms", 0.0)), float(st.get("altitude_m", 0.0)),
			float(st.get("ias_kmh", 0.0)), -b.z.normalized(), b.y.normalized(), b.x.normalized(),
			st.get("on_ground", "?"), cam_info])
	if frame >= 900:
		quit(0)
		return true
	return false

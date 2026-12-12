extends SceneTree
## Verifier takeoff probe (#43.1): run Main 900 physics frames, sample the
## player root basis/speed/altitude every 60 frames. Zero pilot input.

func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var packed: PackedScene = load("res://scenes/main/Main.tscn") as PackedScene
	if packed == null:
		print("TAKEOFF_PROBE FAIL cannot load Main")
		quit(1)
		return
	var main: Node = packed.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var player: Node3D = main.get_node_or_null("Player") as Node3D
	if player == null:
		print("TAKEOFF_PROBE FAIL no Player")
		quit(1)
		return
	var start_pos: Vector3 = player.global_position
	var lifted := false
	for f in 1800:
		await physics_frame
		if f % 120 == 0 or f == 1799:
			var b := player.global_transform.basis
			var up := b.y.normalized()
			var fwd := (-b.z).normalized()
			var bank_deg := rad_to_deg(asin(clampf(up.x, -1.0, 1.0)))
			var pitch_deg := rad_to_deg(asin(clampf(fwd.y, -1.0, 1.0)))
			var right := b.x.normalized()
			var true_bank := rad_to_deg(asin(clampf(right.y, -1.0, 1.0)))
			var speed := -1.0
			var alt := -1.0
			if player.has_method("get_state"):
				var s: Dictionary = player.call("get_state")
				speed = float(s.get("speed_ms", -1.0))
				alt = float(s.get("altitude_m", -1.0))
			var dist := Vector2(player.global_position.x - start_pos.x, player.global_position.z - start_pos.z).length()
			print("F%d speed=%.1f alt=%.2f dist=%.0f bank=%.2f pitch=%.2f true_bank=%.2f up=(%.2f,%.2f,%.2f) right=(%.2f,%.2f,%.2f) fwd_y=%.3f" % [f, speed, alt, dist, bank_deg, pitch_deg, true_bank, up.x, up.y, up.z, right.x, right.y, right.z, fwd.y])
		if not lifted and player.global_position.y > 3.0:
			lifted = true
			print("LIFTOFF frame=", f, " pos=", player.global_position)
	print("TAKEOFF_PROBE DONE lifted=", lifted)
	quit(0)

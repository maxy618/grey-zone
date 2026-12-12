extends SceneTree
## Verifier screenshot probe: run Main, let player accelerate, snap viewport
## from the chase camera. Headless may produce no image — then report honestly.

func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var packed: PackedScene = load("res://scenes/main/Main.tscn") as PackedScene
	if packed == null:
		print("SHOT FAIL cannot load Main")
		quit(1)
		return
	root.add_child(packed.instantiate())
	await process_frame
	await process_frame
	# ~3 s of physics so the player is moving on the runway.
	for i in 180:
		await physics_frame
	await process_frame
	var img: Image = root.get_texture().get_image()
	if img == null or img.is_empty():
		print("SHOT FAIL empty image (headless no rendering)")
		quit(2)
		return
	var err := img.save_png("res://qa/verifier/main_chase.png")
	print("SHOT saved err=", err, " size=", img.get_size())
	quit(0)

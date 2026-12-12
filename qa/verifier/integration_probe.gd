extends SceneTree
## Verifier integration probe: loads Main.tscn, simulates ~600 physics frames
## (10 s at 60 Hz), prints wiring + state numbers, then quits.

func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var packed: PackedScene = load("res://scenes/main/Main.tscn") as PackedScene
	if packed == null:
		print("INTEGRATION FAIL cannot load Main.tscn")
		quit(1)
		return
	var main: Node = packed.instantiate()
	root.add_child(main)
	# Let _ready run.
	await process_frame
	await process_frame

	var player: Node = main.get_node_or_null("Player")
	var t1: Node = main.get_node_or_null("Target1")
	var t2: Node = main.get_node_or_null("Target2")
	var router: Node = main.get_node_or_null("InputRouter")
	var cam: Node = main.get_node_or_null("ChaseCamera")
	var hud: Node = main.get_node_or_null("HUD")
	var instr: Node = main.get_node_or_null("MouseAimInstructor")

	print("WIRING player=", player != null, " t1=", t1 != null, " t2=", t2 != null)
	print("WIRING router=", router != null, " cam=", cam != null, " hud=", hud != null, " instr=", instr != null)
	if player != null:
		print("WIRING player.command=", player.get("command") != null)
		print("WIRING player.WeaponSystem(direct)=", player.get_node_or_null("WeaponSystem") != null)
		print("WIRING player.WeaponSystem(find)=", player.find_child("WeaponSystem", true, false) != null)
		print("WIRING player.DamageModel(direct)=", player.get_node_or_null("DamageModel") != null)
		print("WIRING player.DamageModel(find)=", player.find_child("DamageModel", true, false) != null)
		print("WIRING player.LeadIndicator=", player.find_child("LeadIndicator", true, false) != null)
		var ws: Node = player.find_child("WeaponSystem", true, false)
		if ws != null:
			print("WIRING ws.ammo=", ws.get("ammo_remaining"), " pool=", (ws.get("_pool") as Array).size() if ws.get("_pool") is Array else -1)
		var dm: Node = player.find_child("DamageModel", true, false)
		if dm != null:
			print("WIRING dm.engine_mult=", dm.call("engine_power_mult") if dm.has_method("engine_power_mult") else "no-method")
	if cam != null:
		print("WIRING cam.target_is_player=", cam.get("target") == player)
	if hud != null:
		print("WIRING hud.aircraft_is_player=", hud.get("aircraft") == player)
		print("WIRING hud.aim_instructor=", hud.get("aim_instructor") != null)
		print("WIRING hud.lead_indicator=", hud.get("lead_indicator") != null)
		print("WIRING hud.camera_3d=", hud.get("camera_3d") != null)
	if router != null and player != null:
		print("WIRING router.aircraft_is_player=", router.get("aircraft") == player)

	var targets_now: Array = get_nodes_in_group("targets")
	print("TARGETS_GROUP count=", targets_now.size())

	# Simulate ~600 physics frames (10 s).
	for i in 600:
		await physics_frame

	_report("PLAYER_T10", player)
	_report("TARGET1_T10", t1)
	_report("TARGET2_T10", t2)
	var targets_after: Array = get_nodes_in_group("targets")
	print("TARGETS_GROUP_T10 count=", targets_after.size())
	# HUD ammo/fuel paths (#43 p.3 / #61): read label texts after frames ran.
	if hud != null:
		var ammo_label: Node = hud.get_node_or_null("%AmmoLabel")
		if ammo_label != null:
			print("HUD_AMMO text=", ammo_label.get("text"))
		var fuel_label: Node = hud.get_node_or_null("%FuelLabel")
		if fuel_label != null:
			print("HUD_FUEL text=", fuel_label.get("text"))
	print("INTEGRATION DONE")
	quit(0)


func _report(tag: String, plane: Node) -> void:
	if plane == null:
		print(tag, " MISSING")
		return
	var pos := Vector3.ZERO
	if plane is Node3D:
		pos = (plane as Node3D).global_position
	var speed := -1.0
	var alt := -1.0
	if plane.has_method("get_state"):
		var s: Dictionary = plane.call("get_state")
		speed = float(s.get("speed_ms", -1.0))
		alt = float(s.get("altitude_m", -1.0))
	print(tag, " pos=(", snappedf(pos.x, 0.1), ",", snappedf(pos.y, 0.1), ",", snappedf(pos.z, 0.1), ") speed_ms=", snappedf(speed, 0.1), " alt_m=", snappedf(alt, 0.1))

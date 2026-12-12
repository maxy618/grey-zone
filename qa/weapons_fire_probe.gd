extends SceneTree
## Живая проба стрельбы weapons (задача координатора #61):
## игрок в воздухе за целью из группы "targets", очередь из WeaponSystem,
## подсчёт событий DamageModel.damaged по компонентам + скрин трасс/маркера.
## Запуск: Godot --headless --path . -s qa/weapons_fire_probe.gd  (без рендера — только цифры)
##         Godot --path . -s qa/weapons_fire_probe.gd -- --shot  (с рендером + скрин)
## Сцена собирается кодом из Aircraft.tscn (чужие файлы не трогаются).

const AIRCRAFT_SCENE := "res://scenes/aircraft/Aircraft.tscn"
const SHOT_PATH := "res://qa/weapons/fire_probe.png"
const RANGE_M := 220.0 # дистанция очереди (конвергенция 300 м, маркер до 2500 м)
const BURST_S := 2.0
const SETTLE_FRAMES := 90

var _player: Node3D = null
var _target: Node3D = null
var _weapon: Node = null
var _damage: Node = null
var _lead: Node = null
var _player_cmd: FlightCommand = null
var _target_cmd: FlightCommand = null
var _hits_total := 0
var _hits_by_component: Dictionary = {}
var _first_hit_frame := -1
var _frame := 0
var _fire_started := false
var _shot_taken := false
var _want_shot := false
var _camera: Camera3D = null


func _init() -> void:
	_want_shot = "--shot" in OS.get_cmdline_user_args()
	_run.call_deferred()


func _run() -> void:
	var packed: PackedScene = load(AIRCRAFT_SCENE) as PackedScene
	if packed == null:
		print("FIRE_PROBE FAIL cannot load ", AIRCRAFT_SCENE)
		quit(1)
		return

	# Цель: 220 м впереди игрока, тот же курс (−Z), скорость 60 м/с.
	# FlightModel в _ready сбрасывает состояние в (0,0,0) — позиции задаём
	# reset_state ПОСЛЕ первых кадров, не трансформом узла.
	_player = packed.instantiate() as Node3D
	_player.name = "ProbePlayer"
	root.add_child(_player)

	_target = packed.instantiate() as Node3D
	_target.name = "ProbeTarget"
	root.add_child(_target)
	_target.add_to_group("targets")

	await physics_frame
	await physics_frame

	_player_cmd = FlightCommand.new()
	_player_cmd.throttle = 0.85
	_player_cmd.flaps = 0
	_player_cmd.gear_down = false
	_player.set("command", _player_cmd)

	_target_cmd = FlightCommand.new()
	_target_cmd.throttle = 0.7
	_target_cmd.flaps = 0
	_target_cmd.gear_down = false
	_target.set("command", _target_cmd)

	_seed_plane(_player, Vector3(0, 600, 0), Vector3(0, 0, -55.0))
	_seed_plane(_target, Vector3(0, 600, -RANGE_M), Vector3(0, 0, -60.0))

	_weapon = _player.find_child("WeaponSystem", true, false)
	_damage = _target.find_child("DamageModel", true, false)
	_lead = _player.find_child("LeadIndicator", true, false)
	if _weapon == null or _damage == null:
		print("FIRE_PROBE FAIL nodes missing weapon=", _weapon, " damage=", _damage)
		quit(1)
		return
	_damage.connect("damaged", _on_damaged)
	if _damage.has_signal("component_destroyed"):
		_damage.connect("component_destroyed", _on_component_destroyed)

	print("FIRE_PROBE start range=", RANGE_M, " player_pos=", _player.global_position,
		" target_pos=", _target.global_position)
	if _lead != null and _lead.has_method("get_lead_point"):
		var lp: Variant = _lead.call("get_lead_point", _target)
		print("FIRE_PROBE lead_point=", lp, " valid=", lp is Vector3 and (lp as Vector3).is_finite())

	_setup_camera()

	# --- полёт бок о бок 30 кадров (стабилизация), затем очередь ---
	for i in 30:
		_step_frame()
		await physics_frame

	_fire_started = true
	if _weapon.has_method("set_firing"):
		_weapon.call("set_firing", true)
	_player_cmd.fire = true
	print("FIRE_PROBE firing started frame=", _frame)

	var burst_frames := int(BURST_S * 60.0)
	for i in burst_frames:
		_step_frame()
		await physics_frame
		if _want_shot and not _shot_taken and i == int(burst_frames * 0.6):
			# Камера следует за игроком каждый кадр до снимка.
			_follow_cam()
			await _take_shot()

	if _weapon.has_method("set_firing"):
		_weapon.call("set_firing", false)
	_player_cmd.fire = false
	print("FIRE_PROBE firing stopped frame=", _frame, " ammo_left=", _weapon.call("get_ammo_remaining"))

	# --- долёт пуль (пуля на 220 м летит ~0.3 с) ---
	for i in SETTLE_FRAMES:
		_step_frame()
		await physics_frame

	var ammo_left := 0
	if _weapon.has_method("get_ammo_remaining"):
		ammo_left = int(_weapon.call("get_ammo_remaining"))
	print("FIRE_PROBE RESULT hits=", _hits_total, " by_component=", _hits_by_component,
		" ammo_used=", 3100 - ammo_left, " ammo_left=", ammo_left,
		" first_hit_frame=", _first_hit_frame)
	if _damage.has_method("health_fraction"):
		for comp in ["engine", "wing_l", "wing_r", "tail", "elevator", "rudder", "aileron_l", "aileron_r", "gear", "pilot"]:
			print("FIRE_PROBE health ", comp, "=", snappedf(float(_damage.call("health_fraction", comp)), 0.001))
	if _want_shot and not _shot_taken:
		await _take_shot()
	quit(0)


func _step_frame() -> void:
	_frame += 1
	# Шаг физики вручную: контроллеры с auto_step выключены пробой.
	if _player != null and _player.has_method("step_physics"):
		_player.call("step_physics", 1.0 / 60.0)
	if _target != null and _target.has_method("step_physics"):
		_target.call("step_physics", 1.0 / 60.0)


func _seed_plane(plane: Node3D, pos: Vector3, vel: Vector3) -> void:
	if plane.has_method("set"):
		plane.set("auto_step_in_physics", false)
	var model: Node = plane.get_node_or_null("FlightModel")
	if model != null and model.has_method("reset_state"):
		model.call("reset_state", pos, Basis.IDENTITY, vel)
	plane.global_transform = Transform3D(Basis.IDENTITY, pos)


func _on_damaged(component: String, amount: float) -> void:
	_hits_total += 1
	_hits_by_component[component] = int(_hits_by_component.get(component, 0)) + 1
	if _first_hit_frame < 0:
		_first_hit_frame = _frame
	print("FIRE_PROBE HIT frame=", _frame, " component=", component, " damage=", amount)


func _on_component_destroyed(component: String) -> void:
	print("FIRE_PROBE DESTROYED frame=", _frame, " component=", component)


func _setup_camera() -> void:
	# Свет и окружение — иначе кадр серый (в Main их даёт сцена).
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.7, 0.74)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.72)
	env.ambient_light_energy = 0.9
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.96, -0.52, 0)
	sun.light_energy = 1.2
	root.add_child(sun)
	_camera = Camera3D.new()
	_camera.name = "ProbeCamera"
	root.add_child(_camera)
	_camera.current = true
	_camera.fov = 55.0
	# Камера вплотную за игроком: трассы от дул к цели видны в кадре.
	var anchor := _player.global_position
	_camera.global_position = anchor + Vector3(1.8, 1.4, 7.0)
	_camera.look_at(_target.global_position, Vector3.UP)


func _follow_cam() -> void:
	if _camera != null and _player != null and _target != null:
		_camera.global_position = _player.global_position + Vector3(1.8, 1.4, 7.0)
		_camera.look_at(_target.global_position, Vector3.UP)


func _take_shot() -> void:
	_shot_taken = true
	# Кадр рендерится в следующем process-кадре.
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	if img == null or img.is_empty():
		print("FIRE_PROBE SHOT FAIL empty image")
		return
	var dir := ProjectSettings.globalize_path("res://qa/weapons")
	DirAccess.make_dir_recursive_absolute(dir)
	var err := img.save_png(ProjectSettings.globalize_path(SHOT_PATH))
	print("FIRE_PROBE SHOT saved=", SHOT_PATH, " err=", err)

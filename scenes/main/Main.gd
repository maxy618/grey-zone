extends Node3D
## Сборка главной сцены: карта + самолёт игрока на полосе + 2 цели в воздухе.
## Рестарт по R. Ссылки на камеру/HUD/инструктор/роутер — export-заглушки:
## узлы воркеров input/hud/weapons подключаются duck-typing'ом в _ready,
## когда появятся (ChaseCamera — пока просто Camera3D-плейсхолдер в сцене).

@export var player: Node3D
@export var chase_camera: Node3D
@export var hud: Node
@export var input_router: Node
@export var aim_instructor: Node

var _player_cmd: FlightCommand
var _start_throttle := 0.85 # стартовая тяга на полосе (двигатель запущен)
var _wired := false
var _state_inited := false
var _gear_touched := false # игрок нажал G — дальше шасси ведёт роутер
var _flaps_touched := false # игрок нажал F — дальше закрылки ведёт роутер
var _instructor_synced := false


func _ready() -> void:
	_player_cmd = FlightCommand.new()
	_wire_hud()
	_set_initial_player_command()
	_init_player_state()


func _physics_process(delta: float) -> void:
	_ensure_initialized()
	# Команда игрока каждый физический кадр — через InputRouter (если есть),
	# иначе стартовое значение с полосы (двигатель запущен, закрылки takeoff).
	# Роутер возвращает СВОЮ команду (throttle с колёсика, начально 0) —
	# стартовую тягу с полосы не затираем, пока игрок сам её не изменит:
	# берём максимум из стартовой и роутерной, рули/закрылки/шасси — роутерные.
	if input_router != null and input_router.has_method("get_player_command"):
		var cmd: Variant = input_router.call("get_player_command", delta)
		if cmd is FlightCommand and player != null:
			cmd.throttle = maxf(cmd.throttle, _start_throttle)
			# Роутер стартует с шасси убрано (gear_down=false) — на полосе
			# шасси выпущено; пока игрок сам не нажмёт G, держим выпущенным
			# (иначе наземная модель выключится и самолёт провалится в землю).
			if not _gear_touched:
				cmd.gear_down = true
			# Роутер стартует с combat (flaps=0) — на полосе закрылки takeoff;
			# держим takeoff, пока игрок сам не нажмёт F.
			if not _flaps_touched:
				cmd.flaps = 1
			player.set("command", cmd)
			_player_cmd = cmd
	if chase_camera != null and chase_camera.has_method("update_camera") and _player_cmd != null:
		chase_camera.call("update_camera", delta, _player_cmd.zoom, _player_cmd.free_look,
			_player_cmd.free_dx, _player_cmd.free_dy)


func _ensure_initialized() -> void:
	# _ready корня Main может ещё не выполниться к первому физическому кадру
	# (порядок дерева) — инициализируемся лениво здесь, один раз.
	if player == null:
		player = get_node_or_null("Player") as Node3D
	if chase_camera == null:
		chase_camera = get_node_or_null("ChaseCamera") as Node3D
	if hud == null:
		hud = get_node_or_null("HUD")
	if input_router == null:
		input_router = get_node_or_null("InputRouter")
	if aim_instructor == null:
		aim_instructor = get_node_or_null("MouseAimInstructor")
	if not _wired:
		_wired = true
		_wire_hud()
	if not _state_inited:
		_state_inited = true
		_set_initial_player_command()
		_init_player_state()
	if not _instructor_synced and aim_instructor != null and player != null and aim_instructor.has_method("sync_to_direction"):
		# Инструктор стартует с aim_dir=(0,0,-1); игрок на полосе смотрит +X —
		# без синхронизации первый кадр даёт насыщенное отклонение крена.
		var fwd := -player.global_transform.basis.z
		if fwd.length() > 0.01:
			aim_instructor.call("sync_to_direction", fwd.normalized(), false)
			_instructor_synced = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_G:
			_gear_touched = true
		if key.pressed and not key.echo and key.keycode == KEY_F:
			_flaps_touched = true
		if key.pressed and not key.echo and key.keycode == KEY_R:
			get_tree().reload_current_scene()


func _wire_hud() -> void:
	if player != null and chase_camera != null and chase_camera.has_method("set_target"):
		chase_camera.call("set_target", player)
	if player != null and input_router != null and input_router.has_method("set_aircraft"):
		input_router.call("set_aircraft", player)
	if hud == null:
		return
	if player != null:
		hud.set("aircraft", player)
	if chase_camera != null:
		hud.set("camera_3d", chase_camera)
	var instructor := aim_instructor
	if instructor == null:
		instructor = find_child("MouseAimInstructor", true, false)
	if instructor != null:
		hud.set("aim_instructor", instructor)
	var lead := _find_lead_indicator()
	if lead != null:
		hud.set("lead_indicator", lead)


func _find_lead_indicator() -> Node:
	if player == null:
		return null
	var found := player.find_child("LeadIndicator", true, false)
	if found != null:
		return found
	return find_child("LeadIndicator", true, false)


func _set_initial_player_command() -> void:
	# Игрок на полосе: двигатель запущен, шасси выпущено, закрылки takeoff.
	# Дальше каждый кадр команду игрока ведёт InputRouter (воркер input).
	if player == null:
		return
	_player_cmd.throttle = 0.85
	_player_cmd.wep = false
	_player_cmd.flaps = 1 # takeoff
	_player_cmd.gear_down = true
	_player_cmd.pitch = 0.0
	_player_cmd.roll = 0.0
	_player_cmd.yaw = 0.0
	_player_cmd.fire = false
	player.set("command", _player_cmd)


func _init_player_state() -> void:
	# FlightModel стартует с _pos=(0,0,0) и нулевой скорости, если его не
	# инициализировать из трансформа сцены: переносим игрока на полосу,
	# иначе он «телепортируется» в начало координат на первом кадре.
	if player == null:
		return
	var model: Node = player.get_node_or_null("FlightModel")
	if model == null or not model.has_method("reset_state"):
		return
	model.call("reset_state", player.global_position,
		player.global_transform.basis, Vector3.ZERO)

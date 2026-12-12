class_name KeyboardMouseSource
extends InputSource
## Клавиатура + мышь игрока.
##
## WASD-приоритет: пока зажата клавиша (W/S тангаж, A/D крен, Q/E рысканье),
## pitch/roll/yaw идут от клавиатуры, мышь в это время НЕ вмешивается
## (прицел заморожен). После отпускания управление плавно возвращается
## к мышиному прицелу без рывков: прицел сглаженно догоняет фактическое
## направление (sync_to_direction), рули от прицела нарастают по мере догонки.
##
## Прочее: колёсико — throttle 0..1; Shift (удерживание) — WEP; ЛКМ — fire;
## ПКМ — zoom; C (удерживание) — free_look (дельты мыши в free_dx/free_dy,
## прицел заморожен, полёт не меняется); F — цикл закрылков (combat -> takeoff
## -> landing -> combat); G — шасси (toggle). PointerLock при клике по окну
## игры, Esc отпускает (стандартное поведение Godot).

## Скорость нарастания клавиатурных рулей к единице, 1/с (плавный отклик).
@export var keyboard_ramp_rate: float = 8.0
## Шаг колёсика на одно деление (bird: FOV ±4 на деление; здесь throttle).
@export var wheel_step: float = 0.05
## Начальная тяга.
@export var initial_throttle: float = 0.0

var instructor: MouseAimInstructor

var _throttle: float = 0.0
var _flaps: int = 0
var _gear_down: bool = false
var _kb_pitch: float = 0.0
var _kb_roll: float = 0.0
var _kb_yaw: float = 0.0
var _keyboard_active: bool = false
var _was_keyboard_active: bool = false
var _aircraft_forward: Vector3 = Vector3(0, 0, -1)
var _aircraft_up: Vector3 = Vector3.UP
var _pending_sync: bool = false
var _mouse_delta_accum: Vector2 = Vector2.ZERO
var _free_delta_accum: Vector2 = Vector2.ZERO
var _zoom_scale: float = 1.0


func _ready() -> void:
	_throttle = clampf(initial_throttle, 0.0, 1.0)
	if instructor == null:
		instructor = MouseAimInstructor.new()
		add_child(instructor)


func reset_source() -> void:
	super.reset_source()
	_throttle = clampf(initial_throttle, 0.0, 1.0)
	_flaps = 0
	_gear_down = false
	_kb_pitch = 0.0
	_kb_roll = 0.0
	_kb_yaw = 0.0
	_keyboard_active = false
	_was_keyboard_active = false
	_pending_sync = false
	_mouse_delta_accum = Vector2.ZERO
	_free_delta_accum = Vector2.ZERO
	if instructor != null:
		instructor.sync_to_direction(_aircraft_forward, false)


func set_aircraft_state(forward: Vector3, up: Vector3) -> void:
	if forward.length_squared() > 1e-8:
		_aircraft_forward = forward.normalized()
	if up.length_squared() > 1e-8:
		_aircraft_up = up.normalized()


func set_zoom_scale(scale: float) -> void:
	_zoom_scale = clampf(scale, 0.12, 1.0)
	if instructor != null:
		instructor.set_zoom_scale(_zoom_scale)


func is_keyboard_override() -> bool:
	return _keyboard_active


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			# Клик по окну игры — PointerLock; Esc отпускает (Godot сам).
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_throttle = clampf(_throttle + wheel_step, 0.0, 1.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_throttle = clampf(_throttle - wheel_step, 0.0, 1.0)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if Input.is_key_pressed(KEY_C):
			_free_delta_accum += mm.relative
		else:
			_mouse_delta_accum += mm.relative
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			match k.keycode:
				KEY_F:
					_flaps = (_flaps + 1) % 3
				KEY_G:
					_gear_down = not _gear_down


func get_command(dt: float) -> FlightCommand:
	_command.reset()
	var cmd := _command

	# --- Клавиатура: цели рулей ---
	var target_pitch := 0.0
	var target_roll := 0.0
	var target_yaw := 0.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		target_pitch = 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		target_pitch = -1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		target_roll = -1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		target_roll = 1.0
	if Input.is_key_pressed(KEY_Q):
		target_yaw = -1.0
	if Input.is_key_pressed(KEY_E):
		target_yaw = 1.0

	_keyboard_active = target_pitch != 0.0 or target_roll != 0.0 or target_yaw != 0.0

	# Плавный рамп клавиатурных рулей к цели (без рывков на нажатие/отпускание).
	var ramp := 1.0 - exp(-keyboard_ramp_rate * maxf(dt, 0.0))
	_kb_pitch = lerpf(_kb_pitch, target_pitch, ramp)
	_kb_roll = lerpf(_kb_roll, target_roll, ramp)
	_kb_yaw = lerpf(_kb_yaw, target_yaw, ramp)
	if absf(_kb_pitch) < 0.001:
		_kb_pitch = 0.0
	if absf(_kb_roll) < 0.001:
		_kb_roll = 0.0
	if absf(_kb_yaw) < 0.001:
		_kb_yaw = 0.0

	# --- Free-look: прицел заморожен, дельты мыши уходят в команду ---
	var free_look_now := Input.is_key_pressed(KEY_C)
	cmd.free_look = free_look_now
	if free_look_now:
		cmd.free_dx = _free_delta_accum.x
		cmd.free_dy = _free_delta_accum.y
		_free_delta_accum = Vector2.ZERO
		_mouse_delta_accum = Vector2.ZERO
	else:
		_free_delta_accum = Vector2.ZERO

	# --- Инструктор: шаг прицела (мышь не вмешивается при WASD/free-look) ---
	if instructor != null:
		if not _keyboard_active and not free_look_now:
			instructor.update_aim(_mouse_delta_accum, dt)
		_mouse_delta_accum = Vector2.ZERO
		instructor.step(dt)

	# --- Переход WASD -> мышь: плавная догонялка прицела к носу ---
	if _was_keyboard_active and not _keyboard_active and instructor != null:
		_pending_sync = true
	if _pending_sync and instructor != null:
		instructor.sync_to_direction(_aircraft_forward, true)
		_pending_sync = false
	_was_keyboard_active = _keyboard_active

	# --- Рули ---
	if _keyboard_active:
		cmd.pitch = _kb_pitch
		cmd.roll = _kb_roll
		cmd.yaw = _kb_yaw
	elif instructor != null:
		var defl := instructor.get_deflection(_aircraft_forward, _aircraft_up)
		cmd.pitch = defl.y
		cmd.roll = defl.x
		cmd.yaw = defl.x * 0.5

	cmd.throttle = _throttle
	cmd.wep = Input.is_physical_key_pressed(KEY_SHIFT)
	cmd.flaps = _flaps
	cmd.gear_down = _gear_down
	cmd.fire = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	cmd.zoom = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	cmd.clamp_values()
	return cmd

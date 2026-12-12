class_name TouchSource
extends InputSource
## Сенсорное управление (мобильная landscape). Реализовано поверх InputEventScreenTouch/Drag:
## - левая половина экрана — виртуальный стик: pitch/roll через MouseAimInstructor
##   (стик двигает кружок-прицел, самолёт догоняет с инерцией — как мышь в WT);
## - правая половина — кнопки: огонь, WEP, закрылки (цикл), шасси (toggle),
##   free-look (удерживание: свайп крутит камеру, прицел заморожен), зум;
## - ползунок тяги: вертикальный свайп по правой кромке или кнопки THR+/THR−.
## Только при touch-устройствах: на десктопе источник неактивен и не мешает
## (мышь/клавиатура остаются у KeyboardMouseSource). Активация — автоматически
## при первом сенсорном касании или принудительно set_touch_enabled(true).

## Радиус виртуального стика, px: отклонение на этот радиус = полное отклонение прицела.
@export var stick_radius_px: float = 120.0
## Мёртвая зона стика (доля радиуса).
@export var stick_dead_zone: float = 0.10
## Шаг кнопок тяги за нажатие.
@export var throttle_step: float = 0.1
## Начальная тяга.
@export var initial_throttle: float = 0.0

var instructor: MouseAimInstructor

var _enabled: bool = false
var _throttle: float = 0.0
var _flaps: int = 0
var _gear_down: bool = false
var _aircraft_forward: Vector3 = Vector3(0, 0, -1)
var _aircraft_up: Vector3 = Vector3.UP
var _zoom_scale: float = 1.0

# Состояние касаний: index -> позиция.
var _touches: Dictionary = {}
# Стик: индекс касания и точка начала.
var _stick_index: int = -1
var _stick_origin: Vector2 = Vector2.ZERO
var _stick_value: Vector2 = Vector2.ZERO
# Free-look свайп: индекс касания и последняя позиция.
var _free_index: int = -1
var _free_last: Vector2 = Vector2.ZERO
var _free_delta_accum: Vector2 = Vector2.ZERO
# Кнопки: индекс -> имя действия.
var _button_touches: Dictionary = {}
var _btn_fire: bool = false
var _btn_wep: bool = false
var _btn_zoom: bool = false
var _btn_free_look: bool = false

# Зоны кнопок в долях экрана (landscape): правый край — колонка кнопок.
const BTN_FIRE := Rect2(0.86, 0.62, 0.12, 0.20)
const BTN_WEP := Rect2(0.86, 0.40, 0.12, 0.18)
const BTN_FLAPS := Rect2(0.86, 0.20, 0.12, 0.16)
const BTN_GEAR := Rect2(0.86, 0.04, 0.12, 0.14)
const BTN_LOOK := Rect2(0.72, 0.04, 0.12, 0.14)
const BTN_ZOOM := Rect2(0.72, 0.20, 0.12, 0.16)
const BTN_THR_UP := Rect2(0.72, 0.62, 0.12, 0.10)
const BTN_THR_DN := Rect2(0.72, 0.74, 0.12, 0.10)


func _ready() -> void:
	_throttle = clampf(initial_throttle, 0.0, 1.0)
	if instructor == null:
		instructor = MouseAimInstructor.new()
		add_child(instructor)
	# На устройствах без касаний источник спит; первое касание включит его.
	_enabled = DisplayServer.is_touchscreen_available()


## Включить/выключить сенсорный источник явно.
func set_touch_enabled(on: bool) -> void:
	_enabled = on
	if not on:
		_reset_touches()


## Активен ли сенсорный ввод.
func is_touch_enabled() -> bool:
	return _enabled


func reset_source() -> void:
	super.reset_source()
	_throttle = clampf(initial_throttle, 0.0, 1.0)
	_flaps = 0
	_gear_down = false
	_reset_touches()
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


func _reset_touches() -> void:
	_touches.clear()
	_button_touches.clear()
	_stick_index = -1
	_free_index = -1
	_stick_value = Vector2.ZERO
	_free_delta_accum = Vector2.ZERO
	_btn_fire = false
	_btn_wep = false
	_btn_zoom = false
	_btn_free_look = false


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if not _enabled:
			# Первое касание на устройстве с тачем включает источник.
			_enabled = true
		if t.pressed:
			_touches[t.index] = t.position
			_on_touch_begin(t.index, t.position)
		else:
			_touches.erase(t.index)
			_on_touch_end(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if not _enabled:
			return
		_touches[d.index] = d.position
		if d.index == _stick_index:
			_update_stick(d.position)
		elif d.index == _free_index:
			_free_delta_accum += d.relative
			_free_last = d.position


func _on_touch_begin(index: int, pos: Vector2) -> void:
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	var rel := Vector2(pos.x / vp.x, pos.y / vp.y)
	# Кнопки справа (приоритет над free-look свайпом).
	var action := _button_at(rel)
	if action != "":
		_button_touches[index] = action
		_apply_button(action, true)
		return
	# Левая половина — виртуальный стик.
	if rel.x < 0.5 and _stick_index == -1:
		_stick_index = index
		_stick_origin = pos
		_stick_value = Vector2.ZERO
		return
	# Правая половина вне кнопок — свайп free-look.
	if _free_index == -1:
		_free_index = index
		_free_last = pos
		_btn_free_look = true


func _on_touch_end(index: int) -> void:
	if _button_touches.has(index):
		var action: String = _button_touches[index]
		_button_touches.erase(index)
		_apply_button(action, false)
	if index == _stick_index:
		_stick_index = -1
		_stick_value = Vector2.ZERO
	if index == _free_index:
		_free_index = -1
		_btn_free_look = false


func _button_at(rel: Vector2) -> String:
	if BTN_FIRE.has_point(rel):
		return "fire"
	if BTN_WEP.has_point(rel):
		return "wep"
	if BTN_FLAPS.has_point(rel):
		return "flaps"
	if BTN_GEAR.has_point(rel):
		return "gear"
	if BTN_LOOK.has_point(rel):
		return "look"
	if BTN_ZOOM.has_point(rel):
		return "zoom"
	if BTN_THR_UP.has_point(rel):
		return "thr_up"
	if BTN_THR_DN.has_point(rel):
		return "thr_dn"
	return ""


func _apply_button(action: String, pressed: bool) -> void:
	match action:
		"fire":
			_btn_fire = pressed
		"wep":
			_btn_wep = pressed
		"zoom":
			_btn_zoom = pressed
		"look":
			_btn_free_look = pressed
		"flaps":
			if pressed:
				_flaps = (_flaps + 1) % 3
		"gear":
			if pressed:
				_gear_down = not _gear_down
		"thr_up":
			if pressed:
				_throttle = clampf(_throttle + throttle_step, 0.0, 1.0)
		"thr_dn":
			if pressed:
				_throttle = clampf(_throttle - throttle_step, 0.0, 1.0)


func _update_stick(pos: Vector2) -> void:
	var offset := pos - _stick_origin
	var len := offset.length()
	if len > stick_radius_px and len > 1e-4:
		offset = offset / len * stick_radius_px
		len = stick_radius_px
	var v := offset / maxf(stick_radius_px, 1.0)
	var vlen := v.length()
	if vlen <= stick_dead_zone or vlen < 1e-6:
		_stick_value = Vector2.ZERO
	else:
		var f := clampf((vlen - stick_dead_zone) / (1.0 - stick_dead_zone), 0.0, 1.0)
		_stick_value = v / vlen * f


func get_command(dt: float) -> FlightCommand:
	_command.reset()
	var cmd := _command
	if not _enabled:
		return cmd

	# Стик двигает прицел инструктора (как мышь): дельта стика -> углы.
	# Раньше стик был в нуле — теперь прицел плавно уходит за стик.
	if instructor != null:
		if not _btn_free_look and _free_index == -1:
			# Стик: отклонение -> скорость вращения прицела, рад/с на полное отклонение.
			var stick_ang_vel := 1.6
			var yaw_d := _stick_value.x * stick_ang_vel * dt
			var pitch_d := -_stick_value.y * stick_ang_vel * dt
			if absf(yaw_d) > 1e-6 or absf(pitch_d) > 1e-6:
				instructor.rotate_aim(yaw_d, pitch_d)
		instructor.step(dt)

	cmd.free_look = _btn_free_look or _free_index != -1
	if cmd.free_look:
		cmd.free_dx = _free_delta_accum.x
		cmd.free_dy = _free_delta_accum.y
		_free_delta_accum = Vector2.ZERO

	if instructor != null and not cmd.free_look:
		var defl := instructor.get_deflection(_aircraft_forward, _aircraft_up)
		cmd.pitch = defl.y
		cmd.roll = defl.x
		cmd.yaw = defl.x * 0.5
	else:
		cmd.pitch = 0.0
		cmd.roll = 0.0
		cmd.yaw = 0.0

	cmd.throttle = _throttle
	cmd.wep = _btn_wep
	cmd.flaps = _flaps
	cmd.gear_down = _gear_down
	cmd.fire = _btn_fire
	cmd.zoom = _btn_zoom
	cmd.clamp_values()
	return cmd

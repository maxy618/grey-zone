class_name TouchSource
extends InputSource
## Заглушка-интерфейс для будущего сенсорного ввода (мобильная landscape).
## Сейчас: виртуальный стик слева (тангаж/крен), кнопки справа
## (огонь, WEP, зум, free-look), ползунок тяги. Реализация — позже;
## интерфейс и поля состояния зафиксированы здесь, чтобы HUD/роутер
## не менялись при появлении сенсорного управления.
##
## Ожидаемый контракт (когда будет реализован):
## - левый виртуальный стик: pitch/roll в [-1,1] с мёртвой зоной;
## - правый стик или свайп: yaw / free-look;
## - кнопки: fire, wep (toggle/hold), zoom (pinch или кнопка), flaps, gear;
## - ползунок: throttle 0..1.

## Состояние виртуального стика (заполняется сенсорным слоем позже).
var stick_left: Vector2 = Vector2.ZERO
var stick_right: Vector2 = Vector2.ZERO
## Кнопки (заполняются сенсорным слоем позже).
var btn_fire: bool = false
var btn_wep: bool = false
var btn_zoom: bool = false
var btn_free_look: bool = false
## Ползунок тяги (заполняется сенсорным слоем позже).
var throttle_slider: float = 0.0


func reset_source() -> void:
	super.reset_source()
	stick_left = Vector2.ZERO
	stick_right = Vector2.ZERO
	btn_fire = false
	btn_wep = false
	btn_zoom = false
	btn_free_look = false
	throttle_slider = 0.0


func get_command(_dt: float) -> FlightCommand:
	# Заглушка: пока сенсорный слой не реализован, команда пустая,
	# но поля пробрасываются, чтобы интерфейс был рабочим.
	_command.reset()
	_command.pitch = clampf(stick_left.y, -1.0, 1.0)
	_command.roll = clampf(stick_left.x, -1.0, 1.0)
	_command.yaw = clampf(stick_right.x, -1.0, 1.0)
	_command.throttle = clampf(throttle_slider, 0.0, 1.0)
	_command.wep = btn_wep
	_command.fire = btn_fire
	_command.zoom = btn_zoom
	_command.free_look = btn_free_look
	_command.free_dx = stick_right.x
	_command.free_dy = stick_right.y
	_command.clamp_values()
	return _command

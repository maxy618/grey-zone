class_name InputSource
extends Node
## Базовый источник FlightCommand. Игрок — KeyboardMouseSource, будущий сенсорный — TouchSource.
## ИИ источником не является: он задаёт свой FlightCommand напрямую, роутер его не трогает.

var _command: FlightCommand = FlightCommand.new()


## Собрать команду на кадр. Реализации переиспользуют _command (reset в начале кадра).
func get_command(_dt: float) -> FlightCommand:
	_command.reset()
	return _command


## Сброс постоянного состояния источника (тяга, закрылки, шасси, интеграторы).
func reset_source() -> void:
	_command.reset()


## Роутер каждый кадр передаёт направление носа и «верх» самолёта игрока.
func set_aircraft_state(_forward: Vector3, _up: Vector3) -> void:
	pass


## Масштаб чувствительности мыши от зума: clamp(fov / 86, 0.12, 1.0) как в bird.
func set_zoom_scale(_scale: float) -> void:
	pass


## Активен ли сейчас клавиатурный оверрайд (WASD/QE) вместо мышиного прицела.
func is_keyboard_override() -> bool:
	return false

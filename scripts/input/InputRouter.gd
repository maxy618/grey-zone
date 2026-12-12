class_name InputRouter
extends Node
## Каждый кадр собирает FlightCommand из активного источника для игрока.
## ИИ задаёт свой command напрямую — роутер ИИ не трогает и не знает о нём.
##
## Использование (Main):
##   var router := InputRouter.new()
##   router.player_source = KeyboardMouseSource.new()  # или TouchSource
##   router.aircraft = player_aircraft  # узел с get_forward()/get_up() или Transform3D
##   var cmd := router.get_player_command(delta)  # каждый кадр
##
## Роутер также прокидывает в источник направление носа/«верх» самолёта
## и масштаб чувствительности от зума (по FOV активной камеры).

## Активный источник игрока (KeyboardMouseSource или TouchSource).
@export var player_source: InputSource
## Самолёт игрока: нужен для направления носа и «верха».
## Поддерживается: Node3D (global_transform), либо узел с методами
## get_forward()/get_up(), либо get_state() с ключами forward/up.
var aircraft: Node3D

var _command: FlightCommand = FlightCommand.new()
var _forward: Vector3 = Vector3(0, 0, -1)
var _up: Vector3 = Vector3.UP
var _zoom_scale: float = 1.0


func _ready() -> void:
	if player_source == null:
		player_source = KeyboardMouseSource.new()
		add_child(player_source)


## Задать источник игрока (KeyboardMouseSource / TouchSource).
func set_player_source(source: InputSource) -> void:
	player_source = source


## Задать самолёт игрока (для направления носа/«верха»).
func set_aircraft(node: Node3D) -> void:
	aircraft = node


## Текущее направление носа самолёта игрока.
func get_aircraft_forward() -> Vector3:
	return _forward


## Текущий «верх» самолёта игрока.
func get_aircraft_up() -> Vector3:
	return _up


## Команда игрока на кадр. Вызывать каждый кадр из _physics_process/_process.
func get_player_command(dt: float) -> FlightCommand:
	_refresh_aircraft_state()
	if player_source == null:
		_command.reset()
		return _command
	player_source.set_aircraft_state(_forward, _up)
	player_source.set_zoom_scale(_zoom_scale)
	var cmd := player_source.get_command(dt)
	_command.copy_from(cmd)
	return _command


## Пересчитать масштаб чувствительности от зума по FOV активной камеры.
func refresh_zoom_scale() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		_zoom_scale = clampf(cam.fov / 86.0, 0.12, 1.0)


func _refresh_aircraft_state() -> void:
	refresh_zoom_scale()
	if aircraft == null:
		return
	# Приоритет: методы get_forward()/get_up(), затем get_state(), затем трансформ.
	if aircraft.has_method("get_forward") and aircraft.has_method("get_up"):
		var f: Vector3 = aircraft.call("get_forward")
		var u: Vector3 = aircraft.call("get_up")
		if f.length_squared() > 1e-8:
			_forward = f.normalized()
		if u.length_squared() > 1e-8:
			_up = u.normalized()
		return
	if aircraft.has_method("get_state"):
		var state: Dictionary = aircraft.call("get_state")
		var fwd_v: Vector3 = state.get("forward", Vector3.ZERO)
		if fwd_v.length_squared() > 1e-8:
			_forward = fwd_v.normalized()
		var up_v: Vector3 = state.get("up", Vector3.ZERO)
		if up_v.length_squared() > 1e-8:
			_up = up_v.normalized()
		return
	var basis := aircraft.global_transform.basis
	var f2 := -basis.z
	if f2.length_squared() > 1e-8:
		_forward = f2.normalized()
	var u2 := basis.y
	if u2.length_squared() > 1e-8:
		_up = u2.normalized()

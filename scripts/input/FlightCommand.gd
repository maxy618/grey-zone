class_name FlightCommand
extends RefCounted
## Единая команда управления самолётом на один кадр.
## Заполняется источником ввода (игрок) или напрямую ИИ; читается полётной моделью.
## pitch/roll/yaw: [-1, 1] (pitch + = нос вверх, roll + = крен вправо, yaw + = вправо).
## throttle: [0, 1]. flaps: 0 = combat, 1 = takeoff, 2 = landing.

var pitch: float = 0.0
var roll: float = 0.0
var yaw: float = 0.0
var throttle: float = 0.0
var wep: bool = false
var flaps: int = 0
var gear_down: bool = false
var fire: bool = false
var zoom: bool = false
var free_look: bool = false
var free_dx: float = 0.0
var free_dy: float = 0.0


func reset() -> void:
	pitch = 0.0
	roll = 0.0
	yaw = 0.0
	throttle = 0.0
	wep = false
	flaps = 0
	gear_down = false
	fire = false
	zoom = false
	free_look = false
	free_dx = 0.0
	free_dy = 0.0


func clamp_values() -> void:
	pitch = clampf(pitch, -1.0, 1.0)
	roll = clampf(roll, -1.0, 1.0)
	yaw = clampf(yaw, -1.0, 1.0)
	throttle = clampf(throttle, 0.0, 1.0)
	flaps = clampi(flaps, 0, 2)


func copy_from(other: FlightCommand) -> void:
	if other == null:
		return
	pitch = other.pitch
	roll = other.roll
	yaw = other.yaw
	throttle = other.throttle
	wep = other.wep
	flaps = other.flaps
	gear_down = other.gear_down
	fire = other.fire
	zoom = other.zoom
	free_look = other.free_look
	free_dx = other.free_dx
	free_dy = other.free_dy


func duplicate_command() -> FlightCommand:
	var c := FlightCommand.new()
	c.copy_from(self)
	return c

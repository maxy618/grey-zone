class_name ChaseCamera
extends Camera3D
## Камера погони как в War Thunder: по умолчанию позади самолёта, следует
## за направлением и креном с инерцией и сглаживанием. Камера следует за
## самолётом, не наоборот: полётные команды от камеры не зависят.
##
## - ПКМ (zoom): камера приближается вперёд к самолёту (меньше дистанция,
##   уже FOV).
## - Free-look (C): орбита вокруг самолёта от дельт мыши; полёт не меняется.
## - Камера не уходит под землю: высота камеры ограничена снизу.

## Цель (самолёт игрока).
@export var target: Node3D
## Дистанция камеры позади самолёта, м.
@export var distance: float = 14.0
## Высота камеры над самолётом в локальной системе, м.
@export var height_offset: float = 3.0
## Дистанция при зуме, м.
@export var zoom_distance: float = 6.0
## FOV обычный / при зуме, градусы.
@export var fov_normal: float = 75.0
## FOV при зуме (ПКМ), градусы.
@export var fov_zoom: float = 50.0
## Скорость сглаживания позиции, 1/с.
@export var position_smooth: float = 8.0
## Скорость сглаживания ориентации (следование за креном), 1/с.
@export var rotation_smooth: float = 6.0
## Скорость приближения/отъезда камеры при зуме, 1/с.
@export var zoom_smooth: float = 10.0
## Чувствительность free-look, рад/пиксель.
@export var free_look_sensitivity: float = 0.0035
## Минимальная высота камеры над землёй (y=0), м.
@export var min_ground_height: float = 1.2
## Ограничение тангажа free-look, рад.
@export var free_pitch_limit: float = 1.35

var _current_distance: float = 14.0
var _current_fov: float = 75.0
var _free_yaw: float = 0.0
var _free_pitch: float = 0.0
var _smoothed_basis: Basis = Basis.IDENTITY
var _initialized: bool = false


func _ready() -> void:
	_current_distance = distance
	_current_fov = fov_normal
	fov = fov_normal
	if target != null:
		_snap_to_target()


## Задать цель (самолёт игрока).
func set_target(node: Node3D) -> void:
	target = node
	_initialized = false
	if target != null:
		_snap_to_target()


## Шаг камеры. Вызывать каждый кадр после движения самолёта:
##   chase.update_camera(delta, zoom, free_look, free_dx, free_dy)
## zoom/free_look/free_dx/free_dy — из FlightCommand игрока.
func update_camera(dt: float, zoom: bool, free_look: bool, free_dx: float, free_dy: float) -> void:
	if target == null:
		return
	if dt <= 0.0:
		dt = 0.016

	var t_basis := target.global_transform.basis
	var t_origin := target.global_transform.origin

	# --- Free-look: орбита вокруг самолёта, полёт не меняется ---
	if free_look:
		_free_yaw -= free_dx * free_look_sensitivity
		_free_pitch = clampf(_free_pitch - free_dy * free_look_sensitivity, -free_pitch_limit, free_pitch_limit)
	else:
		# Плавный возврат орбиты к задней позиции.
		var back := 1.0 - exp(-4.0 * dt)
		_free_yaw = lerpf(_free_yaw, 0.0, back)
		_free_pitch = lerpf(_free_pitch, 0.0, back)
		if absf(_free_yaw) < 0.0005:
			_free_yaw = 0.0
		if absf(_free_pitch) < 0.0005:
			_free_pitch = 0.0

	# --- Желаемая поза: позади самолёта + орбита free-look ---
	var orbit := Basis(Vector3.UP, _free_yaw) * Basis(Vector3.RIGHT, _free_pitch)
	var desired_basis := t_basis * orbit
	# Камера смотрит вперёд (-Z камеры = направление полёта без орбиты).
	var desired_pos := t_origin - desired_basis.z * _current_distance + desired_basis.y * height_offset

	# --- Зум: дистанция и FOV плавно к целевым ---
	var target_dist := zoom_distance if zoom else distance
	var target_fov := fov_zoom if zoom else fov_normal
	var zt := 1.0 - exp(-zoom_smooth * dt)
	_current_distance = lerpf(_current_distance, target_dist, zt)
	_current_fov = lerpf(_current_fov, target_fov, zt)
	fov = _current_fov

	# --- Сглаживание: позиция и ориентация с инерцией ---
	if not _initialized:
		global_transform = Transform3D(desired_basis, desired_pos)
		_smoothed_basis = desired_basis
		_initialized = true
		return

	var pos_t := 1.0 - exp(-position_smooth * dt)
	var new_pos := global_transform.origin.lerp(desired_pos, pos_t)

	# Ориентация: сглаживаем базис, но позиция считается от сглаженного,
	# чтобы камера не дёргалась за самолётом.
	var rot_t := 1.0 - exp(-rotation_smooth * dt)
	_smoothed_basis = _smoothed_basis.slerp(desired_basis, rot_t).orthonormalized()

	# Не под землю: ограничиваем высоту камеры снизу.
	# desired_pos пересчитываем от сглаженного базиса для согласованности.
	var smoothed_pos := t_origin - _smoothed_basis.z * _current_distance + _smoothed_basis.y * height_offset
	new_pos = new_pos.lerp(smoothed_pos, pos_t)
	if new_pos.y < min_ground_height:
		new_pos.y = min_ground_height

	global_transform = Transform3D(_smoothed_basis, new_pos)


func _snap_to_target() -> void:
	if target == null:
		return
	var t_basis := target.global_transform.basis
	var t_origin := target.global_transform.origin
	var pos := t_origin - t_basis.z * _current_distance + t_basis.y * height_offset
	if pos.y < min_ground_height:
		pos.y = min_ground_height
	global_transform = Transform3D(t_basis, pos)
	_smoothed_basis = t_basis
	_initialized = true


## Текущая дистанция камеры (для HUD/отладки).
func get_current_distance() -> float:
	return _current_distance


## Сбросить free-look орбиту (например, при рестарте).
func reset_free_look() -> void:
	_free_yaw = 0.0
	_free_pitch = 0.0

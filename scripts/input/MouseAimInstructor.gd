class_name MouseAimInstructor
extends Node
## «Инструктор» как в War Thunder: игрок двигает кружок-прицел мышью,
## самолёт плавно стремится совместить направление полёта с кружком через рули
## с учётом инерции (никакого телепорта).
##
## Прицел живёт в УГЛОВОМ пространстве направления (aim_dir — единичный вектор
## в мировых координатах), а НЕ в абсолютных координатах курсора: нет залипания
## у краёв экрана. Мышь даёт дельты углов, которые вращают aim_dir.
##
## Решения из D:\bird\src\engine\Input.js:
## - виртуальный руль R = 0.55: отклонение прицела от направления носа,
##   нормированное на 0.55 рад, ограничено единицей (moveAimVirtual/stepAim);
## - мёртвая зона ~0.08 (там 0.08 на виртуальном руле);
## - экспонента pow(f, 1.15) на нормированном отклонении;
## - экспоненциальное сглаживание aimDir: lerp с 1 - exp(-36*dt);
## - отдельный free-look (кружок заморожен, дельты идут в free_dx/free_dy);
## - чувствительность мыши масштабируется от зума: clamp(fov/86, 0.12, 1.0).
## Ошибки bird НЕ перенесены: привязка к абсолютной позиции окна
## (clientX/clientY от центра) и PointerLock-костыли с _prevClientX.
##
## Два представления прицела:
## - aim_dir (raw) — «сырое» направление кружка, куда ведёт мышь;
## - aim_dir_smoothed — экспоненциально сглаженное (36/с как в bird), его
##   отдаёт get_aim_direction(). Отклонение рулей считается от сглаженного.

## --- Параметры (дефолты из bird) ---
## Радиус виртуального руля в радианах: полное отклонение рулей при угле >= R.
@export var virtual_radius_rad: float = 0.55
## Мёртвая зона виртуального руля (доля от R): 0.08 как в bird.
@export var dead_zone: float = 0.08
## Экспонента кривой рулей: pow(f, 1.15) как в bird.
@export var response_exponent: float = 1.15
## Чувствительность мыши, рад/пиксель дельты (bird PointerLock: 0.0023).
@export var mouse_sensitivity: float = 0.0023
## Скорость экспоненциального сглаживания aimDir, 1/с (bird: 36).
@export var smoothing_rate: float = 36.0
## Скорость стабилизации «верха» прицела к мировому верху, 1/с (bird: 3.2;
## 1.6 когда прицел перевёрнут).
@export var stabilize_rate: float = 3.2
@export var stabilize_rate_inverted: float = 1.6
## Предел тангажа прицела относительно горизонта, рад (bird clamp ±1.38).
@export var max_pitch_rad: float = 1.38
## Минимальный масштаб чувствительности от зума (bird: 0.12).
@export var min_zoom_scale: float = 0.12
## Скорость плавной догонялки прицела к фактическому направлению при
## sync_to_direction(..., smooth=true), 1/с.
@export var sync_rate: float = 6.0

var _raw_dir: Vector3 = Vector3(0, 0, -1)
var _smoothed_dir: Vector3 = Vector3(0, 0, -1)
var _aim_up: Vector3 = Vector3.UP
var _sync_target: Vector3 = Vector3.ZERO
var _syncing: bool = false
var _zoom_scale: float = 1.0


func _ready() -> void:
	_raw_dir = _raw_dir.normalized()
	_smoothed_dir = _raw_dir


## Мировое направление кружка-прицела (сглаженное).
func get_aim_direction() -> Vector3:
	return _smoothed_dir


## Сырое (несглаженное) направление кружка.
func get_raw_aim_direction() -> Vector3:
	return _raw_dir


## «Верх» прицела (куда отклоняется виртуальный руль при движении мыши вверх).
func get_aim_up() -> Vector3:
	return _aim_up


## Масштаб чувствительности от зума: 1.0 на обычном FOV, меньше при зуме.
func get_zoom_scale() -> float:
	return _zoom_scale


## Задать масштаб чувствительности от зума вручную (0..1).
func set_zoom_scale(scale: float) -> void:
	_zoom_scale = clampf(scale, min_zoom_scale, 1.0)


## Установить масштаб от FOV камеры: clamp(fov_deg / 86, min, 1) как в bird.
func set_fov(fov_deg: float) -> void:
	_zoom_scale = clampf(fov_deg / 86.0, min_zoom_scale, 1.0)


## Двигать прицел дельтой мыши (пиксели). dy > 0 (мышь вниз) — прицел вниз.
## В угловом пространстве: yaw вокруг aim_up, pitch вокруг локальной оси вправо.
## Без привязки к абсолютной позиции курсора — залипания у краёв нет.
func update_aim(mouse_delta: Vector2, _dt: float) -> void:
	if mouse_delta.length_squared() < 1e-12:
		return
	_syncing = false
	var sens := mouse_sensitivity * _zoom_scale
	rotate_aim(mouse_delta.x * sens, -mouse_delta.y * sens)


## Повернуть сырой прицел на yaw/pitch в радианах (yaw + = вправо, pitch + = вверх).
func rotate_aim(yaw_delta: float, pitch_delta: float) -> void:
	if absf(yaw_delta) < 1e-8 and absf(pitch_delta) < 1e-8:
		return
	# Yaw вокруг текущего «верха» прицела.
	var q_yaw := Quaternion(_aim_up.normalized(), -yaw_delta)
	_raw_dir = (q_yaw * _raw_dir).normalized()
	# Pitch вокруг локальной оси вправо = dir x up.
	var right := _raw_dir.cross(_aim_up)
	if right.length_squared() > 1e-6:
		right = right.normalized()
		var q_pitch := Quaternion(right, pitch_delta)
		_raw_dir = (q_pitch * _raw_dir).normalized()
		_aim_up = (q_pitch * _aim_up).normalized()
	# Предел тангажа относительно горизонта: не даём прицелу уйти под/над полюс.
	var pitch := asin(clampf(_raw_dir.y, -1.0, 1.0))
	if absf(pitch) > max_pitch_rad:
		var clamped_pitch := clampf(pitch, -max_pitch_rad, max_pitch_rad)
		var yaw := atan2(_raw_dir.x, -_raw_dir.z)
		var cp := cos(clamped_pitch)
		_raw_dir = Vector3(sin(yaw) * cp, sin(clamped_pitch), -cos(yaw) * cp).normalized()


## Шаг инструктора: плавная догонялка (если идёт sync), стабилизация «верха»
## и экспоненциальное сглаживание направления. Вызывать каждый кадр.
func step(dt: float, stabilize: bool = true) -> void:
	if dt <= 0.0:
		return
	if _syncing:
		var t := 1.0 - exp(-sync_rate * dt)
		_raw_dir = _raw_dir.slerp(_sync_target, t).normalized()
		if _raw_dir.angle_to(_sync_target) < 0.001:
			_raw_dir = _sync_target
			_syncing = false
	if stabilize and absf(_raw_dir.y) < 0.93:
		var target_up := Vector3.UP - _raw_dir * _raw_dir.dot(Vector3.UP)
		if target_up.length_squared() > 1e-4:
			target_up = target_up.normalized()
			var rate := stabilize_rate_inverted if _aim_up.dot(Vector3.UP) < 0.0 else stabilize_rate
			_aim_up = _aim_up.lerp(target_up, 1.0 - exp(-rate * dt)).normalized()
	_smoothed_dir = _smoothed_dir.slerp(_raw_dir, 1.0 - exp(-smoothing_rate * dt)).normalized()


## Плавный возврат прицела к фактическому направлению (после WASD-оверрайда).
## Мгновенно при smooth=false.
func sync_to_direction(dir: Vector3, smooth: bool = true) -> void:
	if dir.length_squared() < 1e-8:
		return
	var target := dir.normalized()
	if smooth:
		_sync_target = target
		_syncing = true
	else:
		_raw_dir = target
		_smoothed_dir = target
		_syncing = false
		_aim_up = _level_up_for(target)


## Идёт ли сейчас плавная догонялка прицела.
func is_syncing() -> bool:
	return _syncing


## Отклонение виртуального руля [-1,1] x [-1,1] относительно направления носа.
## Возвращает Vector2(x = yaw вправо, y = pitch вверх); длина ограничена R=0.55 рад,
## внутри — мёртвая зона и экспонента pow(f, 1.15) как в bird.
## forward/up — текущие направление носа и «верх» самолёта.
func get_deflection(forward: Vector3, up: Vector3) -> Vector2:
	if forward.length_squared() < 1e-8:
		return Vector2.ZERO
	var fwd := forward.normalized()
	var right := fwd.cross(up.normalized())
	if right.length_squared() < 1e-6:
		right = Vector3.RIGHT
	else:
		right = right.normalized()
	var true_up := right.cross(fwd).normalized()
	# Углы отклонения прицела от носа в плоскости самолёта.
	var yaw_angle := asin(clampf(_smoothed_dir.dot(right), -1.0, 1.0))
	var pitch_angle := asin(clampf(_smoothed_dir.dot(true_up), -1.0, 1.0))
	# Нормировка на радиус виртуального руля и ограничение единицей (круг R).
	var v := Vector2(yaw_angle, pitch_angle) / maxf(virtual_radius_rad, 1e-4)
	var len := v.length()
	if len > 1.0 and len > 1e-6:
		v *= 1.0 / len
	# Мёртвая зона + экспонента (как stepAim в bird, dead=0.08, pow 1.15).
	var vlen := v.length()
	if vlen <= dead_zone or vlen < 1e-6:
		return Vector2.ZERO
	var f := clampf((vlen - dead_zone) / (1.0 - dead_zone), 0.0, 1.0)
	var shaped := pow(f, response_exponent)
	return v / vlen * shaped


## Позиция кружка-прицела на экране для HUD.
## Проекция направления прицела через камеру; если прицел за камерой —
## точка клампится к краю экрана по направлению отклонения от центра.
## camera — активная камера; без камеры возвращает центр экрана.
func get_aim_screen_pos(viewport_size: Vector2) -> Vector2:
	var center := viewport_size * 0.5
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return center
	var origin := cam.global_transform.origin
	var proj := cam.unproject_position(origin + _smoothed_dir * 100.0)
	# unproject_position для точек за камерой даёт мусор — проверяем dot.
	var cam_forward := -cam.global_transform.basis.z.normalized()
	if cam_forward.dot(_smoothed_dir) <= 0.0:
		# За камерой: направление от центра экрана туда, где прицел «за спиной».
		var to_right := _smoothed_dir.dot(cam.global_transform.basis.x.normalized())
		var to_up := _smoothed_dir.dot(cam.global_transform.basis.y.normalized())
		var dir2 := Vector2(to_right, -to_up)
		if dir2.length_squared() < 1e-8:
			return center
		dir2 = dir2.normalized()
		var half := Vector2(viewport_size.x, viewport_size.y) * 0.5
		var t := half.x / maxf(absf(dir2.x), 1e-4)
		if absf(dir2.y) > 1e-4:
			t = minf(t, half.y / absf(dir2.y))
		return center + dir2 * t * 0.98
	# В кадре — как есть; вне кадра unproject уже даёт координаты за пределами,
	# клампим к краю с небольшим отступом.
	return Vector2(
		clampf(proj.x, 4.0, maxf(viewport_size.x - 4.0, 4.0)),
		clampf(proj.y, 4.0, maxf(viewport_size.y - 4.0, 4.0))
	)


func _level_up_for(dir: Vector3) -> Vector3:
	var up := Vector3.UP - dir * dir.dot(Vector3.UP)
	if up.length_squared() < 1e-4:
		return Vector3.UP
	return up.normalized()

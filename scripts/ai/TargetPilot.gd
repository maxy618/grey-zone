extends Node
class_name TargetPilot
## Автопилот самолёта-цели (без боевого ИИ): ведёт самолёт к случайным
## waypoint-точкам в области ±2000 м, высота 300–1500 м, у границы области
## разворачивается внутрь. Каждый физический кадр выдаёт FlightCommand.
## Самолёт-цель добавляется в группу "targets" (маркер упреждения/HUD).

const WORLD_HALF_M := 2000.0
const BOUNDARY_MARGIN_M := 300.0
const REACH_RADIUS_M := 200.0
const ALT_MIN_M := 300.0
const ALT_MAX_M := 1500.0
const CRUISE_THROTTLE := 0.78
const DESCENT_THROTTLE := 0.55
const CRUISE_SPEED_MS := 75.0 # начальная скорость цели в воздухе, м/с (~270 км/ч)
const BANK_MAX_RAD := 0.61 # ~35° — предельный крен в вираже к точке
const BANK_GAIN := 2.0
const PITCH_GAIN := 1.6
const PITCH_MAX := 0.4
const YAW_COORD := 0.15 # лёгкая координация рысканья в вираже

var _aircraft: Node3D
var _waypoint := Vector3.ZERO
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_aircraft = get_parent() as Node3D
	if _aircraft != null:
		_aircraft.add_to_group("targets")
	_rng.randomize()
	_pick_waypoint()
	# Контроллер самолёта может создать свою команду позже нашего _ready —
	# гарантируем, что command существует уже сейчас (TargetPilot владеет ею).
	if _aircraft != null and _aircraft.get("command") == null:
		_aircraft.set("command", FlightCommand.new())
	_seed_initial_velocity()


func _seed_initial_velocity() -> void:
	# FlightModel стартует с нулевой скорости (reset_state не зовётся для
	# сценных самолётов) — цели в воздухе получают начальную скорость
	# вперёд, иначе они висят неподвижно. Инициализируем состояние модели
	# из текущего трансформа самолёта.
	if _aircraft == null:
		return
	var model: Node = _aircraft.get_node_or_null("FlightModel")
	if model == null or not model.has_method("reset_state"):
		return
	var fwd := -_aircraft.global_transform.basis.z.normalized()
	var vel := fwd * CRUISE_SPEED_MS
	model.call("reset_state", _aircraft.global_position,
		_aircraft.global_transform.basis, vel)


func _physics_process(_delta: float) -> void:
	if _aircraft == null:
		return
	var cmd := _current_command()
	if cmd == null:
		return
	var pos := _aircraft.global_position
	var to_wp := _waypoint - pos
	if to_wp.length() < REACH_RADIUS_M or _near_boundary(pos):
		_pick_waypoint()
		to_wp = _waypoint - pos

	var basis := _aircraft.global_transform.basis
	var fwd := -basis.z
	var desired := to_wp.normalized()

	# --- Крен: ошибка курса в горизонтальной плоскости ---
	var fwd_h := Vector3(fwd.x, 0.0, fwd.z)
	var des_h := Vector3(desired.x, 0.0, desired.z)
	var turn := 0.0
	if fwd_h.length() > 0.01 and des_h.length() > 0.01:
		# turn > 0: точка справа → нужен правый крен (roll +).
		turn = -fwd_h.normalized().cross(des_h.normalized()).y
	var bank := -asin(clampf(basis.x.y, -1.0, 1.0)) # текущий крен вправо, рад
	var desired_bank := clampf(turn, -1.0, 1.0) * BANK_MAX_RAD
	cmd.roll = clampf((desired_bank - bank) * BANK_GAIN, -1.0, 1.0)
	cmd.yaw = clampf(turn * YAW_COORD, -1.0, 1.0)

	# --- Тангаж: угол набора/снижения к точке ---
	var des_pitch := asin(clampf(desired.y, -1.0, 1.0))
	var cur_pitch := asin(clampf(fwd.y, -1.0, 1.0))
	cmd.pitch = clampf((des_pitch - cur_pitch) * PITCH_GAIN, -PITCH_MAX, PITCH_MAX)

	# --- Тяга и прочие каналы: мирный маршрут, без огня ---
	cmd.throttle = DESCENT_THROTTLE if des_pitch < -0.15 else CRUISE_THROTTLE
	cmd.wep = false
	cmd.flaps = 0
	cmd.gear_down = false
	cmd.fire = false
	cmd.zoom = false
	cmd.free_look = false
	cmd.free_dx = 0.0
	cmd.free_dy = 0.0
	if cmd.has_method("clamp_values"):
		cmd.clamp_values()


func _current_command() -> FlightCommand:
	# Контроллер может создать свою команду в _ready позже нашего — каждый
	# кадр берём актуальную из самолёта, свою ставим только если пусто.
	var cmd: Variant = _aircraft.get("command")
	if cmd is FlightCommand:
		return cmd
	var created := FlightCommand.new()
	_aircraft.set("command", created)
	return created


func _near_boundary(pos: Vector3) -> bool:
	var lim := WORLD_HALF_M - BOUNDARY_MARGIN_M
	return absf(pos.x) > lim or absf(pos.z) > lim


func _pick_waypoint() -> void:
	var lim := WORLD_HALF_M - BOUNDARY_MARGIN_M
	var x := _rng.randf_range(-lim, lim)
	var z := _rng.randf_range(-lim, lim)
	if _aircraft != null:
		# У границы новую точку выбираем во внутренней половине области.
		var p := _aircraft.global_position
		if p.x > lim:
			x = _rng.randf_range(-lim, 0.0)
		elif p.x < -lim:
			x = _rng.randf_range(0.0, lim)
		if p.z > lim:
			z = _rng.randf_range(-lim, 0.0)
		elif p.z < -lim:
			z = _rng.randf_range(0.0, lim)
	_waypoint = Vector3(x, _rng.randf_range(ALT_MIN_M, ALT_MAX_M), z)

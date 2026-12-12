extends Control
## HUD самолёта: кружок-прицел инструктора мыши, маркер вектора скорости,
## цифры состояния (IAS/ALT/Mach/тяга/WEP/температура/закрылки/шасси/боезапас)
## и предупреждения. Состояние читается каждый кадр из AircraftController.get_state().
## Ссылки (aircraft, aim_instructor, lead_indicator) назначаются в Main.

const COL_TEXT := Color(0.93, 0.91, 0.84, 1.0)
const COL_DIM := Color(0.93, 0.91, 0.84, 0.5)
const COL_AMBER := Color(0.88, 0.64, 0.27, 1.0)
const COL_WARN := Color(0.95, 0.36, 0.26, 1.0)
const COL_FUEL_OK := Color(0.55, 0.68, 0.42, 1.0)
const COL_BAR_BG := Color(0.93, 0.91, 0.84, 0.25)

# Пороги предупреждений. И-16: перегрузки −7/+15 G, max IAS 700 км/ч, Mach 0.75.
const STALL_AOA_DEG := 16.0
const STALL_MIN_SPEED_MS := 25.0
const G_WARN_POS := 12.5
const G_WARN_NEG := -5.6
const FLUTTER_IAS_KMH := 650.0
const FLUTTER_MACH := 0.70
const OVERHEAT_C := 125.0
# Топливо: красная зона ниже этой доли остатка от полного бака.
const FUEL_LOW_FRAC := 0.10

@export var aircraft: Node:
	set(value):
		aircraft = value
		_ammo_checked = false
		_ammo_property = ""
		_weapon_system = null
		_propagate_refs()
@export var aim_instructor: Node:
	set(value):
		aim_instructor = value
		_propagate_refs()
@export var lead_indicator: Node:
	set(value):
		lead_indicator = value
		_propagate_refs()
## Необязательно: если пусто — берётся текущая камера вьюпорта.
@export var camera_3d: Camera3D

@onready var _ias_label: Label = %IasLabel
@onready var _alt_label: Label = %AltLabel
@onready var _mach_label: Label = %MachLabel
@onready var _fuel_label: Label = %FuelLabel
@onready var _throttle_label: Label = %ThrottleLabel
@onready var _wep_label: Label = %WepLabel
@onready var _temp_label: Label = %TempLabel
@onready var _flaps_label: Label = %FlapsLabel
@onready var _gear_label: Label = %GearLabel
@onready var _ammo_label: Label = %AmmoLabel
@onready var _warning_label: Label = %WarningLabel

var _state: Dictionary = {}
var _aim_pos := Vector2.ZERO
var _vel_pos := Vector2.ZERO
var _show_vel := false
var _throttle := 0.0
var _wep := false
var _fuel_frac := 1.0
var _fuel_low := false
var _fuel_max_l := 0.0
var _ammo_checked := false
var _ammo_property := ""
var _weapon_system: Node = null


func _ready() -> void:
	_propagate_refs()
	_set_ignore_recursive(self)


func _set_ignore_recursive(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_set_ignore_recursive(child)


func _propagate_refs() -> void:
	if not is_node_ready():
		return
	var lm := get_node_or_null("LeadMarker")
	if lm == null:
		return
	lm.set("lead_indicator", lead_indicator)
	lm.set("aim_instructor", aim_instructor)
	lm.set("aircraft", aircraft)


func _process(_delta: float) -> void:
	_read_state()
	if aircraft != null and not _ammo_checked:
		_detect_ammo_property()
	_update_labels()
	_update_markers()
	queue_redraw()


func _read_state() -> void:
	_state.clear()
	if aircraft != null and aircraft.has_method("get_state"):
		var s: Variant = aircraft.call("get_state")
		if s is Dictionary:
			_state = s


func _num(key: String, fallback := 0.0) -> float:
	var v: Variant = _state.get(key, fallback)
	if v is float or v is int:
		return float(v)
	return fallback


func _flag(key: String, fallback := false) -> bool:
	var v: Variant = _state.get(key, fallback)
	if v is bool:
		return v
	return fallback


func _update_labels() -> void:
	_throttle = clampf(_num("throttle"), 0.0, 1.0)
	_wep = _flag("wep_active")
	var gear_down := _gear_down()

	_ias_label.text = "IAS %d" % int(round(_num("ias_kmh")))
	_alt_label.text = "ALT %d M" % int(round(_num("altitude_m")))
	_mach_label.text = "M %.2f" % _num("mach")
	_update_fuel()
	_throttle_label.text = "THR %d%%" % int(round(_throttle * 100.0))
	_temp_label.text = "TEMP %d°C" % int(round(_num("engine_temp")))
	_flaps_label.text = "FLAPS " + _flaps_letter()
	_gear_label.text = "GEAR DOWN" if gear_down else "GEAR UP"
	_ammo_label.text = _ammo_text()

	_wep_label.add_theme_color_override("font_color", COL_AMBER if _wep else COL_DIM)
	_gear_label.add_theme_color_override("font_color", COL_TEXT if gear_down else COL_DIM)

	_update_warnings()


func _update_fuel() -> void:
	# Топливо из get_state(): fuel_l (остаток, л), fuel_empty (бак пуст).
	# Полный бак не приходит в словаре — оцениваем по максимуму, увиденному за сессию.
	var fuel_l := _num("fuel_l", -1.0)
	if fuel_l < 0.0:
		_fuel_label.text = "FUEL —"
		_fuel_label.add_theme_color_override("font_color", COL_DIM)
		_fuel_frac = 0.0
		_fuel_low = false
		return
	_fuel_max_l = maxf(_fuel_max_l, fuel_l)
	_fuel_frac = clampf(fuel_l / maxf(_fuel_max_l, 1.0), 0.0, 1.0)
	_fuel_low = _flag("fuel_empty") or _fuel_frac < FUEL_LOW_FRAC
	_fuel_label.text = "FUEL %dL" % int(round(fuel_l))
	var col := COL_WARN if _fuel_low else COL_TEXT
	_fuel_label.add_theme_color_override("font_color", col)


func _flaps_letter() -> String:
	# Контракт FlightCommand: 0=combat, 1=takeoff, 2=landing -> C/T/L.
	var v: Variant = _state.get("flaps_state", _state.get("flaps", 0))
	if v is int or v is float:
		match int(v):
			1:
				return "T"
			2:
				return "L"
			_:
				return "C"
	var s := str(v).to_upper()
	if s.begins_with("L"):
		return "L"
	if s.begins_with("T"):
		return "T"
	return "C"


func _gear_down() -> bool:
	if _state.has("gear_down"):
		return _flag("gear_down")
	var v: Variant = _state.get("gear", false)
	if v is bool:
		return v
	return str(v).to_upper() in ["DOWN", "D", "TRUE", "1"]


func _ammo_text() -> String:
	# Боезапас: ключи словаря состояния -> WeaponSystem под самолётом -> свойство самолёта.
	for key in ["ammo", "ammo_count", "ammo_remaining", "ammo_left", "rounds", "rounds_left"]:
		if _state.has(key):
			return "AMMO %d" % int(_state[key])
	var ws := _find_weapon_system()
	if ws != null:
		for method in ["get_ammo_remaining", "get_ammo"]:
			if ws.has_method(method):
				return "AMMO %d" % int(ws.call(method))
		if ws.get("ammo_remaining") != null:
			return "AMMO %d" % int(ws.get("ammo_remaining"))
	if aircraft != null and _ammo_property != "":
		return "AMMO %d" % int(aircraft.get(_ammo_property))
	return "AMMO —"


func _find_weapon_system() -> Node:
	if _weapon_system != null and is_instance_valid(_weapon_system):
		return _weapon_system
	if aircraft == null:
		return null
	_weapon_system = aircraft.find_child("WeaponSystem", true, false)
	if _weapon_system == null and aircraft.has_method("get_ammo"):
		_weapon_system = aircraft
	return _weapon_system


func _detect_ammo_property() -> void:
	_ammo_checked = true
	if aircraft == null:
		return
	for p in aircraft.get_property_list():
		var n := String(p.get("name", ""))
		if n in ["ammo", "ammo_count", "ammo_remaining", "rounds_left"]:
			_ammo_property = n
			return


func _update_warnings() -> void:
	var warnings: Array[String] = []
	if _num("speed_ms") > STALL_MIN_SPEED_MS and absf(_num("aoa_deg")) > STALL_AOA_DEG:
		warnings.append("STALL")
	var g := _num("g_force")
	if g > G_WARN_POS or g < G_WARN_NEG:
		warnings.append("OVERLOAD")
	if _num("ias_kmh") > FLUTTER_IAS_KMH or _num("mach") > FLUTTER_MACH:
		warnings.append("FLUTTER")
	if _num("engine_temp") > OVERHEAT_C:
		warnings.append("OVERHEAT")

	_warning_label.visible = not warnings.is_empty()
	if warnings.is_empty():
		return
	var txt := ""
	for i in warnings.size():
		if i > 0:
			txt += "  •  "
		txt += warnings[i]
	_warning_label.text = txt


func _camera() -> Camera3D:
	if camera_3d != null and is_instance_valid(camera_3d):
		return camera_3d
	return get_viewport().get_camera_3d()


func _update_markers() -> void:
	var vp_size := get_viewport_rect().size
	_aim_pos = vp_size * 0.5
	if aim_instructor != null and aim_instructor.has_method("get_aim_screen_pos"):
		var r: Variant = aim_instructor.call("get_aim_screen_pos", vp_size)
		if r is Vector2:
			_aim_pos = r
		elif r is Vector3:
			_aim_pos = Vector2(r.x, r.y)

	_show_vel = false
	var cam := _camera()
	var plane := aircraft as Node3D
	if cam == null or plane == null:
		return
	var vel: Variant = _state.get("velocity", Vector3.ZERO)
	if not (vel is Vector3):
		return
	var velocity: Vector3 = vel
	if velocity.length() < 1.0:
		return
	# Маркер направления самолёта: проекция точки «самолёт + velocity» (1 с полёта) через камеру.
	var ahead: Vector3 = plane.global_position + velocity
	if cam.is_position_behind(ahead):
		return
	_vel_pos = cam.unproject_position(ahead)
	_show_vel = true


func _draw() -> void:
	_draw_throttle_bar()
	_draw_fuel_bar()
	_draw_aim()
	if _show_vel:
		_draw_velocity_marker()


func _draw_aim() -> void:
	var r := 15.0
	draw_arc(_aim_pos, r, 0.0, TAU, 48, COL_TEXT, 1.5, true)
	draw_circle(_aim_pos, 1.6, COL_TEXT)
	for a in [0.0, PI * 0.5, PI, PI * 1.5]:
		var d := Vector2(cos(a), sin(a))
		draw_line(_aim_pos + d * (r + 4.0), _aim_pos + d * (r + 11.0), COL_TEXT, 1.5, true)


func _draw_velocity_marker() -> void:
	var col := Color(COL_TEXT, 0.85)
	var r := 8.0
	draw_arc(_vel_pos, r, 0.0, TAU, 32, col, 1.5, true)
	draw_circle(_vel_pos, 1.5, col)
	draw_line(_vel_pos + Vector2(-r - 8.0, 0.0), _vel_pos + Vector2(-r - 2.0, 0.0), col, 1.5, true)
	draw_line(_vel_pos + Vector2(r + 2.0, 0.0), _vel_pos + Vector2(r + 8.0, 0.0), col, 1.5, true)


func _draw_fuel_bar() -> void:
	# Полоса топлива под левым блоком цифр: ширина совпадает с VBoxLeft (28..220).
	var x0 := 28.0
	var x1 := 220.0
	var y := size.y - 16.0
	draw_line(Vector2(x0, y), Vector2(x1, y), COL_BAR_BG, 3.0, true)
	if _fuel_frac > 0.0:
		var col := COL_WARN if _fuel_low else COL_FUEL_OK
		draw_line(Vector2(x0, y), Vector2(x0 + (x1 - x0) * _fuel_frac, y), col, 3.0, true)


func _draw_throttle_bar() -> void:
	# Полоса тяги над правым блоком цифр: ширина совпадает с VBoxRight (offset_left=-320, offset_right=-28).
	var x0 := size.x - 320.0
	var x1 := size.x - 28.0
	var y := size.y - 204.0
	draw_line(Vector2(x0, y), Vector2(x1, y), COL_BAR_BG, 3.0, true)
	if _throttle > 0.0:
		var col := COL_WARN if _wep else COL_AMBER
		draw_line(Vector2(x0, y), Vector2(x0 + (x1 - x0) * _throttle, y), col, 3.0, true)

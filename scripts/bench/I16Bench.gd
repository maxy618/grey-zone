extends Node3D
## I-16 bench: drives every GLB pivot through its full range so hinge
## placement and collisions between moving parts can be eyeballed.
## Keys: 1..9 select a control, arrows / A,D,W,S nudge it, R reset all,
## Space toggles prop spin, C cycles camera views (front/side/top/rear/iso).
## Sliders on the left panel mirror the same values.
## Headless QA: --bench-shot=<view>:<preset> renders one frame to qa/model/.

const DEG := PI / 180.0
const PROP_SPEED := 720.0  # deg/sec when spinning

# Pivot base rotations (deg) captured at _ready; sliders add offsets.
var _base: Dictionary = {}
var _pivots: Dictionary = {}

# Control state: value in degrees (or 0..1 for gear/prop handled separately).
var _aileron := 0.0     # -25..25 (L up / R down at +)
var _flap := 0.0        # 0..45 down
var _elevator := 0.0    # -25..25
var _rudder := 0.0      # -30..30
var _gear := 0.0        # 0 = down, 1 = retracted
var _prop_angle := 0.0  # deg, free-spinning or slider-set
var _prop_spin := false
var _selected := 0      # 0 aileron, 1 flap, 2 elevator, 3 rudder, 4 gear, 5 prop

var _sliders: Dictionary = {}
var _labels: Dictionary = {}
var _cam_idx := 0
var _cams: Array = []  # [name, position, look_at]

var _shot_requested := false
var _shot_taken := false


func _ready() -> void:
	_capture_pivots()
	_build_ui()
	_build_cameras()
	_apply_all()
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--bench-shot="):
			_shot_requested = true
			_apply_shot_preset(a.trim_prefix("--bench-shot="))
	if _shot_requested:
		await get_tree().process_frame
		await get_tree().process_frame
		await get_tree().process_frame
		_take_shot()
		_shot_taken = true
		get_tree().quit(0)


func _capture_pivots() -> void:
	var model: Node = get_node("Model")
	for pname in ["Prop", "FlapL", "FlapR", "AileronL", "AileronR",
			"Elevator", "Rudder", "GearL", "GearR", "GearTail"]:
		var n := model.find_child(pname, true, false) as Node3D
		# find_child may hit the VehicleWheel3D named GearL/GearR first;
		# walk the tree and keep the plain Node3D pivot.
		var found: Node3D = null
		var stack: Array = [model]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is Node3D and cur.name == pname and cur.get_class() == "Node3D":
				found = cur as Node3D
				break
			for c in cur.get_children():
				stack.push_back(c)
		if found == null:
			found = n
		_pivots[pname] = found
		if found != null:
			_base[pname] = found.rotation


func _build_cameras() -> void:
	_cams = [
		["front", Vector3(0, 2.2, 11.5), Vector3(0, 1.4, 0)],
		["nose", Vector3(4.5, 2.6, 9.0), Vector3(0, 1.6, 1.5)],
		["side", Vector3(11.5, 2.4, 0.5), Vector3(0, 1.4, 0)],
		["top", Vector3(0.5, 14.0, 0.5), Vector3(0, 1.2, 0)],
		["rear", Vector3(-6.0, 3.4, -10.5), Vector3(0, 1.6, -0.5)],
		["iso", Vector3(7.5, 3.2, 9.5), Vector3(0, 1.6, 0)],
	]
	_apply_camera(5)


func _apply_camera(idx: int) -> void:
	_cam_idx = idx
	var cam := get_node("Camera3D") as Camera3D
	var spec: Array = _cams[idx]
	cam.global_position = spec[1]
	cam.look_at(spec[2], Vector3.UP)


func _build_ui() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.position = Vector2(12, 12)
	add_child(panel)
	var vb := VBoxContainer.new()
	panel.add_child(vb)
	var title := Label.new()
	title.text = "I-16 BENCH  keys 1-6 select, arrows nudge, R reset, Space prop, C camera"
	vb.add_child(title)
	var defs: Array = [
		["aileron", "Aileron -25..25", -25.0, 25.0],
		["flap", "Flap 0..45", 0.0, 45.0],
		["elevator", "Elevator -25..25", -25.0, 25.0],
		["rudder", "Rudder -30..30", -30.0, 30.0],
		["gear", "Gear 0=down 1=up", 0.0, 1.0],
		["prop", "Prop angle", 0.0, 360.0],
	]
	for d in defs:
		var row := HBoxContainer.new()
		vb.add_child(row)
		var lab := Label.new()
		lab.text = d[1]
		lab.custom_minimum_size = Vector2(170, 0)
		row.add_child(lab)
		var sl := HSlider.new()
		sl.min_value = d[2]
		sl.max_value = d[3]
		sl.step = 0.01
		sl.value = 0.0
		sl.custom_minimum_size = Vector2(220, 0)
		var key: String = d[0]
		sl.value_changed.connect(func(v: float) -> void: _on_slider(key, v))
		row.add_child(sl)
		var val := Label.new()
		val.text = "0"
		val.custom_minimum_size = Vector2(60, 0)
		row.add_child(val)
		_sliders[key] = sl
		_labels[key] = val
	var hint := Label.new()
	hint.text = "GearTail is fixed (no slider). Watch: gear vs belly, flap/aileron vs wing, elevator vs fin."
	vb.add_child(hint)


func _on_slider(key: String, v: float) -> void:
	match key:
		"aileron": _aileron = v
		"flap": _flap = v
		"elevator": _elevator = v
		"rudder": _rudder = v
		"gear": _gear = v
		"prop":
			_prop_angle = v
			_prop_spin = false
	_apply_all()
	_sync_labels()


func _sync_labels() -> void:
	_labels["aileron"].text = "%.0f" % _aileron
	_labels["flap"].text = "%.0f" % _flap
	_labels["elevator"].text = "%.0f" % _elevator
	_labels["rudder"].text = "%.0f" % _rudder
	_labels["gear"].text = "%.2f" % _gear
	_labels["prop"].text = "%.0f" % fposmod(_prop_angle, 360.0)


func _set_slider(key: String, v: float) -> void:
	var sl := _sliders[key] as HSlider
	sl.set_value_no_signal(v)


func _apply_all() -> void:
	# Ailerons: hinge along X. +value: left up, right down (roll right).
	_set_rot("AileronL", Vector3(-_aileron * DEG, 0, 0))
	_set_rot("AileronR", Vector3(_aileron * DEG, 0, 0))
	# Flaps: hinge along X, deflect down (trailing edge down = -X rot in +Z-nose space... verified visually).
	_set_rot("FlapL", Vector3(_flap * DEG, 0, 0))
	_set_rot("FlapR", Vector3(_flap * DEG, 0, 0))
	# Elevator: hinge along X.
	_set_rot("Elevator", Vector3(_elevator * DEG, 0, 0))
	# Rudder: hinge along Y.
	_set_rot("Rudder", Vector3(0, _rudder * DEG, 0))
	# Gear: hinge along Z (longitudinal). L swings inboard (+90 about Z lifts -Y toward +X? see notes).
	_set_rot("GearL", Vector3(0, 0, _gear * 90.0 * DEG))
	_set_rot("GearR", Vector3(0, 0, -_gear * 90.0 * DEG))
	# Prop: spin about Z (longitudinal axis).
	_set_rot("Prop", Vector3(0, 0, _prop_angle * DEG))


func _set_rot(pname: String, offset: Vector3) -> void:
	var n := _pivots.get(pname) as Node3D
	if n == null:
		return
	var b: Vector3 = _base[pname]
	n.rotation = b + offset


func _process(delta: float) -> void:
	if _shot_taken:
		return
	if _prop_spin:
		_prop_angle = fposmod(_prop_angle + PROP_SPEED * delta, 360.0)
		_set_rot("Prop", Vector3(0, 0, _prop_angle * DEG))
		_set_slider("prop", _prop_angle)
		_sync_labels()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		match k.keycode:
			KEY_1: _selected = 0
			KEY_2: _selected = 1
			KEY_3: _selected = 2
			KEY_4: _selected = 3
			KEY_5: _selected = 4
			KEY_6: _selected = 5
			KEY_R: _reset_all()
			KEY_SPACE: _prop_spin = not _prop_spin
			KEY_C: _apply_camera((_cam_idx + 1) % _cams.size())
			KEY_LEFT, KEY_A: _nudge(-1.0)
			KEY_RIGHT, KEY_D: _nudge(1.0)
			KEY_UP, KEY_W: _nudge(2.0)
			KEY_DOWN, KEY_S: _nudge(-2.0)


func _nudge(dir: float) -> void:
	match _selected:
		0:
			_aileron = clampf(_aileron + dir * 2.5, -25.0, 25.0)
			_set_slider("aileron", _aileron)
		1:
			_flap = clampf(_flap + dir * 2.5, 0.0, 45.0)
			_set_slider("flap", _flap)
		2:
			_elevator = clampf(_elevator + dir * 2.5, -25.0, 25.0)
			_set_slider("elevator", _elevator)
		3:
			_rudder = clampf(_rudder + dir * 2.5, -30.0, 30.0)
			_set_slider("rudder", _rudder)
		4:
			_gear = clampf(_gear + dir * 0.05, 0.0, 1.0)
			_set_slider("gear", _gear)
		5:
			_prop_angle = fposmod(_prop_angle + dir * 15.0, 360.0)
			_set_slider("prop", _prop_angle)
	_apply_all()
	_sync_labels()


func _reset_all() -> void:
	_aileron = 0.0
	_flap = 0.0
	_elevator = 0.0
	_rudder = 0.0
	_gear = 0.0
	_prop_angle = 0.0
	_prop_spin = false
	_set_slider("aileron", 0.0)
	_set_slider("flap", 0.0)
	_set_slider("elevator", 0.0)
	_set_slider("rudder", 0.0)
	_set_slider("gear", 0.0)
	_set_slider("prop", 0.0)
	_apply_all()
	_sync_labels()


func _apply_shot_preset(spec: String) -> void:
	# spec format: "<view>" or "<view>:<preset>"
	var parts := spec.split(":")
	var view := parts[0]
	var preset := "neutral"
	if parts.size() > 1:
		preset = parts[1]
	for i in _cams.size():
		if _cams[i][0] == view:
			_apply_camera(i)
			break
	match preset:
		"neutral":
			pass
		"surfaces":
			_aileron = 25.0
			_flap = 45.0
			_elevator = -25.0
			_rudder = 30.0
			_prop_angle = 35.0
		"surfaces2":
			_aileron = -25.0
			_flap = 45.0
			_elevator = 25.0
			_rudder = -30.0
			_prop_angle = 80.0
		"gearup":
			_gear = 1.0
			_flap = 20.0
		"gearhalf":
			_gear = 0.5
	_apply_all()
	_sync_labels()
	# Reflect preset in sliders (no signal loop).
	_set_slider("aileron", _aileron)
	_set_slider("flap", _flap)
	_set_slider("elevator", _elevator)
	_set_slider("rudder", _rudder)
	_set_slider("gear", _gear)
	_set_slider("prop", _prop_angle)


func _take_shot() -> void:
	var img := get_viewport().get_texture().get_image()
	var dir := "res://qa/model"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var args := OS.get_cmdline_user_args()
	var name := "bench"
	for a in args:
		if a.begins_with("--bench-shot="):
			name = "bench_" + a.trim_prefix("--bench-shot=").replace(":", "_")
	var path := ProjectSettings.globalize_path(dir + "/" + name + ".png")
	img.save_png(path)
	print("BENCH_SHOT ", path)

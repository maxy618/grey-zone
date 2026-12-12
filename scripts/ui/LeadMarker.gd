extends Control
## Маркер упреждения: ближайший самолёт из группы "targets" в конусе прицеливания,
## точка — LeadIndicator.get_lead_point(target). Vector3.INF (или невалидный результат)
## означает «решения нет» — маркер не рисуется. Ссылки назначает HUD из своих export-переменных.

const COL_MARKER := Color(0.93, 0.91, 0.84, 0.9)
const CONE_COS := 0.9961946980917455 # cos(5°)

@export var lead_indicator: Node
@export var aim_instructor: Node
@export var aircraft: Node

var _marker_pos := Vector2.ZERO
var _visible_marker := false


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	_update()
	queue_redraw()


func _update() -> void:
	_visible_marker = false
	if lead_indicator == null or not lead_indicator.has_method("get_lead_point"):
		return
	var cam := get_viewport().get_camera_3d()
	var plane := aircraft as Node3D
	if cam == null or plane == null:
		return

	var origin: Vector3 = cam.global_position
	var forward: Vector3 = -cam.global_transform.basis.z
	var aim_dir := forward
	if aim_instructor != null:
		for method in ["get_aim_direction", "get_aim_dir"]:
			if aim_instructor.has_method(method):
				var d: Variant = aim_instructor.call(method)
				if d is Vector3:
					var dir3: Vector3 = d
					if dir3.length() > 0.001:
						aim_dir = dir3.normalized()
				break

	var best: Node3D = null
	var best_dot := CONE_COS
	for node in get_tree().get_nodes_in_group("targets"):
		var t := node as Node3D
		if t == null or t == plane:
			continue
		var to_t: Vector3 = t.global_position - origin
		var dist := to_t.length()
		if dist < 0.001:
			continue
		var dot := aim_dir.dot(to_t / dist)
		if dot > best_dot:
			best_dot = dot
			best = t
	if best == null:
		return

	var p: Variant = lead_indicator.call("get_lead_point", best)
	if not (p is Vector3):
		return
	var point: Vector3 = p
	if not point.is_finite():
		return
	if cam.is_position_behind(point):
		return
	_marker_pos = cam.unproject_position(point)
	_visible_marker = true


func _draw() -> void:
	if not _visible_marker:
		return
	var cen := _marker_pos
	var r := 11.0
	var gap := 3.0
	var arm := 8.0
	# Четыре уголка — аккуратный квадратный маркер.
	draw_line(cen + Vector2(-r, -r + gap), cen + Vector2(-r, -r + arm), COL_MARKER, 1.5, true)
	draw_line(cen + Vector2(-r + gap, -r), cen + Vector2(-r + arm, -r), COL_MARKER, 1.5, true)
	draw_line(cen + Vector2(r - gap, -r), cen + Vector2(r - arm, -r), COL_MARKER, 1.5, true)
	draw_line(cen + Vector2(r, -r + gap), cen + Vector2(r, -r + arm), COL_MARKER, 1.5, true)
	draw_line(cen + Vector2(r, r - gap), cen + Vector2(r, r - arm), COL_MARKER, 1.5, true)
	draw_line(cen + Vector2(r - gap, r), cen + Vector2(r - arm, r), COL_MARKER, 1.5, true)
	draw_line(cen + Vector2(-r + gap, r), cen + Vector2(-r + arm, r), COL_MARKER, 1.5, true)
	draw_line(cen + Vector2(-r, r - gap), cen + Vector2(-r, r - arm), COL_MARKER, 1.5, true)
	draw_circle(cen, 1.4, COL_MARKER)

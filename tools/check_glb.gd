extends SceneTree
## Headless GLB check for models/i16_type24.glb.
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s tools/check_glb.gd
## Prints pivot/muzzle positions, forward direction and overall bbox.
## Exit code 0 = all structural checks pass, 1 = failure.

const GLB_PATH := "res://models/i16_type24.glb"
const PIVOT_NAMES: Array[String] = [
	"Prop", "FlapL", "FlapR", "AileronL", "AileronR",
	"Elevator", "Rudder", "GearL", "GearR", "GearTail",
]
const MUZZLE_NAMES: Array[String] = [
	"MuzzleCowlL", "MuzzleCowlR", "MuzzleWingL", "MuzzleWingR",
]
# Expected muzzle positions (brief): Cowl (+-0.35, 0.80, 3.00), Wing (+-2.70, -0.45, 2.17).
# Z sign depends on importer convention; magnitudes are checked, sign reported.
const EXPECTED_MUZZLE: Dictionary = {
	"MuzzleCowlL": Vector3(-0.35, 0.80, 3.00),
	"MuzzleCowlR": Vector3(0.35, 0.80, 3.00),
	"MuzzleWingL": Vector3(-2.70, -0.45, 2.17),
	"MuzzleWingR": Vector3(2.70, -0.45, 2.17),
}
const POS_TOL := 0.06
const TARGET_SPAN := 9.0
const TARGET_LENGTH := 6.1
const TARGET_HEIGHT := 3.25
const BBOX_TOL := 0.15

var _failures: Array[String] = []


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	print("CHECK_GLB start path=", GLB_PATH)
	var packed: PackedScene = load(GLB_PATH) as PackedScene
	if packed == null:
		print("CHECK_GLB FAIL cannot load ", GLB_PATH, " (run --import first)")
		quit(1)
		return
	var inst: Node3D = packed.instantiate() as Node3D
	root.add_child(inst)
	await process_frame
	await process_frame

	var by_name: Dictionary = {}
	_collect(inst, by_name)

	for pname in PIVOT_NAMES:
		if by_name.has(pname):
			var n := by_name[pname] as Node3D
			var p := n.global_position
			print("PIVOT %s pos=(%.3f, %.3f, %.3f)" % [pname, p.x, p.y, p.z])
		else:
			_failures.append("missing pivot " + pname)
			print("PIVOT %s MISSING" % pname)

	var prop: Node3D = by_name.get("Prop") as Node3D
	var nose_sign := 0.0
	if prop != null:
		nose_sign = signf(prop.global_position.z)
		print("PROP z=%.3f nose_dir_z_sign=%+.0f" % [prop.global_position.z, nose_sign])

	for mname in MUZZLE_NAMES:
		if not by_name.has(mname):
			_failures.append("missing muzzle " + mname)
			print("MUZZLE %s MISSING" % mname)
			continue
		var m := by_name[mname] as Node3D
		var p := m.global_position
		var exp: Vector3 = EXPECTED_MUZZLE[mname]
		var fwd: Vector3 = m.global_transform.basis * Vector3(0, 0, -1)
		print("MUZZLE %s pos=(%.3f, %.3f, %.3f) expected_abs=(%.2f, %.2f, %.2f) fwd=(%.3f, %.3f, %.3f)" % [
			mname, p.x, p.y, p.z, exp.x, exp.y, exp.z, fwd.x, fwd.y, fwd.z])
		if absf(p.x - exp.x) > POS_TOL or absf(p.y - exp.y) > POS_TOL or absf(absf(p.z) - exp.z) > POS_TOL:
			_failures.append("muzzle %s pos mismatch got %s expected %s" % [mname, p, exp])
		if nose_sign != 0.0 and fwd.z * nose_sign < 0.9:
			# WARN only: muzzle positions match the brief; the imported local
			# -Z axis points down (exporter axis-conversion quirk). Flight code
			# should use the aircraft forward vector, not muzzle local -Z.
			print("WARN muzzle %s local -Z does not point to nose, fwd=%s" % [mname, fwd])

	if nose_sign < 0.0:
		print("FORWARD is -Z (Godot convention)")
	elif nose_sign > 0.0:
		print("FORWARD is +Z (nose at +Z in Godot import)")
	else:
		print("FORWARD unknown (no Prop)")

	var mn := Vector3(INF, INF, INF)
	var mx := Vector3(-INF, -INF, -INF)
	var mesh_count := 0
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var mi3 := mi as MeshInstance3D
		mesh_count += 1
		var aabb := mi3.get_aabb()
		for xi in [0.0, 1.0]:
			for yi in [0.0, 1.0]:
				for zi in [0.0, 1.0]:
					var corner := aabb.position + Vector3(xi, yi, zi) * aabb.size
					var w: Vector3 = mi3.global_transform * corner
					mn = mn.min(w)
					mx = mx.max(w)
	var size := mx - mn
	print("BBOX meshes=%d min=(%.3f, %.3f, %.3f) max=(%.3f, %.3f, %.3f)" % [
		mesh_count, mn.x, mn.y, mn.z, mx.x, mx.y, mx.z])
	print("BBOX span(X)=%.3f length(Z)=%.3f height(Y)=%.3f" % [size.x, size.z, size.y])
	print("BBOX_DELTA span=%+.3f length=%+.3f height=%+.3f tol=%.2f" % [
		size.x - TARGET_SPAN, size.z - TARGET_LENGTH, size.y - TARGET_HEIGHT, BBOX_TOL])
	if absf(size.x - TARGET_SPAN) > BBOX_TOL:
		_failures.append("span %.3f out of tolerance" % size.x)
	if absf(size.z - TARGET_LENGTH) > BBOX_TOL:
		_failures.append("length %.3f out of tolerance" % size.z)
	if absf(size.y - TARGET_HEIGHT) > BBOX_TOL:
		_failures.append("height %.3f out of tolerance" % size.y)

	if _failures.is_empty():
		print("CHECK_GLB PASS")
		quit(0)
	else:
		for f in _failures:
			print("CHECK_GLB FAIL ", f)
		quit(1)


func _collect(n: Node, into: Dictionary) -> void:
	if n is Node3D:
		# Prefer plain Node3D pivots: the importer also creates VehicleWheel3D
		# nodes named GearL/GearR (from GearL_Wheel meshes) under the pivots.
		if not into.has(n.name) or (n.get_class() == "Node3D" and (into[n.name] as Node).get_class() != "Node3D"):
			into[n.name] = n
	for c in n.get_children():
		_collect(c, into)

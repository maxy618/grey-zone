extends SceneTree
## Magic-number audit (SPEC Rev.3 §2.1 / Gate G27). Greps gameplay scripts
## for unexplained numeric literals assigned to tunables. Allowlist: 0, 1,
## PI/unit conversions via named consts, array indices, enum values.
## Run: godot --headless --path . --script tools/magic_audit.gd
## Exit 0 = clean (or only allowlisted hits), 1 = suspicious literals found.

const GAMEPLAY_FILES: Array = [
	"res://scripts/flight/aircraft_data.gd",
	"res://scripts/flight/flight_tuning.gd",
	"res://scripts/flight/flight_model.gd",
	"res://scripts/flight/aircraft_controller.gd",
	"res://scripts/flight/ai_pilot.gd",
	"res://scripts/flight/player_input_builder.gd",
	"res://scripts/flight/surface_animator.gd",
	"res://scripts/world/play_area.gd",
]

func _init() -> void:
	var suspicious: int = 0
	for path in GAMEPLAY_FILES:
		var f: FileAccess = FileAccess.open(path, FileAccess.READ)
		if f == null:
			print("FAIL audit_missing ", path)
			suspicious += 1
			continue
		var line_no: int = 0
		while not f.eof_reached():
			var line: String = f.get_line()
			line_no += 1
			if _is_suspicious(line):
				suspicious += 1
				print("SUSPECT ", path, ":", line_no, " ", line.strip_edges())
	print("magic_audit suspicious=", suspicious)
	if suspicious == 0:
		print("PASS magic_audit")
		quit(0)
	else:
		print("FAIL magic_audit count=", suspicious)
		quit(1)

func _is_suspicious(line: String) -> bool:
	var s: String = line.strip_edges()
	if s.begins_with("#") or s.begins_with("##"):
		return false
	# strip trailing comments and string literals: numbers inside them are
	# documentation (e.g. SPEC section refs), not tunables.
	var hash_pos: int = s.find("#")
	if hash_pos >= 0:
		s = s.substr(0, hash_pos)
	var re_str := RegEx.new()
	re_str.compile('"[^"]*"')
	s = re_str.sub(s, '""', true)
	# skip const declarations (named constants are the allowed home)
	if s.begins_with("const "):
		return false
	# skip @export defaults in data resources (named fields are the home)
	if s.begins_with("@export"):
		return false
	# find bare float/int literals with decimals or large magnitudes
	var re := RegEx.new()
	re.compile("[^0-9A-Za-z_.]([0-9]+\\.[0-9]*|[0-9]{2,})\\b")
	for m in re.search_all(s):
		var tok: String = m.get_string(1)
		var v: float = tok.to_float()
		# allowlist: 0, 1, small ints (indices), PI-adjacent handled via consts
		if v == 0.0 or v == 1.0 or v == 2.0 or v == 3.0 or v == 4.0:
			continue
		if v < 10.0 and not tok.contains("."):
			continue
		# allow common true constants when named in line via const refs already filtered
		return true
	return false

extends Node3D
class_name WorldBuilder
## Процедурная карта ±2000 м: только кубы/блоки, плоские цвета палитры И-16
## из models/blender/build_i16.py. Всё строится в _ready.
##
## Производительность: одинаковые блоки одного цвета сгруппированы в
## MultiMeshInstance3D (поля, дома, деревья, горы). Коллизии — отдельные
## StaticBody3D с BoxShape3D: земля, полоса, здания, ангары, деревья,
## горы. Дороги/разметка — тонкие блоки без коллизий (лежат на земле).

# --- Область мира ---
const WORLD_HALF_M := 2000.0        # область ±2000 м по X и Z
const FIELD_CELL_M := 250.0         # размер ячейки поля (цветовая зона)
const GROUND_THICKNESS_M := 4.0     # толщина плиты земли под полями
const GROUND_TOP_Y := 0.0           # верх земли = y 0 (полоса/дороги выше на 0.05–0.3)

# --- Аэродром ---
const RUNWAY_LENGTH_M := 700.0      # ≥600 м (разбег И-16 210 м с запасом)
const RUNWAY_WIDTH_M := 40.0
const RUNWAY_CENTER := Vector3(0.0, 0.15, 0.0)   # ось X, центр мира
const RUNWAY_MARKING_W := 3.0
const TAXIWAY_LENGTH_M := 260.0
const TAXIWAY_WIDTH_M := 12.0
const TAXIWAY_CENTER := Vector3(0.0, 0.12, 70.0) # рулёжка южнее полосы (Z+)
const APRON_SIZE := Vector3(90.0, 0.24, 60.0)
const APRON_CENTER := Vector3(0.0, 0.12, 130.0)

# --- Дороги (плоские полосы) ---
const ROAD_WIDTH_M := 8.0
const ROAD_THICKNESS_M := 0.1

# --- Поселение ---
const SETTLEMENT_CENTER := Vector3(-650.0, 0.0, 450.0)
const SETTLEMENT_HOUSES := 26
const HOUSE_MIN_W := 10.0
const HOUSE_MAX_W := 18.0
const HOUSE_MIN_D := 10.0
const HOUSE_MAX_D := 16.0
const HOUSE_MIN_H := 5.0
const HOUSE_MAX_H := 11.0

# --- Растительность ---
const TREE_GROUPS := 14
const TREES_PER_GROUP_MIN := 5
const TREES_PER_GROUP_MAX := 12
const TREE_TRUNK_H := 3.0
const TREE_CROWN_SIZE := 4.0

# --- Горы по краям области (намеренная граница мира) ---
const MOUNTAIN_BAND_M := 260.0      # ширина кольца гор внутри границы
const MOUNTAIN_MIN_H := 60.0
const MOUNTAIN_MAX_H := 220.0
const MOUNTAIN_BLOCK_M := 120.0     # шаг блоков вдоль границы

# --- Палитра И-16 (models/blender/build_i16.py) + земли/дороги в том же духе ---
# Значения — те же hex, что в build_i16.py; Color8(), т.к. Color(0xRRGGBB) в Godot не RGB.
const COL_OLIVE := Color8(90, 107, 70)        # Olive 0x5A6B46
const COL_OLIVE_DARK := Color8(70, 84, 58)    # OliveDark 0x46543A
const COL_GREY_UNDER := Color8(138, 143, 140) # GreyUnder 0x8A8F8C
const COL_DARK_COWL := Color8(60, 64, 56)     # DarkCowl 0x3C4038
const COL_ENGINE := Color8(38, 40, 31)        # EngineDark 0x26281F
const COL_METAL := Color8(86, 91, 82)         # GearMetal 0x565B52
const COL_HUB := Color8(125, 130, 122)        # HubGrey 0x7D827A
const COL_REDSTAR := Color8(169, 50, 38)      # RedStar 0xA93226 (разметка/акценты)
const COL_PROP_TIP := Color8(200, 178, 90)    # PropTip 0xC8B25A (песок/полоса)
const COL_GLASS := Color8(168, 191, 194)      # GlassPale 0xA8BFC2 (лёгкий акцент крыш)

# Поля: оттенки оливкового/серо-зелёного вокруг палитры самолёта.
const FIELD_COLORS: Array[Color] = [
	Color8(90, 107, 70),   # Olive 0x5A6B46
	Color8(107, 122, 82),  # светлее Olive
	Color8(76, 92, 62),    # между Olive и OliveDark
	Color8(70, 84, 58),    # OliveDark 0x46543A
	Color8(119, 129, 95),  # выцветшее поле
	Color8(138, 143, 140), # GreyUnder 0x8A8F8C — серое поле/пустырь
	Color8(122, 122, 94),  # сухой луг
	Color8(85, 102, 63),   # тёмное поле
]

const ROAD_COLOR := Color8(110, 106, 94)       # грунтовая дорога
const ROAD_EDGE_COLOR := Color8(86, 91, 82)    # GearMetal обочина
const RUNWAY_COLOR := Color8(86, 91, 82)       # GearMetal полоса
const RUNWAY_MARK_COLOR := Color8(232, 228, 216) # светлая разметка полосы
const TAXIWAY_COLOR := Color8(76, 79, 69)
const APRON_COLOR := Color8(95, 99, 87)
const HANGAR_COLOR := Color8(70, 84, 58)       # OliveDark
const HANGAR_ROOF_COLOR := Color8(60, 64, 56)  # DarkCowl
const HOUSE_WALL_COLORS: Array[Color] = [
	Color8(138, 143, 140), # GreyUnder
	Color8(125, 130, 122), # HubGrey
	Color8(107, 122, 82),
	Color8(90, 107, 70),   # Olive
	Color8(154, 149, 132), # тёплый серый
]
const HOUSE_ROOF_COLORS: Array[Color] = [
	Color8(60, 64, 56),    # DarkCowl
	Color8(70, 84, 58),    # OliveDark
	Color8(169, 50, 38),   # RedStar приглушённый кирпич (плоский цвет)
	Color8(86, 91, 82),    # GearMetal
]
const TRUNK_COLOR := Color8(74, 56, 38)        # PropWood
const CROWN_COLORS: Array[Color] = [
	Color8(70, 84, 58),    # OliveDark
	Color8(62, 82, 50),
	Color8(85, 102, 63),
	Color8(90, 107, 70),   # Olive
]
const MOUNTAIN_COLORS: Array[Color] = [
	Color8(86, 91, 82),    # GearMetal
	Color8(70, 84, 58),    # OliveDark
	Color8(60, 64, 56),    # DarkCowl
	Color8(107, 111, 102),
	Color8(138, 143, 140), # GreyUnder — светлые вершины ступенями
]

var _rng := RandomNumberGenerator.new()
var _mats: Dictionary = {}        # Color -> StandardMaterial3D (плоский, без текстур)
var _multimeshes: Dictionary = {} # Color -> Array[Transform3D] (блоки одного цвета)


func _ready() -> void:
	_rng.seed = 1937 # год И-16; карта воспроизводима между запусками
	_build_fields()
	_build_roads()
	_build_airfield()
	_build_settlement()
	_build_trees()
	_build_mountains()
	_build_ground_collision()
	_flush_multimeshes()


# ============================================================ helpers
func _mat(color: Color) -> StandardMaterial3D:
	if _mats.has(color):
		return _mats[color]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.95
	m.metallic = 0.0
	_mats[color] = m
	return m


func _queue_block(color: Color, transform: Transform3D) -> void:
	if not _multimeshes.has(color):
		_multimeshes[color] = []
	(_multimeshes[color] as Array).append(transform)


func _block_transform(pos: Vector3, size: Vector3, yaw_deg := 0.0) -> Transform3D:
	var basis := Basis(Vector3.UP, deg_to_rad(yaw_deg)).scaled(size)
	return Transform3D(basis, pos)


## Один блок с коллизией: StaticBody3D + BoxShape3D + MeshInstance3D (куб 1×1×1).
func _solid_block(parent: Node3D, pos: Vector3, size: Vector3, color: Color, yaw_deg := 0.0) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = deg_to_rad(yaw_deg)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh_inst := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE
	cube.material = _mat(color)
	mesh_inst.mesh = cube
	mesh_inst.scale = size
	body.add_child(mesh_inst)
	parent.add_child(body)


func _flush_multimeshes() -> void:
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE
	for color in _multimeshes.keys():
		var transforms: Array = _multimeshes[color]
		if transforms.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = cube
		mm.instance_count = transforms.size()
		for i in transforms.size():
			mm.set_instance_transform(i, transforms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _mat(color)
		add_child(mmi)


# ============================================================ поля
func _build_fields() -> void:
	var cells := int(WORLD_HALF_M * 2.0 / FIELD_CELL_M)
	for ix in cells:
		for iz in cells:
			var x := -WORLD_HALF_M + FIELD_CELL_M * (float(ix) + 0.5)
			var z := -WORLD_HALF_M + FIELD_CELL_M * (float(iz) + 0.5)
			var color: Color = FIELD_COLORS[_rng.randi_range(0, FIELD_COLORS.size() - 1)]
			# Плита поля: верх на y=0, толщина вниз.
			var pos := Vector3(x, -GROUND_THICKNESS_M * 0.5, z)
			var size := Vector3(FIELD_CELL_M, GROUND_THICKNESS_M, FIELD_CELL_M)
			_queue_block(color, _block_transform(pos, size))


func _build_ground_collision() -> void:
	# Одна большая плита коллизии под всей областью (верх на y=0).
	var body := StaticBody3D.new()
	body.name = "GroundCollision"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(WORLD_HALF_M * 2.0, GROUND_THICKNESS_M, WORLD_HALF_M * 2.0)
	shape.shape = box
	shape.position = Vector3(0.0, -GROUND_THICKNESS_M * 0.5, 0.0)
	body.add_child(shape)
	add_child(body)


# ============================================================ дороги
func _road(center: Vector3, size: Vector3, yaw_deg := 0.0) -> void:
	# Обочина чуть шире и ниже, полотно дороги выше на 0.05.
	var edge := size + Vector3(2.0, 0.0, 2.0)
	_queue_block(ROAD_EDGE_COLOR, _block_transform(
		center + Vector3(0.0, 0.05, 0.0), Vector3(edge.x, ROAD_THICKNESS_M, edge.z), yaw_deg))
	_queue_block(ROAD_COLOR, _block_transform(
		center + Vector3(0.0, 0.1, 0.0), Vector3(size.x, ROAD_THICKNESS_M, size.z), yaw_deg))


func _build_roads() -> void:
	var span := WORLD_HALF_M * 2.0
	# Две продольные (вдоль X) и две поперечные (вдоль Z) дороги — крест-сетка.
	_road(Vector3(0.0, 0.0, -800.0), Vector3(span, 0.0, ROAD_WIDTH_M))
	_road(Vector3(0.0, 0.0, 800.0), Vector3(span, 0.0, ROAD_WIDTH_M))
	_road(Vector3(-800.0, 0.0, 0.0), Vector3(ROAD_WIDTH_M, 0.0, span))
	_road(Vector3(800.0, 0.0, 0.0), Vector3(ROAD_WIDTH_M, 0.0, span))
	# Дорога от аэродрома к поселению (диагональ — длинная полоса под углом).
	var from := Vector3(120.0, 0.0, 160.0)
	var to := SETTLEMENT_CENTER + Vector3(60.0, 0.0, -40.0)
	var mid := (from + to) * 0.5
	var length := from.distance_to(to)
	var yaw := rad_to_deg(atan2(from.x - to.x, from.z - to.z))
	_road(mid, Vector3(ROAD_WIDTH_M, 0.0, length), yaw)


# ============================================================ аэродром
func _build_airfield() -> void:
	var root := Node3D.new()
	root.name = "Airfield"
	add_child(root)

	# Полоса: ось X, 700×40 м, верх на y≈0.3; коллизия обязательна (разбег).
	_solid_block(root, RUNWAY_CENTER, Vector3(RUNWAY_LENGTH_M, 0.3, RUNWAY_WIDTH_M), RUNWAY_COLOR)
	# Рулёжка и перрон (тоже твёрдые плиты).
	_solid_block(root, TAXIWAY_CENTER, Vector3(TAXIWAY_LENGTH_M, 0.24, TAXIWAY_WIDTH_M), TAXIWAY_COLOR)
	_solid_block(root, APRON_CENTER, APRON_SIZE, APRON_COLOR)

	# Разметка полосы: осевая линия, торцевые полосы, пороги — светлые тонкие блоки.
	var mark_y := RUNWAY_CENTER.y + 0.15 + 0.03
	var dash_len := 30.0
	var dash_gap := 20.0
	var x := -RUNWAY_LENGTH_M * 0.5 + 25.0
	while x < RUNWAY_LENGTH_M * 0.5 - 20.0:
		_queue_block(RUNWAY_MARK_COLOR, _block_transform(
			Vector3(x, mark_y, RUNWAY_CENTER.z), Vector3(dash_len, 0.06, RUNWAY_MARKING_W)))
		x += dash_len + dash_gap
	for sx in [-1.0, 1.0]:
		# Торцевая полоса поперёк полосы.
		_queue_block(RUNWAY_MARK_COLOR, _block_transform(
			Vector3(sx * (RUNWAY_LENGTH_M * 0.5 - 12.0), mark_y, RUNWAY_CENTER.z),
			Vector3(6.0, 0.06, RUNWAY_WIDTH_M - 4.0)))
	# Боковые кромки.
	for sz in [-1.0, 1.0]:
		_queue_block(RUNWAY_MARK_COLOR, _block_transform(
			Vector3(0.0, mark_y, RUNWAY_CENTER.z + sz * (RUNWAY_WIDTH_M * 0.5 - 1.5)),
			Vector3(RUNWAY_LENGTH_M, 0.06, RUNWAY_MARKING_W)))

	# Ангары-кубы вдоль перрона: стены OliveDark, крыша DarkCowl, ворота EngineDark.
	var hangar_positions := [
		Vector3(-150.0, 0.0, 170.0), Vector3(-60.0, 0.0, 175.0), Vector3(60.0, 0.0, 175.0),
	]
	for i in hangar_positions.size():
		var p: Vector3 = hangar_positions[i]
		_solid_block(root, p + Vector3(0.0, 4.0, 0.0), Vector3(36.0, 8.0, 24.0), HANGAR_COLOR)
		_solid_block(root, p + Vector3(0.0, 9.0, 0.0), Vector3(38.0, 2.0, 26.0), HANGAR_ROOF_COLOR)
		_queue_block(COL_ENGINE, _block_transform(
			p + Vector3(0.0, 3.0, -12.2), Vector3(20.0, 6.0, 0.4)))


# ============================================================ поселение
func _build_settlement() -> void:
	var root := Node3D.new()
	root.name = "Settlement"
	add_child(root)
	for i in SETTLEMENT_HOUSES:
		var w := _rng.randf_range(HOUSE_MIN_W, HOUSE_MAX_W)
		var d := _rng.randf_range(HOUSE_MIN_D, HOUSE_MAX_D)
		var h := _rng.randf_range(HOUSE_MIN_H, HOUSE_MAX_H)
		var yaw := _rng.randf_range(0.0, 90.0)
		var p := SETTLEMENT_CENTER + Vector3(
			_rng.randf_range(-260.0, 260.0), 0.0, _rng.randf_range(-200.0, 200.0))
		var wall: Color = HOUSE_WALL_COLORS[_rng.randi_range(0, HOUSE_WALL_COLORS.size() - 1)]
		var roof: Color = HOUSE_ROOF_COLORS[_rng.randi_range(0, HOUSE_ROOF_COLORS.size() - 1)]
		_solid_block(root, p + Vector3(0.0, h * 0.5, 0.0), Vector3(w, h, d), wall, yaw)
		# Крыша — плоская плита чуть шире стен (кубический стиль, без двускатности).
		_solid_block(root, p + Vector3(0.0, h + 0.8, 0.0), Vector3(w + 2.0, 1.6, d + 2.0), roof, yaw)


# ============================================================ растительность
func _build_trees() -> void:
	var root := Node3D.new()
	root.name = "Trees"
	add_child(root)
	var placed := 0
	var attempts := 0
	while placed < TREE_GROUPS and attempts < 200:
		attempts += 1
		var center := Vector3(
			_rng.randf_range(-WORLD_HALF_M + 350.0, WORLD_HALF_M - 350.0), 0.0,
			_rng.randf_range(-WORLD_HALF_M + 350.0, WORLD_HALF_M - 350.0))
		# Не сажаем на полосе/перроне и в поселении.
		if absf(center.z) < 260.0 and absf(center.x) < 450.0:
			continue
		if center.distance_to(SETTLEMENT_CENTER) < 320.0:
			continue
		placed += 1
		var count := _rng.randi_range(TREES_PER_GROUP_MIN, TREES_PER_GROUP_MAX)
		for i in count:
			var p := center + Vector3(_rng.randf_range(-45.0, 45.0), 0.0, _rng.randf_range(-45.0, 45.0))
			var crown: Color = CROWN_COLORS[_rng.randi_range(0, CROWN_COLORS.size() - 1)]
			var crown_size := TREE_CROWN_SIZE * _rng.randf_range(0.8, 1.5)
			# Ствол — твёрдый куб (коллизия), крона — MultiMesh без коллизии (высоко).
			_solid_block(root, p + Vector3(0.0, TREE_TRUNK_H * 0.5, 0.0),
				Vector3(0.8, TREE_TRUNK_H, 0.8), TRUNK_COLOR)
			_queue_block(crown, _block_transform(
				p + Vector3(0.0, TREE_TRUNK_H + crown_size * 0.5, 0.0),
				Vector3(crown_size, crown_size, crown_size),
				_rng.randf_range(0.0, 45.0)))


# ============================================================ горы
func _build_mountains() -> void:
	var root := Node3D.new()
	root.name = "Mountains"
	add_child(root)
	var inner := WORLD_HALF_M - MOUNTAIN_BAND_M
	# Кольцо из больших ступенчатых блоков вдоль четырёх границ области.
	var steps := int(WORLD_HALF_M * 2.0 / MOUNTAIN_BLOCK_M)
	for i in steps:
		var along := -WORLD_HALF_M + MOUNTAIN_BLOCK_M * (float(i) + 0.5)
		var h_n := _rng.randf_range(MOUNTAIN_MIN_H, MOUNTAIN_MAX_H)
		var h_s := _rng.randf_range(MOUNTAIN_MIN_H, MOUNTAIN_MAX_H)
		var h_w := _rng.randf_range(MOUNTAIN_MIN_H, MOUNTAIN_MAX_H)
		var h_e := _rng.randf_range(MOUNTAIN_MIN_H, MOUNTAIN_MAX_H)
		_mountain_block(root, Vector3(along, 0.0, -inner - MOUNTAIN_BAND_M * 0.5), h_n)
		_mountain_block(root, Vector3(along, 0.0, inner + MOUNTAIN_BAND_M * 0.5), h_s)
		_mountain_block(root, Vector3(-inner - MOUNTAIN_BAND_M * 0.5, 0.0, along), h_w)
		_mountain_block(root, Vector3(inner + MOUNTAIN_BAND_M * 0.5, 0.0, along), h_e)


func _mountain_block(root: Node3D, base: Vector3, height: float) -> void:
	# Ступенчатая гора: 3 яруса, каждый уже верхнего на шаг; цвета — палитра.
	var tiers := 3
	var base_w := MOUNTAIN_BLOCK_M * 1.15
	for t in tiers:
		var frac := float(t) / float(tiers)
		var w := base_w * (1.0 - 0.28 * frac)
		var tier_h := height / float(tiers)
		var y := tier_h * (float(t) + 0.5)
		var color: Color = MOUNTAIN_COLORS[_rng.randi_range(0, MOUNTAIN_COLORS.size() - 1)]
		if t == tiers - 1:
			color = COL_GREY_UNDER # светлая вершина
		_solid_block(root, base + Vector3(0.0, y, 0.0), Vector3(w, tier_h, w), color,
			_rng.randf_range(-12.0, 12.0))

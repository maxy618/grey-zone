class_name PlayArea
extends RefCounted
## Play-area bounds — single source for M2/M4/M5 (SPEC Rev.3 §3.3, M2-owned).

const HALF_EXTENT_XZ: float = 4000.0
const MAX_ALTITUDE: float = 3500.0
const AI_MARGIN: float = 500.0
const AI_MIN_ALT: float = 250.0
const AI_MAX_ALT: float = 1600.0
const MOUNTAIN_RING_AT: float = 3800.0
const AIRFIELD_POS: Vector3 = Vector3(0, 0, 2600)
const RUNWAY_HEADING_DEG: float = 0.0
const RUNWAY_LENGTH_M: float = 800.0
const RUNWAY_WIDTH_M: float = 45.0
const PLAYER_SPAWN_POS: Vector3 = Vector3(0, 300, 2600)
const PLAYER_SPAWN_SPEED_MPS: float = 55.0
const AI_SPAWN_ALT_MIN: float = 600.0
const AI_SPAWN_ALT_MAX: float = 1200.0

static func clamp_position(p: Vector3) -> Vector3:
	return Vector3(
		clampf(p.x, -HALF_EXTENT_XZ, HALF_EXTENT_XZ),
		clampf(p.y, 0.0, MAX_ALTITUDE),
		clampf(p.z, -HALF_EXTENT_XZ, HALF_EXTENT_XZ))

static func is_inside(p: Vector3, margin: float = 0.0) -> bool:
	var lim: float = HALF_EXTENT_XZ - margin
	return absf(p.x) <= lim and absf(p.z) <= lim and p.y >= 0.0 and p.y <= MAX_ALTITUDE

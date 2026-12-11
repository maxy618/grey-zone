class_name ControlInput
extends RefCounted
## Device-agnostic control struct (SPEC Rev.3 §3.2). Player builder and AI
## builder both fill this; FlightModel never reads Input directly. AI must
## drive aircraft only through this struct.

var pitch: float = 0.0 # -1..1, +1 = NOSE-UP command (after invert_pitch mapping, SPEC Rev.3 §5)
var roll: float = 0.0 # -1..1, +1 = roll RIGHT (bank right)
var yaw: float = 0.0 # -1..1, +1 = nose RIGHT (rudder right)
var throttle: float = 0.0 # 0..1 (mouse wheel; controller owns accumulation, SPEC Rev.3 §5)
var wep: bool = false # Shift = WEP emergency power; acts only if data.has_wep (SPEC Rev.3 §4.3)
var fire: bool = false # LMB
var flap_cycle_pressed: bool = false # edge-triggered (F): Up->Combat->Take-off->Landing->Up
var gear_toggle_pressed: bool = false # edge-triggered (G), consumed by controller/model
var mouse_aim_dir: Vector3 = Vector3.FORWARD # world-space desired direction
var mouse_aim_active: bool = true

func duplicate_input() -> ControlInput:
	var c := ControlInput.new()
	c.pitch = pitch
	c.roll = roll
	c.yaw = yaw
	c.throttle = throttle
	c.wep = wep
	c.fire = fire
	c.flap_cycle_pressed = flap_cycle_pressed
	c.gear_toggle_pressed = gear_toggle_pressed
	c.mouse_aim_dir = mouse_aim_dir
	c.mouse_aim_active = mouse_aim_active
	return c

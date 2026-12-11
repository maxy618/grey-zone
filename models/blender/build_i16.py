# build_i16.py — Polikarpov I-16 Type 24, cubic (boxes-only) model.
#
# Source of truth for models/i16_type24.glb + models/blender/i16_type24.blend.
# Runnable headless:  blender.exe -b --python models/blender/build_i16.py
# Also runnable via Blender MCP exec (code string; __file__ fallback below).
#
# Dimensions (War Thunder Wiki = canonical for numbers, SPEC Rev.3 §0/§6.1):
#   span 9.0 m, length 6.1 m, height 3.25 m (visual-ref), wing chord ~1.61 m.
# Style (SPEC §6.1): EVERY part is a box / rectangular prism. No cylinders,
# discs, spheres, cones, textures. Flat materials only.
#
# Blender axes: X = right, Y = aft (nose at -Y), Z = up. Origin = CG,
# level flight attitude. The glTF exporter converts to Y-up for Godot
# (Godot: X right, Y up, Z aft, forward = -Z). Pivot names are preserved
# as node names; hinge axes/signs are Godot-side per SPEC Rev.3 §6.2
# (in Blender space the longitudinal axis is Y, NOT Z — started-file
# comments claiming otherwise were Godot-space statements, see C3/C4).
#
# Visual-QA refinements (M1 v01, photo research in
# qa/evidence/blender/i16_type24_v01/research_notes.md):
#   D1 propeller made symmetric, diameter 2.80 m (was 2.98 m asymmetric);
#   D2 stub spinner cube replaced by 3-step tapered spinner (long-chord
#      spinner visible on Type 24 photos), nose envelope kept;
#   D3 cowl outer reduced 1.55 -> 1.46 m wide (photos: cowl ring ≈
#      fuselage width, was protruding 0.21 m wider than fuselage);
#   D4 wing panels shortened so tip taper is real geometry (was a full-
#      chord panel hidden under a shorter tip box); ailerons end before
#      the tip taper; stabilizer/elevator tips stepped the same way;
#   D5 cockpit group shifted 0.25 m aft (side profiles: cockpit sits far
#      back, windscreen just ahead of the wing trailing-edge root);
#   D6 main wheels upsized 0.56 -> 0.62 m and gear doors added on struts
#      (Type 24 gear-door contour is a side-profile cue).
#   D7 (armament fix, v02): added the missing offensive armament — WT Wiki
#      unit/i-16_type24: 4 x 7.62 mm ShKAS (2 synchronized cowl guns under
#      upper-cowl blister fairings + 2 wing guns at the leading edges).
#      Barrel boxes + 4 muzzle empties (MuzzleCowlL/R, MuzzleWingL/R).
#      Root cause: armament not researched upfront in v01.
# All tunables are named constants below (SPEC §2.1 zero-magic-numbers).
#
# Demo integrity: original code written for this project.

import bpy
import math
import os
from mathutils import Vector

# ---------------------------------------------------------------- paths
try:
    _SCRIPT_PATH = os.path.abspath(__file__)
except NameError:
    _SCRIPT_PATH = r"d:\grey-zone\models\blender\build_i16.py"
SCRIPT_DIR = os.path.dirname(_SCRIPT_PATH)                      # models/blender
PROJECT_ROOT = os.path.dirname(os.path.dirname(SCRIPT_DIR))     # project root
BLEND_PATH = os.path.join(SCRIPT_DIR, "i16_type24.blend")
GLB_PATH = os.path.join(PROJECT_ROOT, "models", "i16_type24.glb")

# ------------------------------------------------- dimension constants (§2.1)
# WT Wiki canonical targets (SPEC §6.1 / Gate G4, tolerance ±0.15 m/axis).
TARGET_SPAN_M = 9.0
TARGET_LENGTH_M = 6.1
TARGET_HEIGHT_M = 3.25
BBOX_TOLERANCE_M = 0.15

MAT_ROUGHNESS = 0.9            # flat Principled materials, no textures
EMPTY_DISPLAY_SIZE_M = 0.18    # pivot empty glyph size (not exported geometry)

# Propeller (Type 24 VISh-class prop, ~2.8 m diameter; symmetric blades).
PROP_HUB = (0.0, -3.02, 0.10)  # SPEC §6.2 Prop pivot location
PROP_DIAMETER_M = 2.80
PROP_BLADE_WIDTH_M = 0.26
PROP_BLADE_THICKNESS_M = 0.07
PROP_TIP_BAND_M = 0.20         # tip segment length along the blade
PROP_BLADE_ROOT_OFFSET_M = 0.15
PROP_PLANE_Y = -3.07           # blade boxes sit just ahead of hub pivot
NOSE_TIP_Y = -3.32             # spinner tip (sets total length with rudder TE)
# Stepped spinner: (width_m, depth_m) front-to-back, tapered boxes only.
SPINNER_STEPS = ((0.13, 0.10), (0.24, 0.12), (0.36, 0.18))

# Wing: low wing, root chord 1.61 = fixed 1.30 + moving surface 0.31 (SPEC §6.1).
WING_LE_Y = -1.95
WING_FIXED_CHORD_M = 1.30
WING_SURFACE_CHORD_M = 0.31
WING_HINGE_Y = WING_LE_Y + WING_FIXED_CHORD_M          # -0.65
WING_Z = -0.45
WING_THICKNESS_M = 0.16
WING_CENTER_SPAN_M = 1.34
WING_PANEL_END_X_M = 4.14                              # taper starts here
WING_TIP_CHORD_M = 1.06                                # straight LE, swept TE
FLAP_PIVOT_X_M = 1.55                                  # SPEC §6.2
FLAP_SPAN_M = 1.65
AILERON_PIVOT_X_M = 3.35                               # SPEC §6.2
AILERON_INNER_X_M = 2.425
AILERON_OUTER_X_M = 4.05                               # ends before tip taper
SURFACE_THICKNESS_M = 0.10
WING_STAR_X_M = 2.70
WING_STAR_SIZE_M = 0.95

# Tail unit.
TAIL_Z = 0.30
HSTAB_SPAN_M = 2.90
HSTAB_CHORD_M = 0.85
HSTAB_CENTER_SPAN_M = 2.20
HSTAB_TIP_SPAN_M = 0.35
HSTAB_TIP_CHORD_M = 0.60                               # straight LE, stepped TE
HSTAB_THICKNESS_M = 0.12
ELEVATOR_HINGE_Y = 2.475                               # SPEC §6.2 Elevator pivot Y
ELEVATOR_CHORD_M = 0.28
ELEVATOR_THICKNESS_M = 0.09
FIN_LE_Y = 1.545
FIN_TOP_Z = 1.55
FIN_BOTTOM_Z = 0.35
FIN_THICKNESS_M = 0.12
RUDDER_HINGE_Y = 2.495                                 # SPEC §6.2 Rudder pivot Y
RUDDER_CHORD_M = 0.28
RUDDER_THICKNESS_M = 0.10
RUDDER_TOP_Z = 1.55
RUDDER_BOTTOM_Z = 0.39

# Radial cowl ring (box ring + corner blisters, SPEC §6.1).
COWL_CENTER_Y = -2.78
COWL_CENTER_Z = 0.10
COWL_OUTER_W_M = 1.46
COWL_OUTER_H_M = 1.36
COWL_DEPTH_M = 0.36
COWL_RING_THICK_M = 0.32

# Offensive armament (WT Wiki unit/i-16_type24: 4 x 7.62 mm ShKAS).
# 2 synchronized cowl guns under upper-cowl blister fairings (x = +/-0.35 m,
# SPEC Rev.3 section 7.1), barrels stopping aft of the prop disc plane
# (blade rear face y=-3.035) so the rotating blades clear them visually.
# 2 wing guns, one per outer wing panel at the leading edge (x = +/-2.70 m,
# ~60% semispan per photo references). Muzzle empties sit at barrel tips,
# rotated so local -Z points Blender -Y (forward) -> Godot -Z after Y-up.
COWL_GUN_X_M = 0.35
COWL_FAIRING_SIZE = (0.22, 0.48, 0.12)
COWL_FAIRING_CENTER_Y = -2.68
COWL_FAIRING_CENTER_Z = 0.80
COWL_BARREL_SIZE = (0.07, 0.20, 0.07)
COWL_BARREL_TIP_Y = -3.00
COWL_BARREL_CENTER_Z = COWL_FAIRING_CENTER_Z
# Wing guns (leading edge y = WING_LE_Y = -1.95).
WING_GUN_X_M = 2.70
WING_GUN_SLEEVE_SIZE = (0.12, 0.20, 0.12)
WING_GUN_SLEEVE_CENTER_Y = WING_LE_Y + 0.02
WING_BARREL_SIZE = (0.07, 0.30, 0.07)
WING_BARREL_TIP_Y = WING_LE_Y - 0.22
MUZZLE_NAMES = ("MuzzleCowlL", "MuzzleCowlR", "MuzzleWingL", "MuzzleWingR")
MUZZLE_FORWARD_ROT_X_DEG = -90.0   # empty local -Z -> Blender -Y (forward)

# Cockpit group aft shift vs started file (D5, photo research).
COCKPIT_AFT_SHIFT_M = 0.25

# Main landing gear (inward-retract pivots, SPEC §6.2).
GEAR_PIVOT_X_M = 1.05
GEAR_PIVOT_Y = -1.55
GEAR_PIVOT_Z = -0.50
GEAR_STRUT_SIZE = (0.17, 0.24, 0.76)
GEAR_STRUT_CENTER_Z = -0.88
GEAR_WHEEL_CENTER_Y = -1.59
GEAR_WHEEL_CENTER_Z = -1.37
GEAR_WHEEL_SIZE_M = 0.62                               # D6 (was 0.56)
GEAR_DOOR_SIZE = (0.04, 0.52, 0.72)
GEAR_DOOR_CENTER_Z = -0.92
GEAR_DOOR_X_OFFSET_M = 0.16                            # outboard of strut

# Fixed tailwheel (Type 24 cue; earlier types had a skid).
TAILWHEEL_PIVOT = (0.0, 2.42, -0.02)                   # SPEC §6.2 GearTail

# Fuselage stations: (name, center, size) stepped boxes, nose -> tail.
FUSE_STATIONS = (
    ("FuselageEngineMount", (0.0, -2.30, 0.10), (1.28, 0.75, 1.28)),
    ("FuselageMid",         (0.0, -1.60, 0.06), (1.34, 0.85, 1.24)),
    ("FuselageCockpit",     (0.0, -0.45, 0.02), (1.24, 1.35, 1.14)),
    ("FuselageRear1",       (0.0,  0.42, 0.06), (1.04, 0.95, 0.94)),
    ("FuselageRear2",       (0.0,  1.32, 0.14), (0.78, 0.95, 0.72)),
    ("FuselageTail",        (0.0,  2.18, 0.20), (0.52, 0.85, 0.52)),
)
BELLY_PAN = ("BellyPan", (0.0, -1.35, -0.52), (1.05, 1.70, 0.30))
SPINE_FAIRING = ("SpineFairing", (0.0, 0.85, 0.52), (0.44, 1.50, 0.22))

# Cockpit detail boxes BEFORE the aft shift (shift applied in build()).
COCKPIT_DETAILS = (
    # name, center, size, material key, rot_deg
    ("CockpitOpening",  (0.0, -0.62, 0.53), (0.82, 1.00, 0.16), "COCKPIT", (0.0, 0.0, 0.0)),
    ("CockpitCoamingF", (0.0, -1.10, 0.58), (0.90, 0.08, 0.07), "OLIVE_DARK", (0.0, 0.0, 0.0)),
    ("CockpitCoamingR", (0.0, -0.14, 0.58), (0.90, 0.08, 0.07), "OLIVE_DARK", (0.0, 0.0, 0.0)),
    ("SeatBack",        (0.0, -0.22, 0.52), (0.58, 0.16, 0.55), "SEAT", (0.0, 0.0, 0.0)),
    ("Headrest",        (0.0,  0.02, 0.72), (0.40, 0.15, 0.38), "OLIVE_DARK", (0.0, 0.0, 0.0)),
    ("Windscreen",      (0.0, -1.12, 0.70), (0.78, 0.07, 0.34), "GLASS", (-18.0, 0.0, 0.0)),
    ("InstrumentPanel", (0.0, -0.98, 0.52), (0.66, 0.09, 0.30), "COCKPIT", (0.0, 0.0, 0.0)),
    ("GunsightPost",    (0.0, -1.02, 0.72), (0.08, 0.08, 0.18), "ENGINE", (0.0, 0.0, 0.0)),
)
WINDSCREEN_TILT_DEG = -18.0

PIVOT_NAMES = ("Prop", "FlapL", "FlapR", "AileronL", "AileronR",
               "Elevator", "Rudder", "GearL", "GearR", "GearTail")

# ---------------------------------------------------------------- materials
def _lin(hexrgb):
    """sRGB hex int -> linear RGB tuple for Principled BSDF."""
    r = ((hexrgb >> 16) & 255) / 255.0
    g = ((hexrgb >> 8) & 255) / 255.0
    b = (hexrgb & 255) / 255.0
    def f(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)

def mat(name, hexrgb, roughness=MAT_ROUGHNESS):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = _lin(hexrgb)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = 0.0
    return m

OLIVE      = mat("Olive",      0x5A6B46)   # airframe green (SPEC §6.1)
OLIVE_DARK = mat("OliveDark",  0x46543A)
GREY       = mat("GreyUnder",  0x8A8F8C)   # underside grey
DARK_COWL  = mat("DarkCowl",   0x3C4038)
ENGINE     = mat("EngineDark", 0x26281F)
TIRE       = mat("Tire",       0x232323)
METAL      = mat("GearMetal",  0x565B52)
HUB        = mat("HubGrey",    0x7D827A)
COCKPIT    = mat("CockpitDark",0x191B16)
SEAT       = mat("SeatGreen",  0x4E5A44)
GLASS      = mat("GlassPale",  0xA8BFC2)
REDSTAR    = mat("RedStar",    0xA93226)
PROPWOOD   = mat("PropWood",   0x4A3826)
PROPTIP    = mat("PropTip",    0xC8B25A)
EXHAUST    = mat("Exhaust",    0x4A3B2E)
MATERIALS_BY_KEY = {
    "OLIVE": OLIVE, "OLIVE_DARK": OLIVE_DARK, "GREY": GREY,
    "DARK_COWL": DARK_COWL, "ENGINE": ENGINE, "TIRE": TIRE,
    "METAL": METAL, "HUB": HUB, "COCKPIT": COCKPIT, "SEAT": SEAT,
    "GLASS": GLASS, "REDSTAR": REDSTAR, "PROPWOOD": PROPWOOD,
    "PROPTIP": PROPTIP, "EXHAUST": EXHAUST,
}

# ---------------------------------------------------------------- helpers
def clear_scene():
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    for block in (bpy.data.meshes, bpy.data.cameras, bpy.data.lights):
        for item in list(block):
            if item.users == 0:
                block.remove(item)

def box(name, center, size, material, parent=None, rot_deg=(0.0, 0.0, 0.0)):
    """Create one box. center/size in Blender world coords (or parent-local
    offset coords when parent is given: pass center relative to pivot)."""
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=center)
    obj = bpy.context.active_object
    obj.name = name
    obj.dimensions = size
    if rot_deg != (0.0, 0.0, 0.0):
        obj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.select_set(False)
    if material:
        obj.data.materials.append(material)
    if parent is not None:
        obj.parent = parent
        # pivots are unrotated at build time -> local = world - pivot loc
        obj.location = Vector(center) - parent.location
    return obj

def pivot(name, location, rot_deg=(0.0, 0.0, 0.0)):
    bpy.ops.object.empty_add(type='PLAIN_AXES', location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.empty_display_size = EMPTY_DISPLAY_SIZE_M
    if rot_deg != (0.0, 0.0, 0.0):
        obj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
    return obj

# ---------------------------------------------------------------- build
def build():
    clear_scene()

    # ---- fuselage: stepped boxes, short stubby taper toward tail ----
    for name, center, size in FUSE_STATIONS:
        box(name, center, size, OLIVE)
    box(BELLY_PAN[0], BELLY_PAN[1], BELLY_PAN[2], GREY)
    box(SPINE_FAIRING[0], SPINE_FAIRING[1], SPINE_FAIRING[2], OLIVE)

    # ---- cockpit: dark inset, seat, headrest, windscreen (D5 aft shift) ----
    for name, center, size, mat_key, rot in COCKPIT_DETAILS:
        shifted = (center[0], center[1] + COCKPIT_AFT_SHIFT_M, center[2])
        box(name, shifted, size, MATERIALS_BY_KEY[mat_key], rot_deg=rot)

    # ---- radial cowl: box ring + corner blisters (SPEC §6.1, D3 size) ----
    half_w = COWL_OUTER_W_M / 2.0
    half_h = COWL_OUTER_H_M / 2.0
    ring_t = COWL_RING_THICK_M
    side_x = half_w - ring_t / 2.0
    top_z = COWL_CENTER_Z + half_h - ring_t / 2.0
    bot_z = COWL_CENTER_Z - half_h + ring_t / 2.0
    box("CowlTop",    (0.0, COWL_CENTER_Y, top_z), (COWL_OUTER_W_M, COWL_DEPTH_M, ring_t), DARK_COWL)
    box("CowlBottom", (0.0, COWL_CENTER_Y, bot_z), (COWL_OUTER_W_M, COWL_DEPTH_M, ring_t), DARK_COWL)
    box("CowlSideL",  (-side_x, COWL_CENTER_Y, COWL_CENTER_Z),
        (ring_t, COWL_DEPTH_M, COWL_OUTER_H_M - 2.0 * ring_t), DARK_COWL)
    box("CowlSideR",  ( side_x, COWL_CENTER_Y, COWL_CENTER_Z),
        (ring_t, COWL_DEPTH_M, COWL_OUTER_H_M - 2.0 * ring_t), DARK_COWL)
    for sx in (-1, 1):
        for sz in (-1, 1):
            box("CowlBlist_%d_%d" % (sx, sz),
                (sx * side_x, COWL_CENTER_Y, COWL_CENTER_Z + sz * (half_h - ring_t / 2.0)),
                (ring_t, COWL_DEPTH_M + 0.02, ring_t), DARK_COWL)
    box("EngineCrankcase", (0.0, -2.84, COWL_CENTER_Z), (0.92, 0.16, 0.92), ENGINE)
    box("OilCoolerScoop",  (0.0, -2.80, -0.66), (0.52, 0.42, 0.28), DARK_COWL)
    box("ExhaustL", (-0.68, -2.42, -0.18), (0.16, 0.55, 0.20), EXHAUST)
    box("ExhaustR", ( 0.68, -2.42, -0.18), (0.16, 0.55, 0.20), EXHAUST)

    # ---- armament (D7): 2 synchronized cowl ShKAS + 2 wing ShKAS ----
    # Cowl guns: blister fairings on CowlTop (receivers hidden inside),
    # barrel boxes protruding forward, tips aft of the prop disc plane.
    cowl_barrel_center_y = COWL_BARREL_TIP_Y + COWL_BARREL_SIZE[1] / 2.0
    for sx, tag in ((-1, "L"), (1, "R")):
        box("GunFairingCowl" + tag,
            (sx * COWL_GUN_X_M, COWL_FAIRING_CENTER_Y, COWL_FAIRING_CENTER_Z),
            COWL_FAIRING_SIZE, DARK_COWL)
        box("GunBarrelCowl" + tag,
            (sx * COWL_GUN_X_M, cowl_barrel_center_y, COWL_BARREL_CENTER_Z),
            COWL_BARREL_SIZE, METAL)
        pivot("MuzzleCowl" + tag,
              (sx * COWL_GUN_X_M, COWL_BARREL_TIP_Y, COWL_BARREL_CENTER_Z),
              rot_deg=(MUZZLE_FORWARD_ROT_X_DEG, 0.0, 0.0))
    # Wing guns: sleeve fairing embedded in the leading edge, barrel ahead.
    wing_barrel_center_y = WING_BARREL_TIP_Y + WING_BARREL_SIZE[1] / 2.0
    for sx, tag in ((-1, "L"), (1, "R")):
        box("GunSleeveWing" + tag,
            (sx * WING_GUN_X_M, WING_GUN_SLEEVE_CENTER_Y, WING_Z),
            WING_GUN_SLEEVE_SIZE, OLIVE_DARK)
        box("GunBarrelWing" + tag,
            (sx * WING_GUN_X_M, wing_barrel_center_y, WING_Z),
            WING_BARREL_SIZE, METAL)
        pivot("MuzzleWing" + tag,
              (sx * WING_GUN_X_M, WING_BARREL_TIP_Y, WING_Z),
              rot_deg=(MUZZLE_FORWARD_ROT_X_DEG, 0.0, 0.0))

    # ---- prop: pivot at hub (D1 symmetric 2.80 m, D2 stepped spinner) ----
    # Spin axis: Blender longitudinal = Y; Godot local Z after export (§6.2).
    prop = pivot("Prop", PROP_HUB)
    radius = PROP_DIAMETER_M / 2.0
    tip_center_off = radius - PROP_TIP_BAND_M / 2.0
    main_root = PROP_BLADE_ROOT_OFFSET_M
    main_tip = radius - PROP_TIP_BAND_M
    main_center_off = (main_root + main_tip) / 2.0
    main_len = main_tip - main_root
    for sign, tag in ((1, "1"), (-1, "2")):
        box("Blade" + tag,
            (0.0, PROP_PLANE_Y, PROP_HUB[2] + sign * main_center_off),
            (PROP_BLADE_WIDTH_M, PROP_BLADE_THICKNESS_M, main_len),
            PROPWOOD, parent=prop)
        box("BladeTip" + tag,
            (0.0, PROP_PLANE_Y, PROP_HUB[2] + sign * tip_center_off),
            (PROP_BLADE_WIDTH_M + 0.01, PROP_BLADE_THICKNESS_M + 0.005, PROP_TIP_BAND_M),
            PROPTIP, parent=prop)
    # Stepped spinner built backward from the nose tip.
    cursor_y = NOSE_TIP_Y
    for i, (w, d) in enumerate(SPINNER_STEPS):
        box("SpinnerStep%d" % i, (0.0, cursor_y + d / 2.0, PROP_HUB[2]),
            (w, d, w), OLIVE_DARK, parent=prop)
        cursor_y += d

    # ---- wing: low wing, fixed panels + separate flap/aileron surfaces ----
    # Fixed chord 1.30 (LE y=-1.95 -> hinge y=-0.65); surfaces add 0.31 aft.
    # D4: panels end at ±4.14; tip boxes carry the taper (straight LE).
    panel_center_y = WING_LE_Y + WING_FIXED_CHORD_M / 2.0
    panel_inner_x = WING_CENTER_SPAN_M / 2.0
    panel_len = WING_PANEL_END_X_M - panel_inner_x
    panel_center_x = panel_inner_x + panel_len / 2.0
    tip_center_x = (WING_PANEL_END_X_M + TARGET_SPAN_M / 2.0) / 2.0
    tip_len = TARGET_SPAN_M / 2.0 - WING_PANEL_END_X_M
    tip_center_y = WING_LE_Y + WING_TIP_CHORD_M / 2.0
    box("WingCenter", (0.0, panel_center_y, WING_Z),
        (WING_CENTER_SPAN_M, WING_FIXED_CHORD_M, WING_THICKNESS_M), OLIVE)
    for sx, tag in ((-1, "L"), (1, "R")):
        box("WingPanel" + tag, (sx * panel_center_x, panel_center_y, WING_Z),
            (panel_len, WING_FIXED_CHORD_M, WING_THICKNESS_M), OLIVE)
        box("WingTip" + tag, (sx * tip_center_x, tip_center_y, WING_Z),
            (tip_len, WING_TIP_CHORD_M, WING_THICKNESS_M - 0.01), OLIVE)
        box("WingUnder" + tag, (sx * panel_center_x, panel_center_y,
                                WING_Z - WING_THICKNESS_M / 2.0 - 0.015),
            (panel_len - 0.02, WING_FIXED_CHORD_M - 0.02, 0.035), GREY)
        box("WingStar" + tag, (sx * WING_STAR_X_M, WING_LE_Y + 0.63,
                               WING_Z + WING_THICKNESS_M / 2.0 + 0.015),
            (WING_STAR_SIZE_M, WING_STAR_SIZE_M, 0.03), REDSTAR)

    surface_center_y = WING_HINGE_Y + WING_SURFACE_CHORD_M / 2.0
    flap_l = pivot("FlapL", (-FLAP_PIVOT_X_M, WING_HINGE_Y, WING_Z))
    box("FlapSurfaceL", (-FLAP_PIVOT_X_M, surface_center_y, WING_Z),
        (FLAP_SPAN_M, WING_SURFACE_CHORD_M, SURFACE_THICKNESS_M), OLIVE, parent=flap_l)
    flap_r = pivot("FlapR", (FLAP_PIVOT_X_M, WING_HINGE_Y, WING_Z))
    box("FlapSurfaceR", (FLAP_PIVOT_X_M, surface_center_y, WING_Z),
        (FLAP_SPAN_M, WING_SURFACE_CHORD_M, SURFACE_THICKNESS_M), OLIVE, parent=flap_r)

    ail_center_x = (AILERON_INNER_X_M + AILERON_OUTER_X_M) / 2.0
    ail_span = AILERON_OUTER_X_M - AILERON_INNER_X_M
    ail_l = pivot("AileronL", (-AILERON_PIVOT_X_M, WING_HINGE_Y, WING_Z))
    box("AileronSurfaceL", (-ail_center_x, surface_center_y, WING_Z),
        (ail_span, WING_SURFACE_CHORD_M, SURFACE_THICKNESS_M), OLIVE, parent=ail_l)
    ail_r = pivot("AileronR", (AILERON_PIVOT_X_M, WING_HINGE_Y, WING_Z))
    box("AileronSurfaceR", (ail_center_x, surface_center_y, WING_Z),
        (ail_span, WING_SURFACE_CHORD_M, SURFACE_THICKNESS_M), OLIVE, parent=ail_r)

    # ---- tail: stabilizer + elevator, fin + rudder, fixed tailwheel (D4 steps) ----
    hstab_le_y = ELEVATOR_HINGE_Y - HSTAB_CHORD_M
    hstab_center_y = hstab_le_y + HSTAB_CHORD_M / 2.0
    hstab_tip_center_x = HSTAB_CENTER_SPAN_M / 2.0 + HSTAB_TIP_SPAN_M / 2.0
    hstab_tip_center_y = hstab_le_y + HSTAB_TIP_CHORD_M / 2.0
    hstab_tip_te_y = hstab_le_y + HSTAB_TIP_CHORD_M
    under_z = TAIL_Z - HSTAB_THICKNESS_M / 2.0 - 0.015
    box("HStab", (0.0, hstab_center_y, TAIL_Z),
        (HSTAB_CENTER_SPAN_M, HSTAB_CHORD_M, HSTAB_THICKNESS_M), OLIVE)
    box("HStabUnder", (0.0, hstab_center_y, under_z),
        (HSTAB_CENTER_SPAN_M - 0.02, HSTAB_CHORD_M - 0.02, 0.03), GREY)
    for sx in (-1, 1):
        box("HStabTip_%d" % sx, (sx * hstab_tip_center_x, hstab_tip_center_y, TAIL_Z),
            (HSTAB_TIP_SPAN_M, HSTAB_TIP_CHORD_M, HSTAB_THICKNESS_M - 0.01), OLIVE)
    elev = pivot("Elevator", (0.0, ELEVATOR_HINGE_Y, TAIL_Z))
    box("ElevatorSurface", (0.0, ELEVATOR_HINGE_Y + ELEVATOR_CHORD_M / 2.0, TAIL_Z),
        (HSTAB_CENTER_SPAN_M, ELEVATOR_CHORD_M, ELEVATOR_THICKNESS_M), OLIVE, parent=elev)
    for sx in (-1, 1):
        box("ElevatorTip_%d" % sx,
            (sx * hstab_tip_center_x, hstab_tip_te_y + ELEVATOR_CHORD_M / 2.0, TAIL_Z),
            (HSTAB_TIP_SPAN_M, ELEVATOR_CHORD_M, ELEVATOR_THICKNESS_M), OLIVE, parent=elev)

    fin_center_y = FIN_LE_Y + (RUDDER_HINGE_Y - FIN_LE_Y) / 2.0
    fin_center_z = (FIN_BOTTOM_Z + FIN_TOP_Z) / 2.0
    box("Fin", (0.0, fin_center_y, fin_center_z),
        (FIN_THICKNESS_M, RUDDER_HINGE_Y - FIN_LE_Y, FIN_TOP_Z - FIN_BOTTOM_Z), OLIVE)
    box("FinStarL", (-0.075, fin_center_y, 1.05), (0.03, 0.55, 0.55), REDSTAR)
    box("FinStarR", ( 0.075, fin_center_y, 1.05), (0.03, 0.55, 0.55), REDSTAR)
    rud = pivot("Rudder", (0.0, RUDDER_HINGE_Y, 0.95))
    box("RudderSurface", (0.0, RUDDER_HINGE_Y + RUDDER_CHORD_M / 2.0,
                          (RUDDER_BOTTOM_Z + RUDDER_TOP_Z) / 2.0),
        (RUDDER_THICKNESS_M, RUDDER_CHORD_M, RUDDER_TOP_Z - RUDDER_BOTTOM_Z),
        OLIVE, parent=rud)

    gear_tail = pivot("GearTail", TAILWHEEL_PIVOT)  # fixed, static (SPEC §6.2)
    box("TailStrut", (0.0, 2.45, -0.30), (0.10, 0.12, 0.48), METAL, parent=gear_tail)
    box("TailWheel", (0.0, 2.50, -0.58), (0.14, 0.26, 0.26), TIRE, parent=gear_tail)

    # ---- main gear: inward-retract pivots at wing underside bays ----
    # Children hang down (-Z local). Retract rotation is Godot-side about
    # the longitudinal axis (Godot local Z after export, SPEC §6.2):
    # GearL +90deg, GearR -90deg swings wheels toward the centerline.
    for sx, tag in ((-1, "L"), (1, "R")):
        gear = pivot("Gear" + tag, (sx * GEAR_PIVOT_X_M, GEAR_PIVOT_Y, GEAR_PIVOT_Z))
        box("Gear%s_Strut" % tag,
            (sx * GEAR_PIVOT_X_M, GEAR_PIVOT_Y, GEAR_STRUT_CENTER_Z),
            GEAR_STRUT_SIZE, METAL, parent=gear)
        box("Gear%s_Wheel" % tag,
            (sx * GEAR_PIVOT_X_M, GEAR_WHEEL_CENTER_Y, GEAR_WHEEL_CENTER_Z),
            (0.26, GEAR_WHEEL_SIZE_M, GEAR_WHEEL_SIZE_M), TIRE, parent=gear)
        box("Gear%s_Hub" % tag,
            (sx * GEAR_PIVOT_X_M, GEAR_WHEEL_CENTER_Y, GEAR_WHEEL_CENTER_Z),
            (0.28, 0.32, 0.32), HUB, parent=gear)
        box("Gear%s_Door" % tag,
            (sx * (GEAR_PIVOT_X_M + GEAR_DOOR_X_OFFSET_M), GEAR_PIVOT_Y, GEAR_DOOR_CENTER_Z),
            GEAR_DOOR_SIZE, OLIVE_DARK, parent=gear)

    # ---- measure + save + export ----
    bpy.context.view_layer.update()
    mins = Vector((1e9, 1e9, 1e9))
    maxs = Vector((-1e9, -1e9, -1e9))
    for obj in bpy.context.scene.objects:
        if obj.type != 'MESH':
            continue
        for corner in obj.bound_box:
            w = obj.matrix_world @ Vector(corner)
            mins = Vector(map(min, mins, w))
            maxs = Vector(map(max, maxs, w))
    span = maxs.x - mins.x
    length = maxs.y - mins.y
    height = maxs.z - mins.z
    print("I16_BBOX span=%.3f length=%.3f height=%.3f" % (span, length, height))
    print("I16_BBOX_MIN x=%.3f y=%.3f z=%.3f" % (mins.x, mins.y, mins.z))
    print("I16_BBOX_MAX x=%.3f y=%.3f z=%.3f" % (maxs.x, maxs.y, maxs.z))
    print("I16_BBOX_DELTA span=%.3f length=%.3f height=%.3f tol=%.3f" % (
        span - TARGET_SPAN_M, length - TARGET_LENGTH_M,
        height - TARGET_HEIGHT_M, BBOX_TOLERANCE_M))
    for pname in PIVOT_NAMES:
        pobj = bpy.data.objects.get(pname)
        if pobj is None:
            print("I16_PIVOT_MISSING %s" % pname)
        else:
            ploc = pobj.location
            print("I16_PIVOT %s x=%.3f y=%.3f z=%.3f" % (pname, ploc.x, ploc.y, ploc.z))
    for mname in MUZZLE_NAMES:
        mobj = bpy.data.objects.get(mname)
        if mobj is None:
            print("I16_MUZZLE_MISSING %s" % mname)
        else:
            mloc = mobj.matrix_world.translation
            mfwd = mobj.matrix_world.to_3x3() @ Vector((0.0, 0.0, -1.0))
            print("I16_MUZZLE %s x=%.3f y=%.3f z=%.3f fwd=(%.3f,%.3f,%.3f)" % (
                mname, mloc.x, mloc.y, mloc.z, mfwd.x, mfwd.y, mfwd.z))

    os.makedirs(os.path.dirname(GLB_PATH), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
    bpy.ops.export_scene.gltf(
        filepath=GLB_PATH,
        export_format='GLB',
        export_apply=True,
        export_yup=True,
        export_materials='EXPORT',
    )
    print("I16_SAVED blend=%s glb=%s" % (BLEND_PATH, GLB_PATH))

build()

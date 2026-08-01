import bpy, bmesh, math, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import (new_material, new_textured_material, clear_scene, add_box,
                     finish_object, setup_camera_and_lights, render_to,
                     export_glb, world_bounds, add_scale_reference)

TEX_DIR = "/run/media/udc/Files/hellosalman/assets/textures"
UV_SCALE = 1.0  # 1 texture tile per world meter, matches gen_textures.py

RENDER_DIR = "/tmp/claude-1000/-run-media-udc-Files-hellosalman/5c048acb-a070-4805-91d7-1b8f048a74c1/scratchpad/renders"
MODELS_DIR = "/run/media/udc/Files/hellosalman/assets/models"
# Exported as separate .glb files (one per tier) rather than one combined
# file, since Godot's ext_resource instancing pulls in an entire PackedScene
# root -- a single multi-tier glb couldn't be split back apart per-
# StaticBody3D in the .tscn without the editor.
NUM_TIERS = 5
TIER_GLBS = [os.path.join(MODELS_DIR, f"salman_house_tier{i+1}.glb") for i in range(NUM_TIERS)]

WALL_T = 0.2
DOOR_W, DOOR_H = 0.95, 2.05
WIN_W, WIN_H, SILL_H = 1.1, 1.4, 1.0

# A big, multi-floor, heavily-windowed tower -- much larger footprint/height
# than the original 3-tier version. Each tier shrinks slightly going up for
# a tapering silhouette; window counts per wall side scale with wall length.
TIERS = [
    dict(w=9.0, h=3.4, d=8.0, door=True, win_front=2, win_side=3),
    dict(w=7.5, h=3.2, d=7.0, door=False, win_front=2, win_side=2),
    dict(w=6.5, h=3.0, d=6.0, door=False, win_front=2, win_side=2),
    dict(w=5.5, h=2.8, d=5.0, door=False, win_front=1, win_side=2),
    dict(w=4.0, h=2.6, d=4.0, door=False, win_front=1, win_side=1),
]

# Per-tier bend/twist amounts -- increasing with height for a chaotic,
# top-heavy "leaning tower of wrongness" silhouette. Kept modest relative
# to the much bigger tier sizes now so upper floors stay readable/climbable.
CURVE_PARAMS = [
    dict(bend=6, twist=4),
    dict(bend=10, twist=8),
    dict(bend=15, twist=12),
    dict(bend=20, twist=16),
    dict(bend=26, twist=22),
]


def _wall_gaps(length, height, door_w, windows, win_w, win_h, sill_h):
    """Compute (center_u, width, bottom, top) rectangular openings along a
    wall of the given length: an optional centered door (full height from
    the floor) plus evenly-spaced windows, skipping any that would overlap
    the door.
    """
    gaps = []
    if door_w:
        gaps.append((0.0, door_w, 0.0, height * 0.78))
    if windows > 0:
        bay = length / (windows + 1)
        half = length / 2.0
        for i in range(windows):
            u = -half + bay * (i + 1)
            if door_w and abs(u) < door_w / 2.0 + win_w / 2.0 + 0.2:
                continue
            gaps.append((u, win_w, sill_h, sill_h + win_h))
    return gaps


def build_wall_run(bm, mat_wall, axis, length, height, thickness, pos_perp, gaps):
    """Build a wall as a strip of full-height pillars around each opening,
    plus sill/header bands over each opening -- the same box-segment trick
    used for the door in the original version, generalized to N gaps
    (windows + door) so no boolean modifier is needed.

    axis='x': wall runs along local X, thickness along Z at z=pos_perp.
    axis='z': wall runs along local Z, thickness along X at x=pos_perp.
    """
    half = length / 2.0

    def box(u_c, u_w, y_c, y_h):
        if u_w <= 0.001 or y_h <= 0.001:
            return
        if axis == 'x':
            add_box(bm, mat_wall, (u_c, y_c, pos_perp), (u_w, y_h, thickness), uv_scale=UV_SCALE)
        else:
            add_box(bm, mat_wall, (pos_perp, y_c, u_c), (thickness, y_h, u_w), uv_scale=UV_SCALE)

    gaps_sorted = sorted(gaps, key=lambda g: g[0])
    cursor = -half
    for gc, gw, gb, gt in gaps_sorted:
        gl, gr = gc - gw / 2.0, gc + gw / 2.0
        box((cursor + gl) / 2.0, gl - cursor, height / 2.0, height)  # pillar before gap
        box(gc, gw, gb / 2.0, gb)                                    # sill band
        box(gc, gw, gt + (height - gt) / 2.0, height - gt)           # header band
        cursor = gr
    box((cursor + half) / 2.0, half - cursor, height / 2.0, height)  # trailing pillar


def build_tier(bm, mats, w, d, h, door, win_front, win_side, parapet_h=0.2, parapet_t=0.12, has_floor_plate=True):
    M_WALL, M_TRIM, M_ROOF = mats
    hw, hd = w / 2.0, d / 2.0

    front_gaps = _wall_gaps(w, h, DOOR_W if door else None, win_front, WIN_W, WIN_H, SILL_H)
    back_gaps = _wall_gaps(w, h, None, win_front, WIN_W, WIN_H, SILL_H)
    side_gaps = _wall_gaps(d, h, None, win_side, WIN_W, WIN_H, SILL_H)

    build_wall_run(bm, M_WALL, 'x', w, h, WALL_T, hd - WALL_T / 2.0, front_gaps)
    build_wall_run(bm, M_WALL, 'x', w, h, WALL_T, -hd + WALL_T / 2.0, back_gaps)
    build_wall_run(bm, M_WALL, 'z', d, h, WALL_T, -hw + WALL_T / 2.0, side_gaps)
    build_wall_run(bm, M_WALL, 'z', d, h, WALL_T, hw - WALL_T / 2.0, side_gaps)

    # Floor / walkable roof slab (closes the top so it reads as standable).
    add_box(bm, M_ROOF, (0, h - 0.05, 0), (w, 0.1, d))
    # Low parapet lip around the edge so the walkable tier top reads clearly.
    add_box(bm, M_TRIM, (0, h + parapet_h / 2.0, hd - parapet_t / 2.0), (w, parapet_h, parapet_t))
    add_box(bm, M_TRIM, (0, h + parapet_h / 2.0, -hd + parapet_t / 2.0), (w, parapet_h, parapet_t))
    add_box(bm, M_TRIM, (-hw + parapet_t / 2.0, h + parapet_h / 2.0, 0), (parapet_t, parapet_h, d))
    add_box(bm, M_TRIM, (hw - parapet_t / 2.0, h + parapet_h / 2.0, 0), (parapet_t, parapet_h, d))
    # Base floor plate at y=0 so the tier isn't open-bottomed -- only tier 1
    # actually has interior/door access, so upper tiers skip this: it would
    # otherwise sit almost exactly coincident with the roof slab of the
    # tier below (which is what the player actually stands on when
    # climbing), and since each tier gets its own independent bend/twist
    # deform, those two near-coplanar surfaces don't stay perfectly
    # aligned -- producing the flickering z-fighting seen in-game.
    if has_floor_plate:
        add_box(bm, M_ROOF, (0, 0.03, 0), (w, 0.06, d))


def apply_curvy_deform_bm(bm, height, bend_deg, twist_deg):
    """Bend + twist the mesh around its local Y (height) axis by directly
    displacing bmesh vertices with plain trig -- deliberately NOT using
    bpy.ops.object.mode_set / mesh.subdivide / modifier_apply, since those
    operators expect an active window/screen context that doesn't exist in
    `blender --background` mode and were observed to hang/crash headless.
    Pure bmesh + math has no such dependency.

    The deform parameter t = y/height starts at 0 at the base (built at
    y=0), so the footprint stays anchored there while the top leans
    (bend) and rotates (twist) -- keeping each tier's walkable floor
    readable despite the warped walls.
    """
    bend_rad = math.radians(bend_deg)
    twist_rad = math.radians(twist_deg)
    for v in bm.verts:
        t = max(0.0, min(1.0, v.co.y / height))
        theta = twist_rad * t
        x, z = v.co.x, v.co.z
        ct, st = math.cos(theta), math.sin(theta)
        nx = x * ct - z * st
        nz = x * st + z * ct
        lean = math.sin(bend_rad * t) * height
        v.co.x = nx + lean
        v.co.z = nz


def build_house():
    clear_scene()

    wall_mat = new_textured_material("SickWall", f"{TEX_DIR}/salman_panel.png", rough=0.9)
    trim_mat = new_material("SickTrim", (0.3, 0.32, 0.28), rough=0.8)
    roof_mat = new_material("SickRoof", (0.25, 0.27, 0.24), rough=0.85)
    materials = [wall_mat, trim_mat, roof_mat]

    obj_names = [f"Tier{i+1}" for i in range(NUM_TIERS)]
    objs = []
    for i, t in enumerate(TIERS):
        bm = bmesh.new()
        build_tier(bm, (0, 1, 2), t["w"], t["d"], t["h"], t["door"], t["win_front"], t["win_side"], has_floor_plate=(i == 0))
        bmesh.ops.subdivide_edges(bm, edges=list(bm.edges), cuts=2, use_grid_fill=True)
        cp = CURVE_PARAMS[i]
        apply_curvy_deform_bm(bm, t["h"], cp["bend"], cp["twist"])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        obj = finish_object(bm, f"{obj_names[i]}Mesh", obj_names[i], materials)
        objs.append(obj)
    return objs


if __name__ == "__main__":
    objs = build_house()
    for o, t in zip(objs, TIERS):
        mn, mx, dims = world_bounds(o)
        print(f"{o.name}_BOUNDS min={tuple(round(x,3) for x in mn)} max={tuple(round(x,3) for x in mx)} dims={tuple(round(x,3) for x in dims)}")
        assert abs(mn.y) < 0.15, f"{o.name} base not near y=0: {mn.y}"

    # Stack tiers in the preview the same way SalmanHouse.tscn stacks the
    # StaticBody3D parents, purely for the sanity render (export keeps each
    # tier at its own local origin -- the .tscn applies the stacking offsets).
    cum_y = 0.0
    offsets = []
    for i, t in enumerate(TIERS):
        offsets.append(cum_y)
        cum_y += t["h"]
    lean_x = [0, 0.7, -1.0, 1.1, -0.9]
    lean_z = [0, -0.4, 0.3, -0.5, 0.4]
    rot_y = [0, 8, -12, 15, -18]
    for i, obj in enumerate(objs):
        obj.location = (lean_x[i], offsets[i], lean_z[i])
        obj.rotation_euler = (0, math.radians(rot_y[i]), 0)
    bpy.context.view_layer.update()

    total_h = sum(t["h"] for t in TIERS)
    add_scale_reference(loc=(7.0, 0, 6.0))
    setup_camera_and_lights(target=(0, total_h * 0.45, 0), cam_loc=(16, total_h * 0.6, 18))
    render_to(os.path.join(RENDER_DIR, "salman_preview.png"))

    # Reset transforms before export so each tier exports at its own local
    # origin (base center at y=0) -- the .tscn applies the stacking offsets.
    for obj in objs:
        obj.location = (0, 0, 0)
        obj.rotation_euler = (0, 0, 0)
    bpy.context.view_layer.update()

    for o, path in zip(objs, TIER_GLBS):
        export_glb(o, path)

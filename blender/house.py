import bpy, bmesh, math, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import (new_material, new_textured_material, clear_scene, add_box,
                     add_box_oriented, finish_object, setup_camera_and_lights,
                     render_to, export_glb, world_bounds, add_scale_reference)

RENDER_DIR = "/tmp/claude-1000/-run-media-udc-Files-hellosalman/5c048acb-a070-4805-91d7-1b8f048a74c1/scratchpad/renders"
OUT_GLB = "/run/media/udc/Files/hellosalman/assets/models/player_house.glb"
TEX_DIR = "/run/media/udc/Files/hellosalman/assets/textures"

# Target footprint per design doc: 5m wide (X) x 4m deep (Z) x 2.6m tall walls.
W, D, H = 5.0, 4.0, 2.6
WALL_T = 0.15
DOOR_W, DOOR_H = 0.95, 2.05
UV_SCALE = 1.0  # 1 texture tile per world meter, matches gen_textures.py


def build_house():
    clear_scene()
    bm = bmesh.new()

    wall_mat = new_textured_material("Siding", f"{TEX_DIR}/house_siding.png", rough=0.85)
    roof_mat = new_material("Roof", (0.12, 0.1, 0.11), rough=0.6)
    trim_mat = new_material("Trim", (0.35, 0.22, 0.14), rough=0.7)
    glass_mat = new_material("Glass", (0.35, 0.55, 0.6), rough=0.15, metallic=0.2)
    floor_mat = new_material("Floor", (0.3, 0.27, 0.24), rough=0.9)
    wallpaper_mat = new_textured_material("Wallpaper", f"{TEX_DIR}/wallpaper.png", rough=0.9)
    materials = [wall_mat, roof_mat, trim_mat, glass_mat, floor_mat, wallpaper_mat]
    M_WALL, M_ROOF, M_TRIM, M_GLASS, M_FLOOR, M_PAPER = range(6)

    hw, hd = W / 2.0, D / 2.0  # 2.5, 2.0

    # --- Floor slab (thin, closes the bottom) ---
    add_box(bm, M_FLOOR, (0, -0.05, 0), (W, 0.1, D))

    # --- Front wall (+Z, has the door gap) split into left/right/header ---
    door_half = DOOR_W / 2.0
    left_w = hw - door_half            # width of left segment
    right_w = hw - door_half
    left_cx = -door_half - left_w / 2.0
    right_cx = door_half + right_w / 2.0
    add_box(bm, M_WALL, (left_cx, H / 2.0, hd - WALL_T / 2.0), (left_w, H, WALL_T), uv_scale=UV_SCALE)
    add_box(bm, M_WALL, (right_cx, H / 2.0, hd - WALL_T / 2.0), (right_w, H, WALL_T), uv_scale=UV_SCALE)
    header_h = H - DOOR_H
    add_box(bm, M_WALL, (0, DOOR_H + header_h / 2.0, hd - WALL_T / 2.0), (DOOR_W, header_h, WALL_T), uv_scale=UV_SCALE)
    # door trim frame (thin lip around the opening, cosmetic)
    add_box(bm, M_TRIM, (-door_half - 0.03, DOOR_H / 2.0, hd - WALL_T / 2.0), (0.06, DOOR_H, WALL_T + 0.02))
    add_box(bm, M_TRIM, (door_half + 0.03, DOOR_H / 2.0, hd - WALL_T / 2.0), (0.06, DOOR_H, WALL_T + 0.02))
    add_box(bm, M_TRIM, (0, DOOR_H + 0.03, hd - WALL_T / 2.0), (DOOR_W + 0.06, 0.06, WALL_T + 0.02))

    # --- Back wall (solid) ---
    add_box(bm, M_WALL, (0, H / 2.0, -hd + WALL_T / 2.0), (W, H, WALL_T), uv_scale=UV_SCALE)

    # --- Left / right walls (solid), inset so they butt against front/back walls ---
    side_len = D - 2 * WALL_T
    add_box(bm, M_WALL, (-hw + WALL_T / 2.0, H / 2.0, 0), (WALL_T, H, side_len), uv_scale=UV_SCALE)
    add_box(bm, M_WALL, (hw - WALL_T / 2.0, H / 2.0, 0), (WALL_T, H, side_len), uv_scale=UV_SCALE)

    # --- Interior wallpaper: thin liner panels just inside each wall, using
    # a separate textured material from the exterior siding. Simpler and
    # more robust than trying to give one box two different materials on
    # its inner vs. outer face.
    paper_inset = 0.06
    add_box(bm, M_PAPER, (0, H / 2.0, -hd + WALL_T + paper_inset), (W - 2 * WALL_T, H - 0.1, 0.02), uv_scale=UV_SCALE)
    add_box(bm, M_PAPER, (-hw + WALL_T + paper_inset, H / 2.0, 0), (0.02, H - 0.1, side_len - 2 * WALL_T), uv_scale=UV_SCALE)
    add_box(bm, M_PAPER, (hw - WALL_T - paper_inset, H / 2.0, 0), (0.02, H - 0.1, side_len - 2 * WALL_T), uv_scale=UV_SCALE)
    add_box(bm, M_PAPER, (left_cx, H / 2.0, hd - WALL_T - paper_inset), (left_w - 0.1, H - 0.1, 0.02), uv_scale=UV_SCALE)
    add_box(bm, M_PAPER, (right_cx, H / 2.0, hd - WALL_T - paper_inset), (right_w - 0.1, H - 0.1, 0.02), uv_scale=UV_SCALE)

    # --- Windows: inset panes on side walls + one front-left pane ---
    def window(cx, cy, cz, along_x):
        w, h, t = (0.8, 0.8, 0.06) if along_x else (0.06, 0.8, 0.8)
        add_box(bm, M_GLASS, (cx, cy, cz), (w, h, t))
        fw, fh, ft = (0.92, 0.92, 0.05) if along_x else (0.05, 0.92, 0.92)
        add_box(bm, M_TRIM, (cx, cy, cz + (0.0 if along_x else 0.0)), (fw if along_x else ft, fh, ft if along_x else fw))

    # front-left pane (in the wide left segment of the front wall)
    add_box(bm, M_GLASS, (left_cx, 1.55, hd - WALL_T / 2.0), (0.8, 0.8, 0.05))
    add_box(bm, M_TRIM, (left_cx, 1.55, hd - WALL_T / 2.0), (0.92, 0.92, 0.03))
    # right wall pane
    add_box(bm, M_GLASS, (hw - WALL_T / 2.0, 1.55, 0.3), (0.05, 0.8, 0.8))
    add_box(bm, M_TRIM, (hw - WALL_T / 2.0, 1.55, 0.3), (0.03, 0.92, 0.92))
    # left wall pane
    add_box(bm, M_GLASS, (-hw + WALL_T / 2.0, 1.55, -0.3), (0.05, 0.8, 0.8))
    add_box(bm, M_TRIM, (-hw + WALL_T / 2.0, 1.55, -0.3), (0.03, 0.92, 0.92))

    # --- Gable roof: thin sloped panels using oriented boxes (avoids the
    # rotation-math bugs from a first draft that produced runaway geometry) ---
    overhang = 0.3
    rise = 1.1
    roof_hw = hw + overhang
    roof_hd = hd + overhang
    ridge_y = H + rise
    slope_len = math.hypot(rise, roof_hd)
    # slope direction (along the panel's "v" axis), from eave up to ridge
    v_front = (0.0, rise / slope_len, -roof_hd / slope_len)   # +Z eave -> ridge
    n_front = (0.0, roof_hd / slope_len, rise / slope_len)    # panel normal (outward, up)
    front_center = (0.0, H + rise / 2.0, roof_hd / 2.0)
    add_box_oriented(bm, M_ROOF, front_center, (1, 0, 0), v_front, n_front,
                      roof_hw * 2 + 0.2, slope_len, 0.1)

    v_back = (0.0, rise / slope_len, roof_hd / slope_len)
    n_back = (0.0, roof_hd / slope_len, -rise / slope_len)
    back_center = (0.0, H + rise / 2.0, -roof_hd / 2.0)
    add_box_oriented(bm, M_ROOF, back_center, (1, 0, 0), v_back, n_back,
                      roof_hw * 2 + 0.2, slope_len, 0.1)

    # gable end walls (triangular infill under the roof peak, left & right)
    for side in (-1, 1):
        x = side * hw
        v0 = bm.verts.new((x, H, -roof_hd))
        v1 = bm.verts.new((x, H, roof_hd))
        v2 = bm.verts.new((x, ridge_y, 0))
        f = bm.faces.new((v0, v1, v2) if side < 0 else (v1, v0, v2))
        f.material_index = M_WALL

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = finish_object(bm, "PlayerHouseMesh", "PlayerHouse", materials)
    return obj


if __name__ == "__main__":
    obj = build_house()
    mn, mx, dims = world_bounds(obj)
    print(f"HOUSE_BOUNDS min={tuple(round(x,3) for x in mn)} max={tuple(round(x,3) for x in mx)} dims={tuple(round(x,3) for x in dims)}")
    assert 4.5 <= dims.x <= 6.2, f"width out of range: {dims.x}"
    assert 3.5 <= dims.z <= 5.0, f"depth out of range: {dims.z}"
    assert 2.5 <= dims.y <= 4.2, f"height out of range: {dims.y}"
    assert abs(mn.y) < 0.2, f"base not near y=0: {mn.y}"

    add_scale_reference(loc=(W / 2.0 + 1.5, 0, 0))
    setup_camera_and_lights(target=(0, 1.5, 0), cam_loc=(9, 4.5, 9))
    render_to(os.path.join(RENDER_DIR, "house_preview.png"))

    export_glb(obj, OUT_GLB)

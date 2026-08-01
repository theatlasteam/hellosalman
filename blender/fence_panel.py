import bpy, bmesh, math, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import (new_material, clear_scene, add_box, finish_object,
                     setup_camera_and_lights, render_to, export_glb,
                     world_bounds, add_scale_reference)

RENDER_DIR = "/tmp/claude-1000/-run-media-udc-Files-hellosalman/5c048acb-a070-4805-91d7-1b8f048a74c1/scratchpad/renders"
MODELS_DIR = "/run/media/udc/Files/hellosalman/assets/models"
OUT_GLB = os.path.join(MODELS_DIR, "fence_panel.glb")

# Must match SALMAN_FENCE_HEIGHT / a tile width in main.gd's fence-ring
# placement (kept as plain constants there since GDScript instances this
# per-segment rather than importing Python). Panel origin is at its base
# center (x=0, z=0 at the panel's own thickness centerline, y=0 at ground)
# so it drops straight onto the ring positions main.gd computes.
PANEL_WIDTH = 2.0
PANEL_HEIGHT = 3.2
BAR_W = 0.035
BAR_GAP = 0.09  # gap between bars -- wide enough to see/peek through
POST_W = 0.12
RAIL_H = 0.08


def build_panel():
    clear_scene()
    # Dark wrought-iron look: high metallic, mid-low roughness for a subtle
    # sheen without going full mirror (which would look odd under the flat
    # dusk lighting in-game).
    metal_mat = new_material("FenceMetal", (0.05, 0.05, 0.06), rough=0.4, metallic=0.85)
    rail_mat = new_material("FenceRail", (0.03, 0.03, 0.035), rough=0.35, metallic=0.9)
    materials = [metal_mat, rail_mat]

    bm = bmesh.new()
    half_w = PANEL_WIDTH / 2.0

    # End posts (thicker, full height, solid) so tiled panels read as a
    # continuous fence line rather than a repeating seam.
    add_box(bm, 1, (-half_w + POST_W / 2.0, PANEL_HEIGHT / 2.0, 0.0), (POST_W, PANEL_HEIGHT, POST_W * 1.4))
    add_box(bm, 1, (half_w - POST_W / 2.0, PANEL_HEIGHT / 2.0, 0.0), (POST_W, PANEL_HEIGHT, POST_W * 1.4))

    # Vertical metal bars with real gaps between them -- you can see (and
    # this is purely visual; the fence's actual collision is a separate
    # plain solid box built in main.gd, so the gaps can't be squeezed
    # through) through into Salman's yard between bars.
    inner_span = (half_w - POST_W) * 2.0
    count = max(1, int(inner_span / (BAR_W + BAR_GAP)))
    start_x = -half_w + POST_W
    step = inner_span / count
    for i in range(count):
        cx = start_x + step * (i + 0.5)
        add_box(bm, 0, (cx, PANEL_HEIGHT / 2.0, 0.0), (BAR_W, PANEL_HEIGHT, BAR_W))

    # Top and bottom horizontal rails holding the bars together, plus a
    # decorative mid rail.
    add_box(bm, 1, (0.0, PANEL_HEIGHT - RAIL_H / 2.0, 0.0), (PANEL_WIDTH, RAIL_H, BAR_W * 2.5))
    add_box(bm, 1, (0.0, RAIL_H / 2.0, 0.0), (PANEL_WIDTH, RAIL_H, BAR_W * 2.5))
    add_box(bm, 1, (0.0, PANEL_HEIGHT * 0.55, 0.0), (PANEL_WIDTH, RAIL_H * 0.6, BAR_W * 2.0))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finish_object(bm, "FencePanelMesh", "FencePanel", materials)


if __name__ == "__main__":
    obj = build_panel()
    mn, mx, dims = world_bounds(obj)
    print(f"FencePanel_BOUNDS min={tuple(round(x,3) for x in mn)} max={tuple(round(x,3) for x in mx)} dims={tuple(round(x,3) for x in dims)}")
    assert abs(mn.y) < 0.05, f"base not at y=0: {mn.y}"
    assert abs(dims.x - PANEL_WIDTH) < 0.05, f"width off: {dims.x}"
    assert abs(dims.y - PANEL_HEIGHT) < 0.05, f"height off: {dims.y}"

    add_scale_reference(loc=(2.5, 0, 1.5))
    setup_camera_and_lights(target=(0, PANEL_HEIGHT * 0.5, 0), cam_loc=(4.5, PANEL_HEIGHT * 0.6, 5.0))
    render_to(os.path.join(RENDER_DIR, "fence_panel_preview.png"))

    export_glb(obj, OUT_GLB)

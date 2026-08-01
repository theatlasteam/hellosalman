import bpy, bmesh, math, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import (new_material, clear_scene, add_box, finish_object,
                     setup_camera_and_lights, render_to, export_glb,
                     world_bounds, add_scale_reference)

RENDER_DIR = "/tmp/claude-1000/-run-media-udc-Files-hellosalman/5c048acb-a070-4805-91d7-1b8f048a74c1/scratchpad/renders"
OUT_GLB = "/run/media/udc/Files/hellosalman/assets/models/ladder.glb"

# Matches the existing BoxMesh/BoxShape3D placeholder's dimensions in
# Ladder.tscn (0.5 wide x 3.0 tall), origin at the CENTER (like the
# placeholder) so it drops in as a straight visual swap with no .tscn
# transform changes needed.
WIDTH = 0.5
HEIGHT = 3.0
RAIL_T = 0.06
RUNG_T = 0.045
RUNG_SPACING = 0.28


def build_ladder():
    clear_scene()
    bm = bmesh.new()

    metal_mat = new_material("LadderMetal", (0.12, 0.12, 0.13), rough=0.4, metallic=0.85)
    materials = [metal_mat]

    hw = WIDTH / 2.0
    rail_x = hw - RAIL_T / 2.0

    # Two vertical side rails, full height.
    add_box(bm, 0, (-rail_x, 0.0, 0.0), (RAIL_T, HEIGHT, RAIL_T * 1.4))
    add_box(bm, 0, (rail_x, 0.0, 0.0), (RAIL_T, HEIGHT, RAIL_T * 1.4))

    # Rungs, evenly spaced, inset slightly from the rail centers so they
    # visually connect into the rails rather than poking through them.
    inner_span = WIDTH - RAIL_T
    count = max(1, int(HEIGHT / RUNG_SPACING))
    start_y = -HEIGHT / 2.0 + RUNG_SPACING / 2.0
    for i in range(count):
        y = start_y + i * RUNG_SPACING
        if y > HEIGHT / 2.0 - RUNG_SPACING / 2.0:
            break
        add_box(bm, 0, (0.0, y, 0.0), (inner_span, RUNG_T, RUNG_T))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finish_object(bm, "LadderMesh", "Ladder", materials)


if __name__ == "__main__":
    obj = build_ladder()
    mn, mx, dims = world_bounds(obj)
    print(f"LADDER_BOUNDS min={tuple(round(x,3) for x in mn)} max={tuple(round(x,3) for x in mx)} dims={tuple(round(x,3) for x in dims)}")
    assert abs(dims.x - WIDTH) < 0.05, f"width off: {dims.x}"
    assert abs(dims.y - HEIGHT) < 0.05, f"height off: {dims.y}"
    assert abs((mn.y + mx.y) / 2.0) < 0.05, f"not centered on y: {mn.y},{mx.y}"

    add_scale_reference(loc=(1.5, -HEIGHT / 2.0, 1.0))
    setup_camera_and_lights(target=(0, 0, 0), cam_loc=(3.0, 0.5, 3.5))
    render_to(os.path.join(RENDER_DIR, "ladder_preview.png"))

    export_glb(obj, OUT_GLB)

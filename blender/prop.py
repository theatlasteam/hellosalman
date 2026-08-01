import bpy, bmesh, math, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import (new_material, clear_scene, add_box, finish_object,
                     setup_camera_and_lights, render_to, export_glb, world_bounds)

RENDER_DIR = "/tmp/claude-1000/-run-media-udc-Files-hellosalman/5c048acb-a070-4805-91d7-1b8f048a74c1/scratchpad/renders"
OUT_GLB = "/run/media/udc/Files/hellosalman/assets/models/crate.glb"

# Matches existing BoxShape3D collision (0.5 x 0.5 x 0.5). Prop.tscn has no
# offset transform on the mesh/collision under the RigidBody3D root, so the
# origin is the box CENTER (spanning -0.25..0.25 on every axis), not the
# base -- unlike the house/mailbox which are origin-at-base.
S = 0.5
BEAM = 0.06
PLANK_T = 0.03


def build():
    clear_scene()
    bm = bmesh.new()
    wood_mat = new_material("Wood", (0.45, 0.3, 0.15), rough=0.85)
    dark_mat = new_material("WoodDark", (0.3, 0.19, 0.09), rough=0.85)
    materials = [wood_mat, dark_mat]
    M_WOOD, M_DARK = 0, 1

    h = S / 2.0  # half-extent; object origin is the box center (y in [-h, h])
    # 4 vertical corner beams -- shortened by the plank thickness at each end
    # so the beam's end cap sits flush with (not poking through) the top/
    # bottom slab's inner face. Using the full S height here made the
    # beam's top/bottom cap exactly coincide with the slab's outer face
    # (both facing the same direction at y=+-h), which is textbook
    # z-fighting -- shortening removes the same-direction coincident faces.
    beam_h = S - 2.0 * PLANK_T
    for sx in (-1, 1):
        for sz in (-1, 1):
            add_box(bm, M_DARK, (sx * (h - BEAM / 2.0), 0, sz * (h - BEAM / 2.0)), (BEAM, beam_h, BEAM))

    # top and bottom plank slabs
    add_box(bm, M_WOOD, (0, h - PLANK_T / 2.0, 0), (S, PLANK_T, S))
    add_box(bm, M_WOOD, (0, -h + PLANK_T / 2.0, 0), (S, PLANK_T, S))

    # side plank faces (thin, inset within the beams) on all 4 sides, each
    # split into two planks with a visible gap line for detail
    inner = S - 2 * BEAM
    plank_h = (S - 2 * PLANK_T) / 2.0 - 0.01
    for z_face in (-1, 1):
        for row in range(2):
            cy = -h + PLANK_T + plank_h / 2.0 + row * (plank_h + 0.02)
            add_box(bm, M_WOOD, (0, cy, z_face * (h - PLANK_T / 2.0)), (inner, plank_h, PLANK_T))
    for x_face in (-1, 1):
        for row in range(2):
            cy = -h + PLANK_T + plank_h / 2.0 + row * (plank_h + 0.02)
            add_box(bm, M_WOOD, (x_face * (h - PLANK_T / 2.0), cy, 0), (PLANK_T, plank_h, inner))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = finish_object(bm, "CrateMesh", "Crate", materials)
    return obj


if __name__ == "__main__":
    obj = build()
    mn, mx, dims = world_bounds(obj)
    print(f"CRATE_BOUNDS min={tuple(round(x,3) for x in mn)} max={tuple(round(x,3) for x in mx)} dims={tuple(round(x,3) for x in dims)}")
    assert abs(mn.y + 0.25) < 0.02 and abs(mx.y - 0.25) < 0.02
    setup_camera_and_lights(target=(0, 0, 0), cam_loc=(1.0, 0.6, 1.1), lens=50)
    render_to(os.path.join(RENDER_DIR, "crate_preview.png"))
    export_glb(obj, OUT_GLB)

import bpy, bmesh, math, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import (new_material, clear_scene, add_box, finish_object,
                     setup_camera_and_lights, render_to, export_glb, world_bounds)

RENDER_DIR = "/tmp/claude-1000/-run-media-udc-Files-hellosalman/5c048acb-a070-4805-91d7-1b8f048a74c1/scratchpad/renders"
OUT_GLB = "/run/media/udc/Files/hellosalman/assets/models/mailbox.glb"

# Matches existing BoxShape3D collision footprint (0.25 x 0.9 x 0.25),
# origin at the post's base (y=0), per Mailbox.tscn.


def build():
    clear_scene()
    bm = bmesh.new()
    post_mat = new_material("Post", (0.25, 0.2, 0.15), rough=0.8)
    box_mat = new_material("Box", (0.15, 0.3, 0.15), rough=0.6, metallic=0.1)
    flap_mat = new_material("Flap", (0.5, 0.45, 0.35), rough=0.7)
    materials = [post_mat, box_mat, flap_mat]
    M_POST, M_BOX, M_FLAP = range(3)

    # base
    add_box(bm, M_POST, (0, 0.03, 0), (0.2, 0.06, 0.2))
    # post
    add_box(bm, M_POST, (0, 0.5, 0), (0.08, 0.88, 0.08))
    # mailbox body (small rectangular box on top of post)
    add_box(bm, M_BOX, (0, 0.82, 0.02), (0.22, 0.16, 0.32))
    # angled top (a thin sloped cap, approximated with a tilted thin box)
    import mathutils
    top_center = mathutils.Vector((0, 0.82 + 0.08 + 0.02, 0.02))
    add_box(bm, M_BOX, tuple(top_center), (0.24, 0.03, 0.34))
    # flap / door on the front end
    add_box(bm, M_FLAP, (0, 0.82, 0.02 + 0.16 + 0.01), (0.2, 0.14, 0.02))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = finish_object(bm, "MailboxMesh", "Mailbox", materials)
    return obj


if __name__ == "__main__":
    obj = build()
    mn, mx, dims = world_bounds(obj)
    print(f"MAILBOX_BOUNDS min={tuple(round(x,3) for x in mn)} max={tuple(round(x,3) for x in mx)} dims={tuple(round(x,3) for x in dims)}")
    assert abs(mn.y) < 0.05
    setup_camera_and_lights(target=(0, 0.6, 0), cam_loc=(1.2, 1.0, 1.4), lens=50)
    render_to(os.path.join(RENDER_DIR, "mailbox_preview.png"))
    export_glb(obj, OUT_GLB)

"""Rebuilds the unrigged 6-part blocky player.glb (Torso/Head/ArmL/ArmR/
LegL/LegR, no armature, no animations) into a pivot-hierarchy rig for
Salman the wandering NPC. No skeleton/skinning -- each body part stays a
separate rigid mesh parented to an Empty pivot at its joint (hip/shoulder/
neck), so Godot can drive a walk/idle cycle by rotating those pivot nodes
directly in script every frame, which is far more robust than importing
baked keyframe animation through this pipeline.

Scale note: left at the source's native ~4.4-unit height; Godot instances
this at scale 0.409 to reach a realistic ~1.8m (see SalmanNPC.tscn).
"""
import bpy
import mathutils
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

SRC = "/run/media/udc/Files/hellosalman/assets/models/player.glb"
OUT = "/run/media/udc/Files/hellosalman/assets/models/salman_npc.glb"
FACE_TEX = "/run/media/udc/Files/hellosalman/assets/textures/salman_face.png"
RENDER_DIR = "/tmp/claude-1000/-run-media-udc-Files-hellosalman/5c048acb-a070-4805-91d7-1b8f048a74c1/scratchpad/renders"

# Joint pivot world positions, read off the source mesh's own bounding boxes
# (hip = leg top = torso bottom; shoulder = arm top; neck = torso top / head
# bottom).
HIP_Z = 1.2
SHOULDER_Z = 2.91
NECK_Z = 3.0
HIP_X = 0.325
SHOULDER_X = 1.1


def keep_transform_parent(child, parent):
    child.parent = parent
    child.matrix_parent_inverse = parent.matrix_world.inverted()


def make_empty(name, loc):
    bpy.ops.object.empty_add(type='PLAIN_AXES', radius=0.05, location=loc)
    e = bpy.context.active_object
    e.name = name
    return e


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)

    parts = {obj.name: obj for obj in bpy.context.scene.objects if obj.type == 'MESH'}

    root = make_empty("SalmanRig", (0, 0, 0))
    hip_l = make_empty("HipL", (-HIP_X, 0, HIP_Z))
    hip_r = make_empty("HipR", (HIP_X, 0, HIP_Z))
    shoulder_l = make_empty("ShoulderL", (-SHOULDER_X, 0, SHOULDER_Z))
    shoulder_r = make_empty("ShoulderR", (SHOULDER_X, 0, SHOULDER_Z))
    neck = make_empty("Neck", (0, 0, NECK_Z))

    keep_transform_parent(parts["Torso"], root)
    keep_transform_parent(hip_l, root)
    keep_transform_parent(hip_r, root)
    keep_transform_parent(shoulder_l, root)
    keep_transform_parent(shoulder_r, root)
    keep_transform_parent(neck, root)

    keep_transform_parent(parts["LegL"], hip_l)
    keep_transform_parent(parts["LegR"], hip_r)
    keep_transform_parent(parts["ArmL"], shoulder_l)
    keep_transform_parent(parts["ArmR"], shoulder_r)
    keep_transform_parent(parts["Head"], neck)

    # Face: a small textured, alpha-blended plane on the head's front.
    # Blender's standard glTF export maps Blender Y to glTF/Godot +Z
    # (Z_gltf = -Y_blender), and Godot's CharacterBody3D convention treats
    # -Z as "forward" -- so the plane needs to sit at Blender +Y (which
    # becomes Godot -Z, forward) to actually face the way the character
    # walks, not -Y (which was tried first and ended up on the back of the
    # head).
    face_mat = bpy.data.materials.new("SalmanFace")
    face_mat.use_nodes = True
    face_mat.blend_method = 'BLEND'
    if hasattr(face_mat, "shadow_method"):
        face_mat.shadow_method = 'NONE'
    bsdf = face_mat.node_tree.nodes["Principled BSDF"]
    tex_node = face_mat.node_tree.nodes.new('ShaderNodeTexImage')
    tex_node.image = bpy.data.images.load(FACE_TEX)
    face_mat.node_tree.links.new(tex_node.outputs['Color'], bsdf.inputs['Base Color'])
    face_mat.node_tree.links.new(tex_node.outputs['Alpha'], bsdf.inputs['Alpha'])
    bsdf.inputs['Roughness'].default_value = 0.6

    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(0, 0.705, 3.7))
    face = bpy.context.active_object
    face.name = "FaceDecal"
    # A single X-axis rotation can point the plane's normal the right way
    # OR keep the texture right-side up, but not both at once (tried -90
    # first: correct forward-facing normal, upside-down texture -- the bug
    # just reported). Solved properly with an explicit target basis instead
    # of guessing Euler angles: local Z (normal) -> Blender +Y (becomes
    # Godot -Z / forward), local Y (texture "up") -> Blender +Z (becomes
    # Godot +Y / up). local X falls out of those two by the right-hand
    # rule (ends up mirrored, which a roughly symmetric worried face
    # doesn't visibly show).
    face.rotation_euler = mathutils.Matrix((
        (-1.0, 0.0, 0.0),
        (0.0, 0.0, 1.0),
        (0.0, 1.0, 0.0),
    )).to_euler()
    face.scale = (0.8, 1.0, 0.85)
    face.data.materials.append(face_mat)
    # UV: default plane UVs already span 0..1 both axes, matches the square
    # face texture with no further unwrap needed.
    keep_transform_parent(face, neck)

    bpy.context.view_layer.update()
    return root


if __name__ == "__main__":
    root = build()

    bpy.ops.object.select_all(action='DESELECT')

    def select_recursive(obj):
        obj.select_set(True)
        for c in obj.children:
            select_recursive(c)

    from common import setup_camera_and_lights, render_to, add_scale_reference  # noqa: E402
    # NOTE: add_scale_reference()/setup_camera_and_lights() use bpy.ops
    # primitive-add calls that silently change the active selection --
    # running them before the export selection step meant only the last
    # scale-ref cube ended up exported instead of the actual rig. Fixed by
    # doing all of that FIRST, then selecting the rig immediately before
    # export.
    add_scale_reference(loc=(2.0, 0, 1.5))
    setup_camera_and_lights(target=(0, 2.2, 0), cam_loc=(4.0, 2.4, 5.0))
    render_to(f"{RENDER_DIR}/salman_npc_preview.png")

    bpy.ops.object.select_all(action='DESELECT')
    select_recursive(root)
    bpy.context.view_layer.objects.active = root

    bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', use_selection=True)
    print("Exported", OUT)

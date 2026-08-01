import bpy, os
import mathutils

base = "/run/media/udc/Files/hellosalman/assets/models"

# name -> uniform scale factor (most source assets use inconsistent units)
JOBS = {
    "board.glb": 1.0,
    "old_armchair.glb": 1.0,
    "sofa.glb": 0.025,
    "trash_bag.glb": 0.006,
    "trash_bin.glb": 0.32,
    "wooden_table.glb": 1.0,
}

def world_bounds():
    minv = [1e9, 1e9, 1e9]
    maxv = [-1e9, -1e9, -1e9]
    for obj in bpy.context.scene.objects:
        if obj.type != 'MESH':
            continue
        for v in obj.bound_box:
            wv = obj.matrix_world @ mathutils.Vector(v)
            for i in range(3):
                minv[i] = min(minv[i], wv[i])
                maxv[i] = max(maxv[i], wv[i])
    return minv, maxv

for name, scale in JOBS.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    path = os.path.join(base, name)
    bpy.ops.import_scene.gltf(filepath=path)

    top_objects = [o for o in bpy.context.scene.objects if o.parent is None]

    minv, maxv = world_bounds()
    cx = (minv[0] + maxv[0]) / 2.0
    cy = (minv[1] + maxv[1]) / 2.0
    base_z = minv[2]

    # Recenter horizontally, drop base to z=0 (Blender Z-up), then apply the
    # unit-correction scale -- source assets came in with inconsistent
    # units (some already meters, some off by 10-200x), verified via a
    # standalone bounding-box check before writing this script.
    for obj in top_objects:
        obj.location.x -= cx
        obj.location.y -= cy
        obj.location.z -= base_z
        obj.location.x *= scale
        obj.location.y *= scale
        obj.location.z *= scale
        obj.scale = obj.scale * scale

    bpy.ops.object.select_all(action='SELECT')
    bpy.context.view_layer.update()
    minv2, maxv2 = world_bounds()
    dims2 = [maxv2[i] - minv2[i] for i in range(3)]
    print(f"{name}: corrected dims={dims2} min={minv2}")

    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True)
    print("Re-exported", path)

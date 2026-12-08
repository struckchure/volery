# Converts Mixamo downloads to the demo's assets/mixamo/xbot.glb: the X Bot
# character with every clip in the folder as a glTF animation named after its
# file ("Walking.fbx" -> "Walking").
#
#   Blender -b --factory-startup -P mixamo_to_glb.py -- <fbx dir> <xbot.glb>
#
# <fbx dir> holds "X Bot.fbx" (T-pose, with skin) and the clips (without skin,
# 30 fps, no keyframe reduction, "In Place" off). The Mixamo files may not be
# redistributed, so neither they nor the GLB are in the repository; see
# ../README.md for the list. Tested with Blender 4.5.
import os
import sys

import bpy

src, dst = sys.argv[sys.argv.index('--') + 1:][:2]
character = 'X Bot.fbx'


def import_fbx(path):
    """Imports one FBX and returns the objects it added."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path, ignore_leaf_bones=True)
    return [o for o in bpy.data.objects if o not in before]


bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete()
bpy.context.scene.render.fps = 30

added = import_fbx(os.path.join(src, character))
rig = next(o for o in added if o.type == 'ARMATURE')
if rig.animation_data is None:
    rig.animation_data_create()
# The character file carries a one-pose action of its own.
rig.animation_data.action = None

# Blender turns the FBX materials' specular into "Specular IOR Level" 1.0,
# which the exporter writes as KHR_materials_specular with a colour factor of
# 2. Volery's loader accepts factors up to 1 only (docs/limitations.md, G1), so
# put the level back to Blender's default, which needs no extension.
for mat in bpy.data.materials:
    if mat.use_nodes:
        for node in mat.node_tree.nodes:
            if node.type == 'BSDF_PRINCIPLED':
                node.inputs['Specular IOR Level'].default_value = 0.5

names = sorted(f for f in os.listdir(src) if f.lower().endswith('.fbx') and f != character)
for name in names:
    clip = os.path.splitext(name)[0]
    objs = import_fbx(os.path.join(src, name))
    arm = next(o for o in objs if o.type == 'ARMATURE')
    action = arm.animation_data.action
    action.name = clip
    action.use_fake_user = True
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)
    track = rig.animation_data.nla_tracks.new()
    track.name = clip
    start, end = action.frame_range
    strip = track.strips.new(clip, int(start), action)
    # Blender 4.4+ actions have slots; the strip needs the one made for the
    # clip's own armature.
    if hasattr(strip, 'action_slot') and strip.action_slot is None and len(action.slots) > 0:
        strip.action_slot = action.slots[0]
    print(f'mixamo_to_glb: {clip}: frames {start:.0f} to {end:.0f}')

bpy.ops.export_scene.gltf(
    filepath=dst,
    export_format='GLB',
    export_yup=True,
    export_animations=True,
    export_animation_mode='NLA_TRACKS',
    export_anim_slide_to_zero=True,
    export_force_sampling=True,
    export_frame_step=1,
    export_optimize_animation_size=False,
    export_skins=True,
    export_cameras=False,
    export_lights=False,
)
print(f'mixamo_to_glb: wrote {dst} with {len(names)} clips')

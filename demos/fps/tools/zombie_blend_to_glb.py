# Converts Quaternius' "Zombie Animated" (Jan 2018, CC0) .blend to
# assets/models/zombie/zombie.glb. The 2018 material has no shader nodes, so
# the glTF exporter would drop the palette texture; this builds a node
# material with the 32x32 palette (nearest sampling) first.
#
#   Blender -b --factory-startup Zombie.blend -P zombie_blend_to_glb.py -- zombie.glb
#
# ZombieTexture.png must sit next to Zombie.blend.
import os
import sys

import bpy

dst = sys.argv[sys.argv.index('--') + 1]
tex = os.path.join(os.path.dirname(bpy.data.filepath), 'ZombieTexture.png')
img = bpy.data.images.load(tex)
mat = bpy.data.materials['Texture']
mat.use_nodes = True
nt = mat.node_tree
nt.nodes.clear()
bsdf = nt.nodes.new('ShaderNodeBsdfPrincipled')
out = nt.nodes.new('ShaderNodeOutputMaterial')
nt.links.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
ti = nt.nodes.new('ShaderNodeTexImage')
ti.image = img
ti.interpolation = 'Closest'
nt.links.new(ti.outputs['Color'], bsdf.inputs['Base Color'])
bsdf.inputs['Roughness'].default_value = 0.9
bsdf.inputs['Metallic'].default_value = 0.0
# Clips, in order: ZombieAttack, ZombieBite, ZombieCrawl, ZombieIdle,
# ZombieRun, ZombieWalk (game.v's clip_* constants).
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', export_animations=True,
                          export_animation_mode='ACTIONS', export_yup=True)

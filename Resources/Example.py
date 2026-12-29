# Orbit study • a 3-second loop for an empty Blender file.
import math
import bpy
from mathutils import Vector

scene = bpy.context.scene
scene.render.engine = 'BLENDER_EEVEE_NEXT'
scene.render.resolution_x, scene.render.resolution_y = 1280, 720
scene.render.resolution_percentage = 100
scene.render.fps, scene.frame_end = 24, 72
scene.world = bpy.data.worlds.new("Night")
scene.world.color = (.018, .026, .06)

def finish(name, color, metal):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*color, 1)
    p = m.node_tree.nodes["Principled BSDF"].inputs
    p["Base Color"].default_value = m.diffuse_color
    p["Metallic"].default_value = metal
    p["Roughness"].default_value = .26
    return m

gold = finish("Amber", (.95, .34, .064), .65)
aqua = finish("Lagoon", (.032, .64, .7), .45)
orbits = bpy.data.collections.new("Orbit study")
scene.collection.children.link(orbits)
orbits.asset_mark()
for i in range(5):
    bpy.ops.mesh.primitive_torus_add(major_radius=1.6-i*.265, minor_radius=.088,
                                     major_segments=96, minor_segments=24)
    ring = bpy.context.object
    for collection in list(ring.users_collection):
        collection.objects.unlink(ring)
    orbits.objects.link(ring)
    ring.name = f"Orbit {i+1}"
    ring.data.materials.append(gold if i%2 else aqua)
    for face in ring.data.polygons:
        face.use_smooth = True
    for f in range(1, 74, 3):
        t = math.tau*(f-1)/72
        ring.rotation_euler = (1.05+.48*math.sin(t+i*.77), .5*math.cos(t+i), i*.27)
        ring.keyframe_insert(data_path="rotation_euler", frame=f)

def aim(o):
    o.rotation_euler = (-Vector(o.location)).to_track_quat('-Z','Y').to_euler()

for position, watts in [((-3,-4,4),820),((3,1,3),1150),((1,-2,-3),420)]:
    bpy.ops.object.light_add(type='AREA', location=position)
    light = bpy.context.object
    light.data.energy, light.data.size = watts, 4
    aim(light)
bpy.ops.object.camera_add(location=(0,-8.9,2.3))
scene.camera = bpy.context.object
aim(scene.camera)
scene.frame_set(1)

"""Three second studio loop, 24 fps."""
import bpy, math
from mathutils import Vector
# SETTINGS
s=bpy.context.scene
s.render.engine='BLENDER_EEVEE_NEXT'
s.render.resolution_x,s.render.resolution_y=1280,720
s.render.resolution_percentage=100
s.render.fps,s.frame_start,s.frame_end=24,1,72
palette=dict(turquoise=(.012,.64,.63),red=(.9,.033,.024),gold=(1,.44,.035),
             blue=(.02,.14,.76),pink=(1,.043,.33),purple=(.36,.048,.75),
             green=(.04,.58,.17),cream=(.98,.8,.5),navy=(.014,.026,.084))
s.world=bpy.data.worlds.new('Backdrop')
s.world.color=palette[background]
def mat(obj,name,metal=.25):
    m=bpy.data.materials.new(name)
    m.diffuse_color=(*palette[name],1)
    m.use_nodes=True
    inputs=m.node_tree.nodes.get('Principled BSDF').inputs
    inputs['Base Color'].default_value=m.diffuse_color
    inputs['Roughness'].default_value=.24
    inputs['Metallic'].default_value=metal
    obj.data.materials.append(m)
def ball(radius,name,tone):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48,ring_count=32,radius=radius)
    ob=bpy.context.object
    ob.name=name
    for p in ob.data.polygons:p.use_smooth=True
    mat(ob,tone)
    return ob
bpy.ops.mesh.primitive_plane_add(size=180)
mat(bpy.context.object,background,.05)
if shape=='cube':
    bpy.ops.mesh.primitive_cube_add(size=1.6)
    body=bpy.context.object
    bevel=body.modifiers.new('Polished edges','BEVEL')
    bevel.width=.15
    bevel.segments=8
    body.modifiers.new('Normals','WEIGHTED_NORMAL')
    mat(body,color)
elif shape=='ring':
    bpy.ops.mesh.primitive_torus_add(major_radius=.73,minor_radius=.245,major_segments=80,minor_segments=32)
    body=bpy.context.object
    for p in body.data.polygons:p.use_smooth=True
    mat(body,color,.62)
else:
    body=ball(.62 if shape=='planets' else .8,'Hero',color)
    if shape=='ball':
        bpy.ops.mesh.primitive_torus_add(major_radius=.787,minor_radius=.025,major_segments=80)
        stripe=bpy.context.object
        stripe.parent=body
        stripe.rotation_euler.x=.68
        mat(stripe,'cream')
body.name='Subject'
if shape=='planets':
    for i,tone in enumerate(['turquoise','pink','blue']):
        moon=ball(.13+.038*i,'Satellite '+str(i+1),tone)
        moon.parent=body
        for frame in range(1,74,2):
            a=(frame-1)*math.tau/72*(i+1)+2*i
            r=1.16+.45*i
            moon.location=(r*math.cos(a),r*math.sin(a),.35*math.sin(a+i))
            moon.keyframe_insert(data_path='location',frame=frame)
for frame in range(1,74):
    a=(frame-1)*math.tau/72
    x,y,z=0,0,1.24+.14*math.cos(a*2)
    if motion=='bounce':
        u=(frame-1)%36/36
        x=1.35*math.cos(a)
        z=(.98 if shape=='ring' else .8)+4.8*u*(1-u)
    if motion=='orbit' and shape!='planets':x,y=1.45*math.cos(a),.9*math.sin(a)
    body.location=(x,y,z)
    body.rotation_euler=(1.14 if shape=='ring' else 0,.18*math.sin(a) if motion=='spin' else 0,a)
    body.keyframe_insert(data_path='location',frame=frame)
    body.keyframe_insert(data_path='rotation_euler',frame=frame)
def aim(o):o.rotation_euler=(Vector((0,0,1.23))-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,hue in [((-3,-4,6),750,(1,.84,.7)),((4,0,4),530,(.62,.77,1)),((1,4,6),920,(.75,.95,1))]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    lamp=bpy.context.object
    lamp.data.energy,lamp.data.size,lamp.data.color=power,4,hue
    aim(lamp)
bpy.ops.object.camera_add(location=(2,-8,4))
s.camera=bpy.context.object
s.camera.data.lens=45
aim(s.camera)
s.frame_set(1)

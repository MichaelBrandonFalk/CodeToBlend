# Edit these settings or change the custom properties on the Controls empty in Blender.
PRESET = 'Fox'
HEAD, EYES, TILT, WAVE, HUE = 1.0, 1.0, -6, 32, 0.06
ANIMATE = True
import bpy, colorsys, math
from mathutils import Vector
from math import radians as rad

s=bpy.context.scene
s.render.engine='BLENDER_EEVEE_NEXT'
s.render.resolution_x,s.render.resolution_y=1920,1080
s.render.resolution_percentage=100
s.render.fps,s.frame_start,s.frame_end=24,1,72 if ANIMATE else 1
s.world=bpy.data.worlds.new('Dusk')
s.world.color=(.032,.046,.081)
group=bpy.data.collections.new(PRESET)
s.collection.children.link(group)
group.asset_mark()

def parent(name,xyz,holder=None):
    obj=bpy.data.objects.new(name,None)
    group.objects.link(obj)
    obj.empty_display_size=.12
    obj.location=xyz
    obj.parent=holder
    return obj

def paint(name,colour,gloss=.54):
    m=bpy.data.materials.new(name)
    m.use_nodes=True
    m.diffuse_color=(*colour,1)
    p=m.node_tree.nodes['Principled BSDF'].inputs
    p['Base Color'].default_value=m.diffuse_color
    p['Roughness'].default_value=gloss
    return m

def shape(name,xyz,d,mat,holder=None,edge=0):
    if edge:
        bpy.ops.mesh.primitive_cube_add(size=1)
    else:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=40,ring_count=24)
    o=bpy.context.object
    if holder:
        for c in list(o.users_collection):c.objects.unlink(o)
        group.objects.link(o)
        o.parent=holder
    o.name=name
    o.location=xyz
    o.dimensions=d
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    if edge:
        bevel=o.modifiers.new('Soft corners','BEVEL')
        bevel.width=edge
        bevel.segments=6
        o.modifiers.new('Normals','WEIGHTED_NORMAL')
    else:
        for face in o.data.polygons:face.use_smooth=True
    o.data.materials.append(mat)
    return o

root=parent(PRESET+' • Controls',(0,0,0))
for key,value,lo,hi in [('Head',HEAD,.82,1.18),('Eyes',EYES,.7,1.35),('Tilt',TILT,-20,20),('Wave',WAVE,0,75)]:
    root[key]=float(value)
    root.id_properties_ui(key).update(min=lo,max=hi)

def drive(o,field,index,key,scale=1):
    d=o.driver_add(field,index).driver
    v=d.variables.new()
    v.name='control'
    v.targets[0].id=root
    v.targets[0].data_path='["'+key+'"]'
    d.expression='control*'+str(scale)

fur=paint('Coat',colorsys.hsv_to_rgb(HUE,.88,.86))
cream=paint('Vanilla',(1,.845,.633))
ink=paint('Licorice',(.009,.013,.032),.23)
pink=paint('Peach',(.95,.245,.19))
cloth=paint('Indigo',(.062,.107,.235))
glint=paint('Glint',(1,1,1))
bot=PRESET=='Robot'
bunny=PRESET=='Rabbit'
torso=parent('Breathing',(0,0,1.09),root)
shape('Jacket',(0,0,-.08),(1.13,.91,1.41),cloth,torso,.28 if bot else 0)
shape('Scarf',(0,0,.39),(1.19,.99,.32),fur,torso)
for z in [.07,-.15,-.37]:shape('Button',(0,-.454,z),(.08,.06,.08),cream,torso)
neck=parent('Neck',(0,0,1.07),torso)
head=parent('Head',(0,0,0),neck)
for axis in range(3):drive(head,'scale',axis,'Head')
drive(neck,'rotation_euler',1,'Tilt',rad(1))
shape('Head shell',(0,0,0),(1.94,1.49,1.52),fur,head,.36 if bot else 0)
if bot:
    shape('Visor',(0,-.668,0),(1.69,.27,1.05),ink,head,.13)
    shape('Aerial',(0,0,.935),(.07,.07,.48),cloth,head)
    shape('Beacon',(0,0,1.17),(.217,)*3,fur,head)
else:
    shape('Muzzle',(0,-.656,-.181),(1.05,.32,.59),cream,head)
    shape('Nose',(0,-.832,-.088),(.205,.142,.132),pink if bunny else ink,head)
for i in [-1,1]:
    side='Left' if i<0 else 'Right'
    shape(side+' shoe',(.338*i,-.083,.2),(.51,.76,.4),fur,root,.14 if bot else 0)
    arm=parent(side+' shoulder',(i*.495,0,.13),torso)
    shape(side+' sleeve',(i*.208,0,-.214),(.365,.435,.796),cloth,arm,.132 if bot else 0).rotation_euler.y=-i*.69
    shape(side+' paw',(i*.443,-.021,-.49),(.39,.407,.432),fur,arm,.12 if bot else 0)
    if i==1:drive(arm,'rotation_euler',1,'Wave',-rad(1))
    if bot:
        shape(side+' receiver',(i*.971,0,.03),(.281,.532,.643),cloth,head,.124)
    else:
        ear=parent(side+' ear',(i*.536,.008,.474),head)
        ear.rotation_euler.y=i*(.18 if bunny else .37)
        if bunny:
            shape('Long ear',(0,0,.441),(.452,.37,1.34),fur,ear)
            shape('Ear lining',(0,-.123,.49),(.278,.156,.971),pink,ear)
        else:
            bpy.ops.mesh.primitive_cone_add(vertices=48,radius1=.392,radius2=.058,depth=.84)
            tip=bpy.context.object
            for c in list(tip.users_collection):c.objects.unlink(tip)
            group.objects.link(tip)
            tip.parent=ear;tip.location=(0,0,.198);tip.name=side+' pointed ear'
            tip.data.materials.append(fur)
            bevel=tip.modifiers.new('Rounded tips','BEVEL');bevel.width=.059;bevel.segments=5
            shape('Ear lining',(0,-.17,.233),(.246,.123,.419),pink,ear).rotation_euler.x=-.33
    eye=parent(side+' eye',(i*.39,-.819 if bot else -.678,.079),head)
    for axis in range(3):drive(eye,'scale',axis,'Eyes')
    blink=parent(side+' blink',(0,0,0),eye)
    shape('Iris',(0,0,0),(.22,.152,.308),cream if bot else ink,blink)
    if not bot:shape('Catch light',(-.035,-.066,.061),(.055,)*3,glint,blink)
    if ANIMATE:
        for f,v in [(1,1),(28,1),(31,.06),(34,1),(73,1)]:
            blink.scale.z=v;blink.keyframe_insert(data_path='scale',frame=f)
smile=bpy.data.curves.new('Smile','CURVE')
smile.dimensions='3D';smile.bevel_depth=.022;smile.bevel_resolution=4
sp=smile.splines.new('POLY');sp.points.add(20)
for k,p in enumerate(sp.points):
    u=k/10-1
    p.co=(u*.192,-.822+.023*u*u if not bot else -.819,-.294+.078*u*u,1)
lip=bpy.data.objects.new('Smile',smile);group.objects.link(lip);lip.parent=head
smile.materials.append(cream if bot else ink)
if ANIMATE:
    for f in range(1,74,3):
        angle=(f-1)*math.tau/72
        torso.location.z=1.09+.042*math.sin(angle*2)
        torso.keyframe_insert(data_path='location',frame=f)
        neck.rotation_euler.z=.235*math.sin(angle)
        neck.keyframe_insert(data_path='rotation_euler',index=2,frame=f)
        arm.rotation_euler.x=-.31+.29*math.sin(3*angle)
        arm.keyframe_insert(data_path='rotation_euler',index=0,frame=f)
s.frame_set(1)
stage=paint('Midnight',(.024,.047,.088))
shape('Studio floor',(0,0,-.105),(200,200,.21),stage,None,.04)
target=Vector((0,0,1.95 if bunny else 1.77))
def aim(o):o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
for pos,w,color in [((-3,-4,5),580,(1,.84,.7)),((4,-3,3),325,(.6,.8,1)),((1,2,5),850,(.57,.88,1))]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    ob=bpy.context.object;ob.data.energy=w;ob.data.size=4;ob.data.color=color;aim(ob)
bpy.ops.object.camera_add(location=(1.65,-9.7,3.05))
s.camera=bpy.context.object
s.camera.data.lens=40 if bunny else 46
s.camera.data.clip_end=500
aim(s.camera)
bpy.ops.object.select_all(action='DESELECT')
root.select_set(True)
bpy.context.view_layer.objects.active=root

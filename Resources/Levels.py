# Level garden • 1–12 aligned, 16-bit PCM WAV tracks. Use an empty scene.
# Tracks remain linked to your local WAV files. Only the first minute is used.
TRACKS = []
import bpy, math, wave, array
from pathlib import Path
from mathutils import Vector

FPS, SECONDS, RELEASE, GAIN = 24, 60, .76, 1.0
if not 1 <= len(TRACKS) <= 12:
    raise ValueError('Choose one to twelve WAV files')

def envelope(filename):
    samples = []
    with wave.open(filename, 'rb') as f:
        if f.getsampwidth()!=2 or f.getcomptype()!='NONE':
            raise ValueError('Export 16-bit PCM WAV first')
        rate=f.getframerate()
        for i in range(FPS*SECONDS):
            length=(i+1)*rate//FPS-i*rate//FPS
            block=array.array('h', f.readframes(length))
            if not block:
                break
            samples.append(math.sqrt(sum(x*x for x in block)/len(block)))
    if not samples:
        raise ValueError('Empty WAV')
    peak=max(max(samples),1)
    out=[]
    for v in samples:
        out.append(max(v/peak, out[-1]*RELEASE if out else 0))
    return out

curves=[envelope(path) for path in TRACKS]
scene=bpy.context.scene
scene.render.engine='BLENDER_EEVEE_NEXT'
scene.render.resolution_x,scene.render.resolution_y=1920,1080
scene.render.resolution_percentage=100
scene.render.fps,scene.render.fps_base=FPS,1
scene.frame_start,scene.frame_end=1,max(map(len,curves))
scene.world=bpy.data.worlds.new('Blue hour')
scene.world.color=(.012,.02,.048)
mix=scene.sequence_editor_create()
scene.render.use_sequencer=False

def material(name,rgb):
    m=bpy.data.materials.new(name)
    m.diffuse_color=(*rgb,1)
    m.use_nodes=True
    p=m.node_tree.nodes['Principled BSDF'].inputs
    p['Base Color'].default_value=m.diffuse_color
    p['Metallic'].default_value=.38
    p['Roughness'].default_value=.24
    return m

palette=[(.02,.52,.54),(1,.32,.07),(.38,.21,.92),(.86,.105,.24)]
for index,(filename,values) in enumerate(zip(TRACKS,curves)):
    label=f"{index+1:02} {Path(filename).stem}"
    strip=mix.strips.new_sound(label,filename,index+1,1)
    strip.volume=1/len(TRACKS)
    strip.frame_final_duration=len(values)
    group=bpy.data.collections.new(label)
    scene.collection.children.link(group)
    control=bpy.data.objects.new(label+' • height',None)
    group.objects.link(control)
    control.empty_display_size=.14
    control['level']=0.0
    control['gain']=GAIN
    control.id_properties_ui('gain').update(min=0.0,max=3.0)
    for f,v in enumerate(values,1):
        control['level']=v
        control.keyframe_insert(data_path='["level"]',frame=f)
    if len(values)<scene.frame_end:
        control['level']=0.0
        control.keyframe_insert(data_path='["level"]',frame=len(values)+1)
    colors=[material(label+' • '+str(s),tuple(c*s for c in palette[index%4])) for s in (.48,.78,1)]
    count=max(3,36//len(TRACKS))
    for j in range(count):
        x=(index*count+j+.5)/(count*len(TRACKS))-.5
        bpy.ops.mesh.primitive_cube_add(size=1,location=(x*9,2.3*x*x,0))
        bar=bpy.context.object
        bar.name=label+f' / {j+1:02}'
        for col in list(bar.users_collection):
            col.objects.unlink(bar)
        group.objects.link(bar)
        for vertex in bar.data.vertices:
            vertex.co.z+=.5
        bar.scale=(7.3/(count*len(TRACKS)),.52,1)
        mod=bar.modifiers.new('Soft edge','BEVEL')
        mod.width=.115
        mod.segments=4
        bar.data.materials.append(colors[j%3])
        driver=bar.driver_add('scale',2).driver
        for key in ['level','gain']:
            variable=driver.variables.new()
            variable.name=key
            variable.targets[0].id=control
            variable.targets[0].data_path='["'+key+'"]'
        weight=.65+2.4*math.sin(math.pi*(j+.5)/count)**1.55
        driver.expression=f'0.28 + level * gain * {weight:.4f}'

bpy.ops.mesh.primitive_plane_add(size=100,location=(0,0,-.012))
bpy.context.object.data.materials.append(material('Midnight',(.018,.037,.079)))
def aim(obj):
    obj.rotation_euler=(Vector((0,.1,1.36))-obj.location).to_track_quat('-Z','Y').to_euler()
for pos,energy in [((-4,-4,6),1150),((3,2,5),1550),((4,-5,3),560)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    light=bpy.context.object
    light.data.energy,light.data.size=energy,5
    aim(light)
for name,pos in [('Oblique',(7,-12,6)),('Front',(0,-14,3))]:
    bpy.ops.object.camera_add(location=pos)
    scene.camera=bpy.context.object
    scene.camera.name=name
    scene.camera.data.lens=47
    aim(scene.camera)
scene.frame_set(1)

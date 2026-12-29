"""Code To Blend background runner. Blender 4.5 LTS."""
import bpy, json, os, runpy, sys, math
from pathlib import Path
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view

root, base, preview = sys.argv[sys.argv.index('--')+1:]
root = Path(root).resolve()
if base:
    bpy.ops.wm.open_mainfile(filepath=base, load_ui=False, use_scripts=False)
else:
    bpy.ops.wm.read_factory_settings(use_empty=True)
os.chdir(root)
runpy.run_path(str(root/'script.py'), run_name='__main__')
scene = bpy.context.scene
scene.frame_set(scene.frame_start)
geo={'MESH','FONT','SURFACE','CURVE','META','VOLUME','POINTCLOUD'}
items=sorted(scene.objects,key=lambda o:o.name)
inventory=[dict(name=o.name,kind=o.type,groups=[c.name for c in o.users_collection],
                dimensions=[round(v,4) for v in o.dimensions],hidden=o.hide_render,
                materials=[s.name for s in o.material_slots if s.material]) for o in items]
missing=sorted(set(p for p in bpy.utils.blend_paths(absolute=True,packed=False)
                   if p and not Path(p).exists()))
notes=[]
if missing: notes.append('Resolve missing files before delivery. See the paths below.')
if not scene.camera: notes.append('Set an active camera to get a preview.')
def visible(inst):
    return (inst.show_self and inst.object.type in geo and not inst.object.hide_render
            and not (inst.parent and inst.parent.hide_render))
groups={c.name for c in scene.collection.children_recursive}
for o in items:
    if o.instance_collection:
        groups.add(o.instance_collection.name)
        groups.update(c.name for c in o.instance_collection.children_recursive)
if not any(visible(i) for i in bpy.context.evaluated_depsgraph_get().object_instances):
    notes.append('No directly renderable geometry found. Check visibility or instances.')
report=dict(blender=bpy.app.version_string, objects=len(items), inventory=inventory,
            collections=sorted(groups),
            camera=scene.camera.name if scene.camera else None, notes=notes, shots=[],
            frames=[scene.frame_start,scene.frame_end],
            fps=scene.render.fps/scene.render.fps_base, missing=missing)

def publish():
    tmp=root/'scene.tmp'
    tmp.write_text(json.dumps(report,indent=2,allow_nan=False))
    tmp.replace(root/'scene.json')

def project():
    camera=scene.camera
    bounds={}
    copies=[]
    warnings=set()
    if camera.data.type not in ('ORTHO','PERSP') or scene.render.use_border:
        return bounds,copies,[]
    graph=bpy.context.evaluated_depsgraph_get()
    for inst in graph.object_instances:
        if not visible(inst): continue
        ob=inst.object
        name=inst.parent.name if inst.is_instance and inst.parent else ob.name
        pts=[world_to_camera_view(scene,camera,inst.matrix_world @ Vector(v)) for v in ob.bound_box]
        if all(p.z<camera.data.clip_start for p in pts) or all(p.z>camera.data.clip_end for p in pts):
            bounds.setdefault(name,[])
            continue
        if any(p.z<=0 for p in pts):
            if inst.is_instance: warnings.add(name+' crosses camera plane')
            continue
        if any(p.z<camera.data.clip_start or p.z>camera.data.clip_end for p in pts):
            warnings.add(name+' may be clipped')
        x1,x2=min(p.x for p in pts),max(p.x for p in pts)
        y1,y2=1-max(p.y for p in pts),1-min(p.y for p in pts)
        box=[] if x2<=0 or y2<=0 or x1>=1 or y1>=1 else [round(v,5) for v in (x1,y1,x2,y2)]
        if inst.is_instance:
            copies.append(dict(owner=name,object=ob.name,id=list(inst.persistent_id),box=box))
        old=bounds.setdefault(name,box)
        if box:
            bounds[name]=[fn(a,b) for fn,a,b in zip((min,min,max,max),old,box)] if old else box
    return bounds,copies,sorted(warnings)

def analyze(path):
    import numpy as np
    image=bpy.data.images.load(str(path),check_existing=False)
    try:
        image.colorspace_settings.name='Non-Color'
        pixels=np.empty(len(image.pixels),dtype=np.float32)
        image.pixels.foreach_get(pixels)
        pixels=pixels.reshape((-1,4))
        visible=pixels[pixels[:,3]>.05,:3]
        if not len(visible): return [0]*24,['Fully transparent. Check camera and visibility.']
        luma=visible @ np.array([.2126,.7152,.0722],dtype=np.float32)
        hist=np.histogram(luma,bins=24,range=(0,1))[0].tolist()
        tips=[]
        if luma.std()<.015: tips.append('Almost flat image. Check camera, visibility and contrast.')
        if (luma<.055).mean()>.87: tips.append('Mostly near black. Check lights and exposure.')
        if (luma>.965).mean()>.70: tips.append('Mostly near white. Check exposure and light intensity.')
        return hist,tips
    finally:
        bpy.data.images.remove(image)

publish()
if 'FINISHED' not in bpy.ops.wm.save_as_mainfile(filepath=str(root/'Scene.blend'),relative_remap=True):
    raise RuntimeError('Blender could not save the result')
if preview in ('yes','movie') and scene.camera:
    r=scene.render
    r.engine='BLENDER_EEVEE_NEXT'
    scene.eevee.taa_render_samples=8
    r.resolution_percentage=max(1,min(100,96000//max(r.resolution_x,r.resolution_y)))
    r.use_sequencer=False
    r.use_compositing=False
    r.use_multiview=False
    r.image_settings.file_format='PNG'
    r.image_settings.color_mode='RGBA'
    for index,frame in enumerate(sorted({scene.frame_start,scene.frame_end,(scene.frame_start+scene.frame_end)//2})):
        scene.frame_set(frame)
        path=root/('Preview.png' if index==0 else f'Preview-{index}.png')
        r.filepath=str(path)
        if 'FINISHED' not in bpy.ops.render.render(write_still=True):
            raise RuntimeError('Preview failed. The scene was saved.')
        hist,tips=analyze(path)
        bounds,copies,warnings=project()
        tips.extend(warnings)
        if bounds and not any(bounds.values()): tips.append('All measured objects are outside the camera. Check aim and clipping.')
        report['shots'].append(dict(frame=frame,image=path.name,histogram=hist,notes=tips,bounds=bounds,instances=copies))
        publish()
if preview=='movie':
    if not scene.camera: raise ValueError('No active camera. Set scene.camera and try again.')
    if scene.frame_end<=scene.frame_start: raise ValueError('Set an animation range of at least two frames.')
    if any(n.type=='OUTPUT_FILE' and not n.mute for n in getattr(scene.node_tree,'nodes',[])):
        raise ValueError('Disable File Output nodes for quick previews')
    r.use_border=False
    r.use_file_extension=True
    r.film_transparent=False
    r.resolution_percentage=100
    ratio=r.resolution_x/r.resolution_y
    r.resolution_x=max(2,2*round(320*min(1,ratio)))
    r.resolution_y=max(2,2*round(320*min(1,1/ratio)))
    scene.eevee.taa_render_samples=4
    scene.frame_step=1
    scene.frame_end=min(scene.frame_end,scene.frame_start+119)
    r.image_settings.file_format='FFMPEG'
    r.ffmpeg.format='MPEG4'
    r.ffmpeg.codec='H264'
    r.ffmpeg.audio_codec='NONE'
    r.ffmpeg.constant_rate_factor='HIGH'
    r.ffmpeg.use_autosplit=False
    r.filepath=str(root/'motion-')
    if 'FINISHED' not in bpy.ops.render.render(animation=True): raise RuntimeError('Movie render cancelled')
    movies=list(root.glob('motion-*.mp4'))
    if len(movies)!=1 or not movies[0].stat().st_size: raise ValueError('Movie was not written')
    movies[0].replace(root/'Preview.mp4')
(root/'complete').touch()

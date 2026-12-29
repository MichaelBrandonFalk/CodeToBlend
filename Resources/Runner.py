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
if not any(o.type in geo and not o.hide_render for o in items):
    notes.append('No directly renderable geometry found. Check visibility or instances.')
report=dict(blender=bpy.app.version_string, objects=len(items), inventory=inventory,
            collections=sorted(c.name for c in scene.collection.children_recursive),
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
    if camera.data.type not in ('ORTHO','PERSP') or scene.render.use_border:
        return bounds
    graph=bpy.context.evaluated_depsgraph_get()
    for obj in items:
        if obj.hide_render or obj.type not in geo: continue
        ob=obj.evaluated_get(graph)
        pts=[world_to_camera_view(scene,camera,ob.matrix_world @ Vector(v)) for v in ob.bound_box]
        if all(p.z<camera.data.clip_start for p in pts) or all(p.z>camera.data.clip_end for p in pts):
            bounds[obj.name]=[]
            continue
        if any(p.z<=0 for p in pts): continue
        x1,x2=min(p.x for p in pts),max(p.x for p in pts)
        y1,y2=1-max(p.y for p in pts),1-min(p.y for p in pts)
        bounds[obj.name]=[] if x2<=0 or y2<=0 or x1>=1 or y1>=1 else [round(v,5) for v in (x1,y1,x2,y2)]
    return bounds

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
if preview=='yes' and scene.camera:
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
        bounds=project()
        if bounds and not any(bounds.values()): tips.append('All measured objects are outside the camera. Check aim and clipping.')
        report['shots'].append(dict(frame=frame,image=path.name,histogram=hist,notes=tips,bounds=bounds))
        publish()
(root/'complete').touch()

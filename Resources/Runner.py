"""Run only the reviewed source passed by Code To Blend. Blender 4.5+."""
import bpy, json, os, runpy, sys
from pathlib import Path

root, base, preview = sys.argv[sys.argv.index('--')+1:]
root = Path(root)
if base:
    bpy.ops.wm.open_mainfile(filepath=base, load_ui=False, use_scripts=False)
else:
    bpy.ops.wm.read_factory_settings(use_empty=True)
os.chdir(root)
runpy.run_path(str(root/'script.py'), run_name='__main__')
scene = bpy.context.scene
scene.frame_set(scene.frame_start)
report = dict(blender=bpy.app.version_string, objects=len(scene.objects),
              camera=scene.camera.name if scene.camera else None,
              frames=[scene.frame_start,scene.frame_end],
              fps=scene.render.fps/scene.render.fps_base,
              missing=[p for p in bpy.utils.blend_paths(absolute=True,packed=False)
                       if p and not Path(p).exists()])
(root/'scene.json').write_text(json.dumps(report,indent=2))
if 'FINISHED' not in bpy.ops.wm.save_as_mainfile(filepath=str(root/'Scene.blend'),relative_remap=True):
    raise RuntimeError('Blender could not save the result')
if preview == 'yes' and scene.camera:
    scene.render.engine='BLENDER_EEVEE_NEXT'
    scene.eevee.taa_render_samples=8
    scene.render.resolution_percentage=max(1,min(100,96000//max(scene.render.resolution_x,scene.render.resolution_y)))
    scene.render.use_sequencer=False
    scene.render.image_settings.file_format='PNG'
    scene.render.filepath=str(root/'Preview.png')
    if 'FINISHED' not in bpy.ops.render.render(write_still=True):
        raise RuntimeError('Preview failed. The scene was saved.')
(root/'complete').touch()

import bpy, json, sys, runpy
from pathlib import Path
worker=runpy.run_path(str(Path(__file__).with_name('Frames.py')))
folder,source,first,last,preset,mode=sys.argv[sys.argv.index('--')+1:]
folder=Path(folder)
folder.mkdir(exist_ok=True,parents=True)
guard=worker['lock'](folder)
master=Path(source).resolve(strict=True)
bpy.ops.wm.open_mainfile(filepath=str(master),load_ui=False,use_scripts=False)
s=bpy.context.scene
a,b=int(first),int(last)
if not (s.frame_start<=a<=b<=s.frame_end and s.camera):
    raise ValueError('Check frame range and active camera')
if preset=='Draft':
    s.render.engine='BLENDER_EEVEE_NEXT'
    s.eevee.taa_render_samples=8
    s.render.resolution_percentage=50
    s.render.use_compositing=False
    s.render.use_sequencer=False
elif preset!='Final': raise ValueError('Unknown profile')
ids=sorted({a,(a+b)//2,b}) if mode=='sample' else range(a,b+1)
worker['sequence'](folder,master,s,ids,dict(first=a,last=b,preset=preset,runner=worker['digest'](Path(__file__))))
stats=[json.loads((folder/'frames'/f'{i:05}.json').read_text()) for i in ids]
worker['write'](folder/'summary.json',dict(seconds=sum(x['seconds'] for x in stats)/len(stats),
    high=max(x['seconds'] for x in stats),bytes=sum(x['bytes'] for x in stats)/len(stats),
    fps=s.render.fps/s.render.fps_base,count=len(stats),mode=mode))

"""Exercise the report and local collection round trip in Blender 4.5."""
import hashlib, json, subprocess, sys, tempfile
from pathlib import Path
res=Path(__file__).resolve().parents[1]/'Resources'
def run(name,code,base='',preview='yes'):
    folder=root/name
    folder.mkdir()
    (folder/'script.py').write_text(code)
    subprocess.run([sys.argv[1],'-b','--factory-startup','--disable-autoexec',
                    '--python-exit-code','1','-P',str(res/'Runner.py'),'--',
                    str(folder),str(base),preview],check=True)
    assert (folder/'complete').exists()
    return json.loads((folder/'scene.json').read_text())

with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)
    template=(res/'Character.py').read_text()
    for preset in ['Fox','Rabbit','Robot']:
        data=run(preset,template.replace("'Fox'",repr(preset),1))
        assert preset in data['collections'] and not data['missing']
        assert [f['frame'] for f in data['shots']]==[1,36,72]
        for f in data['shots']:
            assert len(f['histogram'])==24 and sum(f['histogram'])>0
            assert len(f['bounds']['Head shell'])==4 and not f['notes']
            assert (root/preset/f['image']).is_file()
    fox,robot=[root/name/'Scene.blend' for name in ('Fox','Robot')]
    def hashes():
        return [hashlib.sha256(p.read_bytes()).digest() for p in (fox,robot)]
    before=hashes()
    append=(res/'Append.py').read_text().replace('SOURCE = None','SOURCE = '+repr(str(fox))).replace('COLLECTION = None',"COLLECTION = 'Fox'").replace('OFFSET = 0','OFFSET = 2')
    result=run('combined',append,robot,'no')
    assert not result['shots'] and hashes()==before
    run('reopened',"""
import bpy
objs=bpy.data.collections['Fox'].all_objects
ctrl=objs['Fox • Controls']
assert ctrl.delta_location.x==2
ctrl['Head']=1.14
ctrl.update_tag()
bpy.context.view_layer.update()
head=next(o for o in objs if o.name.split('.')[0]=='Head')
assert abs(head.scale.x-1.14)<.001,head.scale.x
assert any(o.animation_data and o.animation_data.action for o in objs)
assert all(o.type not in ('LIGHT','CAMERA') for o in objs)
""",root/'combined'/'Scene.blend','no')
    empty=run('empty','')
    assert not empty['shots'] and empty['notes']
    dark=run('dark',"""
import bpy
s=bpy.context.scene
s.frame_end=1
s.world=bpy.data.worlds.new("Dark")
s.world.color=(0,0,0)
bpy.ops.object.camera_add()
s.camera=bpy.context.object
bpy.ops.mesh.primitive_cube_add(location=(0,0,4))
""")['shots'][0]
    assert dark['bounds']['Cube']==[] and 'near black' in str(dark['notes']),dark
    still=run('static',template.replace('ANIMATE = True','ANIMATE = False'))
    assert len(still['shots'])==1
    print('Studio checks passed')

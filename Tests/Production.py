"""Production regression tests. All files live in a disposable folder."""
import fcntl,json,sys,subprocess,tempfile,shutil,hashlib
from pathlib import Path
res=Path(__file__).resolve().parents[1]/'Resources'
def run(script,*args,error=None):
    r=subprocess.run([sys.argv[1],'-b','--factory-startup','--disable-autoexec','--python-exit-code','1','-P',str(res/script),'--',*map(str,args)],stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True)
    if error:
        assert r.returncode and error in r.stdout,r.stdout[-1500:]
    else: assert r.returncode==0,r.stdout[-1500:]

def scene(name,code,base='',preview='no'):
    p=root/name
    p.mkdir()
    (p/'script.py').write_text(code)
    run('Runner.py',p,base,preview)
    return p/'Scene.blend'

with tempfile.TemporaryDirectory() as t:
    root=Path(t)
    source=scene('instances',"""import bpy as b
s=b.context.scene
s.frame_end=6
s.render.engine="BLENDER_EEVEE_NEXT"
s.eevee.taa_render_samples=4
s.render.resolution_x,s.render.resolution_y=480,270
b.ops.mesh.primitive_cube_add()
cube=b.context.object
group=b.data.collections.new('Boxes')
group.objects.link(cube)
s.collection.objects.unlink(cube)
for x in (-1.25,1.25):
    b.ops.object.collection_instance_add(collection=group.name,location=(x,0,0))
    ob=b.context.object
    ob.keyframe_insert(data_path='location',frame=1)
    ob.location.y=1
    ob.keyframe_insert(data_path='location',frame=6)
b.ops.object.camera_add(location=(0,0,9))
s.camera=b.context.object
b.ops.object.light_add(type='POINT',location=(2,1,4))
b.context.object.data.energy=600
""",preview='yes')
    report=json.loads((source.parent/'scene.json').read_text())
    assert report['collections']==['Boxes'] and not report['notes'],report
    for shot in report['shots']:
        assert len(shot['instances'])==2 and len(shot['bounds'])==2
        assert len(set(map(tuple,shot['bounds'].values())))==2
    print('instances pass',flush=True)
    for style in ['Orbit','Dolly','Track']:
        code=(res/'Rig.py').read_text().replace("STYLE = 'Orbit'",f"STYLE = '{style}'").replace("TARGET = ''","TARGET = 'Boxes'")
        scene(style,code+"""
positions=[]
for i in range(1,8):
    scene.frame_set(i)
    positions.append(cam.matrix_world.translation.copy())
    if STYLE=='Orbit':
        assert abs((positions[-1]-focus.matrix_world.translation).length-(85**.5))<.001
if STYLE=='Orbit':
    scene.frame_set(1)
    assert (positions[0]-positions[5]).length>1
    assert abs(pivot.rotation_euler.z)<.001
if STYLE=='Dolly': assert (positions[0]-positions[5]).length>3
if STYLE=='Track': assert (positions[0]-positions[5]).length<.001
""",source)
    print('rigs pass',flush=True)
    tex=source.parent/'external.png'
    shutil.copy(source.parent/'Preview.png',tex)
    local=scene('texture',f"""import bpy
im=bpy.data.images.load({str(tex)!r})
im.use_fake_user=True
""",source)
    scene('packed',(res/'Pack.py').read_text(),local)
    print('pack pass',flush=True)
    target=root/'render'
    def render(mode='all',error=None):
        run('Sequence.py',target,local,1,6,'Draft',mode,error=error)
    render('sample')
    render()
    files=sorted((target/'frames').glob('*.png'))
    assert len(files)==6
    original=[p.stat().st_mtime_ns for p in files]
    files[0].write_bytes(files[0].read_bytes()[:64])
    x,y=files[1:3]
    first=x.read_bytes()
    x.write_bytes(y.read_bytes())
    y.write_bytes(first)
    shutil.copy(tex,files[3])
    render()
    assert len(list((target/'quarantine').glob('*.png')))==4
    assert [p.stat().st_mtime_ns for p in files[4:]]==original[4:]
    print('recovery pass',flush=True)
    with (target/'.render.lock').open('a') as f:
        fcntl.flock(f,fcntl.LOCK_EX)
        render(error='Another writer')
    inp=target/'inputs.json'
    saved=inp.read_text()
    data=json.loads(saved)
    data['build']='different'
    inp.write_text(json.dumps(data))
    render(error='Inputs or Blender build changed')
    inp.write_text(saved)
    tex.write_bytes(tex.read_bytes()+b'x')
    render(error='Inputs or Blender build changed')
    run('Sequence.py',root/'final',source,1,2,'Final','all')
    print('locking, build, external texture and final pass',flush=True)
    def link(src,group):
        return f"""import bpy
with bpy.data.libraries.load({str(src)!r},link=True) as (available,wanted):
    wanted.collections=[{group!r}]
wrapper=bpy.data.collections.new('Wrapper')
wrapper.children.link(wanted.collections[0])
bpy.context.scene.collection.children.link(wrapper)
"""
    lib=scene('library',link(source,'Boxes'))
    nested=scene('nested',link(lib,'Wrapper')+"""
s=bpy.context.scene
s.render.resolution_x,s.render.resolution_y=320,180
bpy.ops.object.camera_add(location=(0,0,8))
s.camera=bpy.context.object
""")
    run('Sequence.py',root/'libraries',nested,1,1,'Draft','all')
    paths=json.loads((root/'libraries'/'inputs.json').read_text())['inputs']
    assert all(str(p.resolve()) in paths for p in (lib,source,nested)),paths
    source.write_bytes(source.read_bytes()+b'x')
    run('Sequence.py',root/'libraries',nested,1,1,'Draft','all',error='Inputs or Blender build changed')
    print('nested library pass')

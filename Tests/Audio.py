"""Use two silent/impulse test signals to check keyframes and camera setup."""
import tempfile, wave, array, sys, subprocess, json
from pathlib import Path
with tempfile.TemporaryDirectory() as directory:
    folder=Path(directory)
    files=[]
    for j in range(2):
        f=folder/f"Test {j}.wav"
        files.append(str(f))
        with wave.open(str(f),'wb') as out:
            out.setparams((1,2,24000,0,'NONE',''))
            data=array.array('h',[0]*24000)
            data[1000*(j*12)+5]=7000
            out.writeframes(data.tobytes())
    template=(Path(__file__).resolve().parent.parent/'Resources'/'Levels.py').read_text()
    code='import bpy; bpy.ops.wm.read_factory_settings(use_empty=True)\n'+template.replace('TRACKS = []','TRACKS = '+json.dumps(files))
    code+="""
assert len(scene.sequence_editor.strips)==2 and scene.frame_end==24
assert len([x for x in scene.objects if x.type=='CAMERA'])==2
bar=next(x for x in scene.objects if x.name.startswith('01 ') and x.type=='MESH')
scene.frame_set(1)
first=bar.scale.z
scene.frame_set(12)
assert first>bar.scale.z
print('AUDIO PASS')
"""
    source=folder/'example.py'
    source.write_text(code)
    subprocess.run([sys.argv[1],'-b','--factory-startup','--disable-autoexec','--python-exit-code','1','-P',str(source)],check=True)

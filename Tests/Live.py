"""Run inside background Blender to verify session registration, review and execution."""
import bpy,runpy,tempfile,json
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch
with tempfile.TemporaryDirectory() as folder, patch.object(Path,'home',return_value=Path(folder)):
    ns=runpy.run_path(str(Path(__file__).resolve().parents[1]/'Resources/Connect.py'))
    path=ns['PENDING']/'test.py'
    path.write_text("import bpy\nbpy.context.scene['received']=42\n")
    view=SimpleNamespace(space_data=SimpleNamespace(text=None))
    proxy=SimpleNamespace(report=lambda *args:None)
    load=ns['CTB_OT_load'].execute
    execute=ns['CTB_OT_run'].execute
    assert load(proxy,view)=={'FINISHED'}
    view.space_data.text.write(' # altered')
    assert execute(proxy,view)=={'CANCELLED'}
    assert load(proxy,view)=={'FINISHED'}
    assert execute(proxy,view)=={'FINISHED'}
    assert bpy.context.scene['received']==42 and not path.exists()
    assert json.loads((ns['ROOT']/'Results/test.json').read_text())['status']=='live-complete'
    print('LIVE PASS')

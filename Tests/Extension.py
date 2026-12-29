"""Load the packaged connector in a disposable Blender profile."""
import bpy,sys,zipfile,tempfile,importlib.util
from pathlib import Path
from unittest.mock import patch
with tempfile.TemporaryDirectory() as temp, patch.object(Path,'home',return_value=Path(temp)):
    with zipfile.ZipFile(sys.argv[-1]) as archive:
        assert set(archive.namelist())=={'__init__.py','blender_manifest.toml'}
        archive.extractall(temp)
    spec=importlib.util.spec_from_file_location('bl_ext.user_default.code_to_blend',Path(temp)/'__init__.py')
    module=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    for _ in range(2):
        module.register()
        assert bpy.types.CTB_PT_queue and module.PENDING.exists()
        module.unregister()
        assert not hasattr(bpy.types,'CTB_PT_queue')
print('Extension PASS')

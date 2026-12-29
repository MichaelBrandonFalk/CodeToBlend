"""Run in Blender's Text Editor to add a session-only Code To Blend sidebar."""
import bpy, json, traceback
from pathlib import Path

ROOT = Path.home()/'Library/Application Support/Code To Blend'
PENDING = ROOT/'Live'

loaded = {}

def pending():
    return sorted(PENDING.glob('*.py'), key=lambda p:p.stat().st_mtime)

def respond(job, state, message):
    result=ROOT/'Results'/(job+'.json')
    result.parent.mkdir(exist_ok=True)
    temp=result.with_suffix('.tmp')
    temp.write_text(json.dumps(dict(id=job,status=state,message=message)))
    temp.replace(result)

class CTB_OT_load(bpy.types.Operator):
    bl_idname='ctb.load'
    bl_label='Review next script'
    def execute(self,context):
        jobs=pending()
        if not jobs:
            self.report({'INFO'}, 'Queue is empty')
            return {'CANCELLED'}
        path=jobs[0]
        source=path.read_text(encoding='utf-8')
        text=bpy.data.texts.new('Review '+path.name)
        text.write(source)
        context.space_data.text=text
        loaded.clear()
        loaded.update(text=text,source=text.as_string(),path=path)
        return {'FINISHED'}

class CTB_OT_run(bpy.types.Operator):
    bl_idname='ctb.run'
    bl_label='Run reviewed text in this file'
    bl_options={'REGISTER','UNDO'}
    def invoke(self,context,event):
        return context.window_manager.invoke_confirm(self,event)
    def execute(self,context):
        text=context.space_data.text
        if not text or text!=loaded.get('text') or text.as_string()!=loaded.get('source'):
            self.report({'ERROR'},'Reload and review the pending script first')
            return {'CANCELLED'}
        path=loaded['path']
        if not path.exists():
            self.report({'ERROR'},'Request no longer pending')
            return {'CANCELLED'}
        code=loaded['source']
        path.unlink()
        loaded.clear()
        try:
            exec(compile(code,str(path),'exec'),dict(__name__='__main__',__file__=str(path)))
            respond(path.stem,'live-complete','Ran in Blender. Save a copy manually.')
        except BaseException:
            respond(path.stem,'failed',traceback.format_exc())
            self.report({'ERROR'},'Script failed. Check Code To Blend results.')
            return {'CANCELLED'}
        return {'FINISHED'}

class CTB_PT_queue(bpy.types.Panel):
    bl_label='Code To Blend'
    bl_idname='CTB_PT_queue'
    bl_space_type='TEXT_EDITOR'
    bl_region_type='UI'
    bl_category='Code To Blend'
    def draw(self,context):
        self.layout.label(text='Save a backup before running.')
        self.layout.operator('ctb.load')
        self.layout.operator('ctb.run')

classes=(CTB_OT_load,CTB_OT_run,CTB_PT_queue)
def register():
    PENDING.mkdir(parents=True,exist_ok=True)
    for cls in classes: bpy.utils.register_class(cls)

def unregister():
    loaded.clear()
    for cls in reversed(classes): bpy.utils.unregister_class(cls)

if __name__ in ('__main__','<run_path>'):
    for cls in reversed(classes):
        old=getattr(bpy.types,cls.__name__,None)
        if old:
            if old.__module__.startswith('bl_ext.'):
                raise RuntimeError('The extension is already enabled')
            bpy.utils.unregister_class(old)
    register()

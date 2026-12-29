import bpy
# Append only this collection, then embed supported resources in the new file.
if bpy.ops.file.pack_all()!={'FINISHED'}:
    raise RuntimeError('Pack failed')
remaining=[p for p in bpy.utils.blend_paths(absolute=True,packed=False) if p]
if remaining:
    raise RuntimeError('External references remain. Keep the originals: '+repr(remaining))

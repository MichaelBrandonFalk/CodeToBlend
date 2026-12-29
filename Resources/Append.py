# Append an independent copy. External textures may still depend on source files.
import bpy
SOURCE = None
COLLECTION = None
OFFSET = 0
if not SOURCE or not COLLECTION:
    raise ValueError('Choose a saved collection from the asset library')
with bpy.data.libraries.load(SOURCE, link=False) as (available, requested):
    if COLLECTION not in available.collections:
        raise ValueError('Collection missing. Inspect and bookmark the source again.')
    requested.collections=[COLLECTION]
collection=requested.collections[0]
bpy.context.scene.collection.children.link(collection)
if OFFSET:
    for obj in collection.all_objects:
        if not obj.parent:
            obj.delta_location.x+=OFFSET

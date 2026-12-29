"""Camera rig for a saved scene. Edit these settings before running."""
STYLE = 'Orbit'
TARGET = ''  # optional object name, e.g. Fox • Controls
RADIUS, HEIGHT, LENS = 9.0, 2.0, 46.0
START_ANGLE, END_ANGLE = 0.0, 360.0
DOLLY_END = 5.0
import bpy
from mathutils import Vector
from math import radians
scene=bpy.context.scene
a,b=scene.frame_start,scene.frame_end
scene.frame_set(a)
if TARGET and TARGET not in scene.objects: raise ValueError('Unknown target '+TARGET)
subject=scene.objects.get(TARGET)
group=bpy.data.collections.new('Camera • '+STYLE)
scene.collection.children.link(group)
def add(name,data=None):
    obj=bpy.data.objects.new(name,data)
    group.objects.link(obj)
    return obj
focus=add('Focus')
focus.empty_display_type='SPHERE'
focus.empty_display_size=.2
focus.location=(0,0,1.5)
if subject:
    focus.location=(0,0,0)
    focus.constraints.new('COPY_LOCATION').target=subject
pivot=add('Travel')
if STYLE!='Track': pivot.parent=focus
else: pivot.location=focus.matrix_world.translation if not subject else subject.matrix_world.translation
cam=add('Camera • '+STYLE,bpy.data.cameras.new('Lens'))
cam.data.lens=LENS
cam.parent=pivot
cam.location=(0,-RADIUS,HEIGHT)
track=cam.constraints.new('TRACK_TO')
track.target=focus
track.track_axis='TRACK_NEGATIVE_Z'
track.up_axis='UP_Y'
# Preserve marker names and times. Use this camera throughout the new shot.
for marker in scene.timeline_markers:
    if marker.camera: marker.camera=cam
scene.camera=cam
if STYLE=='Orbit':
    end=b+1 if abs(END_ANGLE-START_ANGLE)==360 else b
    for f,value in [(a,START_ANGLE),(end,END_ANGLE)]:
        pivot.rotation_euler.z=radians(value)
        pivot.keyframe_insert(data_path='rotation_euler',index=2,frame=f)
    for fc in pivot.animation_data.action.fcurves:
        for key in fc.keyframe_points: key.interpolation='LINEAR'
elif STYLE=='Dolly':
    for f,value in [(a,RADIUS),(b,DOLLY_END)]:
        cam.location.y=-value
        cam.keyframe_insert(data_path='location',index=1,frame=f)
elif STYLE=='Track':
    if not subject: raise ValueError('Set TARGET to a moving object name')
else: raise ValueError(STYLE)
scene.frame_set(a)

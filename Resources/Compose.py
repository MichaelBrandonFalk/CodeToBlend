"""Code To Blend 1.3. Edit the scene calls in the string below or adjust the Blender helpers."""
import ast, bpy, math, re
from mathutils import Vector

instructions = ""  # SCENE
s=bpy.context.scene
s.render.engine='BLENDER_EEVEE_NEXT'
s.render.resolution_x,s.render.resolution_y=1280,720
s.render.resolution_percentage=100
s.render.fps,s.frame_start,s.frame_end=24,1,72
s.world=bpy.data.worlds.new('Sky')
group=bpy.data.collections.new('Cast')
s.collection.children.link(group)
group.asset_mark()
objects={}
styles={}
ground,sky,arc='#283954','#15203a',18
moves={}
def number(v,limit=1000):
    if type(v) not in (int,float) or not -limit<=v<=limit:raise ValueError('Expected bounded number')
    return float(v)
def vector(v):
    if not isinstance(v,(list,tuple,Vector)) or len(v)!=3:raise ValueError('Use [x,y,z]')
    return Vector([number(n) for n in v])
def rgb(value):
    if isinstance(value,str):
        value=dict(gray='#9099aa',grey='#9099aa',white='#ffffff',black='#111111',red='#ef2424',blue='#295ae7',green='#28ba72',yellow='#ffd524',orange='#ff8624').get(value.lower(),value)
    if not isinstance(value,str) or not re.fullmatch('#?[a-fA-F0-9]{6}',value):raise ValueError('Use #RRGGBB color')
    h=value.lstrip('#')
    return tuple((int(h[i:i+2],16)/255)**2.2 for i in (0,2,4))
def paint(o,color):
    c=rgb(color)
    if c not in styles:
        m=bpy.data.materials.new(color)
        m.diffuse_color=(*c,1)
        m.use_nodes=True
        inputs=m.node_tree.nodes['Principled BSDF'].inputs
        inputs['Base Color'].default_value=m.diffuse_color
        inputs['Roughness'].default_value=.32
        inputs['Metallic'].default_value=.18
        if c[0]>.75 and c[1]>.5 and c[2]<.7:
            inputs['Emission Color'].default_value=(*c,1)
            inputs['Emission Strength'].default_value=1.7
        styles[c]=m
    o.data.materials.append(styles[c])
def attach(o,name,color,parent):
    if not isinstance(name,str) or not 0<len(name)<=100:raise ValueError('Use short names')
    if name in objects:name=name+'.'+str(len(objects))
    if parent:
        if parent not in objects:raise ValueError('Define parent first: '+str(parent))
        o.parent=objects[parent]
    o.name=name
    objects[name]=o
    for c in list(o.users_collection): c.objects.unlink(o)
    group.objects.link(o)
    if o.data:paint(o,color)
def part(name,kind,color,at,size,rot=(0,0,0),parent=''):
    if kind=='plane' and name.lower() in ('sky','ground','floor','background','backdrop','groundplane','skyplane'):
        # Environment planes can occlude an entire set. Use the studio environment instead.
        global sky,ground
        rgb(color)
        if name.lower() in ('ground','floor','groundplane'):ground=color
        else:sky=color
        return
    if isinstance(size,str):parent,size=size,[.35,.35,.35]
    if isinstance(rot,str):parent,rot=rot,[0,0,0]
    kind={'cube':'box','ball':'sphere','ring':'torus','empty':'group','ellipsoid':'sphere','disc':'cylinder'}.get(kind,kind)
    d=vector(size)
    if kind=='group':
        o=bpy.data.objects.new(name,None)
    elif kind=='text':
        font=bpy.data.curves.new(name,'FONT')
        font.body=name
        font.align_x=font.align_y='CENTER'
        font.extrude=.035
        o=bpy.data.objects.new(name,font)
        group.objects.link(o)
        bpy.context.view_layer.update()
        o.scale=(d.x/max(.001,o.dimensions.x),d.z/max(.001,o.dimensions.y),1)
        rot=vector(rot)
        rot.x+=90
    else:
        mesh=bpy.ops.mesh
        if kind=='box':mesh.primitive_cube_add()
        elif kind in ('sphere','capsule'):mesh.primitive_uv_sphere_add(segments=40,ring_count=24)
        elif kind=='ico':mesh.primitive_ico_sphere_add(subdivisions=2)
        elif kind=='torus':mesh.primitive_torus_add(major_radius=.8,minor_radius=.2)
        elif kind=='plane':mesh.primitive_plane_add()
        elif kind=='cylinder':mesh.primitive_cylinder_add(vertices=48)
        elif kind in ('cone','pyramid'):mesh.primitive_cone_add(vertices=4 if kind=='pyramid' else 48)
        else:raise ValueError('Unknown part type '+str(kind))
        o=bpy.context.object
        for axis in range(3):
            if d[axis]<=0:d[axis]=.025
        for v in o.data.vertices:
            v.co.x*=d.x/2
            v.co.y*=d.y/2
            if kind=='capsule':
                h=min(d.x,d.y,d.z)/2
                v.co.z=v.co.z*h+math.copysign(d.z/2-h,v.co.z)
            else:v.co.z*=d.z/(.4 if kind=='torus' else 2)
        if kind in ('sphere','capsule','torus'):
            for face in o.data.polygons:face.use_smooth=True
        if kind in ('box','cylinder','cone'):
            bevel=o.modifiers.new('Edge light','BEVEL')
            bevel.width=min(d)*.055
            bevel.segments=3
            o.modifiers.new('Normals','WEIGHTED_NORMAL')
    attach(o,name,color,parent)
    o.location=vector(at)
    o.rotation_euler=vector(rot)*(math.pi/180)
def line(name,color,radius,points,parent=''):
    if isinstance(points,str) and len(points)<32768:
        import json
        points=json.loads(points)
    if parent==[0,0,0]:parent=""
    if not isinstance(parent,str):raise ValueError("line takes name, color, radius and points only. Omit rotation.")
    if not 2<=len(points)<=512 or number(radius)<=0:raise ValueError('Invalid line')
    c=bpy.data.curves.new(name,'CURVE')
    c.dimensions='3D'
    c.bevel_depth=radius
    c.bevel_resolution=3
    spline=c.splines.new('POLY')
    spline.points.add(len(points)-1)
    for p,v in zip(spline.points,points):p.co=(*vector(v),1)
    attach(bpy.data.objects.new(name,c),name,color,parent)
def mesh(name,color,verts,faces,parent=''):
    if not 3<=len(verts)<=1024 or not 1<=len(faces)<=1024:raise ValueError('Check vertex and face count')
    for face in faces:
        if not 3<=len(face)<=64 or any(type(i)!=int or not 0<=i<len(verts) for i in face) or len(set(face))!=len(face):
            raise ValueError('Use distinct zero-based vertex indices for each face')
    m=bpy.data.meshes.new(name)
    m.from_pydata([vector(v) for v in verts],[],faces)
    m.validate()
    m.update()
    attach(bpy.data.objects.new(name,m),name,color,parent)
def stage(floor,world,angle=18):
    global ground,sky,arc
    rgb(floor);rgb(world)
    ground,sky,arc=floor,world,number(angle,360)
def move(name,frame,at,rot=(0,0,0)):
    if type(frame)!=int or not 1<=frame<=72:raise ValueError('Frames must be integers from 1 to 72')
    moves.setdefault(name,{})[frame]=(vector(at),vector(rot)*(math.pi/180))
calls=dict(part=part,line=line,mesh=mesh,stage=stage,move=move)
try:
    if len(instructions)>64000:raise ValueError('Scene too large')
    tree=ast.parse(instructions)
    if len(tree.body)>400 or len(instructions)>64000:raise ValueError('Scene too large')
    seen=set()
    for node in tree.body:
        call=getattr(node,'value',None)
        if not (isinstance(node,ast.Expr) and isinstance(call,ast.Call) and isinstance(call.func,ast.Name)
                and call.func.id in calls and not call.keywords):raise ValueError('Only part, move, stage, mesh and line calls are supported')
        if len(objects)>=150 and call.func.id in ("part","line","mesh"):raise ValueError('Simplify to 150 objects')
        signature=ast.dump(call)
        if signature in seen:continue
        seen.add(signature)
        calls[call.func.id](*(ast.literal_eval(a) for a in call.args))
    # Seat coaxial, static tiers. Leave authored motion, parenting and separate props alone.
    if not moves and not any(o.parent for o in objects.values()):
        bpy.context.view_layer.update()
        from collections import defaultdict
        stacks=defaultdict(list)
        for o in objects.values():
            if o.type=='MESH':
                stacks[tuple(round(v,3) for v in o.location.xy)].append(o)
        for stack in stacks.values():
            if len(stack)<3:continue
            stack.sort(key=lambda o:(o.location.z,-o.dimensions.x))
            base=stack[0]
            if base.dimensions.x<max(o.dimensions.x for o in stack)*.75:continue
            top=base.location.z+base.dimensions.z/2
            shift=0
            # Reseat small base fittings on the nearest top edge of their platform.
            for detail in objects.values():
                if 'basedetail' not in detail.name.lower() or detail in stack:continue
                nearest=min(stack,key=lambda tier:abs(tier.location.z-detail.location.z))
                if max(detail.dimensions)>.25*max(nearest.dimensions):continue
                offset=detail.location-nearest.location
                for i in (0,1):
                    limit=max(0,nearest.dimensions[i]/2-detail.dimensions[i]*.6)
                    detail.location[i]=nearest.location[i]+max(-limit,min(limit,offset[i]))
                detail.location.z=nearest.location.z+(nearest.dimensions.z+detail.dimensions.z)*.5
            for o in stack[1:]:
                o.location.z-=shift
                gap=o.location.z-o.dimensions.z/2-top
                if 0<gap<=max(base.dimensions.x*.65,0.45):
                    shift+=gap
                    o.location.z-=gap
                top=max(top,o.location.z+o.dimensions.z/2)
            for detail in objects.values():
                if 'basedetail' in detail.name.lower() and detail not in stack:
                    detail.location.z=min(detail.location.z,base.location.z+base.dimensions.z*.5+detail.dimensions.z*.5)
        # Keep common facial details seated on round heads, even when a draft
        # used diameter as radius or pointed the face away from the camera.
        eyes=[o for o in objects.values() if 'eye' in o.name.lower() and o.type=='MESH']
        heads=[o for o in objects.values() if o.type=='MESH' and any(t in o.name.lower() for t in ('head','face','topsnowball'))]
        if len(eyes)==2 and len(heads)==1:
            head=heads[0]
            if max(head.dimensions)>1.8*min(head.dimensions) and 'snowball' in head.name.lower():
                head.dimensions=(max(head.dimensions),)*3
            bpy.context.view_layer.update()
            x,y,z=head.location
            w,d,h=head.dimensions
            for side,o in zip((-1,1),sorted(eyes,key=lambda v:v.location.x)):
                o.location=(x+side*.19*w,y-.45*d,z+.07*h)
                if max(o.dimensions)>.22*w:o.dimensions=(.10*w,)*3
            for o in objects.values():
                if 'nose' in o.name.lower():
                    o.rotation_euler.x=math.pi/2
                    o.location=(x,y-.60*d,z-.06*h)
                if 'hat' in o.name.lower() and o.location.z<=z+.3*h:
                    band='band' in o.name.lower()
                    o.location=(x,y,z+(.53 if band else .65)*h)
                    o.dimensions=(w*.88,d*.88,.09*h) if band else (w*.85,d*.85,.48*h)
    for name,keys in moves.items():
        if name not in objects:raise ValueError('Missing animated part '+name)
        o=objects[name]
        keys.setdefault(1,(o.location.copy(),Vector(o.rotation_euler)))
        for f,(xyz,angles) in sorted(keys.items()):
            o.location=xyz
            o.rotation_euler=angles
            for field in ['location','rotation_euler']:o.keyframe_insert(data_path=field,frame=f)
    if abs(arc)<1 and not any(len(set(tuple(x)+tuple(y) for x,y in k.values()))>1 for k in moves.values()):arc=25
    shapes=[o for o in objects.values() if o.data]
    if not shapes:raise ValueError('Add visible geometry')
except Exception as exc:
    raise ValueError('SCENE ERROR at line '+str(getattr(globals().get('node'),'lineno',1))+': '+str(exc)[:180]) from exc

# Frame the union of sampled animated poses, including all authored keys.
lo=Vector((1e9,)*3)
hi=-lo
frames=set(range(1,73,5))|{72}
for keys in moves.values():frames.update(keys)
for f in sorted(frames):
    s.frame_set(f)
    for o in shapes:
        for v in o.bound_box:
            point=o.matrix_world @ Vector(v)
            for j in range(3):
                lo[j]=min(lo[j],point[j])
                hi[j]=max(hi[j],point[j])
center=(lo+hi)*.5
scale=max(hi-lo)
if not .001<scale<10000:raise ValueError('SCENE ERROR: invalid scene scale')
if max(hi-lo)>7*max(.001,sorted(hi-lo)[1]):
    raise ValueError('SCENE ERROR: Scene extremely thin. Use world coordinates, no parents, and 4 units total height with solid connected volumes.')
s.world.color=rgb(sky)
bpy.ops.mesh.primitive_plane_add(size=scale*80,location=(center.x,center.y,lo.z-.003*scale))
floor=bpy.context.object
floor.name='Studio • Ground'
paint(floor,ground)
def aim(o):o.rotation_euler=(center-o.location).to_track_quat('-Z','Y').to_euler()
for loc,power,tint in [((-1,-1.4,1.6),46,(1,.87,.72)),((1,-.55,.74),20,(.54,.72,1)),((.5,1,1.2),52,(.85,.95,1))]:
    bpy.ops.object.light_add(type='AREA',location=center+Vector(loc)*scale)
    lamp=bpy.context.object
    lamp.data.energy=power*scale**2
    lamp.data.color=tint
    lamp.data.size=scale
    aim(lamp)
bpy.ops.object.camera_add()
camera=s.camera=bpy.context.object
camera.data.lens=48
camera.data.clip_start=.001*scale
camera.data.clip_end=120*scale
distance=max((hi.z+.3*max(hi.x-lo.x,hi.y-lo.y)-lo.z)*2.85,
             math.hypot(hi.x-lo.x,hi.y-lo.y)*1.83)
for f in range(1,73):
    a=math.radians(arc*(f-36.5)/71)
    camera.location=center+Vector((math.sin(a),-math.cos(a),.26))*distance
    aim(camera)
    for field in ['location','rotation_euler']:camera.keyframe_insert(data_path=field,frame=f)
s.frame_set(1)

"""Shared Mac sequence worker. Run inside Blender with a locked output directory."""
import fcntl, hashlib, json, os, re, struct, time, uuid, zlib
from pathlib import Path

def lock(folder):
    handle=(folder/'.render.lock').open('a+')
    try: fcntl.flock(handle,fcntl.LOCK_EX|fcntl.LOCK_NB)
    except BlockingIOError: raise RuntimeError('Another writer owns '+str(folder))
    return handle

def digest(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f,'sha256').hexdigest()

def write(path,value):
    tmp=path.with_suffix('.'+uuid.uuid4().hex+'.tmp')
    tmp.write_text(json.dumps(value,sort_keys=True,indent=2))
    tmp.replace(path)

def validate(path,width,height,alpha):
    # Blender writes non-interlaced RGB(A) 8-bit PNGs. Inflate every scanline.
    with path.open('rb') as f:
        if f.read(8)!=b'\x89PNG\r\n\x1a\n': raise ValueError('PNG signature')
        stream=zlib.decompressobj()
        stride=1+width*(4 if alpha else 3)
        size=0
        first=True
        while True:
            n,kind=struct.unpack('>I4s',f.read(8))
            if n>128*1024**2: raise ValueError('PNG chunk too large')
            data=f.read(n)
            if len(data)!=n or zlib.crc32(kind+data)!=struct.unpack('>I',f.read(4))[0]:
                raise ValueError('PNG checksum')
            if first:
                if kind!=b'IHDR' or struct.unpack('>IIBBBBB',data)!=(width,height,8,6 if alpha else 2,0,0,0):
                    raise ValueError('PNG format')
                first=False
            if kind==b'IDAT':
                buf=stream.decompress(data,height*stride-size+1)
                if size+len(buf)>height*stride or any(x>4 for x in buf[(-size)%stride::stride]):
                    raise ValueError('PNG scanline')
                size+=len(buf)
            if kind==b'IEND':
                if n or not stream.eof or stream.unused_data or size!=height*stride or f.read(1):
                    raise ValueError('Incomplete PNG')
                return digest(path)

def dependencies(master):
    import bpy
    paths={master}
    for name in bpy.utils.blend_paths(absolute=True,packed=False,local=False):
        if name: paths.add(Path(name))
    for lib in bpy.data.libraries:
        if not lib.packed_file: paths.add(Path(bpy.path.abspath(lib.filepath,library=lib.parent)))
    for image in bpy.data.images:
        if image.source=='SEQUENCE' and not image.packed_file:
            file=Path(bpy.path.abspath(image.filepath,library=image.library))
            match=re.search(r'(\d+)$',file.stem)
            if not match: raise ValueError('Cannot enumerate sequence '+str(file))
            paths.update(file.parent.glob(file.stem[:match.start()]+'[0-9]'*len(match[0])+file.suffix))
    for item in bpy.data.volumes:
        if item.is_sequence:
            file=Path(bpy.path.abspath(item.filepath,library=item.library))
            paths.update(file.parent.glob('*'+file.suffix))
    cache=master.parent/('blendcache_'+master.stem)
    if cache.is_dir(): paths.add(cache)
    if os.getenv('OCIO'): paths.add(Path(os.environ['OCIO']).parent)
    side=master.with_suffix('.inputs.json')
    if side.exists():
        paths.add(side)
        names=json.loads(side.read_text())
        if not isinstance(names,list) or any(not isinstance(n,str) or not n for n in names):
            raise ValueError('Expected an array of dependency paths in '+str(side))
        for name in names: paths.add(master.parent/name)
    files=set()
    for path in paths:
        if '<UDIM>' in path.name:
            tiles=list(path.parent.glob(path.name.replace('<UDIM>','[0-9]'*4)))
            if not tiles: raise ValueError('Missing tiles '+str(path))
            files.update(tiles)
        elif path.is_dir():
            if path.resolve() in (Path.home(),Path('/'),master.parent.resolve()):
                raise ValueError('Declare a specific cache folder '+str(path))
            files.update(p for p in path.rglob('*') if p.is_file())
        else: files.add(path)
    return {str(p.resolve()):digest(p) for p in sorted(files)}

def sequence(dest,master,s,ids,options):
    import bpy
    r=s.render
    r.image_settings.file_format='PNG'
    r.image_settings.color_depth='8'
    r.image_settings.color_mode='RGBA' if r.film_transparent else 'RGB'
    r.use_multiview=False
    r.use_border=False
    r.use_file_extension=True
    width=r.resolution_x*r.resolution_percentage//100
    height=r.resolution_y*r.resolution_percentage//100
    fmt=width,height,r.film_transparent
    if any(n.type=='OUTPUT_FILE' and not n.mute for n in getattr(s.node_tree,'nodes',[])):
        raise ValueError('Disable compositor File Output nodes before queueing')
    frames=dest/'frames'
    manifest=dest/'inputs.json'
    inputs=dependencies(master)
    recipe=dict(build=bpy.app.build_hash.decode(),version=bpy.app.version_string,
                worker=digest(Path(__file__)),options=options,inputs=inputs,
                engine=r.engine,format=list(fmt),color=s.view_settings.view_transform,
                ocio=os.getenv('OCIO',''),look=s.view_settings.look)
    if manifest.exists():
        if json.loads(manifest.read_text())!=recipe:
            raise RuntimeError('Inputs or Blender build changed. Create a new shot or revision.')
    elif frames.exists(): raise RuntimeError('Untracked frames. Create a new shot or revision.')
    else: write(manifest,recipe)
    frames.mkdir(exist_ok=True)
    for stale in frames.glob('.*.part.png'): stale.unlink()
    for i in ids:
        f=frames/f'{i:05}.png'
        stamp=f.with_suffix('.json')
        if f.exists():
            try:
                sha=validate(f,*fmt)
                record=json.loads(stamp.read_text())
                if record['frame']==i and record['sha256']==sha: continue
            except (OSError,ValueError,KeyError,TypeError,struct.error,zlib.error): pass
            bad=dest/'quarantine'
            bad.mkdir(exist_ok=True)
            f.replace(bad/(uuid.uuid4().hex+'-'+f.name))
        start=time.monotonic()
        s.frame_set(i)
        tmp=frames/('.'+uuid.uuid4().hex+'.part.png')
        r.filepath=str(tmp)
        try:
            if 'FINISHED' not in bpy.ops.render.render(write_still=True): raise RuntimeError('Render cancelled')
            sha=validate(tmp,*fmt)
            if dependencies(master)!=inputs: raise RuntimeError('Inputs changed while rendering')
            write(stamp,dict(frame=i,sha256=sha,seconds=time.monotonic()-start,bytes=tmp.stat().st_size))
            tmp.replace(f)
            print('DONE',i,flush=True)
        finally: tmp.unlink(missing_ok=True)
    if dependencies(master)!=inputs: raise RuntimeError('Inputs changed during validation')

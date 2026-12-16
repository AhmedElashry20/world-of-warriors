"""Blender offline body atlas trial. Never edits the source rig or game assets."""
import bpy, numpy as np, sys,json,argparse
from pathlib import Path
SLOTS=['Mark_Kitel_1','Mark_Pants_1','Mark_HeadMasked','Mark_Helmet1',
       'Mark_Plate_1','Mark_Gloves_1','Mark_Pouches_1','Mark_Boots_2']
def collect_body():
    # The runtime constructs NimrBody. The FBX can have separate skinned objects.
    import bmesh
    parts=[]
    for ob in list(bpy.context.scene.objects):
        if ob.type!='MESH':continue
        mesh=ob.data=ob.data.copy()
        selected={i for i,m in enumerate(mesh.materials) if m and m.name in SLOTS}
        if not selected:continue
        bm=bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.delete(bm,geom=[f for f in bm.faces if f.material_index not in selected],context='FACES')
        if not bm.faces:
            bm.free()
            continue
        bm.to_mesh(mesh)
        bm.free()
        if not mesh.uv_layers.active:raise ValueError('Missing body UVs')
        for layer in list(mesh.uv_layers):
            if layer.name!=mesh.uv_layers.active.name:mesh.uv_layers.remove(layer)
        mesh.uv_layers.active.name="BodyUV"
        parts.append(ob)
    if not parts:raise ValueError("No matching body parts")
    rigs={o.find_armature() for o in parts}
    if len(rigs)!=1:raise ValueError("Body uses multiple rigs")
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:o.select_set(True)
    obj=bpy.context.view_layer.objects.active=parts[0]
    if len(parts)>1:bpy.ops.object.join()
    mesh=obj.data
    names=[mesh.materials[f.material_index].name for f in mesh.polygons]
    if set(names)!=set(SLOTS):raise ValueError('Missing slots '+str(set(SLOTS)-set(names)))
    mats={m.name:m for m in mesh.materials if m}
    mesh.materials.clear()
    for name in SLOTS:mesh.materials.append(mats[name])
    for face,name in zip(mesh.polygons,names):face.material_index=SLOTS.index(name)
    obj.name="BodyTrial"
    return obj

def export_selected(obj,path):
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    if obj.find_armature():obj.find_armature().select_set(True)
    status=bpy.ops.export_scene.gltf(filepath=str(path),use_selection=True,export_format='GLB',export_animations=False,export_all_influences=True)
    if 'FINISHED' not in status:raise RuntimeError('GLB export failed')

def export_body(obj,path):
    # Keep rigged exports intact. Frame a separate evaluated mesh in the same rest pose.
    export_selected(obj,path)
    bpy.context.view_layer.update()
    dep=bpy.context.evaluated_depsgraph_get()
    evaluated=obj.evaluated_get(dep)
    mesh=bpy.data.meshes.new_from_object(evaluated,depsgraph=dep)
    mesh.transform(evaluated.matrix_world)
    mesh.update()
    proxy=bpy.data.objects.new("StillBody",mesh)
    bpy.context.scene.collection.objects.link(proxy)
    bpy.context.view_layer.update()
    print("Reference bounds",tuple(proxy.dimensions))
    export_selected(proxy,path.with_name(path.stem+"_still.glb"))
    bpy.data.objects.remove(proxy,do_unlink=True)
    bpy.data.meshes.remove(mesh)

def build(obj,dest,n,team,overrides,fixture):
    mesh=obj.data
    if len(mesh.materials)!=8 or {m.name for m in mesh.materials}!=set(SLOTS):
        raise ValueError('Expected exactly the eight body materials. Keep detail meshes separate.')
    if not mesh.uv_layers.active or mesh.shape_keys: raise ValueError('Check UVs and morph targets before export')
    if not set(overrides)<=set(SLOTS): raise ValueError('Unknown wardrobe slot')
    canvas=np.zeros((2*n,4*n,4),dtype=np.float32)
    pad=max(2,n//64)
    # Move whole faces by integral repeats, never wrap individual corners.
    # Allocate enough repeated texels for faces crossing a UV seam.
    uv=mesh.uv_layers.active.data
    coords=np.array([tuple(loop.uv) for loop in uv],dtype=np.float64)
    if not np.isfinite(coords).all():raise ValueError('Invalid UVs')
    indices=[SLOTS.index(mesh.materials[f.material_index].name) for f in mesh.polygons]
    radius=np.full(8,.5)
    for face in mesh.polygons:
        sl=slice(face.loop_start,face.loop_start+face.loop_total)
        points=coords[sl]
        points-=np.floor((points.min(0)+points.max(0))*.5)
        i=indices[face.index]
        radius[i]=max(radius[i],np.abs(points-.5).max())
    sides=[]
    original=[]
    for i,key in enumerate(SLOTS):
        side=int((n-2*pad)/(2*radius[i]))
        if side<8:raise ValueError(f'UV range too large for {key}')
        sides.append(side)
        stem='Mark_Head' if key=='Mark_HeadMasked' else key
        if fixture:
            tile=np.ones((side,side,4),dtype=np.float32)
            tile[:,:,:3]=[(i+1)/8,.45,.25]
        else:
            path=Path(overrides.get(key,root/'assets/characters/nimr/textures'/(stem+'_albedo.jpg')))
            if not path.exists() or path.stat().st_size<256: raise ValueError('Missing texture or LFS pointer: '+str(path))
            image=bpy.data.images.load(str(path),check_existing=False)
            image.scale(side,side)
            tile=np.empty(side*side*4,dtype=np.float32)
            image.pixels.foreach_get(tile)
            tile=tile.reshape(side,side,4)
            bpy.data.images.remove(image)
        tone={'Mark_Boots_2':(.62,.52,.4),'Mark_HeadMasked':(.74,.68,.66)}.get(key,(1,1,1))
        tile[:,:,:3]*=tone
        if team>=0 and key!='Mark_HeadMasked':
            cloth=i<2 and key in overrides
            tint=[(.74,.68,.58),(1,1,1)] if cloth else [(1.06,.98,.78),(.58,.57,.56)]
            tile[:,:,:3]*=tint[team]
        # Export a matched eight-material baseline, with identical tint and lighting.
        image=bpy.data.images.new(key+'_comparison',side,side)
        image.pixels.foreach_set(tile.ravel())
        image.update()
        mat=bpy.data.materials.new(key+'_comparison')
        mat.use_nodes=True
        node=mat.node_tree.nodes.new('ShaderNodeTexImage')
        node.image=image
        mat.node_tree.links.new(node.outputs['Color'],mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
        original.append(mat)
        x=(i%4)*n;y=(i//4)*n
        offset=(n-side)//2
        pixels=(np.arange(n)-offset)%side
        canvas[y:y+n,x:x+n]=tile[pixels[:,None],pixels[None,:]]
    (dest/'tiles.json').write_text(json.dumps(dict(zip(SLOTS,sides))))
    print('Periodic atlas texels per repeat',sides)
    for i,m in enumerate(list(mesh.materials)):mesh.materials[i]=original[SLOTS.index(m.name)]
    export_body(obj,dest/'before.glb')
    uv=mesh.uv_layers.active.data
    for face in mesh.polygons:
        i=indices[face.index]
        for j in face.loop_indices:
            u,v=coords[j]
            side=sides[i]
            offset=(n-side)//2
            uv[j].uv=((i%4*n+offset+u*side)/(4*n),(i//4*n+offset+v*side)/(2*n))
        face.material_index=0
    tex=bpy.data.images.new('BodyAtlas',4*n,2*n)
    tex.pixels.foreach_set(canvas.ravel())
    tex.update()
    tex.filepath_raw=str(dest/'body.png')
    tex.file_format='PNG'
    tex.save()
    mat=bpy.data.materials.new('BodyAtlas')
    mat.use_nodes=True
    nodes=mat.node_tree.nodes
    img=nodes.new('ShaderNodeTexImage')
    img.image=tex
    mat.node_tree.links.new(img.outputs['Color'],nodes['Principled BSDF'].inputs['Base Color'])
    mesh.materials.clear()
    mesh.materials.append(mat)
    assert len(mesh.materials)==1 and all(p.material_index==0 for p in mesh.polygons)
    print('Body atlas materials 8 -> 1, triangles',sum(len(p.vertices)-2 for p in mesh.polygons),'fixture',fixture)
if __name__=='__main__':
    if not bpy.app.background:raise RuntimeError('Use factory-startup background mode only')
    root=Path(__file__).resolve().parents[2]
    parser=argparse.ArgumentParser()
    parser.add_argument('out',type=Path)
    parser.add_argument('--lod',action='store_true')
    parser.add_argument('--fixture',action='store_true')
    parser.add_argument('--team',type=int,choices=[-1,0,1],default=-1)
    parser.add_argument('--overrides',type=Path,help='JSON mapping of material names to absolute albedo paths')
    args=parser.parse_args(sys.argv[sys.argv.index('--')+1:])
    out=args.out.resolve()
    if out.is_relative_to(root):raise ValueError('Select a fresh directory outside checkout')
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if args.fixture:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32,ring_count=16)
        obj=bpy.context.object
        for name in SLOTS:obj.data.materials.append(bpy.data.materials.new(name))
        for f in obj.data.polygons:f.material_index=f.index%8
    else:
        path=root/'assets/characters/nimr/nimr.fbx'
        if not path.exists() or path.stat().st_size<256:raise ValueError('Fetch the licensed FBX with Git LFS')
        bpy.ops.import_scene.fbx(filepath=str(path))
        obj=collect_body()
    overrides=json.loads(args.overrides.read_text()) if args.overrides else {}
    out.mkdir(parents=True,exist_ok=False)
    build(obj,out,64 if args.fixture else 1024,args.team,overrides,args.fixture)
    export_body(obj,out/'body.glb')
    if args.lod:
        import bmesh
        rows=[]
        for level,target in enumerate((20000,8000,3000)):
            copy=obj.copy()
            copy.data=obj.data.copy()
            bpy.context.scene.collection.objects.link(copy)
            bpy.ops.object.select_all(action='DESELECT')
            bpy.context.view_layer.objects.active=copy
            copy.select_set(True)
            mesh=copy.data
            bm=bmesh.new()
            bm.from_mesh(mesh)
            bmesh.ops.triangulate(bm,faces=list(bm.faces))
            bm.to_mesh(mesh)
            bm.free()
            mod=copy.modifiers.new("Budget",'DECIMATE')
            mod.ratio=min(1,target/len(mesh.polygons))
            mod.use_collapse_triangulate=True
            bpy.ops.object.modifier_move_to_index(modifier=mod.name,index=0)
            bpy.ops.object.modifier_apply(modifier=mod.name)
            mesh=copy.data
            bones={g.index for g in copy.vertex_groups if g.name in copy.find_armature().data.bones}
            weights=[sum(g.weight for g in v.groups if g.group in bones) for v in mesh.vertices]
            if min(weights)<.001:raise ValueError('Unbound vertices')
            bpy.ops.object.vertex_group_normalize_all(lock_active=False)
            normalized=[sum(g.weight for g in v.groups if g.group in bones) for v in mesh.vertices]
            assert max(abs(x-1) for x in normalized)<.001
            uvs=np.array([tuple(p.uv) for p in mesh.uv_layers.active.data])
            assert np.isfinite(uvs).all() and uvs.min()>=0 and uvs.max()<=1
            rows.append(dict(level=level,triangles=sum(len(f.vertices)-2 for f in mesh.polygons),
                             vertices=len(weights),min_weight_sum=min(normalized),max_weight_sum=max(normalized),
                             uv_loops=len(uvs),bone_groups=len(bones)))
            print(rows[-1])
            export_body(copy,out/f'lod{level}.glb')
            bpy.data.objects.remove(copy,do_unlink=True)
        (out/'geometry.json').write_text(json.dumps(rows,indent=2))

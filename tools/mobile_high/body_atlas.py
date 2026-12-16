"""Blender offline body atlas trial. Never edits the source rig or game assets."""
import bpy, numpy as np, sys,json,argparse
from pathlib import Path
SLOTS=['Mark_Kitel_1','Mark_Pants_1','Mark_HeadMasked','Mark_Helmet1',
       'Mark_Plate_1','Mark_Gloves_1','Mark_Pouches_1','Mark_Boots_2']
def build(obj,dest,n,team,overrides,fixture):
    mesh=obj.data
    if len(mesh.materials)!=8 or {m.name for m in mesh.materials}!=set(SLOTS):
        raise ValueError('Expected exactly the eight body materials. Keep detail meshes separate.')
    if not mesh.uv_layers.active or mesh.shape_keys: raise ValueError('Check UVs and morph targets before export')
    if not set(overrides)<=set(SLOTS): raise ValueError('Unknown wardrobe slot')
    canvas=np.zeros((2*n,4*n,4),dtype=np.float32)
    pad=max(2,n//64)
    side=n-2*pad
    for i,key in enumerate(SLOTS):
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
        x=(i%4)*n;y=(i//4)*n
        canvas[y:y+n,x:x+n]=np.pad(tile,((pad,pad),(pad,pad),(0,0)),mode='edge')
    uv=mesh.uv_layers.active.data
    for face in mesh.polygons:
        i=SLOTS.index(mesh.materials[face.material_index].name)
        for j in face.loop_indices:
            u,v=uv[j].uv
            if not (-.0001<=u<=1.0001 and -.0001<=v<=1.0001):
                raise ValueError('Tiled UV detected; split seams before baking')
            uv[j].uv=((i%4*n+pad+.5+u*(side-1))/(4*n),(i//4*n+pad+.5+v*(side-1))/(2*n))
        face.material_index=0
    tex=bpy.data.images.new('BodyAtlas',4*n,2*n)
    tex.pixels.foreach_set(canvas.ravel())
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
        obj=next(o for o in bpy.context.scene.objects if o.type=='MESH' and 'NimrBody' in o.name)
    overrides=json.loads(args.overrides.read_text()) if args.overrides else {}
    out.mkdir(parents=True,exist_ok=False)
    build(obj,out,64 if args.fixture else 1024,args.team,overrides,args.fixture)
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    if obj.find_armature():obj.find_armature().select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(out/'body.glb'),use_selection=True,export_format='GLB')

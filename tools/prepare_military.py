"""Run using Blender --background --factory-startup --disable-autoexec --python.
Uses only artist-owned data already inside the project. Keeps skinning and finger bones.
"""
import bpy, bmesh, pathlib, math
from mathutils import Vector, Matrix
ROOT = pathlib.Path(__file__).resolve().parents[1]
ASSET = ROOT/'assets/third_party/military_survivalist'
BASE = ASSET/'converted/Military'

def g(v):
    return Vector((v[0], -v[2], v[1]))

def frame(forward, across):
    f=forward.normalized(); a=(across-f*across.dot(f)).normalized(); n=f.cross(a).normalized()
    return Matrix((f,a,n)).transposed()

def texture_material(mat, color, normal):
    mat.use_nodes=True
    nodes=mat.node_tree.nodes; nodes.clear()
    p=nodes.new('ShaderNodeBsdfPrincipled'); out=nodes.new('ShaderNodeOutputMaterial')
    mat.node_tree.links.new(p.outputs['BSDF'],out.inputs['Surface'])
    p.inputs['Metallic'].default_value=0; p.inputs['Roughness'].default_value=.85
    tex=nodes.new('ShaderNodeTexImage');tex.image=color
    mat.node_tree.links.new(tex.outputs['Color'],p.inputs['Base Color'])
    if normal:
        norm=nodes.new('ShaderNodeTexImage');norm.image=normal;normal.colorspace_settings.name='Non-Color'
        nm=nodes.new('ShaderNodeNormalMap');mat.node_tree.links.new(norm.outputs['Color'],nm.inputs['Color']);mat.node_tree.links.new(nm.outputs['Normal'],p.inputs['Normal'])

def export_arm(side):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(BASE/'Mesh/FPS_Hands/SK_Military_FPS_Survivalist_1.gltf'))
    rig=next(o for o in bpy.data.objects if o.type=='ARMATURE')
    mesh=next(o for o in bpy.data.objects if o.type=='MESH' and len(o.data.vertices)>100)
    for o in list(bpy.data.objects):
        if o not in (rig,mesh): bpy.data.objects.remove(o,do_unlink=True)
    bm=bmesh.new();bm.from_mesh(mesh.data)
    # UEViewer uses negative X for the right arm before posing.
    bmesh.ops.delete(bm,geom=[v for v in bm.verts if (v.co.x>0 if side=='r' else v.co.x<0)],context='VERTS')
    bm.to_mesh(mesh.data);bm.free()
    for mat in mesh.data.materials:
        arm='FPS_Arms' in mat.name
        folder=BASE/('Textures/FPS_Arms' if arm else 'Textures/Top')
        color=folder/('T_Military_Hands3_color_skin1.png' if arm else 'T_Military_Shirt3_Skin1_color.png')
        normal=folder/('T_Military_Hands3_nmap.png' if arm else 'T_Military_Shirt3_nmap.png')
        texture_material(mat,bpy.data.images.load(str(color)),bpy.data.images.load(str(normal)))
    hand=rig.data.bones['hand_'+side]
    h=hand.head_local
    f=rig.data.bones['middle_01_'+side].head_local-h
    a=rig.data.bones['index_01_'+side].head_local-rig.data.bones['pinky_01_'+side].head_local
    if side=='r':
        wrist=g((.25,-.237,-.46)); forward=g((-1,0,-.04)); across=g((0,1,0))
    else:
        wrist=g((-.06,-.30,-.39)); forward=g((.72,.45,-.53)); across=g((-.3,.9,.35))
    rotation=frame(forward,across)@frame(f,a).transposed()
    transform=rotation.to_4x4()@Matrix.Scale(.80,4)
    transform.translation=wrist-transform.to_3x3()@h
    rig.matrix_world=transform
    # Pose the fingers around the lighter using small CCD chains, retaining the rig.
    # Targets lie on the near side of the case; thumb rests beside the wheel.
    targets={
        'index':(.160,-.216,-.432),'middle':(.158,-.232,-.433),
        'ring':(.160,-.249,-.435),'pinky':(.175,-.267,-.438),
        'thumb':(.164,-.218,-.429)
    } if side=='r' else {
        'index':(.154,-.192,-.431),'middle':(.15,-.207,-.426),
        'ring':(.135,-.218,-.419),'pinky':(.12,-.225,-.41),
        'thumb':(.155,-.185,-.435)
    }
    for finger,point in targets.items():
        if side=='r' and finger!='thumb':
            # A U-shaped grip: across the back, around the left edge, over the front.
            # Explicit phalanx directions prevent the open-palm CCD solution.
            starts={'index':(.150,-.213,-.462),'middle':(.154,-.230,-.462),
                    'ring':(.153,-.247,-.462),'pinky':(.151,-.264,-.460)}
            chain=[rig.pose.bones[f'{finger}_0{i}_{side}'] for i in (1,2,3)]
            lengths=[(rig.matrix_world.to_3x3()@(chain[i+1].head-chain[i].head)).length for i in range(2)]
            point=g(starts[finger])
            directions=[g((-1,0,0)),g((0,0,1)),g((1,0,0))]
            for i,bone in enumerate(chain):
                bpy.context.view_layer.update()
                world=rig.matrix_world@bone.matrix
                direction=(rig.matrix_world.to_3x3()@(bone.tail-bone.head)).normalized()
                turn=direction.rotation_difference(directions[i])
                posed=turn.to_matrix().to_4x4()@world
                posed.translation=point
                bone.matrix=rig.matrix_world.inverted()@posed
                if i<2: point += directions[i]*lengths[i]
            bpy.context.view_layer.update()
            continue
        if side=='r' and finger=='thumb':
            chain=[rig.pose.bones[f'thumb_0{i}_r'] for i in (1,2,3)]
            points=[g(p) for p in [( .220,-.235,-.447),(.195,-.218,-.431),(.174,-.225,-.429),(.171,-.246,-.432)]]
            for i,bone in enumerate(chain):
                bpy.context.view_layer.update()
                world=rig.matrix_world@bone.matrix
                direction=(rig.matrix_world.to_3x3()@(bone.tail-bone.head)).normalized()
                turn=direction.rotation_difference((points[i+1]-points[i]).normalized())
                posed=turn.to_matrix().to_4x4()@world
                posed.translation=points[i]
                bone.matrix=rig.matrix_world.inverted()@posed
            bpy.context.view_layer.update()
            continue
        target=rig.matrix_world.inverted()@g(point)
        chain=[rig.pose.bones[f'{finger}_0{i}_{side}'] for i in (1,2,3)]
        for _ in range(20):
            for bone in reversed(chain):
                bpy.context.view_layer.update()
                end=chain[-1].tail.copy();pivot=bone.head.copy()
                before=end-pivot;after=target-pivot
                if before.length<1e-6 or after.length<1e-6: continue
                q=before.normalized().rotation_difference(after.normalized())
                angle=min(q.angle,.20);axis=q.axis
                delta=Matrix.Translation(pivot)@Matrix.Rotation(angle,4,axis)@Matrix.Translation(-pivot)
                bone.matrix=delta@bone.matrix
                location, rotation, scale = bone.matrix_basis.decompose()
                limit = 1.1 if bone == chain[0] else 1.65
                if rotation.angle > limit:
                    from mathutils import Quaternion
                    rotation=Quaternion(rotation.axis,limit)
                    bone.matrix_basis=Matrix.LocRotScale(location,rotation,scale)
        bpy.context.view_layer.update()
    # Keep shoulders below the first-person frustum, with a bent elbow.
    # Save the grip pose so posing the arm never pulls fingers away from the case.
    hand_pose=rig.pose.bones['hand_'+side].matrix.copy()
    elbow=g((.34,-.49,-.28) if side=='r' else (-.20,-.51,-.25))
    shoulder=g((.32,-.86,.08) if side=='r' else (-.32,-.86,.08))
    def aim_segment(name, child_name, start, end):
        bone=rig.pose.bones[name]
        a=rig.matrix_world@bone.head
        b=rig.matrix_world@rig.pose.bones[child_name].head
        old=b-a; new=end-start
        q=old.normalized().rotation_difference(new.normalized())
        delta=Matrix.Translation(start)@q.to_matrix().to_4x4()@Matrix.Scale(new.length/old.length,4)@Matrix.Translation(-a)
        bone.matrix=rig.matrix_world.inverted()@delta@rig.matrix_world@bone.matrix
        bpy.context.view_layer.update()
    aim_segment('upperarm_'+side,'lowerarm_'+side,shoulder,elbow)
    aim_segment('lowerarm_'+side,'hand_'+side,elbow,wrist)
    rig.pose.bones['hand_'+side].matrix=hand_pose
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action='DESELECT');rig.select_set(True);mesh.select_set(True)
    bpy.context.view_layer.objects.active=rig
    bpy.ops.export_scene.gltf(filepath=str(ASSET/('right.glb' if side=='r' else 'left.glb')),
        export_format='GLB',use_selection=True,export_animations=False,export_rest_position_armature=False)
    print('EXPORTED_ARM',side,'wrist',tuple(wrist),'elbow',tuple(rig.matrix_world@rig.pose.bones['lowerarm_'+side].head))

def export_character():
    bpy.ops.wm.open_mainfile(filepath=str(ASSET/'Military_Survivalist.blend'),load_ui=False,use_scripts=False)
    names=['Armature','SK_Military_Head1','SK_Military_Cap1','SK_Military_Shirt3',
        'SK_Military_Male_Arms1','SK_Military_Pants2','SK_Military_Boots3','SK_Military_Vest1','SK_Military_Backpack1']
    bpy.ops.object.select_all(action='DESELECT')
    for name in names: bpy.data.objects[name].select_set(True)
    # Legacy Blender materials carry packed images; rebuild their PBR surface links.
    for o in [bpy.data.objects[n] for n in names[1:]]:
        for mat in o.data.materials:
            slots=[t.texture.image for t in mat.texture_slots if t and t.texture and t.texture.type=='IMAGE'] if hasattr(mat,'texture_slots') else []
            hints={'Head':'Head1','Eyes':'Eyes1','Cap':'Cap1','Shirt':'Shirt3','Hands':'Hands1','Pants':'Pants2','Boots':'Boots3','Vest':'Backpack1','Backpack':'Backpack1'}
            stem=next((v for k,v in hints.items() if k.lower() in mat.name.lower()),None)
            imgs=[i for i in bpy.data.images if stem and ('T_Military_'+stem).lower() in i.name.lower()]
            color=next((i for i in imgs if 'color' in i.name.lower() and ('skin1' in i.name.lower() or not 'skin' in i.name.lower())),None)
            if not color: color=next((i for i in imgs if 'albedo' in i.name.lower()),None)
            normal=next((i for i in imgs if 'nmap' in i.name.lower() or 'normal' in i.name.lower()),None)
            if color: texture_material(mat,color,normal)
    bpy.context.view_layer.objects.active=bpy.data.objects['Armature']
    bpy.ops.export_scene.gltf(filepath=str(ASSET/'character.glb'),export_format='GLB',use_selection=True,export_animations=False,export_rest_position_armature=False)

export_arm('r')
export_arm('l')
export_character()

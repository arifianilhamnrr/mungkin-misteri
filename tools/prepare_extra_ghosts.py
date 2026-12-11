"""Run with Blender --background --factory-startup --disable-autoexec --python.
Build simplified GLBs from the three user downloads; preserve the originals.
"""
from pathlib import Path
import bpy

root = Path(__file__).resolve().parents[1] / 'assets/third_party'
for asset, budget in [('creeping_flesh', 18000), ('flyboy', 15000), ('doll_head', 12000)]:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    folder = root / asset
    bpy.ops.import_scene.gltf(filepath=str(folder / (asset + '.glb')))
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == 'MESH']
    total = sum(sum(len(p.vertices)-2 for p in obj.data.polygons) for obj in meshes)
    ratio = min(1.0, budget / max(1, total))
    for obj in meshes:
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new('Mobile triangle budget', 'DECIMATE')
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.ops.export_scene.gltf(filepath=str(folder / 'mobile.glb'), export_format='GLB', export_animations=False, export_cameras=False, export_lights=False)
    print('MOBILE', asset, 'source triangles', total, 'ratio', ratio, flush=True)

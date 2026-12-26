"""在栗香记的验证副本上测试单件改色、旋转和缩放。"""
import sys
from pathlib import Path
import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from edit_blender import Layout, inspect_room, write_json

snap, rooms, out = map(Path, sys.argv[sys.argv.index("--")+1:])
layout = Layout(snap)
key = 'shop_18'
out.mkdir()
bpy.ops.wm.open_mainfile(filepath=str(rooms/(key+'.blend')), load_ui=False, use_scripts=False)
objects = [ob for ob in bpy.context.scene.objects if ob.type == 'MESH']
modified = []
for phase in ('base', 'decor'):
    ob = next(ob for ob in objects if layout.rows[layout.at[ob['part_id']]]['phase']==phase)
    modified.append(ob['part_id'])
    mat = ob.material_slots[0].material.copy()
    ob.material_slots[0].material = mat
    mat.diffuse_color = (.23, .12, .46, 1.)
    ob.rotation_mode = 'XYZ'
    ob.rotation_euler.z += .25
    ob.scale.y *= 1.125
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(out/(key+'.blend')), compress=True, check_existing=False)
report = inspect_room(layout, key, out, check=False)
assert sorted(c["id"] for c in report["changes"]) == sorted(modified)
for c in report["changes"]:
    for span in (slice(0,12),slice(12,15)):
        assert max(abs(a-b) for a,b in zip(c["before"][span],c["after"][span])) > 1e-5
write_json(out/'shop.json',report)
print('STORE_OK', modified, report["checked"], flush=True)

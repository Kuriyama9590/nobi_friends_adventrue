"""Copy test. Move a complete sofa and one live decoration; the production file stays untouched."""
import sys
from pathlib import Path
import bpy

base=Path(__file__).resolve().parent
sys.path.insert(0,str(base))
from edit_blender import Layout,inspect_room,write_json

snap,rooms,out=map(Path,sys.argv[sys.argv.index("--")+1:])
layout=Layout(snap)
key="house_bottom"
out.mkdir()
bpy.ops.wm.open_mainfile(filepath=str(rooms/(key+".blend")),load_ui=False,use_scripts=False)
scene=bpy.context.scene
sofas=[o for o in scene.objects if o.get("item")=="小红沙发"]
assert len(sofas)==1
handle=sofas[0]
old=set(range(186086,186094))|set(range(186947,186951))|set(range(187394,187398))
assert old=={o["part_id"]for o in handle.children_recursive if "part_id" in o}
handle.location.x+=.05
decor=next(o for o in scene.objects if o.type=="MESH" and layout.rows[layout.at[o["part_id"]]]["phase"]=="decor")
decor_id=decor["part_id"]
decor.location.y+=.025
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(out/(key+".blend")),compress=True,check_existing=False)
report=inspect_room(layout,key,out,check=False)
assert len(report["changes"])==17
assert old=={c["id"]for c in report["changes"] if c["phase"]=="base"}
for c in report["changes"]:
    a,b=c["before"],c["after"]
    move=[b[i]-a[i] for i in (3,7,11)]
    expected=(.05,0,0) if c["phase"]=="base" else (0,0,-.025)
    assert max(abs(x-y)for x,y in zip(move,expected))<1e-5,(c["path"],move)
write_json(out/"move.json",report)
print("MOVE_OK",len(old),decor_id,report["checked"],flush=True)

"""在 Blender 里分开摆好露台的现成四道菜。保持原网格、着色和动画节点。"""
from pathlib import Path
import sys
import bpy
from mathutils import Euler
sys.path.insert(0, str(Path(__file__).resolve().parent))
import library

source, target = map(Path, sys.argv[sys.argv.index("--")+1:])
library.require(target.suffix == ".blend" and not target.exists(), "需要新 Blender 文件")
library.import_library(source, target.with_suffix(".source.blend"))

names = {
    "NoodleBowl": "大碗连汤面", "Bowl": "小面碗", "BrothNoodles": "碗里汤面",
    "FriedRicePlate": "炒饭和餐盘", "StoneCasserole": "汤和陶锅",
}
positions = {"大碗汤面": (-.34, .28), "小碗面": (-.34, -.28),
             "陶锅浓汤": (.34, .28), "虾仁蛋炒饭": (.34, -.28)}
scene = bpy.context.scene
scene.name = "露台午餐 · 碗底原点"
scene.unit_settings.system = 'METRIC'
scene.unit_settings.length_unit = 'CENTIMETERS'
for collection in scene.collection.children:
    key = collection["winter_model"]
    collection["winter_use_offset"] = True
    origin = (*positions[key], 0.)
    collection.instance_offset = origin
    for obj in collection.objects:
        if obj.type == 'EMPTY':
            obj.empty_display_size = .025
            obj.hide_select = True
            if obj.parent is None:
                obj.location = origin
                obj.name = key + " · 碗底"
            else:
                tag = obj["winter_name"]
                obj.name = key + " · " + ("满碗开关" if tag == "Content" else names[tag]) + " · 挂点"
        else:
            obj.name = names[obj.parent["winter_name"]]
            data = obj.data
            data.name = obj.name + " · 原着色"
            data.color_attributes.active_color = data.color_attributes["VertexColor"]
            obj.select_set(False)
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type != 'VIEW_3D':
            continue
        view = area.spaces.active
        view.overlay.show_extras = False
        view.overlay.show_relationship_lines = False
        view.overlay.show_floor = False
        view.shading.type = 'SOLID'
        view.shading.light = 'FLAT'
        view.shading.color_type = 'VERTEX'
        view.clip_start = .0005
        region = view.region_3d
        region.view_distance = 1.68
        region.view_rotation = Euler((.63, 0., .14)).to_quaternion()
        region.view_location = (0., 0., .035)
        region.view_perspective = 'ORTHO'
bpy.context.view_layer.update()
bpy.ops.wm.save_as_mainfile(filepath=str(target), compress=True)

"""在 Blender 中为旧衣帽排架。只搬运现成的批次与关节，不建模。"""
from collections import Counter
import hashlib
import json
from pathlib import Path
import sys

import bpy
from mathutils import Vector
import numpy as np


KINDS = ("栗色小熊", "赤狐", "三花猫", "大熊猫", "垂耳犬", "花栗鼠",
         "刺猬", "绵羊", "浣熊", "企鹅", "水獭", "鹿")
PIVOTS = {".": "根部", "Head": "头", "Torso": "躯干", "Sleeves": "袖子", "Left": "左脚",
          "Right": "右脚", "PawL": "左手", "PawR": "右手", "Tail": "尾巴"}


def require(valid, message):
    if not valid:
        raise ValueError(message)


def matrix(obj):
    return np.array(obj.matrix_basis, dtype="<f4").ravel().tolist()


def shape_digest(mesh):
    """衣帽原件管理装配。共用网格要回对应构件原件修改。"""
    result = hashlib.sha256()
    def add(layer, field, width, dtype="<f4"):
        data = np.empty(width * len(layer), dtype)
        layer.foreach_get(field, data)
        result.update(data.tobytes())
    add(mesh.vertices, "co", 3)
    add(mesh.loops, "vertex_index", 1, "<i4")
    add(mesh.polygons, "loop_total", 1, "<i4")
    for layer in mesh.uv_layers:
        add(layer.data, "uv", 2)
    for layer in mesh.color_attributes:
        add(layer.data, "color", 4)
    for name in ("winter_source_normal", "winter_preview_normal"):
        add(mesh.attributes[name].data, "vector", 3)
    return result.hexdigest()


def display_color(rgb):
    return [v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in rgb] + [1.]


def saved_color(rgb):
    return [12.92 * v if v <= .0031308 else 1.055 * v ** (1 / 2.4) - .055 for v in rgb]


def stage_view(scene):
    scene.view_settings.view_transform = "Standard"
    scene.render.engine = "BLENDER_WORKBENCH"
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type != "VIEW_3D":
                continue
            view = area.spaces.active
            view.shading.type = "SOLID"
            view.shading.light = "STUDIO"
            view.shading.color_type = "OBJECT"
            view.shading.show_cavity = True
            view.overlay.show_extras = False
            view.overlay.show_relationship_lines = False
            view.overlay.show_floor = False
            view.overlay.show_axis_x = False
            view.overlay.show_axis_y = False
            view.region_3d.view_perspective = "ORTHO"
            view.region_3d.view_location = (.1, 0., .58)
            view.region_3d.view_rotation = Vector((.13, 1., -.24)).to_track_quat("-Z", "Y")
            view.region_3d.view_distance = 17.
    scene.display.shading.color_type = 'OBJECT'


def decorate(folder, target):
    """按人物整理，保留 56 件原来就镜像安装的零件和各自的左右手。"""
    import library
    raw = target.with_name(target.stem + "-transfer.blend")
    library.import_library(folder, raw, allow_mirror=True)
    meta = json.loads((folder / "wardrobe.json").read_bytes())
    doc, bank = library.read_source(folder)
    scene = bpy.context.scene
    scene["wardrobe_version"] = 1
    scene["wardrobe_index"] = json.dumps(meta, ensure_ascii=False, separators=(",", ":"))
    grouped = Counter()
    digests = {}
    for collection in sorted(scene.collection.children, key=lambda c: c["winter_model"]):
        key = collection["winter_model"]
        info = meta[key]
        uid, kind = info["uid"], info["kind"]
        name = "居民" if uid < 29 else "摊主" if uid < 40 else "店员"
        label = f"{uid:02d} · {name} · {KINDS[kind]}"
        collection.name = label
        collection.color_tag = {"居民":"COLOR_05", "摊主":"COLOR_02", "店员":"COLOR_04"}[name]
        offset = {"居民": 0, "摊主": 3, "店员": 4}[name]
        row, column = divmod(grouped[name], 11)
        grouped[name] += 1
        info_by_node = {rec[4]: (i, rec) for i, rec in enumerate(info["parts"])}
        pivots = {rec[3]: rec[0] for rec in info["parts"]}
        nodes = doc["models"][key]
        for node in collection.objects:
            node["wardrobe_key"] = key
            if node.type == "EMPTY":
                token = node["winter_name"]
                node.hide_select = True
                node.empty_display_size = .015
                if node.parent is None:
                    node.location = ((column - 5) * 1.75, (row + offset - 2.5) * 4., 0.)
                    collection.instance_offset = node.location
                    node.name = label + " · 原点"
                elif token in pivots:
                    node.name = f"{uid:02d} · {PIVOTS[pivots[token]]} · 原关节"
                elif token in info_by_node:
                    idx, batch = info_by_node[token]
                    node.name = f"{uid:02d} · {PIVOTS[batch[0]]} · 批次 {idx:02d}"
                else:
                    node.name = f"{uid:02d} · 对位参考 · {token}"
                node["wardrobe_rest"] = matrix(node)
                continue
            token = node.parent["winter_name"]
            slot = int(node["winter_slot"])
            if token not in info_by_node:
                node.name = f"{uid:02d} · 试衣参考 · {token} · {slot}"
                node.hide_select = True
                node.color = display_color(node["winter_data"][:3])
                continue
            batch_index, record = info_by_node[token]
            node.name = f"{uid:02d} · {PIVOTS[record[0]]} · {batch_index:02d} · {slot:02d}"
            node["wardrobe_batch"] = batch_index
            node["wardrobe_rest"] = matrix(node)
            blob = nodes[node.parent["winter_node"]]["multi"]["buffer"]
            original = library.read_array(bank, blob, 16)[slot]
            node["wardrobe_source"] = original.tobytes().hex()
            node.color = display_color(original[12:15].tolist())
            node["wardrobe_tint"] = list(node.color)
            if node.data not in digests:
                digests[node.data] = shape_digest(node.data)
            node["wardrobe_shape"] = digests[node.data]
    stage_view(scene)
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=str(target), compress=True)
    print("WARDROBE_BLENDER", dict(grouped))


def transform_record(obj, raw, axis):
    """只改发生变化的通道，没有编辑的矩阵元素和着色标记沿用原始单精度字节。"""
    frame = np.array(matrix(obj), dtype=np.float64).reshape(4, 4)
    initial = np.array(obj["wardrobe_rest"], dtype=np.float64).reshape(4, 4)
    original = raw[:12].reshape(3, 4)
    if not np.array_equal(initial, frame):
        require(np.isfinite(frame).all() and np.linalg.det(frame) * np.linalg.det(initial) > 0,
                f"{obj.name} 存在零缩放或改变了镜像方向")
        delta = axis.T @ frame @ np.linalg.inv(initial) @ axis
        moved = delta @ np.vstack((original, [0., 0., 0., 1.]))
        # 仅平移时避免把无关的旋转舍入误差写回游戏。
        if not np.array_equal(frame[:3, :3], initial[:3, :3]):
            original[:, :3] = moved[:3, :3]
        if not np.array_equal(frame[:3, 3], initial[:3, 3]):
            original[:, 3] = moved[:3, 3]
    rgba = list(obj.color)
    tint = list(obj["wardrobe_tint"])
    require(all(0 <= c <= 1 for c in rgba) and rgba[-1] == 1, "仅支持不透明物体色 " + obj.name)
    for i, channel in enumerate(saved_color(rgba[:3])):
        if rgba[i] != tint[i]:
            raw[12 + i] = channel
    require(np.isfinite(raw).all(), "请修正非法数值 " + obj.name)
    return raw.tobytes()


def export(source, destination):
    import library
    bpy.ops.wm.open_mainfile(filepath=str(source), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    require(scene.get("wardrobe_version") == 1, "原件版本不符")
    meta = json.loads(scene["wardrobe_index"])
    matrix_id = np.identity(4)
    axis = np.asarray(library.AXIS, dtype=np.float64)
    collections = list(scene.collection.children)
    require(len(collections) == len(meta) and {c.get("winter_model") for c in collections} == set(meta),
            "缺少或重复衣帽集合")
    require(not len(scene.collection.objects), "衣帽集合外有无法回导的物件")
    items = {}
    digests = {}
    for collection in collections:
        key = collection["winter_model"]
        info = meta[key]
        require(not len(collection.children), "不能添加嵌套集合 " + key)
        roots = [o for o in collection.objects if not o.parent]
        require(len(roots) == 1 and roots[0].get("winter_name") == key, "原点错误 " + key)
        root = roots[0]
        for obj in collection.objects:
            require(obj.get("wardrobe_key") == key and len(obj.users_collection) == 1
                    and not obj.constraints and not obj.modifiers and obj.animation_data is None
                    and np.array_equal(obj.matrix_parent_inverse, matrix_id),
                    "请保留原有装配关系，只改相对位姿与物体颜色 " + obj.name)
            if obj.type == "EMPTY":
                require(obj == root or matrix(obj) == list(obj["wardrobe_rest"]),
                        "请不要移动绑定关节 " + obj.name)
                continue
            require(obj.type == "MESH" and obj.parent, "只接受已有零件 " + obj.name)
            batch = obj.get("wardrobe_batch")
            if batch is None:
                require(obj.parent.parent and obj.parent.parent.get("winter_name") == "Reference"
                        and obj.parent.parent.parent == root, "试衣参考的层级已改变 " + obj.name)
                continue
            node = obj.parent
            i = obj["winter_slot"]
            require(0 <= batch < len(info["parts"]), "批次越界 " + obj.name)
            path, label, count, pivot, token = info["parts"][batch]
            require(node.get("winter_name") == token and node.parent and node.parent.get("winter_name") == pivot
                    and node.parent.parent == root and 0 <= i < count and obj["winter_surface"] == 0,
                    "衣帽关节错误 " + obj.name)
            require(not obj.data.shape_keys and len(obj.material_slots) == 1
                    and obj.active_material and obj.active_material.get("winter_role") == "town",
                    "请使用街坊原材质 " + obj.name)
            if obj.data not in digests:
                digests[obj.data] = shape_digest(obj.data)
            require(digests[obj.data] == obj.get("wardrobe_shape"),
                    "共用网格请在对应构件原件中修改 " + obj.name)
            index = (key, batch, i)
            require(index not in items, "重复零件 " + str(index))
            raw = np.frombuffer(bytes.fromhex(obj["wardrobe_source"]), "<f4").copy()
            require(raw.shape == (16,), "源数据不完整 " + obj.name)
            items[index] = transform_record(obj, raw, axis)

    bank = bytearray()
    records = []
    for key, info in sorted(meta.items()):
        require(key == "Look%02d" % info["uid"], "人物编号不符 " + key)
        for batch, (path, label, count, _, _) in enumerate(info["parts"]):
            records.append([info["uid"], path, label, count])
            for slot in range(count):
                index = (key, batch, slot)
                require(index in items, "缺少原件 " + str(index))
                bank.extend(items.pop(index))
    require(not items and records and bank, "衣帽数据不完整")
    destination.mkdir()
    (destination / "clothes.bin").write_bytes(bank)
    doc = {"version": 1, "sha256": hashlib.sha256(bank).hexdigest(), "batches": records}
    (destination / "clothes.json").write_text(json.dumps(doc, ensure_ascii=False), encoding="utf8")
    print("WARDROBE_EXPORT", len(meta), len(records), len(bank) // 64)


def main():
    mode, src, dst = sys.argv[sys.argv.index("--")+1:]
    source, target = Path(src), Path(dst)
    require(source.is_absolute() and target.is_absolute() and not target.exists(), "需指定绝对路径与新目标")
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    if mode == "prepare":
        require(target.suffix == ".blend", "请输出至 .blend")
        decorate(source, target)
    elif mode == "export":
        export(source, target)
    else:
        raise ValueError(mode)


if __name__ == "__main__":
    main()

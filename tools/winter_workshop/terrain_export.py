"""从已打开的河岸母版读取现有物件。只导出数据，不创建或改写模型。"""
import argparse
from array import array
import base64
import json
import math
from pathlib import Path
import sys

import bpy


GROUPS = {"Ground": "WestBank", "Coping": "PorchFootings",
          "Stone": "PorchFootings", "Foundation": "PorchFootings"}


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def encode(values):
    return base64.b64encode(values.tobytes()).decode("ascii")


def read_object(obj):
    name = obj.name
    mesh = obj.data
    require(obj.type == "MESH" and not obj.modifiers, name + " 需要直接编辑三角网格")
    require(len(mesh.materials) == 1 and mesh.materials[0].name == "RiverTerrain_" + name,
            name + " 材质槽不符")
    custom = mesh.materials[0].get("town_custom")
    require(custom is not None and len(custom) == 4, name + " 缺少实例色号")
    transform = obj.matrix_world
    require(all(abs(transform[i][j]) < 1e-7 for i in range(3) for j in range(3) if i != j)
            and all(transform[i][i] > 0 for i in range(3)), name + " 只支持正向轴缩放")
    pos = transform.translation
    instance = array("f", [transform[0][0], 0, 0, pos.x, 0, transform[2][2], 0, pos.z,
                           0, 0, transform[1][1], -pos.y, *custom])
    points = array("f")
    for vertex in mesh.vertices:
        x, y, z = vertex.co
        points.extend((x, z, -y))
    indices = array("i")
    normals = [None] * len(mesh.vertices)
    uvs = [None] * len(mesh.vertices)
    layer = mesh.uv_layers.get("ShoreAndPath")
    require(bool(layer) == (name == "Ground") and len(mesh.uv_layers) == int(bool(layer)), name + " UV 层不符")
    require(not mesh.color_attributes, name + " 原资源仅使用实例颜色")
    require(mesh.has_custom_normals, name + " 缺少自定义法线")
    precise = mesh.attributes.get("GodotNormal")
    require(precise is not None and precise.domain == "POINT" and precise.data_type == "FLOAT_VECTOR",
            name + " 缺少精度法线属性")
    corners = mesh.corner_normals
    maximum = 0.0
    worst = None
    for poly in mesh.polygons:
        require(poly.loop_total == 3 and poly.material_index == 0, name + " 需要单材质三角面")
        a, b, c = poly.vertices
        indices.extend((a, c, b))
        for loop in poly.loop_indices:
            vertex = mesh.loops[loop].vertex_index
            normal = corners[loop].vector
            delta = (normal - precise.data[vertex].vector).length
            maximum = max(maximum, delta)
            if delta > 0.01 and maximum == delta:
                worst = (vertex, tuple(normal), tuple(precise.data[vertex].vector))
            normals[vertex] = precise.data[vertex].vector.copy()
            if layer:
                uv = tuple(layer.uv[loop].vector)
                require(uvs[vertex] is None or uvs[vertex] == uv, name + " 同一顶点的岸线 UV 不一致")
                uvs[vertex] = uv
    # Blender 角法线压缩的误差不参与输出。母版中的逐点 float32 属性保留精度。
    require(maximum < 0.01, f"{name} 法线差 {maximum}，顶点及法线 {worst}")
    require(all(n is not None for n in normals), name + " 孤立顶点")
    vectors = array("f", (v for n in normals for v in (n.x, n.z, -n.y)))
    tex = array("f", (v for uv in uvs for v in uv)) if layer else array("f")
    packed = array("i", [0]) * (2 * len(mesh.vertices))
    for index, field in enumerate(("GodotNormalBits", "GodotTangentBits")):
        attr = mesh.attributes.get(field)
        require(attr is not None and attr.domain == "POINT" and attr.data_type == "INT", name + " 缺少 " + field)
        data = array("i", [0]) * len(mesh.vertices)
        attr.data.foreach_get("value", data)
        packed[index::2] = data
    require(all(math.isfinite(v) for values in (points, vectors, tex, instance) for v in values),
            name + " 非有限数据")
    print(name, "vertices", len(points) // 3, "faces", len(indices) // 3,
          "uv", len(tex) // 2, "normal_delta", maximum)
    return {"position": encode(points), "indices": encode(indices), "normal": encode(vectors),
            "uv": encode(tex), "color": "", "instance": encode(instance), "packed": encode(packed)}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--reference", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    require(bpy.app.version == (5, 2, 3), "需要 Blender 5.2.3")
    require(Path(bpy.data.filepath).name == "river_terrain.blend", "请打开河岸母版")
    scene = bpy.context.scene
    require(scene.unit_settings.system == "METRIC" and scene.unit_settings.scale_length == 1.0, "单位须为米")
    group = scene.collection.children.get("RiverTerrain")
    require(group is not None and set(group.all_objects.keys()) == set(GROUPS), "物件清单不符")
    result = {}
    for name, collection in GROUPS.items():
        obj = group.children[collection].objects.get(name)
        require(obj is not None, name + " 层级不符")
        result[name] = read_object(obj)
    if args.reference:
        original = json.loads(args.reference.read_text(encoding="utf8"))
        for name, data in result.items():
            for key, value in data.items():
                require(value == original[name][key], name + " " + key + " 与备份不一致")
        print("REFERENCE_OK", len(result), "objects")
    with args.out.open("x", encoding="utf8") as target:
        json.dump(result, target, separators=(",", ":"))
    print("EXPORTED", args.out)


if __name__ == "__main__":
    main()

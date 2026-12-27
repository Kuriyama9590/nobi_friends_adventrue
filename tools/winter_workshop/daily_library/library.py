"""Import/export only existing triangle meshes. Run under Blender 5.2 in background mode."""
import argparse
import hashlib
import json
from pathlib import Path
import sys
import bpy
from mathutils import Matrix
import numpy as np

AXIS = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
INVERSE = AXIS.inverted()
X = np.asarray(AXIS.to_3x3(), dtype=np.float32)
FIELDS = {"v": 3, "n": 3, "uv": 2, "uv2": 2, "c": 4, "f": 3}


def require(test, message):
    if not test:
        raise ValueError(message)


def transform(values, allow_mirror=False):
    raw = np.asarray(values, dtype=np.float64).reshape(3, 4)
    require(np.isfinite(raw).all() and (np.linalg.det(raw[:, :3]) > 0
            or allow_mirror and np.linalg.det(raw[:, :3]) < 0), "invalid transform")
    return AXIS @ Matrix((*raw.tolist(), [0, 0, 0, 1])) @ INVERSE


def godot_matrix(matrix):
    raw = np.asarray(INVERSE @ matrix @ AXIS, dtype=np.float32)[:3]
    require(np.isfinite(raw).all() and np.linalg.det(raw[:, :3]) > 0, "negative or singular scale")
    return raw.ravel().tolist()


def read_source(folder):
    doc = json.loads((folder / "layout.json").read_bytes())
    bank = (folder / "layout.bin").read_bytes()
    require(doc["version"] == 1 and hashlib.sha256(bank).hexdigest() == doc["sha256"], "invalid snapshot")
    return doc, bank


def read_array(bank, span, width, dtype="<f4"):
    offset, length = span
    require(offset >= 0 and length > 0 and offset + length <= len(bank) and length % (width * 4) == 0,
            "invalid slice")
    return np.frombuffer(bank, dtype, length // 4, offset).reshape(-1, width)


def surface_arrays(bank, surface):
    fields = {}
    for key, span in surface.items():
        fields[key] = read_array(bank, span, FIELDS[key], "<i4" if key == "f" else "<f4")
    count = len(fields["v"])
    require(count and all(len(v) == count for k, v in fields.items() if k != "f"), "field count")
    require(all(np.isfinite(v).all() for v in fields.values()), "invalid vertices")
    if "f" not in fields:
        fields["f"] = np.arange(count, dtype=np.int32).reshape(-1, 3)
    require(fields["f"].min() >= 0 and fields["f"].max() < count, "bad vertex index")
    return fields


def import_mesh(source, name, scale, town):
    points = source["v"].copy()
    normals = source["n"].copy()
    rounded = abs(points[:, 0]) > 1.5 if town else np.zeros(len(points), dtype=bool)
    if rounded.any():
        # Decode the existing town shader's signed corner representation for Edit Mode.
        radius = min(.135, float(min(scale)) * .31)
        points[rounded] = (np.sign(points[rounded]) * (.5 * scale - radius)
                           + normals[rounded] * radius) / scale
        normals[rounded] *= scale
        normals[rounded] /= np.linalg.norm(normals[rounded], axis=1)[:, None]
    vertices = points @ X.T
    normals = normals @ X.T
    # Godot triangles are clockwise. Keep the original loops, including UV and normal seams.
    faces = source["f"][:, [0, 2, 1]]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices.tolist(), [], faces.tolist())
    mesh.update()
    require(len(mesh.polygons) == len(faces), "triangle loss")
    mesh.polygons.foreach_set("use_smooth", np.ones(len(faces), dtype=np.bool_))
    order = faces.ravel()
    mesh.normals_split_custom_set(normals[order].tolist())
    # Blender quantizes custom normals. Keep the source alongside its editable preview.
    initial = np.empty(len(order) * 3, np.float32)
    mesh.corner_normals.foreach_get("vector", initial)
    layer = mesh.attributes.new("winter_preview_normal", "FLOAT_VECTOR", "CORNER")
    layer.data.foreach_set("vector", initial)
    layer = mesh.attributes.new("winter_source_normal", "FLOAT_VECTOR", "CORNER")
    layer.data.foreach_set("vector", source["n"][order].ravel())
    for key, name in (("uv", "UVMap"), ("uv2", "UVMap2")):
        if key in source:
            uv = source[key][order].copy()
            uv[:, 1] = 1. - uv[:, 1]
            mesh.uv_layers.new(name=name).data.foreach_set("uv", uv.ravel())
    if "c" in source:
        layer = mesh.color_attributes.new(name="VertexColor", type="FLOAT_COLOR", domain="CORNER")
        layer.data.foreach_set("color", source["c"][order].ravel())
    if rounded.any():
        # The encoded positions are original source data, never a generated replacement.
        mesh["winter_scale"] = [float(v) for v in scale]
        layer = mesh.attributes.new("winter_encoded", "FLOAT_VECTOR", "POINT")
        layer.data.foreach_set("vector", source["v"].ravel())
        layer = mesh.attributes.new("winter_normal", "FLOAT_VECTOR", "POINT")
        layer.data.foreach_set("vector", source["n"].ravel())
    return mesh


def object_at(collection, name, parent, matrix, mesh=None):
    ob = bpy.data.objects.new(name, mesh)
    collection.objects.link(ob)
    ob.parent = parent
    ob.matrix_basis = matrix
    return ob


def import_library(folder, destination, *, allow_mirror=False):
    require(destination.suffix == ".blend" and not destination.exists(), "fresh .blend required")
    doc, bank = read_source(folder)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene["winter_library"] = 1
    source = [surface_arrays(bank, shape) for shape in doc["meshes"]]
    shared = {}
    materials = {}
    count = 0
    for name, nodes in doc["models"].items():
        collection = bpy.data.collections.new(name)
        collection["winter_model"] = name
        scene.collection.children.link(collection)
        anchors = []
        for i, node in enumerate(nodes):
            parent = node["parent"]
            anchor = object_at(collection, node["name"], anchors[parent] if parent >= 0 else None,
                               transform(node["transform"]))
            anchor["winter_node"] = i
            anchor["winter_name"] = node["name"]
            anchor.empty_display_size = .06
            anchor["winter_visible"] = node["visible"]
            anchor["winter_shadow"] = node.get("shadow", 1)
            anchor["winter_layers"] = node.get("layers", 1)
            anchors.append(anchor)
            multi = node.get("multi")
            if multi:
                stride = 12 + 4 * int(multi["colors"]) + 4 * int(multi["custom"])
                instances = read_array(bank, multi["buffer"], stride)
                require(-1 <= multi["visible"] <= len(instances), "bad instance visibility")
                require(np.isfinite(instances).all(), "invalid instance data")
                anchor["winter_multi"] = True
                anchor["winter_colors"] = multi["colors"]
                anchor["winter_custom"] = multi["custom"]
                anchor["winter_visible_count"] = multi["visible"]
            else:
                instances = [None]
            for slot, instance in enumerate(instances):
                frame = Matrix.Identity(4) if instance is None else transform(instance[:12], allow_mirror)
                scale = np.abs(np.asarray((INVERSE @ frame @ AXIS).to_scale(), dtype=np.float32))
                for surface, (shape, role) in enumerate(node["parts"]):
                    rounded = role == "town" and np.any(abs(source[shape]["v"][:, 0]) > 1.5)
                    key = (shape, tuple(scale) if rounded else None)
                    if key not in shared:
                        shared[key] = import_mesh(source[shape], f"Mesh.{shape:03d}", scale, role == "town")
                    part = object_at(collection, f"{node['name']}.{slot:04d}.{surface}", anchor, frame, shared[key])
                    part["winter_slot"] = slot
                    part["winter_surface"] = surface
                    part["winter_role"] = role
                    if role not in materials:
                        materials[role] = bpy.data.materials.new(role)
                        materials[role]["winter_role"] = role
                    if not part.data.materials:
                        part.data.materials.append(materials[role])
                    part.material_slots[0].link = "OBJECT"
                    part.material_slots[0].material = materials[role]
                    if instance is not None:
                        offset = 12
                        if multi["colors"]:
                            part["winter_color"] = instance[offset:offset+4].tolist()
                            offset += 4
                        if multi["custom"]:
                            custom = instance[offset:offset+4].tolist()
                            part["winter_data"] = custom
                            part.color = (*custom[:3], 1.)
                        elif multi["colors"]:
                            part.color = instance[12:16]
                    count += 1
    require(count and shared, "empty library")
    bpy.ops.wm.save_as_mainfile(filepath=str(destination), compress=True)
    print("LIBRARY_IMPORT", len(doc["models"]), count, len(shared))


def export_mesh(mesh, bank):
    mesh.update()
    require(len(mesh.vertices) and len(mesh.polygons), "empty mesh")
    points = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get("co", points)
    points = points.reshape(-1, 3) @ X
    corner = np.empty(len(mesh.loops), np.int32)
    mesh.loops.foreach_get("vertex_index", corner)
    normal = np.empty(len(mesh.loops)*3, np.float32)
    mesh.corner_normals.foreach_get("vector", normal)
    preview = np.empty_like(normal)
    original_normal = np.empty_like(normal)
    mesh.attributes["winter_preview_normal"].data.foreach_get("vector", preview)
    mesh.attributes["winter_source_normal"].data.foreach_get("vector", original_normal)
    same = np.all(np.isclose(normal.reshape(-1, 3), preview.reshape(-1, 3), atol=1.e-6), axis=1)
    normal = normal.reshape(-1, 3) @ X
    normal[same] = original_normal.reshape(-1, 3)[same]
    fields = {"v": points[corner], "n": normal}
    for key, name in (("uv", "UVMap"), ("uv2", "UVMap2")):
        if name in mesh.uv_layers:
            uv = np.empty(len(corner)*2, np.float32)
            mesh.uv_layers[name].data.foreach_get("uv", uv)
            uv = uv.reshape(-1, 2)
            uv[:, 1] = 1. - uv[:, 1]
            fields[key] = uv
    if "VertexColor" in mesh.color_attributes:
        layer = mesh.color_attributes["VertexColor"]
        require(layer.domain == "CORNER", "vertex color domain changed")
        rgba = np.empty(len(corner)*4, np.float32)
        layer.data.foreach_get("color", rgba)
        fields["c"] = rgba.reshape(-1, 4)
    if "winter_scale" in mesh:
        # Preserve original encoded corners only if their decoded vertices are unchanged.
        original = np.empty(len(points)*3, np.float32)
        vectors = np.empty(len(points)*3, np.float32)
        mesh.attributes["winter_encoded"].data.foreach_get("vector", original)
        mesh.attributes["winter_normal"].data.foreach_get("vector", vectors)
        original = original.reshape(-1, 3)
        vectors = vectors.reshape(-1, 3)
        scale = np.asarray(mesh["winter_scale"], dtype=np.float32)
        mask = abs(original[:, 0]) > 1.5
        radius = min(.135, float(min(scale)) * .31)
        expected = (np.sign(original[mask]) * (.5 * scale - radius) + vectors[mask] * radius) / scale
        if np.allclose(points[mask], expected, atol=2.e-6) and same[mask[corner]].all():
            fields["v"][mask[corner]] = original[corner[mask[corner]]]
            fields["n"][mask[corner]] = vectors[corner[mask[corner]]]
        else:
            # A Blender edit is already in ordinary local coordinates. Export those
            # vertices instead of overwriting them with the original shader encoding.
            require(np.max(abs(points[:, 0])) <= 1.5, "edited town mesh exceeds shader's local range")
    # Split only where loop attributes differ. The existing mesh remains editable in Blender.
    if any(p.loop_total != 3 for p in mesh.polygons):
        order = np.empty(len(mesh.loop_triangles) * 3, np.int32)
        mesh.loop_triangles.foreach_get("loops", order)
        fields = {key: values[order] for key, values in fields.items()}
    raw = np.column_stack(list(fields.values()))
    require(np.isfinite(raw).all(), "nonfinite surface")
    if mesh.get("winter_keep_order"):
        # Flexible sheets bind their moving edges by Blender vertex number. A UV seam
        # needs its own vertex. Never silently reorder or split these controls.
        require(len(corner) == len(raw) and all(p.loop_total == 3 for p in mesh.polygons),
                "triangulate flex surfaces in Blender")
        _, first, inverse = np.unique(corner, return_index=True, return_inverse=True)
        require(len(first) == len(points) and np.allclose(raw, raw[first][inverse], atol=1.e-6),
                "loose vertices or split UV/normal on flex surface")
    else:
        _, first, inverse = np.unique(raw, axis=0, return_index=True, return_inverse=True)
    inverse = inverse.reshape(-1)
    output = {}
    for key, values in fields.items():
        output[key] = put(bank, np.asarray(values[first], dtype="<f4"))
    output["f"] = put(bank, np.asarray(inverse.reshape(-1, 3)[:, [0, 2, 1]], dtype="<i4"))
    return output


def put(bank, values):
    data = values.tobytes()
    offset = len(bank)
    bank.extend(data)
    return [offset, len(data)]


def export_library(source, folder):
    require(not folder.exists(), "fresh export directory required")
    bpy.ops.wm.open_mainfile(filepath=str(source), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    require(scene.get("winter_library") == 1, "not a daily library")
    meshes, shared, models, bank = [], {}, {}, bytearray()
    signatures = {}
    for collection in scene.collection.children:
        key = collection.get("winter_model")
        require(key and key not in models, "missing or duplicate library name")
        anchors = sorted((ob for ob in collection.objects if "winter_node" in ob),
                         key=lambda ob: ob["winter_node"])
        nodes = []
        moved = []
        seen_objects = set(anchors)
        for i, anchor in enumerate(anchors):
            require(anchor["winter_node"] == i, "missing anchor")
            parent = anchor.parent["winter_node"] if anchor.parent else -1
            require((i == 0 and parent == -1) or (0 <= parent < i), "invalid hierarchy")
            local = anchor.matrix_basis.copy()
            if parent < 0 and collection.get("winter_use_offset"):
                # 工作台分开放置的物件导出时仍以 Blender 集合实例的原点为准。
                local.translation -= collection.instance_offset
            node = {"name": anchor["winter_name"], "parent": parent,
                    "transform": godot_matrix(local), "visible": bool(anchor["winter_visible"]),
                    "layers": int(anchor["winter_layers"]), "shadow": int(anchor["winter_shadow"]), "parts": []}
            if anchor.get("winter_flex"):
                require(not anchor.get("winter_multi"), "flex instances need independent animation")
                node["flex"] = True
            nodes.append(node)
            objects = sorted((ob for ob in anchor.children if ob.type == "MESH"),
                             key=lambda ob: (ob["winter_slot"], ob["winter_surface"], ob.name))
            groups = {}
            visible = {}
            for ob in objects:
                seen_objects.add(ob)
                require(ob.data and not ob.modifiers, "apply modifiers before export")
                require(len(ob.material_slots) == 1 and ob.material_slots[0].material, "one material per part")
                role = ob.material_slots[0].material["winter_role"]
                if ob.data not in shared:
                    # Size-specific town previews can map to one original GPU surface.
                    local = bytearray()
                    surface = export_mesh(ob.data, local)
                    signature = (tuple((k, v[1]) for k, v in surface.items()), hashlib.sha256(local).digest())
                    if signature not in signatures:
                        signatures[signature] = len(meshes)
                        for span in surface.values():
                            span[0] += len(bank)
                        bank.extend(local)
                        meshes.append(surface)
                    shared[ob.data] = signatures[signature]
                shape = shared[ob.data]
                if not anchor.get("winter_multi"):
                    if node.get("flex"):
                        require(ob.data.get("winter_keep_order") and ob.matrix_basis.is_identity,
                                "apply transforms and preserve point order on flex surfaces")
                    if not ob.matrix_basis.is_identity:
                        moved.append({**node, "parent": i, "name": ob.name,
                                      "transform": godot_matrix(ob.matrix_basis), "visible": True,
                                      "parts": [[shape, role]]})
                        continue
                    node["parts"].append([shape, role])
                    continue
                data = godot_matrix(ob.matrix_basis)
                if anchor["winter_colors"]:
                    data.extend(ob["winter_color"])
                if anchor["winter_custom"]:
                    data.extend(ob["winter_data"])
                key_part = (shape, role)
                groups.setdefault(key_part, []).append(data)
                limit = int(anchor["winter_visible_count"])
                if limit >= 0 and ob["winter_slot"] < limit:
                    visible[key_part] = visible.get(key_part, 0) + 1
            for (shape, role), values in groups.items():
                limit = -1 if anchor["winter_visible_count"] < 0 else visible.get((shape, role), 0)
                node["parts"].append([shape, role, {"colors": bool(anchor["winter_colors"]),
                    "custom": bool(anchor["winter_custom"]), "visible": limit,
                    "buffer": put(bank, np.asarray(values, dtype="<f4"))}])
        nodes.extend(moved)
        require(set(collection.all_objects) == seen_objects, "unassigned objects in " + key)
        require(nodes and any(n["parts"] for n in nodes), "empty model")
        models[key] = nodes
    require(models and meshes, "empty library")
    folder.mkdir(parents=True)
    (folder / "layout.bin").write_bytes(bank)
    doc = {"version": 1, "models": models, "meshes": meshes, "sha256": hashlib.sha256(bank).hexdigest()}
    (folder / "layout.json").write_text(json.dumps(doc, ensure_ascii=False, indent=2), encoding="utf-8")
    print("LIBRARY_EXPORT", len(models), len(meshes), len(bank))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=("import", "export"))
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:])
    require(args.source.is_absolute() and args.destination.is_absolute(), "absolute paths required")
    if args.mode == "import":
        import_library(args.source, args.destination)
    else:
        export_library(args.source, args.destination)


if __name__ == "__main__":
    main()

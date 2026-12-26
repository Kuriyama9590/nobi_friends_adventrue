"""用 Blender 5.2 无头模式规范化 .glb/.obj/.fbx 资产。

既可作为 Python 入口（自动调用 Blender，然后解析质检报告），也可由 Blender
以 ``--python tools/normalize_glb.py -- --blender-internal`` 直接执行。

用法::

    python -X utf8 tools/normalize_glb.py --input raw.glb --output game/art/props/x.glb \
        --category prop --report out/report.json [--max-px 1024] [--dry-run]

规范化内容：米制单位、底面中心归零（Y-up、正面 +Z）、负缩放/重复顶点/
退化面/法线检查与修复、按类别减面、贴图压缩、保留命名挂点空物体。
带骨架、形态键或动画的资产不做破坏性改轴、合面或减面。
任何检查或写入失败时不会覆盖已存在的目标文件。
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_BLENDER = r"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe"

# 类别预算：三角形上限、贴图最大边长（像素）
CATEGORY_BUDGETS = {
    "prop": {"triangles": 2000, "texture_max_px": 512},
    "props": {"triangles": 2000, "texture_max_px": 512},
    "creature": {"triangles": 6000, "texture_max_px": 1024},
    "creatures": {"triangles": 6000, "texture_max_px": 1024},
    "character": {"triangles": 8000, "texture_max_px": 1024},
    "characters": {"triangles": 8000, "texture_max_px": 1024},
    "building": {"triangles": 6000, "texture_max_px": 1024},
    "buildings": {"triangles": 6000, "texture_max_px": 1024},
    "outfit": {"triangles": 8000, "texture_max_px": 1024},
    "outfits": {"triangles": 8000, "texture_max_px": 1024},
    "materials": {"triangles": 2000, "texture_max_px": 1024},
    "material": {"triangles": 2000, "texture_max_px": 1024},
    "textures": {"triangles": 2000, "texture_max_px": 1024},
    "texture": {"triangles": 2000, "texture_max_px": 1024},
    "default": {"triangles": 8000, "texture_max_px": 1024},
}
DEFAULT_BLENDER_EXE = os.environ.get("BLENDER_EXE") or DEFAULT_BLENDER
ALLOWED_INPUT = {".glb", ".gltf", ".obj", ".fbx"}
UP_AXIS = "Y"
FORWARD_AXIS = "Z"


def is_blender() -> bool:
    try:
        import bpy  # noqa: F401
    except ImportError:
        return False
    return True


def budget_for(category: str, max_px: int | None = None) -> dict:
    key = (category or "").strip().lower()
    entry = CATEGORY_BUDGETS.get(key, CATEGORY_BUDGETS["default"])
    return {
        "triangles": entry["triangles"],
        "texture_max_px": max_px if max_px is not None else entry["texture_max_px"],
    }


def sha256_of(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


# ---------------------------------------------------------------------------
# Blender 内部实现
# ---------------------------------------------------------------------------

def _blender_main(argv: list[str]) -> int:
    import bpy
    import bmesh
    from mathutils import Matrix, Vector

    parser = argparse.ArgumentParser()
    parser.add_argument("--blender-internal", action="store_true")
    parser.add_argument("--input", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--report", required=True)
    parser.add_argument("--category", default="prop")
    parser.add_argument("--max-px", type=int, default=None)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args(argv)

    budget = budget_for(args.category, args.max_px)
    report: dict = {
        "schema_version": 1,
        "generator": "tools/normalize_glb.py",
        "blender_version": bpy.app.version_string,
        "input": str(Path(args.input).resolve()),
        "output": str(Path(args.output).resolve()),
        "category": args.category,
        "budget": budget,
        "status": "failed",
        "errors": [],
        "warnings": [],
        "fixes": [],
        "checks": {},
        "sockets": [],
    }

    def fail(message: str) -> int:
        report["errors"].append(message)
        report_path = Path(args.report).resolve()
        report_path.parent.mkdir(parents=True, exist_ok=True)
        report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
        print("NORMALIZE_FAILED:", message, file=sys.stderr)
        return 1

    def tri_count(obj) -> int:
        mesh = obj.data
        mesh.calc_loop_triangles()
        return len(mesh.loop_triangles)

    try:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        scene = bpy.context.scene
        scene.unit_settings.system = "METRIC"
        scene.unit_settings.scale_length = 1.0
        src = Path(args.input).resolve()
        suffix = src.suffix.lower()
        if not src.is_file() or suffix not in ALLOWED_INPUT:
            return fail(f"输入文件不存在或格式不支持: {src}")

        # 1. 导入
        if suffix in {".glb", ".gltf"}:
            bpy.ops.import_scene.gltf(filepath=str(src), merge_vertices=False)
        elif suffix == ".obj":
            bpy.ops.wm.obj_import(
                filepath=str(src), forward_axis=FORWARD_AXIS, up_axis=UP_AXIS,
                global_scale=1.0, validate_meshes=True,
            )
        elif suffix == ".fbx":
            bpy.ops.wm.fbx_import(filepath=str(src), global_scale=1.0)

        imported = list(scene.objects)
        meshes = [o for o in imported if o.type == "MESH"]
        empties = [o for o in imported if o.type == "EMPTY"]
        armatures = [o for o in imported if o.type == "ARMATURE"]
        if not meshes:
            return fail("导入结果中没有任何网格对象")

        shape_keys = sum(1 for o in meshes if o.data.shape_keys and o.data.shape_keys.key_blocks)
        actions = [a for a in bpy.data.actions if a.users > 0]
        protected = bool(armatures or shape_keys or actions)
        report["checks"]["armatures"] = len(armatures)
        report["checks"]["shape_keys"] = shape_keys
        report["checks"]["actions"] = len(actions)
        report["checks"]["protected"] = protected
        if protected:
            report["warnings"].append(
                "检测到 Armature/ShapeKeys/Animation：跳过减面、合面与改轴，只做负缩放、退化面与法线安全修复"
            )

        # 2. 导入态检查与负缩放修复
        neg_objects = [o.name for o in imported if any(s < 0 for s in o.scale)]
        report["checks"]["negative_scale_objects_before"] = neg_objects
        report["checks"]["empty_objects_before"] = len(empties)
        report["checks"]["meshes_before"] = len(meshes)
        report["checks"]["triangles_before"] = sum(tri_count(o) for o in meshes)
        report["checks"]["sockets_before"] = sorted(o.name for o in empties)
        report["checks"]["sockets"] = sorted(o.name for o in empties)
        report["sockets"] = sorted(o.name for o in empties)

        for obj in imported:
            if any(s < 0 for s in obj.scale):
                det = obj.scale.x * obj.scale.y * obj.scale.z
                if det < 0:
                    # 奇数次负缩放：把矩阵烘焙到网格顶点（含面绕序翻转），再归正缩放
                    if obj.type == "MESH":
                        if obj.data.shape_keys and obj.data.shape_keys.key_blocks:
                            report["warnings"].append(
                                "带形态键的负缩放对象 %s 未烘焙负缩放" % obj.name
                            )
                        else:
                            obj.data.transform(Matrix.Diagonal((obj.scale.x, obj.scale.y, obj.scale.z, 1.0)))
                            obj.data.update()
                            obj.scale = (1.0, 1.0, 1.0)
                else:
                    obj.scale = tuple(abs(s) for s in obj.scale)
        report["fixes"].append("修正负缩放对象: %d" % len(neg_objects))

        # 3. 网格清理：重复顶点、退化面与法线
        dup_total = 0
        degenerate_total = 0
        normal_recalc_total = 0
        for obj in meshes:
            has_keys = bool(obj.data.shape_keys and obj.data.shape_keys.key_blocks)
            bm = bmesh.new()
            bm.from_mesh(obj.data)
            before_v = len(bm.verts)
            before_f = len(bm.faces)
            if not protected and not has_keys:
                bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
                dup_total += before_v - len(bm.verts)
                # 退化面：面积近零或顶点索引重复
                bad = [f for f in bm.faces if f.calc_area() <= 1e-10 or len({v.index for v in f.verts}) < 3]
                if bad:
                    degenerate_total += len(bad)
                    bmesh.ops.delete(bm, geom=bad, context="FACES")
            if not has_keys:
                bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
                normal_recalc_total += 1
            report["checks"]["faces_removed_%s" % obj.name] = before_f - len(bm.faces)
            bm.to_mesh(obj.data)
            bm.free()
            obj.data.update()
        report["checks"]["duplicate_vertices_removed"] = dup_total
        report["checks"]["degenerate_faces_removed"] = degenerate_total
        report["checks"]["normal_recalc_objects"] = normal_recalc_total
        report["fixes"].extend([
            "合并重复顶点: %d" % dup_total,
            "删除退化面: %d" % degenerate_total,
            "重算法线对象: %d" % normal_recalc_total,
        ])

        # 4. 按类别预算减面（仅静态网格；超高面 AI 裸模支持多轮折叠，避免单轮 0.01 下限截断）
        total_tris = sum(tri_count(o) for o in meshes)
        limit = budget["triangles"]
        if not protected and total_tris > limit:
            cur_tris = total_tris
            rounds = 0
            while cur_tris > limit and rounds < 4:
                rounds += 1
                ratio = max(0.01, (limit * 0.92) / float(cur_tris))
                for obj in meshes:
                    mod = obj.modifiers.new(name="NormalizeDecimate", type="DECIMATE")
                    mod.decimate_type = "COLLAPSE"
                    mod.ratio = ratio
                    mod.use_collapse_triangulate = True
                    bpy.context.view_layer.objects.active = obj
                    bpy.ops.object.modifier_apply(modifier=mod.name)
                next_tris = sum(tri_count(o) for o in meshes)
                if next_tris >= cur_tris:
                    break
                cur_tris = next_tris
            report["fixes"].append("减面至 <=%d 三角形（%d 轮，最终 %d）" % (limit, rounds, cur_tris))
        report["checks"]["triangles_after_decimate"] = sum(tri_count(o) for o in meshes)

        # 4.5 UV 检查与安全补建（保护资产只报告不改动）
        meshes_without_uv = [o.name for o in meshes if not o.data.uv_layers]
        uv_created = 0
        if not protected:
            for obj in meshes:
                if obj.data.uv_layers:
                    continue
                obj.data.uv_layers.new(name="UVMap")
                bpy.ops.object.select_all(action="DESELECT")
                obj.select_set(True)
                bpy.context.view_layer.objects.active = obj
                bpy.ops.object.mode_set(mode="EDIT")
                bpy.ops.mesh.select_all(action="SELECT")
                bpy.ops.uv.smart_project(angle_limit=math.radians(66.0))
                bpy.ops.object.mode_set(mode="OBJECT")
                uv_created += 1
        elif meshes_without_uv:
            report["warnings"].append("保护资产缺少 UV，未自动补建: %s" % ", ".join(meshes_without_uv))
        report["checks"]["meshes_without_uv_before"] = meshes_without_uv
        report["checks"]["uv_layers_created"] = uv_created
        if uv_created:
            report["fixes"].append("补建缺失 UV: %d 个网格" % uv_created)

        # 5. 贴图检查与压缩
        max_px = budget["texture_max_px"]
        tex_info = []
        for img in bpy.data.images:
            if img.source not in {"FILE", "GENERATED"} or img.name in {"Render Result", "Viewer Node"}:
                continue
            w, h = img.size
            orig = max(w, h)
            if orig == 0:
                continue
            scale = min(1.0, max_px / float(orig))
            nw, nh = max(1, int(round(w * scale))), max(1, int(round(h * scale)))
            changed = (nw, nh) != (w, h)
            if changed:
                img.scale(nw, nh)
                img.pack()
            cs = img.colorspace_settings.name
            if cs not in {"sRGB", "Non-Color", "Raw"}:
                img.colorspace_settings.name = "sRGB"
                cs = "sRGB"
            colorspace = "Non-Color" if cs in {"Non-Color", "Raw"} else "sRGB"
            tex_info.append({
                "name": img.name,
                "size_before": [w, h],
                "size_after": [nw, nh],
                "colorspace": colorspace,
                "resized": changed,
            })
        report["checks"]["textures"] = tex_info
        report["checks"]["texture_max_px_before"] = max((max(t["size_before"]) for t in tex_info), default=0)
        report["checks"]["texture_max_px"] = max((max(t["size_after"]) for t in tex_info), default=0)
        if tex_info:
            report["fixes"].append("压缩贴图至 <=%dpx: %d 张" % (max_px, sum(1 for t in tex_info if t["resized"])))

        # 6. 底面中心归零（Y-up，米制）；保护骨骼/形态键/动画资产不做破坏性改轴
        bpy.context.view_layer.update()
        mesh_objs = [o for o in scene.objects if o.type == "MESH"]
        world_points = [o.matrix_world @ Vector(c) for o in mesh_objs for c in o.bound_box]
        if not world_points:
            return fail("网格包围盒为空")
        # Blender 内部为 Z-up；导出 glTF 时 export_yup=True 会转成 Y-up、+Z 朝前
        min_v = Vector((min(p.x for p in world_points), min(p.y for p in world_points), min(p.z for p in world_points)))
        max_v = Vector((max(p.x for p in world_points), max(p.y for p in world_points), max(p.z for p in world_points)))
        center_x = (min_v.x + max_v.x) * 0.5
        center_y = (min_v.y + max_v.y) * 0.5
        shift = Vector((-center_x, -center_y, -min_v.z))

        # 以空物体承载整体归零，避免修改带骨骼/形态键网格的局部坐标
        pivot = bpy.data.objects.new("_NORMALIZE_PIVOT", None)
        pivot.empty_display_type = "PLAIN_AXES"
        pivot.location = shift
        scene.collection.objects.link(pivot)
        for obj in list(scene.objects):
            if obj is pivot or obj.parent is not None:
                continue
            # 保持原有 matrix_parent_inverse，让 pivot 的平移直接作用在根对象上
            obj.parent = pivot
        bpy.context.view_layer.update()

        # 7. 最终统计与校验（bounds_m / min_y_m 按导出后的 glTF Y-up 口径）
        mesh_objs = [o for o in scene.objects if o.type == "MESH"]
        world_points = [o.matrix_world @ Vector(c) for o in mesh_objs for c in o.bound_box]
        fmin = Vector((min(p.x for p in world_points), min(p.y for p in world_points), min(p.z for p in world_points)))
        fmax = Vector((max(p.x for p in world_points), max(p.y for p in world_points), max(p.z for p in world_points)))
        bounds = [round(fmax.x - fmin.x, 6), round(fmax.z - fmin.z, 6), round(fmax.y - fmin.y, 6)]
        final_tris = sum(tri_count(o) for o in mesh_objs)
        sockets = sorted(o.name for o in scene.objects
                         if o.type == "EMPTY" and o.name != "_NORMALIZE_PIVOT")
        report["checks"]["bounds_m"] = bounds
        report["checks"]["min_y_m"] = round(fmin.z, 6)
        report["checks"]["center_xz_m"] = [round((fmin.x + fmax.x) * 0.5, 6),
                                           round((fmin.y + fmax.y) * 0.5, 6)]
        report["checks"]["triangles"] = final_tris
        report["checks"]["sockets"] = sockets
        report["sockets"] = sockets
        report["checks"]["empty_objects_after"] = len(sockets)

        if abs(fmin.z) > 1e-4 or max(abs(v) for v in report["checks"]["center_xz_m"]) > 1e-4:
            return fail("底面中心未归零: min_y=%.6f center_xz=%s" % (fmin.z, report["checks"]["center_xz_m"]))
        if final_tris > limit and not protected:
            return fail("三角形超限: %d > %d" % (final_tris, limit))
        if report["checks"]["texture_max_px"] > max_px:
            return fail("贴图超限: %d > %d" % (report["checks"]["texture_max_px"], max_px))
        if any(name not in sockets for name in report["checks"]["sockets_before"]):
            return fail("命名挂点丢失")

        if args.dry_run:
            report["status"] = "dry_run"
        else:
            # 8. 先导出到临时文件，确认成功后再原子替换目标
            target = Path(args.output).resolve()
            target.parent.mkdir(parents=True, exist_ok=True)
            fd, tmp_name = tempfile.mkstemp(prefix=".normalize-", suffix=".glb", dir=str(target.parent))
            os.close(fd)
            tmp_path = Path(tmp_name)
            try:
                bpy.ops.export_scene.gltf(
                    filepath=str(tmp_path),
                    export_format="GLB",
                    export_yup=True,
                    export_apply=False,
                    export_texcoords=True,
                    export_normals=True,
                    export_materials="EXPORT",
                    export_image_format="AUTO",
                    export_skins=protected,
                    export_morph=protected,
                    export_animations=protected,
                )
                if not tmp_path.is_file() or tmp_path.stat().st_size == 0:
                    return fail("Blender 导出结果为空")
                os.replace(tmp_path, target)
            finally:
                if tmp_path.exists():
                    tmp_path.unlink()
            report["sha256"] = sha256_of(target)
            report["bytes"] = target.stat().st_size
            report["status"] = "ok"

        report_path = Path(args.report).resolve()
        report_path.parent.mkdir(parents=True, exist_ok=True)
        report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
        print(json.dumps({
            "status": report["status"],
            "triangles": final_tris,
            "bounds_m": bounds,
            "texture_max_px": report["checks"]["texture_max_px"],
            "sockets": sockets,
        }, ensure_ascii=False))
        return 0
    except Exception as exc:  # pragma: no cover - Blender 内部异常
        return fail("%s: %s" % (type(exc).__name__, exc))


# ---------------------------------------------------------------------------
# Python 入口：调用 Blender 并复核产物
# ---------------------------------------------------------------------------

def main(argv: list[str] | None = None) -> int:
    if is_blender():
        # 由 Blender --python 调用：只解析 ``--`` 之后的内部参数
        internal = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
        return _blender_main(internal)

    parser = argparse.ArgumentParser(description="Blender 5.2 无头资产规范化")
    parser.add_argument("--input", required=True, help="输入 .glb/.obj/.fbx")
    parser.add_argument("--output", required=True, help="输出规范化 .glb")
    parser.add_argument("--report", required=True, help="质检 JSON 报告路径")
    parser.add_argument("--category", default="prop", help="资产类别（决定面数与贴图预算）")
    parser.add_argument("--max-px", type=int, default=None, help="覆盖贴图最大边长")
    parser.add_argument("--blender", default=DEFAULT_BLENDER_EXE, help="Blender 5.2 可执行文件路径")
    parser.add_argument("--dry-run", action="store_true", help="只检查并出报告，不写入目标")
    args = parser.parse_args(argv)

    blender = Path(args.blender)
    if not blender.is_file():
        print("找不到 Blender 可执行文件: %s" % blender, file=sys.stderr)
        return 2
    target = Path(args.output).resolve()
    report_path = Path(args.report).resolve()
    before_hash = sha256_of(target) if target.is_file() else None
    with tempfile.TemporaryDirectory(prefix="normalize-glb-") as tmp:
        tmp_report = Path(tmp) / "report.json"
        cmd = [
            str(blender), "--background", "--factory-startup", "--python-exit-code", "1",
            "--python", str(Path(__file__).resolve()),
            "--", "--blender-internal",
            "--input", str(Path(args.input).resolve()),
            "--output", str(target),
            "--report", str(tmp_report),
            "--category", args.category,
        ]
        if args.max_px is not None:
            cmd.extend(["--max-px", str(args.max_px)])
        if args.dry_run:
            cmd.append("--dry-run")
        proc = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
        report = json.loads(tmp_report.read_text(encoding="utf-8")) if tmp_report.is_file() else {
            "status": "failed", "errors": ["Blender 未生成质检报告"],
        }
    if proc.returncode != 0 or report.get("status") not in {"ok", "dry_run"}:
        if before_hash is None and target.exists():
            target.unlink()
        elif before_hash is not None and (not target.is_file() or sha256_of(target) != before_hash):
            # 理论上不会覆盖旧目标；这里做最后一道保护
            print("警告：目标文件发生变化，请人工核对", file=sys.stderr)
        report.setdefault("errors", []).append("Blender 退出码 %d" % proc.returncode)
        report_path.parent.mkdir(parents=True, exist_ok=True)
        report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
        print("\n".join(line for line in proc.stderr.splitlines() if line.strip()), file=sys.stderr)
        return 1
    report["report_path"] = str(report_path)
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    for line in proc.stdout.splitlines():
        if line.startswith("{"):
            print(line)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

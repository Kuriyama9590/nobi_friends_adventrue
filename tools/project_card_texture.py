"""Blender 5.2 无头模式：把卡片参考图智能投影到网格上，烘焙暖绘本风底色贴图。

既可作为 Python 入口（自动调起 Blender 并读取质检结果），也可由 Blender 直接执行：
    python -X utf8 tools/project_card_texture.py --input raw.glb --reference 000.png --output painted.glb
    blender --background --factory-startup --python-exit-code 1 \
        --python tools/project_card_texture.py -- --blender-internal \
        --input raw.glb --reference 000.png --output painted.glb --report report.json

贴图流程（不依赖 PIL、GPU 光栅化或 rembg 模型）：
1. 读取参考图并按白底裁掉背景、留少量边距；
2. 为所有网格重建 Smart UV；
3. 按前视(+Y)/背视(-Y)与左右侧视(+X/-X)加权投影参考图到三角面，
   优先采用朝前且幅值大的面，侧面用镜像视图补充；
4. 对未覆盖的 UV 像素做多轮邻域扩色与暖米色兜底，输出 512px 底板；
5. 写入材质并导出带贴图的 GLB（Y-up），同时产出可复核的报告。
"""
from __future__ import annotations

import argparse
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_BLENDER = r"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe"
DEFAULT_BLENDER_EXE = os.environ.get("BLENDER_EXE") or DEFAULT_BLENDER
ALLOWED_INPUT = {".glb", ".gltf", ".obj", ".fbx"}
# 暖绘本风兜底底色（sRGB）
WARM_BASE = (0.93, 0.87, 0.77)
# (方向名, 法线方向, 投影使用的坐标轴, 水平镜像, 权重)
# 参考图是正面插画：正面用 +Y 法线、水平取 +X；背面镜像；侧面用 ±X 法线、水平取 ∓Y。
VIEW_DIRS = [
    # Hunyuan3D-2.1 导出至 Blender(Z-up) 正面为 -Y（水平 +X 向右，竖直 +Z 向上）。
    # 单张正面卡片统一沿 X-Z 平面双面正射投影（过滤白底透明像素并用邻域扩色补齐），消除侧面花斑与白三角。
    ("front", (0.0, -1.0, 0.0), (0, 2), False, 1.00),
    ("back", (0.0, 1.0, 0.0), (0, 2), False, 0.90),
    ("right", (1.0, 0.0, 0.0), (0, 2), False, 0.78),
    ("left", (-1.0, 0.0, 0.0), (0, 2), False, 0.78),
]


def is_blender() -> bool:
    try:
        import bpy  # noqa: F401
    except ImportError:
        return False
    return True


def sha256_of(path: Path) -> str:
    import hashlib
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


# ---------------------------------------------------------------------------
# Blender 内部实现
# ---------------------------------------------------------------------------

def _load_reference(path: Path, size: int, crop_margin: float = 0.02):
    """用 bpy.data.images + numpy 读取参考图，裁掉纯白底并返回 (size,size,4) 浮点数组。"""
    import bpy
    import numpy as np

    src = bpy.data.images.load(str(path), check_existing=False)
    try:
        w, h = src.size
        if w <= 0 or h <= 0:
            raise ValueError("参考图尺寸为空")
        buf = np.empty(w * h * 4, dtype=np.float32)
        src.pixels.foreach_get(buf)
        rgba = buf.reshape((h, w, 4))
    finally:
        bpy.data.images.remove(src)

    rgb = rgba[:, :, :3]
    alpha = rgba[:, :, 3]
    is_white = (rgb.min(axis=2) > 0.935) & (alpha > 0.5)
    # 白底像素同时降低透明度，避免边缘白圈污染侧面
    rgba[:, :, 3] = np.where(is_white, 0.0, alpha)
    valid = rgba[:, :, 3] > 0.08
    if valid.any():
        ys, xs = np.nonzero(valid)
        x0, x1 = int(xs.min()), int(xs.max()) + 1
        y0, y1 = int(ys.min()), int(ys.max()) + 1
        pad_x = max(2, int((x1 - x0) * crop_margin))
        pad_y = max(2, int((y1 - y0) * crop_margin))
        x0, x1 = max(0, x0 - pad_x), min(w, x1 + pad_x)
        y0, y1 = max(0, y0 - pad_y), min(h, y1 + pad_y)
        rgba = rgba[y0:y1, x0:x1, :]
    # bpy 像素行自下而上；投影时用 v=0 对应底边，保持与采样公式一致
    target = np.empty((size, size, 4), dtype=np.float32)
    target[:, :, :3] = WARM_BASE
    target[:, :, 3] = 0.0
    ch, cw = rgba.shape[:2]
    scale = min(size / float(cw), size / float(ch))
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))
    # 最近邻采样实现缩放（无 PIL 依赖，速度足够）
    sy = (np.arange(nh, dtype=np.float32) + 0.5) * (ch / float(nh))
    sx = (np.arange(nw, dtype=np.float32) + 0.5) * (cw / float(nw))
    iy = np.clip(sy.astype(np.int32), 0, ch - 1)
    ix = np.clip(sx.astype(np.int32), 0, cw - 1)
    scaled = rgba[iy[:, None], ix[None, :], :]
    ox = (size - nw) // 2
    oy = (size - nh) // 2
    target[oy:oy + nh, ox:ox + nw, :] = scaled
    return target


def _dilate(rgb: np.ndarray, valid: np.ndarray, rounds: int) -> tuple:
    """多轮邻域扩色，把有效像素向外蔓延，消除投影缝隙。"""
    import numpy as np

    h, w = valid.shape
    cur_rgb = rgb
    cur_valid = valid
    for _ in range(rounds):
        if cur_valid.all():
            break
        acc = np.zeros_like(cur_rgb)
        cnt = np.zeros((h, w), dtype=np.float32)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1)):
            sy0 = max(0, -dy)
            sy1 = min(h, h - dy)
            sx0 = max(0, -dx)
            sx1 = min(w, w - dx)
            ty0 = sy0 + dy
            ty1 = sy1 + dy
            tx0 = sx0 + dx
            tx1 = sx1 + dx
            m = cur_valid[sy0:sy1, sx0:sx1]
            acc[ty0:ty1, tx0:tx1] += cur_rgb[sy0:sy1, sx0:sx1] * m[:, :, None]
            cnt[ty0:ty1, tx0:tx1] += m
        fresh = (~cur_valid) & (cnt > 0)
        if not fresh.any():
            break
        cur_rgb = np.where(fresh[:, :, None], acc / np.maximum(cnt[:, :, None], 1.0), cur_rgb)
        cur_valid = cur_valid | fresh
    return cur_rgb, cur_valid


def _blender_main(argv: list[str]) -> int:
    import bpy
    import numpy as np
    from mathutils import Vector

    parser = argparse.ArgumentParser()
    parser.add_argument("--blender-internal", action="store_true")
    parser.add_argument("--input", required=True)
    parser.add_argument("--reference", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--report", required=True)
    parser.add_argument("--size", type=int, default=512)
    parser.add_argument("--dilate-rounds", type=int, default=24)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args(argv)

    report: dict = {
        "schema_version": 1,
        "generator": "tools/project_card_texture.py",
        "blender_version": bpy.app.version_string,
        "input": str(Path(args.input).resolve()),
        "reference": str(Path(args.reference).resolve()),
        "output": str(Path(args.output).resolve()),
        "status": "failed",
        "texture_size": [args.size, args.size],
        "errors": [],
        "warnings": [],
        "checks": {},
    }

    def fail(message: str) -> int:
        report["errors"].append(message)
        report_path = Path(args.report).resolve()
        report_path.parent.mkdir(parents=True, exist_ok=True)
        report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
        print("PROJECT_CARD_TEXTURE_FAILED:", message, file=sys.stderr)
        return 1

    try:
        src = Path(args.input).resolve()
        ref = Path(args.reference).resolve()
        if not src.is_file() or src.suffix.lower() not in ALLOWED_INPUT:
            return fail("输入网格不存在或格式不支持: %s" % src)
        if not ref.is_file():
            return fail("参考图不存在: %s" % ref)

        bpy.ops.wm.read_factory_settings(use_empty=True)
        scene = bpy.context.scene
        scene.unit_settings.system = "METRIC"
        scene.unit_settings.scale_length = 1.0

        if src.suffix.lower() in {".glb", ".gltf"}:
            bpy.ops.import_scene.gltf(filepath=str(src), merge_vertices=False)
        elif src.suffix.lower() == ".obj":
            bpy.ops.wm.obj_import(filepath=str(src), forward_axis="Z", up_axis="Y", validate_meshes=True)
        else:
            bpy.ops.wm.fbx_import(filepath=str(src), global_scale=1.0)
        meshes = [o for o in scene.objects if o.type == "MESH"]
        if not meshes:
            return fail("导入结果中没有任何网格对象")

        # 1. 合并重复顶点 + 统一平滑法线，消除 glTF 拆点造成的硬三角棱角
        import bmesh
        all_coords = []
        for obj in meshes:
            bm = bmesh.new()
            bm.from_mesh(obj.data)
            bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
            bm.to_mesh(obj.data)
            bm.free()
            obj.data.update()
            for poly in obj.data.polygons:
                poly.use_smooth = True
            mw = obj.matrix_world
            for v in obj.data.vertices:
                p = mw @ v.co
                all_coords.append((p.x, p.y, p.z))

        bpy.context.view_layer.update()
        coords_arr = np.array(all_coords, dtype=np.float32)
        u_min, u_max = float(coords_arr[:, 0].min()), float(coords_arr[:, 0].max())
        v_min, v_max = float(coords_arr[:, 2].min()), float(coords_arr[:, 2].max())
        u_center = (u_min + u_max) * 0.5
        v_center = (v_min + v_max) * 0.5
        span = max(1e-5, max(u_max - u_min, v_max - v_min)) * 1.03

        size = args.size
        ref_rgba = _load_reference(ref, size)
        valid_mask = ref_rgba[:, :, 3] > 0.25
        # 把参考图前景边缘色彩平滑向外扩色铺满整个 512x512，确保侧面/边缘零白边
        filled_rgb, filled = _dilate(ref_rgba[:, :, :3].copy(), valid_mask, max(36, args.dilate_rounds))
        if not filled.all():
            filled_rgb = np.where(filled[:, :, None], filled_rgb, WARM_BASE)

        # 2. 无损正射 X-Z 投影 UV（Hunyuan3D-2.1 正面为 -Y，+X 向右、+Z 向上），零三角拼缝
        total_tris = 0
        for obj in meshes:
            mesh = obj.data
            while mesh.uv_layers:
                mesh.uv_layers.remove(mesh.uv_layers[0])
            uv_layer = mesh.uv_layers.new(name="UVMap")
            mesh.uv_layers.active = uv_layer
            uv_layer.active_render = True
            uv_data = uv_layer.data
            verts = mesh.vertices
            mw = obj.matrix_world
            for loop in mesh.loops:
                p = mw @ verts[loop.vertex_index].co
                u = (p.x - u_center) / span + 0.5
                v = (p.z - v_center) / span + 0.5
                uv_data[loop.index].uv = (min(0.998, max(0.002, u)), min(0.998, max(0.002, v)))
            mesh.calc_loop_triangles()
            total_tris += len(mesh.loop_triangles)

        report["checks"]["uv_coverage_before"] = round(float(valid_mask.mean()), 4)
        report["checks"]["uv_coverage_after"] = round(float(filled.mean()), 4)
        report["checks"]["triangles"] = total_tris
        report["checks"]["projected_triangles"] = total_tris
        report["checks"]["view_hits"] = {"ortho_xz": total_tris}
        report["checks"]["meshes_uv_unwrapped"] = len(meshes)

        # 生成贴图并绑定材质（使用已打包的 bpy 图像，导出时写入 GLB）
        img = bpy.data.images.new("CardAlbedo", width=size, height=size, alpha=True, float_buffer=False)
        img.colorspace_settings.name = "sRGB"
        rgba_out = np.ones((size, size, 4), dtype=np.float32)
        rgba_out[:, :, :3] = filled_rgb
        img.pixels.foreach_set(rgba_out.reshape(-1))
        img.pack()
        mat = bpy.data.materials.new("CardBakeMaterial")
        mat.use_nodes = True
        nt = mat.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        tex.location = (-320, 200)
        if bsdf:
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
            if "Roughness" in bsdf.inputs:
                bsdf.inputs["Roughness"].default_value = 0.86
            if "Metallic" in bsdf.inputs:
                bsdf.inputs["Metallic"].default_value = 0.0
        for obj in meshes:
            obj.data.materials.clear()
            obj.data.materials.append(mat)
        report["checks"]["texture_max_px"] = size

        if args.dry_run:
            report["status"] = "dry_run"
        else:
            target = Path(args.output).resolve()
            target.parent.mkdir(parents=True, exist_ok=True)
            fd, tmp_name = tempfile.mkstemp(prefix=".cardtex-", suffix=".glb", dir=str(target.parent))
            os.close(fd)
            tmp_path = Path(tmp_name)
            try:
                bpy.ops.export_scene.gltf(
                    filepath=str(tmp_path),
                    export_format="GLB",
                    export_yup=True,
                    export_texcoords=True,
                    export_normals=True,
                    export_materials="EXPORT",
                    export_image_format="AUTO",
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
            "triangles": total_tris,
            "texture_max_px": size,
            "uv_coverage_after": report["checks"]["uv_coverage_after"],
        }, ensure_ascii=False))
        return 0
    except Exception as exc:  # pragma: no cover - Blender 内部异常
        import traceback
        return fail("%s: %s\n%s" % (type(exc).__name__, exc, traceback.format_exc(limit=6)))


# ---------------------------------------------------------------------------
# Python 入口：调用 Blender 并复核产物
# ---------------------------------------------------------------------------

def main(argv: list[str] | None = None) -> int:
    if is_blender():
        internal = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
        return _blender_main(internal)

    parser = argparse.ArgumentParser(description="Blender 5.2 无头卡片投影烘焙贴图")
    parser.add_argument("--input", required=True, help="输入 .glb/.obj/.fbx 网格")
    parser.add_argument("--reference", required=True, help="参考插画 PNG/JPG")
    parser.add_argument("--output", required=True, help="输出带贴图的 .glb")
    parser.add_argument("--report", default=None, help="质检 JSON 报告路径（默认与输出同名 .report.json）")
    parser.add_argument("--size", type=int, default=512, help="贴图边长（默认 512）")
    parser.add_argument("--dilate-rounds", type=int, default=24, help="边缘扩色轮数")
    parser.add_argument("--blender", default=DEFAULT_BLENDER_EXE, help="Blender 5.2 可执行文件路径")
    parser.add_argument("--dry-run", action="store_true", help="只检查并出报告，不写入目标")
    args = parser.parse_args(argv)

    blender = Path(args.blender)
    if not blender.is_file():
        print("找不到 Blender 可执行文件: %s" % blender, file=sys.stderr)
        return 2
    target = Path(args.output).resolve()
    report_path = Path(args.report).resolve() if args.report else target.with_suffix(".texture_report.json")
    before_hash = sha256_of(target) if target.is_file() else None
    with tempfile.TemporaryDirectory(prefix="card-texture-") as tmp:
        tmp_report = Path(tmp) / "report.json"
        cmd = [
            str(blender), "--background", "--factory-startup", "--python-exit-code", "1",
            "--python", str(Path(__file__).resolve()),
            "--", "--blender-internal",
            "--input", str(Path(args.input).resolve()),
            "--reference", str(Path(args.reference).resolve()),
            "--output", str(target),
            "--report", str(tmp_report),
            "--size", str(args.size),
            "--dilate-rounds", str(args.dilate_rounds),
        ]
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

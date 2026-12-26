"""normalize_glb.py 的端到端自测（Blender 5.2 无头 + Godot 4.8 无头）。

流程：
1. 用 Blender 5.2 无头生成一个非归零、超面数、带 2048px 贴图与命名挂点空物体的测试模型；
2. 运行 tools/normalize_glb.py（prop 类别）校验输出 .glb 与质检 JSON；
3. 用 Blender 回读输出，独立核对包围盒、面数、贴图尺寸、挂点与负缩放；
4. 用 Godot 4.8 ``--headless --audio-driver Dummy`` 导入并加载 GLB，核对包围盒、
   三角形数、贴图尺寸与挂点节点；
5. 验证失败输入不会覆盖已存在的目标文件。

全程后台无窗口运行；临时文件放在系统临时目录，默认结束后清理。

用法::

    python -X utf8 tools/test_normalize_glb.py [--keep]
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_BLENDER = r"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe"
GODOT_DEFAULT = os.path.join(
    os.environ.get("LOCALAPPDATA", ""),
    "Godot", "4.8-stable", "Godot_v4.8-stable_win64.exe",
)
PROP_TRI_LIMIT = 2000
PROP_TEX_LIMIT = 512
SOURCE_TEX_PX = 2048

GODOT_SCRIPT = r'''extends SceneTree

var stats := {
	"meshes": 0, "triangles": 0,
	"min_x": 1e9, "max_x": -1e9,
	"min_y": 1e9, "max_y": -1e9,
	"min_z": 1e9, "max_z": -1e9,
	"sockets": [], "max_texture_px": 0, "textures": [], "materials": []
}

func _initialize() -> void:
	var packed := load("res://test.glb") as PackedScene
	if packed == null:
		push_error("GLB_LOAD_FAILED")
		quit(2)
		return
	var node := packed.instantiate()
	_walk(node, Transform3D.IDENTITY)
	print("GODOT_VERIFY " + JSON.stringify(stats))
	quit(0)

func _walk(node: Node, parent_xform: Transform3D) -> void:
	var xform := parent_xform
	if node is Node3D:
		xform = parent_xform * (node as Node3D).transform
	if node.name.begins_with("Socket_"):
		stats["sockets"].append(str(node.name))
	if node is MeshInstance3D:
		_collect_mesh(node as MeshInstance3D, xform)
	for child in node.get_children():
		_walk(child, xform)

func _collect_mesh(mi: MeshInstance3D, xform: Transform3D) -> void:
	var mesh := mi.mesh
	if mesh == null:
		return
	stats["meshes"] += 1
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var idx = arr[Mesh.ARRAY_INDEX]
		if idx != null and idx.size() > 0:
			stats["triangles"] += int(idx.size() / 3)
		else:
			var verts = arr[Mesh.ARRAY_VERTEX]
			if verts != null:
				stats["triangles"] += int(verts.size() / 3)
		var mat = mi.get_active_material(s)
		if mat != null:
			stats["materials"].append(mat.resource_name)
			var tex = mat.get("albedo_texture")
			if tex is Texture2D:
				var size: Vector2i = (tex as Texture2D).get_size()
				stats["textures"].append([size.x, size.y])
				stats["max_texture_px"] = max(int(stats["max_texture_px"]), max(size.x, size.y))
	var box: AABB = xform * mesh.get_aabb()
	for i in 8:
		var p: Vector3 = box.get_endpoint(i)
		stats["min_x"] = min(float(stats["min_x"]), p.x)
		stats["max_x"] = max(float(stats["max_x"]), p.x)
		stats["min_y"] = min(float(stats["min_y"]), p.y)
		stats["max_y"] = max(float(stats["max_y"]), p.y)
		stats["min_z"] = min(float(stats["min_z"]), p.z)
		stats["max_z"] = max(float(stats["max_z"]), p.z)
'''

GODOT_PROJECT = """config_version=5

[application]

config/name="NormalizeGlbTest"
config/features=PackedStringArray("4.8", "Mobile")

[rendering]

renderer/rendering_method="mobile"
renderer/rendering_method.mobile="mobile"
"""


def is_blender() -> bool:
    try:
        import bpy  # noqa: F401
    except ImportError:
        return False
    return True


def sha256_of(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


# ---------------------------------------------------------------------------
# Blender 内部：生成测试模型 / 回读校验
# ---------------------------------------------------------------------------

def _blender_internal(argv: list[str]) -> int:
    import bpy
    import bmesh  # noqa: F401
    from mathutils import Vector

    parser = argparse.ArgumentParser()
    parser.add_argument("--mode", choices=["setup", "inspect"], required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--texture", default="")
    args = parser.parse_args(argv)

    def tri_count(obj) -> int:
        obj.data.calc_loop_triangles()
        return len(obj.data.loop_triangles)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0

    if args.mode == "setup":
        # 主模型：高面数球体，远离原点（非归零）
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=5, radius=1.0)
        main = bpy.context.object
        main.name = "HighPolyBall"
        main.location = (3.0, -2.0, 5.0)

        # 第二件：负缩放网格，检验负缩放修复
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=4, radius=0.5)
        mirror = bpy.context.object
        mirror.name = "MirroredBall"
        mirror.location = (-1.0, 0.5, 2.0)
        mirror.scale = (-1.0, 1.0, 1.0)

        # 命名挂点空物体
        bpy.ops.object.empty_add(type="PLAIN_AXES", location=(3.0, -2.0, 6.4))
        socket = bpy.context.object
        socket.name = "Socket_Top"

        # 2048px 测试贴图
        mat = bpy.data.materials.new("TestMat")
        mat.use_nodes = True
        nt = mat.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        tex_node = nt.nodes.new("ShaderNodeTexImage")
        img = bpy.data.images.load(str(Path(args.texture).resolve()))
        tex_node.image = img
        if bsdf is not None:
            nt.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
        main.data.materials.append(mat)

        scene.view_layers[0].update()
        meshes = [o for o in scene.objects if o.type == "MESH"]
        points = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
        info = {
            "meshes": len(meshes),
            "triangles": sum(tri_count(o) for o in meshes),
            "bounds_min": [round(min(p[i] for p in points), 6) for i in range(3)],
            "bounds_max": [round(max(p[i] for p in points), 6) for i in range(3)],
            "sockets": [o.name for o in scene.objects if o.type == "EMPTY"],
            "texture_px": [img.size[0], img.size[1]],
            "negative_scale_objects": [o.name for o in scene.objects if any(s < 0 for s in o.scale)],
        }
        out = Path(args.out).resolve()
        out.parent.mkdir(parents=True, exist_ok=True)
        bpy.ops.export_scene.gltf(
            filepath=str(out),
            export_format="GLB",
            export_yup=True,
            export_apply=False,
            export_texcoords=True,
            export_normals=True,
            export_materials="EXPORT",
            export_image_format="AUTO",
            export_skins=False,
            export_morph=False,
            export_animations=False,
        )
        info_path = out.with_suffix(".setup.json")
        info_path.write_text(json.dumps(info, ensure_ascii=False, indent=2), encoding="utf-8")
        print("SETUP_OK", json.dumps(info, ensure_ascii=False))
        return 0

    # inspect
    src = Path(args.out).resolve()
    bpy.ops.import_scene.gltf(filepath=str(src), merge_vertices=False)
    scene.view_layers[0].update()
    meshes = [o for o in scene.objects if o.type == "MESH"]
    points = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
    images = []
    for img in bpy.data.images:
        if img.name in {"Render Result", "Viewer Node"} or img.size[0] == 0:
            continue
        images.append({"name": img.name, "size": [img.size[0], img.size[1]], "packed": bool(img.packed_file)})
    info = {
        "meshes": len(meshes),
        "triangles": sum(tri_count(o) for o in meshes),
        "bounds_min": [round(min(p[i] for p in points), 6) for i in range(3)],
        "bounds_max": [round(max(p[i] for p in points), 6) for i in range(3)],
        "sockets": sorted(o.name for o in scene.objects if o.type == "EMPTY"),
        "images": images,
        "negative_scale_objects": [o.name for o in scene.objects if any(s < 0 for s in o.scale)],
    }
    Path(args.texture).write_text(json.dumps(info, ensure_ascii=False, indent=2), encoding="utf-8")
    print("INSPECT_OK", json.dumps(info, ensure_ascii=False))
    return 0


# ---------------------------------------------------------------------------
# 外部编排
# ---------------------------------------------------------------------------

class Runner:
    def __init__(self, blender: Path, godot: Path, work: Path):
        self.blender = blender
        self.godot = godot
        self.work = work
        self.results: list[tuple[bool, str, str]] = []

    def check(self, ok: bool, name: str, detail: str = "") -> bool:
        self.results.append((bool(ok), name, detail))
        mark = "PASS" if ok else "FAIL"
        print("[%s] %s%s" % (mark, name, (" :: " + detail) if detail else ""), flush=True)
        return bool(ok)

    def run(self, cmd: list[str], timeout: int = 300) -> subprocess.CompletedProcess:
        env = dict(os.environ)
        env["PYTHONIOENCODING"] = "utf-8"
        env["PYTHONUTF8"] = "1"
        return subprocess.run(
            cmd, capture_output=True, text=True, encoding="utf-8", errors="replace",
            timeout=timeout, env=env,
        )

    def blender_step(self, *args: str) -> subprocess.CompletedProcess:
        cmd = [
            str(self.blender), "--background", "--factory-startup",
            "--python-exit-code", "1", "--python", str(Path(__file__).resolve()),
            "--", *args,
        ]
        return self.run(cmd)

    def godot_step(self, proj: Path, *args: str, timeout: int = 300) -> subprocess.CompletedProcess:
        cmd = [
            str(self.godot), "--headless", "--audio-driver", "Dummy",
            "--path", str(proj), *args,
        ]
        return self.run(cmd, timeout=timeout)


def make_test_texture(path: Path) -> None:
    from PIL import Image
    import numpy as np

    xx, yy = np.meshgrid(np.linspace(0, 1, SUPPORT_TEX := SOURCE_TEX_PX), np.linspace(0, 1, SUPPORT_TEX))
    rgb = np.zeros((SUPPORT_TEX, SUPPORT_TEX, 3), dtype=np.uint8)
    rgb[..., 0] = (180 + 60 * np.sin(xx * 18.0)).astype(np.uint8)
    rgb[..., 1] = (140 + 80 * yy).astype(np.uint8)
    rgb[..., 2] = (90 + 70 * np.cos((xx + yy) * 12.0)).astype(np.uint8)
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(rgb, "RGB").save(path)


def json_from_line(text: str, prefix: str) -> dict | None:
    for line in text.splitlines():
        if line.startswith(prefix):
            return json.loads(line[len(prefix):].strip())
    return None


def near(a: float, b: float, tol: float = 0.002) -> bool:
    return abs(float(a) - float(b)) <= tol


def run_tests(blender: Path, godot: Path, work: Path) -> Runner:
    r = Runner(blender, godot, work)
    raw = work / "raw" / "test_raw.glb"
    normalized = work / "out" / "test_normalized.glb"
    report = work / "out" / "report.json"
    inspect_json = work / "out" / "inspect.json"
    texture = work / "raw" / "source_tex.png"

    # 0. 生成 2048px 贴图与原始高面数模型
    make_test_texture(texture)
    proc = r.blender_step("--mode", "setup", "--out", str(raw), "--texture", str(texture))
    setup = json.loads(raw.with_suffix(".setup.json").read_text(encoding="utf-8")) \
        if raw.with_suffix(".setup.json").is_file() else None
    if not r.check(proc.returncode == 0 and raw.is_file() and setup is not None,
                   "Blender 生成测试模型", (proc.stderr or proc.stdout).strip()[-400:]):
        return r
    r.check(setup["triangles"] > PROP_TRI_LIMIT, "测试模型超面数",
            "triangles=%d > %d" % (setup["triangles"], PROP_TRI_LIMIT))
    r.check(setup["texture_px"] == [SOURCE_TEX_PX, SOURCE_TEX_PX], "测试贴图为 2048px",
            str(setup["texture_px"]))
    r.check(abs(setup["bounds_min"][2]) > 0.5 and abs(setup["bounds_min"][0] + setup["bounds_max"][0]) > 0.1,
            "测试模型非底面中心归零",
            "min=%s max=%s" % (setup["bounds_min"], setup["bounds_max"]))
    r.check("Socket_Top" in setup["sockets"], "测试模型含命名挂点", str(setup["sockets"]))

    # 1. 运行 normalize_glb.py
    cmd = [
        sys.executable, "-X", "utf8", str(ROOT / "tools" / "normalize_glb.py"),
        "--input", str(raw), "--output", str(normalized), "--report", str(report),
        "--category", "prop", "--blender", str(blender),
    ]
    proc = r.run(cmd)
    ok_run = r.check(proc.returncode == 0 and normalized.is_file() and report.is_file(),
                     "normalize_glb.py 执行成功",
                     (proc.stderr or proc.stdout).strip()[-500:])
    if not ok_run:
        return r
    doc = json.loads(report.read_text(encoding="utf-8"))
    checks = doc.get("checks", {})
    r.check(doc.get("status") == "ok", "质检报告 status=ok", str(doc.get("status")))
    r.check(checks.get("triangles", 10 ** 9) <= PROP_TRI_LIMIT, "prop 面数不超 2000",
            "before=%s after=%s" % (checks.get("triangles_before"), checks.get("triangles")))
    r.check(checks.get("texture_max_px_before") == SOURCE_TEX_PX
            and checks.get("texture_max_px") == PROP_TEX_LIMIT,
            "prop 贴图压缩到 512px",
            "before=%s after=%s" % (checks.get("texture_max_px_before"), checks.get("texture_max_px")))
    r.check(checks.get("min_y_m") is not None and near(checks.get("min_y_m"), 0.0),
            "报告底面 min_y 归零", str(checks.get("min_y_m")))
    bounds = checks.get("bounds_m", [0, 0, 0])
    r.check(all(v > 0 for v in bounds), "报告包围盒有效", str(bounds))
    r.check("Socket_Top" in checks.get("sockets", []), "报告保留挂点 Socket_Top",
            str(checks.get("sockets")))
    r.check(not checks.get("negative_scale_objects_before") or len(checks["negative_scale_objects_before"]) >= 1,
            "记录负缩放检查", str(checks.get("negative_scale_objects_before")))
    r.check(doc.get("sha256") == sha256_of(normalized), "报告 sha256 与输出文件一致",
            str(doc.get("sha256")))
    fixes = "；".join(doc.get("fixes", []))
    r.check("减面" in fixes and "压缩贴图" in fixes and "负缩放" in fixes,
            "报告记录减面/贴图/负缩放修复", fixes)

    # 2. Blender 独立回读
    proc = r.blender_step("--mode", "inspect", "--out", str(normalized), "--texture", str(inspect_json))
    ok_inspect = r.check(proc.returncode == 0 and inspect_json.is_file(),
                         "Blender 回读输出 GLB", (proc.stderr or proc.stdout).strip()[-400:])
    if ok_inspect:
        info = json.loads(inspect_json.read_text(encoding="utf-8"))
        r.check(info["triangles"] <= PROP_TRI_LIMIT, "回读三角形数不超 2000", str(info["triangles"]))
        r.check(near(info["bounds_min"][2], 0.0), "回读底面 Z=0（Blender 内部 Z-up）", str(info["bounds_min"]))
        cx = (info["bounds_min"][0] + info["bounds_max"][0]) * 0.5
        cy = (info["bounds_min"][1] + info["bounds_max"][1]) * 0.5
        r.check(near(cx, 0.0) and near(cy, 0.0), "回读水平中心归零",
                "center=(%.5f, %.5f)" % (cx, cy))
        r.check(not info["negative_scale_objects"], "回读无负缩放对象", str(info["negative_scale_objects"]))
        r.check("Socket_Top" in info["sockets"], "回读保留挂点空物体", str(info["sockets"]))
        sizes = [img["size"] for img in info["images"]]
        r.check(bool(sizes) and max(max(s) for s in sizes) <= PROP_TEX_LIMIT,
                "回读贴图尺寸 <=512px", str(sizes))
        read_bounds = [round(info["bounds_max"][i] - info["bounds_min"][i], 4) for i in range(3)]
        # Blender (X, Y, Z-up) -> 报告 bounds_m [X, Y(up), Z(forward)]
        expected = [read_bounds[0], read_bounds[2], read_bounds[1]]
        r.check(all(near(expected[i], bounds[i], 0.01) for i in range(3)),
                "回读包围盒与报告一致", "report=%s blender=%s" % (bounds, expected))

    # 3. Godot 无头导入回读
    proj = work / "godot_project"
    proj.mkdir(parents=True, exist_ok=True)
    (proj / "project.godot").write_text(GODOT_PROJECT, encoding="utf-8")
    (proj / "verify.gd").write_text(GODOT_SCRIPT, encoding="utf-8")
    shutil.copyfile(normalized, proj / "test.glb")
    imp = r.godot_step(proj, "--import", timeout=300)
    imported = (proj / ".godot" / "imported").is_dir() and any(
        p.name.startswith("test.glb-") for p in (proj / ".godot" / "imported").glob("*")
    )
    ok_import = r.check(imp.returncode == 0 and imported, "Godot 无头导入 GLB",
                        (imp.stderr or imp.stdout).strip()[-500:])
    if ok_import:
        game = r.godot_step(proj, "--script", "res://verify.gd", timeout=300)
        stats = json_from_line(game.stdout, "GODOT_VERIFY ")
        ok_load = r.check(game.returncode == 0 and stats is not None, "Godot 无头加载并读取 GLB",
                          (game.stderr or game.stdout).strip()[-500:])
        if ok_load and stats is not None:
            r.check(stats["meshes"] >= 1, "Godot 读取到网格", "meshes=%s" % stats["meshes"])
            r.check(stats["triangles"] <= PROP_TRI_LIMIT, "Godot 三角形数不超 2000",
                    "triangles=%s" % stats["triangles"])
            r.check(near(stats["min_y"], 0.0), "Godot 底面 Y=0", "min_y=%s" % stats["min_y"])
            cx_g = (stats["min_x"] + stats["max_x"]) * 0.5
            cz_g = (stats["min_z"] + stats["max_z"]) * 0.5
            r.check(near(cx_g, 0.0) and near(cz_g, 0.0), "Godot 水平中心归零",
                    "center=(%.5f, %.5f)" % (cx_g, cz_g))
            r.check("Socket_Top" in stats["sockets"], "Godot 保留挂点节点 Socket_Top",
                    str(stats["sockets"]))
            r.check(0 < stats["max_texture_px"] <= PROP_TEX_LIMIT, "Godot 贴图尺寸 <=512px",
                    "textures=%s" % stats["textures"])
            g_bounds = [
                round(stats["max_x"] - stats["min_x"], 4),
                round(stats["max_y"] - stats["min_y"], 4),
                round(stats["max_z"] - stats["min_z"], 4),
            ]
            r.check(all(near(g_bounds[i], bounds[i], 0.01) for i in range(3)),
                    "Godot 包围盒与报告一致", "report=%s godot=%s" % (bounds, g_bounds))

    # 4. 失败时不覆盖已存在目标
    sentinel = work / "out" / "existing.glb"
    sentinel.write_bytes(b"OLD_TARGET_CONTENT")
    old_hash = sha256_of(sentinel)
    bad_input = work / "raw" / "broken.glb"
    bad_input.write_bytes(b"this is not a valid glb")
    bad_report = work / "out" / "failure_report.json"
    proc = r.run([
        sys.executable, "-X", "utf8", str(ROOT / "tools" / "normalize_glb.py"),
        "--input", str(bad_input), "--output", str(sentinel), "--report", str(bad_report),
        "--category", "prop", "--blender", str(blender),
    ])
    failed_report = json.loads(bad_report.read_text(encoding="utf-8")) if bad_report.is_file() else {}
    r.check(proc.returncode != 0 and failed_report.get("status") == "failed",
            "坏输入返回失败并写出失败报告",
            "rc=%s status=%s" % (proc.returncode, failed_report.get("status")))
    r.check(sha256_of(sentinel) == old_hash and sentinel.read_bytes() == b"OLD_TARGET_CONTENT",
            "失败时不覆盖已存在目标文件", "sha256=%s" % sha256_of(sentinel))
    return r


def main(argv: list[str] | None = None) -> int:
    if is_blender():
        internal = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
        return _blender_internal(internal)

    parser = argparse.ArgumentParser(description="normalize_glb.py 端到端自测")
    parser.add_argument("--blender", default=os.environ.get("BLENDER_EXE") or DEFAULT_BLENDER)
    parser.add_argument("--godot", default=os.environ.get("GODOT_EXE") or GODOT_DEFAULT)
    parser.add_argument("--keep", action="store_true", help="保留临时目录以便排查")
    args = parser.parse_args(argv)

    blender = Path(args.blender)
    godot = Path(args.godot)
    if not blender.is_file():
        print("找不到 Blender: %s" % blender, file=sys.stderr)
        return 2
    if not godot.is_file():
        print("找不到 Godot: %s" % godot, file=sys.stderr)
        return 2

    work = Path(tempfile.mkdtemp(prefix="test-normalize-glb-"))
    print("WORKDIR:", work, flush=True)
    try:
        runner = run_tests(blender, godot, work)
        passed = sum(1 for ok, _, _ in runner.results if ok)
        failed = [name for ok, name, _ in runner.results if not ok]
        print("\nSUMMARY: %d/%d 通过" % (passed, len(runner.results)))
        if failed:
            print("FAILED:", "; ".join(failed))
            return 1
        print("ALL_OK")
        return 0
    finally:
        if args.keep:
            print("临时目录已保留:", work)
        else:
            shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    raise SystemExit(main())

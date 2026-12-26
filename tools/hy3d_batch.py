"""Hunyuan3D-2.1 批量网格生成 → 贴图 → 规范化 → 清单更新。

按 ``index.json`` 逐项处理，默认使用仓库内推理环境与本地 HF 缓存，全程离线：
    python -X utf8 tools/hy3d_batch.py --input game/builds/art-work/menu_items/index.json \
        --output-dir game/art/generated/menu_items --category props --manifest

本脚本需由 ``local_ai/Hunyuan3D-2.1/.venv/Scripts/python.exe`` 执行（内含 torch /
diffusers / trimesh / PIL）。流程（每件独立，失败不中断后续）：
1. 在 RTX 3090 上分段执行 Hunyuan3DDiTFlowMatchingPipeline 生成原始网格（raw/*.glb）；
2. 贴图阶段探测 PaintPBR 的 CUDA 光栅化扩展；可用时走 PBR 贴图，
   否则自动调用 ``tools/project_card_texture.py``（Blender 5.2 无头）投影烘焙 512px 暖绘本风贴图；
3. 调用 ``tools/normalize_glb.py`` 完成米制缩放、底面归零、减面与质检；
4. 可选把成功项原子写入 ``game/art/manifest.json``。

支持 ``--resume`` 断点续跑、``--limit``、``--category`` 与每件后的
``torch.cuda.empty_cache()``；``--dry-run`` 用系统 Python 即可运行，只做离线预检，
不加载模型、不写产物。
"""
from __future__ import annotations

import argparse
import gc
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import traceback

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_INDEX = ROOT / "game/builds/art-work/menu_items/index.json"
DEFAULT_OUTPUT_DIR = ROOT / "game/art/generated/menu_items"
DEFAULT_MANIFEST = ROOT / "game/art/manifest.json"
DEFAULT_VENV_PY = ROOT / "local_ai/Hunyuan3D-2.1/.venv/Scripts/python.exe"
DEFAULT_HF_CACHE = ROOT / "local_ai/cache/hf"
DEFAULT_HUNYUAN_ROOT = ROOT / "local_ai/Hunyuan3D-2.1"
DEFAULT_BLENDER = r"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe"
DEFAULT_BLENDER_EXE = os.environ.get("BLENDER_EXE") or DEFAULT_BLENDER
REPO_REL = ROOT.resolve()
STATE_FILE = "batch_state.json"
MANIFEST_CATEGORIES = (
    "characters", "outfits", "props", "buildings", "creatures", "materials", "textures"
)


def rel_to_repo(path: Path) -> str:
    try:
        return path.resolve().relative_to(REPO_REL).as_posix()
    except ValueError:
        return path.resolve().as_posix()


def atomic_write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(
        mode="w", encoding="utf-8", dir=str(path.parent), prefix=".tmp-", suffix=".json", delete=False
    ) as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")
        tmp = Path(f.name)
    os.replace(tmp, path)


def read_json(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def load_index(path: Path) -> list[dict]:
    data = read_json(path)
    if isinstance(data, dict) and isinstance(data.get("items"), list):
        return data["items"]
    if isinstance(data, list):
        return data
    raise ValueError("index.json 需为带 items 数组的对象或数组: %s" % path)


# ---------------------------------------------------------------------------
# 环境预检与诊断
# ---------------------------------------------------------------------------

def find_snapshot(hf_cache: Path, repo_id: str = "tencent/Hunyuan3D-2.1") -> Path | None:
    folder = hf_cache / "hub" / ("models--" + repo_id.replace("/", "--")) / "snapshots"
    if not folder.is_dir():
        return None
    candidates = sorted((p for p in folder.iterdir() if p.is_dir()), key=lambda p: p.stat().st_mtime, reverse=True)
    return candidates[0] if candidates else None


def check_shape_weights(snapshot: Path | None, subfolder: str, variant: str, use_safetensors: bool) -> dict:
    ext = "safetensors" if use_safetensors else "ckpt"
    name = "model.%s.%s" % (variant, ext) if variant else "model.%s" % ext
    config = snapshot / subfolder / "config.yaml" if snapshot else None
    ckpt = snapshot / subfolder / name if snapshot else None
    incomplete = []
    if snapshot:
        blobs = snapshot.parents[1] / "blobs"
        if blobs.is_dir():
            incomplete = [p.name for p in blobs.glob("*.incomplete")]
    return {
        "snapshot": str(snapshot) if snapshot else None,
        "config": str(config) if config and config.is_file() else None,
        "ckpt": str(ckpt) if ckpt and ckpt.is_file() else None,
        "ckpt_name": name,
        "incomplete_blobs": len(incomplete),
        "ready": bool(config and config.is_file() and ckpt and ckpt.is_file()),
    }


def probe_paintpbr(venv_python: Path, hunyuan_root: Path, hf_cache: Path) -> dict:
    """在不加载大模型的前提下探测 PaintPBR CUDA 扩展与权重可用性。"""
    info: dict = {
        "available": False,
        "reason": "",
        "mesh_inpaint_processor": False,
        "custom_rasterizer": False,
        "paintpbr_weights": False,
    }
    if not venv_python.is_file():
        info["reason"] = "找不到推理 Python: %s" % venv_python
        return info
    code = r"""
import importlib.util, json, sys
paint_root = sys.argv[1]
sys.path.insert(0, paint_root)
sys.path.insert(0, paint_root + '/DifferentiableRenderer')
sys.path.insert(0, paint_root + '/custom_rasterizer')
mods = {}
for name in ("mesh_inpaint_processor", "custom_rasterizer", "torch"):
    try:
        spec = importlib.util.find_spec(name)
        mods[name] = bool(spec)
    except Exception:
        mods[name] = False
try:
    import importlib
    importlib.import_module('mesh_inpaint_processor')
    importlib.import_module('custom_rasterizer')
    mods["extensions_importable"] = True
except Exception as exc:
    mods["extensions_importable"] = False
    mods["extension_error"] = str(exc)
try:
    import torch
    mods["cuda_available"] = bool(torch.cuda.is_available())
except Exception:
    mods["cuda_available"] = False
print(json.dumps(mods))
"""
    try:
        proc = subprocess.run(
            [str(venv_python), "-c", code, str(hunyuan_root / "hy3dpaint")],
            capture_output=True, text=True, encoding="utf-8", errors="replace",
            env={**os.environ, "HF_HUB_OFFLINE": "1", "TRANSFORMERS_OFFLINE": "1"},
        )
        line = next((ln for ln in proc.stdout.splitlines() if ln.startswith("{")), "")
        mods = json.loads(line) if line else {}
        info["mesh_inpaint_processor"] = bool(mods.get("mesh_inpaint_processor"))
        info["custom_rasterizer"] = bool(mods.get("custom_rasterizer"))
        info["extensions_importable"] = bool(mods.get("extensions_importable"))
        info["extension_error"] = mods.get("extension_error", "")
        info["cuda_available"] = bool(mods.get("cuda_available"))
    except Exception as exc:
        info["reason"] = "扩展探测失败: %s" % exc
    snap = find_snapshot(hf_cache)
    paint_dir = snap / "hunyuan3d-paintpbr-v2-1" if snap else None
    info["paintpbr_weights"] = bool(
        paint_dir and (paint_dir / "unet" / "diffusion_pytorch_model.bin").is_file()
    )
    info["realesrgan_ckpt"] = (hunyuan_root / "hy3dpaint/ckpt/RealESRGAN_x4plus.pth").is_file()
    if not info["mesh_inpaint_processor"] or not info["custom_rasterizer"] or not info["extensions_importable"]:
        info["reason"] = "缺少 mesh_inpaint_processor / custom_rasterizer CUDA 光栅化扩展，使用 Blender 回退"
    elif not info["cuda_available"]:
        info["reason"] = "当前环境无 CUDA，使用 Blender 回退"
    elif not info["paintpbr_weights"] or not info["realesrgan_ckpt"]:
        info["reason"] = "PaintPBR 权重不完整，使用 Blender 回退"
    elif not (hunyuan_root / "hy3dpaint/cfgs/hunyuan-paint-pbr.yaml").is_file():
        info["reason"] = "PaintPBR 多视图配置缺失，使用 Blender 回退"
    else:
        info["available"] = True
        info["reason"] = "PaintPBR 扩展与权重齐备"
    return info


def resolve_reference(item: dict, index_dir: Path) -> Path | None:
    raw = item.get("path") or item.get("file")
    if not raw:
        return None
    p = Path(raw)
    candidates = [p if p.is_absolute() else ROOT / p, index_dir / p]
    for c in candidates:
        if c.is_file():
            return c
    return candidates[0]


def preflight(args: argparse.Namespace, items: list[dict], index_dir: Path) -> tuple[dict, list[str]]:
    problems: list[str] = []
    snap = find_snapshot(Path(args.hf_cache))
    shape = check_shape_weights(snap, args.subfolder, args.variant, args.use_safetensors)
    venv_py = Path(args.venv_python)
    blender = Path(args.blender)
    paint = probe_paintpbr(venv_py, Path(args.hunyuan_root), Path(args.hf_cache))
    if not venv_py.is_file():
        problems.append("找不到推理 Python: %s" % venv_py)
    if not (Path(args.hunyuan_root) / "hy3dshape").is_dir():
        problems.append("找不到 Hunyuan3D-2.1 源码: %s" % args.hunyuan_root)
    needs_shape = any(
        not (item_output_paths(item, Path(args.output_dir).resolve())[0]).is_file() or args.force_raw
        for item in items
    )
    if needs_shape and not shape["ready"]:
        problems.append(
            "Shape 权重缺失: %s/%s（快照 %s，未完成 blob %d 个）"
            % (args.subfolder, shape["ckpt_name"], shape["snapshot"], shape["incomplete_blobs"])
        )
    if not blender.is_file():
        problems.append("找不到 Blender 5.2: %s" % blender)
    if not (ROOT / "tools/project_card_texture.py").is_file():
        problems.append("找不到 tools/project_card_texture.py")
    if not (ROOT / "tools/normalize_glb.py").is_file():
        problems.append("找不到 tools/normalize_glb.py")

    missing_refs = []
    for item in items:
        ref = resolve_reference(item, index_dir)
        if ref is None or not ref.is_file():
            missing_refs.append(str(item.get("path") or item.get("file")))
    if missing_refs:
        problems.append("参考图缺失 %d 项，例如 %s" % (len(missing_refs), ", ".join(missing_refs[:3])))
    return {
        "python": sys.executable,
        "venv_python": str(venv_py),
        "blender": str(blender),
        "hf_cache": str(Path(args.hf_cache)),
        "hunyuan_root": str(Path(args.hunyuan_root)),
        "snapshot": shape["snapshot"],
        "shape_weights": shape,
        "paintpbr": paint,
        "texture_backend": "paintpbr" if paint["available"] else "blender_card_texture",
        "item_count": len(items),
        "missing_references": len(missing_refs),
    }, problems


# ---------------------------------------------------------------------------
# 单件执行
# ---------------------------------------------------------------------------

def item_output_paths(item: dict, out_dir: Path) -> tuple[Path, Path, Path, Path]:
    stem = str(item.get("id") or ("item_%03d" % int(item.get("index", 0)))).replace("/", "_").replace("\\", "_")
    raw = out_dir / "raw" / (stem + ".glb")
    textured = out_dir / "textured" / (stem + ".glb")
    final = out_dir / "final" / (stem + ".glb")
    report = out_dir / "reports" / (stem + ".json")
    return raw, textured, final, report


def prepare_model_root(snapshot: Path | None, args: argparse.Namespace) -> Path:
    """把 HF 快照映射成 smart_load_model 期望的 <HY3DGEN_MODELS>/<repo_id>/<subfolder> 布局。"""
    hf_cache = Path(args.hf_cache).resolve()
    structured = hf_cache / "hub" / args.repo_id
    if snapshot and (snapshot / args.subfolder / "config.yaml").is_file():
        for sub in snapshot.iterdir():
            dst = structured / sub.name
            if dst.exists() or dst.is_symlink():
                continue
            try:
                dst.symlink_to(sub.resolve(), target_is_directory=sub.is_dir())
            except OSError:
                pass
        if (structured / args.subfolder / "config.yaml").is_file():
            return hf_cache / "hub"
    # 缓存不可写或布局不匹配时，在临时目录建立指向快照的链接（不复制权重）
    import shutil
    fallback = Path(tempfile.gettempdir()) / "hy3d_batch_model_cache"
    target = fallback / Path(*args.repo_id.split("/")) / args.subfolder
    if target.exists():
        shutil.rmtree(target, ignore_errors=True)
    target.mkdir(parents=True, exist_ok=True)
    src_dir = snapshot if snapshot else Path(args.hunyuan_root).resolve()
    src_dir = src_dir / args.subfolder if (src_dir / args.subfolder).is_dir() else src_dir
    for sub in src_dir.iterdir():
        dst = target / sub.name
        if dst.exists() or dst.is_symlink():
            continue
        try:
            dst.symlink_to(sub.resolve(), target_is_directory=sub.is_dir())
        except OSError:
            if sub.is_dir():
                shutil.copytree(sub, dst)
            else:
                shutil.copy2(sub, dst)
    return fallback


def load_shape_pipeline(snapshot: Path | None, args: argparse.Namespace):
    """在推理 venv 中加载 Hunyuan3DDiTFlowMatchingPipeline（仅调用一次）。"""
    import torch
    from PIL import Image

    hunyuan_root = Path(args.hunyuan_root)
    sys.path.insert(0, str(hunyuan_root / "hy3dshape"))
    sys.path.insert(0, str(hunyuan_root / "hy3dpaint"))
    hf_cache = Path(args.hf_cache).resolve()
    os.environ["HF_HOME"] = str(hf_cache)
    os.environ["HF_HUB_CACHE"] = str(hf_cache / "hub")
    os.environ["HF_HUB_OFFLINE"] = "1"
    os.environ["TRANSFORMERS_OFFLINE"] = "1"
    os.environ["HF_DATASETS_OFFLINE"] = "1"
    os.environ["HY3DGEN_MODELS"] = str(prepare_model_root(snapshot, args))

    try:
        from torchvision_fix import apply_fix
        apply_fix()
    except Exception:
        pass

    from hy3dshape.pipelines import Hunyuan3DDiTFlowMatchingPipeline
    pipe = Hunyuan3DDiTFlowMatchingPipeline.from_pretrained(
        args.repo_id,
        device=args.device,
        dtype=torch.float16,
        variant=args.variant,
        subfolder=args.subfolder,
        use_safetensors=args.use_safetensors,
    )
    if args.enable_model_cpu_offload and hasattr(pipe, "enable_model_cpu_offload"):
        pipe.enable_model_cpu_offload()
    return pipe, torch, Image


def prepare_reference_image(ref: Path, Image, use_rembg: bool):
    """白底插画裁成 RGBA 并抠除白底，供 Hunyuan3D 条件编码使用。"""
    import numpy as np

    image = Image.open(ref).convert("RGBA")
    arr = np.asarray(image, dtype=np.uint8)
    rgb = arr[:, :, :3].astype(np.int16)
    white_dist = np.max(255 - rgb, axis=2)
    alpha = np.where(white_dist > 18, 255, np.clip(white_dist * 14, 0, 255)).astype(np.uint8)
    arr[:, :, 3] = np.minimum(arr[:, :, 3], alpha)
    ys, xs = np.nonzero(arr[:, :, 3] > 8)
    if len(xs):
        x0, x1 = max(0, int(xs.min()) - 8), min(arr.shape[1], int(xs.max()) + 9)
        y0, y1 = max(0, int(ys.min()) - 8), min(arr.shape[0], int(ys.max()) + 9)
        arr = arr[y0:y1, x0:x1]
    image = Image.fromarray(arr, mode="RGBA")
    if use_rembg:
        try:
            from hy3dshape.rembg import BackgroundRemover
            image = BackgroundRemover()(image)
        except Exception as exc:
            print("  rembg 不可用，沿用白底抠图: %s" % exc, file=sys.stderr)
    return image


def item_seed(item: dict, base: int) -> int:
    """同一 item 跨批次运行保持固定种子，便于续跑与复现。"""
    import hashlib
    key = str(item.get("id") or item.get("index", 0)).encode("utf-8")
    return int.from_bytes(hashlib.sha256(key).digest()[:4], "big") % 100000


def generate_raw_mesh(pipe, torch, Image, ref: Path, raw: Path, args, item: dict) -> None:
    if not raw.is_file() or args.force_raw:
        image = prepare_reference_image(ref, Image, args.use_rembg)
        gen = torch.Generator(device=args.device).manual_seed(args.seed + int(item_seed(item, args.seed)))
        meshes = pipe(
            image=image,
            num_inference_steps=args.steps,
            guidance_scale=args.guidance_scale,
            octree_resolution=args.octree_resolution,
            output_type="trimesh",
            generator=gen,
            enable_pbar=False,
        )
        first = meshes[0] if isinstance(meshes, (list, tuple)) else meshes
        while isinstance(first, (list, tuple)) and first:
            first = first[0]
        mesh = first
        if mesh is None or not hasattr(mesh, "export"):
            raise RuntimeError("Hunyuan3D 未返回可导出的网格对象: %r" % type(first))
        raw.parent.mkdir(parents=True, exist_ok=True)
        tmp_glb = raw.with_suffix(".tmp.glb")
        mesh.export(str(tmp_glb))
        os.replace(tmp_glb, raw)
    torch.cuda.empty_cache()
    gc.collect()


def run_shape_worker(args: argparse.Namespace, jobs: list[dict]) -> dict:
    """把待生成项交给推理 venv 子进程，一次加载 Shape 模型、逐件分段推理并释放显存。"""
    tmp_dir = Path(tempfile.mkdtemp(prefix="hy3d_shape_"))
    job_path = tmp_dir / "shape_job.json"
    res_path = tmp_dir / "shape_result.json"
    payload = {
        "items": jobs,
        "args": {
            "hunyuan_root": str(Path(args.hunyuan_root).resolve()),
            "hf_cache": str(Path(args.hf_cache).resolve()),
            "repo_id": args.repo_id,
            "subfolder": args.subfolder,
            "variant": args.variant,
            "use_safetensors": bool(args.use_safetensors),
            "device": args.device,
            "enable_model_cpu_offload": bool(args.enable_model_cpu_offload),
            "steps": args.steps,
            "guidance_scale": args.guidance_scale,
            "octree_resolution": args.octree_resolution,
            "seed": args.seed,
            "force_raw": bool(args.force_raw),
            "use_rembg": bool(args.use_rembg),
        },
    }
    atomic_write_json(job_path, payload)
    env = {
        **os.environ,
        "HF_HUB_OFFLINE": "1",
        "TRANSFORMERS_OFFLINE": "1",
        "HF_DATASETS_OFFLINE": "1",
        "HF_HOME": str(Path(args.hf_cache).resolve()),
    }
    proc = subprocess.run(
        [str(args.venv_python), "-X", "utf8", str(Path(__file__).resolve()), "--worker", str(job_path)],
        capture_output=True, text=True, encoding="utf-8", errors="replace",
        cwd=str(ROOT), env=env,
    )
    result = read_json(res_path) if res_path.is_file() else {"items": {}}
    result["returncode"] = proc.returncode
    result["stderr_tail"] = proc.stderr.strip()[-1500:]
    result["stdout_tail"] = proc.stdout.strip()[-1500:]
    import shutil
    shutil.rmtree(tmp_dir, ignore_errors=True)
    return result


def shape_worker_main(job_path: Path) -> int:
    """推理 venv 内的 worker 入口：逐件生成 raw/*.glb，并实时写回状态。"""
    job = read_json(job_path)
    args = argparse.Namespace(**job["args"])
    res_path = job_path.with_name("shape_result.json")
    result: dict = {"items": {}}
    atomic_write_json(res_path, result)
    snapshot = find_snapshot(Path(args.hf_cache), args.repo_id)
    try:
        pipe, torch, Image = load_shape_pipeline(snapshot, args)
    except Exception as exc:
        result["fatal"] = str(exc)
        result["traceback"] = traceback.format_exc(limit=8)
        atomic_write_json(res_path, result)
        print("Shape 模型加载失败: %s" % exc, file=sys.stderr)
        return 1
    failed = 0
    for entry in job.get("items", []):
        key = str(entry["id"])
        ref = Path(entry["ref"])
        raw = Path(entry["raw"])
        try:
            print("[shape] %s 生成中..." % key, flush=True)
            generate_raw_mesh(pipe, torch, Image, ref, raw, args, entry)
            result["items"][key] = {"status": "ok", "raw": str(raw)}
            print("[shape] %s 完成: %s" % (key, raw), flush=True)
        except Exception as exc:
            failed += 1
            result["items"][key] = {
                "status": "failed",
                "error": str(exc),
                "traceback": traceback.format_exc(limit=6),
            }
            print("[shape] %s 失败: %s" % (key, exc), file=sys.stderr, flush=True)
        atomic_write_json(res_path, result)
        try:
            torch.cuda.empty_cache()
        except Exception:
            pass
        gc.collect()
    return 1 if failed else 0


def texture_mesh(args: argparse.Namespace, raw: Path, textured: Path, ref: Path, report: dict) -> Path:
    """贴图阶段：优先 PaintPBR，扩展不可用时自动走 Blender 卡片投影烘焙。"""
    if textured.is_file():
        report["texture_backend_used"] = "cached"
        return textured
    if args.paint_backend == "paintpbr":
        try:
            paint_glb = run_paintpbr(args, raw, textured, ref)
            if paint_glb.is_file():
                report["texture_backend_used"] = "paintpbr"
                return paint_glb
        except Exception as exc:
            report["warnings"].append("PaintPBR 失败，回退 Blender: %s" % exc)
    cmd = [
        sys.executable, "-X", "utf8", str(ROOT / "tools/project_card_texture.py"),
        "--input", str(raw),
        "--reference", str(ref),
        "--output", str(textured),
        "--report", str(textured.with_suffix(".texture.json")),
        "--size", str(args.texture_size),
        "--blender", str(args.blender),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if proc.returncode != 0 or not textured.is_file():
        raise RuntimeError("Blender 贴图失败: %s" % (proc.stderr.strip() or proc.stdout.strip()))
    report["texture_backend_used"] = "blender_card_texture"
    return textured


def run_paintpbr(args: argparse.Namespace, raw: Path, textured: Path, ref: Path) -> Path:
    """在推理 venv 内调用官方 Hunyuan3DPaintPipeline（需 CUDA 扩展与完整权重）。"""
    code = r"""
import os, sys
root = sys.argv[1]
sys.path.insert(0, os.path.join(root, 'hy3dshape'))
sys.path.insert(0, os.path.join(root, 'hy3dpaint'))
os.environ['HF_HUB_OFFLINE'] = '1'
os.environ['TRANSFORMERS_OFFLINE'] = '1'
os.environ['HF_HOME'] = sys.argv[6]
os.environ['HY3DGEN_MODELS'] = sys.argv[7]
from textureGenPipeline import Hunyuan3DPaintPipeline, Hunyuan3DPaintConfig
conf = Hunyuan3DPaintConfig(6, int(sys.argv[5]))
conf.realesrgan_ckpt_path = os.path.join(root, 'hy3dpaint/ckpt/RealESRGAN_x4plus.pth')
conf.multiview_cfg_path = 'hy3dpaint/cfgs/hunyuan-paint-pbr.yaml'
conf.multiview_pretrained_path = 'tencent/Hunyuan3D-2.1'
conf.custom_pipeline = 'hy3dpaint/hunyuanpaintpbr'
paint = Hunyuan3DPaintPipeline(conf)
paint(mesh_path=sys.argv[2], image_path=sys.argv[3], output_mesh_path=sys.argv[4], save_glb=False)
"""
    obj_out = textured.with_suffix(".paint.obj")
    hf_cache = Path(args.hf_cache).resolve()
    model_root = prepare_model_root(find_snapshot(hf_cache), args)
    proc = subprocess.run(
        [
            str(args.venv_python), "-c", code,
            str(args.hunyuan_root), str(raw), str(ref), str(obj_out), str(args.texture_size),
            str(hf_cache), str(model_root),
        ],
        capture_output=True, text=True, encoding="utf-8", errors="replace",
        cwd=str(args.hunyuan_root),
        env={**os.environ, "HF_HUB_OFFLINE": "1", "TRANSFORMERS_OFFLINE": "1"},
    )
    if proc.returncode != 0 or not obj_out.is_file():
        raise RuntimeError(proc.stderr.strip() or proc.stdout.strip() or "PaintPBR 未产出 OBJ")
    convert_code = r"""
import bpy, sys
argv = sys.argv[sys.argv.index('--') + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.wm.obj_import(filepath=argv[0], forward_axis='Z', up_axis='Y', validate_meshes=True)
bpy.ops.export_scene.gltf(filepath=argv[1], export_format='GLB', export_yup=True,
                          export_texcoords=True, export_normals=True, export_materials='EXPORT',
                          export_image_format='AUTO')
"""
    proc = subprocess.run(
        [str(args.blender), "--background", "--factory-startup", "--python-exit-code", "1",
         "--python-expr", convert_code, "--", str(obj_out), str(textured)],
        capture_output=True, text=True, encoding="utf-8", errors="replace",
    )
    if proc.returncode != 0 or not textured.is_file():
        raise RuntimeError("PaintPBR OBJ 转 GLB 失败: %s" % proc.stderr.strip())
    return textured


def normalize_mesh(args: argparse.Namespace, textured: Path, final: Path) -> dict:
    cmd = [
        sys.executable, "-X", "utf8", str(ROOT / "tools/normalize_glb.py"),
        "--input", str(textured),
        "--output", str(final),
        "--report", str(final.with_suffix(".normalize.json")),
        "--category", args.category,
        "--blender", str(args.blender),
    ]
    if args.max_px is not None:
        cmd.extend(["--max-px", str(args.max_px)])
    proc = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if proc.returncode != 0 or not final.is_file():
        raise RuntimeError("normalize_glb 失败: %s" % (proc.stderr.strip() or proc.stdout.strip()))
    norm = read_json(final.with_suffix(".normalize.json"))
    if norm.get("status") != "ok":
        raise RuntimeError("normalize_glb 报告异常: %s" % norm.get("errors"))
    return norm


def category_for_manifest(category: str) -> str:
    key = (category or "").strip().lower()
    if key in MANIFEST_CATEGORIES:
        return key
    if key.endswith("s") and key[:-1] in MANIFEST_CATEGORIES:
        return key[:-1]
    return "props"


def build_manifest_entry(item: dict, final: Path, norm: dict, backend: str, category: str) -> dict:
    return {
        "id": str(item.get("id") or final.stem),
        "category": category_for_manifest(category),
        "source": str(item.get("path") or item.get("file") or ""),
        "generator": "Hunyuan3D-2.1 + %s + tools/normalize_glb.py" % backend,
        "glb_path": rel_to_repo(final),
        "sha256": norm.get("sha256", ""),
        "triangles": int(norm.get("checks", {}).get("triangles", 0)),
        "texture_max_px": int(norm.get("checks", {}).get("texture_max_px", 0)),
        "bounds_m": norm.get("checks", {}).get("bounds_m", []),
        "sockets": norm.get("checks", {}).get("sockets", []),
        "status": "normalized",
    }


def update_manifest(manifest_path: Path, entries: list[dict]) -> int:
    if manifest_path.is_file():
        data = read_json(manifest_path)
    else:
        data = {
            "schema_version": 1,
            "categories": list(MANIFEST_CATEGORIES),
            "items": [],
            "notes": {"fields": {}},
        }
    items = data.setdefault("items", [])
    by_id = {str(it.get("id")): idx for idx, it in enumerate(items)}
    updated = 0
    for entry in entries:
        idx = by_id.get(entry["id"])
        if idx is None:
            items.append(entry)
            by_id[entry["id"]] = len(items) - 1
        else:
            items[idx] = entry
        updated += 1
    atomic_write_json(manifest_path, data)
    return updated


# ---------------------------------------------------------------------------
# 主流程
# ---------------------------------------------------------------------------

def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Hunyuan3D-2.1 批量生成 → 贴图 → 规范化 → 清单更新（离线预检 + 断点续跑）"
    )
    parser.add_argument("--input", default=str(DEFAULT_INDEX), help="输入 index.json")
    parser.add_argument("--output-dir", default=str(DEFAULT_OUTPUT_DIR), help="产物根目录")
    parser.add_argument("--category", default="props", help="资产类别（决定 normalize_glb 预算）")
    parser.add_argument("--limit", type=int, default=0, help="只处理前 N 项（0 表示全部）")
    parser.add_argument("--resume", action="store_true", help="跳过已成功项，从断点继续")
    parser.add_argument("--dry-run", action="store_true", help="只做离线预检，不加载模型、不写产物")
    parser.add_argument("--manifest", action="store_true", help="成功后更新 game/art/manifest.json")
    parser.add_argument("--manifest-path", default=str(DEFAULT_MANIFEST), help="清单路径")
    parser.add_argument("--venv-python", default=str(DEFAULT_VENV_PY), help="推理 venv 的 Python")
    parser.add_argument("--hf-cache", default=str(DEFAULT_HF_CACHE), help="本地 HF 缓存目录")
    parser.add_argument("--hunyuan-root", default=str(DEFAULT_HUNYUAN_ROOT), help="Hunyuan3D-2.1 源码目录")
    parser.add_argument("--blender", default=DEFAULT_BLENDER_EXE, help="Blender 5.2 可执行文件")
    parser.add_argument("--repo-id", default="tencent/Hunyuan3D-2.1", help="模型仓库 ID")
    parser.add_argument("--subfolder", default="hunyuan3d-dit-v2-1", help="Shape 权重子目录")
    parser.add_argument("--variant", default="fp16", help="权重变体")
    parser.add_argument("--use-safetensors", action="store_true", help="加载 safetensors 权重")
    parser.add_argument("--device", default="cuda", help="推理设备（RTX 3090 默认 cuda）")
    parser.add_argument("--enable-model-cpu-offload", action="store_true", help="启用分片 CPU offload")
    parser.add_argument("--steps", type=int, default=50, help="扩散采样步数")
    parser.add_argument("--guidance-scale", type=float, default=5.0, help="CFG 引导系数")
    parser.add_argument("--octree-resolution", type=int, default=384, help="八叉树体素分辨率")
    parser.add_argument("--seed", type=int, default=42, help="随机种子基数（逐项递增）")
    parser.add_argument("--texture-size", type=int, default=512, help="Blender 回退贴图边长")
    parser.add_argument("--max-px", type=int, default=None, help="覆盖 normalize_glb 贴图上限")
    parser.add_argument("--paint-backend", choices=("auto", "paintpbr", "blender"), default="auto",
                        help="贴图后端：auto 探测扩展后选择")
    parser.add_argument("--force-raw", action="store_true", help="即使 raw/*.glb 存在也重新生成")
    parser.add_argument("--use-rembg", action="store_true", help="尝试 rembg 精细抠图（需模型）")
    parser.add_argument("--worker", default=None, help=argparse.SUPPRESS)
    args = parser.parse_args(argv)

    if args.worker:
        return shape_worker_main(Path(args.worker))

    index_path = Path(args.input).resolve()
    out_dir = Path(args.output_dir).resolve()
    try:
        items = load_index(index_path)
    except Exception as exc:
        print("读取索引失败: %s" % exc, file=sys.stderr)
        return 2
    if args.limit > 0:
        items = items[:args.limit]
    pre, problems = preflight(args, items, index_path.parent)
    pre["category"] = args.category
    pre["resume"] = args.resume
    pre["limit"] = args.limit
    pre["dry_run"] = args.dry_run
    print(json.dumps({"preflight": pre, "problems": problems}, ensure_ascii=False, indent=2))
    if args.dry_run:
        return 0 if not problems else 1

    if problems:
        print("预检未通过，终止真实生成:", file=sys.stderr)
        for p in problems:
            print("  - %s" % p, file=sys.stderr)
        return 2

    out_dir.mkdir(parents=True, exist_ok=True)
    state_path = out_dir / STATE_FILE
    state = read_json(state_path) if state_path.is_file() else {"done": {}, "failed": {}}
    state.setdefault("done", {})
    state.setdefault("failed", {})

    paint_backend = "paintpbr" if pre["paintpbr"]["available"] else "blender"
    if args.paint_backend == "blender":
        paint_backend = "blender"
    elif args.paint_backend == "paintpbr" and not pre["paintpbr"]["available"]:
        print("指定 paintpbr 但扩展不可用，改用 Blender 回退", file=sys.stderr)
        paint_backend = "blender"
    args.paint_backend = paint_backend

    # 先筛出本轮要处理的项；已成功项按 --resume 跳过，其余决定是否需要启动 Shape worker。
    pending: list[tuple[int, dict, Path, Path, Path, Path, Path]] = []
    skipped = failed = 0
    for pos, item in enumerate(items):
        key = str(item.get("id") or item.get("index", pos))
        raw, textured, final, item_report = item_output_paths(item, out_dir)
        if args.resume and state["done"].get(key) and final.is_file():
            skipped += 1
            print("[%d/%d] %s 已成功，跳过（--resume）" % (pos + 1, len(items), key), flush=True)
            continue
        ref = resolve_reference(item, index_path.parent)
        if ref is None or not ref.is_file():
            rec: dict = {
                "id": key,
                "name": item.get("name"),
                "index": item.get("index", pos),
                "status": "failed",
                "started_at": time.strftime("%Y-%m-%dT%H:%M:%S"),
                "errors": ["参考图不存在: %s" % item.get("path")],
                "warnings": [],
            }
            state["failed"][key] = rec
            atomic_write_json(item_report, rec)
            failed += 1
            continue
        pending.append((pos, item, ref, raw, textured, final, item_report))

    shape_jobs = []
    for pos, item, ref, raw, textured, final, item_report in pending:
        if not raw.is_file() or args.force_raw:
            shape_jobs.append({
                "id": str(item.get("id") or item.get("index", pos)),
                "index": item.get("index", pos),
                "name": item.get("name"),
                "ref": str(ref),
                "raw": str(raw),
            })
    shape_result: dict = {"items": {}}
    if shape_jobs:
        print("启动推理 venv 生成 %d 件原始网格（RTX 3090 分段推理）..." % len(shape_jobs), flush=True)
        shape_result = run_shape_worker(args, shape_jobs)
        if shape_result.get("fatal"):
            print("Shape worker 加载失败: %s" % shape_result["fatal"], file=sys.stderr)
            if shape_result.get("stderr_tail"):
                print(shape_result["stderr_tail"], file=sys.stderr)

    batch_entries: list[dict] = []
    started = time.time()
    succeeded = 0
    for pos, item, ref, raw, textured, final, item_report in pending:
        key = str(item.get("id") or item.get("index", pos))
        rec = {
            "id": key,
            "name": item.get("name"),
            "index": item.get("index", pos),
            "status": "failed",
            "started_at": time.strftime("%Y-%m-%dT%H:%M:%S"),
            "errors": [],
            "warnings": [],
        }
        print("[%d/%d] %s 处理中（%s）" % (pos + 1, len(items), key, ref.name), flush=True)
        try:
            # 1. 原始网格：由推理 venv worker 生成，宿主只需核对产物
            shape_info = shape_result.get("items", {}).get(key, {})
            if shape_info.get("status") == "failed":
                rec["errors"].append("Shape 生成失败: %s" % shape_info.get("error"))
                if shape_info.get("traceback"):
                    rec["traceback"] = shape_info["traceback"]
            elif not raw.is_file():
                rec["errors"].append(
                    "缺少原始网格: %s%s" % (
                        rel_to_repo(raw),
                        ("；worker: %s" % shape_result.get("fatal")) if shape_result.get("fatal") else "",
                    )
                )
            else:
                print("  原始网格: %s" % rel_to_repo(raw), flush=True)
                # 2. 贴图（PaintPBR 或 Blender 无头回退）
                textured = texture_mesh(args, raw, textured, ref, rec)
                print("  贴图(%s): %s" % (rec.get("texture_backend_used"), rel_to_repo(textured)), flush=True)

                # 3. 规范化与质检
                norm = normalize_mesh(args, textured, final)
                rec["norm_report"] = rel_to_repo(final.with_suffix(".normalize.json"))
                rec["checks"] = norm.get("checks", {})
                rec["status"] = "ok"
                rec["finished_at"] = time.strftime("%Y-%m-%dT%H:%M:%S")
                rec["glb_path"] = rel_to_repo(final)
                state["done"][key] = {
                    "glb_path": rec["glb_path"],
                    "sha256": norm.get("sha256"),
                    "finished_at": rec["finished_at"],
                }
                state["failed"].pop(key, None)
                atomic_write_json(state_path, state)
                atomic_write_json(item_report, rec)
                batch_entries.append(build_manifest_entry(item, final, norm, rec["texture_backend_used"], args.category))
                succeeded += 1
                print("  完成: %s (triangles=%s)" % (
                    rel_to_repo(final), norm.get("checks", {}).get("triangles")
                ), flush=True)
        except Exception as exc:
            rec["errors"].append(str(exc))
            rec["traceback"] = traceback.format_exc(limit=6)
        if rec["status"] != "ok":
            failed += 1
            state["failed"][key] = rec
            atomic_write_json(state_path, state)
            atomic_write_json(item_report, rec)
            print("  失败: %s" % "; ".join(rec["errors"]), file=sys.stderr)

    if args.manifest and batch_entries:
        updated = update_manifest(Path(args.manifest_path).resolve(), batch_entries)
        print("清单已更新 %d 项: %s" % (updated, rel_to_repo(Path(args.manifest_path).resolve())))
    print("完成：成功 %d，失败 %d，跳过 %d，耗时 %.1fs" % (
        succeeded, failed, skipped, time.time() - started
    ))
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())

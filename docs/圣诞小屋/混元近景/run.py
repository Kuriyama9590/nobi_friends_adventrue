"""混元 2.1 静态近景批次。离线、单卡、原始高模，默认只检查输入。"""
import argparse
import gc
import hashlib
import json
import os
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent


def digest(path):
    result = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(4 * 1024 * 1024), b""):
            result.update(block)
    return result.hexdigest()


def read_jobs():
    from PIL import Image

    jobs = json.loads((ROOT / "index.json").read_text(encoding="utf-8"))["items"]
    if not jobs or len({job["id"] for job in jobs}) != len(jobs):
        raise ValueError("空队列或重复编号")
    for job in jobs:
        key = job["id"]
        if not re.fullmatch("[a-z0-9_]+", key) or job["path"] != f"refs/{key}.png":
            raise ValueError(key)
        ref = ROOT / job["path"]
        if digest(ref) != job["sha256"]:
            raise ValueError(f"图片校验失败 {key}")
        with Image.open(ref) as im:
            if min(im.size) < 1024 or im.format != "PNG":
                raise ValueError(f"图片规格异常 {key}")
            im.verify()
    return jobs


def model_files(weights):
    folder = weights / "hunyuan3d-dit-v2-1"
    ckpt = folder / "model.fp16.safetensors"
    if not ckpt.is_file():
        ckpt = folder / "model.fp16.ckpt"
    return ckpt, folder / "config.yaml"


def load_pipeline(src, weights):
    os.environ.update(HF_HUB_OFFLINE="1", TRANSFORMERS_OFFLINE="1")
    sys.path[:0] = [str(src / "hy3dshape"), str(src)]
    import torch
    if not torch.cuda.is_available():
        raise RuntimeError("当前 Python 环境无法使用 CUDA")
    if (src / "torchvision_fix.py").is_file():
        from torchvision_fix import apply_fix
        apply_fix()
    from hy3dshape.pipelines import Hunyuan3DDiTFlowMatchingPipeline
    safe = model_files(weights)[0].suffix == ".safetensors"
    pipe = Hunyuan3DDiTFlowMatchingPipeline.from_pretrained(
        str(weights), use_safetensors=safe, variant="fp16", device="cuda",
    )
    return pipe, torch


def condition_image(job):
    # 只在模型输入中去除外部背景和逐图标注的镂空区域，保留积雪和象牙色装饰。
    import cv2
    import numpy as np
    from PIL import Image
    with Image.open(ROOT / job["path"]) as im:
        pixels = np.array(im.convert("RGBA"))
    white = (pixels[:, :, :3].min(axis=2) >= 245).astype("uint8")
    padded = np.pad(white, 1, constant_values=1)
    cv2.floodFill(padded, None, (0, 0), 2)
    for x, y in job.get("gaps", []):
        if padded[y+1, x+1] != 1:
            raise ValueError(f"{job['id']} 镂空定位异常 {(x, y)}")
        cv2.floodFill(padded, None, (x+1, y+1), 2)
    pixels[padded[1:-1, 1:-1] == 2, 3] = 0
    ratio = (pixels[:, :, 3] > 0).mean()
    if not 0.12 < ratio < 0.92:
        raise ValueError(f"前景占比异常 {ratio:.1%}")
    return Image.fromarray(pixels)


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--src", type=Path, help="Hunyuan3D-2.1 源码根目录")
    cli.add_argument("--weights", type=Path, help="含 hunyuan3d-dit-v2-1 的本地权重目录")
    cli.add_argument("--out", type=Path, default=ROOT / "output")
    mode = cli.add_mutually_exclusive_group()
    mode.add_argument("--run", action="store_true", help="实际在本地推理")
    mode.add_argument("--prepare", type=Path, metavar="DIR",
                      help="将同一份模型输入和清单写到新目录，不加载模型或连接服务器")
    cli.add_argument("--ids", nargs="+", help="只处理指定编号")
    cli.add_argument("--seed", type=int, default=42)
    cli.add_argument("--resolution", type=int, choices=(384, 512, 640), default=512)
    args = cli.parse_args()
    jobs = read_jobs()
    if args.ids:
        unknown = set(args.ids) - {job["id"] for job in jobs}
        if unknown:
            cli.error(f"未知编号 {sorted(unknown)}")
        jobs = [job for job in jobs if job["id"] in args.ids]
    if args.prepare:
        if not args.ids or len(set(args.ids)) != len(args.ids):
            cli.error("--prepare 需要用 --ids 明确指定不重复的物件编号")
        by_id = {job["id"]: job for job in jobs}
        jobs = [by_id[key] for key in args.ids]
        args.prepare.mkdir(parents=True, exist_ok=False)
    records = []
    for job in jobs:
        condition = condition_image(job)
        print(job["id"], job["name"], condition.getbbox())
        if args.prepare:
            path = args.prepare / (job["id"] + ".png")
            condition.save(path)
            records.append(dict(id=job["id"], path=path.name, sha256=digest(path),
                                source_sha256=job["sha256"]))
    if args.prepare:
        manifest = args.prepare / "index.json"
        manifest.write_text(json.dumps({"items": records}, indent=2) + "\n", encoding="utf-8")
        print("本地清单", manifest)
    if not args.run:
        print(f"预检通过 {len(jobs)} 件，未加载模型")
        return 0
    if not args.src or not (args.src / "hy3dshape/hy3dshape/pipelines.py").is_file():
        cli.error("--src 需指向 2.1 源码根目录")
    src = args.src.resolve()
    weights = (args.weights or src / "weights/Hunyuan3D-2.1").resolve()
    try:
        ckpt, config = model_files(weights)
        settings = dict(resolution=args.resolution, seed=args.seed, steps=50, guidance=5.0,
                        config=digest(config), weights=digest(ckpt))
    except OSError as exc:
        cli.error(f"无法读取本地模型 {exc}")
    output = args.out.resolve() / f"r{args.resolution}_s{args.seed}"
    output.mkdir(parents=True, exist_ok=True)
    failed = 0
    pipe = None
    for job in jobs:
        key = job["id"]
        target = output / f"{key}.glb"
        receipt = output / f"{key}.json"
        expected = dict(id=key, source=job["sha256"], gaps=job.get("gaps", []), **settings)
        if target.exists():
            info = json.loads(receipt.read_text(encoding="utf-8")) if receipt.is_file() else {}
            if all(info.get(k) == v for k, v in expected.items()) and info.get("glb") == digest(target):
                print("已验证，跳过", key)
                continue
            raise RuntimeError(f"{key} 已有未匹配的结果，请指定另一 --out 目录")
        if pipe is None:
            try:
                pipe, torch = load_pipeline(src, weights)
            except Exception as exc:
                print(f"无法加载模型 {exc!r}", file=sys.stderr)
                return 1
        try:
            print("开始", key, flush=True)
            with torch.inference_mode():
                mesh = pipe(image=condition_image(job),
                            num_inference_steps=settings["steps"], guidance_scale=settings["guidance"],
                            octree_resolution=args.resolution, output_type="trimesh",
                            generator=torch.Generator(device="cuda").manual_seed(args.seed),
                            enable_pbar=False)
            while isinstance(mesh, (list, tuple)):
                mesh = mesh[0]
            if not len(mesh.faces) or not all(mesh.extents > 0):
                raise ValueError("空模型或退化网格")
            tmp = target.with_suffix(".tmp.glb")
            mesh.export(str(tmp))
            info = dict(**expected, glb=digest(tmp), faces=len(mesh.faces))
            tmp_receipt = receipt.with_suffix(".tmp.json")
            tmp_receipt.write_text(json.dumps(info, indent=2), encoding="utf-8")
            tmp_receipt.replace(receipt)
            tmp.replace(target)
            print("完成", key, info["faces"], flush=True)
        except Exception as exc:
            failed += 1
            print(f"{key} 失败 {exc!r}", file=sys.stderr)
        finally:
            gc.collect()
            torch.cuda.empty_cache()
    return int(failed > 0)


if __name__ == "__main__":
    raise SystemExit(main())

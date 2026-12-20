"""纯读 PNG 的诺比样角新旧头部厚度量尺。

对比 game/builds/verify/nobi/archive_03/{front,side}.png（旧）与
game/builds/verify/nobi/{front,side}.png（新），不写任何文件、不启动 Godot。
用法：python -B game/tests/nobi_profile.py
"""
from pathlib import Path
from statistics import mean, median

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
BASE = ROOT / "game/builds/verify/nobi"
SIDES = {"旧": BASE / "archive_03", "新": BASE}
VIEWS = ("front", "side")
# 耳朵与额头汇合处在 y≈216，下巴到 y≈440；取中间 21 条水平扫描线。
SCAN_ROWS = tuple(range(230, 431, 10))
DARK_LIMIT = 70  # 外黑轮廓：RGB 三通道最大值低于此阈值。


def outline_width(im, y):
    """返回第 y 行左右外黑轮廓之间的像素宽度（含两端）。"""
    w, h = im.size
    assert 0 <= y < h, y
    pix = im.load()
    xs = [x for x in range(w) if max(pix[x, y]) < DARK_LIMIT]
    assert xs, f"第 {y} 行找不到外黑轮廓"
    return xs[-1] - xs[0] + 1


def gold_eye_area(im):
    """与 tests/nobi_view.gd 的 eye_area 相同判据，只数侧面眼睛高度的金色像素。"""
    w, h = im.size
    pix = im.load()
    count = 0
    for y in range(int(h * .355), int(h * .58)):
        for x in range(int(w * .32), int(w * .68)):
            r, g, b = pix[x, y]
            if r > 170 and r > g + 9 and g > b + 42 and g > 146:
                count += 1
    return count


def measure():
    images = {}
    for tag, folder in SIDES.items():
        for view in VIEWS:
            path = folder / f"{view}.png"
            im = Image.open(path).convert("RGB")
            images[tag, view] = im
    sizes = {im.size for im in images.values()}
    assert len(sizes) == 1, f"新旧图像尺寸不一致：{sizes}"
    rows = {}
    for tag in SIDES:
        rows[tag] = {
            view: [outline_width(images[tag, view], y) for y in SCAN_ROWS]
            for view in VIEWS
        }
    return images, rows


def pct(delta, base):
    return delta / base * 100. if base else 0.


def fmt_change(old, new):
    delta = new - old
    shown = f"{delta:+d}" if isinstance(old, int) and isinstance(new, int) else f"{delta:+.2f}"
    return f"{shown} px（{pct(delta, old):+.1f}%）"


def report():
    images, rows = measure()
    print("头部扫描线（耳朵下方 y=230..430，每 10 px 一行，外黑轮廓含端点像素）")
    print("   y   正面旧  正面新  侧面旧  侧面新   厚比旧   厚比新")
    for i, y in enumerate(SCAN_ROWS):
        fo, fn = rows["旧"]["front"][i], rows["新"]["front"][i]
        so, sn = rows["旧"]["side"][i], rows["新"]["side"][i]
        print(f"{y:4d}   {fo:5d}   {fn:5d}   {so:5d}   {sn:5d}   {so/fo:6.3f}   {sn/fn:6.3f}")

    print("\n多线汇总（像素）")
    summary = {}
    for tag in SIDES:
        front, side = rows[tag]["front"], rows[tag]["side"]
        summary[tag] = {
            "front_mean": mean(front), "front_median": median(front), "front_max": max(front),
            "side_mean": mean(side), "side_median": median(side), "side_max": max(side),
        }
        s = summary[tag]
        print(f"{tag} 正面 mean {s['front_mean']:.2f} / median {s['front_median']:.1f} / max {s['front_max']} px"
              f"；侧面 mean {s['side_mean']:.2f} / median {s['side_median']:.1f} / max {s['side_max']} px")
        print(f"  侧面/正面 厚比：mean {s['side_mean']/s['front_mean']*100:.1f}%"
              f" / median {s['side_median']/s['front_median']*100:.1f}%"
              f" / max {s['side_max']/s['front_max']*100:.1f}%")

    print("\n旧 → 新变化")
    for key, label in (("front_mean", "正面均宽"), ("front_max", "正面最大宽"),
                       ("side_mean", "侧面均宽"), ("side_max", "侧面最大宽")):
        o, n = summary["旧"][key], summary["新"][key]
        shape = ".2f" if key.endswith("_mean") else ""
        print(f"{label}：{o:{shape}} → {n:{shape}} px，{fmt_change(o, n)}")
    o_ratio = summary["旧"]["side_mean"] / summary["旧"]["front_mean"]
    n_ratio = summary["新"]["side_mean"] / summary["新"]["front_mean"]
    print(f"侧面/正面均宽厚比：{o_ratio*100:.1f}% → {n_ratio*100:.1f}%"
          f"（{(n_ratio-o_ratio)*100:+.1f} 个百分点，{pct(n_ratio-o_ratio, o_ratio):+.1f}%）")

    print("\n侧面可见眼金黄色面积（nobi_view.gd 同判据）")
    old_eye = gold_eye_area(images["旧", "side"])
    new_eye = gold_eye_area(images["新", "side"])
    assert old_eye > 0 and new_eye > 0, (old_eye, new_eye)
    print(f"旧 {old_eye} px → 新 {new_eye} px，{fmt_change(old_eye, new_eye)}")


if __name__ == "__main__":
    report()

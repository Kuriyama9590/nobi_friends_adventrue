"""街巷净宽与实体穿障核验（只读 JSON）。用法：python 核巷.py [街巷.json | --self-test]；省略路径读取同目录 街巷.json。"""
import json, math, sys
from pathlib import Path
from shapely.geometry import LineString, Polygon
MIN_WIDTH, CHAR_DIAMETER, AREA_LIMIT = 2.4, 0.8, 0.0001
MIN_TWO_COLUMNS = 2 * CHAR_DIAMETER

def validate(data):
    errs = []
    paths = data.get("paths") if isinstance(data, dict) else None
    obstacles = data.get("obstacles") if isinstance(data, dict) else None
    if not isinstance(paths, list) or len(paths) != 2:
        errs.append(f"巷道数量不符：应为 2 条，实际 {len(paths) if isinstance(paths, list) else '非数组'}")
        paths = paths if isinstance(paths, list) else []
    if not isinstance(obstacles, list): errs.append("实体障碍 obstacles 必须为数组"); obstacles = []
    solids = []
    for i, ob in enumerate(obstacles):
        name = str(ob.get("name", f"实体{i + 1}")) if isinstance(ob, dict) else f"实体{i + 1}"
        try:
            poly = Polygon(ob["xy"])
            if not poly.is_valid or poly.area <= 0:
                raise ValueError("多边形无效或面积不为正")
            solids.append((name, poly))
        except Exception as exc:
            errs.append(f"实体异常：{name}（{exc}）")
    for i, item in enumerate(paths):
        name = str(item.get("name", f"巷道{i + 1}")) if isinstance(item, dict) else f"巷道{i + 1}"
        try:
            w = item["width"]
            if isinstance(w, bool) or not isinstance(w, (int, float)) or not math.isfinite(w) or w <= 0:
                raise ValueError(f"净宽须为有限正数，实际 {w!r}")
            line = LineString(item["xy"])
            if not line.is_valid or line.length <= 0: raise ValueError("中心线无效或长度为零")
        except Exception as exc:
            errs.append(f"巷道异常：{name}（{exc}）"); continue
        if w < MIN_WIDTH: errs.append(f"净宽不足：{name} {w:g}m < {MIN_WIDTH:g}m")
        if w < MIN_TWO_COLUMNS: errs.append(f"净宽不足两列角色：{name} {w:g}m < {MIN_TWO_COLUMNS:g}m（2×{CHAR_DIAMETER:g}m）")
        corridor = line.buffer(w / 2, cap_style="round", join_style="round", quad_segs=64)
        for oname, poly in solids:
            area = corridor.intersection(poly).area
            if area >= AREA_LIMIT:
                errs.append(f"冲突：{name} × {oname}，相交面积 {area:.6f} 平方米（限值 < {AREA_LIMIT:g} 平方米）")
    return errs

def self_test():
    good_data = {"paths": [{"name": "横巷", "width": 2.4, "xy": [[0, 0], [10, 0]]}, {"name": "竖巷", "width": 3.0, "xy": [[5, -4], [5, 4]]}],
                 "obstacles": [{"name": "石磨", "xy": [[1.5, 1.3], [2.5, 1.3], [2.5, 2.3], [1.5, 2.3]]}]}
    bad_data = {"paths": [{"name": "窄巷", "width": 1.5, "xy": [[0, 10], [10, 10]]}, {"name": "穿石巷", "width": 2.4, "xy": [[0, 0], [10, 0]]}],
                "obstacles": [{"name": "巨石", "xy": [[4, -1], [6, -1], [6, 1], [4, 1]]}]}
    good, bad = validate(good_data), validate(bad_data)
    print("\n".join(bad))
    assert not good, "合成通过组误报"
    assert any("窄巷" in e and "2.4m" in e for e in bad), "未拦截净宽下限"
    assert any("窄巷" in e and "1.6m" in e for e in bad), "未拦截两列角色净宽"
    assert any("穿石巷" in e and "巨石" in e and "4.000000" in e for e in bad), "未拦截穿障或未报冲突名/面积"
    print("自测通过：合成通过组无异常；失败组拦截净宽与穿障并打印冲突名和面积。")
    return True

def main(argv):
    if hasattr(sys.stdout, "reconfigure"): sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if len(argv) == 2 and argv[1] == "--self-test": return 0 if self_test() else 1
    if len(argv) > 2: print("用法：python 核巷.py [街巷.json | --self-test]"); return 2
    path = Path(argv[1]) if len(argv) == 2 else Path(__file__).with_name("街巷.json")
    try:
        with path.open("r", encoding="utf-8-sig") as fh: data = json.load(fh)
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        print(f"输入错误：{path}：{exc}"); return 2
    errs = validate(data)
    for err in errs: print(err)
    print(f"未通过：共 {len(errs)} 项异常。" if errs else "通过：2 条巷道净宽与穿障检查全部合格。")
    return 0 if not errs else 1
if __name__ == "__main__":
    raise SystemExit(main(sys.argv))

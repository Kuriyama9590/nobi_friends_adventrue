"""圣诞篇 0.5.0 独立无头回归。Windows 或 Linux / Python 3.10+ / Godot 4.8 / FFmpeg。
从仓库根运行 python -X utf8 game/tests/verify_snow_suite.py [--jobs 2] [snow_life ...]。
每轮独立工程副本和日志保留在 game/builds/verify/suite050，不会清理历史。
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import tempfile
import time
from collections import Counter
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

GAME = Path(__file__).resolve().parents[1]
ROOT = GAME / "builds/verify/suite050"
HIDDEN = getattr(subprocess, "CREATE_NO_WINDOW", 0)
HEADLESS = ["--headless", "--audio-driver", "Dummy"]

# 仅运行已复核启动条件、输出和写入范围的脚本。新入口需要先审阅。
CASES = """
actions afterword arcade arcade_challenge arcade_floor arcade_trip art_loader bear_pages
buildings_walk camera carrot_purse chatter checkpoint_guard chestnut citrus companions contact_flow
costume_audit counter_fit craft cycle day_cycle district_walk errands eve_biscuit eve_dressing
eve_flow eve_holiday eve_hugs eve_keepsakes eve_picture eve_reading eve_sound eve_spots eve_story
fitting font_bounds gift_contact gift_facing globe goods_registry hearth hills_camera hockey_pair
home_stairs invite_walk journal_layout kitchen_window layers life lighting menu_dining menu_heading
mouse neighbor_alias neighbor_cast neighbor_fit neighbor_looks neighbors_glb night_bites north_edges north_route
north_traffic north_walk notebook ogv open_shop open_views open_walk orbit ornament_clearance outing
outing_note pace pack_outfits pack_title pantry phone photo_reply planter_walk player_start
plush_home pose_continuity print_cache print_pairs printbook rehearsal reindeer returns rig_adapter
room_music routes save_guard share_choice shop_errands shop_glass shop_legacy shop_save_guard
shop_shifts shop_walk shops sign_walk sleep sleigh song_review square story_return story_spacing
street_check subtitle_flow subtitle_input supper tale_guide tale_routes tale_run tale_state
tale_supper terrace_lunch theme_music transit visits wardrobe_84_glb wardrobe_fit wash wishes workshop yard
yard_paths yard_props
""".split()
SKIP = dict.fromkeys("""
actions_view arcade_touch arcade_view badges cards detail_view drum_touch evening_tour evening_view
first_night follow_view indoor_light lens_reel life_view lookbook memory_shots menu_cake motion_reel
north_detail north_view street_view yard_view
""".split(), "依赖真实视口、绘制帧或截图，交隔离渲染专项")
SKIP.update(dict.fromkeys("linen rocks surface".split(), "网格生成辅助类，无独立 SceneTree 入口"))
SKIP.update(pack_art="只支持打包暂存工程或嵌入包，交出包专项",
            save_concurrency="会启动多个持锁工作进程，交存档并发专项",
            save_repair="需要隔离的锁与冲突样本，交 verify_snow_save_repair.ps1 专项",
            upgrade_040="依赖旧包样本和多次启动，交升级专项",
            resume_process="依赖多次启动共享存档，交跨进程恢复专项",
            share_roundtrip="依赖 test_playtest_roundtrip.py 的 HTTP 服务，无独立入口")

# 单进程存档断言用合成档，不启动配对进程。pack_title / pack_outfits 只跑开发工程分支。
FREE = set("""arcade_floor bear_pages chatter chestnut counter_fit journal_layout menu_heading
neighbor_alias neighbor_cast neighbor_fit neighbor_looks neighbors_glb outing pack_outfits room_music shop_errands
subtitle_input tale_guide tale_supper terrace_lunch theme_music wash yard yard_props""".split())
ISOLATED = set("""arcade_floor bear_pages chatter checkpoint_guard font_bounds journal_layout menu_heading
neighbor_alias night_bites pack_outfits pack_title story_spacing subtitle_input tale_guide tale_supper theme_music""".split())
TOUCH = set("afterword contact_flow eve_spots globe journal_layout menu_heading".split())
FOLDERS = {
    "wardrobe_fit": "wardrobe050/fit", "checkpoint_guard": "checkpoint-guard26", "companions": "friend-proof23",
    "font_bounds": "overnight25/font-test", "home_stairs": "evening23/deer24/stairGLM",
    "journal_layout": "journal-layout26", "neighbor_alias": "neighbor26",
    "outing_note": "evening23/outing-tests24", "planter_walk": "gate-walk23",
    "player_start": "evening23/player-start", "share_choice": "evening23/snow-shareqa24",
    "sign_walk": "glm-wall", "story_spacing": "spacingverify25", "subtitle_flow": "letters25",
    "tale_guide": "evening23/guide25glm", "tale_routes": "evening23/walkStory",
    "wash": "evening23/snow-whale-flow24", "yard": "overnight25/yardT",
    "yard_paths": "overnight25/pathsT",
}


def snapshot(target):
    # 不复制本机用户数据、编辑器配置、其它构建或验证输出。
    target.mkdir(parents=True)
    # 远程副本只有圣诞篇及其测试依赖，不能要求同步其他篇章。
    folders = "actor art nobi_study snow_street tests .godot/imported".split()
    folders.extend(f for f in "cards core lab mill_3d mill_hills old_boat world".split()
                   if (GAME / f).is_dir())
    for folder in folders:
        shutil.copytree(GAME / folder, target / folder, ignore=shutil.ignore_patterns("__pycache__"))
    icons = [p.name for p in GAME.glob("winter_*.png") if p.stem in {
        "winter_arrival", "winter_icon", "winter_adaptive", "winter_monochrome"}]
    for rel in (*icons, *(name + ".import" for name in icons), "project.godot", "play_menu.gd", "play_menu.gd.uid", "play_menu.tscn",
                ".godot/global_script_class_cache.cfg", ".godot/uid_cache.bin",
                "builds/verify/street-bake/scene.json", "builds/art-work/menu_items/index.json",
                "builds/verify/gate-walk23/walk_head.gd", "builds/verify/gate-walk23/district_head.scn",
                "../tools/pack_snow_street.gd"):
        if (GAME / rel).is_file():
            (target / rel).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(GAME / rel, target / rel)
    (target / "builds/verify").mkdir(parents=True, exist_ok=True)
    (target / "builds/.gdignore").touch()


def environment(path):
    path.mkdir(parents=True)
    env = dict(os.environ, APPDATA=str(path), LOCALAPPDATA=str(path), TEMP=str(path), TMP=str(path))
    if os.name == "posix":
        env.update(HOME=str(path), TMPDIR=str(path), XDG_DATA_HOME=str(path),
                   XDG_CONFIG_HOME=str(path / "config"), XDG_CACHE_HOME=str(path / "cache"))
    return env


def fingerprint(path):
    acc = hashlib.sha256()
    with path.open("rb") as fh:
        for block in iter(lambda: fh.read(1 << 20), b""):
            acc.update(block)
    return acc.hexdigest()


def fixtures(folder):
    # 仅生成无声测试色卡及静音音轨，不连接音频设备。
    env = environment(folder / "temp")
    for name, source, codec in [
        ("A", "color=red:s=320x180:r=24", "libtheora"),
        ("B", "color=blue:s=320x180:r=24", "libtheora"),
        ("audio_only", "anullsrc=r=44100:cl=mono", "libvorbis"),
    ]:
        subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-f", "lavfi", "-i", source,
                        "-t", "1.5", "-c", codec, "-f", "ogg", str(folder / (name + ".ogv"))],
                       cwd=folder, env=env, creationflags=HIDDEN, check=True, timeout=30)


def execute(engine, project, run, key, timeout):
    name, _, variant = key.partition(".")
    args = []
    if name in FREE:
        args.append("--free-life")
    if name in ISOLATED:
        args.append("--isolated")
    if variant == "touch" or name in ("phone", "wash"):
        args.append("--touch-preview")
    if variant == "missing":
        args.append("--expect-missing")
    if name in ("kitchen_window", "ornament_clearance"):
        args.append("run")
    if name == "sign_walk":
        args.append("suite050")
    if name == "ogv" and (run / "fixtures/B.ogv").exists():
        args.extend(["--fixtures", str(run / "fixtures"), "--audio-driver", "Dummy"])
    folder = FOLDERS.get(name, "snow_" + name)
    app = project / "builds/verify" / folder / "appdata"
    env = environment(app)
    log = run / (key + ".log")
    cmd = [str(engine), *HEADLESS, "--path", str(project), "--log-file", str(run / (key + ".engine.log")),
           "--script", "res://tests/snow_" + name + ".gd"]
    if args:
        cmd.extend(["--", *args])
    start = time.monotonic()
    record = dict(key=key, appdata=str(app), command=cmd, log=log.name, code=None)
    with log.open("xb") as out:
        try:
            with subprocess.Popen(cmd, cwd=project, env=env, stdout=out, stderr=subprocess.STDOUT,
                                  stdin=subprocess.DEVNULL, creationflags=HIDDEN) as proc:
                record["pid"] = proc.pid
                deadline = start + timeout
                with log.open("rb") as reader:
                    while proc.poll() is None:
                        try:
                            proc.wait(timeout=0.5)
                        except subprocess.TimeoutExpired:
                            # SceneTree 协程报错后可能永远等不到 quit。先留出写堆栈和正常退出时间。
                            if b"SCRIPT ERROR:" in reader.read():
                                deadline = min(deadline, time.monotonic() + 8)
                            if time.monotonic() >= deadline:
                                record["error"] = "脚本异常后未退出" if deadline < start + timeout else "运行超时"
                                proc.kill()
                                proc.wait()
                record["code"] = proc.returncode
        except OSError as error:
            record["error"] = str(error)
    record["seconds"] = round(time.monotonic() - start, 2)
    return record


def dump(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--jobs", type=int, choices=range(1, 9), default=1)
    parser.add_argument("--timeout", type=int, default=600)
    parser.add_argument("--godot", default=os.getenv("GODOT_EXE") or
                        Path(os.getenv("LOCALAPPDATA", "")) / "Godot/4.8-stable/Godot_v4.8-stable_win64.exe")
    parser.add_argument("tests", nargs="*")
    options = parser.parse_args()
    requested = {s.removeprefix("snow_").removesuffix(".gd") for s in options.tests}
    if requested - set(CASES) or options.timeout <= 0:
        parser.error("仅支持已审核的无头用例，超时秒数必须为正数")
    engine = Path(options.godot).resolve()
    if engine.name.lower().endswith("_console.exe"):
        # 直接跟踪引擎本体，避免超时后留下控制台启动器的子进程。
        engine = engine.with_name(engine.name[:-12] + ".exe")
    if not engine.is_file():
        parser.error("需要 Godot 4.8 可执行文件，Linux 请指定 --godot")
    ROOT.mkdir(parents=True, exist_ok=True)
    run = Path(tempfile.mkdtemp(prefix=time.strftime("%m%d-%H%M%S-"), dir=ROOT))
    print(run, flush=True)
    version = subprocess.check_output([str(engine), *HEADLESS, "--version"], env=environment(run / "version"),
                                      cwd=run, creationflags=HIDDEN, timeout=20, text=True).strip()
    if not re.match(r"4\.8[.-]", version):
        parser.error("需要 Godot 4.8，实际 " + version)
    project = run / "game"
    snapshot(project)
    found = {p.stem[5:] for p in (project / "tests").glob("snow_*.gd")}
    selected = set(CASES) if not requested else requested
    keys = sorted(selected & found)
    variants = sorted(name + ".touch" for name in TOUCH & set(keys))
    if variants:
        # 触屏复测中的固定报告路径也不能覆盖桌面记录。
        shutil.copytree(project, run / "touch/game")
    if "yard_props" in keys:
        # 不移动、删除或覆盖已有资源，独立缺件副本仅少复制雪铲场景。
        def omit_shovel(directory, names):
            return ["shovel.tscn"] if Path(directory) == project / "art/props/yard" else []
        shutil.copytree(project, run / "missing/game", ignore=omit_shovel)
        variants.append("yard_props.missing")
    media = {}
    if "ogv" in keys:
        try:
            media["ffmpeg"] = subprocess.check_output(
                ["ffmpeg", "-version"], cwd=run, creationflags=HIDDEN, timeout=10,
                text=True, encoding="utf8", errors="replace").splitlines()[0]
            fixtures(run / "fixtures")
            files = [run / "fixtures" / (s + ".ogv") for s in ("A", "B", "audio_only")]
            if any(not p.stat().st_size for p in files):
                raise ValueError("短片夹具为空")
            media["fixtures"] = {p.name: fingerprint(p) for p in files}
        except (OSError, ValueError, IndexError, subprocess.SubprocessError) as error:
            media["error"] = "短片样本准备失败 " + str(error)
            print(media["error"], flush=True)
    skip = {name: SKIP.get(name, "尚未审核的新脚本") for name in sorted(found - set(CASES))}
    pending = sorted((selected - found) | (found - set(CASES) - set(SKIP)))
    manifest = dict(version=version, keys=keys + variants, skipped=skip, pending=pending,
                    jobs=options.jobs, timeout=options.timeout,
                    engine_sha256=fingerprint(engine), runner_sha256=fingerprint(Path(__file__)), media=media,
                    inputs={p.relative_to(project).as_posix(): fingerprint(p)
                            for p in sorted(project.rglob("*")) if p.is_file()},
                    helpers={p.name: fingerprint(p) for p in sorted((run / "tools").glob("*.gd"))},
                    scripts={p.name: fingerprint(p) for p in sorted((project / "tests").glob("snow_*.gd"))})
    dump(run / "manifest.json", manifest)
    results = []
    with ThreadPoolExecutor(options.jobs) as pool, (run / "raw.jsonl").open("x", encoding="utf8") as stream:
        tasks = [pool.submit(execute, engine, run / key.partition(".")[2] / "game",
                             run, key, options.timeout) for key in keys + variants]
        for task in as_completed(tasks):
            record = task.result()
            if record["key"] == "ogv" and "error" in media:
                record["fixture_error"] = media["error"]
            results.append(record)
            print(json.dumps(record, ensure_ascii=False), file=stream, flush=True)
            verdict = judge(run, record)
            print(len(results), "/", len(tasks), record["key"], record["code"], verdict["status"],
                  " ".join(verdict["reasons"])[:180], flush=True)
    return report(run, manifest, results)

# 每个用例有自己的进程和全新日志。计数型汇总必须非空，失败数必须为零。
COUNT = r"(?:\b[1-9]\d* checks,? 0 (?:failures|errors|failed)\b|\bchecks=[1-9]\d* (?:errors|failures|fails|failed)=0\b)"
SPECIAL = {
    "arcade_trip": r"^Arcade trip [1-9]\d* steps, 0 failures$",
    "camera": r"^RESULT: PASS \| failures=0 \| frames=[1-9]\d*$",
    "citrus": r"^Citrus [1-9]\d* samples, .+ failures 0$",
    "costume_audit": r"^检查 ([1-9]\d*) 款，PASS \1，FAIL 0。",
    "eve_biscuit": r"^FAILURES 0$",
    "eve_dressing": r"^midnight vertices=[1-9]\d* ",
    "eve_flow": r"^EVE FLOW [1-9]\d* checks, 0 errors, photos 0$",
    "eve_hugs": r"^EVE run sampled [1-9]\d*$",
    "eve_keepsakes": r"^平安夜小纸条 12/12，检查 [1-9]\d*，失败 0$",
    "eve_picture": r"^合影失败 0$",
    "eve_reading": r"^reading failures 0$",
    "eve_sound": r"^EVE audio sum peak [\d.]+ cold ",
    "eve_spots": r"^EVE SPOTS [1-9]\d* checks, 0 errors, 0 missed$",
    "eve_story": r"汇总 检查 [1-9]\d* 失败 0",
    "gift_contact": r"^CONTACT_SUMMARY red states=[1-9]\d* ",
    "goods_registry": r"^GoodsRegistry: 营业商品 [1-9]\d* 种，.*；[1-9]\d* 项检查，0 项失败",
    "kitchen_window": r"检查=[1-9]\d* 失败=0 违规=0",
    "life": r"^Life checks [1-9]\d* errors 0$",
    "north_edges": r"^North edges 1x tried 32 restricted 16 windows 5 errors 0$",
    "north_route": r"^North routes OK 13 x 5, [1-9]\d* ticks, 10 s hold$",
    "north_traffic": r"^Traffic scene frames 1801 visible [1-9]\d* .* errors 0$",
    "open_shop": r'^SUMMARY \{.*"checks":\s*[1-9]\d*.*"errors":\s*0,.*"shops_covered":\s*23\b',
    "orbit": r"^Orbit [1-9]\d* positions, .+ failures 0$",
    "ornament_clearance": r"^=== 汇总：检查区=[1-9]\d* 风险=0 贴边=\d+ 受阻=0 通行数据不一致=0 ===",
    "pace": r"^Snow pace 6 cases, errors 0$",
    "pack_title": r"^PACK_TITLE_OK$",
    "plush_home": r"^== 结果：通过 [1-9]\d*，失败 0 ==",
    "rehearsal": r"^Rehearsal .+ [1-9]\d* notes, [1-9]\d* taps, .* 0 failures$",
    "shop_legacy": r"^RESULT total=[1-9]\d* fail=0$",
    "shops": r"^Shop checks [1-9]\d* failures 0 pend \d+$",
    "sign_walk": r"^SIGN_WALK tag=suite050 people_hits=0/[1-9]\d* fatal=0 ",
    "sleep": r"^Sleep checks [1-9]\d* errors 0$",
    "terrace_lunch": r"^TERRACE_LUNCH PASS checks=[1-9]\d* ticks=[1-9]\d*$",
    "wardrobe_fit": r"^WARDROBE_FIT \{.+\} failures=0$",
    "wardrobe_84_glb": r"^WARDROBE_84_GLB ok=84/84 checks=[1-9]\d* failures=0$",
}
EXTRA = {
    "eve_dressing": [rf"^{k} vertices=[1-9]\d* " for k in ("scarf", "star", "book", "photo")],
    "eve_hugs": [rf"^EVE {k} sampled [1-9]\d*$" for k in ("wrist", "unwrap", "cheek", "hug")],
    "eve_biscuit": [rf"^饼干轮廓面积 {i} [1-9]\d*(?:\.\d+)?$" for i in range(4)] +
                   [r'^\["(offer|follow)", [0-9.]+.*\] 嘴、掌相对饼干 \[\(',
                    r"^big 嘴部参考点到饼干顶点距离 mm [0-9.]+$"],
    "eve_picture": [rf"^{suit} {step} 0\.\d*[1-9]\d*$" for suit in ("plain", "holiday")
                    for step in ("自拍按钮和爪心距离", "接住时两爪心距离")],
    "eve_reading": [rf"^{step} {t} ear \(.+\) leaf \(.+\) book \(.+\)$"
                    for step in ("read", "lift", "hold", "cover", "turn", "peek", "settle")
                    for t in (r"0\.0", r"0\.5", r"1\.0")] + [r"^翻页掌心到右页外缘 [0-9.]+ mm$"],
    "eve_sound": [r"^EVE audio released [1-9]\d* playbacks"],
    "gift_contact": [r"^CONTACT_SUMMARY blue states=[1-9]\d* ", r"^GRIP blue ", r"^GRIP red ",
                     r"^DAWN_CONTACT checks=[1-9]\d* failures=0 "],
    "pose_continuity": [r"^RESULT PASS failures=0$"],
    "print_pairs": [r"^PRINT_PAIRS_SUMMARY passes=2 samples=[1-9]\d* "],
    "ogv": [r"^== fixtures: .+ \(A=true B=true audio_only=true\)$"],
    "district_walk": ["ready=true"],
    "neighbor_looks": [r"^NEIGHBOR_LOOKS batches=[1-9]\d* "],
    "shop_walk": ["pass_shops=23/23", "cycle_pass_shops=23/23", "solo_ok_total=115/115"],
}
ERROR = re.compile(r"^\s*(?:SCRIPT ERROR:|SHADER ERROR:|ERROR:|FATAL\b|FAIL(?:ED)?\b|ABORT\b|RESULT:? FAIL\b|"
                   r"Assertion failed|\[FAIL\]|Parse Error:|Unable to open|WARN cannot write|PACK_TITLE_FAIL\b)")
GAP = re.compile(r"^\s*(?:SKIP\b|PEND(?:ING)?\b|FIXTURE-SKIP\b)|"
                 r'\b(?:pends?|pending(?:_count|_buildings)?)"?[:= ]+[1-9]\d*\b|'
                 r"\b[1-9]\d* (?:fixture-skips|skipped|待复测)")


# 对带机器可读报告的用例，复核原始记录和控制台汇总是否一致。
DETAIL = {
    "counter_fit": "snow_counter_fit/counter_fit_report.log",
    "neighbor_cast": "snow_neighbor_cast/cast_report.log",
    "neighbor_fit": "snow_neighbor_fit/fit_report.log",
    "neighbors_glb": "snow_neighbors_glb/glb_report.log",
    "buildings_walk": "snow_buildings_walk/report.json",
    "shop_glass": "snow_shop_glass/report.json",
    "shop_walk": "street-walk23/shop-walk/report.json",
    "wash": "evening23/snow-whale-flow24/report.json",
    "chestnut": "snow_chestnut/report.json",
    "open_shop": "snow_open_shop/appdata/**/snow_open_shop_report/report.json",
    "workshop": "snow_workshop/appdata/**/snow_workshop_report.json",
    "wardrobe_fit": "wardrobe050/fit/results.jsonl",
}


def check_detail(run, name, source, reasons, notes):
    if name not in DETAIL:
        return None
    paths = list((run / "game/builds/verify").glob(DETAIL[name]))
    if len(paths) != 1:
        reasons.append("缺少唯一报告 " + DETAIL[name])
        return None
    path = paths[0]
    try:
        data = path.read_text(encoding="utf8")
        if path.suffix == ".log":
            if not data.strip():
                reasons.append("明细为空")
            reasons.extend(x[:160] for x in [s for s in data.splitlines() if ERROR.search(s)][:2])
        elif name == "wardrobe_fit":
            rows = [json.loads(line) for line in data.splitlines()]
            expected = dict(catalog=1, designated=85, shared=102, rig=5, body=5,
                            legacy=75, legacy_total=1, rotation=192)
            if Counter(row["kind"] for row in rows) != expected or any(row["errors"] for row in rows):
                reasons.append("衣橱逐项记录不完整或含错误")
        else:
            obj = json.loads(data)
            result = obj.get("summary", obj)
            count = int(result["checks"])
            counters = [part[k] for part in (obj, result) for k in ("errors", "failures", "failed", "fails")
                        if k in part]
            if (count <= 0 or count != result["checks"] or "errors" not in result or
                    any(v not in (0, []) for v in counters)):
                reasons.append("明细存在失败或检查为空")
            if not re.search(rf'checks(?:=|":\s*){count}\b', source):
                reasons.append("明细与汇总的检查数不符")
            if name == "buildings_walk" and len(obj["buildings"]) != 24:
                reasons.append("未覆盖 24 处建筑")
            if name in ("open_shop", "shop_walk") and len(obj["shops"]) != 23:
                reasons.append("未覆盖 23 家商户")
            for label in ("untested", "untested_details"):
                values = obj.get(label) or []
                notes.extend("未测 " + str(s) for s in (values if isinstance(values, list) else [values]))
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as exc:
        reasons.append("明细无法核验 " + str(exc))
    return path.relative_to(run).as_posix()


def judge(run, record):
    key = record["key"]
    name = key.split(".")[0]
    source = (run / record["log"]).read_text(encoding="utf8", errors="replace")
    lines = source.splitlines()
    reasons = []
    if record.get("fixture_error"):
        reasons.append(record["fixture_error"])
    if record["code"] != 0:
        reasons.append(record.get("error", f"退出码 {record['code']}"))
    errors = [line.strip() for line in lines if ERROR.search(line)]
    # 限定用例和精确消息，保留负例日志。退出时的资源泄漏仍会拦截通过。
    expected = []
    if name == "shop_save_guard":
        expected = [x for x in errors if re.fullmatch(
            r"ERROR: ConfigFile parse error at user://test_ckpt_guard_\d+/winter_life_1\.auto_b\.cfg:0: "
            r"Unexpected EOF while parsing simple tag\.", x)]
    if name == "printbook" and "P6 · 缺图与坏图兜底" in source:
        # P6 只写这一份假 PNG。只认可该段一次解码失败，页面恢复和换绑仍由脚本断言。
        data = source.split("P6 · 缺图与坏图兜底", 1)[1].split("P7 · 新旧读档", 1)[0]
        bad_photo = "ERROR: Error loading image: 'user://winter_album/1770000000001.png'."
        bad_format = 'ERROR: Condition "!success" is true. Returning: ERR_FILE_CORRUPT'
        if (errors.count(bad_photo) == 1 and bad_photo in data and "WARNING: Not a PNG file" in data
                and "portrait (res://snow_street/tale_album.gd:" in data):
            expected.append(bad_photo)
            if errors.count(bad_format) == 1 and bad_format in data:
                expected.append(bad_format)
    if name == "rig_adapter":
        expected = [x for x in errors if x in {
            "ERROR: 【RigAdapter】wrap 需要 Cast.make() 产物，收到 <null>",
            "ERROR: 【RigAdapter】未知角色 Nobody",
            "ERROR: 【RigAdapter】Bibi 的场景里没有 Skeleton3D，无法按骨架后端包装",
        }]
    errors = [x for x in errors if x not in expected]
    reasons.extend(errors[:3])
    pattern = re.compile(SPECIAL.get(name, COUNT))
    matches = [line for line in lines if pattern.search(line)]
    if len(matches) > 1:
        reasons.append("存在多条成功汇总，需复核")
    if not matches and not reasons:
        reasons.append("无有效成功汇总或检查数量为零")
    if not source.startswith("Godot Engine v4.8."):
        reasons.append("日志缺少 Godot 4.8 版本")
    checks = EXTRA.get(name, [])
    if name in ("open_shop", "shop_walk", "shop_glass", "wash", "chestnut"):
        checks = checks + ["^RESULT: PASS$"]
    for proof in checks:
        if not re.search(proof, source, re.M):
            reasons.append("缺少证据 " + proof)
    gaps = [line.strip() for line in lines if GAP.search(line)]
    notes = [line.strip() for line in lines if re.search(r"UNTESTED|未测|^WARNING:|^WARN |^\[DIFF\]", line)]
    detail = check_detail(run, name, source, reasons, notes)
    gaps.extend(x for x in notes if "UNTESTED" in x or "未测" in x or x.startswith("[DIFF]"))
    gaps = list(dict.fromkeys(gaps))
    if reasons:
        status = "FAIL"
    elif gaps:
        status = "PARTIAL"
        reasons.append(gaps[0])
    else:
        status = "PASS"
    summary = (matches or [x for x in lines if re.search(
        r"checks|SUMMARY|汇总|FAILURES|FAIL \d+|失败 \d|RESULT|SIGN_WALK", x)] or [""])[-1]
    return dict(record, status=status, summary=summary, reasons=reasons, errors=len(errors),
                gaps=gaps, notes=notes, expected=expected, detail=detail)


def report(run, manifest, results):
    rows = [judge(run, r) for r in sorted(results, key=lambda r: r["key"])]
    counts = Counter(row["status"] for row in rows)
    missing = sorted(set(manifest["keys"]) - {row["key"] for row in rows})
    duplicates = [key for key, total in Counter(r["key"] for r in rows).items() if total != 1]
    unexpected = sorted({r["key"] for r in rows} - set(manifest["keys"]))
    invalid = missing + manifest["pending"] + duplicates + unexpected
    dump(run / "report.json", dict(counts=counts, missing=missing, invalid=invalid, manifest=manifest, results=rows))
    md = ["# 0.5.0 圣诞篇独立无头回归", "", f"Godot {manifest['version']}，headless，Dummy。"
          f"共 {len(rows)} 次执行，覆盖 {len({x['key'].split('.')[0] for x in rows})} 个脚本。"
          f"通过 {counts['PASS']}，部分覆盖 {counts['PARTIAL']}，失败或受阻 {counts['FAIL']}，"
          f"另有 {len(manifest['skipped'])} 个脚本不在本套件内。", "",
          "通过仅指脚本实际验证的无头断言。截图、实机触屏、听感、出包和跨进程专项另验。"
          "原始命令、隔离路径、脚本摘要和用例自报的未测项见 [完整报告](report.json)。", ""]
    if invalid:
        md += ["缺失或待审核 " + "、".join(invalid), ""]
    for status, title in (("FAIL", "失败或受阻"), ("PARTIAL", "部分覆盖"), ("PASS", "无头通过")):
        if not counts[status]:
            continue
        md += ["## " + title, "", "| 用例与日志 | 退出码 | 秒 | 证据 |", "|---|---:|---:|---|"]
        for row in rows:
            if row["status"] != status:
                continue
            evidence = "，".join(row["reasons"] + [row["summary"]]).strip("，")[:320].replace("|", r"\|")
            detail = f" [明细]({row['detail']})" if row["detail"] else ""
            md.append(f"| [snow_{row['key']}]({row['log']}){detail} | {row['code']} | {row['seconds']} | {evidence} |")
        md.append("")
    md += ["## 脚本自报的未测项与差异", ""]
    for row in rows:
        for gap in row["gaps"]:
            md.append(f"- {row['key']}　{gap}")
    md += ["", "## 跳过的脚本", ""]
    for key, why in manifest["skipped"].items():
        md.append(f"- snow_{key}.gd　{why}")
    (run / "report.md").write_text("\n".join(md) + "\n", encoding="utf8")
    print(run / "report.md", dict(counts), flush=True)
    return int(bool(invalid or not rows or counts["FAIL"] or counts["PARTIAL"]))


if __name__ == "__main__":
    raise SystemExit(main())

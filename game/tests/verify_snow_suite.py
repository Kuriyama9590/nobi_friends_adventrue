"""圣诞篇与日常小家独立无头回归。Windows 或 Linux / Python 3.10+ / Godot 4.8 / FFmpeg。
从仓库根运行 python -X utf8 game/tests/verify_snow_suite.py [--jobs 2] [snow_life ...]。
每轮独立工程副本和日志保留在 game/builds/verify/glm-suite，不会清理历史。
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
ROOT = GAME / "builds/verify/glm-suite"
HIDDEN = getattr(subprocess, "CREATE_NO_WINDOW", 0)
LOW_PRIORITY = getattr(subprocess, "BELOW_NORMAL_PRIORITY_CLASS", 0)
LAUNCH_FLAGS = HIDDEN | LOW_PRIORITY
HEADLESS = ["--headless", "--audio-driver", "Dummy"]

# 仅运行已复核启动条件、输出和写入范围的脚本。新入口需要先审阅。
CASES = """
leave_slots
snack_walk
scarf_motion
graphics_menu
story_touch_walk
train_walk
chore_views
first_meal_walk
eve_touch_walk
mode_boundary
ski_steps
photo_groups
tracks_walk
system_back
concert_walk
film_walk
lost_walk
phone_words
yard_steps
night_walk
full_story_walk
park_return
store_journey
neighbor_visit
legacy_family
delivery_market
photo_trail
arcade_edges
diary_search
moments_flow
clap_memory
housework_flow
furniture_moves
games_room
family_tracks
menu_guard
soup_journey
family_film
family_concert
family_lost
photo_presence
kitchen_relay
garden_kitchen
breakfast_goal kitchen_late_box route_guard daily_host overnight leave_view
daily_boundary fridge_stock eve_button_touch supper_controls craft_capacity
chorus daily_access door eve_choice_controls eve_choice_stage eve_choice_story eve_contacts eve_three_choices
kitchen_clip kitchen_touch lounge mobile_batches tale_feet mobile_budget mobile_controls mobile_routes photo_seat sofa_ski story_log touch_walk
craft_notes daily_small_home family_snow_book kitchen_collections kitchen_reply kitchen_ticket kitchen_topper market_recipes
actions afterword arcade arcade_challenge arcade_floor arcade_trip art_loader bank_review bear_pages evening_invite
buildings_walk camera carrot_purse wallet_unified chatter checkpoint_guard chestnut citrus companions contact_flow
costume_audit counter_fit craft cycle daily_month daily_nav daily_start day_cycle days_review district_walk drum_requests
duet_home duet_memory duet_round errands eve_biscuit eve_dressing eve_flow eve_holiday eve_hugs eve_keepsakes
eve_picture eve_reading eve_sound eve_spots eve_story face_align_ink face_hair family_bonds family_bonds_ui
family_calendar family_craft family_diary family_furniture family_harvest family_mail family_puzzle family_reading
family_savings family_decor
fitting font_bounds friend_habits
friend_habits_ui gift_contact gift_facing globe goods_registry hearth hills_camera hockey_pair home_games
home_review home_review_new home_stairs invite_walk journal_layout kitchen kitchen_bento kitchen_finds kitchen_life kitchen_menu
kitchen_courses market_prep kitchen_window layers life lighting menu_dining menu_heading mouse neighbor_alias neighbor_cast
neighbor_fit neighbor_looks neighbors_glb night_bites north_edges north_route kitchen_homecoming
north_traffic north_walk notebook ogv open_shop open_views open_walk orbit ornament_clearance outing
outing_note pace pack_outfits pack_title pantry patch_garden patch_garden_clearance patch_garden_library
patch_garden_scene phone photo_reply planter_walk player_start
plush_home pose_continuity print_cache print_pairs printbook rehearsal reindeer returns rig_adapter
river_outings river_paths river_swim river_terrain room_music routes save_guard save_desk transfer_guard share_choice shop_errands
shop_glass shop_legacy shop_save_guard shop_shifts shop_walk shops sign_walk sleep sleigh song_review
square story_return story_spacing street_check subtitle_flow subtitle_input supper tale_guide tale_routes
tale_run tale_state tale_supper tea_neighbours tea_neighbours_scene terrace_lunch theme_music transit
travel_post
visits wardrobe_84_glb wardrobe_fit wash weekend_market weekend_market_assets weekend_market_life wishes
glm_days_regression spruce_check workshop yard yard_paths yard_props yard_stamp
""".split()
SKIP = dict.fromkeys("""
actions_view arcade_touch arcade_view badges cards detail_view drum_touch evening_tour evening_view
first_night follow_view indoor_light lens_reel life_view lookbook memory_shots menu_cake motion_reel
north_detail north_view street_view yard_view family_puzzle_view stair_views midnight_views mobile_facades
""".split(), "依赖真实视口、绘制帧或截图，交隔离渲染专项")
SKIP.update(dict.fromkeys("linen rocks surface".split(), "网格生成辅助类，无独立 SceneTree 入口"))
SKIP.update(dict.fromkeys("daily_view face_align".split(),
                          "需 RenderingServer 绘制帧并保存截图，交隔离渲染专项"))
SKIP.update(dict.fromkeys("eve_views fair_views fair_food".split(),
                          "需专用隔离桌面取景器；fair_food 冻结源码无脚本，定稿后另行登记"))
SKIP.update(patch_garden_views="需 RenderingServer 绘制帧并保存截图，交隔离渲染专项",
            choice_driver="近景分支输入辅助，无独立 SceneTree 入口")
SKIP.update(glm_library="需要成对回导资源清单，交素材回导专项",
            lane_river_audit="只打印河面批次审计，无失败判据",
            lane_shop_corner="只打印转角网格与失败弦，无失败判据",
            lane_shop_follow="复现诊断，无论是否复现都退出零",
            a5_views="需 RenderingServer 绘制帧并保存截图，交隔离渲染专项",
            spruce_views="需 RenderingServer 绘制帧并保存截图，交隔离渲染专项",
            winter_library="需要外部工具目录、capture/verify 与输出包，交资源库专项")
SKIP.update(pack_art="只支持打包暂存工程或嵌入包，交出包专项",
            cloud_save="需要隔离回环服务与存档目录，交云存档专项",
            cloud_roundtrip="两套独立用户目录和临时服务，交 tools/verify_winter_cloud.py",
            save_concurrency="会启动多个持锁工作进程，交存档并发专项",
            save_repair="需要隔离的锁与冲突样本，交 verify_snow_save_repair.ps1 专项",
            upgrade_040="依赖旧包样本和多次启动，交升级专项",
            resume_process="依赖多次启动共享存档，交跨进程恢复专项",
            photo_resume="需要相册实拍与两次独立启动，交 verify_render.ps1 -Test snow_photo_resume",
            shutter_pause="真实日常留影、暂停和存档，交 verify_render.ps1 -Test snow_shutter_pause",
            share_roundtrip="依赖 test_playtest_roundtrip.py 的 HTTP 服务，无独立入口")

# 单进程存档断言用合成档，不启动配对进程。pack_title / pack_outfits 只跑开发工程分支。
FREE = set("""
leave_slots
snack_walk
scarf_motion
graphics_menu
train_walk
chore_views
first_meal_walk
eve_touch_walk
ski_steps
photo_groups
tracks_walk
system_back
concert_walk
film_walk
lost_walk
phone_words
yard_steps
night_walk
park_return
store_journey
legacy_family
delivery_market
photo_trail
arcade_edges
moments_flow
clap_memory
housework_flow
furniture_moves
games_room
menu_guard
soup_journey
family_film
family_concert
family_lost
photo_presence
kitchen_relay
garden_kitchen
arcade_floor bear_pages chatter chestnut counter_fit journal_layout menu_heading
fridge_stock eve_button_touch supper_controls route_guard kitchen_late_box leave_view
craft_notes family_snow_book kitchen_reply kitchen_ticket
daily_access door eve_choice_stage eve_contacts kitchen_clip kitchen_touch lounge mobile_budget tale_feet mobile_controls photo_seat story_log
daily_nav neighbor_alias neighbor_cast neighbor_fit neighbor_looks neighbors_glb outing pack_outfits
room_music shop_errands subtitle_input tale_guide tale_supper terrace_lunch theme_music wash yard
yard_props
kitchen_life weekend_market_life""".split())
ISOLATED = set("""
leave_slots
snack_walk
scarf_motion
graphics_menu
story_touch_walk
train_walk
chore_views
first_meal_walk
eve_touch_walk
mode_boundary
ski_steps
photo_groups
tracks_walk
system_back
concert_walk
film_walk
lost_walk
phone_words
yard_steps
night_walk
full_story_walk
park_return
store_journey
neighbor_visit
legacy_family
delivery_market
photo_trail
arcade_edges
diary_search
moments_flow
clap_memory
housework_flow
furniture_moves
games_room
family_tracks
menu_guard
soup_journey
family_film
family_concert
family_lost
photo_presence
kitchen_relay
garden_kitchen
save_desk transfer_guard arcade_floor bear_pages chatter checkpoint_guard daily_nav daily_start font_bounds journal_layout
breakfast_goal kitchen_late_box route_guard daily_host leave_view
daily_boundary fridge_stock eve_button_touch supper_controls craft_capacity
chorus daily_access door eve_choice_stage eve_contacts kitchen_collections kitchen_touch lounge mobile_budget tale_feet mobile_controls mobile_routes photo_seat story_log
kitchen_life menu_heading neighbor_alias night_bites pack_outfits pack_title story_spacing
subtitle_input tale_guide tale_supper theme_music weekend_market_life""".split())
TOUCH = set("""scarf_motion graphics_menu ski_steps night_walk phone_words yard_steps store_journey
save_desk afterword contact_flow daily_nav eve_spots family_bonds_ui family_diary family_mail
fridge_stock daily_start
craft_notes family_snow_book kitchen_reply kitchen_ticket
daily_access eve_choice_stage kitchen_clip lounge story_log subtitle_input
friend_habits_ui globe journal_layout kitchen_life menu_heading patch_garden_scene
home_review_new tea_neighbours_scene weekend_market_life""".split())
ARGS = {
    "leave_slots": ["--touch-preview"],
    "snack_walk": ["--touch-preview", "--mobile-budget"],
    "story_touch_walk": ["--touch-preview"],
    "train_walk": ["--touch-preview", "--mobile-budget"],
    "chore_views": ["--touch-preview", "--mobile-budget", "--chore-edges"],
    "first_meal_walk": ["--touch-preview", "--mobile-budget"],
    "eve_touch_walk": ["--touch-preview", "--mobile-budget"],
    "mode_boundary": ["--touch-preview", "--batch", "full"],
    "photo_groups": ["--touch-preview", "--mobile-budget"],
    "tracks_walk": ["--touch-preview", "--mobile-budget"],
    "system_back": ["--touch-preview"],
    "concert_walk": ["--touch-preview", "--mobile-budget"],
    "film_walk": ["--touch-preview", "--mobile-budget"],
    "lost_walk": ["--touch-preview", "--mobile-budget"],
    "park_return": ["--touch-preview"],
    "photo_trail": ["--touch-preview"],
    "arcade_edges": ["--touch-preview"],
    "furniture_moves": ["--touch-preview"],
    "games_room": ["--touch-preview"],
    "menu_guard": ["--touch-preview"],
    "soup_journey": ["--touch-preview"],
    "family_film": ["--touch-preview"],
    "kitchen_relay": ["--touch-preview"],
    "garden_kitchen": ["--touch-preview"],
    "breakfast_goal": ["--batch", "full", "--touch-preview"],
    "route_guard": ["--touch-preview"],
    "daily_boundary": ["--batch", "full", "--touch-preview"],
    "eve_button_touch": ["--touch-preview"],
    "supper_controls": ["--touch-preview"],
    "touch_walk": ["--free-life", "--isolated", "--touch-preview", "--touch-walk-test"],
    "door": ["--mobile-budget", "--touch-preview"],
    "tale_feet": ["--mobile-budget", "--touch-preview"],
    "kitchen_touch": ["--mobile-budget", "--touch-preview"],
    "mobile_budget": ["--mobile-budget", "--touch-preview"],
    "mobile_controls": ["--mobile-budget", "--touch-preview"],
    "mobile_routes": ["--mobile-budget", "--touch-preview"],
    "photo_seat": ["--mobile-budget", "--touch-preview"],
    "daily_start": ["--batch", "full"],
    "family_harvest": ["--mode=logic"],
    "home_review": ["--memory", "--offline", "--week", "--all"],
    "home_review_new": ["--all"],
}
DRUM_MODES = ("logic", "ui", "ui-touch")
TRAVEL_MODES = ("logic", "ui", "ui-touch")
SCRIPT_MODES = {"drum_requests": DRUM_MODES, "travel_post": TRAVEL_MODES,
                "mode_boundary": ("switch", "misfile")}
FOLDERS = {
    "mode_boundary": "daily-start/mode",
    "daily_boundary": "daily-start/boundary",
    "breakfast_goal": "daily-start/breakfast",
    "craft_notes": "glm-notes", "daily_small_home": "glm-days/small-home",
    "wardrobe_fit": "wardrobe050/fit", "checkpoint_guard": "checkpoint-guard26", "companions": "friend-proof23",
    "font_bounds": "overnight25/font-test", "home_stairs": "evening23/deer24/stairGLM",
    "journal_layout": "journal-layout26", "neighbor_alias": "neighbor26",
    "outing_note": "evening23/outing-tests24", "planter_walk": "gate-walk23",
    "player_start": "evening23/player-start", "share_choice": "evening23/snow-shareqa24",
    "sign_walk": "glm-wall", "story_spacing": "spacingverify25", "subtitle_flow": "letters25",
    "tale_guide": "evening23/guide25glm", "tale_routes": "evening23/walkStory",
    "wash": "evening23/snow-whale-flow24", "yard": "agent-front-yard/yardT",
    "family_bonds_ui": "agent-family-bonds/ui", "family_bonds": "glm-days/bonds",
    "friend_habits": "agent-friend-habits/base", "friend_habits_ui": "agent-friend-habits/ui",
    "bank_review": "agent-review-map", "daily_month": "agent-daily-month",
    "daily_start": "daily-start/full",
    "daily_nav": "glm-ui/nav-daily", "days_review": "glm-a5",
    "drum_requests": "glm-days/drum-requests",
    "home_review": "agent-review-home/full", "home_review_new": "agent-review-home/games",
    "kitchen_life": "agent-kitchen-life/base", "weekend_market_life": "agent-weekend-market/life",
    "glm_days_regression": "agent-glm-days", "spruce_check": "glm-trees",
    "travel_post": "glm-days/travel-post",
    "face_align_ink": "agent-face/ink", "face_hair": "agent-face/hair",
    "family_calendar": "agent-family-calendar", "family_craft": "agent-family-craft",
    "family_diary": "agent-family-diary", "family_furniture": "agent-family-furniture",
    "family_harvest": "glm-days/harvest",
    "family_mail": "agent-family-mail", "family_reading": "glm-reading",
    "family_puzzle": "agent-family-puzzle",
    "family_savings": "glm-days/c5-savings", "wallet_unified": "snow-wallet-unified", "home_games": "agent-home-games",
    "kitchen_homecoming": "glm-kitchen-homecoming",
    "kitchen_courses": "glm-kitchen-courses",
    "evening_invite": "agent-evening-invite",
    "market_prep": "glm-days/market-prep",
    "yard_stamp": "glm-yard-stamp",
    "kitchen": "agent-kitchen", "kitchen_menu": "agent-kitchen-menu",
    "kitchen_bento": "agent-kitchen-bento", "kitchen_finds": "agent-kitchen-finds",
    "patch_garden": "agent-patch-garden", "patch_garden_clearance": "agent-patch-garden/clearance",
    "patch_garden_library": "agent-patch-garden/library", "patch_garden_scene": "agent-patch-garden/scene",
    "river_outings": "agent-river/outings", "river_paths": "agent-river/paths",
    "river_swim": "agent-river/swim", "river_terrain": "agent-river/terrain",
    "tea_neighbours": "agent-tea/base", "tea_neighbours_scene": "agent-tea/scene",
    "weekend_market": "agent-weekend-market/base", "weekend_market_assets": "agent-weekend-market/assets",
    "yard_paths": "overnight25/pathsT",
}


def snapshot(target):
    # 不复制本机用户数据、编辑器配置、其它构建或验证输出。
    target.mkdir(parents=True)
    # 远程副本只有圣诞篇及其测试依赖，不能要求同步其他篇章。
    folders = "actor art nobi_study snow_street tests".split()
    folders.extend(f for f in "cards core lab mill_3d mill_hills old_boat world".split()
                   if (GAME / f).is_dir())
    for folder in folders:
        shutil.copytree(GAME / folder, target / folder, ignore=shutil.ignore_patterns("__pycache__"))
    icons = [p.name for p in GAME.glob("winter_*.png") if p.stem in {
        "winter_arrival", "winter_icon", "winter_adaptive", "winter_monochrome"}]
    for rel in (*icons, *(name + ".import" for name in icons), "project.godot", "play_menu.gd", "play_menu.gd.uid", "play_menu.tscn",
                "builds/verify/street-bake/scene.json", "builds/art-work/menu_items/index.json",
                "builds/verify/agent-mapdata/report.json",
                "builds/verify/gate-walk23/walk_head.gd", "builds/verify/gate-walk23/district_head.scn",
                "../tools/pack_snow_street.gd"):
        if (GAME / rel).is_file():
            (target / rel).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(GAME / rel, target / rel)
    (target / "builds/verify").mkdir(parents=True, exist_ok=True)
    (target / "builds/verify/agent-review-map/2026-12-26").mkdir(parents=True, exist_ok=True)
    (target / "builds/.gdignore").touch()


def environment(path):
    path.mkdir(parents=True)
    env = dict(os.environ, APPDATA=str(path), LOCALAPPDATA=str(path), TEMP=str(path), TMP=str(path))
    if os.name == "posix":
        env.update(HOME=str(path), TMPDIR=str(path), XDG_DATA_HOME=str(path),
                   XDG_CONFIG_HOME=str(path / "config"), XDG_CACHE_HOME=str(path / "cache"))
    return env


def import_project(engine, project, run):
    # 全新检出与已有工程走同一路径。不复制编辑器缓存，导入只写本轮副本。
    log = run / "import.log"
    cmd = [str(engine), *HEADLESS, "--path", str(project), "--import"]
    with log.open("xb") as out:
        proc = subprocess.run(cmd, cwd=project, env=environment(run / "import-user"),
                              stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.STDOUT,
                              creationflags=LAUNCH_FLAGS, timeout=1200)
    output = log.read_text("utf8", errors="replace")
    errors = [line for line in output.splitlines() if "ERROR:" in line or "FATAL:" in line]
    receipt = dict(command=cmd, code=proc.returncode, log=log.name, errors=len(errors))
    dump(run / "import.json", receipt)
    if proc.returncode or errors or not (project / ".godot/imported").is_dir():
        raise RuntimeError(f"独立工程导入未通过，请核对 {log} {errors[:2]}")
    return receipt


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
                       cwd=folder, env=env, creationflags=LAUNCH_FLAGS, check=True, timeout=30)


def execute(engine, project, run, key, timeout):
    name, _, variant = key.partition(".")
    args = []
    if name in FREE:
        args.append("--free-life")
    if name in ISOLATED:
        args.append("--isolated")
    if variant == "touch" or variant.endswith("-touch") or name in ("phone", "wash"):
        args.append("--touch-preview")
    if variant == "missing":
        args.append("--expect-missing")
    if name in SCRIPT_MODES and variant in SCRIPT_MODES[name]:
        args.append("--mode=" + variant)
    args.extend(ARGS.get(name, []))
    if name in ("kitchen_window", "ornament_clearance"):
        args.append("run")
    if name == "sign_walk":
        args.append("suite050")
    if name == "ogv" and (run / "fixtures/B.ogv").exists():
        args.extend(["--fixtures", str(run / "fixtures"), "--audio-driver", "Dummy"])
    folder = FOLDERS.get(name, "snow_" + name)
    app = project / "builds/verify" / folder / "appdata"
    env = environment(app)
    if name == "touch_walk":
        env["NOBI_TOUCH_WALK_USER"] = str(app) + os.sep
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
                                  stdin=subprocess.DEVNULL, creationflags=LAUNCH_FLAGS) as proc:
                record["pid"] = proc.pid
                deadline = start + timeout
                with log.open("rb") as reader:
                    while proc.poll() is None:
                        try:
                            proc.wait(timeout=0.5)
                        except subprocess.TimeoutExpired:
                            # SceneTree 协程报错后可能永远等不到 quit。先留出写堆栈和正常退出时间。
                            fresh = reader.read()
                            # family_decor 完整打印零失败汇总但脚本缺少 quit()。只有精确匹配
                            # 非空检查且零失败才允许套件代为收尾；异常仍交给原有门禁。
                            if name == "family_decor" and re.search(
                                    rb"^SNOW_FAMILY_DECOR [1-9]\d* checks 0 failures(?:\r?\n|\Z)", fresh, re.M):
                                record["summary_exit"] = True
                                proc.kill()
                                proc.wait()
                                record["code"] = 0
                                break
                            if b"SCRIPT ERROR:" in fresh:
                                deadline = min(deadline, time.monotonic() + 8)
                            if time.monotonic() >= deadline:
                                record["error"] = "脚本异常后未退出" if deadline < start + timeout else "运行超时"
                                proc.kill()
                                proc.wait()
                record["code"] = proc.returncode
                if record.get("summary_exit"):
                    record["code"] = 0
        except OSError as error:
            record["error"] = str(error)
    record["seconds"] = round(time.monotonic() - start, 2)
    return record


def project_for(run: Path, key: str) -> Path:
    name, _, variant = key.partition(".")
    if variant in SCRIPT_MODES.get(name, ()):
        # 不同脚本的同名模式不能共享副本；普通 touch/missing 仍保持原目录名。
        return run / (name + "-" + variant) / "game"
    return run / variant / "game"


def dump(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--jobs", type=int, choices=range(1, 3), default=2)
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
                                      cwd=run, creationflags=LAUNCH_FLAGS, timeout=20, text=True).strip()
    if not re.match(r"4\.8[.-]", version):
        parser.error("需要 Godot 4.8，实际 " + version)
    project = run / "game"
    snapshot(project)
    imported = import_project(engine, project, run)
    found = {p.stem[5:] for p in (project / "tests").glob("snow_*.gd")}
    selected = set(CASES) if not requested else requested
    keys = sorted(selected & found)
    variants = sorted(name + ".touch" for name in TOUCH & set(keys))
    if TOUCH & set(keys):
        # 触屏复测中的固定报告路径也不能覆盖桌面记录。
        shutil.copytree(project, run / "touch/game")
    for name in [x for x in keys if x in SCRIPT_MODES]:
        # 多模式脚本分别复制工程，保证报告、缓存和用户目录互不覆盖。
        for mode in SCRIPT_MODES[name]:
            shutil.copytree(project, project_for(run, name + "." + mode))
            variants.append(name + "." + mode)
        keys.remove(name)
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
                ["ffmpeg", "-version"], cwd=run, creationflags=LAUNCH_FLAGS, timeout=10,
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
    manifest = dict(version=version, imported=imported, keys=keys + variants, skipped=skip, pending=pending,
                    jobs=options.jobs, timeout=options.timeout,
                    engine_sha256=fingerprint(engine), runner_sha256=fingerprint(Path(__file__)), media=media,
                    inputs={p.relative_to(project).as_posix(): fingerprint(p)
                            for p in sorted(project.rglob("*")) if p.is_file()},
                    helpers={p.name: fingerprint(p) for p in sorted((run / "tools").glob("*.gd"))},
                    scripts={p.name: fingerprint(p) for p in sorted((project / "tests").glob("snow_*.gd"))})
    dump(run / "manifest.json", manifest)
    results = []
    with ThreadPoolExecutor(options.jobs) as pool, (run / "raw.jsonl").open("x", encoding="utf8") as stream:
        tasks = [pool.submit(execute, engine, project_for(run, key),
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
    "leave_slots": r"^LEAVE_SLOTS [1-9]\d* checks, 0 failures, 9 walks, 6 reloads, 10 taps, 0 views$",
    "snack_walk": r"^SNOW_SNACK_WALK [1-9]\d* checks, 0 failures, 3 walks, [1-9]\d* taps, \d+ swipes, 4 moments, 0 PNG$",
    "scarf_motion": r"^SNOW_SCARF_MOTION checks=[1-9]\d* failures=0 max_contact=0\.\d+$",
    "graphics_menu": r"^GRAPHICS_MENU [1-9]\d* checks, 0 failures$",
    "story_touch_walk": r"^STORY_TOUCH_WALK [1-9]\d* checks, 0 failures, nodes=42 walks=11 cues=58 lines=292 episodes=5 gifts=18 restores=5 taps=[1-9]\d* autos=[1-9]\d*$",
    "train_walk": r"^TRAIN_WALK [1-9]\d* checks, 0 failures, 3 walks, 2 reloads, 4 marks, 0 views, [1-9]\d* taps, [1-9]\d* swipes$",
    "chore_views": r"^CHORE_VIEWS [1-9]\d* checks, 0 failures, 27 samples, 0 frames$",
    "first_meal_walk": r"^FIRST_MEAL_WALK [1-9]\d* checks, 0 failures, 3 cases, 15 walks, 3 reloads, [1-9]\d* taps, [1-9]\d* swipes, 0 frames$",
    "eve_touch_walk": r"^EVE_TOUCH_WALK [1-9]\d* checks, 0 failures, endings=25 manual=10 poses=24 stills=0 album=1 film=false$",
    "mode_boundary": r"^MODE_BOUNDARY [1-9]\d* checks, 0 failures$",
    "ski_steps": r"^SKI_STEPS [1-9]\d* checks, 0 failures, 8 samples, 0 frames$",
    "photo_groups": r"^PHOTO_GROUPS [1-9]\d* checks, 0 failures, 12 walks, 18 shutters, 10 non-card, 0 PNG, [1-9]\d* taps, \d+ swipes$",
    "tracks_walk": r"^TRACKS_WALK [1-9]\d* checks, 0 failures, 14 walks, [1-9]\d* taps, \d+ swipes, 2 finishes, 4 marks, 0 PNG$",
    "system_back": r"^SYSTEM_BACK [1-9]\d* checks, 0 failures, [1-9]\d* returns$",
    "concert_walk": r"^CONCERT_WALK [1-9]\d* checks, 0 failures, 0 frames, 0 photos, [1-9]\d* taps$",
    "film_walk": r"^SNOW_FILM_WALK [1-9]\d* checks, 0 failures, 3 walks, [1-9]\d* taps, \d+ swipes, 4 moments, 0 PNG$",
    "lost_walk": r"^LOST_WALK [1-9]\d* checks, 0 failures, 6 walks, 3 reloads, 6 marks, 0 views, [1-9]\d* taps, [1-9]\d* swipes$",
    "phone_words": r"^SNOW_PHONE_WORDS phone=(?:true|false) checks=[1-9]\d* failures=0$",
    "yard_steps": r"^SNOW_YARD_STEPS [1-9]\d* checks 0 failures$",
    "night_walk": r"^NIGHT WALK phone=(?:true|false) checks=[1-9]\d* failures=0 purchases=\[\[0, \"鲷鱼烧\"\], \[0, \"烤年糕\"\], \[0, \"木质小火车\"\], \[0, \"雪灯相框\"\]\]$",
    "full_story_walk": r"^FULL_STORY_WALK [1-9]\d* checks 0 failures$",
    "park_return": r"^PARK_RETURN checks=121 failures=0 walks=11$",
    "store_journey": r"^STORE_JOURNEY checks=[1-9]\d* failures=0$",
    "neighbor_visit": r"^SNOW_NEIGHBOR_VISIT checks=[1-9]\d* failures=0$",
    "legacy_family": r"^SNOW_LEGACY_FAMILY checks=[1-9]\d* failed=0 groups=10/10$",
    "delivery_market": r"^SNOW_DELIVERY_MARKET checks=[1-9]\d* errors=0$",
    "photo_trail": r"^PHOTO_TRAIL [1-9]\d* checks, 0 failures, 40 walks, 44 shutters, 0 PNG, [1-9]\d* taps$",
    "arcade_edges": r"^snow_arcade_edges checks=[1-9]\d* failures=0 rounds=\[\[.+\]\]$",
    "diary_search": r"^DIARY_SEARCH checks=62 failures=0$",
    "moments_flow": r"^SNOW_MOMENTS_FLOW checks=80 failures=0$",
    "clap_memory": r"^CLAP_MEMORY checks=13 failures=0$",
    "housework_flow": r"^SNOW_HOUSEWORK_FLOW checks=[1-9]\d* errors=0$",
    "furniture_moves": r"^snow_furniture_moves [1-9]\d* checks 0 failures$",
    "games_room": r"^SNOW_GAMES_ROOM [1-9]\d* checks 0 failures$",
    "family_tracks": r"^SNOW_FAMILY_TRACKS checks=[1-9]\d* failures=0$",
    "menu_guard": r"^MENU_GUARD [1-9]\d* checks, 0 failures$",
    "soup_journey": r"^SOUP_JOURNEY [1-9]\d* checks, 0 failures, 5 walks, 8 reloads, 0 views$",
    "family_film": r"^SNOW_FAMILY_FILM [1-9]\d* checks 0 failures$",
    "family_concert": r"^snow_family_concert cases=[1-9]\d* failures=0$",
    "family_lost": r"^SNOW_FAMILY_LOST checks=[1-9]\d* failures=0$",
    "photo_presence": r"^PHOTO_PRESENCE [1-9]\d* checks 0 failures$",
    "kitchen_relay": r"^KITCHEN_RELAY [1-9]\d* checks, 0 failures, [1-9]\d* taps, [1-9]\d* swipes, 0 frames$",
    "garden_kitchen": r"^snow_garden_kitchen checks=[1-9]\d* failures=0$",
    "breakfast_goal": r"^BREAKFAST_GOAL [1-9]\d* checks, 0 failures, 0 frames$",
    "kitchen_late_box": r"^snow_kitchen_late_box [1-9]\d* checks, 0 failures$",
    "leave_view": r"^snow_leave_view [1-9]\d* checks, 0 failures$",
    "route_guard": r"^ROUTE_GUARD checks=[1-9]\d* faults=0 skips=0$",
    "daily_host": r"^SNOW_DAILY_HOST checks=[1-9]\d* failures=0$",
    "overnight": r"^SNOW_OVERNIGHT checks=[1-9]\d* errors=0$",
    "daily_boundary": r"^DAILY_BOUNDARY [1-9]\d* checks, 0 failures$",
    "fridge_stock": r"^snow_fridge_stock checks=[1-9]\d* failures=0$",
    "eve_button_touch": r"^SNOW_EVE_BUTTON_TOUCH checks=[1-9]\d* failures=0$",
    "supper_controls": r"^SUPPER_CONTROLS [1-9]\d* checks, 0 failures, 0 frames$",
    "craft_capacity": r"^SNOW_CRAFT_CAPACITY checks=[1-9]\d* failed=0$",
    "door": r"^DOOR 0 failures$",
    "photo_seat": r"^PHOTO_SEAT 0 failures$",
    "arcade_trip": r"^Arcade trip [1-9]\d* steps, 0 failures$",
    "bank_review": r"^BANK checks=[1-9]\d* failures=0 routes=\d+ frames=[1-9]\d* samples=\d+ fixtures=\d+ close_routes=\d+$",
    "camera": r"^RESULT: PASS \| failures=0 \| frames=[1-9]\d*$",
    "daily_month": r"^SNOW_DAILY_MONTH checks=[1-9]\d* failures=0 restores=[1-9]\d* ticks=[1-9]\d* complete=true ",
    "daily_nav": r"^DAILY_NAV (?:desktop|touch-preview) [1-9]\d* checks, 0 failures$",
    "days_review": r"^A5 checks=[1-9]\d* failures=0 keyboard=[1-9]\d* mouse=\d+ touch=\d+$",
    "duet_home": r"^snow_duet_home checks=[1-9]\d* failures=0$",
    "duet_memory": r"^snow_duet_memory checks=[1-9]\d* failures=0$",
    "duet_round": r"^snow_duet_round checks=[1-9]\d* failures=0 rounds=[1-9]\d*$",
    "drum_requests": r"^DRUM_REQUESTS mode=(?:logic|ui|ui-touch) checks=[1-9]\d* failures=0 "
                     r"keys=\d+ mouse=\d+ touch=\d+ report=",
    "citrus": r"^Citrus [1-9]\d* samples, .+ failures 0$",
    "costume_audit": r"^检查 ([1-9]\d*) 款，PASS \1，FAIL 0。",
    "daily_start": r"^DAILY_START [1-9]\d* checks, 0 failures$",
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
    "glm_days_regression": r"^SNOW_GLM_DAYS checks=[1-9]\d* failures=0$",
    "kitchen_window": r"检查=[1-9]\d* 失败=0 违规=0",
    "kitchen": r"^snow_kitchen [1-9]\d* checks, 0 failures$",
    "kitchen_courses": r"^snow_kitchen_courses [1-9]\d* checks, 0 failures, ",
    "evening_invite": r"^SNOW_EVENING_INVITE checks=[1-9]\d* failures=0$",
    "market_prep": r"^MARKET_PREP mode=[a-z-]+ checks=[1-9]\d* failures=0 findings=\d+ ticks=[1-9]\d*$",
    "yard_stamp": r"^SNOW_STAMP checks=[1-9]\d* failures=0$",
    "kitchen_life": r"^snow_kitchen_life [1-9]\d* checks, 0 failures$",
    "kitchen_menu": r"^snow_kitchen_menu [1-9]\d* checks, 0 failures$",
    "kitchen_bento": r"^snow_kitchen_bento [1-9]\d* checks, 0 failures$",
    "kitchen_finds": r"^snow_kitchen_finds [1-9]\d* checks, 0 failures$",
    "life": r"^Life checks [1-9]\d* errors 0$",
    "kitchen_homecoming": r"^snow_kitchen_homecoming [1-9]\d* checks, 0 failures$",
    "north_edges": r"^North edges 1x tried 32 restricted 16 windows 5 errors 0$",
    "north_route": r"^North routes OK 13 x 5, [1-9]\d* ticks, 10 s hold$",
    "north_traffic": r"^Traffic scene frames 1801 visible [1-9]\d* .* errors 0$",
    "open_shop": r'^SUMMARY \{.*"checks":\s*[1-9]\d*.*"errors":\s*0,.*"shops_covered":\s*23\b',
    "orbit": r"^Orbit [1-9]\d* positions, .+ failures 0$",
    "ornament_clearance": r"^=== 汇总：检查区=[1-9]\d* 风险=0 贴边=\d+ 受阻=0 通行数据不一致=0 ===",
    "pace": r"^Snow pace 6 cases, errors 0$",
    "patch_garden": r"^snow_patch_garden checks=[1-9]\d* failures=0$",
    "patch_garden_clearance": (r"^snow_patch_garden_clearance checks=[1-9]\d* failures=0 "
                               r"samples=[1-9]\d* hits=\[(?:\d+(?:, \d+){5})?\]$"),
    "patch_garden_library": r"^GARDEN LIBRARY checks=[1-9]\d* failed=0 states=[1-9]\d* props=[1-9]\d*$",
    "patch_garden_scene": r"^snow_patch_garden_scene checks=[1-9]\d* failures=0$",
    "pack_title": r"^PACK_TITLE_OK$",
    "plush_home": r"^== 结果：通过 [1-9]\d*，失败 0 ==",
    "rehearsal": r"^Rehearsal .+ [1-9]\d* notes, [1-9]\d* taps, .* 0 failures$",
    "river_outings": r"^RIVER_OUTINGS [1-9]\d* checks 0 failures$",
    "river_paths": r"^RIVER_PATHS checks=[1-9]\d* failed=0 walkable_samples=[1-9]\d*$",
    "river_swim": r"^RIVER_SWIM [1-9]\d* checks 0 failures$",
    "river_terrain": r"^RIVER_TERRAIN checks=[1-9]\d* failed=0 triangles=[1-9]\d* ",
    "shop_legacy": r"^RESULT total=[1-9]\d* fail=0$",
    "shops": r"^Shop checks [1-9]\d* failures 0 pend \d+$",
    "sign_walk": r"^SIGN_WALK tag=suite050 people_hits=0/[1-9]\d* fatal=0 ",
    "sleep": r"^Sleep checks [1-9]\d* errors 0$",
    "spruce_check": (r"^SPRUCE_CHECK checks=[1-9]\d* failed=0 region=[1-9]\d* "
                     r"overlaps=0 nearest=-?\d+(?:\.\d+)? seconds=\d+(?:\.\d+)?$"),
    "terrace_lunch": r"^TERRACE_LUNCH PASS checks=[1-9]\d* ticks=[1-9]\d*$",
    "wardrobe_fit": r"^WARDROBE_FIT \{.+\} failures=0$",
    "wardrobe_84_glb": r"^WARDROBE_84_GLB ok=84/84 checks=[1-9]\d* failures=0$",
    "face_align_ink": r"^INK expressions=[1-9]\d* modes=[1-9]\d* checks=[1-9]\d* failed=0$",
    "face_hair": r"^HAIR checks=[1-9]\d* photos=\d+ failed=0$",
    "family_bonds": r"^FAMILY_BONDS checks=[1-9]\d* failures=0$",
    "family_bonds_ui": r"^FAMILY_BONDS_UI phone=(?:true|false) checks=[1-9]\d* failures=0$",
    "family_calendar": r"^FAMILY_CALENDAR checks=[1-9]\d* failed=0$",
    "family_craft": r"^FAMILY_CRAFT checks=[1-9]\d* failed=0$",
    "family_decor": r"^SNOW_FAMILY_DECOR [1-9]\d* checks 0 failures$",
    "family_diary": r"^FAMILY_DIARY [1-9]\d* checks 0 failures$",
    "family_furniture": r"^snow_family_furniture cases=[1-9]\d* failures=0$",
    "family_mail": r"^FAMILY_MAIL touch=(?:true|false) checks=[1-9]\d* errors=0$",
    "family_harvest": r"^HARVEST_SOURCE mode=logic checks=[1-9]\d* failures=0 report=",
    "family_puzzle": r"^SNOW_FAMILY_PUZZLE [1-9]\d* checks 0 failures$",
    "family_reading": r"^SNOW_FAMILY_READING [1-9]\d* checks 0 failures$",
    "family_savings": r"^C5_FAMILY_SAVINGS mode=logic checks=[1-9]\d* failures=0 report=",
    "wallet_unified": r"^SNOW_WALLET_UNIFIED checks=[1-9]\d* failures=0$",
    "travel_post": r"^TRAVEL_POST mode=(?:logic|ui|ui-touch) checks=[1-9]\d* failures=0 "
                   r"keys=\d+ mouse=\d+ touch=\d+ report=",
    "friend_habits": r"^SNOW_FRIEND_HABITS checks=[1-9]\d* failures=0$",
    "friend_habits_ui": r"^SNOW_FRIEND_HABITS_UI phone=(?:true|false) checks=[1-9]\d* failures=0$",
    "home_games": r"^snow_home_games cases=[1-9]\d* failures=0$",
    "home_review": r"^HOME checks=[1-9]\d* failures=0 keyboard=[1-9]\d* mouse=\d+ touch=\d+$",
    "home_review_new": r"^HOME checks=[1-9]\d* failures=0 keyboard=[1-9]\d* mouse=\d+ touch=\d+$",
    "tea_neighbours": r"^TEA checks=[1-9]\d* failed=0$",
    "tea_neighbours_scene": r"^TEA SCENE checks=[1-9]\d* failed=0$",
    "weekend_market": r"^snow_weekend_market [1-9]\d* checks, 0 failures$",
    "weekend_market_assets": r"^snow_weekend_market_assets [1-9]\d* checks, 0 failures$",
    "weekend_market_life": r"^snow_weekend_market_life [1-9]\d* checks, 0 failures$",
}
EXTRA = {
    "chore_views": [r"^CHORE_EDGES [1-9]\d* checks, 0 failures$"],
    "door": [r"^PASS 五人到齐进入前院堆雪人$", r"^PASS 滚动第一颗雪球$"],
    "photo_seat": [r"^PHOTO_SEAT [1-9]\d{3,} samples$"],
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
    "film_walk": [r"^SNOW_FILM_INSERTS 2 moments, 0 PNG$", r"^SNOW_FILM_TUCKED 1 moments, 0 PNG$"],
    "gift_contact": [r"^CONTACT_SUMMARY blue states=[1-9]\d* ", r"^GRIP blue ", r"^GRIP red ",
                     r"^DAWN_CONTACT checks=[1-9]\d* failures=0 "],
    "pose_continuity": [r"^RESULT PASS failures=0$"],
    "print_pairs": [r"^PRINT_PAIRS_SUMMARY passes=2 samples=[1-9]\d* "],
    "ogv": [r"^== fixtures: .+ \(A=true B=true audio_only=true\)$"],
    "district_walk": ["ready=true"],
    "neighbor_looks": [r"^NEIGHBOR_LOOKS batches=[1-9]\d* "],
    "shop_walk": ["pass_shops=23/23", "cycle_pass_shops=23/23", "solo_ok_total=115/115"],
    # 当前版本只在失败时逐条打印；58 项汇总包含头像、触控区与五只肖像断言。
    "friend_habits_ui": [r"^SNOW_FRIEND_HABITS_UI phone=(?:true|false) checks=58 failures=0$"],
    "spruce_check": [r"^SPRUCE layers=", r"^SPRUCE_REGION id="],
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
    "family_savings": "glm-days/c5-savings/logic.json",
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
            if (count <= 0 or count != result["checks"] or
                    not ("errors" in result or "failures" in result) or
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
    if name == "lighting" and "RENDER_READBACK_UNVERIFIED" in source:
        gaps.append("RENDER_READBACK_UNVERIFIED Dummy 实际 GPU 未核")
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
    md = ["# 圣诞篇与日常小家独立无头回归", "", f"Godot {manifest['version']}，headless，Dummy。"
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

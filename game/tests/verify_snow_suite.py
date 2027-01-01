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
import signal
import stat
import subprocess
import tempfile
import time
from collections import Counter
from concurrent.futures import FIRST_COMPLETED, ThreadPoolExecutor, wait
from threading import Event
from pathlib import Path

GAME = Path(__file__).resolve().parents[1]
ROOT = GAME / "builds/verify/glm-suite"
HIDDEN = getattr(subprocess, "CREATE_NO_WINDOW", 0)
LOW_PRIORITY = getattr(subprocess, "BELOW_NORMAL_PRIORITY_CLASS", 0)
LAUNCH_FLAGS = HIDDEN | LOW_PRIORITY
HEADLESS = ["--headless", "--audio-driver", "Dummy"]

# 仅运行已复核启动条件、输出和写入范围的脚本。新入口需要先审阅。
CASES = """
autonomous_daily jan_garden_pass window_photo_ui
autonomous_daily_05 autonomous_daily_outdoors breakfast_stall fridge_last_three
garden_window_visitors river_exchange stair_walk_substeps
nye_snap
nye_idle
nye_opening nye_opening_camera nye_opening_supper nye_integrity nye_integrity_slots nye_wall
nye_meal nye_supper nye_lost_direct nye_tracks_turn nye_concert_stage nye_film_pillow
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
river_outings river_paths river_swim river_terrain room_music routes save_guard save_desk save_same_mode transfer_guard share_choice shop_errands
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
SKIP.update(nye_integrity_shutter="真实快门跨日，隔离渲染专项，触屏、移动预算、lounge- 目录",
            nye_wall_angle="真实快门原片与沙发视角，隔离渲染专项，lounge-wall- 目录。保留默认带界面与无遮挡对照，核对默认、轻转及满墙四格 PIXEL 各大于 80",
            nye_wall_views="真实快门与照片墙，隔离渲染专项，触屏、lounge-wall- 目录及 -roll、-formats 变体。核对 DAY_LINK、DAY_PAGE、DAY_PHOTO，轮换后再核 ROLL 26/97、RELOAD 和原照日期。格式组另核四格 FRAME、原图比例、缺图和取下")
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
            save_reentry="四进程冷启共享隔离用户目录，交 tools/winter_worker/verify_save_reentry.py",
            upgrade_040="依赖旧包样本和多次启动，交升级专项",
            resume_process="依赖多次启动共享存档，交跨进程恢复专项",
            photo_resume="需要相册实拍与两次独立启动，交 verify_render.ps1 -Test snow_photo_resume",
            shutter_pause="真实日常留影、暂停和存档，交 verify_render.ps1 -Test snow_shutter_pause",
            share_roundtrip="依赖 test_playtest_roundtrip.py 的 HTTP 服务，无独立入口")

# 单进程存档断言用合成档，不启动配对进程。pack_title / pack_outfits 只跑开发工程分支。
FREE = set("""
window_photo_ui
nye_snap
nye_opening_camera nye_opening_supper nye_integrity nye_integrity_slots nye_wall
nye_meal nye_supper nye_lost_direct nye_tracks_turn nye_concert_stage nye_film_pillow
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
autonomous_daily_05 autonomous_daily_outdoors breakfast_stall fridge_last_three
window_photo_ui autonomous_daily
nye_snap
nye_opening nye_opening_camera nye_opening_supper nye_integrity nye_integrity_slots nye_wall
nye_meal nye_supper nye_lost_direct nye_tracks_turn nye_concert_stage nye_film_pillow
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
save_desk save_same_mode transfer_guard arcade_floor bear_pages chatter checkpoint_guard daily_nav daily_start font_bounds journal_layout
breakfast_goal kitchen_late_box route_guard daily_host leave_view
daily_boundary fridge_stock eve_button_touch supper_controls craft_capacity
chorus daily_access door eve_choice_stage eve_contacts kitchen_collections kitchen_touch lounge mobile_budget tale_feet mobile_controls mobile_routes photo_seat story_log
kitchen_life menu_heading neighbor_alias night_bites pack_outfits pack_title story_spacing
subtitle_input tale_guide tale_supper theme_music weekend_market_life""".split())
TOUCH = set("""nye_idle scarf_motion graphics_menu ski_steps night_walk phone_words yard_steps store_journey
save_desk afterword contact_flow daily_nav eve_spots family_bonds_ui family_diary family_mail
fridge_stock daily_start
craft_notes family_snow_book kitchen_reply kitchen_ticket
daily_access eve_choice_stage kitchen_clip lounge story_log subtitle_input
friend_habits_ui globe journal_layout kitchen_life menu_heading patch_garden_scene
home_review_new tea_neighbours_scene weekend_market_life""".split())
ARGS = {
    "river_exchange": ["--touch-preview"],
    "fridge_last_three": ["--touch-preview"],
    "stair_walk_substeps": ["--mode=normal"],
    "window_photo_ui": ["--touch-preview"],
    "nye_opening": ["--touch-preview"],
    "nye_opening_camera": ["--touch-preview"],
    "nye_opening_supper": ["--touch-preview"],
    "nye_supper": ["--touch-preview"],
    "nye_meal": ["--touch-preview", "--mobile-budget"],
    "nye_lost_direct": ["--touch-preview", "--mobile-budget"],
    "nye_tracks_turn": ["--touch-preview", "--mobile-budget"],
    "nye_concert_stage": ["--touch-preview", "--mobile-budget", "--concert-clip"],
    "nye_film_pillow": ["--touch-preview", "--mobile-budget"],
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
# 首餐分支只写各自的 user://，无需为每个参数组合另复制工程。
MEAL_VARIANTS = {
    # --errand 先选缺奶档，脚本优先派发 --busy / --interrupt / --scope。
    "low": ["--low"], "busy": ["--errand", "--busy"], "interrupt": ["--errand", "--interrupt"],
    "scope": ["--errand", "--scope"], "other": ["--errand", "--scope", "--other"],
    "recipe": ["--errand", "--scope", "--recipe"],
    "cook": ["--errand", "--cook"], "cook-cancel": ["--errand", "--cook", "--cancel"],
    "errand": ["--errand"],
    **{flag: ["--errand", "--" + flag] for flag in "cancel gift short closed full wait".split()},
}
# 保留原两趟入口。两种画幅另走三趟，逐步采样相认，并在反向机位复核。
TRACK_VARIANTS = {
    "clip": ["--repeat-walk", "--tracks-clip"],
    "compact-clip": ["--repeat-walk", "--tracks-clip", "--compact"],
}
# 到期伙伴另走五趟。完成原来的触屏路线和连拍后才核对释放，不改变原汇总格式。
TRACK_SNOW_SOURCES = {
    "snow_street/family_tracks.gd": "44c211c891f81f00cbed655acbc8edce4cdb459aee93829b9f038a0535a77842",
    "snow_street/family_tracks_menu.gd": "b07b19e9f16e4699b81c4b306a9cf6bf6774382dbe8ea7b869c863c854edb479",
    "snow_street/family_tracks_snow.gd": "31fd9f3ee3903e33da17e1978df08ffe847269431c8cb07c5d83d0b05e20e595",
    "snow_street/family_tracks_snow.gdshaderinc": "aa051b4cfe2d7b27b48f2223e71835e00f7cd5d919e7270d7a0b693af59ae5ee",
    "snow_street/family_tracks_view.gd": "6aefcbfc801d7ddd41910a5421139ac0ef2920e1255448a73660980ec0b50d36",
    "snow_street/town.gdshader": "21dd97caaf04f0a3be91e0777f63c63bfd78fed2910fcc0b79438d27398f819a",
}
TRACK_SOURCES = {
    **TRACK_SNOW_SOURCES,
    "tests/snow_tracks_walk.gd": "c20bfc87855558f99829bd89af6e1d77be8fad77def5efc1b6e0fffb82ffa668",
    "tests/family_touch_driver.gd": "e41a5d99b4516f8fe8b633ce44a432bb6a6d32ed7e114cc9a54e6d2bcc1e3a44",
    "snow_street/life.gd": "4363966a43caa4826d2856f52e7324cf67cab5263fd0ec742e7a860036717f86",
}
SNAP_SOURCES = {
    "tests/snow_nye_snap.gd": "ca1624e1ad31df702c56caa276d2dd165f55fee2ed4974fdeb7b5f1a377a9d64",
    "tests/snow_nye_integrity.gd": "dc5e8f502f726c606aa392fc470ee6f13af20f0343bede8f21aafd2c8d715574",
    "tests/legacy_family_checkpoint.gd": "b6b0f30f727504205968a52f23f8cf356ae3743f4d566c300058f838739b4cc0",
    "snow_street/photo_wall_library.gd": "b5df47b18e555d30fc78ff6a84549a87d7b2e20af7fc408c21ebdbf24f262c0d",
    "snow_street/eve_stage.gd": "d657a356b979519d064302d1ed94be856e1212ca171c447e3e58c28503f694b1",
    "snow_street/life.gd": TRACK_SOURCES["snow_street/life.gd"],
}
TURN_SCRIPT_SHA256 = "93892630f3f712954c1b3fb06bb0e9d0d2f89593c07b836902c09bc85551a937"
FAMILY_TRACKS_SHA256 = "d8760dc1021ef4e2db751d9a834ef624cc8bd17d5cb773730b5723d0686d4b70"
# 当前版本的逐帧、中断、北窗断言只打印失败。取本次快照脚本的文本摘要，
# 避免测试内容变化后沿用旧矩阵。换版时必须重新核对分组与计数。
COMPANIONS_SCRIPT_SHA256 = "2b20517aee194d85a204e9788351cdb0f014763da8870d1ab3b56c9d3501e418"
IDLE_SCRIPT_SHA256 = "f46109cb4990278b215776243d3be9b3fea42c919eb8f48eafd097fc9e9be8eb"
IDLE_LOGIC_SHA256 = "3d0a491403de30b54baceee4a1866fabd0646164080c95a295d990aed66ecba5"
IDLE_DEPENDENCIES = {
    "snow_street/life_menu.gd": "e36fba6189c49220556416dee2344083375ae3cf7e6156fe36147193cc96476e",
    "snow_street/winter_visits.gd": "7f7c288bf33dcbfcc2f3c113f7075b93f5f6897231e23c7dd8050a7b2c3b52b2",
    "snow_street/life_state.gd": "308f1fa8f86abc0f80e3cb8d2f6bf610490b0ef0b66ca2f0c4f08ec32fad94cf",
    "snow_street/friend_habits.gd": "1a8e8a32dedd2249197e7b4d6b74fcfd481a76be022721df363d314ccdfee147",
    "snow_street/companion_moments.gd": "671757afec5f9fa086da50351cb1e90a2e9d539cb06eb061fed3e707c4f39917",
}
WALL_VIEW_SHA256 = "43e937777bc61845643945f55cc826088849c5c19f81a741cbad596046bb5f65"
WALL_SCRIPT_SHA256 = "6c7efbd6dd3c600aa70539ce280a7bf9fc31b713f63e6915399fc0da038fcc73"
IDLE_VARIANTS = {
    "narrow": ["--touch-preview", "--idle-narrow"],
    "nc031": ["--touch-preview", "--idle-nc031"],
}
SUPPER_VARIANT = "place-interrupts"
DRUM_MODES = ("logic", "ui", "ui-touch")
TRAVEL_MODES = ("logic", "ui", "ui-touch")
SCRIPT_MODES = {"drum_requests": DRUM_MODES, "travel_post": TRAVEL_MODES,
                "mode_boundary": ("switch", "misfile")}
FOLDERS = {
    "stair_walk_substeps": "stairWalk",
    "breakfast_stall": "13-breakfast/_run",
    "jan_garden_pass": "jan-garden-pass",
    # 父类要求路径在 snow_story_touch_walk 下，独立子目录避免与旧用例共用空档。
    "nye_opening": "snow_story_touch_walk/nye_opening",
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


def check_path(path):
    """只接受普通文件和目录，检查所有祖先，包括 Windows 联接和其他重解析点。"""
    if not path.is_absolute() or ".." in path.parts:
        raise ValueError(f"路径越界 {path}")
    for part in (*reversed(path.parents), path):
        info = part.lstat()
        if (getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT
                or not (stat.S_ISDIR(info.st_mode) or stat.S_ISREG(info.st_mode))):
            raise ValueError(f"拒绝链接或特殊文件 {part}")
    return info


def checked_entries(directory, names):
    for name in names:
        check_path(Path(directory) / name)


def snapshot(target, compact=False):
    # 不复制本机用户数据、编辑器配置、其它构建或验证输出。
    target.mkdir(parents=True)
    # 远程副本只有圣诞篇及其测试依赖，不能要求同步其他篇章。
    folders = "actor art nobi_study snow_street tests".split()
    folders.extend(f for f in "cards core lab mill_3d mill_hills old_boat world".split()
                   if (GAME / f).is_dir())
    def ignore_source(directory, names):
        if compact:
            checked_entries(directory, names)
        return ["__pycache__"]

    for folder in folders:
        source = GAME / folder
        if compact:
            check_path(source)
        shutil.copytree(source, target / folder,
                        ignore=ignore_source)
    icons = [p.name for p in GAME.glob("winter_*.png") if p.stem in {
        "winter_arrival", "winter_icon", "winter_adaptive", "winter_monochrome"}]
    for rel in (*icons, *(name + ".import" for name in icons), "project.godot", "play_menu.gd", "play_menu.gd.uid", "play_menu.tscn",
                "builds/verify/street-bake/scene.json", "builds/art-work/menu_items/index.json",
                "builds/verify/agent-mapdata/report.json",
                "builds/verify/gate-walk23/walk_head.gd", "builds/verify/gate-walk23/district_head.scn",
                "../tools/pack_snow_street.gd"):
        if compact:
            source = GAME.parent / rel[3:] if rel.startswith("../") else GAME / rel
            try:
                check_path(source)
            except FileNotFoundError:
                continue
        if (GAME / rel).is_file():
            (target / rel).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(GAME / rel, target / rel)
    (target / "builds/verify").mkdir(parents=True, exist_ok=True)
    (target / "builds/verify/agent-review-map/2026-12-26").mkdir(parents=True, exist_ok=True)
    (target / "builds/.gdignore").touch()


def readonly_asset(path, info):
    # 只冻结本轮导入后的副本。排除导入索引、缓存、脚本、用户数据及全部输出。
    if info.st_size < 128 * 1024:
        return False
    if path.parts[0] == "art":
        return path.suffix in {".png", ".glb"}
    return path.parts[:2] == (".godot", "imported") and path.suffix in {".ctex", ".scn", ".res"}


def copy_variants(run, keys, compact=False):
    project = run / "game"
    targets = {project_for(run, key) for key in keys} - {project}
    shared = Counter()
    savings = 0
    if compact:
        check_path(project)
        if project == GAME or run == GAME or run in GAME.parents:
            raise ValueError("禁止在源工程上复用文件")
        if not targets:
            print("无需变体副本", flush=True)
        for target in targets:
            if target.parent.parent != run or target.parent.name in {"", ".", ".."}:
                raise ValueError(f"变体目录越界 {target}")
            if os.path.lexists(target.parent):
                raise ValueError(f"变体目录越界或已存在 {target}")

    def copy_file(src, dst):
        nonlocal savings
        src, dst = Path(src), Path(dst)
        rel = src.relative_to(project)
        if dst != target / rel:
            raise ValueError(f"复制路径越界 {dst}")
        info = check_path(src)
        if not readonly_asset(rel, info):
            return shutil.copy2(src, dst)
        if info.st_nlink != 1 + shared[rel]:
            raise ValueError(f"发现本批次外的硬链接 {src}")
        try:
            if not shared[rel]:
                src.chmod(stat.S_IREAD)
                try:
                    with src.open("r+b"):
                        raise OSError("只读保护未生效")
                except PermissionError:
                    pass
            os.link(src, dst)
        except OSError as exc:
            print(f"无法安全复用 {rel}，改为复制 {exc}", flush=True)
            return shutil.copy2(src, dst)
        shared[rel] += 1
        savings += info.st_size
        return dst

    for target in sorted(targets):
        def ignore(directory, names):
            if compact:
                checked_entries(directory, names)
            ignored = []
            if target == run / "missing/game" and Path(directory) == project / "art/props/yard":
                ignored.append("shovel.tscn")
            return ignored

        # 缺件只在独立副本中省略。默认仍整份复制。
        shutil.copytree(project, target, ignore=ignore,
                        copy_function=copy_file if compact else shutil.copy2)
    if compact:
        print(f"只读复用 {sum(shared.values())} 次，少复制 {savings} 字节", flush=True)
    return dict(links={p.as_posix(): n for p, n in shared.items()}, saved_bytes=savings)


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


def user_args(run, key):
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
    if name == "nye_meal" and variant:
        args.extend(MEAL_VARIANTS[variant])
    if name == "nye_tracks_turn" and variant:
        args.extend(TRACK_VARIANTS[variant])
    if name == "nye_idle" and variant in IDLE_VARIANTS:
        args.extend(IDLE_VARIANTS[variant])
    if name == "nye_supper" and variant == SUPPER_VARIANT:
        args.append("--place-interrupts")
    if name in ("kitchen_window", "ornament_clearance"):
        args.append("run")
    if name == "sign_walk":
        args.append("suite050")
    if name == "ogv" and (run / "fixtures/B.ogv").exists():
        args.extend(["--fixtures", str(run / "fixtures"), "--audio-driver", "Dummy"])
    return args


def execute(engine, project, run, key, timeout, stop=None):
    name, _, variant = key.partition(".")
    args = user_args(run, key)
    folder = FOLDERS.get(name, "snow_" + name)
    if variant and project_for(run, key) == run / "game":
        folder += "/" + variant
    app = project / "builds/verify" / folder / "appdata"
    env = environment(app)
    if name == "garden_window_visitors":
        env["VISITOR_EVIDENCE"] = str(run)
    if name == "touch_walk":
        env["NOBI_TOUCH_WALK_USER"] = str(app) + os.sep
    log = run / (key + ".log")
    cmd = [str(engine), *HEADLESS, "--path", str(project), "--log-file", str(run / (key + ".engine.log")),
           "--script", "res://tests/snow_" + name + ".gd"]
    if args:
        cmd.extend(["--", *args])
    start = time.monotonic()
    record = dict(key=key, appdata=str(app), command=cmd, log=log.name, code=None)
    proc = None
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
                            if stop is not None and stop.is_set():
                                record["error"] = "用户中断"
                                proc.kill()
                                proc.wait()
                                break
                            if b"SCRIPT ERROR:" in fresh:
                                deadline = min(deadline, time.monotonic() + 8)
                            if time.monotonic() >= deadline:
                                record["error"] = "脚本异常后未退出" if deadline < start + timeout else "运行超时"
                                proc.kill()
                                proc.wait()
                record["code"] = proc.returncode
        except (Exception, KeyboardInterrupt) as error:
            if proc is not None:
                record["code"] = proc.returncode
            record["error"] = f"执行异常 {type(error).__name__}: {error}"
    record["seconds"] = round(time.monotonic() - start, 2)
    return record


# 两个专测同时检查工程、工作目录和用户目录。保留各自的原路径守卫，
# 在本轮新目录下单独复制已经导入的快照，不复用任何旧测试的用户目录。
GUARDED_PROJECTS = {
    "garden_window_visitors": ".asset-local/tonight-0101/08-garden-window-visitors",
    "river_exchange": "12-exchange/repair/_run",
}


def prepare_guarded(run, keys):
    for name in sorted(set(keys) & GUARDED_PROJECTS.keys()):
        target = project_for(run, name)
        current = run
        for part in target.parent.relative_to(run).parts:
            current = current / part
            current.mkdir()
        shutil.copytree(run / "game", target)


def project_for(run: Path, key: str) -> Path:
    if key in GUARDED_PROJECTS:
        return run / GUARDED_PROJECTS[key] / "game"
    name, _, variant = key.partition(".")
    if name in ("nye_meal", "nye_tracks_turn", "nye_supper") or (name == "nye_idle" and variant in IDLE_VARIANTS):
        return run / "game"
    if variant in SCRIPT_MODES.get(name, ()):
        # 不同脚本的同名模式不能共享副本；普通 touch/missing 仍保持原目录名。
        return run / (name + "-" + variant) / "game"
    return run / variant / "game"


def dump(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf8")


def plan(selected, found):
    keys = sorted(selected & found)
    variants = sorted(name + ".touch" for name in TOUCH & set(keys))
    for name in [x for x in keys if x in SCRIPT_MODES]:
        variants.extend(name + "." + mode for mode in SCRIPT_MODES[name])
        keys.remove(name)
    if "yard_props" in keys:
        variants.append("yard_props.missing")
    if "nye_meal" in keys:
        variants.extend("nye_meal." + mode for mode in MEAL_VARIANTS)
    if "nye_tracks_turn" in keys:
        variants.extend("nye_tracks_turn." + mode for mode in TRACK_VARIANTS)
    if "nye_idle" in keys:
        variants.append("nye_idle.narrow")
    if "nye_supper" in keys:
        variants.append("nye_supper." + SUPPER_VARIANT)
    if "nye_idle" in keys:
        # 追加专项，保持此前全部命令的相对位置。
        variants.append("nye_idle.nc031")
    if "nye_snap" in keys:
        # 新入口排在旧矩阵全部变体之后，保留原 344 项的启动顺序。
        keys.remove("nye_snap")
        variants.append("nye_snap")
    if len(keys + variants) != len(set(keys + variants)):
        raise ValueError("重复启动项")
    return keys, variants


def review_result(run, record):
    try:
        return judge(run, record)
    except (Exception, KeyboardInterrupt) as error:
        reason = f"判定中断 {type(error).__name__}: {error}"
        return dict(record, status="FAIL", reasons=[reason], judge_error=reason,
                    summary="", errors=None, gaps=["判定未完成"], notes=[], expected=[], detail=None)


def run_batch(engine, run, manifest, stop=None):
    # 只投递空闲槽位。先保存已结束的进程，再判定和补位。
    keys = manifest["keys"]
    pending = {}
    results = []
    if stop is None:
        stop = Event()
    next_index = 0
    with (run / "raw.jsonl").open("x", encoding="utf8") as stream, ThreadPoolExecutor(manifest["jobs"]) as pool:
        while pending or (next_index < len(keys) and "stopped" not in manifest):
            try:
                while (len(pending) < manifest["jobs"] and next_index < len(keys)
                       and "stopped" not in manifest and not stop.is_set()):
                    key = keys[next_index]
                    task = pool.submit(execute, engine, project_for(run, key), run, key,
                                       manifest["timeout"], stop)
                    pending[task] = key
                    next_index += 1
                if stop.is_set():
                    manifest.setdefault("stopped", "用户中断")
                if not pending:
                    break
                done, _ = wait(pending, return_when=FIRST_COMPLETED)
            except KeyboardInterrupt:
                manifest["stopped"] = "用户中断"
                stop.set()
                continue
            except Exception as error:
                manifest["stopped"] = f"调度异常 {type(error).__name__}: {error}"
                done = list(pending)
            for task in done:
                key = pending.pop(task)
                try:
                    record = task.result()
                except (Exception, KeyboardInterrupt) as error:
                    record = dict(key=key, log=key + ".log", code=None, seconds=None,
                                  error=f"执行异常 {type(error).__name__}: {error}")
                if key == "ogv" and "error" in manifest["media"]:
                    record["fixture_error"] = manifest["media"]["error"]
                print(json.dumps(record, ensure_ascii=False), file=stream, flush=True)
                if record.get("code") is None or record.get("error"):
                    manifest.setdefault("stopped", record.get("error") or "未取得进程退出码")
                results.append(record)
                verdict = review_result(run, record)
                if verdict.get("judge_error"):
                    record.update(verdict)
                    manifest.setdefault("stopped", verdict["judge_error"])
                print(len(results), "/", len(keys), key, record["code"], verdict["status"],
                      " ".join(verdict["reasons"])[:180], flush=True)
    if stop.is_set():
        manifest.setdefault("stopped", "用户中断")
    if "stopped" in manifest:
        manifest["not_started"] = keys[next_index:]
        dump(run / "manifest.json", manifest)
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compact-snapshots", action="store_true",
                        help="仅在本轮隔离工程之间复用只读大文件，默认完整复制")
    parser.add_argument("--jobs", type=int, choices=range(1, 3), default=2)
    parser.add_argument("--timeout", type=int, default=600)
    parser.add_argument("--godot", default=os.getenv("GODOT_EXE") or
                        Path(os.getenv("LOCALAPPDATA", "")) / "Godot/4.8-stable/Godot_v4.8-stable_win64.exe")
    parser.add_argument("tests", nargs="*")
    options = parser.parse_args()
    requested = {s.removeprefix("snow_").removesuffix(".gd") for s in options.tests}
    if len(requested) != len(options.tests) or len(CASES) != len(set(CASES)) or set(CASES) & set(SKIP):
        parser.error("用例重复或同时登记为跳过")
    if requested - set(CASES) or options.timeout <= 0:
        parser.error("仅支持已审核的无头用例，超时秒数必须为正数")
    engine = Path(options.godot).resolve()
    if engine.name.lower().endswith("_console.exe"):
        # 直接跟踪引擎本体，避免超时后留下控制台启动器的子进程。
        engine = engine.with_name(engine.name[:-12] + ".exe")
    if not engine.is_file():
        parser.error("需要 Godot 4.8 可执行文件，Linux 请指定 --godot")
    if options.compact_snapshots:
        check_path(Path(__file__).absolute())
        check_path(GAME)
        for parent in reversed((ROOT, *ROOT.parents)):
            if os.path.lexists(parent):
                check_path(parent)
    ROOT.mkdir(parents=True, exist_ok=True)
    run = Path(tempfile.mkdtemp(prefix=time.strftime("%m%d-%H%M%S-"), dir=ROOT))
    print(run, flush=True)
    version = subprocess.check_output([str(engine), *HEADLESS, "--version"], env=environment(run / "version"),
                                      cwd=run, creationflags=LAUNCH_FLAGS, timeout=20, text=True).strip()
    if not re.match(r"4\.8[.-]", version):
        parser.error("需要 Godot 4.8，实际 " + version)
    project = run / "game"
    snapshot(project, options.compact_snapshots)
    imported = import_project(engine, project, run)
    found = {p.stem[5:] for p in (project / "tests").glob("snow_*.gd")}
    selected = set(CASES) if not requested else requested
    keys, variants = plan(selected, found)
    copies = copy_variants(run, variants, options.compact_snapshots)
    prepare_guarded(run, keys)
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
    if "nye_idle" in keys:
        manifest["render_only"] = {"nye_idle": "实拍另验，隔离渲染须带 --free-life --isolated --shot-dir"}
    if options.compact_snapshots:
        manifest["compact_snapshots"] = copies
    dump(run / "manifest.json", manifest)
    # 写入原始记录时收到 Ctrl+C 也先保留退出码，随后停止补位。
    stop = Event()
    previous = signal.signal(signal.SIGINT, lambda *_: stop.set())
    try:
        results = run_batch(engine, run, manifest, stop)
    finally:
        signal.signal(signal.SIGINT, previous)
    if options.compact_snapshots:
        for rel, count in copies["links"].items():
            path = project / rel
            info = check_path(path)
            if (info.st_nlink != count + 1 or info.st_mode & 0o222
                    or fingerprint(path) != manifest["inputs"][rel]):
                manifest["pending"].append("复用文件发生变化 " + rel)
        dump(run / "manifest.json", manifest)
    return report(run, manifest, results)

# 每个用例有自己的进程和全新日志。计数型汇总必须非空，失败数必须为零。
COUNT = r"(?:\b[1-9]\d* checks,? 0 (?:failures|errors|failed)\b|\bchecks=[1-9]\d* (?:errors|failures|fails|failed)=0\b)"
SPECIAL = {
    "autonomous_daily_05": r"^HY_AUTONOMOUS_DAILY_05 checks=[1-9]\d* failures=0 samples=[1-9]\d*$",
    "autonomous_daily_outdoors": r"^HY_AUTONOMOUS_DAILY_OUTDOORS checks=[1-9]\d* failures=0 samples=[1-9]\d*$",
    "garden_window_visitors": r"^VISITOR_TEST_RESULT checks=[1-9]\d* failures=0 metrics=\{.+\}$",
    "river_exchange": r"^RIVER_EXCHANGE [1-9]\d* checks 0 failures$",
    "breakfast_stall": r"^snow_breakfast_stall [1-9]\d* checks, 0 failures$",
    "fridge_last_three": r"^snow_fridge_last_three checks=[1-9]\d* failures=0 rendered=false layout=.* shots=0 taps=\d+$",
    "stair_walk_substeps": r"^SUMMARY mode=normal checks=[1-9]\d* errors=0 rendered_frames=[1-9]\d* subticks=[1-9]\d*$",
    "jan_garden_pass": r"^SUMMARY baseline=false checks=97 failures=0$",
    "autonomous_daily": r"^HY_AUTONOMOUS_DAILY checks=100 failures=0$",
    "window_photo_ui": r"^WINDOW_PHOTO_UI 63 checks, 0 failures, 2 shutters, 0 PNG, 6 taps$",
    "companions": r"^Snow companions: (?:1612 checks, 0 failures, 1 skipped|1616 checks, 0 failures, 0 skipped)$",
    "leave_slots": r"^LEAVE_SLOTS [1-9]\d* checks, 0 failures, 9 walks, 6 reloads, 10 taps, 0 views$",
    "snack_walk": r"^SNOW_SNACK_WALK [1-9]\d* checks, 0 failures, 3 walks, [1-9]\d* taps, \d+ swipes, 4 moments, 0 PNG$",
    "scarf_motion": r"^SNOW_SCARF_MOTION checks=[1-9]\d* failures=0 max_contact=0\.\d+$",
    "graphics_menu": r"^GRAPHICS_MENU [1-9]\d* checks, 0 failures$",
    "nye_opening": r"^NYE_OPENING checks=[1-9]\d* failures=0 taps=[1-9]\d* exits=1 completed=2$",
    "nye_opening_camera": r"^NYE_CAMERA checks=[1-9]\d* failures=0$",
    "nye_opening_supper": r"^NYE_SUPPER checks=[1-9]\d* failures=0$",
    "nye_integrity": r"^SNOW_NYE_INTEGRITY checks=[1-9]\d* failures=0 complete=true$",
    "nye_idle": r"^SNOW_NYE_IDLE checks=388 failures=0$",
    "nye_idle.touch": r"^SNOW_NYE_IDLE checks=424 failures=0$",
    "nye_idle.narrow": r"^SNOW_NYE_IDLE checks=424 failures=0$",
    "nye_idle.nc031": r"^SNOW_NYE_IDLE checks=203 failures=0$",
    "nye_snap": r"^SNOW_NYE_SNAP checks=30 failures=0 complete=true$",
    "nye_wall": r"^SNOW_NYE_WALL checks=118 failures=0 complete=true$",
    "nye_integrity_slots": r"^SNOW_NYE_INTEGRITY_SLOTS checks=[1-9]\d* failures=0 complete=true$",
    "nye_supper": r"^NYE_SUPPER 343 checks, 0 failures, 3 walks, 4 reloads, 0 views$",
    "nye_supper.place-interrupts": r"^NYE_SUPPER 490 checks, 0 failures, 1 walks, 9 reloads, 0 views$",
    "nye_meal": r"^NYE_MEAL [1-9]\d* checks, 0 failures, \d+ returns, [1-9]\d* taps, \d+ swipes, 0 frames$",
    "nye_lost_direct": r"^LOST_DIRECT checks=[1-9]\d* failed=0 walks=6 reloads=3 taps=[1-9]\d* samples=48 swaps=1$",
    "story_touch_walk": r"^STORY_TOUCH_WALK [1-9]\d* checks, 0 failures, nodes=42 walks=11 cues=58 lines=292 episodes=5 gifts=18 restores=5 taps=[1-9]\d* autos=[1-9]\d*$",
    "train_walk": r"^TRAIN_WALK [1-9]\d* checks, 0 failures, 3 walks, 2 reloads, 4 marks, 0 views, [1-9]\d* taps, [1-9]\d* swipes$",
    "chore_views": r"^CHORE_VIEWS [1-9]\d* checks, 0 failures, 27 samples, 0 frames$",
    "first_meal_walk": r"^FIRST_MEAL_WALK [1-9]\d* checks, 0 failures, 3 cases, 15 walks, 3 reloads, [1-9]\d* taps, [1-9]\d* swipes, 0 frames$",
    "eve_touch_walk": r"^EVE_TOUCH_WALK [1-9]\d* checks, 0 failures, endings=25 manual=10 poses=24 stills=0 album=1 film=false$",
    "mode_boundary": r"^MODE_BOUNDARY [1-9]\d* checks, 0 failures$",
    "ski_steps": r"^SKI_STEPS [1-9]\d* checks, 0 failures, 8 samples, 0 frames$",
    "photo_groups": r"^PHOTO_GROUPS [1-9]\d* checks, 0 failures, 12 walks, 18 shutters, 10 non-card, 0 PNG, [1-9]\d* taps, \d+ swipes$",
    "tracks_walk": r"^TRACKS_WALK 1014 checks, 0 failures, 14 walks, 168 taps, 0 swipes, 2 finishes, 4 marks, 0 PNG$",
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
    "family_tracks": r"^SNOW_FAMILY_TRACKS checks=181 failures=0$",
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
    "save_same_mode": r"^SAME_MODE 55 checks, 0 failures$",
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
# 三个派生入口保留父类完整汇总和附加证据。
for child, parent in [("nye_tracks_turn", "tracks_walk"), ("nye_concert_stage", "concert_walk"),
                      ("nye_film_pillow", "film_walk")]:
    SPECIAL[child] = SPECIAL[parent]
SPECIAL["nye_tracks_turn"] = SPECIAL["tracks_walk"].replace("1014 checks", "1015 checks")
for mode, count in (("clip", 1377), ("compact-clip", 1379)):
    SPECIAL["nye_tracks_turn." + mode] = (
        rf"^TRACKS_WALK {count} checks, 0 failures, 19 walks, 194 taps, 0 swipes, 3 finishes, 4 marks, 0 PNG$")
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
    "nye_idle": [r"^ROUTES 客厅 [0-5]/5$", r"^ROUTES 沙发 [1-5]/5$"],
    "nye_idle.nc031": [],
    "nye_wall": [r"^ARRIVE 0 ", r"^ARRIVE 1 ", r"^FULL "],
    "nye_integrity": [rf"^GROUP {group} complete=true$" for group in
                      ("spring", "shopping", "pass_milk", "full_midnight")],
    "nye_supper": [r"^TRAVEL 前院雪人 ", r"^TRAVEL 玄关 ", r"^TRAVEL 冰箱 "],
    "nye_supper.place-interrupts": [r"^TRAVEL 前院雪人 "],
    "nye_tracks_turn": [r"^TURN distance="],
    "nye_concert_stage": [r"^INTRO seconds=3 pulses=(?:[4-9]|[1-9]\d+)$", r"^AUDIENCE lead1=",
                          r"^CONCERT_CLIP fps=20 samples=96 steps=94 frames=0$"],
    "nye_film_pillow": [r"^FILM_OWNERSHIP opened=([1-9]\d*) closed=\1 pillow_views=(?:[3-9]|[1-9]\d+)$"],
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
EXTRA["nye_film_pillow"].extend(EXTRA["film_walk"])
ERROR = re.compile(r"^\s*(?:SCRIPT ERROR:|SHADER ERROR:|ERROR:|FATAL\b|FAIL(?:ED)?\b|ABORT\b|RESULT:? FAIL\b|"
                   r"Assertion failed|\[FAIL\]|Parse Error:|Unable to open|WARN cannot write|PACK_TITLE_FAIL\b)")
GAP = re.compile(r"^\s*(?:SKIP\b|PEND(?:ING)?\b|FIXTURE-SKIP\b)|"
                 r'\b(?:pends?|pending(?:_count|_buildings)?)"?[:= ]+[1-9]\d*\b|'
                 r"\b[1-9]\d* (?:fixture-skips|skipped|待复测)")
SAME_MODE_PASSES = {"story": 27, "daily": 27}
SAME_MODE_TOTAL = 55
SAME_MODE_DONE = "PASS 两模式用例均执行完毕"


def check_same_mode(lines, reasons):
    modes = [line for line in lines if line.startswith("MODE ")]
    passed = [line for line in lines if line.startswith("PASS ")]
    failed = [line for line in lines if line.startswith("FAIL ")]
    done = [line for line in lines if line == SAME_MODE_DONE]
    if modes != ["MODE story", "MODE daily"]:
        reasons.append("必须按顺序各执行一次 MODE story 与 MODE daily")
    if failed:
        reasons.append(f"存在 {len(failed)} 条 FAIL 断言")
    if len(passed) != SAME_MODE_TOTAL:
        reasons.append(f"PASS 计数 {len(passed)} 与 {SAME_MODE_TOTAL} 不符")
    if len(done) != 1:
        reasons.append("缺少唯一两模式完成断言")
    if modes == ["MODE story", "MODE daily"] and len(done) == 1:
        story = lines.index("MODE story")
        daily = lines.index("MODE daily")
        end = lines.index(SAME_MODE_DONE)
        if not story < daily < end:
            reasons.append("模式与完成标记顺序异常")
        else:
            for mode, start, stop in (("story", story, daily), ("daily", daily, end)):
                count = sum(line.startswith("PASS ") for line in lines[start + 1:stop])
                if count != SAME_MODE_PASSES[mode]:
                    reasons.append(f"{mode} 模式 PASS 计数 {count} 与 {SAME_MODE_PASSES[mode]} 不符")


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


def check_actions(lines, reasons, actions):
    """按顺序核对成功断言，不能用重复执行同一步填补漏项。"""
    passed = [line[5:] for line in lines if line.startswith("PASS ")]
    for action in actions:
        if action not in passed:
            reasons.append("缺少或顺序错误 " + action)
            return
        passed = passed[passed.index(action) + 1:]


def check_wall_arrivals(lines, reasons):
    arrivals = [line for line in lines if line.startswith("ARRIVE ")]
    for i, y in enumerate(("3.45", "5.65")):
        occupants = "[[0], []]" if i == 0 else "[[0], [1]]"
        expected = (f'ARRIVE {i} p=(3.65, {y}) name=客厅照片墙 '
                    '{ "visible": false, "busy": false, "zone": 1, "spots": [(3.65, 3.45), (3.65, 5.65)], '
                    f'"occupants": {occupants}, "fixed_occupants": {occupants}, "photos": [] }}')
        if len(arrivals) != 2 or arrivals[i] != expected:
            reasons.append("照片墙两处站位或入场顺序不符")
            break


def check_wall(lines, reasons):
    check_wall_arrivals(lines, reasons)
    full = [line for line in lines if line.startswith("FULL ")]
    photos = []
    for slot, (photo, who, known) in enumerate((
            ("704", [2, 3], "true"), ("701", [], "false"), ("702", [], "true"), ("703", [0, 1], "true"))):
        photos.append(f'{{ "who": {who}, "known": {known}, "day": 20261231, "id": "{photo}", "slot": {slot} }}')
    if (len(full) != 1 or '"visible": true, "busy": false' not in full[0]
            or '"occupants": [[0], [1]], "fixed_occupants": [[0], [1]], "photos": ' not in full[0]
            or not full[0].endswith('"photos": [' + ", ".join(photos) + '] }')):
        reasons.append("四格照片、日期或入镜身份不符")
    check_actions(lines, reasons, [
        "近看接管", "近看接管", "两处独立站位，空墙不发起同看", "手选左上关页重进不改位、不贴图",
        "满墙直接换照", "独立收起换摆", "连续 300 帧复用同一贴图", "跨年换日", "满墙跨年 全部家庭账本一致",
        "照片详情不混进同日其他合影", "可操作 翻到那天", "跨年定位真日期、非封面原照，旧按钮不重复跳转",
        "同日他人只在日记，读页无写入口", "日记内另翻有独立标识", "读完仍回原格",
        "有确切日期无入镜记录，保留未知", "选照页不加入口", "可操作 翻到那天", "旧照从日记编号定位",
        "页眉返回旧照原格", "原目录未丢失", "合页不改整户存档、队伍或行程",
        "按下后日记页消失不跳今天", "空白页不跳", "可操作 翻到那天", "双索引轮换只读确切日期，不借封面",
        "主动翻同日其他照片", "无日期旧照不从标题猜测", "同号两天日期冲突拒绝跳转",
        "离场按钮不重开，隔离夹具已复原", "另一户旧照同编号与新照摘要不符", "可操作 翻到那天",
        "续读圣诞小家", "读档换户清空日记来路", "切签过期输入失效",
        "另一户无权借原图", "日记不借同号原片", "四格和两件小物未串写", "失图槽不参与同看",
        "可操作 翻到那天", "失图保留正确日期的文字，不借其他图", "缺图取下不删原照",
        "缺图摘下后重读 全部家庭账本一致", "旧墙为空、相册及顺序不变", "未补写旧索引，未修改原片",
    ])


def check_family_tracks(lines, reasons):
    actions = ["另一队两人同在门口仍不能拆队"]
    actions.extend(reason + "不可邀请，保留原安排" for reason in ("已受邀", "河畔活动", "排队", "已有路径", "还在走"))
    actions.extend([
        "已开启自由活动的伙伴可自愿参加", "跨原排期到终点，队形、偏好和调度时刻不变",
        "存档仅保留原排期", "散场后原排期已到，下一更新照常派出自由活动",
        "对照：无临时占用时另一只会选择该伙伴", "临时占用期间另一只不能顺带邀走寻迹伙伴",
        "另一只照常发起自主活动，寻迹独行继续", "玩家的路标行程照常，寻迹只占用队外伙伴",
        "玩家队形变化立即释放，保留玩家行程",
    ])
    for reason in ("插单", "接管", "切队", "改偏好", "跨日", "读档", "换户"):
        actions.append(reason + "前开始寻迹")
        if reason == "读档":
            actions.extend(["暂停保留原排期", "暂停存读", "读回原偏好与排期"])
        if reason != "跨日":
            actions.append(reason + "后立即释放占用")
        actions.append(reason + "无残印、无误结算")
    for actor in (1, 3, 4):
        actions.extend([f"同门道步幅样本 {actor}", f"首印来自门内起步点 {actor}", "同一路实落印含石灯转折和终点",
                        "隔雪堆不能相认", "短步幅仍可完整寻找和相认"])
    actions.extend(["猜错仍可继续", "跳到终点不能跳过实走", "到身边叫错仍可改口", "亲手确认只成功一次",
                    "完成标记走生活档往返", "同日重玩不再记日记或照片", "最后一印已跟完，尚未停步不能相认",
                    "换一侧走近后按新站位相认，不沿用第一次朝向",
                    "备用印模与可见落点逐一对应", "实物蹄印贴地，普通光点不增不减",
                    "快门解绑备用印模", "快门只收寻踪印，保留原导航", "备用印模与可见落点逐一对应",
                    "快门返回，脚下圈走动不带走雪印", "快门同帧收圈时没有悬浮印", "菜单解绑备用印模",
                    "退出回收印，普通导航的指针、色值、坐标和显隐全保留", "另一位伙伴走同一路",
                    "备用印模与可见落点逐一对应", "猜前换伙伴仍按同一规则留印", "并队解绑备用印模",
                    "中途并队即使未走下一帧也收印，普通光点仍在", "无头快门不记照、不代确认",
                    "旧按钮延迟松开不能重复相认", "玩家带三名跟随者，点地走完整条线并相认", "保留玩家原先的四加一编队"])
    check_actions(lines, reasons, actions)
    strides = [line for line in lines if line.startswith("STRIDE ")]
    if len(strides) != 3 or any(not re.fullmatch(
            rf"STRIDE id={actor} count={count} max_gap=0\.{gap}\d*", line)
            for line, (actor, count, gap) in zip(strides, ((1, 31, "412"), (3, 40, "460"), (4, 40, "480")))):
        reasons.append("三位伙伴同门道实走印数或步距不符")


def check_series(lines, reasons, prefix, patterns):
    rows = [line for line in lines if line.startswith(prefix + " ")]
    if len(rows) != len(patterns) or any(not re.fullmatch(pattern, row) for pattern, row in zip(patterns, rows)):
        reasons.append(prefix + " 记录缺失、重复或内容不符")
        return False
    return True


def check_tracks_release(lines, reasons, *, rendered=False):
    cases = ["auto", "stick", "hold", "replace", "task"]
    if rendered:
        cases.append("photo")
    expected = [
        f"TRACKS_RELEASE case={case} natural_steps={39 if case == 'auto' else 0} diary=1 photos={int(case == 'photo')}"
        for case in cases
    ]
    rows = [line for line in lines if line.startswith("TRACKS_RELEASE")]
    if rows != expected:
        reasons.append("到期相认的自然结束、摇杆拖动与按住、新招呼、插单或快门释放记录不符")
        return
    stages = [line for line in lines if line.startswith(("TRACKS_CLIP ", "TRACKS_RELEASE", "TRACKS_WALK "))]
    if stages[-len(expected)-1:-1] != expected or not stages[-1].startswith("TRACKS_WALK "):
        reasons.append("到期相认必须在原路线及连拍后、汇总前完成")


def check_tracks_walk(lines, reasons, key):
    mode = key.partition(".")[2]
    repeated = mode in TRACK_VARIANTS
    runs = 3 if repeated else 2
    size = "1440, 648" if mode == "compact-clip" else "960, 720"
    check_series(lines, reasons, "START", [rf"START \({size}\) canvas=.+ kitchen=.+"])
    check_series(lines, reasons, "PRINTS", [r"PRINTS steps=98 prints=31 max_gap=0\.412\d* followed=1"] * runs)
    path = ["岔路", "两盏灯间", "雪堆东侧", "绕过雪堆", "追上伙伴"]
    first = ["岔路", "误入玄关", "折返岔路", "两盏灯间", "雪堆东侧", "雪堆遮挡", "重拾脚印", "绕过雪堆", "追上伙伴"]
    # 从 START 实踩首印，门槛到启动点的两印不再计入进度。
    progress = dict(zip(first, (10, 10, 10, 17, 22, 22, 22, 27, 31)))
    check_series(lines, reasons, "WALK", [
        rf"WALK {label} steps=[1-9]\d* from=\(.+\) to=\(.+\) followed={progress[label]}"
        for label in first + path * (runs - 1)])
    compact = mode == "compact-clip"
    frames = [("留印", 6), ("辨路", 29), ("追上", 4), ("相认", 14 if compact else 13)]
    check_series(lines, reasons, "MARK", [
        rf"MARK {i} {label} p=.+ in_frustum=0 mask=[1-9]\d* impressions={count} projected_px=\[.+\] team=.+"
        for i, (label, count) in enumerate(frames, 1)])
    # 先核对两个雪批次的实际承接面，再核对过视锥和遮挡的脚印。相认回放全部实走落点。
    tops = [0.07] * 9 + [0.03] * 22
    ranges = [(0, 6), (2, 31), (27, 31), (0, 31)]
    visible = [[0, 1, 2, 3, 4],
               [i for i in range(4, 30) if i != 11 and (repeated or i != 25)],
               [27, 28], ([17] if compact else []) + [18, 20, 21, 22, 24, 25]]
    if repeated:
        ranges.append((0, 31))
        visible.append([2, 3, 4, 5, 6, 22, 24, 25, 26, 27, 28, 29])
    check_series(lines, reasons, "SNOW", [
        re.escape(f"SNOW start={start} mode=snow tops={tops[start:end]}") for start, end in ranges])
    check_series(lines, reasons, "VIS", [
        re.escape(f"VIS {min(i, 4)} {ids}") + r" mesh=[1-9]\d* shapes=[1-9]\d*"
        for i, ids in enumerate(visible, 1)])
    if not any(line.startswith("OCC ") and "/Rig_Bobo/Bobo/left_foot/" in line
               and " -> 雪印 (6.505, 0.0305, 16.2)" in line for line in lines):
        reasons.append("缺少伙伴踩住末印的遮挡反例")
    check_series(lines, reasons, "WAVE", [r"WAVE call=\(-.+\) waiting=\([1-9].+\)"])
    if key.startswith("nye_tracks_turn"):
        check_series(lines, reasons, "TURN", [
            rf"TURN distance=1\.{distance}\d* moving=true face={face}\d* delta=0\.{delta}\d*"
            for distance, face, delta in (("45", r"2\.44", "69"), ("33", r"1\.74", "69"),
                                          ("21", r"1\.04", "69"), ("09", r"0\.56", "47"), ("04", r"0\.57", "01"))])
    check_series(lines, reasons, "ANGLE", [r"ANGLE 反向相认 p=.+ in_frustum=0 mask=[1-9]\d* impressions=31 projected_px=\[.+\] team=.+"] if repeated else [])
    check_series(lines, reasons, "PHOTO", [r"PHOTO before yaw=.+ mask=13", r"PHOTO shutter yaw=.+ mask=15"])
    for action, count in (("自由活动", 2), ("结束寻找", 2), ("问问路", 3), ("是 Bibi 吗？", 1),
                          ("是 Banban 吗？", runs - 1),
                          ("是 Bobo 吗？", runs), ("找到你啦", runs), ("找到啦，一起拍照", 1)):
        if sum(line.startswith(f"TAP {action} page=") for line in lines) != count:
            reasons.append(f"脚印操作次数不符 {action}")
    check_tracks_release(lines, reasons)
    if not mode:
        if any(line.startswith(("TRACKS_CLIP ", "TRACKS_POSE ", "TRACKS_DISTANCE ")) for line in lines):
            reasons.append("普通相认混入连拍记录")
        return
    check_series(lines, reasons, "TRACKS_CLIP", [r"TRACKS_CLIP fps=20 samples=40 steps=40 frames=0"])
    check_series(lines, reasons, "TRACKS_DISTANCE", [r"TRACKS_DISTANCE root_m=1\.0\d+ min_root_m=1\.0\d+ paw_m=0\.9\d+ min_paw_m=0\.385\d+ end_paw_m=0\.9\d+"])
    samples = [line for line in lines if line.startswith("TRACKS_POSE ")]
    if len(samples) != 40 or any(not re.fullmatch(
            rf"TRACKS_POSE t={re.escape(str(i / 20))} Nobi=\(0\.\d+, 0\.\d+\) Bobo=\(0\.\d+, 0\.\d+\) paw_m=0\.\d+ root_m=1\.0\d+", line)
            for i, line in enumerate(samples, 1)):
        reasons.append("相认双人举爪 40 步逐帧记录不完整")


def check_supper(lines, reasons, key):
    interrupted = key == "nye_supper." + SUPPER_VARIANT
    places = ["前院雪人"] if interrupted else ["前院雪人", "玄关", "冰箱"]
    check_series(lines, reasons, "TRAVEL", [
        rf"TRAVEL {place} by Banban steps=[1-9]\d* final=\(.+\) zone={int(place != '前院雪人')} near={place}"
        for place in places])
    # 每次双格都重新装入两道菜。仅在首轮落点之后才进入七种中断。
    kitchen = " page=家庭厨房"
    delivery = ["便当与留饭", "换一位伙伴", "Banban", "换饭盒或留饭", "留饭"]
    if interrupted:
        delivery += ["再装一道", "胡萝卜浓汤"]
    def reserve(place):
        actions = delivery + ["给晚归的你", "放在" + place, "慢慢吃，等你讲今天的事。", "把饭留在" + place]
        return ["TAP " + item + kitchen for item in actions]

    records = [line for line in lines if line.startswith(("TAP ", "PLACE_INTERRUPT "))]
    if interrupted:
        expected = reserve("餐桌")
        for action in ("收起", "换人", "切页", "无动画", "取回", "读档", "换户"):
            expected.extend(reserve("餐桌"))
            if action == "切页":
                expected.append("TAP 手记" + kitchen)
            if action == "取回":
                expected.append("TAP 取回这份饭" + kitchen)
            expected.append("PLACE_INTERRUPT " + action)
        check_series(lines, reasons, "PAIR", [])
    else:
        check_series(lines, reasons, "PAIR", [
            rf"PAIR {tag} \(.+\) \(.+\) \(.+\) phase={phase} time=\d+\.\d+"
            for tag, phase in (("ready", 0), ("pass", 1), ("spill", 2), ("wipe", 0), ("held", 3))])
        expected = ["TAP " + item + kitchen for item in (
            "看看做法    ·    胡萝卜浓汤", "一起动手", "切好配菜", "沿锅边搅拌", "和伙伴接力",
            "和 Bobo 接力", "换我接碗", "一起擦干", "换我舀汤", "换我接碗", "确认出锅")]
        expected.extend(reserve("餐桌"))
        expected.extend(["TAP 收回原格" + kitchen, "TAP 手记" + kitchen, "TAP 胡萝卜浓汤" + kitchen])
        expected.extend(reserve("冰箱"))
        expected.extend(["TAP 睡到明早 page=时光", "TAP 亲手打开饭盒" + kitchen, "TAP 吃这一份" + kitchen,
                         "TAP 睡到明早 page=时光", "TAP 打开饭盒" + kitchen, "TAP 收藏这张" + kitchen,
                         "TAP 饭盒里的回礼" + kitchen])
    if records != expected:
        reasons.append("留饭接力、预留、取回、过夜回礼或双格中断的操作顺序不符")


def check_concert(lines, reasons):
    check_series(lines, reasons, "ECHO", [
        r"ECHO 双指从回音滑入拍区，晚 221 ms 再按 clock=6\.221 hits=\[1, 0, 0\] missed=1 applause=4\.8"])
    check_series(lines, reasons, "AUDIENCE", [
        r"AUDIENCE lead1=-12\.0 lead2=-(?:4\.99\d+|5\.0) pot1=\(.+\) pot2=\(.+\)"])
    choices = ("Bobo", "Bibi", "继续", "暂停", "重来", "离开", "先排练")
    taps = [line.split(" page=")[0][4:] for line in lines if line.startswith("TAP ") and " page=" in line]
    if [tap for tap in taps if tap in choices] != [
            "Bobo", "Bibi", "离开", "Bobo", "Bibi", "继续", "暂停", "重来", "离开",
            "Bibi", "Bobo", "先排练", "暂停", "离开", "Bobo", "Bibi", "先排练", "Bobo", "Bibi", "离开"]:
        reasons.append("选择顺序、暂停、重来或离场记录不符")
    check_series(lines, reasons, "CONCERT_EXIT", [r"CONCERT_EXIT blocked=true released=true drawer=false"])
    check_series(lines, reasons, "CONCERT_REOPEN", [r"CONCERT_REOPEN first=true page=生活"])
    check_series(lines, reasons, "CONCERT_SEGMENT", [
        r"CONCERT_SEGMENT 1 range=000-047 first=4\.2 last=6\.55 area=.+ pixels=.+",
        r"CONCERT_SEGMENT 2 range=048-095 first=13\.0 last=15\.35 area=.+ pixels=.+"])
    check_series(lines, reasons, "KEY", [
        rf"KEY {i} clock={re.escape(clock)} meter=.+ hits={re.escape(str(hits))} area=.+ grip=.+ head=.+ pot=.+"
        for i, (clock, hits) in enumerate((("4.72", [0, 0, 0]), ("5.39", [1, 0, 0]),
                                          ("14.32", [7, 0, 0]), ("14.4", [7, 1, 0])), 1)])
    check_series(lines, reasons, "PROGRAM", [re.escape(
        'PROGRAM { "shows": 1, "player": 0, "leads": [1, 2], "hits": [7, 8, 12] } arcade={ "tickets": 17, "delay": 0 }')])
    check_series(lines, reasons, "REPLAY", [re.escape(
        'REPLAY clock=40.0 active=false missed=27 program={ "hits": [7, 8, 12], "leads": [1, 2], "player": 0, "shows": 1 }')])
    stages = ("INTRO ", "AUDIENCE ", "CONCERT_EXIT ", "CONCERT_REOPEN ", "KEY 1 ", "PROGRAM ",
              "TAP 回到屋里拍合照 page=", "REPLAY ", "CONCERT_CLIP ", "CONCERT_WALK ")
    events = [prefix for line in lines for prefix in stages if line.startswith(prefix)]
    if events != list(stages):
        reasons.append("反序排练、退场首按、正式演出和重读顺序不符")


def check_sources(project, files, reasons):
    # 成功汇总不逐条打印内部断言。锁定已审阅的测试及其直接依赖，兼容换行差异。
    for rel, expected in files.items():
        try:
            source = (project / rel).read_text("utf8")
        except (OSError, UnicodeError):
            reasons.append("缺少或无法读取快照 " + rel)
            continue
        if hashlib.sha256(source.encode("utf8")).hexdigest() != expected:
            reasons.append("快照已换版，须重核断言 " + rel)


def check_idle(project, key, lines, reasons):
    check_sources(project, {
        **IDLE_DEPENDENCIES,
        "tests/snow_nye_idle.gd": IDLE_SCRIPT_SHA256,
        "snow_street/friend_habits_idle.gd": IDLE_LOGIC_SHA256,
        "snow_street/photo_wall_view.gd": WALL_VIEW_SHA256,
    }, reasons)
    # 专项单独执行，阶段之间允许打印抽签和相格诊断。旧入口仍逐项核对路线和画幅。
    summaries = [line for line in lines if line.lstrip().startswith(
        ("NC031_SCHEDULE", "NC031_MOMENTS", "NC031_OFFER", "SNOW_NYE_IDLE"))]
    if key == "nye_idle.nc031":
        expected = [
            "NC031_SCHEDULE checks=141 failures=0",
            "NC031_MOMENTS checks=43 failures=0",
            "NC031_OFFER checks=19 failures=0",
            "SNOW_NYE_IDLE checks=203 failures=0",
        ]
        if summaries != expected:
            reasons.append("NC031 调度、动作、邀约或总计的顺序、数量及失败数不符")
        if any(line.startswith(("VIEW ", "PAIR ", "ROUTE ", "ROUTES ", "SQUARE ", "TOUCH "))
               for line in lines):
            reasons.append("NC031 专项混入常规画幅记录")
        return
    if key not in ("nye_idle", "nye_idle.touch", "nye_idle.narrow"):
        reasons.append("未登记的自主活动画幅")
        return
    if len(summaries) != 1 or not summaries[0].startswith("SNOW_NYE_IDLE "):
        reasons.append("自主活动汇总重复或混入 NC031 专项记录")
    touch = key != "nye_idle"
    width, height, canvas = (960, 720, 960) if key.endswith(".narrow") else (1280, 800, 800)
    view = f"VIEW ({width}, {height}) [P: (0.0, 0.0), S: (1280.0, {canvas}.0)] touch {str(touch).lower()}"
    check_series(lines, reasons, "VIEW", [re.escape(view)])
    # 顺序与发起者均有含义。脚本逐对核对首句 38 帧、答句 54 帧和动作收尾。
    pairs = [(0, 1), (3, 0), (4, 3), (0, 2), (4, 0), (3, 1), (1, 4), (2, 3), (1, 2), (2, 4)]
    check_series(lines, reasons, "PAIR", [
        rf"PAIR \[{a}, {b}\] first \[X: \(.+\), Y: \(.+\), Z: \(.+\), O: \(0\.0, [1-9]\d*\.\d+, [1-9]\d*\.\d+\)\] reply 7\.0"
        for a, b in pairs])
    # 实走前先核对当前配置下的自然触发结果，不能靠汇总反推两句都出现。
    routes = []
    for place, shown in (("客厅", "false"), ("沙发", "true")):
        routes.extend(f"ROUTE {place} {i} first {shown} answer {shown}" for i in range(5))
        routes.append(f"ROUTES {place} {5 if shown == 'true' else 0}/5")
    if [line for line in lines if line.startswith(("ROUTE ", "ROUTES "))] != routes:
        reasons.append("客厅与沙发各五趟实走的首句、答句或汇总不符")
    square = [line for line in lines if line.startswith("SQUARE ")]
    turns = [line for line in lines if line.startswith("TOUCH ")]
    if not touch:
        if square or turns:
            reasons.append("桌面样本混入触控记录")
        return
    # 相纸投影尺寸区分旧墙与实体框，给像素取整留余量。遮挡由脚本逐帧断言。
    expected_width = 77 if key.endswith(".narrow") else 64
    rect = r"\[P: \((\d+\.\d+), (\d+\.\d+)\), S: \((\d+\.\d+), (\d+\.\d+)\)\]"
    if len(turns) != 5:
        reasons.append("触屏遮挡与轻转记录须各五趟")
    for i, line in enumerate(turns):
        match = re.fullmatch(rf"TOUCH {i} default {rect} after {rect}", line)
        if not match:
            reasons.append("触屏转镜记录顺序或格式不符")
            break
        x, y, w, h, left, top, right_width, right_height = map(float, match.groups())
        if not (w > 0 and h > 0 and x + w <= 1280 and y + h <= canvas
                and right_width > 0 and right_height > 0 and left + right_width <= 1280
                and top + right_height <= canvas and left > x + w
                and abs(w - expected_width) <= 2 and abs(right_width - expected_width) <= 2):
            reasons.append("触屏相纸转镜前后投影不符")
            break
    events = [line.partition(" default ")[0].partition(" first ")[0]
              for line in lines if line.startswith(("TOUCH ", "ROUTE 沙发 "))]
    if events != [event for i in range(5) for event in (f"TOUCH {i}", f"ROUTE 沙发 {i}")]:
        reasons.append("触屏遮挡和沙发接话未逐趟对应")
    pattern = (r"SQUARE \[P: \(0\.0, 0\.0\), S: \(1280\.0, 1280\.0\)\] "
               r"default \[P: \((-\d+\.\d+), (\d+\.\d+)\), S: \((\d+\.\d+), (\d+\.\d+)\)\] "
               r"after \[P: \((\d+\.\d+), (\d+\.\d+)\), S: \((\d+\.\d+), (\d+\.\d+)\)\]")
    match = re.fullmatch(pattern, square[0]) if len(square) == 1 else None
    if not match:
        reasons.append("缺少方形触控与轻转记录")
        return
    x, y, w, h, left, top, width, height = map(float, match.groups())
    if not (w > 0 and h > 0 and x + w <= 0 and y + h <= 1280 and width > 0 and height > 0
            and left + width <= 1280 and top + height <= 1280
            and abs(w - 102) <= 2 and abs(width - 104) <= 2):
        reasons.append("方形画幅相纸出画或转入画内证据不符")


# 原专测的最少断言数。新用例可增加覆盖，不能只剩成功尾行。
INTEGRATION_MINIMUM = {
    "autonomous_daily_05": 208, "autonomous_daily_outdoors": 219,
    "breakfast_stall": 358, "fridge_last_three": 223,
    "garden_window_visitors": 152, "river_exchange": 627, "stair_walk_substeps": 1457,
}


def check_integration(run, project, record, lines, matches, reasons):
    name = record["key"]
    app = project / "builds/verify" / FOLDERS.get(name, "snow_" + name) / "appdata"
    if record.get("appdata") != str(app):
        reasons.append("专项临时用户目录不符")
    if len(matches) != 1:
        reasons.append("专项成功汇总不唯一")
        return
    summary = matches[0]
    total = int(re.search(r"(?<=checks=)\d+|(?<= )\d+(?= checks)", summary)[0])
    if total < INTEGRATION_MINIMUM[name] or lines[-1] != summary:
        reasons.append("专项断言不足或汇总后仍有输出")
    if name == "fridge_last_three" and sum(x.startswith("PASS ") for x in lines) != total:
        reasons.append("冰箱逐条检查与汇总不符")
    if name.startswith("autonomous_daily_"):
        samples = [x for x in lines if x.startswith("SAMPLE ")]
        outdoor = name == "autonomous_daily_outdoors"
        required = (["manual_outdoor", "autosave_outdoor", "walkaway approach", "walkaway window",
                     "walkaway return", "interruptions", "cross"] if outdoor else
                    ["bibi_read", "bobo_kitchen", "banban_pad", "hide_seek", "nobi_play",
                     "autosave_away", "manual_save_audit"])
        if (len(samples) != int(summary.split("samples=")[1]) or len(samples) < (13 if outdoor else 7)
                or any(sum(x.startswith("SAMPLE " + tag + " ") for x in samples) != 1 for tag in required)):
            reasons.append("自主活动样本缺失或重复")
    if name == "stair_walk_substeps":
        check_series(lines, reasons, "WALK", [
            rf"WALK mode=normal {direction} frames=[1-9]\d* subticks=[1-9]\d* crossings=5 worst_landing=0\.0+ .*"
            for direction in ("下楼 2→1", "上楼 1→2")])
    if name == "garden_window_visitors":
        try:
            report = json.loads((run / "visitor_test_report.json").read_text("utf8"))
            sections = report["sections"]
            names = ("environment garden_boundaries garden_continuous_routes garden_low_frame_pause "
                     "garden_yield_collision_photo garden_save_scene_switch window_contract_material_isolation "
                     "window_schedule_day_night window_motion_30s window_pause_quiet_cleanup source_after_all").split()
            if (report["checks"] != total or report["failures"] != 0 or report["display"] != "headless"
                    or report["audio"] != "Dummy" or Path(report["project"]) != project
                    or app not in Path(report["user_data_dir"]).parents
                    or [s["name"] for s in sections] != names
                    or sum(s["checks"] for s in sections) != total
                    or any(s["failures"] != 0 or s["checks"] <= 0 for s in sections)
                    or not report["metrics"] or report["metrics"] != json.loads(summary.split("metrics=", 1)[1])):
                reasons.append("花园与观景窗分项、隔离路径或实测指标不符")
            check_series(lines, reasons, "VISITOR_SECTION", [
                rf"VISITOR_SECTION {s['name']} checks={s['checks']} failures=0(?: .*)?" for s in sections])
        except (ValueError, OSError, TypeError, KeyError):
            reasons.append("花园与观景窗独立报告缺失或不可读")


def judge(run, record, *, project=None):
    key = record["key"]
    name = key.split(".")[0]
    project = project if project is not None else project_for(run, key)
    reasons = []
    normal, variants = plan({name}, set(CASES))
    if key not in normal + variants:
        reasons.append("未登记的用例或变体 " + key)
    elif "command" in record:
        expected = [*HEADLESS, "--path", str(project), "--log-file", str(run / (key + ".engine.log")),
                    "--script", "res://tests/snow_" + name + ".gd"]
        args = user_args(run, key)
        if args:
            expected.extend(["--", *args])
        if record["command"][1:] != expected or record["log"] != key + ".log":
            reasons.append("实际命令、快照路径或日志与登记不符")
    try:
        source = (run / record["log"]).read_text(encoding="utf8")
    except (OSError, UnicodeError):
        source = ""
        reasons.append("日志缺失或无法读取")
    lines = source.splitlines()
    if record.get("fixture_error"):
        reasons.append(record["fixture_error"])
    if record.get("code") is None:
        reasons.append("未取得进程退出码")
    elif record["code"] != 0:
        reasons.append(f"退出码 {record['code']}")
    if record.get("error"):
        reasons.append(record["error"])
    if record.get("summary_exit"):
        reasons.append("旧版代为结束，缺少实际退出码")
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
    pattern = re.compile(SPECIAL.get(key, SPECIAL.get(name, COUNT)))
    matches = [line for line in lines if pattern.search(line)]
    if key in INTEGRATION_MINIMUM:
        check_integration(run, project, record, lines, matches, reasons)
    if name == "nye_snap":
        check_sources(project, SNAP_SOURCES, reasons)
        rows = [line for line in lines if line.startswith("PASS ")]
        slots = [line for line in rows if line.startswith("PASS 六槽独有缺图号 ")]
        collision = "PASS 旧主线单照与日常无摘要照同号，拒读且原片和六槽不变"
        if (len(rows) != 30 or slots != [f"PASS 六槽独有缺图号 {i}" for i in range(6)]
                or rows[-1] != collision or rows.count(collision) != 1):
            reasons.append("取号断言数量、六槽顺序或旧单照冲突证据不符")
        check_series(lines, reasons, "SLOTS", [r"SLOTS count=6 photos_each=41 bytes=[1-9]\d*"])
        check_series(lines, reasons, "TIMING", [
            rf"TIMING {stage} us first=\d+ p50=\d+ p95=\d+ max=\d+"
            for stage in ("read_hash", "pick", "save_diary")])
        summaries = [line for line in lines if line.lstrip().startswith("SNOW_NYE_SNAP")]
        if len(summaries) != 1 or summaries != matches or (matches and any(
                lines.index(matches[0]) < i for i, line in enumerate(lines)
                if line.startswith(("PASS ", "SLOTS ", "TIMING ")))):
            reasons.append("取号汇总混入坏槽、重复或顺序不符")
    if name == "companions":
        check_sources(project, {"tests/snow_companions.gd": COMPANIONS_SCRIPT_SHA256}, reasons)
        close = [line for line in lines if line.lstrip().startswith("PANEL_CLOSE")]
        if len(close) != 1 or not re.fullmatch(
                r"PANEL_CLOSE frames=(?:[1-9]|[1-9]\d|1[01]\d|120) elapsed=(?:0\.\d+|1(?:\.0+)?) "
                r"blocked=true closed=true clean_release=true", close[0]):
            reasons.append("侧页退场、误按拦截或跨回调松手记录缺失或不符")
        elif matches and lines.index(close[0]) >= lines.index(matches[0]):
            reasons.append("侧页退场记录晚于汇总")
    if name == "nye_idle":
        check_idle(project, key, lines, reasons)
    if name == "nye_wall":
        check_sources(project, {"tests/snow_nye_wall.gd": WALL_SCRIPT_SHA256,
                                "snow_street/photo_wall_view.gd": WALL_VIEW_SHA256}, reasons)
        if sum(line.startswith("PASS ") for line in lines) != 118:
            reasons.append("照片墙 118 条断言记录不完整")
        check_wall(lines, reasons)
    if name == "family_tracks":
        check_sources(project, {"tests/snow_family_tracks.gd": FAMILY_TRACKS_SHA256,
                                **TRACK_SNOW_SOURCES}, reasons)
        if sum(line.startswith("PASS ") for line in lines) != 181:
            reasons.append("寻迹 181 条断言记录不完整")
        check_family_tracks(lines, reasons)
    if name in ("tracks_walk", "nye_tracks_turn"):
        check_sources(project, TRACK_SOURCES, reasons)
        if name == "nye_tracks_turn":
            check_sources(project, {"tests/snow_nye_tracks_turn.gd": TURN_SCRIPT_SHA256}, reasons)
        check_tracks_walk(lines, reasons, key)
    if name == "nye_concert_stage":
        check_concert(lines, reasons)
    if name == "nye_supper":
        check_supper(lines, reasons, key)
    if name == "nye_meal" and matches:
        # 仅低余额分支返回三次，托买及默认分支一次，其余分支不走系统返回。
        variant = key.partition(".")[2]
        flags = MEAL_VARIANTS.get(variant, [])
        direct = {"--busy", "--interrupt", "--scope", "--cook"}
        returns = 3 if variant == "low" else int(not direct.intersection(flags))
        if f", {returns} returns," not in matches[0]:
            reasons.append("首餐分支返回次数不符")
        if "--cook" in flags:
            cancel = "--cancel" in flags
            milk = int(not cancel)
            expected_bill = (f"NC022 cancel={str(cancel).lower()} price={4 + 4 * milk} "
                             f"stock=[0, {milk}, 0] runner={milk}")
            bills = [line for line in lines if line.startswith("NC022 ")]
            if bills != [expected_bill] or lines.index(expected_bill) > lines.index(matches[0]):
                reasons.append("NC022 结算记录缺失、重复或与分支不符")
    if len(matches) > 1:
        reasons.append("存在多条成功汇总，需复核")
    if not matches and not reasons:
        reasons.append("无有效成功汇总或检查数量为零")
    if not source.startswith("Godot Engine v4.8."):
        reasons.append("日志缺少 Godot 4.8 版本")
    checks = EXTRA.get(key, EXTRA.get(name, []))
    if name in ("open_shop", "shop_walk", "shop_glass", "wash", "chestnut"):
        checks = checks + ["^RESULT: PASS$"]
    for proof in checks:
        if not re.search(proof, source, re.M):
            reasons.append("缺少证据 " + proof)
    if name == "jan_garden_pass":
        check_series(lines, reasons, "GARDEN_PASS_MODE", [r"GARDEN_PASS_MODE candidate godot=4\.8.+ user=.+"])
        check_series(lines, reasons, "CLEARANCE", [
            rf"CLEARANCE {kind}=-?[0-9.]+ \(.+\)" for kind in
            ("min_party_crown", "min_target_crown", "min_target_trunk_plus_body", "min_leaving_body")])
        if sum(line.startswith("PASS ") for line in lines) != 97:
            reasons.append("静雪花园 97 条断言记录不完整")
        if "EVIDENCE 隔离截图=未测 程序覆盖=已测 独立实走=仅无头模拟 真机=未测" not in lines:
            reasons.append("缺少无头通行检查的未测说明")
    if name == "window_photo_ui":
        check_series(lines, reasons, "WINDOW_HUD", [
            r"WINDOW_HUD desc=只拍窗外风景 buttons=2 ui_rects=2 occupy_all=[0-9.]+% buttons=[0-9.]+% shutter=[0-9.]+%"])
    if name == "save_same_mode":
        check_same_mode(lines, reasons)
    gaps = [line.strip() for line in lines if GAP.search(line)]
    if record.get("code") is None:
        gaps.append("进程退出状态未测")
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
    rows = [r if "judge_error" in r else review_result(run, r)
            for r in sorted(results, key=lambda r: r["key"])]
    counts = Counter(row["status"] for row in rows)
    missing = sorted(set(manifest["keys"]) - {row["key"] for row in rows})
    duplicates = [key for key, total in Counter(r["key"] for r in rows).items() if total != 1]
    unexpected = sorted({r["key"] for r in rows} - set(manifest["keys"]))
    invalid = missing + manifest["pending"] + duplicates + unexpected
    if "stopped" in manifest:
        invalid.append(manifest["stopped"])
    dump(run / "report.json", dict(counts=counts, missing=missing, invalid=invalid, manifest=manifest, results=rows))
    md = ["# 圣诞篇与日常小家独立无头回归", "", f"Godot {manifest['version']}，headless，Dummy。"
          f"共 {len(rows)} 次执行，覆盖 {len({x['key'].split('.')[0] for x in rows})} 个脚本。"
          f"通过 {counts['PASS']}，部分覆盖 {counts['PARTIAL']}，失败或受阻 {counts['FAIL']}，"
          f"另有 {len(manifest['skipped'])} 个脚本不在本套件内。", "",
          "通过仅指脚本实际验证的无头断言。截图、实机触屏、听感、出包和跨进程专项另验。"
          "原始命令、隔离路径、脚本摘要和用例自报的未测项见 [完整报告](report.json)。", ""]
    for key, why in manifest.get("render_only", {}).items():
        md += [f"snow_{key}.gd　{why}", ""]
    if "stopped" in manifest:
        md += [f"批次中止 {manifest['stopped']}，未启动 {len(manifest['not_started'])} 项。", ""]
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

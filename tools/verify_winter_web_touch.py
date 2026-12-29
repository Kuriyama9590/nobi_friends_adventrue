"""T006 Chromium 横屏触控验收。依赖与 verify_winter_web.py 相同。

python -B -X utf8 tools/verify_winter_web_touch.py --site game/builds/web-work/web-20261229-131524/site --output game/builds/verify/qa29-web

只在不可见隔离环境运行。0 自动证据齐全，1 失败，2 缺证据。实机手感仍需人工复核。
"""

import argparse
import base64
from datetime import datetime
from io import BytesIO
import math
import os
from pathlib import Path
import re
import tempfile
import time

from PIL import Image, ImageChops, ImageStat
from playwright.sync_api import sync_playwright

if __package__:
    from . import verify_winter_web as web
else:
    import verify_winter_web as web


# 见横屏操作/调整后.png、菜单拍照.png。1440×648，DPR=1，Godot 逻辑高 800。
SIZE = (1440, 648)
STICK = (216, 485)
ACTION = (1169, 493)
RUN = (1274, 493)
MENU, PHOTO, CLOSE = (130, 46), (814, 91), (1097, 91)
SETTINGS, SAVE = (947, 91), (748, 243)
CHECKS = ("touch", "landscape", "controls", "menu_hidden", "close", "photo_close",
          "photo", "walk_input", "walk_position", "run_input", "run_position",
          "release", "speed", "interaction")


def ring(image, center, radius, color="b57a28"):
    """在圆周各方向检查描边，允许约两像素的缩放取整误差。"""
    target = bytes.fromhex(color)
    hits = 0
    for i in range(72):
        angle = math.tau * i / 72
        for r in range(radius - 2, radius + 3):
            point = (round(center[0] + r * math.cos(angle)), round(center[1] + r * math.sin(angle)))
            pixel = image.getpixel(point)
            if max(abs(a-b) for a, b in zip(pixel, target)) <= 31:
                hits += 1
                break
    return round(hits / 72, 3)


def count(image, center, r, color, tolerance=14):
    x, y = center
    return web.green(image, (x-r, y-r, x+r, y+r), color, tolerance)


def controls(image):
    if image.size != SIZE:
        raise web.EvidenceMissing(f"横屏截图尺寸为 {image.size}")
    return {
        "stick_ring": ring(image, STICK, 99), "knob": count(image, STICK, 34, "fff6e2"),
        "action_ring": ring(image, ACTION, 43), "action": count(image, ACTION, 40, "245c4f"),
        "run_ring": ring(image, RUN, 43), "run": count(image, RUN, 40, "b8323c"),
    }


def idle(stats):
    return (min(stats["stick_ring"], stats["action_ring"], stats["run_ring"]) >= .65
            and stats["knob"] > 1500 and stats["action"] > 1800 and stats["run"] > 1800)


def hidden(stats):
    return max(stats["stick_ring"], stats["action_ring"], stats["run_ring"]) < .25


def menu_visible(image):
    return (count(image, PHOTO, 25, "f3e4c8") > 900
            and count(image, CLOSE, 25, "28594c") > 900
            and web.green(image, (310, 170, 620, 410), "28594c") > 35000)


def scene_delta(first, second):
    # 排除左上角时钟、两侧触控区和临时提示。仅作画面变化旁证。
    box = (350, 170, 1070, 590)
    diff = ImageChops.difference(first.crop(box), second.crop(box))
    return round(sum(ImageStat.Stat(diff).mean) / 3, 2)


# 只查本轮隔离 profile 的相册文件。只有与落盘索引匹配的照片才导出到证据目录。
ALBUM = r"""async id => {
    const read = req => new Promise((resolve, reject) => {
        req.onsuccess = () => resolve(req.result);
        req.onerror = () => reject(req.error);
        req.onupgradeneeded = () => req.transaction.abort();
    });
    if (!(await indexedDB.databases()).some(db => db.name === '/userfs')) return null;
    const db = await read(indexedDB.open('/userfs'));
    try {
        const store = db.transaction('FILE_DATA', 'readonly').objectStore('FILE_DATA');
        const keys = (await read(store.getAllKeys())).filter(k => /\/winter_album\/\d+\.png$/.test(k));
        if (id === null) return keys.map(k => k.split('/').pop());
        const target = keys.filter(k => k.endsWith('/winter_album/' + id + '.png'));
        if (target.length !== 1) return null;
        const bytes = (await read(store.get(target[0]))).contents;
        if (!bytes || bytes.byteLength > 16000000) return null;
        return await new Promise((resolve,reject) => {
            const reader = new FileReader();
            reader.onload = () => resolve(reader.result.split(',')[1]);
            reader.onerror = () => reject(reader.error);
            reader.readAsDataURL(new Blob([bytes], {type:'image/png'}));
        });
    } finally { db.close(); }
}"""


class TouchCheck(web.Check):
    def __init__(self, output, site, legacy):
        super().__init__(output, "touch", site, "chromium", legacy)
        self.data.update(network_mode="direct", audio="--mute-audio", gestures=[],
                         reference_centers={"stick": STICK, "action": ACTION, "run": RUN},
                         touch_frames=[], release_samples={})
        self.data["checks"].update(dict.fromkeys(CHECKS, "未测"))

    def frame(self, label, page=None):
        image = super().frame(label, page)
        self.data["touch_frames"].append(dict(self.stamp(), file=self.data["frames"][-1],
                                              size=image.size))
        return image

    def click(self, x, y, pause=1300):
        # 父类的标题、日常书签、报名也走触摸屏，禁止降级为鼠标。
        self.data["actions"].append(dict(self.stamp(), tap=[x, y]))
        self.page.touchscreen.tap(x, y)
        self.page.wait_for_timeout(pause)

    def result(self, key, evidence, ok):
        self.mark(key, evidence, "通过" if ok else "缺证据")

    def wait_image(self, label, predicate, seconds=12):
        until = time.monotonic() + seconds
        while True:
            image = self.frame(label)
            if predicate(image):
                return image
            if time.monotonic() >= until:
                raise web.EvidenceMissing(f"{label} 等待画面超时")
            self.page.wait_for_timeout(900)

    def landscape(self):
        self.stage("landscape")
        self.page.set_viewport_size({"width": SIZE[0], "height": SIZE[1]})
        self.page.wait_for_timeout(1800)
        box = self.page.locator("canvas").first.bounding_box()
        if not box or any(abs(box[k]-v) > 1 for k, v in zip(("x", "y", "width", "height"), (0, 0, *SIZE))):
            raise web.EvidenceMissing(f"横屏画布尺寸异常 {box}")
        self.mark("landscape", box)
        self.stage("controls")
        try:
            image = self.wait_image("kitchen-wide", lambda im: idle(controls(im)))
        except web.EvidenceMissing:
            last = self.frame("controls-unconfirmed")
            self.result("controls", controls(last) if last.size == SIZE else {"size": last.size}, False)
            raise
        self.mark("controls", controls(image))
        return image

    def open_menu(self, label):
        self.stage(label)
        self.click(*MENU)
        image = self.wait_image(label, menu_visible)
        stats = controls(image)
        if not hidden(stats):
            self.mark("menu_hidden", stats, "失败")
        elif self.data["checks"]["menu_hidden"] == "未测":
            self.mark("menu_hidden", stats)

    def return_to_game(self, label):
        return self.wait_image(label, lambda im: not menu_visible(im) and idle(controls(im)))

    def checkpoint(self, label):
        """真实点按菜单保存，用手动档固定本次相片索引和主角坐标。"""
        prior = web.records(self.page)
        self.open_menu(label + "-menu")
        self.click(*SETTINGS)
        self.wait_image(label + "-settings", lambda im: count(im, SAVE, 25, "28594c") > 1000)
        self.stage(label + "-save")
        self.click(*SAVE, pause=200)
        rows = self.wait_db(label, lambda r: r.get(web.MANUAL, {}).get("rev", 0)
                            > web.latest(prior).get("rev", 0))
        self.frame(label + "-saved")
        self.click(*CLOSE)
        self.return_to_game(label + "-return")
        return rows[web.MANUAL]

    def photo_evidence(self, before, saved, reference):
        rows = self.page.evaluate(web.READ_DB)
        cfg = next((r["cfg"] for r in rows if r["key"].endswith("/" + web.MANUAL)), "")
        entry = re.search(r'"photos"\s*:\s*\[\s*\{([^{}]+)\}', cfg)
        photo_id = re.search(r'"id"\s*:\s*"(\d+)"', entry[1]) if entry else None
        label = re.search(r'"label"\s*:\s*"([^"\r\n]+)"', entry[1]) if entry else None
        if not photo_id or not label or web.actor(cfg)["rev"] != saved["rev"]:
            self.result("photo", "未在对应手动档中读到新增相片索引", False)
            return
        after = self.page.evaluate(ALBUM, None)
        data = self.page.evaluate(ALBUM, photo_id[1])
        if before is None or after is None or not data:
            self.result("photo", "相册 PNG 未完整落盘", False)
            return
        raw = base64.b64decode(data, validate=True)
        with Image.open(BytesIO(raw)) as source:
            if source.format != "PNG" or source.size != SIZE:
                self.result("photo", {"format": source.format, "size": source.size}, False)
                return
            photo = source.convert("RGB")
        (self.out / "album.png").write_bytes(raw)
        stats = controls(photo)
        diff = scene_delta(reference, photo)
        evidence = {"file": "album.png", "label": label[1], "id": photo_id[1],
                    "before": before, "after": after, "hud": stats, "scene_delta": diff}
        ok = (not before and after == [photo_id[1] + ".png"] and hidden(stats)
              and not menu_visible(photo) and diff < 30 and photo.convert("L").getextrema()[1] > 80)
        self.result("photo", evidence, ok)

    def photograph(self, kitchen):
        self.open_menu("menu")
        self.click(*CLOSE)
        closed = self.return_to_game("menu-closed")
        difference = scene_delta(kitchen, closed)
        self.result("close", {"hud": controls(closed), "scene_delta": difference}, difference < 30)
        before = self.page.evaluate(ALBUM, None)
        self.open_menu("photo-menu")
        self.stage("take_photo")
        self.click(*PHOTO)
        returned = self.return_to_game("photo-return")
        difference = scene_delta(closed, returned)
        self.result("photo_close", {"hud": controls(returned), "scene_delta": difference}, difference < 30)
        saved = self.checkpoint("photo-position")
        self.photo_evidence(before, saved, closed)
        return saved

    def dispatch(self, kind, points):
        touches = [{"id": i + 1, "x": x, "y": y, "radiusX": 3, "radiusY": 3, "force": 1}
                   for i, (x, y) in enumerate(points)]
        self.data["gestures"].append(dict(self.stamp(), event=kind, points=points))
        self.sessions[self.page].send("Input.dispatchTouchEvent", {"type": kind, "touchPoints": touches})

    def drive(self, running, before):
        name = "run" if running else "walk"
        self.stage(name + "_gesture")
        original = self.frame(name + "-before")
        if not idle(controls(original)):
            raise web.EvidenceMissing("操作前未见完整触控区")
        # 从厨房中央先向右走，再向左跑，保持相同摇杆幅度，避开前后的台面。
        direction = -1 if running else 1
        delta = direction * 53
        companion = [RUN] if running else []
        try:
            self.dispatch("touchStart", [STICK])
            if running:
                self.dispatch("touchStart", [STICK, RUN])
            start = time.monotonic()
            self.dispatch("touchMove", [(STICK[0] + delta, STICK[1]), *companion])
            self.page.wait_for_timeout(260)
            active = self.frame(name + "-held")
            remaining = .78 - (time.monotonic() - start)
            if remaining > 0:
                self.page.wait_for_timeout(remaining * 1000)
        finally:
            self.dispatch("touchEnd", [])
        elapsed = time.monotonic() - start
        self.page.wait_for_timeout(650)
        release = self.return_to_game(name + "-released")
        self.data["release_samples"][name] = controls(release)
        knob = (STICK[0] + round(delta * .405), STICK[1])
        active_ink = count(active, knob, 31, "ffe7b5", 11)
        gold = ring(active, RUN, 41, "f2c45a")
        light = count(active, RUN, 36, "d4494e", 10)
        pressed = (gold > .60 and light > 1400) if running else controls(active)["run"] > 1800
        self.result(name + "_input", {"knob_ink": active_ink, "run_gold": gold,
                                     "run_light": light, "held_seconds": round(elapsed, 3)},
                    active_ink > 1200 and pressed)
        after = self.checkpoint(name + "-position")
        dx = (after["p"][0] - before["p"][0]) * direction
        dy = abs(after["p"][1] - before["p"][1])
        ok = (before["zone"] == after["zone"] == 1 and before["selected"] == after["selected"]
              and dx > .15 and dy < .35 and after["rev"] > before["rev"])
        self.result(name + "_position", {"from": before["p"], "to": after["p"], "dx": dx,
                                         "dy": dy, "scene_delta": scene_delta(original, release)}, ok)
        return after, dx / elapsed if ok and elapsed < 1.35 else None

    def interaction(self):
        self.stage("interaction")
        before = self.frame("action-before")
        try:
            self.dispatch("touchStart", [ACTION])
            self.page.wait_for_timeout(400)
            held = self.frame("action-held")
        finally:
            self.dispatch("touchEnd", [])
        self.page.wait_for_timeout(1600)
        after = self.frame("action-after")
        dark = count(held, ACTION, 36, "1f4f44", 6)
        panel = web.green(after, (840, 50, 1380, 600), "fff9ec", 18)
        self.result("interaction", {"pressed_ink": dark, "panel_paper": panel,
                                    "scene_delta": scene_delta(before, after)},
                    dark > 900 and panel > 18000 and not idle(controls(after)))

    def start(self):
        self.stage("touch_setup")
        self.sessions[self.page].send("Emulation.setTouchEmulationEnabled",
                                     {"enabled": True, "maxTouchPoints": 5})
        super().start()
        capability = self.page.evaluate("""() => ({points:navigator.maxTouchPoints,
            touch:'ontouchstart' in window, coarse:matchMedia('(pointer:coarse)').matches})""")
        self.result("touch", capability, capability["points"] >= 2 and capability["touch"])
        kitchen = self.landscape()
        initial = self.photograph(kitchen)
        walked, walk_speed = self.drive(False, initial)
        ran, run_speed = self.drive(True, walked)
        inputs = all(self.data["checks"][key] == "通过" for key in ("run_input", "walk_input"))
        self.result("release", self.data["release_samples"], inputs and all(
            idle(sample) for sample in self.data["release_samples"].values()))
        ratio = run_speed / walk_speed if run_speed and walk_speed else None
        self.result("speed", {"walk_per_wall_second": walk_speed, "run_per_wall_second": run_speed,
                              "ratio": ratio, "end": ran["p"]},
                    ratio is not None and ratio > 1.25 and inputs)
        self.interaction()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--site", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--legacy-wallet", action="store_true", help="仅旧包关闭钱包硬断言")
    args = parser.parse_args()
    site, output = args.site.resolve(), args.output.resolve()
    if site == output or site in output.parents or any(str(p).startswith(("\\\\", "//")) for p in (site, output)):
        parser.error("请使用独立的本地站点和输出目录")
    output.mkdir(parents=True, exist_ok=True)
    run = Path(tempfile.mkdtemp(prefix=datetime.now().strftime("run-%Y%m%d-%H%M%S-touch-"), dir=output))
    check = TouchCheck(run, site, args.legacy_wallet)
    print(run, flush=True)
    check.write()
    try:
        with tempfile.TemporaryDirectory(prefix="winter-touch-") as folder:
            root = Path(folder)
            env = {k: v for k, v in os.environ.items() if k.upper() in {
                "SYSTEMROOT", "WINDIR", "COMSPEC", "PATH", "PATHEXT", "LANG", "TZ",
                "PROCESSOR_ARCHITECTURE", "NUMBER_OF_PROCESSORS",
            }}
            for key in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP", "HOME", "USERPROFILE",
                        "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
                (root / key).mkdir()
                env[key] = str(root / key)
            with web.serve(site, root) as origin, sync_playwright() as pw:
                check.stage("browser_launch")
                check.data["pck_bytes"] = (root / "site" / "index.pck").stat().st_size
                context = pw.chromium.launch_persistent_context(
                    str(root / "profile"), headless=True, channel="chromium", env=env,
                    has_touch=True, viewport={"width": 1280, "height": 800}, device_scale_factor=1,
                    locale="zh-CN", timezone_id="Asia/Shanghai", service_workers="block",
                    accept_downloads=False, ignore_default_args=web.IGNORE_BACKGROUND_ARGS,
                    args=["--mute-audio", "--no-first-run", "--disable-background-networking",
                          "--disable-sync", "--disable-extensions", "--disable-quic",
                          "--proxy-server=" + origin, "--proxy-bypass-list=<-loopback>;" + origin,
                          "--force-webrtc-ip-handling-policy=disable_non_proxied_udp",
                          "--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1",
                          "--enable-unsafe-swiftshader"])
                try:
                    check.run(context, origin)
                    check.stage("close")
                finally:
                    context.close()
    except web.EvidenceMissing as exc:
        check.data["missing"] = dict(check.stamp(), message=str(exc))
    except Exception as exc:
        check.log("runner", type(exc).__name__, exc, True)
    check.stage("wallet_audit")
    check.audit_wallet()
    states = check.data["checks"].values()
    failed = check.data["errors"] or "失败" in states
    incomplete = "missing" in check.data or any(s in ("缺证据", "未测") for s in states)
    code = 1 if failed else 2 if incomplete else 0
    check.data["exit"] = code
    check.write()
    print("T006_TOUCH", code, run / "summary.json", flush=True)
    return code


if __name__ == "__main__":
    raise SystemExit(main())

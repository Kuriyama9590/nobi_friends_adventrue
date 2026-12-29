"""T006 桌面网页验收。需要 Pillow、Playwright 和已安装的对应浏览器。

python -X utf8 tools/verify_winter_web.py --site game/builds/web-work/web-20261229-130214/site --output game/builds/verify/qa29-web --phase full --browser chromium

仅在隔离环境执行。smoke 到首次报名后的厨房为止。退出码 0 表示所选范围
已有自动证据，1 表示错误或失败，2 表示证据不足。场景画质仍需独立看图。
旧包可加 --legacy-wallet。模拟冻结单独记录，不替代真实标签页可见性。
Chromium 默认不启用 Playwright 请求拦截。加 --chromium-route 做同包对照。
"""

import argparse
from contextlib import contextmanager
from datetime import datetime
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from io import BytesIO
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
from threading import Thread
import time
from urllib.parse import urlsplit

from PIL import Image
from playwright.sync_api import TimeoutError as PlaywrightTimeout
from playwright.sync_api import sync_playwright


ASSETS = {
    "index.html", "index.js", "index.wasm", "index.pck", "index.png",
    "index.icon.png", "index.apple-touch-icon.png", "index.audio.worklet.js",
    "index.audio.position.worklet.js",
}
LOCK = "另一页正在使用存档。请先关闭那一页，再刷新。"
SAVED = "进度已保存在这个浏览器里"
MANUAL = "winter_life_1.daily.cfg"
PLAYER = "winter_player.cfg"
COMMON = ("title", "daily", "registration", "offline_player", "kitchen")
FULL = ("street", "manual", "save_notice", "second_page", "background",
        "foreground", "background_autosave", "reload", "continue")
EXPECTED_WALLET = {"bag.version": 2, "bag.money": 150, "purse.version": 2, "purse.coins": 150}
IGNORE_BACKGROUND_ARGS = ["--disable-backgrounding-occluded-windows",
                          "--disable-renderer-backgrounding", "--disable-background-timer-throttling"]


@contextmanager
def chromium_tabs(pw, root, env, args):
    """Playwright 常规启动会为每页强制模拟焦点，真实切页仍保持 visible。

    仅连接本次临时目录新启动的无头浏览器。no_defaults 禁用该模拟，不改写 DOM 可见性。
    """
    profile = root / "tabs"
    profile.mkdir()
    cmd = [pw.chromium.executable_path, "--headless=new", "--no-default-browser-check",
           "--remote-debugging-address=127.0.0.1", "--remote-debugging-port=0",
           "--user-data-dir=" + str(profile), "--window-size=1280,888", "--lang=zh-CN",
           "--force-device-scale-factor=1", "--disable-component-update",
           "--disable-features=Translate,OptimizationHints", *args, "about:blank"]
    proc = subprocess.Popen(cmd, env=env, cwd=root, stdin=subprocess.DEVNULL,
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    browser = None
    try:
        active = profile / "DevToolsActivePort"
        deadline = time.monotonic() + 20
        while proc.poll() is None and time.monotonic() < deadline:
            if active.is_file():
                lines = active.read_text("ascii").splitlines()
                if (len(lines) == 2 and lines[0].isdecimal()
                        and re.fullmatch("/devtools/browser/[0-9a-fA-F-]+", lines[1])):
                    break
            time.sleep(.1)
        else:
            raise RuntimeError("未能连接本轮独立的无头 Chromium")
        browser = pw.chromium.connect_over_cdp("ws://127.0.0.1:" + lines[0] + lines[1],
                                              is_local=True, no_defaults=True, timeout=15000)
        context, = browser.contexts
        page, = context.pages
        if page.url != "about:blank":
            raise RuntimeError("隔离浏览器初始页不符")
        page.set_viewport_size({"width": 1280, "height": 800})
        yield context
    finally:
        if browser and browser.is_connected():
            try:
                browser.new_browser_cdp_session().send("Browser.close")
            except Exception:
                pass  # 关进程时连接可能先于 CDP 的回执断开。
        try:
            proc.wait(timeout=10 if browser else 1)
        except subprocess.TimeoutExpired:
            proc.terminate()
            proc.wait(timeout=8)

# WebKit 没有跨平台的 --mute-audio。让 Godot 在检测音频驱动时看到无 Web Audio，
# 同时禁用媒体播放。空白页预检失败时不访问游戏，所有新文档都重新执行。
SILENCE = """
(() => {
    for (const key of ['AudioContext', 'webkitAudioContext']) {
        Object.defineProperty(window, key, {value:undefined, writable:false, configurable:false});
    }
    Object.defineProperty(HTMLMediaElement.prototype, 'play', {
        value:() => Promise.reject(new DOMException('Audio disabled', 'NotAllowedError')),
        writable:false, configurable:false
    });
})()
"""
SILENT = """() => ['AudioContext', 'webkitAudioContext'].every(key => {
    const d = Object.getOwnPropertyDescriptor(window,key);
    return d && !d.writable && !d.configurable && window[key] === undefined;
}) && Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype,'play')?.configurable === false"""

WEBKIT_OBSERVE = """(() => {
    for (const name of ['webglcontextlost','webglcontextrestored','webglcontextcreationerror']) {
        document.addEventListener(name, event => {
            if (event.isTrusted) console.info('T006 WebGL', name, event.statusMessage || '');
        }, {capture:true, passive:true});
    }
})()"""
WEBKIT_CAPABILITIES = """() => {
    return {maxTouchPoints:navigator.maxTouchPoints, touchEvents:'ontouchstart' in window,
            coarse:matchMedia('(pointer:coarse)').matches, hover:matchMedia('(hover:hover)').matches,
            webgl2API:typeof WebGL2RenderingContext !== 'undefined'};
}"""
WEBKIT_STATUS = """readContext => {
    const canvas = document.querySelector('canvas');
    const state = {ready:document.readyState, visibility:document.visibilityState,
        status:document.querySelector('#status-notice')?.innerText?.slice(0,300),
        note:document.querySelector('#winter-note')?.innerText?.slice(0,300),
        canvas:canvas && [canvas.width,canvas.height]};
    if (!canvas || !readContext) return state;
    const gl = canvas.getContext('webgl2');
    state.webgl2 = !!gl;
    if (!gl) return state;
    state.lost = gl.isContextLost();
    if (!state.lost) {
        for (const name of ['VENDOR','RENDERER','VERSION','SHADING_LANGUAGE_VERSION',
                            'MAX_TEXTURE_SIZE','MAX_RENDERBUFFER_SIZE','MAX_SAMPLES',
                            'MAX_VERTEX_ATTRIBS','MAX_COMBINED_TEXTURE_IMAGE_UNITS']) {
            state[name] = gl.getParameter(gl[name]);
        }
        state.buffer = [gl.drawingBufferWidth,gl.drawingBufferHeight];
    }
    return state;
}"""


class Handler(SimpleHTTPRequestHandler):
    extensions_map = {**SimpleHTTPRequestHandler.extensions_map, ".wasm": "application/wasm",
                      ".js": "text/javascript", ".pck": "application/octet-stream"}

    def log_message(self, *args):
        pass

    def send_head(self):
        # 也作为 Chromium 非本站请求的拒绝端点。拒绝代理的绝对 URL，绝不转发。
        authority = f"127.0.0.1:{self.server.server_port}"
        if (self.headers.get_all("Host") != [authority]
                or self.requestline.split()[1] != self.path
                or self.path not in {"/" + name for name in ASSETS}
                or self.headers.get_all("Origin", []) not in ([], ["http://" + authority])
                or self.headers.get_all("Sec-Fetch-Site", []) not in ([], ["none"], ["same-origin"])):
            self.send_error(403)
            return None
        return super().send_head()

    def do_CONNECT(self):
        self.send_error(403)

    def end_headers(self):
        self.send_header("Content-Security-Policy",
                         "default-src 'self'; base-uri 'none'; form-action 'none'; object-src 'none'; "
                         "frame-ancestors 'none'; frame-src 'none'; media-src 'none'; "
                         "script-src 'self' 'unsafe-inline' 'unsafe-eval' blob:; worker-src 'self' blob:; "
                         "style-src 'self' 'unsafe-inline'; img-src 'self' blob: data:; "
                         "connect-src 'self' blob: data:")
        self.send_header("Cross-Origin-Resource-Policy", "same-origin")
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


@contextmanager
def serve(site, root):
    copy = root / "site"
    copy.mkdir()
    for name in ASSETS:
        src = site / name
        if src.is_file() and src.resolve().parent == site:
            shutil.copyfile(src, copy / name)
    for name in ("index.html", "index.js", "index.pck", "index.wasm"):
        if not (copy / name).stat().st_size:
            raise ValueError(f"空文件 {name}")
    with ThreadingHTTPServer(("127.0.0.1", 0), partial(Handler, directory=str(copy))) as server:
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield f"http://127.0.0.1:{server.server_port}"
        finally:
            server.shutdown()
            thread.join()


# 仅读已挂载的 IDBFS。禁止因查询而新建库或升级结构。报名只取有效性与分享选择。
READ_DB = r"""
async () => {
    const request = r => new Promise((resolve, reject) => {
        r.onsuccess = () => resolve(r.result);
        r.onerror = () => reject(r.error);
        r.onupgradeneeded = () => r.transaction.abort();
    });
    const rows = [];
    for (const {name} of await indexedDB.databases()) {
        if (name !== '/userfs') continue;
        const db = await request(indexedDB.open(name));
        try {
            if (!db.objectStoreNames.contains('FILE_DATA')) continue;
            const store = db.transaction('FILE_DATA', 'readonly').objectStore('FILE_DATA');
            const keys = (await request(store.getAllKeys())).filter(k =>
                /\/winter_(player|life_1\.daily(\.auto_[ab])?)\.cfg$/.test(k));
            await Promise.all(keys.map(async key => {
                const value = await request(store.get(key));
                const bytes = value.contents;
                const text = new TextDecoder().decode(bytes);
                const row = {db:name, store:'FILE_DATA', key, bytes:bytes.byteLength};
                if (key.endsWith('/winter_player.cfg')) {
                    row.offline = /^id="[^"\r\n]{2,16}"\s*$/m.test(text)
                        && /^share=false\s*$/m.test(text);
                } else row.cfg = text;
                rows.push(row);
            }));
        } finally { db.close(); }
    }
    return rows;
}
"""


def actor(cfg):
    """只解析 people 数组中每个角色第一层的字段，排除待办目的地的 zone。"""
    def integer(key):
        return int(re.search(rf"^{key}=(\d+)\s*$", cfg, re.M)[1])

    selected = integer("selected")
    start = re.search(r"^people=\s*(?:Array\[Dictionary\]\()?\[", cfg, re.M).end()
    people, depth = [], 0
    for match in re.finditer(r'"(?:\\.|[^"\\])*"|[{}\[\]]', cfg[start:]):
        token = match[0]
        if token in ("[", "{"):
            if depth == 0 and token == "{":
                people.append({})
            depth += 1
        elif token in ("]", "}"):
            if depth == 0:
                break
            depth -= 1
        elif depth == 1 and token in ('"zone"', '"p"'):
            tail = cfg[start + match.end():][:100]
            if token == '"zone"':
                people[-1]["zone"] = int(re.match(r"\s*:\s*(\d+)", tail)[1])
            else:
                coords = re.match(r"\s*:\s*Vector2\(([^,]+),\s*([^)]+)\)", tail)
                people[-1]["p"] = [float(coords[1]), float(coords[2])]
    if len(people) != 5 or set(people[selected]) != {"zone", "p"}:
        raise ValueError("无法定位当前角色")
    return dict(people[selected], selected=selected, rev=integer("save_rev"), ms=integer("saved_ms"))


def wallet(cfg):
    # ConfigFile 字典中还嵌有其他 version 和 Vector2 等非 JSON 值，只取指定层。
    def fields(start):
        result = {}
        if start is None or cfg[start:start+1] != "{":
            return result
        depth = 0
        for token in re.finditer(r'"(?:\\.|[^"\\])*"|[{}\[\]()]', cfg[start:]):
            word = token[0]
            if word in ("{", "[", "("):
                depth += 1
            elif word in ("}", "]", ")"):
                depth -= 1
                if depth == 0:
                    break
            elif depth == 1:
                pos = start + token.end()
                sep = re.match(r"\s*:\s*", cfg[pos:pos+100])
                if sep:
                    result[word[1:-1]] = pos + sep.end()
        return result

    def section(key):
        match = re.search(rf"^{key}\s*=\s*", cfg, re.M)
        return fields(match.end() if match else None)

    def number(mapping, key):
        pos = mapping.get(key)
        if pos is not None:
            value = re.match(r"(-?\d+)\s*[,}]", cfg[pos:pos+80])
            if value:
                return int(value[1])
        return None

    bag = section("bag")
    purse = fields(section("days").get("purse"))
    return {"bag.version": number(bag, "version"), "bag.money": number(bag, "money"),
            "purse.version": number(purse, "version"), "purse.coins": number(purse, "coins")}


def records(page):
    rows = {}
    for row in page.evaluate(READ_DB):
        name = row["key"].split("/")[-1]
        if name in rows:
            raise EvidenceMissing("同名存档不唯一")
        rows[name] = row
        if "cfg" in row:
            cfg = row.pop("cfg")
            row["wallet"] = wallet(cfg)
            try:
                row.update(actor(cfg))
            except (ValueError, IndexError, TypeError, AttributeError):
                row["unparsed"] = True
    return rows


def latest(rows):
    return max(rows.values(), key=lambda row: row.get("rev", 0), default={})


def fresh_auto(rows, previous):
    row = latest(rows)
    return (".daily.auto_" in row.get("key", "") and row.get("zone") == 0
            and row.get("rev", 0) > previous.get("rev", 0))


def green(image, box, color, tolerance=13):
    r, g, b = bytes.fromhex(color)
    crop = image.crop(box)
    return sum(n for n, (x, y, z) in crop.getcolors(crop.width * crop.height)
               if max(abs(x-r), abs(y-g), abs(z-b)) <= tolerance)


def mode_top(image):
    # daily_pages.gd 的“直接出发”整行高 84。用实帧定位，避免假设字体行高。
    for y in range(115, 310, 3):
        if green(image, (775, y, 1210, y+2), "306658") > 500:
            return y
    return None


class EvidenceMissing(Exception):
    pass


class Check:
    def __init__(self, output, phase, site, browser, legacy):
        self.out = output
        self.started = time.monotonic()
        self.page = None
        self.browser = browser
        self.step = "setup"
        self.packs = {}
        self.data = {
            "phase": phase, "site": str(site), "checks": {}, "errors": [], "logs": [],
            "browser": browser, "started_at": datetime.now().astimezone().isoformat(),
            "legacy_wallet": legacy, "pck_requests": [], "steps": [],
            "simulation": {"method": "CDP Page.setWebLifecycleState", "status": "未执行"},
            "actions": [], "frames": [], "idb": {}, "visual_review": "未人工复核",
        }
        for key in COMMON + FULL:
            self.data["checks"][key] = "未测" if key in COMMON or phase == "full" else "范围外"

    def stamp(self):
        return {"step": self.step, "seconds": round(time.monotonic() - self.started, 3),
                "time": datetime.now().astimezone().isoformat(timespec="milliseconds")}

    def stage(self, name):
        self.step = name
        self.data["steps"].append(self.stamp())

    def log(self, label, kind, msg, error=False):
        item = dict(self.stamp(), page=label, kind=kind, message=str(msg)[:1200])
        self.data["logs"].append(item)
        if error:
            self.data["errors"].append(item)

    def audit_wallet(self):
        found = []
        for stage, rows in self.data["idb"].items():
            for name, row in rows.items():
                if name != PLAYER:
                    found.append({"stage": stage, "slot": name, "rev": row.get("rev"),
                                  "values": row.get("wallet")})
        bad = [entry for entry in found if entry["values"] != EXPECTED_WALLET]
        status = "旧包仅记录" if self.data["legacy_wallet"] else (
            "失败" if bad else "通过" if found else "缺证据")
        self.mark("wallet", {"expected": EXPECTED_WALLET, "observations": len(found),
                             "mismatches": bad}, status)

    def pack(self, label, event, req, response=None):
        if urlsplit(req.url).path != "/index.pck":
            return
        if req not in self.packs:
            previous = [p for p in self.packs.values()
                        if p["page"] == label and p["load"] == self.load]
            entry = dict(self.stamp(), page=label, load=self.load, method=req.method,
                         resource=req.resource_type, attempt=len(previous)+1,
                         range=req.headers.get("range"), events=[],
                         after_failure=any(p.get("failure") for p in previous))
            self.packs[req] = entry
            self.data["pck_requests"].append(entry)
        entry = self.packs[req]
        detail = dict(self.stamp(), event=event)
        if response is not None:
            detail.update(status=response.status, length=response.headers.get("content-length"),
                          content_range=response.headers.get("content-range"))
        if event == "failed":
            entry["failure"] = req.failure
        if event == "finished":
            entry["finished"] = True
            try:
                detail["body_bytes"] = req.sizes()["responseBodySize"]
            except Exception as exc:
                detail["size_unavailable"] = str(exc)[:300]
        entry["events"].append(detail)

    def trace_chromium_pck(self, context):
        # 用网络层 requestId 区分并发下载、取消后的再次请求和整页刷新。
        trace = self.data["chromium_pck"] = {}
        session = context.new_cdp_session(self.page)

        def started(event):
            if urlsplit(event["request"]["url"]).path != "/index.pck":
                return
            trace[event["requestId"]] = dict(
                self.stamp(), load=self.load, loader=event["loaderId"],
                initiator=event["initiator"].get("type"), resource=event.get("type"),
                network_start=event["timestamp"], received=0)

        def update(event):
            row = trace.get(event["requestId"])
            if row is None:
                return
            if "response" in event:
                res = event["response"]
                headers = {k.lower(): v for k, v in res["headers"].items()}
                row.update(status=res["status"], disk_cache=res.get("fromDiskCache"),
                           content_length=headers.get("content-length"), protocol=res.get("protocol"))
            elif "dataLength" in event:
                row["received"] += event["dataLength"]
            else:
                row["end"] = dict(self.stamp(), network_end=event["timestamp"],
                                  encoded_bytes=event.get("encodedDataLength"),
                                  canceled=event.get("canceled", False), error=event.get("errorText"))
                row["received_site_bytes"] = row["received"] == self.data["pck_bytes"]
                row["terminal_event"] = "loadingFailed" if "errorText" in event else "loadingFinished"
                if event.get("errorText"):
                    self.log("main", "CDP.loadingFailed", [event["requestId"], event["errorText"]], True)

        session.on("Network.requestWillBeSent", started)
        for name in ("responseReceived", "dataReceived", "loadingFinished", "loadingFailed"):
            session.on("Network." + name, update)
        session.send("Network.enable")
        return session

    def activate(self, page, label):
        if self.browser == "chromium":
            session = self.sessions.get(page)
            if session is None:
                session = page.context.new_cdp_session(page)
                self.sessions[page] = session
            session.send("Emulation.setFocusEmulationEnabled", {"enabled": False})
            target = session.send("Target.getTargetInfo")["targetInfo"]["targetId"]
            session.send("Target.activateTarget", {"targetId": target})
            self.log(label, "Target.activateTarget", target)
        page.bring_to_front()

    def observe_visibility(self):
        # 数据只存于本次观察的闭包中。切页结束立即移除监听器，刷新和模拟另计。
        return self.page.evaluate_handle("""() => {
            const events = [];
            const controller = new AbortController();
            for (const name of ['visibilitychange','freeze','resume','focus','blur']) {
                const target = ['focus','blur'].includes(name) ? window : document;
                target.addEventListener(name, event => {
                    if (event.isTrusted && event.target === target) {
                        events.push({name, state:document.visibilityState, focused:document.hasFocus(),
                                     at:performance.now(), trusted:event.isTrusted});
                    }
                }, {signal:controller.signal, passive:true});
            }
            return {events, stop:() => controller.abort()};
        }""")

    @staticmethod
    def stop_observing(observer):
        try:
            return observer.evaluate("o => {o.stop(); return o.events}")
        finally:
            observer.dispose()

    def webkit_status(self, ready=False):
        if self.browser != "webkit":
            return
        state = self.page.evaluate(WEBKIT_STATUS, ready)
        self.data.setdefault("webkit_status", []).append(dict(self.stamp(), **state))
        if state.get("lost"):
            self.log("main", "WebGL", "WebGL2 context lost", True)

    def write(self):
        self.data["seconds"] = round(time.monotonic() - self.started, 2)
        tmp = self.out / "summary.tmp"
        tmp.write_text(json.dumps(self.data, ensure_ascii=False, indent=2), encoding="utf-8")
        tmp.replace(self.out / "summary.json")

    def mark(self, key, evidence, status="通过"):
        self.data["checks"][key] = status
        self.data[key] = evidence
        self.log("check", key, status)
        self.write()
        print(key, status, flush=True)

    def wire(self, page, label):
        def log(kind, msg, error=False):
            self.log(label, kind, msg, error)

        def console(msg):
            expected = label == "second" and msg.text.strip() == LOCK
            fatal = msg.type == "error" or re.search(r"(?i)\b(?:SCRIPT ERROR|ERROR|FATAL):|context lost", msg.text)
            if msg.text.startswith("T006 WebGL "):
                fatal = "webglcontextrestored" not in msg.text
            log(msg.type, msg.text, fatal and not expected)

        page.on("console", console)
        page.on("pageerror", lambda e: log("pageerror", e, True))
        page.on("crash", lambda _: log("crash", "renderer", True))
        def failed(req):
            log("network", [urlsplit(req.url).path, req.failure], True)
            self.pack(label, "failed", req)

        def response(res):
            self.pack(label, "response", res.request, res)
            if res.status >= 400:
                log("HTTP", [res.status, urlsplit(res.url).path], True)

        page.on("request", lambda req: self.pack(label, "request", req))
        page.on("requestfinished", lambda req: self.pack(label, "finished", req))
        page.on("requestfailed", failed)
        page.on("response", response)
        page.on("dialog", lambda d: (log("dialog", d.type, True), d.dismiss()))

    def frame(self, label, page=None):
        name = f"{len(self.data['frames'])+1:02d}-{label}.png"
        raw = (page or self.page).screenshot(path=str(self.out / name), timeout=20000)
        self.data["frames"].append(name)
        return Image.open(BytesIO(raw)).convert("RGB")

    def click(self, x, y, pause=1300):
        self.data["actions"].append([x, y])
        self.log("main", "click", [x, y])
        self.page.locator("canvas").first.click(position={"x": x, "y": y}, delay=100)
        self.page.mouse.move(20, 700)
        self.page.wait_for_timeout(pause)

    def wait_db(self, label, predicate, seconds=60):
        until = time.monotonic() + seconds
        while True:
            rows = records(self.page)
            self.data["idb"][label] = rows
            if predicate(rows):
                return rows
            if time.monotonic() >= until:
                raise EvidenceMissing(f"{label} 未见符合条件的 IndexedDB 记录")
            self.page.wait_for_timeout(1200)

    def title(self, reload=False):
        page = self.page
        self.load = "reload" if reload else "initial"
        self.stage(self.load + "_load")
        self.rendered = False
        if reload:
            page.reload(wait_until="domcontentloaded", timeout=90000)
        else:
            page.goto(self.url, wait_until="domcontentloaded", timeout=90000)
        if self.browser == "webkit":
            self.data.setdefault("webkit_capabilities", {})[self.load] = page.evaluate(WEBKIT_CAPABILITIES)
            self.webkit_status()
        page.wait_for_function("""() => !document.querySelector('#winter-note') &&
            (!document.querySelector('#status') || document.querySelector('#status-notice')?.innerText)""",
                               timeout=240000)
        if page.locator("#status-notice").is_visible():
            raise RuntimeError(page.locator("#status-notice").inner_text())
        self.silent(page)
        box = page.locator("canvas").first.bounding_box()
        if not box or any(abs(box[k]-v) > 1 for k, v in zip(("x","y","width","height"), (0,0,1280,800))):
            raise EvidenceMissing(f"画布尺寸异常 {box}")
        label = "reload" if reload else "title"
        self.stage(label)
        for _ in range(12):
            page.wait_for_timeout(2500)
            image = self.frame(label)
            if green(image, (115,390,450,448), "21594c", 25) > 8500:
                break
        else:
            raise EvidenceMissing("未见标题主按钮")
        self.rendered = True
        self.data.setdefault("pck_timing", {})[self.load] = page.evaluate("""() =>
            performance.getEntriesByType('resource')
                .filter(e => new URL(e.name).pathname === '/index.pck')
                .map(e => ({start:e.startTime, end:e.responseEnd, duration:e.duration,
                    transfer:e.transferSize, encoded:e.encodedBodySize, decoded:e.decodedBodySize,
                    initiator:e.initiatorType, status:e.responseStatus}))""")
        # 首帧证据出现后才读取游戏已经建立的上下文，避免诊断先行占用画布。
        self.webkit_status(ready=True)
        self.stage(label + "_daily")
        self.click(373, 311)
        image = self.frame(label + "-daily")
        if green(image, (290,287,455,340), "d9efdc") < 3200:
            raise EvidenceMissing("日常小家书签没有选中")
        rows = records(page)
        self.data["idb"][label] = rows
        if reload:
            if rows.get(MANUAL) != self.data["manual"] or not rows.get(PLAYER, {}).get("offline"):
                raise EvidenceMissing("刷新后手动档或报名记录不符")
            if green(image, (120,530,445,585), "fff7e6") < 6500:
                raise EvidenceMissing("未见有档时的第三个按钮")
        elif rows:
            raise RuntimeError("临时环境已有玩家数据")
        self.mark(label, self.data["frames"][-1])
        if not reload:
            self.mark("daily", self.data["frames"][-1])
        self.stage("continue" if reload else "registration")
        self.click(282, 419, 4000)
        return latest(rows)

    def start(self):
        self.title()
        for _ in range(10):
            card = self.frame("registration")
            if (green(card, (200,545,395,593), "21594c", 24) > 5300
                    and green(card, (92,182,204,206), "aa2d39", 20) > 900):
                break
            self.page.wait_for_timeout(2200)
        else:
            raise EvidenceMissing("未见报名卡标记和进屋按钮")
        self.mark("registration", self.data["frames"][-1])
        self.stage("submit_registration")
        self.click(300, 570, 3000)
        rows = self.wait_db("registration", lambda r: r.get(PLAYER, {}).get("offline"))
        self.mark("offline_player", rows[PLAYER])
        self.stage("kitchen")
        rows = self.wait_db("kitchen", lambda r: latest(r).get("zone") == 1
                            and math.dist(latest(r)["p"], (14.55, 2.05)) < 3)
        self.frame("kitchen")
        self.mark("kitchen", latest(rows))

    def travel(self):
        self.stage("travel_menu")
        self.click(100, 40)
        self.frame("menu")
        self.click(712, 314, 2200)
        top = mode_top(self.frame("travel"))
        if top is None:
            raise EvidenceMissing("出发菜单未定位到绿色整行")
        # 右栏六个等宽页签的第三项是街坊，下面依次为模式、区域名和家门口。
        self.stage("town_tab")
        self.click(953, top-29)
        tab = self.frame("town")
        if green(tab, (920, top-50, 990, top-7), "e0efde", 9) < 800:
            raise EvidenceMissing("街坊页签没有选中")
        self.stage("walk_to_street")
        self.click(850, top+170, 3000)
        self.frame("walking")
        rows = self.wait_db("street", lambda r: latest(r).get("zone") == 0
                            and latest(r)["rev"] > self.data["kitchen"]["rev"], 150)
        self.frame("street")
        self.mark("street", latest(rows))

    def save(self):
        self.stage("save_menu")
        self.click(100, 40)
        self.click(882, 153)
        self.frame("save-settings")
        self.stage("manual_save")
        self.click(670, 313, 100)
        notice = self.page.locator("#winter-save")
        try:
            notice.filter(has_text=SAVED).wait_for(state="visible", timeout=45000)
            self.frame("save-notice")
            self.mark("save_notice", SAVED)
        except PlaywrightTimeout:
            self.mark("save_notice", notice.all_text_contents(), "缺证据")
        rows = self.wait_db("manual", lambda r: r.get(MANUAL, {}).get("zone") == 0
                            and r[MANUAL]["rev"] > self.data["street"]["rev"])
        self.mark("manual", rows[MANUAL])
        self.stage("close_save_menu")
        self.click(50, 750)
        self.frame("before-background")

    def visibility(self, expected, clock_page, seconds=8):
        deadline = time.monotonic() + seconds
        while True:
            value = self.page.evaluate("document.visibilityState")
            if value == expected or time.monotonic() >= deadline:
                return value
            clock_page.wait_for_timeout(300)

    def simulate(self, context):
        self.stage("simulated_background")
        page = self.page
        prior = records(page)
        self.data["idb"]["before_simulation"] = prior
        sim = self.data["simulation"]
        sim.update(status="缺证据", before=page.evaluate("document.visibilityState"), commands=[])
        session = context.new_cdp_session(page)
        observer = self.observe_visibility()
        try:
            try:
                session.send("Page.setWebLifecycleState", {"state": "frozen"})
                sim["commands"].append(dict(self.stamp(), state="frozen"))
                # 冻结期间不能依赖主页面定时器，也不在冻结页面中求值。
                time.sleep(2)
            finally:
                session.send("Page.setWebLifecycleState", {"state": "active"})
                sim["commands"].append(dict(self.stamp(), state="active"))
        finally:
            session.detach()
        self.stage("simulated_recovery")
        sim["after"] = self.visibility("visible", page)
        sim["events"] = self.stop_observing(observer)
        self.frame("simulated-recovery")
        try:
            saved = self.wait_db("after_simulation", lambda r: fresh_auto(r, latest(prior)), 18)
            sim["auto_rev"] = latest(saved)["rev"]
            if saved.get(MANUAL) == self.data["manual"] and sim["after"] == "visible":
                sim["status"] = "模拟后观察到新自动档"
        except EvidenceMissing as exc:
            sim["missing"] = str(exc)
        self.write()

    def tabs(self, context):
        self.stage("before_background")
        page = self.page
        self.activate(page, "main")
        before = self.visibility("visible", page)
        prior = records(page)
        self.data["idb"]["before_background"] = prior
        self.stage("second_page")
        observer = self.observe_visibility()
        other = context.new_page()
        self.wire(other, "second")
        try:
            self.activate(other, "second")
            other.goto(self.url, wait_until="domcontentloaded", timeout=90000)
            self.silent(other)
            self.stage("real_background")
            self.activate(other, "second")
            hidden = self.visibility("hidden", other)
            notice = other.locator("#status-notice")
            try:
                notice.filter(has_text=LOCK).wait_for(state="visible", timeout=45000)
            except PlaywrightTimeout:
                pass
            other.wait_for_timeout(1500)
            if hidden != "hidden":
                hidden = page.evaluate("document.visibilityState")
            events = observer.evaluate("o => o.events")
            second = other.evaluate("document.visibilityState")
            went_hidden = (before == "visible" and hidden == "hidden" and second == "visible"
                           and any(e["name"] == "visibilitychange" and e["state"] == "hidden"
                                   for e in events))
            self.data["real_visibility"] = {"before": before, "during": hidden, "events": events,
                                            "second": second}
            self.mark("background", [before, hidden], "通过" if went_hidden else "缺证据")
            message = notice.inner_text() if notice.is_visible() else ""
            held = other.evaluate("async () => (await navigator.locks.query()).held.map(x=>x.name)")
            self.frame("second-lock", other)
            self.mark("second_page", [message, held],
                      "通过" if LOCK in message and held.count("winter-save") == 1 else "失败")
            # 锁页和主页同源。切回前只读一次，区分后台已落盘与回前台后才观察到的更新。
            self.data["idb"]["while_second_active"] = records(other)
            self.data["real_visibility"]["auto_advanced_before_return"] = fresh_auto(
                self.data["idb"]["while_second_active"], latest(prior))
            self.stage("real_foreground")
            self.activate(page, "main")
            after = self.visibility("visible", page)
        finally:
            self.data.setdefault("real_visibility", {})["events"] = self.stop_observing(observer)
            other.close()
            self.sessions.pop(other, None)
        real = self.data["real_visibility"]
        real["after"] = after
        returned = went_hidden and after == "visible" and any(
            e["name"] == "visibilitychange" and e["state"] == "visible"
            for e in real["events"][len(events):])
        self.frame("foreground")
        self.mark("foreground", after, "通过" if returned else "缺证据")
        self.stage("background_autosave")
        try:
            saved = self.wait_db("after_background", lambda r: fresh_auto(r, latest(prior)), 40)
            status = "通过" if went_hidden else "缺证据"
            self.mark("background_autosave", latest(saved),
                      status if saved.get(MANUAL) == self.data["manual"] else "失败")
        except EvidenceMissing as exc:
            self.mark("background_autosave", str(exc), "缺证据")
        if not returned and self.browser == "chromium":
            try:
                self.simulate(context)
            except Exception as exc:
                self.log("main", "simulation", exc, True)

    def resume(self):
        old = self.title(reload=True)
        self.page.wait_for_timeout(2500)
        self.frame("continue")
        # 刷新后读到的可能是切后台生成的自动档。保留原手动档，通过真实切页
        # 触发游戏存档，若浏览器没有产生失焦事件则等游戏自身的周期保存。
        self.stage("continue_autosave")
        self.activate(self.page, "main")
        blank = self.page.context.new_page()
        try:
            self.activate(blank, "blank")
            blank.wait_for_timeout(1800)
            self.activate(self.page, "main")
        finally:
            blank.close()
            self.sessions.pop(blank, None)
        rows = self.wait_db("continue", lambda r: fresh_auto(r, old), 150)
        new = latest(rows)
        self.frame("continue-saved")
        ok = (rows.get(MANUAL) == self.data["manual"] and new["zone"] == old["zone"] == 0
              and new["selected"] == old["selected"]
              and math.dist(new["p"], old["p"]) < 8)
        self.mark("continue", [old, new], "通过" if ok else "失败")

    def silent(self, page):
        if self.browser == "webkit" and not page.evaluate(SILENT):
            raise RuntimeError("WebKit 静音预检失败，停止该分支")

    def run(self, context, origin):
        self.url = origin + "/index.html"
        self.load = "initial"
        self.sessions = {}
        self.rendered = False
        def route(request_route):
            target = request_route.request.url
            if target == origin + "/silence-probe":
                request_route.fulfill(status=200, content_type="text/html", body="<!doctype html>")
            elif target.startswith(origin + "/"):
                request_route.continue_()
            else:
                self.log("context", "blocked", "已阻止非本站请求", True)
                request_route.abort()

        if self.data["network_mode"] == "route":
            context.route("**/*", route)
        context.set_default_timeout(20000)
        if self.browser == "webkit":
            self.stage("webkit_silence")
            context.add_init_script(script=SILENCE)
            probe = context.new_page()
            try:
                probe.goto(origin + "/silence-probe", wait_until="domcontentloaded")
                self.silent(probe)
                self.data["silence_preflight"] = True
            finally:
                probe.close()
        self.page = context.pages[0] if context.pages else context.new_page()
        self.wire(self.page, "main")
        if self.browser == "chromium":
            self.sessions[self.page] = self.trace_chromium_pck(context)
        else:
            self.page.add_init_script(script=WEBKIT_OBSERVE)
        try:
            self.start()
            if self.data["phase"] == "full":
                self.travel()
                self.save()
                self.tabs(context)
                self.resume()
        finally:
            try:
                self.webkit_status(self.rendered)
                self.frame("last")
            except Exception as exc:
                self.log("main", "screenshot", exc, True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--site", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--phase", choices=("smoke", "full"), default="full")
    parser.add_argument("--browser", choices=("chromium", "webkit"), default="chromium")
    parser.add_argument("--chromium-route", action="store_true",
                        help="Chromium 对照组，额外启用 Playwright context.route 拦截全部请求")
    parser.add_argument("--legacy-wallet", action="store_true",
                        help="仅旧包使用。记录两个钱包字段，关闭版本 2 和余额 150 的硬断言")
    args = parser.parse_args()
    if args.chromium_route and args.browser != "chromium":
        parser.error("--chromium-route 仅用于 Chromium 对照组")
    site = args.site.resolve()
    output = args.output.resolve()
    if output == site or site in output.parents or any(str(p).startswith(("\\\\", "//")) for p in (site, output)):
        parser.error("请选择独立本地输出目录和本地站点")
    output.mkdir(parents=True, exist_ok=True)
    prefix = datetime.now().strftime("run-%Y%m%d-%H%M%S-") + args.phase + "-"
    run = Path(tempfile.mkdtemp(prefix=prefix, dir=output))
    check = Check(run, args.phase, site, args.browser, args.legacy_wallet)
    check.data["network_mode"] = "route" if args.chromium_route or args.browser == "webkit" else "direct"
    print(run, flush=True)
    check.write()
    try:
        with tempfile.TemporaryDirectory(prefix="winter-web-") as temp:
            root = Path(temp)
            env = {k: v for k, v in os.environ.items() if k.upper() in {
                "SYSTEMROOT", "WINDIR", "COMSPEC", "PATH", "PATHEXT", "LANG", "TZ",
                "PROCESSOR_ARCHITECTURE", "NUMBER_OF_PROCESSORS",
            }}
            for key in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP", "HOME", "USERPROFILE",
                        "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
                folder = root / key
                folder.mkdir()
                env[key] = str(folder)
            with serve(site, root) as origin, sync_playwright() as pw:
                check.stage("browser_launch")
                check.data["pck_bytes"] = (root / "site" / "index.pck").stat().st_size
                options = {}
                if args.browser == "chromium":
                    # 两组共用相同的限制。仅本站直接连接，其他 HTTP(S) 目标（含其他
                    # 回环端口）送回只拒绝代理请求的本机服务器，禁用外部 DNS 和直连 UDP。
                    options.update(channel="chromium", ignore_default_args=IGNORE_BACKGROUND_ARGS, args=[
                        "--mute-audio", "--no-first-run", "--disable-background-networking",
                        "--disable-sync", "--disable-extensions", "--disable-quic",
                        "--proxy-server=" + origin,
                        "--proxy-bypass-list=<-loopback>;" + origin,
                        "--force-webrtc-ip-handling-policy=disable_non_proxied_udp",
                        "--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1",
                        "--enable-unsafe-swiftshader",
                    ])
                    check.data["focus_emulation"] = False
                    check.data["audio"] = "--mute-audio"
                else:
                    check.data["audio"] = "Web Audio disabled, media-src none"
                if args.browser == "chromium":
                    with chromium_tabs(pw, root, env, options["args"]) as context:
                        check.run(context, origin)
                        check.stage("close")
                else:
                    context = pw.webkit.launch_persistent_context(
                        str(root / "profile"), headless=True, env=env,
                        viewport={"width": 1280, "height": 800}, device_scale_factor=1,
                        locale="zh-CN", timezone_id="Asia/Shanghai", service_workers="block",
                        accept_downloads=False)
                    try:
                        check.run(context, origin)
                        check.stage("close")
                    finally:
                        context.close()
    except EvidenceMissing as exc:
        check.data["missing"] = dict(check.stamp(), message=str(exc))
    except Exception as exc:
        check.log("runner", type(exc).__name__, exc, True)
    check.stage("wallet_audit")
    check.audit_wallet()
    statuses = check.data["checks"].values()
    failed = check.data["errors"] or "失败" in statuses
    incomplete = "missing" in check.data or any(s in ("未测", "缺证据") for s in statuses)
    code = 1 if failed else 2 if incomplete else 0
    check.data["exit"] = code
    check.write()
    print("T006", code, run / "summary.json", flush=True)
    return code


if __name__ == "__main__":
    raise SystemExit(main())

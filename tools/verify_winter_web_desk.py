"""T007 网页备份与同步。python -B -X utf8 tools/verify_winter_web_desk.py [--local-only]

依赖与 verify_winter_web.py 相同。固定回环 8765，云专项另占 8787。
0 所选范围通过，1 错误或断言失败，2 缺证据。画面文案仍需人工复核。
"""

import argparse
import base64
from contextlib import contextmanager, ExitStack
from datetime import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import tempfile
from threading import Thread
import time

sys.dont_write_bytecode = True
for key in ("DEBUG", "PWDEBUG", "DEBUG_FILE", "SSLKEYLOGFILE", "NODE_DEBUG", "NODE_OPTIONS"):
    os.environ.pop(key, None)

from PIL import ImageChops
if __package__:
    from . import verify_winter_web as web, serve_winter_web as site
    from .cloud_save import http_server, store
else:
    import verify_winter_web as web
    import serve_winter_web as site
    from cloud_save import http_server, store


ROOT = Path(__file__).resolve().parents[1]
VERIFY = ROOT / "game/builds/verify"
CLOUD = "http://127.0.0.1:8787"
LOCAL_CHECKS = ("download", "invalid", "wrong_slot", "preview", "cancel", "local_restore",
                "local_backup", "backup_picker", "reload", "continue")
CLOUD_CHECKS = ("cloud_compare", "upload_cancel", "upload", "history", "history_restore",
                "history_backup", "download_cancel", "cloud_restore", "cloud_backup")
SLOTS = {"manual": web.MANUAL, **{k: f"winter_life_1.daily.{k}.cfg" for k in ("auto_a", "auto_b")}}

# 一个只读事务同时采集当前三槽和备份。先取 ArrayBuffer，再在浏览器内计算原始字节摘要。
SNAPSHOT = r"""
async () => {
    const get = r => new Promise((resolve,reject) => {
        r.onupgradeneeded = () => r.transaction.abort();
        r.onerror = () => reject(r.error);
        r.onsuccess = () => resolve(r.result);
    });
    if (!(await indexedDB.databases()).some(x => x.name === '/userfs')) throw Error('IDBFS');
    const db = await get(indexedDB.open('/userfs'));
    let entries;
    try {
        const t = db.transaction('FILE_DATA','readonly').objectStore('FILE_DATA');
        const keys = (await get(t.getAllKeys())).filter(k =>
            /\/winter_life_1\.daily(\.auto_[ab])?\.cfg$/.test(k) ||
            /\/\.snow_cloud_backups\/daily_[\d_]+\/(metadata\.json|(manual|auto_[ab])\.cfg)$/.test(k));
        entries = await Promise.all(keys.map(async k => [k,(await get(t.get(k))).contents]));
    } finally { db.close(); }
    return Promise.all(entries.map(async ([key,b]) => {
        const hash = new Uint8Array(await crypto.subtle.digest('SHA-256',b));
        return {key, size:b.byteLength, sha256:Array.from(hash,n=>n.toString(16).padStart(2,'0')).join(''),
                text:new TextDecoder('utf-8',{fatal:true}).decode(b)};
    }));
}
"""


class DeskFailure(Exception):
    """仅限脚本自定义的固定诊断，禁止传入外部消息。"""


def require(ok, message):
    if not ok:
        raise DeskFailure(message)


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def money(coins):
    return {**web.EXPECTED_WALLET, "bag.money": coins, "purse.coins": coins}


def fixture(raw, story=False):
    """只改本次下载的副本。end 与 daily 均为已解锁钱包的休闲状态。"""
    text = raw.decode("utf-8")
    changes = [(r'"tale"\s*:\s*\{[^{}]*?"key"\s*:\s*', '"daily"', '"end"')] if story else [
        (r'^bag\s*=\s*\{.*?"money"\s*:\s*', '150', '137'),
        (r'"purse"\s*:\s*\{.*?"coins"\s*:\s*', '150', '137')]
    for prefix, old, new in changes:
        match = re.search(prefix + "(" + old + r")(?=\s*[,}])", text, re.M | re.S)
        require(match, "下载档结构与预期不一致")
        text = text[:match.start(1)] + new + text[match.end(1):]
    require(web.wallet(text) == money(150 if story else 137), "夹具双钱包校验失败")
    return text.encode("utf-8")


def body(x, y):
    return round(640 + (37+x-520)*1.1), round(400 + (109+y-312)*1.1)


def colored(image, x, y, color="245c4f"):
    box = (*body(x-38, y-22), *body(x+38, y+22))
    return web.green(image, box, color, 10) > 1900


def home(image):
    return colored(image, 126, 243) and colored(image, 730, 330)


def preview(image):
    return colored(image, 236, 333) and all(
        colored(image, x, 333, "f4e6c8") for x in (600, 836))


def compare(image):
    return colored(image, 236, 333) and colored(image, 836, 333) and colored(image, 617, 333, "f4e6c8")


def identical(image):
    # 刚上传过的本机版本应禁止重复上传和恢复，仍能点开历史版本。
    return (colored(image, 236, 333, "e5e1d7") and colored(image, 836, 333, "e5e1d7")
            and colored(image, 617, 333, "f4e6c8"))


class Desk(web.Check):
    private = False
    entering = False

    def log(self, label, kind, msg, error=False):
        super().log(label, kind, "云阶段隐藏消息正文" if self.private else msg, error)

    def frame(self, label, page=None):
        if self.entering:
            if label == "last":
                self.data["last_frame_skipped"] = "未确认同步码已清空"
                return None
            raise web.EvidenceMissing("同步码尚未确认清空，禁止截图")
        return super().frame(label, page)

    def see(self, label, predicate, timeout=24):
        until = time.monotonic() + timeout
        while True:
            if self.entering:
                raise web.EvidenceMissing("输入期间禁止截图")
            image = web.Image.open(web.BytesIO(self.page.screenshot())).convert("RGB")
            if predicate(image) or time.monotonic() >= until:
                image = self.frame(label)
                if predicate(image):
                    return image
                if time.monotonic() >= until:
                    raise web.EvidenceMissing(label + " 未识别到预期控件")
            self.page.wait_for_timeout(400)

    def tap(self, x, y, pause=900):
        self.click(*body(x, y), pause)

    def snapshot(self):
        result = {"active": {}, "archives": {}}
        for item in self.page.evaluate(SNAPSHOT):
            path = item.pop("key").split("/")
            name, text = path[-1], item.pop("text")
            if name in SLOTS.values():
                require(name not in result["active"], "日常槽重名")
                item.update(web.actor(text), wallet=web.wallet(text))
                result["active"][name] = item
            else:
                folder = result["archives"].setdefault(path[-2], {})
                if name == "metadata.json":
                    meta = json.loads(text)
                    item.update(slot=meta["slot"], files=[{k: row[k] for k in ("exists", "sha256", "size")}
                                                        for row in meta["files"]])
                folder[name] = item
        self.data["disk"][self.step] = result
        return result

    def wait_disk(self, test):
        until = time.monotonic() + 45
        while True:
            state = self.snapshot()
            if test(state):
                return state
            if time.monotonic() >= until:
                raise web.EvidenceMissing("等待 IndexedDB 持久化超时")
            self.page.wait_for_timeout(450)

    def unchanged(self, before):
        require(self.snapshot() == before, "未确认时当前存档或备份已改变")

    def open_desk(self, label, coins, manual=False):
        self.stage(label + "_menu")
        self.click(100, 40)
        self.frame(label + "-menu")
        self.click(882, 153)
        self.frame(label + "-settings")
        if manual:
            self.stage("first_manual")
            self.click(670, 313)
            self.wait_db("first_manual", lambda r: r.get(web.MANUAL, {}).get("wallet") == money(150))
        self.stage(label + "_desk")
        self.click(963, 243)
        self.see(label + "-home", home)
        self.stage(label + "_export")
        with self.page.expect_download(timeout=30000) as event:
            self.tap(126, 243)
        download = event.value
        require(re.fullmatch(r"winter-daily-\d+\.cfg", download.suggested_filename), "导出文件名不符")
        target = self.root / (label + ".cfg")
        download.save_as(target)
        raw = target.read_bytes()
        require(0 < len(raw) <= 2**21, "下载大小异常")
        cfg = raw.decode("utf-8")
        require(web.wallet(cfg) == money(coins) and web.actor(cfg)["zone"] == 1, "下载档余额或厨房位置不符")
        state = self.wait_disk(lambda s: any(r["sha256"] == digest(raw) for r in s["active"].values()))
        newest = max(state["active"].values(), key=lambda r: (r["rev"], r["ms"]))
        require(newest["sha256"] == digest(raw), "导出与最新日常存档不一致")
        self.mark("download" if manual else label + "_download", newest)
        return raw, state

    def choose(self, label, raw):
        self.stage(label)
        path = self.root / (label + ".cfg")
        path.write_bytes(raw)
        with self.page.expect_file_chooser(timeout=25000) as event:
            self.tap(345, 243, 200)
        event.value.set_files(str(path))
        self.page.wait_for_timeout(1100)
        self.data.setdefault("selected", {})[label] = {"size": len(raw), "sha256": digest(raw)}

    def reject(self, label, raw, before, previous=None):
        self.choose(label, raw)
        box = (110, 635, 1165, 720)
        def rejected(im):
            return (home(im) and web.green(im, box, "a34435", 22) > 160
                    and (previous is None or ImageChops.difference(previous, im.crop(box)).getbbox()))
        image = self.see(label, rejected)
        self.unchanged(before)
        # 红色脚注的实测跨度区分跨槽提示与通用解析失败，保留原图供逐字检查。
        extent = max(x for x in range(box[0], box[2], 4)
                     if web.green(image, (x, box[1], x+4, box[3]), "a34435", 22))
        if label == "wrong_slot":
            expected = len("存档槽位不匹配，已拒绝跨档。本机进度未改动。") * 22
            if abs(extent - box[0] - expected) > 28:
                raise web.EvidenceMissing("红色提示宽度与跨槽提示不符，需核对原图")
        self.mark(label, {"foot_right": extent, "frame": self.data["frames"][-1], "unchanged": True})
        return image.crop(box)

    def inspect_preview(self, label, before):
        self.page.wait_for_timeout(650)
        image = self.see(label, preview)
        self.unchanged(before)
        return image

    def cancel(self, label, before):
        self.stage(label)
        self.tap(730, 333)
        self.see(label, home)
        self.unchanged(before)
        self.mark(label, {"unchanged": True})

    def restore(self, label, before, raw):
        self.stage(label + "_confirm")
        self.inspect_preview(label + "-confirm", before)
        self.tap(236, 333)
        self.stage(label + "_persist")
        old = before["archives"]
        state = self.wait_disk(lambda s: s["active"].get(web.MANUAL, {}).get("sha256") == digest(raw)
                               and any("metadata.json" in v for k, v in s["archives"].items() if k not in old))
        row = state["active"][web.MANUAL]
        require(row["wallet"] == web.wallet(raw.decode("utf-8")), "恢复后双钱包不符")
        require(all(v["wallet"] == row["wallet"] for v in state["active"].values()), "仍有旧余额自动档")
        self.mark(label + "_restore", row)
        self.stage(label + "_backup")
        new = state["archives"].keys() - old.keys()
        require(len(new) == 1 and all(state["archives"].get(k) == v for k, v in old.items()), "备份数量或旧档异常")
        folder = state["archives"][next(iter(new))]
        meta = folder["metadata.json"]
        require(meta["slot"] == "daily" and len(meta["files"]) == 3, "备份清单槽位异常")
        for (slot, name), record in zip(SLOTS.items(), meta["files"]):
            original = before["active"].get(name)
            archived = folder.get(slot + ".cfg")
            require(record["exists"] == bool(original) == bool(archived), "备份存在性不符 " + slot)
            if original:
                require(all(original[k] == archived[k] == record[k] for k in ("size", "sha256")),
                        "原槽、清单和备份字节不一致 " + slot)
        self.mark(label + "_backup", folder)
        self.page.wait_for_timeout(2600)
        self.frame(label + "-restored")

    def local_flow(self):
        raw, before = self.open_desk("original", 150, manual=True)
        bad = self.reject("invalid", b"invalid winter cfg\n", before)
        self.reject("wrong_slot", fixture(raw, story=True), before, previous=bad)
        self.choose("control", raw)
        control = self.inspect_preview("control", before)
        self.cancel("control_cancel", before)
        incoming = fixture(raw)
        self.choose("changed", incoming)
        changed = self.inspect_preview("changed", before)
        # 只改两个数值，同一预览布局里右侧第二行应有变化，左侧原档保持不变。
        def difference(x):
            box = (*body(x+28, 143), *body(x+370, 179))
            diff = ImageChops.difference(control.crop(box), changed.crop(box)).convert("L")
            return sum(diff.histogram()[42:])
        left, right = difference(0), difference(494)
        if left > 20 or right < 35:
            raise web.EvidenceMissing("对照档与 137 档预览未呈现预期的余额行差异")
        self.mark("preview", {"changed_pixels": [left, right], "coins": [150, 137]})
        self.cancel("cancel", before)
        self.choose("reselect", incoming)
        self.restore("local", before, incoming)
        _, restored = self.open_desk("restored", 137)
        self.stage("backup_picker")
        self.tap(236, 330)
        self.see("backup-list", lambda im: colored(im, 861, 32, "f4e6c8"))
        self.tap(861, 32)
        self.inspect_preview("backup-preview", restored)
        self.cancel("backup_picker", restored)
        self.stage("reload_prepare")
        self.data["manual"] = web.records(self.page)[web.MANUAL]
        require(restored["active"][web.MANUAL]["sha256"] == digest(incoming), "刷新前手动档异常")
        old_rev = max(r["rev"] for r in restored["active"].values())
        self.title(reload=True)
        reloaded = self.snapshot()
        require(reloaded["active"][web.MANUAL]["sha256"] == digest(incoming), "刷新后手动档字节异常")
        require(reloaded["archives"] == restored["archives"], "刷新后备份丢失")
        self.wait_db("continued", lambda r: web.latest(r).get("zone") == 1)
        self.frame("continued")
        current, state = self.open_desk("continued", 137)
        require(web.actor(current.decode("utf-8"))["rev"] > old_rev, "继续后未导出更高代次的现场")
        require(state["archives"] == restored["archives"], "继续后备份异常")
        self.mark("continue", {"old_rev": old_rev, "sha256": digest(current), "coins": 137})
        return raw, current, state

    def wire(self, page, label):
        super().wire(page, label)

        def track(request, status=None):
            if not request.url.startswith(CLOUD + "/"):
                return
            path = request.url[len(CLOUD):]
            if not re.fullmatch(r"/v1/daily(?:/history|/[12])?", path):
                path = "unexpected"
            item = dict(self.stamp(), method=request.method, path=path, status=status)
            self.data["cloud_http"].append(item)
            if not self.private or path == "unexpected":
                self.log("cloud", "unexpected", "未主动同步或请求路径异常", True)

        page.on("request", track)
        page.on("response", lambda response: track(response.request, response.status))

    def exchange(self, method, suffix, x, y):
        url = CLOUD + "/v1/daily" + suffix
        with self.page.expect_response(lambda r: r.url == url and r.request.method == method,
                                       timeout=35000) as event:
            self.tap(x, y)
        response = event.value
        require(response.status == 200 and response.header_value("access-control-allow-origin") == site.ORIGIN,
                "同步响应状态或 CORS 来源异常")
        self.page.wait_for_timeout(800)

    def connect(self, label, token, before, *, same=False):
        self.stage(label)
        self.see(label + "-home", home)
        self.entering = True
        self.tap(730, 245, 450)
        self.page.keyboard.type(token, delay=55)
        self.page.wait_for_timeout(400)
        self.exchange("GET", "", 730, 330)
        # 只有完成认证 GET 才能证明游戏已经清空并移除了输入框。失败路径也禁止末帧。
        self.entering = False
        self.see(label + "-compare", identical if same else compare)
        self.unchanged(before)

    def cloud_flow(self, original, current, before):
        self.stage("cloud_seed")
        self.private = True
        db = self.root / "cloud.sqlite"
        token = store.issue_sync_code(db)["sync_code"]
        try:
            # 模拟另一台设备的既有进度。后续写入必须来自网页确认后的唯一一次 PUT。
            store.put_save(db, token, "daily", 0, base64.b64encode(original).decode("ascii"), digest(original))

            def verify_remote(revision, raw):
                row = store.get_save(db, token, "daily")
                require(row and row["revision"] == revision and row["sha256"] == digest(raw)
                        and base64.b64decode(row["payload"], validate=True) == raw, "云端版本或存档内容不符")
                puts = [e for e in self.data["cloud_http"] if e["method"] == "PUT" and e["status"] is None]
                require(len(puts) == revision-1, "网页上传次数不符")

            self.connect("cloud_compare", token, before)
            verify_remote(1, original)
            self.mark("cloud_compare", {"seeded_revision": 1, "sha256": digest(original), "coins": 150})
            for cancel in (True, False):
                self.stage("upload_cancel" if cancel else "upload_review")
                self.tap(236, 333, 1200)
                self.see(self.step, lambda im: colored(im, 211, 337, "f4e6c8") and colored(im, 738, 337))
                verify_remote(1, original)
                self.unchanged(before)
                if cancel:
                    self.tap(211, 337)
                    self.see("upload-cancelled", compare)
                    verify_remote(1, original)
                    self.mark("upload_cancel", {"revision": 1, "puts": 0})
            self.stage("upload_confirm")
            self.exchange("PUT", "", 738, 337)
            self.see("uploaded", home)
            self.unchanged(before)
            verify_remote(2, current)
            self.mark("upload", {"revision": 2, "sha256": digest(current), "coins": 137})
            self.connect("history_compare", token, before, same=True)
            self.stage("history_list")
            self.exchange("GET", "/history", 617, 333)
            self.see("history-list", lambda im: all(colored(im, 861, y, "f4e6c8") for y in (32, 113)))
            self.stage("history_select")
            self.exchange("GET", "/1", 861, 113)
            self.inspect_preview("history-preview", before)
            self.mark("history", {"selected": 1, "latest": 2})
            self.restore("history", before, original)
            _, older = self.open_desk("older", 150)
            self.connect("latest_compare", token, older)
            self.stage("latest_preview")
            self.tap(836, 333)
            self.inspect_preview("latest-preview", older)
            self.cancel("download_cancel", older)
            self.connect("latest_reselect", token, older)
            self.tap(836, 333)
            self.restore("cloud", older, current)
            self.open_desk("final", 137)
            verify_remote(2, current)
        finally:
            store.revoke_sync_code(db, token)

    def start(self):
        super().start()
        require(self.data["kitchen"]["wallet"] == money(150), "初始钱包不是双版本 2、余额 150")
        scenario = self.local_flow()
        if self.data["cloud_enabled"]:
            self.cloud_flow(*scenario)
        self.stage("complete")


class ExclusiveCloud(http_server.CloudSaveHTTPServer):
    # 使用正式请求处理器和配置，绑定策略与试玩站一致，端口占用直接失败。
    allow_reuse_address = False
    server_bind = site.LocalServer.server_bind


@contextmanager
def serving(server):
    with server:
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield
        finally:
            server.shutdown()
            thread.join()


def run(check, assets, root):
    check.root = root
    env = {k: v for k, v in os.environ.items() if k.upper() in {
        "SYSTEMROOT", "WINDIR", "COMSPEC", "PATH", "PATHEXT", "LANG", "TZ",
        "PROCESSOR_ARCHITECTURE", "NUMBER_OF_PROCESSORS"}}
    for key in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP", "HOME", "USERPROFILE",
                "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_DATA_HOME"):
        folder = root / key
        folder.mkdir()
        env[key] = str(folder)
    require(site.ORIGIN == "http://127.0.0.1:8765" and (site.HOST, site.PORT) == ("127.0.0.1", 8765),
            "试玩服务地址改变")
    with ExitStack() as stack:
        check.stage("bind_site")
        server = site.LocalServer((site.HOST, site.PORT), site.Handler)
        server.assets = assets
        stack.enter_context(serving(server))
        bypass = "<-loopback>;" + site.ORIGIN
        if check.data["cloud_enabled"]:
            check.stage("bind_cloud")
            db = root / "cloud.sqlite"
            store.init_database(db)
            config = http_server.ServerConfig(db_path=db, base_path="", cors_origins=frozenset({site.ORIGIN}),
                                              public_origin=None)
            cloud = ExclusiveCloud(("127.0.0.1", 8787), http_server.CloudSaveHandler, config)
            stack.enter_context(serving(cloud))
            bypass += ";" + CLOUD
        check.stage("browser_launch")
        pw = stack.enter_context(web.sync_playwright())
        context = pw.chromium.launch_persistent_context(
            str(root / "profile"), channel="chromium", headless=True, env=env,
            downloads_path=str(root / "downloads"), accept_downloads=True, service_workers="block",
            viewport={"width": 1280, "height": 800}, device_scale_factor=1,
            locale="zh-CN", timezone_id="Asia/Shanghai", ignore_default_args=web.IGNORE_BACKGROUND_ARGS,
            args=["--mute-audio", "--no-first-run", "--disable-background-networking",
                  "--disable-sync", "--disable-extensions", "--disable-quic", "--disable-breakpad",
                  "--proxy-server=" + site.ORIGIN, "--proxy-bypass-list=" + bypass,
                  "--force-webrtc-ip-handling-policy=disable_non_proxied_udp",
                  "--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1", "--enable-unsafe-swiftshader"])
        stack.callback(context.close)
        check.run(context, site.ORIGIN)
        check.stage("close")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--site", type=Path, help="默认选择清单校验通过的最新正式包")
    parser.add_argument("--local-only", action="store_true", help="仅测文件备份与恢复，不开 8787")
    args = parser.parse_args()
    output = VERIFY / "qa29-web"
    output.mkdir(parents=True, exist_ok=True)
    directory = Path(tempfile.mkdtemp(prefix=datetime.now().strftime("desk-%Y%m%d-%H%M%S-"), dir=output))
    print(directory, flush=True)
    check = Desk(directory, "desk", args.site or "auto", "chromium", False)
    check.data.update(network_mode="direct", cloud_enabled=not args.local_only, cloud_http=[], disk={},
                      audio="--mute-audio", origin=site.ORIGIN, cloud_origin=None if args.local_only else CLOUD)
    check.data["checks"] = dict.fromkeys(web.COMMON + LOCAL_CHECKS, "未测")
    check.data["checks"].update(dict.fromkeys(CLOUD_CHECKS, "范围外" if args.local_only else "未测"))
    check.stage("manifest")
    check.write()
    try:
        selected, assets = site.choose_site(args.site)
        check.data.update(site=str(selected), pck_bytes=len(assets["index.pck"]), pck_sha256=digest(assets["index.pck"]))
        with tempfile.TemporaryDirectory(prefix="desk-isolated-", dir=VERIFY) as temp:
            run(check, assets, Path(temp))
    except web.EvidenceMissing as exc:
        check.data["missing"] = dict(check.stamp(), message=str(exc))
    except DeskFailure as exc:
        check.data["failure"] = dict(check.stamp(), message=str(exc))
        check.log("runner", "assertion", exc, True)
    except Exception as exc:
        # 不记录 Playwright 云阶段的调用日志、异常正文或回溯。
        check.log("runner", type(exc).__name__, exc, True)
    statuses = check.data["checks"].values()
    failed = check.data["errors"] or "失败" in statuses
    missing = "missing" in check.data or any(s in ("未测", "缺证据") for s in statuses)
    code = 1 if failed else 2 if missing else 0
    check.data["exit"] = code
    check.write()
    print("T007", code, directory / "summary.json", flush=True)
    return code


if __name__ == "__main__":
    raise SystemExit(main())

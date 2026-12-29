"""T007 网页保存失败退出。python -B -X utf8 tools/verify_winter_web_exit.py [--site 最新包/site]"""

import argparse
from datetime import datetime
from pathlib import Path
import re
import sys
import tempfile

sys.dont_write_bytecode = True
if __package__:
    from . import verify_winter_web_desk as desk
else:
    import verify_winter_web_desk as desk

web, require = desk.web, desk.require
CHECKS = ("download", "failed_save", "cover", "quit_guard", "family_download",
          "cancel_exit", "retry_failed", "retry_saved", "clean_exit")
PENDING = "浏览器还没存好进度"

# 只在当前文档中拦截 IDBFS 的写事务。模板会捕获 put 的同步异常并通知保存队列。
# 等同一调用栈排完删除请求再整体 abort，避免旧自动档被单独删除。只读事务不受影响。
INJECT = r"""
origin => {
    if (location.origin !== origin || location.pathname !== '/index.html' || self !== top)
        throw Error('unexpected test document');
    const proto = IDBObjectStore.prototype, put = proto.put, events = [], seen = new WeakMap();
    function limited(...args) {
        const tx = this.transaction;
        if (tx.mode !== 'readwrite' || tx.db.name !== '/userfs' || this.name !== 'FILE_DATA')
            return Reflect.apply(put, this, args);
        let row = seen.get(tx);
        if (!row) {
            row = {id:events.length+1, time:performance.now(), manual:false, aborted:false};
            events.push(row);
            seen.set(tx,row);
            tx.addEventListener('abort', () => row.aborted = true, {once:true});
            tx.addEventListener('complete', () => row.committed = true, {once:true});
            queueMicrotask(() => tx.abort());
        }
        if (String(args[1]).endsWith('/winter_life_1.daily.cfg')) row.manual = true;
        throw new DOMException('T007-QuotaExceededError-' + row.id, 'QuotaExceededError');
    }
    proto.put = limited;
    return stop => {
        if (proto.put !== limited) throw Error('storage hook changed');
        if (stop) proto.put = put;
        return events;
    };
}
"""


class ExitCheck(desk.Desk):
    injecting = False

    def log(self, label, kind, msg, error=False):
        if self.injecting and label == "main" and kind == "error":
            match = re.fullmatch(r"Failed to save IDB file system: T007-QuotaExceededError-([1-9]\d*)", str(msg))
            if match:
                self.data["expected_errors"].append(dict(self.stamp(), id=int(match[1]), message=msg))
                return
        super().log(label, kind, msg, error)

    def audit(self, stop=False):
        rows = self.hook.evaluate("(read, stop) => read(stop)", stop)
        self.data["transactions"] = rows
        ids = [e["id"] for e in self.data["expected_errors"]]
        require(rows and ids == [r["id"] for r in rows], "预期错误与注入事务未逐条对应")
        require(all(r["aborted"] and r["manual"] and not r.get("committed") for r in rows),
                "未确认日常手动档写事务全部中止")
        self.unchanged(self.before)
        return len(rows)

    def status(self, text):
        self.dialog.get_by_role("status").filter(has_text=text).wait_for(state="visible", timeout=35000)
        require(not self.page.locator("#winter-end").count(), "仍有待保存进度时已经退出")

    def button(self, name):
        self.log("main", "button", name)
        self.dialog.get_by_role("button", name=name, exact=True).click()

    def show_guard(self):
        # 切换到从未进入的故事家庭，只有开始与退出两行。此时仍要能下载日常。
        self.see(self.step + "-story", lambda im:
                 web.green(im, (120, 287, 285, 340), "d9efdc") > 3200 and
                 web.green(im, (115, 390, 450, 448), "21594c", 25) > 8500)
        self.click(282, 489)
        self.status(PENDING)
        self.frame(self.step)

    def guarded_exit(self, incoming):
        self.stage("failed_save")
        self.tap(236, 333)
        self.page.locator("#winter-save.alert").filter(has_text="浏览器没有保存成功").wait_for()
        self.see("failed-save", lambda im: desk.colored(im, 730, 333) and
                 all(desk.colored(im, x, 218, "f4e6c8") for x in (236, 730)))
        self.mark("failed_save", {"aborted": self.audit(), "unchanged": True})
        self.stage("cover")
        self.click(*desk.body(923-37, 58-109))
        self.see("confirm-cover", lambda im: desk.colored(im, 730, 333)
                 and desk.colored(im, 236, 333, "f4e6c8")
                 and not desk.colored(im, 730, 218, "f4e6c8"))
        self.tap(730, 333)
        self.see("cover", lambda im: web.green(im, (115, 390, 450, 448), "21594c", 25) > 8500, 65)
        self.mark("cover", self.data["frames"][-1])
        self.stage("quit_guard")
        self.click(200, 311)
        self.dialog = self.page.locator("#winter-quit[open]")
        self.show_guard()
        self.mark("quit_guard", self.data["frames"][-1])
        self.stage("family_download")
        downloads = []
        # Playwright 会在回调上登记包装对象，内置的 list.append 无法保存该属性。
        self.page.on("download", lambda item: downloads.append(item))
        self.button("下载圣诞故事")
        self.status("这个家庭暂时没有可导出的完整进度")
        self.frame("empty-story")
        require(not downloads, "空故事家庭意外触发下载")
        with self.page.expect_download() as event:
            self.button("下载日常小家")
        self.status("已交给浏览器下载")
        file = event.value
        require(re.fullmatch(r"winter-daily-\d+\.cfg", file.suggested_filename), "家庭下载名不符")
        path = self.root / "quit-daily.cfg"
        file.save_as(path)
        raw = path.read_bytes()
        require(len(downloads) == 1, "按家庭下载次数不符")
        require(raw == incoming and web.wallet(raw.decode("utf-8")) == desk.money(137),
                "退出下载与未落盘的 137 枚手动档不一致")
        self.audit()
        self.mark("family_download", {"sha256": desk.digest(raw), "coins": 137, "story": "无档"})
        self.stage("cancel_exit")
        self.button("返回游戏")
        self.dialog.wait_for(state="detached")
        self.page.wait_for_timeout(800)
        self.show_guard()
        self.mark("cancel_exit", self.data["frames"][-1])
        self.stage("retry_failed")
        count = self.audit()
        self.button("重试保存")
        self.status(PENDING)
        self.page.wait_for_timeout(600)
        require(self.audit() > count, "重试未产生新失败事务")
        self.frame("retry-failed")
        self.mark("retry_failed", self.data["frames"][-1])

    def start(self):
        web.Check.start(self)
        original, self.before = self.open_desk("original", 150, manual=True)
        incoming = desk.fixture(original)
        self.choose("import137", incoming)
        self.inspect_preview("preview137", self.before)
        self.hook = self.page.evaluate_handle(INJECT, desk.site.ORIGIN)
        self.injecting = True
        try:
            self.guarded_exit(incoming)
        finally:
            self.injecting = False
            try:
                self.audit(stop=True)
            except Exception as exc:
                self.log("runner", "injection_audit", exc, True)
                raise
            finally:
                self.hook.dispose()
        self.stage("retry_saved")
        self.button("重试保存")
        self.status("进度已保存在这个浏览器里，可以安全退出")
        state = self.wait_disk(lambda s: s["active"].get(web.MANUAL, {}).get("sha256") == desk.digest(incoming))
        row = state["active"][web.MANUAL]
        require(row["wallet"] == desk.money(137) and set(state["active"]) == {web.MANUAL},
                "重试后余额异常或旧自动档未清除")
        self.frame("safe-to-exit")
        self.mark("retry_saved", row)
        self.stage("clean_exit")
        self.button("退出游戏")
        self.page.locator("#winter-end").filter(has_text="已经离开小屋，可以关闭这一页了").wait_for()
        self.dialog.wait_for(state="detached")
        require(not self.page.locator("#winter-quit").count(), "退出后仍有保存对话框")
        self.unchanged(state)
        self.frame("clean-exit")
        self.mark("clean_exit", self.data["frames"][-1])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--site", type=Path, help="锁定最新正式包，目录不符或清单失败即停止")
    args = parser.parse_args()
    output = desk.VERIFY / "qa29-web"
    output.mkdir(parents=True, exist_ok=True)
    run = Path(tempfile.mkdtemp(prefix=datetime.now().strftime("exit-%Y%m%d-%H%M%S-"), dir=output))
    print(run, flush=True)
    check = ExitCheck(run, "exit", args.site or "latest", "chromium", False)
    data = check.data
    data.update(network_mode="direct", cloud_enabled=False, cloud_http=[], disk={}, expected_errors=[],
                audio="--mute-audio", origin=desk.site.ORIGIN, checks=dict.fromkeys(web.COMMON + CHECKS, "未测"),
                simulation={"method": "单页 IDBFS 写入配额异常和事务中止", "real_disk_full": "未测"})
    check.stage("manifest")
    check.write()
    try:
        work = desk.site.local_directory(desk.ROOT / "game/builds/web-work")
        newest = max((p for p in work.iterdir() if re.fullmatch(r"web-\d{8}-\d{6}", p.name)), default=None)
        require(newest is not None, "找不到正式导出包")
        target = newest / "site"
        require(not args.site or args.site.absolute() == target, "--site 与最新导出目录不符")
        selected, assets = desk.site.load_site(target)
        data.update(site=str(selected), pck_bytes=len(assets["index.pck"]), pck_sha256=desk.digest(assets["index.pck"]))
        require(b'winter-quit' in assets["index.html"] and b'guardExit' in assets["index.html"],
                "最新导出未包含退出保护，请先更新正式包")
        with tempfile.TemporaryDirectory(prefix="exit-isolated-", dir=desk.VERIFY) as temp:
            desk.run(check, assets, Path(temp))
    except web.EvidenceMissing as exc:
        data["missing"] = dict(check.stamp(), message=str(exc))
    except Exception as exc:
        check.log("runner", type(exc).__name__, exc, True)
    statuses = data["checks"].values()
    failed = data["errors"] or "失败" in statuses
    missing = "missing" in data or any(s in ("未测", "缺证据") for s in statuses)
    data["exit"] = 1 if failed else 2 if missing else 0
    check.write()
    print("T007", data["exit"], run / "summary.json", flush=True)
    return data["exit"]


if __name__ == "__main__":
    raise SystemExit(main())

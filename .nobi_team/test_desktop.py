"""从工作台虚拟环境运行。只在隔离库和 Qt 离屏平台测试，不注册桌面托盘。"""

import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import traceback


def verify():
    import core
    import gui

    assert core.SANDBOX and not any(core.DATA.iterdir())
    app = gui.QApplication(["test_desktop", "-platform", "offscreen"])
    assert app.platformName() == "offscreen"
    assert gui.Desktop(app).start(silent=True) == 1

    class Tray(gui.QSystemTrayIcon):
        @staticmethod
        def isSystemTrayAvailable():
            return True

        def show(self):
            self.visible = True

        def hide(self):
            self.visible = False

        def isVisible(self):
            return self.visible

    gui.QSystemTrayIcon = Tray
    desktop = gui.Desktop(app)

    def shortcut(*args):
        return subprocess.Popen([sys.executable, "-X", "utf8", str(core.BASE / "gui.py"),
                                 "-platform", "offscreen", *args],
                                creationflags=subprocess.CREATE_NO_WINDOW)

    def exercise():
        tray = desktop.tray
        assert tray.isVisible() and not tray.icon().isNull() and tray.toolTip() == "小队工作台"
        assert desktop.window is None and not any(core.DATA.iterdir())
        assert not app.quitOnLastWindowClosed()
        tray.activated.emit(Tray.Context)
        assert desktop.window is None
        tray.activated.emit(Tray.Trigger)
        win = desktop.window
        assert win.isVisible() and win.poll.isActive()
        win.showMaximized()
        win.search.setText("交易校验")
        win.close()
        assert not win.isVisible() and tray.isVisible() and not win.poll.isActive()
        tray.activated.emit(Tray.DoubleClick)
        assert desktop.window is win and win.isMaximized() and win.isVisible()
        win.showMinimized()
        desktop.menu.defaultAction().trigger()
        assert win.isMaximized() and not win.isMinimized()
        win.close()
        from desktop_instance import register
        assert not register(app, core.DATA, desktop.open, silent=True)
        app.processEvents()
        assert not win.isVisible()
        clients = [shortcut() for _ in range(3)]
        assert all(client.wait(5) == 0 for client in clients)
        for _ in range(10):
            app.processEvents()
            if win.isVisible():
                break
        assert desktop.window is win and win.isVisible() and win.poll.isActive()
        assert win.search.text() == "交易校验" and win.isMaximized()
        assert len([w for w in app.topLevelWidgets() if isinstance(w, gui.MainWindow)]) == 1
        dialog = gui.QDialog(win)
        dialog.setModal(True)
        dialog.show()
        dialog.showMinimized()
        tray.activated.emit(Tray.Trigger)
        assert app.activeModalWidget() is dialog and not dialog.isMinimized()
        dialog.close()
        print("通过　静默启动、托盘点击、重复收起、最大化、菜单、快捷方式并发唤回和弹窗")

        task = core.demo("qa")
        win.close()
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline:
            if core.detail(task)["status"] == "running":
                break
            time.sleep(.05)
        assert not win.isVisible() and task not in win.rows
        tray.activated.emit(Tray.Trigger)
        assert win.rows[task].last["status"] == "running"
        with core._db() as db:
            pid = core._get(db, task)["pid"]
        assert pid and pid != os.getpid()
        win.close()
        desktop.menu.actions()[-1].trigger()
        tray.activated.emit(Tray.Trigger)
        assert desktop.exiting and not win.isVisible() and not tray.isVisible()
        print(task, pid, flush=True)

    def run():
        try:
            exercise()
        except Exception:
            traceback.print_exc()
            app.exit(2)

    gui.QTimer.singleShot(0, run)
    gui.QTimer.singleShot(20000, lambda: app.exit(3))
    return desktop.start(silent=True)


def check_worker():
    import core
    assert core.SANDBOX
    result = subprocess.run([sys.executable, "-X", "utf8", __file__, "--exercise"],
                            creationflags=subprocess.CREATE_NO_WINDOW, timeout=26,
                            stdout=subprocess.PIPE, text=True, encoding="utf-8", check=True)
    summary, last = result.stdout.strip().splitlines()
    print(summary)
    task, pid = last.split()
    deadline = time.monotonic() + 12
    while time.monotonic() < deadline:
        with core._db() as db:
            row = core._get(db, task)
        if row["status"] != "running":
            break
        assert row["pid"] == int(pid)
        time.sleep(.1)
    record = core.detail(task)
    assert record["status"] == "review" and "本地演示完成" in record["answer"]
    messages = [e["message"] for e in record["events"]]
    assert messages.count("已由本地后台进程接手。") == 1
    assert sum(e["stage"] == "待复核" for e in record["events"]) == 1
    assert len(core.snapshot()["tasks"]) == 1
    print("通过　退出后界面进程结束，原离线任务独立完成，只接手一次，只交付一次")


if __name__ == "__main__":
    os.environ["QT_QPA_PLATFORM"] = "offscreen"
    if "--exercise" in sys.argv:
        sys.exit(verify())
    with tempfile.TemporaryDirectory(prefix="nobi-tray-") as folder:
        os.environ["NOBI_TEAM_TEST_DATA"] = str(Path(folder).resolve())
        check_worker()

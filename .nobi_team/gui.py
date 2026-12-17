"""小队工作台 · Windows 桌面入口。界面只读写本地队列，不承载工作进程。"""

import os
import sys
import time
from datetime import datetime
from pathlib import Path

from PySide6.QtCore import QSettings, QSignalBlocker, QSize, Qt, QTimer
from PySide6.QtGui import QColor, QFont, QFontDatabase, QIcon, QKeySequence, QPainter, QPalette, QShortcut, QTextOption
from PySide6.QtWidgets import (
    QApplication, QComboBox, QDialog, QFileDialog, QFrame, QHBoxLayout,
    QLabel, QLineEdit, QMainWindow, QMenu, QPlainTextEdit, QPushButton,
    QScrollArea, QSizePolicy, QStackedWidget, QSystemTrayIcon, QVBoxLayout,
)

import core
from ui_art import avatar, icon, logo, welcome


# 主题按用途配色，控件、矢量图标和原生弹窗一起切换。
INK, MUTED, ACCENT, ERROR = "ink", "muted", "accent", "error"
COLORS = {
    "bg":       ("#181818", "#ffffff"),
    "side":     ("#101010", "#f5f5f5"),
    "paper":    ("#212121", "#fafafa"),
    "raised":   ("#2b2b2b", "#f3f3f3"),
    "hover":    ("#303030", "#ebebeb"),
    "ink":      ("#ededed", "#171717"),
    "subtle":   ("#cdcdcd", "#444444"),
    "muted":    ("#a1a1a1", "#696969"),
    "edge":     ("#353535", "#e4e4e4"),
    "strong":   ("#474747", "#d4d4d4"),
    "handle":   ("#515151", "#c3c3c3"),
    "accent":   ("#8abaff", "#185bc0"),
    "button":   ("#2874df", "#1464d8"),
    "pressed":  ("#155ec6", "#0a4fae"),
    "selected": ("#20324a", "#eaf2ff"),
    "outline":  ("#538ad0", "#6099e8"),
    "error":    ("#ffaba6", "#ad3535"),
    "white":    ("#ffffff", "#ffffff"),
}
STATES = {
    "queued": "排队中", "running": "执行中", "cancelling": "取消中",
    "cancelled": "已取消", "review": "待复核", "done": "已通过",
    "rejected": "已退回", "failed": "失败",
}
ACTIVE = ("running", "cancelling")
PROVIDERS = {"glm": "智谱 GLM", "deepseek": "DeepSeek · Ginka"}
SOURCES = {"history": "历史记录", "local": "本地测试", "pi": "模型任务"}
_QSS = """
* { color:@ink; font-family:"Microsoft YaHei UI"; font-size:14px; }
QMainWindow, QDialog { background:@bg; }
QWidget#sidebar { background:@side; border-right:1px solid @edge; }
QLabel { border:none; background:transparent; }
QLabel#muted { color:@muted; }
QLabel#subtle { color:@subtle; }
QLabel#accent { color:@accent; }
QLabel#error { color:@error; }
QLabel#neutralTag, QLabel#activeTag, QLabel#alertTag {
    color:@subtle; background:@raised; border-radius:5px; padding:2px 7px; font-size:12px;
}
QLabel#activeTag { color:@accent; background:@selected; }
QLabel#alertTag { color:@error; }
QFrame#rule { background:@edge; border:none; }
QWidget#paper { background:@paper; border:1px solid @edge; border-radius:12px; }
QWidget#strip { background:@raised; border:none; border-radius:8px; }
QWidget#hint { background:@selected; border:none; border-radius:8px; }
QPushButton {
    background:@paper; border:1px solid @strong; border-radius:8px;
    padding:0 13px; font-weight:500;
}
QPushButton:hover { background:@hover; border-color:@handle; }
QPushButton:focus, QLineEdit:focus, QPlainTextEdit:focus, QComboBox:focus { border-color:@outline; }
QPushButton:pressed { background:@raised; }
QPushButton#main { color:white; background:@button; border-color:@button; font-weight:600; }
QPushButton#main:hover, QPushButton#main:pressed { background:@pressed; border-color:@pressed; }
QPushButton#danger { color:@error; }
QPushButton#danger:hover { border-color:@error; }
QPushButton#link { background:transparent; color:@subtle; border:none; padding:0 5px; font-size:13px; }
QPushButton#link:hover { background:@hover; color:@ink; }
QPushButton#nav, QPushButton#worker { background:transparent; border:none; padding:0; color:@subtle; text-align:left; }
QPushButton#nav { padding:0 12px; }
QPushButton#nav:hover, QPushButton#worker:hover { background:@raised; }
QPushButton#nav:checked, QPushButton#worker:checked { background:@selected; color:@accent; font-weight:600; }
QPushButton#filter { background:transparent; font-size:13px; color:@muted; border:none; padding:0 10px; }
QPushButton#filter:hover { background:@raised; }
QPushButton#filter:checked { background:@selected; color:@accent; font-weight:600; }
QPushButton#tab { background:transparent; color:@muted; border:none; border-bottom:2px solid transparent;
                 font-size:14px; padding:0 3px; border-radius:0; }
QPushButton#tab:checked { border-bottom-color:@accent; color:@ink; font-weight:600; }
QPushButton#tab:hover { color:@accent; }
QPushButton#row { background:transparent; border:1px solid @edge; border-radius:10px; padding:0; }
QPushButton#row:hover { background:@paper; border-color:@strong; }
QPushButton#row:checked { border:1px solid @outline; background:@selected; }
QPushButton:disabled, QPushButton#main:disabled { background:@raised; color:@muted; border-color:@edge; }
QLineEdit, QPlainTextEdit, QComboBox {
    background:@paper; border:1px solid @strong; border-radius:8px; padding:7px 10px;
    selection-color:white; selection-background-color:@button; placeholder-text-color:@muted;
}
QComboBox::drop-down { border:none; width:25px; }
QComboBox QAbstractItemView, QMenu {
    background:@paper; color:@ink; border:1px solid @strong;
    selection-color:@accent; selection-background-color:@selected; padding:4px;
}
QMenu::item { padding:8px 20px 8px 12px; border-radius:5px; }
QMenu::item:selected { background:@selected; color:@accent; }
QPlainTextEdit#reader { border:none; background:transparent; padding:2px 0; font-size:15px; color:@subtle; }
QToolTip { color:@ink; background:@raised; border:1px solid @strong; padding:6px; font-size:13px; }
QScrollArea { border:none; background:transparent; }
QScrollBar:vertical { background:transparent; width:6px; margin:2px 0; }
QScrollBar::handle:vertical { background:@handle; border-radius:3px; min-height:34px; }
QScrollBar::handle:vertical:hover { background:@muted; }
QScrollBar::add-line:vertical, QScrollBar::sub-line:vertical { height:0; }
QScrollBar::add-page:vertical, QScrollBar::sub-page:vertical { background:transparent; }
"""


def stylesheet(dark):
    text = _QSS
    for key, pair in COLORS.items():
        text = text.replace("@" + key, pair[0 if dark else 1])
    return text


STYLES = stylesheet(True)


def is_dark():
    return QApplication.instance().property("teamDark") is not False


def color(role):
    return COLORS[role][0 if is_dark() else 1]


def native_title(window):
    if sys.platform == "win32" and QApplication.platformName() == "windows":
        # 只设置工作台自己的标题栏。早期 Windows 没有这个选项。
        import ctypes
        flag = ctypes.c_int(is_dark())
        try:
            ctypes.windll.dwmapi.DwmSetWindowAttribute(
                ctypes.c_void_p(int(window.winId())), 20, ctypes.byref(flag), ctypes.sizeof(flag))
        except (OSError, AttributeError):
            pass


def stamp(epoch, fmt="%m-%d %H:%M"):
    return datetime.fromtimestamp(epoch).strftime(fmt) if epoch else "—"


def elapsed(task):
    if not task["started"]:
        return "未启动"
    sec = max(0, int((task["finished"] or time.time()) - task["started"]))
    m, s = divmod(sec, 60)
    return f"{m // 60}:{m % 60:02}:{s:02}" if m > 59 else f"{m:02}:{s:02}"


def usage_line(task):
    if task["source"] == "local":
        return "本地测试　未调用模型"
    if not task.get("metered", True):
        if task["status"] in (*ACTIVE, "queued"):
            return "Token　等待服务上报用量"
        return "Token　未收到用量数据"

    def amount(key):
        return f"{task[key]:,}" if task.get(key) is not None else "—"

    text = f'Token　输入 {amount("input")}（缓存命中 {amount("cached")}）　输出 {amount("output")}'
    if task.get("thinking") is not None:
        text += f'（含推理 {amount("thinking")}）'
    return text


def layout(parent=None, *, vertical=False, gap=8, margin=0):
    box = (QVBoxLayout if vertical else QHBoxLayout)(parent)
    box.setSpacing(gap)
    box.setContentsMargins(*((margin,) * 4 if isinstance(margin, int) else margin))
    return box


def panel(name="", **kwargs):
    panel = QFrame()
    panel.setObjectName(name)
    return panel, layout(panel, **kwargs)


def clear(box):
    while box.count():
        item = box.takeAt(0)
        if item.widget():
            item.widget().hide()
            item.widget().deleteLater()
        elif item.layout():
            clear(item.layout())


def rule():
    line = QFrame()
    line.setObjectName("rule")
    line.setFixedHeight(1)
    return line


def font_style(w, size, role, bold=False):
    w.setObjectName(role)
    w.setStyleSheet(f"font-size:{size}px;font-weight:{600 if bold else 400}")


def label(text="", size=14, color=INK, bold=False, wrap=False):
    w = QLabel()
    w.setTextFormat(Qt.PlainText)
    font_style(w, size, color, bold)
    w.setWordWrap(wrap)
    w.setText(text)
    return w


class Line(QLabel):
    """一行摘要，全文可悬停查看。模型输出只按纯文本显示。"""

    def __init__(self, size=14, color=INK, bold=False):
        super().__init__()
        self.value = ""
        self.setSizePolicy(QSizePolicy.Ignored, QSizePolicy.Preferred)
        self.setTextFormat(Qt.PlainText)
        font_style(self, size, color, bold)
        self.setMinimumHeight(size + 6)

    def put(self, text):
        self.value = str(text or "").replace("\n", " ").strip()
        short = self.fontMetrics().elidedText(self.value, Qt.ElideRight, self.width())
        self.setText(short)
        self.setToolTip(self.value.replace("<", "＜") if short != self.value else "")

    def resizeEvent(self, event):
        super().resizeEvent(event)
        self.put(self.value)


def badge(w, state):
    kind = "activeTag" if state in ("running", "review") else "neutralTag"
    w.setObjectName("alertTag" if state in ("failed", "rejected") else kind)
    w.setText(STATES[state])
    w.setStyleSheet("")
    w.style().unpolish(w)
    w.style().polish(w)
    w.setFixedHeight(23)


def set_glyph(w, name):
    w.glyph = name
    role = {"main": "white", "link": "subtle", "nav": "subtle", "danger": ERROR}.get(w.objectName(), INK)
    graphic = icon(name, color(role))
    if w.objectName() in ("nav", "filter"):
        graphic.addPixmap(icon(name, color(ACCENT)).pixmap(36, 36), QIcon.Normal, QIcon.On)
    w.setIcon(graphic)
    w.setIconSize(QSize(18, 18))


def button(text, fn=None, style="", glyph="", height=36):
    w = QPushButton(text)
    w.setObjectName(style)
    w.setCursor(Qt.PointingHandCursor)
    w.setFixedHeight(height)
    w.setAutoDefault(False)
    if glyph:
        set_glyph(w, glyph)
    if fn:
        w.clicked.connect(lambda: fn())
    return w


def paint_picture(w):
    key, role, size = w.art
    if key == "avatar":
        pix = avatar(role, size, is_dark())
    elif key == "welcome":
        pix = welcome(size, is_dark())
    elif key == "logo":
        pix = logo(size, is_dark())
    else:
        pix = icon(key, color(role), size).pixmap(size * 2, size * 2)
        pix.setDevicePixelRatio(2)
    w.setPixmap(pix)


def symbol(key, role=MUTED, size=16):
    w = QLabel()
    w.setAlignment(Qt.AlignCenter)
    w.art = (key, role, size)
    paint_picture(w)
    return w


def scroll(content):
    w = QScrollArea()
    w.setWidgetResizable(True)
    w.setHorizontalScrollBarPolicy(Qt.ScrollBarAlwaysOff)
    w.setWidget(content)
    w.viewport().setAutoFillBackground(False)
    content.setAutoFillBackground(False)
    return w


def field(text="", hint=""):
    w = QLineEdit(text)
    w.setPlaceholderText(hint)
    w.setFixedHeight(38)
    w.setClearButtonEnabled(True)
    return w


def editor(hint=""):
    w = QPlainTextEdit()
    w.setPlaceholderText(hint)
    w.setWordWrapMode(QTextOption.WrapAtWordBoundaryOrAnywhere)
    w.setTabChangesFocus(True)
    w.setMinimumHeight(74)
    return w


class WorkerChoice(QComboBox):
    def paintEvent(self, event):
        super().paintEvent(event)
        if self.isEnabled():
            painter = QPainter(self)
            icon("down", color(MUTED), 16).paint(painter, self.width() - 29, (self.height() - 16) // 2, 16, 16)
            painter.end()


class WorkerButton(QPushButton):
    def __init__(self, worker, index, choose):
        super().__init__()
        self.setObjectName("worker")
        self.setCursor(Qt.PointingHandCursor)
        self.setCheckable(True)
        self.setFixedHeight(54)
        self.setAccessibleName(worker["name"])
        self.clicked.connect(lambda: choose(worker["id"]))
        row = layout(self, margin=(10, 4, 10, 4), gap=10)
        row.addWidget(symbol("avatar", index, 32))
        body = layout(vertical=True, gap=0)
        row.addLayout(body, 1)
        heading = layout(gap=2)
        body.addLayout(heading)
        self.name = Line(14, INK, True)
        heading.addWidget(self.name, 1)
        self.state = label()
        heading.addWidget(self.state)
        self.model = Line(12, MUTED)
        body.addWidget(self.model)

    def update_worker(self, worker, tasks):
        busy = [t for t in tasks if t["status"] in ACTIVE]
        current = next(iter(busy),None)
        queue = sum(t["status"] == "queued" for t in tasks)
        if not worker.get("active",True):
            word, color = "已解聘", MUTED
        elif current:
            word, color = (f"在办 {len(busy)}" if len(busy)>1 else STATES[current["status"]]), ACCENT
        elif queue:
            word, color = "排队中", MUTED
        elif worker["ready"]:
            word, color = "空闲", MUTED
        else:
            word, color = "未配置", MUTED
        self.name.put(worker["name"])
        self.model.put(worker["model"])
        self.state.setText("● " + word)
        font_style(self.state, 12, color)
        self._tip = [worker["name"], worker["model"], worker["description"]]
        if queue:
            self._tip.append(f"{queue} 项排队")
        self.update_tooltip(current)

    def update_tooltip(self, current):
        info = self._tip.copy()
        if current:
            info += [current["title"], f'{current["stage"]}　{elapsed(current)}']
        self.setToolTip("\n".join(info).replace("<", "＜"))


class TaskButton(QPushButton):
    def __init__(self, task, worker, index, select):
        super().__init__()
        self.setObjectName("row")
        self.setCursor(Qt.PointingHandCursor)
        self.setCheckable(True)
        self.clicked.connect(lambda: select(task["id"]))
        self.setFixedHeight(105)
        self.setAccessibleName(task["title"])
        body = layout(self, vertical=True, margin=(14, 10, 14, 10), gap=5)
        head = layout(gap=7)
        body.addLayout(head)
        head.addWidget(symbol("avatar", index, 24))
        self.worker = Line(13, "subtle", True)
        self.worker.put(worker["name"])
        head.addWidget(self.worker, 1)
        self.status = label()
        head.addWidget(self.status)
        self.title = Line(15, INK, True)
        body.addWidget(self.title)
        foot = layout(gap=8)
        self.context = Line(12, MUTED)
        self.time = label("", 12, MUTED)
        foot.addWidget(self.context, 1)
        foot.addWidget(self.time)
        body.addLayout(foot)
        self.last = None
        self.update_task(task)

    def update_task(self, task):
        if self.last != task:
            self.last = task
            badge(self.status, task["status"])
            self.title.put(task["title"])
            source = SOURCES.get(task["source"], "")
            self.context.put(task["model"] if task["source"] == "pi" else source + " · " + task["model"])
            self.setToolTip(f'#{task["id"]}　{task["stage"]}\n{task["title"]}'.replace("<", "＜"))
        if task["status"] in ACTIVE:
            self.time.setText(elapsed(task))
        else:
            self.time.setText(stamp(task["created"]))


class Details(QFrame):
    """所选任务的稳定阅读区，轮询不重置滚动条或文本选择。"""

    def __init__(self, owner):
        super().__init__()
        self.owner = owner
        self.setObjectName("paper")
        body = layout(self, vertical=True, margin=(21, 18, 21, 16), gap=10)
        top = layout(gap=10)
        body.addLayout(top)
        self.state = label()
        top.addWidget(self.state)
        self.source = Line(13, MUTED)
        top.addWidget(self.source, 1)
        self.id = button("", self.copy_id, "link", "copy", 27)
        self.id.setToolTip("复制任务编号")
        top.addWidget(self.id)
        self.title = Line(20, INK, True)
        body.addWidget(self.title)
        meta = layout(gap=7)
        body.addLayout(meta)
        self.face = QLabel()
        self.worker = Line(13, "subtle")
        self.timer = label("", 13, "subtle", True)
        meta.addWidget(self.face)
        meta.addWidget(self.worker, 1)
        meta.addWidget(symbol("clock"))
        meta.addWidget(self.timer)
        self.status_box, status = panel("strip", vertical=True, gap=5, margin=(12, 9, 12, 10))
        body.addWidget(self.status_box)
        stage = layout(gap=7)
        status.addLayout(stage)
        stage.addWidget(symbol("live", ACCENT, 18))
        self.stage = Line(13, ACCENT, True)
        self.event_time = label("", 12, MUTED)
        stage.addWidget(self.stage, 1)
        stage.addWidget(self.event_time)
        self.event = Line(13, "subtle")
        status.addWidget(self.event)
        tabs = layout(gap=15)
        body.addLayout(tabs)
        self.tabs = []
        for i, name in enumerate(["交付结果", "任务说明", "事件日志"]):
            tab = button(name, lambda idx=i: self.show_page(idx), "tab", height=34)
            tab.setCheckable(True)
            self.tabs.append(tab)
            tabs.addWidget(tab)
        tabs.addStretch()
        tabs.addWidget(button("复制", self.copy_page, "link", "copy", 30))
        self.reader = editor()
        self.reader.setObjectName("reader")
        self.reader.setReadOnly(True)
        body.addWidget(self.reader, 1)
        body.addWidget(rule())
        self.tokens = Line(13, MUTED)
        body.addWidget(self.tokens)
        self.actions = layout(gap=7)
        body.addLayout(self.actions)
        self.page = 0
        self.task = None
        self.text = ""

    def copy_id(self):
        QApplication.clipboard().setText(self.task["id"])
        self.owner.notify("任务编号已复制")

    def copy_page(self):
        QApplication.clipboard().setText(self.text)
        self.owner.notify(self.tabs[self.page].text() + "已复制")

    def show_page(self, page, reset=False):
        task = self.task
        for n, tab in enumerate(self.tabs):
            tab.setChecked(page == n)
        if page == 0:
            text = task["answer"]
            if task["error"]:
                text = "错误信息\n" + task["error"] + "\n\n" + text
            if task["note"]:
                text = "复核记录\n" + task["note"] + "\n\n" + text
            text = text.strip() or ("任务还在处理中。可切换到事件日志查看进展。" if task["status"] in (*ACTIVE, "queued") else "没有交付内容。")
        elif page == 1:
            parts = [task["title"], task["prompt"] or "没有记录任务说明。"]
            if task["parent"]:
                parts += ["会话链　" + " → ".join(task["session"])]
            if task.get("brief"):
                parts += ["交接摘要（不带旧对话）\n" + task["brief"]]
            for title, key in [("随附文件", "files"), ("携带的经验", "lessons")]:
                parts += [title + "\n" + ("\n".join(task[key]) or "无")]
            text = "\n\n".join(parts)
        else:
            parts = ["创建于 " + stamp(task["created"], "%Y-%m-%d %H:%M:%S")]
            parts.extend(f'{stamp(e["time"], "%H:%M:%S")}　{e["stage"]}\n{e["message"]}' for e in task["events"])
            text = "\n\n".join(parts)
        if self.text != text or reset or page != self.page:
            bar = self.reader.verticalScrollBar()
            pos = bar.value()
            follow = page == 2 and (reset or page != self.page or pos == bar.maximum())
            self.reader.setPlainText(text)
            bar.setValue(bar.maximum() if follow else (0 if reset or page != self.page else pos))
            self.text = text
        self.page = page

    def update_task(self, task, worker, index):
        old = self.task
        self.task = task
        self.timer.setText(elapsed(task))
        active=worker.get("active",True)
        change=getattr(self,"worker_active",True)!=active
        self.worker_active=active
        if old == task and not change:
            return
        switched = not old or old["id"] != task["id"]
        state = task["status"]
        badge(self.state, state)
        self.id.setText("#" + task["id"])
        self.title.put(task["title"])
        self.source.put(SOURCES.get(task["source"], "") + "   ·   " + stamp(task["created"]))
        self.face.art = ("avatar", index, 25)
        paint_picture(self.face)
        self.worker.put(worker["name"] + "   /   " + task["model"])
        self.timer.setToolTip("开始　" + stamp(task["started"]) + "\n结束　" + stamp(task["finished"]))
        latest = task["events"][-1] if task["events"] else None
        self.stage.put(task["stage"] or STATES[state])
        self.event.put((latest or {}).get("message") or task["error"] or "暂时没有事件")
        self.event_time.setText(stamp(latest["time"] if latest else task["updated"], "%H:%M:%S"))
        self.tokens.put(usage_line(task))
        if switched or change or old["status"] != state:
            self.show_page(2 if state in (*ACTIVE, "queued") else 0, True)
            self.make_actions(task)
        else:
            if state == "queued" and old["stage"] != task["stage"]:
                self.make_actions(task)
            self.show_page(self.page)

    def make_actions(self, task):
        clear(self.actions)
        bar = self.actions
        state = task["status"]
        owner = self.owner
        if not self.worker_active:
            bar.addWidget(label("成员已解聘，保留历史记录。",13,MUTED))
            return
        if state in ("queued", "running"):
            if state == "queued" and task["stage"] != "排队中":
                bar.addWidget(button("查看限额", owner.show_usage, "link", "chart"))
            bar.addStretch()
            bar.addWidget(button("取消任务", lambda: owner.cancel(task), "danger", "close"))
        elif state == "cancelling":
            bar.addWidget(label("已申请取消，等待后台停止。", 13, MUTED))
        elif state == "review":
            bar.addStretch()
            bar.addWidget(button("退回", lambda: owner.review(task, False), "danger", "back"))
            bar.addWidget(button("复核通过", lambda: owner.review(task, True), "main", "check"))
        else:
            if state in ("done", "rejected"):
                bar.addWidget(button("记入经验库", lambda: owner.learn(task), "link", "book"))
            bar.addStretch()
            if task["source"] == "pi" and task["answer"]:
                bar.addWidget(button("续派任务", lambda: owner.dispatch(task), "main", "reply"))
            else:
                bar.addWidget(button("派给此人", lambda: owner.dispatch(worker=task["worker"]), "", "plus"))


class Form(QDialog):
    """滚动表单，提交失败时保留输入。所有确认操作在应用内完成。"""

    def __init__(self, owner, title, subtitle="", width=530):
        super().__init__(owner)
        self.setWindowTitle(title + " · 小队工作台")
        self.setMinimumWidth(min(width, owner.width() - 50))
        body = layout(self, vertical=True, margin=(22, 20, 22, 18), gap=12)
        body.addWidget(label(title, 20, INK, True))
        if subtitle:
            body.addWidget(label(subtitle, 13, MUTED, wrap=True))
        content, self.form = panel(vertical=True, gap=9, margin=(0, 0, 5, 0))
        self.viewport = scroll(content)
        body.addWidget(self.viewport, 1)
        self.error = label("", 13, ERROR, wrap=True)
        self.error.hide()
        body.addWidget(self.error)
        self.bar = layout()
        body.addLayout(self.bar)
        self.bar.addStretch()
        self.close_button = button("取消", self.reject)
        self.bar.addWidget(self.close_button)

    def add(self, caption, w):
        self.form.addWidget(label(caption, 13, INK, True))
        self.form.addWidget(w)
        return w

    def hint(self, text):
        block, box = panel("hint", margin=10)
        hint = label(text, 13, "subtle", wrap=True)
        box.addWidget(hint)
        self.form.addWidget(block)
        return hint

    def attempt(self, action):
        try:
            action()
        except Exception as exc:
            self.error.setText(str(exc))
            self.error.show()
        else:
            self.accept()

    def run(self, name="", action=None, height=430, style="main"):
        if action:
            self.bar.addWidget(button(name, lambda: self.attempt(action), style, height=38))
        else:
            self.close_button.setText("关闭")
        if not self.form.count():
            self.viewport.hide()
        native_title(self)
        self.resize(self.minimumWidth(), min(height, self.screen().availableGeometry().height() - 80))
        accepted = self.exec() == QDialog.Accepted
        self.deleteLater()
        return accepted


class MainWindow(QMainWindow):
    def __init__(self, tray=None):
        super().__init__()
        self.tray = tray
        self.close_hint = "关闭后留在托盘，点小兔重新打开" if tray else "关闭窗口后，后台任务仍会继续"
        if QApplication.platformName() == "offscreen":
            for filename in ("msyh.ttc", "msyhbd.ttc"):
                QFontDatabase.addApplicationFont(str(Path(os.environ.get("WINDIR", "C:/Windows")) / "Fonts" / filename))
        self.setWindowTitle("小队工作台")
        self.setWindowIcon(QIcon(logo(64)))
        self.setMinimumSize(790, 530)
        self.prefs = QSettings(str(core.DATA / "desktop.ini"), QSettings.IniFormat)
        self.dark = self.prefs.value("theme", "dark") != "light"
        QApplication.instance().setProperty("teamDark", self.dark)
        self.data = {}
        self.workers = {}
        self.members = {}
        self.rows = {}
        self.more_rows = False
        self.selected = ""
        self.worker = ""
        self.state = ""
        self.library = False
        self.usage = None
        self.extra = {}
        self.page_size = 50
        self.lesson_version = None
        base, outer = panel(gap=0)
        self.setCentralWidget(base)
        self.sidebar, side = panel("sidebar", vertical=True, margin=(12, 15, 12, 10), gap=4)
        outer.addWidget(self.sidebar)
        brand = layout(margin=(7, 0, 0, 11), gap=9)
        brand.addWidget(symbol("logo", None, 34))
        brand.addWidget(label("小队工作台", 18, INK, True), 1)
        side.addLayout(brand)
        self.board_btn = button("  任务看板", lambda: self.navigate(False), "nav", "grid", 38)
        self.usage_btn = button("  用量统计", self.show_usage, "nav", "chart", 38)
        self.book_btn = button("  经验库", lambda: self.navigate(True), "nav", "book", 38)
        self.people_btn=button("  成员管理", lambda:self.show_extra("people"), "nav", "members",38)
        self.sessions_btn=button("  会话管理", lambda:self.show_extra("sessions"), "nav", "sessions",38)
        for btn in (self.board_btn,self.people_btn,self.sessions_btn,self.usage_btn,self.book_btn):
            btn.setCheckable(True)
            side.addWidget(btn)
        side.addSpacing(4)
        side.addWidget(rule())
        head = layout(margin=(10, 2, 4, 0))
        self.roster = label("AI 成员", 13, MUTED, True)
        head.addWidget(self.roster)
        head.addStretch()
        self.all = button("全部", lambda: self.pick(""), "link", height=27)
        self.all.setStyleSheet("font-size:12px;padding:0 7px;")
        head.addWidget(self.all)
        side.addLayout(head)
        members, self.people = panel(vertical=True, gap=2)
        self.employee_scroll = scroll(members)
        side.addWidget(self.employee_scroll, 1)
        side.addWidget(rule())
        footer = layout(gap=3)
        self.theme_btn = button("", lambda: self.set_theme(not self.dark, True), "nav", height=38)
        self.config_btn = button("  连接设置", self.settings, "nav", "gear", 38)
        footer.addWidget(self.config_btn, 1)
        footer.addWidget(self.theme_btn, 1)
        side.addLayout(footer)
        self.pages = QStackedWidget()
        outer.addWidget(self.pages, 1)
        work, self.work = panel(vertical=True, gap=15, margin=24)
        self.pages.addWidget(work)
        header = layout(gap=12)
        self.work.addLayout(header)
        self.title = Line(23, INK, True)
        header.addWidget(self.title, 1)
        self.sync = label("", 12, MUTED)
        self.sync.setToolTip("窗口打开时每秒读取本地队列。退出工作台不会取消已派发的任务。")
        header.addWidget(self.sync)
        self.demo_btn = button("离线试跑", self.demo, "", "live", 40)
        header.addWidget(self.demo_btn)
        self.new_btn = button("派发任务", self.create, "main", "plus", 40)
        self.new_btn.setToolTip("Ctrl + N")
        header.addWidget(self.new_btn)
        self.warning = label("", 13, ERROR, True)
        self.warning.hide()
        self.work.addWidget(self.warning)
        search_bar = layout(gap=4)
        self.work.addLayout(search_bar)
        self.filters = {}
        for key in ("", "running", "queued", "review"):
            btn = button("", lambda k=key: self.filter(k), "filter", height=34)
            btn.setCheckable(True)
            self.filters[key] = btn
            search_bar.addWidget(btn)
        self.more = button("更多状态", self.choose_state, "filter", "down", 34)
        self.more.setCheckable(True)
        search_bar.addWidget(self.more)
        self.worker_tip = Line(13, MUTED)
        search_bar.addWidget(self.worker_tip, 1)
        self.search = field(hint="搜索任务、编号、模型")
        self.search_icon = self.search.addAction(icon("search", color(MUTED), 17), QLineEdit.LeadingPosition)
        self.search.textChanged.connect(self.filter_changed)
        search_bar.addWidget(self.search)
        self.stack = QStackedWidget()
        self.work.addWidget(self.stack, 1)
        board, board_row = panel(gap=16)
        self.stack.addWidget(board)
        tasks, self.records = panel(vertical=True, gap=10, margin=(0, 0, 5, 0))
        self.task_scroll = scroll(tasks)
        board_row.addWidget(self.task_scroll, 36)
        self.details = Details(self)
        board_row.addWidget(self.details, 64)
        lessons, self.lessons = panel(vertical=True, gap=12)
        self.lesson_scroll = scroll(lessons)
        self.stack.addWidget(self.lesson_scroll)
        blank, empty = panel("paper", vertical=True, gap=12, margin=16)
        self.stack.addWidget(blank)
        empty.addStretch()
        self.illustration = symbol("welcome", None, 204)
        empty.addWidget(self.illustration)
        self.empty_title = label("", 20, INK, True)
        self.empty_title.setAlignment(Qt.AlignCenter)
        empty.addWidget(self.empty_title)
        self.empty_text = label("", 14, MUTED, wrap=True)
        self.empty_text.setAlignment(Qt.AlignCenter)
        empty.addWidget(self.empty_text)
        self.empty_btn = button("", self.empty_action, "main", height=38)
        empty.addSpacing(4)
        empty.addWidget(self.empty_btn, alignment=Qt.AlignCenter)
        empty.addStretch()
        foot = layout()
        self.work.addLayout(foot)
        self.summary = Line(12, MUTED)
        foot.addWidget(self.summary, 1)
        self.help = label(self.close_hint, 12, MUTED)
        foot.addWidget(self.help)
        self.reset_toast = QTimer(self, singleShot=True, interval=2400)
        self.reset_toast.timeout.connect(self.restore_hint)
        self.poll = QTimer(self, interval=1000)
        self.poll.timeout.connect(self.refresh)
        QShortcut(QKeySequence("Ctrl+N"), work, activated=self.create, context=Qt.WidgetWithChildrenShortcut)
        QShortcut(QKeySequence("Ctrl+F"), work, activated=self.search.setFocus, context=Qt.WidgetWithChildrenShortcut)
        QShortcut(QKeySequence("F5"), self, activated=self.refresh)
        space = self.screen().availableGeometry()
        self.resize(min(space.width() - 48, 1230), min(space.height() - 70, 805))
        self.set_theme(self.dark)
        self.refresh()
        self.poll.start()

    def closeEvent(self, event):
        if self.tray and self.tray.isVisible() and not QApplication.instance().isSavingSession():
            event.ignore()
            self.poll.stop()
            self.hide()
            return
        super().closeEvent(event)

    def restore(self):
        if self.isMinimized():
            self.setWindowState(self.windowState() & ~Qt.WindowMinimized)
        self.show()
        if not self.poll.isActive():
            self.refresh()
            self.poll.start()
        target = QApplication.activeModalWidget() or self
        if target.isMinimized():
            target.setWindowState(target.windowState() & ~Qt.WindowMinimized)
        target.raise_()
        target.activateWindow()

    def set_theme(self, dark, persist=False):
        self.dark = bool(dark)
        app = QApplication.instance()
        app.setProperty("teamDark", self.dark)
        palette = QPalette()
        for role, key in (
            (QPalette.Window, "bg"), (QPalette.WindowText, INK), (QPalette.Base, "paper"),
            (QPalette.AlternateBase, "raised"), (QPalette.Text, INK), (QPalette.PlaceholderText, MUTED),
            (QPalette.Button, "raised"), (QPalette.ButtonText, INK), (QPalette.Highlight, "button"),
            (QPalette.HighlightedText, "white"), (QPalette.ToolTipBase, "paper"), (QPalette.ToolTipText, INK),
        ):
            palette.setColor(role, QColor(color(key)))
        app.setPalette(palette)
        app.setStyleSheet(stylesheet(self.dark))
        native_title(self)
        self.theme_btn.setText("  浅色" if self.dark else "  深色")
        self.theme_btn.setToolTip("切换到浅色模式" if self.dark else "切换到深色模式")
        set_glyph(self.theme_btn, "sun" if self.dark else "moon")
        self.search_icon.setIcon(icon("search", color(MUTED), 17))
        for part in self.findChildren(QPushButton):
            if hasattr(part, "glyph"):
                set_glyph(part, part.glyph)
        for part in self.findChildren(QLabel):
            if hasattr(part, "art"):
                paint_picture(part)
        if self.usage is not None:
            self.usage.set_theme(self.dark)
        for page in self.extra.values():
            page.invalidate()
        if persist:
            self.prefs.setValue("theme", "dark" if self.dark else "light")
            self.prefs.sync()
            if self.prefs.status() != QSettings.NoError:
                self.notify("主题已切换，本机偏好暂时未保存")

    def resizeEvent(self, event):
        super().resizeEvent(event)
        if not hasattr(self, "filters"):
            return
        w, h = self.width(), self.height()
        compact = w < 1010
        self.sidebar.setFixedWidth(212 if compact else 248)
        self.config_btn.setText("  设置" if compact else "  连接设置")
        self.work.setContentsMargins(*([14 if compact or h < 675 else 24] * 4))
        self.work.setSpacing(8 if h < 675 else 15)
        self.search.setFixedWidth(142 if compact else 229)
        self.sync.setVisible(w >= 895)
        self.illustration.setVisible(h >= 595)
        self.details.status_box.setVisible(h >= 600)
        for member in self.members.values():
            member.setFixedHeight(50 if h < 710 else 54)
        self.refresh_filters()

    def notify(self, message):
        self.help.setText(message)
        font_style(self.help, 13, ACCENT, True)
        self.reset_toast.start()

    def restore_hint(self):
        self.help.setText(self.close_hint)
        font_style(self.help, 12, MUTED)

    def refresh(self):
        try:
            data = core.snapshot()
            if data != self.data or not self.members:
                if self.data and data["workers"]!=self.data.get("workers"):
                    clear(self.records)
                    self.rows.clear()
                    self.details.task=None
                    self.lesson_version=None
                self.data = data
                self.workers = {w["id"]: w for w in data["workers"]}
                self.update_sidebar()
                self.refresh_filters()
            else:
                for task in self.data["tasks"]:
                    if task["status"] in ACTIVE:
                        self.members[task["worker"]].update_tooltip(task)
            if self.pages.currentWidget() in self.extra.values():
                self.pages.currentWidget().refresh()
            elif self.pages.currentWidget() is self.usage:
                self.usage.refresh()
            elif self.library:
                self.show_lessons()
            else:
                self.show_tasks()
            self.sync.setText("●  已同步  " + stamp(time.time(), "%H:%M:%S"))
            self.warning.hide()
            available=(self.workers[self.worker]["active"] if self.worker else
                       any(w["active"] for w in self.workers.values()))
            self.new_btn.setEnabled(available)
            self.demo_btn.setEnabled(available)
        except Exception as exc:
            if self.pages.currentIndex() != 0:
                self.pages.setCurrentIndex(0)
                self.refresh_filters()
            self.sync.setText("同步暂停")
            self.warning.setText("暂时无法刷新，正在重试　" + str(exc)[:50])
            self.warning.setToolTip(str(exc).replace("<", "＜"))
            self.warning.show()
            self.new_btn.setEnabled(False)
            self.demo_btn.setEnabled(False)

    def update_sidebar(self):
        if list(self.members) != list(self.workers):
            clear(self.people)
            self.members.clear()
            for idx, (key, worker) in enumerate(self.workers.items()):
                self.members[key] = WorkerButton(worker, idx, self.pick)
                self.people.addWidget(self.members[key])
            self.people.addStretch()
        self.roster.setText(f"在岗成员   {sum(w['active'] for w in self.workers.values())}")
        for wid, member in self.members.items():
            member.update_worker(self.workers[wid], [t for t in self.data["tasks"] if t["worker"] == wid])
        self.book_btn.setText(f'  经验库     {len(self.data["lessons"])}')

    def navigate(self, library):
        self.pages.setCurrentIndex(0)
        self.library = library
        self.pick("")

    def show_extra(self, name):
        from team_ui import Members, Sessions
        if name not in self.extra:
            page={"people":Members,"sessions":Sessions}[name](self)
            self.pages.addWidget(page)
            self.extra[name]=page
        self.pages.setCurrentWidget(self.extra[name])
        self.worker=""
        self.library=False
        self.refresh_filters()
        self.refresh()

    def open_record(self, task_id):
        self.navigate(False)
        self.search.setText(task_id)
        self.choose_task(task_id)

    def show_usage(self):
        if self.usage is None:
            try:
                from usage_ui import UsagePanel
                panel = UsagePanel()
                panel.set_theme(self.dark)
                self.pages.addWidget(panel)
                self.usage = panel
            except Exception as exc:
                self.usage_btn.setChecked(False)
                self.notify("暂时无法加载用量统计")
                self.usage_btn.setToolTip(str(exc).replace("<", "＜"))
                return
        self.pages.setCurrentWidget(self.usage)
        self.worker = ""
        self.refresh_filters()
        self.refresh()

    def pick(self, worker):
        if self.pages.currentIndex() != 0:
            self.pages.setCurrentIndex(0)
            self.library = False
        self.worker = worker if self.worker != worker else ""
        self.state = ""
        with QSignalBlocker(self.search):
            self.search.clear()
        self.filter_changed()

    def filter(self, state):
        self.state = state
        self.filter_changed()

    def choose_state(self):
        menu = QMenu(self)
        for key, item in STATES.items():
            if key not in self.filters or self.filters[key].isHidden():
                menu.addAction(item, lambda checked=False, k=key: self.filter(k))
        menu.exec(self.more.mapToGlobal(self.more.rect().bottomLeft()))
        menu.deleteLater()
        self.refresh_filters()

    def filter_changed(self):
        self.page_size = 50
        self.selected = ""
        self.task_scroll.verticalScrollBar().setValue(0)
        self.lesson_scroll.verticalScrollBar().setValue(0)
        self.refresh_filters()
        self.refresh()

    def refresh_filters(self):
        if not self.data:
            return
        lib = self.library
        current=self.pages.currentWidget()
        self.board_btn.setChecked(not lib and self.pages.currentIndex()==0)
        self.book_btn.setChecked(lib and self.pages.currentIndex()==0)
        self.usage_btn.setChecked(current is self.usage)
        self.people_btn.setChecked(current is self.extra.get("people"))
        self.sessions_btn.setChecked(current is self.extra.get("sessions"))
        self.all.setChecked(not self.worker)
        for key, btn in self.members.items():
            btn.setChecked(key == self.worker)
        prefix = self.workers[self.worker]["name"] + " · " if self.worker else ""
        self.title.put(prefix + ("经验库" if lib else "任务看板"))
        self.demo_btn.setVisible(not lib)
        self.new_btn.setText("记录经验" if lib else "派发任务")
        self.search.setPlaceholderText("搜索标题、内容" if lib else "搜索任务、编号、模型")
        self.worker_tip.put("派单时会优先附上近期的全员经验和该成员的专属经验。" if lib else "")
        rows = [t for t in self.data["tasks"] if not self.worker or t["worker"] == self.worker]
        for key, btn in self.filters.items():
            btn.setVisible(not lib and (self.width() >= 930 or key != "queued"))
            btn.setChecked(key == self.state)
            n = sum(self.matches_status(t, key) for t in rows)
            btn.setText((STATES[key] if key else "全部") + "  " + str(n))
        self.more.setVisible(not lib)
        on = self.state not in self.filters or self.filters[self.state].isHidden()
        self.more.setChecked(on)
        self.more.setText(STATES[self.state] if on and self.state else "更多")
        running = sum(t["status"] in ACTIVE for t in self.data["tasks"])
        self.summary.put(f'共 {len(self.data["lessons"])} 条经验' if lib else
                         f'全队并发  {running} / {self.data["limit"]}    ·    {len(self.data["tasks"])} 项任务')

    @staticmethod
    def matches_status(t, key):
        return not key or t["status"] == key or (key == "running" and t["status"] in ACTIVE)

    def show_empty(self):
        self.stack.setCurrentIndex(2)
        filtered = bool(self.state or self.search.text().strip())
        if filtered:
            title, text, action = "没有匹配的记录", "可以更换关键词，或清除当前的筛选条件。", "清除筛选"
        elif not any(w["active"] for w in self.workers.values()) or (self.worker and not self.workers[self.worker]["active"]):
            title,text,action="暂无记录","可在成员管理中新增成员或恢复已解聘的成员。","成员管理"
        elif self.library:
            title, text, action = "写下第一条经验", "记录已经复核的做法和容易踩的坑，后续任务会带上相关经验。", "记录经验"
        elif self.worker:
            title, text, action = "还没有派给这位成员的任务", self.workers[self.worker]["description"], "派给此人"
        else:
            title, text, action = "从第一项任务开始", "可以先离线试跑，查看排队、执行和复核的全过程。", "离线试跑"
        self.empty_title.setText(title)
        self.empty_text.setText(text)
        self.empty_btn.setText(action)

    def empty_action(self):
        if self.state or self.search.text().strip():
            self.navigate(self.library)
        elif not self.new_btn.isEnabled():
            self.show_extra("people")
        elif self.library or self.worker:
            self.create()
        else:
            self.demo()

    def choose_task(self, task_id):
        self.selected = task_id
        self.refresh()

    def load_more(self):
        self.page_size += 50
        self.refresh()

    def show_tasks(self):
        query = self.search.text().strip().casefold()
        tasks = [t for t in self.data["tasks"]
                 if (not self.worker or t["worker"] == self.worker)
                 and self.matches_status(t, self.state)
                 and query in " ".join([t["title"], t["model"], t["id"], self.workers[t["worker"]]["name"]]).casefold()]
        if not tasks:
            self.show_empty()
            return
        current = tasks[:self.page_size]
        if list(self.rows) != [t["id"] for t in current] or self.more_rows != (len(tasks) > len(current)):
            clear(self.records)
            self.rows.clear()
            for t in current:
                row = TaskButton(t, self.workers[t["worker"]], list(self.workers).index(t["worker"]), self.choose_task)
                self.rows[t["id"]] = row
                self.records.addWidget(row)
            self.more_rows = len(tasks) > len(current)
            if self.more_rows:
                self.records.addWidget(button("加载更多", self.load_more))
            self.records.addStretch()
        if self.selected not in self.rows:
            self.selected = current[0]["id"]
        for t in current:
            self.rows[t["id"]].setChecked(t["id"] == self.selected)
            self.rows[t["id"]].update_task(t)
        selected = next(t for t in current if t["id"] == self.selected)
        previous = self.details.task
        if not previous or any(previous.get(key) != value for key, value in selected.items()) or selected["status"] in ACTIVE:
            record = core.detail(self.selected)
        else:
            record = previous
        self.details.update_task(record, self.workers[record["worker"]], list(self.workers).index(record["worker"]))
        self.stack.setCurrentIndex(0)

    def show_lessons(self):
        q = self.search.text().strip().casefold()
        items = [l for l in self.data["lessons"] if (not self.worker or not l["worker"] or self.worker == l["worker"])
                 and q in (l["title"] + " " + l["body"]).casefold()]
        if not items:
            self.show_empty()
            return
        self.stack.setCurrentIndex(1)
        if items == self.lesson_version:
            return
        self.lesson_version = items
        clear(self.lessons)
        for l in items:
            card, box = panel("paper", vertical=True, gap=9, margin=17)
            self.lessons.addWidget(card)
            head = layout()
            box.addLayout(head)
            head.addWidget(label(l["title"], 16, INK, True, True), 1)
            head.addWidget(button("移除", lambda item=l: self.forget(item), "danger", height=30))
            body = label(l["body"], 14, "subtle", wrap=True)
            body.setTextInteractionFlags(Qt.TextSelectableByMouse | Qt.TextSelectableByKeyboard)
            box.addWidget(body)
            scope = self.workers[l["worker"]]["name"] if l["worker"] else "全员"
            source = "　·　#" + l["task"] if l["task"] else ""
            box.addWidget(label(scope + source + "　·　" + stamp(l["created"]), 12, MUTED))
        self.lessons.addStretch()

    def worker_box(self, selected, all_members=False):
        box = WorkerChoice()
        box.setFixedHeight(40)
        if all_members:
            box.addItem("全员共享", "")
        for i, (key, employee) in enumerate(self.workers.items()):
            if not employee["active"]:
                continue
            box.addItem(QIcon(avatar(i, 32, is_dark())), employee["name"] + "　·　" + employee["model"], key)
        box.setCurrentIndex(max(0, box.findData(selected)))
        return box

    def create(self):
        if not self.workers:
            return
        self.learn() if self.library else self.dispatch()

    def submitted(self, task_id):
        self.navigate(False)
        self.choose_task(task_id)
        self.notify("任务已加入队列")

    def dispatch(self, parent=None, worker="", *, handoff=None):
        from team_ui import LessonPicker
        if not any(w["active"] for w in self.workers.values()):
            self.notify("请先添加或恢复成员")
            return
        follow = parent is not None
        name = "换人交接" if handoff else "续派任务" if follow else "派发任务"
        form = Form(self, name, width=603)
        target = parent["worker"] if follow else worker or self.worker
        who = form.add("交给哪位成员", self.worker_box(target))
        if handoff:
            pos=who.findData(handoff["worker"])
            if pos>=0:
                who.removeItem(pos)
            if not who.count():
                form.deleteLater()
                return
            form.hint("来自 #"+handoff["id"]+"，将为接手人另开会话。只发送你在这里填写的内容和选中的材料。")
        who.setEnabled(not follow)
        role = label("", 13, MUTED, wrap=True)
        form.form.addWidget(role)
        title = form.add("任务标题", field(("续派 · " + parent["title"]) if follow else "", "用一句话说明目标"))
        desc = form.add("任务要求", editor("说明背景、限制、期望的交付物和验收条件。成员只能看到发送的内容。"))
        desc.setMinimumHeight(117)
        brief=form.add("交接摘要（必填，不传原会话）" if handoff else "交接摘要（选填，填写后不带旧对话）",editor("定案、证据、失效项、待验证的问题。最多 3000 字符。"))
        brief.setFixedHeight(66)
        files = form.add("项目内的附件路径，每行一个（可选）", editor("最多 8 个文件，可选文字、代码、PNG、JPEG 或 WebP 图片。"))
        files.setFixedHeight(76)
        row = layout()
        form.form.addLayout(row)

        def pick_files():
            paths, _ = QFileDialog.getOpenFileNames(form, "选择项目附件", str(core.ROOT), "项目文件 (*)")
            if paths:
                names = []
                for value in paths:
                    path = Path(value)
                    names.append((path.relative_to(core.ROOT) if path.is_relative_to(core.ROOT) else path).as_posix())
                files.appendPlainText("\n".join(names))

        row.addWidget(button("选择附件", pick_files, "link", "plus", 28))
        row.addStretch()
        row.addWidget(button("连接设置", lambda: self.settings(form), "link", "gear", 28))
        picker=form.add("本次携带的经验",LessonPicker())
        if handoff:
            picker.mode.setCurrentIndex(2)
        warning = form.hint("")

        def explain():
            w = self.workers[who.currentData()]
            picker.bind(w["id"],self.data["lessons"])
            role.setText(w["description"] + ("　·　尚未配置密钥" if not w["ready"] else ""))
            include = "成员分工、标题、要求、附件和上方列出的经验"
            if brief.toPlainText().strip():
                include += "和交接摘要（不重发旧对话或旧附件）"
            elif follow:
                include += f'，以及 #{parent["id"]} 的要求、答复和复核意见（不重发旧附件）'
            warning.setText(f'将向 {PROVIDERS[w["provider"]]} 发送{include}。请勿包含凭据或隐私。调用可能计费。')

        def send():
            if handoff and not brief.toPlainText().strip():
                raise ValueError("请填写给接手人的交接摘要。")
            paths = [p.strip() for p in files.toPlainText().splitlines() if p.strip()]
            form.task_id = core.submit(who.currentData(), title.text().strip(), desc.toPlainText(),
                                       paths, parent["id"] if follow else None,brief=brief.toPlainText().strip() or None,
                                       lessons=picker.selection())

        brief.textChanged.connect(explain)
        who.currentIndexChanged.connect(explain)
        form.finished.connect(lambda: files.clear())
        form.update_status = explain
        explain()
        (desc if follow else title).setFocus()
        if form.run("确认派发", send, 707):
            self.submitted(form.task_id)

    def demo(self):
        form = Form(self, "离线试跑", "向本机队列加入一项交易校验演示。无需密钥，不访问外部服务，也不会产生模型费用。")
        who = form.add("演示成员", self.worker_box(self.worker or "qa"))

        def run_demo():
            form.task_id = core.demo(who.currentData())

        if form.run("开始试跑", run_demo, 275):
            self.submitted(form.task_id)

    def review(self, task, approved):
        title = "复核通过" if approved else "退回任务"
        form = Form(self, title, "#" + task["id"] + "　" + task["title"])
        note = form.add("复核意见（可选）", editor("记录验收依据、遗漏或下一次需要修改的内容。"))
        note.setMinimumHeight(130)
        if task["source"] == "pi":
            form.hint("复核意见保存在本地，续派时会随上一轮任务和答复发往对应模型。")
        if form.run(title, lambda: core.review(task["id"], approved, note.toPlainText()), 415,
                    "main" if approved else "danger"):
            self.filter("")
            self.choose_task(task["id"])
            self.notify("复核记录已保存")

    def cancel(self, task):
        form = Form(self, "取消这项任务？", f'#{task["id"]}　{task["title"]}\n已发出的内容无法撤回，已产生的调用费用可能仍会计入。')
        if form.run("确认取消", lambda: core.cancel(task["id"]), 192, "danger"):
            self.refresh()
            self.notify("已提交取消请求")

    def learn(self, task=None):
        form = Form(self, "记录经验", f'来自任务 #{task["id"]}' if task else "")
        who = form.add("适用成员", self.worker_box(task["worker"] if task else self.worker, True))
        title = form.add("经验标题", field(task["title"] if task else "", "给经验起一个方便检索的名字"))
        body = form.add("已复核的做法", editor("什么情况下容易出错？怎样处理？如何验证？"))
        body.setMinimumHeight(142)
        form.hint("后续派单会优先带上近期适用的经验，并发给对应外部模型。请只保存已经复核、可以对外发送的内容。")
        if form.run("保存经验", lambda: core.learn(title.text(), body.toPlainText(), who.currentData(),
                                                task["id"] if task else ""), 550):
            self.navigate(True)
            self.notify("已保存到经验库")

    def forget(self, lesson):
        form = Form(self, "从经验库移除？", lesson["title"] + "\n移除后无法恢复。已派发的任务不会受到影响。")
        if form.run("确认移除", lambda: core.forget(lesson["id"]), 195, "danger"):
            self.refresh()
            self.notify("已移除这条经验")

    def settings(self, owner=None):
        form = Form(owner or self, "连接设置", "密钥保存到当前用户的 Windows 凭据管理器。已存密钥不会显示，留空可保持不变。")
        entries = {}

        def remove(provider):
            confirm = Form(form, f"清除 {PROVIDERS[provider]} 的凭据？", "这会移除本机存储的密钥。若环境变量仍存在，工作台会继续使用它。", width=465)
            if confirm.run("确认清除", lambda: core.set_key(provider, ""), 185, "danger"):
                entries[provider].clear()
                self.refresh()
                form.accept()
                self.notify("已清除本机凭据")

        for key, name in PROVIDERS.items():
            row = layout()
            row.addWidget(label(name, 15, INK, True))
            ready = self.data.get("keys", {}).get(key)
            row.addWidget(label("● 已配置" if ready else "未配置", 12, ACCENT if ready else MUTED))
            row.addStretch()
            row.addWidget(button("清除本机凭据", lambda k=key: remove(k), "link", height=28))
            form.form.addLayout(row)
            key_box = field(hint="粘贴新密钥")
            key_box.setEchoMode(QLineEdit.Password)
            form.form.addWidget(key_box)
            entries[key] = key_box
        form.form.addWidget(label("GLM 使用 open.bigmodel.cn，DeepSeek 使用 api.ginka.cloud。也支持 GLM_API_KEY 和 NOBI_GINKA_API_KEY。", 12, MUTED, wrap=True))

        def save():
            for key, box in entries.items():
                if box.text().strip():
                    core.set_key(key, box.text())
                    box.clear()

        accepted = form.run("保存设置", save, 415)
        for box in entries.values():
            box.clear()
        self.refresh()
        if owner:
            owner.update_status()
        if accepted:
            self.notify("连接设置已更新")


class Desktop:
    """托盘与界面共用一个事件循环，静默启动时等到首次打开才读任务库。"""

    def __init__(self, app):
        self.app = app
        self.window = None
        self.tray = None
        self.exiting = False

    def start(self, silent=False):
        from desktop_instance import register
        has_tray = QSystemTrayIcon.isSystemTrayAvailable()
        if silent and not has_tray:
            # 没有通知区域时不拦截其他启动请求，也不弹出窗口。
            return 1
        if not register(self.app, core.DATA, self.open, silent):
            return 0
        if has_tray:
            self.app.setQuitOnLastWindowClosed(False)
            self.tray = QSystemTrayIcon(QIcon(logo(64)), self.app)
            self.tray.setToolTip("小队工作台")
            self.menu = QMenu()
            self.menu.setDefaultAction(self.menu.addAction("打开工作台", self.open))
            self.menu.addSeparator()
            self.menu.addAction("退出工作台", self.quit)
            self.tray.setContextMenu(self.menu)
            self.tray.activated.connect(self.activated)
            self.app.aboutToQuit.connect(self.tray.hide)
            self.tray.show()
        if not silent:
            self.open()
        return self.app.exec()

    def activated(self, reason):
        if reason in (QSystemTrayIcon.Trigger, QSystemTrayIcon.DoubleClick):
            self.open()

    def open(self):
        if self.exiting:
            return
        if self.window is None:
            from migration import offer_restore
            offer_restore()
            self.window = MainWindow(self.tray)
        self.window.restore()

    def quit(self):
        self.exiting = True
        self.tray.hide()
        self.app.quit()


def main():
    app = QApplication(sys.argv)
    app.setApplicationName("小队工作台")
    app.setStyle("Fusion")
    app.setFont(QFont("Microsoft YaHei UI", 10))
    app.setStyleSheet(STYLES)
    return Desktop(app).start(silent="--tray" in sys.argv)


if __name__ == "__main__":
    sys.exit(main())

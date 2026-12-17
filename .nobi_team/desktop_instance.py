"""同一 Windows 会话的同一工作台只开一份，重复启动时唤回原窗口。"""

import ctypes
import hashlib

import win32api
import win32con
import win32event
import win32gui
import win32process
from PySide6.QtCore import QTimer


def register(app, data_dir, restore, silent):
    # 数据目录区分用户、项目和隔离测试。只在创建消息窗口的瞬间互斥。
    key = hashlib.sha256(str(data_dir).casefold().encode()).hexdigest()[:24]
    name = "NobiTeam.Desktop." + key
    mutex = win32event.CreateMutex(None, False, "Local\\" + name)
    try:
        result = win32event.WaitForSingleObject(mutex, 5000)
        if result not in (win32event.WAIT_OBJECT_0, win32event.WAIT_ABANDONED):
            raise TimeoutError("等待工作台启动超时。")
        try:
            return _register_locked(app, name, restore, silent)
        finally:
            win32event.ReleaseMutex(mutex)
    finally:
        mutex.Close()


def _register_locked(app, name, restore, silent):
    # HWND_MESSAGE 不会出现在桌面或任务栏，进程结束后由系统回收。
    other = win32gui.FindWindowEx(win32con.HWND_MESSAGE, 0, name, None)
    if other:
        if not silent:
            _, pid = win32process.GetWindowThreadProcessId(other)
            if app.platformName() == "windows":
                ctypes.windll.user32.AllowSetForegroundWindow(pid)
            win32gui.PostMessage(other, win32con.WM_APP, 0, 0)
        return False

    def request_open(hwnd, message, wparam, lparam):
        QTimer.singleShot(0, restore)
        return 0

    cls = win32gui.WNDCLASS()
    cls.hInstance = win32api.GetModuleHandle(None)
    cls.lpszClassName = name
    cls.lpfnWndProc = {win32con.WM_APP: request_open}
    atom = win32gui.RegisterClass(cls)
    handle = win32gui.CreateWindow(atom, "", 0, 0, 0, 0, 0, win32con.HWND_MESSAGE,
                                   0, cls.hInstance, None)

    def cleanup():
        win32gui.DestroyWindow(handle)
        win32gui.UnregisterClass(atom, cls.hInstance)

    app.aboutToQuit.connect(cleanup)
    return True

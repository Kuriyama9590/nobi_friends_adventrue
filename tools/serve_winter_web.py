"""本机试玩。仓库内默认选最新校验通过的包，也可用 --site 指定导出目录。

便携包将本脚本、同名 cmd、SHA256SUMS.txt 和 site 文件夹并排放置。
清单验证文件完整性，请只运行来自可信来源的包。
"""

import argparse
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
import re
import socket
from socketserver import TCPServer
import stat
import sys


HERE = Path(__file__).absolute().parent
HOST, PORT = "127.0.0.1", 8765
AUTHORITY = f"{HOST}:{PORT}"
ORIGIN = "http://" + AUTHORITY
MANIFEST = "SHA256SUMS.txt"
# 与 build_winter_web.py 的 WEB_FILES 一致。便携包无需携带构建工具或项目源码。
WEB_FILES = ("index.html", "index.js", "index.pck", "index.wasm", "index.png", "index.icon.png",
             "index.apple-touch-icon.png", "index.audio.worklet.js", "index.audio.position.worklet.js")
ROUTES = {"/" + name: name for name in WEB_FILES}
ROUTES["/"] = "index.html"
TYPES = {".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8",
         ".wasm": "application/wasm", ".png": "image/png", ".pck": "application/octet-stream"}
POLICY = (
    "default-src 'self'; base-uri 'none'; frame-ancestors 'none'; frame-src 'none'; "
    "object-src 'none'; form-action 'none'; connect-src 'self' http://127.0.0.1:8787 blob: data:; "
    "script-src 'self' 'unsafe-inline' 'unsafe-eval' blob:; worker-src 'self' blob:; "
    "style-src 'self' 'unsafe-inline'; img-src 'self' blob: data:; media-src 'self' blob: data:"
)


def checked(path, directory=False):
    info = path.lstat()
    if stat.S_ISLNK(info.st_mode) or getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT:
        raise ValueError(f"不允许链接或重解析点：{path.name}")
    if directory:
        if not stat.S_ISDIR(info.st_mode):
            raise ValueError(f"需要目录：{path.name}")
    elif not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
        raise ValueError(f"需要独立普通文件：{path.name}")
    return info


def local_directory(path):
    if str(path).startswith(("//", "\\\\")):
        raise ValueError("请使用本地磁盘上的目录")
    path = Path(os.path.abspath(path))
    if os.name == "nt":
        import ctypes
        if path.drive.startswith("\\\\") or ctypes.windll.kernel32.GetDriveTypeW(path.anchor) == 4:
            raise ValueError("不支持网络共享目录或映射网络驱动器")
    for part in (*reversed(path.parents), path):
        checked(part, directory=True)
    return path


def read_file(path, manifest=False):
    before = checked(path)
    if not before.st_size or (manifest and before.st_size > 4096):
        raise ValueError(f"文件大小异常：{path.name}")
    fd = os.open(path, os.O_RDONLY | getattr(os, "O_BINARY", 0) | getattr(os, "O_NOFOLLOW", 0))
    with os.fdopen(fd, "rb") as stream:
        if not os.path.samestat(before, os.fstat(fd)):
            raise ValueError(f"校验时文件被替换：{path.name}")
        data = stream.read(before.st_size)
        if len(data) != before.st_size or stream.read(1):
            raise ValueError(f"校验时文件长度改变：{path.name}")
    return data


def load_site(path):
    site = local_directory(path)
    if {entry.name for entry in site.iterdir()} != set(WEB_FILES):
        raise ValueError("site 必须恰好包含官方导出的九个网页资源")
    hashes = {}
    for line in read_file(site.parent / MANIFEST, manifest=True).decode("ascii").splitlines():
        match = re.fullmatch(r"([0-9a-fA-F]{64})  ([a-z.-]+)", line)
        if not match or match[2] not in WEB_FILES or match[2] in hashes:
            raise ValueError("SHA256SUMS.txt 格式错误、文件名重复或含未知资源")
        hashes[match[2]] = match[1].lower()
    if set(hashes) != set(WEB_FILES):
        raise ValueError("SHA256SUMS.txt 缺少资源")
    # 仅提供已核验的字节。运行期间即使目录被替换，也不再从磁盘打开文件。
    assets = {}
    for name in WEB_FILES:
        data = read_file(site / name)
        if hashlib.sha256(data).hexdigest() != hashes[name]:
            raise ValueError(f"SHA-256 不匹配：{name}")
        assets[name] = data
    return site, assets


def choose_site(explicit):
    if explicit is not None:
        return load_site(explicit)
    here = local_directory(HERE)
    if any(item.name in ("site", MANIFEST) for item in here.iterdir()):
        return load_site(here / "site")
    work = local_directory(here.parent / "game/builds/web-work")
    for build in sorted(work.glob("web-*"), reverse=True, key=lambda entry: entry.name):
        try:
            return load_site(build / "site")
        except (OSError, ValueError) as exc:
            print(f"跳过 {build.name}，{exc}", file=sys.stderr)
    raise ValueError("没有通过完整性校验的网页包，请检查导出结果或指定 --site")


class LocalServer(ThreadingHTTPServer):
    allow_reuse_address = False
    daemon_threads = True

    def server_bind(self):
        if hasattr(socket, "SO_EXCLUSIVEADDRUSE"):
            self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
        # 避免 HTTPServer.server_bind 对服务地址做主机名查询。
        TCPServer.server_bind(self)
        self.server_name, self.server_port = self.server_address

    def get_request(self):
        client, address = super().get_request()
        client.settimeout(30)
        return client, address


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def send_error(self, code, message=None, explain=None):
        # 不回显请求目标、请求头或方法。
        self.close_connection = True
        self.send_response(code)
        if code == 405:
            self.send_header("Allow", "GET, HEAD")
        self.send_header("Content-Length", "0")
        self.send_header("Connection", "close")
        self.end_headers()

    def parse_request(self):
        if not super().parse_request():
            return False
        if self.request_version not in ("HTTP/1.0", "HTTP/1.1"):
            self.send_error(400)
            return False
        if self.command not in ("GET", "HEAD"):
            self.send_error(405)
            return False
        if ("Transfer-Encoding" in self.headers or "Expect" in self.headers
                or self.headers.get_all("Content-Length", []) not in ([], ["0"])):
            self.send_error(400)
            return False
        # BaseHTTPRequestHandler 会折叠开头的双斜线，必须同时核对原始请求目标。
        if self.path not in ROUTES or self.requestline.split()[1] != self.path:
            self.send_error(404)
            return False
        if (self.headers.get_all("Host") != [AUTHORITY]
                or self.headers.get_all("Origin", []) not in ([], [ORIGIN])
                or self.headers.get_all("Sec-Fetch-Site", []) not in ([], ["none"], ["same-origin"])
                or any(not value.startswith(ORIGIN + "/") for value in self.headers.get_all("Referer", []))):
            self.send_error(403)
            return False
        return True

    def do_GET(self):
        name = ROUTES[self.path]
        body = self.server.assets[name]
        self.send_response(200)
        self.send_header("Content-Type", TYPES[Path(name).suffix])
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Security-Policy", POLICY)
        self.send_header("Cross-Origin-Resource-Policy", "same-origin")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "same-origin")
        self.end_headers()
        if self.command == "GET":
            try:
                self.wfile.write(body)
            except (ConnectionError, TimeoutError):
                # 浏览器刷新或中止下载后可重新请求同一份已校验资源。
                pass

    do_HEAD = do_GET


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--site", type=Path, help="已导出的 site 目录，SHA256SUMS.txt 位于其上一级")
    args = parser.parse_args()
    print("正在核对网页包的九个文件，请稍候……", flush=True)
    try:
        site, assets = choose_site(args.site)
    except (OSError, ValueError, MemoryError) as exc:
        print(f"无法准备网页包，服务未启动。{exc}", file=sys.stderr)
        return 1
    try:
        server = LocalServer((HOST, PORT), Handler)
    except OSError as exc:
        print(f"无法使用 {AUTHORITY}。请检查端口是否已被占用，关闭旧服务后重试。{exc}", file=sys.stderr)
        return 1
    with server:
        server.assets = assets
        print(f"已核对网页包：{site}")
        print(f"请在本机浏览器中打开 {ORIGIN}/")
        print("请始终使用同一浏览器、同一用户配置和上述地址。更换端口、改用 localhost 或使用隐私窗口会隔离存档。")
        print("进度保存在浏览器中。清理网站数据或换机前，请先在游戏里下载备份。")
        print("关闭时请先保存，等浏览器提示保存成功后关闭游戏页，再回到这里按 Ctrl+C。", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            print("\n本机试玩服务已关闭。")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

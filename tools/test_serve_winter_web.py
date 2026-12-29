"""本机 Web 试玩服务验收。仓库根目录运行 python -B -m unittest -v tools.test_serve_winter_web。

只使用临时生成的小包。实际监听由系统分配回环端口，不依赖导出目录或浏览器。
"""

from contextlib import contextmanager, redirect_stderr, redirect_stdout
from hashlib import sha256
from io import StringIO
from pathlib import Path
import os
import socket
import tempfile
import threading
import unittest
from unittest.mock import patch

if __package__:
    from . import serve_winter_web as web
else:
    import serve_winter_web as web


# 独立列出契约，服务端误删或误增文件时不能让测试跟着变化。
FILES = {
    "index.html": "text/html",
    "index.js": "text/javascript",
    "index.pck": "application/octet-stream",
    "index.wasm": "application/wasm",
    "index.png": "image/png",
    "index.icon.png": "image/png",
    "index.apple-touch-icon.png": "image/png",
    "index.audio.worklet.js": "text/javascript",
    "index.audio.position.worklet.js": "text/javascript",
}
APPLE = "index.apple-touch-icon.png"
SUMS = "SHA256SUMS.txt"
LOOPBACK = "127.0.0.1"


def manifest(assets):
    return "".join(f"{sha256(data).hexdigest()}  {name}\n" for name, data in assets.items())


def make_package(folder, tag="甲"):
    site = folder / "site"
    site.mkdir(parents=True, exist_ok=True)
    assets = {}
    for i, name in enumerate(FILES, 1):
        data = f"{tag} / {name}\n".encode("utf-8") + bytes(range(i))
        assets[name] = data
        (site / name).write_bytes(data)
    (folder / SUMS).write_text(manifest(assets), encoding="ascii")
    return site, assets


class TemporaryRepo(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="winter-http-test-")
        self.addCleanup(temp.cleanup)
        root = Path(temp.name).resolve()
        self.tools = root / "tools"
        self.tools.mkdir()
        self.work = root / "game/builds/web-work"
        self.work.mkdir(parents=True)
        replace = patch.object(web, "HERE", self.tools)
        replace.start()
        self.addCleanup(replace.stop)
        self.folder = self.work / "web-20261229-120000"
        self.site, self.assets = make_package(self.folder)


class PackageTests(TemporaryRepo):
    def test_official_names_and_hyphenated_apple_icon(self):
        self.assertCountEqual(web.WEB_FILES, FILES)
        self.assertEqual(web.ROUTES, {"/": "index.html", **{"/" + n: n for n in FILES}})
        site, loaded = web.load_site(self.site)
        self.assertEqual(site, self.site)
        self.assertEqual(loaded[APPLE], self.assets[APPLE])
        self.assertEqual(loaded, self.assets)

    def test_directory_must_match_even_with_matching_manifest(self):
        for change in ("missing", "extra", "renamed", "directory"):
            with self.subTest(change=change):
                site, files = make_package(self.work / change)
                if change == "missing":
                    (site / APPLE).unlink()
                    del files[APPLE]
                elif change == "extra":
                    files["extra.txt"] = b"extra"
                    (site / "extra.txt").write_bytes(files["extra.txt"])
                elif change == "renamed":
                    alias = "index.apple.touch.icon.png"
                    (site / APPLE).rename(site / alias)
                    files[alias] = files.pop(APPLE)
                else:
                    (site / APPLE).unlink()
                    (site / APPLE).mkdir()
                (site.parent / SUMS).write_text(manifest(files), encoding="ascii")
                with self.assertRaises(ValueError):
                    web.load_site(site)

    def test_invalid_manifest(self):
        lines = manifest(self.assets).splitlines(keepends=True)
        valid = "".join(lines)
        cases = {
            "empty": "", "oversize": valid + " " * 4097,
            "missing": "".join(lines[:-1]), "duplicate": valid + lines[0],
            "unknown": valid.replace(APPLE, "index.other.png"),
            "relative": valid.replace(APPLE, "../" + APPLE),
            "short_digest": valid[1:], "long_digest": "a" + valid,
            "non_hex": "z" + valid[1:], "separator": valid.replace("  ", " ", 1),
        }
        for label, contents in cases.items():
            with self.subTest(case=label):
                (self.folder / SUMS).write_text(contents, encoding="ascii")
                with self.assertRaises(ValueError):
                    web.load_site(self.site)
        (self.folder / SUMS).unlink()
        with self.assertRaises((ValueError, OSError)):
            web.load_site(self.site)

    def test_same_length_corruption_truncation_and_empty_resource(self):
        for name, original in self.assets.items():
            with self.subTest(file=name):
                path = self.site / name
                path.write_bytes(bytes([original[0] ^ 1]) + original[1:])
                with self.assertRaises(ValueError):
                    web.load_site(self.site)
                path.write_bytes(original)
        path = self.site / "index.pck"
        path.write_bytes(self.assets[path.name][:-1])
        with self.assertRaises(ValueError):
            web.load_site(self.site)
        path.write_bytes(b"")
        (self.folder / SUMS).write_text(manifest({**self.assets, path.name: b""}), encoding="ascii")
        with self.assertRaises(ValueError):
            web.load_site(self.site)

    def test_hard_link_rejected_even_with_correct_digest(self):
        try:
            os.link(self.site / APPLE, self.folder / "copy.png")
        except (NotImplementedError, OSError) as exc:
            self.skipTest(f"临时文件系统不支持硬链接：{exc}")
        with self.assertRaises(ValueError):
            web.load_site(self.site)

    def test_linked_directory_rejected(self):
        alias = self.folder / "linked-site"
        if os.name == "nt":
            import _winapi
            _winapi.CreateJunction(str(self.site), str(alias))
        else:
            alias.symlink_to(self.site, target_is_directory=True)
        with self.assertRaises(ValueError):
            web.load_site(alias)

    def test_latest_valid_fallback_and_explicit_selection(self):
        newest = make_package(self.work / "web-20261229-130000", "乙")
        partial = self.work / "web-20261229-150000"
        (partial / "site").mkdir(parents=True)
        broken, _ = make_package(self.work / "web-20261229-140000", "损坏")
        (broken / "index.wasm").write_bytes(b"changed")
        make_package(self.work / "unrelated-20991231-235959", "忽略")
        with redirect_stderr(StringIO()):
            self.assertEqual(web.choose_site(None), newest)
            self.assertEqual(web.choose_site(self.site), (self.site, self.assets))
            with self.assertRaises(ValueError):
                web.choose_site(broken)
            (newest[0].parent / SUMS).unlink()
            self.assertEqual(web.choose_site(None), (self.site, self.assets))
            (self.folder / SUMS).unlink()
            with self.assertRaises(ValueError):
                web.choose_site(None)

    def test_portable_precedence_and_no_silent_fallback(self):
        portable = make_package(self.tools, "便携")
        self.assertEqual(web.choose_site(None), portable)
        self.assertEqual(web.choose_site(self.site), (self.site, self.assets))
        (self.tools / SUMS).unlink()
        with self.assertRaises((ValueError, OSError)):
            web.choose_site(None)

    def test_startup_bind_failure_does_not_change_port(self):
        # 这里只观察启动参数，正式端口不会被打开。
        self.assertEqual(web.HOST, LOOPBACK)
        with patch.object(web, "LocalServer", side_effect=OSError("端口占用")) as ctor, \
                patch.object(web.sys, "argv", ["serve_winter_web.py", "--site", str(self.site)]), \
                redirect_stdout(StringIO()), redirect_stderr(StringIO()):
            self.assertEqual(web.main(), 1)
        ctor.assert_called_once_with((LOOPBACK, web.PORT), web.Handler)


class HttpTests(TemporaryRepo):
    @contextmanager
    def running(self):
        _, assets = web.load_site(self.site)
        with web.LocalServer((LOOPBACK, 0), web.Handler) as server:
            self.address = server.server_address
            self.assertEqual(self.address[0], LOOPBACK)
            self.assertGreater(self.address[1], 0)
            self.authority = f"{LOOPBACK}:{self.address[1]}"
            self.origin = "http://" + self.authority
            server.assets = assets
            with patch.multiple(web, AUTHORITY=self.authority, ORIGIN=self.origin, PORT=self.address[1]):
                thread = threading.Thread(target=server.serve_forever, args=(0.02,), daemon=True)
                thread.start()
                try:
                    yield server, thread
                finally:
                    server.shutdown()
                    thread.join(timeout=3)
                    self.assertFalse(thread.is_alive(), "服务线程没有退出")

    def request(self, target="/", method="GET", headers=(), host=True, version="HTTP/1.1"):
        # 原始报文保留重复头、双斜线和编码路径。即使目标是绝对 URL，也只连接测试端口。
        lines = [f"{method} {target} {version}"]
        if host:
            lines.append("Host: " + self.authority)
        lines.extend(headers)
        lines.append("Connection: close")
        with socket.create_connection(self.address, timeout=3) as client:
            client.sendall(("\r\n".join(lines) + "\r\n\r\n").encode("ascii"))
            with client.makefile("rb") as stream:
                response = stream.read(65536)
        head, separator, body = response.partition(b"\r\n\r\n")
        self.assertTrue(separator, "响应缺少完整 HTTP 头")
        status, *fields = head.decode("iso-8859-1").split("\r\n")
        parsed = {}
        for field in fields:
            key, value = field.split(":", 1)
            parsed[key.lower()] = value.strip()
        return int(status.split()[1]), parsed, body

    def rejected(self, expected, *args, **kwargs):
        status, headers, body = self.request(*args, **kwargs)
        self.assertEqual(status, expected)
        self.assertEqual(headers["content-length"], "0")
        self.assertEqual(body, b"")
        if expected == 405:
            self.assertEqual(headers["allow"], "GET, HEAD")

    def test_get_head_mime_size_and_digest(self):
        with self.running():
            for target in ["/"] + ["/" + name for name in FILES]:
                name = target[1:] or "index.html"
                expected = self.assets[name]
                for method in ("GET", "HEAD"):
                    with self.subTest(route=target, method=method):
                        status, headers, body = self.request(target, method)
                        self.assertEqual(status, 200)
                        self.assertEqual(headers["content-type"].split(";")[0], FILES[name])
                        self.assertEqual(int(headers["content-length"]), len(expected))
                        if method == "HEAD":
                            self.assertEqual(body, b"")
                        else:
                            self.assertEqual(len(body), len(expected))
                            self.assertEqual(sha256(body).digest(), sha256(expected).digest())

    def test_exact_paths_only(self):
        with self.running():
            for target in ("/site/", "/SHA256SUMS.txt", "/../index.js", "/%2e%2e/index.js",
                           "//index.js", "/index.js/", "/index.js?x=1", "/index.js#x",
                           "/Index.html", "/%69ndex.html", "/index.apple.touch.icon.png",
                           "/index.js%00", "/index.js\\other", self.origin + "/index.js"):
                with self.subTest(path=target):
                    self.rejected(404, target)

    def test_same_origin_and_rejections(self):
        with self.running():
            valid = ("Origin: " + self.origin, "Referer: " + self.origin + "/index.html",
                     "Sec-Fetch-Site: same-origin")
            self.assertEqual(self.request("/index.pck", headers=valid)[0], 200)
            self.assertEqual(self.request(headers=("Sec-Fetch-Site: none",))[0], 200)
            self.rejected(403, host=False)
            self.rejected(403, host=False, headers=(f"Host: localhost:{self.address[1]}",))
            for headers in (
                ("Host: " + self.authority,), ("Origin: null",), ("Origin: https://example.invalid",),
                ("Origin: " + self.origin, "Origin: " + self.origin),
                ("Origin: " + self.origin + "0",), ("Referer: " + self.origin + ".invalid/",),
                ("Referer: https://example.invalid/",), ("Sec-Fetch-Site: cross-site",),
                ("Sec-Fetch-Site: same-site",), ("Sec-Fetch-Site: none", "Sec-Fetch-Site: same-origin"),
            ):
                with self.subTest(headers=headers):
                    self.rejected(403, headers=headers)

    def test_methods_and_ambiguous_requests(self):
        with self.running():
            for method in ("POST", "PUT", "DELETE", "PATCH", "OPTIONS", "TRACE", "CONNECT", "get"):
                with self.subTest(method=method):
                    self.rejected(405, method=method)
            for headers in (("Transfer-Encoding: chunked",), ("Expect: 100-continue",),
                            ("Content-Length: 1",), ("Content-Length: -1",),
                            ("Content-Length: 0", "Content-Length: 0")):
                with self.subTest(headers=headers):
                    self.rejected(400, headers=headers)
            self.rejected(400, version="HTTP/1.2")
            self.assertEqual(self.request(version="HTTP/1.0", headers=("Content-Length: 0",))[0], 200)

    def test_security_headers_and_csp(self):
        with self.running():
            status, headers, _ = self.request()
            self.assertEqual(status, 200)
            self.assertEqual(headers["cache-control"], "no-store")
            self.assertEqual(headers["cross-origin-resource-policy"], "same-origin")
            self.assertEqual(headers["x-content-type-options"], "nosniff")
            self.assertEqual(headers["referrer-policy"], "same-origin")
            policy = {}
            for part in headers["content-security-policy"].split(";"):
                if not part.strip():
                    continue
                directive, *sources = part.split()
                self.assertNotIn(directive, policy)
                policy[directive] = set(sources)
            self.assertEqual(policy["default-src"], {"'self'"})
            for directive in ("base-uri", "frame-ancestors", "frame-src", "object-src", "form-action"):
                self.assertEqual(policy[directive], {"'none'"})
            required = {"'self'", "blob:", "data:"}
            self.assertTrue(required <= policy["connect-src"])
            # 未来云存档只允许这个精确的回环源。这里不发起连接。
            self.assertTrue(policy["connect-src"] <= required | {"http://127.0.0.1:8787"})
            self.assertIn("blob:", policy["worker-src"])
            self.assertIn("'self'", policy["script-src"])
            self.assertNotIn("sandbox", policy)
            for directive, sources in policy.items():
                if directive != "connect-src" and directive.endswith("-src"):
                    self.assertTrue(sources <= {"'self'", "'none'", "'unsafe-inline'", "'unsafe-eval'",
                                                "'wasm-unsafe-eval'", "blob:", "data:"}, directive)

    def test_snapshot_is_stable_and_shutdown_releases_socket(self):
        with self.running() as (server, thread):
            self.assertEqual(self.request()[2], self.assets["index.html"])
            _, replacement = make_package(self.folder, "新包")
            for name, old in self.assets.items():
                with self.subTest(name=name):
                    self.assertNotEqual(replacement[name], old)
                    self.assertEqual(self.request("/" + name)[2], old)
            (self.site / "index.pck").unlink()
            self.assertEqual(self.request("/index.pck")[2], self.assets["index.pck"])
        self.assertEqual(server.socket.fileno(), -1)
        self.assertFalse(thread.is_alive())
        make_package(self.folder, "新包")
        with self.running():
            self.assertEqual(self.request()[2], replacement["index.html"])
            self.assertEqual(self.request("/index.pck")[2], replacement["index.pck"])


if __name__ == "__main__":
    unittest.main()

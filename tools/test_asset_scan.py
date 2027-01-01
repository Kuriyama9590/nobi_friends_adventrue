# -*- coding: utf-8 -*-
"""tools/asset_scan.py 的标准库自测。

运行方式（任选）：
    python tools/test_asset_scan.py
    python -m unittest discover -s tools -p "test_*.py"

测试只使用临时目录，不写入仓库，不启动任何界面。
"""

from __future__ import annotations

import hashlib
import os
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import asset_scan  # noqa: E402


class AssetScanTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory(prefix="asset-scan-")
        self.root = Path(self._tmp.name)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def write(self, rel: str, data: bytes | None = None, text: str | None = None) -> Path:
        path = self.root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        if text is not None:
            path.write_text(text, encoding="utf-8")
        else:
            path.write_bytes(data or b"")
        return path

    def build_fixture(self) -> None:
        self.write("game/project.godot", text='config/icon="res://icon.svg"\n')
        self.write("game/icon.svg", text="<svg/>\n")
        self.write("game/art/hero.png", data=b"\x89PNG\r\n\x1a\nhero")
        self.write("game/art/HeroCase.png", data=b"\x89PNG\r\n\x1a\ncase")
        self.write("game/art/space name.png", data=b"\x89PNG\r\n\x1a\nspace")
        self.write("game/art/hero.png.import", text=(
            "[remap]\n"
            'source_file="res://art/hero.png"\n'
            'dest_files=["res://.godot/imported/hero.png-abc.ctex"]\n'
        ))
        self.write("game/main.tscn", text=(
            "[gd_scene load_steps=2 format=3]\n"
            '[ext_resource type="Texture2D" path="res://art/hero.png" id="1"]\n'
            '[ext_resource type="Texture2D" path="res://art/missing.png" id="2"]\n'
            '[ext_resource type="Texture2D" path="res://art/%s.png" id="3"]\n'
            '[ext_resource type="Texture2D" path="res://art/heroCase.png" id="4"]\n'
            '[ext_resource type="Texture2D" path="res://.godot/imported/x.ctex" id="5"]\n'
            '[ext_resource type="Texture2D" path="res://art/" id="6"]\n'
            '; [ext_resource type="Texture2D" path="res://commented.png" id="7"]\n'
            '[ext_resource type="Texture2D" path="res://art/space%20name.png" id="8"]\n'
            '[ext_resource type="Text" path="res://%2e%2e/docs/guide.md" id="9"]\n'
            '[ext_resource type="Text" path="res://%00bad.png" id="10"]\n'
        ))
        self.write("game/scripts/main.gd", text=(
            'const A = preload("res://art/hero.png")\n'
            'const B = load("res://art/" + "hero.png")\n'
            'const C = load("res://art/%s.png" % "x")\n'
            '# preload("res://commented.png")\n'
            'const D = "res://art/hero.png"\n'
            'const E = "res://art/hero.png".format()\n'
            'const F = "res://art/hero.png" if true else "res://art/hero.png"\n'
            'const G = f"res://art/{name}.png"\n'
        ))
        self.write("docs/guide.md", text=(
            "# Guide\n\n"
            "![hero](../game/art/hero.png)\n"
            "[space](../game/art/space%20name.png)\n"
            "[space-angle](<../game/art/space name.png>)\n"
            "[missing](missing.md)\n"
            "[external](https://example.com/x)\n"
            "[anchor](#section)\n"
            "[title](../game/art/hero.png \"Hero\")\n"
            "[ref][ref1]\n"
            "[ref1]: ../game/art/hero.png\n"
            "[ref-bad]: missing-ref.md\n"
            "[case](../game/art/heroCase.png)\n"
            "[dir](../game/art/)\n"
            "[query](../game/art/hero.png?raw=1#x)\n"
            "[paren](foo(1).md)\n"
            "[cn](%E4%B8%AD%E6%96%87.md)\n"
            "[dyn](%s.md)\n"
            "[dyn2]({name}.md)\n"
            "[abs](/docs/x.md)\n"
            "[mail](mailto:a@b.example)\n"
            "[proto](//example.com/x)\n"
            "[outside](../../outside.md)\n"
            "[enc-escape](%2e%2e/%2e%2e/outside-encoded.md)\n"
            "[enc-nul](bad%00name.md)\n"
            "[enc-valid](%2e%2e/game/art/hero.png)\n"
            "[enc-valid-space](%2e%2e/game/art/space%20name.png)\n"
            "[enc-external](%68ttps://example.com/x)\n"
            "<img src=\"../game/art/hero.png\">\n"
            "<img src=\"missing-html.png\">\n"
            "<!-- [comment](not-real3.md) -->\n\n"
            "```\n[code](not-real.md)\n```\n\n"
            "`[inline](not-real2.md)`\n"
        ))
        self.write("docs/foo(1).md", text="# paren\n")
        self.write("docs/中文.md", text="# cn\n")
        self.write("docs/bad.md", data=b"\xff\xfe\x00bad")
        self.write("music/track.mp3", data=b"ID3")
        self.write("music/README.md", text="# music\n")
        self.write("pack.zip", data=b"PK")
        self.write("参考资料/note.txt", text="ref\n")
        self.write("训练场演示/index.html", text="<html></html>\n")
        self.write("game/builds/shot.png", data=b"\x89PNG\r\n\x1a\nshot")
        self.write("game/builds/game.exe", data=b"MZ")
        self.write("game/builds/keep.txt", text="build\n")
        self.write("game/builds/.gdignore", text="")
        self.write("game/builds/node_modules/pkg/index.js", text="module.exports=1\n")
        self.write("game/builds/venv/pyvenv.cfg", text="home = python\n")
        self.write("game/builds/venv/Lib/site-packages/foo.py", text="x=1\n")
        self.write("game/builds/.godot/cache.bin", data=b"cache")
        self.write("game/builds/copy/project.godot", text='config/icon="res://nope.svg"\n')
        self.write("game/builds/copy/bad.tscn", text='[ext_resource path="res://missing-copy.png" id="1"]\n')
        self.write("game/mill_hills/hills.tscn", text="[gd_scene format=3]\n")
        self.write("game/mill_hills/图（1）.png", data=b"\x89PNG\r\n\x1a\nnote")
        self.write("game/tests/scene_note.gd", text=(
            'const SCENE := "res://mill_hills/hills.tscn（五版山镇）"\n'
            'const BAD := "res://mill_hills/gone.tscn（说明）"\n'
            'const REAL := "res://mill_hills/图（1）.png"\n'
        ))
        self.write("game/tests/gen_outputs.gd", text=(
            'const OUT := "res://builds/verify/test_out/"\n'
            'const DIR := "res://builds/立体小镇/"\n'
            'var output_dir := "res://builds/立体小镇/建筑独立验收/"\n'
            'const PNG := "res://builds/verify/read_input.png"\n'
            'func write_stuff(img):\n'
            '\tapp.camera_file="res://builds/verify/isolated.cfg"\n'
            '\timg.save_png("res://builds/saved.png")\n'
            '\tvar fh := FileAccess.open("res://builds/镇心坐标.json", FileAccess.WRITE)\n'
            '\tvar ro := FileAccess.open("res://builds/in.json", FileAccess.READ)\n'
            '\tvar scene = load("res://missing_real.tscn")\n'
            '\treturn ro\n'
        ))
        self.write("tools/export.gd", text=(
            'const OUT = "res://builds/renders/"\n'
            'const Model = preload("res://missing-model.gd")\n'
        ))
        self.write("game/other/not_test_output.gd", text=(
            'const OUT := "res://builds/not_test_scope/"\n'
        ))
        self.write("game/tests/christmas_build.ps1", text=(
            '# $old = "res://art/hero.png"\n'
            '$project=@"\n'
            'run/main_scene="res://icon.svg"\n'
            'boot_splash/image="res://art/hero.png"\n'
            'boot_splash/note="res://missing_ps1.png"\n'
            'boot_splash/dynamic="res://art/$name.png"\n'
            '# boot_splash/commented="res://commented_ps1.png"\n'
            '"@\n'
            "$single = 'res://art/space name.png'\n"
            "$missingSingle = 'res://missing_ps1_single.png'\n"
            '$encoded = "res://art/space%20name.png"\n'
            '$dynVar = "res://art/$name.png"\n'
            '$dynSub = "res://art/$($name).png"\n'
            "$dynFmt = 'res://tests/{3}.gd' -f $x\n"
            '$dynConcat = "res://missing_ps1_concat.png" + $suffix\n'
            "$dynMethod = 'res://missing_ps1_method.png'.Replace('x', $y)\n"
            "<# $block = 'res://block_ps1.png' #>\n"
            "Write-Host 'See res://not_assigned_ps1.png'\n"
            '$commentTrail = "res://art/hero.png" # $x = \'res://trailing_ps1.png\'\n'
        ))
        self.write(".hidden/secret.txt", text="hidden\n")
        self.write(".wx_sticker_tools/x.txt", text="tool\n")
        self.write(".asset-local/y.txt", text="local\n")
        self.write(".git/config", text="git\n")
        self.write("credentials.nobivault", text="secret\n")
        self.write(".env", text="TOKEN=secret\n")
        self.write(".gitignore", text="*.tmp\n")

    def scan(self) -> dict:
        return asset_scan.scan(self.root)

    def paths(self, result: dict) -> set[str]:
        return {item["path"] for item in result["files"]}

    def missing_pairs(self, result: dict) -> set[tuple[str, str]]:
        return {(item["source"], item["target"]) for item in result["missing"]}

    def test_inventory_shape_and_hash(self) -> None:
        self.build_fixture()
        result = self.scan()
        self.assertEqual(set(result), {"files", "missing", "references", "warnings"})
        self.assertIsInstance(result["references"], dict)
        for target, sources in result["references"].items():
            self.assertNotIn("\\", target)
            self.assertEqual(sources, sorted(set(sources)))
            self.assertTrue(sources)
        files = result["files"]
        self.assertTrue(files)
        self.assertEqual([item["path"] for item in files], sorted(item["path"] for item in files))
        for item in files:
            self.assertEqual(set(item), {"path", "size", "sha256", "category", "tracked"})
            self.assertNotIn("\\", item["path"])
            self.assertIsInstance(item["size"], int)
            self.assertGreaterEqual(item["size"], 0)
            self.assertRegex(item["sha256"], r"^[0-9a-f]{64}$")
            self.assertIsInstance(item["category"], str)
            self.assertIsInstance(item["tracked"], bool)
            self.assertEqual(item["size"], (self.root / item["path"]).stat().st_size)
        hello = self.write("hello.txt", text="hello")
        result = self.scan()
        entry = next(item for item in result["files"] if item["path"] == "hello.txt")
        self.assertEqual(entry["sha256"], hashlib.sha256(b"hello").hexdigest())
        self.assertEqual(entry["size"], 5)

    def test_categories(self) -> None:
        self.build_fixture()
        categories = {item["path"]: item["category"] for item in self.scan()["files"]}
        self.assertEqual(categories["game/art/hero.png"], "游戏运行资产")
        self.assertEqual(categories["game/main.tscn"], "游戏运行资产")
        self.assertEqual(categories["game/scripts/main.gd"], "代码")
        self.assertEqual(categories["game/tests/christmas_build.ps1"], "代码")
        self.assertEqual(categories["game/project.godot"], "配置")
        self.assertEqual(categories["docs/guide.md"], "文档")
        self.assertEqual(categories["music/track.mp3"], "音乐")
        self.assertEqual(categories["music/README.md"], "文档")
        self.assertEqual(categories["参考资料/note.txt"], "参考资料")
        self.assertEqual(categories["训练场演示/index.html"], "演示")
        self.assertEqual(categories["game/builds/shot.png"], "本地构建与截图")
        self.assertEqual(categories["game/builds/game.exe"], "发布包")
        self.assertEqual(categories["pack.zip"], "发布包")
        self.assertEqual(categories[".gitignore"], "配置")

    def test_local_model_runtime_is_not_a_game_asset(self) -> None:
        self.write("local_ai/engine/docs/help.md", text="[ref](not-installed.md)\n")
        self.write("game/local_ai/voice.wav", text="fixture")
        self.write("music/theme.wav", text="theme")
        result = self.scan()
        self.assertNotIn("local_ai/engine/docs/help.md", self.paths(result))
        self.assertIn("game/local_ai/voice.wav", self.paths(result))
        self.assertIn("music/theme.wav", self.paths(result))
        self.assertEqual(result["missing"], [])

    def test_skips_hidden_tools_credentials_and_links(self) -> None:
        self.build_fixture()
        result = self.scan()
        paths = self.paths(result)
        for prefix in (".hidden/", ".wx_sticker_tools/", ".asset-local/", ".git/",
                       "game/builds/node_modules/", "game/builds/venv/",
                       "game/builds/.godot/"):
            self.assertFalse(any(path.startswith(prefix) for path in paths), prefix)
        self.assertNotIn("credentials.nobivault", paths)
        self.assertNotIn(".env", paths)
        self.assertIn("game/builds/shot.png", paths)
        self.assertIn("game/builds/game.exe", paths)
        self.assertIn("game/builds/keep.txt", paths)
        self.assertTrue(any("凭据" in warning for warning in result["warnings"]))

    def test_missing_static_refs(self) -> None:
        self.build_fixture()
        result = self.scan()
        pairs = self.missing_pairs(result)
        expected = {
            ("game/main.tscn", "game/art/missing.png"),
            ("game/main.tscn", "game/art/heroCase.png"),
            ("docs/guide.md", "docs/missing.md"),
            ("docs/guide.md", "game/art/heroCase.png"),
            ("docs/guide.md", "docs/missing-html.png"),
            ("docs/guide.md", "docs/missing-ref.md"),
            ("game/tests/scene_note.gd", "game/mill_hills/gone.tscn"),
            ("game/tests/gen_outputs.gd", "game/builds/verify/read_input.png"),
            ("game/tests/gen_outputs.gd", "game/builds/in.json"),
            ("tools/export.gd", "game/missing-model.gd"),
            ("game/tests/gen_outputs.gd", "game/missing_real.tscn"),
            ("game/other/not_test_output.gd", "game/builds/not_test_scope"),
        }
        self.assertTrue(expected <= pairs, pairs)
        forbidden = {
            ("game/main.tscn", "game/art/%s.png"),
            ("game/main.tscn", "game/commented.png"),
            ("game/scripts/main.gd", "game/commented.png"),
            ("game/scripts/main.gd", "game/art/%s.png"),
            ("docs/guide.md", "docs/not-real.md"),
            ("docs/guide.md", "docs/not-real2.md"),
            ("docs/guide.md", "docs/not-real3.md"),
            ("docs/guide.md", "docs/%s.md"),
            ("docs/guide.md", "docs/{name}.md"),
            ("docs/guide.md", "outside.md"),
            ("game/tests/scene_note.gd", "game/mill_hills/hills.tscn（五版山镇）"),
            ("game/tests/gen_outputs.gd", "game/builds/verify/test_out"),
            ("game/tests/gen_outputs.gd", "game/builds/立体小镇"),
            ("game/tests/gen_outputs.gd", "game/builds/saved.png"),
            ("game/tests/gen_outputs.gd", "game/builds/verify/isolated.cfg"),
            ("tools/export.gd", "game/builds/renders"),
            ("game/tests/gen_outputs.gd", "game/builds/镇心坐标.json"),
        }
        self.assertFalse(any("（五版山镇）" in target for _, target in pairs))
        self.assertFalse(any(source == "game/tests/gen_outputs.gd" and "test_out" in target
                             for source, target in pairs))
        self.assertTrue(forbidden.isdisjoint(pairs), pairs & forbidden)
        for good in ("game/art/space name.png", "docs/foo(1).md", "docs/中文.md",
                     "game/art/", "game/art/hero.png"):
            self.assertFalse(any(target == good for _, target in pairs), good)
        self.assertTrue(any("仓库外" in warning for warning in result["warnings"]))
        self.assertFalse(any(source.startswith("game/builds/") for source, _ in pairs))

    def test_godot_dynamic_and_comments_ignored(self) -> None:
        self.build_fixture()
        result = self.scan()
        self.assertFalse(any(source == "game/scripts/main.gd" for source, _ in self.missing_pairs(result)))

    def test_stage_outputs_and_zero_padded_paths(self) -> None:
        self.write("game/project.godot", text="[application]\n")
        self.write("game/main.gd", text=(
            'const MODEL="res://plush_%02d.glb"\nconst ICON="res://winter_icon.png"\n'
            'const S="res://with%20space.png"\nconst PROBE="res://builds/verify/overnight_base.cfg"'))
        self.write("tools/render_winter_icon.gd", text='icon.save_png("res://winter_icon.png")\nvar path="res://missing.png"')
        self.write("tools/build_winter_android.ps1", text='launcher_icons/main_192x192="res://winter_icon.png"\n')
        self.write("tools/winter_worker/android.cfg", text='icon="res://winter_adaptive.png"\n')
        self.write("game/tests/snow_face_align.gd", text='const CACHE:="res://snow_street/winter_cast.res"\n')
        self.write("game/tests/snow_overnight.gd", text=(
            'const BASE:="res://builds/verify/overnight_base.cfg"\n'
            'const SAVE:="res://builds/verify/overnight_step.cfg"\n'
            'const OTHER:="res://builds/verify/overnight_other.cfg"\n'))
        self.write("game/tests/save_probe.gd", text=(
            'var base:=ProjectSettings.globalize_path("res://builds/verify/shift-")\n'
            'var out:=ProjectSettings.globalize_path("res://builds/verify/run/log.txt")\n'
            'var input:=ProjectSettings.globalize_path("res://builds/verify/missing.json")\n'))
        self.assertEqual(set(self.missing_pairs(self.scan())), {
            ("game/main.gd", "game/winter_icon.png"),
            ("game/main.gd", "game/with space.png"),
            ("game/main.gd", "game/builds/verify/overnight_base.cfg"),
            ("tools/render_winter_icon.gd", "game/missing.png"),
            ("game/tests/snow_overnight.gd", "game/builds/verify/overnight_other.cfg"),
            ("game/tests/save_probe.gd", "game/builds/verify/missing.json"),
        })

    def test_archived_winter_capture_skips_only_res_validation(self) -> None:
        self.write("game/project.godot", text="[application]\n")
        capture = "artwork/winter/exchange/original/winter_sun.gd"
        self.write(capture, text=(
            'const TOWN=preload("res://snow_street/town.gdshader")\n'
            'const OLD=preload("res://old-machine/missing.gd")\n'))
        unknown = "artwork/winter/exchange/original/copied_extra.gd"
        self.write(unknown, text='const OLD=preload("res://old-machine/missing.gd")\n')
        real = "game/tests/real_missing.gd"
        self.write(real, text='const REAL=preload("res://snow_street/missing.gd")\n')

        result = self.scan()
        paths = self.paths(result)
        self.assertIn(capture, paths)
        self.assertIn(unknown, paths)
        self.assertFalse(any(source == capture for source, _ in self.missing_pairs(result)))
        self.assertFalse(any(capture in warning for warning in result["warnings"]))
        self.assertTrue(any("未找到 project.godot" in warning and unknown in warning
                            for warning in result["warnings"]))
        self.assertIn((real, "game/snow_street/missing.gd"), self.missing_pairs(result))

    def test_isolated_project_copies(self) -> None:
        self.write("game/builds/verify/run/game/project.godot", text="[application]")
        self.write("game/builds/verify/run/game/copied.png", data=b"image")
        self.write("game/builds/web-work/sample/appdata/profile.bin", data=b"state")
        self.write("game/builds/verify/run/proof.png", data=b"evidence")
        self.write("game/builds/web-work/sample/winter-web.zip", data=b"package")
        paths = self.paths(self.scan())
        self.assertIn("game/builds/verify/run/proof.png", paths)
        self.assertIn("game/builds/web-work/sample/winter-web.zip", paths)
        self.assertNotIn("game/builds/verify/run/game/copied.png", paths)
        self.assertNotIn("game/builds/web-work/sample/appdata/profile.bin", paths)

    def test_ps1_static_assignments_and_dynamic_comments(self) -> None:
        self.build_fixture()
        result = self.scan()
        pairs = self.missing_pairs(result)
        source = "game/tests/christmas_build.ps1"
        self.assertIn((source, "game/missing_ps1.png"), pairs)
        self.assertIn((source, "game/missing_ps1_single.png"), pairs)
        for target in (
            "game/commented_ps1.png",
            "game/block_ps1.png",
            "game/art/$name.png",
            "game/art/$($name).png",
            "game/tests/{3}.gd",
            "game/missing_ps1_concat.png",
            "game/missing_ps1_method.png",
            "game/not_assigned_ps1.png",
            "game/trailing_ps1.png",
        ):
            self.assertNotIn((source, target), pairs)
        references = result["references"]
        for target in ("game/art/hero.png", "game/art/space name.png", "game/icon.svg"):
            self.assertIn(source, references.get(target, []), target)

    def test_unreadable_file_is_reported_and_omitted(self) -> None:
        self.build_fixture()
        broken = self.write("game/builds/broken.bin", data=b"x")
        original = asset_scan._sha256_file

        def fake(path: Path):
            if path == broken:
                raise OSError("simulated")
            return original(path)

        with mock.patch.object(asset_scan, "_sha256_file", side_effect=fake):
            result = self.scan()
        self.assertNotIn("game/builds/broken.bin", self.paths(result))
        self.assertTrue(any("无法读取文件" in warning for warning in result["warnings"]))
        self.assertTrue(all(isinstance(warning, str) for warning in result["warnings"]))

    def test_invalid_root(self) -> None:
        file_path = self.write("file.txt", text="x")
        with self.assertRaises(NotADirectoryError):
            asset_scan.scan(file_path)
        with self.assertRaises(FileNotFoundError):
            asset_scan.scan(self.root / "nope")

    def test_empty_directory(self) -> None:
        empty = self.root / "empty"
        empty.mkdir()
        result = asset_scan.scan(empty)
        self.assertEqual(result["files"], [])
        self.assertEqual(result["missing"], [])
        self.assertEqual(result["warnings"], [])

    def test_git_tracked_flag(self) -> None:
        self.build_fixture()
        try:
            subprocess.run(["git", "init"], cwd=self.root, capture_output=True, check=True, timeout=60)
            subprocess.run(["git", "add", "game/art/hero.png"], cwd=self.root, capture_output=True, check=True, timeout=60)
        except (OSError, subprocess.SubprocessError):
            self.skipTest("git 不可用")
        result = self.scan()
        tracked = {item["path"]: item["tracked"] for item in result["files"]}
        self.assertTrue(tracked["game/art/hero.png"])
        self.assertFalse(tracked["game/art/HeroCase.png"])

    @unittest.skipUnless(os.name == "nt", "仅 Windows 支持 NTFS 目录联接")
    def test_directory_junction_is_not_followed(self) -> None:
        import _winapi
        self.build_fixture()
        alias = self.root / "docs" / "linked"
        _winapi.CreateJunction(str(self.root / "game"), str(alias))
        result = self.scan()
        self.assertFalse(any(path.startswith("docs/linked/") for path in self.paths(result)))
        self.assertTrue(any("链接或重解析点" in warning and "linked" in warning for warning in result["warnings"]))

    def test_symlink_skipped_if_supported(self) -> None:
        self.build_fixture()
        link = self.root / "docs" / "link.md"
        try:
            os.symlink(self.root / "docs" / "guide.md", link)
        except OSError:
            self.skipTest("当前环境不能创建符号链接")
        result = self.scan()
        self.assertNotIn("docs/link.md", self.paths(result))
        self.assertTrue(any("链接或重解析点" in warning for warning in result["warnings"]))


if __name__ == "__main__":
    unittest.main(verbosity=2)

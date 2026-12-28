"""用临时目录验证交接边界。测试不连接 GitHub。"""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

import handoff


class HandoffTests(unittest.TestCase):
    def test_refresh_does_not_mask_restore_failure(self):
        def fake(*args):
            return {"branch": handoff.BRANCH, "remote": "https://github.com/" + handoff.REPO,
                    "status": "", "merge-base": "local", "rev-parse": "local"}.get(args[0], "")
        with patch.object(handoff, "git", fake), patch.object(handoff, "incoming_updates", return_value=[]), \
                patch.object(handoff.subprocess, "run", side_effect=handoff.subprocess.CalledProcessError(
                    1, "restore")), patch.object(handoff, "refresh_index") as refresh:
            with self.assertRaises(handoff.subprocess.CalledProcessError):
                handoff.sync("pull")
            refresh.assert_called_once_with()

    def test_only_pinned_replacement_retires_an_approved_original(self):
        source = "game/builds/五小只样角-17/group.png"
        target = "game/builds/五小只定稿/group.png"
        old = {source: handoff.RETIRED_17["group.png"], "music/demo.wav": "demo"}
        pinned = dict(path=target, sha256="new")
        with patch.object(handoff.assets, "catalog", return_value=[pinned]):
            self.assertEqual(handoff.missing_assets(old, [pinned]), {"music/demo.wav"})
            self.assertEqual(handoff.missing_assets(old, []), set(old))
            self.assertIn(source, handoff.missing_assets(old, [dict(path=target, sha256="local")]))
            self.assertIn(source, handoff.missing_assets({source: "different"}, [pinned]))

    def test_video_stills_are_unique_and_limited_to_named_images(self):
        paths = list(handoff.video_stills())
        self.assertEqual(len(paths), 470)
        self.assertEqual(len(set(paths)), len(paths))
        self.assertTrue(all(p.endswith((".png", ".jpg")) and ".." not in p for p in paths))
        self.assertIn("game/builds/五小只表情册/Nobi/28-Nobi-亲亲-向右.png", paths)

    def test_pull_refuses_local_changes_and_ahead(self):
        for changes in (" M game/user.gd", "?? new.txt", ""):
            calls = []
            def fake(*args):
                calls.append(args[0])
                return {"branch": handoff.BRANCH, "remote": "https://github.com/" + handoff.REPO,
                        "status": changes, "merge-base": "behind", "rev-parse": "local"}.get(args[0], "")
            with patch.object(handoff, "git", fake), self.assertRaises(ValueError):
                handoff.sync("pull")
            self.assertNotIn("merge", calls)
            if changes:
                self.assertNotIn("fetch", calls)

    def test_ignored_assets_must_match_previous_or_new(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder).resolve()
            path = root / "music" / "demo.wav"
            path.parent.mkdir()
            for version in ("old", "new"):
                data = version.encode()
                entry = dict(path="music/demo.wav", sha256=hashlib.sha256(data).hexdigest(),
                             size=len(data))
                with ZipFile(root / version, "w") as z:
                    z.writestr("manifest.json", json.dumps([entry]))
                    z.writestr(entry["path"], data)
            packs = root / "packs.json"
            packs.write_text('"old"', encoding="utf-8")
            with patch.multiple(handoff, ROOT=root, PACKS=packs, fetch=lambda name: root / name,
                                git=lambda *_: '"new"'), patch.object(handoff.assets, "LOCAL", root / "local"):
                self.assertEqual(handoff.incoming_updates(), [])
                path.write_bytes(b"old")
                self.assertEqual(handoff.incoming_updates()[0][0], path)
                path.write_bytes(b"new")
                self.assertEqual(handoff.incoming_updates(), [])
                path.write_bytes(b"local edits")
                with self.assertRaises(ValueError):
                    handoff.incoming_updates()
                self.assertEqual(path.read_bytes(), b"local edits")


if __name__ == "__main__":
    unittest.main()

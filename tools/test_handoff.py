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

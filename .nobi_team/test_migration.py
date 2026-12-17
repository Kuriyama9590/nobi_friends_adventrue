"""只用临时目录和虚构连接验证迁移，不访问本机凭据。"""
import os
from pathlib import Path
import tempfile
from unittest.mock import patch
import unittest


class MigrationTest(unittest.TestCase):
    def test_roundtrip(self):
        with tempfile.TemporaryDirectory() as folder:
            os.environ["NOBI_TEAM_TEST_DATA"] = folder
            import core
            import migration

            data = {"glm": "example-GLM-0000", "deepseek": "example-provider-0000"}
            secret = "测试用迁移口令"
            vault = Path(folder) / "test.nobivault"
            saved = dict(data)
            with patch.object(core, "_key", saved.get), patch.object(core, "set_key", saved.__setitem__), \
                    patch.object(core, "SANDBOX", None), patch.object(migration, "VAULT", vault):
                migration.backup(secret)
                blob = vault.read_bytes()
                self.assertNotIn(secret.encode(), blob)
                self.assertTrue(all(v.encode() not in blob for v in data.values()))
                self.assertNotEqual(blob, migration.seal(data, secret))
                saved.clear()
                with self.assertRaises(ValueError):
                    migration.restore("另一口令")
                vault.write_bytes(blob[:-1] + bytes([blob[-1] ^ 1]))
                with self.assertRaises(ValueError):
                    migration.restore(secret)
                self.assertFalse(saved)
                vault.write_bytes(blob)
                migration.restore(secret)
                self.assertEqual(saved, data)
                saved["glm"] = "keep-existing-connection"
                migration.restore(secret)
                self.assertEqual(saved["glm"], "keep-existing-connection")
                with patch.object(migration, "restore", side_effect=AssertionError):
                    migration.offer_restore()


if __name__ == "__main__":
    unittest.main()

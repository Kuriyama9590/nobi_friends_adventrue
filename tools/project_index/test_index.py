"""在临时 Git 仓库验证索引和手动保存保护，不打开窗口。"""
from pathlib import Path
import tempfile
import unittest

from catalog import DAILY_TASKS, git, connect, update, parse
from export import OUT, checklist, spreadsheet
from main import related, search
from memory import TABLE, memories, signature, tasks


class IndexTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        git(self.root, "init", "-q")
        self.folder = self.root / ".project-index"
        self.db = connect(self.folder)
        self.addCleanup(self.db.close)
        self.write(".gitignore", ".project-index/\nignored/\n")
        self.source = "允许岸钓。"
        self.write("资料.md", self.source + "\n- [ ] 沿岸测试\n")
        self.row = "| Z01 | 地图 | 已定案 | 岸钓 | [允许岸钓](../../资料.md)<!--" + signature(self.source) + "--> |"
        self.write(TABLE, self.row)
        update(self.root, self.db)

    def write(self, name, text):
        p = self.root / name
        p.parent.mkdir(exist_ok=True, parents=True)
        p.write_text(text, encoding="utf-8")
        return p

    def test_changed_renamed_deleted(self):
        self.write("ignored/tmp.md", "本地")
        self.write("secret.json", "本地")
        p = self.write("测试.gd", 'class_name Demo\n\nfunc run():\n    pass\n')
        self.assertEqual(update(self.root, self.db), (1, 0))
        self.assertEqual(update(self.root, self.db), (0, 0))
        self.assertIn("测试.gd:3", list(related(self.db, "symbols", p.name))[1])
        new = p.rename(self.root / "另一处.gd")
        self.assertEqual(update(self.root, self.db), (1, 1))
        new.unlink()
        self.assertEqual(update(self.root, self.db), (0, 1))
        self.assertFalse(search(self.db, "class_name", []))

    def test_links_and_search(self):
        self.write("game/main.tscn", '[ext_resource path="res://play.gd"]\n[node name="Hero"]')
        self.write("game/play.gd", "signal ready_now\n# 河岸\n# 做饭\n# 河岸 做饭\n")
        self.write("说明.md", "[玩法](game/play.gd#说明)")
        update(self.root, self.db)
        self.assertEqual(len(list(related(self.db, "impact", "res://play.gd"))), 2)
        self.assertEqual(len(list(related(self.db, "deps", "game/main.tscn"))), 1)
        self.assertEqual([h[2] for h in search(self.db, "河岸 做饭", [])], [4])
        self.assertEqual(list(parse("a.md", "[a](b%20c.md)")[1]), ["b c.md"])

    def test_evidence_and_checkboxes(self):
        self.assertFalse(memories(self.root, self.db)[0]["issue"])
        self.write("资料.md", "# 标题\n\n允许岸钓。\n- [x] 沿岸测试\n~~~\n- [ ] 示例\n~~~")
        update(self.root, self.db)
        self.assertEqual(memories(self.root, self.db)[0]["line"], 3)
        self.assertEqual([r["state"] for r in tasks(self.db)], ["已勾选"])
        for text in ("暂停，原计划允许岸钓。", "已暂停", "允许岸钓\n允许岸钓"):
            self.write("资料.md", text)
            self.assertTrue(memories(self.root, self.db)[0]["issue"])
        (self.root / "资料.md").unlink()
        update(self.root, self.db)
        self.assertTrue(memories(self.root, self.db)[0]["issue"])

    def test_daily_tasks(self):
        header = "| 批次 | 编号 | 事项 | 状态 | 当前进度与依据 | 下一步与验收 |\n" + "| --- " * 6 + "|\n"
        row = "| 第一批 | 01 | 发黑 | 待真机 | [对照](记录.md)[养成记录](记录.md) | 原机复拍[细则](记录.md) |"
        paused = "| 专项 | R-03 | 行程 | 暂停 | 已实走 | 不续做 |"
        self.write(DAILY_TASKS, header + row + "\n" + paused + "\n~~~\n" + row + "\n~~~")
        self.write("其他/待办总表.md", header + row + "\n* [X] 旧项")
        update(self.root, self.db)
        results = list(tasks(self.db))
        self.assertEqual(len(results), 4)
        one, two = [r for r in results if r["id"]]
        self.assertEqual((one["line"], one["id"], one["evidence"]), (3, "01", row))
        self.assertEqual(one["note"], "01 · 发黑（第一批） → 原机复拍　进度 对照")
        self.assertEqual((two["state"], two["id"]), ("暂停", "R-03"))
        view = checklist(self.db)
        self.assertEqual([r[1] for r in view[:2]], ["待真机", "暂停"])
        self.assertTrue(view[0][2].startswith("01 · 发黑"))
        self.assertEqual(view[0][3:], [DAILY_TASKS, 3])
        self.assertEqual([r[1] for r in view[2:]], ["未勾选", "已勾选"])
        self.assertIn("docs/圣诞小屋/记录.md", parse(DAILY_TASKS, row)[1])
        self.write(DAILY_TASKS, header + row.replace("待真机", "已验收"))
        update(self.root, self.db)
        self.assertEqual([r["state"] for r in tasks(self.db) if r["id"]], ["已验收"])
        for bad in (row + "\n" + row, "| 第一批 | 01 |"):
            with self.assertRaises(ValueError):
                parse(DAILY_TASKS, header + bad)

    def test_duplicate_id(self):
        self.write(TABLE, self.row + "\n" + self.row)
        with self.assertRaises(ValueError):
            memories(self.root, self.db)

    def test_protect_excel(self):
        p = self.folder / OUT
        p.parent.mkdir(parents=True)
        p.write_bytes(b"manual")
        with self.assertRaisesRegex(ValueError, "手动保存"):
            spreadsheet(self.folder, self.db, memories(self.root, self.db))
        self.assertEqual(p.read_bytes(), b"manual")


if __name__ == "__main__":
    unittest.main()

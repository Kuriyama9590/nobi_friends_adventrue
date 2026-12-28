"""在临时目录新建工作簿，验证玩家反馈不会擅自建单或重复转单。"""
from pathlib import Path
import subprocess
import tempfile
import unittest
from zipfile import ZipFile
from xml.etree import ElementTree as ET

from review import BOOK, run


class FeedbackTests(unittest.TestCase):
    def test_confirm_and_merge(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp).resolve()
            run(folder, "append", [dict(id="R01", date="2026-12-28", work="检查")])
            rt = Path.home() / ".cache/codex-runtimes/codex-primary-runtime/dependencies/node"
            node = rt / "bin/node.exe"
            subprocess.run([node, "-e", "require('fs').symlinkSync(process.argv[1],'node_modules','junction')",
                            rt / "node_modules"], cwd=folder, check=True)
            (folder / "example.mjs").write_text("""
import {FileBlob,SpreadsheetFile} from '@oai/artifact-tool';
const book=await SpreadsheetFile.importXlsx(await FileBlob.load('工作记录与审查.xlsx'));
const f=book.worksheets.getItem('玩家反馈');
f.getRange('B2').values=[['只写原话']];
f.getRange('B3:E3').values=[['新功能',null,null,'转成工单']];
f.getRange('B4:F4').values=[['相似问题',null,'补充说明','合并到已有工单','T003']];
f.getRange('B5:E5').values=[['暂时不做',null,'备选','暂不做']];
f.getRange('B6:F6').values=[['错误编号',null,'待核','合并到已有工单','T080']];
f.getRange('B7:E7').values=[['需要确认',null,null,'转成工单']];
book.worksheets.getItem('我要提工单').getRange('B4').values=[['旧工单']];
book.recalculate();
await (await SpreadsheetFile.exportXlsx(book)).save('工作记录与审查.xlsx');
""", encoding="utf-8")
            subprocess.run([node, "example.mjs"], cwd=folder, check=True)
            run(folder, "draft", [dict(id="P002", summary="整理后的需求")])
            for _ in range(2):
                run(folder, "process")
            with ZipFile(folder / BOOK) as z:
                def values(n):
                    xml = ET.fromstring(z.read(f"xl/worksheets/sheet{n}.xml"))
                    return {c.get("r"): c.findtext("{*}v") for c in xml.findall(".//{*}c")}
                tickets, notes = values(2), values(3)
                self.assertEqual(tickets["B2"], "整理后的需求")
                self.assertEqual(tickets["D2"], "玩家反馈 P002")
                self.assertFalse(tickets.get("B3"))
                self.assertEqual(tickets["F4"], "玩家反馈 P003  补充说明")
                self.assertEqual(notes["B2"], "只写原话")
                self.assertEqual(notes["G3"], "已转为 T001")
                self.assertEqual(notes["G4"], "已合并到 T003")
                for cell in ("G2", "G5", "G6", "G7"):
                    self.assertFalse(notes.get(cell))


if __name__ == "__main__":
    unittest.main()

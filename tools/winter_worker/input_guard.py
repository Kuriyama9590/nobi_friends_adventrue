"""两端沿用同一份已审阅输入。名单之外的文件和改变过的回归脚本均须重新复核。"""
import hashlib
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
CLOSURE = "2bc068e0b746396d0720248fe59bf4b5f7f0de8583cf4098746bbd6f62cf706a"


def check_closure(names):
    s = ("\n".join(sorted(names)) + "\n").encode("utf8")
    if hashlib.sha256(s).hexdigest() != CLOSURE:
        raise ValueError("与 0.5.0 已审核的圣诞篇 1324 项依赖名单不符，须重新审阅闭包")


def test_digest(name, data):
    if name.endswith((".gd", ".py", ".json")):
        data = data.replace(b"\r\n", b"\n")
    return hashlib.sha256(data).hexdigest()


def check_tests(entries, reader):
    approved = json.loads((HERE / "approved_tests.json").read_text(encoding="utf8"))
    if set(entries) != set(approved):
        raise ValueError("测试或夹具名单变化 " + str(sorted(set(entries) ^ set(approved))[:6]))
    for name, want in approved.items():
        if test_digest(name, reader(name)) != want:
            raise ValueError("回归脚本或夹具变动，须先审核 " + name)

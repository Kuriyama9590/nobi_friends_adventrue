"""只在 TemporaryDirectory 组装微型假母版、工作站旧包和两台模拟机器。"""
import contextlib
import hashlib
import io
import json
import os
from pathlib import Path
import shutil
import stat
import struct
import tempfile
import unittest
from unittest.mock import patch
import warnings
import zipfile

if __package__:
    from . import winter_sources as w
    from .winter_workshop.layout import Layout
else:
    import winter_sources as w
    from winter_workshop.layout import Layout


def sha(data):
    return hashlib.sha256(data).hexdigest()


def doc(**fields):
    return json.dumps(fields, sort_keys=True).encode()


def put(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    return path


def sums(items):
    return "".join(f"{sha(data)}  {name}\n" for name, data in sorted(items.items())).encode()


def fixture(folder):
    # 使用工坊自己的 Layout 读取合成批次，验证基础、角色、后装、独立网格和远景 UID。
    bank = bytearray()
    rows = []
    transform = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0]

    def batch(path, count=1, phase="base", x=0):
        start = len(bank)
        matrix = transform.copy()
        matrix[3] = x
        matrix[11] = -1
        bank.extend(struct.pack("<16f", *matrix, 1, 1, 1, 0) * count)
        rows.append(dict(path=path, phase=phase, shape=0, count=count, stride=16,
                         colors=False, custom=True, buf=[start, count * 64], transform=transform))

    batch("District/Friend01/Batch0")
    for name in ("Lounge", "Upper", "Table"):
        batch(f"Rooms/{name}/Batch0")
    for name in "House Garden Hall Music Shell Store01 Bell Tram Square Ground Evening Laneways North Market".split():
        batch(f"District/{name}/Batch0")
    batch("District/Rest/Batch0", 31)
    batch("District/Decor/Batch0", phase="decor")
    for number in sorted(w.NATIVE_SHOPS):
        batch(f"District/Shops/Room{number}/Batch0")
    # 只用于测试，不将这些人工分块编号写入生产清单。
    for i in range(19):
        batch(f"District/Horizon/C{i}/Batch0", x=i * 80)
    bank = bytes(bank)
    layout = doc(schema=1, errors=[], sha256=sha(bank), rows=rows, count=sum(r["count"] for r in rows),
                 standalone=[["Rooms/Quilts/Linen", "mesh", 0, transform]], rooms=[str(i) for i in range(6, 29)],
                 sources={"district.scn": sha(b"baseline"), "winter_sun.gd": sha(b"archived source")},
                 labels=[], events=[], meshes=[{"surfaces": []}])
    put(folder / "layout.json", layout)
    put(folder / "layout.bin", bank)
    snapshot = Layout(folder)
    inventory = snapshot.inventory()
    digest = snapshot.digest
    calls, plans = {}, {}
    for key in snapshot.buckets:
        groups, source = [], {}
        for n, uid in enumerate(snapshot.records(key)):
            zone, title = ("静雪花园", "庭院花树") if (key, n) == ("dining", 30) else ("分区", f"整件{n}")
            groups.append([zone, title, [uid], ["region"]])
            if snapshot.rows[snapshot.at[uid]]["phase"] == "base":
                calls[str(uid)] = [] if key == "garden" else [0, 1]
                if calls[str(uid)]:
                    source[str(uid)] = "fixture#1/sideFence#2"
        plans[key] = {"groups": groups, "source": source}
    street = {
        w.LAYOUT: layout, w.BANK: bank, w.INVENTORY: doc(**inventory),
        w.CALLS: doc(layout=digest, definitions=[["fixture", 1], ["sideFence", 2]], calls=calls, max_drift_m=0),
        w.ASSEMBLIES: doc(layout=digest, files=plans, matched=len(calls), call_drift=0),
        "index.html": b"<html>fixture</html>",
    }
    for key, plan in plans.items():
        items = {str(n): [zone, title, len(ids)] for n, (zone, title, ids, _) in enumerate(plan["groups"])}
        count = inventory["files"][key]["parts"]
        raw = b"BLENDER-v520" + key.encode()
        street[f"rooms/{key}.blend"] = raw
        street[f"preview/{key}.png"] = b"\x89PNG\r\n\x1a\n" + key.encode()
        street[f"records/{key}.model.json"] = doc(parts=count, size=len(raw), sha256=sha(raw),
                                                  title=snapshot.names[key], items=items, units=len(items))
        street[f"records/{key}.check.json"] = doc(layout=digest, file=key, changes=[], checked=count, units=len(items))
    street[w.SUMS] = sums(street)
    daily = {name: b"BLENDER-v520" + name.encode() for name in w.DAILY}
    return street, daily


class Offline(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.a = self.base / "first"
        self.b = self.base / "second"
        self.a.mkdir()
        self.b.mkdir()
        self.street, self.daily = fixture(self.base / "mock-layout")
        self.files = self.street | self.daily
        pin = patch.object(w, "LAYOUT_SHA", sha(self.street[w.LAYOUT]))
        pin.start()
        self.addCleanup(pin.stop)
        self.log = io.StringIO()
        redirect = contextlib.redirect_stdout(self.log)
        redirect.__enter__()
        self.addCleanup(redirect.__exit__, None, None, None)

    def seed(self, root, files=None):
        for name, data in (self.files if files is None else files).items():
            put(root / w.ART / name, data)

    def pack(self):
        self.seed(self.a)
        report = w.handoff(self.a, "prepare")
        self.assertFalse(report["missing"])
        self.assertEqual(len(report["packages"]), 1)
        return self.a / next(iter(report["packages"]))

    def deliver(self, archive):
        inbox = self.b / w.BASE / "inbox"
        inbox.mkdir(parents=True)
        for item in archive.parent.iterdir():
            shutil.copyfile(item, inbox / item.name)
        return inbox / archive.name

    def legacy(self, daily=False, edit=None, prefix=None):
        path = self.b / (w.DAILY_ZIP if daily else w.STREET_ZIP)
        if daily:
            items = {k.removeprefix("library/"): v for k, v in self.daily.items()}
            items.update({"README.md": b"old notes", "planting.json": b"{}",
                          "shelf/blender_assets.cats.txt": b"old categories", "river_terrain.md": b"old"})
            items[w.SUMS] = sums(items)
        else:
            items = dict(self.street)
            items["README.md"] = b"old description"
        if prefix is None:
            prefix = w.ART + ("/library/" if daily else "/")
        if edit:
            edit(items)
        with zipfile.ZipFile(path, "w") as zf:
            for name, data in items.items():
                zf.writestr(prefix + name if isinstance(name, str) else name, data)
        digest = sha(path.read_bytes())
        side = f"{digest}  {path.name}\n".encode()
        if daily:
            pin = patch.object(w, "DAILY_SHA", digest)
            pin.start()
            self.addCleanup(pin.stop)
            put(self.b / w.ART / "library/archive.sha256", side)
        else:
            put(path.with_suffix(".zip.sha256"), side)
        return path

    def test_no_sources_no_guess_and_no_archive(self):
        for action in ("restore", "prepare"):
            report = w.handoff(self.a, action)
            self.assertEqual(report["counts"]["rooms_missing"], 61)
            self.assertEqual(report["counts"]["daily"], 0)
            self.assertFalse(report["packages"])
            self.assertFalse(report["restored"])
            self.assertNotIn("background_", " ".join(report["missing"]))
            self.assertIn("artwork/winter/rooms/shop_18.blend", report["missing"])
            self.assertNotIn("artwork/winter/rooms/shop_19.blend", report["missing"])
            self.assertIn("artwork/winter/library/terrace_lunch.blend", report["missing"])
            self.assertIn("未到账", self.log.getvalue())
        self.assertFalse((self.a / w.ART).exists())
        self.assertFalse(list(self.a.rglob("*.zip")))
        self.assertNotIn(str(self.a), (self.a / w.BASE / "status.json").read_text("utf8"))

    def test_private_roundtrip_idempotent_and_only_sources(self):
        self.seed(self.a, {"README.md": b"private notes", "library/planting.json": b"{}",
                           "library/shelf/blender_assets.cats.txt": b"categories", "rooms/shop_18.blend1": b"old",
                           "library/unlisted.blend": b"not included", "exchange/tool.py": b"ignored"})
        archive = self.pack()
        before = archive.stat().st_mtime_ns
        with zipfile.ZipFile(archive) as zf:
            self.assertEqual(set(zf.namelist()), {f"{w.ART}/{k}" for k in self.files} | {"manifest.json"})
            self.assertEqual(zf.read("manifest.json"), archive.with_suffix(".manifest.json").read_bytes())
        w.handoff(self.a, "prepare")
        self.assertEqual(archive.stat().st_mtime_ns, before)
        self.assertEqual(len(list(archive.parent.glob("*.zip"))), 1)
        self.deliver(archive)
        self.assertEqual(w.main(["verify"], root=self.b), 0)
        self.assertFalse((self.b / w.ART).exists())
        r = w.handoff(self.b, "restore")
        self.assertEqual(len(r["restored"]), len(self.files))
        self.assertEqual(r["counts"]["rooms"], 61)
        self.assertEqual(r["counts"]["daily"], 24)
        self.assertEqual(r["counts"]["shelf"], 1)
        for key, data in self.files.items():
            self.assertEqual((self.b / w.ART / key).read_bytes(), data)
        room = self.b / w.ART / "rooms/shop_18.blend"
        first = room.stat().st_mtime_ns
        self.assertFalse(w.handoff(self.b, "restore")["restored"])
        self.assertEqual(first, room.stat().st_mtime_ns)
        room.unlink()
        self.assertEqual(w.handoff(self.b, "restore")["restored"], [f"{w.ART}/rooms/shop_18.blend"])
        put(self.a / w.ART / w.SHELF, b"BLENDER-v520changed")
        w.handoff(self.a, "prepare")
        self.assertEqual(len(list(archive.parent.glob("*.zip"))), 2)

    def test_missing_inventory_does_not_infer_complete_from_counts(self):
        self.seed(self.a)
        (self.a / w.ART / w.INVENTORY).unlink()
        report = w.handoff(self.a, "prepare")
        self.assertEqual(report["counts"]["rooms"], 61)
        self.assertEqual(report["missing"], [f"{w.ART}/{w.INVENTORY}"])
        self.assertFalse(report["packages"])
        self.assertFalse(list((self.a / w.BASE / "outbox").iterdir()))

    def test_repair_only_missing_sidecars_after_verified_zip(self):
        archive = self.pack()
        manifest = archive.with_suffix(".manifest.json")
        digest = archive.with_suffix(".zip.sha256")
        original = {p: p.read_bytes() for p in (archive, manifest, digest)}
        for missing in ((manifest, digest), (digest,), (manifest,)):
            with self.subTest(missing=len(missing)):
                for path in missing:
                    path.unlink()
                kept = {p: p.stat().st_mtime_ns for p in original if p not in missing}
                self.assertEqual(w.main(["verify"], root=self.a), 1)
                self.assertTrue(all(not p.exists() for p in missing))
                w.handoff(self.a, "prepare")
                self.assertEqual(original, {p: p.read_bytes() for p in original})
                self.assertEqual(kept, {p: p.stat().st_mtime_ns for p in kept})
        self.deliver(archive)
        self.assertFalse(w.handoff(self.b, "restore")["missing"])
        self.assertFalse(w.handoff(self.b, "restore")["restored"])

    def test_interrupted_package_never_repairs_conflicting_or_untrusted_data(self):
        archive = self.pack()
        manifest = archive.with_suffix(".manifest.json")
        digest = archive.with_suffix(".zip.sha256")
        for bad, missing in ((manifest, digest), (digest, manifest)):
            original = {p: p.read_bytes() for p in (bad, missing)}
            missing.unlink()
            put(bad, b"conflict")
            with self.assertRaises(ValueError):
                w.handoff(self.a, "prepare")
            self.assertFalse(missing.exists())
            self.assertEqual(bad.read_bytes(), b"conflict")
            for path, data in original.items():
                put(path, data)
        manifest.unlink()
        digest.unlink()
        # 保留正确的文件名与内嵌清单，篡改现有母版，不能为它生成可信外部记录。
        with zipfile.ZipFile(archive) as zf:
            items = {name: zf.read(name) for name in zf.namelist()}
        items[f"{w.ART}/{w.SHELF}"] = b"BLENDER-v520forged"
        with zipfile.ZipFile(archive, "w") as zf:
            for name, raw in items.items():
                zf.writestr(name, raw)
        before = archive.read_bytes()
        with self.assertRaises(ValueError):
            w.handoff(self.a, "prepare")
        self.assertEqual(archive.read_bytes(), before)
        self.assertFalse(manifest.exists() or digest.exists())

    def test_inbox_never_bootstraps_missing_trust(self):
        archive = self.deliver(self.pack())
        for side in (archive.with_suffix(".zip.sha256"), archive.with_suffix(".manifest.json")):
            data = side.read_bytes()
            side.unlink()
            with self.assertRaises(ValueError):
                w.handoff(self.b, "restore")
            self.assertFalse(side.exists() or (self.b / w.ART).exists())
            put(side, data)

    def test_local_changes_during_sidecar_recovery(self):
        archive = self.pack()
        manifest = archive.with_suffix(".manifest.json")
        digest = archive.with_suffix(".zip.sha256")
        manifest.unlink()
        digest.unlink()
        earlier = w._local(self.a)
        put(self.a / w.ART / w.SHELF, b"BLENDER-v520changed-after-scan")
        with self.assertRaises(ValueError):
            w._verify(self.a, archive, local=earlier)
        self.assertFalse(manifest.exists() or digest.exists())

    def test_independent_baseline_not_listed_in_snapshot_is_left_alone(self):
        loose = put(self.a / w.ART / "exchange/original/rooms.scn", b"other baseline")
        archive = self.pack()
        with zipfile.ZipFile(archive) as zf:
            self.assertNotIn(f"{w.ART}/exchange/original/rooms.scn", zf.namelist())
        self.assertEqual(loose.read_bytes(), b"other baseline")

    def test_two_valid_versions_fail_before_any_restore(self):
        archive = self.pack()
        put(self.a / w.ART / w.SHELF, b"BLENDER-v520revised")
        w.handoff(self.a, "prepare")
        self.deliver(archive)
        with self.assertRaises(ValueError):
            w.handoff(self.b, "restore")
        self.assertFalse((self.b / w.ART).exists())
        self.assertEqual(len(list((self.b / w.BASE / "inbox").glob("*.zip"))), 2)

    def test_legacy_both_protected_data_and_same_named_garden(self):
        self.legacy()
        self.legacy(True, prefix="")
        tracked = {name: b"tracked" for name in w.PROTECTED if not name.endswith("archive.sha256")}
        self.seed(self.b, tracked)
        report = w.handoff(self.b, "restore")
        self.assertEqual(len(report["packages"]), 2)
        self.assertFalse(report["missing"])
        for name, data in (self.files | tracked).items():
            self.assertEqual((self.b / w.ART / name).read_bytes(), data)
        self.assertFalse(w.handoff(self.b, "restore")["restored"])

    def test_missing_one_group_restores_only_present_package(self):
        self.legacy(True)
        r = w.handoff(self.b, "restore")
        self.assertEqual(len(r["restored"]), 25)
        self.assertEqual(r["counts"]["rooms_missing"], 61)
        self.assertFalse(w.handoff(self.b, "prepare")["packages"])

    def test_optional_scene_baseline_and_pinned_legacy_script_is_never_installed(self):
        def add_originals(items):
            items.pop(w.SUMS)
            items["exchange/original/district.scn"] = b"baseline"
            items["exchange/original/winter_sun.gd"] = b"archived source"
            items[w.SUMS] = sums(items)
        archive = self.legacy(edit=add_originals, prefix="winter/")
        archive.with_suffix(".zip.sha256").unlink()
        put(archive.with_suffix(".sha256"), f"{sha(archive.read_bytes())} *./{archive.name}\n".encode())
        self.legacy(True, prefix="library/")
        report = w.handoff(self.b, "restore")
        self.assertFalse(report["missing"])
        baseline = self.b / w.ART / "exchange/original"
        self.assertEqual((baseline / "district.scn").read_bytes(), b"baseline")
        self.assertFalse((baseline / "winter_sun.gd").exists())
        packed = w.handoff(self.b, "prepare")
        with zipfile.ZipFile(self.b / next(iter(packed["packages"]))) as zf:
            self.assertFalse(any(n.endswith(".gd") for n in zf.namelist()))
        self.assertFalse(w.handoff(self.b, "restore")["restored"])

    def test_legacy_original_script_must_match_pinned_layout(self):
        self.legacy(edit=lambda items: items.update({"exchange/original/winter_sun.gd": b"changed"}))
        with self.assertRaises(ValueError):
            w.handoff(self.b, "restore")
        self.assertFalse((self.b / w.ART).exists())

    def test_conflict_precedes_any_install(self):
        self.legacy()
        self.legacy(True)
        original = put(self.b / w.ART / w.SHELF, b"BLENDER-v520edited")
        with self.assertRaises(ValueError):
            w.handoff(self.b, "restore")
        self.assertEqual(original.read_bytes(), b"BLENDER-v520edited")
        self.assertFalse((self.b / w.ART / "rooms").exists())
        report = json.loads((self.b / w.BASE / "status.json").read_bytes())
        self.assertIn("保留双方", " ".join(report["reasons"]))

    def test_daily_track_and_internal_list(self):
        self.legacy(True, lambda items: items.pop("garden.blend"))
        with self.assertRaises(ValueError):
            w.handoff(self.b, "restore")
        self.legacy(True)
        put(self.b / w.ART / "library/archive.sha256", f"{'1' * 64}  {w.DAILY_ZIP}\n".encode())
        with self.assertRaises(ValueError):
            w.handoff(self.b, "restore")
        self.assertFalse((self.b / w.ART / w.SHELF).exists())

    def test_external_and_internal_hashes_independent(self):
        archive = self.legacy()
        side = archive.with_suffix(".zip.sha256")
        side.unlink()
        with self.assertRaises(ValueError):
            w.handoff(self.b, "restore")
        put(side, b"0" * 64)
        with self.assertRaises(ValueError):
            w.handoff(self.b, "restore")
        self.legacy(edit=lambda items: items.update({"rooms/garden.blend": b"BLENDER-v520other"}))
        with self.assertRaises(ValueError):
            w.handoff(self.b, "restore")
        self.assertFalse((self.b / w.ART).exists())

    def test_private_manifest_or_zip_changed(self):
        archive = self.deliver(self.pack())
        manifest = archive.with_suffix(".manifest.json")
        original = manifest.read_bytes()
        put(manifest, b"{}")
        with self.assertRaises(ValueError):
            w.handoff(self.b, "restore")
        put(manifest, original)
        with zipfile.ZipFile(archive, "a") as zf:
            zf.writestr("tools/run.py", b"not executable")
        self.assertEqual(w.main(["verify"], root=self.b), 1)
        put(archive.with_suffix(".zip.sha256"), sha(archive.read_bytes()).encode())
        with self.assertRaises(ValueError):
            w.handoff(self.b, "restore")
        self.assertFalse((self.b / w.ART).exists())

    def test_layout_bank_records_and_inventory(self):
        for key, invalid in [
            (w.LAYOUT, doc(schema=1, errors=[], sha256="0" * 64)),
            (w.BANK, b"other"),
            (w.INVENTORY, doc(layout=w.LAYOUT_SHA, files={"../trap": {}})),
            (w.ASSEMBLIES, doc(layout=w.LAYOUT_SHA, files={})),
            ("records/garden.check.json", doc(layout=w.LAYOUT_SHA, file="garden", changes=[1], checked=1)),
            ("records/garden.model.json", doc(parts=1, size=10, sha256="0" * 64)),
        ]:
            with self.subTest(key=key):
                def change(items):
                    items.pop(w.SUMS)
                    items[key] = invalid
                    items[w.SUMS] = sums(items)
                self.legacy(edit=change)
                with self.assertRaises(ValueError):
                    w.handoff(self.b, "restore")
        self.assertFalse((self.b / w.ART).exists())

    def test_workshop_links_remain_required_with_recomputed_checksums(self):
        model = "records/garden.model.json"
        check = "records/garden.check.json"
        changes = [
            (w.CALLS, "无定义表", lambda d: d.pop("definitions")),
            (w.CALLS, "定义序号非整数", lambda d: d["definitions"][0].__setitem__(1, True)),
            (w.CALLS, "下标越界", lambda d: d["calls"].update({"1": [2]})),
            (w.CALLS, "负下标", lambda d: d["calls"].update({"1": [-1]})),
            (w.CALLS, "角色混入", lambda d: d["calls"].update({"0": d["calls"].pop("1")})),
            (w.CALLS, "无对齐记录", lambda d: d.pop("max_drift_m")),
            (w.ASSEMBLIES, "无分组", lambda d: d["files"]["garden"].pop("groups")),
            (w.ASSEMBLIES, "分组缺类型", lambda d: d["files"]["garden"]["groups"][0].pop()),
            (w.ASSEMBLIES, "组内重复 UID", lambda d: d["files"]["garden"]["groups"][0][2].append(
                d["files"]["garden"]["groups"][0][2][0])),
            (w.ASSEMBLIES, "串区 UID", lambda d: d["files"]["garden"]["groups"][0].__setitem__(2, [1])),
            (w.ASSEMBLIES, "来源调用链不符", lambda d: d["files"]["house_bottom"]["source"].clear()),
            (w.ASSEMBLIES, "分组标题不符", lambda d: d["files"]["garden"]["groups"][0].__setitem__(1, "伪造")),
            (w.INVENTORY, "批次数不符", lambda d: d["files"]["garden"].update(batches=2)),
            (model, "无整件表", lambda d: d.pop("items")),
            (model, "无整件数", lambda d: d.pop("units")),
            (model, "无标题", lambda d: d.pop("title")),
            (model, "条目编号错误", lambda d: d["items"].update({"1": d["items"].pop("0")})),
            (model, "条目分区错误", lambda d: d["items"]["0"].__setitem__(0, "其他区")),
            (model, "零件计数错误", lambda d: d["items"]["0"].__setitem__(2, 7)),
            (check, "复开整件数错误", lambda d: d.update(units=2)),
        ]
        for name, label, mutate in changes:
            with self.subTest(reason=label):
                def corrupt(items):
                    data = json.loads(items[name])
                    mutate(data)
                    items[name] = doc(**data)
                    items.pop(w.SUMS)
                    items[w.SUMS] = sums(items)
                self.legacy(edit=corrupt)
                with self.assertRaises(ValueError):
                    w.handoff(self.b, "restore")
                self.assertFalse((self.b / w.ART).exists())

    def test_archive_path_script_alias_and_link_rejection(self):
        for path in ["../escape", "rooms/../index.html", "/absolute", "C:/trap", r"..\escape",
                     "library/AUX.blend", "library/shelf/evil.py", "rooms/GARDEN.blend",
                     "rooms/garden.blend:stream", "rooms/garden.blend.", "rooms//house.blend",
                     "rooms/alias.lnk", "exchange/script.ps1", "rooms/shop_19.blend"]:
            with self.subTest(path=path):
                self.legacy(edit=lambda items: items.update({path: b"bad"}), prefix="")
                with self.assertRaises(ValueError):
                    w.handoff(self.b, "restore")
        for attr in (stat.S_IFLNK << 16, 0x400):
            def link(items):
                info = zipfile.ZipInfo("rooms/garden.blend")
                info.external_attr = attr
                items[info] = items.pop("rooms/garden.blend")
            self.legacy(edit=link, prefix="")
            with self.assertRaises(ValueError):
                w.handoff(self.b, "restore")
        self.assertFalse((self.b / w.ART).exists())
        self.assertFalse((self.base / "escape").exists())

    def test_list_cannot_direct_restore_or_repeat_name(self):
        for name in ["../other.blend", "rooms/garden.blend", "exchange/run.py", "rooms/Garden.blend"]:
            self.legacy(edit=lambda items: items.update({w.SUMS: items[w.SUMS] + sums({name: b"trap"})}))
            with self.assertRaises(ValueError):
                w.handoff(self.b, "restore")
        self.assertFalse((self.b / w.ART).exists())

    def test_duplicate_zip_member_even_when_bytes_match(self):
        archive = self.legacy(prefix="")
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", UserWarning)
            with zipfile.ZipFile(archive, "a") as zf:
                zf.writestr("rooms/garden.blend", self.street["rooms/garden.blend"])
        put(archive.with_suffix(".zip.sha256"), sha(archive.read_bytes()).encode())
        with self.assertRaises(ValueError):
            w.handoff(self.b, "restore")
        self.assertFalse((self.b / w.ART).exists())

    def test_case_mismatch_on_disk(self):
        self.legacy()
        existing = put(self.b / w.ART / "rooms/GARDEN.blend", b"BLENDER-v520keep")
        with self.assertRaises(ValueError):
            w.handoff(self.b, "restore")
        self.assertEqual(existing.read_bytes(), b"BLENDER-v520keep")

    def test_linked_target_directory(self):
        self.legacy()
        parent = self.b / w.ART
        parent.mkdir(parents=True)
        rooms = parent / "rooms"
        if os.name == "nt":
            # Windows 默认账户也能建立目录联接，真实覆盖重解析点分支。
            import _winapi
            _winapi.CreateJunction(str(self.a), str(rooms))
        else:
            rooms.symlink_to(self.a, target_is_directory=True)
        with self.assertRaises(ValueError):
            w.handoff(self.b, "restore")
        self.assertFalse(list(self.a.iterdir()))

    def test_do_not_overwrite_target_created_during_publish(self):
        rel = w.ART + "/rooms/garden.blend"
        original = put(self.a / rel, b"protected")
        temp = put(self.a / "temporary", b"new")
        with self.assertRaises(ValueError):
            w._publish(self.a, rel, temp)
        self.assertEqual(original.read_bytes(), b"protected")

    def test_command_boundary(self):
        with self.assertRaises(ValueError):
            w.handoff(self.a, "upload")
        with contextlib.redirect_stderr(io.StringIO()):
            for argv in [["push"], ["pack", "--root", ".."], ["restore", "../any.zip"],
                         ["verify", "script.py"], ["status", "--run"]]:
                with self.assertRaises(SystemExit) as rejected:
                    w.main(argv, root=self.a)
                self.assertEqual(rejected.exception.code, 2)
        self.assertEqual(w.main(["status"], root=self.a), 0)
        self.assertEqual(w.main(["pack"], root=self.a), 0)
        self.assertFalse((self.a / w.ART).exists())


if __name__ == "__main__":
    unittest.main()

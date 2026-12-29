"""双机交接。只快进开发分支，资料包固定到附件 ID 和 SHA-256。"""
from datetime import datetime
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen
from zipfile import ZipFile, BadZipFile, ZIP_DEFLATED

import assets

ROOT = assets.ROOT
REPO = "Kuriyama9590/nobi_friends_adventrue"
API = "https://api.github.com/repos/" + REPO
BRANCH = "codex/old-boat-map-20261215"
PACKS = ROOT / "tools/asset_packs.json"
REFERENCES = {"id": 882752155, "sha256": "970544396f492f6628ea93e5a695f9342ffd2cbe2d0308d7f4f8252c5b197b60"}
TAG = "asset-sync-20261220"

# 第 17 版仍可从原附件取回。只接受这三张已登记原图向定稿目录的迁移。
RETIRED_17 = {
    "group.png": "0831123576c45694037006c185b9a4c14c0f1a777438308342a4552d6355617b",
    "bibi_detail.png": "eb9cf9580f5385c2ca7b13056800f7bc69ae94ed2117a0bf84a37b82b2fc6604",
    "bibi_turn.png": "c9fb8f811b0cabe5aeed7602fd49ae45a1e7662166c9fa50716696eaefaef8fc",
}


def missing_assets(old, entries):
    current = {e["path"]: e["sha256"] for e in entries}
    missing = old.keys() - current.keys()
    pinned = {r["path"]: r.get("sha256") for r in assets.catalog()}
    for name, digest17 in RETIRED_17.items():
        source = "game/builds/五小只样角-17/" + name
        target = "game/builds/五小只定稿/" + name
        if (old.get(source) == digest17 and target in current
                and current[target] == pinned.get(target)):
            missing.discard(source)
    return missing


def video_stills():
    """只交接分镜定名静帧与表情单图，不收试片、账号配置或临时输出。"""
    faces = json.loads((ROOT / "tools/face_book.json").read_text(encoding="utf-8"))
    if [f["code"] for f in faces] != [f"{i:02d}" for i in range(1, 31)]:
        raise ValueError("请核对表情册的 30 个编号")
    for hero in ("Nobi", "Bobo", "Bibi", "Banban", "Yesbi"):
        for f in faces:
            for view in ("正面", "向左", "向右"):
                yield f"game/builds/五小只表情册/{hero}/{f['code']}-{hero}-{f['name']}-{view}.png"
    photo = "game/builds/圣诞合影分镜/"
    for i, name in enumerate(("取景", "玻璃", "挪步", "留位", "自拍", "跑回来", "快门", "合影"), 1):
        yield f"{photo}{i:02d}-{name}.png"
    for name in ("03A-认真听", "03B-歪头问"):
        yield f"{photo}03-表情复测/{name}.png"
    star = "game/builds/星星接力/静图直出版/"
    for i, name in enumerate(("第一传", "抱稳再转", "早了一拍", "截住了", "最小的圣诞树",
                              "再高一点", "灯光踏步", "把这一拍传回来"), 1):
        yield f"{star}{i:02d}-{name}.jpg"
        if i in (5, 6):
            yield f"{star}可选尾图/{i:02d}-{name}-尾图.jpg"


def git(*args):
    cmd = ["git", "-c", "core.quotepath=false", *args]
    result = subprocess.run(cmd, cwd=ROOT, capture_output=True, encoding="utf-8", errors="replace")
    if (args[0] in {"fetch", "push"} and result.returncode and
            "127.0.0.1" in result.stderr and "Failed to connect" in result.stderr):
        print("本机代理不可达，本次连接直连 GitHub")
        result = subprocess.run(["git", "-c", "http.proxy=", *cmd[1:]], cwd=ROOT,
                                capture_output=True, encoding="utf-8", errors="replace")
    if result.returncode:
        raise ValueError(result.stderr.strip() or result.stdout.strip() or "Git 操作失败")
    return result.stdout.rstrip()


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for part in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(part)
    return h.hexdigest()


def review_state(paths, *, publishing=False):
    """确认窗口打开期间，文件内容或待上传的提交变化就重新核对。"""
    cmd = ["git", "diff", "--no-ext-diff", "--binary", "HEAD"]
    if publishing:
        cmd.extend(["--", ".", ":(exclude)tools/asset_packs.json"])
    diff = subprocess.check_output(cmd, cwd=ROOT, stderr=subprocess.PIPE)
    return (git("rev-parse", "HEAD"), hashlib.sha256(diff).digest(),
            [(name, digest(ROOT / name)) for name in paths if name])


def github(endpoint, *, payload=None, auth=False):
    # 仅向固定的 GitHub 地址认证，跳转到文件存储服务时不转发认证头。
    binary = isinstance(payload, bytes)
    host = "https://uploads.github.com/repos/" + REPO if binary else API
    if payload is not None and not binary:
        payload = json.dumps(payload).encode()
    req = Request(host + endpoint, data=payload)
    req.add_header("Accept", "application/octet-stream" if endpoint.startswith("/releases/assets/") else "application/vnd.github+json")
    req.add_header("Content-Type", "application/zip" if binary else "application/json")
    if auth:
        proc = subprocess.run(["git", "credential", "fill"], cwd=ROOT, capture_output=True,
                              input=f"protocol=https\nhost=github.com\npath={REPO}.git\n\n",
                              text=True, timeout=60)
        secret = next((s[9:] for s in proc.stdout.splitlines() if s.startswith("password=")), None)
        if not secret:
            raise ValueError("请先用 Git Credential Manager 登录 GitHub")
        req.add_unredirected_header("Authorization", "Bearer " + secret)
    try:
        return urlopen(req, timeout=180)
    except HTTPError as exc:
        if not auth and exc.code in (401, 403, 404):
            return github(endpoint, auth=True)
        raise


def fetch(spec):
    cache = assets.LOCAL / f"pack-{int(spec['id'])}.zip"
    if cache.exists() and cache.is_file() and cache.resolve() == cache and digest(cache) == spec["sha256"]:
        return cache
    with tempfile.TemporaryDirectory(dir=assets.LOCAL) as work:
        tmp = Path(work) / "download.zip"
        print("下载资料包", spec["id"], flush=True)
        with github(f"/releases/assets/{int(spec['id'])}") as response, tmp.open("wb") as stream:
            for chunk in iter(lambda: response.read(1024 * 1024), b""):
                stream.write(chunk)
        if digest(tmp) != spec["sha256"]:
            raise ValueError("下载文件与登记的哈希不符")
        tmp.replace(cache)
    return cache


def recover():
    from restore_assets import restore
    assets.local_dir()
    pack = json.loads(PACKS.read_text(encoding="utf-8"))
    for spec in [pack, REFERENCES]:
        path = fetch(spec)
        with ZipFile(path) as archive:
            if spec is REFERENCES:
                entries = [dict(path=i.filename, size=i.file_size,
                                sha256=hashlib.sha256(archive.read(i)).hexdigest())
                           for i in archive.infolist() if not i.is_dir()]
            else:
                entries = json.loads(archive.read("manifest.json"))
        restore(ROOT, path, entries)
        print(f"核对完成，共 {len(entries)} 个文件")
    winter_handoff("restore")
    subprocess.run([sys.executable, "-X", "utf8", "tools/assets.py", "scan"], cwd=ROOT, check=True)


def winter_handoff(action):
    # 只在本机处理私有原件，交接包和参考图包的 Releases 清单保持独立。
    from winter_sources import handoff
    report = handoff(ROOT, action)
    if report["missing"]:
        print("Blender 原件尚未齐备，缺件见 .asset-local/winter-sources/status.json")
    elif action == "prepare":
        print("Blender 私有包留在 .asset-local/winter-sources/outbox，未加入公开上传")
    return report


def selections():
    from restore_assets import validate_entries
    names = {r["path"] for r in assets.catalog() if r["path"].startswith("game/builds/")}
    names.update(video_stills())
    names.update(["game/builds/verify/nobi/bibi_turn.png", "game/builds/五小只姿势.png", "game/builds/带穿搭.png"])
    names.update(p.relative_to(ROOT).as_posix() for p in (ROOT / "music").rglob("*")
                 if p.suffix.lower() in {".wav", ".mp3"} and p.is_file())
    entries = []
    for name in sorted(names):
        p = ROOT / name
        if p.resolve(strict=True) != p or not p.is_file() or any(a.startswith(".") for a in p.relative_to(ROOT).parts):
            raise ValueError("检查交接文件路径 " + name)
        entries.append(dict(path=name, size=p.stat().st_size, sha256=digest(p)))
    validate_entries(entries)
    return entries


def incoming_updates():
    """先验包，只有本机仍与上次交接完全一致的旧文件才可换版。"""
    from restore_assets import restore
    assets.local_dir()
    old = json.loads(PACKS.read_text(encoding="utf-8"))
    new = json.loads(git("show", "FETCH_HEAD:tools/asset_packs.json"))
    with ZipFile(fetch(old)) as z:
        previous = {e["path"]: e["sha256"] for e in json.loads(z.read("manifest.json"))}
    archive = fetch(new)
    with ZipFile(archive) as z:
        entries = json.loads(z.read("manifest.json"))
    pending = []
    if old != new:
        with tempfile.TemporaryDirectory(dir=assets.LOCAL) as check:
            restore(Path(check), archive, entries)
    for entry in entries:
        name = entry["path"]
        p = ROOT / name
        if not p.exists():
            continue
        if p.resolve() != p or p.is_symlink() or not p.is_file():
            raise ValueError("请检查本机路径 " + name)
        current = digest(p)
        if current != entry["sha256"]:
            if current != previous.get(name):
                raise ValueError("本机交接素材已修改，请先处理 " + name)
            pending.append((p, current))
    return pending


def publish(entries):
    """上传新附件并验证远端内容。保留旧附件供旧提交恢复。"""
    manifest = json.dumps(entries, ensure_ascii=False, indent=2).encode()
    name = "nobi-assets-" + hashlib.sha256(manifest).hexdigest()[:16] + ".zip"
    with github("/releases/tags/" + TAG, auth=True) as response:
        release = json.load(response)
    remote = next((a for a in release["assets"] if a["name"] == name), None)
    if remote is None:
        with tempfile.TemporaryDirectory(dir=assets.LOCAL) as work:
            path = Path(work) / name
            with ZipFile(path, "x", ZIP_DEFLATED, compresslevel=3) as z:
                z.writestr("manifest.json", manifest)
                z.writestr("SHA256SUMS.txt", "".join(f"{e['sha256']}  {e['path']}\n" for e in entries))
                for e in entries:
                    data = (ROOT / e["path"]).read_bytes()
                    if hashlib.sha256(data).hexdigest() != e["sha256"]:
                        raise ValueError("打包期间文件变化 " + e["path"])
                    z.writestr(e["path"], data)
            print("上传已确认的交接素材", name, flush=True)
            with github(f"/releases/{int(release['id'])}/assets?name={name}",
                        payload=path.read_bytes(), auth=True) as response:
                remote = json.load(response)
            if remote["digest"] != "sha256:" + digest(path):
                raise ValueError("上传校验失败")
    spec = dict(id=remote["id"], sha256=remote["digest"].removeprefix("sha256:"),
                manifest=hashlib.sha256(manifest).hexdigest())
    with ZipFile(fetch(spec)) as z:
        if z.read("manifest.json") != manifest:
            raise ValueError("同名附件内容不符")
        for e in entries:
            if hashlib.sha256(z.read(e["path"])).hexdigest() != e["sha256"]:
                raise ValueError("附件复查失败 " + e["path"])
    PACKS.write_text(json.dumps(spec, indent=2) + "\n", encoding="utf-8")


def refresh_index():
    """交接完成后另报本机索引状态，不覆盖原来的交接结果。"""
    try:
        subprocess.run([sys.executable, "-X", "utf8", "tools/project_index/main.py", "update"],
                       cwd=ROOT, check=True)
    except (OSError, subprocess.CalledProcessError) as exc:
        print(f"项目索引或 Excel 未刷新，请单独重试。{exc}", file=sys.stderr)


def sync(command):
    if git("branch", "--show-current") != BRANCH:
        raise ValueError("请在开发分支操作 " + BRANCH)
    allowed = {"https://github.com/" + REPO, "git@github.com:" + REPO}
    for mode in ((), ("--push",)):
        if git("remote", "get-url", *mode, "--all", "origin").removesuffix(".git") not in allowed:
            raise ValueError("请核实 origin 是否为本项目")
    status = git("status", "--porcelain", "-uall")
    if command == "pull" and status:
        raise ValueError("本机有未提交改动，请先保存。未拉取或覆盖文件。")
    git("fetch", "origin", f"refs/heads/{BRANCH}")
    if command == "pull":
        if git("merge-base", "HEAD", "FETCH_HEAD") != git("rev-parse", "HEAD"):
            raise ValueError("本机有尚未上传的提交，请先处理分支差异")
        pending = incoming_updates()
        git("merge", "--ff-only", "--no-overwrite-ignore", "FETCH_HEAD")
        if pending:
            backup = Path(tempfile.mkdtemp(prefix="previous-", dir=assets.LOCAL))
            for path, expected in pending:
                dest = backup / path.relative_to(ROOT)
                dest.parent.mkdir(parents=True, exist_ok=True)
                if path.resolve() != path or digest(path) != expected:
                    raise ValueError("交接过程中本机文件有变化，请保留并复核 " + path.name)
                path.rename(dest)
            print("已保留交接前的旧素材", backup)
        # 用拉取后的工具与清单恢复。
        try:
            subprocess.run([sys.executable, "-X", "utf8", "tools/handoff.py", "restore"], cwd=ROOT, check=True)
        finally:
            refresh_index()
        return
    if git("merge-base", "HEAD", "FETCH_HEAD") != git("rev-parse", "FETCH_HEAD"):
        raise ValueError("另一台电脑已更新，请保留本地工作并合并后重试")
    assets.local_dir()
    winter_handoff("prepare")
    entries = selections()
    spec = json.loads(PACKS.read_text(encoding="utf-8"))
    changed = hashlib.sha256(json.dumps(entries, ensure_ascii=False, indent=2).encode()).hexdigest() != spec["manifest"]
    if changed:
        with ZipFile(fetch(spec)) as z:
            old = {e["path"]: e["sha256"] for e in json.loads(z.read("manifest.json"))}
        missing = missing_assets(old, entries)
        if missing:
            raise ValueError("本机缺交接素材，请先恢复或核对改名 " + ", ".join(sorted(missing)))
        print("以下素材将更新到 Releases")
        print("\n".join(e["path"] for e in entries if old.get(e["path"]) != e["sha256"]))
    try:
        git("var", "GIT_AUTHOR_IDENT")
    except ValueError:
        raise ValueError("请先为这台电脑配置 Git 提交署名和邮箱") from None
    paths = git("ls-files", "--others", "--exclude-standard", "-z").split("\0")
    new = git("diff", "--cached", "--name-only", "--no-renames", "--diff-filter=A", "-z").split("\0")
    for name in filter(None, paths + new):
        path = ROOT / name
        if (path.resolve() != path or not path.is_file() or
                any(part.startswith(".") for part in Path(name).parts) or
                path.suffix.lower() not in {
                    ".gd", ".tscn", ".res", ".tres", ".uid", ".import", ".gdshader",
                    ".gdshaderinc", ".godot", ".png", ".jpg", ".svg", ".webp", ".gif",
                    ".glb", ".gltf", ".mid", ".py", ".md", ".cmd", ".mjs", ".ps1",
                    ".html", ".json", ".txt", ".csv", ".js", ".cjs", ".scn"} or
                path.stat().st_size >= 50 * 1024**2 or
                any(k in path.name.lower() for k in ("secret", "credential", "password", "token"))):
            raise ValueError("请先人工核查新增文件或改用独立素材包 " + name)
    reviewed = review_state(paths)
    print(status or "没有工作区改动")
    print(git("log", "--oneline", "FETCH_HEAD..HEAD"))
    if input("将上传以上改动。确认均可发布到 GitHub 后输入 YES：") != "YES":
        raise ValueError("已取消")
    if (status != git("status", "--porcelain", "-uall") or entries != selections()
            or reviewed != review_state(paths)):
        raise ValueError("确认期间文件清单变化，请重新核对")
    if changed:
        before_upload = review_state(paths, publishing=True)
        publish(entries)
        if before_upload != review_state(paths, publishing=True) or entries != selections():
            raise ValueError("上传期间其他文件有变化，已保留素材清单，请重新核对")
    if status or changed:
        git("add", "-u")
        for name in filter(None, paths):
            git("--literal-pathspecs", "add", "--", name)
        git("diff", "--cached", "--check")
        git("commit", "-m", datetime.now().strftime("双机交接 %Y-%m-%d %H:%M"))
    try:
        git("push", "origin", "HEAD:refs/heads/" + BRANCH)
        refresh_index()
    except ValueError as exc:
        raise ValueError(f"本机提交已保留。请核对网络和远端分支，若有分叉先合并，勿强制推送。{exc}") from exc


if __name__ == "__main__":
    try:
        command = sys.argv[1] if len(sys.argv) == 2 else ""
        if command == "restore":
            recover()
        elif command in {"pull", "push"}:
            sync(command)
        else:
            raise ValueError("用法 python tools/handoff.py pull | push | restore")
        print("项目和配套素材交接完成，私有母版见单独核对结果", git("rev-parse", "--short", "HEAD"))
    except EOFError:
        sys.exit("未收到上传确认，操作已取消")
    except (ValueError, KeyError, OSError, BadZipFile, subprocess.SubprocessError, URLError) as exc:
        sys.exit(f"交接未完成，请查看提示。{exc}")

"""Godot 4.8 试玩包的只读复核。仅支持本项目使用的未加密 v4 PCK 和 Android sparse PCK。"""
import hashlib
import io
import json
from pathlib import PurePosixPath
import re
import struct
import zipfile

from build import FONTS, archive_names, safe_name, require

INDEX = "art/manifest.json"
JSONS = (INDEX, "art/outfits/catalog.json", "art/materials/palette.json", "art/props/plush/index.json")
CAST = "snow_street/winter_cast.res"
LOOKS = "art/creatures/winter_looks.res"
ANDROID_ONLY = {"_cl_", "assets.sparsepck"}
OMITTED = {"res/mipmap-anydpi-v26/themed_icon.xml"} | {
    f"lib/{abi}/{name}.so" for abi in ("armeabi-v7a", "x86") for name in ("libgodot_android", "libc++_shared")}
ICON = re.compile(r"res/(?:drawable/splash_icon|mipmap(?:-(?:m|h|x{1,3}h)dpi-v4)?/icon"
                  r"(?:_background|_foreground|_monochrome)?)\.webp")


def sha(data):
    return hashlib.sha256(data).hexdigest()


def unpack(fmt, stream):
    return struct.unpack(fmt, stream.read(struct.calcsize(fmt)))


def pck_index(stream, sparse):
    end = stream.seek(0, 2)
    if sparse:
        start = 0
    else:
        stream.seek(-12, 2)
        length, magic = unpack("<Q4s", stream)
        start = end - 12 - length
        require(start > 0 and magic == b"GDPC", "无内嵌 PCK")
    stream.seek(start)
    magic, fmt, major, minor, patch, flags, base, table = unpack("<4s5I2Q", stream)
    require((magic, fmt, major, minor, patch, flags) == (b"GDPC", 4, 4, 8, 0, 6 if sparse else 2),
            "版本或 PCK 格式不符")
    require(104 <= table < end - start and (base == 0 if sparse else 104 <= base <= table), "PCK 分区越界")
    stream.seek(start + table)
    count, = unpack("<I", stream)
    require(0 < count < 20000, "包目录为空或异常")
    result = {}
    for _ in range(count):
        n, = unpack("<I", stream)
        require(0 < n <= 4096, "无效文件名长度")
        key = stream.read(n).rstrip(b"\0").decode("utf8")
        safe_name(key)
        pos, size, checksum, mode = unpack("<QQ16sI", stream)
        require(key not in result and mode == 0 and size < 160 << 20, "无效成员 " + key)
        require(pos == 0 if sparse else base + pos + size <= table, "成员越界 " + key)
        result[key] = (start + base + pos, size, checksum)
    require(len(set(s.casefold() for s in result)) == count, "包内名称冲突")
    if sparse:
        require(stream.tell() == end, "索引存在额外字节")
    return result


def indexed_hashes(index, read):
    files = {}
    for key, (_, size, checksum) in index.items():
        data = read(key)
        # 引擎目录自带的校验字段只检查格式，完整性另以独立数据包的 SHA-256 为准。
        require(len(data) == size and hashlib.md5(data, usedforsecurity=False).digest() == checksum,
                "PCK 目录与内容不符 " + key)
        files[key] = sha(data)
    return files


def compare(expected, found, label):
    keys = expected.keys() | found.keys()
    bad = sorted(k for k in keys if expected.get(k) != found.get(k) or k not in expected or k not in found)
    require(not bad, label + "缺少、变化或多出 " + str(bad[:5]))


def remap(read, key, suffix):
    blob = read(key).decode("utf8")
    paths = re.findall(r'(?m)^path="res://([^"\r\n]+)"\r?$', blob)
    require(len(paths) == 1 and paths[0].endswith(suffix), "导出映射错误 " + key)
    return paths[0]


def validate_game(files, read, src, report, android, version="0.5.0"):
    compare(report["payload"], files, "与独立数据包相比")
    expected = {"project.binary", ".godot/global_script_class_cache.cfg", ".godot/uid_cache.bin",
                "winter_arrival.png", "winter_icon.png", CAST}
    if android:
        expected.update(["Godot-NOTICES.txt", *("snow_street/diary/" + name for name in FONTS)])
    scripts = {}
    textures = {}
    scenes = {}
    for src_path, digest in src.items():
        if not src_path.startswith("project/"):
            continue
        key = src_path[8:]
        ext = PurePosixPath(key).suffix
        if ext in (".uid", ".godot", ".cfg"):
            continue
        if ext in (".glb", ".png"):
            mapping = key + ".import"
            require(mapping in files, "导入映射缺失 " + key)
            dest = remap(read, mapping, ".scn" if ext == ".glb" else ".ctex")
            require(dest in files and dest.startswith(".godot/imported/"), "导入项缺失 " + key)
            expected.update((dest, mapping))
            if key.startswith("art/"):
                (scenes if ext == ".glb" else textures)[key] = files[dest]
        elif ext in (".gd", ".tscn", ".tres"):
            mapping = key + ".remap"
            require(mapping in files, "导出映射缺失 " + key)
            dest = remap(read, mapping, {".gd": ".gdc", ".tscn": ".scn", ".tres": ".res"}[ext])
            require(dest in files, "导出目标缺失 " + key)
            if ext == ".gd":
                require(dest == key + "c" and read(dest).startswith(b"GDSC"), "脚本不是预期编译产物 " + key)
                scripts[key] = files[dest]
            else:
                require(dest.startswith(".godot/exported/"), "场景映射异常 " + key)
            expected.update((mapping, dest))
        else:
            expected.add(key)
            if key not in {"snow_street/district.scn", "snow_street/rooms.scn"}:
                require(files.get(key) == digest, "包内原样文件与源文件不符 " + key)
    require(set(files) == expected, "工程文件范围不符 " + str(sorted(set(files) ^ expected)[:5]))
    cfg = read("project.binary")
    require(cfg.startswith(b"ECFG") and b"res://snow_street/life.tscn" in cfg and
            "五小只过圣诞".encode() in cfg, "包内入口错误")
    for icon in ("winter_arrival.png", "winter_icon.png"):
        require(files[icon] == src["project/" + icon], "图标不符")
    models = [item["glb_path"].removeprefix("game/") for item in json.loads(read(INDEX))["items"]]
    require(version in ("0.5.0", "0.6.0", "0.6.1", "0.6.2"), "未登记的圣诞篇版本")
    # 0.6.0 改用 Blender 原件。退役 1 份缝纫机与 11 份场景脚本，新增 94 份。
    # 实际脚本基数 287 = 211 - 20 + 96，0.5.0 原口径 211 保留。
    scripts_needed = 211 if version == "0.5.0" else 287
    require(len(scripts) == scripts_needed and len(textures) == 512 and len(scenes) == len(models) == 226 and
            set(models) == set(scenes),
            "模型、脚本或贴图数目异常 实际 scripts={} textures={} scenes={} models={} 期望脚本基数={}".format(
                len(scripts), len(textures), len(scenes), len(models), scripts_needed))
    # 与 snow_pack_art.gd 同序，从返回件重新计算，不调用返回的 EXE。
    sums = [(k, files[k]) for k in JSONS] + sorted(textures.items())
    sums.extend((k, scenes[k]) for k in models)
    sums.append((LOOKS, files[LOOKS]))
    content = sha("\n".join("res://" + k + " " + h for k, h in sums).encode())
    require(content == report["content"], "PACK_CONTENT 与暂存不一致 " + content)
    print("PACK_DATA_OK", "android" if android else "windows", len(files), "scripts", len(scripts), content)


def windows_payload(z, report, src):
    require(z.getinfo("WinterDemo.exe").file_size < 512 << 20, "导出文件异常")
    with io.BytesIO(z.read("WinterDemo.exe")) as stream:
        index = pck_index(stream, False)

        def read(key):
            position, size, _ = index[key]
            stream.seek(position)
            return stream.read(size)

        validate_game(indexed_hashes(index, read), read, src, report, False)


def validate_android_layout(z, stock, expected):
    names = archive_names(z)
    original = archive_names(stock)
    permitted = (original - OMITTED) | {"assets/" + k for k in set(expected) | ANDROID_ONLY}
    require(names == permitted, "Android 文件名单不符 " + str(sorted(names ^ permitted)[:5]))
    for name in sorted(original - OMITTED):
        if name in {"AndroidManifest.xml", "resources.arsc", "res/mipmap-anydpi-v26/icon.xml"}:
            continue
        if ICON.fullmatch(name):
            data = z.read(name)
            require(data[:4] == b"RIFF" and data[8:12] == b"WEBP", "图标异常 " + name)
        else:
            require(z.read(name) == stock.read(name), "模板成员被改变 " + name)
    args = [b"--xr_mode_regular", b"--xr-mode", b"off", b"--fullscreen", b"--background_color", b"#000000"]
    cli = struct.pack("<I", len(args)) + b"".join(struct.pack("<I", len(a)) + a for a in args)
    require(z.read("assets/_cl_") == cli, "非预期启动参数")
    index = pck_index(io.BytesIO(z.read("assets/assets.sparsepck")), True)
    require(set(index) == set(expected), "APK 的 sparse PCK 目录不符")

    def read(key):
        return z.read("assets/" + key)

    files = indexed_hashes(index, read)
    compare(expected, files, "Android 独立数据包")
    return files, read


def local_check(package, template, baseline, src, content, version="0.5.0"):
    with zipfile.ZipFile(baseline) as source, zipfile.ZipFile(package) as z, zipfile.ZipFile(template) as stock:
        expected = {key: sha(source.read(key)) for key in archive_names(source)}
        files, read = validate_android_layout(z, stock, expected)
        # 两次导出可能同时漏掉同一份脚本或场景，必须回到已审核的依赖清单逐项检查。
        validate_game(files, read, src, {"payload": expected, "content": content}, True, version)
        for name in ("snow_street/district.scn", "snow_street/rooms.scn"):
            require(files[name] == src["project/" + name], "本机重烘场景与暂存不符 " + name)
        for name in ("Godot-NOTICES.txt", *("snow_street/diary/" + f for f in FONTS)):
            require(files[name] == src[name], "许可文本异常 " + name)
        print("LOCAL_BASELINE_OK", len(expected))


def compare_aligned(before, after, signed=False):
    with zipfile.ZipFile(before) as a, zipfile.ZipFile(after) as b:
        original = archive_names(a)
        names = archive_names(b)
        extra = names - original
        require(original <= names and (not extra or signed and
                all(re.fullmatch(r"META-INF/(?:MANIFEST\.MF|[A-Z0-9_-]+\.(?:SF|RSA|DSA|EC))", k) for k in extra)),
                "对齐或签名阶段增减文件")
        for k in original:
            require(a.read(k) == b.read(k), "对齐或签名阶段变更 " + k)
        print("APK_PAYLOAD_UNCHANGED", len(original))

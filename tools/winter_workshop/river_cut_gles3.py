"""只读核对河岸 GLES3 摘要。仅 --write 生成 game/snow_street/river_cut_gles3.gd。

输入是 Godot 4.8 保存的 river_cut.res、district.scn 和 winter_layout.res。
Python 3.14 起用标准库 compression.zstd，旧版使用 PATH 中已有的 zstd 命令。
"""
import argparse
import hashlib
from pathlib import Path
import struct
import subprocess
import sys


STREET = Path(__file__).resolve().parents[2] / "game" / "snow_street"
OUTPUT = STREET / "river_cut_gles3.gd"
SOURCES = ("district.scn", "winter_layout.res")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def read_resource(name):
    """RSCC 的块表后是连续的 Zstandard 帧。只支持本项目的压缩格式。"""
    data = (STREET / name).read_bytes()
    magic, mode, block, length = struct.unpack_from("<4sIII", data)
    require(magic == data[-4:] == b"RSCC" and mode == 2 and block > 0,
            f"{name} 需要 Godot RSCC/Zstandard 资源")
    count = length // block + 1
    sizes = struct.unpack_from(f"<{count}I", data, 16)
    frames = data[16 + count * 4:-4]
    require(sum(sizes) == len(frames), f"{name} 压缩块长度不符")
    if sys.version_info >= (3, 14):
        from compression import zstd
        raw = zstd.decompress(frames)
    else:
        result = subprocess.run(["zstd", "-dqc"], input=frames, capture_output=True)
        require(result.returncode == 0, f"{name} 解压失败，zstd 退出码 {result.returncode}")
        raw = result.stdout
    require(len(raw) == length, f"{name} 解压长度不符")
    return raw


def batches():
    """只读差分中的六列记录。替换缓冲只用于定位下一行。"""
    raw = read_resource("river_cut.res")
    # 小端资源格式 6，主资源类型 Resource，后接固定头和字符串表。
    require(struct.unpack_from("<6I", raw) == (0, 0, 4, 8, 6, 9)
            and raw[24:33] == b"Resource\0", "river_cut.res 资源头不符")
    offset = 97

    def word():
        nonlocal offset
        value, = struct.unpack_from("<I", raw, offset)
        offset += 4
        return value

    names = []
    for _ in range(word()):
        length = word()
        require(length > 0 and raw[offset + length - 1] == 0, "字符串表损坏")
        names.append(raw[offset:offset + length - 1].decode("utf-8"))
        offset += length
    # Array(6) + NodePath，前面是 metadata/batches 的 Array 和行数。
    marker = struct.pack("<3I", 30, 6, 22)
    offset = raw.index(marker, offset) - 8
    require(word() == 30, "缺少批次数组")
    count = word()
    rows = {}
    for index in range(count):
        require(raw[offset:offset + 12] == marker, f"第 {index + 1} 行批次结构不符")
        offset += 12
        parts, subnames = struct.unpack_from("<HH", raw, offset)
        offset += 4
        require(parts > 0 and subnames == 0, f"第 {index + 1} 行路径格式不符")
        path = "/".join(names[word()] for _ in range(parts))
        require(word() == 3, f"{path} 缺少实例数")
        instances = word()
        require(instances > 0 and word() == 44, f"{path} 头部不符")
        length = word()
        offset += length
        require(word() == 3 and word() > 0 and word() == 31 and word() == 32,
                f"{path} 顶点数或原始摘要格式不符")
        digest = raw[offset:offset + 32]
        offset += 32
        require(word() == 33, f"{path} 缺少替换缓冲")
        size = word()
        # 切开原构件时，替换实例数可以大于原实例数。
        require(size % 16 == 0 and offset + size * 4 <= len(raw), f"{path} 替换缓冲长度不符")
        offset += size * 4
        require(digest not in rows, f"{path} 原始摘要重复")
        rows[digest] = (path, instances)
    require(rows and word() == names.index("metadata/scene_data"), "批次边界不符")
    return rows


def original_buffers(rows):
    """只选长度和完整 SHA-256 都匹配的 PackedFloat32Array。"""
    found = {}
    for name in SOURCES:
        raw = read_resource(name)
        for count in {count for _, count in rows.values()}:
            tag = struct.pack("<II", 33, count * 16)
            pos = raw.find(tag)
            while pos >= 0:
                start = pos + len(tag)
                data = raw[start:start + count * 64]
                digest = hashlib.sha256(data).digest()
                if digest in rows and len(data) == count * 64:
                    found[digest] = data
                pos = raw.find(tag, start)
    for digest, (path, _) in rows.items():
        require(digest in found, f"{path} 在 {', '.join(SOURCES)} 中找不到原缓冲 {digest.hex()}")
    return found


def gles_digest(raw, path):
    """Godot 4.8 Math::make_half_float 截去低 13 位，过小的值归零。"""
    result = bytearray(raw)
    for start in range(0, len(raw), 64):
        for offset in range(start + 48, start + 64, 4):
            bits, = struct.unpack_from("<I", raw, offset)
            exponent = bits & 0x7F800000
            require(exponent < 0x47800000, f"{path} 自定义分量超出半精度范围，字节 {offset}")
            value = 0 if exponent <= 0x38000000 else bits & 0xFFFFE000
            struct.pack_into("<I", result, offset, value)
    return hashlib.sha256(result).hexdigest()


def generate(rows):
    originals = original_buffers(rows)
    lines = [
        "# 由 tools/winter_workshop/river_cut_gles3.py --write 自动生成，请勿手改。",
        "# river_cut.res 提供原始 SHA-256，district.scn 和 winter_layout.res 提供原缓冲。",
        "# 键为原缓冲摘要，值为 Godot 4.8 GLES3 半精度读回的完整缓冲摘要。",
        "const GLES3_DIGESTS := {",
    ]
    for digest, (path, _) in rows.items():
        converted = gles_digest(originals[digest], path)
        lines.append(f'\t"{digest.hex()}": "{converted}",')
    return "\n".join([*lines, "}", ""])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true", help="仅更新 river_cut_gles3.gd")
    args = parser.parse_args()
    try:
        rows = batches()
        expected = generate(rows)
        if args.write:
            require(not OUTPUT.is_symlink(), f"拒绝写入符号链接 {OUTPUT.name}")
            OUTPUT.write_text(expected, encoding="utf-8", newline="\n")
        else:
            actual = OUTPUT.read_text(encoding="utf-8")
            if actual != expected:
                lines = actual.splitlines()
                for number, line in enumerate(expected.splitlines(), 1):
                    if number > len(lines) or line != lines[number - 1]:
                        raise ValueError(f"{OUTPUT.name} 第 {number} 行不符，请核对数据源后用 --write 更新")
                raise ValueError(f"{OUTPUT.name} 尾部不符，请核对数据源后用 --write 更新")
        print(f"{'已生成' if args.write else '核对通过'} {OUTPUT.name}，"
              f"{len(rows)} 批，{sum(count for _, count in rows.values())} 个实例")
    except FileNotFoundError as error:
        print(f"缺少 {error.filename}，旧版 Python 需要 PATH 中已有的 zstd 命令", file=sys.stderr)
        return 1
    except (OSError, ValueError, IndexError, struct.error) as error:
        print(f"河岸 GLES3 摘要校验失败：{error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())

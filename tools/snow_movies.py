# -*- coding: utf-8 -*-
"""雪灯街坊两段剧情视频（A/B）的本地打包工具。

素材约定见 docs/圣诞小屋/两段剧情视频.md：
- A《我就拿着暖暖手》共 10 镜（A01–A10），每镜约 8 秒，整段约 80 秒；
- B《第五只袜子》共 9 镜（B01–B09），每镜约 8 秒，整段约 72 秒。

用法（必须显式给出 --output）：
    python -X utf8 tools/snow_movies.py A <片段目录> --output <输出目录>
    python -X utf8 tools/snow_movies.py B <片段目录> --output <输出目录>
    python -X utf8 tools/snow_movies.py A <单个成片.mp4> --output <输出目录>

行为与约定：
- 片段目录模式只认 A01.mp4…A10.mp4 / B01.mp4…B09.mp4 这类约定的数字文件名，
  大小写不敏感、镜号 1–3 位数字均可（如 A2.mp4 视作 A02.mp4）；
- 用本地 ffmpeg/ffprobe 检查每段素材：可探测、可完整解码，读出时长与音轨；
- 统一转成 1280x720 30fps：16:9 等比缩放，不够宽高比的地方加黑边；
  编码为 Godot 可直接播放的 Theora + Vorbis（44100Hz 立体声）；
- 只要任何一段素材带声音，输出就带一条连续音轨：无声分镜自动补静音，
  每段音轨长度按视频帧数对齐，音轨不会错位，引擎按时间轴对齐即可；
  整段素材都无声时，输出不带音轨（无声兼容）；
- 输出文件为 <输出目录>/A.ogv 或 B.ogv，已存在则拒绝覆盖；
- 素材只读：中间文件仅保存在输出目录里的独立临时子目录。
- 全程本地运行，不联网，不弹窗口、不发声。

退出码：0 成功；1 素材或导出失败；2 用法错误。
"""
from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path

WIDTH, HEIGHT, FPS = 1280, 720, 30
THEORA_QUALITY = "7"
VORBIS_QUALITY = "4"
SAMPLE_RATE = 44100
DOC_PATH = "docs/圣诞小屋/两段剧情视频.md"

# 每镜约定的参考时长（秒），只作检查提示，不作为硬性拒绝条件。
MOVIE_SPECS = {
    "A": {"prefix": "A", "shots": 10, "title": "我就拿着暖暖手", "shot": 8.0, "total": 80.0},
    "B": {"prefix": "B", "shots": 9, "title": "第五只袜子", "shot": 8.0, "total": 72.0},
}

# 解码检查里视为“硬错误”的关键词；含 dts 的行多为时间戳告警，降级为提醒。
HARD_DECODE_PAT = re.compile(
    r"invalid|corrupt|moov|header missing|error|could not|failed|no frame|unable|damaged|overread",
    re.IGNORECASE,
)


class ToolError(Exception):
    """带友好中文说明的失败。"""


@dataclass
class ClipInfo:
    num: int
    path: Path
    canonical: str
    width: int
    height: int
    duration: float
    fps: float
    has_audio: bool
    sample_rate: int | None
    channels: int | None
    n_frames: int
    seg_dur: float


def run(cmd, *, cwd=None, timeout=600, check=True):
    """以列表参数运行本地命令，不经过 shell，捕获输出。"""
    try:
        proc = subprocess.run(
            cmd, cwd=cwd, capture_output=True, text=True,
            encoding="utf-8", errors="replace", timeout=timeout,
        )
    except FileNotFoundError as exc:
        raise ToolError(f"找不到可执行程序：{cmd[0]}（可用 --ffmpeg/--ffprobe 指定路径）") from exc
    except subprocess.TimeoutExpired as exc:
        raise ToolError(f"命令超过 {timeout} 秒未完成，已中止：{cmd[0]}") from exc
    if check and proc.returncode != 0:
        tail = [l for l in (proc.stderr or "").strip().splitlines() if l.strip()][-3:]
        detail = "\n  ".join(tail) if tail else "（无输出）"
        raise ToolError(f"命令失败（退出码 {proc.returncode}）：{cmd[0]}\n  {detail}")
    return proc


def parse_ratio(text) -> float | None:
    """解析 ffprobe 的 "30/1" 类速率字段。"""
    if not text:
        return None
    m = re.match(r"^(\d+)/(\d+)$", str(text))
    if m:
        num, den = int(m.group(1)), int(m.group(2))
        return num / den if den and num else None
    try:
        return float(text)
    except ValueError:
        return None


def probe_json(ffprobe, path: Path, label: str) -> dict:
    # 注意：-nostdin 是 ffmpeg 的选项，ffprobe 不支持。
    proc = run([ffprobe, "-v", "error", "-print_format", "json",
                "-show_format", "-show_streams", str(path)], timeout=180)
    try:
        data = json.loads(proc.stdout or "{}")
    except json.JSONDecodeError as exc:
        raise ToolError(f"{label}：ffprobe 输出无法解析，文件可能损坏（{exc}）") from exc
    if not data.get("streams"):
        raise ToolError(f"{label}：ffprobe 读不到任何流，文件可能损坏或不是视频")
    return data


def decode_check(ffmpeg, path: Path):
    """完整解码一遍，检查素材/成片是否完整可播。

    返回 (ok, hard_lines, soft_lines)：硬错误判定失败，软提示只作提醒。
    """
    proc = run([ffmpeg, "-nostdin", "-hide_banner", "-v", "error", "-y",
                "-i", str(path), "-map", "0", "-f", "null", "-"],
               check=False, timeout=900)
    lines = [l.strip() for l in (proc.stderr or "").splitlines() if l.strip()]
    hard = [l for l in lines if HARD_DECODE_PAT.search(l) and "dts" not in l.lower()]
    soft = [l for l in lines if l not in hard]
    ok = proc.returncode == 0 and not hard
    return ok, hard, soft


def probe_clip(ffprobe, path: Path, canonical: str) -> ClipInfo:
    data = probe_json(ffprobe, path, canonical)
    streams = data.get("streams", [])
    videos = [s for s in streams
              if s.get("codec_type") == "video"
              and not s.get("disposition", {}).get("attached_pic")]
    if not videos:
        raise ToolError(f"{canonical}：没有可用的视频流（可能是纯音频或图片文件）")
    v = videos[0]
    dur_text = v.get("duration") or (data.get("format") or {}).get("duration")
    try:
        duration = float(dur_text)
    except (TypeError, ValueError):
        raise ToolError(f"{canonical}：读不出视频时长，文件可能不完整")
    if duration <= 0:
        raise ToolError(f"{canonical}：视频时长无效（{dur_text}）")
    width, height = int(v.get("width") or 0), int(v.get("height") or 0)
    if not width or not height:
        raise ToolError(f"{canonical}：读不出画面尺寸")
    fps = parse_ratio(v.get("avg_frame_rate")) or parse_ratio(v.get("r_frame_rate")) or 0.0
    audios = [s for s in streams if s.get("codec_type") == "audio"]
    has_audio = bool(audios)
    sample_rate = int(audios[0]["sample_rate"]) if has_audio and audios[0].get("sample_rate") else None
    channels = int(audios[0]["channels"]) if has_audio and audios[0].get("channels") else None
    n_frames = max(1, round(duration * FPS))
    num = 0
    m = re.match(r"^[AB](\d+)\.mp4$", canonical, re.IGNORECASE)
    if m:
        num = int(m.group(1))
    return ClipInfo(num=num, path=path, canonical=canonical, width=width, height=height,
                    duration=duration, fps=fps, has_audio=has_audio,
                    sample_rate=sample_rate, channels=channels,
                    n_frames=n_frames, seg_dur=n_frames / FPS)


def collect_clips(ffprobe, folder: Path, spec) -> tuple[list[ClipInfo], list[str]]:
    """扫描片段目录，只收约定镜号的 .mp4，按镜号数字顺序排列。"""
    prefix, shots = spec["prefix"], spec["shots"]
    pat = re.compile(rf"^{re.escape(prefix)}(\d{{1,3}})\.mp4$", re.IGNORECASE)
    found: dict[int, Path] = {}
    notes: list[str] = []
    others: list[str] = []
    for entry in sorted(folder.iterdir()):
        if not entry.is_file():
            continue
        m = pat.match(entry.name)
        if m is None:
            if re.match(rf"^{re.escape(prefix)}\d+", entry.name, re.IGNORECASE):
                if entry.name.lower().endswith(".mp4"):
                    notes.append(f"{entry.name}：命名不符合 {prefix}01.mp4 格式，已忽略")
                else:
                    notes.append(f"{entry.name}：约定只收 .mp4，已忽略")
            else:
                others.append(entry.name)
            continue
        num = int(m.group(1))
        if num < 1 or num > shots:
            notes.append(f"{entry.name}：镜号超出 1–{shots}，已忽略")
            continue
        if num in found:
            raise ToolError(
                f"镜号 {prefix}{num:02d} 出现多个文件（{found[num].name} 与 {entry.name}），无法确定用哪个"
            )
        found[num] = entry
    missing = [f"{prefix}{i:02d}.mp4" for i in range(1, shots + 1) if i not in found]
    if missing:
        raise ToolError(
            "缺少分镜素材：" + "、".join(missing)
            + f"（影片 {prefix} 约定共 {shots} 镜，请补齐后重新导出）"
        )
    if others:
        preview = "、".join(others[:4]) + ("…" if len(others) > 4 else "")
        notes.append(f"另有 {len(others)} 个不符合命名约定的文件未纳入（{preview}）")
    clips = [probe_clip(ffprobe, p, f"{prefix}{num:02d}.mp4") for num, p in sorted(found.items())]
    return clips, notes


def describe_audio(clip: ClipInfo) -> str:
    if not clip.has_audio:
        return "无音频"
    return f"音频 {clip.sample_rate or '?'}Hz {'双声道' if clip.channels == 2 else f'{clip.channels or "?"}声道'}"


def build_segment_cmd(ffmpeg, clip: ClipInfo, seg_path: Path, movie_has_audio: bool) -> list:
    """单个分镜归一化：1280x720 加边、30fps、音画时长逐段对齐。

    中间件用近无损的 x264 + PCM（matroska），只为下一步整体编码
    Theora + Vorbis 提供干净的时间轴，不直接交付。
    """
    vf = ("scale=w=1280:h=720:force_original_aspect_ratio=decrease:force_divisible_by=2,"
          "pad=1280:720:(ow-iw)/2:(oh-ih)/2:color=black,setsar=1,fps=30,format=yuv420p")
    cmd = [ffmpeg, "-nostdin", "-hide_banner", "-v", "error", "-y",
           "-i", str(clip.path)]
    if movie_has_audio and not clip.has_audio:
        # 无声分镜补一条静音轨，保证整段时间轴上的声音连续、不错位。
        cmd += ["-f", "lavfi", "-i", f"anullsrc=channel_layout=stereo:sample_rate={SAMPLE_RATE}"]
    cmd += ["-vf", vf, "-frames:v", str(clip.n_frames)]
    if movie_has_audio:
        if clip.has_audio:
            cmd += ["-map", "0:v:0", "-map", "0:a:0"]
            cmd += ["-af", f"aresample={SAMPLE_RATE},aformat=sample_fmts=fltp:channel_layouts=stereo,apad"]
        else:
            cmd += ["-map", "0:v:0", "-map", "1:a"]
            cmd += ["-af", "apad"]
        # -t 把音频封口在“视频帧数换算出的时长”上，音画长度逐段严格相等。
        cmd += ["-t", f"{clip.seg_dur:.6f}", "-c:a", "pcm_s16le"]
    else:
        cmd += ["-map", "0:v:0"]
    cmd += ["-c:v", "libx264", "-crf", "12", "-preset", "veryfast"]
    cmd += ["-map_metadata", "-1", "-map_chapters", "-1", "-sn", "-dn",
            "-f", "matroska", str(seg_path)]
    return cmd


def measure_from_progress(text: str) -> float | None:
    """从 ffmpeg -progress 输出里取最后一个 out_time，即实际解码到的时长。"""
    times = re.findall(r"^out_time_us=(\d+)\s*$", text, re.MULTILINE)
    if times:
        return int(times[-1]) / 1_000_000
    stamp = re.findall(r"^out_time=(\d+):(\d+):([\d.]+)\s*$", text, re.MULTILINE)
    if stamp:
        h, m, s = stamp[-1]
        return int(h) * 3600 + int(m) * 60 + float(s)
    return None


def verify_final(ffprobe, ffmpeg, target: Path, expect_audio: bool, expected_total: float) -> dict:
    data = probe_json(ffprobe, target, target.name)
    streams = data.get("streams", [])
    videos = [s for s in streams if s.get("codec_type") == "video"]
    audios = [s for s in streams if s.get("codec_type") == "audio"]
    if not videos:
        raise ToolError(f"{target.name}：校验失败，成片里没有视频流")
    v = videos[0]
    if v.get("codec_name") != "theora":
        raise ToolError(f"{target.name}：视频编码是 {v.get('codec_name')}，应为 theora")
    if int(v.get("width") or 0) != WIDTH or int(v.get("height") or 0) != HEIGHT:
        raise ToolError(f"{target.name}：尺寸 {v.get('width')}x{v.get('height')}，应为 {WIDTH}x{HEIGHT}")
    fps = parse_ratio(v.get("avg_frame_rate")) or parse_ratio(v.get("r_frame_rate")) or 0.0
    if abs(fps - FPS) > 0.01:
        raise ToolError(f"{target.name}：帧率 {fps:.3f}，应为 {FPS}")
    try:
        fmt_dur = float(data.get("format", {}).get("duration") or 0)
    except (TypeError, ValueError):
        fmt_dur = 0.0
    try:
        v_dur = float(v.get("duration") or fmt_dur)
    except (TypeError, ValueError):
        v_dur = fmt_dur
    tol = max(0.5, expected_total * 0.02)
    if abs(v_dur - expected_total) > tol:
        raise ToolError(
            f"{target.name}：成片时长 {v_dur:.2f} 秒，与预计 {expected_total:.2f} 秒"
            f"相差超过 {tol:.2f} 秒，拼接可能出错"
        )
    audio_dur = None
    if expect_audio:
        if not audios:
            raise ToolError(f"{target.name}：素材带声音，但成片里没有音频流")
        a = audios[0]
        if a.get("codec_name") != "vorbis":
            raise ToolError(f"{target.name}：音频编码是 {a.get('codec_name')}，应为 vorbis")
        if a.get("sample_rate") and int(a["sample_rate"]) != SAMPLE_RATE:
            raise ToolError(f"{target.name}：音频采样率 {a['sample_rate']}，应为 {SAMPLE_RATE}")
        # ogg 流里的 duration 字段不一定可靠，把音轨解码一遍，量出实际时长来核对时间轴。
        proc = run([ffmpeg, "-nostdin", "-hide_banner", "-v", "error", "-nostats",
                    "-progress", "pipe:1", "-i", str(target),
                    "-map", "0:a:0", "-vn", "-sn", "-dn", "-f", "null", "-"],
                   check=False, timeout=900)
        audio_dur = measure_from_progress(proc.stdout)
        if audio_dur is None:
            if proc.returncode != 0:
                tail = [l for l in (proc.stderr or "").strip().splitlines() if l.strip()][-2:]
                raise ToolError(f"{target.name}：音轨无法解码（{'；'.join(tail) or '解码器退出'}）")
            try:
                candidate = float(a.get("duration") or fmt_dur)
                audio_dur = candidate if 0 < candidate < expected_total * 2 else None
            except (TypeError, ValueError):
                audio_dur = None
        if audio_dur and abs(audio_dur - expected_total) > tol:
            raise ToolError(
                f"{target.name}：音轨实际时长 {audio_dur:.2f} 秒，与预计 {expected_total:.2f}"
                f" 秒不符，时间轴可能错位"
            )
    else:
        if audios:
            raise ToolError(f"{target.name}：素材全部无声，但成片里出现了音频流")
    ok, hard, soft = decode_check(ffmpeg, target)
    if not ok:
        first = hard[0] if hard else "解码器中途退出"
        raise ToolError(f"{target.name}：成片无法完整解码（{first}）")
    return {"video_dur": v_dur, "audio_dur": audio_dur, "fps": fps,
            "audio_codec": "vorbis" if audios else None, "soft": soft}


def export_movie(ffmpeg, ffprobe, out_dir: Path, clips: list[ClipInfo], movie_key: str,
                 expected_total: float, verbose: bool = False) -> dict:
    final = out_dir / f"{movie_key}.ogv"
    has_audio = any(c.has_audio for c in clips)
    tmp = Path(tempfile.mkdtemp(prefix=".snow-movies-", dir=out_dir.resolve()))
    part = tmp / "movie.ogv.part"
    print(f"开始导出 → {final}")
    try:
        segs: list[Path] = []
        for i, clip in enumerate(clips, 1):
            seg = tmp / f"seg{i:02d}.mkv"
            cmd = build_segment_cmd(ffmpeg, clip, seg, has_audio)
            print(f"[{i}/{len(clips)}] 归一化 {clip.canonical}"
                  f"（{clip.n_frames} 帧 ≈ {clip.seg_dur:.2f} 秒）…")
            if verbose:
                print("  $ " + subprocess.list2cmdline(cmd))
            proc = run(cmd, check=False, timeout=900)
            if proc.returncode != 0 or not seg.exists() or seg.stat().st_size == 0:
                tail = [l for l in (proc.stderr or "").strip().splitlines() if l.strip()][-4:]
                detail = "\n  ".join(tail) if tail else "（ffmpeg 无输出）"
                raise ToolError(f"分镜 {clip.canonical} 转码失败：\n  {detail}")
            segs.append(seg)
        # 列表里只写 ASCII 相对文件名，兼容中文目录。
        (tmp / "list.txt").write_text("".join(f"file '{s.name}'\n" for s in segs), encoding="ascii")
        print("拼接分镜并编码 Theora + Vorbis …")
        run([ffmpeg, "-nostdin", "-hide_banner", "-v", "error", "-y",
             "-f", "concat", "-safe", "0", "-i", "list.txt",
             "-map", "0:v:0", "-map", "0:a:0?",
             "-c:v", "libtheora", "-q:v", THEORA_QUALITY,
             "-c:a", "libvorbis", "-q:a", VORBIS_QUALITY,
             "-map_metadata", "-1", "-map_chapters", "-1", "-sn", "-dn",
             "-f", "ogg", str(part)], cwd=tmp, timeout=1800)
        print("校验成片（编码、尺寸、帧率、时长、完整解码）…")
        report = verify_final(ffprobe, ffmpeg, part, has_audio, expected_total)
        # 成片可用才占用目标文件名。即使另一次打包先完成也不能覆盖它。
        if os.name == "nt":
            os.rename(part, final)
        else:
            os.link(part, final)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    size_mb = final.stat().st_size / 1048576
    print("导出完成 ✓")
    print(f"  输出文件：{final}（{size_mb:.1f} MB）")
    print(f"  视频流  ：Theora {WIDTH}x{HEIGHT} {FPS}fps，时长 {report['video_dur']:.2f} 秒"
          f"（预计 {expected_total:.2f} 秒）")
    if report["audio_dur"]:
        print(f"  音频流  ：Vorbis {SAMPLE_RATE}Hz 立体声，时长 {report['audio_dur']:.2f} 秒，时间轴连续")
    else:
        print("  音频流  ：素材全部无声，成片未带音轨（无声兼容）")
    print("  完整解码：通过")
    for line in report["soft"]:
        print(f"注意：成片解码时有一条非致命提示：{line}")
    return report


def resolve_tools(args) -> tuple[str, str]:
    ffmpeg = args.ffmpeg or shutil.which("ffmpeg")
    ffprobe = args.ffprobe or shutil.which("ffprobe")
    if not ffmpeg or not ffprobe:
        raise ToolError(
            "找不到 ffmpeg / ffprobe。请确认它们在 PATH 里，"
            "或用 --ffmpeg、--ffprobe 显式指定路径。"
        )
    run([ffprobe, "-version"], timeout=60)
    encoders = run([ffmpeg, "-hide_banner", "-encoders"], timeout=120).stdout
    missing = [name for name, key in (
        ("libtheora（Theora）", "libtheora"),
        ("libvorbis（Vorbis）", "libvorbis"),
        ("libx264（中间件用）", "libx264"),
    ) if key not in encoders]
    if missing:
        raise ToolError("当前 ffmpeg 缺少编码器：" + "、".join(missing)
                        + "。请换用 full 构建的 ffmpeg。")
    return ffmpeg, ffprobe


def check_source_readonly(out_dir: Path, source: Path) -> None:
    src_dir = source if source.is_dir() else source.parent
    if out_dir.resolve() == src_dir.resolve():
        raise ToolError(
            f"输出目录不能和素材目录相同（{out_dir}）。\n"
            "素材目录必须保持只读，请另选一个输出文件夹，例如素材目录旁新建的 out 文件夹。"
        )


def print_clip_line(index: int, total: int, clip: ClipInfo) -> None:
    print(f"[{index}/{total}] {clip.canonical} · {clip.width}x{clip.height}"
          f" · {clip.duration:.2f} 秒 · {describe_audio(clip)} · 可完整解码 ✓")


def real_main(args) -> int:
    key = args.movie.strip().upper()
    spec = MOVIE_SPECS.get(key)
    if spec is None:
        raise ToolError(f"影片代号只能是 A 或 B（收到：{args.movie}）。"
                        f"A 共 {MOVIE_SPECS['A']['shots']} 镜，B 共 {MOVIE_SPECS['B']['shots']} 镜。")
    ffmpeg, ffprobe = resolve_tools(args)

    out_dir = Path(args.output).expanduser()
    final = out_dir / f"{key}.ogv"
    if final.exists():
        raise ToolError(f"输出文件已存在，拒绝覆盖：{final}\n如需重新导出，请先移走或删除旧文件。")
    source = Path(args.source).expanduser()
    if not source.exists():
        raise ToolError(f"找不到素材路径：{source}")
    if out_dir.exists() and not out_dir.is_dir():
        raise ToolError(f"--output 指向的不是文件夹：{out_dir}")
    check_source_readonly(out_dir, source)
    out_dir.mkdir(parents=True, exist_ok=True)

    prefix, shots = spec["prefix"], spec["shots"]
    single_mode = source.is_file()
    print("=" * 64)
    print(f"雪灯街坊剧情视频打包 · 影片 {key}《{spec['title']}》")
    print(f"约定：{shots} 镜（{prefix}01–{prefix}{shots:02d}.mp4），"
          f"每镜约 {spec['shot']:.0f} 秒，整段约 {spec['total']:.0f} 秒（{DOC_PATH}）")
    print("=" * 64)
    if single_mode:
        print(f"模式：单片成片 {source.name}")
        clip = probe_clip(ffprobe, source, source.name)
        clips = [clip]
        notes: list[str] = []
    else:
        print(f"模式：片段目录 {source}")
        clips, notes = collect_clips(ffprobe, source, spec)
    for line in notes:
        print(f"注意：{line}")

    for i, clip in enumerate(clips, 1):
        print_clip_line(i, len(clips), clip)
        ok, hard, soft = decode_check(ffmpeg, clip.path)
        if not ok:
            first = hard[0] if hard else "解码器中途退出"
            raise ToolError(f"{clip.canonical}：无法完整解码，素材可能损坏（{first}）。\n"
                            "请重新导出这一镜后再来拼接。")
        for line in soft:
            print(f"注意：{clip.canonical} 解码提示：{line}")
        if single_mode:
            break
        if abs(clip.duration - spec["shot"]) > 2.5:
            print(f"注意：{clip.canonical} 时长 {clip.duration:.2f} 秒，"
                  f"与约定单镜约 {spec['shot']:.0f} 秒差别较大，请确认没切错段。")

    expected_total = sum(c.seg_dur for c in clips)
    has_audio = any(c.has_audio for c in clips)
    if single_mode:
        print(f"素材检查完成：单片 {clips[0].duration:.2f} 秒，可完整解码。")
    else:
        print(f"素材检查完成：{len(clips)}/{shots} 镜齐全，全部可完整解码；"
              f"合计约 {expected_total:.2f} 秒（约定参考约 {spec['total']:.0f} 秒）。")
    if has_audio:
        print("音频策略：有分镜带声音 → 输出统一带一条 Vorbis 音轨，"
              "无声分镜自动补静音，各段音画时长对齐，时间轴连续不错位。")
    else:
        print("音频策略：素材全部无声 → 成片不带音轨（无声兼容）。")

    report = export_movie(ffmpeg, ffprobe, out_dir, clips, key, expected_total,
                          verbose=args.verbose)
    print("可以把这段 ogv 交给主程序，按时间轴接入剧情播放。")
    return 0


def main(argv=None) -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            try:
                stream.reconfigure(encoding="utf-8", errors="replace")
            except (ValueError, OSError):
                pass
    parser = argparse.ArgumentParser(
        prog="snow_movies.py",
        description="把自制剧情短片（片段目录或单个成片）打包成 Godot 可播的 A.ogv / B.ogv。",
        epilog=(
            "示例：\n"
            "  python -X utf8 tools/snow_movies.py A D:\\素材\\A镜 --output D:\\成片\n"
            "  python -X utf8 tools/snow_movies.py B D:\\素材\\B镜 --output D:\\成片\n"
            "  python -X utf8 tools/snow_movies.py A D:\\成片\\整段A.mp4 --output D:\\成片\n"
            f"素材约定见 {DOC_PATH}。素材目录保持只读，中间文件放在输出目录的独立临时文件夹里，不联网。"
        ),
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("movie", help="影片代号：A（10 镜）或 B（9 镜）")
    parser.add_argument("source", help="片段目录（A01.mp4…等约定命名）或单个成片文件")
    parser.add_argument("--output", required=True,
                        help="输出目录（必须显式给出），内生成 A.ogv 或 B.ogv，已有则拒绝覆盖")
    parser.add_argument("--ffmpeg", default=None, help="ffmpeg 可执行文件路径（默认从 PATH 找）")
    parser.add_argument("--ffprobe", default=None, help="ffprobe 可执行文件路径（默认从 PATH 找）")
    parser.add_argument("--verbose", action="store_true", help="打印调用的 ffmpeg 命令")
    args = parser.parse_args(argv)
    try:
        return real_main(args)
    except ToolError as exc:
        print(f"错误：{exc}", file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        print("错误：已手动中断，未生成完整输出。", file=sys.stderr)
        return 130


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

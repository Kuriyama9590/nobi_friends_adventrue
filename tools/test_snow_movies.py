# -*- coding: utf-8 -*-
"""tools/snow_movies.py 的本地自测。

运行方式：
    python -X utf8 tools/test_snow_movies.py

自测只用临时目录（含中文和空格路径），用 ffmpeg 现场生成色块与静音测试源，
不写仓库文件、不碰素材目录、不联网、不弹窗口、不出声。
"""

from __future__ import annotations

import json
import random
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import snow_movies  # noqa: E402

FFMPEG = shutil.which("ffmpeg")
FFPROBE = shutil.which("ffprobe")
HAVE_FFMPEG = bool(FFMPEG and FFPROBE)
try:
    from PIL import Image
    HAVE_PIL = True
except ImportError:
    HAVE_PIL = False

TOOL = Path(__file__).resolve().parent / "snow_movies.py"
# 十镜的时长都取 30fps 的整数帧（0.5, 0.6, … 1.4 秒），方便精确断言。
DURATIONS = [0.4 + 0.1 * i for i in range(1, 11)]
TOTAL_A = sum(DURATIONS)  # 9.5 秒
SILENCE_AT = sum(DURATIONS[:5])  # 3.5 秒起是无声分镜
COLORS = ["0xAA3333", "0x33AA44", "0x3366CC", "0x22CCCC", "0xCC44CC",
          "0xCCCC22", "0x995522", "0x555555", "0x33AA88", "0xCC9933"]


def run_tool(source, output, movie="A", extra=None, timeout=420):
    cmd = [sys.executable, "-X", "utf8", str(TOOL), movie, str(source),
           "--output", str(output)] + (extra or [])
    return subprocess.run(cmd, capture_output=True, text=True,
                          encoding="utf-8", errors="replace", timeout=timeout)


def make_clip(path, dur, color="0x445566", *, with_audio=True, rate=25, size=(640, 360), freq=440):
    """生成一段测试用色块素材（可选 440Hz 正弦音轨），模拟用户自制片段。"""
    w, h = size
    cmd = [FFMPEG, "-nostdin", "-v", "error", "-y",
           "-f", "lavfi", "-i", f"color=c={color}:size={w}x{h}:rate={rate}:duration={dur}"]
    if with_audio:
        cmd += ["-f", "lavfi", "-i", f"sine=frequency={freq}:duration={dur}"]
    cmd += ["-map", "0:v:0"]
    if with_audio:
        cmd += ["-map", "1:a:0", "-c:a", "aac", "-b:a", "96k"]
    cmd += ["-c:v", "mpeg4", "-q:v", "6", str(path)]
    subprocess.run(cmd, check=True, capture_output=True)


def probe(path):
    out = subprocess.run([FFPROBE, "-v", "error", "-print_format", "json",
                          "-show_format", "-show_streams", str(path)],
                         capture_output=True, text=True, encoding="utf-8", errors="replace",
                         check=True)
    return json.loads(out.stdout)


def decode_result(path):
    proc = subprocess.run([FFMPEG, "-nostdin", "-hide_banner", "-v", "error", "-y",
                           "-i", str(path), "-map", "0", "-f", "null", "-"],
                          capture_output=True, text=True, encoding="utf-8", errors="replace")
    return proc.returncode, proc.stderr.strip()


def extract_pixel(video, t, x, y):
    with tempfile.TemporaryDirectory(prefix="snow-movies-frame-") as tmp:
        png = Path(tmp) / "frame.png"
        subprocess.run([FFMPEG, "-nostdin", "-v", "error", "-y", "-ss", f"{t:.3f}",
                        "-i", str(video), "-frames:v", "1", "-update", "1", str(png)],
                       check=True, capture_output=True)
        img = Image.open(png).convert("RGB")
        return img.getpixel((x, y))


def close_color(pixel, hex_color, tol=20):
    want = tuple(int(hex_color[i:i + 2], 16) for i in (2, 4, 6)) if hex_color.startswith("0x") \
        else tuple(int(hex_color[i:i + 2], 16) for i in (0, 2, 4))
    return all(abs(a - b) <= tol for a, b in zip(pixel, want))


class SnowMoviesTests(unittest.TestCase):
    maxDiff = None

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="snow-movies-test-")
        # 工作区特意带中文和空格，覆盖空格/中文路径的场景。
        self.root = Path(self._tmp.name) / "雪夜 素材 工作区"
        self.root.mkdir(parents=True)
        self.clips_a = self.root / "A镜 素材"
        self.clips_a.mkdir()
        self.out = self.root / "成片 输出"

    def tearDown(self):
        self._tmp.cleanup()

    # ---------- 素材构建 ----------

    def build_a_clips(self, *, silent_from=6, keep=None, clip_dir=None):
        """建满 A01–A10：1–5 带正弦音轨，其余静音；可用 keep 只建部分镜。"""
        clip_dir = clip_dir or self.clips_a
        clip_dir.mkdir(parents=True, exist_ok=True)
        made = []
        for i, dur in enumerate(DURATIONS, 1):
            if keep is not None and i not in keep:
                continue
            path = clip_dir / f"A{i:02d}.mp4"
            make_clip(path, dur, COLORS[i - 1], with_audio=(i < silent_from),
                      rate=(24 if i == 7 else 25),
                      size=((320, 240) if i == 4 else (640, 360)))
            made.append(path)
        return made

    def snapshot(self, folder):
        return sorted((p.name, p.stat().st_size) for p in folder.iterdir())

    # ---------- 主流程 ----------

    @unittest.skipUnless(HAVE_FFMPEG, "需要本机 ffmpeg/ffprobe")
    def test_a_full_export_order_audio_and_letterbox(self):
        self.build_a_clips()  # 1–5 有声，6–10 静音，镜 4 是 4:3，镜 7 是 24fps
        before = self.snapshot(self.clips_a)
        proc = run_tool(self.clips_a, self.out, movie="A")
        self.assertEqual(proc.returncode, 0, msg=proc.stdout + proc.stderr)
        final = self.out / "A.ogv"
        self.assertTrue(final.exists())
        self.assertEqual(sorted(p.name for p in self.out.iterdir()), ["A.ogv"])
        self.assertIn("10/10 镜齐全", proc.stdout)
        self.assertIn("自动补静音", proc.stdout)

        # 素材目录保持只读：文件名和大小都没变。
        self.assertEqual(self.snapshot(self.clips_a), before)

        info = probe(final)
        streams = info["streams"]
        self.assertEqual(len(streams), 2)
        video, audio = streams[0], streams[1]
        self.assertEqual(video["codec_name"], "theora")
        self.assertEqual((video["width"], video["height"]), (1280, 720))
        self.assertAlmostEqual(float(video["avg_frame_rate"].split("/")[0])
                               / max(1, int(video["avg_frame_rate"].split("/")[1])), 30.0, delta=0.01)
        self.assertEqual(audio["codec_name"], "vorbis")
        self.assertEqual(int(audio["sample_rate"]), 44100)
        self.assertEqual(int(audio["channels"]), 2)
        total = float(info["format"]["duration"])
        self.assertAlmostEqual(total, TOTAL_A, delta=0.3)
        rc, err = decode_result(final)
        self.assertEqual(rc, 0, msg=err)
        self.assertEqual(err, "", msg=err)

        # 音轨不错位：前五镜连续正弦，静音应恰好从第五镜结尾（3.5 秒）开始。
        det = subprocess.run([FFMPEG, "-nostdin", "-hide_banner", "-i", str(final),
                              "-af", "silencedetect=noise=-45dB:d=0.2", "-f", "null", "-"],
                             capture_output=True, text=True, encoding="utf-8", errors="replace")
        starts = [float(m) for m in re.findall(r"silence_start:\s*([\d.]+)", det.stderr)]
        self.assertTrue(starts, msg="成片里找不到静音段，静音补轨可能失效")
        self.assertAlmostEqual(starts[0], SILENCE_AT, delta=0.45)

        # 顺序与加边：每个镜中点取中心像素应等于该镜色块；4:3 的镜 4 四角应为黑边。
        if HAVE_PIL:
            cum = 0.0
            for i, dur in enumerate(DURATIONS, 1):
                t = cum + dur / 2
                center = extract_pixel(final, t, 640, 360)
                self.assertTrue(close_color(center, COLORS[i - 1]),
                                msg=f"镜 {i} 中点 t={t:.2f}s 颜色 {center} ≠ {COLORS[i - 1]}（顺序可能乱了）")
                if i == 4:
                    corner = extract_pixel(final, t, 2, 2)
                    self.assertTrue(all(c < 40 for c in corner),
                                    msg=f"4:3 素材未加黑边，t={t:.2f}s 角落 {corner}")
                cum += dur

    @unittest.skipUnless(HAVE_FFMPEG, "需要本机 ffmpeg/ffprobe")
    def test_b_silent_source_exports_without_audio_stream(self):
        clips_b = self.root / "B镜 素材"
        clips_b.mkdir()
        for i in range(1, 10):
            make_clip(clips_b / f"B{i:02d}.mp4", 0.4 + 0.1 * i, COLORS[i - 1], with_audio=False)
        proc = run_tool(clips_b, self.out, movie="B")
        self.assertEqual(proc.returncode, 0, msg=proc.stdout + proc.stderr)
        final = self.out / "B.ogv"
        self.assertTrue(final.exists())
        info = probe(final)
        self.assertEqual(len(info["streams"]), 1)
        video = info["streams"][0]
        self.assertEqual(video["codec_name"], "theora")
        self.assertEqual((video["width"], video["height"]), (1280, 720))
        self.assertAlmostEqual(float(info["format"]["duration"]), 8.1, delta=0.4)
        self.assertIn("成片不带音轨", proc.stdout)
        rc, err = decode_result(final)
        self.assertEqual((rc, err), (0, ""))

    @unittest.skipUnless(HAVE_FFMPEG, "需要本机 ffmpeg/ffprobe")
    def test_single_movie_mode_keeps_audio_and_duration(self):
        single = self.root / "整段 A 成片.mp4"
        make_clip(single, 2.0, "0x3344CC", with_audio=True, size=(480, 320))
        self.out.mkdir(parents=True, exist_ok=True)
        previous = self.out / "A.ogv.part"
        previous.write_bytes(b"unrelated")
        proc = run_tool(single, self.out, movie="A")
        self.assertEqual(previous.read_bytes(), b"unrelated")
        self.assertEqual(proc.returncode, 0, msg=proc.stdout + proc.stderr)
        final = self.out / "A.ogv"
        self.assertTrue(final.exists())
        info = probe(final)
        kinds = sorted(s["codec_type"] for s in info["streams"])
        self.assertEqual(kinds, ["audio", "video"])
        video = next(s for s in info["streams"] if s["codec_type"] == "video")
        audio = next(s for s in info["streams"] if s["codec_type"] == "audio")
        self.assertEqual(video["codec_name"], "theora")
        self.assertEqual(audio["codec_name"], "vorbis")
        self.assertAlmostEqual(float(info["format"]["duration"]), 2.0, delta=0.25)
        rc, err = decode_result(final)
        self.assertEqual((rc, err), (0, ""))

        # 单片且无声 → 不带音轨。
        single2 = self.root / "无声 成片.mp4"
        make_clip(single2, 1.0, "0x3344CC", with_audio=False)
        proc = run_tool(single2, self.out, movie="B")
        self.assertEqual(proc.returncode, 0, msg=proc.stdout + proc.stderr)
        info = probe(self.out / "B.ogv")
        self.assertEqual([s["codec_type"] for s in info["streams"]], ["video"])

    # ---------- 失败场景 ----------

    @unittest.skipUnless(HAVE_FFMPEG, "需要本机 ffmpeg/ffprobe")
    def test_missing_shot_fails_and_writes_nothing(self):
        self.build_a_clips(keep={1, 2, 4, 5, 6, 7, 8, 9, 10})  # 缺 A03
        self.out.mkdir(parents=True)
        proc = run_tool(self.clips_a, self.out, movie="A")
        self.assertNotEqual(proc.returncode, 0)
        self.assertIn("A03", proc.stderr)
        self.assertIn("缺少分镜素材", proc.stderr)
        self.assertEqual(list(self.out.iterdir()), [], msg="失败时不应留下任何输出文件")

    @unittest.skipUnless(HAVE_FFMPEG, "需要本机 ffmpeg/ffprobe")
    def test_corrupt_clip_is_detected_before_export(self):
        made = self.build_a_clips(keep={1, 2, 3, 4, 6, 7, 8, 9, 10})
        target = self.clips_a / "A05.mp4"
        # 先补出 A05，再把它的中段字节写坏（moov 还在，能探测但解不动）。
        make_clip(target, DURATIONS[4], COLORS[4], with_audio=False)
        data = bytearray(target.read_bytes())
        bad = random.Random(7).randbytes(16384)
        data[len(data) // 3:len(data) // 3 + len(bad)] = bad
        target.write_bytes(bytes(data))
        proc = run_tool(self.clips_a, self.out, movie="A")
        self.assertNotEqual(proc.returncode, 0, msg=proc.stdout)
        self.assertIn("A05", proc.stderr)
        self.assertNotIn("镜齐全，全部可完整解码", proc.stdout)
        self.assertFalse((self.out / "A.ogv").exists())
        self.assertEqual(len(made), 9)

    @unittest.skipUnless(HAVE_FFMPEG, "需要本机 ffmpeg/ffprobe")
    def test_refuses_to_overwrite_existing_output(self):
        self.build_a_clips(keep={1, 2})
        self.out.mkdir(parents=True)
        existing = self.out / "A.ogv"
        existing.write_bytes(b"OLD-OUTPUT-DO-NOT-TOUCH")
        proc = run_tool(self.clips_a, self.out, movie="A")
        self.assertNotEqual(proc.returncode, 0)
        self.assertIn("拒绝覆盖", proc.stderr)
        self.assertEqual(existing.read_bytes(), b"OLD-OUTPUT-DO-NOT-TOUCH")

    @unittest.skipUnless(HAVE_FFMPEG, "需要本机 ffmpeg/ffprobe")
    def test_output_option_is_required(self):
        self.build_a_clips(keep={1})
        cmd = [sys.executable, "-X", "utf8", str(TOOL), "A", str(self.clips_a)]
        proc = subprocess.run(cmd, capture_output=True, text=True,
                              encoding="utf-8", errors="replace")
        self.assertNotEqual(proc.returncode, 0)
        self.assertIn("--output", proc.stderr)

    @unittest.skipUnless(HAVE_FFMPEG, "需要本机 ffmpeg/ffprobe")
    def test_output_dir_must_differ_from_source_dir(self):
        self.build_a_clips(keep={1, 2})
        proc = run_tool(self.clips_a, self.clips_a, movie="A")
        self.assertNotEqual(proc.returncode, 0)
        self.assertIn("素材目录", proc.stderr)
        # 素材目录里不应多出任何东西。
        self.assertEqual(len(list(self.clips_a.iterdir())), 2)

    def test_unknown_movie_letter_rejected(self):
        proc = run_tool(self.clips_a, self.out, movie="C")
        self.assertNotEqual(proc.returncode, 0)
        self.assertIn("A 或 B", proc.stderr)

    # ---------- 纯单元逻辑 ----------

    def test_parse_ratio(self):
        self.assertEqual(snow_movies.parse_ratio("30/1"), 30.0)
        self.assertIsNone(snow_movies.parse_ratio("0/0"))
        self.assertEqual(snow_movies.parse_ratio("0.5"), 0.5)
        self.assertIsNone(snow_movies.parse_ratio(None))
        self.assertIsNone(snow_movies.parse_ratio("abc"))

    def test_segment_cmd_audio_strategy(self):
        clip_audio = snow_movies.ClipInfo(
            num=1, path=Path("a.mp4"), canonical="A01.mp4", width=1920, height=1080,
            duration=8.0, fps=24.0, has_audio=True, sample_rate=48000, channels=2,
            n_frames=240, seg_dur=8.0)
        clip_silent = snow_movies.ClipInfo(
            num=2, path=Path("b.mp4"), canonical="A02.mp4", width=1920, height=1080,
            duration=8.0, fps=24.0, has_audio=False, sample_rate=None, channels=None,
            n_frames=240, seg_dur=8.0)
        ff = "ffmpeg"
        # 有声分镜：近无损中间件，音轨补齐并按帧数封口。
        cmd = snow_movies.build_segment_cmd(ff, clip_audio, Path("seg.mkv"), True)
        joined = " ".join(cmd)
        self.assertIn("libx264", joined)
        self.assertIn("pcm_s16le", joined)
        self.assertNotIn("libtheora", joined)
        self.assertIn("apad", joined)
        self.assertIn("-t", joined)
        # 无声分镜 + 影片带声音：补静音轨。
        cmd = snow_movies.build_segment_cmd(ff, clip_silent, Path("seg.mkv"), True)
        self.assertIn("anullsrc=channel_layout=stereo:sample_rate=44100", " ".join(cmd))
        # 整部无声：不带音轨，也不封口时长。
        cmd = snow_movies.build_segment_cmd(ff, clip_silent, Path("seg.mkv"), False)
        joined = " ".join(cmd)
        self.assertNotIn("anullsrc", joined)
        self.assertNotIn("pcm_s16le", joined)
        self.assertNotIn("-t", joined)
        self.assertIn("libx264", joined)
        # 归一化滤镜：等比缩放 + 加边 + 30fps；输出容器是 matroska。
        self.assertEqual(cmd[cmd.index("-f") + 1], "matroska")
        vf = cmd[cmd.index("-vf") + 1]
        self.assertIn("force_original_aspect_ratio=decrease", vf)
        self.assertIn("pad=1280:720", vf)
        self.assertIn("fps=30", vf)

    @unittest.skipUnless(HAVE_FFMPEG, "需要本机 ffmpeg/ffprobe")
    def test_collect_clips_order_notes_and_duplicates(self):
        spec = snow_movies.MOVIE_SPECS["A"]
        folder = self.root / "乱序 镜头"
        folder.mkdir()
        # 打乱创建顺序，混用 1–3 位镜号和大小写，扫描结果必须按镜号排好。
        for name in ["A10.mp4", "a2.mp4", "A05.mp4", "A01.mp4", "A3.mp4",
                     "A04.mp4", "A06.mp4", "A07.mp4", "A08.mp4", "A09.mp4"]:
            make_clip(folder / name, 0.4, with_audio=False, size=(320, 180))
        (folder / "A11.mp4").write_bytes(b"")  # 超出镜号 → 提示忽略
        (folder / "A04.mov").write_bytes(b"")  # 扩展名不符 → 提示忽略
        (folder / "背景图.png").write_bytes(b"")  # 无关文件 → 计数
        clips, notes = snow_movies.collect_clips(FFPROBE, folder, spec)
        self.assertEqual([c.num for c in clips], list(range(1, 11)))
        self.assertEqual([c.canonical for c in clips],
                         [f"A{i:02d}.mp4" for i in range(1, 11)])
        joined = "\n".join(notes)
        self.assertIn("A11.mp4：镜号超出", joined)
        self.assertIn("A04.mov：约定只收 .mp4", joined)
        self.assertIn("背景图.png", joined)

        # 同一镜号两个文件（A06.mp4 与 A6.mp4）→ 明确报错而不是随便挑一个。
        make_clip(folder / "A6.mp4", 0.4, with_audio=False, size=(320, 180))
        with self.assertRaises(snow_movies.ToolError) as ctx:
            snow_movies.collect_clips(FFPROBE, folder, spec)
        self.assertIn("A06", str(ctx.exception))

        # 缺镜 → 报出缺的是哪几镜。
        sparse = self.root / "缺镜 检查"
        sparse.mkdir()
        make_clip(sparse / "A01.mp4", 0.4, with_audio=False, size=(320, 180))
        with self.assertRaises(snow_movies.ToolError) as ctx:
            snow_movies.collect_clips(FFPROBE, sparse, spec)
        self.assertIn("A03", str(ctx.exception))
        self.assertIn("缺少分镜素材", str(ctx.exception))


if __name__ == "__main__":
    unittest.main(verbosity=2)

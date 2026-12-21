"""圣诞小屋《今晚，挤一挤》主曲：雪夜水晶球华尔兹（Snowglobe Waltz）完整扩写脚本。

基于用户最认可的「动机 C（Motif-C-SnowglobeWaltz）」扩写为完整 33 小节作品：
- Bb 大调，3/4 拍，96 BPM（1 拍 = 0.625s，1 小节 = 1.875s），总时长 63.00 秒（含自然余韵）。
- 结构极度流畅统一（A → A' → B → A''），全程延续黄金下行低音与优雅附点呼吸感，绝无生硬转折：
  - Bar  0– 7 (0:00–0:15): A  原动机完整呈现（半终止于 F7，轻柔延续）
  - Bar  8–15 (0:15–0:30): A' 主题再现并圆满落回主音 Bb
  - Bar 16–23 (0:30–0:45): B  对称舒展的童话中段（6. 5 4 | 5— 3 | 4. 3 2 | 3— 1 …）
  - Bar 24–32 (0:45–1:03): A'' 完整 9 小节主题回归，稳稳落回水晶球中央的 Bb 余韵

输出文件（同目录）：
- Snowglobe-Waltz-Lead.wav     （48 kHz 单声道纯净单旋律底稿，供上传 Flow Music / Lyria 4）
- Snowglobe-Waltz-Preview.wav  （48 kHz 立体声温暖毛毡钢琴 + 钢片琴试听版）
- Snowglobe-Waltz-Sketch.mid   （Type-1 多轨 MIDI）
"""

from __future__ import annotations

import pathlib
import sys
from typing import List, Sequence, Tuple

import numpy as np

THIS_DIR = pathlib.Path(__file__).resolve().parent
MOTIFS_DIR = THIS_DIR / "motifs"
if str(MOTIFS_DIR) not in sys.path:
    sys.path.insert(0, str(MOTIFS_DIR))

from build_christmas_refs import _render_lead_tone, _write_wav_mono
from build_motifs import (
    RATE,
    NoteEv,
    _celesta_note,
    _felt_piano_note,
    _warm_room_stereo,
    _write_midi,
    _write_wav_stereo,
    n2m,
)


def build_snowglobe_full() -> Tuple[List[NoteEv], List[NoteEv], float, float]:
    bpm = 96.0
    total_bars = 33
    total_beats = total_bars * 3.0  # 99 拍 = 61.875 秒（加余韵共 63.00 秒）
    mel: List[NoteEv] = []
    acc: List[NoteEv] = []

    def add_m(bar_off: int, items: Sequence[Tuple[float, float, str, float]]) -> None:
        base = bar_off * 3.0
        for b, d, nm, v in items:
            mel.append(NoteEv(base + b, d, n2m(nm), v))

    def add_waltz_bar(bar: int, bass_n: str, mid: Sequence[str], vel: float = 0.42) -> None:
        base = bar * 3.0
        acc.append(NoteEv(base + 0.0, 1.85, n2m(bass_n), vel))
        for nm in mid:
            acc.append(NoteEv(base + 1.0, 0.88, n2m(nm), vel * 0.62))
            acc.append(NoteEv(base + 2.0, 0.78, n2m(nm), vel * 0.54))

    # 原动机 C 前 6 小节（Bar +0..+5），严格逐音一致
    motif_c_head: List[Tuple[float, float, str, float]] = [
        # +0 (Bb): 5. 4 3
        (0.0, 1.5, "F5", 0.86), (1.5, 0.5, "Eb5", 0.80), (2.0, 1.0, "D5", 0.84),
        # +1 (F/A): 2— 1
        (3.0, 2.0, "C5", 0.84), (5.0, 1.0, "Bb4", 0.78),
        # +2 (Gm7): 3. 2 1
        (6.0, 1.5, "D5", 0.84), (7.5, 0.5, "C5", 0.78), (8.0, 1.0, "Bb4", 0.82),
        # +3 (Dm7): 7̣— 5̣
        (9.0, 2.0, "A4", 0.82), (11.0, 1.0, "F4", 0.76),
        # +4 (Eb): 6̣. 7̣ 1
        (12.0, 1.5, "G4", 0.80), (13.5, 0.5, "A4", 0.78), (14.0, 1.0, "Bb4", 0.84),
        # +5 (Bb/D): 3— 1
        (15.0, 2.0, "D5", 0.86), (17.0, 1.0, "Bb4", 0.80),
    ]
    # 半终止收尾（Bar +6..+7，停在 F7 轻柔牵引）
    tail_half: List[Tuple[float, float, str, float]] = [
        # +6 (Cm7): 2. 3 4
        (18.0, 1.5, "C5", 0.84), (19.5, 0.5, "D5", 0.82), (20.0, 1.0, "Eb5", 0.88),
        # +7 (F7): 3 2—
        (21.0, 1.0, "D5", 0.84), (22.0, 2.0, "C5", 0.82),
    ]
    # 完满终止收尾（Bar +6..+7，落回主音 Bb）
    tail_full: List[Tuple[float, float, str, float]] = [
        # +6 (Cm7 -> F7): 4 3 2（丝滑下行落主音）
        (18.0, 1.0, "Eb5", 0.88), (19.0, 1.0, "D5", 0.84), (20.0, 1.0, "C5", 0.82),
        # +7 (Bb): 1——
        (21.0, 2.8, "Bb4", 0.88),
    ]

    def add_head_waltz(start_bar: int, vel: float = 0.42) -> None:
        add_waltz_bar(start_bar + 0, "Bb2", ("F3", "D4"), vel)
        add_waltz_bar(start_bar + 1, "A2",  ("F3", "C4"), vel)
        add_waltz_bar(start_bar + 2, "G2",  ("D3", "Bb3"), vel)
        add_waltz_bar(start_bar + 3, "F2",  ("D3", "A3"), vel)
        add_waltz_bar(start_bar + 4, "Eb2", ("Bb2", "G3"), vel)
        add_waltz_bar(start_bar + 5, "D2",  ("Bb2", "F3"), vel)

    # ── A 段（Bar 0-7, 0:00-0:15.0）：原动机轻柔开场 ──
    add_m(0, motif_c_head + tail_half)
    add_head_waltz(0, vel=0.39)
    add_waltz_bar(6, "C2", ("G2", "Eb3"), 0.39)
    add_waltz_bar(7, "F2", ("C3", "A3"), 0.39)

    # ── A' 段（Bar 8-15, 0:15.0-0:30.0）：主题再现并稳稳落回主音 ──
    add_m(8, motif_c_head + tail_full)
    add_head_waltz(8, vel=0.43)
    # Bar 14: Cm7 (beat 0) -> F7 (beat 1..2)
    b14 = 14 * 3.0
    acc.append(NoteEv(b14 + 0.0, 1.1, n2m("C2"), 0.43))
    acc.append(NoteEv(b14 + 0.0, 1.0, n2m("Eb3"), 0.25))
    acc.append(NoteEv(b14 + 1.0, 1.8, n2m("F2"), 0.42))
    acc.append(NoteEv(b14 + 1.0, 0.9, n2m("C3"), 0.26))
    acc.append(NoteEv(b14 + 2.0, 0.8, n2m("A3"), 0.25))
    add_waltz_bar(15, "Bb2", ("F3", "D4"), 0.42)

    # ── B 段（Bar 16-23, 0:30.0-0:45.0）：对称甜美的童话中段 ──
    # 6. 5 4 | 5— 3 | 4. 3 2 | 3— 1 | 6̣. 7̣ 1 | 3. 4 5 | 4. 3 2 | 3 2—
    bridge_b: List[Tuple[float, float, str, float]] = [
        (0.0,  1.5, "G5",  0.88), (1.5,  0.5, "F5",  0.82), (2.0,  1.0, "Eb5", 0.84),
        (3.0,  2.0, "F5",  0.86), (5.0,  1.0, "D5",  0.80),
        (6.0,  1.5, "Eb5", 0.86), (7.5,  0.5, "D5",  0.80), (8.0,  1.0, "C5",  0.82),
        (9.0,  2.0, "D5",  0.84), (11.0, 1.0, "Bb4", 0.78),
        (12.0, 1.5, "G4",  0.80), (13.5, 0.5, "A4",  0.78), (14.0, 1.0, "Bb4", 0.84),
        (15.0, 1.5, "D5",  0.86), (16.5, 0.5, "Eb5", 0.84), (17.0, 1.0, "F5",  0.88),
        (18.0, 1.5, "Eb5", 0.86), (19.5, 0.5, "D5",  0.82), (20.0, 1.0, "C5",  0.82),
        (21.0, 1.0, "D5",  0.84), (22.0, 2.0, "C5",  0.82),
    ]
    add_m(16, bridge_b)
    add_waltz_bar(16, "Eb2", ("Bb2", "G3"), 0.44)
    add_waltz_bar(17, "D2",  ("Bb2", "F3"), 0.44)
    add_waltz_bar(18, "C2",  ("G2",  "Eb3"), 0.43)
    add_waltz_bar(19, "G2",  ("D3",  "Bb3"), 0.42)
    add_waltz_bar(20, "Eb2", ("Bb2", "G3"), 0.42)
    add_waltz_bar(21, "D2",  ("Bb2", "F3"), 0.44)
    add_waltz_bar(22, "C2",  ("G2",  "Eb3"), 0.43)
    add_waltz_bar(23, "F2",  ("C3",  "A3"), 0.43)

    # ── A'' 段（Bar 24-32, 0:45.0-1:01.9）：完整 9 小节主题温柔回归收尾 ──
    add_m(24, motif_c_head + tail_half + [(24.0, 3.0, "Bb4", 0.86)])
    add_head_waltz(24, vel=0.41)
    add_waltz_bar(30, "C2", ("G2", "Eb3"), 0.39)
    add_waltz_bar(31, "F2", ("C3", "A3"), 0.37)
    # Bar 32: 水晶球轻琶收尾 Bb
    for idx, nm in enumerate(("Bb2", "F3", "Bb3", "D4", "F4")):
        acc.append(NoteEv(32 * 3.0 + idx * 0.25, 3.0, n2m(nm), 0.38 if idx == 0 else 0.26))

    return mel, acc, bpm, total_beats


def main() -> None:
    mel, acc, bpm, total_beats = build_snowglobe_full()
    beat_s = 60.0 / bpm
    dur_s = 63.00  # 99 拍 = 61.875s + 1.125s 完整余韵 = 整整 63.00 秒
    n = int(round(dur_s * RATE))

    lead = np.zeros(n, dtype=np.float64)
    L = np.zeros(n, dtype=np.float64)
    R = np.zeros(n, dtype=np.float64)

    for ev in mel:
        st = int(round(ev.beat * beat_s * RATE))
        if st >= n:
            continue
        dur = ev.dur * beat_s
        # 纯净单旋律底稿（供 Lyria 4 严格抓音高）
        lseg = _render_lead_tone(ev.midi, dur, ev.vel)
        led = min(n, st + lseg.size)
        lead[st:led] += lseg[: led - st]

        # 温暖立体声 Preview（毛毡钢琴 + 柔和钢片琴微光）
        pseg = _felt_piano_note(ev.midi, dur, ev.vel, brightness=1.05)
        ped = min(n, st + pseg.size)
        L[st:ped] += pseg[: ped - st] * 0.56
        R[st:ped] += pseg[: ped - st] * 0.64

        cseg = _celesta_note(ev.midi + 12, dur * 0.82, ev.vel * 0.25)
        ced = min(n, st + cseg.size)
        L[st:ced] += cseg[: ced - st] * 0.52
        R[st:ced] += cseg[: ced - st] * 0.44

    for ev in acc:
        st = int(round(ev.beat * beat_s * RATE))
        if st >= n:
            continue
        pseg = _felt_piano_note(ev.midi, ev.dur * beat_s, ev.vel, brightness=0.72)
        ped = min(n, st + pseg.size)
        L[st:ped] += pseg[: ped - st] * 0.62
        R[st:ped] += pseg[: ped - st] * 0.52

    L, R = _warm_room_stereo(L, R, wet=0.22)

    fade = min(int(0.45 * RATE), n)
    ramp = np.linspace(1.0, 0.0, fade)
    lead[-fade:] *= ramp
    L[-fade:] *= ramp
    R[-fade:] *= ramp

    _write_wav_mono(THIS_DIR / "Snowglobe-Waltz-Lead.wav", lead, peak=0.82)
    _write_wav_stereo(THIS_DIR / "Snowglobe-Waltz-Preview.wav", L, R, peak=0.80)
    _write_midi(
        THIS_DIR / "Snowglobe-Waltz-Sketch.mid",
        bpm, 3, 4, mel, acc,
        "Snowglobe Waltz - Full Arrangement (Bb major)",
    )
    print(f"[OK] Snowglobe-Waltz Full: {dur_s:.2f}s | {bpm:.0f} BPM | Bb major 3/4 | {len(mel)} melody notes")


if __name__ == "__main__":
    main()

"""圣诞小屋《今晚，挤一挤》日常活泼主曲：热可可散步（Cocoa Stroll）完整扩写脚本。

基于用户确认通过的「动机 D2（Motif-D2-CocoaStroll）」扩写为完整 32 小节轻快日常 BGM：
- C 大调，4/4 拍，112 BPM（1 拍 = 0.5357s，1 小节 = 2.1429s），总时长 70.00 秒（含自然余韵）。
- 结构干净丝滑（A → A' → B → A''），全程延续 D2 的阳光轻爵士小品手感，绝无生硬转折或撞音：
  - Bar  0– 7 (0:00–0:17.1): A   完整呈现 Motif-D2（轻快开场）
  - Bar  8–15 (0:17.1–0:34.3): A'  主题原样再现（稳稳巩固记忆点，伴奏略微升温）
  - Bar 16–23 (0:34.3–0:51.4): B   阳光舒展中段（Fmaj7 → G6 → Em7 → Am7 → Dm7 → G7 → Cmaj7 → Dm7/G7）
  - Bar 24–31 (0:51.4–1:10.0): A'' 完整回归 Motif-D2，落在温暖轻快的 Cmaj9 余韵

输出文件（同目录）：
- Cocoa-Stroll-Lead.wav     （48 kHz 单声道纯净单旋律底稿，供上传 Flow Music / Lyria 4）
- Cocoa-Stroll-Preview.wav  （48 kHz 立体声温暖毛毡钢琴 + 钢片琴试听版）
- Cocoa-Stroll-Sketch.mid   （Type-1 多轨 MIDI）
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


def build_cocoa_full() -> Tuple[List[NoteEv], List[NoteEv], float, float]:
    bpm = 112.0
    total_bars = 32
    total_beats = total_bars * 4.0  # 128 拍 ≈ 68.57 秒（加余韵整整 70.00 秒）
    mel: List[NoteEv] = []
    acc: List[NoteEv] = []

    def add_m(bar_off: int, items: Sequence[Tuple[float, float, str, float]]) -> None:
        base = bar_off * 4.0
        for b, d, nm, v in items:
            mel.append(NoteEv(base + b, d, n2m(nm), v))

    def add_bounce_bar(bar: int, b1: str, b3: str, chd: Sequence[str], vel: float = 0.42) -> None:
        base = bar * 4.0
        acc.append(NoteEv(base + 0.0, 0.85, n2m(b1), vel))
        for nm in chd:
            acc.append(NoteEv(base + 1.0, 0.65, n2m(nm), vel * 0.57))
        acc.append(NoteEv(base + 2.0, 0.85, n2m(b3), vel * 0.86))
        for nm in chd:
            acc.append(NoteEv(base + 3.0, 0.65, n2m(nm), vel * 0.55))

    def add_split_bar(bar: int, b1: str, chd1: Sequence[str], b3: str, chd2: Sequence[str], vel: float = 0.42) -> None:
        base = bar * 4.0
        acc.append(NoteEv(base + 0.0, 0.85, n2m(b1), vel))
        for nm in chd1:
            acc.append(NoteEv(base + 1.0, 0.65, n2m(nm), vel * 0.58))
        acc.append(NoteEv(base + 2.0, 0.85, n2m(b3), vel))
        for nm in chd2:
            acc.append(NoteEv(base + 3.0, 0.65, n2m(nm), vel * 0.58))

    # 用户确认通过的 Motif-D2 完整 8 小节（相对拍位 0..32）
    motif_d2: List[Tuple[float, float, str, float]] = [
        # +0 (Cmaj7): 3 5 3 2 1
        (0.0, 1.0, "E5", 0.86), (1.0, 0.5, "G5", 0.90), (1.5, 0.5, "E5", 0.82),
        (2.0, 1.0, "D5", 0.82), (3.0, 1.0, "C5", 0.80),
        # +1 (Am7): 6̣ 1 3—
        (4.0, 1.0, "A4", 0.80), (5.0, 1.0, "C5", 0.84), (6.0, 2.0, "E5", 0.88),
        # +2 (Dm7): 4 3 2 1 6̣
        (8.0, 1.0, "F5", 0.88), (9.0, 0.5, "E5", 0.82), (9.5, 0.5, "D5", 0.80),
        (10.0, 1.0, "C5", 0.82), (11.0, 1.0, "A4", 0.78),
        # +3 (G7): 7̣. 1 2—
        (12.0, 1.5, "B4", 0.82), (13.5, 0.5, "C5", 0.82), (14.0, 2.0, "D5", 0.86),
        # +4 (Cmaj7): 3 5 3 2 1
        (16.0, 1.0, "E5", 0.88), (17.0, 0.5, "G5", 0.92), (17.5, 0.5, "E5", 0.84),
        (18.0, 1.0, "D5", 0.82), (19.0, 1.0, "C5", 0.80),
        # +5 (Fmaj7): 6̣ 1 2 3—
        (20.0, 1.0, "A4", 0.80), (21.0, 0.5, "C5", 0.82), (21.5, 0.5, "D5", 0.84),
        (22.0, 2.0, "E5", 0.88),
        # +6 (Dm7 -> G7): 2 3 4 3 2
        (24.0, 1.0, "D5", 0.84), (25.0, 0.5, "E5", 0.82), (25.5, 0.5, "F5", 0.88),
        (26.0, 1.0, "E5", 0.84), (27.0, 1.0, "D5", 0.82),
        # +7 (Cmaj7): 1———
        (28.0, 3.2, "C5", 0.88),
    ]

    def add_d2_acc(start_bar: int, vel: float = 0.41, arpeggio_end: bool = False) -> None:
        add_bounce_bar(start_bar + 0, "C3", "G3", ("E3", "G3", "B3"), vel)
        add_bounce_bar(start_bar + 1, "A2", "E3", ("C3", "E3", "G3"), vel)
        add_bounce_bar(start_bar + 2, "D3", "A3", ("F3", "A3", "C4"), vel)
        add_bounce_bar(start_bar + 3, "G2", "D3", ("F3", "G3", "B3"), vel)
        add_bounce_bar(start_bar + 4, "C3", "G3", ("E3", "G3", "B3"), vel)
        add_bounce_bar(start_bar + 5, "F2", "C3", ("A3", "C4", "E4"), vel)
        add_split_bar(start_bar + 6, "D3", ("F3", "A3", "C4"), "G2", ("F3", "G3", "B3"), vel)
        if arpeggio_end:
            for idx, nm in enumerate(("C3", "G3", "B3", "D4", "E4")):
                acc.append(NoteEv((start_bar + 7) * 4.0 + idx * 0.22, 3.0, n2m(nm), 0.38 if idx == 0 else 0.26))
        else:
            add_bounce_bar(start_bar + 7, "C3", "G3", ("E3", "G3", "B3"), vel)

    # ── A 段（Bar 0-7, 0:00-0:17.1） ──
    add_m(0, motif_d2)
    add_d2_acc(0, vel=0.39)

    # ── A' 段（Bar 8-15, 0:17.1-0:34.3） ──
    add_m(8, motif_d2)
    add_d2_acc(8, vel=0.43)

    # ── B 段（Bar 16-23, 0:34.3-0:51.4）：丝滑阳光中段，零撞音零掉坑 ──
    # 4. 5 3 1 | 2 3 5— | 5. 3 2 7̣ | 1 2 3— | 4 3 2 1 6̣ | 7̣ 1 2 5— | 3. 2 1— | 2 3 4 2
    bridge_b: List[Tuple[float, float, str, float]] = [
        # Bar 16 (Fmaj7): 4. 5 3 1
        (0.0, 1.5, "F5", 0.88), (1.5, 0.5, "G5", 0.86), (2.0, 1.0, "E5", 0.86), (3.0, 1.0, "C5", 0.80),
        # Bar 17 (G6): 2 3 5—
        (4.0, 1.0, "D5", 0.82), (5.0, 1.0, "E5", 0.86), (6.0, 2.0, "G5", 0.90),
        # Bar 18 (Em7): 5. 3 2 7̣（纯净 Em7 内音，零 F5 撞音）
        (8.0, 1.5, "G5", 0.88), (9.5, 0.5, "E5", 0.84), (10.0, 1.0, "D5", 0.84), (11.0, 1.0, "B4", 0.78),
        # Bar 19 (Am7): 1 2 3—
        (12.0, 1.0, "C5", 0.82), (13.0, 1.0, "D5", 0.84), (14.0, 2.0, "E5", 0.88),
        # Bar 20 (Dm7): 4 3 2 1 6̣（呼应 A 段 Bar 2）
        (16.0, 1.0, "F5", 0.88), (17.0, 0.5, "E5", 0.84), (17.5, 0.5, "D5", 0.82),
        (18.0, 1.0, "C5", 0.82), (19.0, 1.0, "A4", 0.78),
        # Bar 21 (G7): 7̣ 1 2 5—
        (20.0, 1.0, "B4", 0.82), (21.0, 0.5, "C5", 0.82), (21.5, 0.5, "D5", 0.84), (22.0, 2.0, "G5", 0.90),
        # Bar 22 (Cmaj7): 3. 2 1—
        (24.0, 1.5, "E5", 0.88), (25.5, 0.5, "D5", 0.82), (26.0, 2.0, "C5", 0.86),
        # Bar 23 (Dm7 -> G7): 2 3 4 2（轻快顺滑步进回 Bar 24 的 E5）
        (28.0, 1.0, "D5", 0.84), (29.0, 1.0, "E5", 0.86), (30.0, 1.0, "F5", 0.88), (31.0, 1.0, "D5", 0.84),
    ]
    add_m(16, bridge_b)
    add_bounce_bar(16, "F2", "C3", ("A3", "C4", "E4"), 0.44)
    add_bounce_bar(17, "G2", "D3", ("B3", "D4", "E4"), 0.44)
    add_bounce_bar(18, "E2", "B2", ("G3", "B3", "D4"), 0.43)
    add_bounce_bar(19, "A2", "E3", ("C3", "E3", "G3"), 0.43)
    add_bounce_bar(20, "D3", "A3", ("F3", "A3", "C4"), 0.44)
    add_bounce_bar(21, "G2", "D3", ("F3", "G3", "B3"), 0.44)
    add_bounce_bar(22, "C3", "G3", ("E3", "G3", "B3"), 0.43)
    add_split_bar(23, "D3", ("F3", "A3", "C4"), "G2", ("F3", "G3", "B3"), 0.44)

    # ── A'' 段（Bar 24-31, 0:51.4-1:08.6 + 余韵到 1:10.0）：温暖回归收束 ──
    motif_d2_end = list(motif_d2[:-1]) + [(28.0, 3.8, "C5", 0.88)]
    add_m(24, motif_d2_end)
    add_d2_acc(24, vel=0.41, arpeggio_end=True)

    return mel, acc, bpm, total_beats


def main() -> None:
    mel, acc, bpm, total_beats = build_cocoa_full()
    beat_s = 60.0 / bpm
    dur_s = 70.00  # 128 拍 ≈ 68.57s + 1.43s 完整余韵 = 整整 70.00 秒
    n = int(round(dur_s * RATE))

    lead = np.zeros(n, dtype=np.float64)
    L = np.zeros(n, dtype=np.float64)
    R = np.zeros(n, dtype=np.float64)

    for ev in mel:
        st = int(round(ev.beat * beat_s * RATE))
        if st >= n:
            continue
        dur = ev.dur * beat_s
        lseg = _render_lead_tone(ev.midi, dur, ev.vel)
        led = min(n, st + lseg.size)
        lead[st:led] += lseg[: led - st]

        pseg = _felt_piano_note(ev.midi, dur, ev.vel, brightness=1.06)
        ped = min(n, st + pseg.size)
        L[st:ped] += pseg[: ped - st] * 0.56
        R[st:ped] += pseg[: ped - st] * 0.64

        cseg = _celesta_note(ev.midi + 12, dur * 0.80, ev.vel * 0.22)
        ced = min(n, st + cseg.size)
        L[st:ced] += cseg[: ced - st] * 0.52
        R[st:ced] += cseg[: ced - st] * 0.44

    for ev in acc:
        st = int(round(ev.beat * beat_s * RATE))
        if st >= n:
            continue
        pseg = _felt_piano_note(ev.midi, ev.dur * beat_s, ev.vel, brightness=0.74)
        ped = min(n, st + pseg.size)
        L[st:ped] += pseg[: ped - st] * 0.62
        R[st:ped] += pseg[: ped - st] * 0.52

    L, R = _warm_room_stereo(L, R, wet=0.20)

    fade = min(int(0.45 * RATE), n)
    ramp = np.linspace(1.0, 0.0, fade)
    lead[-fade:] *= ramp
    L[-fade:] *= ramp
    R[-fade:] *= ramp

    _write_wav_mono(THIS_DIR / "Cocoa-Stroll-Lead.wav", lead, peak=0.82)
    _write_wav_stereo(THIS_DIR / "Cocoa-Stroll-Preview.wav", L, R, peak=0.80)
    _write_midi(
        THIS_DIR / "Cocoa-Stroll-Sketch.mid",
        bpm, 4, 4, mel, acc,
        "Cocoa Stroll - Cozy Daily Christmas (C major)",
    )
    print(f"[OK] Cocoa-Stroll Full: {dur_s:.2f}s | {bpm:.0f} BPM | C major 4/4 | {len(mel)} melody notes")


if __name__ == "__main__":
    main()

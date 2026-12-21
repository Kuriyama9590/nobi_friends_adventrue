"""圣诞小屋《今晚，挤一挤》日常活泼主曲：暖屋吹口哨（Warm Whistle）完整扩写脚本。

基于用户认可的「动机 F（Motif-F-WarmWhistle）」扩写为完整 32 小节清爽日常 BGM：
- C 大调，4/4 拍，108 BPM（1 拍 = 0.5556s，1 小节 = 2.2222s），总时长 72.00 秒（含自然余韵）。
- 严格守住“少音 + 大留白 + 走直线”原则：全曲 32 小节仅 67 个旋律音（不到热可可的一半），
  每两小节留足伴奏呼吸空间，绝不绕弯：
  - Bar  0– 7 (0:00–0:17.8): A   原样保留 Motif-F（17 音，经典下行低音 C-B-A-G-F-E-D-G-C）
  - Bar  8–15 (0:17.8–0:35.6): A'  主题清爽再现（17 音）
  - Bar 16–23 (0:35.6–0:53.3): B   阳光舒展中段（仅 16 音，同样两小节一留白、走直线零折返）
  - Bar 24–31 (0:53.3–1:12.0): A'' 完整回归 Motif-F，轻快温暖收尾

输出文件（同目录）：
- Warm-Whistle-Lead.wav     （48 kHz 单声道纯净单旋律底稿，供上传 Flow Music / Lyria 4）
- Warm-Whistle-Preview.wav  （48 kHz 立体声温暖毛毡钢琴 + 钢片琴试听版）
- Warm-Whistle-Sketch.mid   （Type-1 多轨 MIDI）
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


def build_warm_whistle_full() -> Tuple[List[NoteEv], List[NoteEv], float, float]:
    bpm = 108.0
    total_bars = 32
    total_beats = total_bars * 4.0  # 128 拍 ≈ 71.11 秒（加余韵整整 72.00 秒）
    mel: List[NoteEv] = []
    acc: List[NoteEv] = []

    def add_m(bar_off: int, items: Sequence[Tuple[float, float, str, float]]) -> None:
        base = bar_off * 4.0
        for b, d, nm, v in items:
            mel.append(NoteEv(base + b, d, n2m(nm), v))

    def add_bounce_bar(bar: int, b1: str, b3: str, chd: Sequence[str], vel: float = 0.41) -> None:
        base = bar * 4.0
        acc.append(NoteEv(base + 0.0, 0.9, n2m(b1), vel))
        for nm in chd:
            acc.append(NoteEv(base + 1.0, 0.65, n2m(nm), vel * 0.57))
        acc.append(NoteEv(base + 2.0, 0.9, n2m(b3), vel * 0.86))
        for nm in chd:
            acc.append(NoteEv(base + 3.0, 0.65, n2m(nm), vel * 0.55))

    def add_split_bar(bar: int, b1: str, chd1: Sequence[str], b3: str, chd2: Sequence[str], vel: float = 0.41) -> None:
        base = bar * 4.0
        acc.append(NoteEv(base + 0.0, 0.9, n2m(b1), vel))
        for nm in chd1:
            acc.append(NoteEv(base + 1.0, 0.65, n2m(nm), vel * 0.58))
        acc.append(NoteEv(base + 2.0, 0.9, n2m(b3), vel))
        for nm in chd2:
            acc.append(NoteEv(base + 3.0, 0.65, n2m(nm), vel * 0.58))

    # 原样保留 Motif-F 全部 17 音（8 小节）
    motif_f: List[Tuple[float, float, str, float]] = [
        # +0 (C): 5. 3 1—
        (0.0, 1.5, "G5", 0.88), (1.5, 0.5, "E5", 0.82), (2.0, 2.0, "C5", 0.86),
        # +1 (G/B): 2— (后两拍留白)
        (4.0, 2.0, "D5", 0.84),
        # +2 (Am7): 3. 1 6̣—
        (8.0, 1.5, "E5", 0.86), (9.5, 0.5, "C5", 0.80), (10.0, 2.0, "A4", 0.82),
        # +3 (Em7): 7̣— (后两拍留白)
        (12.0, 2.0, "B4", 0.82),
        # +4 (Fmaj7): 1 2 3—
        (16.0, 1.0, "C5", 0.82), (17.0, 1.0, "D5", 0.84), (18.0, 2.0, "E5", 0.88),
        # +5 (C/E): 5— 3—
        (20.0, 2.0, "G5", 0.90), (22.0, 2.0, "E5", 0.84),
        # +6 (Dm7 -> G7): 4 3 2—
        (24.0, 1.0, "F5", 0.86), (25.0, 1.0, "E5", 0.84), (26.0, 2.0, "D5", 0.84),
        # +7 (C): 1——— (留 1 拍呼吸)
        (28.0, 3.0, "C5", 0.88),
    ]

    def add_f_acc(start_bar: int, vel: float = 0.41, arpeggio_end: bool = False) -> None:
        add_bounce_bar(start_bar + 0, "C3", "G3", ("E3", "G3", "C4"), vel)
        add_bounce_bar(start_bar + 1, "B2", "G3", ("D3", "G3", "B3"), vel)
        add_bounce_bar(start_bar + 2, "A2", "E3", ("C3", "E3", "G3"), vel)
        add_bounce_bar(start_bar + 3, "G2", "E3", ("B2", "E3", "G3"), vel)
        add_bounce_bar(start_bar + 4, "F2", "C3", ("A3", "C4", "E4"), vel)
        add_bounce_bar(start_bar + 5, "E2", "C3", ("G3", "C4", "E4"), vel)
        add_split_bar(start_bar + 6, "D3", ("F3", "A3", "C4"), "G2", ("F3", "G3", "B3"), vel)
        if arpeggio_end:
            for idx, nm in enumerate(("C3", "G3", "C4", "E4", "G4")):
                acc.append(NoteEv((start_bar + 7) * 4.0 + idx * 0.22, 2.8, n2m(nm), 0.38 if idx == 0 else 0.25))
        else:
            add_bounce_bar(start_bar + 7, "C3", "G3", ("E3", "G3", "C4"), vel)

    # ── A 段（Bar 0-7, 0:00-0:17.8） ──
    add_m(0, motif_f)
    add_f_acc(0, vel=0.39)

    # ── A' 段（Bar 8-15, 0:17.8-0:35.6） ──
    add_m(8, motif_f)
    add_f_acc(8, vel=0.43)

    # ── B 段（Bar 16-23, 0:35.6-0:53.3）：仅 16 音！同样每两小节大留白、纯直线 ──
    # 6. 5 3— | 2— (歇) | 5. 3 2— | 1— (歇) | 1 2 3— | 5— 3— | 4— 3— | 2—— (歇)
    bridge_b: List[Tuple[float, float, str, float]] = [
        # Bar 16 (Fmaj7): 6. 5 3—
        (0.0, 1.5, "A5", 0.88), (1.5, 0.5, "G5", 0.82), (2.0, 2.0, "E5", 0.86),
        # Bar 17 (G): 2— (后两拍留白)
        (4.0, 2.0, "D5", 0.84),
        # Bar 18 (Em7): 5. 3 2—
        (8.0, 1.5, "G5", 0.88), (9.5, 0.5, "E5", 0.82), (10.0, 2.0, "D5", 0.84),
        # Bar 19 (Am7): 1— (后两拍留白)
        (12.0, 2.0, "C5", 0.84),
        # Bar 20 (Fmaj7): 1 2 3—（呼应 A 段 Bar 4）
        (16.0, 1.0, "C5", 0.82), (17.0, 1.0, "D5", 0.84), (18.0, 2.0, "E5", 0.88),
        # Bar 21 (C/E): 5— 3—
        (20.0, 2.0, "G5", 0.90), (22.0, 2.0, "E5", 0.84),
        # Bar 22 (Dm7): 4— 3—
        (24.0, 2.0, "F5", 0.86), (26.0, 2.0, "E5", 0.84),
        # Bar 23 (G7): 2—— (留 1.5 拍呼吸，顺滑接回 Bar 24 的 G5)
        (28.0, 2.5, "D5", 0.84),
    ]
    add_m(16, bridge_b)
    add_bounce_bar(16, "F2", "C3", ("A3", "C4", "E4"), 0.43)
    add_bounce_bar(17, "G2", "D3", ("B3", "D4", "G4"), 0.43)
    add_bounce_bar(18, "E2", "B2", ("G3", "B3", "D4"), 0.42)
    add_bounce_bar(19, "A2", "E3", ("C3", "E3", "G3"), 0.42)
    add_bounce_bar(20, "F2", "C3", ("A3", "C4", "E4"), 0.43)
    add_bounce_bar(21, "E2", "C3", ("G3", "C4", "E4"), 0.43)
    add_bounce_bar(22, "D3", "A3", ("F3", "A3", "C4"), 0.42)
    add_bounce_bar(23, "G2", "D3", ("F3", "G3", "B3"), 0.43)

    # ── A'' 段（Bar 24-31, 0:53.3-1:12.0）：清爽回归主题，温暖收尾 ──
    motif_f_end = list(motif_f[:-1]) + [(28.0, 3.6, "C5", 0.88)]
    add_m(24, motif_f_end)
    add_f_acc(24, vel=0.40, arpeggio_end=True)

    return mel, acc, bpm, total_beats


def main() -> None:
    mel, acc, bpm, total_beats = build_warm_whistle_full()
    beat_s = 60.0 / bpm
    dur_s = 72.00  # 128 拍 ≈ 71.11s + 0.89s 余韵 = 整整 72.00 秒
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

        pseg = _felt_piano_note(ev.midi, dur, ev.vel, brightness=1.05)
        ped = min(n, st + pseg.size)
        L[st:ped] += pseg[: ped - st] * 0.56
        R[st:ped] += pseg[: ped - st] * 0.64

        cseg = _celesta_note(ev.midi + 12, dur * 0.80, ev.vel * 0.20)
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

    _write_wav_mono(THIS_DIR / "Warm-Whistle-Lead.wav", lead, peak=0.82)
    _write_wav_stereo(THIS_DIR / "Warm-Whistle-Preview.wav", L, R, peak=0.80)
    _write_midi(
        THIS_DIR / "Warm-Whistle-Sketch.mid",
        bpm, 4, 4, mel, acc,
        "Warm Whistle - Simple Cozy Christmas (C major)",
    )
    print(f"[OK] Warm-Whistle Full: {dur_s:.2f}s | {bpm:.0f} BPM | C major 4/4 | {len(mel)} melody notes")


if __name__ == "__main__":
    main()

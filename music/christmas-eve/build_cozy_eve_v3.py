"""圣诞小屋《今晚，挤一挤》v3（极简温暖圆舞曲）参考音频与 MIDI 生成脚本。

针对用户反馈的彻底重构：
- 完全避开 001-D（G 大调、60 BPM、慢速摇篮三连音、`D-G-B` 大三和弦分解开头）。
- 抛弃复杂的引子与“问—答”结构，改为一听就能跟着哼的极简 3/4 拍圣诞小圆舞曲。
- F 大调，3/4 拍，108 BPM（1 拍 = 0.5556s，1 小节 = 1.6667s），36 小节 = 整整 60.00 秒。
- 核心动机仅用同音轻敲起步：`5 5 6 | 3— 1 | 2 2 3 | 2——`。

输出文件（同目录）：
- 02-Cozy-Eve-v3-Lead.wav     （48 kHz 单声道纯净单旋律底稿，供上传 Lyria 4）
- 02-Cozy-Eve-v3-Preview.wav  （48 kHz 立体声本地温暖试听版）
- 02-Cozy-Eve-v3-Sketch.mid   （Type-1 多轨 MIDI）
"""

from __future__ import annotations

import pathlib
from typing import List, Sequence, Tuple

# 复用同目录的通用合成与 MIDI 导出函数
from build_christmas_refs import ChordEvent, NoteEvent, _render_piece, n2m

OUT_DIR = pathlib.Path(__file__).resolve().parent


def build_cozy_eve_v3() -> Tuple[List[NoteEvent], List[ChordEvent], float, float]:
    bpm = 108.0
    total_bars = 36
    total_beats = total_bars * 3.0  # 108 拍 = 60.00 秒
    melody: List[NoteEvent] = []
    chords: List[ChordEvent] = []

    def add_m(base_bar: int, items: Sequence[Tuple[float, float, str, float]]) -> None:
        base = base_bar * 3.0
        for b, d, n, v in items:
            melody.append(NoteEvent(base + b, d, n2m(n), v))

    def add_c(bar: int, dur_bars: float, names: Sequence[str], vel: float = 0.30) -> None:
        # 三拍子轻柔圆舞曲伴奏：第 1 拍稳重长音托底，听感简洁不啰嗦
        chords.append(ChordEvent(bar * 3.0, dur_bars * 3.0, tuple(n2m(x) for x in names), vel))

    # 极简 8 小节主旋律（F 大调：5 5 6 | 3— 1 | 2 2 3 | 2—— | 5 5 6 | 1̇— 6 | 5 4 3 | 1——）
    main_8: List[Tuple[float, float, str, float]] = [
        (0.0, 1.0, "C5", 0.88), (1.0, 1.0, "C5", 0.82), (2.0, 1.0, "D5", 0.90),
        (3.0, 2.0, "A4", 0.84), (5.0, 1.0, "F4", 0.78),
        (6.0, 1.0, "G4", 0.84), (7.0, 1.0, "G4", 0.78), (8.0, 1.0, "A4", 0.86),
        (9.0, 2.6, "G4", 0.82),
        (12.0, 1.0, "C5", 0.90), (13.0, 1.0, "C5", 0.84), (14.0, 1.0, "D5", 0.92),
        (15.0, 2.0, "F5", 0.94), (17.0, 1.0, "D5", 0.84),
        (18.0, 1.0, "C5", 0.88), (19.0, 1.0, "Bb4", 0.82), (20.0, 1.0, "A4", 0.80),
        (21.0, 2.6, "F4", 0.86),
    ]

    def add_main_chords(start_bar: int, vel: float = 0.30) -> None:
        add_c(start_bar + 0, 1, ("F3", "A3", "C4"), vel)
        add_c(start_bar + 1, 1, ("D3", "A3", "F4"), vel * 0.94)
        add_c(start_bar + 2, 1, ("Bb2", "F3", "D4"), vel * 0.96)
        add_c(start_bar + 3, 1, ("C3", "G3", "E4"), vel * 0.94)
        add_c(start_bar + 4, 1, ("F3", "A3", "C4"), vel * 1.02)
        add_c(start_bar + 5, 1, ("D3", "A3", "F4"), vel)
        add_c(start_bar + 6, 0.66, ("Bb2", "F3", "D4"), vel * 0.96)
        chords.append(ChordEvent((start_bar + 6) * 3.0 + 2.0, 1.0, (n2m("C3"), n2m("G3"), n2m("E4")), vel * 0.94))
        add_c(start_bar + 7, 1, ("F3", "A3", "C4"), vel * 1.02)

    # Bar 0-7 (0:00-0:13.3): 零前奏，第一拍直接亮出主旋律
    add_m(0, main_8)
    add_main_chords(0, vel=0.28)

    # Bar 8-15 (0:13.3-0:26.7): 主旋律原样再来一遍（加深记忆点，可自然叠加伴奏）
    add_m(8, main_8)
    add_main_chords(8, vel=0.33)

    # Bar 16-23 (0:26.7-0:40.0): 极简明亮副歌（抬到 F5，同样零复杂转折）
    chorus_8: List[Tuple[float, float, str, float]] = [
        (0.0, 1.0, "F5", 0.92), (1.0, 1.0, "F5", 0.86), (2.0, 1.0, "C5", 0.82),
        (3.0, 2.0, "D5", 0.88), (5.0, 1.0, "Bb4", 0.80),
        (6.0, 1.0, "E5", 0.88), (7.0, 1.0, "E5", 0.82), (8.0, 1.0, "C5", 0.80),
        (9.0, 2.6, "F5", 0.92),
        (12.0, 1.0, "D5", 0.88), (13.0, 1.0, "D5", 0.82), (14.0, 1.0, "C5", 0.84),
        (15.0, 2.0, "C5", 0.86), (17.0, 1.0, "A4", 0.80),
        (18.0, 1.0, "Bb4", 0.84), (19.0, 1.0, "A4", 0.80), (20.0, 1.0, "G4", 0.78),
        (21.0, 2.6, "F4", 0.88),
    ]
    add_m(16, chorus_8)
    add_c(16, 1, ("F3", "A3", "C4"), 0.35)
    add_c(17, 1, ("Bb2", "F3", "D4"), 0.34)
    add_c(18, 1, ("C3", "G3", "Bb3", "E4"), 0.33)
    add_c(19, 1, ("F3", "A3", "C4"), 0.35)
    add_c(20, 1, ("Bb2", "F3", "D4"), 0.34)
    add_c(21, 1, ("F3", "A3", "C4"), 0.33)
    add_c(22, 0.66, ("G2", "D3", "Bb3"), 0.32)
    chords.append(ChordEvent(22 * 3.0 + 2.0, 1.0, (n2m("C3"), n2m("G3"), n2m("E4")), 0.32))
    add_c(23, 1, ("F3", "A3", "C4"), 0.34)

    # Bar 24-31 (0:40.0-0:53.3): 主旋律最后温柔回来一遍
    add_m(24, main_8)
    add_main_chords(24, vel=0.31)

    # Bar 32-35 (0:53.3-1:00.0): 极简 4 小节尾奏渐弱收束
    add_m(32, [
        (0.0, 1.0, "C5", 0.74), (1.0, 1.0, "A4", 0.70), (2.0, 1.0, "G4", 0.66),
        (3.0, 5.5, "F4", 0.72),
    ])
    add_c(32, 1, ("C3", "G3", "Bb3", "E4"), 0.26)
    add_c(33, 3, ("F3", "A3", "C4", "F4"), 0.25)

    return melody, chords, bpm, total_beats


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    m, c, bpm, beats = build_cozy_eve_v3()
    dur = _render_piece(
        m, c, bpm, beats,
        OUT_DIR / "02-Cozy-Eve-v3-Lead.wav",
        OUT_DIR / "02-Cozy-Eve-v3-Preview.wav",
        OUT_DIR / "02-Cozy-Eve-v3-Sketch.mid",
        numerator=3, denominator=4,
        title="Cozy Eve v3 - Simple Christmas Waltz (F major)",
    )
    print(f"[OK] 02-Cozy-Eve-v3: {dur:.2f}s | {bpm:.0f} BPM | F major 3/4 | {len(m)} notes | {len(c)} chords")


if __name__ == "__main__":
    main()

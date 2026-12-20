"""001-E《无论多少次》v3 重做版生成脚本（战斗绝境：悲壮 → 奋起）。

创作定位（2026 年 12 月 19 日用户明确）：
- 不是战后温情收尾，而是「战斗绝境时的悲壮到奋起」。
- 核心弧线：残骸与碎裂时钟的绝望 → E 小调悲壮独奏（原主题 29 音，伤痕累累却不松手）
  → 半音阶攀升蓄力（Bridge B，13 音，低音弦乐 Spiccato 发动推进 + 军鼓/定音鼓渐强）
  → 破晓逆转 G 大调全乐队奋起冲锋（Climax A' 高八度 29 音，保留 B7/D# 悲壮痛感）
  → 二次冲锋动机与庄严战意定音（开放式强力五度 G5 / Gadd9 余震，不作软绵收尾）。

音乐规格：
- 96 BPM（与《山坡那边》原曲同速，1 拍 = 0.625s，1 小节 = 2.50s 整）
- 4/4 拍，32 小节 = 80.00 秒整。
- 调性：E 小调 → B7/D# → G 大调（关系小调到平行/关系大调的破晓逆转）。
- 严格保留 001 原主题《山坡那边》全部 71 个主旋律音名与顺序。
- 编制：交响弦乐群（独奏大提琴 + 高音小提琴 + 中提琴/大提琴/低音提琴 Spiccato 推进）
  + 圆号群 + 温暖厚重低铜管（长号/大号底座）+ 三角钢琴 + 长笛 + 交响定音鼓/大鼓/克制原声军鼓/吊镲。
- 零电子鼓、零廉价合成铜管、零电吉他。

输出文件（同目录）：
- E-v3 - Lead.wav                  （48 kHz 单声道纯净单旋律底稿，供上传 Lyria 4）
- E-v3 - Sketch.mid                （Type-1 多轨 MIDI，便于导入 DAW 精修）
- E-v3 - Desperate to Rising.mp3   （48 kHz 立体声本地交响试编，供试听验收）
"""

from __future__ import annotations

import json
import math
import pathlib
import re
import struct
import subprocess
import wave
from dataclasses import dataclass
from typing import List, Sequence, Tuple

import numpy as np

RATE = 48_000
BPM = 96.0
BEAT = 60.0 / BPM   # 0.625s（与《山坡那边》原速完全一致）
BAR = 4.0 * BEAT    # 2.50s 整
TOTAL_BARS = 32
DURATION = TOTAL_BARS * BAR  # 80.00s 整
N_SAMPLES = int(round(DURATION * RATE))

NOTE_MAP = {
    "C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3,
    "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7, "G#": 8,
    "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11,
}
NOTE_NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]


def n2m(name: str) -> int:
    if len(name) >= 3 and name[1] in ("#", "b"):
        pitch, octave = name[:2], int(name[2:])
    else:
        pitch, octave = name[:1], int(name[1:])
    return (octave + 1) * 12 + NOTE_MAP[pitch]


def m2hz(midi: float) -> float:
    return 440.0 * (2.0 ** ((midi - 69.0) / 12.0))


def m2name(midi: int) -> str:
    return f"{NOTE_NAMES[midi % 12]}{midi // 12 - 1}"


@dataclass
class NoteEvent:
    beat: float
    dur: float
    midi: int
    vel: float
    channel: int = 0
    expr: str = ""


# ==============================================================================
# 001 原主题《山坡那边》精确 71 音（一音不差，同 speed 96 BPM）
# ==============================================================================
THEME_A_29: List[Tuple[float, float, str]] = [
    (-1.0, 0.5, "D4"), (-0.5, 0.5, "G4"),
    (0.0, 1.5, "B4"), (1.5, 0.5, "A4"), (2.0, 0.5, "G4"), (2.5, 1.5, "D5"),
    (4.0, 2.5, "A4"),
    (7.0, 0.5, "D4"), (7.5, 0.5, "G4"),
    (8.0, 1.5, "B4"), (9.5, 0.5, "A4"), (10.0, 0.5, "G4"), (10.5, 1.5, "E5"),
    (12.0, 2.5, "D5"),
    (15.0, 0.5, "B4"), (15.5, 0.5, "D5"),
    (16.0, 1.5, "E5"), (17.5, 0.5, "D5"), (18.0, 1.0, "B4"), (19.0, 1.0, "G4"),
    (20.0, 2.5, "D5"),
    (23.0, 0.5, "B4"), (23.5, 0.5, "G4"),
    (24.0, 1.0, "A4"), (25.0, 0.5, "E4"), (25.5, 0.5, "G4"), (26.0, 1.0, "F#4"), (27.0, 1.0, "D4"),
    (28.0, 2.5, "G4"),
]

BRIDGE_B_13: List[Tuple[float, float, str]] = [
    (31.0, 0.5, "G4"), (31.5, 0.5, "A4"),
    (32.0, 1.5, "C5"), (33.5, 0.5, "B4"), (34.0, 2.0, "A4"),
    (36.0, 1.5, "B4"), (37.5, 0.5, "A4"), (38.0, 2.0, "G4"),
    (40.0, 1.0, "E4"), (41.0, 1.0, "G4"), (42.0, 1.0, "A4"), (43.0, 1.0, "B4"),
    (44.0, 2.5, "A4"),
]

# 全曲结构（0-based 小节，每小节 4 拍 = 2.50s）：
# Bar  0- 3 (beat   0- 16, 0:00.0-0:10.0): Intro    绝境与残骸（E 小调重锤 + 孤独颤抖碎片）
# Bar  4-11 (beat  16- 48, 0:10.0-0:30.0): A Minor  悲壮・伤痕累累却不松手（原音 29 音，弱起 beat 15.0 / 0:09.375）
# Bar 12-15 (beat  48- 64, 0:30.0-0:40.0): Bridge B 咬紧牙关・蓄力破晓（原音 13 音，弱起 beat 47.0 / 0:29.375）
# Bar 16-23 (beat  64- 96, 0:40.0-1:00.0): A' Surge 逆风奋起！（高八度 29 音，G 大调全乐队，弱起 beat 63.0 / 0:39.375）
# Bar 24-27 (beat  96-112, 1:00.0-1:10.0): Surge II 二次冲锋动机（一步也不退！）
# Bar 28-31 (beat 112-128, 1:10.0-1:20.0): Resolve  庄严战意定音（宏大 G5/Gadd9 长余震）


def build_core_lead_events() -> List[NoteEvent]:
    offset_a = 16.0  # Bar 4 beat 0 (10.0s)
    offset_c = 64.0  # Bar 16 beat 0 (40.0s)

    raw_71: List[Tuple[float, float, str]] = []
    for b, d, n in THEME_A_29:
        raw_71.append((offset_a + b, d, n))
    for b, d, n in BRIDGE_B_13:
        raw_71.append((offset_a + b, d, n))
    for b, d, n in THEME_A_29:
        dur = 3.5 if b == 28.0 else d
        raw_71.append((offset_c + b, dur, m2name(n2m(n) + 12)))

    assert len(raw_71) == 71, f"核心音符数量应为 71，实际 {len(raw_71)}"
    expected_pcs = [n2m(n) % 12 for _, _, n in THEME_A_29 + BRIDGE_B_13 + THEME_A_29]
    actual_pcs = [n2m(n) % 12 for _, _, n in raw_71]
    assert expected_pcs == actual_pcs, "核心 71 音校验失败！"

    events: List[NoteEvent] = []
    # Intro: 沉重孤寂的碎片呼唤（残骸中伸出的手）
    intro_notes = [
        (2.0, 1.5, "E4", 0.44),
        (4.0, 1.0, "G4", 0.46),
        (5.0, 2.5, "F#4", 0.42),
        (8.0, 1.0, "D4", 0.46),
        (9.0, 1.0, "G4", 0.50),
        (10.0, 2.5, "B4", 0.54),
        (13.0, 1.6, "F#4", 0.46),
    ]
    for b, d, n, v in intro_notes:
        events.append(NoteEvent(b, d, n2m(n), v, 0, "intro"))

    # 核心 71 音
    for i, (b, d, n) in enumerate(raw_71):
        if i < 29:
            # 悲壮小调：内敛、撕裂、逐渐咬紧牙关
            v = 0.62 + 0.14 * (i / 28.0)
            sec = "A"
        elif i < 42:
            # Bridge B：奋起蓄势，一路拉满
            v = 0.72 + 0.20 * ((i - 29) / 12.0)
            sec = "B"
        else:
            # Climax A'：逆风奋起，全力迸发！
            v = 0.94 if i < 70 else 0.90
            sec = "A'"
        events.append(NoteEvent(b, d, n2m(n), v, 0, sec))

    # Bar 24-31: 二次冲锋动机（一步不退！）→ 庄严战意定音
    surge_ext = [
        # Bar 24-25 (beats 96-104): 主题首句以更高张力冲刺（Em -> C）
        (96.0, 1.0, "G5", 0.90),
        (97.0, 1.0, "F#5", 0.88),
        (98.0, 2.0, "E5", 0.92),
        (100.0, 1.0, "D5", 0.88),
        (101.0, 1.0, "E5", 0.90),
        (102.0, 2.0, "G5", 0.94),
        # Bar 26-27 (beats 104-112): 昂扬向上直插高音 D6（D -> G/B -> C）
        (104.0, 1.0, "A5", 0.94),
        (105.0, 1.0, "B5", 0.95),
        (106.0, 2.0, "C6", 0.96),
        (108.0, 2.0, "B5", 0.94),
        (110.0, 1.0, "A5", 0.90),
        (111.0, 1.0, "F#5", 0.88),
        # Bar 28-31 (beats 112-128): 庄严战意 G5 长音破晓定音
        (112.0, 8.0, "G5", 0.96),
    ]
    for b, d, n, v in surge_ext:
        events.append(NoteEvent(b, d, n2m(n), v, 0, "resolve"))

    return events


# ==============================================================================
# 和声进行表（悲壮 E 小调 → 半音攀升 → 破晓 G 大调 + 保留 B7/D# 痛感！）
# ==============================================================================
CHORDS: List[Tuple[float, float, str, List[str]]] = [
    # Intro: 绝境与碎裂的钟（0:00 - 0:10）
    (0.0, 4.0, "E1", ["E2", "B2", "E3", "G3"]),
    (4.0, 4.0, "C2", ["C3", "G3", "B3", "E4"]),
    (8.0, 4.0, "F#1", ["F#2", "C3", "E3", "A3"]),
    (12.0, 2.0, "B1", ["B2", "E3", "F#3", "A3"]),          # B7sus4
    (14.0, 2.0, "B1", ["B2", "D#3", "F#3", "A3"]),         # B7

    # Statement A (Minor!): 悲壮，同一个主题却置身风暴（0:10 - 0:30）
    (16.0, 2.0, "E1", ["E2", "G2", "B2", "E3"]),           # Bar 4a: Em
    (18.0, 2.0, "D2", ["G2", "B2", "D3", "G3"]),           # Bar 4b: Em/D (G/D)
    (20.0, 2.0, "F#1", ["A2", "C3", "E3", "A3"]),          # Bar 5a: F#m7b5
    (22.0, 2.0, "D#2", ["F#2", "A2", "B2", "D#3"]),        # Bar 5b: B7/D#（切肤悲壮！）
    (24.0, 4.0, "C2", ["G2", "B2", "C3", "E3"]),           # Bar 6: Cmaj7
    (28.0, 2.0, "B1", ["F#2", "A2", "B2", "D3"]),          # Bar 7a: Bm7
    (30.0, 2.0, "E1", ["G2", "B2", "D3", "E3"]),           # Bar 7b: Em7
    (32.0, 2.0, "A1", ["E2", "G2", "C3", "E3"]),           # Bar 8a: Am7
    (34.0, 2.0, "G1", ["G2", "B2", "D3", "G3"]),           # Bar 8b: G
    (36.0, 2.0, "F#1", ["F#2", "A2", "C3", "E3"]),         # Bar 9a: F#m7b5
    (38.0, 2.0, "B1", ["F#2", "A2", "B2", "D#3"]),         # Bar 9b: B7
    (40.0, 2.0, "C2", ["G2", "C3", "E3", "G3"]),           # Bar 10a: C
    (42.0, 2.0, "A1", ["E2", "G2", "C3", "E3"]),           # Bar 10b: Am7
    (44.0, 2.0, "B1", ["F#2", "A2", "B2", "E3"]),          # Bar 11a: B7sus4
    (46.0, 2.0, "B1", ["F#2", "A2", "B2", "D#3"]),         # Bar 11b: B7

    # Bridge B: 咬紧牙关，低音半音阶逆冲破晓！（0:30 - 0:40）
    (48.0, 2.0, "C2", ["G2", "B2", "C3", "E3"]),           # Bar 12a: Cmaj7
    (50.0, 2.0, "C2", ["F#2", "A2", "C3", "D3"]),          # Bar 12b: D/C
    (52.0, 2.0, "B1", ["F#2", "A2", "B2", "D3"]),          # Bar 13a: Bm7
    (54.0, 2.0, "E1", ["G2", "B2", "D3", "E3"]),           # Bar 13b: Em7
    (56.0, 1.0, "A1", ["E2", "G2", "C3", "E3"]),           # Bar 14a: Am7
    (57.0, 1.0, "B1", ["G2", "B2", "D3", "G3"]),           # Bar 14b: G/B
    (58.0, 1.0, "C2", ["G2", "C3", "E3", "G3"]),           # Bar 14c: C
    (59.0, 1.0, "C#2", ["G2", "Bb2", "C#3", "E3"]),        # Bar 14d: C#dim7（撕裂拉升！）
    (60.0, 2.0, "D2", ["G2", "A2", "C3", "D3"]),           # Bar 15a: D7sus4
    (62.0, 2.0, "D2", ["F#2", "A2", "C3", "D3"]),          # Bar 15b: D7

    # Climax A': 逆风奋起！G 大调磅礴爆发（保留 B7/D# 的伤痕与血性）（0:40 - 1:00）
    (64.0, 4.0, "G1", ["G2", "B2", "D3", "G3"]),           # Bar 16: G
    (68.0, 2.0, "F#1", ["F#2", "A2", "D3", "F#3"]),        # Bar 17a: D/F#
    (70.0, 2.0, "D#2", ["F#2", "A2", "B2", "D#3"]),        # Bar 17b: B7/D#（含泪咬牙！）
    (72.0, 2.0, "E1", ["G2", "B2", "D3", "E3"]),           # Bar 18a: Em7
    (74.0, 2.0, "D2", ["G2", "B2", "D3", "G3"]),           # Bar 18b: G/D
    (76.0, 2.0, "C2", ["G2", "C3", "E3", "G3"]),           # Bar 19a: C
    (78.0, 2.0, "B1", ["G2", "B2", "D3", "G3"]),           # Bar 19b: G/B
    (80.0, 2.0, "A1", ["E2", "G2", "C3", "E3"]),           # Bar 20a: Am7
    (82.0, 2.0, "F#1", ["F#2", "A2", "D3", "F#3"]),        # Bar 20b: D/F#
    (84.0, 2.0, "G1", ["G2", "B2", "D3", "G3"]),           # Bar 21a: G
    (86.0, 2.0, "D#2", ["F#2", "A2", "B2", "D#3"]),        # Bar 21b: B7/D#
    (88.0, 1.5, "E1", ["G2", "B2", "D3", "E3"]),           # Bar 22a: Em7
    (89.5, 0.5, "C2", ["G2", "C3", "E3", "G3"]),           # Bar 22b: C
    (90.0, 1.0, "D2", ["G2", "A2", "C3", "D3"]),           # Bar 22c: D7sus4
    (91.0, 1.0, "D2", ["F#2", "A2", "C3", "D3"]),          # Bar 22d: D7
    (92.0, 4.0, "C2", ["G2", "C3", "E3", "G3"]),           # Bar 23: C（沸腾延留）

    # Surge II & Resolve: 二次冲锋 → 战意长存的 G5 庄严定音（1:00 - 1:20）
    (96.0, 4.0, "E1", ["E2", "B2", "E3", "G3"]),           # Bar 24: Em
    (100.0, 4.0, "C2", ["C3", "G3", "C4", "E4"]),          # Bar 25: C
    (104.0, 2.0, "D2", ["D3", "A3", "D4", "F#4"]),         # Bar 26a: D
    (106.0, 2.0, "C2", ["C3", "G3", "C4", "E4"]),          # Bar 26b: C
    (108.0, 2.0, "B1", ["G2", "B2", "D3", "G3"]),          # Bar 27a: G/B
    (110.0, 2.0, "D2", ["F#2", "A2", "C3", "D3"]),         # Bar 27b: D7
    (112.0, 16.0, "G1", ["G2", "D3", "G3", "D4"]),         # Bar 28-31: 宽厚庄严 G5 开放五度！
]


# ==============================================================================
# 伴奏与分声部编曲（突出悲壮独奏、Spiccato 推进引擎、低铜管与交响打击乐）
# ==============================================================================
def build_arrangement_tracks(lead: Sequence[NoteEvent]) -> dict[str, List[NoteEvent]]:
    tracks: dict[str, List[NoteEvent]] = {
        "lead": list(lead),
        "piano": [],
        "violin_hi": [],
        "spiccato": [],
        "viola": [],
        "cello": [],
        "bass": [],
        "horn": [],
        "low_brass": [],
        "flute": [],
        "timpani": [],
        "snare": [],
    }

    for beat, dur, bass_name, tones in CHORDS:
        b_midi = n2m(bass_name)
        t_midis = [n2m(x) for x in tones]

        if beat < 16.0:
            # Intro: 沉重孤寂的钢琴低音钟摆脉冲 + 暗沉低音弦乐长音
            tracks["bass"].append(NoteEvent(beat, dur, b_midi, 0.56, 6))
            tracks["cello"].append(NoteEvent(beat, dur, b_midi + 12, 0.50, 5))
            # 像沉重的丧钟/倒计时落点（每 2 拍一声低音钢琴八度轻锤）
            for sub in np.arange(0.0, dur, 2.0):
                bt = beat + float(sub)
                tracks["piano"].append(NoteEvent(bt, 1.85, b_midi + 12, 0.50, 1))
                tracks["piano"].append(NoteEvent(bt, 1.85, b_midi + 24, 0.42, 1))
                if bt >= 8.0:
                    # 后半段低铜管像阴云缓慢压近
                    tracks["low_brass"].append(NoteEvent(bt, 1.9, b_midi + 12, 0.36, 8))
            if beat >= 12.0:
                tracks["timpani"].append(NoteEvent(12.0, 1.0, n2m("B1"), 0.38, 10))
                tracks["timpani"].append(NoteEvent(14.0, 1.0, n2m("B1"), 0.46, 10))
                tracks["timpani"].append(NoteEvent(15.0, 0.5, n2m("B1"), 0.52, 10))

        elif beat < 48.0:
            # A Minor (悲壮)：压抑而有痛感的脉冲低音 + 钢琴重音分解
            prog = (beat - 16.0) / 32.0
            tracks["bass"].append(NoteEvent(beat, dur, b_midi, 0.54 + 0.14 * prog, 6))
            tracks["cello"].append(NoteEvent(beat, dur, b_midi + 12, 0.56 + 0.16 * prog, 5))
            if beat >= 24.0:
                tracks["viola"].append(NoteEvent(beat, dur, t_midis[1], 0.42 + 0.14 * prog, 4))
            if beat >= 32.0:
                tracks["violin_hi"].append(NoteEvent(beat, dur, t_midis[-1] + 12, 0.36 + 0.14 * prog, 2))
                tracks["low_brass"].append(NoteEvent(beat, dur, b_midi + 12, 0.34 + 0.12 * prog, 8))

            # 沉重克制的钢琴悲歌脉冲（每拍低音/和弦呼应）
            steps = int(round(dur / 1.0))
            for s in range(steps):
                bt = beat + s * 1.0
                if s == 0:
                    tracks["piano"].append(NoteEvent(bt, 1.6, b_midi + 12, 0.52 + 0.10 * prog, 1))
                for m in t_midis[:3]:
                    tracks["piano"].append(NoteEvent(bt + (0.5 if s % 2 == 1 else 0.0), 0.9, m, 0.36 + 0.10 * prog, 1))

            # 心跳般的克制定音鼓脉冲（每隔 2 拍一声闷沉鼓击）
            for s in range(0, max(1, int(round(dur))), 2):
                tracks["timpani"].append(NoteEvent(beat + s, 0.8, max(31, b_midi + 12), 0.34 + 0.14 * prog, 10))

            # Bar 8 后轻轻加入一缕极克制的 Spiccato 弦乐暗涌
            if beat >= 32.0:
                n8 = int(round(dur * 2))
                for s in range(n8):
                    accent = 1.0 if s % 4 == 0 else (0.78 if s % 2 == 0 else 0.62)
                    tracks["spiccato"].append(NoteEvent(beat + s * 0.5, 0.35, b_midi + 24, (0.34 + 0.16 * prog) * accent, 3))

        elif beat < 64.0:
            # Bridge B (咬紧牙关蓄力 → 半音阶冲刺！)
            prog = (beat - 48.0) / 16.0
            tracks["bass"].append(NoteEvent(beat, dur, b_midi, 0.68 + 0.18 * prog, 6))
            tracks["cello"].append(NoteEvent(beat, dur, b_midi + 12, 0.70 + 0.16 * prog, 5))
            tracks["viola"].append(NoteEvent(beat, dur, t_midis[1], 0.58 + 0.18 * prog, 4))
            tracks["violin_hi"].append(NoteEvent(beat, dur, t_midis[-1] + 12, 0.52 + 0.22 * prog, 2))
            tracks["low_brass"].append(NoteEvent(beat, dur, b_midi + 12, 0.48 + 0.22 * prog, 8))

            # 急促咬牙的 8 分 Spiccato 弦乐推进引擎！
            n8 = int(round(dur * 2))
            for s in range(n8):
                bt = beat + s * 0.5
                if bt >= 63.0:  # 最后一拍悬崖式呼吸，让弱起 D4-G4 撕开天幕！
                    break
                accent = 1.0 if s % 4 == 0 else (0.85 if s % 2 == 0 else 0.70)
                tracks["spiccato"].append(NoteEvent(bt, 0.32, b_midi + 24, (0.56 + 0.24 * prog) * accent, 3))
                if bt >= 56.0:
                    tracks["spiccato"].append(NoteEvent(bt, 0.32, t_midis[1] + 12, (0.48 + 0.22 * prog) * accent, 3))

            # 钢琴强力推进八度低音
            for s in range(max(1, int(round(dur)))):
                bt = beat + s
                if bt >= 63.0:
                    break
                tracks["piano"].append(NoteEvent(bt, 0.85, b_midi, 0.62 + 0.20 * prog, 1))
                tracks["piano"].append(NoteEvent(bt, 0.85, b_midi + 12, 0.56 + 0.18 * prog, 1))
                for m in t_midis[:3]:
                    tracks["piano"].append(NoteEvent(bt + 0.5, 0.45, m, 0.48 + 0.16 * prog, 1))

            # 交响定音鼓与原声军鼓行进渐强！
            for s in range(max(1, int(round(dur * 2)))):
                bt = beat + s * 0.5
                if bt >= 63.0:
                    break
                if bt >= 56.0 or s % 2 == 0:
                    tracks["timpani"].append(NoteEvent(bt, 0.4, max(31, b_midi + 12), 0.44 + 0.34 * prog, 10))
                if bt >= 54.0:
                    sv = 0.22 + 0.48 * ((bt - 54.0) / 9.0)
                    tracks["snare"].append(NoteEvent(bt, 0.12, 38, sv * (1.0 if s % 2 == 0 else 0.72), 11))

        elif beat < 112.0:
            # Climax A' & Surge II: 全乐队破晓逆风奋起！（0:40 - 1:10）
            is_s2 = beat >= 96.0
            v_hi = 0.90 if is_s2 else 0.86
            tracks["bass"].append(NoteEvent(beat, dur, b_midi, v_hi * 0.88, 6))
            tracks["cello"].append(NoteEvent(beat, dur, b_midi + 12, v_hi * 0.86, 5))
            tracks["viola"].append(NoteEvent(beat, dur, t_midis[1], v_hi * 0.74, 4))
            tracks["violin_hi"].append(NoteEvent(beat, dur, t_midis[-1] + 12, v_hi * 0.62, 2))
            # 温暖厚实的低铜管长音托住史诗重量
            tracks["low_brass"].append(NoteEvent(beat, dur, b_midi + 12, v_hi * 0.72, 8))
            tracks["low_brass"].append(NoteEvent(beat, dur, t_midis[0] + 12, v_hi * 0.56, 8))

            # 澎湃不停歇的 3+3+2 / 8 分推进弦乐引擎！
            n8 = int(round(dur * 2))
            for s in range(n8):
                bt = beat + s * 0.5
                mod = s % 8
                accent = 1.05 if mod in (0, 3, 6) else 0.72
                tracks["spiccato"].append(NoteEvent(bt, 0.30, b_midi + 24, v_hi * 0.68 * accent, 3))
                tracks["spiccato"].append(NoteEvent(bt, 0.30, t_midis[1] + 12, v_hi * 0.52 * accent, 3))

            # 钢琴宏大八度 + 切分和弦
            for s in range(n8):
                bt = beat + s * 0.5
                if s % 2 == 0:
                    tracks["piano"].append(NoteEvent(bt, 0.85, b_midi, v_hi * 0.70, 1))
                    tracks["piano"].append(NoteEvent(bt, 0.85, b_midi + 12, v_hi * 0.64, 1))
                else:
                    for m in t_midis[:3]:
                        tracks["piano"].append(NoteEvent(bt, 0.42, m + 12, v_hi * 0.48, 1))

            # 交响定音鼓 + 紧凑军鼓冲锋行进
            for s in range(n8):
                bt = beat + s * 0.5
                mod = s % 8
                if mod in (0, 3, 6):
                    tracks["timpani"].append(NoteEvent(bt, 0.45, max(31, b_midi + 12), v_hi * 0.72, 10))
                if mod in (2, 6):
                    tracks["snare"].append(NoteEvent(bt, 0.14, 38, v_hi * 0.52, 11))
                elif mod in (5, 7) and is_s2:
                    tracks["snare"].append(NoteEvent(bt, 0.12, 38, v_hi * 0.36, 11))

        else:
            # Resolve: 宽厚庄严 G5 全乐队开放五度战意定音（1:10 - 1:20）
            tracks["bass"].append(NoteEvent(beat, 12.0, n2m("G1"), 0.88, 6))
            tracks["cello"].append(NoteEvent(beat, 12.0, n2m("G2"), 0.90, 5))
            tracks["cello"].append(NoteEvent(beat, 12.0, n2m("D3"), 0.78, 5))
            tracks["viola"].append(NoteEvent(beat, 12.0, n2m("G3"), 0.82, 4))
            tracks["violin_hi"].append(NoteEvent(beat, 12.0, n2m("D5"), 0.76, 2))
            tracks["low_brass"].append(NoteEvent(beat, 11.0, n2m("G2"), 0.86, 8))
            tracks["low_brass"].append(NoteEvent(beat, 11.0, n2m("D3"), 0.78, 8))
            tracks["piano"].append(NoteEvent(beat, 12.0, n2m("G1"), 0.88, 1))
            tracks["piano"].append(NoteEvent(beat, 12.0, n2m("D2"), 0.80, 1))
            tracks["piano"].append(NoteEvent(beat, 12.0, n2m("G2"), 0.82, 1))
            tracks["piano"].append(NoteEvent(beat, 12.0, n2m("D3"), 0.76, 1))
            tracks["piano"].append(NoteEvent(beat, 12.0, n2m("G3"), 0.78, 1))
            tracks["timpani"].append(NoteEvent(beat, 3.0, n2m("G2"), 0.96, 10))
            tracks["timpani"].append(NoteEvent(beat + 8.0, 3.0, n2m("G2"), 0.42, 10))

    # 圆号群：悲壮呼应 + 奋起壮阔长音
    horn_lines: List[Tuple[float, float, str, float]] = [
        # Statement A 后半悲怆叹息
        (24.0, 4.0, "G3", 0.44),
        (28.0, 2.0, "F#3", 0.46),
        (30.0, 2.0, "G3", 0.46),
        (32.0, 4.0, "E3", 0.50),
        (36.0, 2.0, "A3", 0.54),
        (38.0, 2.0, "B3", 0.58),
        (40.0, 4.0, "C4", 0.58),
        (44.0, 4.0, "B3", 0.64),
        # Bridge B 撕云而出
        (48.0, 4.0, "E4", 0.68),
        (52.0, 4.0, "D4", 0.70),
        (56.0, 2.0, "C4", 0.74),
        (58.0, 2.0, "E4", 0.78),
        (60.0, 3.0, "D4", 0.84),
        # Climax A' 英雄号角齐鸣（对位支撑）
        (64.0, 4.0, "G3", 0.82), (64.0, 4.0, "D4", 0.78),
        (68.0, 2.0, "A3", 0.78), (70.0, 2.0, "B3", 0.84),
        (72.0, 2.0, "B3", 0.80), (74.0, 2.0, "G3", 0.76),
        (76.0, 2.0, "G3", 0.82), (78.0, 2.0, "D4", 0.78),
        (80.0, 2.0, "C4", 0.80), (82.0, 2.0, "D4", 0.82),
        (84.0, 2.0, "D4", 0.84), (86.0, 2.0, "B3", 0.86),
        (88.0, 2.0, "B3", 0.82), (90.0, 2.0, "D4", 0.84),
        (92.0, 4.0, "C4", 0.80),
        # Surge II & Resolve
        (96.0, 4.0, "B3", 0.86), (100.0, 4.0, "C4", 0.88),
        (104.0, 4.0, "D4", 0.90), (108.0, 4.0, "D4", 0.88),
        (112.0, 11.0, "G3", 0.90), (112.0, 11.0, "D4", 0.88), (112.0, 11.0, "G4", 0.82),
    ]
    for b, d, n, v in horn_lines:
        tracks["horn"].append(NoteEvent(b, d, n2m(n), v, 7))

    # 长笛：奋起段高光穿透
    for ev in lead:
        if ev.beat >= 63.0:
            tracks["flute"].append(NoteEvent(ev.beat, ev.dur, ev.midi, ev.vel * 0.62, 9))

    return tracks


# ==============================================================================
# MIDI 导出（SMF Type 1 多轨）
# ==============================================================================
def vlq(value: int) -> bytes:
    out = [value & 0x7F]
    value >>= 7
    while value:
        out.append((value & 0x7F) | 0x80)
        value >>= 7
    return bytes(reversed(out))


def write_midi(path: pathlib.Path, tracks: dict[str, List[NoteEvent]]) -> None:
    ppq = 480
    meta_events: List[Tuple[int, bytes]] = [
        (0, b"\xFF\x03" + vlq(len("001-E v3".encode("utf-8"))) + b"001-E v3"),
        (0, b"\xFF\x51\x03" + struct.pack(">I", round(60_000_000 / BPM))[1:]),
        (0, b"\xFF\x58\x04\x04\x02\x18\x08"),
        (0, b"\xFF\x59\x02\x01\x01"),  # 1 sharp (E minor starting key)
        (round(64.0 * ppq), b"\xFF\x59\x02\x01\x00"),  # G major at Bar 16
    ]
    # Note: Percussion snare uses GM ch 9
    program_map = {
        "lead": (0, 40, "Lead Melody (Cello->Violin)"),
        "piano": (1, 0, "Grand Piano"),
        "violin_hi": (2, 48, "Strings High"),
        "spiccato": (3, 45, "Strings Spiccato Drive"),
        "viola": (4, 41, "Viola"),
        "cello": (5, 42, "Cello"),
        "bass": (6, 43, "Contrabass"),
        "horn": (7, 60, "French Horn"),
        "low_brass": (8, 57, "Low Brass (Trombone/Tuba)"),
        "flute": (10, 73, "Flute"),
        "timpani": (11, 47, "Timpani"),
        "snare": (9, 0, "Orchestral Snare"),
    }

    def encode_track(events: List[Tuple[int, bytes]]) -> bytes:
        events_sorted = sorted(events, key=lambda x: x[0])
        buf = bytearray()
        prev = 0
        for tick, msg in events_sorted:
            buf.extend(vlq(max(0, tick - prev)))
            buf.extend(msg)
            prev = tick
        buf.extend(vlq(0) + b"\xFF\x2F\x00")
        return b"MTrk" + struct.pack(">I", len(buf)) + bytes(buf)

    chunks = [encode_track(meta_events)]
    for key, (ch, prog, label) in program_map.items():
        evs: List[Tuple[int, bytes]] = [(0, b"\xFF\x03" + vlq(len(label)) + label.encode("ascii"))]
        if ch != 9:
            evs.append((0, bytes([0xC0 | ch, prog])))
        for ne in tracks[key]:
            s_tick = max(0, round(ne.beat * ppq))
            e_tick = max(s_tick + 10, round((ne.beat + ne.dur * 0.94) * ppq))
            vel = max(1, min(127, round(ne.vel * 122)))
            evs.append((s_tick, bytes([0x90 | ch, ne.midi, vel])))
            evs.append((e_tick, bytes([0x80 | ch, ne.midi, 0])))
        chunks.append(encode_track(evs))

    header = b"MThd" + struct.pack(">IHHH", 6, 1, len(chunks), ppq)
    path.write_bytes(header + b"".join(chunks))


# ==============================================================================
# 高质感纯 NumPy 交响声学近似合成
# ==============================================================================
def place_stereo(buf: np.ndarray, start_s: float, sig: np.ndarray, gain: float, pan: float) -> None:
    a = int(round(start_s * RATE))
    if a >= buf.shape[0]:
        return
    if a < 0:
        sig = sig[-a:]
        a = 0
    b = min(buf.shape[0], a + len(sig))
    if b <= a:
        return
    ang = (pan + 1.0) * math.pi * 0.25
    buf[a:b, 0] += sig[: b - a] * (gain * math.cos(ang))
    buf[a:b, 1] += sig[: b - a] * (gain * math.sin(ang))


def synth_piano(midi: int, dur_s: float, vel: float, rng: np.random.Generator, dark: bool = False) -> np.ndarray:
    tail = 1.4 if midi < 56 else 0.95
    length = dur_s + tail
    t = np.arange(int(round(length * RATE)), dtype=np.float64) / RATE
    f0 = m2hz(midi)
    inharm = 0.00022 if midi < 56 else 0.00048
    brightness = (0.58 if dark else 1.0) * (0.45 + 0.78 * vel)
    decay_main = 2.6 if midi < 48 else (1.9 if midi < 64 else 1.25)

    sig = np.zeros_like(t)
    max_h = min(10, int(0.44 * RATE / f0))
    for h in range(1, max_h + 1):
        fh = f0 * h * math.sqrt(1.0 + inharm * h * h)
        amp = (1.0 / (h ** (1.48 if dark else 1.26))) * (brightness ** (0.34 * (h - 1)))
        d = decay_main / (1.0 + 0.42 * (h - 1))
        detune = 0.00045 if h <= 3 else 0.00025
        sig += amp * (0.62 * np.sin(2.0 * np.pi * fh * t) + 0.38 * np.sin(2.0 * np.pi * fh * (1.0 + detune) * t + rng.uniform(0, 0.25))) * np.exp(-t / d)

    hn = min(len(t), int(0.018 * RATE))
    noise = np.convolve(rng.standard_normal(hn), np.ones(12) / 12.0, mode="same")
    sig[:hn] += noise * np.exp(-t[:hn] / 0.0045) * (0.055 * vel)

    env = 1.0 - np.exp(-t / (0.007 if dark else 0.0038))
    rm = t > dur_s
    env[rm] *= np.exp(-(t[rm] - dur_s) / (tail * 0.40))
    fn = min(len(t), int(0.07 * RATE))
    env[-fn:] *= np.linspace(1.0, 0.0, fn)
    return sig * env * vel * 0.40


def synth_strings(midi: int, dur_s: float, vel: float, rng: np.random.Generator, role: str, spiccato: bool = False) -> np.ndarray:
    if spiccato:
        att, rel = 0.016, 0.14
        length = dur_s + rel
    else:
        att = {"violin": 0.18, "viola": 0.22, "cello": 0.24, "bass": 0.28, "solo_cello": 0.14}[role]
        rel = {"violin": 0.50, "viola": 0.55, "cello": 0.62, "bass": 0.70, "solo_cello": 0.44}[role]
        length = dur_s + rel

    t = np.arange(int(round(length * RATE)), dtype=np.float64) / RATE
    f0 = m2hz(midi)
    if role == "solo_cello":
        detunes = (0.0,)
        vib_rate, vib_d_max, slope = 5.3, 0.0042, 1.32
    else:
        detunes = {
            "violin": (-0.0046, -0.0014, 0.0017, 0.0048),
            "viola": (-0.0036, 0.0, 0.0038),
            "cello": (-0.0032, 0.0005, 0.0034),
            "bass": (-0.0022, 0.0023),
        }[role]
        vib_rate = {"violin": 5.6, "viola": 5.2, "cello": 4.9, "bass": 4.3}[role]
        vib_d_max = 0.0 if spiccato else (0.0010 if role == "bass" else 0.0030)
        slope = {"violin": 1.30, "viola": 1.46, "cello": 1.48, "bass": 1.62}[role]

    vib_depth = vib_d_max * np.clip((t - 0.25) / 0.42, 0.0, 1.0)
    max_h = min(15, int(0.32 * RATE / f0))

    sig = np.zeros_like(t)
    for dt_c in detunes:
        vib = vib_depth * np.sin(2.0 * np.pi * vib_rate * t + rng.uniform(0, 6.28))
        inst_f = f0 * (1.0 + dt_c) * (1.0 + vib)
        ph = 2.0 * np.pi * np.cumsum(inst_f) / RATE + rng.uniform(0, 6.28)
        voice = np.zeros_like(t)
        for h in range(1, max_h + 1):
            roll = 1.0 / (h ** slope)
            if h > 7:
                roll *= math.exp(-0.20 * (h - 7))
            voice += roll * np.sin(ph * h)
        sig += voice
    sig /= len(detunes)

    if spiccato:
        # 紧促有力的起弓擦弦咬合力
        rosin = np.convolve(rng.standard_normal(min(len(t), int(0.025 * RATE))), np.ones(8) / 8.0, mode="same")
        sig[: len(rosin)] += rosin * np.exp(-t[: len(rosin)] / 0.008) * 0.14
        env = np.minimum(1.0, (t / att) ** 1.1) * np.exp(-t / 0.19)
    else:
        env = np.minimum(1.0, (t / att) ** 1.25)
        env *= 0.88 + 0.14 * np.sin(np.pi * np.clip(t / max(dur_s, 0.2), 0.0, 1.0))
        rm = t > dur_s
        env[rm] *= np.exp(-(t[rm] - dur_s) / (rel * 0.36))

    fn = min(len(t), int(0.05 * RATE))
    env[-fn:] *= np.linspace(1.0, 0.0, fn)
    return sig * env * vel * (0.32 if spiccato else 0.36)


def synth_brass(midi: int, dur_s: float, vel: float, rng: np.random.Generator, low: bool = False) -> np.ndarray:
    """圆号（温暖抒情）与低铜管（厚重庄严长号/大号底座，绝不刺耳合成感）。"""
    att = 0.20 if not low else 0.16
    rel = 0.52
    length = dur_s + rel
    t = np.arange(int(round(length * RATE)), dtype=np.float64) / RATE
    f0 = m2hz(midi)
    bloom = np.clip((t - 0.02) / 0.36, 0.0, 1.0) * (0.45 + 0.55 * vel)
    max_h = min(11, int(0.30 * RATE / f0))

    sig = np.zeros_like(t)
    detunes = (-0.0020, 0.0021) if not low else (-0.0014, 0.0, 0.0016)
    slope = 1.42 if not low else 1.32
    for dt_c in detunes:
        ph = 2.0 * np.pi * f0 * (1.0 + dt_c) * t + rng.uniform(0, 6.28)
        voice = np.zeros_like(t)
        for h in range(1, max_h + 1):
            base = 1.0 / (h ** slope)
            dyn = (0.36 + 0.64 * bloom) ** (0.58 * (h - 1))
            voice += base * dyn * np.sin(ph * h)
        sig += voice
    sig /= len(detunes)

    env = 1.0 - np.exp(-t / att)
    rm = t > dur_s
    env[rm] *= np.exp(-(t[rm] - dur_s) / (rel * 0.36))
    fn = min(len(t), int(0.07 * RATE))
    env[-fn:] *= np.linspace(1.0, 0.0, fn)
    return sig * env * vel * (0.31 if low else 0.33)


def synth_flute(midi: int, dur_s: float, vel: float, rng: np.random.Generator) -> np.ndarray:
    att, rel = 0.075, 0.28
    t = np.arange(int(round((dur_s + rel) * RATE)), dtype=np.float64) / RATE
    f0 = m2hz(midi)
    vib = 0.0028 * np.clip((t - 0.22) / 0.35, 0.0, 1.0) * np.sin(2.0 * np.pi * 5.4 * t)
    ph = 2.0 * np.pi * np.cumsum(f0 * (1.0 + vib)) / RATE
    sig = 0.78 * np.sin(ph) + 0.17 * np.sin(ph * 2.0) + 0.05 * np.sin(ph * 3.0)
    breath = np.convolve(rng.standard_normal(len(t)), np.ones(16) / 16.0, mode="same")
    sig += breath * np.exp(-t / 0.08) * 0.036
    env = 1.0 - np.exp(-t / att)
    rm = t > dur_s
    env[rm] *= np.exp(-(t[rm] - dur_s) / (rel * 0.35))
    fn = min(len(t), int(0.05 * RATE))
    env[-fn:] *= np.linspace(1.0, 0.0, fn)
    return sig * env * vel * 0.28


def synth_timpani(midi: int, vel: float, rng: np.random.Generator) -> np.ndarray:
    dur = 2.4
    t = np.arange(int(round(dur * RATE)), dtype=np.float64) / RATE
    f0 = m2hz(midi) * (1.0 + 0.022 * np.exp(-t / 0.042))
    ph = 2.0 * np.pi * np.cumsum(f0) / RATE
    sig = (
        0.88 * np.sin(ph) * np.exp(-t / 0.95)
        + 0.34 * np.sin(ph * 1.50) * np.exp(-t / 0.45)
        + 0.15 * np.sin(ph * 1.98) * np.exp(-t / 0.26)
        + 0.06 * np.sin(ph * 2.44) * np.exp(-t / 0.14)
    )
    thump = np.convolve(rng.standard_normal(len(t)), np.ones(42) / 42.0, mode="same")
    sig += thump * np.exp(-t / 0.028) * 0.24
    env = 1.0 - np.exp(-t / 0.006)
    return sig * env * vel * 0.56


def synth_orchestral_snare(vel: float, rng: np.random.Generator) -> np.ndarray:
    """克制紧凑的交响原声军鼓（非电子鼓），用于绝境蓄力与行进奋起。"""
    dur = 0.24
    t = np.arange(int(round(dur * RATE)), dtype=np.float64) / RATE
    body = np.sin(2.0 * np.pi * 195.0 * t * (1.0 + 0.08 * np.exp(-t / 0.012))) * np.exp(-t / 0.032)
    raw = rng.standard_normal(len(t))
    wire = (np.convolve(raw, np.ones(4) / 4.0, mode="same") - np.convolve(raw, np.ones(22) / 22.0, mode="same"))
    sig = 0.38 * body + 0.72 * wire * np.exp(-t / 0.055)
    env = 1.0 - np.exp(-t / 0.002)
    return sig * env * vel * 0.26


def synth_cymbal_swell(dur_s: float, vel: float, rng: np.random.Generator) -> np.ndarray:
    n = int(round((dur_s + 2.6) * RATE))
    t = np.arange(n, dtype=np.float64) / RATE
    noise = rng.standard_normal(n)
    shimmer = np.convolve(noise, np.ones(4) / 4.0, mode="same") - np.convolve(noise, np.ones(32) / 32.0, mode="same")
    swell = np.where(t < dur_s, (t / dur_s) ** 2.3, np.exp(-(t - dur_s) / 1.05))
    return shimmer * swell * vel * 0.14


def synth_crash(vel: float, rng: np.random.Generator) -> np.ndarray:
    dur = 3.2
    t = np.arange(int(round(dur * RATE)), dtype=np.float64) / RATE
    raw = rng.standard_normal(len(t))
    shimmer = np.convolve(raw, np.ones(3) / 3.0, mode="same") - np.convolve(raw, np.ones(28) / 28.0, mode="same")
    env = (1.0 - np.exp(-t / 0.010)) * np.exp(-t / 0.85)
    return shimmer * env * vel * 0.16


def build_hall_ir(rng: np.random.Generator) -> np.ndarray:
    ir_len = int(2.2 * RATE)
    t = np.arange(ir_len, dtype=np.float64) / RATE
    ir = np.zeros((ir_len, 2), dtype=np.float64)
    for sec, gl, gr in [
        (0.016, 0.34, 0.18), (0.023, 0.16, 0.33),
        (0.036, 0.26, 0.22), (0.051, 0.20, 0.27),
        (0.072, 0.16, 0.14), (0.088, 0.12, 0.18),
    ]:
        idx = int(sec * RATE)
        ir[idx, 0] += gl
        ir[idx, 1] += gr
    low_env = np.exp(-t / 0.66) * np.clip(t / 0.030, 0.0, 1.0)
    hi_env = np.exp(-t / 0.30) * np.clip(t / 0.042, 0.0, 1.0)
    for ch in range(2):
        raw = rng.standard_normal(ir_len)
        warm = np.convolve(raw, np.ones(16) / 16.0, mode="same")
        clean_warm = warm - np.convolve(warm, np.ones(240) / 240.0, mode="same")
        air = np.convolve(raw, np.ones(5) / 5.0, mode="same") - warm
        ir[:, ch] += 0.24 * clean_warm * low_env + 0.08 * air * hi_env
    norm = np.sqrt(np.mean(ir ** 2) * ir_len) * 2.15
    return ir / max(norm, 1e-6)


def fft_convolve_stereo(sig: np.ndarray, ir: np.ndarray) -> np.ndarray:
    n_out = sig.shape[0] + ir.shape[0] - 1
    n_fft = 1 << (n_out - 1).bit_length()
    out = np.zeros((sig.shape[0], 2), dtype=np.float64)
    for ch in range(2):
        y = np.fft.irfft(np.fft.rfft(sig[:, ch], n=n_fft) * np.fft.rfft(ir[:, ch], n=n_fft), n=n_fft)
        out[:, ch] = y[: sig.shape[0]]
    return out


def write_wav_s16(path: pathlib.Path, audio: np.ndarray) -> None:
    clipped = np.clip(audio, -0.9999, 0.9999)
    pcm = np.round(clipped * 32767.0).astype("<i2")
    nch = 1 if audio.ndim == 1 else audio.shape[1]
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(nch)
        wf.setsampwidth(2)
        wf.setframerate(RATE)
        wf.writeframes(pcm.tobytes())


def render_lead_wav(path: pathlib.Path, lead: Sequence[NoteEvent]) -> None:
    mono = np.zeros(N_SAMPLES, dtype=np.float64)
    for ev in lead:
        s_start = ev.beat * BEAT
        dur_s = ev.dur * BEAT
        t = np.arange(int(round((dur_s + 0.12) * RATE)), dtype=np.float64) / RATE
        f0 = m2hz(ev.midi)
        ph = 2.0 * np.pi * f0 * t
        tone = 0.78 * np.sin(ph) + 0.18 * np.sin(ph * 2.0) * np.exp(-t / 0.85) + 0.06 * np.sin(ph * 3.0) * np.exp(-t / 0.40)
        env = 1.0 - np.exp(-t / 0.010)
        rm = t > dur_s * 0.94
        env[rm] *= np.exp(-(t[rm] - dur_s * 0.94) / 0.04)
        fn = min(len(t), int(0.025 * RATE))
        env[-fn:] *= np.linspace(1.0, 0.0, fn)
        sig = tone * env * (0.45 + 0.45 * ev.vel)
        a = int(round(s_start * RATE))
        b = min(N_SAMPLES, a + len(sig))
        if b > a:
            mono[a:b] += sig[: b - a]
    peak = float(np.max(np.abs(mono)))
    if peak > 0:
        mono *= 0.72 / peak
    write_wav_s16(path, mono)


def render_sketch_mp3(out_wav: pathlib.Path, out_mp3: pathlib.Path, tracks: dict[str, List[NoteEvent]]) -> None:
    rng = np.random.default_rng(2026121903)
    dry_close = np.zeros((N_SAMPLES, 2), dtype=np.float64)
    dry_room = np.zeros((N_SAMPLES, 2), dtype=np.float64)

    # 钢琴（按段落拉开悲壮克制 vs 奋起爆发动态）
    for ev in tracks["piano"]:
        sec_gain = 0.34 if ev.beat < 16.0 else (0.48 if ev.beat < 48.0 else (0.68 if ev.beat < 64.0 else 0.96))
        sig = synth_piano(ev.midi, ev.dur * BEAT, ev.vel, rng, dark=(ev.beat < 48.0))
        pan = float(np.clip((ev.midi - 58) / 38.0 * 0.32, -0.32, 0.32))
        place_stereo(dry_close, ev.beat * BEAT + rng.uniform(-0.004, 0.004), sig, sec_gain, pan)

    # 铺底弦乐（绝境压低留白、破晓全面绽放！）
    for key, role, pan, base_gain in [
        ("violin_hi", "violin", -0.44, 0.68),
        ("viola", "viola", 0.12, 0.60),
        ("cello", "cello", 0.38, 0.80),
        ("bass", "bass", 0.48, 0.82),
    ]:
        for ev in tracks[key]:
            if ev.beat < 16.0:
                sec = 0.36
            elif ev.beat < 48.0:
                sec = 0.46 + 0.16 * ((ev.beat - 16.0) / 32.0)
            elif ev.beat < 63.0:
                sec = 0.62 + 0.30 * ((ev.beat - 48.0) / 15.0)
            else:
                sec = 1.18
            place_stereo(dry_room, ev.beat * BEAT + rng.uniform(-0.008, 0.010), synth_strings(ev.midi, ev.dur * BEAT, ev.vel, rng, role=role), base_gain * sec, pan)

    # 紧迫推进 Spiccato 弦乐引擎（蓄力渐强，破晓全开！）
    for ev in tracks["spiccato"]:
        role = "viola" if ev.midi < 60 else "violin"
        pan = -0.30 if role == "violin" else 0.30
        if ev.beat < 48.0:
            sec = 0.42
        elif ev.beat < 63.0:
            sec = 0.56 + 0.40 * ((ev.beat - 48.0) / 15.0)
        else:
            sec = 1.18
        place_stereo(dry_room, ev.beat * BEAT, synth_strings(ev.midi, ev.dur * BEAT, ev.vel, rng, role=role, spiccato=True), 0.82 * sec, pan)

    # 核心主旋律（绝境孤绝清晰 → 蓄力拉高 → 破晓雷霆穿透！）
    for ev in tracks["lead"]:
        t0 = ev.beat * BEAT
        dur_s = ev.dur * BEAT
        if ev.beat < 15.0:
            # Intro: 孤寂窒息中的颤抖碎片
            place_stereo(dry_close, t0, synth_piano(ev.midi, dur_s, ev.vel * 0.72, rng, dark=True), 0.68, -0.04)
            place_stereo(dry_room, t0, synth_strings(ev.midi - 12, dur_s, ev.vel * 0.60, rng, role="solo_cello"), 0.66, 0.18)
        elif ev.beat < 47.0:
            # A Minor 悲壮：孤绝撕裂的独奏大提琴（前 4 小节）→ 含泪小提琴（后 4 小节）
            if ev.beat < 31.0:
                place_stereo(dry_room, t0, synth_strings(ev.midi - 12, dur_s, ev.vel * 0.86, rng, role="solo_cello"), 0.90, 0.14)
                place_stereo(dry_close, t0, synth_piano(ev.midi, dur_s, ev.vel * 0.64, rng, dark=True), 0.62, -0.06)
            else:
                place_stereo(dry_room, t0, synth_strings(ev.midi, dur_s, ev.vel * 0.88, rng, role="violin"), 0.92, -0.20)
                place_stereo(dry_room, t0, synth_strings(ev.midi - 12, dur_s, ev.vel * 0.62, rng, role="solo_cello"), 0.70, 0.16)
        elif ev.beat < 63.0:
            # Bridge B: 咬紧牙关蓄力！一路推向悬崖边
            rise = 0.78 + 0.34 * ((ev.beat - 47.0) / 16.0)
            place_stereo(dry_room, t0, synth_strings(ev.midi, dur_s, ev.vel * 0.94, rng, role="violin"), 1.00 * rise, -0.22)
            place_stereo(dry_close, t0, synth_piano(ev.midi, dur_s, ev.vel * 0.68, rng, dark=False), 0.68 * rise, -0.02)
            place_stereo(dry_room, t0, synth_brass(ev.midi - 12, dur_s, ev.vel * 0.54, rng, low=False), 0.58 * rise, -0.14)
        else:
            # Climax A' / Surge II / Resolve: 逆风奋起！全面爆发，穿透云层！
            place_stereo(dry_room, t0, synth_strings(ev.midi, dur_s, ev.vel, rng, role="violin"), 1.56, -0.22)
            place_stereo(dry_room, t0, synth_strings(ev.midi - 12, dur_s, ev.vel * 0.68, rng, role="viola"), 0.98, 0.14)
            place_stereo(dry_close, t0, synth_piano(ev.midi, dur_s, ev.vel * 0.66, rng, dark=False), 0.78, 0.0)

    # 圆号与低铜管（前半克制如乌云，0:40 后全铜管庄严吼鸣！）
    for ev in tracks["horn"]:
        sec = 0.42 if ev.beat < 48.0 else (0.58 + 0.28 * ((ev.beat - 48.0) / 15.0) if ev.beat < 63.0 else 1.24)
        place_stereo(dry_room, ev.beat * BEAT, synth_brass(ev.midi, ev.dur * BEAT, ev.vel, rng, low=False), 0.72 * sec, -0.20)
    for ev in tracks["low_brass"]:
        sec = 0.34 if ev.beat < 16.0 else (0.44 if ev.beat < 48.0 else (0.62 + 0.28 * ((ev.beat - 48.0) / 15.0) if ev.beat < 63.0 else 1.28))
        place_stereo(dry_room, ev.beat * BEAT, synth_brass(ev.midi, ev.dur * BEAT, ev.vel, rng, low=True), 0.66 * sec, 0.18)

    # 长笛（0:40 后高光穿透）
    for ev in tracks["flute"]:
        place_stereo(dry_room, ev.beat * BEAT, synth_flute(ev.midi, ev.dur * BEAT, ev.vel, rng), 0.96, 0.16)

    # 打击乐（前半闷沉心跳，0:40 起雷霆交响重击！）
    for ev in tracks["timpani"]:
        sec = 0.46 if ev.beat < 48.0 else (0.72 + 0.28 * ((ev.beat - 48.0) / 15.0) if ev.beat < 63.0 else 1.38)
        place_stereo(dry_room, ev.beat * BEAT, synth_timpani(ev.midi, ev.vel, rng), 0.92 * sec, -0.10)
    for ev in tracks["snare"]:
        sec = 0.72 if ev.beat < 63.0 else 1.20
        place_stereo(dry_room, ev.beat * BEAT, synth_orchestral_snare(ev.vel, rng), 0.78 * sec, 0.06)

    # 0:39.2 之前短暂悬崖收空，再于 0:40.0 雷霆破晓！
    # 对 dry_room 在 beat 63.0..63.95 (39.375s..39.97s) 乘一个短暂吸气包络，让 0:40 炸裂更彻底！
    a_dip = int(round(63.0 * BEAT * RATE))
    b_dip = int(round(63.95 * BEAT * RATE))
    dip_curve = np.linspace(0.55, 0.42, b_dip - a_dip)[:, None]
    dry_room[a_dip:b_dip] *= dip_curve
    dry_close[a_dip:b_dip] *= np.linspace(0.75, 0.58, b_dip - a_dip)[:, None]

    # 破晓吊镲渐强 + 奋起落地 + 二次冲锋 + 终局庄严撞镲
    place_stereo(dry_room, 58.0 * BEAT, synth_cymbal_swell(6.0 * BEAT, 0.96, rng), 0.92, 0.06)
    place_stereo(dry_room, 64.0 * BEAT, synth_crash(1.00, rng), 0.98, 0.0)
    place_stereo(dry_room, 96.0 * BEAT, synth_crash(0.78, rng), 0.80, 0.04)
    place_stereo(dry_room, 112.0 * BEAT, synth_crash(1.00, rng), 0.98, 0.0)

    # 音乐厅卷积混响（通透宏大、不发泥）
    ir = build_hall_ir(rng)
    wet = fft_convolve_stereo(dry_close * 0.22 + dry_room * 0.56, ir)
    mix = dry_close * 0.92 + dry_room * 0.78 + wet * 0.26

    # 首尾防爆音 + 庄严尾震自然衰减
    fade_in = int(0.05 * RATE)
    fade_out = int(3.8 * RATE)
    mix[:fade_in] *= np.linspace(0.0, 1.0, fade_in)[:, None]
    mix[-fade_out:] *= (np.linspace(1.0, 0.0, fade_out) ** 1.5)[:, None]

    # 纯线性增益保留完整史诗动态（绝不使用压缩/响度压平！）
    peak = float(np.max(np.abs(mix)))
    if peak > 0:
        mix *= 0.84 / peak  # 约 -1.5 dBFS True Peak 安全上限
    write_wav_s16(out_wav, mix)

    subprocess.run(
        ["ffmpeg", "-y", "-v", "error", "-i", str(out_wav), "-codec:a", "libmp3lame", "-b:a", "256k", "-ar", "48000", str(out_mp3)],
        check=True,
    )
    out_wav.unlink(missing_ok=True)


def main() -> None:
    out_dir = pathlib.Path(__file__).resolve().parent
    lead = build_core_lead_events()
    tracks = build_arrangement_tracks(lead)

    lead_wav = out_dir / "E-v3 - Lead.wav"
    midi_path = out_dir / "E-v3 - Sketch.mid"
    tmp_wav = out_dir / "_tmp_v3.wav"
    mp3_path = out_dir / "E-v3 - Desperate to Rising.mp3"

    render_lead_wav(lead_wav, lead)
    write_midi(midi_path, tracks)
    render_sketch_mp3(tmp_wav, mp3_path, tracks)

    print(f"已生成: {lead_wav.name} ({lead_wav.stat().st_size} bytes)")
    print(f"已生成: {midi_path.name} ({midi_path.stat().st_size} bytes)")
    print(f"已生成: {mp3_path.name} ({mp3_path.stat().st_size} bytes)")
    print(f"总时长: {DURATION:.2f}s | BPM: {BPM} | 小节数: {TOTAL_BARS} | 核心主旋律音数: 71 (校验通过)")


if __name__ == "__main__":
    main()

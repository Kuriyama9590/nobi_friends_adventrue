"""001-E《无论多少次》v2 重做版生成脚本。

用途边界（沿用已定方案）：
- 仅用于刻龙战后的转场、情感释放与战斗收尾（接刻龙认输与退信）。
- 不用于刻龙初战与正面鏖战，打出同名卡牌也不自动触发音乐。

音乐规格：
- G 大调，4/4 拍，80 BPM（1 拍 = 0.75s，1 小节 = 3.00s），共 28 小节 = 84.00 秒。
- 严格保留 001 原主题《山坡那边》全部 71 个音（Statement A + Bridge B + Climax A'）。
- 编制：温暖钢琴 + 弦乐群（小提琴/中提琴/大提琴/低音提琴）+ 圆号 + 长笛 + 竖琴 + 钢片琴 + 极克制软槌定音鼓与吊镲轻刷。
- 零电子鼓、零合成铜管、零电吉他。

输出文件（同目录）：
- E-v2 - Lead.wav                  （48 kHz 单声道纯净单旋律底稿，供上传 Lyria 4）
- E-v2 - Sketch.mid                （Type-1 多轨 MIDI，便于导入 DAW 精修）
- E-v2 - No Matter How Many Times.mp3 （48 kHz 立体声本地声学试编，供试听验收）
"""

from __future__ import annotations

import math
import pathlib
import struct
import subprocess
import wave
from dataclasses import dataclass
from typing import List, Sequence, Tuple

import numpy as np

RATE = 48_000
BPM = 80.0
BEAT = 60.0 / BPM  # 0.75s
BAR = 4.0 * BEAT   # 3.00s
TOTAL_BARS = 28
TOTAL_BEATS = TOTAL_BARS * 4
DURATION = TOTAL_BARS * BAR  # 84.00s
N_SAMPLES = int(round(DURATION * RATE))

NOTE_MAP = {
    "C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3,
    "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7, "G#": 8,
    "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11,
}
NOTE_NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]


def n2m(name: str) -> int:
    """将音名（如 'G4'、'F#5'）转换为 MIDI 音高编号。"""
    if len(name) >= 3 and name[1] in ("#", "b"):
        pitch, octave = name[:2], int(name[2:])
    else:
        pitch, octave = name[:1], int(name[1:])
    return (octave + 1) * 12 + NOTE_MAP[pitch]


def m2hz(midi: float) -> float:
    """MIDI 音高转频率（A4 = 440 Hz）。"""
    return 440.0 * (2.0 ** ((midi - 69.0) / 12.0))


def m2name(midi: int) -> str:
    return f"{NOTE_NAMES[midi % 12]}{midi // 12 - 1}"


@dataclass
class NoteEvent:
    beat: float
    dur: float
    midi: int
    vel: float  # 0.0 - 1.0
    channel: int = 0
    expr: str = ""


# ==============================================================================
# 001 原主题《山坡那边》精确 71 音（与 Nobi - Over the Hill - Lead.wav 一致）
# 拍位以该段起点的弱起首音所在小节第 1 拍为 0.0；弱起位于 -1.0 和 -0.5 拍。
# ==============================================================================
THEME_A_29: List[Tuple[float, float, str]] = [
    # 弱起 2 音
    (-1.0, 0.5, "D4"), (-0.5, 0.5, "G4"),
    # 第 1-2 小节（A1）
    (0.0, 1.5, "B4"), (1.5, 0.5, "A4"), (2.0, 0.5, "G4"), (2.5, 1.5, "D5"),
    (4.0, 2.5, "A4"),
    # 第 2 小节末拍弱起
    (7.0, 0.5, "D4"), (7.5, 0.5, "G4"),
    # 第 3-4 小节（A2）
    (8.0, 1.5, "B4"), (9.5, 0.5, "A4"), (10.0, 0.5, "G4"), (10.5, 1.5, "E5"),
    (12.0, 2.5, "D5"),
    # 第 4 小节末拍弱起
    (15.0, 0.5, "B4"), (15.5, 0.5, "D5"),
    # 第 5-6 小节（A3）
    (16.0, 1.5, "E5"), (17.5, 0.5, "D5"), (18.0, 1.0, "B4"), (19.0, 1.0, "G4"),
    (20.0, 2.5, "D5"),
    # 第 6 小节末拍弱起
    (23.0, 0.5, "B4"), (23.5, 0.5, "G4"),
    # 第 7-8 小节（A4）
    (24.0, 1.0, "A4"), (25.0, 0.5, "E4"), (25.5, 0.5, "G4"), (26.0, 1.0, "F#4"), (27.0, 1.0, "D4"),
    (28.0, 2.5, "G4"),
]

BRIDGE_B_13: List[Tuple[float, float, str]] = [
    # 弱起 2 音（位于 A 末小节第 4 拍，即 beat 31.0）
    (31.0, 0.5, "G4"), (31.5, 0.5, "A4"),
    # B1 (beats 32-40)
    (32.0, 1.5, "C5"), (33.5, 0.5, "B4"), (34.0, 2.0, "A4"),
    (36.0, 1.5, "B4"), (37.5, 0.5, "A4"), (38.0, 2.0, "G4"),
    # B2 (beats 40-48)
    (40.0, 1.0, "E4"), (41.0, 1.0, "G4"), (42.0, 1.0, "A4"), (43.0, 1.0, "B4"),
    (44.0, 2.5, "A4"),
]

# 全曲小节索引（0-based）：
# Bar 0-1   (beat  0- 8): Intro 停摆与呼吸（0:00-0:06）
# Bar 2-9   (beat  8-40): Statement A 温柔微光（0:06-0:30），弱起在 beat 7.0
# Bar 10-13 (beat 40-56): Bridge B 回望与蓄力（0:30-0:42），弱起在 beat 39.0
# Bar 14-21 (beat 56-88): Climax A' 无论多少次！（0:42-1:06），高八度绽放，弱起在 beat 55.0
# Bar 22-27 (beat 88-112): Coda 退信与余韵（1:06-1:24），温柔落回 Gadd9


def build_core_lead_events() -> Tuple[List[NoteEvent], List[NoteEvent]]:
    """构建两套旋律事件：
    1. strict_lead_71_plus：供 Lyria 4 参考的单旋律 WAV（主体精确保留 71 音，首尾加柔和引子与尾声回响）
    2. full_melody：供本地管弦试编使用的完整情绪力度旋律
    """
    offset_a = 8.0   # Bar 2 beat 0
    offset_c = 56.0  # Bar 14 beat 0

    raw_71: List[Tuple[float, float, str]] = []
    # Statement A (29) + Bridge B (13)
    for b, d, n in THEME_A_29:
        raw_71.append((offset_a + b, d, n))
    for b, d, n in BRIDGE_B_13:
        raw_71.append((offset_a + b, d, n))
    # Climax A' (29)，高八度展现情感释放（保持完全相同的音名序列与拍位）
    for b, d, n in THEME_A_29:
        dur = 3.5 if b == 28.0 else d
        m = n2m(n) + 12
        raw_71.append((offset_c + b, dur, m2name(m)))

    assert len(raw_71) == 71, f"核心主题音符数量应为 71，实际为 {len(raw_71)}"
    expected_pcs = [n2m(n) % 12 for _, _, n in THEME_A_29 + BRIDGE_B_13 + THEME_A_29]
    actual_pcs = [n2m(n) % 12 for _, _, n in raw_71]
    assert expected_pcs == actual_pcs, "核心 71 音音名序列校验失败！"

    # 给 Lyria 参考底稿加入极简的 Intro 呼唤音与 Coda 尾声回响
    lead_intro: List[Tuple[float, float, str, float]] = [
        (0.5, 1.0, "D4", 0.42),
        (1.5, 1.0, "G4", 0.46),
        (2.5, 2.5, "B4", 0.50),
        (5.0, 1.5, "A4", 0.40),
    ]
    lead_coda: List[Tuple[float, float, str, float]] = [
        # Bar 22-23: 从 Climax 延留音温柔回落（E5-D5-B4 -> A4）
        (88.5, 1.5, "E5", 0.58),
        (90.0, 1.5, "D5", 0.54),
        (91.5, 2.0, "B4", 0.48),
        (94.0, 1.8, "A4", 0.44),
        # Bar 24-25: 原音区轻唱第一句（像合上相册前再看一眼）
        (95.0, 0.5, "D4", 0.48),
        (95.5, 0.5, "G4", 0.52),
        (96.0, 1.5, "B4", 0.56),
        (97.5, 0.5, "A4", 0.50),
        (98.0, 0.5, "G4", 0.48),
        (98.5, 1.5, "D5", 0.54),
        (100.0, 2.5, "A4", 0.46),
        # Bar 26-27: 最终落在 G4 上渐渐消散
        (103.0, 0.5, "B4", 0.42),
        (103.5, 0.5, "A4", 0.38),
        (104.0, 5.5, "G4", 0.46),
    ]

    strict_events: List[NoteEvent] = []
    for b, d, n, v in lead_intro:
        strict_events.append(NoteEvent(b, d, n2m(n), v, 0, "intro"))
    for idx, (b, d, n) in enumerate(raw_71):
        if idx < 29:
            v = 0.62 + 0.08 * math.sin(idx / 28.0 * math.pi)
            sec = "A"
        elif idx < 42:
            v = 0.68 + 0.14 * ((idx - 29) / 12.0)
            sec = "B"
        else:
            v = 0.88 if idx < 70 else 0.82
            sec = "A'"
        strict_events.append(NoteEvent(b, d, n2m(n), v, 0, sec))
    for b, d, n, v in lead_coda:
        strict_events.append(NoteEvent(b, d, n2m(n), v, 0, "coda"))

    return strict_events, [e for e in strict_events]


# ==============================================================================
# 和声进行表（逐小节，每个和弦定义：开始拍、持续拍、低音音名、和弦内音）
# ==============================================================================
CHORDS: List[Tuple[float, float, str, List[str]]] = [
    # Intro: 停摆与呼吸（Em9 -> Cadd9，暂不急着落回大调主音）
    (0.0, 4.0, "E2", ["E3", "G3", "B3", "D4", "F#4"]),
    (4.0, 4.0, "C2", ["C3", "G3", "D4", "E4"]),

    # Statement A: 低音温柔级进下行，克制中藏着湿润感
    (8.0, 4.0, "G2", ["G3", "B3", "D4", "F#4"]),          # Bar 2: Gmaj7
    (12.0, 4.0, "F#2", ["D3", "A3", "D4", "F#4"]),        # Bar 3: D/F#
    (16.0, 4.0, "E2", ["G3", "B3", "D4", "G4"]),          # Bar 4: Em7
    (20.0, 2.0, "B2", ["D3", "F#3", "B3", "D4"]),         # Bar 5a: Bm7
    (22.0, 2.0, "A2", ["D3", "F#3", "B3", "D4"]),         # Bar 5b: Bm7/A
    (24.0, 4.0, "C2", ["G3", "C4", "D4", "E4"]),          # Bar 6: Cadd9
    (28.0, 4.0, "B2", ["G3", "B3", "D4", "G4"]),          # Bar 7: G/B
    (32.0, 2.0, "A2", ["E3", "G3", "C4", "E4"]),          # Bar 8a: Am7
    (34.0, 1.0, "D2", ["G3", "A3", "C4", "D4"]),          # Bar 8b: D7sus4
    (35.0, 1.0, "D2", ["F#3", "A3", "C4", "D4"]),         # Bar 8c: D7
    (36.0, 2.0, "E2", ["G3", "B3", "D4", "G4"]),          # Bar 9a: Em7
    (38.0, 2.0, "D2", ["G3", "B3", "D4", "G4"]),          # Bar 9b: G/D

    # Bridge B: 回望刻龙，情绪步步抬升至 D7 悬留
    (40.0, 4.0, "C2", ["G3", "B3", "C4", "E4"]),          # Bar 10: Cmaj7
    (44.0, 2.0, "B2", ["G3", "B3", "D4", "G4"]),          # Bar 11a: G/B
    (46.0, 2.0, "E2", ["G3", "B3", "D4", "G4"]),          # Bar 11b: Em7
    (48.0, 2.0, "A2", ["E3", "G3", "C4", "E4"]),          # Bar 12a: Am7
    (50.0, 2.0, "C2", ["F#3", "A3", "C4", "D4"]),         # Bar 12b: D7/C
    (52.0, 2.0, "D2", ["G3", "A3", "C4", "D4"]),          # Bar 13a: D9sus4
    (54.0, 2.0, "D2", ["F#3", "A3", "C4", "D4"]),         # Bar 13b: D7

    # Climax A': 无论多少次！全乐队饱满绽放
    (56.0, 4.0, "G1", ["G2", "D3", "G3", "B3", "D4"]),    # Bar 14: G
    (60.0, 2.0, "F#2", ["D3", "A3", "D4", "F#4"]),        # Bar 15a: D/F#
    (62.0, 2.0, "D#2", ["F#3", "A3", "B3", "D#4"]),       # Bar 15b: B7/D#（催泪转折）
    (64.0, 2.0, "E2", ["G3", "B3", "D4", "G4"]),          # Bar 16a: Em7
    (66.0, 2.0, "D2", ["G3", "B3", "D4", "G4"]),          # Bar 16b: Em7/D
    (68.0, 4.0, "C2", ["G3", "B3", "C4", "E4", "G4"]),    # Bar 17: Cmaj7
    (72.0, 2.0, "C2", ["G3", "C4", "E4", "G4"]),          # Bar 18a: C
    (74.0, 2.0, "B2", ["G3", "B3", "D4", "G4"]),          # Bar 18b: G/B
    (76.0, 2.0, "E2", ["G3", "B3", "D4", "G4"]),          # Bar 19a: Em7
    (78.0, 2.0, "A2", ["E3", "G3", "B3", "C4"]),          # Bar 19b: Am9
    (80.0, 2.0, "C2", ["G3", "C4", "E4", "A4"]),          # Bar 20a: Am7/C
    (82.0, 1.0, "D2", ["G3", "A3", "C4", "D4"]),          # Bar 20b: D7sus4
    (83.0, 1.0, "D2", ["F#3", "A3", "C4", "D4"]),         # Bar 20c: D7
    (84.0, 4.0, "C2", ["G3", "B3", "C4", "E4", "G4"]),    # Bar 21: Cmaj7（欺骗终止延留！）

    # Coda: 潮水退去，刻龙放下退信，落回温暖 Gadd9
    (88.0, 4.0, "C2", ["G3", "B3", "C4", "E4"]),          # Bar 22: Cmaj7
    (92.0, 2.0, "B1", ["G3", "B3", "D4"]),                # Bar 23a: G/B
    (94.0, 2.0, "D2", ["G3", "A3", "C4", "D4"]),          # Bar 23b: D9sus4
    (96.0, 4.0, "G2", ["G3", "B3", "D4", "F#4"]),         # Bar 24: Gmaj7
    (100.0, 4.0, "F#2", ["D3", "A3", "D4", "F#4"]),       # Bar 25: D/F#
    (104.0, 8.0, "G1", ["G2", "D3", "A3", "B3", "D4"]),   # Bar 26-27: Gadd9 长余韵
]


# ==============================================================================
# 伴奏与分声部编曲事件生成（供试编合成与多轨 MIDI 共同使用）
# ==============================================================================
def build_arrangement_tracks(strict_lead: Sequence[NoteEvent]) -> dict[str, List[NoteEvent]]:
    tracks: dict[str, List[NoteEvent]] = {
        "lead": list(strict_lead),
        "piano": [],
        "violin": [],
        "viola": [],
        "cello": [],
        "bass": [],
        "horn": [],
        "flute": [],
        "harp": [],
        "celesta": [],
    }

    # --- 1. 钢琴织体（随戏剧弧线由稀疏到饱满再回归轻柔） ---
    for beat, dur, bass_name, tones in CHORDS:
        b_midi = n2m(bass_name)
        t_midis = [n2m(x) for x in tones]
        if beat < 8.0:
            # Intro: 极安静柔音长和弦 + 单音呼吸
            vel = 0.34
            tracks["piano"].append(NoteEvent(beat, dur, b_midi + 12, vel * 0.9, 1))
            for i, m in enumerate(t_midis[:3]):
                tracks["piano"].append(NoteEvent(beat + i * 0.5, dur - i * 0.4, m, vel * 0.72, 1))
        elif beat < 40.0:
            # Statement A: 流动八分分解和弦（留出主旋律呼吸空隙）
            vel = 0.40 + 0.08 * ((beat - 8.0) / 32.0)
            arp_seq = [b_midi + 12] + t_midis[:3]
            steps = int(round(dur / 0.5))
            for s in range(steps):
                m = arp_seq[s % len(arp_seq)]
                if s == 0:
                    m = b_midi + 12
                    v = vel * 1.05
                else:
                    v = vel * (0.72 if s % 2 == 1 else 0.86)
                tracks["piano"].append(NoteEvent(beat + s * 0.5, 1.4, m, v, 1))
        elif beat < 56.0:
            # Bridge B: 更有推动感的分解 + 双音低音
            prog = (beat - 40.0) / 16.0
            vel = 0.48 + 0.16 * prog
            tracks["piano"].append(NoteEvent(beat, dur * 0.95, b_midi, vel * 0.95, 1))
            arp_seq = [b_midi + 12] + t_midis
            steps = int(round(dur / 0.5))
            for s in range(steps):
                m = arp_seq[s % len(arp_seq)]
                accent = 1.0 if s % 4 == 0 else (0.85 if s % 2 == 0 else 0.72)
                tracks["piano"].append(NoteEvent(beat + s * 0.5, 1.15, m, vel * accent, 1))
            # Bar 13 末尾蓄力柱式和弦渐强
            if beat >= 52.0:
                for sub in (0.0, 1.0):
                    bt = beat + sub
                    if bt >= 55.0:
                        break
                    for m in t_midis[:3]:
                        tracks["piano"].append(NoteEvent(bt, 0.9, m, vel * (0.95 if sub == 0 else 1.08), 1))
        elif beat < 88.0:
            # Climax A': 宽广八度低音 + 澎湃流动琵音琶音（绝不敲打生硬柱式）
            vel = 0.66 if beat < 84.0 else 0.58
            tracks["piano"].append(NoteEvent(beat, dur * 0.95, b_midi, vel * 0.95, 1))
            tracks["piano"].append(NoteEvent(beat, dur * 0.95, b_midi + 12, vel * 0.85, 1))
            pool = t_midis + [t_midis[0] + 12]
            steps = int(round(dur / 0.5))
            for s in range(steps):
                idx = s if s < len(pool) else (len(pool) - 1 - ((s - len(pool)) % len(pool)))
                m = pool[idx]
                v = vel * (0.90 if s % 2 == 0 else 0.76)
                tracks["piano"].append(NoteEvent(beat + s * 0.5, 1.1, m, v, 1))
        else:
            # Coda: 回到极轻柔的散落音符与尾声延留
            fade = max(0.32, 1.0 - (beat - 88.0) / 24.0)
            vel = 0.38 * fade
            tracks["piano"].append(NoteEvent(beat, min(dur, 4.0), b_midi + 12, vel * 0.95, 1))
            if beat < 104.0:
                for i, m in enumerate(t_midis[:3]):
                    tracks["piano"].append(NoteEvent(beat + i * 1.0, max(1.5, dur - i * 0.8), m, vel * 0.78, 1))
            else:
                # 最终 Gadd9 慢速滚弦
                for i, m in enumerate([n2m("G2"), n2m("D3"), n2m("A3"), n2m("B3"), n2m("D4"), n2m("G4")]):
                    tracks["piano"].append(NoteEvent(beat + i * 0.14, 7.6 - i * 0.14, m, 0.42 - i * 0.03, 1))

    # --- 2. 弦乐铺底与声部推动 ---
    for beat, dur, bass_name, tones in CHORDS:
        b_midi = n2m(bass_name)
        t_midis = [n2m(x) for x in tones]
        if beat < 8.0:
            # Intro 只有极其轻柔的大提琴呼吸长音
            tracks["cello"].append(NoteEvent(beat, dur, b_midi + 12, 0.28, 4))
        elif beat < 40.0:
            # Statement A: Bar 4 (beat 16) 起大提琴托入，Bar 6 (beat 24) 起中提琴温暖进入
            prog = (beat - 8.0) / 32.0
            if beat >= 16.0:
                tracks["cello"].append(NoteEvent(beat, dur, b_midi + 12, 0.34 + 0.14 * prog, 4))
            if beat >= 24.0:
                tracks["viola"].append(NoteEvent(beat, dur, t_midis[1], 0.28 + 0.12 * prog, 3))
                if len(t_midis) >= 3:
                    tracks["violin"].append(NoteEvent(beat, dur, t_midis[2] + 12, 0.20 + 0.10 * prog, 2))
        elif beat < 56.0:
            # Bridge B: 全弦乐组渐渐展开并推向高潮
            prog = (beat - 40.0) / 16.0
            tracks["bass"].append(NoteEvent(beat, dur, b_midi, 0.38 + 0.18 * prog, 5))
            tracks["cello"].append(NoteEvent(beat, dur, b_midi + 12, 0.48 + 0.20 * prog, 4))
            tracks["viola"].append(NoteEvent(beat, dur, t_midis[0], 0.40 + 0.18 * prog, 3))
            tracks["viola"].append(NoteEvent(beat, dur, t_midis[1], 0.38 + 0.16 * prog, 3))
            tracks["violin"].append(NoteEvent(beat, dur, t_midis[-1] + 12, 0.34 + 0.22 * prog, 2))
        elif beat < 88.0:
            # Climax A': 宽广弦乐群全力托举（高音主旋律另由第一小提琴+长笛齐奏）
            cl_vel = 0.72 if beat < 84.0 else 0.58
            tracks["bass"].append(NoteEvent(beat, dur, b_midi, cl_vel * 0.85, 5))
            tracks["cello"].append(NoteEvent(beat, dur, b_midi + 12, cl_vel * 0.90, 4))
            tracks["cello"].append(NoteEvent(beat, dur, t_midis[0], cl_vel * 0.72, 4))
            tracks["viola"].append(NoteEvent(beat, dur, t_midis[1], cl_vel * 0.78, 3))
            tracks["viola"].append(NoteEvent(beat, dur, t_midis[min(2, len(t_midis) - 1)], cl_vel * 0.74, 3))
            # 第二小提琴高声部和声垫
            tracks["violin"].append(NoteEvent(beat, dur, t_midis[-1] + 12, cl_vel * 0.62, 2))
        else:
            # Coda: 潮水般退下，只留大提琴和中提琴温暖送别
            fade = max(0.32, 1.0 - (beat - 88.0) / 24.0)
            tracks["cello"].append(NoteEvent(beat, min(dur, 7.2), b_midi + 12, 0.42 * fade, 4))
            tracks["viola"].append(NoteEvent(beat, min(dur, 7.0), t_midis[1], 0.30 * fade, 3))
            if beat >= 104.0:
                tracks["bass"].append(NoteEvent(beat, 7.2, n2m("G1"), 0.24, 5))

    # --- 3. 圆号（French Horn）— 情感核心的呼应长音，绝不做廉价齐奏炸音 ---
    horn_lines: List[Tuple[float, float, str, float]] = [
        # Statement A 后半轻轻叹出一声温暖回应（Bar 7-9）
        (28.0, 4.0, "G3", 0.30),
        (32.0, 2.0, "A3", 0.32),
        (34.0, 2.0, "D4", 0.38),
        (36.0, 4.0, "B3", 0.34),
        # Bridge B 渐渐托住（Bar 10-13）
        (40.0, 4.0, "E4", 0.38),
        (44.0, 2.0, "D4", 0.40),
        (46.0, 2.0, "B3", 0.38),
        (48.0, 2.0, "C4", 0.44),
        (50.0, 2.0, "D4", 0.50),
        (52.0, 3.8, "D4", 0.58),
        # Climax A' 饱满温暖但不浑浊的圆号长音对位（略微收敛低频厚度，给主旋律腾出空间）
        (56.0, 4.0, "G3", 0.52),
        (56.0, 4.0, "D4", 0.48),
        (60.0, 2.0, "A3", 0.52),
        (62.0, 2.0, "B3", 0.58),  # 呼应 B7/D# 的催泪升幅
        (64.0, 2.0, "B3", 0.54),
        (66.0, 2.0, "G3", 0.50),
        (68.0, 4.0, "G3", 0.54),
        (68.0, 4.0, "C4", 0.52),
        (72.0, 2.0, "E4", 0.56),
        (74.0, 2.0, "D4", 0.52),
        (76.0, 2.0, "B3", 0.52),
        (78.0, 2.0, "C4", 0.50),
        (80.0, 2.0, "E4", 0.54),
        (82.0, 2.0, "D4", 0.56),
        (84.0, 4.0, "C4", 0.48),
        # Coda 温柔退场（延续到 Bar 23 末，衔接平滑）
        (88.0, 3.6, "G3", 0.32),
        (91.5, 3.5, "D4", 0.24),
    ]
    for b, d, n, v in horn_lines:
        tracks["horn"].append(NoteEvent(b, d, n2m(n), v, 6))

    # --- 4. 长笛（Flute）— 与 001 原主题长笛音色一脉相承的微光 ---
    for ev in strict_lead:
        if 23.0 <= ev.beat < 40.0:
            # Statement A 后半轻声叠奏原音区
            tracks["flute"].append(NoteEvent(ev.beat, ev.dur, ev.midi, ev.vel * 0.44, 7))
        elif 55.0 <= ev.beat < 88.0:
            # Climax A' 清亮飘浮在最高处，赋予高潮通透光感
            tracks["flute"].append(NoteEvent(ev.beat, ev.dur, ev.midi, ev.vel * 0.64, 7))
        elif 88.0 <= ev.beat < 95.0:
            # Coda 开头接住高潮余音，如潮水慢慢退去
            tracks["flute"].append(NoteEvent(ev.beat, ev.dur, ev.midi, ev.vel * 0.48, 7))
        elif ev.beat >= 95.0:
            # Coda 尾声温柔独唱一线微光
            tracks["flute"].append(NoteEvent(ev.beat, ev.dur, ev.midi, ev.vel * 0.34, 7))

    # --- 5. 竖琴扫弦（Harp）— 只放在转折、绽放和余韵瞬间 ---
    harp_glisses: List[Tuple[float, List[str], float]] = [
        (4.0, ["C3", "G3", "D4", "E4", "G4"], 0.30),
        (8.0, ["G3", "B3", "D4", "F#4", "G4", "B4"], 0.32),
        (40.0, ["C3", "G3", "B3", "E4", "G4"], 0.40),
        (55.2, ["D3", "F#3", "A3", "C4", "D4", "F#4", "A4"], 0.52),  # 推入高潮的呼吸扫弦
        (56.0, ["G2", "D3", "G3", "B3", "D4", "G4", "B4", "D5"], 0.58),
        (68.0, ["C3", "G3", "B3", "E4", "G4", "C5"], 0.50),
        (84.0, ["C3", "G3", "B3", "D4", "E4", "G4", "B4"], 0.46),
        (104.0, ["G3", "B3", "D4", "F#4", "A4", "B4", "D5"], 0.34),
    ]
    for start_beat, notes, vel in harp_glisses:
        for i, n in enumerate(notes):
            tracks["harp"].append(NoteEvent(start_beat + i * 0.085, 2.8, n2m(n), vel * (0.85 + 0.15 * i / len(notes)), 8))

    # --- 6. 钢片琴（Celesta）— 停摆钟声的温暖星光，只在开头和结尾 ---
    celesta_notes: List[Tuple[float, float, str, float]] = [
        # Intro 仿佛走不准的钟终于安心停住的两声清响
        (0.0, 2.5, "G5", 0.30),
        (1.0, 2.5, "D5", 0.24),
        (6.0, 2.0, "F#5", 0.22),
        # Coda 回响与星光收尾
        (96.0, 2.2, "B5", 0.26),
        (98.5, 2.2, "D6", 0.24),
        (104.0, 4.5, "B5", 0.24),
        (105.0, 5.5, "G5", 0.28),
    ]
    for b, d, n, v in celesta_notes:
        tracks["celesta"].append(NoteEvent(b, d, n2m(n), v, 9))

    return tracks


# ==============================================================================
# MIDI 导出（标准 SMF Type 1 多轨文件）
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
        (0, b"\xFF\x03" + vlq(len("001-E v2".encode("utf-8"))) + "001-E v2".encode("utf-8")),
        (0, b"\xFF\x51\x03" + struct.pack(">I", round(60_000_000 / BPM))[1:]),
        (0, b"\xFF\x58\x04\x04\x02\x18\x08"),  # 4/4
        (0, b"\xFF\x59\x02\x01\x00"),          # G major (1 sharp)
    ]

    program_map = {
        "lead": (0, 73, "Melody (Flute/Lead)"),
        "piano": (1, 0, "Piano"),
        "violin": (2, 48, "Strings High"),
        "viola": (3, 41, "Viola"),
        "cello": (4, 42, "Cello"),
        "bass": (5, 43, "Contrabass"),
        "horn": (6, 60, "French Horn"),
        "flute": (7, 73, "Flute"),
        "harp": (8, 46, "Harp"),
        "celesta": (9, 8, "Celesta"),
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
        evs: List[Tuple[int, bytes]] = [
            (0, b"\xFF\x03" + vlq(len(label.encode("ascii"))) + label.encode("ascii")),
            (0, bytes([0xC0 | ch, prog])),
        ]
        for ne in tracks[key]:
            s_tick = max(0, round(ne.beat * ppq))
            e_tick = max(s_tick + 10, round((ne.beat + ne.dur * 0.96) * ppq))
            vel = max(1, min(127, round(ne.vel * 120)))
            evs.append((s_tick, bytes([0x90 | ch, ne.midi, vel])))
            evs.append((e_tick, bytes([0x80 | ch, ne.midi, 0])))
        chunks.append(encode_track(evs))

    header = b"MThd" + struct.pack(">IHHH", 6, 1, len(chunks), ppq)
    path.write_bytes(header + b"".join(chunks))


# ==============================================================================
# 高品质本地原声近似合成器（纯 NumPy）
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


def one_pole_lp(x: np.ndarray, cutoff_hz: float) -> np.ndarray:
    """简易一阶低通滤波，软化高频毛刺。"""
    rc = 1.0 / (2.0 * math.pi * cutoff_hz)
    dt = 1.0 / RATE
    alpha = dt / (rc + dt)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += alpha * (x[i] - acc)
        y[i] = acc
    return y


def synth_piano(midi: int, dur_s: float, vel: float, rng: np.random.Generator, soft: bool = False) -> np.ndarray:
    tail = 1.35 if midi < 60 else 0.95
    length = dur_s + tail
    t = np.arange(int(round(length * RATE)), dtype=np.float64) / RATE
    f0 = m2hz(midi)
    inharm = 0.00018 if midi < 60 else 0.00045
    brightness = (0.55 if soft else 1.0) * (0.45 + 0.75 * vel)
    # 随音高缩短衰减时间，高音更清脆、低音更有延音
    decay_main = (2.8 if midi < 48 else (2.1 if midi < 64 else 1.35))

    sig = np.zeros_like(t)
    # 双弦微失谐营造真实原声钢琴的温润波动
    max_h = min(10, int(0.45 * RATE / f0))
    for h in range(1, max_h + 1):
        fh = f0 * h * math.sqrt(1.0 + inharm * h * h)
        amp = (1.0 / (h ** (1.55 if soft else 1.32))) * (brightness ** (0.35 * (h - 1)))
        d = decay_main / (1.0 + 0.42 * (h - 1))
        detune = 0.00045 if h <= 3 else 0.00025
        wave_h = 0.62 * np.sin(2.0 * np.pi * fh * t) + 0.38 * np.sin(2.0 * np.pi * fh * (1.0 + detune) * t + rng.uniform(0, 0.25))
        sig += amp * wave_h * np.exp(-t / d)

    # 轻柔击弦锤声
    hammer_n = min(len(t), int(0.018 * RATE))
    ht = t[:hammer_n]
    noise = rng.standard_normal(hammer_n)
    noise = np.convolve(noise, np.ones(14) / 14.0, mode="same")
    sig[:hammer_n] += noise * np.exp(-ht / 0.0045) * (0.045 * vel * (0.5 if soft else 1.0))

    # 起音与踏板释放包络
    att = 0.0045 if not soft else 0.011
    env = 1.0 - np.exp(-t / att)
    rel_start = dur_s
    rel_mask = t > rel_start
    env[rel_mask] *= np.exp(-(t[rel_mask] - rel_start) / (tail * 0.42))
    # 末尾平滑归零
    fade_n = min(len(t), int(0.08 * RATE))
    env[-fade_n:] *= np.linspace(1.0, 0.0, fade_n)
    return sig * env * vel * 0.42


def synth_strings(midi: int, dur_s: float, vel: float, rng: np.random.Generator, role: str) -> np.ndarray:
    """带多声部齐奏微失谐、柔和起弓与延迟自然揉音的弦乐合成。"""
    att = {"violin": 0.24, "viola": 0.28, "cello": 0.32, "bass": 0.36}[role]
    rel = {"violin": 0.55, "viola": 0.60, "cello": 0.70, "bass": 0.75}[role]
    length = dur_s + rel
    t = np.arange(int(round(length * RATE)), dtype=np.float64) / RATE
    f0 = m2hz(midi)

    # 齐奏叠加（小提琴 4 把、中提琴/大提琴 3 把、低音提琴 2 把）
    detunes = {
        "violin": (-0.0045, -0.0014, 0.0017, 0.0048),
        "viola": (-0.0036, 0.0, 0.0038),
        "cello": (-0.0032, 0.0005, 0.0034),
        "bass": (-0.0022, 0.0023),
    }[role]
    vib_rate = {"violin": 5.5, "viola": 5.2, "cello": 4.9, "bass": 4.4}[role]
    vib_depth = 0.0026 * np.clip((t - 0.38) / 0.55, 0.0, 1.0)
    if role == "bass":
        vib_depth *= 0.35

    slope = {"violin": 1.38, "viola": 1.52, "cello": 1.55, "bass": 1.65}[role]
    max_h = min(14, int(0.32 * RATE / f0))

    sig = np.zeros_like(t)
    for dt_c in detunes:
        vib = vib_depth * np.sin(2.0 * np.pi * vib_rate * t + rng.uniform(0, 6.28))
        inst_f = f0 * (1.0 + dt_c) * (1.0 + vib)
        phase = 2.0 * np.pi * np.cumsum(inst_f) / RATE + rng.uniform(0, 6.28)
        voice = np.zeros_like(t)
        for h in range(1, max_h + 1):
            # 轻微带限暖化衰减，模拟琴箱共振而不刺耳
            roll = 1.0 / (h ** slope)
            if h > 6:
                roll *= math.exp(-0.22 * (h - 6))
            voice += roll * np.sin(phase * h)
        sig += voice
    sig /= len(detunes)

    # 柔和起弓与呼吸感包络
    env = np.minimum(1.0, (t / att) ** 1.35)
    # 轻微中段动态起伏，避免平直死板
    swell = 0.88 + 0.14 * np.sin(np.pi * np.clip(t / max(dur_s, 0.2), 0.0, 1.0))
    env *= swell
    rel_mask = t > dur_s
    env[rel_mask] *= np.exp(-(t[rel_mask] - dur_s) / (rel * 0.38))
    fade_n = min(len(t), int(0.09 * RATE))
    env[-fade_n:] *= np.linspace(1.0, 0.0, fade_n)
    return sig * env * vel * 0.36


def synth_horn(midi: int, dur_s: float, vel: float, rng: np.random.Generator) -> np.ndarray:
    """温暖圆号（brass bloom：高次谐波随起音慢慢打开，柔和饱满）。"""
    att = 0.22
    rel = 0.55
    length = dur_s + rel
    t = np.arange(int(round(length * RATE)), dtype=np.float64) / RATE
    f0 = m2hz(midi)
    bloom = np.clip((t - 0.03) / 0.45, 0.0, 1.0) * (0.45 + 0.55 * vel)
    max_h = min(10, int(0.30 * RATE / f0))

    sig = np.zeros_like(t)
    for dt_c in (-0.0018, 0.0019):
        phase = 2.0 * np.pi * f0 * (1.0 + dt_c) * t + rng.uniform(0, 6.28)
        voice = np.zeros_like(t)
        for h in range(1, max_h + 1):
            base = 1.0 / (h ** 1.48)
            dynamic_h = (0.35 + 0.65 * bloom) ** (0.6 * (h - 1))
            voice += base * dynamic_h * np.sin(phase * h)
        sig += voice * 0.5

    env = 1.0 - np.exp(-t / att)
    rel_mask = t > dur_s
    env[rel_mask] *= np.exp(-(t[rel_mask] - dur_s) / (rel * 0.36))
    fade_n = min(len(t), int(0.08 * RATE))
    env[-fade_n:] *= np.linspace(1.0, 0.0, fade_n)
    return sig * env * vel * 0.32


def synth_flute(midi: int, dur_s: float, vel: float, rng: np.random.Generator) -> np.ndarray:
    """清亮柔长笛（基频为主 + 微弱气声起音 + 轻揉音）。"""
    att = 0.085
    rel = 0.30
    length = dur_s + rel
    t = np.arange(int(round(length * RATE)), dtype=np.float64) / RATE
    f0 = m2hz(midi)
    vib = 0.0028 * np.clip((t - 0.25) / 0.40, 0.0, 1.0) * np.sin(2.0 * np.pi * 5.2 * t)
    phase = 2.0 * np.pi * np.cumsum(f0 * (1.0 + vib)) / RATE
    sig = 0.78 * np.sin(phase) + 0.17 * np.sin(phase * 2.0) + 0.045 * np.sin(phase * 3.0)

    # 极轻微起音气流
    breath = rng.standard_normal(len(t))
    breath = np.convolve(breath, np.ones(18) / 18.0, mode="same")
    sig += breath * np.exp(-t / 0.09) * 0.035

    env = 1.0 - np.exp(-t / att)
    rel_mask = t > dur_s
    env[rel_mask] *= np.exp(-(t[rel_mask] - dur_s) / (rel * 0.36))
    fade_n = min(len(t), int(0.06 * RATE))
    env[-fade_n:] *= np.linspace(1.0, 0.0, fade_n)
    return sig * env * vel * 0.28


def synth_harp(midi: int, dur_s: float, vel: float, rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(round((dur_s + 0.8) * RATE)), dtype=np.float64) / RATE
    f0 = m2hz(midi)
    phase = 2.0 * np.pi * f0 * t
    sig = (
        0.72 * np.sin(phase) * np.exp(-t / 1.45)
        + 0.24 * np.sin(phase * 2.001) * np.exp(-t / 0.65)
        + 0.09 * np.sin(phase * 3.002) * np.exp(-t / 0.30)
        + 0.03 * np.sin(phase * 4.004) * np.exp(-t / 0.16)
    )
    env = 1.0 - np.exp(-t / 0.005)
    fade_n = min(len(t), int(0.10 * RATE))
    env[-fade_n:] *= np.linspace(1.0, 0.0, fade_n)
    return sig * env * vel * 0.30


def synth_celesta(midi: int, dur_s: float, vel: float) -> np.ndarray:
    t = np.arange(int(round((dur_s + 1.0) * RATE)), dtype=np.float64) / RATE
    p = 2.0 * np.pi * m2hz(midi) * t
    sig = (
        0.78 * np.sin(p) * np.exp(-t / 1.6)
        + 0.18 * np.sin(p * 2.002) * np.exp(-t / 0.65)
        + 0.07 * np.sin(p * 3.98) * np.exp(-t / 0.22)
    )
    env = 1.0 - np.exp(-t / 0.004)
    fade_n = min(len(t), int(0.10 * RATE))
    env[-fade_n:] *= np.linspace(1.0, 0.0, fade_n)
    return sig * env * vel * 0.24


def synth_timpani_hit(midi: int, vel: float, rng: np.random.Generator) -> np.ndarray:
    dur = 2.8
    t = np.arange(int(round(dur * RATE)), dtype=np.float64) / RATE
    # 软槌击下时短暂微升音高回落至定音
    f0 = m2hz(midi) * (1.0 + 0.018 * np.exp(-t / 0.045))
    ph = 2.0 * np.pi * np.cumsum(f0) / RATE
    sig = (
        0.85 * np.sin(ph) * np.exp(-t / 1.15)
        + 0.32 * np.sin(ph * 1.50) * np.exp(-t / 0.55)
        + 0.14 * np.sin(ph * 1.98) * np.exp(-t / 0.32)
        + 0.06 * np.sin(ph * 2.44) * np.exp(-t / 0.18)
    )
    thump = rng.standard_normal(len(t))
    thump = np.convolve(thump, np.ones(45) / 45.0, mode="same")
    sig += thump * np.exp(-t / 0.03) * 0.18
    env = 1.0 - np.exp(-t / 0.008)
    return sig * env * vel * 0.50


def synth_cymbal_swell(dur_s: float, vel: float, rng: np.random.Generator) -> np.ndarray:
    n = int(round((dur_s + 2.4) * RATE))
    t = np.arange(n, dtype=np.float64) / RATE
    noise = rng.standard_normal(n)
    # 柔和吊镲泛音带通：两次滑动平均之差
    fast = np.convolve(noise, np.ones(5) / 5.0, mode="same")
    slow = np.convolve(noise, np.ones(36) / 36.0, mode="same")
    shimmer = (fast - slow) * 0.9
    swell = np.where(
        t < dur_s,
        (t / dur_s) ** 2.4,
        np.exp(-(t - dur_s) / 0.95),
    )
    return shimmer * swell * vel * 0.11


def build_hall_ir(rng: np.random.Generator) -> np.ndarray:
    """生成立体声温润音乐厅脉冲响应（指数衰减粉化噪声 + 清晰早期反射）。"""
    ir_len = int(2.3 * RATE)
    t = np.arange(ir_len, dtype=np.float64) / RATE
    ir = np.zeros((ir_len, 2), dtype=np.float64)

    # 早期反射（模拟暖木音乐厅侧墙与天花板）
    early_taps = [
        (0.017, 0.34, 0.18), (0.023, 0.16, 0.32),
        (0.036, 0.25, 0.22), (0.049, 0.19, 0.27),
        (0.068, 0.18, 0.14), (0.083, 0.13, 0.19),
    ]
    for sec, gl, gr in early_taps:
        idx = int(sec * RATE)
        ir[idx, 0] += gl
        ir[idx, 1] += gr

    # 晚混响：带高通去泥，随时间高频衰减更快的立体声漫反射尾音
    low_env = np.exp(-t / 0.68) * np.clip(t / 0.032, 0.0, 1.0)
    hi_env = np.exp(-t / 0.32) * np.clip(t / 0.045, 0.0, 1.0)
    for ch in range(2):
        raw = rng.standard_normal(ir_len)
        warm = np.convolve(raw, np.ones(16) / 16.0, mode="same")
        # 减去超低频滚动平均，避免 200Hz 以下泥浊堆积
        mud = np.convolve(warm, np.ones(220) / 220.0, mode="same")
        clean_warm = warm - mud
        air = np.convolve(raw, np.ones(5) / 5.0, mode="same") - warm
        ir[:, ch] += 0.24 * clean_warm * low_env + 0.08 * air * hi_env

    # 归一化能量
    norm = np.sqrt(np.mean(ir ** 2) * ir_len) * 2.15
    return ir / max(norm, 1e-6)


def fft_convolve_stereo(sig: np.ndarray, ir: np.ndarray) -> np.ndarray:
    n_out = sig.shape[0] + ir.shape[0] - 1
    n_fft = 1 << (n_out - 1).bit_length()
    out = np.zeros((sig.shape[0], 2), dtype=np.float64)
    for ch in range(2):
        S = np.fft.rfft(sig[:, ch], n=n_fft)
        H = np.fft.rfft(ir[:, ch], n=n_fft)
        y = np.fft.irfft(S * H, n=n_fft)[: sig.shape[0]]
        out[:, ch] = y
    return out


def normalize_and_limit(stereo: np.ndarray, target_rms_db: float = -15.5, peak_ceiling_db: float = -1.0) -> np.ndarray:
    rms = math.sqrt(float(np.mean(stereo ** 2)) + 1e-12)
    target_rms = 10.0 ** (target_rms_db / 20.0)
    scaled = stereo * (target_rms / rms)
    ceiling = 10.0 ** (peak_ceiling_db / 20.0)
    # 柔和 tanh 限幅防止瞬间削波
    peak = float(np.max(np.abs(scaled)))
    if peak > ceiling:
        scaled = np.tanh(scaled / ceiling * 1.08) / math.tanh(1.08) * ceiling
    return scaled


def write_wav_s16(path: pathlib.Path, audio: np.ndarray) -> None:
    """将 float [-1, 1] 数组（单声道 1D 或立体声 2D）写入 48kHz 16-bit WAV。"""
    clipped = np.clip(audio, -0.9999, 0.9999)
    pcm = np.round(clipped * 32767.0).astype("<i2")
    nch = 1 if audio.ndim == 1 else audio.shape[1]
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(nch)
        wf.setsampwidth(2)
        wf.setframerate(RATE)
        wf.writeframes(pcm.tobytes())


def render_lead_wav(path: pathlib.Path, strict_lead: Sequence[NoteEvent]) -> None:
    """生成专供上传 Lyria 4 的纯净单声道参考 WAV（严格按 80 BPM 节拍，零混响、零伴奏）。"""
    mono = np.zeros(N_SAMPLES, dtype=np.float64)
    rng = np.random.default_rng(2026121901)
    for ev in strict_lead:
        s_start = ev.beat * BEAT
        dur_s = ev.dur * BEAT
        # 用清澈柔钢琴/木管感单音，让 Lyria 极易识别每一个起音和音高
        t = np.arange(int(round((dur_s + 0.14) * RATE)), dtype=np.float64) / RATE
        f0 = m2hz(ev.midi)
        ph = 2.0 * np.pi * f0 * t
        tone = (
            0.78 * np.sin(ph)
            + 0.18 * np.sin(ph * 2.0) * np.exp(-t / 0.85)
            + 0.06 * np.sin(ph * 3.0) * np.exp(-t / 0.40)
        )
        att = 1.0 - np.exp(-t / 0.012)
        rel_mask = t > dur_s * 0.94
        env = att.copy()
        env[rel_mask] *= np.exp(-(t[rel_mask] - dur_s * 0.94) / 0.045)
        fade_n = min(len(t), int(0.03 * RATE))
        env[-fade_n:] *= np.linspace(1.0, 0.0, fade_n)
        sig = tone * env * (0.45 + 0.45 * ev.vel)
        a = int(round(s_start * RATE))
        b = min(N_SAMPLES, a + len(sig))
        if b > a:
            mono[a:b] += sig[: b - a]

    peak = float(np.max(np.abs(mono)))
    if peak > 0:
        mono *= 0.72 / peak  # 约 -2.8 dBFS，与原 Lead.wav 保持一致
    write_wav_s16(path, mono)


def render_sketch_mp3(out_wav: pathlib.Path, out_mp3: pathlib.Path, tracks: dict[str, List[NoteEvent]]) -> None:
    rng = np.random.default_rng(2026121902)
    dry_close = np.zeros((N_SAMPLES, 2), dtype=np.float64)  # 混响发送较少的近场声部
    dry_room = np.zeros((N_SAMPLES, 2), dtype=np.float64)   # 混响发送较多的管弦声部

    # 钢琴（居中偏暖）
    for ev in tracks["piano"]:
        soft = ev.beat < 16.0 or ev.beat >= 88.0
        sig = synth_piano(ev.midi, ev.dur * BEAT, ev.vel, rng, soft=soft)
        # 按音区微微展开左右声像（低音偏左，高音偏右）
        pan = np.clip((ev.midi - 60) / 36.0 * 0.35, -0.35, 0.35)
        place_stereo(dry_close, ev.beat * BEAT + rng.uniform(-0.004, 0.004), sig, 0.85, pan)

    # 弦乐群（适当给伴奏垫声部留出透明空间，让主旋律脱颖而出）
    for role, pan, gain in [("violin", -0.44, 0.56), ("viola", 0.10, 0.52), ("cello", 0.38, 0.70), ("bass", 0.48, 0.64)]:
        for ev in tracks[role]:
            sig = synth_strings(ev.midi, ev.dur * BEAT, ev.vel, rng, role=role)
            place_stereo(dry_room, ev.beat * BEAT + rng.uniform(-0.010, 0.012), sig, gain, pan)

    # 主旋律声部（清晰、透亮、有呼吸感）
    for ev in tracks["lead"]:
        if 7.0 <= ev.beat < 55.0:
            # Statement A 与 Bridge B 由柔和钢琴独白唱出，进入 B 后渐加入小提琴
            if ev.beat >= 39.0:
                sig_v = synth_strings(ev.midi, ev.dur * BEAT, ev.vel * 0.78, rng, role="violin")
                place_stereo(dry_room, ev.beat * BEAT, sig_v, 0.88, -0.22)
            sig_p = synth_piano(ev.midi, ev.dur * BEAT, ev.vel * 0.94, rng, soft=(ev.beat < 24.0))
            place_stereo(dry_close, ev.beat * BEAT, sig_p, 0.96, -0.04)
        elif 55.0 <= ev.beat < 88.0:
            # Climax A': 双八度小提琴主旋律 + 清透高音钢琴微光叠奏！
            sig_v1 = synth_strings(ev.midi, ev.dur * BEAT, ev.vel, rng, role="violin")
            sig_v2 = synth_strings(ev.midi - 12, ev.dur * BEAT, ev.vel * 0.44, rng, role="viola")
            sig_p_hi = synth_piano(ev.midi, ev.dur * BEAT, ev.vel * 0.52, rng, soft=False)
            place_stereo(dry_room, ev.beat * BEAT, sig_v1, 1.15, -0.24)
            place_stereo(dry_room, ev.beat * BEAT, sig_v2, 0.62, 0.14)
            place_stereo(dry_close, ev.beat * BEAT, sig_p_hi, 0.55, 0.02)
        elif 88.0 <= ev.beat < 95.0:
            # Coda 开头过渡：小提琴柔和渐弱 + 钢琴承接，消除硬切感
            fade = 1.0 - (ev.beat - 88.0) / 8.0
            sig_v = synth_strings(ev.midi, ev.dur * BEAT, ev.vel * 0.58 * fade, rng, role="violin")
            sig_p = synth_piano(ev.midi, ev.dur * BEAT, ev.vel * 0.88, rng, soft=True)
            place_stereo(dry_room, ev.beat * BEAT, sig_v, 0.72, -0.22)
            place_stereo(dry_close, ev.beat * BEAT, sig_p, 0.90, 0.0)
        else:
            # Intro 与尾声：柔和独奏钢琴讲述首尾
            sig_p = synth_piano(ev.midi, ev.dur * BEAT, ev.vel * 0.92, rng, soft=True)
            place_stereo(dry_close, ev.beat * BEAT, sig_p, 0.92, 0.0)

    # 圆号（中左后方，温暖不过重）
    for ev in tracks["horn"]:
        sig = synth_horn(ev.midi, ev.dur * BEAT, ev.vel, rng)
        place_stereo(dry_room, ev.beat * BEAT, sig, 0.68, -0.18)

    # 长笛（中后方，清澈透亮）
    for ev in tracks["flute"]:
        sig = synth_flute(ev.midi, ev.dur * BEAT, ev.vel, rng)
        place_stereo(dry_room, ev.beat * BEAT, sig, 0.80, 0.16)

    # 竖琴（偏右）
    for ev in tracks["harp"]:
        sig = synth_harp(ev.midi, ev.dur * BEAT, ev.vel, rng)
        place_stereo(dry_room, ev.beat * BEAT, sig, 0.82, 0.44)

    # 钢片琴（偏右高光）
    for ev in tracks["celesta"]:
        sig = synth_celesta(ev.midi, ev.dur * BEAT, ev.vel)
        place_stereo(dry_room, ev.beat * BEAT, sig, 0.86, 0.34)

    # 极克制软槌定音鼓：只在 Bar 13 末尾微滚蓄力、Bar 14 高潮落地、Bar 17 温暖托一下
    roll_beats = [52.0, 52.5, 53.0, 53.5, 54.0, 54.33, 54.66, 55.0, 55.25, 55.5, 55.75]
    for i, b in enumerate(roll_beats):
        v = 0.14 + 0.34 * (i / (len(roll_beats) - 1)) ** 1.6
        place_stereo(dry_room, b * BEAT, synth_timpani_hit(n2m("D2"), v, rng), 0.72, -0.12)
    place_stereo(dry_room, 56.0 * BEAT, synth_timpani_hit(n2m("G2"), 0.72, rng), 0.84, -0.08)
    place_stereo(dry_room, 68.0 * BEAT, synth_timpani_hit(n2m("C2"), 0.52, rng), 0.74, -0.08)
    # Bar 13 -> 14 极其克制的软吊镲渐强（零电子鼓！）
    place_stereo(dry_room, 51.0 * BEAT, synth_cymbal_swell(5.0 * BEAT, 0.76, rng), 0.75, 0.08)

    # 音乐厅卷积混响（降低湿声比例，让声场通透不发糊）
    ir = build_hall_ir(rng)
    wet_src = dry_close * 0.24 + dry_room * 0.54
    wet = fft_convolve_stereo(wet_src, ir)
    mix = dry_close * 0.94 + dry_room * 0.76 + wet * 0.28

    # 首尾柔和防爆音与 4.2 秒自然尾韵消散
    fade_in = int(0.06 * RATE)
    fade_out = int(4.2 * RATE)
    mix[:fade_in] *= np.linspace(0.0, 1.0, fade_in)[:, None]
    mix[-fade_out:] *= (np.linspace(1.0, 0.0, fade_out) ** 1.6)[:, None]

    # 先留足动态余量导出浮点归一化中间 WAV，避免硬削波
    peak = float(np.max(np.abs(mix)))
    if peak > 0:
        mix *= 0.82 / peak  # 约 -1.7 dBFS 原始峰值
    write_wav_s16(out_wav, mix)

    # 用 ffmpeg loudnorm 双遍精准校准至 -15.5 LUFS / True Peak -1.5 dBTP
    import json, re
    probe = subprocess.run(
        [
            "ffmpeg", "-v", "info", "-i", str(out_wav),
            "-af", "loudnorm=I=-15.5:TP=-1.5:LRA=12:print_format=json",
            "-f", "null", "-",
        ],
        capture_output=True, text=True, check=True,
    )
    m = re.search(r"\{[^{}]*\"input_i\"[^{}]*\}", probe.stderr, re.S)
    if m:
        st = json.loads(m.group(0))
        ln_filter = (
            f"loudnorm=I=-15.5:TP=-1.5:LRA=12:"
            f"measured_I={st['input_i']}:measured_TP={st['input_tp']}:"
            f"measured_LRA={st['input_lra']}:measured_thresh={st['input_thresh']}:"
            f"offset={st['target_offset']}:linear=true"
        )
    else:
        ln_filter = "loudnorm=I=-15.5:TP=-1.5:LRA=12"

    subprocess.run(
        [
            "ffmpeg", "-y", "-v", "error", "-i", str(out_wav),
            "-af", ln_filter,
            "-codec:a", "libmp3lame", "-b:a", "256k", "-ar", "48000",
            str(out_mp3),
        ],
        check=True,
    )
    out_wav.unlink(missing_ok=True)


def main() -> None:
    out_dir = pathlib.Path(__file__).resolve().parent
    strict_lead, _ = build_core_lead_events()
    tracks = build_arrangement_tracks(strict_lead)

    lead_wav = out_dir / "E-v2 - Lead.wav"
    midi_path = out_dir / "E-v2 - Sketch.mid"
    tmp_wav = out_dir / "_tmp_sketch.wav"
    mp3_path = out_dir / "E-v2 - No Matter How Many Times.mp3"

    render_lead_wav(lead_wav, strict_lead)
    write_midi(midi_path, tracks)
    render_sketch_mp3(tmp_wav, mp3_path, tracks)

    print(f"已生成: {lead_wav.name} ({lead_wav.stat().st_size} bytes)")
    print(f"已生成: {midi_path.name} ({midi_path.stat().st_size} bytes)")
    print(f"已生成: {mp3_path.name} ({mp3_path.stat().st_size} bytes)")
    print(f"总时长: {DURATION:.2f}s | BPM: {BPM} | 小节数: {TOTAL_BARS} | 核心主旋律音数: 71 (校验通过)")


if __name__ == "__main__":
    main()

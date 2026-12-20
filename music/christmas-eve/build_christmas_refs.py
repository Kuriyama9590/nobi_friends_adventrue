"""圣诞小屋《今晚，挤一挤》Lyria 4 参考音频与 MIDI 生成脚本。

生成两套本地参考素材（供上传至 Google Flow Music / Lyria 4 编曲使用）：
1. 02-Cozy-Eve（原创圣诞小屋主题曲 v2）：
   - 全新写作的 D 大调、4/4 拍、80 BPM、26 小节 / 78.00 秒温暖客厅曲。
   - 摒弃碎音与绕弯，以极清晰、一听就能哼出的 4 小节“问—答”主题为核心（A -> B 舒展长音 -> A' 回归）。
   - 与游戏内现有开灯、应邀、快门等 D 大调音效完全同调，零版权风险。
2. 03-We-Wish-Carols（公有领域传统圣诞歌参考）：
   - 《We Wish You a Merry Christmas》G 大调、3/4 拍、120 BPM 传统简洁单音旋律，
     共 36 小节 / 54.00 秒（两遍完整主副歌 + 1 小节收束余响）。
   - 注意：Google AI Studio / Flow Music 此前曾对传统曲调《友谊地久天长》触发 recitation 拦截，
     如本版被拦截，请改用原创 02-Cozy-Eve 或复用 001-D。

输出文件（同目录）：
- 02-Cozy-Eve-Lead.wav       （48 kHz 单声道纯净单旋律底稿，供 Lyria 4 跟旋律编曲）
- 02-Cozy-Eve-Preview.wav    （48 kHz 立体声本地温暖试听版，含柔音和弦与八音盒音色）
- 02-Cozy-Eve-Sketch.mid     （Type-1 多轨 MIDI，含 Melody 与 Chords 轨）
- 03-We-Wish-Lead.wav        （48 kHz 单声道纯净单旋律底稿，供 Lyria 4 测试）
- 03-We-Wish-Preview.wav     （48 kHz 立体声本地试听版，含轻快三拍子和弦）
- 03-We-Wish-Sketch.mid      （Type-1 多轨 MIDI）
"""

from __future__ import annotations

import math
import pathlib
import struct
import wave
from dataclasses import dataclass
from typing import List, Sequence, Tuple

import numpy as np

RATE = 48_000
OUT_DIR = pathlib.Path(__file__).resolve().parent

NOTE_MAP = {
    "C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3,
    "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7, "G#": 8,
    "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11,
}


def n2m(name: str) -> int:
    """将音名（如 'D5'、'F#4'）转换为 MIDI 音高编号。"""
    if len(name) >= 3 and name[1] in ("#", "b"):
        pitch, octave = name[:2], int(name[2:])
    else:
        pitch, octave = name[:1], int(name[1:])
    return (octave + 1) * 12 + NOTE_MAP[pitch]


def m2hz(midi: float) -> float:
    """MIDI 音高转频率（A4 = 440 Hz）。"""
    return 440.0 * (2.0 ** ((midi - 69.0) / 12.0))


@dataclass
class NoteEvent:
    beat: float
    dur: float
    midi: int
    vel: float = 0.85


@dataclass
class ChordEvent:
    beat: float
    dur: float
    midis: Tuple[int, ...]
    vel: float = 0.35


# ==============================================================================
# 通用工具：合成音频、写 WAV、写标准 Type-1 MIDI
# ==============================================================================

def _render_music_box_note(midi: int, dur_sec: float, vel: float) -> np.ndarray:
    """干净、温暖且音高极清晰的八音盒/钢片琴单音，便于耳朵试听和 Lyria 抓音高。"""
    hz = m2hz(midi)
    tail = min(max(dur_sec * 1.15, 0.35), 2.2)
    n = int(round((dur_sec + tail) * RATE))
    t = np.arange(n, dtype=np.float64) / RATE
    attack = np.minimum(t / 0.004, 1.0)
    # 音高越高衰减稍快，听感更自然
    decay_rate = 2.4 * math.sqrt(hz / 440.0)
    env = attack * np.exp(-decay_rate * t)
    # 基音 + 少量柔和二次、三次泛音 + 极轻的钟感泛音
    sig = (
        1.00 * np.sin(2.0 * math.pi * hz * t)
        + 0.22 * np.sin(2.0 * math.pi * 2.0 * hz * t) * np.exp(-1.6 * decay_rate * t)
        + 0.07 * np.sin(2.0 * math.pi * 3.0 * hz * t) * np.exp(-2.8 * decay_rate * t)
        + 0.04 * np.sin(2.0 * math.pi * 4.0 * hz * t) * np.exp(-4.0 * decay_rate * t)
    )
    # 末尾极短淡出防止截断杂音
    fade = min(int(0.015 * RATE), n)
    if fade > 0:
        env[-fade:] *= np.linspace(1.0, 0.0, fade)
    return sig * env * vel


def _render_lead_tone(midi: int, dur_sec: float, vel: float) -> np.ndarray:
    """极纯净的单旋律参考音色（近似柔和电钢琴/木质键盘），避免过强泛音干扰 Lyria 音高识别。"""
    hz = m2hz(midi)
    # 略微短于满时值，保证相邻同音之间有清晰起音轮廓
    play_sec = max(dur_sec * 0.94, 0.12)
    tail_sec = 0.08
    n = int(round((play_sec + tail_sec) * RATE))
    t = np.arange(n, dtype=np.float64) / RATE
    att = np.minimum(t / 0.008, 1.0)
    # 保持段平缓微降，尾段柔和收起
    body = np.exp(-1.35 * t)
    release = np.where(t > play_sec, np.maximum(0.0, 1.0 - (t - play_sec) / tail_sec), 1.0)
    env = att * body * release
    sig = (
        1.00 * np.sin(2.0 * math.pi * hz * t)
        + 0.20 * np.sin(2.0 * math.pi * 2.0 * hz * t) * np.exp(-2.5 * t)
        + 0.05 * np.sin(2.0 * math.pi * 3.0 * hz * t) * np.exp(-4.5 * t)
    )
    return sig * env * vel


def _render_warm_pad_chord(midis: Sequence[int], dur_sec: float, vel: float) -> np.ndarray:
    """柔暖和弦托底，仅用于本地试听 Preview，不混入 Lead 参考 WAV。"""
    n = int(round((dur_sec + 0.45) * RATE))
    t = np.arange(n, dtype=np.float64) / RATE
    att = np.minimum(t / 0.16, 1.0)
    rel_start = dur_sec
    rel = np.where(t > rel_start, np.maximum(0.0, 1.0 - (t - rel_start) / 0.45), 1.0)
    env = att * rel * (0.78 + 0.22 * np.exp(-0.5 * t))
    sig = np.zeros(n, dtype=np.float64)
    for m in midis:
        hz = m2hz(m)
        sig += (
            0.55 * np.sin(2.0 * math.pi * hz * t)
            + 0.22 * np.sin(2.0 * math.pi * hz * 1.0018 * t)
            + 0.10 * np.sin(2.0 * math.pi * 2.0 * hz * t)
        )
    if midis:
        sig /= math.sqrt(len(midis))
    return sig * env * vel


def _write_wav_mono(path: pathlib.Path, audio: np.ndarray, peak: float = 0.85) -> None:
    max_val = float(np.max(np.abs(audio)))
    if max_val > 1e-9:
        audio = audio * (peak / max_val)
    pcm = np.clip(np.round(audio * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(RATE)
        wf.writeframes(pcm.tobytes())


def _write_wav_stereo(path: pathlib.Path, left: np.ndarray, right: np.ndarray, peak: float = 0.85) -> None:
    max_val = max(float(np.max(np.abs(left))), float(np.max(np.abs(right))))
    if max_val > 1e-9:
        scale = peak / max_val
        left = left * scale
        right = right * scale
    interleaved = np.empty(left.size * 2, dtype="<i2")
    interleaved[0::2] = np.clip(np.round(left * 32767.0), -32768, 32767).astype("<i2")
    interleaved[1::2] = np.clip(np.round(right * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(RATE)
        wf.writeframes(interleaved.tobytes())


def _simple_room_reverb(mono: np.ndarray, wet: float = 0.16) -> Tuple[np.ndarray, np.ndarray]:
    """极轻量多抽头立体声房间混响，仅用于本地 Preview 听感更温暖。"""
    taps_l = [(0.031, 0.36), (0.067, 0.25), (0.113, 0.17), (0.179, 0.11), (0.257, 0.06)]
    taps_r = [(0.037, 0.34), (0.073, 0.24), (0.127, 0.16), (0.193, 0.10), (0.281, 0.05)]
    out_l = mono.copy()
    out_r = mono.copy()
    n = mono.size
    for delay_s, gain in taps_l:
        d = int(round(delay_s * RATE))
        if d < n:
            out_l[d:] += mono[:-d] * (gain * wet)
    for delay_s, gain in taps_r:
        d = int(round(delay_s * RATE))
        if d < n:
            out_r[d:] += mono[:-d] * (gain * wet)
    return out_l, out_r


def _vlq(value: int) -> bytes:
    """MIDI 可变长度整数编码。"""
    buf = [value & 0x7F]
    value >>= 7
    while value:
        buf.append((value & 0x7F) | 0x80)
        value >>= 7
    return bytes(reversed(buf))


def _midi_chunk(tag: bytes, payload: bytes) -> bytes:
    return tag + struct.pack(">I", len(payload)) + payload


def _encode_track(events: List[Tuple[int, int, bytes]]) -> bytes:
    """events 项为 (tick, sort_order, raw_bytes)。"""
    events.sort(key=lambda e: (e[0], e[1]))
    data = bytearray()
    last_tick = 0
    for tick, _, raw in events:
        delta = max(0, tick - last_tick)
        data.extend(_vlq(delta))
        data.extend(raw)
        last_tick = tick
    # End of Track
    data.extend(_vlq(0))
    data.extend(b"\xFF\x2F\x00")
    return _midi_chunk(b"MTrk", bytes(data))


def _write_midi_type1(
    path: pathlib.Path,
    bpm: float,
    numerator: int,
    denominator: int,
    melody: Sequence[NoteEvent],
    chords: Sequence[ChordEvent],
    title: str,
) -> None:
    tpq = 480
    tempo_us = int(round(60_000_000.0 / bpm))
    denom_pow = int(round(math.log2(denominator)))

    # Track 0: 速度与拍号元信息
    title_bytes = title.encode("ascii", errors="ignore")
    meta: List[Tuple[int, int, bytes]] = [
        (0, 0, b"\xFF\x03" + _vlq(len(title_bytes)) + title_bytes),
        (0, 1, b"\xFF\x51\x03" + tempo_us.to_bytes(3, "big")),
        (0, 2, b"\xFF\x58\x04" + bytes([numerator, denom_pow, 24, 8])),
    ]

    # Track 1: 主旋律（Program 10 = Music Box / Glockenspiel 家族）
    mel_name = b"Melody"
    t_mel: List[Tuple[int, int, bytes]] = [
        (0, 0, b"\xFF\x03" + _vlq(len(mel_name)) + mel_name),
        (0, 1, bytes([0xC0, 10])),
    ]
    for ev in melody:
        on_t = int(round(ev.beat * tpq))
        off_t = max(on_t + 1, int(round((ev.beat + ev.dur * 0.95) * tpq)))
        vel_i = max(1, min(127, int(round(ev.vel * 127))))
        t_mel.append((on_t, 3, bytes([0x90, ev.midi, vel_i])))
        t_mel.append((off_t, 2, bytes([0x80, ev.midi, 0])))

    # Track 2: 温暖和弦（Program 0 = Acoustic Grand / Felt Piano）
    chd_name = b"Chords"
    t_chd: List[Tuple[int, int, bytes]] = [
        (0, 0, b"\xFF\x03" + _vlq(len(chd_name)) + chd_name),
        (0, 1, bytes([0xC1, 0])),
    ]
    for ch in chords:
        on_t = int(round(ch.beat * tpq))
        off_t = max(on_t + 1, int(round((ch.beat + ch.dur * 0.96) * tpq)))
        vel_i = max(1, min(127, int(round(ch.vel * 127))))
        for m in ch.midis:
            t_chd.append((on_t, 3, bytes([0x91, m, vel_i])))
            t_chd.append((off_t, 2, bytes([0x81, m, 0])))

    header = _midi_chunk(b"MThd", struct.pack(">HHH", 1, 3, tpq))
    body = _encode_track(meta) + _encode_track(t_mel) + _encode_track(t_chd)
    path.write_bytes(header + body)


def _render_piece(
    melody: Sequence[NoteEvent],
    chords: Sequence[ChordEvent],
    bpm: float,
    total_beats: float,
    lead_wav: pathlib.Path,
    preview_wav: pathlib.Path,
    midi_path: pathlib.Path,
    numerator: int,
    denominator: int,
    title: str,
) -> float:
    beat_sec = 60.0 / bpm
    duration_sec = total_beats * beat_sec
    n_total = int(round(duration_sec * RATE))

    lead_buf = np.zeros(n_total, dtype=np.float64)
    box_buf = np.zeros(n_total, dtype=np.float64)
    pad_buf = np.zeros(n_total, dtype=np.float64)

    for ev in melody:
        start = int(round(ev.beat * beat_sec * RATE))
        if start < 0 or start >= n_total:
            continue
        dur_s = ev.dur * beat_sec
        seg_l = _render_lead_tone(ev.midi, dur_s, ev.vel)
        end_l = min(n_total, start + seg_l.size)
        lead_buf[start:end_l] += seg_l[: end_l - start]

        seg_b = _render_music_box_note(ev.midi, dur_s, ev.vel)
        end_b = min(n_total, start + seg_b.size)
        box_buf[start:end_b] += seg_b[: end_b - start]

    for ch in chords:
        start = int(round(ch.beat * beat_sec * RATE))
        if start < 0 or start >= n_total:
            continue
        seg_p = _render_warm_pad_chord(ch.midis, ch.dur * beat_sec, ch.vel)
        end_p = min(n_total, start + seg_p.size)
        pad_buf[start:end_p] += seg_p[: end_p - start]

    # 尾端 0.4 秒温柔淡出，杜绝爆音
    tail_n = min(int(0.4 * RATE), n_total)
    fade = np.linspace(1.0, 0.0, tail_n)
    lead_buf[-tail_n:] *= fade
    box_buf[-tail_n:] *= fade
    pad_buf[-tail_n:] *= fade

    _write_wav_mono(lead_wav, lead_buf, peak=0.82)

    preview_mix = box_buf * 0.72 + pad_buf * 0.48
    pl, pr = _simple_room_reverb(preview_mix, wet=0.22)
    _write_wav_stereo(preview_wav, pl, pr, peak=0.84)

    _write_midi_type1(midi_path, bpm, numerator, denominator, melody, chords, title)
    return duration_sec


# ==============================================================================
# 版本二 v2：原创《今晚，挤一挤》圣诞小屋主题曲（D 大调，4/4，80 BPM，26 小节 = 78 秒）
# 彻底摒弃碎音与多余转折，全曲只围绕一个极清晰、一听就能哼出的 4 小节“问—答”主题：
#   问：3. 2 1 5̣ | 6̣. 1 2— | 4. 3 2 6̣ | 1 7̣ 5̣—
#   答：3. 2 1 5̣ | 6̣. 7̣ 1. 3 | 4 3 2 7̣ | 1———
# 搭配舒展的 B 段长音副歌（G - D/F# - Em7 - A7），最后干净回归 A 主题并柔和落回 D。
# ==============================================================================

def build_cozy_eve() -> Tuple[List[NoteEvent], List[ChordEvent], float, float]:
    bpm = 80.0
    total_bars = 26
    total_beats = total_bars * 4.0  # 104 拍 = 78.00 秒
    melody: List[NoteEvent] = []
    chords: List[ChordEvent] = []

    def add_notes(base_beat: float, items: Sequence[Tuple[float, float, str, float]]) -> None:
        for b, d, n, v in items:
            melody.append(NoteEvent(base_beat + b, d, n2m(n), v))

    def add_chord(beat: float, dur: float, names: Sequence[str], vel: float = 0.34) -> None:
        chords.append(ChordEvent(beat, dur, tuple(n2m(x) for x in names), vel))

    # ── Bar 0-1 (beats 0-8, 0:00-0:06): 极简问候引子（轻轻点出主题前三音） ──
    add_notes(0.0, [
        (0.0, 1.5, "F#5", 0.58), (1.5, 0.5, "E5", 0.54), (2.0, 2.0, "D5", 0.60),
        (4.0, 3.0, "A4", 0.52),
    ])
    add_chord(0.0, 4.0, ("D3", "A3", "F#4"), 0.28)
    add_chord(4.0, 4.0, ("D3", "A3", "E4", "F#4"), 0.26)

    # 定义核心 8 小节 A 主题（相对拍位 0..32），用于首尾完整呼应
    theme_a_q: List[Tuple[float, float, str, float]] = [
        # Bar +0 (D): 3. 2 1 5̣
        (0.0, 1.5, "F#5", 0.92), (1.5, 0.5, "E5", 0.80), (2.0, 1.0, "D5", 0.88), (3.0, 1.0, "A4", 0.80),
        # Bar +1 (G6): 6̣. 1 2—
        (4.0, 1.5, "B4", 0.84), (5.5, 0.5, "D5", 0.80), (6.0, 2.0, "E5", 0.88),
        # Bar +2 (Em9): 4. 3 2 6̣
        (8.0, 1.5, "G5", 0.92), (9.5, 0.5, "F#5", 0.82), (10.0, 1.0, "E5", 0.86), (11.0, 1.0, "B4", 0.78),
        # Bar +3 (A7sus4 -> A7): 1 7̣ 5̣—（温柔悬留等回答）
        (12.0, 1.0, "D5", 0.84), (13.0, 1.0, "C#5", 0.82), (14.0, 2.0, "A4", 0.80),
    ]
    theme_a_ans: List[Tuple[float, float, str, float]] = [
        # Bar +4 (D): 3. 2 1 5̣（原样再现，牢牢钉住记忆点）
        (16.0, 1.5, "F#5", 0.94), (17.5, 0.5, "E5", 0.82), (18.0, 1.0, "D5", 0.90), (19.0, 1.0, "A4", 0.80),
        # Bar +5 (Bm7): 6̣. 7̣ 1. 3（微微上扬，心里一暖）
        (20.0, 1.5, "B4", 0.86), (21.5, 0.5, "C#5", 0.82), (22.0, 1.5, "D5", 0.90), (23.5, 0.5, "F#5", 0.88),
        # Bar +6 (G -> A7): 4 3 2 7̣（导音收拢，顺耳干脆）
        (24.0, 1.0, "G5", 0.92), (25.0, 1.0, "F#5", 0.86), (26.0, 1.0, "E5", 0.84), (27.0, 1.0, "C#5", 0.82),
        # Bar +7 (D): 1———（稳稳落地，留 1 拍呼吸）
        (28.0, 3.0, "D5", 0.94),
    ]

    def add_theme_a_chords(base: float, vel: float = 0.34) -> None:
        add_chord(base + 0.0, 4.0, ("D3", "A3", "F#4"), vel)
        add_chord(base + 4.0, 4.0, ("G2", "D3", "B3"), vel * 0.96)
        add_chord(base + 8.0, 4.0, ("E2", "B2", "G3", "D4"), vel * 0.96)
        add_chord(base + 12.0, 2.0, ("A2", "E3", "G3", "D4"), vel * 0.95)
        add_chord(base + 14.0, 2.0, ("A2", "E3", "G3", "C#4"), vel)
        add_chord(base + 16.0, 4.0, ("D3", "A3", "F#4"), vel * 1.02)
        add_chord(base + 20.0, 4.0, ("B2", "F#3", "A3", "D4"), vel)
        add_chord(base + 24.0, 2.0, ("G2", "D3", "B3"), vel)
        add_chord(base + 26.0, 2.0, ("A2", "E3", "G3", "C#4"), vel)
        add_chord(base + 28.0, 4.0, ("D3", "A3", "F#4"), vel * 1.04)

    # ── Bar 2-9 (beats 8-40, 0:06-0:30): A 段主主题 ──
    add_notes(8.0, theme_a_q + theme_a_ans)
    add_theme_a_chords(8.0, vel=0.34)

    # ── Bar 10-17 (beats 40-72, 0:30-0:54): B 段舒展长音副歌（G - D/F# - Em7 - A7） ──
    add_notes(40.0, [
        # Bar 10 (G): 4— 3 2
        (0.0, 2.0, "G5", 0.92), (2.0, 1.0, "F#5", 0.86), (3.0, 1.0, "E5", 0.84),
        # Bar 11 (D/F#): 3— 1—
        (4.0, 2.0, "F#5", 0.90), (6.0, 2.0, "D5", 0.86),
        # Bar 12 (Em7): 2. 1 6̣ 1
        (8.0, 1.5, "E5", 0.88), (9.5, 0.5, "D5", 0.82), (10.0, 1.0, "B4", 0.80), (11.0, 1.0, "D5", 0.84),
        # Bar 13 (A7sus4 -> A7): 2———（留 1 拍气口）
        (12.0, 3.0, "E5", 0.88),
        # Bar 14 (G): 4— 3 2
        (16.0, 2.0, "G5", 0.94), (18.0, 1.0, "F#5", 0.88), (19.0, 1.0, "E5", 0.86),
        # Bar 15 (D/F#): 5— 3—（树顶星亮起来的暖高点）
        (20.0, 2.0, "A5", 0.96), (22.0, 2.0, "F#5", 0.90),
        # Bar 16 (Em7 -> A7): 4 3 2 7̣（呼应 A 段收句，结构极其干净）
        (24.0, 1.0, "G5", 0.92), (25.0, 1.0, "F#5", 0.86), (26.0, 1.0, "E5", 0.84), (27.0, 1.0, "C#5", 0.82),
        # Bar 17 (D): 1———
        (28.0, 3.0, "D5", 0.94),
    ])
    add_chord(40.0, 4.0, ("G2", "D3", "B3"), 0.36)
    add_chord(44.0, 4.0, ("F#2", "D3", "A3"), 0.35)
    add_chord(48.0, 4.0, ("E2", "B2", "G3", "D4"), 0.35)
    add_chord(52.0, 2.0, ("A2", "E3", "G3", "D4"), 0.34)
    add_chord(54.0, 2.0, ("A2", "E3", "G3", "C#4"), 0.36)
    add_chord(56.0, 4.0, ("G2", "D3", "B3"), 0.37)
    add_chord(60.0, 4.0, ("F#2", "D3", "A3"), 0.38)
    add_chord(64.0, 2.0, ("E2", "B2", "G3", "D4"), 0.36)
    add_chord(66.0, 2.0, ("A2", "E3", "G3", "C#4"), 0.36)
    add_chord(68.0, 4.0, ("D3", "A3", "F#4"), 0.38)

    # ── Bar 18-25 (beats 72-104, 0:54-1:18): A' 主题温暖回归 + 余韵落回 Dmaj9 ──
    # 末尾 Bar 25 把 D5 拉长成温柔收尾，方便循环或自然结束
    theme_a_final = list(theme_a_q) + list(theme_a_ans[:-1]) + [(28.0, 3.6, "D5", 0.88)]
    add_notes(72.0, theme_a_final)
    add_theme_a_chords(72.0, vel=0.31)
    # 末小节换成更柔和透亮的 Dmaj9 托底
    chords[-1] = ChordEvent(100.0, 3.8, (n2m("D3"), n2m("A3"), n2m("E4"), n2m("F#4")), 0.28)

    return melody, chords, bpm, total_beats


# ==============================================================================
# 版本三：公有领域传统圣诞歌《We Wish You a Merry Christmas》
# G 大调，3/4 拍，120 BPM，两遍完整主副歌 + 余韵收束 = 36 小节 = 54.00 秒
# ==============================================================================

def build_we_wish_you() -> Tuple[List[NoteEvent], List[ChordEvent], float, float]:
    bpm = 120.0
    total_bars = 36
    total_beats = total_bars * 3.0  # 108 拍 = 54.00 秒
    melody: List[NoteEvent] = []
    chords: List[ChordEvent] = []

    def one_pass(start_beat: float, oct_shift: int = 0, final_hold: bool = False) -> None:
        # start_beat 对齐弱起 D 所在位置（即小节第 3 拍）
        # 主歌 (beats 0 -> 24): 弱起 1 拍 + 8 小节（共 25 拍，含末尾下一次的弱起前）
        verse: List[Tuple[float, float, str, float]] = [
            (0.0, 1.0, "D4", 0.76),
            # Bar 1-2: We wish you a merry Christmas
            (1.0, 1.0, "G4", 0.88), (2.0, 0.5, "G4", 0.80), (2.5, 0.5, "A4", 0.82),
            (3.0, 0.5, "G4", 0.80), (3.5, 0.5, "F#4", 0.78),
            (4.0, 1.0, "E4", 0.84), (5.0, 1.0, "E4", 0.80), (6.0, 1.0, "E4", 0.80),
            # Bar 3-4: We wish you a merry Christmas
            (7.0, 1.0, "A4", 0.88), (8.0, 0.5, "A4", 0.80), (8.5, 0.5, "B4", 0.84),
            (9.0, 0.5, "A4", 0.80), (9.5, 0.5, "G4", 0.78),
            (10.0, 1.0, "F#4", 0.84), (11.0, 1.0, "D4", 0.78), (12.0, 1.0, "D4", 0.78),
            # Bar 5-6: We wish you a merry Christmas
            (13.0, 1.0, "B4", 0.90), (14.0, 0.5, "B4", 0.82), (14.5, 0.5, "C5", 0.86),
            (15.0, 0.5, "B4", 0.82), (15.5, 0.5, "A4", 0.80),
            (16.0, 1.0, "G4", 0.86), (17.0, 1.0, "E4", 0.80),
            (18.0, 0.5, "D4", 0.76), (18.5, 0.5, "D4", 0.76),
            # Bar 7-8: and a Happy New Year (停 2 拍后接副歌弱起 D4)
            (19.0, 1.0, "E4", 0.84), (20.0, 1.0, "A4", 0.86), (21.0, 1.0, "F#4", 0.84),
            (22.0, 2.0, "G4", 0.92), (24.0, 1.0, "D4", 0.78),
        ]
        # 副歌 (beats 25 -> 49): Good tidings we bring...
        refrain: List[Tuple[float, float, str, float]] = [
            (25.0, 1.0, "G4", 0.88), (26.0, 1.0, "G4", 0.86), (27.0, 1.0, "G4", 0.86),
            (28.0, 2.0, "F#4", 0.88), (30.0, 1.0, "F#4", 0.82),
            (31.0, 1.0, "G4", 0.86), (32.0, 1.0, "F#4", 0.82), (33.0, 1.0, "E4", 0.82),
            (34.0, 2.0, "D4", 0.86), (36.0, 1.0, "A4", 0.86),
            (37.0, 1.0, "B4", 0.90), (38.0, 1.0, "A4", 0.86), (39.0, 1.0, "G4", 0.86),
            (40.0, 1.0, "D5", 0.94), (41.0, 1.0, "D4", 0.78),
            (42.0, 0.5, "D4", 0.76), (42.5, 0.5, "D4", 0.76),
            (43.0, 1.0, "E4", 0.86), (44.0, 1.0, "A4", 0.88), (45.0, 1.0, "F#4", 0.86),
            (46.0, 3.0 if final_hold else 2.0, "G4", 0.95),
        ]
        for b, d, n, v in verse + refrain:
            melody.append(NoteEvent(start_beat + b, d, n2m(n) + 12 * oct_shift, v))

        # 对应三拍子温暖和弦（起于 Bar 1 beat = start_beat + 1.0）
        bar1 = start_beat + 1.0
        prog = [
            # Verse
            (0, 3, ("G3", "B3", "D4")),
            (3, 3, ("C3", "G3", "E4")),
            (6, 3, ("A3", "C4", "E4")),
            (9, 3, ("D3", "A3", "F#4")),
            (12, 3, ("B2", "F#3", "D4")),
            (15, 3, ("E3", "G3", "B3")),
            (18, 1, ("C3", "G3", "E4")),
            (19, 1, ("A2", "E3", "C4")),
            (20, 1, ("D3", "A3", "F#4")),
            (21, 3, ("G3", "B3", "D4")),
            # Refrain
            (24, 3, ("G3", "B3", "D4")),
            (27, 3, ("D3", "A3", "F#4")),
            (30, 3, ("E3", "G3", "B3")),
            (33, 3, ("D3", "A3", "F#4")),
            (36, 3, ("G3", "B3", "D4")),
            (39, 3, ("D3", "A3", "F#4")),
            (42, 1, ("C3", "G3", "E4")),
            (43, 1, ("A2", "E3", "C4")),
            (44, 1, ("D3", "A3", "F#4")),
            (45, 3, ("G3", "B3", "D4")),
        ]
        for off, dur, names in prog:
            chords.append(ChordEvent(bar1 + off, dur, tuple(n2m(x) for x in names), 0.30))

    # 第一遍：beat 2.0 弱起，Bar 1..16（2..50）
    one_pass(2.0, oct_shift=0, final_hold=False)
    # 第二遍：beat 50.0 弱起，高八度微亮或同音区收尾（Bar 17..32，50..99）
    one_pass(50.0, oct_shift=1, final_hold=True)
    # 末尾 3 小节柔和回响：G3-B3-D4-G4（beat 99..108 渐弱收束）
    melody.append(NoteEvent(99.0, 4.5, n2m("G5"), 0.70))
    chords.append(ChordEvent(99.0, 7.5, (n2m("G3"), n2m("B3"), n2m("D4"), n2m("G4")), 0.24))

    return melody, chords, bpm, total_beats


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    # 生成版本二：原创《今晚，挤一挤》
    m2, c2, bpm2, beats2 = build_cozy_eve()
    d2 = _render_piece(
        m2, c2, bpm2, beats2,
        OUT_DIR / "02-Cozy-Eve-Lead.wav",
        OUT_DIR / "02-Cozy-Eve-Preview.wav",
        OUT_DIR / "02-Cozy-Eve-Sketch.mid",
        numerator=4, denominator=4,
        title="Cozy Eve - Original (Chimes Motif)",
    )
    print(f"[OK] 02-Cozy-Eve: {d2:.2f}s | {bpm2:.0f} BPM | D major | {len(m2)} notes | {len(c2)} chords")

    # 生成版本三：传统圣诞歌《We Wish You a Merry Christmas》
    m3, c3, bpm3, beats3 = build_we_wish_you()
    d3 = _render_piece(
        m3, c3, bpm3, beats3,
        OUT_DIR / "03-We-Wish-Lead.wav",
        OUT_DIR / "03-We-Wish-Preview.wav",
        OUT_DIR / "03-We-Wish-Sketch.mid",
        numerator=3, denominator=4,
        title="We Wish You a Merry Christmas (Traditional G major)",
    )
    print(f"[OK] 03-We-Wish: {d3:.2f}s | {bpm3:.0f} BPM | G major | {len(m3)} notes | {len(c3)} chords")


if __name__ == "__main__":
    main()

"""圣诞小屋《今晚，挤一挤》核心动机小样生成脚本（仅 8~9 小节，先听动机再扩写）。

提供三个风格截然不同、但声部自然流畅、零生硬转折的核心动机小样，
全部采用柔和的“毛毡钢琴 + 左手温柔分解和弦”渲染，便于直接判断旋律好不好听：

1. Motif-A-WindowSnow（《窗边的雪花》）
   - Eb 大调，4/4 拍，82 BPM，8 小节（约 23.4 秒）
   - 安静、温暖、有电影感与雪夜客厅呼吸感。
2. Motif-B-StarCookies（《星星饼干刚出炉》）
   - A 大调，4/4 拍，104 BPM，8 小节（约 18.5 秒）
   - 明快俏皮、五声骨干、像独立生活模拟游戏的阳光小屋日常。
3. Motif-C-SnowglobeWaltz（《雪夜水晶球华尔兹》）
   - Bb 大调，3/4 拍，96 BPM，9 小节（约 16.9 秒）
   - 优雅甜美的经典下行低音（Bb-A-G-F-Eb-D-C-F-Bb）童话圣诞八音盒圆舞曲。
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
    if len(name) >= 3 and name[1] in ("#", "b"):
        pitch, octave = name[:2], int(name[2:])
    else:
        pitch, octave = name[:1], int(name[1:])
    return (octave + 1) * 12 + NOTE_MAP[pitch]


def m2hz(midi: float) -> float:
    return 440.0 * (2.0 ** ((midi - 69.0) / 12.0))


@dataclass
class NoteEv:
    beat: float
    dur: float
    midi: int
    vel: float = 0.80


def _felt_piano_note(midi: int, dur_sec: float, vel: float, brightness: float = 1.0) -> np.ndarray:
    """温暖柔和的毛毡钢琴单音：泛音随高音和时长自然衰减，杜绝电子刺耳感。"""
    hz = m2hz(midi)
    # 模拟轻踩延音踏板后的温暖余韵
    sustain = min(max(dur_sec + 0.65, 0.90), 3.2)
    n = int(round(sustain * RATE))
    t = np.arange(n, dtype=np.float64) / RATE

    # 略软的毛毡敲击起音（10ms）
    attack = 1.0 - np.exp(-t / 0.0045)
    # 音高越高衰减越快
    base_decay = 1.15 * math.pow(hz / 261.63, 0.42)

    # 低通特性：越高次泛音越弱、衰减越快；高音区自动更柔和
    hi_damp = 1.0 / (1.0 + math.pow(hz / 700.0, 1.3))
    b = brightness * (0.45 + 0.55 * vel) * hi_damp

    sig = (
        1.00 * np.sin(2.0 * math.pi * hz * t) * np.exp(-base_decay * t)
        + 0.34 * b * np.sin(2.0 * math.pi * 2.0 * hz * t) * np.exp(-base_decay * 1.9 * t)
        + 0.14 * b * np.sin(2.0 * math.pi * 3.0 * hz * t) * np.exp(-base_decay * 3.1 * t)
        + 0.05 * b * np.sin(2.0 * math.pi * 4.0 * hz * t) * np.exp(-base_decay * 4.6 * t)
        # 极轻微同音双弦失谐，增加真实木箱温暖厚度
        + 0.18 * np.sin(2.0 * math.pi * (hz * 1.0009) * t + 0.4) * np.exp(-base_decay * 1.2 * t)
    )

    # 极轻的毛毡槌低频触感（前 25ms）
    thump_n = min(int(0.025 * RATE), n)
    if thump_n > 0:
        tt = t[:thump_n]
        sig[:thump_n] += 0.04 * vel * np.sin(2.0 * math.pi * 115.0 * tt) * np.exp(-160.0 * tt)

    # 柔和释放包络：在时值结束后平缓收尾
    rel_start = dur_sec + 0.25
    rel_len = max(sustain - rel_start, 0.25)
    rel = np.where(t > rel_start, np.maximum(0.0, np.cos(0.5 * math.pi * np.minimum(1.0, (t - rel_start) / rel_len))), 1.0)
    return sig * attack * rel * vel


def _celesta_note(midi: int, dur_sec: float, vel: float) -> np.ndarray:
    """清透圆润的钢片琴点缀音，轻轻叠在高八度或主音上增加圣诞微光。"""
    hz = m2hz(midi)
    sustain = min(max(dur_sec + 0.8, 1.0), 2.4)
    n = int(round(sustain * RATE))
    t = np.arange(n, dtype=np.float64) / RATE
    att = 1.0 - np.exp(-t / 0.003)
    d = 2.0 * math.pow(hz / 523.25, 0.35)
    sig = (
        1.00 * np.sin(2.0 * math.pi * hz * t) * np.exp(-d * t)
        + 0.16 * np.sin(2.0 * math.pi * 2.0 * hz * t) * np.exp(-d * 2.5 * t)
        + 0.05 * np.sin(2.0 * math.pi * 4.0 * hz * t) * np.exp(-d * 5.0 * t)
    )
    fade = min(int(0.04 * RATE), n)
    if fade > 0:
        sig[-fade:] *= np.linspace(1.0, 0.0, fade)
    return sig * att * vel


def _warm_room_stereo(left_in: np.ndarray, right_in: np.ndarray, wet: float = 0.22) -> Tuple[np.ndarray, np.ndarray]:
    """柔和立体声小客厅混响（带自然高频吸收）。"""
    taps_l = [(0.023, 0.34), (0.049, 0.25), (0.083, 0.18), (0.127, 0.13), (0.181, 0.09), (0.241, 0.05)]
    taps_r = [(0.029, 0.32), (0.053, 0.24), (0.089, 0.17), (0.137, 0.12), (0.193, 0.08), (0.257, 0.05)]
    n = left_in.size
    rev_l = np.zeros(n, dtype=np.float64)
    rev_r = np.zeros(n, dtype=np.float64)
    mono = 0.5 * (left_in + right_in)
    for delay_s, g in taps_l:
        d = int(round(delay_s * RATE))
        if d < n:
            rev_l[d:] += mono[:-d] * g
    for delay_s, g in taps_r:
        d = int(round(delay_s * RATE))
        if d < n:
            rev_r[d:] += mono[:-d] * g
    # 对混响尾做一阶简单平滑低通，让空气感温暖不刺耳
    for buf in (rev_l, rev_r):
        buf[1:] = 0.65 * buf[1:] + 0.35 * buf[:-1]
    return left_in + rev_l * wet, right_in + rev_r * wet


def _write_wav_stereo(path: pathlib.Path, left: np.ndarray, right: np.ndarray, peak: float = 0.80) -> None:
    m = max(float(np.max(np.abs(left))), float(np.max(np.abs(right))))
    if m > 1e-9:
        s = peak / m
        left = left * s
        right = right * s
    inter = np.empty(left.size * 2, dtype="<i2")
    inter[0::2] = np.clip(np.round(left * 32767.0), -32768, 32767).astype("<i2")
    inter[1::2] = np.clip(np.round(right * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(RATE)
        wf.writeframes(inter.tobytes())


def _vlq(v: int) -> bytes:
    buf = [v & 0x7F]
    v >>= 7
    while v:
        buf.append((v & 0x7F) | 0x80)
        v >>= 7
    return bytes(reversed(buf))


def _midi_chunk(tag: bytes, payload: bytes) -> bytes:
    return tag + struct.pack(">I", len(payload)) + payload


def _encode_track(events: List[Tuple[int, int, bytes]]) -> bytes:
    events.sort(key=lambda e: (e[0], e[1]))
    out = bytearray()
    last = 0
    for tick, _, raw in events:
        out.extend(_vlq(max(0, tick - last)))
        out.extend(raw)
        last = tick
    out.extend(b"\x00\xFF\x2F\x00")
    return _midi_chunk(b"MTrk", bytes(out))


def _write_midi(path: pathlib.Path, bpm: float, num: int, den: int, mel: Sequence[NoteEv], acc: Sequence[NoteEv], title: str) -> None:
    tpq = 480
    tempo_us = int(round(60_000_000.0 / bpm))
    tb = title.encode("ascii", errors="ignore")
    t0 = [
        (0, 0, b"\xFF\x03" + _vlq(len(tb)) + tb),
        (0, 1, b"\xFF\x51\x03" + tempo_us.to_bytes(3, "big")),
        (0, 2, b"\xFF\x58\x04" + bytes([num, int(round(math.log2(den))), 24, 8])),
    ]
    t1 = [(0, 0, b"\xFF\x03\x06Melody"), (0, 1, bytes([0xC0, 0]))]
    for ev in mel:
        on = int(round(ev.beat * tpq))
        off = max(on + 1, int(round((ev.beat + ev.dur * 0.94) * tpq)))
        v = max(1, min(127, int(round(ev.vel * 127))))
        t1.append((on, 3, bytes([0x90, ev.midi, v])))
        t1.append((off, 2, bytes([0x80, ev.midi, 0])))
    t2 = [(0, 0, b"\xFF\x03\x0ACompanion"), (0, 1, bytes([0xC1, 0]))]
    for ev in acc:
        on = int(round(ev.beat * tpq))
        off = max(on + 1, int(round((ev.beat + ev.dur * 0.94) * tpq)))
        v = max(1, min(127, int(round(ev.vel * 127))))
        t2.append((on, 3, bytes([0x91, ev.midi, v])))
        t2.append((off, 2, bytes([0x81, ev.midi, 0])))
    hdr = _midi_chunk(b"MThd", struct.pack(">HHH", 1, 3, tpq))
    path.write_bytes(hdr + _encode_track(t0) + _encode_track(t1) + _encode_track(t2))


def _render_motif(
    name: str,
    title: str,
    bpm: float,
    num: int,
    den: int,
    total_beats: float,
    mel: Sequence[NoteEv],
    acc: Sequence[NoteEv],
    celesta_layer: float = 0.22,
) -> float:
    beat_s = 60.0 / bpm
    dur_s = total_beats * beat_s + 1.4  # 留 1.4 秒自然余韵
    n = int(round(dur_s * RATE))
    L = np.zeros(n, dtype=np.float64)
    R = np.zeros(n, dtype=np.float64)

    for ev in mel:
        st = int(round(ev.beat * beat_s * RATE))
        if st >= n:
            continue
        seg = _felt_piano_note(ev.midi, ev.dur * beat_s, ev.vel, brightness=1.05)
        ed = min(n, st + seg.size)
        # 主旋律略靠中右，清澈温暖
        L[st:ed] += seg[: ed - st] * 0.56
        R[st:ed] += seg[: ed - st] * 0.64
        if celesta_layer > 0.0:
            cseg = _celesta_note(ev.midi + 12, ev.dur * beat_s * 0.8, ev.vel * celesta_layer)
            ced = min(n, st + cseg.size)
            L[st:ced] += cseg[: ced - st] * 0.52
            R[st:ced] += cseg[: ced - st] * 0.44

    for ev in acc:
        st = int(round(ev.beat * beat_s * RATE))
        if st >= n:
            continue
        seg = _felt_piano_note(ev.midi, ev.dur * beat_s, ev.vel, brightness=0.72)
        ed = min(n, st + seg.size)
        # 左手分解伴奏略偏中左，稳稳托底不抢旋律
        L[st:ed] += seg[: ed - st] * 0.62
        R[st:ed] += seg[: ed - st] * 0.52

    L, R = _warm_room_stereo(L, R, wet=0.22)
    fade = min(int(0.5 * RATE), n)
    ramp = np.linspace(1.0, 0.0, fade)
    L[-fade:] *= ramp
    R[-fade:] *= ramp

    _write_wav_stereo(OUT_DIR / f"{name}.wav", L, R, peak=0.80)
    _write_midi(OUT_DIR / f"{name}.mid", bpm, num, den, mel, acc, title)
    return dur_s


# ==============================================================================
# 动机 A：《窗边的雪花》—— Eb 大调，4/4，82 BPM，安静温暖治愈钢琴
# ==============================================================================

def build_motif_a() -> Tuple[List[NoteEv], List[NoteEv], float, float]:
    bpm = 82.0
    total_beats = 32.0
    raw_mel = [
        # Bar 1 (Eb): 3. 5 6 5
        (0.0, 1.5, "G4", 0.82), (1.5, 0.5, "Bb4", 0.78), (2.0, 1.0, "C5", 0.86), (3.0, 1.0, "Bb4", 0.78),
        # Bar 2 (Bb/D): 5 4 3 2—
        (4.0, 1.0, "Bb4", 0.82), (5.0, 0.5, "Ab4", 0.76), (5.5, 0.5, "G4", 0.74), (6.0, 2.0, "F4", 0.80),
        # Bar 3 (Cm7): 3. 2 1 5̣
        (8.0, 1.5, "G4", 0.82), (9.5, 0.5, "F4", 0.76), (10.0, 1.0, "Eb4", 0.78), (11.0, 1.0, "Bb3", 0.72),
        # Bar 4 (Abmaj7 -> Bb): 6̣. 1 2—
        (12.0, 1.5, "C4", 0.76), (13.5, 0.5, "Eb4", 0.76), (14.0, 2.0, "F4", 0.80),
        # Bar 5 (Abmaj7): 3. 4 5 1̇
        (16.0, 1.5, "G4", 0.84), (17.5, 0.5, "Ab4", 0.80), (18.0, 1.0, "Bb4", 0.86), (19.0, 1.0, "Eb5", 0.90),
        # Bar 6 (Eb/G): 7 6 5 3—（大跳后自然级进回落）
        (20.0, 0.5, "D5", 0.84), (20.5, 0.5, "C5", 0.80), (21.0, 1.0, "Bb4", 0.84), (22.0, 2.0, "G4", 0.80),
        # Bar 7 (Fm7 -> Bb7): 4 3 2 7̣
        (24.0, 1.0, "Ab4", 0.82), (25.0, 1.0, "G4", 0.78), (26.0, 1.0, "F4", 0.78), (27.0, 1.0, "D4", 0.76),
        # Bar 8 (Eb): 1———
        (28.0, 3.6, "Eb4", 0.84),
    ]
    mel = [NoteEv(b, d, n2m(n), v) for b, d, n, v in raw_mel]

    # 左手温暖分解流动伴奏（每拍 1 个柔和音）
    arp_bars = [
        (0.0,  ["Eb2", "Bb2", "Eb3", "G3",  "Bb2", "Eb3", "G3",  "Bb2"]),  # Eb
        (4.0,  ["D2",  "Bb2", "F3",  "Bb2", "D3",  "F3",  "Bb2", "F3"]),   # Bb/D
        (8.0,  ["C2",  "G2",  "Eb3", "G3",  "Bb2", "Eb3", "G2",  "Bb2"]),  # Cm7
        (12.0, ["Ab2", "Eb3", "G3",  "Eb3", "Bb2", "F3",  "Bb3", "F3"]),   # Abmaj7 -> Bb
        (16.0, ["Ab2", "Eb3", "C4",  "Eb3", "G3",  "Eb3", "C3",  "Eb3"]),  # Abmaj7
        (20.0, ["G2",  "Eb3", "Bb3", "Eb3", "G3",  "Eb3", "Bb2", "Eb3"]),  # Eb/G
        (24.0, ["F2",  "C3",  "Ab3", "C3",  "Bb2", "F3",  "Ab3", "F3"]),   # Fm7 -> Bb7
        (28.0, ["Eb2", "Bb2", "Eb3", "G3",  "Bb3", "G3",  "Eb3"]),         # Eb 温柔收尾
    ]
    acc: List[NoteEv] = []
    for base, notes in arp_bars:
        for idx, nm in enumerate(notes):
            acc.append(NoteEv(base + idx * 0.5, 1.1 if idx == 0 else 0.75, n2m(nm), 0.42 if idx in (0, 4) else 0.30))

    return mel, acc, bpm, total_beats


# ==============================================================================
# 动机 B：《星星饼干刚出炉》—— A 大调，4/4，104 BPM，轻快俏皮阳光小屋日常
# ==============================================================================

def build_motif_b() -> Tuple[List[NoteEv], List[NoteEv], float, float]:
    bpm = 104.0
    total_beats = 32.0
    raw_mel = [
        # Bar 1 (A): 3 5 6 5 3
        (0.0, 0.5, "C#5", 0.84), (0.5, 0.5, "E5", 0.86), (1.0, 1.0, "F#5", 0.90),
        (2.0, 1.0, "E5", 0.84), (3.0, 1.0, "C#5", 0.80),
        # Bar 2 (D): 4 5 6 4—
        (4.0, 0.5, "D5", 0.84), (4.5, 0.5, "E5", 0.84), (5.0, 1.0, "F#5", 0.88), (6.0, 2.0, "D5", 0.84),
        # Bar 3 (Bm7): 2 3 4 3 2
        (8.0, 0.5, "B4", 0.82), (8.5, 0.5, "C#5", 0.82), (9.0, 1.0, "D5", 0.86),
        (10.0, 1.0, "C#5", 0.82), (11.0, 1.0, "B4", 0.78),
        # Bar 4 (E7): 7̣ 2 5—
        (12.0, 1.0, "G#4", 0.78), (13.0, 1.0, "B4", 0.82), (14.0, 2.0, "E5", 0.86),
        # Bar 5 (A): 3 5 6 5 3（原样再现，牢记记忆点！）
        (16.0, 0.5, "C#5", 0.86), (16.5, 0.5, "E5", 0.88), (17.0, 1.0, "F#5", 0.92),
        (18.0, 1.0, "E5", 0.86), (19.0, 1.0, "C#5", 0.82),
        # Bar 6 (F#m7): 6 5 3 2 1（纯五声丝滑下落）
        (20.0, 1.0, "F#5", 0.88), (21.0, 0.5, "E5", 0.82), (21.5, 0.5, "C#5", 0.80),
        (22.0, 1.0, "B4", 0.80), (23.0, 1.0, "A4", 0.80),
        # Bar 7 (Bm7 -> E7): 2 3 4 3 2
        (24.0, 1.0, "B4", 0.82), (25.0, 0.5, "C#5", 0.80), (25.5, 0.5, "D5", 0.84),
        (26.0, 1.0, "C#5", 0.82), (27.0, 1.0, "B4", 0.80),
        # Bar 8 (A): 1———
        (28.0, 3.5, "A4", 0.86),
    ]
    mel = [NoteEv(b, d, n2m(n), v) for b, d, n, v in raw_mel]

    # 轻快干净的“低音 + 轻和弦”弹跳伴奏（1 拍低音，2 拍轻和弦，3 拍低音五度，4 拍轻和弦）
    prog = [
        (0.0,  "A2",  "E3",  ["A3", "C#4", "E4"]),
        (4.0,  "D2",  "A2",  ["A3", "D4",  "F#4"]),
        (8.0,  "B2",  "F#3", ["A3", "B3",  "D4"]),
        (12.0, "E2",  "B2",  ["G#3","B3",  "D4"]),
        (16.0, "A2",  "E3",  ["A3", "C#4", "E4"]),
        (20.0, "F#2", "C#3", ["A3", "C#4", "E4"]),
        (24.0, "B2",  "E2",  ["A3", "B3",  "D4"]),  # 前两拍 Bm7，后两拍切 E7
    ]
    acc: List[NoteEv] = []
    for base, b1, b3, chord in prog:
        acc.append(NoteEv(base + 0.0, 0.9, n2m(b1), 0.44))
        for nm in chord:
            acc.append(NoteEv(base + 1.0, 0.65, n2m(nm), 0.25))
        if base == 24.0:
            acc.append(NoteEv(base + 2.0, 0.9, n2m("E2"), 0.44))
            for nm in ("G#3", "B3", "D4"):
                acc.append(NoteEv(base + 3.0, 0.7, n2m(nm), 0.26))
        else:
            acc.append(NoteEv(base + 2.0, 0.9, n2m(b3), 0.38))
            for nm in chord:
                acc.append(NoteEv(base + 3.0, 0.65, n2m(nm), 0.24))
    # Bar 8: 温暖轻琶收尾 A
    for idx, nm in enumerate(["A2", "E3", "A3", "C#4", "E4"]):
        acc.append(NoteEv(28.0 + idx * 0.25, 2.5, n2m(nm), 0.38 if idx == 0 else 0.28))

    return mel, acc, bpm, total_beats


# ==============================================================================
# 动机 C：《雪夜水晶球华尔兹》—— Bb 大调，3/4，96 BPM，9 小节优雅下行低音
# ==============================================================================

def build_motif_c() -> Tuple[List[NoteEv], List[NoteEv], float, float]:
    bpm = 96.0
    total_beats = 27.0  # 9 小节 × 3 拍
    raw_mel = [
        # Bar 1 (Bb): 5. 4 3
        (0.0, 1.5, "F5", 0.86), (1.5, 0.5, "Eb5", 0.80), (2.0, 1.0, "D5", 0.84),
        # Bar 2 (F/A): 2— 1
        (3.0, 2.0, "C5", 0.84), (5.0, 1.0, "Bb4", 0.78),
        # Bar 3 (Gm7): 3. 2 1
        (6.0, 1.5, "D5", 0.84), (7.5, 0.5, "C5", 0.78), (8.0, 1.0, "Bb4", 0.82),
        # Bar 4 (Dm7): 7̣— 5̣
        (9.0, 2.0, "A4", 0.82), (11.0, 1.0, "F4", 0.76),
        # Bar 5 (Eb): 6̣. 7̣ 1
        (12.0, 1.5, "G4", 0.80), (13.5, 0.5, "A4", 0.78), (14.0, 1.0, "Bb4", 0.84),
        # Bar 6 (Bb/D): 3— 1
        (15.0, 2.0, "D5", 0.86), (17.0, 1.0, "Bb4", 0.80),
        # Bar 7 (Cm7): 2. 3 4
        (18.0, 1.5, "C5", 0.84), (19.5, 0.5, "D5", 0.82), (20.0, 1.0, "Eb5", 0.88),
        # Bar 8 (F7): 3 2—
        (21.0, 1.0, "D5", 0.84), (22.0, 2.0, "C5", 0.82),
        # Bar 9 (Bb): 1——
        (24.0, 3.0, "Bb4", 0.86),
    ]
    mel = [NoteEv(b, d, n2m(n), v) for b, d, n, v in raw_mel]

    # 黄金下行低音华尔兹伴奏（Bb → A → G → F → Eb → D → C → F → Bb）
    waltz_bars = [
        (0.0,  "Bb2", ["F3", "D4"]),
        (3.0,  "A2",  ["F3", "C4"]),
        (6.0,  "G2",  ["D3", "Bb3"]),
        (9.0,  "F2",  ["D3", "A3"]),
        (12.0, "Eb2", ["Bb2","G3"]),
        (15.0, "D2",  ["Bb2","F3"]),
        (18.0, "C2",  ["G2", "Eb3"]),
        (21.0, "F2",  ["C3", "A3"]),
    ]
    acc: List[NoteEv] = []
    for base, bass_n, mid in waltz_bars:
        acc.append(NoteEv(base + 0.0, 1.8, n2m(bass_n), 0.44))
        for nm in mid:
            acc.append(NoteEv(base + 1.0, 0.85, n2m(nm), 0.27))
            acc.append(NoteEv(base + 2.0, 0.75, n2m(nm), 0.23))
    # Bar 9 温柔琶音落地 Bb
    for idx, nm in enumerate(["Bb2", "F3", "Bb3", "D4"]):
        acc.append(NoteEv(24.0 + idx * 0.25, 2.8, n2m(nm), 0.40 if idx == 0 else 0.28))

    return mel, acc, bpm, total_beats


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for name, title, builder, num, cel in [
        ("Motif-A-WindowSnow", "Motif A - Window Snow (Eb major)", build_motif_a, 4, 0.16),
        ("Motif-B-StarCookies", "Motif B - Star Cookies (A major)", build_motif_b, 4, 0.24),
        ("Motif-C-SnowglobeWaltz", "Motif C - Snowglobe Waltz (Bb major)", build_motif_c, 3, 0.26),
    ]:
        mel, acc, bpm, beats = builder()
        dur = _render_motif(name, title, bpm, num, 4, beats, mel, acc, celesta_layer=cel)
        print(f"[OK] {name}: {dur:.2f}s | {bpm:.0f} BPM | {num}/4 | {len(mel)} melody notes")


if __name__ == "__main__":
    main()

"""圣诞小屋《今晚，挤一挤》v4（抓耳温暖流行小品）参考音频与 MIDI 生成脚本。

核心升级（针对用户“简单、动听、抓耳”的要求）：
- C 大调，4/4 拍，100 BPM（1 拍 = 0.60s，1 小节 = 2.40s），28 小节 = 67.20 秒。
- 彻底与 001-D（G 大调、60 BPM、慢速摇篮分解开头）和 v3（偏儿歌的 3/4 拍）拉开距离。
- 采用全宇宙最治愈抓耳的温暖进行（Fmaj7 → G6 → Em7 → Am7 → Dm7 → G7 → Fmaj7/G7 → Cmaj9），
  核心 8 小节用“双音轻跳 + 三连模进”，一耳朵就记住、能跟着轻轻哼：
    3 3 5 3 1 | 2 2 3 2 7̣ | 7̣ 7̣ 2 7̣ 5̣ | 6̣. 7̣ 1—— |
    4 4 3 2 1 | 5 5 4 3 2 | 3 2 1 2 7̣ | 1———

输出文件（同目录）：
- 02-Cozy-Eve-v4-Lead.wav     （48 kHz 单声道纯净单旋律底稿，供上传 Lyria 4）
- 02-Cozy-Eve-v4-Preview.wav  （48 kHz 立体声温暖试听版：含弹性轻拨和弦、温柔贝斯与八音盒/钢片琴感）
- 02-Cozy-Eve-v4-Sketch.mid   （Type-1 多轨 MIDI）
"""

from __future__ import annotations

import math
import pathlib
from typing import List, Sequence, Tuple

import numpy as np

from build_christmas_refs import (
    RATE,
    ChordEvent,
    NoteEvent,
    _render_lead_tone,
    _render_music_box_note,
    _simple_room_reverb,
    _write_midi_type1,
    _write_wav_mono,
    _write_wav_stereo,
    m2hz,
    n2m,
)

OUT_DIR = pathlib.Path(__file__).resolve().parent


def _render_plucked_chord(midis: Sequence[int], dur_sec: float, vel: float) -> np.ndarray:
    """轻快柔和的木吉他/毛毡钢琴轻扫和弦，仅用于本地 Preview 突出律动与抓耳感。"""
    n = int(round((dur_sec + 0.35) * RATE))
    out = np.zeros(n, dtype=np.float64)
    for idx, m in enumerate(midis):
        strum_off = int(round(idx * 0.014 * RATE))
        if strum_off >= n:
            continue
        rem = n - strum_off
        t = np.arange(rem, dtype=np.float64) / RATE
        hz = m2hz(m)
        att = np.minimum(t / 0.006, 1.0)
        env = att * np.exp(-3.2 * t)
        sig = (
            0.85 * np.sin(2.0 * math.pi * hz * t)
            + 0.25 * np.sin(2.0 * math.pi * 2.0 * hz * t) * np.exp(-5.0 * t)
            + 0.08 * np.sin(2.0 * math.pi * 3.0 * hz * t) * np.exp(-8.0 * t)
        )
        out[strum_off:] += sig * env
    if midis:
        out /= math.sqrt(len(midis))
    return out * vel


def _render_soft_bass(midi: int, dur_sec: float, vel: float) -> np.ndarray:
    """圆润温暖的原声低音拨弦，仅用于本地 Preview。"""
    n = int(round((dur_sec + 0.18) * RATE))
    t = np.arange(n, dtype=np.float64) / RATE
    hz = m2hz(midi)
    att = np.minimum(t / 0.010, 1.0)
    env = att * np.exp(-2.8 * t)
    sig = np.sin(2.0 * math.pi * hz * t) + 0.22 * np.sin(2.0 * math.pi * 2.0 * hz * t) * np.exp(-5.5 * t)
    return sig * env * vel


def _render_soft_bell_shaker(vel: float) -> np.ndarray:
    """极轻的圣诞雪橇铃/沙锤点缀，仅用于本地 Preview。"""
    n = int(round(0.09 * RATE))
    rng = np.random.default_rng(20261220)
    noise = rng.standard_normal(n)
    # 简单一阶差分高通，听感轻盈不浑浊
    hp = np.empty_like(noise)
    hp[0] = noise[0]
    hp[1:] = noise[1:] - 0.88 * noise[:-1]
    t = np.arange(n, dtype=np.float64) / RATE
    env = np.minimum(t / 0.004, 1.0) * np.exp(-42.0 * t)
    return hp * env * vel


def build_cozy_eve_v4() -> Tuple[List[NoteEvent], List[ChordEvent], List[Tuple[float, int, float]], float, float]:
    bpm = 100.0
    total_bars = 28
    total_beats = total_bars * 4.0  # 112 拍 = 67.20 秒
    melody: List[NoteEvent] = []
    chords: List[ChordEvent] = []
    bass: List[Tuple[float, int, float]] = []

    def add_m(base_bar: int, items: Sequence[Tuple[float, float, str, float]]) -> None:
        base = base_bar * 4.0
        for b, d, n, v in items:
            melody.append(NoteEvent(base + b, d, n2m(n), v))

    def add_bar_harmony(bar: int, beat_off: float, dur: float, chord_notes: Sequence[str], bass_note: str, vel: float = 0.34) -> None:
        chords.append(ChordEvent(bar * 4.0 + beat_off, dur, tuple(n2m(x) for x in chord_notes), vel))
        bass.append((bar * 4.0 + beat_off, n2m(bass_note), vel * 1.15))

    # ── 核心 8 小节抓耳 Hook（双音轻跳 + 三连模进，一听就会哼！） ──
    hook_8: List[Tuple[float, float, str, float]] = [
        # Bar +0 (Fmaj7): 3 3 5 3 1
        (0.0, 0.5, "E5", 0.90), (0.5, 0.5, "E5", 0.84), (1.0, 1.0, "G5", 0.96),
        (2.0, 1.0, "E5", 0.88), (3.0, 1.0, "C5", 0.82),
        # Bar +1 (G6): 2 2 3 2 7̣
        (4.0, 0.5, "D5", 0.88), (4.5, 0.5, "D5", 0.82), (5.0, 1.0, "E5", 0.92),
        (6.0, 1.0, "D5", 0.84), (7.0, 1.0, "B4", 0.78),
        # Bar +2 (Em7): 7̣ 7̣ 2 7̣ 5̣
        (8.0, 0.5, "B4", 0.86), (8.5, 0.5, "B4", 0.80), (9.0, 1.0, "D5", 0.92),
        (10.0, 1.0, "B4", 0.84), (11.0, 1.0, "G4", 0.78),
        # Bar +3 (Am7): 6̣. 7̣ 1——
        (12.0, 1.5, "A4", 0.84), (13.5, 0.5, "B4", 0.82), (14.0, 2.0, "C5", 0.90),
        # Bar +4 (Dm7): 4 4 3 2 1
        (16.0, 0.5, "F5", 0.92), (16.5, 0.5, "F5", 0.86), (17.0, 1.0, "E5", 0.90),
        (18.0, 1.0, "D5", 0.86), (19.0, 1.0, "C5", 0.82),
        # Bar +5 (G7): 5 5 4 3 2（星光高点！）
        (20.0, 0.5, "G5", 0.96), (20.5, 0.5, "G5", 0.90), (21.0, 1.0, "F5", 0.92),
        (22.0, 1.0, "E5", 0.88), (23.0, 1.0, "D5", 0.84),
        # Bar +6 (Fmaj7 -> G7): 3 2 1 2 7̣
        (24.0, 0.5, "E5", 0.90), (24.5, 0.5, "D5", 0.84), (25.0, 1.0, "C5", 0.86),
        (26.0, 1.0, "D5", 0.86), (27.0, 1.0, "B4", 0.82),
        # Bar +7 (Cmaj9): 1———
        (28.0, 3.2, "C5", 0.94),
    ]

    def add_hook_harmony(start_bar: int, vel: float = 0.34, final_resolve: bool = False) -> None:
        add_bar_harmony(start_bar + 0, 0.0, 4.0, ("F3", "A3", "C4", "E4"), "F2", vel)
        add_bar_harmony(start_bar + 1, 0.0, 4.0, ("G3", "B3", "D4", "E4"), "G2", vel)
        add_bar_harmony(start_bar + 2, 0.0, 4.0, ("E3", "G3", "B3", "D4"), "E2", vel)
        add_bar_harmony(start_bar + 3, 0.0, 4.0, ("A3", "C4", "E4", "G4"), "A2", vel)
        add_bar_harmony(start_bar + 4, 0.0, 4.0, ("D3", "F3", "A3", "C4"), "D2", vel)
        add_bar_harmony(start_bar + 5, 0.0, 4.0, ("G3", "B3", "D4", "F4"), "G2", vel)
        add_bar_harmony(start_bar + 6, 0.0, 2.0, ("F3", "A3", "C4", "E4"), "F2", vel)
        add_bar_harmony(start_bar + 6, 2.0, 2.0, ("G3", "B3", "D4", "F4"), "G2", vel)
        add_bar_harmony(
            start_bar + 7, 0.0, 3.8 if not final_resolve else 4.0,
            ("C3", "E3", "G3", "B3", "D4"), "C2", vel * 1.05,
        )

    # Bar 0-7 (0:00-0:19.2): 第一遍，零前奏直接亮出抓耳 Hook！
    add_m(0, hook_8)
    add_hook_harmony(0, vel=0.31)

    # Bar 8-15 (0:19.2-0:38.4): 第二遍，原样再唱一次，让耳朵彻底记住
    add_m(8, hook_8)
    add_hook_harmony(8, vel=0.36)

    # Bar 16-19 (0:38.4-0:48.0): 4 小节明亮甜美的呼吸过渡（像掀开礼物盒盖子！）
    sparkle_4: List[Tuple[float, float, str, float]] = [
        # Bar 16 (Fmaj7): A5(1.5) G5(0.5) E5(2.0)
        (0.0, 1.5, "A5", 0.94), (1.5, 0.5, "G5", 0.86), (2.0, 2.0, "E5", 0.88),
        # Bar 17 (G6): G5(1.5) E5(0.5) D5(2.0)
        (4.0, 1.5, "G5", 0.92), (5.5, 0.5, "E5", 0.84), (6.0, 2.0, "D5", 0.86),
        # Bar 18 (Em7 -> Am7): E5(1.0) D5(1.0) C5(1.0) D5(1.0)
        (8.0, 1.0, "E5", 0.88), (9.0, 1.0, "D5", 0.84), (10.0, 1.0, "C5", 0.84), (11.0, 1.0, "D5", 0.86),
        # Bar 19 (G7): E5(1.0) G5(1.0) D5(2.0)（轻轻搭回主旋律！）
        (12.0, 1.0, "E5", 0.90), (13.0, 1.0, "G5", 0.92), (14.0, 2.0, "D5", 0.84),
    ]
    add_m(16, sparkle_4)
    add_bar_harmony(16, 0.0, 4.0, ("F3", "A3", "C4", "E4"), "F2", 0.36)
    add_bar_harmony(17, 0.0, 4.0, ("G3", "B3", "D4", "E4"), "G2", 0.36)
    add_bar_harmony(18, 0.0, 2.0, ("E3", "G3", "B3", "D4"), "E2", 0.35)
    add_bar_harmony(18, 2.0, 2.0, ("A3", "C4", "E4", "G4"), "A2", 0.35)
    add_bar_harmony(19, 0.0, 4.0, ("G3", "B3", "D4", "F4"), "G2", 0.37)

    # Bar 20-27 (0:48.0-1:07.2): 主旋律第三次温暖回来，最后稳稳停在 Cmaj9 余韵
    hook_final = list(hook_8[:-1]) + [(28.0, 3.6, "C5", 0.90)]
    add_m(20, hook_final)
    add_hook_harmony(20, vel=0.33, final_resolve=True)

    return melody, chords, bass, bpm, total_beats


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    melody, chords, bass, bpm, total_beats = build_cozy_eve_v4()
    beat_sec = 60.0 / bpm
    duration_sec = total_beats * beat_sec
    n_total = int(round(duration_sec * RATE))

    lead_buf = np.zeros(n_total, dtype=np.float64)
    box_buf = np.zeros(n_total, dtype=np.float64)
    acc_buf = np.zeros(n_total, dtype=np.float64)
    bell_buf = np.zeros(n_total, dtype=np.float64)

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

    # 弹性轻快扫弦伴奏（每小节 1、3 拍轻扫 + 2、4 拍柔和轻点）
    for ch in chords:
        dur_beats = ch.dur
        cur = 0.0
        step = 2.0 if dur_beats >= 2.0 else dur_beats
        while cur < dur_beats - 0.01:
            start = int(round((ch.beat + cur) * beat_sec * RATE))
            if 0 <= start < n_total:
                hit_dur = min(step, dur_beats - cur) * beat_sec
                seg = _render_plucked_chord(ch.midis, hit_dur, ch.vel * (1.0 if cur == 0.0 else 0.72))
                end = min(n_total, start + seg.size)
                acc_buf[start:end] += seg[: end - start]
            cur += step

    for b_beat, b_midi, b_vel in bass:
        start = int(round(b_beat * beat_sec * RATE))
        if 0 <= start < n_total:
            seg = _render_soft_bass(b_midi, 1.8 * beat_sec, b_vel)
            end = min(n_total, start + seg.size)
            acc_buf[start:end] += seg[: end - start]

    # 从第 2 遍（beat 32）起到收尾前（beat 104）加极轻的弱拍圣诞铃铛沙锤律动
    shaker = _render_soft_bell_shaker(0.11)
    beat_i = 32.0
    while beat_i < 104.0:
        if beat_i % 2.0 == 1.0:
            start = int(round(beat_i * beat_sec * RATE))
            end = min(n_total, start + shaker.size)
            if start < n_total:
                bell_buf[start:end] += shaker[: end - start]
        beat_i += 1.0

    # 末尾 0.4 秒温柔淡出
    tail_n = min(int(0.4 * RATE), n_total)
    fade = np.linspace(1.0, 0.0, tail_n)
    lead_buf[-tail_n:] *= fade
    box_buf[-tail_n:] *= fade
    acc_buf[-tail_n:] *= fade
    bell_buf[-tail_n:] *= fade

    _write_wav_mono(OUT_DIR / "02-Cozy-Eve-v4-Lead.wav", lead_buf, peak=0.82)
    preview_mix = box_buf * 0.74 + acc_buf * 0.56 + bell_buf * 0.45
    pl, pr = _simple_room_reverb(preview_mix, wet=0.20)
    _write_wav_stereo(OUT_DIR / "02-Cozy-Eve-v4-Preview.wav", pl, pr, peak=0.84)
    _write_midi_type1(
        OUT_DIR / "02-Cozy-Eve-v4-Sketch.mid",
        bpm, 4, 4, melody, chords,
        "Cozy Eve v4 - Catchy Warm Pop (C major)",
    )
    print(f"[OK] 02-Cozy-Eve-v4: {duration_sec:.2f}s | {bpm:.0f} BPM | C major 4/4 | {len(melody)} notes | {len(chords)} chords")


if __name__ == "__main__":
    main()

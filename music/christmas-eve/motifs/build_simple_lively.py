"""圣诞小屋《今晚，挤一挤》极简少音日常活泼动机小样（动机 F & 动机 G）。

吸取《热可可散步》音符过密、来回折返的教训，参照用户认可的动机 C（21 音）与动机 A（28 音）规律：
每段 8 小节仅 18~23 个音，走直线与清晰大弧线、留足伴奏呼吸空间，用轻快律动带动活泼感而非堆碎音。

1. Motif-F-WarmWhistle（《暖屋吹口哨》）
   - C 大调，4/4 拍，108 BPM，8 小节仅 18 音（约 19.2 秒）
   - 经典下行低音（C → B → A → G → F → E → D → G → C）配极简留白旋律，像在暖屋里吹口哨晃脑袋。
2. Motif-G-RibbonGift（《小铃铛拆礼物》）
   - F 大调，4/4 拍，112 BPM，8 小节仅 23 音（约 18.5 秒）
   - 明亮欢快的直线滑梯乐句，最后由 E5 轻推落上清亮的 F5，节日轻快感更强。
"""

from __future__ import annotations

import pathlib
from typing import List, Tuple

from build_motifs import NoteEv, _render_motif, n2m

OUT_DIR = pathlib.Path(__file__).resolve().parent


def build_motif_f() -> Tuple[List[NoteEv], List[NoteEv], float, float]:
    """动机 F《暖屋吹口哨》：C 大调，4/4 拍，108 BPM，仅 18 音，大留白走直线。"""
    bpm = 108.0
    total_beats = 32.0
    raw_mel = [
        # Bar 1 (C): 5. 3 1—
        (0.0, 1.5, "G5", 0.88), (1.5, 0.5, "E5", 0.82), (2.0, 2.0, "C5", 0.86),
        # Bar 2 (G/B): 2— (后两拍完全留白，让轻快伴奏呼吸)
        (4.0, 2.0, "D5", 0.84),
        # Bar 3 (Am7): 3. 1 6̣—
        (8.0, 1.5, "E5", 0.86), (9.5, 0.5, "C5", 0.80), (10.0, 2.0, "A4", 0.82),
        # Bar 4 (Em7): 7̣— (后两拍完全留白)
        (12.0, 2.0, "B4", 0.82),
        # Bar 5 (Fmaj7): 1 2 3—（纯直线轻走三步）
        (16.0, 1.0, "C5", 0.82), (17.0, 1.0, "D5", 0.84), (18.0, 2.0, "E5", 0.88),
        # Bar 6 (C/E): 5— 3—
        (20.0, 2.0, "G5", 0.90), (22.0, 2.0, "E5", 0.84),
        # Bar 7 (Dm7 -> G7): 4 3 2—（直线柔和滑落）
        (24.0, 1.0, "F5", 0.86), (25.0, 1.0, "E5", 0.84), (26.0, 2.0, "D5", 0.84),
        # Bar 8 (C): 1———
        (28.0, 3.5, "C5", 0.88),
    ]
    mel = [NoteEv(b, d, n2m(n), v) for b, d, n, v in raw_mel]

    # 轻快下行低音弹跳伴奏（C -> B -> A -> G -> F -> E -> D -> G -> C）
    bars = [
        (0.0,  "C3", "G3", ["E3", "G3", "C4"]),
        (4.0,  "B2", "G3", ["D3", "G3", "B3"]),
        (8.0,  "A2", "E3", ["C3", "E3", "G3"]),
        (12.0, "G2", "E3", ["B2", "E3", "G3"]),
        (16.0, "F2", "C3", ["A3", "C4", "E4"]),
        (20.0, "E2", "C3", ["G3", "C4", "E4"]),
    ]
    acc: List[NoteEv] = []
    for base, b1, b3, chd in bars:
        acc.append(NoteEv(base + 0.0, 0.9, n2m(b1), 0.42))
        for nm in chd:
            acc.append(NoteEv(base + 1.0, 0.65, n2m(nm), 0.24))
        acc.append(NoteEv(base + 2.0, 0.9, n2m(b3), 0.36))
        for nm in chd:
            acc.append(NoteEv(base + 3.0, 0.65, n2m(nm), 0.23))
    # Bar 7: Dm7 (2 拍) -> G7 (2 拍)
    acc.append(NoteEv(24.0, 0.9, n2m("D3"), 0.42))
    for nm in ("F3", "A3", "C4"):
        acc.append(NoteEv(25.0, 0.65, n2m(nm), 0.25))
    acc.append(NoteEv(26.0, 0.9, n2m("G2"), 0.42))
    for nm in ("F3", "G3", "B3"):
        acc.append(NoteEv(27.0, 0.65, n2m(nm), 0.25))
    # Bar 8: 温暖轻琶 C
    for idx, nm in enumerate(("C3", "G3", "C4", "E4", "G4")):
        acc.append(NoteEv(28.0 + idx * 0.22, 2.6, n2m(nm), 0.38 if idx == 0 else 0.25))

    return mel, acc, bpm, total_beats


def build_motif_g() -> Tuple[List[NoteEv], List[NoteEv], float, float]:
    """动机 G《小铃铛拆礼物》：F 大调，4/4 拍，112 BPM，仅 23 音，欢快直线滑梯。"""
    bpm = 112.0
    total_beats = 32.0
    raw_mel = [
        # Bar 1 (F): 5 6 1̇—（明亮抬起）
        (0.0, 1.0, "C5", 0.84), (1.0, 1.0, "D5", 0.86), (2.0, 2.0, "F5", 0.90),
        # Bar 2 (Bb): 6. 5 4—（顺滑下落）
        (4.0, 1.5, "D5", 0.86), (5.5, 0.5, "C5", 0.82), (6.0, 2.0, "Bb4", 0.84),
        # Bar 3 (C7): 5 4 3 2（直线滑梯）
        (8.0, 1.0, "C5", 0.84), (9.0, 1.0, "Bb4", 0.82), (10.0, 1.0, "A4", 0.80), (11.0, 1.0, "G4", 0.80),
        # Bar 4 (F): 3—— (留 1.5 拍呼吸)
        (12.0, 2.5, "A4", 0.84),
        # Bar 5 (Dm7): 6 5 3—
        (16.0, 1.0, "D5", 0.86), (17.0, 1.0, "C5", 0.84), (18.0, 2.0, "A4", 0.82),
        # Bar 6 (Gm7): 4 3 2—（平行直线）
        (20.0, 1.0, "Bb4", 0.84), (21.0, 1.0, "A4", 0.80), (22.0, 2.0, "G4", 0.80),
        # Bar 7 (C7): 3 4 5 7（直线轻快上台阶推主音）
        (24.0, 1.0, "A4", 0.82), (25.0, 1.0, "Bb4", 0.84), (26.0, 1.0, "C5", 0.86), (27.0, 1.0, "E5", 0.88),
        # Bar 8 (F): 1̇———（清亮开花收尾！）
        (28.0, 3.5, "F5", 0.90),
    ]
    mel = [NoteEv(b, d, n2m(n), v) for b, d, n, v in raw_mel]

    bars = [
        (0.0,  "F2",  "C3",  ["A3", "C4", "F4"]),
        (4.0,  "Bb2", "F3",  ["D3", "F3", "Bb3"]),
        (8.0,  "C3",  "G3",  ["E3", "G3", "Bb3"]),
        (12.0, "F2",  "C3",  ["A3", "C4", "F4"]),
        (16.0, "D3",  "A3",  ["F3", "A3", "C4"]),
        (20.0, "G2",  "D3",  ["F3", "Bb3","D4"]),
        (24.0, "C3",  "G3",  ["E3", "G3", "Bb3"]),
    ]
    acc: List[NoteEv] = []
    for base, b1, b3, chd in bars:
        acc.append(NoteEv(base + 0.0, 0.85, n2m(b1), 0.42))
        for nm in chd:
            acc.append(NoteEv(base + 1.0, 0.65, n2m(nm), 0.24))
        acc.append(NoteEv(base + 2.0, 0.85, n2m(b3), 0.36))
        for nm in chd:
            acc.append(NoteEv(base + 3.0, 0.65, n2m(nm), 0.23))
    for idx, nm in enumerate(("F2", "C3", "F3", "A3", "C4")):
        acc.append(NoteEv(28.0 + idx * 0.22, 2.6, n2m(nm), 0.38 if idx == 0 else 0.26))

    return mel, acc, bpm, total_beats


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    mf, af, bpmf, bf = build_motif_f()
    df = _render_motif("Motif-F-WarmWhistle", "Motif F - Warm Whistle (C major)", bpmf, 4, 4, bf, mf, af, celesta_layer=0.20)
    print(f"[OK] Motif-F-WarmWhistle: {df:.2f}s | {bpmf:.0f} BPM | 4/4 | {len(mf)} melody notes")

    mg, ag, bpmg, bg = build_motif_g()
    dg = _render_motif("Motif-G-RibbonGift", "Motif G - Ribbon Gift (F major)", bpmg, 4, 4, bg, mg, ag, celesta_layer=0.24)
    print(f"[OK] Motif-G-RibbonGift: {dg:.2f}s | {bpmg:.0f} BPM | 4/4 | {len(mg)} melody notes")


if __name__ == "__main__":
    main()

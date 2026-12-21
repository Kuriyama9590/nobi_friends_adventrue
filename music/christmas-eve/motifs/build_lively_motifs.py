"""圣诞小屋《今晚，挤一挤》活泼日常方向核心动机小样（动机 D & 动机 E）。

针对用户反馈（喜欢 C 的流畅经典和 A 的温暖感，淘汰了呆板的 B，另需要日常、活泼一点的音乐）：
提供两段同样声部丝滑、绝不土气、一听就欢快自在的 8 小节核心动机小样：

1. Motif-D-CocoaStroll（《热可可散步》）
   - C 大调，4/4 拍，112 BPM，8 小节（约 18.5 秒）
   - 轻快优雅的动画日常/暖冬咖啡馆风（类似《魔女宅急便》面包店或暖冬小镇散步感），流畅灵动。
2. Motif-E-CandyCaneHop（《拐杖糖小跳步》）
   - D 大调，6/8 拍轻快摇摆，附点四分音符 84 BPM（1 小节 = 1.43 秒），8 小节重复一遍共 16 小节或 9 小节（约 14.3 秒）
   - 延续 C 最受欢迎的黄金下行低音（D → C# → B → A → G → F# → E → A → D），换成蹦蹦跳跳的圣诞小跑节拍，
     且与游戏现有 chimes.gd D 大调铃音同调。
"""

from __future__ import annotations

import pathlib
from typing import List, Tuple

from build_motifs import NoteEv, _render_motif, n2m

OUT_DIR = pathlib.Path(__file__).resolve().parent


def build_motif_d() -> Tuple[List[NoteEv], List[NoteEv], float, float]:
    """动机 D《热可可散步》：C 大调，4/4 拍，112 BPM，轻快优雅日常小品。"""
    bpm = 112.0
    total_beats = 32.0
    raw_mel = [
        # Bar 1 (Cmaj7): 3 5 3 2 1
        (0.0, 1.0, "E5", 0.86), (1.0, 0.5, "G5", 0.90), (1.5, 0.5, "E5", 0.82),
        (2.0, 1.0, "D5", 0.82), (3.0, 1.0, "C5", 0.80),
        # Bar 2 (Am7): 6̣ 1 3—
        (4.0, 1.0, "A4", 0.80), (5.0, 1.0, "C5", 0.84), (6.0, 2.0, "E5", 0.88),
        # Bar 3 (Dm7): 4 3 2 1 6̣
        (8.0, 1.0, "F5", 0.88), (9.0, 0.5, "E5", 0.82), (9.5, 0.5, "D5", 0.80),
        (10.0, 1.0, "C5", 0.82), (11.0, 1.0, "A4", 0.78),
        # Bar 4 (G7): 7̣. 1 2—
        (12.0, 1.5, "B4", 0.82), (13.5, 0.5, "C5", 0.82), (14.0, 2.0, "D5", 0.86),
        # Bar 5 (Em7): 5 4 3 2 7̣
        (16.0, 1.0, "G5", 0.90), (17.0, 0.5, "F5", 0.84), (17.5, 0.5, "E5", 0.82),
        (18.0, 1.0, "D5", 0.82), (19.0, 1.0, "B4", 0.78),
        # Bar 6 (Am7): 1 2 3 6̣—
        (20.0, 1.0, "C5", 0.84), (21.0, 0.5, "D5", 0.82), (21.5, 0.5, "E5", 0.86),
        (22.0, 2.0, "A4", 0.82),
        # Bar 7 (Dm7 -> G7): 2 3 4 3 2
        (24.0, 1.0, "D5", 0.84), (25.0, 0.5, "E5", 0.82), (25.5, 0.5, "F5", 0.88),
        (26.0, 1.0, "E5", 0.84), (27.0, 1.0, "D5", 0.82),
        # Bar 8 (Cmaj7): 1———
        (28.0, 3.5, "C5", 0.88),
    ]
    mel = [NoteEv(b, d, n2m(n), v) for b, d, n, v in raw_mel]

    # 轻快干净的“低音 + 轻快爵士小扫弦”伴奏
    bars = [
        (0.0,  "C3", "G3", ["E3", "G3", "B3"]),
        (4.0,  "A2", "E3", ["C3", "E3", "G3"]),
        (8.0,  "D3", "A3", ["F3", "A3", "C4"]),
        (12.0, "G2", "D3", ["F3", "G3", "B3"]),
        (16.0, "E2", "B2", ["G3", "B3", "D4"]),
        (20.0, "A2", "E3", ["C3", "E3", "G3"]),
    ]
    acc: List[NoteEv] = []
    for base, b1, b3, chd in bars:
        acc.append(NoteEv(base + 0.0, 0.85, n2m(b1), 0.42))
        for nm in chd:
            acc.append(NoteEv(base + 1.0, 0.65, n2m(nm), 0.24))
        acc.append(NoteEv(base + 2.0, 0.85, n2m(b3), 0.36))
        for nm in chd:
            acc.append(NoteEv(base + 3.0, 0.65, n2m(nm), 0.23))
    # Bar 7: Dm7 (2 拍) -> G7 (2 拍)
    acc.append(NoteEv(24.0, 0.85, n2m("D3"), 0.42))
    for nm in ("F3", "A3", "C4"):
        acc.append(NoteEv(25.0, 0.65, n2m(nm), 0.25))
    acc.append(NoteEv(26.0, 0.85, n2m("G2"), 0.42))
    for nm in ("F3", "G3", "B3"):
        acc.append(NoteEv(27.0, 0.65, n2m(nm), 0.25))
    # Bar 8: Cmaj9 轻快琶音收尾
    for idx, nm in enumerate(("C3", "G3", "B3", "D4", "E4")):
        acc.append(NoteEv(28.0 + idx * 0.2, 2.6, n2m(nm), 0.38 if idx == 0 else 0.26))

    return mel, acc, bpm, total_beats


def build_motif_e() -> Tuple[List[NoteEv], List[NoteEv], float, float]:
    """动机 E《拐杖糖小跳步》：D 大调，6/8 拍轻快圣诞小跑（按八分音符为单位：252 BPM 八分 = 84 附点四分）。"""
    # 用八分音符作为 1 单位，总 9 小节 × 6 = 54 拍（252 BPM -> 约 12.86 秒；跑两遍或加尾音约 14.3 秒）
    # 为了让试听完整过瘾，这里放 8 小节主旋律 + 第 9 小节落地（按 228 八分 BPM = 76 附点四分，轻快自然不赶拍，约 15.6 秒）
    bpm = 228.0
    total_beats = 54.0  # 9 小节 × 6 个八分音符
    raw_mel = [
        # Bar 1 (D): 3 4 3 1
        (0.0, 2.0, "F#5", 0.86), (2.0, 1.0, "G5", 0.82), (3.0, 2.0, "F#5", 0.86), (5.0, 1.0, "D5", 0.80),
        # Bar 2 (A/C#): 2 3 2—
        (6.0, 2.0, "E5", 0.84), (8.0, 1.0, "F#5", 0.82), (9.0, 3.0, "E5", 0.84),
        # Bar 3 (Bm7): 1 2 1 6̣
        (12.0, 2.0, "D5", 0.84), (14.0, 1.0, "E5", 0.80), (15.0, 2.0, "D5", 0.84), (17.0, 1.0, "B4", 0.78),
        # Bar 4 (A7): 5̣— 2—（俏皮抬升！）
        (18.0, 3.0, "A4", 0.80), (21.0, 3.0, "E5", 0.86),
        # Bar 5 (G): 4 3 2 1
        (24.0, 2.0, "G5", 0.88), (26.0, 1.0, "F#5", 0.84), (27.0, 2.0, "E5", 0.86), (29.0, 1.0, "D5", 0.80),
        # Bar 6 (D/F#): 3 2 1 5̣
        (30.0, 2.0, "F#5", 0.86), (32.0, 1.0, "E5", 0.82), (33.0, 2.0, "D5", 0.84), (35.0, 1.0, "A4", 0.78),
        # Bar 7 (Em7 -> A7): 6̣ 7̣ 1 2（欢快小跑上台阶！）
        (36.0, 2.0, "B4", 0.82), (38.0, 1.0, "C#5", 0.82), (39.0, 2.0, "D5", 0.86), (41.0, 1.0, "E5", 0.88),
        # Bar 8-9 (D): 1——— 落地回弹
        (42.0, 6.0, "D5", 0.90),
    ]
    mel = [NoteEv(b, d, n2m(n), v) for b, d, n, v in raw_mel]

    # 6/8 拍黄金下行低音小跳步（每 3 个八分音符一大拍：低音 + 轻快上跳和弦）
    hop_bars = [
        (0.0,  "D3",  ["A3", "D4",  "F#4"]),
        (6.0,  "C#3", ["A3", "C#4", "E4"]),
        (12.0, "B2",  ["F#3","B3",  "D4"]),
        (18.0, "A2",  ["E3", "A3",  "C#4"]),
        (24.0, "G2",  ["D3", "G3",  "B3"]),
        (30.0, "F#2", ["D3", "F#3", "A3"]),
    ]
    acc: List[NoteEv] = []
    for base, bass_n, chd in hop_bars:
        acc.append(NoteEv(base + 0.0, 2.4, n2m(bass_n), 0.42))
        for nm in chd:
            acc.append(NoteEv(base + 2.0, 0.9, n2m(nm), 0.22))
        acc.append(NoteEv(base + 3.0, 2.2, n2m(bass_n), 0.34))
        for nm in chd:
            acc.append(NoteEv(base + 5.0, 0.9, n2m(nm), 0.22))
    # Bar 7: Em7 (前 3 拍) -> A7 (后 3 拍)
    acc.append(NoteEv(36.0, 2.4, n2m("E2"), 0.42))
    for nm in ("G3", "B3", "D4"):
        acc.append(NoteEv(38.0, 0.9, n2m(nm), 0.24))
    acc.append(NoteEv(39.0, 2.4, n2m("A2"), 0.42))
    for nm in ("G3", "A3", "C#4"):
        acc.append(NoteEv(41.0, 0.9, n2m(nm), 0.24))
    # Bar 8-9: 明快温暖 D 琶音收尾
    for idx, nm in enumerate(("D3", "A3", "D4", "F#4", "A4")):
        acc.append(NoteEv(42.0 + idx * 0.5, 6.0, n2m(nm), 0.40 if idx == 0 else 0.26))

    return mel, acc, bpm, total_beats


def build_motif_d2() -> Tuple[List[NoteEv], List[NoteEv], float, float]:
    """动机 D2《热可可散步（顺滑修正版）》：修复原 10~12 秒（Bar 5-6）的 Em7 撞音与 E5->A4 坠落感。"""
    bpm = 112.0
    total_beats = 32.0
    raw_mel = [
        # Bar 1 (Cmaj7): 3 5 3 2 1
        (0.0, 1.0, "E5", 0.86), (1.0, 0.5, "G5", 0.90), (1.5, 0.5, "E5", 0.82),
        (2.0, 1.0, "D5", 0.82), (3.0, 1.0, "C5", 0.80),
        # Bar 2 (Am7): 6̣ 1 3—
        (4.0, 1.0, "A4", 0.80), (5.0, 1.0, "C5", 0.84), (6.0, 2.0, "E5", 0.88),
        # Bar 3 (Dm7): 4 3 2 1 6̣
        (8.0, 1.0, "F5", 0.88), (9.0, 0.5, "E5", 0.82), (9.5, 0.5, "D5", 0.80),
        (10.0, 1.0, "C5", 0.82), (11.0, 1.0, "A4", 0.78),
        # Bar 4 (G7): 7̣. 1 2—
        (12.0, 1.5, "B4", 0.82), (13.5, 0.5, "C5", 0.82), (14.0, 2.0, "D5", 0.86),
        # Bar 5 (Cmaj7): 3 5 3 2 1（自然解决回 Cmaj7，呼应主题强化记忆点）
        (16.0, 1.0, "E5", 0.88), (17.0, 0.5, "G5", 0.92), (17.5, 0.5, "E5", 0.84),
        (18.0, 1.0, "D5", 0.82), (19.0, 1.0, "C5", 0.80),
        # Bar 6 (Fmaj7): 6̣ 1 2 3—（柔和落在大七度 E5 上，温暖明亮不掉坑）
        (20.0, 1.0, "A4", 0.80), (21.0, 0.5, "C5", 0.82), (21.5, 0.5, "D5", 0.84),
        (22.0, 2.0, "E5", 0.88),
        # Bar 7 (Dm7 -> G7): 2 3 4 3 2
        (24.0, 1.0, "D5", 0.84), (25.0, 0.5, "E5", 0.82), (25.5, 0.5, "F5", 0.88),
        (26.0, 1.0, "E5", 0.84), (27.0, 1.0, "D5", 0.82),
        # Bar 8 (Cmaj7): 1———
        (28.0, 3.5, "C5", 0.88),
    ]
    mel = [NoteEv(b, d, n2m(n), v) for b, d, n, v in raw_mel]

    bars = [
        (0.0,  "C3", "G3", ["E3", "G3", "B3"]),
        (4.0,  "A2", "E3", ["C3", "E3", "G3"]),
        (8.0,  "D3", "A3", ["F3", "A3", "C4"]),
        (12.0, "G2", "D3", ["F3", "G3", "B3"]),
        (16.0, "C3", "G3", ["E3", "G3", "B3"]),
        (20.0, "F2", "C3", ["A3", "C4", "E4"]),
    ]
    acc: List[NoteEv] = []
    for base, b1, b3, chd in bars:
        acc.append(NoteEv(base + 0.0, 0.85, n2m(b1), 0.42))
        for nm in chd:
            acc.append(NoteEv(base + 1.0, 0.65, n2m(nm), 0.24))
        acc.append(NoteEv(base + 2.0, 0.85, n2m(b3), 0.36))
        for nm in chd:
            acc.append(NoteEv(base + 3.0, 0.65, n2m(nm), 0.23))
    # Bar 7: Dm7 (2 拍) -> G7 (2 拍)
    acc.append(NoteEv(24.0, 0.85, n2m("D3"), 0.42))
    for nm in ("F3", "A3", "C4"):
        acc.append(NoteEv(25.0, 0.65, n2m(nm), 0.25))
    acc.append(NoteEv(26.0, 0.85, n2m("G2"), 0.42))
    for nm in ("F3", "G3", "B3"):
        acc.append(NoteEv(27.0, 0.65, n2m(nm), 0.25))
    # Bar 8: Cmaj9 收尾
    for idx, nm in enumerate(("C3", "G3", "B3", "D4", "E4")):
        acc.append(NoteEv(28.0 + idx * 0.2, 2.6, n2m(nm), 0.38 if idx == 0 else 0.26))

    return mel, acc, bpm, total_beats


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    m_d, a_d, bpm_d, b_d = build_motif_d()
    dur_d = _render_motif("Motif-D-CocoaStroll", "Motif D - Cocoa Stroll (C major)", bpm_d, 4, 4, b_d, m_d, a_d, celesta_layer=0.20)
    print(f"[OK] Motif-D-CocoaStroll: {dur_d:.2f}s | {bpm_d:.0f} BPM | 4/4 | {len(m_d)} melody notes")

    m_d2, a_d2, bpm_d2, b_d2 = build_motif_d2()
    dur_d2 = _render_motif("Motif-D2-CocoaStroll", "Motif D2 - Cocoa Stroll Fixed (C major)", bpm_d2, 4, 4, b_d2, m_d2, a_d2, celesta_layer=0.20)
    print(f"[OK] Motif-D2-CocoaStroll: {dur_d2:.2f}s | {bpm_d2:.0f} BPM | 4/4 | {len(m_d2)} melody notes")

    m_e, a_e, bpm_e, b_e = build_motif_e()
    dur_e = _render_motif("Motif-E-CandyCaneHop", "Motif E - Candy Cane Hop (D major 6/8)", bpm_e, 6, 8, b_e, m_e, a_e, celesta_layer=0.28)
    print(f"[OK] Motif-E-CandyCaneHop: {dur_e:.2f}s | {bpm_e:.0f} eighth-BPM | 6/8 | {len(m_e)} melody notes")


if __name__ == "__main__":
    main()

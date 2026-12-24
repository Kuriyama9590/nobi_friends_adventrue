"""将已归档的五小只拟声和既有配乐裁成游戏音频。依赖 Python、NumPy 和 ffmpeg。"""
from pathlib import Path
import subprocess
import sys
import wave

import numpy as np


ROOT = Path(__file__).resolve().parents[1]
MUSIC = ROOT / "music"
OUT = ROOT / "game/builds/verify/winter-audio"
RATE = 32000
CAST = ("Nobi", "Bobo", "Bibi", "Banban", "Yesbi")

# 每名角色的十二句原录音各长三秒。前八句是闲、笑、问、惊、困、急、恼、柔，
# 最后四句给日常、欢呼、疑问和低语加变化。表里标出句中自然的换气位置（百分之一秒）。
HINGES = (
    (145, 144, 156, 119, 193, 135, 158, 138, 161, 80, 178, 150),
    (147, 153, 168, 76, 92, 134, 111, 150, 73, 114, 98, 122),
    (150, 131, 124, 111, 159, 141, 166, 139, 139, 149, 137, 124),
    (125, 142, 156, 175, 180, 130, 186, 156, 165, 189, 157, 151),
    (135, 164, 179, 172, 124, 124, 180, 122, 143, 146, 91, 126),
)

# 音色和语速一起变。原录音已经喊得很高时少升一些，留住自然重音和问句的上扬。
SPEED = (
    (2.29, 2.20, 2.15, 2.21, 1.63, 1.86, 1.81, 2.05, 2.13, 1.79, 1.62, 2.18),
    (1.80, 1.77, 2.02, 1.99, 1.82, 2.11, 1.72, 1.73, 2.14, 2.12, 1.89, 1.62),
    (2.25, 1.82, 2.16, 2.03, 1.59, 1.71, 1.70, 1.61, 1.83, 1.81, 1.57, 1.54),
    (2.31, 1.94, 1.98, 2.11, 1.87, 2.32, 2.36, 1.96, 2.30, 1.82, 2.37, 1.98),
    (2.98, 3.16, 2.93, 2.59, 2.62, 3.09, 2.86, 3.01, 3.10, 2.37, 2.98, 2.19),
)


def phrase(src, rate):
    # 在一条原声里保留辅音和元音的连读。只收紧几段过长的留白，切点作淡变。
    hop = 480
    rms = np.sqrt(np.mean(src.reshape(-1, hop) ** 2, axis=1))
    voiced = np.where(rms > 0.033 * np.max(rms))[0]
    chunks = np.split(voiced, np.flatnonzero(np.diff(voiced) > 14) + 1)
    parts = []
    for group in chunks:
        if group.size < 2:
            continue
        part = src[max(0, group[0]-2)*hop:(group[-1]+4)*hop].copy()
        fade = min(600, part.size//4)
        part[:fade] *= np.linspace(0, 1, fade)
        part[-fade:] *= np.linspace(1, 0, fade)
        if parts:
            parts.append(np.zeros(round(48000*rate*.044), dtype=np.float32))
        parts.append(part)
    return np.concatenate(parts)


def mouth_track(pcm):
    # 40 Hz 记录真实音节的力度和圆唇趋势。用三帧重叠的窗口抹掉单个齿音的尖峰。
    step = RATE // 40
    padded = np.pad(pcm, (step, 2*step))
    frames = np.lib.stride_tricks.sliding_window_view(padded, 3*step)[::step]
    w = np.hanning(3*step)
    energy = np.sqrt(((frames**2) @ w) / w.sum())
    spectrum = np.abs(np.fft.rfft(frames*w))**2
    freqs = np.fft.rfftfreq(3*step, 1/RATE)
    brightness = (spectrum @ freqs) / (spectrum.sum(1)+1e-9)
    wide = ((energy-.009)/.175).clip(0., 1.)**.72
    rounded = ((1800-brightness)/1050).clip(0., 1.)
    return (255 * np.column_stack((wide, rounded))).round().astype("u1").tobytes()


# 在上一版已定调的音节上再降速 15%。WSOLA 改时间，不改音高。
# 前后补的静音留给重叠窗口，去掉补边后精确保留需要的样本数。
SPEECH_TEMPO = .85


def slower(pcm):
    x = np.frombuffer(pcm, dtype="<f4")
    pad = RATE // 10
    target = round(len(x)/SPEECH_TEMPO)
    offset = round(pad/SPEECH_TEMPO)
    output = subprocess.run(["ffmpeg", "-v", "error", "-f", "f32le", "-ar", str(RATE),
        "-ac", "1", "-i", "-", "-af", f"atempo={SPEECH_TEMPO}", "-f", "f32le", "-"],
        input=np.pad(x, (pad, pad)).tobytes(), capture_output=True, check=True).stdout
    y = np.frombuffer(output, dtype="<f4")[offset:offset+target]
    assert len(y) == target
    return y


def chatter():
    cuts = []
    for i, name in enumerate(CAST):
        src = MUSIC / "christmas-eve/murmur" / (name + ".wav")
        with wave.open(str(src), "rb") as f:
            assert (f.getframerate(), f.getnchannels(), f.getsampwidth(), f.getnframes()) == (48000, 2, 2, 36*48000), src
            mono = np.frombuffer(f.readframes(f.getnframes()), "<i2").reshape(-1, 2).mean(1).astype("<f4") / 32768
        for j, take in enumerate(np.split(mono, 12)):
            rate = SPEED[i][j]
            split = HINGES[i][j]*480
            # 诺比惊呼末尾的尖叫和Banban抗议开头的英语感叹都不进成片。
            start = 65*480 if (i, j) == (3, 6) else 0
            stop = 213*480 if (i, j) == (0, 3) else len(take)
            a = phrase(take[start:split], rate)
            b = phrase(take[split:stop], rate)
            # 拟声定调后再拉长元音，不把音高和角色年龄一起拉低。
            # 日常语速先放慢约一成，惊叹保留起势。两段独立变速，不能套用旧采样点。
            tempo = (.88, .89, .88, .924, .832, .947, .895, .862, .88, .90, .88, .853)[j]
            tone = (f"aresample={RATE},highpass=f=285,equalizer=f=900:t=q:w=1.2:g=1.8,"
                    "equalizer=f=2900:t=q:w=1:g=-3.0,lowpass=f=4250,lowpass=f=5000,"
                    f"atempo={tempo}")
            halves = []
            for part in (a, b):
                pcm = subprocess.run(["ffmpeg", "-v", "error", "-f", "f32le", "-ar", str(round(48000*rate)),
                    "-ac", "1", "-i", "-", "-af", tone, "-ar", str(RATE), "-f", "f32le", "-"],
                    input=part.astype("<f4").tobytes(), capture_output=True, check=True).stdout
                halves.append(slower(pcm))
            cuts.append(len(halves[0]))
            x = np.concatenate(halves)
            # 起句和收句能独立拼合。按有效音节的能量定级，不把字间的小空隙拉响。
            for view in (x[:cuts[-1]], x[cuts[-1]:]):
                assert len(view) > RATE*.06 and np.max(np.abs(view)) > .006, (name, j)
                window = RATE//125
                view[:window] *= np.linspace(0., 1., window)
                view[-window:] *= np.linspace(1., 0., window)
                levels = np.mean(view[:len(view)//320*320].reshape(-1, 320)**2, axis=1)
                ref = float(np.sqrt(np.mean(levels[levels > levels.max()*.035])))
                db = -17.0 - (1.2 if j in (4, 7, 11) else 0.) - (.8 if i == 4 else 0.)
                view[:] = .84*np.tanh(view*10**(db/20)/(.84*ref))
            (OUT / f"mouth_{i}_{j}.bin").write_bytes(mouth_track(x))
            with wave.open(str(OUT / f"chatter_{i}_{j}.wav"), "wb") as w:
                w.setparams((1, 2, RATE, 0, "NONE", "NONE"))
                w.writeframes((x*32767).round().astype("<i2").tobytes())
        print(name, len(HINGES[i]))
    (OUT / "breaths.txt").write_text("\n".join(map(str, cuts)), encoding="ascii")


# 在已测整体响度上只调增益，保留原有段落之间的强弱，跟小屋、夜市约 -24 LUFS 对齐。
TRACKS = {
    "hills": ("test/lyria_works/Meadow Adventure.mp3", -9.7),
    "reprise": ("test/lyria_works/Nostalgic Reprise.mp3", -9.7),
    "outing": ("test/lyria_works/First Adventure.mp3", -9.8),
    "bedtime": ("christmas-eve/lyria/Cozy Keepsake.mp3", -9.5),
    "keepsake": ("christmas-eve/lyria/Christmas Eve Keepsake.mp3", -9.5),
    "hearthside": ("christmas-eve/lyria/Cozy Hearthside.mp3", -9.5),
    "music_box": ("christmas-eve/lyria/Winter Music Box.mp3", -9.5),
}


def score():
    for name, (src, gain) in TRACKS.items():
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(MUSIC / src), "-vn",
            "-af", f"volume={gain}dB", "-map_metadata", "-1", "-c:a", "libvorbis",
            "-q:a", "4", "-ar", "44100", "-ac", "2", str(OUT / (name + ".ogg"))],
            check=True)
        print(name, gain)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    chatter()
    if '--voices-only' not in sys.argv:
        score()

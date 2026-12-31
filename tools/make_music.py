"""產生背景音樂（原創，全部用程式合成）。改曲子後重跑： python3 tools/make_music.py
需要 numpy 與 ffmpeg，輸出 assets/music/*.ogg，每首都能無縫循環。"""
import os, subprocess, tempfile, wave
import numpy as np

SR = 32000
rng = np.random.default_rng(7)
NOTE = {n: i for i, n in enumerate("C C# D D# E F F# G G# A A# B".split())}


def hz(name):
    return 440.0 * 2 ** ((NOTE[name[:-1]] + 12 * (int(name[-1]) + 1) - 69) / 12)


class Song:
    def __init__(self, bpm, bars):
        self.beat = 60.0 / bpm
        self.n = int(bars * 4 * self.beat * SR)
        self.mix = np.zeros((self.n, 2))

    def put(self, at, snd, vol=1.0, pan=0.0):
        """尾巴超過結尾就繞回開頭，循環才不會斷"""
        i = int(at * self.beat * SR)
        idx = (i + np.arange(len(snd))) % self.n
        self.mix[idx, 0] += snd * vol * min(1.0, 1.0 - pan)
        self.mix[idx, 1] += snd * vol * min(1.0, 1.0 + pan)

    def save(self, name):
        x = self.mix.copy()
        wet = np.zeros_like(x)
        for d, g in [(0.061, 0.28), (0.097, 0.22), (0.143, 0.17), (0.211, 0.12), (0.307, 0.08)]:
            wet += np.roll(x, int(d * SR), axis=0)[:, ::-1] * g
        x = np.tanh((x + wet) * 0.9 / np.percentile(np.abs(x + wet), 99.5))
        x = (x / np.abs(x).max() * 0.85 * 32767).astype("<i2")
        with tempfile.NamedTemporaryFile(suffix=".wav") as f:
            with wave.open(f.name, "wb") as w:
                w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(x.tobytes())
            os.makedirs("assets/music", exist_ok=True)
            subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", f.name, "-c:a", "libvorbis", "-q:a", "2", f"assets/music/{name}.ogg"], check=True)


def t_(sec):
    return np.arange(int(sec * SR)) / SR


def env(t, a, r):
    end = t[-1]
    return np.clip(t / a, 0, 1) * np.clip((end - t) / r, 0, 1)


def low(x, cut):
    k = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(k / (1 + (f / cut) ** 4), len(x))


def pad(f, sec, cut=1400):
    t = t_(sec)
    x = sum(2 * ((f * d * t + p) % 1) - 1 for d, p in [(1, 0), (1.004, 0.3), (0.996, 0.6), (0.5, 0.1)])
    return low(x, cut) * env(t, sec * 0.25, sec * 0.3) * 0.2


def brass(f, sec):
    t = t_(sec)
    b = np.clip(t / 0.09, 0, 1)
    x = sum(np.sin(TAU * f * k * t + 0.02 * np.sin(TAU * 5.2 * t)) * b ** (k * 0.5) / k for k in range(1, 9))
    return x * env(t, 0.04, 0.12) * 0.32


def bass(f, sec):
    t = t_(sec)
    return low(np.sign(np.sin(TAU * f * t)) + np.sin(TAU * f * t), 520) * np.exp(-t * 3.0) * env(t, 0.004, 0.03) * 0.5


def pluck(f, sec=0.5):
    t = t_(sec)
    return (np.sin(TAU * f * t) + 0.4 * np.sin(TAU * f * 2.01 * t)) * np.exp(-t * 7) * env(t, 0.003, 0.05) * 0.3


def lead(f, sec):
    t = t_(sec)
    v = f * t + 0.004 * f / 5.5 * np.sin(TAU * 5.5 * t) * np.clip(t / 0.3, 0, 1)
    return low(2 * (v % 1) - 1 + 0.5 * np.sign(np.sin(TAU * v)), 2600) * env(t, 0.03, 0.08) * 0.24


def kick():
    t = t_(0.3)
    return np.sin(TAU * (48 * t + 9 * (1 - np.exp(-t * 32)))) * np.exp(-t * 11)


def snare():
    t = t_(0.22)
    return (rng.uniform(-1, 1, len(t)) * 0.7 + np.sin(TAU * 185 * t) * 0.5) * np.exp(-t * 18)


def hat(open_=False):
    t = t_(0.16 if open_ else 0.05)
    x = rng.uniform(-1, 1, len(t))
    return (x - low(x, 6000)) * np.exp(-t * (18 if open_ else 70))


def tom(f):
    t = t_(0.4)
    return np.sin(TAU * f * t * (1 + 0.25 * np.exp(-t * 20))) * np.exp(-t * 8)


TAU = 2 * np.pi


def chords(s, prog, beats, sec_scale=1.05, vol=0.5, cut=1400):
    for i, ch in enumerate(prog):
        for j, n in enumerate(ch):
            s.put(i * beats, pad(hz(n), beats * s.beat * sec_scale, cut), vol, (j - 1.5) * 0.25)


def map_theme():
    """指揮部：緩慢、寬廣，低音大鼓像遠方的砲聲"""
    s = Song(72, 16)
    prog = [("D3", "A3", "D4", "F4"), ("A#2", "F3", "A#3", "D4"), ("G2", "D3", "A#3", "D4"), ("A2", "E3", "A3", "C4"),
            ("D3", "A3", "E4", "F4"), ("F3", "C4", "F4", "A4"), ("C3", "G3", "C4", "E4"), ("A2", "E3", "A3", "C#4")]
    chords(s, prog, 8, vol=0.55, cut=900)
    for i, ch in enumerate(prog):
        for k in range(16):
            s.put(i * 8 + k * 0.5, pluck(hz(ch[[0, 2, 1, 3, 2, 1, 3, 2][k % 8]]) * 2, 0.9), 0.32 if k % 4 else 0.45, 0.5 if k % 2 else -0.5)
        s.put(i * 8, tom(52), 0.7)
        s.put(i * 8 + 5.5, tom(46), 0.4)
    for at, n, d in [(16, "A4", 3), (19, "F4", 1), (20, "G4", 4), (28, "E4", 4), (32, "F4", 3), (35, "A4", 1), (36, "C5", 4), (44, "D5", 2),
                     (46, "C5", 2), (48, "G4", 4), (52, "E4", 4), (56, "A4", 6)]:
        s.put(at, brass(hz(n), d * s.beat), 0.32, 0.1)
    s.save("map")


def battle_theme():
    """空戰：驅動感的低音與鼓，銅管主旋律後半加入"""
    s = Song(138, 32)
    prog = [("E3", "B3", "E4", "G4"), ("C3", "G3", "C4", "E4"), ("G3", "D4", "G4", "B4"), ("D3", "A3", "D4", "F#4"),
            ("E3", "B3", "E4", "G4"), ("A2", "E3", "A3", "C4"), ("C3", "G3", "C4", "E4"), ("B2", "F#3", "B3", "D#4")] * 2
    chords(s, prog, 8, vol=0.34, cut=1800)
    for i, ch in enumerate(prog):
        root = hz(ch[0]) / 2
        for k in range(16):
            s.put(i * 8 + k * 0.5, bass(root * (2 if k % 8 in (3, 6) else 1), s.beat * 0.48), 0.62)
    for b in range(128):
        s.put(b, kick(), 0.85 if b % 2 == 0 else 0.45)
        if b % 2 == 1:
            s.put(b, snare(), 0.5)
        for q in range(2):
            s.put(b + q * 0.5, hat(q == 1 and b % 4 == 3), 0.22, 0.3)
        if b % 16 == 15:
            for q, f in enumerate([150, 130, 105, 85]):
                s.put(b + q * 0.25, tom(f), 0.55, q * 0.25 - 0.4)
    tune = [(0, "B4", 1.5), (1.5, "E5", 0.5), (2, "D5", 1), (3, "B4", 1), (4, "G4", 3), (8, "G4", 1.5), (9.5, "C5", 0.5), (10, "B4", 1), (11, "G4", 1), (12, "E4", 3),
            (16, "D5", 1.5), (17.5, "G5", 0.5), (18, "F#5", 1), (19, "D5", 1), (20, "B4", 3), (24, "A4", 1), (25, "D5", 1), (26, "F#5", 2), (28, "E5", 1), (29, "D5", 3),
            (32, "E5", 2), (34, "G5", 1), (35, "B5", 1), (36, "A5", 2), (38, "G5", 2), (40, "C5", 1.5), (41.5, "E5", 0.5), (42, "A5", 3), (48, "G5", 1), (49, "E5", 1), (50, "C5", 2),
            (52, "D5", 1), (53, "E5", 3), (56, "D#5", 3), (59, "F#5", 1), (60, "B5", 4)]
    for at, n, d in tune:
        s.put(64 + at, brass(hz(n), d * s.beat), 0.42)
        s.put(64 + at, brass(hz(n) / 2, d * s.beat), 0.2, -0.3)
        if at >= 32:
            s.put(at, lead(hz(n) / 2, d * s.beat), 0.24, 0.3)
    s.save("battle")


def peril_theme():
    """強敵當前：更快、半音下行的低音和不安的短音型"""
    s = Song(156, 32)
    roots = ["C3", "B2", "A#2", "A2", "G#2", "G2", "F2", "G2"] * 2
    third = ["D#4", "D4", "D4", "C4", "C4", "B3", "C4", "B3"] * 2
    fifth = ["G4", "G4", "F4", "F#4", "D#4", "D4", "G#3", "F4"] * 2
    for i in range(16):
        r = hz(roots[i])
        for n, p in [(r, -0.3), (hz(third[i]), 0.3), (hz(fifth[i]), 0.0)]:
            s.put(i * 8, pad(n, 8 * s.beat * 1.05, 2000), 0.38, p)
        for k in range(32):
            if k % 8 not in (3, 6):
                s.put(i * 8 + k * 0.25, bass(r / 2, s.beat * 0.24), 0.55)
        for k in range(16):
            n = [hz(third[i]), hz(fifth[i]), hz(third[i]) * 2, hz(fifth[i])][k % 4]
            s.put(i * 8 + k * 0.5, pluck(n * 2, 0.3), 0.3, 0.6 if k % 2 else -0.6)
    for b in range(128):
        s.put(b, kick(), 0.9)
        s.put(b + 0.75, kick(), 0.4)
        if b % 2 == 1:
            s.put(b, snare(), 0.55)
        for q in range(4):
            s.put(b + q * 0.25, hat(), 0.14 + 0.08 * (q == 2), 0.35)
        if b % 8 == 7:
            for q, f in enumerate([170, 140, 110, 80]):
                s.put(b + q * 0.25, tom(f), 0.6, 0.4 - q * 0.25)
    for at, n, d in [(0, "G4", 3), (3, "G#4", 1), (4, "G4", 4), (8, "F4", 3), (11, "G4", 1), (12, "D4", 4), (16, "D#5", 3), (19, "D5", 1), (20, "C5", 4), (24, "B4", 2), (26, "C5", 2),
                     (28, "D5", 4), (32, "D#5", 2), (34, "G5", 2), (36, "F5", 2), (38, "D#5", 2), (40, "D5", 6), (48, "C5", 3), (51, "D5", 1), (52, "D#5", 4), (56, "B4", 4), (60, "G4", 4)]:
        s.put(64 + at, lead(hz(n), d * s.beat), 0.36, -0.15)
        s.put(64 + at, brass(hz(n) / 2, d * s.beat), 0.32, 0.2)
    s.save("peril")


map_theme()
battle_theme()
peril_theme()

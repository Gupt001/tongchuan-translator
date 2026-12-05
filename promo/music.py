"""合成宣传片背景音乐（原创电子乐，无版权问题）。用法: python music.py out.wav"""
import sys
import wave
import numpy as np

SR = 44100
DUR = 44.0
BPM = 120
BEAT = 60 / BPM
BAR = BEAT * 4
N = int(SR * DUR)
L = np.zeros(N)
R = np.zeros(N)
rng = np.random.default_rng(7)


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12)


def add(buf, start, sig, gain=1.0):
    i = int(start * SR)
    if i >= N:
        return
    j = min(N, i + len(sig))
    buf[i:j] += sig[: j - i] * gain


def env_adsr(n, a, d, s, r):
    t = np.arange(n) / SR
    total = n / SR
    e = np.where(t < a, t / max(a, 1e-4), 1.0)
    e = np.where((t >= a) & (t < a + d), 1 - (1 - s) * (t - a) / max(d, 1e-4), e)
    e = np.where(t >= a + d, s, e)
    rel = np.clip((total - t) / max(r, 1e-4), 0, 1)
    return e * rel


def saw(freq, dur, harmonics=10, detune=0.0):
    t = np.arange(int(dur * SR)) / SR
    out = np.zeros_like(t)
    for k in range(1, harmonics + 1):
        out += np.sin(2 * np.pi * freq * (1 + detune) * k * t) / k
    return out / 1.8


def lowpass(x, alpha):
    """简单一阶低通（逐块向量化近似）"""
    y = np.empty_like(x)
    acc = 0.0
    a = alpha
    for i in range(0, len(x), 1):
        acc += a * (x[i] - acc)
        y[i] = acc
    return y


# 和弦进行：Am - F - C - G
CHORDS = [
    [57, 60, 64, 69],  # Am
    [53, 57, 60, 65],  # F
    [48, 55, 60, 64],  # C
    [55, 59, 62, 67],  # G
]
ROOTS = [45, 41, 36, 43]

n_bars = int(DUR / BAR) + 1

# ---- Pad ----
for b in range(n_bars):
    t0 = b * BAR
    ch = CHORDS[b % 4]
    dur = BAR + 0.6
    n = int(dur * SR)
    e = env_adsr(n, 0.35, 0.4, 0.8, 0.7)
    for k, note in enumerate(ch):
        f = midi(note)
        s1 = saw(f, dur, 6, -0.003) * e
        s2 = saw(f, dur, 6, +0.004) * e
        add(L, t0, s1, 0.045)
        add(R, t0, s2, 0.045)

# ---- 低音 ----
for b in range(n_bars):
    t0 = b * BAR
    if t0 < 4.2 - 0.01 or t0 > 41.0:
        continue
    f = midi(ROOTS[b % 4])
    for i in range(8):
        dur = BEAT / 2 * 0.9
        n = int(dur * SR)
        t = np.arange(n) / SR
        sig = (np.sin(2 * np.pi * f * t) + 0.3 * np.sign(np.sin(2 * np.pi * f * t))) * env_adsr(n, 0.005, 0.1, 0.6, 0.05)
        g = 0.20 if i % 2 == 0 else 0.13
        add(L, t0 + i * BEAT / 2, sig, g)
        add(R, t0 + i * BEAT / 2, sig, g)

# ---- 鼓 ----
def kick():
    n = int(0.45 * SR)
    t = np.arange(n) / SR
    f = 45 + 100 * np.exp(-t * 28)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * np.exp(-t * 7)


def hat(dur=0.06):
    n = int(dur * SR)
    x = rng.standard_normal(n)
    x = np.diff(np.concatenate([[0], x]))
    return x * np.exp(-np.arange(n) / SR * 60)


def clap():
    n = int(0.22 * SR)
    x = rng.standard_normal(n)
    x = x - lowpass(x, 0.08)
    t = np.arange(n) / SR
    e = np.exp(-t * 18) * (1 + 0.6 * (np.sin(2 * np.pi * 90 * t) > 0) * (t < 0.03))
    return x * e


K, H, C = kick(), hat(), clap()
beat_t = 0.0
while beat_t < DUR:
    bi = int(round(beat_t / BEAT))
    if 4.2 <= beat_t < 41.0:
        add(L, beat_t, K, 0.55)
        add(R, beat_t, K, 0.55)
    if 8.4 <= beat_t < 41.0:
        add(L, beat_t + BEAT / 2, H, 0.10)
        add(R, beat_t + BEAT / 2 + 0.004, H, 0.10)
        if bi % 2 == 1:
            add(L, beat_t, C, 0.16)
            add(R, beat_t, C, 0.16)
    beat_t += BEAT

# ---- 琶音 ----
step = BEAT / 2
t = 0.0
i = 0
while t < 41.0:
    b = int(t / BAR)
    ch = CHORDS[b % 4]
    note = ch[[0, 1, 2, 3, 2, 1, 3, 2][i % 8]] + 12
    f = midi(note)
    dur = 0.35
    n = int(dur * SR)
    tt = np.arange(n) / SR
    sig = (np.sin(2 * np.pi * f * tt) + 0.25 * np.sin(4 * np.pi * f * tt)) * np.exp(-tt * 9)
    g = 0.05 if t < 8.4 else 0.075
    add(L, t, sig, g)
    add(R, t + 0.012, sig, g * 0.9)
    t += step
    i += 1

# ---- 转场：上升噪声 + 冲击 ----
def riser(dur):
    n = int(dur * SR)
    x = rng.standard_normal(n)
    a = np.linspace(0.02, 0.35, n)
    y = np.empty(n)
    acc = 0.0
    for k in range(n):
        acc += a[k] * (x[k] - acc)
        y[k] = acc
    return y * np.linspace(0, 1, n) ** 2


def boom():
    n = int(1.4 * SR)
    t = np.arange(n) / SR
    f = 38 + 60 * np.exp(-t * 6)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 2.6)


RZ = riser(1.0)
for ts in (4.2, 8.4, 16.4, 22.4, 28.6, 34.0, 39.6):
    add(L, ts - 1.0, RZ, 0.18)
    add(R, ts - 1.0, RZ[::-1][::-1], 0.18)
BM = boom()
for ts in (0.25, 4.2, 39.6):
    add(L, ts, BM, 0.45)
    add(R, ts, BM, 0.45)

# ---- 母带 ----
mix = np.stack([L, R], 1)
fade_in = np.clip(np.arange(N) / (0.15 * SR), 0, 1)
fade_out = np.clip((DUR - np.arange(N) / SR) / 2.2, 0, 1)
mix *= (fade_in * fade_out)[:, None]
mix = np.tanh(mix * 1.6) / np.tanh(1.6)
mix /= np.max(np.abs(mix)) / 0.89
pcm = (mix * 32767).astype('<i2')

with wave.open(sys.argv[1], 'wb') as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(pcm.tobytes())
print('music ok', DUR, 's')

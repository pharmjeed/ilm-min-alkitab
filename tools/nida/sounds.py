# Natural sounds for «نداء الإيمان» notifications, synthesised (nothing downloaded):
# rain, stream, waves, wind, birds. 10 s each, mono 16-bit 22.05 kHz WAV (iOS needs < 30 s).
# Usage: python -I tools/nida/sounds.py Resources/Sounds
import sys, os, wave
import numpy as np
from scipy import signal

SR = 22050
DUR = 10.0
N = int(SR * DUR)
rng = np.random.default_rng(1448)


def norm(x, peak=0.8):
    x = x - np.mean(x)
    return x / (np.max(np.abs(x)) + 1e-9) * peak


def fade(x, a=1.2, b=2.0):
    n1, n2 = int(SR * a), int(SR * b)
    env = np.ones_like(x)
    env[:n1] = np.sin(np.linspace(0, np.pi / 2, n1)) ** 2
    env[-n2:] = np.cos(np.linspace(0, np.pi / 2, n2)) ** 2
    return x * env


def bp(x, lo, hi, order=2):
    sos = signal.butter(order, [lo, hi], btype="band", fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def lp(x, f, order=2):
    return signal.sosfilt(signal.butter(order, f, fs=SR, output="sos"), x)


def hp(x, f, order=2):
    return signal.sosfilt(signal.butter(order, f, btype="high", fs=SR, output="sos"), x)


def pink(n):
    w = rng.standard_normal(n)
    f = np.fft.rfftfreq(n, 1 / SR)
    s = np.fft.rfft(w)
    s[1:] /= np.sqrt(f[1:])
    s[0] = 0
    return np.fft.irfft(s, n)


def smooth_noise(n, rate_hz):
    """Slow random curve in [0, 1]."""
    k = max(4, int(DUR * rate_hz) + 2)
    pts = rng.random(k)
    x = np.interp(np.linspace(0, k - 1, n), np.arange(k), pts)
    return lp(x, rate_hz * 2, 1) if rate_hz < SR / 4 else x


def rain():
    bed = hp(lp(rng.standard_normal(N), 6000), 400) * 0.35
    drops = np.zeros(N)
    t = np.arange(int(SR * 0.03)) / SR
    for _ in range(900):
        i = rng.integers(0, N - len(t))
        f = rng.uniform(1800, 5200)
        drops[i:i + len(t)] += np.sin(2 * np.pi * f * t) * np.exp(-t * rng.uniform(120, 260)) * rng.uniform(0.2, 1.0)
    swell = 0.75 + 0.25 * smooth_noise(N, 0.4)
    return fade(norm((bed + drops * 0.5) * swell, 0.7))


def stream():
    bed = bp(pink(N), 300, 3500) * 1.0
    gurgle = np.zeros(N)
    for _ in range(260):
        L = int(SR * rng.uniform(0.02, 0.07))
        i = rng.integers(0, N - L)
        t = np.arange(L) / SR
        f0 = rng.uniform(500, 1400)
        f = f0 * (1 + t / t[-1] * rng.uniform(0.3, 1.0))   # rising bubble
        ph = 2 * np.pi * np.cumsum(f) / SR
        gurgle[i:i + L] += np.sin(ph) * np.hanning(L) * rng.uniform(0.3, 1.0)
    mod = 0.7 + 0.3 * smooth_noise(N, 1.5)
    return fade(norm(norm(bed) * mod * 0.8 + norm(gurgle) * 0.35, 0.7))


def waves():
    base = lp(pink(N), 1800)
    t = np.arange(N) / SR
    env = np.zeros(N)
    starts = [0.2, 3.4, 6.6]
    for s in starts:
        x = (t - s) / 3.2
        e = np.where((x > 0) & (x < 1), np.sin(np.pi * np.clip(x, 0, 1) ** 0.7) ** 2, 0)
        env += e
    env = 0.18 + env
    hiss = hp(rng.standard_normal(N), 2500) * 0.15 * env ** 2
    return fade(norm(norm(base) * env + hiss, 0.75), 0.6, 2.4)


def wind():
    src = pink(N)
    out = np.zeros(N)
    centre = 250 + 650 * smooth_noise(N, 0.35)
    hop = 1024
    win = np.hanning(hop * 2)
    for i in range(0, N - hop * 2, hop):
        c = centre[i + hop]
        seg = bp(src[max(0, i - 4096):i + hop * 2], c * 0.75, c * 1.35, 2)[-hop * 2:]
        out[i:i + hop * 2] += seg * win
    gust = 0.35 + 0.65 * smooth_noise(N, 0.3) ** 1.5
    return fade(norm(out * gust, 0.7), 1.8, 2.2)


def chirp(kind):
    if kind == 0:   # quick up-down tweet
        L = rng.uniform(0.06, 0.12)
        n = int(SR * L); t = np.linspace(0, 1, n)
        f = rng.uniform(3000, 4200) + rng.uniform(800, 1600) * np.sin(np.pi * t)
    elif kind == 1:   # falling whistle
        L = rng.uniform(0.15, 0.28)
        n = int(SR * L); t = np.linspace(0, 1, n)
        f = rng.uniform(4200, 5200) - rng.uniform(1200, 2000) * t
    else:   # trill
        L = rng.uniform(0.25, 0.4)
        n = int(SR * L); t = np.linspace(0, 1, n)
        f = rng.uniform(3200, 3800) + 500 * np.sin(2 * np.pi * rng.uniform(18, 26) * t * L)
    ph = 2 * np.pi * np.cumsum(f) / SR
    y = np.sin(ph) + 0.25 * np.sin(2 * ph)
    return y * np.hanning(n) ** 0.6


def birds():
    out = hp(lp(rng.standard_normal(N), 3000), 200) * 0.03   # a quiet garden
    t = 0.4
    while t < DUR - 1.2:
        bird = rng.integers(0, 3)
        amp = rng.uniform(0.35, 1.0)
        for _ in range(rng.integers(2, 6)):   # a phrase of a few chirps
            c = chirp(bird) * amp
            i = int(t * SR)
            if i + len(c) >= N: break
            out[i:i + len(c)] += c
            t += len(c) / SR + rng.uniform(0.04, 0.12)
        t += rng.uniform(0.5, 1.4)
    return fade(norm(out, 0.65), 0.3, 1.5)


def write(path, x):
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(pcm.tobytes())


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for name, fn in [("rain", rain), ("stream", stream), ("waves", waves), ("wind", wind), ("birds", birds)]:
        p = os.path.join(out, f"nida-{name}.wav")
        write(p, fn())
        print(name, os.path.getsize(p))

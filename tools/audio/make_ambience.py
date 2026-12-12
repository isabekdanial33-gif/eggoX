"""
make_ambience.py -- the building breathing behind the walls (author's request, 12.12):
water running in the pipes behind the wall, an electrical hum, light crackling of the paint.

Physically based synthesis, no recordings:
  * bubbles  -- Minnaert resonance of an air bubble in water, f = 3.26 / r Hz (r in metres), with the
                damping and rising "chirp" of van den Doel's model; many of them make running water
  * flow     -- band-limited noise shaped by slow flow-rate fluctuations, coloured by pipe resonances
  * wall     -- everything behind the wall goes through a concrete-wall low-pass (~700 Hz) and loses
                its direct high end, which is what makes it sound "inside the building"
  * hum      -- 50 Hz mains and its harmonics with transformer magnetostriction buzz, beating slowly
  * crackle  -- clusters of tiny broadband clicks exciting a stiff painted plaster surface

    venv/python tools/audio/make_ambience.py [--preview dir]
Loops are rendered three times over and the middle pass kept, so they repeat without a seam.
"""
import argparse, os
import numpy as np, soundfile as sf
from scipy import signal

SR = 44100
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio", "sfx")


def lp(x, fc, order=2):
    b, a = signal.butter(order, fc / (SR / 2), "low"); return signal.lfilter(b, a, x)
def hp(x, fc, order=2):
    b, a = signal.butter(order, fc / (SR / 2), "high"); return signal.lfilter(b, a, x)
def bp(x, f0, q):
    b, a = signal.iirpeak(f0 / (SR / 2), q); return signal.lfilter(b, a, x)


def bubble(rng, r_mm, amp):
    """one bubble: damped sine at the Minnaert frequency, pitch rising as it detaches"""
    r = r_mm / 1000.0
    f = 3.26 / r
    d = 0.043 * f + 0.0014 * f ** 1.5          # damping (1/s), van den Doel
    dur = min(0.12, 6.0 / d)
    t = np.arange(int(dur * SR)) / SR
    sigma = rng.uniform(0.0, 0.25) * d          # rise rate
    ph = 2 * np.pi * f * (t + 0.5 * sigma * t * t)
    env = np.exp(-d * t) * (1 - np.exp(-t * 4000))
    return amp * np.sin(ph) * env


def add(buf, y, i0, wrap):
    n = len(buf)
    if wrap:
        idx = (np.arange(len(y)) + i0) % n
        np.add.at(buf, idx, y)
    else:
        j = min(n, i0 + len(y)); buf[i0:j] += y[: j - i0]


def wall(x):
    """behind ~20 cm of concrete: steep low-pass, a little body"""
    y = lp(x, 700, 4) + 0.25 * bp(x, 160, 2.0)
    return y


def flow_noise(rng, n, loop, rate_curve):
    w = rng.standard_normal(n)
    brown = np.cumsum(w); brown = hp(brown - brown.mean(), 30)
    brown /= np.abs(brown).max() + 1e-9
    rush = bp(w, 420, 1.2) * 0.6 + bp(w, 900, 1.5) * 0.25
    pipe = sum(bp(w, f0, 9.0) * g for f0, g in ((185, 0.5), (410, 0.35), (690, 0.2)))   # standing waves in a riser pipe
    x = (0.5 * brown + rush + 0.6 * pipe) * rate_curve
    return x


def periodic_curve(rng, n, loop_n, k_list, base=0.6, depth=0.4):
    t = np.arange(n) / loop_n
    c = np.zeros(n)
    for k in k_list:
        c += np.sin(2 * np.pi * k * t + rng.uniform(0, 6.28)) / len(k_list)
    return np.clip(base + depth * c, 0.05, None)


def pipe_water_loop(seconds=24.0, seed=1):
    rng = np.random.default_rng(seed)
    L = int(seconds * SR); n = 3 * L
    rate = periodic_curve(rng, n, L, (1, 2, 5, 11), 0.7, 0.35)
    x = flow_noise(rng, n, L, rate) * 0.05
    bub = np.zeros(L)
    t = 0.0
    while t < seconds:                       # bubble stream, density follows the flow rate
        i = int(t * SR)
        dens = 18 * rate[i]
        t += rng.exponential(1 / dens)
        r_mm = np.exp(rng.uniform(np.log(1.2), np.log(9.0)))
        add(bub, bubble(rng, r_mm, rng.uniform(0.2, 1.0) * (r_mm / 5) ** 0.7), int(t * SR) % L, True)
    x += np.tile(bub, 3) * 0.06
    y = wall(x)[L:2 * L]
    return y


def pipe_gurgle(seed, seconds):
    """water let out somewhere upstairs: a swell of flow, glugs of big bubbles, a tail"""
    rng = np.random.default_rng(seed)
    n = int(seconds * SR)
    t = np.arange(n) / SR
    env = np.clip(t / 0.4, 0, 1) * np.clip((seconds - t) / (seconds * 0.6), 0, 1) ** 1.5
    x = flow_noise(rng, n, n, env) * 0.07
    tt = 0.15
    while tt < seconds * 0.85:
        g = env[int(tt * SR)]
        if rng.random() < 0.35:              # glug: a big slow bubble
            y = bubble(rng, rng.uniform(10, 22), 1.6 * g)
        else:
            y = bubble(rng, np.exp(rng.uniform(np.log(1.5), np.log(8))), rng.uniform(0.3, 1.0) * g)
        add(x, y * 0.09, int(tt * SR), False)
        tt += rng.exponential(1 / (5 + 25 * g))
    y = wall(x)
    return y * np.clip((seconds - t) / 0.3, 0, 1)


def wall_hum_loop(seconds=20.0, seed=2):
    rng = np.random.default_rng(seed)
    L = int(seconds * SR)
    t = np.arange(L) / SR
    y = np.zeros(L)
    for h, a in ((1, 1.0), (2, 0.55), (3, 0.35), (4, 0.22), (5, 0.12), (6, 0.1), (8, 0.05), (10, 0.03)):
        am = 1 + 0.18 * np.sin(2 * np.pi * rng.integers(1, 5) * t / seconds + rng.uniform(0, 6))
        y += a * am * np.sin(2 * np.pi * 50 * h * t + rng.uniform(0, 6))
    # magnetostriction buzz: rectified 50 Hz -> 100 Hz rich harmonics, a little gritty
    buzz = np.abs(np.sin(2 * np.pi * 50 * t)) ** 6
    buzz = hp(buzz - buzz.mean(), 250) * 0.25 * (1 + 0.5 * np.sin(2 * np.pi * 3 * t / seconds))
    vent = np.tile(lp(hp(rng.standard_normal(3 * L), 25), 140, 3), 1)[L:2 * L] * 0.9   # ventilation shaft air
    y = lp(y * 0.06 + buzz * 0.05, 1800) + vent * 0.06
    return y


def paint_crackle(seed, seconds):
    rng = np.random.default_rng(seed)
    n = int(seconds * SR)
    y = np.zeros(n)
    k = rng.integers(4, 16)
    times = np.sort(rng.beta(1.3, 2.2, k)) * seconds * 0.9
    for tt in times:
        ln = int(rng.uniform(0.0002, 0.0015) * SR)
        click = rng.standard_normal(ln) * np.exp(-np.arange(ln) / (ln / 3))
        f0 = rng.uniform(1800, 5200)
        ring = np.exp(-np.arange(int(0.012 * SR)) / (0.0025 * SR)) * np.sin(2 * np.pi * f0 * np.arange(int(0.012 * SR)) / SR)
        ev = np.concatenate([click, np.zeros(len(ring) - min(len(ring), ln))])[: len(ring)] + rng.uniform(0.05, 0.15) * ring[: len(ring)]
        add(y, ev * rng.uniform(0.15, 1.0), int(tt * SR), False)
    y = hp(y, 900) * 0.5 + lp(y, 2500) * 0.3
    return y


def norm(y, peak):
    return (y / (np.abs(y).max() + 1e-9) * peak).astype(np.float32)


def write(name, y, preview):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".ogg")
    with sf.SoundFile(path, "w", SR, 1, format="OGG", subtype="VORBIS") as f:
        for i in range(0, len(y), 4096):
            f.write(y[i:i + 4096])
    if preview:
        sf.write(os.path.join(preview, name + ".wav"), y, SR)
    print("SFX %s %.1fs rms %.1f dB" % (name, len(y) / SR, 20 * np.log10(np.sqrt((y ** 2).mean()) + 1e-9)))


if __name__ == "__main__":
    ap = argparse.ArgumentParser(); ap.add_argument("--preview"); a = ap.parse_args()
    write("pipe_water_loop", norm(pipe_water_loop(), 0.7), a.preview)
    for i, (sd, sec) in enumerate(((11, 3.5), (12, 5.0), (13, 2.6)), 1):
        write(f"pipe_gurgle_{i}", norm(pipe_gurgle(sd, sec), 0.8), a.preview)
    write("wall_hum_loop", norm(wall_hum_loop(), 0.6), a.preview)
    for i in range(1, 5):
        write(f"paint_crackle_{i}", norm(paint_crackle(20 + i, [1.2, 0.8, 1.8, 1.0][i - 1]), 0.5), a.preview)

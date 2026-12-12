#!/usr/bin/env python3
"""Combat and building sounds for The Backstairs, synthesized with numpy (CC0, no samples).
python tools/audio/make_combat.py [--preview DIR]
  swing_1..3        whoosh of a bat / pipe through the air
  hit_flesh_1..3    a heavy blow landing on a body
  hit_wood_1..3     a blow on boards / a crate
  hit_metal_1..2    a blow on the steel rail
  hammer_1..3       a nail being driven into a board
  wood_break        boards giving way
  monster_hurt_1..2 a low, wet cry
  monster_death     a long falling groan
  monster_growl_1..3  rasping breath with a voice in it, before an attack
  crawler_scrape_1..3 nails dragged over concrete
  build_place       a board laid down on concrete
"""
import argparse, os, sys
import numpy as np
import soundfile as sf

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from make_audio import (SR, S, white, expenv, modal, grains, lp, hp, bp, conv, metal_clank, peak, finish_sfx)  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "assets", "audio", "sfx")


def svf(x, fc, q):
    """Time-varying state-variable band-pass; fc and q may be arrays."""
    n = len(x)
    fc = np.broadcast_to(np.asarray(fc, dtype=np.float64), (n,))
    q = np.broadcast_to(np.asarray(q, dtype=np.float64), (n,))
    f = 2.0 * np.sin(np.pi * np.clip(fc, 20, SR * 0.24) / SR)
    damp = 1.0 / q
    low = band = 0.0
    y = np.empty(n)
    for i in range(n):
        low += f[i] * band
        high = x[i] - low - damp[i] * band
        band += f[i] * high
        y[i] = band
    return y


def swing(seed):
    rng = np.random.default_rng(seed)
    dur = rng.uniform(0.32, 0.42)
    n = S(dur)
    t = np.linspace(0, 1, n)
    # the object passes the ear: loudness and pitch peak in the middle (doppler)
    peak_at = rng.uniform(0.42, 0.55)
    shape = np.exp(-((t - peak_at) / 0.17) ** 2)
    fc = 280 + 900 * shape + 120 * t
    y = svf(white(n, rng), fc, 2.2) * shape
    y += 0.35 * svf(white(n, rng), fc * 2.6, 4.0) * shape ** 2
    return y


def body_thump(rng, n):
    t = np.arange(n) / SR
    f = 95 * np.exp(-t * 9) + 52
    ph = 2 * np.pi * np.cumsum(f) / SR
    y = np.sin(ph) * expenv(n, 0.07)
    y += 0.6 * lp(white(n, rng), 900) * expenv(n, 0.025)
    return y


def hit_flesh(seed):
    rng = np.random.default_rng(seed)
    n = S(0.6)
    y = body_thump(rng, n)
    # wet slap and a crack of cloth / bone
    y += 0.45 * bp(white(n, rng), 500, 1400) * expenv(n, 0.035)
    y += 0.25 * grains(n, rng, 900, 1500, 6000, tau=0.0003, env=expenv(n, 0.03))
    y[S(0.004):] += 0.3 * body_thump(rng, n)[:n - S(0.004)] * 0.5
    return np.tanh(1.6 * y / peak(y))


def wood_ir(rng, n, low=1.0):
    j = lambda a: np.array(a) * rng.uniform(0.94, 1.06, len(a))
    return modal(n, j([180 * low, 330, 560, 820, 1240, 1760, 2400]), [0.09, 0.07, 0.06, 0.05, 0.04, 0.03, 0.025],
                 [1.0, 0.8, 0.7, 0.5, 0.4, 0.3, 0.2], phases=rng.uniform(0, 6.28, 7))


def hit_wood(seed):
    rng = np.random.default_rng(seed)
    n = S(0.5)
    exc = np.zeros(S(0.01)); w = S(0.0012)
    exc[:w] = np.hanning(w)
    y = conv(exc, wood_ir(rng, n), out_len=n)
    y = y / peak(y) + 0.3 * hp(white(n, rng), 1800) * expenv(n, 0.004)
    y += 0.25 * grains(n, rng, 400, 1200, 5000, env=expenv(n, 0.06))
    return y


def hit_metal(seed):
    rng = np.random.default_rng(seed)
    y = metal_clank(rng, rng.uniform(380, 520), dur=1.6, bright=1.3, sustain=0.5)
    y = y[:S(1.6)]
    n = len(y)
    y = y / peak(y) + 0.5 * hp(white(n, rng), 2500) * expenv(n, 0.003)
    return y


def hammer(seed):
    rng = np.random.default_rng(seed)
    n = S(0.5)
    ping = modal(n, np.array([2950, 4400, 6100]) * rng.uniform(0.95, 1.05), [0.08, 0.06, 0.04], [1.0, 0.5, 0.3])
    exc = np.zeros(S(0.01)); w = S(0.0008); exc[:w] = np.hanning(w)
    y = 0.6 * conv(exc, wood_ir(rng, n, 1.3), out_len=n)
    y = y / peak(y) + 0.5 * ping / peak(ping) + 0.4 * hp(white(n, rng), 3000) * expenv(n, 0.002)
    return y


def wood_break():
    rng = np.random.default_rng(77)
    n = S(1.4)
    y = np.zeros(n)
    t0 = 0
    for k in range(9):
        t0 += S(rng.uniform(0.005, 0.06) if k else 0.0)
        if t0 >= n - S(0.3):
            break
        seg = hit_wood(500 + k)[:S(0.4)] * rng.uniform(0.4, 1.0) * (1.0 if k == 0 else 0.6)
        m = min(len(seg), n - t0)
        y[t0:t0 + m] += seg[:m]
    y += 0.5 * grains(n, rng, 2500, 900, 7000, tau=0.0005, env=expenv(n, 0.25))
    y += 0.3 * lp(white(n, rng), 300) * expenv(n, 0.3)
    return np.tanh(y / peak(y) * 1.4)


def voice(rng, n, f0_curve, formants, rough=0.5, breath=0.4):
    """Glottal pulse train (with jitter / subharmonics) through formant band-passes + breath noise."""
    jitter = 1.0 + 0.04 * lp(white(n, rng), 30) / 0.2
    f = f0_curve * jitter
    ph = np.cumsum(f) / SR
    saw = 2 * (ph % 1.0) - 1
    sub = np.sign(np.sin(np.pi * ph))              # period doubling: the rasp
    src = (1 - rough) * saw + rough * saw * (0.6 + 0.4 * sub)
    src += breath * white(n, rng)
    y = np.zeros(n)
    for fc, q, g in formants:
        y += g * svf(src, fc, q)
    return y


def monster_hurt(seed):
    rng = np.random.default_rng(seed)
    n = S(rng.uniform(0.8, 1.1))
    t = np.linspace(0, 1, n)
    f0 = 140 * (1 + 0.5 * np.exp(-t * 6)) * (1 - 0.3 * t)
    y = voice(rng, n, f0, [(520, 5, 1.0), (980, 6, 0.6), (2600, 8, 0.25)], rough=0.7)
    env = np.minimum(1, t * 30) * np.exp(-t * 2.2)
    return np.tanh(2.5 * y / peak(y)) * env


def monster_death():
    rng = np.random.default_rng(91)
    n = S(3.2)
    t = np.linspace(0, 1, n)
    f0 = 120 * (1 - 0.55 * t) + 8 * np.sin(t * 40)
    y = voice(rng, n, f0, [(480, 4, 1.0), (850, 5, 0.7), (2300, 7, 0.2)], rough=0.8, breath=0.6)
    env = np.minimum(1, t * 12) * (1 - t) ** 1.5
    y = np.tanh(2.2 * y / peak(y)) * env
    # wet rattle at the end
    rat = grains(n, rng, 60, 200, 900, tau=0.004, env=np.clip((t - 0.55) * 3, 0, 1) * (1 - t))
    return y + 0.6 * rat / (peak(rat) + 1e-9)


def monster_growl(seed):
    rng = np.random.default_rng(seed)
    n = S(rng.uniform(1.6, 2.4))
    t = np.linspace(0, 1, n)
    f0 = 62 + 10 * np.sin(t * 7 + seed) + 18 * t
    y = voice(rng, n, f0, [(300, 3, 1.0), (700, 4, 0.7), (1900, 6, 0.3)], rough=0.9, breath=0.9)
    env = np.sin(np.pi * t) ** 0.7
    return np.tanh(3.0 * y / peak(y)) * env


def crawler_scrape(seed):
    rng = np.random.default_rng(seed)
    n = S(rng.uniform(1.0, 1.5))
    y = np.zeros(n)
    k = 0
    pos = 0
    while pos < n - S(0.2):
        d = S(rng.uniform(0.12, 0.25))
        t = np.linspace(0, 1, d)
        e = np.sin(np.pi * t) ** 2
        fc = rng.uniform(1800, 3200) * (1 + 0.3 * t)
        s = svf(white(d, rng), fc, 6) * e + 0.6 * grains(d, rng, 1500, 2000, 8000, tau=0.0002, env=e)
        y[pos:pos + d] += s * rng.uniform(0.5, 1.0)
        pos += d + S(rng.uniform(0.03, 0.18))
        k += 1
    y += 0.3 * lp(white(n, rng), 200) * 0.3
    return y


def build_place():
    rng = np.random.default_rng(55)
    n = S(0.9)
    y = hit_wood(60)[:n]
    y = np.pad(y, (0, max(0, n - len(y))))
    y2 = hit_wood(61)[:S(0.5)] * 0.5
    y[S(0.07):S(0.07) + len(y2)] += y2[:n - S(0.07)]
    y += 0.2 * grains(n, rng, 300, 800, 4000, env=expenv(n, 0.2))
    return y


def write(name, y, preview, peak_db=-3.0):
    y = finish_sfx(np.asarray(y, dtype=np.float64), peak_db).astype(np.float32)
    path = os.path.join(OUT, name + ".ogg")
    with sf.SoundFile(path, "w", SR, 1, format="OGG", subtype="VORBIS") as f:
        for i in range(0, len(y), 4096):
            f.write(y[i:i + 4096])
    if preview:
        sf.write(os.path.join(preview, name + ".wav"), y, SR)
    print("SFX %-18s %.2fs" % (name, len(y) / SR))


if __name__ == "__main__":
    ap = argparse.ArgumentParser(); ap.add_argument("--preview"); a = ap.parse_args()
    if a.preview:
        os.makedirs(a.preview, exist_ok=True)
    for i in range(1, 4):
        write("swing_%d" % i, swing(10 + i), a.preview, -6.0)
        write("hit_flesh_%d" % i, hit_flesh(20 + i), a.preview)
        write("hit_wood_%d" % i, hit_wood(30 + i), a.preview)
        write("hammer_%d" % i, hammer(40 + i), a.preview)
        write("monster_growl_%d" % i, monster_growl(70 + i), a.preview)
        write("crawler_scrape_%d" % i, crawler_scrape(80 + i), a.preview, -5.0)
    for i in range(1, 3):
        write("hit_metal_%d" % i, hit_metal(50 + i), a.preview)
        write("monster_hurt_%d" % i, monster_hurt(60 + i), a.preview)
    write("wood_break", wood_break(), a.preview)
    write("monster_death", monster_death(), a.preview)
    write("build_place", build_place(), a.preview)

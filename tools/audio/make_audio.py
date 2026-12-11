#!/usr/bin/env python3
"""
make_audio.py -- procedural audio generator for "The Backstairs".

Every sound is synthesized from scratch here with numpy (no samples, no
downloads, no third-party recordings).  Output is Ogg Vorbis @ 44.1 kHz,
encoded by ffmpeg (libvorbis):

    assets/audio/music/*.ogg   stereo
    assets/audio/sfx/*.ogg     mono

Usage:
    python3 tools/audio/make_audio.py                 # build everything
    python3 tools/audio/make_audio.py --only door_slam menu_theme
    python3 tools/audio/make_audio.py --list
    python3 tools/audio/make_audio.py --verify        # ffprobe/decode check only

Seamless loops
--------------
Looping tracks are rendered on a *circular* timeline: any event that runs past
the loop end (notes, reverb tails, echoes) is wrapped around and added into
the head of the loop ("tail crossfaded/summed into the head"), and every
filter, reverb and tape-wow pass on a loop is done circularly (circular FFT
convolution / periodic interpolation).  All continuous oscillators use
frequencies that fit an integer number of cycles into the loop.  The result is
sample-exact periodic, so the loop point is inaudible.

Everything is deterministic (fixed seeds) so re-running reproduces the files.
"""
import argparse
import os
import shutil
import subprocess
import sys

import numpy as np

SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
AUDIO_DIR = os.path.join(ROOT, "assets", "audio")
MUSIC_DIR = os.path.join(AUDIO_DIR, "music")
SFX_DIR = os.path.join(AUDIO_DIR, "sfx")
FFMPEG = shutil.which("ffmpeg") or "/usr/bin/ffmpeg"
FFPROBE = shutil.which("ffprobe") or "/usr/bin/ffprobe"
TWO_PI = 2.0 * np.pi
LN1000 = 6.907755278982137  # ln(1000): T60 -> decay constant


# =============================================================================
# basic helpers
# =============================================================================
def S(sec):
    return int(round(sec * SR))


def tax(n):
    return np.arange(n) / SR


def dbamp(d):
    return 10.0 ** (d / 20.0)


def mtof(m):
    return 440.0 * 2.0 ** ((m - 69) / 12.0)


def next_pow2(n):
    return 1 << int(max(1, n - 1)).bit_length()


def rms(x):
    return float(np.sqrt(np.mean(np.square(x)) + 1e-24))


def peak(x):
    return float(np.max(np.abs(x)) + 1e-24)


def white(n, rng):
    return rng.standard_normal(n)


def qfreq(f, loop_s):
    """Quantize a frequency so it fits an integer number of cycles in the loop."""
    return max(1.0, round(f * loop_s)) / loop_s


def ramp_up(n):
    """Raised-cosine 0 -> 1 over n samples."""
    if n <= 0:
        return np.ones(0)
    return 0.5 - 0.5 * np.cos(np.pi * np.arange(n) / n)


def fade(x, fin=0.0, fout=0.0):
    x = np.array(x, dtype=np.float64, copy=True)
    a, b = S(fin), S(fout)
    if a > 0:
        x[..., :a] *= ramp_up(a)
    if b > 0:
        x[..., -b:] *= ramp_up(b)[::-1]
    return x


def env_ar(n, attack, release):
    e = np.ones(n)
    a = min(n, S(attack))
    r = min(n - a, S(release))
    if a > 0:
        e[:a] = ramp_up(a)
    if r > 0:
        e[n - r:] *= ramp_up(r)[::-1]
    return e


def expenv(n, tau):
    return np.exp(-tax(n) / tau)


def pan_st(x, p):
    """Constant-power pan of mono x; p in [-1, 1]."""
    a = (p + 1.0) * np.pi / 4.0
    return np.stack([x * np.cos(a), x * np.sin(a)])


# =============================================================================
# spectral (FFT) filtering -- zero phase, magnitude-only responses
# =============================================================================
def _faxis(n):
    return np.fft.rfftfreq(n, 1.0 / SR)


def ffilt(x, gain, circular=False):
    """Filter x by magnitude response gain(f).  circular=True for loops."""
    x = np.asarray(x, dtype=np.float64)
    if x.ndim == 2:
        return np.stack([ffilt(c, gain, circular) for c in x])
    n = len(x) if circular else next_pow2(2 * len(x))
    X = np.fft.rfft(x, n)
    X *= gain(_faxis(n))
    return np.fft.irfft(X, n)[: len(x)]


def g_lp(fc, order=2):
    return lambda f: 1.0 / np.sqrt(1.0 + (f / fc) ** (2 * order))


def g_hp(fc, order=2):
    return lambda f: 1.0 / np.sqrt(1.0 + (fc / np.maximum(f, 1e-6)) ** (2 * order))


def g_bp(lo, hi, order=2):
    a, b = g_hp(lo, order), g_lp(hi, order)
    return lambda f: a(f) * b(f)


def g_peak(fc, q, gain_db):
    G = dbamp(gain_db)

    def g(f):
        r = np.maximum(f, 1e-6) / fc
        return 1.0 + (G - 1.0) / (1.0 + (q * (r - 1.0 / r)) ** 2)

    return g


def g_mul(*gs):
    def g(f):
        out = np.ones_like(f)
        for gg in gs:
            out = out * gg(f)
        return out

    return g


def lp(x, fc, order=2, circ=False):
    return ffilt(x, g_lp(fc, order), circ)


def hp(x, fc, order=2, circ=False):
    return ffilt(x, g_hp(fc, order), circ)


def bp(x, lo, hi, order=2, circ=False):
    return ffilt(x, g_bp(lo, hi, order), circ)


def conv(x, h, circular=False, out_len=None):
    x = np.asarray(x, dtype=np.float64)
    h = np.asarray(h, dtype=np.float64)
    if circular:
        n = len(x)
        assert len(h) <= n, "IR longer than loop"
        y = np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(h, n), n)
    else:
        L = len(x) + len(h) - 1
        nf = next_pow2(L)
        y = np.fft.irfft(np.fft.rfft(x, nf) * np.fft.rfft(h, nf), nf)[:L]
    if out_len is not None:
        y = y[:out_len]
        if len(y) < out_len:
            y = np.concatenate([y, np.zeros(out_len - len(y))])
    return y


# =============================================================================
# synthesis building blocks
# =============================================================================
def modal(n, freqs, t60s, amps, phases=None):
    """Sum of exponentially decaying sinusoids (impulse response of modes)."""
    t = tax(n)
    y = np.zeros(n)
    for i, (f, T, a) in enumerate(zip(freqs, t60s, amps)):
        if f >= 0.45 * SR or a == 0:
            continue
        nk = min(n, S(T * 1.5) + 2)
        tk = t[:nk]
        ph = 0.0 if phases is None else phases[i]
        y[:nk] += a * np.exp(-LN1000 * tk / T) * np.sin(TWO_PI * f * tk + ph)
    return y


def grains(n, rng, rate, lo=2000.0, hi=8000.0, tau=0.0004, shape=2.5, env=None):
    """Sparse random micro-impacts (grit, crackle, claws, crumbs).
    rate: grains/s (scalar or per-sample array)."""
    rate = np.broadcast_to(np.asarray(rate, dtype=np.float64), (n,))
    hit = rng.random(n) < (rate / SR)
    cnt = int(hit.sum())
    imp = np.zeros(n)
    imp[hit] = (rng.pareto(shape, cnt) + 0.3) * rng.choice([-1.0, 1.0], cnt)
    if env is not None:
        imp *= env
    k = white(max(8, S(tau * 8)), rng) * expenv(max(8, S(tau * 8)), tau)
    y = conv(imp, k, out_len=n)
    return bp(y, lo, hi)


def make_table(amps, size=4096, rng=None):
    x = np.arange(size) / size
    tab = np.zeros(size)
    for k, a in enumerate(amps, 1):
        ph = rng.uniform(0, TWO_PI) if rng is not None else 0.0
        tab += a * np.sin(TWO_PI * k * x + ph)
    tab /= peak(tab)
    return np.append(tab, tab[0])


def tab_osc(tab, phase):
    size = len(tab) - 1
    p = np.mod(phase, 1.0) * size
    i = p.astype(np.int64)
    fr = p - i
    return tab[i] * (1.0 - fr) + tab[i + 1] * fr


_trng = np.random.default_rng(7)
TAB_SINE = make_table([1.0])
TAB_SOFT = make_table([(1.0 / k) * np.exp(-(k - 1) / 3.0) for k in range(1, 17)], rng=_trng)
TAB_DARK = make_table([(1.0 / k ** 1.5) * np.exp(-(k - 1) / 2.0) for k in range(1, 13)], rng=_trng)
TAB_WARM = make_table([(1.0 / k) * np.exp(-(k - 1) / 5.0) * (1.0 if k % 2 else 0.7)
                       for k in range(1, 25)], rng=_trng)


def pad_note(freq, dur, rng, tab=TAB_SOFT, voices=5, spread=10.0, attack=3.0,
             release=4.0, vib=3.0, pan_width=0.8, am_depth=0.25):
    """Soft detuned ensemble note -> stereo (2, n)."""
    n = S(dur)
    t = tax(n)
    out = np.zeros((2, n))
    for v in range(voices):
        c = (spread * ((v / (voices - 1)) * 2 - 1) if voices > 1 else 0.0) + rng.normal(0, spread * 0.15)
        f = freq * 2 ** (c / 1200.0)
        vr = rng.uniform(0.08, 0.3)
        dev = f * (2 ** (vib * rng.uniform(0.5, 1.0) / 1200.0) - 1.0)
        phase = rng.uniform() + f * t - dev / (TWO_PI * vr) * np.cos(TWO_PI * vr * t + rng.uniform(0, TWO_PI))
        sig = tab_osc(tab, phase)
        sig *= 1.0 + am_depth * np.sin(TWO_PI * rng.uniform(0.03, 0.12) * t + rng.uniform(0, TWO_PI))
        out += pan_st(sig, rng.uniform(-pan_width, pan_width))
    return out * env_ar(n, attack, release) / np.sqrt(voices)


def piano(f0, dur, vel, rng, bright=1.0, detune=0.7, maxf=6500.0, t60_scale=1.0):
    """Additive piano-ish note: inharmonic partials, two detuned strings,
    two-stage decay, hammer thump.  Mono."""
    n = S(dur)
    t = tax(n)
    y = np.zeros(n)
    B = 0.0003 * (f0 / 262.0) ** 0.8
    T1 = t60_scale * 10.0 * (110.0 / f0) ** 0.55
    hpos = 0.118 + rng.uniform(-0.01, 0.01)
    k = 1
    while k <= 48:
        fk = k * f0 * np.sqrt(1.0 + B * k * k)
        if fk > maxf:
            break
        a = abs(np.sin(np.pi * k * hpos)) / k ** (0.8 + 0.7 * (1.0 - vel))
        a *= np.exp(-fk / (1800.0 * bright * (0.6 + vel)))
        Ts = T1 / (1.0 + 0.35 * (k - 1))
        Tf = Ts * 0.18
        nk = min(n, S(Ts * 1.1) + 2)
        tk = t[:nk]
        env = 0.65 * np.exp(-LN1000 * tk / Tf) + 0.35 * np.exp(-LN1000 * tk / Ts)
        r = 2 ** (detune * rng.uniform(0.4, 1.4) / 1200.0)
        osc = (np.sin(TWO_PI * fk * r * tk + rng.uniform(0, TWO_PI))
               + np.sin(TWO_PI * fk / r * tk + rng.uniform(0, TWO_PI)))
        y[:nk] += a * env * osc
        k += 1
    y *= np.minimum(1.0, t / 0.002)
    th = min(n, S(0.04))
    y[:th] += 0.25 * vel * lp(white(th, rng), 1200) * expenv(th, 0.006)
    rel = S(min(0.5, dur * 0.3))
    y[-rel:] *= ramp_up(rel)[::-1]
    return y * vel


def metal_clank(rng, f0, dur=4.0, bright=1.0, sustain=1.0):
    """Struck steel railing / pipe (free-bar mode ratios + random extras)."""
    n = S(dur)
    ratios = np.array([1.0, 2.756, 5.404, 8.933, 13.34] + list(rng.uniform(1.3, 9.0, 4)))
    freqs = f0 * ratios * rng.uniform(0.98, 1.02, len(ratios))
    t60 = np.clip(sustain * 3.0 * np.sqrt(f0 / freqs) * rng.uniform(0.7, 1.3, len(ratios)), 0.15, 5.0)
    amps = rng.uniform(0.5, 1.0, len(ratios)) / np.arange(1, len(ratios) + 1) ** 0.6
    ir = modal(n, freqs, t60, amps)
    m = S(0.004)
    exc = lp(white(m, rng) * expenv(m, 0.001), 4000 * bright)
    return conv(exc, ir, out_len=n)


def hum_wave(n, rng, circular=False, base=100.0, sizzle=0.15, top=4500.0):
    """Mains buzz (100 Hz + harmonics) with arc 'sizzle' noise, unit RMS."""
    t = tax(n)
    y = np.zeros(n)
    k = 1
    while base * k < top:
        a = (1.0 / k ** 1.1) * (1.5 if k % 2 == 0 else 1.0)
        if k == 1:
            a = 0.8
        y += a * np.sin(TWO_PI * base * k * t + rng.uniform(0, TWO_PI))
        k += 1
    y = ffilt(y, g_bp(90, top, 1), circular)
    y /= rms(y)
    gate = (0.5 + 0.5 * np.sin(TWO_PI * base * t)) ** 6
    nz = ffilt(white(n, rng), g_bp(1500, 8000, 2), circular)
    nz = nz * gate
    y += sizzle * nz / rms(nz)
    return y / rms(y)


# =============================================================================
# timeline (circular for loops)
# =============================================================================
class Timeline:
    def __init__(self, dur, circular, ch=2):
        self.n = S(dur)
        self.circ = circular
        self.ch = ch
        self.buf = np.zeros((ch, self.n))

    def add(self, sig, t0, gain=1.0, pan=0.0):
        sig = np.asarray(sig, dtype=np.float64)
        if sig.ndim == 1:
            sig = pan_st(sig, pan) if self.ch == 2 else sig[None]
        sig = sig * gain
        s = S(t0)
        m = sig.shape[1]
        if self.circ:
            pos = 0
            while pos < m:
                start = (s + pos) % self.n
                k = min(m - pos, self.n - start)
                self.buf[:, start:start + k] += sig[:, pos:pos + k]
                pos += k
        else:
            if s < 0:
                sig = sig[:, -s:]
                s = 0
                m = sig.shape[1]
            if s >= self.n:
                return
            k = min(m, self.n - s)
            self.buf[:, s:s + k] += sig[:, :k]

    @property
    def mono(self):
        return self.buf[0]


# =============================================================================
# reverb / tape
# =============================================================================
def make_ir(dur, t60_lo, t60_hi, rng, predelay=0.02, hf_cut=10000.0, ch=2, build=0.02):
    """Stereo reverb impulse: band-split noise with frequency-dependent
    exponential decay (low T60 -> high T60), smooth onset, pre-delay.
    Each channel is energy-normalized."""
    n = S(dur)
    t = tax(n)
    centers = np.array([60, 150, 400, 1000, 2500, 6000, 14000.0])
    logc = np.log2(centers)
    T60s = np.exp(np.interp(logc, [logc[0], logc[-1]], [np.log(t60_lo), np.log(t60_hi)]))
    lf = np.log2(np.maximum(_faxis(n), 1.0))
    eye = np.eye(len(centers))
    weights = [np.interp(lf, logc, eye[i]) for i in range(len(centers))]
    out = []
    for _ in range(ch):
        X = np.fft.rfft(white(n, rng))
        ir = np.zeros(n)
        for w, T in zip(weights, T60s):
            ir += np.fft.irfft(X * w, n) * np.exp(-LN1000 * t / T)
        ir = lp(ir, hf_cut, 1)
        ir *= 1.0 - np.exp(-t / build)
        pd = S(predelay)
        ir = np.concatenate([np.zeros(pd), ir])[:n]
        ir /= np.sqrt(np.sum(ir ** 2))
        out.append(ir)
    return np.stack(out)


def reverb(x, ir, circular):
    if x.ndim == 1:
        x = np.stack([x, x])
    return np.stack([conv(x[c], ir[c], circular, out_len=x.shape[1]) for c in range(2)])


def echo_ir(delay, fb, taps=5, lp_per_tap=0.6):
    """Simple tape-echo IR (decaying taps); lowpassing approximated by
    smearing successive taps."""
    n = S(delay * (taps + 1))
    h = np.zeros(n)
    h[0] = 1.0
    for k in range(1, taps + 1):
        w = 1 + int(k * lp_per_tap * 40)  # each repeat a bit duller/smeared
        s = S(delay * k)
        h[s:s + w] += (fb ** k) / w * np.hanning(w + 2)[1:-1] * 2
    return h


def tape_wow(x, rng, depth=0.0012, rate=0.45, flutter=0.00005, frate=6.1,
             drift=0.003, circular=True):
    """Time-varying delay = tape wow (slow) + flutter (fast) + random drift."""
    ch, n = x.shape
    T = n / SR
    t = tax(n)
    if circular:
        rate = max(1, round(rate * T)) / T
        frate = max(1, round(frate * T)) / T
    d = depth * np.sin(TWO_PI * rate * t + rng.uniform(0, TWO_PI))
    d += flutter * np.sin(TWO_PI * frate * t + rng.uniform(0, TWO_PI))
    if drift > 0:
        dn = lp(white(n, rng), 0.12, 2, circ=circular)
        dn /= peak(dn)
        d += drift * dn
    d = d - d.min() + 0.001
    pos = np.arange(n) - d * SR
    xp = np.arange(n)
    out = np.empty_like(x)
    for c in range(ch):
        if circular:
            out[c] = np.interp(pos, xp, x[c], period=n)
        else:
            out[c] = np.interp(pos, xp, x[c], left=0.0, right=0.0)
    return out


def saturate(x, drive=1.3):
    p = peak(x)
    return np.tanh(drive * x / p) / np.tanh(drive) * p


# =============================================================================
# loudness (approximate ITU-R BS.1770 integrated loudness)
# =============================================================================
def _kw(f):
    r2 = (f / 1500.0) ** 2
    shelf = np.sqrt((1.0 + r2 * dbamp(4.0) ** 2) / (1.0 + r2))
    hpf = 1.0 / np.sqrt(1.0 + (38.0 / np.maximum(f, 1e-6)) ** 4)
    return shelf * hpf


def lufs(x):
    x = np.atleast_2d(x)
    y = ffilt(x, _kw)
    blk, hop = S(0.4), S(0.1)
    e = np.sum(y ** 2, axis=0)
    if len(e) < blk:
        z = np.array([np.mean(e)])
    else:
        cs = np.concatenate([[0.0], np.cumsum(e)])
        st = np.arange(0, len(e) - blk + 1, hop)
        z = (cs[st + blk] - cs[st]) / blk
    lv = -0.691 + 10 * np.log10(z + 1e-20)
    z1 = z[lv > -70]
    if len(z1) == 0:
        return -99.0
    rel = -0.691 + 10 * np.log10(np.mean(z1)) - 10.0
    z2 = z[(lv > -70) & (lv > rel)]
    return float(-0.691 + 10 * np.log10(np.mean(z2)))


def master(x, target_lufs, peak_db=-3.0):
    g = dbamp(target_lufs - lufs(x))
    if peak(x) * g > dbamp(peak_db):
        g = dbamp(peak_db) / peak(x)
    return x * g


# =============================================================================
# output
# =============================================================================
COMMENT = "Procedurally generated for The Backstairs (numpy synthesis). CC0 1.0."


def write_ogg(path, x, q=5, loop=False, title=None):
    x = np.atleast_2d(np.asarray(x, dtype=np.float64))
    ch, n = x.shape
    data = np.clip(x.T, -1.0, 1.0).astype("<f4").tobytes()
    cmd = [FFMPEG, "-y", "-hide_banner", "-loglevel", "error",
           "-f", "f32le", "-ar", str(SR), "-ac", str(ch), "-i", "pipe:0",
           "-c:a", "libvorbis", "-q:a", str(q),
           "-metadata", "title=%s" % (title or os.path.splitext(os.path.basename(path))[0]),
           "-metadata", "comment=" + COMMENT,
           "-metadata", "license=CC0-1.0"]
    if loop:
        cmd += ["-metadata", "LOOPSTART=0", "-metadata", "LOOPLENGTH=%d" % n]
    cmd.append(path)
    subprocess.run(cmd, input=data, check=True)
    lv = lufs(x)
    print("  wrote %-28s %6.2fs  %dch  peak %6.1f dBFS  ~%6.1f LUFS%s"
          % (os.path.relpath(path, AUDIO_DIR), n / SR, ch, 20 * np.log10(peak(x)), lv,
             "  [loop]" if loop else ""))


def finish_sfx(x, peak_db=-3.0, tail_db=-60.0, fout=0.012, keep_len=False):
    """DC-block, trim silence, fade edges, peak-normalize (mono)."""
    x = hp(np.asarray(x, dtype=np.float64), 22, 2)
    if not keep_len:
        thr = peak(x) * dbamp(tail_db)
        idx = np.nonzero(np.abs(x) > thr)[0]
        start = max(0, idx[0] - S(0.002))
        end = min(len(x), idx[-1] + S(fout) + 1)
        x = x[start:end]
    x = fade(x, 0.0008, fout)
    return x * dbamp(peak_db) / peak(x)


def save_sfx(name, x, peak_db=-3.0, **kw):
    write_ogg(os.path.join(SFX_DIR, name + ".ogg"), finish_sfx(x, peak_db, **kw), q=5)


def save_loop_sfx(name, x, peak_db=-6.0):
    """Mono loop already rendered circularly; only normalize (no fades!)."""
    x = hp(np.asarray(x, dtype=np.float64), 22, 2, circ=True)
    write_ogg(os.path.join(SFX_DIR, name + ".ogg"), x * dbamp(peak_db) / peak(x), q=5, loop=True)


# =============================================================================
# MUSIC
# =============================================================================
def liminal_master(mix, rng, circular, target, wow=(0.0012, 0.45, 0.003), tape_lp=7500.0,
                   drive=1.25, peak_db=-3.0):
    depth, rate, drift = wow
    mix = tape_wow(mix, rng, depth=depth, rate=rate, drift=drift, circular=circular)
    mix = ffilt(mix, g_mul(g_lp(tape_lp, 1), g_hp(28, 2)), circular)
    mix = saturate(mix, drive)
    return master(mix, target, peak_db)


def hiss_st(n, rng, circular):
    return np.stack([ffilt(white(n, rng), g_bp(900, 9000, 1), circular) for _ in range(2)])


def hum_st(n, rng, circular, loop_s, dips=0, dip_depth=0.7):
    h = hum_wave(n, rng, circular, sizzle=0.25)
    t = tax(n)
    k = max(1, round(0.05 * loop_s))
    am = 1.0 + 0.25 * np.sin(TWO_PI * k / loop_s * t + rng.uniform(0, TWO_PI))
    for _ in range(dips):  # irregular flicker dips (circular distance)
        c = rng.uniform(0, loop_s)
        w = rng.uniform(0.03, 0.25)
        dist = np.abs(t - c)
        dist = np.minimum(dist, loop_s - dist)
        am *= 1.0 - dip_depth * rng.uniform(0.4, 1.0) * np.exp(-(dist / w) ** 2)
    h = h * am
    return np.stack([h * 0.8, h * 0.6])  # lamp slightly left


def norm_stem(x):
    return x / rms(x)


def music_menu():
    rng = np.random.default_rng(101)
    L = 90.0
    chords = [
        [45, 52, 59, 60, 64],   # Am9-ish   (A E B C E)
        [41, 48, 57, 60, 64],   # Fmaj7
        [43, 52, 55, 59, 64],   # Cmaj7/G
        [40, 47, 55, 59, 62],   # Em7
        [38, 45, 53, 57, 64],   # Dm9
        [41, 48, 52, 59, 64],   # Fmaj7#11
        [45, 52, 59, 60, 67],   # Am(add9)/7
        [40, 47, 57, 62, 64],   # E7sus4 -> back to Am at loop
    ]
    cd = L / len(chords)
    pad = Timeline(L, True)
    pno = Timeline(L, True)
    for i, ch in enumerate(chords):
        t0 = i * cd - 1.5
        for j, m in enumerate(ch):
            note = pad_note(mtof(m), cd + 5.0, rng, TAB_SOFT, voices=4, spread=9.0,
                            attack=3.5, release=5.0, vib=3.0)
            pad.add(note, t0 + rng.uniform(0, 0.8), 1.0 if j == 0 else 0.7)
        sub = np.sin(TWO_PI * mtof(ch[0] - 12) * tax(S(cd + 5))) * env_ar(S(cd + 5), 3.5, 5.0)
        pad.add(sub, t0, 0.35)
        cands = sorted({m2 for m in ch for m2 in (m + 12, m + 24, m + 36) if 64 <= m2 <= 81})
        nn = rng.integers(1, 3) + (1 if i in (2, 6) else 0)
        for tn in np.sort(rng.uniform(0.8, cd - 1.0, nn)):
            m = int(rng.choice(cands))
            vel = rng.uniform(0.25, 0.5)
            pno.add(piano(mtof(m), 7.0, vel, rng), t0 + 1.5 + tn, 1.0, pan=rng.uniform(-0.4, 0.4))
            if rng.random() < 0.3:
                m2 = int(rng.choice([c for c in cands if c != m]))
                pno.add(piano(mtof(m2), 7.0, vel * 0.7, rng), t0 + 1.5 + tn + rng.uniform(0.05, 0.4),
                        1.0, pan=rng.uniform(-0.4, 0.4))
    n = pad.n
    padb = norm_stem(ffilt(pad.buf, g_mul(g_lp(1600, 2), g_hp(35, 2)), True))
    pnob = ffilt(pno.buf, g_lp(2800, 2), True)
    eh = echo_ir(0.62, 0.38)
    pnob = np.stack([conv(pnob[0], eh, True), conv(pnob[1], np.roll(eh, S(0.03)), True)])
    pnob = norm_stem(pnob)
    ir = make_ir(5.0, 4.5, 2.0, rng, predelay=0.03, hf_cut=7000)
    mix = (0.5 * padb + 0.8 * reverb(padb, ir, True)
           + 0.22 * pnob + 0.75 * reverb(pnob, ir, True)
           + 0.018 * hum_st(n, rng, True, L)
           + 0.006 * hiss_st(n, rng, True))
    out = liminal_master(mix, rng, True, -18.0)
    write_ogg(os.path.join(MUSIC_DIR, "menu_theme.ogg"), out, q=6, loop=True)


def music_shallow():
    rng = np.random.default_rng(202)
    L = 120.0
    n = S(L)
    t = tax(n)
    q = lambda f: qfreq(f, L)
    lfo = lambda k, ph: 0.5 + 0.5 * np.sin(TWO_PI * k / L * t + ph)
    # drone
    d = (1.0 * np.sin(TWO_PI * q(55.0) * t)
         + 0.5 * np.sin(TWO_PI * q(82.41) * t) * lfo(3, 0.3)
         + 0.35 * np.sin(TWO_PI * (q(110.0) + 1.0 / L * 5) * t) * lfo(2, 2.0)
         + 0.25 * np.sin(TWO_PI * q(164.81) * t + 1.0) * lfo(5, 4.0))
    d = saturate(d, 1.2)
    drone = norm_stem(np.stack([d, np.roll(d, S(0.013))]))
    # slow pad breaths
    pad = Timeline(L, True)
    pool = [45, 52, 57, 59, 60, 64, 71]
    tt0 = 0.0
    while tt0 < L:
        notes = rng.choice(pool, size=rng.integers(2, 4), replace=False)
        for m in notes:
            pad.add(pad_note(mtof(int(m)), 26.0, rng, TAB_SOFT, voices=4, spread=7.0,
                             attack=9.0, release=12.0, vib=2.0), tt0 + rng.uniform(0, 2), 1.0)
        tt0 += rng.uniform(13, 17)
    padb = norm_stem(ffilt(pad.buf, g_mul(g_lp(1300, 2), g_hp(60, 2)), True))
    # air / room tone
    air = np.stack([lp(white(n, rng), 350, 2, circ=True) for _ in range(2)])
    air = norm_stem(air) * (0.7 + 0.3 * lfo(4, 1.0))
    # far piano
    pno = Timeline(L, True)
    tn = 6.0
    while tn < L - 1:
        m = int(rng.choice([69, 72, 74, 76, 79, 71, 81, 64]))
        pno.add(piano(mtof(m), 8.0, rng.uniform(0.2, 0.4), rng), tn, 1.0, pan=rng.uniform(-0.6, 0.6))
        tn += rng.uniform(10, 20)
    pnob = norm_stem(ffilt(pno.buf, g_lp(1800, 2), True))
    ir = make_ir(5.5, 5.0, 2.2, rng, predelay=0.04, hf_cut=6000)
    mix = (0.55 * drone + 0.25 * reverb(drone, ir, True)
           + 0.35 * padb + 0.6 * reverb(padb, ir, True)
           + 0.22 * air
           + 0.04 * pnob + 0.32 * reverb(pnob, ir, True)
           + 0.045 * hum_st(n, rng, True, L, dips=3, dip_depth=0.5)
           + 0.008 * hiss_st(n, rng, True))
    out = liminal_master(mix, rng, True, -22.0, wow=(0.0015, 0.4, 0.004), tape_lp=6500)
    write_ogg(os.path.join(MUSIC_DIR, "ambient_shallow.ogg"), out, q=6, loop=True)


def music_deep():
    rng = np.random.default_rng(303)
    L = 120.0
    n = S(L)
    t = tax(n)
    q = lambda f: qfreq(f, L)
    lfo = lambda k, ph: 0.5 + 0.5 * np.sin(TWO_PI * k / L * t + ph)
    # dissonant low drone (D1, Eb1-ish rub, tritone, beating D2 pair)
    d = (1.0 * np.sin(TWO_PI * q(36.71) * t)
         + 0.35 * np.sin(TWO_PI * q(38.89) * t) * lfo(3, 0.0)
         + 0.45 * np.sin(TWO_PI * q(51.91) * t) * lfo(2, 1.5)
         + 0.5 * np.sin(TWO_PI * q(73.42) * t)
         + 0.4 * np.sin(TWO_PI * (q(73.42) + 30.0 / L) * t)
         + 0.2 * np.sin(TWO_PI * q(103.83) * t) * lfo(5, 3.0))
    d = saturate(d, 2.0)
    drone = norm_stem(np.stack([d, np.roll(d, S(0.021))]))
    # detuned cluster pad
    pad = Timeline(L, True)
    pool = [50, 51, 56, 57, 62, 63, 44]
    tt0 = 0.0
    while tt0 < L:
        for m in rng.choice(pool, size=3, replace=False):
            pad.add(pad_note(mtof(int(m)), 30.0, rng, TAB_DARK, voices=5, spread=25.0,
                             attack=10.0, release=14.0, vib=9.0), tt0 + rng.uniform(0, 3), 1.0)
        tt0 += rng.uniform(12, 16)
    padb = norm_stem(ffilt(pad.buf, g_mul(g_lp(850, 2), g_hp(45, 2)), True))
    # sub rumble with swells
    sub = np.stack([lp(white(n, rng), 50, 4, circ=True) for _ in range(2)])
    sw = 0.4 + 0.6 * lfo(3, 0.0) * lfo(7, 2.0)
    for _ in range(4):
        c = rng.uniform(0, L)
        dist = np.abs(t - c)
        dist = np.minimum(dist, L - dist)
        sw += 1.2 * np.exp(-(dist / rng.uniform(2, 5)) ** 2)
    sub = norm_stem(sub * sw)
    # far metallic clanks
    clk = Timeline(L, True)
    tc = 4.0
    while tc < L - 1:
        f0 = rng.uniform(140, 520)
        clk.add(metal_clank(rng, f0, 5.0, bright=0.6), tc, rng.uniform(0.5, 1.0), pan=rng.uniform(-0.8, 0.8))
        if rng.random() < 0.35:
            clk.add(metal_clank(rng, f0 * rng.uniform(0.97, 1.03), 5.0, bright=0.5),
                    tc + rng.uniform(0.3, 0.7), rng.uniform(0.3, 0.6), pan=rng.uniform(-0.8, 0.8))
        tc += rng.uniform(8, 20)
    clkb = norm_stem(ffilt(clk.buf, g_mul(g_lp(1100, 2), g_hp(90, 2)), True))
    # detuned low piano + reversed swells
    pno = Timeline(L, True)
    for tp in (17.0, 52.0, 88.0, 106.0):
        m = int(rng.choice([38, 41, 44, 45, 50]))
        pno.add(piano(mtof(m), 9.0, 0.4, rng, detune=18.0, bright=0.7), tp, 1.0, pan=rng.uniform(-0.5, 0.5))
    pnob = norm_stem(ffilt(pno.buf, g_lp(1200, 2), True))
    ir = make_ir(6.0, 6.0, 2.5, rng, predelay=0.05, hf_cut=5000)
    ir_far = make_ir(7.0, 6.5, 3.0, rng, predelay=0.09, hf_cut=4000)
    rev = Timeline(L, True)
    for te in (40.0, 75.0):
        src = piano(mtof(int(rng.choice([62, 63, 57]))), 3.0, 0.5, rng, detune=12.0)
        w = reverb(np.concatenate([src, np.zeros(S(5))]), ir_far, False)
        w = w[:, ::-1]
        rev.add(w, te - w.shape[1] / SR, 1.0)
    revb = norm_stem(ffilt(rev.buf, g_lp(2500, 2), True))
    mix = (0.55 * drone + 0.3 * reverb(drone, ir, True)
           + 0.3 * padb + 0.55 * reverb(padb, ir, True)
           + 0.45 * sub
           + 0.04 * clkb + 0.55 * reverb(clkb, ir_far, True)
           + 0.08 * pnob + 0.5 * reverb(pnob, ir, True)
           + 0.12 * revb
           + 0.025 * hum_st(n, rng, True, L, dips=8, dip_depth=0.9)
           + 0.007 * hiss_st(n, rng, True))
    out = liminal_master(mix, rng, True, -20.0, wow=(0.0025, 0.22, 0.006), tape_lp=5500, drive=1.5)
    write_ogg(os.path.join(MUSIC_DIR, "ambient_deep.ogg"), out, q=6, loop=True)


def music_stinger():
    rng = np.random.default_rng(404)
    total = 5.5
    tp = 3.6  # moment of the "hit"
    n = S(total)
    # source hit: dissonant piano cluster + metal + low boom
    hn = S(3.0)
    hit = np.zeros(hn)
    for m in (38, 39, 45, 58, 64, 65, 70):
        hit += piano(mtof(m), 3.0, 0.65, rng, detune=8.0)
    hit /= peak(hit)
    clank = metal_clank(rng, 233.0, 3.0)
    hit += 0.6 * clank / peak(clank)
    tb = tax(hn)
    hit += 0.8 * np.sin(TWO_PI * np.cumsum(40 + 25 * np.exp(-tb / 0.1)) / SR) * np.exp(-tb / 0.5)
    ir = make_ir(4.5, 4.0, 2.5, rng, predelay=0.0, hf_cut=8000)
    wet = reverb(np.concatenate([hit, np.zeros(S(4.5))]), ir, False)
    rev = wet[:, ::-1]
    seg = rev[:, -S(tp):]  # last tp seconds of the reversed tail -> swell ending at tp
    seg = seg * (np.linspace(0, 1, seg.shape[1]) ** 1.5)
    tl = Timeline(total, False)
    tl.add(seg / peak(seg), 0.0, 1.0)
    # rising dissonant whine
    m = S(tp)
    tw = tax(m)
    u = tw / tp
    wh = np.zeros(m)
    for f, a in ((1180.0, 1.0), (1251.0, 0.8), (1771.0, 0.5), (622.0, 0.7)):
        ff = f * 2 ** (1.5 * u ** 2 / 12.0) * (1 + 0.004 * np.sin(TWO_PI * 5.3 * tw))
        wh += a * np.sin(TWO_PI * np.cumsum(ff) / SR)
    wh *= u ** 3
    tl.add(wh / peak(wh), 0.0, 0.12)
    # noise swell
    nz = bp(white(m, rng), 300, 3000, 1) * u ** 4
    tl.add(np.stack([nz, bp(white(m, rng), 300, 3000, 1) * u ** 4]) / peak(nz), 0.0, 0.25)
    # the hit itself: low thud + short forward tail
    th = S(total - tp)
    tt = tax(th)
    thud = np.sin(TWO_PI * np.cumsum(38 + 60 * np.exp(-tt / 0.05)) / SR) * np.exp(-tt / 0.35)
    thud += 0.4 * lp(white(th, rng), 200) * np.exp(-tt / 0.08)
    tl.add(thud / peak(thud), tp, 0.9)
    short = reverb(hit[: S(0.4)] * ramp_up(S(0.4))[::-1], ir, False)
    short = np.concatenate([short, np.zeros((2, th))], axis=1)[:, :th] * np.exp(-tt / 0.6)
    tl.add(short / peak(short), tp, 0.35)
    out = tl.buf
    out = tape_wow(out, rng, depth=0.0008, rate=0.6, drift=0.001, circular=False)
    out = ffilt(out, g_mul(g_lp(9000, 1), g_hp(25, 2)))
    out = fade(out, 0.05, 0.6)
    out = master(out, -14.0, -3.0)
    write_ogg(os.path.join(MUSIC_DIR, "stinger_anomaly.ogg"), out, q=6)


def music_ending():
    rng = np.random.default_rng(505)
    chords = [
        [41, 48, 57, 64, 67],   # Fmaj9
        [40, 48, 55, 62, 64],   # Cadd9/E
        [38, 45, 53, 60, 64],   # Dm9
        [46, 53, 57, 62, 65],   # Bbmaj7
        [45, 53, 57, 60, 65],   # F/A
        [46, 53, 55, 61, 65],   # Bbm6 (the bittersweet minor iv)
        [48, 53, 55, 60, 67],   # Csus4
        [41, 48, 57, 60, 67, 69],  # F(add9) - final
    ]
    cd = 7.0
    total = 64.0
    pad = Timeline(total, False)
    pno = Timeline(total, False)
    shim = Timeline(total, False)
    for i, ch in enumerate(chords):
        t0 = i * cd
        last = i == len(chords) - 1
        dur = (total - t0 - 1.0) if last else cd + 4.0
        for j, m in enumerate(ch):
            pad.add(pad_note(mtof(m), dur, rng, TAB_WARM, voices=4, spread=7.0, attack=2.5,
                             release=7.0 if last else 4.0, vib=2.0), t0 + rng.uniform(0, 0.4),
                    1.0 if j == 0 else 0.7)
            if i >= 4 and j >= 2:
                shim.add(pad_note(mtof(m + 24), dur, rng, TAB_SINE, voices=2, spread=4.0, attack=4.0,
                                  release=6.0, vib=1.0), t0 + 0.5, 0.25 + 0.1 * (i - 4))
        sub = np.sin(TWO_PI * mtof(ch[0] - 12) * tax(S(dur))) * env_ar(S(dur), 2.5, 4.0)
        pad.add(sub, t0, 0.3)
        up = sorted({m2 for m in ch for m2 in (m + 12, m + 24) if 60 <= m2 <= 79})
        if last:
            pno.add(piano(mtof(81), 9.0, 0.35, rng, t60_scale=1.4), t0 + 1.5, 1.0, pan=0.2)
            pno.add(piano(mtof(77), 9.0, 0.3, rng, t60_scale=1.4), t0 + 4.0, 1.0, pan=-0.2)
            pno.add(piano(mtof(72), 9.0, 0.25, rng, t60_scale=1.4), t0 + 6.5, 1.0, pan=0.0)
            continue
        start = int(rng.integers(0, max(1, len(up) - 3)))
        arp = up[start:start + 3]
        for k, m in enumerate(arp):
            tn = t0 + 0.6 + k * rng.uniform(0.75, 0.95)
            pno.add(piano(mtof(m), 6.0, rng.uniform(0.3, 0.45), rng, bright=1.2), tn, 1.0,
                    pan=-0.3 + 0.3 * k)
        if rng.random() < 0.6:
            pno.add(piano(mtof(int(rng.choice(up))), 6.0, 0.25, rng), t0 + rng.uniform(4.2, 5.5), 1.0,
                    pan=rng.uniform(-0.4, 0.4))
    padb = norm_stem(ffilt(pad.buf, g_mul(g_lp(2600, 2), g_hp(35, 2))))
    pnob = norm_stem(ffilt(pno.buf, g_lp(5000, 2)))
    shb = norm_stem(ffilt(shim.buf, g_lp(6000, 1)))
    ir = make_ir(4.5, 3.6, 2.0, rng, predelay=0.025, hf_cut=9000)
    n = pad.n
    mix = (0.55 * padb + 0.65 * reverb(padb, ir, False)
           + 0.35 * pnob + 0.6 * reverb(pnob, ir, False)
           + 0.1 * shb + 0.2 * reverb(shb, ir, False)
           + 0.004 * hiss_st(n, rng, False))
    mix = tape_wow(mix, rng, depth=0.0007, rate=0.35, drift=0.0015, circular=False)
    mix = ffilt(mix, g_mul(g_lp(10000, 1), g_hp(28, 2)))
    mix = saturate(mix, 1.15)
    mix = fade(mix, 2.5, 7.0)
    out = master(mix, -18.0, -3.0)
    write_ogg(os.path.join(MUSIC_DIR, "ending_daylight.ogg"), out, q=6)


# =============================================================================
# SFX
# =============================================================================
def _place(y, sig, t0, gain=1.0):
    s = S(t0)
    if s < 0:
        sig = sig[-s:]
        s = 0
    k = min(len(sig), len(y) - s)
    if k > 0:
        y[s:s + k] += gain * sig[:k]


def sfx_step_tile(idx):
    rng = np.random.default_rng(1000 + idx)
    y = np.zeros(S(0.45))

    def impact(amp, bright):
        m = S(0.3)
        t = tax(m)
        thump = lp(white(m, rng), rng.uniform(200, 260), 2) * np.exp(-t / 0.010)
        thump /= peak(thump)
        click = hp(white(m, rng), 2500, 2) * np.exp(-t / 0.0015)
        click /= peak(click)
        freqs = [rng.uniform(1100, 1400), rng.uniform(1900, 2300), rng.uniform(2900, 3500),
                 rng.uniform(4200, 4800), rng.uniform(6000, 7000)]
        ring = modal(m, freqs, rng.uniform(0.03, 0.09, 5), [0.5, 0.4, 0.3, 0.2, 0.12],
                     phases=rng.uniform(0, TWO_PI, 5))
        ring /= peak(ring)
        sig = 0.9 * thump + 0.55 * bright * click + 0.35 * bright * ring
        return amp * sig * np.minimum(1.0, t / 0.0004)

    t_heel = 0.004
    _place(y, impact(1.0, rng.uniform(0.85, 1.1)), t_heel)
    _place(y, impact(rng.uniform(0.35, 0.55), 1.2), t_heel + rng.uniform(0.07, 0.11))
    m = S(0.06)
    sc = bp(white(m, rng), 1200, 6000) * np.hanning(m)
    _place(y, sc / peak(sc), 0.02, rng.uniform(0.04, 0.08))
    return y


def sfx_step_concrete(idx):
    rng = np.random.default_rng(1100 + idx)
    y = np.zeros(S(0.5))

    def impact(amp):
        m = S(0.3)
        t = tax(m)
        thump = lp(white(m, rng), rng.uniform(140, 180), 2) * np.exp(-t / 0.016)
        thump /= peak(thump)
        click = bp(white(m, rng), 1200, 4500) * np.exp(-t / 0.002)
        click /= peak(click)
        lowm = modal(m, [rng.uniform(420, 600), rng.uniform(850, 1100)], rng.uniform(0.02, 0.045, 2),
                     [1.0, 0.6], phases=rng.uniform(0, TWO_PI, 2))
        lowm /= peak(lowm)
        grit = grains(m, rng, 1800.0, 2000, 8000, env=np.exp(-t / 0.035))
        grit /= peak(grit) + 1e-9
        sig = 1.0 * thump + 0.3 * click + 0.2 * lowm + 0.28 * grit
        return amp * sig * np.minimum(1.0, t / 0.0006)

    _place(y, impact(1.0), 0.004)
    _place(y, impact(rng.uniform(0.35, 0.5)), 0.004 + rng.uniform(0.08, 0.12))
    m = S(0.09)
    sc = bp(white(m, rng), 800, 4000) * np.hanning(m) * (0.6 + 0.4 * rng.random(m))
    _place(y, sc / peak(sc), 0.03, rng.uniform(0.06, 0.1))
    return y


def knock_one(rng, strength=1.0):
    m = S(0.7)
    j = lambda a: np.array(a) * rng.uniform(0.97, 1.03, len(a))
    panel = modal(m, j([95, 150, 225, 310, 415, 560]), [0.12, 0.1, 0.09, 0.08, 0.07, 0.06],
                  [1.0, 0.8, 0.7, 0.6, 0.45, 0.35])
    skin = modal(m, j([790, 1160, 1720, 2450, 3170, 4020]), [0.35, 0.3, 0.28, 0.22, 0.18, 0.15],
                 [0.25, 0.22, 0.2, 0.15, 0.1, 0.08], phases=rng.uniform(0, TWO_PI, 6))
    glass = modal(m, j([1880, 2610, 3720, 5150]), [0.05, 0.045, 0.04, 0.03], [0.12, 0.1, 0.08, 0.06],
                  phases=rng.uniform(0, TWO_PI, 4))
    ir = panel + skin + 1.4 * glass
    pw = S(rng.uniform(0.0010, 0.0016))
    exc = np.zeros(S(0.01))
    exc[:pw] = np.sin(np.pi * np.arange(pw) / pw)
    exc += 0.04 * white(len(exc), rng) * expenv(len(exc), 0.001)
    y = conv(exc, ir, out_len=m)
    y /= peak(y)
    tap = hp(white(m, rng), 1500) * expenv(m, 0.0008)
    y += 0.12 * tap / peak(tap)
    return y * strength


def sfx_knock(idx):
    rng = np.random.default_rng(1200 + idx)
    patterns = {
        1: [(0.0, 1.0), (0.22, 0.9), (0.45, 0.95)],
        2: [(0.0, 0.85), (0.17, 1.0)],
        3: [(0.0, 1.0), (0.48, 0.9), (0.97, 1.0), (1.5, 0.8)],
    }
    pat = patterns[idx]
    y = np.zeros(S(pat[-1][0] + 0.8))
    for t0, a in pat:
        _place(y, knock_one(rng, a * rng.uniform(0.9, 1.05)), 0.003 + t0 + rng.uniform(-0.01, 0.01))
    return y


def sfx_door_slam():
    rng = np.random.default_rng(1300)
    y = np.zeros(S(2.6))
    ti = 0.25
    # air whoosh as the door swings in
    m = S(0.25)
    wh = bp(white(m, rng), 200, 1500, 1) * np.linspace(0, 1, m) ** 2
    _place(y, wh / peak(wh), 0.0, 0.06)
    # latch bolt hitting the strike plate a hair before the slab lands
    mc = S(0.08)
    tc = tax(mc)
    latch = (hp(white(mc, rng), 2500) * np.exp(-tc / 0.0012)
             + 2.0 * modal(mc, [2800, 4100, 6300], [0.03, 0.025, 0.02], [1, 0.7, 0.5]))
    _place(y, latch / peak(latch), ti - 0.006, 0.35)
    # the slam
    m = S(2.3)
    t = tax(m)
    boom = modal(m, np.array([48, 72, 105, 140, 190]) * rng.uniform(0.97, 1.03, 5),
                 [0.6, 0.5, 0.45, 0.35, 0.3], [1.0, 0.9, 0.7, 0.6, 0.5])
    panel = modal(m, np.array([260, 340, 470, 610, 820]) * rng.uniform(0.97, 1.03, 5),
                  [0.25, 0.2, 0.18, 0.15, 0.1], [0.7, 0.6, 0.5, 0.4, 0.35],
                  phases=rng.uniform(0, TWO_PI, 5))
    ring = modal(m, np.array([1130, 1490, 1980, 2620, 3310, 4170]) * rng.uniform(0.98, 1.02, 6),
                 [1.4, 1.2, 1.0, 0.8, 0.6, 0.5], [0.25, 0.2, 0.18, 0.14, 0.1, 0.08],
                 phases=rng.uniform(0, TWO_PI, 6))
    ir = boom + panel + ring
    me = S(0.006)
    exc = lp(white(me, rng), 2000) * expenv(me, 0.002)
    exc[: S(0.002)] += np.hanning(S(0.002)) * 3.0
    slam = conv(exc, ir, out_len=m)
    slam /= peak(slam)
    slam += 0.5 * lp(white(m, rng), 900) * np.exp(-t / 0.03) / 3.0
    crack = hp(white(m, rng), 1500) * np.exp(-t / 0.004)
    slam += 0.3 * crack / peak(crack)
    slam = np.tanh(1.8 * slam) / np.tanh(1.8)
    _place(y, slam, ti, 1.0)
    # glass / frame rattle after impact
    rr = S(0.3)
    rat = grains(rr, rng, 400.0, 1800, 6500, tau=0.0008, env=np.exp(-tax(rr) / 0.08))
    _place(y, rat / peak(rat), ti + 0.01, 0.12)
    # latch settling (second click) + handle rattle
    _place(y, latch / peak(latch), ti + 0.085, 0.22)
    _place(y, latch[: S(0.03)] / peak(latch), ti + 0.16, 0.08)
    return y


def beep(freq, dur, rng, harmonics="square"):
    n = S(dur)
    t = tax(n)
    y = np.zeros(n)
    k = 1
    while k * freq < 9000:
        if harmonics == "square":
            if k % 2:
                y += np.sin(TWO_PI * k * freq * t) / k
        else:
            y += np.sin(TWO_PI * k * freq * t) * (0.25 ** (k - 1))
        k += 1
    y *= env_ar(n, 0.003, 0.006)
    y = ffilt(y, g_mul(g_bp(450, 6500, 2), g_peak(2700, 2.0, 6.0)))
    return y / peak(y)


def solenoid_click(rng, amp=1.0):
    m = S(0.15)
    t = tax(m)
    th = lp(white(m, rng), 300) * np.exp(-t / 0.008)
    tick = modal(m, [1700, 2900, 4400], [0.05, 0.04, 0.03], [1, 0.8, 0.5], phases=rng.uniform(0, TWO_PI, 3))
    cl = hp(white(m, rng), 3000) * np.exp(-t / 0.0008)
    y = th / peak(th) * 0.8 + tick / peak(tick) * 0.5 + cl / peak(cl) * 0.6
    y2 = np.zeros(m)
    _place(y2, y * 0.45, 0.045)
    return amp * (y + y2)


def sfx_reader_deny():
    rng = np.random.default_rng(1400)
    y = np.zeros(S(0.5))
    b = beep(440.0, 0.14, rng)
    _place(y, b, 0.01)
    _place(y, b, 0.01 + 0.14 + 0.08)
    return y


def sfx_reader_accept():
    rng = np.random.default_rng(1401)
    y = np.zeros(S(0.7))
    _place(y, beep(1760.0, 0.16, rng, harmonics="sine"), 0.01)
    _place(y, solenoid_click(rng), 0.29, 0.8)
    return y


def sfx_lamp_hum_loop():
    rng = np.random.default_rng(1500)
    L = 4.0
    n = S(L)
    t = tax(n)
    h = hum_wave(n, rng, circular=True, sizzle=0.22)
    # tiny periodic instability (integer cycles per loop)
    am = 1.0 + 0.04 * np.sin(TWO_PI * 1.0 / L * t) + 0.03 * np.sin(TWO_PI * 3.0 / L * t + 1.0)
    jit = lp(white(n, rng), 40, 2, circ=True)
    am += 0.04 * jit / peak(jit)
    whine = 0.02 * np.sin(TWO_PI * qfreq(9450.0, L) * t)  # LED driver whine
    hiss = ffilt(white(n, rng), g_bp(2000, 10000, 2), True)
    y = h * am + whine + 0.04 * hiss / rms(hiss)
    return y


def _buzz(n, rng, sizzle=0.4):
    return hum_wave(n, rng, circular=False, sizzle=sizzle)


def elec_tick(rng):
    m = S(0.03)
    t = tax(m)
    c = hp(white(m, rng), 1500) * np.exp(-t / 0.0012)
    c += 0.6 * modal(m, [rng.uniform(3000, 6000)], [0.015], [1.0])
    return c / peak(c)


def sfx_lamp_flicker(idx):
    rng = np.random.default_rng(1600 + idx)
    dur = [0.0, 0.7, 1.0, 0.45][idx]
    n = S(dur + 0.1)
    y = np.zeros(n)
    buzz = _buzz(n, rng)
    gate = np.zeros(n)
    tcur = 0.0
    on = True
    while tcur < dur:
        seg = rng.uniform(0.015, 0.12) if on else rng.uniform(0.01, 0.09)
        a, b = S(tcur), min(n, S(tcur + seg))
        if on:
            gate[a:b] = rng.uniform(0.4, 1.0)
        _place(y, elec_tick(rng), tcur, rng.uniform(0.3, 1.0))
        tcur += seg
        on = not on
    gate = lp(gate, 300, 1)
    y += 0.35 * buzz * gate
    cr = grains(n, rng, 250.0 * (gate > 0.2), 1000, 9000, tau=0.0005)
    y += 0.6 * cr / (peak(cr) + 1e-9)
    return y


def sfx_lamp_on():
    rng = np.random.default_rng(1700)
    n = S(1.3)
    y = np.zeros(n)
    _place(y, elec_tick(rng), 0.005, 1.0)
    _place(y, elec_tick(rng), 0.013, 0.6)
    ting = modal(S(0.2), [4700, 6100], [0.08, 0.06], [1.0, 0.5])
    _place(y, ting, 0.07, 0.25)
    t = tax(n)
    env = np.clip((t - 0.06) / 0.35, 0, 1) ** 1.5
    for c, w in ((0.12, 0.02), (0.2, 0.03)):  # starter stutters
        env *= 1 - 0.8 * np.exp(-((t - c) / w) ** 2)
    env *= env_ar(n, 0.0, 0.5)
    y += 0.45 * _buzz(n, rng) * env
    return y


def sfx_lamp_off():
    rng = np.random.default_rng(1800)
    n = S(0.45)
    y = np.zeros(n)
    _place(y, elec_tick(rng), 0.005, 1.0)
    _place(y, elec_tick(rng), 0.011, 0.5)
    t = tax(n)
    y += 0.4 * _buzz(n, rng) * np.exp(-np.maximum(t - 0.005, 0) / 0.04) * (t > 0.005)
    _place(y, modal(S(0.1), [5200], [0.05], [1.0]), 0.12, 0.06)
    return y


def squeak_syl(rng, dur, fs, fp, fe, warble=0.02, wrate=35.0):
    n = S(dur)
    t = tax(n)
    u = t / dur
    f = np.interp(u, [0, 0.3, 1], [fs, fp, fe])
    f = f * (1 + warble * np.sin(TWO_PI * wrate * t + rng.uniform(0, TWO_PI)))
    ph = TWO_PI * np.cumsum(f) / SR
    s = np.sin(ph) + 0.25 * np.sin(2 * ph) * (2 * f < 18000) + 0.08 * np.sin(3 * ph) * (3 * f < 18000)
    s += 0.12 * bp(white(n, rng), 3000, 9000)
    return s * np.sin(np.pi * u) ** 0.7


def sfx_rat_squeak(idx):
    rng = np.random.default_rng(1900 + idx)
    y = np.zeros(S(0.9))
    if idx == 1:
        tc = 0.0
        for _ in range(3):
            d = rng.uniform(0.05, 0.09)
            fs = rng.uniform(4000, 5000)
            _place(y, squeak_syl(rng, d, fs, fs * rng.uniform(1.15, 1.35), fs * rng.uniform(0.85, 1.0)),
                   tc, rng.uniform(0.7, 1.0))
            tc += d + rng.uniform(0.04, 0.09)
    else:
        _place(y, squeak_syl(rng, 0.28, 3800, 6200, 4500, warble=0.06, wrate=24.0), 0.0, 1.0)
        _place(y, squeak_syl(rng, 0.06, 5200, 6000, 4600), 0.36, 0.6)
    return y


def sfx_rat_scurry():
    rng = np.random.default_rng(2000)
    dur = 1.9
    n = S(dur + 0.2)
    imp = np.zeros(n)
    tc = 0.02
    while tc < dur:
        for k in range(4):  # gallop: four paws
            p = S(tc + k * rng.uniform(0.012, 0.025))
            if p < n:
                imp[p] += rng.uniform(0.3, 1.0) * rng.choice([-1, 1])
        tc += rng.uniform(0.07, 0.11)
    kk = S(0.004)
    kern = white(kk, rng) * expenv(kk, 0.0005)
    taps = bp(conv(imp, kern, out_len=n), 2000, 9000)
    t = tax(n)
    scr = grains(n, rng, 120.0, 3000, 8000, tau=0.002)
    rust = bp(white(n, rng), 400, 2500, 1) * (0.5 + 0.5 * lp(np.abs(white(n, rng)), 20))
    y = taps / peak(taps) + 0.4 * scr / peak(scr) + 0.06 * rust / peak(rust)
    pas = np.exp(-((t - 0.8) / 0.6) ** 2)  # passes by
    y *= 0.25 + 0.75 * pas
    return y * env_ar(n, 0.15, 0.3)


def sfx_breath_monster():
    rng = np.random.default_rng(2100)
    n = S(3.4)
    y = np.zeros(n)

    def breath_noise(m, formants, lo, hi):
        g = g_mul(g_bp(lo, hi, 2), *[g_peak(f, q, gd) for f, q, gd in formants])
        return ffilt(white(m, rng), g)

    # inhale
    ti, di = 0.05, 1.25
    m = S(di)
    u = np.linspace(0, 1, m)
    ein = np.sin(np.pi * u ** 0.8) ** 1.5
    inh = breath_noise(m, [(650, 5, 12), (1250, 6, 9), (2600, 8, 6)], 200, 4500) * ein
    _place(y, inh / peak(inh), ti, 0.55)
    # exhale (lower, wetter, with a growl)
    te, de = 1.45, 1.85
    m = S(de)
    u = np.linspace(0, 1, m)
    eex = np.sin(np.pi * u ** 0.55) ** 1.2
    exf = [(380, 4, 14), (850, 5, 10), (2100, 7, 5)]
    exh = breath_noise(m, exf, 80, 3000)
    rat = lp(white(m, rng), 30)
    rat = 1.0 + 0.7 * rat / peak(rat)
    exh = exh * rat * eex
    _place(y, exh / peak(exh), te, 0.8)
    # growl: irregular glottal pulses ~40 Hz through exhale formants
    pulses = np.zeros(m)
    tp = 0.0
    pw = S(0.006)
    shape = 0.5 - 0.5 * np.cos(TWO_PI * np.arange(pw) / pw)
    while tp < de - 0.02:
        p = S(tp)
        pulses[p:p + pw] += shape * rng.uniform(0.5, 1.0)
        tp += (1.0 / 42.0) * rng.uniform(0.82, 1.18)
    gr = ffilt(pulses, g_mul(g_lp(1200, 2), *[g_peak(f, q, gd) for f, q, gd in exf]))
    gr = gr * eex ** 1.5
    _place(y, gr / peak(gr), te, 0.45)
    # wet bubbles / saliva clicks
    nb = rng.poisson(30)
    for _ in range(nb):
        tb = rng.uniform(0.05, 3.2)
        mb = S(0.02)
        tt = tax(mb)
        f0 = rng.uniform(250, 900)
        bub = np.sin(TWO_PI * np.cumsum(f0 * (1 + 8 * tt)) / SR) * np.exp(-tt / 0.006)
        _place(y, bub, tb, rng.uniform(0.03, 0.12) * (1.6 if tb > te else 1.0))
    for _ in range(6):
        mc = S(0.004)
        cl = hp(white(mc, rng), 2000) * expenv(mc, 0.0005)
        _place(y, cl, rng.uniform(0.1, 3.2), 0.05)
    y = lp(y, 3500, 2)
    return y


def sfx_heartbeat_loop():
    rng = np.random.default_rng(2200)
    L = 2.0
    tl = Timeline(L, True, ch=1)

    def thump(fh, fl, tau, amp):
        m = S(0.35)
        t = tax(m)
        f = fl + (fh - fl) * np.exp(-t / 0.03)
        s = np.sin(TWO_PI * np.cumsum(f) / SR) * (1 - np.exp(-t / 0.004)) * np.exp(-t / tau)
        nz = lp(white(m, rng), 150) * np.exp(-t / 0.02)
        s = s / peak(s) + 0.3 * nz / peak(nz)
        return s * amp

    for tb, a in ((0.05, 1.0), (1.05, 0.95)):
        tl.add(thump(70, 42, 0.06, a), tb)
        tl.add(thump(85, 55, 0.045, 0.75 * a), tb + 0.28)
    y = tl.mono
    y = np.tanh(1.8 * y / peak(y))
    y = lp(y, 400, 2, circ=True)
    return y


def sfx_rumble_far():
    rng = np.random.default_rng(2300)
    dur = 6.0
    n = S(dur)
    t = tax(n)
    base = lp(white(n, rng), 120, 3)
    mod = lp(white(n, rng), 1.0, 2)
    mod = 0.6 + 0.4 * mod / peak(mod)
    y = base / peak(base) * mod
    # excavator diesel: jittered firing pulses ~ 28-34 Hz with load
    pulses = np.zeros(n)
    tp = 0.0
    while tp < dur:
        p = S(tp)
        pulses[p] += rng.uniform(0.7, 1.0)
        rpm = 28 + 6 * np.exp(-((tp - 3.0) / 1.2) ** 2)
        tp += (1.0 / rpm) * rng.uniform(0.95, 1.05)
    eng = lp(conv(pulses, np.hanning(S(0.01))), 150, 3)[:n]
    y += 0.5 * eng / peak(eng)
    # bucket / breaker impacts
    for ti in sorted(rng.uniform(0.8, 5.0, 3)):
        m = S(1.0)
        hit = modal(m, np.array([35, 52, 78, 110]) * rng.uniform(0.95, 1.05, 4), [0.4, 0.35, 0.3, 0.25],
                    [1.0, 0.8, 0.6, 0.4])
        hit += 0.5 * lp(white(m, rng), 200) * expenv(m, 0.05)
        _place(y, hit / peak(hit), ti, rng.uniform(0.6, 1.0))
    crumble = grains(n, rng, 60.0, 300, 900, tau=0.003)
    y += 0.08 * crumble / peak(crumble) * mod
    y = lp(y, 180, 2)
    y = fade(y, 1.0, 1.5)
    return y


def sfx_debris_fall():
    rng = np.random.default_rng(2400)
    dur = 2.4
    n = S(dur)
    t = tax(n)
    rate = 350.0 * np.exp(-t / 0.5) + 15.0
    rate *= np.clip(t / 0.05, 0, 1)
    y = grains(n, rng, rate, 1800, 9000, tau=0.0004)
    y = np.tanh(3.0 * y / peak(y))
    sand = bp(white(n, rng), 3000, 8000) * (rate / 365.0)
    y += 0.12 * sand / peak(sand)
    # a couple of pebbles bouncing
    for _ in range(3):
        tb = rng.uniform(0.05, 0.4)
        a = rng.uniform(0.5, 0.9)
        gap = rng.uniform(0.12, 0.2)
        freqs = np.array([2200, 3800, 5600]) * rng.uniform(0.8, 1.3)
        while a > 0.05 and tb < dur - 0.05:
            m = S(0.05)
            pb = modal(m, freqs, [0.012, 0.009, 0.006], [1.0, 0.7, 0.5], phases=rng.uniform(0, TWO_PI, 3))
            pb += 0.5 * hp(white(m, rng), 1500) * expenv(m, 0.0007)
            _place(y, pb / peak(pb), tb, a)
            tb += gap
            gap *= 0.62
            a *= 0.6
    return y


def sfx_pickup():
    rng = np.random.default_rng(2500)
    dur = 1.0
    n = S(dur)
    t = tax(n)
    mot = (np.exp(-((t - 0.18) / 0.1) ** 2) + 0.8 * np.exp(-((t - 0.58) / 0.14) ** 2))
    fr = grains(n, rng, 2500.0 * mot + 50, 800, 7000, tau=0.0007, shape=3.0)
    sw = bp(white(n, rng), 600, 5000, 1) * mot
    jit = lp(np.abs(white(n, rng)), 60)
    y = fr / peak(fr) + 0.5 * sw / peak(sw) * (0.5 + jit / peak(jit))
    m = S(0.12)
    th = lp(white(m, rng), 300) * np.hanning(m)
    _place(y, th / peak(th), 0.06, 0.35)
    bt = modal(S(0.06), [3300, 5100], [0.03, 0.02], [1.0, 0.6])  # a button tick
    _place(y, bt, 0.52, 0.12)
    return y


def crunch_burst(rng, dur, rate, muffle):
    n = S(dur)
    t = tax(n)
    env = np.exp(-t / (dur * 0.35)) * np.clip(t / 0.004, 0, 1)
    g = grains(n, rng, rate * env + 10, 700, 9000, tau=0.0012, shape=1.8)
    g = lp(g, muffle, 2)
    g = np.tanh(4.0 * g / peak(g))  # squash the spiky grains -> denser crunch
    return g / peak(g)


def sfx_eat():
    rng = np.random.default_rng(2600)
    y = np.zeros(S(1.5))
    _place(y, crunch_burst(rng, 0.16, 3500, 9000), 0.01, 1.0)
    m = S(0.08)
    jaw = lp(white(m, rng), 250) * expenv(m, 0.015)
    _place(y, jaw / peak(jaw), 0.01, 0.4)
    for tc, a in ((0.45, 0.55), (0.8, 0.45), (1.12, 0.35)):
        _place(y, crunch_burst(rng, 0.1, 2200, 3200), tc, a)
        _place(y, jaw / peak(jaw), tc, 0.2)
    return y


def bubble(rng, f0, dur=0.025, rise=8.0, tau=0.007):
    m = S(dur)
    tt = tax(m)
    return np.sin(TWO_PI * np.cumsum(f0 * (1 + rise * tt)) / SR) * np.exp(-tt / tau)


def sfx_drink():
    rng = np.random.default_rng(2700)
    y = np.zeros(S(1.8))
    for tg in (0.08, 0.62, 1.18):
        tg += rng.uniform(-0.03, 0.03)
        m = S(0.09)
        tt = tax(m)
        f = 180 + 200 * (1 - np.exp(-tt / 0.03))
        gl = np.sin(TWO_PI * np.cumsum(f) / SR) * np.exp(-tt / 0.03) * np.clip(tt / 0.005, 0, 1)
        _place(y, gl, tg, 0.9)
        th = lp(white(m, rng), 400) * expenv(m, 0.012)
        _place(y, th / peak(th), tg, 0.5)
        for _ in range(rng.integers(3, 6)):
            _place(y, bubble(rng, rng.uniform(600, 1300), tau=rng.uniform(0.004, 0.009)),
                   tg + rng.uniform(0.02, 0.15), rng.uniform(0.1, 0.3))
        mw = S(0.15)
        wet = bp(white(mw, rng), 200, 1500, 1) * np.hanning(mw)
        _place(y, wet / peak(wet), tg - 0.02, 0.12)
        mc = S(0.004)
        _place(y, hp(white(mc, rng), 2500) * expenv(mc, 0.0006), tg + 0.1, 0.15)
    return lp(y, 4000, 2)


def sfx_scratch_wall():
    rng = np.random.default_rng(2800)
    dur = 0.85
    n = S(dur)
    t = tax(n)
    st, en = 0.02, 0.66
    stroke = np.clip((t - st) / 0.02, 0, 1) * np.clip((en - t) / 0.06, 0, 1)
    speed = 0.6 + 0.4 * np.sin(np.pi * np.clip((t - st) / (en - st), 0, 1))
    # stick-slip impulse train (rate follows stroke speed)
    imp = np.zeros(n)
    tp = st
    while tp < en:
        p = S(tp)
        imp[p] += rng.uniform(0.4, 1.0) * stroke[p]
        tp += 1.0 / (180 + 220 * speed[p]) * rng.uniform(0.7, 1.3)
    key = modal(S(0.02), [3100, 4700, 6900, 8800], [0.008, 0.007, 0.006, 0.005], [1.0, 0.8, 0.6, 0.4])
    ss = conv(imp, key, out_len=n)
    fric = bp(white(n, rng), 1500, 9000) * stroke
    flut = lp(white(n, rng), 30)
    fric *= 1.0 + 0.6 * flut / peak(flut)
    grit = grains(n, rng, 300.0 * stroke, 2500, 9000, tau=0.0003)
    y = ss / peak(ss) + 0.5 * fric / peak(fric) + 0.35 * grit / (peak(grit) + 1e-9)
    return y


# =============================================================================
# registry
# =============================================================================
def _sfx(name, fn, peak_db=-3.0, **kw):
    return name, lambda: save_sfx(name, fn(), peak_db, **kw)


JOBS = [
    ("menu_theme", music_menu),
    ("ambient_shallow", music_shallow),
    ("ambient_deep", music_deep),
    ("stinger_anomaly", music_stinger),
    ("ending_daylight", music_ending),
]
for _i in range(1, 5):
    JOBS.append(_sfx("step_tile_%d" % _i, (lambda i=_i: sfx_step_tile(i)), -4.0))
for _i in range(1, 5):
    JOBS.append(_sfx("step_concrete_%d" % _i, (lambda i=_i: sfx_step_concrete(i)), -4.0))
for _i in range(1, 4):
    JOBS.append(_sfx("knock_%d" % _i, (lambda i=_i: sfx_knock(i)), -3.0))
JOBS += [
    _sfx("door_slam", sfx_door_slam, -1.5),
    _sfx("reader_deny", sfx_reader_deny, -10.0),
    _sfx("reader_accept", sfx_reader_accept, -9.0),
    ("lamp_hum_loop", lambda: save_loop_sfx("lamp_hum_loop", sfx_lamp_hum_loop(), -6.0)),
]
for _i in range(1, 4):
    JOBS.append(_sfx("lamp_flicker_%d" % _i, (lambda i=_i: sfx_lamp_flicker(i)), -6.0))
JOBS += [
    _sfx("lamp_on", sfx_lamp_on, -6.0),
    _sfx("lamp_off", sfx_lamp_off, -6.0),
    _sfx("rat_squeak_1", lambda: sfx_rat_squeak(1), -10.0),
    _sfx("rat_squeak_2", lambda: sfx_rat_squeak(2), -10.0),
    _sfx("rat_scurry", sfx_rat_scurry, -6.0),
    _sfx("breath_monster", sfx_breath_monster, -3.0),
    ("heartbeat_loop", lambda: save_loop_sfx("heartbeat_loop", sfx_heartbeat_loop(), -3.0)),
    _sfx("rumble_far", sfx_rumble_far, -3.0, keep_len=True, fout=1.0),
    _sfx("debris_fall", sfx_debris_fall, -6.0),
    _sfx("pickup", sfx_pickup, -6.0),
    _sfx("eat", sfx_eat, -4.0),
    _sfx("drink", sfx_drink, -4.0),
    _sfx("scratch_wall", sfx_scratch_wall, -5.0),
]

LICENSE_TEXT = """THE BACKSTAIRS - AUDIO LICENSE
==============================

All audio files in this directory (assets/audio/music/*.ogg and
assets/audio/sfx/*.ogg) were procedurally generated specifically for this
project by the script tools/audio/make_audio.py, using numerical synthesis
(oscillators, filtered noise, modal resonators, algorithmic reverb) written
from scratch in Python/numpy and encoded to Ogg Vorbis with ffmpeg/libvorbis.

No third-party recordings, samples, loops, sound libraries, presets or
copyrighted music were used or downloaded. No AI audio models were used.

The audio is dedicated to the public domain under Creative Commons CC0 1.0
Universal (https://creativecommons.org/publicdomain/zero/1.0/). You may copy,
modify, distribute and use it, including commercially, without asking
permission and without attribution.

To regenerate: python3 tools/audio/make_audio.py
"""


def write_license():
    with open(os.path.join(AUDIO_DIR, "AUDIO_LICENSE.txt"), "w") as f:
        f.write(LICENSE_TEXT)


# =============================================================================
# verification
# =============================================================================
def verify():
    print("\nVerification (ffprobe + full decode):")
    ok = True
    rows = []
    for sub in ("music", "sfx"):
        d = os.path.join(AUDIO_DIR, sub)
        for fn in sorted(os.listdir(d)):
            if not fn.endswith(".ogg"):
                continue
            p = os.path.join(d, fn)
            r = subprocess.run([FFPROBE, "-v", "error", "-select_streams", "a:0", "-show_entries",
                                "stream=codec_name,sample_rate,channels:format=duration",
                                "-of", "default=nw=1", p], capture_output=True, text=True)
            info = dict(l.split("=", 1) for l in r.stdout.strip().splitlines() if "=" in l)
            dec = subprocess.run([FFMPEG, "-v", "error", "-i", p, "-f", "f32le", "-ac", info.get("channels", "1"),
                                  "pipe:1"], capture_output=True)
            good = (r.returncode == 0 and dec.returncode == 0 and info.get("codec_name") == "vorbis"
                    and info.get("sample_rate") == str(SR) and len(dec.stdout) > 0)
            ch = int(info.get("channels", "1"))
            a = np.frombuffer(dec.stdout, dtype="<f4").reshape(-1, ch)
            pk = 20 * np.log10(np.max(np.abs(a)) + 1e-12)
            seam = ""
            if "loop" in fn or fn.startswith(("menu", "ambient")):
                # seam jump relative to typical sample-to-sample step
                jump = np.max(np.abs(a[0] - a[-1]))
                typ = np.percentile(np.abs(np.diff(a, axis=0)), 99.9)
                seam = "seam %.4f (p99.9 step %.4f)" % (jump, typ)
            ok &= good
            rows.append((sub + "/" + fn, float(info.get("duration", 0)), ch, len(a), pk, seam, good))
    for r in rows:
        print("  %-30s %7.3fs  %s  %8d smp  peak %6.1f dBFS  %s %s"
              % (r[0], r[1], "stereo" if r[2] == 2 else "mono  ", r[3], r[4], r[5], "OK" if r[6] else "FAIL"))
    print("ALL OK" if ok else "SOME FILES FAILED")
    return ok


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--only", nargs="*", help="build only these names")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--verify", action="store_true", help="only verify existing files")
    args = ap.parse_args()
    if args.list:
        for name, _ in JOBS:
            print(name)
        return
    os.makedirs(MUSIC_DIR, exist_ok=True)
    os.makedirs(SFX_DIR, exist_ok=True)
    if not args.verify:
        names = set(args.only) if args.only else None
        for name, fn in JOBS:
            if names and name not in names:
                continue
            print("building", name)
            fn()
        write_license()
    sys.exit(0 if verify() else 1)


if __name__ == "__main__":
    main()

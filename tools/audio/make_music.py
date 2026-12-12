"""
make_music.py -- the music of The Backstairs, played on sampled instruments.

Author's brief (12.12): backrooms / liminal music like his sketch and the playground-metallophone video,
but for gameplay: quiet, in the background, pleasant, NOT monotonous, minor and changeable rather than
major. So: slow (68 bpm), ~3.8 min with four different sections (no audible repetition), A minor that
drifts into F minor / Db major and D minor(maj7) -- chromatic-mediant shifts give the uneasy feeling --
sparse grand-piano notes over a dark drone, a music box heard "from another room", glass harmonica and
a distant choir, tape wobble, a big room, the top end rolled off. Seamless loop: the 2nd of 3 rendered
passes is kept, so reverb tails wrap around. In game the track is followed by a random silence.

Instruments: GeneralUser GS SoundFont (S. Christian Collins, free for music production) played by
sf2synth.py. Effects: Spotify pedalboard (reverb, chorus, filters, compressor).

    venv/python tools/audio/make_music.py [--sf2 path] [--only menu_theme ambient_shallow ambient_deep] [--preview dir]
"""
import argparse, os, random, sys
import numpy as np, soundfile as sf
from pedalboard import Pedalboard, Reverb, Chorus, LowpassFilter, HighpassFilter, Compressor, Gain, Limiter, Distortion
sys.path.insert(0, os.path.dirname(__file__))
from sf2synth import SF2

SR = 44100
BPM = 68.0
BEAT = 60.0 / BPM
BAR = 4 * BEAT
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio", "music")

# GM programs (bank 0)
PIANO, MUSICBOX, CELESTA, WARMPAD, HALOPAD, SPACEVOICE, GLASS, ATMOS, FRETLESS = 0, 10, 8, 89, 94, 91, 92, 99, 35

N = {n: i for i, n in enumerate("C C# D D# E F F# G G# A A# B".split())}
FLAT = {"Db": "C#", "Eb": "D#", "Gb": "F#", "Ab": "G#", "Bb": "A#"}
def m(name):            # "E5" / "Ab3" -> midi
    p, o = name[:-1], int(name[-1])
    return 12 * (o + 1) + N[FLAT.get(p, p)]

# 16 chords x 4 bars = 64 bars (~3.8 min). (drone root, pad voicing, piano pitch classes, section)
CHORDS = [
    ("A1", ["E3", "A3", "B3", "C4"], ["A", "B", "C", "E"], "A"),           # Am(add9)
    ("F1", ["A3", "B3", "C4", "E4"], ["F", "A", "B", "C", "E"], "A"),      # Fmaj7#11
    ("D2", ["F3", "A3", "B3", "C4"], ["D", "F", "A", "B", "E"], "A"),      # Dm6/9
    ("E1", ["D3", "A3", "B3", "F4"], ["E", "A", "B", "D", "F"], "A"),      # E7sus4(b9)
    ("A1", ["E3", "G3", "C4", "D4"], ["A", "C", "D", "E", "G"], "B"),      # Am11
    ("F1", ["Ab3", "C4", "Eb4", "G4"], ["F", "Ab", "C", "Eb", "G"], "B"),  # Fm9      <- mediant shift
    ("Db2", ["F3", "Ab3", "C4", "Eb4"], ["Db", "F", "Ab", "C", "Eb"], "B"), # Dbmaj9
    ("E1", ["E3", "G#3", "B3", "D4"], ["E", "G#", "B", "D"], "B"),         # E7 (back to A minor)
    ("D2", ["F3", "A3", "C#4", "E4"], ["D", "F", "A", "C#", "E"], "C"),    # Dm(maj9)  eerie
    ("Bb1", ["D3", "F3", "A3", "E4"], ["Bb", "D", "F", "A", "E"], "C"),    # Bbmaj7#11
    ("G1", ["Bb3", "D4", "F4", "A4"], ["G", "Bb", "D", "F", "A"], "C"),    # Gm9
    ("A1", ["D3", "G3", "Bb3", "E4"], ["A", "D", "E", "G", "Bb"], "C"),    # A7sus4(b9)
    ("A1", ["E3", "A3", "B3", "C4"], ["A", "B", "C", "E"], "D"),           # Am(add9)
    ("C2", ["G3", "B3", "E4"], ["C", "E", "G", "B"], "D"),                # Cmaj7 (light)
    ("F1", ["A3", "C4", "E4"], ["F", "A", "C", "E"], "D"),                # Fmaj7
    ("E1", ["D3", "G#3", "B3", "F4"], ["E", "G#", "B", "D", "F"], "D"),    # E7(b9) -> loops to Am
]
CH_BARS = 4
# music box line "from another room" over section B (chord index, beat in the 16-beat chord, note, beats)
BOX = [(4, 0, "E5", 2), (4, 2, "C5", 2), (4, 4, "D5", 3), (4, 8, "A4", 6),
       (5, 0, "G5", 2), (5, 2, "Eb5", 2), (5, 4, "F5", 3), (5, 8, "C5", 6),
       (6, 0, "Ab5", 3), (6, 4, "G5", 2), (6, 6, "F5", 2), (6, 8, "Eb5", 6),
       (7, 0, "D5", 2), (7, 2, "B4", 2), (7, 4, "G#4", 6), (7, 12, "B4", 3)]


def arrangement(parts, seed):
    """-> list of (time s, program, key, velocity, dur s, pan, send, bus)"""
    rng = random.Random(seed)
    ev = []
    for ci, (root, pad, pcs, sec) in enumerate(CHORDS):
        t0 = ci * CH_BARS * BAR
        L = CH_BARS * BAR
        if "drone" in parts:
            ev.append((t0, ATMOS, m(root) + 12, 40, L + 0.3, 0.0, 1.0, "main"))
            ev.append((t0, WARMPAD, m(root) + 12 + 7, 30, L + 0.3, -0.2, 1.0, "main"))
        if "pad" in parts and sec != "D" or ("pad" in parts and ci in (12, 13)):
            for k in pad:
                ev.append((t0 + rng.uniform(0, 0.4), HALOPAD, m(k), 26 if sec != "C" else 30, L + 0.4, rng.uniform(-0.5, 0.5), 1.0, "main"))
        if "piano" in parts:
            # sparse notes: 1-3 per bar at loose positions, sometimes none; thinner in D
            pool = sorted({12 * o + N[FLAT.get(c, c)] for c in pcs for o in (4, 5, 6) if 60 <= 12 * o + N[FLAT.get(c, c)] <= 88})
            for b in range(CH_BARS):
                cnt = rng.choice([0, 1, 1, 2, 2, 3]) if sec != "D" else rng.choice([0, 0, 1, 1])
                if b == 0 and cnt == 0:
                    cnt = 1
                beats = sorted(rng.sample([0, 1, 1.5, 2, 2.5, 3, 3.5], cnt))
                last = None
                for bt in beats:
                    k = rng.choice(pool)
                    if last is not None and abs(k - last) > 9:
                        k = min(pool, key=lambda q: abs(q - last - rng.choice([-5, -3, 2, 4])))
                    last = k
                    ev.append((t0 + b * BAR + bt * BEAT + rng.gauss(0, 0.02), PIANO, k, rng.randint(26, 48),
                               rng.uniform(2.5, 4.5), rng.uniform(-0.3, 0.3), 1.0, "main"))
                if sec in ("B", "C") and rng.random() < 0.12:   # the one wrong note: a semitone rub
                    ev.append((t0 + b * BAR + 3.5 * BEAT, PIANO, rng.choice(pool) + 1, 22, 3.0, 0.4, 1.0, "main"))
        if "box" in parts:
            for (c, beat, note, ln) in BOX:
                if c == ci:
                    ev.append((t0 + beat * BEAT + rng.gauss(0, 0.015), MUSICBOX, m(note), 70, ln * BEAT, -0.4, 1.0, "far"))
        if "glass" in parts and sec == "C":
            top = m(pad[-1]) + 12
            ev.append((t0 + BAR, GLASS, top, 40, 2.5 * BAR, 0.4, 1.0, "main"))
        if "choir" in parts and ci in (10, 11, 15):
            for k in pad[:3]:
                ev.append((t0 + 0.5 * BAR, SPACEVOICE, m(k) + 12, 30, 3 * BAR, 0.0, 1.0, "far"))
        if "bass" in parts:
            ev.append((t0, FRETLESS, m(root) + 12, 34, 2 * BAR, 0.0, 0.5, "main"))
    return ev


def render(ev, sf2, loop_len):
    """3 passes of the loop into buses: main dry / main reverb send / far (other room)"""
    n = int(3 * loop_len * SR) + 14 * SR
    bus = {k: np.zeros((n, 2), np.float32) for k in ("dry", "send", "far")}
    cache = {}
    for p in range(3):
        for (t, prog, key, vel, dur, pan, snd, b) in ev:
            ck = (prog, key, vel, round(dur, 2))
            if ck not in cache:
                cache[ck] = sf2.note(0, prog, key, vel, round(dur, 2), SR)
            y = cache[ck]
            i0 = int((p * loop_len + t) * SR)
            if i0 < 0:
                continue
            seg = y[: n - i0]
            if b == "far":
                bus["far"][i0:i0 + len(seg)] += seg
                continue
            g = (np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4))
            mono = seg.mean(1)
            bus["dry"][i0:i0 + len(seg), 0] += mono * g[0] * 1.41
            bus["dry"][i0:i0 + len(seg), 1] += mono * g[1] * 1.41
            bus["send"][i0:i0 + len(seg)] += seg * snd
    return bus


def wobble(x, loop_len, depth_cents, seed=3):
    """tape wow & flutter as a periodic time-varying read position (frequencies fit the loop -> seamless)"""
    rng = np.random.default_rng(seed)
    t = np.arange(len(x)) / SR
    d = (0.6 * np.sin(2 * np.pi * 11 * t / loop_len + rng.uniform(0, 6)) +
         0.3 * np.sin(2 * np.pi * 47 * t / loop_len + rng.uniform(0, 6)) +
         0.1 * np.sin(2 * np.pi * 263 * t / loop_len + rng.uniform(0, 6)))
    ratio = 2 ** (depth_cents * d / 1200.0)
    pos = np.cumsum(ratio) - 1
    pos -= (pos[-1] - (len(x) - 1)) * np.arange(len(x)) / len(x)
    i = np.clip(pos.astype(np.int64), 0, len(x) - 2); fr = (pos - i)[:, None].astype(np.float32)
    return x[i] * (1 - fr) + x[i + 1] * fr


def master(bus, loop_len, dark=False):
    room = Pedalboard([HighpassFilter(160), Reverb(room_size=0.95 if dark else 0.9, damping=0.5, wet_level=1.0, dry_level=0.0, width=1.0)])
    wet = room(bus["send"].T, SR).T
    # another room: band-limited, smeared, quieter, more reverb than direct sound
    far = Pedalboard([HighpassFilter(380), LowpassFilter(1700), Chorus(rate_hz=0.18, depth=0.3, mix=0.5),
                      Reverb(room_size=0.82, damping=0.7, wet_level=0.8, dry_level=0.35, width=0.6)])(bus["far"].T, SR).T
    mix = bus["dry"] * 0.8 + wet * (0.9 if dark else 0.7) + far * 0.55
    mix = wobble(mix, loop_len, 16.0 if dark else 11.0)
    chain = Pedalboard([HighpassFilter(35), LowpassFilter(1400 if dark else 2600), LowpassFilter(5000 if dark else 7000),
                        Distortion(drive_db=2), Compressor(threshold_db=-24, ratio=1.8, attack_ms=40, release_ms=400),
                        Limiter(threshold_db=-2.0)])
    out = chain(mix.T.astype(np.float32), SR).T
    a, b = int(loop_len * SR), int(2 * loop_len * SR)
    return out[a:b]


def hiss(n, level_db, seed=5):
    rng = np.random.default_rng(seed)
    w = rng.standard_normal((n, 2)).astype(np.float32)
    w = Pedalboard([LowpassFilter(3500), HighpassFilter(300)])(w.T, SR).T
    return w * 10 ** (level_db / 20)


def normalize(x, rms_db):
    r = np.sqrt((x.mean(1) ** 2).mean())
    y = x * (10 ** (rms_db / 20) / max(r, 1e-9))
    pk = np.abs(y).max()
    return y * (0.89 / pk) if pk > 0.89 else y


TRACKS = {
    # name: (parts, rms dB, dark, speed, seed)   -- in game -32 dB is "barely there", the old ambience was -29
    "menu_theme": (("drone", "pad", "piano", "box", "glass", "choir"), -24.0, False, 1.0, 7),
    "ambient_shallow": (("drone", "pad", "piano", "box", "glass", "choir"), -32.0, False, 1.0, 11),
    "ambient_deep": (("drone", "pad", "piano", "glass", "choir"), -31.0, True, 0.84, 23),
}


def write_ogg(path, x):
    """libsndfile's Vorbis encoder crashes on one huge write: feed it in blocks"""
    with sf.SoundFile(path, "w", SR, x.shape[1], format="OGG", subtype="VORBIS") as f:
        for i in range(0, len(x), 4096):
            f.write(x[i:i + 4096])


def build(name, sf2, preview=None):
    parts, rms_db, dark, speed, seed = TRACKS[name]
    loop_len = len(CHORDS) * CH_BARS * BAR
    bus = render(arrangement(parts, seed), sf2, loop_len)
    out = master(bus, loop_len, dark)
    if speed != 1.0:   # slowed tape: periodic resample keeps the loop seamless
        n2 = int(round(len(out) / speed))
        src = np.arange(n2) * (len(out) / n2)
        i = src.astype(np.int64); fr = (src - i)[:, None]
        out = out[i % len(out)] * (1 - fr) + out[(i + 1) % len(out)] * fr
    out = out + hiss(len(out), -64.0)
    out = normalize(out.astype(np.float32), rms_db)
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".ogg")
    if preview:
        sf.write(os.path.join(preview, name + ".wav"), out, SR)
        sf.write(os.path.join(preview, name + ".mp3"), out, SR, format="MP3")
    write_ogg(path, out)
    print("MUSIC %s %.1fs rms %.1f dB peak %.2f -> %s" % (name, len(out) / SR, 20 * np.log10(np.sqrt((out.mean(1) ** 2).mean())),
                                                          np.abs(out).max(), path))


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--sf2", default="C:/Users/Danial/tools/music/sf2/GeneralUser-GS.sf2")
    ap.add_argument("--only", nargs="*")
    ap.add_argument("--preview")
    a = ap.parse_args()
    bank = SF2(a.sf2)
    for nm in (a.only or TRACKS):
        build(nm, bank, a.preview)

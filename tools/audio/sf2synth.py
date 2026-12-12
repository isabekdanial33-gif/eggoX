"""
sf2synth.py -- a small SoundFont 2 sample player (numpy), used by make_music.py.

Reads the sampled instruments of a .sf2 bank (recorded pianos, mallets, pads...) and renders notes:
key/velocity zones, root key + tuning, sample loops, the volume envelope (delay/attack/hold/decay/
sustain/release), initial attenuation, pan and the initial low-pass filter. Modulation envelopes and
LFOs are ignored -- the music adds its own tape wobble afterwards.
"""
import struct
import numpy as np
from scipy import signal

GEN = dict(startAddrsOffset=0, endAddrsOffset=1, startloopAddrsOffset=2, endloopAddrsOffset=3,
           startAddrsCoarseOffset=4, initialFilterFc=8, initialFilterQ=9, endAddrsCoarseOffset=12, pan=17,
           delayVolEnv=33, attackVolEnv=34, holdVolEnv=35, decayVolEnv=36, sustainVolEnv=37,
           releaseVolEnv=38, keynumToVolEnvHold=39, keynumToVolEnvDecay=40, instrument=41, keyRange=43,
           velRange=44, startloopAddrsCoarseOffset=45, initialAttenuation=48, endloopAddrsCoarseOffset=50,
           coarseTune=51, fineTune=52, sampleID=53, sampleModes=54, scaleTuning=56, overridingRootKey=58)
DEFAULTS = {8: 13500, 9: 0, 17: 0, 33: -12000, 34: -12000, 35: -12000, 36: -12000, 37: 0, 38: -12000,
            39: 0, 40: 0, 48: 0, 51: 0, 52: 0, 54: 0, 56: 100, 58: -1}
RANGE_GENS = (43, 44)


def _chunks(data, off, end):
    while off < end:
        cid, size = data[off:off + 4].decode("latin1"), struct.unpack_from("<I", data, off + 4)[0]
        yield cid, off + 8, size
        off += 8 + size + (size & 1)


class SF2:
    def __init__(self, path):
        data = open(path, "rb").read()
        assert data[:4] == b"RIFF" and data[8:12] == b"sfbk", "not a SoundFont 2 file"
        pd = {}
        for cid, off, size in _chunks(data, 12, len(data)):
            if cid != "LIST":
                continue
            kind = data[off:off + 4].decode("latin1")
            for sub, soff, ssize in _chunks(data, off + 4, off + size):
                if kind == "sdta" and sub == "smpl":
                    self.smpl = np.frombuffer(data[soff:soff + ssize], dtype="<i2").astype(np.float32) / 32768.0
                elif kind == "pdta":
                    pd[sub] = data[soff:soff + ssize]

        def recs(name, fmt):
            sz = struct.calcsize(fmt)
            b = pd[name]
            return [struct.unpack_from(fmt, b, i) for i in range(0, len(b), sz)]
        self.phdr = recs("phdr", "<20sHHHIII")
        self.pbag = recs("pbag", "<HH")
        self.pgen = recs("pgen", "<Hh")
        self.inst = recs("inst", "<20sH")
        self.ibag = recs("ibag", "<HH")
        self.igen = recs("igen", "<Hh")
        self.shdr = recs("shdr", "<20sIIIIIBbHH")
        self._cache = {}

    def presets(self):
        return [(h[2], h[1], h[0].split(b"\0")[0].decode("latin1")) for h in self.phdr[:-1]]

    @staticmethod
    def _gens(genlist, g0, g1):
        out = {}
        for oper, amt in genlist[g0:g1]:
            if oper in RANGE_GENS:
                lo, hi = amt & 0xFF, (amt >> 8) & 0xFF
                out[oper] = (lo, hi)
            else:
                out[oper] = amt
        return out

    def _zones(self, hdrs, bags, gens, idx, last_key):
        b0, b1 = hdrs[idx][-1] if last_key else hdrs[idx][1], None
        return b0

    def preset_zones(self, bank, program):
        """list of fully merged zones: dict(gens..., sample=shdr record)"""
        key = (bank, program)
        if key in self._cache:
            return self._cache[key]
        pi = next(i for i, h in enumerate(self.phdr[:-1]) if h[2] == bank and h[1] == program)
        zones = []
        pb0, pb1 = self.phdr[pi][3], self.phdr[pi + 1][3]
        pglobal = {}
        for b in range(pb0, pb1):
            pg = self._gens(self.pgen, self.pbag[b][0], self.pbag[b + 1][0])
            if 41 not in pg:
                if b == pb0:
                    pglobal = pg
                continue
            pz = dict(pglobal); pz.update(pg)
            ii = pz[41]
            ib0, ib1 = self.inst[ii][1], self.inst[ii + 1][1]
            iglobal = {}
            for ib in range(ib0, ib1):
                ig = self._gens(self.igen, self.ibag[ib][0], self.ibag[ib + 1][0])
                if 53 not in ig:
                    if ib == ib0:
                        iglobal = ig
                    continue
                z = dict(DEFAULTS); z.update(iglobal); z.update(ig)
                # preset-level values are relative (added), ranges intersect
                for k, v in pz.items():
                    if k in RANGE_GENS:
                        lo, hi = z.get(k, (0, 127))
                        z[k] = (max(lo, v[0]), min(hi, v[1]))
                    elif k not in (41, 53, 54, 58, 0, 1, 2, 3, 4, 12, 45, 50):
                        z[k] = z.get(k, DEFAULTS.get(k, 0)) + v
                z.setdefault(43, (0, 127)); z.setdefault(44, (0, 127))
                z["sample"] = self.shdr[z[53]]
                zones.append(z)
        self._cache[key] = zones
        return zones

    def note(self, bank, program, key, vel, dur, sr=44100, release_extra=0.0):
        """render one note -> stereo float32 [n, 2]; dur = seconds the key is held"""
        out = None
        for z in self.preset_zones(bank, program):
            if not (z[43][0] <= key <= z[43][1] and z[44][0] <= vel <= z[44][1]):
                continue
            v = self._voice(z, key, vel, dur, sr, release_extra)
            if out is None:
                out = v
            else:
                n = max(len(out), len(v))
                o = np.zeros((n, 2), np.float32); o[:len(out)] += out; o[:len(v)] += v; out = o
        return out if out is not None else np.zeros((1, 2), np.float32)

    def _voice(self, z, key, vel, dur, sr, release_extra):
        name, start, end, sl, el, srate, opitch, pcorr, link, stype = z["sample"]
        start += z.get(0, 0) + 32768 * z.get(4, 0)
        end += z.get(1, 0) + 32768 * z.get(12, 0)
        sl += z.get(2, 0) + 32768 * z.get(45, 0)
        el += z.get(3, 0) + 32768 * z.get(50, 0)
        root = z[58] if z[58] >= 0 else opitch
        semis = (key - root) * z[56] / 100.0 + z[51] + (z[52] + pcorr) / 100.0
        ratio = 2 ** (semis / 12) * srate / sr
        tc = lambda g: 2 ** (z[g] / 1200.0)
        delay, att, hold = tc(33), tc(34), tc(35) * 2 ** (z[39] * (60 - key) / 1200.0)
        dec = tc(36) * 2 ** (z[40] * (60 - key) / 1200.0)
        sus_db = -min(max(z[37], 0), 1440) / 10.0
        rel = tc(38) + release_extra
        mode = z[54] & 3
        n_on = int(dur * sr)
        n = n_on + int(min(rel, 8.0) * 3.0 * sr)       # release to ~ -90 dB
        if mode == 0:
            n = min(n, int((end - start) / ratio))
        t = np.arange(n, dtype=np.float64)
        pos = t * ratio
        if mode in (1, 3) and el > sl + 4:
            L0, L1 = sl - start, el - start
            over = pos >= L0
            pos = np.where(over, L0 + np.mod(pos - L0, L1 - L0), pos)
            if mode == 3:   # play on to the end after release
                rel_pos = (n_on * ratio)
                pass
        seg = self.smpl[start:end]
        pos = np.clip(pos, 0, len(seg) - 2)
        i = pos.astype(np.int64); fr = (pos - i).astype(np.float32)
        y = seg[i] * (1 - fr) + seg[i + 1] * fr
        # volume envelope (dB domain for decay/release, linear attack)
        ts = t / sr
        env = np.zeros(n, np.float32)
        a0, a1, a2 = delay, delay + att, delay + att + hold
        env_db = np.where(ts < a2, 0.0, np.maximum(sus_db, -96.0 * (ts - a2) / max(dec, 1e-3)))
        env = 10 ** (env_db / 20.0)
        env = np.where(ts < a0, 0.0, np.where(ts < a1, (ts - a0) / max(att, 1e-4), env))
        if n > n_on:
            lvl = env[min(n_on, n - 1)] if n_on < n else env[-1]
            r = np.arange(n - n_on) / sr
            env[n_on:] = lvl * 10 ** (-96.0 * r / max(rel, 1e-3) / 20.0)
        y = y * env
        # attenuation (0.4 cB scaling, as FluidSynth) and velocity (concave)
        gain = 10 ** (-0.4 * z[48] / 200.0) * (vel / 127.0) ** 2
        y = y * gain
        fc = 8.176 * 2 ** (z[8] / 1200.0)
        if fc < 12000:
            q = 10 ** (z[9] / 200.0) if z[9] > 0 else 0.707
            b, a = signal.iirfilter(2, min(fc, sr * 0.45) / (sr / 2), btype="low", ftype="butter")
            y = signal.lfilter(b, a, y)
        pan = np.clip(z[17] / 500.0, -1, 1)
        l, r = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        return np.stack([y * l, y * r], 1).astype(np.float32)

"""Makes Mead Hall's sound effects from scratch (no recordings, nothing copied).

Run: python3 tools/make_sfx.py  -> assets/sfx/*.wav (22 kHz mono 16-bit)
"""
import os
import wave
import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'assets', 'sfx')
rng = np.random.default_rng(7)


def t(sec):
    return np.arange(int(SR * sec)) / SR


def env(n, attack=0.005, release=None, curve=4.0):
    x = np.arange(n) / SR
    a = np.clip(x / max(attack, 1e-4), 0, 1)
    dur = n / SR
    d = np.exp(-curve * x / dur) if release is None else np.clip(1 - (x - (dur - release)) / release, 0, 1)
    return a * d


def lowpass(sig, cutoff):
    # one-pole low-pass, cutoff may be an array (sweeps)
    cutoff = np.broadcast_to(cutoff, sig.shape)
    out = np.zeros_like(sig)
    y = 0.0
    k = 1 - np.exp(-2 * np.pi * cutoff / SR)
    for i in range(len(sig)):
        y += k[i] * (sig[i] - y)
        out[i] = y
    return out


def highpass(sig, cutoff):
    return sig - lowpass(sig, cutoff)


def noise(sec):
    return rng.uniform(-1, 1, int(SR * sec))


def pad(sig, sec):
    n = int(SR * sec)
    return np.concatenate([sig, np.zeros(max(0, n - len(sig)))])[:max(n, len(sig))]


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def save(name, sig, gain=0.9):
    sig = sig / (np.max(np.abs(sig)) + 1e-9) * gain
    fade = int(SR * 0.01)
    sig[-fade:] *= np.linspace(1, 0, fade)
    data = (sig * 32767).astype('<i2')
    with wave.open(os.path.join(OUT, name + '.wav'), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def whoosh(sec, lo, hi, shape=2.0):
    n = int(SR * sec)
    x = np.linspace(0, 1, n)
    cut = lo + (hi - lo) * np.sin(np.pi * x) ** shape
    s = lowpass(noise(sec), cut)
    return highpass(s, 300) * np.sin(np.pi * x) ** 1.5


def thump(sec, f0, f1, curve=9):
    x = t(sec)
    f = f1 + (f0 - f1) * np.exp(-x * 25)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * env(len(x), 0.002, curve=curve)


def slash():
    a = whoosh(0.16, 800, 7000, 1.2)
    b = highpass(noise(0.12), 2500) * env(int(SR * 0.12), 0.001, curve=10)
    return mix(a, np.concatenate([np.zeros(int(SR * 0.10)), b]) * 0.8)


def claws():
    out = np.zeros(int(SR * 0.6))
    for i, d in enumerate([0.0, 0.09, 0.18]):
        s = slash() * (0.9 - i * 0.1)
        st = int(SR * d)
        out[st:st + len(s)] += s[:len(out) - st]
    return out


def hit():
    return mix(thump(0.35, 160, 55), highpass(noise(0.08), 900) * env(int(SR * 0.08), 0.001, curve=12) * 0.7)


def crit():
    ring_t = t(0.9)
    ring = (np.sin(2 * np.pi * 1320 * ring_t) + 0.6 * np.sin(2 * np.pi * 1975 * ring_t)) * env(len(ring_t), 0.002, curve=5) * 0.25
    return mix(claws(), np.concatenate([np.zeros(int(SR * 0.15)), thump(0.5, 200, 45, 6) * 1.3]), np.concatenate([np.zeros(int(SR * 0.15)), ring]))


def heal():
    notes = [523.25, 659.25, 783.99, 1046.5, 1318.5]
    out = np.zeros(int(SR * 1.6))
    for i, f in enumerate(notes):
        x = t(1.1)
        tone = (np.sin(2 * np.pi * f * x) + 0.3 * np.sin(2 * np.pi * 2 * f * x) + 0.15 * np.sin(2 * np.pi * 3.01 * f * x))
        tone *= env(len(x), 0.02, curve=3.5) * (1 + 0.15 * np.sin(2 * np.pi * 6 * x))
        st = int(SR * 0.09 * i)
        out[st:st + len(x)] += tone[:len(out) - st]
    shimmer = highpass(noise(1.5), 6000) * np.linspace(0, 1, int(SR * 1.5)) ** 0.5 * env(int(SR * 1.5), 0.3, curve=3) * 0.15
    return mix(out, shimmer)


def miss():
    return whoosh(0.32, 400, 3000, 2.5) * 0.6


def down():
    beat = thump(0.25, 90, 40, 8)
    out = np.zeros(int(SR * 1.6))
    for st in (0.0, 0.22, 0.8, 1.02):
        i = int(SR * st)
        out[i:i + len(beat)] += beat[:len(out) - i] * (1.0 if st in (0.0, 0.8) else 0.7)
    x = t(1.6)
    drone = np.sin(2 * np.pi * 55 * x) * 0.12 * env(len(x), 0.3, curve=2)
    return mix(out, drone)


def fire():
    sec = 1.0
    roar = lowpass(noise(sec), 900) * env(int(SR * sec), 0.05, curve=3)
    crackle = np.zeros(int(SR * sec))
    for _ in range(60):
        i = rng.integers(0, len(crackle) - 300)
        crackle[i:i + 120] += rng.uniform(-1, 1, 120) * np.exp(-np.arange(120) / 20) * rng.uniform(0.3, 1)
    return mix(roar * 1.2, crackle * 0.5, thump(0.4, 120, 50) * 0.6)


def cold():
    x = t(1.0)
    glass = sum(np.sin(2 * np.pi * f * x) * env(len(x), 0.002, curve=c) for f, c in ((2093, 4), (2637, 5), (3136, 6), (4186, 8)))
    hiss = highpass(noise(1.0), 4000) * env(len(x), 0.01, curve=5) * 0.5
    return mix(glass * 0.4, hiss)


def lightning():
    crack = highpass(noise(0.15), 1500) * env(int(SR * 0.15), 0.0005, curve=14)
    x = t(0.7)
    buzz = np.sign(np.sin(2 * np.pi * 110 * x + 3 * np.sin(2 * np.pi * 7 * x))) * env(len(x), 0.01, curve=5) * 0.25
    rumble = lowpass(noise(1.0), 200) * env(int(SR * 1.0), 0.05, curve=3) * 2.5
    return mix(crack * 1.5, buzz, rumble)


def magic():
    x = t(0.9)
    f = 300 + 1500 * x / 0.9
    sweep = np.sin(2 * np.pi * np.cumsum(f) / SR) * env(len(x), 0.05, curve=3)
    sparkle = highpass(noise(0.9), 5000) * env(len(x), 0.2, curve=3) * 0.3
    return mix(sweep * 0.6, sparkle)


def necrotic():
    x = t(1.1)
    low = np.sin(2 * np.pi * 70 * x) * np.sin(2 * np.pi * 73 * x) * env(len(x), 0.1, curve=2)
    breath = lowpass(noise(1.1), 600) * env(len(x), 0.2, curve=3)
    return mix(low, breath * 0.8)


def dice():
    out = np.zeros(int(SR * 0.6))
    for st in (0.0, 0.11, 0.19, 0.26, 0.31):
        i = int(SR * st)
        c = highpass(noise(0.03), 1800) * env(int(SR * 0.03), 0.0005, curve=10)
        out[i:i + len(c)] += c * rng.uniform(0.5, 1)
    return out


def land():
    return mix(thump(0.45, 140, 40, 7) * 1.2, lowpass(noise(0.12), 2500) * env(int(SR * 0.12), 0.001, curve=9) * 0.6)


def throw():
    out = whoosh(0.35, 500, 2500, 1.8) * 0.5
    clacks = np.zeros(int(SR * 0.9))
    for st in (0.25, 0.37, 0.46, 0.53, 0.6, 0.66, 0.71, 0.75):
        i = int(SR * st)
        c = highpass(noise(0.025), 1500) * env(int(SR * 0.025), 0.0005, curve=10)
        clacks[i:i + len(c)] += c * rng.uniform(0.4, 0.9) * (1.1 - st)
    return mix(out, clacks)


def nat20():
    # a bright brass-like major chord that swells, with sparkle
    x = t(1.8)
    out = np.zeros(len(x))
    for f, d in ((523.25, 0.0), (659.25, 0.06), (783.99, 0.12), (1046.5, 0.18)):
        st = int(SR * d)
        xx = x[:len(x) - st]
        tone = sum(np.sin(2 * np.pi * f * h * xx) / h ** 1.2 for h in range(1, 7))
        tone *= np.clip(xx / 0.05, 0, 1) * np.exp(-xx * 1.4) * (1 + 0.08 * np.sin(2 * np.pi * 5 * xx))
        out[st:] += tone
    sparkle = highpass(noise(1.8), 5000) * env(len(x), 0.1, curve=2.5) * 0.25
    return mix(out, sparkle, thump(0.5, 180, 50) * 0.8)


def nat1():
    # a sad trombone-ish fall: two short notes and a long sliding one
    out = np.zeros(int(SR * 1.8))
    def note(f0, f1, dur):
        xx = t(dur)
        f = np.linspace(f0, f1, len(xx))
        ph = 2 * np.pi * np.cumsum(f) / SR
        tone = sum(np.sin(h * ph) / h for h in range(1, 6)) * (1 + 0.2 * np.sin(2 * np.pi * 5.5 * xx))
        return tone * np.clip(xx / 0.03, 0, 1) * np.clip((dur - xx) / 0.08, 0, 1)
    for st, f0, f1, d in ((0.0, 311, 311, 0.25), (0.3, 294, 294, 0.25), (0.6, 277, 196, 1.0)):
        n = note(f0, f1, d)
        i = int(SR * st)
        out[i:i + len(n)] += n[:len(out) - i]
    return lowpass(out, 2500)


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    for name, fn in [('claws', claws), ('hit', hit), ('crit', crit), ('heal', heal), ('miss', miss), ('down', down),
                     ('fire', fire), ('cold', cold), ('lightning', lightning), ('magic', magic),
                     ('necrotic', necrotic), ('dice', dice), ('land', land), ('throw', throw),
                     ('nat20', nat20), ('nat1', nat1)]:
        save(name, fn())
        print(name)

"""Synthesises the effects in assets/audio/fx that have no recording
(tools/build_recordings.py makes the others).
Run: python tools/build_sounds.py   (needs numpy, scipy, soundfile). Deterministic.
"""
from pathlib import Path
import numpy as np
import soundfile as sf
from scipy.signal import butter, fftconvolve, sosfilt, sosfiltfilt

from build_recordings import CUTS

SR = 32000
OUT = Path('assets/audio/fx')
rng = np.random.default_rng(1907)
RECORDED = set(CUTS)


def t(sec): return np.arange(int(sec * SR)) / SR
def noise(n): return rng.standard_normal(n)
def band(x, lo, hi, order=2): return sosfilt(butter(order, [lo, min(hi, SR * .48)], 'band', fs=SR, output='sos'), x)
def low(x, f, order=2): return sosfilt(butter(order, f, 'low', fs=SR, output='sos'), x)
def high(x, f, order=2): return sosfilt(butter(order, f, 'high', fs=SR, output='sos'), x)


def add(dst, src, at, gain=1.0):
    i = int(at * SR)
    n = min(len(src), len(dst) - i)
    if n > 0: dst[i:i + n] += src[:n] * gain
    return dst


def modal(sec, partials, attack=0.0005):
    """Struck object: [frequency, decay seconds, gain]."""
    x = t(sec)
    y = sum(g * np.sin(2 * np.pi * f * x + rng.random() * 6) * np.exp(-x / d) for f, d, g in partials)
    return y * np.minimum(1, x / attack)


def click(sec, lo, hi, decay): return band(noise(int(sec * SR)), lo, hi) * np.exp(-t(sec) / decay)


def room(x, sec=0.9, wet=0.25, tail=0.6, dark=3500):
    ir = low(noise(int(sec * SR)), dark) * np.exp(-t(sec) / (sec / 5))
    ir /= np.sqrt((ir ** 2).sum())
    padded = np.concatenate([x, np.zeros(int(tail * SR))])
    return padded + wet * fftconvolve(padded, ir)[:len(padded)]


def wander(n, speed, lo, hi):
    pts = max(4, int(n / SR * speed) + 3)
    return np.interp(np.linspace(0, pts - 1, n), np.arange(pts), rng.uniform(lo, hi, pts))


def save(name, x, peak=0.89, drive=1.0):
    if name in RECORDED:  # tools/build_recordings.py has a real one
        return
    x = x - x.mean()
    x = x / (np.abs(x).max() + 1e-9)
    if drive > 1: x = np.tanh(x * drive) / np.tanh(drive)
    fade = min(len(x) // 4, int(.02 * SR))
    x[-fade:] *= np.linspace(1, 0, fade)
    sf.write(OUT / f'{name}.ogg', (x * peak).astype(np.float32), SR, format='OGG', subtype='VORBIS')


def creak(sec, f0, f1, body):
    """Stick-slip hinge: irregular pulses ringing the wood."""
    n = int(sec * SR)
    rate = np.linspace(f0, f1, n) * wander(n, 9, .75, 1.3)
    phase = np.cumsum(rate) / SR
    pulses = np.zeros(n)
    hits = np.flatnonzero(np.diff(np.floor(phase)) > 0)
    pulses[hits] = rng.uniform(.5, 1, len(hits))
    ir = modal(.09, body)
    y = fftconvolve(pulses, ir)[:n] * wander(n, 6, .35, 1)
    return y * np.sin(np.pi * np.linspace(0.02, 1, n)) ** .5


WOOD = [(410, .018, 1), (905, .014, .8), (1620, .01, .55), (2550, .007, .3)]
IRON = [(780, .05, 1), (1510, .045, .8), (2380, .035, .7), (3720, .025, .45)]


def thump(sec, f, drop, decay):
    x = t(sec)
    return np.sin(2 * np.pi * (f * x - drop * x * x)) * np.exp(-x / decay)


def doors():
    y = np.zeros(int(1.9 * SR))
    add(y, click(.04, 900, 5000, .005), 0, .9); add(y, modal(.12, [(1300, .02, .7), (2100, .015, .5)]), .035, .6)
    add(y, creak(1.6, 34, 88, WOOD), .12, 1)
    save('door_open', room(y, .7, .18))
    y = np.zeros(int(1.0 * SR))
    add(y, creak(.55, 90, 45, WOOD), 0, .55)
    add(y, thump(.35, 105, 60, .07), .55, 1.1); add(y, click(.06, 200, 2600, .015), .55, .7); add(y, click(.03, 1200, 6000, .004), .62, .6)
    save('door_close', room(y, .7, .2))
    # the slam: air pressure, wood, frame, latch rattle and a long dark room
    y = np.zeros(int(1.5 * SR))
    add(y, low(noise(int(.09 * SR)), 700) * np.linspace(0, 1, int(.09 * SR)) ** 2, 0, .5)
    hit = .09
    add(y, thump(.8, 62, 22, .2), hit, 2.6)
    add(y, thump(.4, 118, 70, .09), hit, 1.7)
    add(y, click(.25, 90, 3200, .035), hit, 2.6)
    add(y, modal(.6, [(142, .14, 1), (233, .1, .9), (371, .08, .7), (598, .05, .6), (910, .035, .4)]), hit, 1.5)
    for k, at in enumerate([.17, .235, .285, .32, .35]):
        add(y, modal(.12, [(1250 + k * 90, .02, 1), (2300, .015, .6), (3400, .01, .4)]), hit + at, .55 * .75 ** k)
    save('door_slam', room(y, 2.2, .55, 1.4, 1900), .97, 2.6)
    y = np.zeros(int(1.9 * SR))
    add(y, creak(1.5, 60, 140, IRON), .1, .8); add(y, modal(.9, [(312, .3, 1), (705, .24, .8), (1190, .2, .6), (2150, .12, .4)]), 1.5, .7)
    add(y, click(.05, 800, 5000, .008), 0, .7)
    save('gate_open', room(y, 1.0, .25))
    y = np.zeros(int(1.4 * SR))
    add(y, thump(.5, 74, 30, .12), 0, 1.8); add(y, click(.15, 150, 5000, .02), 0, 1.5)
    add(y, modal(1.3, [(208, .5, 1), (463, .42, .9), (791, .34, .8), (1318, .25, .6), (2240, .15, .4), (3110, .1, .3)]), 0, 1.3)
    for k in range(6): add(y, modal(.2, [(980 + 70 * k, .04, 1), (2600, .025, .5)]), .12 + k * .055, .45 * .8 ** k)
    save('gate_slam', room(y, 2.0, .5, 1.2, 2600), .97, 2.2)
    y = np.zeros(int(1.1 * SR))
    for at in (0, .11, .2, .34): add(y, modal(.12, [(900, .025, 1), (1700, .02, .7), (2900, .012, .5)]) + click(.12, 300, 3000, .012), at, .9)
    save('door_locked', room(y[:int(.6 * SR)], .5, .15))
    y = np.zeros(int(1.3 * SR))
    add(y, click(.04, 900, 5000, .006), 0, 1); add(y, creak(.8, 40, 95, WOOD), .12, .7); add(y, thump(.3, 120, 60, .06), .95, .9)
    save('chest_open', room(y, .5, .15))


# --- things the player touches --------------------------------------------
def handling():
    save('dial', modal(.09, [(2300, .012, 1), (3600, .009, .7), (1200, .015, .5)]) + click(.09, 1000, 7000, .004), .7)
    y = np.zeros(int(.3 * SR)); add(y, band(noise(int(.2 * SR)), 500, 3500) * np.exp(-((t(.2) - .05) / .04) ** 2), 0, .8); add(y, modal(.1, [(1900, .02, 1), (3300, .015, .6)]), .09, .5)
    save('pickup', y, .7)
    n = int(.5 * SR)
    save('paper', band(noise(n), 1400, 9000) * np.clip(wander(n, 40, -.6, 1), 0, 1) * np.sin(np.pi * np.linspace(0, 1, n)), .6)
    save('valve', room(creak(.9, 120, 260, IRON), .8, .3))
    x = t(4.0); n = len(x)
    hum = sum(np.sin(2 * np.pi * f * x + 2 * np.sin(2 * np.pi * 7 * x)) / k for k, f in enumerate((49, 98, 147, 294), 1))
    env = np.minimum(1, x / .5) * np.minimum(1, (4.0 - x) / 1.2)
    save('pump', (hum * (.75 + .25 * np.sin(2 * np.pi * 6.5 * x)) + band(noise(n), 200, 1800) * .35 * (.6 + .4 * np.sin(2 * np.pi * 13 * x))) * env, .85)
    x = t(3.2); y = band(noise(len(x)), 180, 900) * .5 * np.sin(np.pi * x / 3.2)
    for _ in range(60):
        d = rng.uniform(.03, .09); f = rng.uniform(170, 620); b = t(d)
        add(y, np.sin(2 * np.pi * (f * b + f * 2.2 * b * b / d * .4)) * np.sin(np.pi * b / d), rng.uniform(0, 3.05), rng.uniform(.2, .9))
    save('drain', room(y, 1.4, .3), .85)
    save('metal_step', room(modal(.5, [(236, .09, 1), (418, .08, .9), (733, .07, .7), (1270, .045, .5), (2380, .025, .3)]) + click(.5, 150, 3000, .012), .9, .22, .3), .8)
    save('power_up', room(add(add(np.zeros(int(1.4 * SR)), modal(.3, [(180, .05, 1), (620, .04, .7), (1500, .02, .5)]) + click(.3, 200, 4000, .01), 0, 1.5), hum[:int(1.2 * SR)] * np.linspace(0, 1, int(1.2 * SR)) * np.exp(-t(1.2) / .6), .06, .35), .8, .2))


# --- the house ---------------------------------------------------------------
def house():
    y = np.zeros(int(.8 * SR))
    for at in (0, .34): add(y, thump(.25, 168, 120, .045) + modal(.25, [(395, .03, .6), (720, .02, .4)]) + click(.25, 200, 2600, .007) * .7, at)
    save('knock', room(y, .9, .3))
    save('thud', room(thump(.6, 74, 40, .12) * 1.6 + click(.6, 80, 1800, .03) + modal(.6, [(190, .06, .6), (340, .05, .4)]), 1.0, .3))
    save('creak', room(creak(1.5, 24, 60, WOOD), 1.0, .3))
    y = np.zeros(int(.4 * SR)); b = t(.12); add(y, np.sin(2 * np.pi * (780 * b + 5200 * b * b)) * np.exp(-b / .025), .01)
    save('drip', room(y, 1.6, .5, 1.0, 6000), .7)
    save('clank', room(modal(1.4, [(174, .4, 1), (421, .35, .9), (868, .28, .7), (1395, .2, .5), (2210, .1, .3)]) + click(1.4, 200, 4000, .01), 2.0, .45, 1.0))
    save('slap', low(click(.25, 120, 3800, .022), 3000), .8)
    # whispering: vowel-shaped breath with syllable rhythm
    n = int(2.6 * SR); src = noise(n); y = np.zeros(n)
    for lo, hi in ((420, 900), (1300, 2300), (2900, 4600)): y += band(src, lo, hi) * wander(n, 7, .1, 1)
    gate = np.clip(np.sin(2 * np.pi * np.cumsum(wander(n, 3, 2.5, 6.0)) / SR), 0, 1) ** .7
    save('whisper', room(y * gate * np.sin(np.pi * np.linspace(0, 1, n)) ** .5, 1.4, .4), .8)
    x = t(1.6); f = 210 * np.exp(-x / .55) + 24
    drop = sum(np.sign(np.sin(2 * np.pi * np.cumsum(f * m) / SR)) / m for m in (1, 2, 3)) * np.exp(-x / .7)
    y = low(drop, 1200) + 0
    add(y, modal(.4, [(150, .07, 1), (540, .05, .7)]) + click(.4, 150, 3500, .012), 0, 2.2)
    save('power_down', room(y, 1.4, .35, 1.0))
    n = int(.45 * SR); x = t(.45)
    buzz = np.sign(np.sin(2 * np.pi * 100 * x)) * band(noise(n), 900, 7000) * (wander(n, 45, -1, 1) > 0)
    save('lamp_buzz', buzz * np.sin(np.pi * x / .45) ** .4, .6)
    n = int(1.8 * SR); x = t(1.8)
    gust = band(noise(n), 160, 1500) * np.exp(-((x - .5) / .34) ** 2) + low(noise(n), 240) * np.exp(-((x - .6) / .45) ** 2) * 1.6
    for at in (.38, .47, .53, .6, .66): add(gust, band(noise(int(.2 * SR)), 400, 2800) * np.exp(-((t(.2) - .03) / .03) ** 2), at, 1.1)
    save('candles_out', room(gust, 1.4, .35), .9)
    y = np.zeros(int(2.4 * SR))
    for beat in (0, .85, 1.7):
        add(y, thump(.3, 56, 20, .08), beat, 1); add(y, thump(.3, 48, 20, .09), beat + .2, .75)
    save('heartbeat', y, .95, 1.5)
    # stinger: struck cluster of strings, falling sub and a torn-metal scream
    x = t(2.0); n = len(x); y = np.zeros(n)
    for base in (311, 330, 349, 370, 622, 659, 740, 1245, 1319):
        f = base * (1 + .012 * np.sin(2 * np.pi * rng.uniform(5, 8) * x + rng.random() * 6)) * (1 + .05 * np.exp(-x / .08))
        ph = np.cumsum(f) / SR
        y += (2 * (ph % 1) - 1) * rng.uniform(.6, 1) / (base / 311) ** .5
    y = band(y, 220, 6500) * np.exp(-x / .75)
    y += band(noise(n), 1800, 8500) * np.exp(-x / .16) * 5
    add(y, thump(1.4, 88, 24, .4), 0, 9)
    save('sting', room(y, 1.8, .35, .8), .98, 2.4)


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    doors(); handling(); house()
    total = 0
    for f in sorted(OUT.glob('*.ogg')):
        x, sr = sf.read(f); total += f.stat().st_size
        print(f'{f.stem:22s} {len(x) / sr:4.1f}s peak {20 * np.log10(np.abs(x).max()):5.1f} dB  rms {20 * np.log10(np.sqrt((x ** 2).mean()) + 1e-9):6.1f} dB  centroid {np.sum(np.abs(np.fft.rfft(x)) * np.fft.rfftfreq(len(x), 1 / sr)) / np.sum(np.abs(np.fft.rfft(x))):6.0f} Hz')
    print('total', round(total / 1e6, 2), 'MB')

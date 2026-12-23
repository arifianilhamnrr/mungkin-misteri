"""Cut and level the real recordings used for doors, lighter, voices and handling.

Every source is CC0 (public domain) from freesound.org and is listed with its
author in assets/audio/fx-sources.json. Run after tools/build_sounds.py, which
only makes the few effects that have no recording here:

    python tools/build_recordings.py --cache /path/for/downloads
"""
import argparse
import json
import urllib.request
from math import gcd
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import butter, resample_poly, sosfiltfilt

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/audio/fx'
SOURCES = ROOT / 'assets/audio/fx-sources.json'
SR = 44100

# name: (freesound id, start, end, options). Options: hp/lp filter in Hz,
# peak (dB) for impacts, loud (dB) for sustained sounds, fade in/out seconds.
CUTS = {
    'lid_open': (668365, .47, .80, dict(hp=300, peak=-3)),
    'lid_open_2': (124595, .07, .30, dict(hp=300, peak=-3)),
    'lid_close': (668365, 2.83, 3.12, dict(hp=200, peak=-3)),
    'lid_close_2': (124595, 1.78, 2.02, dict(hp=200, peak=-3)),
    'flint': (668365, 1.71, 1.98, dict(hp=300, peak=-3)),
    'flint_2': (124595, .90, 1.16, dict(hp=300, peak=-3)),
    'flame_on': (398448, 0, .75, dict(hp=250, lp=5000, peak=-6, fin=.12, fout=.45)),
    'flame_out': (368615, .15, .95, dict(hp=300, lp=4500, peak=-6, fin=.08, fout=.4)),
    'candles_out': (368615, 0, 1.45, dict(hp=120, peak=-3, fin=.05, fout=.4)),
    'door_open': (368094, .03, 1.45, dict(hp=90, peak=-3, fout=.35)),
    'door_open_2': (398749, .12, 1.5, dict(hp=90, peak=-3, fout=.35)),
    'door_close': (368094, 2.95, 4.05, dict(hp=70, peak=-3, fout=.3)),
    'door_close_2': (125958, 1.35, 2.65, dict(hp=70, peak=-3, fout=.3)),
    'door_slam': (462664, 1.40, 2.75, dict(hp=35, peak=-1.5, fout=.6)),
    'door_slam_2': (571797, .99, 1.75, dict(hp=35, peak=-1.5, fout=.35)),
    'door_locked': (391723, .02, .80, dict(hp=70, peak=-3)),
    'gate_open': (399456, 2.65, 4.80, dict(hp=80, loud=-19)),
    'gate_slam': (814977, 1.98, 3.25, dict(hp=40, peak=-1.5, fout=.5)),
    'creak': (646696, .08, .75, dict(hp=80, loud=-20)),
    'creak_2': (802594, 0, .85, dict(hp=80, loud=-20)),
    'creak_3': (502511, 0, .95, dict(hp=80, loud=-20)),
    'knock': (867000, 0, 2.2, dict(hp=50, peak=-3, fout=.5)),
    'whisper': (234044, .4, 4.0, dict(hp=150, loud=-20, fin=.1, fout=.4)),
    'thud': (369138, .03, .60, dict(hp=40, lp=1800, peak=-3, fout=.3)),
    'clank': (244983, 0, .95, dict(hp=60, peak=-3, fout=.4)),
    'clank_2': (682736, .24, 1.8, dict(hp=80, peak=-3, fout=.5)),
    'paper': (442857, .02, .60, dict(hp=150, peak=-4)),
    'paper_2': (144110, .45, 1.35, dict(hp=150, peak=-4)),
    'slap': (389990, .50, .95, dict(hp=80, peak=-3)),
    'heartbeat': (877805, 0, 1.75, dict(hp=30, peak=-3)),
    'chest_open': (573654, .15, 1.55, dict(hp=70, peak=-3)),
    'dial': (278205, .01, .16, dict(hp=150, peak=-4)),
    'valve': (861827, .08, 1.55, dict(hp=80, peak=-3)),
    'metal_step': (406556, 0, .40, dict(hp=80, peak=-3)),
    'power_down': (886835, 0, 2.5, dict(hp=40, loud=-19)),
    # voices: near (two takes) and the cry when it breaks into a sprint
    'voice_ghost': (353147, .45, 1.9, dict(hp=70, loud=-18, fin=.05, fout=.4)),
    'voice_ghost_2': (634201, .15, 2.5, dict(hp=60, loud=-18, fin=.05, fout=.6)),
    'cry_ghost': (546507, 0, 2.4, dict(hp=70, loud=-14, fout=.4)),
    'voice_zombie': (426628, .2, 3.9, dict(hp=70, loud=-18, fin=.1, fout=.5)),
    'voice_zombie_2': (196723, .1, 3.5, dict(hp=70, loud=-18, fin=.1, fout=.4)),
    'cry_zombie': (204820, .05, 3.4, dict(hp=70, loud=-14, fout=.4)),
    'voice_resident_body': (481863, 0, 3.15, dict(hp=60, loud=-19, fin=.1, fout=.5)),
    'voice_resident_body_2': (535762, 0, 3.0, dict(hp=60, loud=-19, fin=.1, fout=.6)),
    'voice_creeping_flesh': (533538, 0, 1.95, dict(hp=90, loud=-19, fin=.15, fout=.5)),
    'voice_creeping_flesh_2': (445995, 0, 1.4, dict(hp=90, loud=-19, fin=.05, fout=.3)),
    'cry_creeping_flesh': (556273, .15, 2.6, dict(hp=70, loud=-14, fout=.6)),
    'voice_flyboy': (221800, 0, 2.75, dict(hp=60, loud=-18, fin=.1, fout=.5)),
    'voice_flyboy_2': (479049, .2, 4.4, dict(hp=60, loud=-18, fin=.2, fout=.9)),
    'cry_flyboy': (546508, .25, 2.2, dict(hp=70, loud=-14, fout=.5)),
    'voice_doll_head': (350763, .3, 3.8, dict(hp=120, loud=-19, fin=.1, fout=.4)),
    'voice_doll_head_2': (203230, .18, 1.45, dict(hp=150, loud=-20, fout=.5)),
}
# Parts of the fainting sound: gasp, ears ringing, heart slowing down.
FAINT = {'gasp': 341908, 'ringing': 456698, 'heart': 877805}


def ids():
    return sorted({cut[0] for cut in CUTS.values()} | set(FAINT.values()))


def load(cache, number):
    x, rate = sf.read(cache / f'{number}.ogg', always_2d=True)
    x = x.mean(1)
    if rate != SR:
        g = gcd(rate, SR)
        x = resample_poly(x, SR // g, rate // g)
    return x


def cut(x, start, end, hp=0, lp=0, peak=None, loud=None, fin=.003, fout=.05):
    if hp:
        x = sosfiltfilt(butter(2, hp, 'high', fs=SR, output='sos'), x)
    if lp:
        x = sosfiltfilt(butter(2, lp, 'low', fs=SR, output='sos'), x)
    x = x[int(start * SR):int(end * SR)].copy()
    a, b = max(int(fin * SR), 1), max(int(fout * SR), 1)
    x[:a] *= np.sin(np.linspace(0, np.pi / 2, a)) ** 2
    x[-b:] *= np.cos(np.linspace(0, np.pi / 2, b)) ** 2
    if loud is not None:
        # level by the louder half of 50 ms frames, so pauses do not count
        n = SR // 20
        frames = np.sort(np.sqrt((x[:len(x) // n * n].reshape(-1, n) ** 2).mean(1)))
        x *= 10 ** (loud / 20) / np.sqrt((frames[len(frames) // 2:] ** 2).mean())
        # rounded, never clipped, peaks
        over = np.abs(x) > .6
        x[over] = np.sign(x[over]) * (.6 + .3 * np.tanh((np.abs(x[over]) - .6) / .3))
    if peak is not None:
        # match the loudest 10 ms, not the tallest sample: two takes of a click
        # with the same peak can differ by 9 dB to the ear
        n = SR // 100
        frames = np.sqrt((x[:len(x) // n * n].reshape(-1, n) ** 2).mean(1))
        x *= 10 ** ((peak - 9) / 20) / frames.max()
        top = 10 ** (peak / 20)
        over = np.abs(x) > top * .6
        x[over] = np.sign(x[over]) * top * (.6 + .4 * np.tanh((np.abs(x[over]) / top - .6) / .4))
    return x


def faint(cache):
    out = np.zeros(int(5.2 * SR))

    def add(part, at, gain):
        i = int(at * SR)
        part = part[:len(out) - i]
        out[i:i + len(part)] += part * gain
    add(cut(load(cache, FAINT['gasp']), .34, .75, hp=120, peak=-3, fout=.15), 0, .55)
    ring = cut(load(cache, FAINT['ringing']), .1, 5.0, hp=300, lp=5000, peak=-3, fin=.9, fout=3.2)
    add(ring, .25, .16)
    beat = cut(load(cache, FAINT['heart']), 0, .62, hp=30, peak=-3, fout=.1)
    for at, gain in [(.7, .95), (1.55, .85), (2.55, .65), (3.75, .4)]:
        add(beat, at, gain)
    return out * 10 ** (-3 / 20) / np.abs(out).max()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--cache', type=Path, required=True)
    cache = parser.parse_args().cache
    cache.mkdir(parents=True, exist_ok=True)
    sources = {s['id']: s for s in json.loads(SOURCES.read_text(encoding='utf-8'))}
    for number in ids():
        path = cache / f'{number}.ogg'
        if not path.exists():
            request = urllib.request.Request(sources[number]['preview'], headers={'User-Agent': 'Mozilla/5.0'})
            path.write_bytes(urllib.request.urlopen(request, timeout=30).read())
    clips = {name: cut(load(cache, c[0]), c[1], c[2], **c[3]) for name, c in CUTS.items()}
    clips['faint'] = faint(cache)
    for name, x in clips.items():
        sf.write(OUT / f'{name}.ogg', x, SR, format='OGG', subtype='VORBIS')
        print(f'{name:24s} {len(x) / SR:4.2f}s peak {20 * np.log10(np.abs(x).max()):5.1f} dB')


if __name__ == '__main__':
    main()

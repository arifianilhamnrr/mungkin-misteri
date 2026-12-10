"""Cut user-provided recordings into one-shot game cues using installed FFmpeg.
Original MP3s remain local and are never modified. No network access required.
"""
from pathlib import Path
import hashlib
import json
import math
import shutil
import struct
import wave
import array
import subprocess

ROOT = Path(__file__).resolve().parents[1]
AUDIO = ROOT / 'assets/audio'
ORIGINALS = AUDIO / 'originals'
OUT = AUDIO / 'sfx'
SOURCES = {
    'footsteps': 'soundreality-footsteps-walking-boots-parquet-1-420135.mp3',
    'lighter': 'soundreality-lighter-2-410607.mp3',
    'scream': 'jusatti890-scream-horror-sfx-490909.mp3',
}
# Alternating footfalls from the original performance, with only one impact per cut.
CUTS = [
    ('step_left_0', 'footsteps', .23, .66),
    ('step_right_0', 'footsteps', .97, 1.40),
    ('step_left_1', 'footsteps', 3.27, 3.70),
    ('step_right_1', 'footsteps', 3.99, 4.42),
    ('step_left_2', 'footsteps', 6.15, 6.58),
    ('step_right_2', 'footsteps', 6.85, 7.28),
    ('lighter_click', 'lighter', .10, .25),
    ('ghost_0', 'scream', .48, 3.70),
    ('ghost_1', 'scream', 4.20, 7.65),
    ('ghost_2', 'scream', 9.10, 14.80),
]


def run(*args):
    return subprocess.check_output(args)


def main():
    ORIGINALS.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    sources = []
    for role, name in SOURCES.items():
        path = ORIGINALS / name
        if not path.exists():
            download = Path.home() / 'Downloads' / name
            if not download.exists():
                raise FileNotFoundError(f'Place the user recording at {path}')
            shutil.move(str(download), path)
        sources.append({'role': role, 'original_filename': name,
                        'sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
                        'origin': 'User-provided local recording; creator name retained in filename',
                        'redistribution': 'Originals and derived audio excluded from public Git repository'})
    cuts = []
    for name, role, start, end in CUTS:
        path = ORIGINALS / SOURCES[role]
        duration = end - start
        # Measure each isolated cut; equalize peaks without flattening its envelope.
        raw = run('ffmpeg', '-v', 'error', '-ss', str(start), '-i', str(path),
                  '-t', str(duration), '-f', 's16le', '-ac', '1', '-ar', '44100', '-')
        samples = struct.unpack(f'<{len(raw)//2}h', raw)
        peak = max(abs(v) for v in samples) / 32768
        gain = min(10, -5 - 20 * math.log10(max(peak, 1e-6)))
        fade_out = .28 if role == 'scream' else .035
        gain_factor = 10 ** (gain / 20)
        fade_in_samples = round(.005 * 44100)
        fade_out_samples = round(fade_out * 44100)
        count = len(samples)
        processed = array.array('h', (
            round(max(-32768, min(32767, value * gain_factor *
                min(1.0, i / fade_in_samples, (count - 1 - i) / fade_out_samples))))
            for i, value in enumerate(samples)))
        with wave.open(str(OUT / f'{name}.wav'), 'wb') as output:
            output.setnchannels(1)
            output.setsampwidth(2)
            output.setframerate(44100)
            output.writeframes(processed.tobytes())
        cuts.append({'file': f'sfx/{name}.wav', 'source_role': role,
                     'start_seconds': start, 'end_seconds': end, 'gain_db': round(gain, 3)})
    (AUDIO / 'sfx-sources.json').write_text(json.dumps({'sources': sources, 'cuts': cuts}, indent=2) + '\n')
    print(f'Prepared {len(cuts)} non-looping mono WAV cues; originals preserved in {ORIGINALS}')


if __name__ == '__main__':
    main()

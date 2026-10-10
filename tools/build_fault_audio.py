#!/usr/bin/env python3
"""Original deterministic classroom cues, mono PCM; no recordings or third-party assets."""
import math
from pathlib import Path
import random
import struct
import wave

ROOT = Path(__file__).resolve().parents[1]
for kind, duration in [('battery_fault', 0.7), ('meter_fault', 0.35)]:
    rng = random.Random(37)
    samples = []
    smooth = 0.0
    for i in range(round(duration * 44100)):
        t = i / 44100
        smooth = smooth * .8 + rng.uniform(-1, 1) * .2
        if kind == 'battery_fault':
            value = smooth * math.sin(math.pi * t / duration) ** .5
        else:
            envelope = math.exp(-t * 38) + .4 * math.exp(-max(0, t - .13) * 65) * (t >= .13)
            value = (.6 * math.sin(2 * math.pi * 820 * t) + .4 * smooth) * envelope
        samples.append(max(-.8, min(.8, value * .65)))
    with wave.open(str(ROOT / 'assets/audio' / (kind + '.wav')), 'wb') as out:
        out.setparams((1, 2, 44100, 0, 'NONE', 'not compressed'))
        out.writeframes(struct.pack('<' + 'h' * len(samples), *(round(v * 32767) for v in samples)))

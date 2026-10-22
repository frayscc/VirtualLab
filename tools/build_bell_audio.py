"""Original additive-modal steel gong strike; 44.1 kHz PCM, no sampled assets."""
import math
import struct
import wave
from pathlib import Path
samples=[]
for i in range(22050):
    t=i/44100
    v=sum(a*math.sin(2*math.pi*f*t)*math.exp(-t*d) for f,a,d in [(1420,.45,9),(2870,.25,13),(4130,.18,19),(5870,.08,25)])
    v*=min(1,t*3000)
    samples.append(round(v*24000))
with wave.open(str(Path(__file__).resolve().parents[1]/'assets/audio/bell_strike.wav'),'wb') as out:
    out.setparams((1,2,44100,0,'NONE','not compressed'))
    out.writeframes(struct.pack('<'+'h'*len(samples),*samples))

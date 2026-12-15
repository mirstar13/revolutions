"""Render original mono fork-inductor pulse and ceramic seal collapse cues."""
import math
import random
import struct
import wave
from pathlib import Path

out = Path(__file__).resolve().parents[2] / "frontends/godot/salt_house"
for name, length in [("induction", 0.26), ("collapse", 0.86)]:
    rng = random.Random(211)
    low = 0.0
    data = bytearray()
    for i in range(round(22050*length)):
        t = i/22050
        low = 0.83*low + 0.17*rng.uniform(-1,1)
        if name == "induction":
            phase = 2*math.pi*(115*t + 1.8*(1-math.exp(-45*t)))
            signal = 0.5*math.sin(phase) + 0.22*math.sin(phase*2.7) + low
            env = math.exp(-17*t)
        else:
            signal = 0.36*math.sin(2*math.pi*(42*t+0.9*(1-math.exp(-15*t)))) + 1.6*low
            env = math.exp(-5*t)
        data.extend(struct.pack("<h",int(30000*max(-1,min(1,signal*env*min(1,i/60))))))
    with wave.open(str(out / (name+".wav")), "wb") as w:
        w.setparams((1,2,22050,0,"NONE",""))
        w.writeframes(data)

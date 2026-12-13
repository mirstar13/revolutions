"""Render two original nonverbal spatial feedback cues for the signal game."""
import math
from pathlib import Path
import struct
import wave

directory = Path(__file__).resolve().parents[2] / "frontends/godot/assets/foundry"
for name, notes in [("signal_sent", [329.6, 493.9]), ("shield_return", [440.0, 293.7])]:
    samples = bytearray()
    for i in range(5512):
        t = i / 22050
        total = 0.0
        for onset, hz in zip([0.0, 0.085], notes):
            u = t - onset
            if u >= 0:
                env = min(1.0, u / 0.009) * math.exp(-u * 26)
                total += env * (math.sin(math.tau * hz * u) + 0.12 * math.sin(math.tau * hz * 2 * u))
        samples.extend(struct.pack("<h", round(10200 * total)))
    with wave.open(str(directory / (name + ".wav")), "wb") as stream:
        stream.setparams((1, 2, 22050, 0, "NONE", "not compressed"))
        stream.writeframes(samples)

"""Render original material contact sounds for the Foundry test facility."""
from math import exp, sin, tau
from pathlib import Path
from random import Random
from struct import pack
import wave

RATE = 22_050
PROFILES = {
    "concrete": (110, 211, 0.095, 0.55),
    "wood": (173, 341, 0.12, 0.32),
    "metal": (524, 1237, 0.19, 0.24),
}


def main():
    directory = Path(__file__).resolve().parents[2] / "frontends/godot/assets/foundry"
    directory.mkdir(parents=True, exist_ok=True)
    for material, (low, high, duration, grit) in PROFILES.items():
        noise = Random(23)
        output = bytearray()
        for index in range(round(RATE * duration)):
            time = index / RATE
            strike = (sin(tau * low * time) * 0.46 + sin(tau * high * time) * 0.25)
            strike += noise.uniform(-grit, grit) * exp(-time / 0.021)
            envelope = min(time / 0.0015, 1.0) * exp(-5.4 * time / duration)
            output.extend(pack("<h", round(strike * envelope * 23_000)))
        with wave.open(str(directory / (material + "_contact.wav")), "wb") as file:
            file.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
            file.writeframes(output)


if __name__ == "__main__":
    main()

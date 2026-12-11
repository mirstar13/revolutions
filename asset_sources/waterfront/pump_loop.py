"""Render the original East Quay pump loop as mono PCM."""

from array import array
from math import sin, tau
from pathlib import Path
from sys import byteorder
import wave


def render() -> None:
    rate = 22_050
    samples = array("h")
    for frame in range(rate * 2):
        phase = frame * tau / rate
        pressure = 0.75 + 0.25 * sin(phase * 5.5)
        motor = 0.35 * sin(phase * 49) + 0.16 * sin(phase * 98 + 0.7)
        housing = 0.08 * sin(phase * 147) + 0.045 * sin(phase * 201 + 1.7)
        vibration = 0.026 * sin(phase * 331) + 0.018 * sin(phase * 457)
        samples.append(round((pressure * (motor + housing) + vibration) * 32_767))
    if byteorder != "little":
        samples.byteswap()
    root = Path(__file__).resolve().parents[2]
    path = root / "frontends/godot/assets/waterfront/pump_loop.wav"
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as clip:
        clip.setparams((1, 2, rate, 0, "NONE", "not compressed"))
        clip.writeframes(samples.tobytes())


if __name__ == "__main__":
    render()

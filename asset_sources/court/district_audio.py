"""Original Velin field tones and rail slide. No sampled recordings needed."""
from array import array
from math import exp, sin, tau
from pathlib import Path
from random import Random
from sys import byteorder
import wave

RATE = 22_050
OUT = Path(__file__).resolve().parents[2] / "frontends/godot/assets/district"


def render(name, seconds, synth, *, loop=True):
    # Overlap the two ends of the noise for a click-free loop.
    overlap = RATE // 4 if loop else 0
    count = round(seconds * RATE)
    rng = Random(name)
    low = mid = high = 0.0
    track = []
    for frame in range(count + overlap):
        white = rng.uniform(-1.0, 1.0)
        low += .027 * (white - low)
        mid += .21 * (white - mid)
        high += .73 * (white - high)
        track.append(synth(frame / RATE, low, mid - low, high - mid))
    for i in range(overlap):
        weight = i / overlap
        track[i] = track[count + i] * (1 - weight) + track[i] * weight
    track = track[:count]
    mean = sum(track) / count
    scale = 27500 / max(abs(v - mean) for v in track)
    data = array("h", (round((v - mean) * scale) for v in track))
    if byteorder != "little":
        data.byteswap()
    with wave.open(str(OUT / f"{name}.wav"), "wb") as file:
        file.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        file.writeframes(data.tobytes())


def air(t, low, mid, high):
    gust = .7 + .13 * sin(tau * .25 * t) + .11 * sin(tau * .375 * t)
    return gust * (2 * low + .18 * mid + .01 * high)


def kitchen(t, low, mid, high):
    # A clock's alternating escapement over the hiss of a stove.
    beat = t % 1
    tick = sin(tau * (822 if t % 2 < 1 else 698) * beat)
    return .44 * low + .24 * mid + .12 * high + (tick + high) * exp(-95 * beat)


def fan(t, low, mid, high):
    phase = tau * 71 * t + .7 * sin(tau * t / 4)
    blades = .65 + .22 * sin(phase / 4) + .09 * sin(tau * t / 2)
    return .17 * sin(phase) + .07 * sin(2 * phase) + blades * (low + .65 * mid + .16 * high)


def rollers(t, low, mid, high):
    phase = tau * 57 * t
    drive = .28 * sin(phase) + .13 * sin(phase * 2) + .06 * sin(phase * 7)
    bearing = exp(-40 * (t % .625)) * (sin(phase * 3) + .7 * mid)
    return drive + bearing + .63 * low + .21 * mid + .05 * high


def water(t, low, mid, high):
    # Irregular swells, wash and the rising pitch of small breaking bubbles.
    swell = .7 + .29 * sin(tau * t / 2) + .22 * sin(tau * 3 * t / 10)
    wash = swell ** 3 * (.29 * mid + .13 * high) + 1.6 * low * swell
    for start, pitch in [(1.2, 184), (1.36, 383), (3.3, 244), (5.8, 460),
                         (6.14, 363), (8.57, 295), (8.64, 410)]:
        s = t - start
        if 0 < s < .32:
            wash += .23 * sin(tau * (pitch + 1000 * s) * s) * exp(-24 * s)
    return wash


def intake(t, low, mid, high):
    # A pipe's hollow throat and three loose flange resonances.
    pressure = .68 + .23 * sin(tau * t / 3)
    sound = pressure * (1.3 * low + .31 * mid + .16 * sin(tau * 82 * t))
    for start in [.69, 2.92, 3.19, 5.26]:
        s = (t - start) % 6
        sound += exp(-6 * s) * (.31 * sin(tau * 262 * s) + .12 * sin(tau * 591 * s) + .09 * sin(tau * 1079 * s))
    return sound


def slide(t, low, mid, high):
    # Match the 430 ms physics tween, then let the latch ring out.
    travel = max(0, sin(tau * min(t / .43, 1) * .5))
    sound = travel * (.65 * low + .38 * mid + .26 * high + .044 * sin(tau * 712 * t))
    for start, gain in [(0, .35), (.43, 1), (.46, .22)]:
        s = t - start
        if s >= 0:
            sound += gain * (exp(-38 * s) * (.9 * sin(tau * 155 * s) + high)
                             + exp(-11 * s) * (.24 * sin(tau * 482 * s) + .11 * sin(tau * 1371 * s)))
    return sound


if __name__ == "__main__":
    render("air", 8, air)
    render("kitchen", 6, kitchen)
    render("fan", 4, fan)
    render("rollers", 5, rollers)
    render("water", 10, water)
    render("intake", 6, intake)
    render("slide", 1.15, slide, loop=False)

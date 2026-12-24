"""Makes sounds of the game by code, so that every one of them is our own (#529).

    python3 art/sound/make.py                  # all of them, into sim/sounds
    python3 art/sound/make.py <folder> axe     # only these, somewhere else
    python3 art/sound/make.py --demo demo.wav  # one after the other, to listen to

Only Python's own library, and the same files every time. A sound that happens often has a few
versions, so that it's never the same twice. The game lays the end of a sound that goes on over its
own beginning, so nothing here has to be a loop.
"""

import math
import random
import struct
import sys
import wave
from collections.abc import Callable
from pathlib import Path

RATE = 32000
OUT = Path(__file__).resolve().parents[2] / "sim" / "sounds"
LOUDEST = 0.89

Sound = list[float]
# The pitch of a tone, how fast it dies away, and how loud it is.
Tone = tuple[float, float, float]


class Filter:
    """A state variable filter. The pitch may change with every sample, without clicks."""

    def __init__(self) -> None:
        self.low = 0.0
        self.band = 0.0

    def step(self, value: float, pitch: float, narrow: float = 1.0) -> tuple[float, float]:
        """Gives the low and the middle part. `narrow` above 1 rings."""
        speed = 2.0 * math.sin(math.pi * min(pitch, RATE / 6.5) / RATE)
        self.low += speed * self.band
        self.band += speed * (value - self.low - self.band / narrow)
        return self.low, self.band


def silence(seconds: float) -> Sound:
    return [0.0] * round(seconds * RATE)


def loud_as(sound: Sound, peak: float = LOUDEST) -> Sound:
    most = max(abs(value) for value in sound) or 1.0
    return [value * peak / most for value in sound]


def add(sound: Sound, other: Sound, at: float = 0.0, loud: float = 1.0) -> None:
    start = round(at * RATE)
    sound.extend([0.0] * max(start + len(other) - len(sound), 0))
    for i, value in enumerate(other):
        sound[start + i] += value * loud


def slow(rng: random.Random, seconds: float, every: float) -> Callable[[float], float]:
    """Something between 0 and 1 that wanders softly, with a new goal every so many seconds."""
    goals = [rng.random() for _ in range(math.ceil(seconds / every) + 2)]

    def at(time: float) -> float:
        i = int(time / every)
        share = time / every - i
        share = share * share * (3.0 - 2.0 * share)
        return goals[i] * (1.0 - share) + goals[i + 1] * share

    return at


def ends_softly(sound: Sound, seconds: float = 0.02) -> Sound:
    """Neither the first moment nor the last one is a click."""
    count = round(seconds * RATE)
    return [value * min(i / count, (len(sound) - 1 - i) / count, 1.0) for i, value in enumerate(sound)]


def wind_low(rng: random.Random) -> Sound:
    """Air over grass and roofs: low noise that swells."""
    seconds = 23.0
    swell = slow(rng, seconds, 3.1)
    deep, bright = Filter(), Filter()
    sound = []
    for i in range(round(seconds * RATE)):
        strong = swell(i / RATE)
        noise = rng.uniform(-1.0, 1.0)
        rumble = deep.step(noise, 130.0 + 110.0 * strong, 0.9)[0]
        hiss = bright.step(noise, 340.0 + 220.0 * strong, 1.1)[1]
        sound.append(rumble * (0.6 + 0.4 * strong) + hiss * 0.22 * strong)
    return ends_softly(loud_as(sound, 0.55))


def wind_gust(rng: random.Random) -> Sound:
    """What's above it: single gusts that get brighter when they swell, and nothing in between."""
    seconds = 17.0
    swell = slow(rng, seconds, 2.3)
    flutter = slow(rng, seconds, 0.45)
    bright = Filter()
    sound = []
    for i in range(round(seconds * RATE)):
        time = i / RATE
        strong = 0.80 * swell(time) + 0.20 * flutter(time)
        hiss = bright.step(rng.uniform(-1.0, 1.0), 340.0 + 620.0 * strong, 1.3)[1]
        sound.append(hiss * strong * strong)
    return ends_softly(loud_as(sound, 0.5))


def after(since: float, comes: float, goes: float) -> float:
    """How strong something is so long after it began."""
    return (1.0 - math.exp(-since * comes)) * math.exp(-since * goes) if since > 0.0 else 0.0


def surf(rng: random.Random, seconds: float, waves: list[tuple[float, float]]) -> Sound:
    """Small waves on sand, each with its start and size: it rolls in low, breaks, and runs back
    with a long hiss."""
    roll, foam, run = Filter(), Filter(), Filter()
    sound = []
    for i in range(round(seconds * RATE)):
        time = i / RATE
        noise = rng.uniform(-1.0, 1.0)
        rolls = breaks = runs = 0.0
        for start, size in waves:
            since = time - start
            rolls += size * math.exp(-(((since - 1.1) / 0.75) ** 2))
            breaks += size * after(since - 1.0, 9.0, 1.9)
            runs += size * after(since - 1.5, 2.0, 0.95)
        low = roll.step(noise, 170.0 + 160.0 * min(rolls, 1.0), 0.9)[0]
        middle = foam.step(noise, 900.0 + 900.0 * min(breaks, 1.0), 0.7)[1]
        thin = run.step(noise, 2600.0, 0.6)[1]
        sound.append(low * (0.10 + 0.75 * rolls) + middle * 0.55 * breaks + thin * 0.20 * runs)
    return sound


def sea_surf(rng: random.Random) -> Sound:
    """The sea along the whole shore: many waves over each other, none of them alone."""
    seconds = 19.0
    waves = [(-3.0 + i * 1.3 + rng.uniform(-0.5, 0.5), rng.uniform(0.3, 0.8)) for i in range(18)]
    return ends_softly(loud_as(soften(surf(rng, seconds, waves), 2400.0), 0.6))


def sea_wave(rng: random.Random) -> Sound:
    """One wave on the beach, close by."""
    sound = surf(rng, 5.2, [(0.1, rng.uniform(0.7, 1.0)), (rng.uniform(0.7, 1.6), rng.uniform(0.1, 0.5))])
    return ends_softly(loud_as(sound, 0.7), 0.5)


def chirp(from_pitch: float, to_pitch: float, seconds: float, bend: float, trill: float) -> Sound:
    """One note of a bird: a whistle that slides, with a soft beginning and end."""
    count = round(seconds * RATE)
    sound, angle = [], 0.0
    for i in range(count):
        share = i / count
        pitch = from_pitch + (to_pitch - from_pitch) * share + bend * math.sin(math.pi * share)
        pitch *= 1.0 + trill * math.sin(math.tau * 38.0 * i / RATE)
        angle += math.tau * pitch / RATE
        loud = math.sin(math.pi * share) ** 0.7
        sound.append(loud * (math.sin(angle) + 0.10 * math.sin(2.0 * angle)))
    return sound


def bird(rng: random.Random) -> Sound:
    """A few short whistles, the way a small bird in a tree says one thing twice."""
    base = rng.uniform(3000.0, 3900.0)
    phrase = [
        (
            base * rng.uniform(0.85, 1.2),
            base * rng.uniform(0.8, 1.3),
            rng.uniform(0.06, 0.15),
            rng.uniform(-300.0, 700.0),
            rng.choice([0.0, 0.0, 0.03]),
        )
        for _ in range(rng.randint(2, 4))
    ]
    sound = silence(0.02)
    at = 0.02
    for loud in (1.0, 0.75):
        for note in phrase:
            add(sound, chirp(*note), at, loud)
            at += note[2] + rng.uniform(0.03, 0.08)
        at += rng.uniform(0.18, 0.30)
    # A little of the wood around it.
    dry = list(sound)
    for late, loud in ((0.061, 0.16), (0.113, 0.10), (0.187, 0.05)):
        add(sound, dry, late, loud)
    sound.extend(silence(0.05))
    return loud_as(sound, 0.5)


def knock(rng: random.Random, tones: list[Tone], crack: Tone) -> Sound:
    """Something hard on something that rings a little. `crack` is the noise of the blow itself."""
    seconds = 0.45
    near = Filter()
    off = rng.uniform(0.94, 1.06)
    own = [(p * off * rng.uniform(0.985, 1.015), d, v * rng.uniform(0.8, 1.2)) for p, d, v in tones]
    pitch, fades, loud = crack
    sound = []
    for i in range(round(seconds * RATE)):
        time = i / RATE
        value = sum(v * math.exp(-time * d) * math.sin(math.tau * p * time) for p, d, v in own)
        noise = near.step(rng.uniform(-1.0, 1.0), pitch * off, 0.8)[1]
        value += noise * loud * math.exp(-time * fades)
        # Neither the first moment nor the last one is a click.
        sound.append(value * min(time / 0.0012, 1.0) * min((seconds - time) / 0.05, 1.0))
    return sound


def axe(rng: random.Random) -> Sound:
    """An axe in a trunk: a dull, short knock with a dry crack on top."""
    tones = [(150.0, 30.0, 0.45), (290.0, 34.0, 0.8), (520.0, 50.0, 0.75), (930.0, 75.0, 0.5)]
    sound = knock(rng, tones, (1900.0, 95.0, 3.2))
    # A chip comes off, sometimes sooner and sometimes later.
    chip = knock(rng, [(1150.0, 120.0, 0.3)], (2800.0, 150.0, 1.6))
    add(sound, chip, rng.uniform(0.035, 0.075), 0.22)
    return loud_as(sound, 0.8)


def hammer(rng: random.Random) -> Sound:
    """A hammer on a nail in a beam: brighter than the axe, with a short ring."""
    tones = [
        (205.0, 40.0, 0.8),
        (520.0, 55.0, 0.5),
        (1680.0, 38.0, 0.36),
        (2710.0, 48.0, 0.15),
        (4120.0, 65.0, 0.07),
    ]
    return loud_as(knock(rng, tones, (3000.0, 170.0, 2.4)), 0.75)


def rumble(rng: random.Random, seconds: float, comes: float, deep: float) -> Sound:
    """Thunder rolling over the hills: low noise that swells a few times and dies away."""
    first, second = Filter(), Filter()
    rolls = [(0.0, 1.0)] + [(rng.uniform(0.12, 0.62) * seconds, rng.uniform(0.35, 0.8)) for _ in range(4)]
    sound = []
    for i in range(round(seconds * RATE)):
        time = i / RATE
        strong = sum(size * after(time - at, comes, 1.5) for at, size in rolls)
        noise = first.step(rng.uniform(-1.0, 1.0), deep * (1.0 + strong), 0.8)[0]
        # Once more, or it hisses.
        noise = second.step(noise, deep * 2.4, 0.8)[0]
        sound.append(noise * strong * min((seconds - time) / 0.8, 1.0))
    return loud_as(sound, 1.0)


def thunder_far(rng: random.Random) -> Sound:
    """Behind the hills: only the roll, which comes slowly."""
    return loud_as(rumble(rng, 6.5, 2.2, 115.0), 0.7)


def soften(sound: Sound, pitch: float) -> Sound:
    """Takes the sharpness away above a pitch, as air and distance do."""
    share = 1.0 - math.exp(-math.tau * pitch / RATE)
    first = second = 0.0
    softer = []
    for value in sound:
        first += share * (value - first)
        second += share * (first - second)
        softer.append(second)
    return softer


def rain(rng: random.Random, seconds: float, thin: float, drops: tuple[int, float, float, float]) -> Sound:
    """A soft, even rush with single drops in front of it. `thin` is how much of the rush is high,
    and `drops` how many there are in a second, their pitches, and how long each is."""
    swell = slow(rng, seconds, 1.7)
    body, high = Filter(), Filter()
    sound = []
    for i in range(round(seconds * RATE)):
        strong = 0.8 + 0.2 * swell(i / RATE)
        noise = rng.uniform(-1.0, 1.0)
        sound.append((body.step(noise, 1100.0, 0.6)[1] * 0.5 + high.step(noise, 2900.0, 1.1)[1] * thin) * strong)
    sound = soften(sound, 3400.0)
    count, lowest, highest, lasts = drops
    for _ in range(round(seconds * count)):
        pitch = rng.uniform(lowest, highest)
        drop = chirp(pitch, pitch * rng.uniform(0.7, 1.25), rng.uniform(0.3, 1.0) * lasts, 0.0, 0.0)
        # Many are far away, and only a few close by.
        add(sound, drop, rng.uniform(0.0, seconds - 0.1), 0.75 * rng.random() ** 4)
    return ends_softly(loud_as(sound, 0.6))


def rain_grass(rng: random.Random) -> Sound:
    return rain(rng, 13.0, 0.42, (34, 1300.0, 3600.0, 0.02))


def rain_roof(rng: random.Random) -> Sound:
    """On thatch and planks: more and duller drops."""
    return rain(rng, 11.0, 0.16, (75, 450.0, 1500.0, 0.03))


def rain_water(rng: random.Random) -> Sound:
    """On the sea and in puddles: round drops."""
    return rain(rng, 9.0, 0.30, (48, 700.0, 2200.0, 0.05))


# How each is made, and how many versions there are.
SOUNDS: dict[str, tuple[Callable[[random.Random], Sound], int]] = {
    "wind_low": (wind_low, 1),
    "wind_gust": (wind_gust, 1),
    "sea_surf": (sea_surf, 1),
    "sea_wave": (sea_wave, 6),
    "rain_grass": (rain_grass, 1),
    "rain_roof": (rain_roof, 1),
    "rain_water": (rain_water, 1),
    "bird": (bird, 10),
    "axe": (axe, 9),
    "hammer": (hammer, 9),
    "thunder_far": (thunder_far, 3),
}


def files_of(name: str) -> list[str]:
    return [f"{name}_{i + 1}" for i in range(SOUNDS[name][1])]


def made(name: str) -> dict[str, Sound]:
    """Every version of a sound, always the same."""
    return {file: SOUNDS[name][0](random.Random(file)) for file in files_of(name)}


def write(path: Path, sound: Sound) -> None:
    data = struct.pack(f"<{len(sound)}h", *(round(max(-1.0, min(1.0, v)) * 32767) for v in sound))
    with wave.open(str(path), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(data)


def demo(path: Path) -> None:
    """One after the other: each long one once, and a few of each blow, as people work."""
    whole = silence(0.3)
    for name in SOUNDS:
        at = len(whole) / RATE
        for sound in list(made(name).values())[:6]:
            add(whole, sound, at)
            at += max(len(sound) / RATE + 0.3, 0.85)
        whole.extend(silence(1.2))
    write(path, whole)


def main() -> None:
    args = sys.argv[1:]
    if args[:1] == ["--demo"]:
        demo(Path(args[1]))
        return
    folder = Path(args[0]) if args else OUT
    folder.mkdir(parents=True, exist_ok=True)
    for name in args[1:] or SOUNDS:
        for file, sound in made(name).items():
            write(folder / f"{file}.wav", sound)
            print(f"{file}: {len(sound) / RATE:.2f} s")


if __name__ == "__main__":
    main()

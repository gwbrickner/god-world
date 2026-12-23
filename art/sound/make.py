"""Makes sounds of the game by code, so that every one of them is our own (#529).

    python3 art/sound/make.py                  # all of them, into sim/sounds
    python3 art/sound/make.py <folder> axe     # only these, somewhere else
    python3 art/sound/make.py --demo demo.wav weather  # one group after the other, to listen to

Only Python's own library, and the same files every time. A sound that happens often has a few
versions, so that it's never the same twice. A sound that goes on ends the way it begins.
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
# How many versions of what happens often.
VERSIONS = 3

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


def round_loop(sound: Sound, seconds: float) -> Sound:
    """Lays the last seconds over the first ones. Then the end goes on into the beginning."""
    over = round(seconds * RATE)
    body = sound[: len(sound) - over]
    for i in range(over):
        share = i / over
        # Noise needs this and not a straight line, or it's quieter in the middle.
        body[i] = body[i] * math.sqrt(share) + sound[len(body) + i] * math.sqrt(1.0 - share)
    return body


def slow(rng: random.Random, seconds: float, every: float) -> Callable[[float], float]:
    """Something between 0 and 1 that wanders softly, with a new goal every so many seconds."""
    goals = [rng.random() for _ in range(math.ceil(seconds / every) + 2)]

    def at(time: float) -> float:
        i = int(time / every)
        share = time / every - i
        share = share * share * (3.0 - 2.0 * share)
        return goals[i] * (1.0 - share) + goals[i + 1] * share

    return at


def wind(rng: random.Random) -> Sound:
    """Air over grass and roofs: noise that swells, and gets brighter when it does."""
    seconds, over = 17.0, 3.0
    swell = slow(rng, seconds, 2.3)
    flutter = slow(rng, seconds, 0.45)
    deep, bright = Filter(), Filter()
    sound = []
    for i in range(round(seconds * RATE)):
        time = i / RATE
        strong = 0.80 * swell(time) + 0.20 * flutter(time)
        noise = rng.uniform(-1.0, 1.0)
        rumble = deep.step(noise, 130.0 + 130.0 * strong, 0.9)[0]
        hiss = bright.step(noise, 340.0 + 620.0 * strong, 1.3)[1]
        sound.append(rumble * (0.55 + 0.5 * strong) + hiss * 0.75 * strong * strong)
    return loud_as(round_loop(sound, over), 0.6)


def after(since: float, comes: float, goes: float) -> float:
    """How strong something is so long after it began."""
    return (1.0 - math.exp(-since * comes)) * math.exp(-since * goes) if since > 0.0 else 0.0


def waves(rng: random.Random) -> Sound:
    """Small waves on sand: each one rolls in low, breaks, and runs back with a long hiss."""
    seconds, over = 19.0, 3.0
    starts = [0.2, 4.1, 8.7, 12.6, 16.2]
    sizes = [rng.uniform(0.7, 1.0) for _ in starts]
    sizes[4] = sizes[0]  # the last one is the first one again, where the loop closes
    roll, foam, run = Filter(), Filter(), Filter()
    sound = []
    for i in range(round(seconds * RATE)):
        time = i / RATE
        noise = rng.uniform(-1.0, 1.0)
        rolls = breaks = runs = 0.0
        for start, size in zip(starts, sizes, strict=True):
            since = time - start
            rolls += size * math.exp(-(((since - 1.1) / 0.75) ** 2))
            breaks += size * after(since - 1.0, 9.0, 1.9)
            runs += size * after(since - 1.5, 2.0, 0.95)
        low = roll.step(noise, 170.0 + 160.0 * min(rolls, 1.0), 0.9)[0]
        middle = foam.step(noise, 900.0 + 900.0 * min(breaks, 1.0), 0.7)[1]
        thin = run.step(noise, 2600.0, 0.6)[1]
        sound.append(low * (0.10 + 0.75 * rolls) + middle * 0.55 * breaks + thin * 0.20 * runs)
    return loud_as(round_loop(sound, over), 0.7)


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


def rain(rng: random.Random) -> Sound:
    """Rain on grass and thatch: a soft, even rush with single drops in front of it."""
    seconds, over = 13.0, 2.0
    swell = slow(rng, seconds, 1.7)
    body, thin = Filter(), Filter()
    sound = []
    for i in range(round(seconds * RATE)):
        strong = 0.8 + 0.2 * swell(i / RATE)
        noise = rng.uniform(-1.0, 1.0)
        sound.append((body.step(noise, 1100.0, 0.6)[1] * 0.5 + thin.step(noise, 2900.0, 1.1)[1] * 0.42) * strong)
    sound = soften(sound, 3400.0)
    for _ in range(round(seconds * 34)):
        pitch = rng.uniform(1300.0, 3600.0)
        drop = chirp(pitch, pitch * rng.uniform(0.7, 1.25), rng.uniform(0.006, 0.02), 0.0, 0.0)
        # Many are far away, and only a few close by.
        add(sound, drop, rng.uniform(0.0, seconds - 0.05), 0.75 * rng.random() ** 4)
    return loud_as(round_loop(sound, over), 0.6)


def leaves(rng: random.Random) -> Sound:
    """Wind in a tree: a soft breath, and in it thousands of leaves that touch each other. Only slow
    gusts, and next to nothing between them: a hiss that stays, or a quick flutter, is a machine."""
    seconds, over = 18.0, 4.0
    gusts = slow(rng, seconds, 3.1)
    lesser = slow(rng, seconds, 1.7)
    count = round(seconds * RATE)
    strong = [(0.75 * gusts(i / RATE) + 0.25 * lesser(i / RATE)) ** 1.6 for i in range(count)]
    deep, middle = Filter(), Filter()
    sound = []
    for i in range(count):
        noise = rng.uniform(-1.0, 1.0)
        breath = deep.step(noise, 420.0 + 500.0 * strong[i], 0.6)[0]
        air = middle.step(noise, 1300.0 + 500.0 * strong[i], 0.5)[1]
        sound.append((breath * 0.9 + air * 0.35) * (0.03 + strong[i]))
    # Each touch of two leaves is a tiny, dry tick. More of them the stronger it blows.
    time = 0.0
    while time < seconds - 0.05:
        now = strong[round(time * RATE)]
        time += rng.expovariate(20.0 + 520.0 * now)
        start = round(time * RATE)
        length = round(rng.uniform(0.003, 0.011) * RATE)
        loud = 0.10 + 0.55 * rng.random() ** 3
        dull = rng.uniform(0.25, 0.6)
        value = 0.0
        for k in range(min(length, count - start)):
            value += dull * (rng.uniform(-1.0, 1.0) - value)
            sound[start + k] += value * loud * now**0.5 * (1.0 - k / length) ** 2
    return loud_as(round_loop(soften(sound, 3800.0), over), 0.5)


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


def thunder_near(rng: random.Random) -> Sound:
    """Close by: the air tears in many quick cracks, the blow lands, and then it rolls away for a long
    time, darker and darker."""
    seconds = 8.5
    count = round(seconds * RATE)
    blow = 0.22 + rng.uniform(0.0, 0.10)
    cracks = sorted(rng.uniform(0.0, blow) for _ in range(rng.randint(9, 14))) + [blow, blow + 0.09]
    rolls = [(blow + 0.25, 1.0)]
    while rolls[-1][0] < seconds - 2.5:
        rolls.append((rolls[-1][0] + rng.uniform(0.35, 0.95), rng.uniform(0.45, 1.0)))
    tear, body, roll, floor = Filter(), Filter(), Filter(), Filter()
    sound = []
    for i in range(count):
        time = i / RATE
        noise = rng.uniform(-1.0, 1.0)
        near = [time - at for at in cracks if 0.0 <= time - at < 0.35]
        tears = sum(math.exp(-since * 55.0) for since in near)
        lands = after(time - blow, 90.0, 3.2)
        rolling = sum(size * after(time - at, 5.0, 2.1) for at, size in rolls if time > at)
        darker = 110.0 + 1000.0 * math.exp(-max(time - blow, 0.0) * 0.75)
        value = tear.step(noise, 2600.0, 0.5)[1] * tears * 0.9
        value += body.step(noise, 95.0, 1.1)[0] * lands * 5.0
        value += roll.step(noise, darker, 0.7)[0] * rolling * 1.25 * math.exp(-time * 0.24)
        value += floor.step(noise, 70.0, 0.9)[0] * rolling * 1.8 * math.exp(-time * 0.2)
        # What's too loud gets pressed together, as in the ear, and not cut off.
        sound.append(math.tanh(value * 1.4) * min((seconds - time) / 1.8, 1.0))
    return loud_as(soften(sound, 6500.0), 0.88)


def thunder_far(rng: random.Random) -> Sound:
    """Behind the hills: only the roll, which comes slowly."""
    return loud_as(rumble(rng, 6.5, 2.2, 115.0), 0.7)


def cricket(rng: random.Random) -> Sound:
    """One cricket somewhere in the grass: bursts of three or four strokes, never quite even, with
    pauses of their own, and a little of the meadow around it."""
    pitch = rng.uniform(4250.0, 4750.0)
    dry = silence(0.02)
    at = 0.03
    for _ in range(rng.randint(3, 5)):
        strokes = rng.randint(3, 4)
        loud = rng.uniform(0.7, 1.0)
        for stroke in range(strokes):
            length = rng.uniform(0.013, 0.018)
            own = pitch * rng.uniform(0.992, 1.008)
            count = round(length * RATE)
            wing = []
            angle = 0.0
            for i in range(count):
                share = i / count
                angle += math.tau * own * (1.0 - 0.02 * share) / RATE
                # The teeth of the wing make it a little rough.
                rough = 1.0 + 0.22 * rng.uniform(-1.0, 1.0)
                wing.append(math.sin(angle) * math.sin(math.pi * share) ** 0.7 * rough)
            grows = 0.55 + 0.45 * (stroke + 1) / strokes
            add(dry, wing, at, loud * grows)
            at += rng.uniform(0.030, 0.037)
        at += rng.uniform(0.28, 0.75)
    dry.extend(silence(0.35))
    # The grass and the ground give a little of it back.
    sound = [value * 0.75 for value in dry]
    for _ in range(14):
        away = rng.uniform(0.008, 0.16)
        back = round(away * RATE)
        loud = 0.16 * math.exp(-away * 16.0) * rng.choice([-1.0, 1.0])
        for i in range(back, len(sound)):
            sound[i] += dry[i - back] * loud
    return loud_as(soften(sound, 5200.0), 0.26)


# How each is made, and whether it goes on and on.
SOUNDS: dict[str, tuple[Callable[[random.Random], Sound], bool]] = {
    "wind": (wind, True),
    "waves": (waves, True),
    "bird": (bird, False),
    "axe": (axe, False),
    "hammer": (hammer, False),
    "rain": (rain, True),
    "leaves": (leaves, True),
    "thunder_near": (thunder_near, False),
    "thunder_far": (thunder_far, False),
    "cricket": (cricket, False),
}
# What's listened to together.
GROUPS = {
    "first": ["wind", "waves", "bird", "axe", "hammer"],
    "weather": ["rain", "leaves", "thunder_near", "thunder_far", "cricket"],
    "again": ["leaves", "thunder_near", "cricket"],
}


def files_of(name: str) -> list[str]:
    return [name] if SOUNDS[name][1] else [f"{name}_{i + 1}" for i in range(VERSIONS)]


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


def demo(path: Path, names: list[str]) -> None:
    """Each loop once around and into itself again, and each blow a few times, as people work."""
    whole = silence(0.3)
    for name in names:
        at = len(whole) / RATE
        versions = list(made(name).values())
        if SOUNDS[name][1]:
            add(whole, versions[0] + versions[0][: 6 * RATE], at)
        else:
            longest = max(len(version) for version in versions) / RATE
            for i in range(6 if longest < 3.0 else VERSIONS):
                apart = 1.9 if name == "bird" else max(0.85, longest + 0.3)
                add(whole, versions[i % VERSIONS], at + i * apart)
        whole.extend(silence(1.2))
    write(path, whole)


def main() -> None:
    args = sys.argv[1:]
    if args[:1] == ["--demo"]:
        names = [name for group in args[2:] or GROUPS for name in GROUPS[group]]
        demo(Path(args[1]), names)
        return
    folder = Path(args[0]) if args else OUT
    folder.mkdir(parents=True, exist_ok=True)
    for name in args[1:] or SOUNDS:
        for file, sound in made(name).items():
            write(folder / f"{file}.wav", sound)
            print(f"{file}: {len(sound) / RATE:.2f} s")


if __name__ == "__main__":
    main()

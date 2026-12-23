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


def knock(rng: random.Random, tones: list[Tone], crack: Tone, seconds: float = 0.45) -> Sound:
    """Something hard on something that rings a little. `crack` is the noise of the blow itself."""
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


def pick(rng: random.Random) -> Sound:
    """A pick on rock: a short, hard clink, and a few crumbs that fall."""
    tones = [(620.0, 60.0, 0.5), (1720.0, 42.0, 0.55), (2950.0, 50.0, 0.4), (4350.0, 70.0, 0.16)]
    sound = knock(rng, tones, (2600.0, 130.0, 2.6))
    for _ in range(rng.randint(3, 5)):
        crumb = knock(rng, [(rng.uniform(900.0, 1700.0), 160.0, 0.5)], (2400.0, 190.0, 1.2), 0.1)
        add(sound, crumb, rng.uniform(0.07, 0.30), rng.uniform(0.04, 0.13))
    return loud_as(soften(sound, 5000.0), 0.7)


def spade(rng: random.Random) -> Sound:
    """The same swing into clay: a dull, wet thud that hardly rings."""
    sound = knock(rng, [(95.0, 26.0, 0.7), (185.0, 34.0, 0.8), (300.0, 50.0, 0.4)], (420.0, 34.0, 2.4))
    add(sound, knock(rng, [(210.0, 90.0, 0.2)], (1100.0, 60.0, 1.3)), 0.03, 0.25)
    return loud_as(soften(sound, 2200.0), 0.7)


def anvil(rng: random.Random) -> Sound:
    """A light hammer on iron. It rings on, but softly, so that it's never a bell."""
    tones = [
        (240.0, 45.0, 0.5),
        (1310.0, 9.0, 0.34),
        (2070.0, 12.0, 0.26),
        (3390.0, 10.0, 0.20),
        (4980.0, 18.0, 0.09),
    ]
    return loud_as(soften(knock(rng, tones, (3100.0, 210.0, 1.7), 0.9), 5200.0), 0.6)


def sickle(rng: random.Random) -> Sound:
    """A sickle through the stalks: a swish that gets brighter, and the stalks that give way."""
    seconds = rng.uniform(0.26, 0.34)
    edge = Filter()
    sound = []
    for i in range(round(seconds * RATE)):
        share = i / (seconds * RATE)
        noise = edge.step(rng.uniform(-1.0, 1.0), 1300.0 + 1900.0 * share, 1.4)[1]
        sound.append(noise * math.sin(math.pi * share) ** 1.6)
    for _ in range(rng.randint(5, 8)):
        stalk = knock(rng, [(rng.uniform(700.0, 1300.0), 170.0, 0.3)], (2300.0, 160.0, 1.5), 0.08)
        add(sound, stalk, rng.uniform(0.10, 0.24), rng.uniform(0.05, 0.12))
    return loud_as(soften(sound, 4600.0), 0.45)


def plop(rng: random.Random) -> Sound:
    """A float that dips into the water: one round drop, and a smaller one after it."""
    sound = silence(0.01)
    pitch = rng.uniform(420.0, 560.0)
    add(sound, chirp(pitch, pitch * 2.1, 0.075, -60.0, 0.0), 0.01, 1.0)
    add(sound, chirp(pitch * 1.5, pitch * 2.7, 0.045, 0.0, 0.0), rng.uniform(0.10, 0.17), 0.35)
    sound.extend(silence(0.05))
    return loud_as(sound, 0.4)


def throat(
    rng: random.Random,
    seconds: float,
    pitch: Callable[[float], float],
    mouth: list[tuple[float, float, float]],
    rough: float,
) -> Sound:
    """A voice: a buzz at a pitch, shaped by a mouth. `pitch` takes 0 at the start to 1 at the end.
    Each part of `mouth` is a pitch at the start, one at the end, and how loud it is. `rough` is
    how much breath and tremble there is in it."""
    parts = [Filter() for _ in mouth]
    breath = slow(rng, seconds, 0.012)
    count = round(seconds * RATE)
    sound, angle = [], 0.0
    for i in range(count):
        share = i / count
        now = pitch(share) * (1.0 + rough * 0.10 * (breath(i / RATE) - 0.5))
        angle = (angle + now / RATE) % 1.0
        # A soft pulse and not a saw, or it sounds like a machine.
        buzz = (1.0 - angle) ** 3 - 0.25 + rng.uniform(-1.0, 1.0) * 0.16 * rough
        value = 0.0
        for part, (first, last, loud) in zip(parts, mouth, strict=True):
            value += loud * part.step(buzz, first + (last - first) * share, 5.0)[1]
        sound.append(value * min(share / 0.10, 1.0) * min((1.0 - share) / 0.18, 1.0))
    return sound


def sheep(rng: random.Random) -> Sound:
    """A sheep: one long, shaky call through the nose."""
    base = rng.uniform(265.0, 330.0)
    shakes = rng.uniform(8.0, 10.0)
    seconds = rng.uniform(0.75, 1.05)

    def pitch(share: float) -> float:
        shake = math.sin(math.tau * shakes * share * seconds)
        return base * (1.05 - 0.16 * share + 0.045 * shake)

    sound = throat(rng, seconds, pitch, [(720.0, 640.0, 1.0), (1650.0, 1450.0, 0.5)], 1.0)
    for i in range(len(sound)):
        sound[i] *= 0.72 + 0.28 * math.sin(math.tau * shakes * i / RATE)
    return loud_as(soften(sound, 3600.0) + silence(0.03), 0.5)


def hen(rng: random.Random) -> Sound:
    """A hen that talks to herself while she scratches: some low clucks, and a longer one."""
    sound = silence(0.02)
    at = 0.02
    count = rng.randint(3, 5)
    for i in range(count):
        is_last = i == count - 1
        base = rng.uniform(400.0, 470.0) * (1.3 if is_last else 1.0)
        rises = 0.45 if is_last else -0.25
        cluck = throat(
            rng,
            rng.uniform(0.20, 0.28) if is_last else rng.uniform(0.055, 0.085),
            lambda share, base=base, rises=rises: base * (1.0 + rises * share),
            [(950.0, 1250.0, 1.0), (2300.0, 2600.0, 0.35)],
            0.7,
        )
        add(sound, loud_as(cluck, 1.0), at, 1.0 if is_last else 0.6)
        at += rng.uniform(0.17, 0.32)
    return loud_as(soften(sound, 4200.0) + silence(0.04), 0.4)


def dog(rng: random.Random) -> Sound:
    """A friendly dog, one bark or two: short, from the chest."""
    base = rng.uniform(250.0, 330.0)
    sound = silence(0.02)
    at = 0.02
    for _ in range(rng.randint(1, 2)):
        bark = throat(
            rng,
            rng.uniform(0.14, 0.19),
            lambda share: base * (0.85 + 0.75 * math.sin(math.pi * min(share * 1.5, 1.0))),
            [(620.0, 480.0, 1.0), (1250.0, 1000.0, 0.7), (2400.0, 2000.0, 0.25)],
            1.6,
        )
        add(sound, loud_as(bark, 1.0), at)
        at += rng.uniform(0.27, 0.36)
    return loud_as(soften(sound, 3800.0) + silence(0.05), 0.55)


def goose(rng: random.Random) -> Sound:
    """A goose: two or three honks, each of which breaks upward."""
    base = rng.uniform(330.0, 390.0)
    sound = silence(0.02)
    at = 0.02
    for _ in range(rng.randint(2, 3)):
        breaks = rng.uniform(0.32, 0.45)
        honk = throat(
            rng,
            rng.uniform(0.22, 0.30),
            lambda share, breaks=breaks: base * (1.0 if share < breaks else 1.42 - 0.12 * share),
            [(900.0, 1150.0, 1.0), (1900.0, 2150.0, 0.6)],
            1.2,
        )
        add(sound, loud_as(honk, 1.0), at, rng.uniform(0.8, 1.0))
        at += rng.uniform(0.34, 0.48)
    return loud_as(soften(sound, 3900.0) + silence(0.05), 0.5)


def gull(rng: random.Random) -> Sound:
    """A gull over the sea: long, falling cries that get shorter."""
    base = rng.uniform(1050.0, 1250.0)
    sound = silence(0.02)
    at, seconds = 0.02, rng.uniform(0.42, 0.55)
    for i in range(rng.randint(2, 4)):
        cry = throat(
            rng,
            seconds,
            lambda share: base * (0.82 + 0.42 * math.sin(math.pi * min(share * 1.7, 1.0) * 0.72)),
            [(1500.0, 1250.0, 1.0), (2700.0, 2300.0, 0.6)],
            0.6,
        )
        add(sound, loud_as(cry, 1.0), at, 1.0 - 0.13 * i)
        at += seconds + rng.uniform(0.10, 0.20)
        seconds *= 0.78
    dry = list(sound)
    add(sound, dry, 0.13, 0.14)  # a little of the wide air
    return loud_as(soften(sound, 4200.0) + silence(0.05), 0.42)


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
    """Wind in a tree: thousands of leaves, brighter and quicker than wind over the land."""
    seconds, over = 14.0, 2.5
    swell = slow(rng, seconds, 1.9)
    flutter = slow(rng, seconds, 0.16)
    middle, thin = Filter(), Filter()
    sound = []
    for i in range(round(seconds * RATE)):
        time = i / RATE
        strong = swell(time) * (0.55 + 0.45 * flutter(time))
        noise = rng.uniform(-1.0, 1.0)
        low = middle.step(noise, 1500.0 + 700.0 * strong, 0.7)[1]
        high = thin.step(noise, 2700.0 + 700.0 * strong, 1.2)[1]
        sound.append((low * 0.55 + high * 0.6) * (0.12 + strong))
    return loud_as(round_loop(soften(sound, 4200.0), over), 0.55)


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
    """Close by: it tears first, and then it rolls."""
    sound = rumble(rng, 5.0, 14.0, 125.0)
    tears = Filter()
    ends = [0.0, rng.uniform(0.07, 0.13), rng.uniform(0.18, 0.30)]
    crack = []
    for i in range(round(0.9 * RATE)):
        time = i / RATE
        strong = sum(after(time - at, 400.0, 11.0) for at in ends)
        crack.append(tears.step(rng.uniform(-1.0, 1.0), 1500.0 * math.exp(-time * 2.5) + 250.0, 0.7)[1])
        crack[-1] *= strong * min((0.9 - time) / 0.2, 1.0)
    add(sound, loud_as(soften(crack, 5200.0), 0.62))
    return loud_as(sound, 0.85)


def thunder_far(rng: random.Random) -> Sound:
    """Behind the hills: only the roll, which comes slowly."""
    return loud_as(rumble(rng, 6.5, 2.2, 115.0), 0.7)


def cricket(rng: random.Random) -> Sound:
    """A few chirps, each of them three quick strokes, the way a cricket sits in the grass."""
    pitch = rng.uniform(4100.0, 4700.0)
    sound = silence(0.02)
    at = 0.02
    for _ in range(rng.randint(3, 5)):
        for stroke in range(3):
            add(sound, chirp(pitch, pitch * 0.985, 0.017, 0.0, 0.0), at + 0.026 * stroke, 0.8)
        at += rng.uniform(0.24, 0.30)
    sound.extend(silence(0.05))
    return loud_as(sound, 0.35)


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
    "pick": (pick, False),
    "spade": (spade, False),
    "anvil": (anvil, False),
    "sickle": (sickle, False),
    "plop": (plop, False),
    "sheep": (sheep, False),
    "hen": (hen, False),
    "dog": (dog, False),
    "goose": (goose, False),
    "gull": (gull, False),
}
# These wait until the app draws the animals.
LATER = ["sheep", "hen", "dog", "goose"]
# What's listened to together.
GROUPS = {
    "first": ["wind", "waves", "bird", "axe", "hammer"],
    "weather": ["rain", "leaves", "thunder_near", "thunder_far", "cricket"],
    "work": ["pick", "spade", "anvil", "sickle", "plop"],
    "animals": ["sheep", "hen", "dog", "goose", "gull"],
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
    for name in args[1:] or [name for name in SOUNDS if name not in LATER]:
        for file, sound in made(name).items():
            write(folder / f"{file}.wav", sound)
            print(f"{file}: {len(sound) / RATE:.2f} s")


if __name__ == "__main__":
    main()

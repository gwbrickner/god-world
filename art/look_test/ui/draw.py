"""Draws the icons and the frames of the app's windows, as vector pictures in the palette's colours.

    uv run python art/look_test/ui/draw.py

Everything has one ink line, as the art bible asks. Icons are named after what they stand for in
content/, and are 64 wide and high. Frames stretch: frames.json says how much of each edge doesn't.
"""

import json
import math
import random
from pathlib import Path

HERE = Path(__file__).resolve().parent
PALETTE = json.loads((HERE.parent / "palette.json").read_text(encoding="utf-8"))

# The panel's colours in the art bible, and the palette's.
C = {"paper": "#F3E6C8", "ink": "#3B2F25", "sage": "#A3B18A", "amber": "#E8C07A", "brick": "#9A4A2E"}
C |= {**PALETTE["constant"], **PALETTE["people"], **PALETTE["weather"]}
C |= {"grass": PALETTE["seasons"]["summer"]["grass"], "leaf": PALETTE["seasons"]["summer"]["second_leaf"]}
C |= {"sky": PALETTE["seasons"]["winter"]["far_hills"], "blossom": PALETTE["seasons"]["spring"]["second_leaf"]}
C |= {"autumn": PALETTE["seasons"]["autumn"]["leaves"]}
C |= {"night": PALETTE["hours"]["night"]["above"]}

LINE = 3.0


def mix(one: str, other: str, much: float) -> str:
    """`one` with some of `other` in it."""
    parts = [(int(C[one][i : i + 2], 16), int(C[other][i : i + 2], 16)) for i in (1, 3, 5)]
    return "#" + "".join(f"{round(a + (b - a) * much):02X}" for a, b in parts)


for name in list(C):
    C[f"{name}-dark"] = mix(name, "ink", 0.22)
    C[f"{name}-light"] = mix(name, "snow", 0.42)


# --- Strokes -----------------------------------------------------------------------------------


def ink(d: str, more: str = "") -> str:
    """A line."""
    return f'<path d="{d}" fill="none" stroke="{C["ink"]}" stroke-width="{LINE}" {more}/>'


def flat(d: str, paint: str, more: str = "") -> str:
    """A patch of colour without a line round it: a shaded side, or a shine."""
    return f'<path d="{d}" fill="{C[paint]}" {more}/>'


def shape(d: str, paint: str, *patches: str) -> str:
    """A patch of colour with a line round it. `patches` lie on it, under the line."""
    return flat(d, paint) + "".join(patches) + ink(d)


def band(d: str, paint: str, wide: float) -> str:
    """A thick line of a colour, with ink on both sides."""
    outer = f'<path d="{d}" fill="none" stroke="{C["ink"]}" stroke-width="{wide + 2 * LINE}"/>'
    return outer + f'<path d="{d}" fill="none" stroke="{C[paint]}" stroke-width="{wide}"/>'


def disc(x: float, y: float, r: float) -> str:
    return f"M{x - r:g} {y:g}a{r:g} {r:g} 0 1 0 {2 * r:g} 0a{r:g} {r:g} 0 1 0 {-2 * r:g} 0Z"


def poly(*points: tuple[float, float]) -> str:
    return "M" + "L".join(f"{x:g} {y:g}" for x, y in points) + "Z"


def turned(turn: float, *drawn: str) -> str:
    return f'<g transform="rotate({turn:g} 32 32)">{"".join(drawn)}</g>'


def smaller(drawn: str, size: float = 0.86) -> str:
    """Drawn round the middle, a little smaller, so nothing is cut off."""
    return moved(32 - 32 * size, 32 - 32 * size, size, drawn)


def moved(x: float, y: float, size: float, *drawn: str) -> str:
    return f'<g transform="translate({x:g} {y:g}) scale({size:g})">{"".join(drawn)}</g>'


def rays(x: float, y: float, near: float, far: float, count: int, start: float = 0.0) -> str:
    lines = []
    for i in range(count):
        a = math.tau * i / count + start
        lines.append(f"M{x + near * math.cos(a):.1f} {y + near * math.sin(a):.1f}")
        lines.append(f"L{x + far * math.cos(a):.1f} {y + far * math.sin(a):.1f}")
    return "".join(lines)


# --- Things that come back in several icons ------------------------------------------------------


def handle(low: float = 58, high: float = 10) -> str:
    return band(f"M32 {low}V{high}", "path", 4)


def hammer() -> str:
    head = "M15 10H44L51 17V25H15Z"
    return handle() + shape(head, "stone", flat("M16 18H51V25H16Z", "stone-dark"))


def axe() -> str:
    blade = "M28 11H36C42 13 48 10 53 6C58 15 58 26 53 35C48 30 42 27 36 28H28Z"
    return handle(58, 8) + shape(
        blade, "stone", flat("M48 11 53 7C57 15 57 26 53 34L48 29C51 23 51 17 48 11Z", "stone-light")
    )


def pick() -> str:
    head = "M6 26C16 10 48 10 58 26C48 18 40 17.500 32 17.500C24 17.500 16 18 6 26Z"
    return handle(58, 12) + shape(head, "stone-dark")


def sun(x: float, y: float, r: float, around: int = 8) -> str:
    beams = rays(x, y, r + 5, r + 11, around)
    return band(beams, "lamplight", 2.4) + shape(disc(x, y, r), "lamplight")


def moon(x: float, y: float, r: float) -> str:
    """A crescent, open to the right."""
    tip = 0.62 * r
    d = f"M{x + tip:g} {y - 0.78 * r:.1f}A{r:g} {r:g} 0 1 0 {x + tip:g} {y + 0.78 * r:.1f}"
    d += f"A{0.82 * r:.1f} {0.82 * r:.1f} 0 1 1 {x + tip:g} {y - 0.78 * r:.1f}Z"
    return shape(d, "lamplight")


def star(x: float, y: float, r: float) -> str:
    return band(f"M{x - r:g} {y:g}H{x + r:g}M{x:g} {y - r:g}V{y + r:g}", "lamplight", 2.4)


def cloud(paint: str, shaded: str, low: float) -> str:
    y = low - 40
    d = f"M17 {40 + y}C6 {40 + y} 5 {26 + y} 16 {25 + y}C17 {13 + y} 33 {10 + y} 38 {20 + y}"
    d += f"C49 {15 + y} 59 {25 + y} 54 {33 + y}C53 {38 + y} 50 {40 + y} 46 {40 + y}Z"
    shade = f"M17 {39 + y}C10 {39 + y} 8 {35 + y} 9 {31 + y}C20 {36 + y} 42 {36 + y} 54 {32 + y}"
    shade += f"C53 {37 + y} 50 {39 + y} 46 {39 + y}Z"
    return shape(d, paint, flat(shade, shaded))


def flake(x: float, y: float, r: float, wide: float) -> str:
    lines = rays(x, y, 0, r, 6, math.pi / 6)
    if r > 10:
        for i in range(6):
            a = math.tau * i / 6 + math.pi / 6
            at = (x + 0.62 * r * math.cos(a), y + 0.62 * r * math.sin(a))
            for side in (-0.75, 0.75):
                tip = (at[0] + 0.32 * r * math.cos(a + side), at[1] + 0.32 * r * math.sin(a + side))
                lines += f"M{at[0]:.1f} {at[1]:.1f}L{tip[0]:.1f} {tip[1]:.1f}"
    return band(lines, "sky", wide)


def leaf(x: float, y: float, turn: float, size: float, paint: str = "leaf") -> str:
    """A leaf that grows from a point."""
    d = "M0 0C-13 -8 -13 -24 0 -34C13 -24 13 -8 0 0Z"
    half = flat("M0 0C13 -8 13 -24 0 -34Z", f"{paint}-dark")
    drawn = f'<g transform="translate({x} {y}) rotate({turn}) scale({size})">'
    inked = f'<path d="{d}M0 0V-20" fill="none" stroke="{C["ink"]}" stroke-width="{LINE / size:.2f}"/>'
    return drawn + flat(d, paint) + half + inked + "</g>"


def loaf(x: float, y: float, size: float) -> str:
    d = "M4 40C0 24 14 14 30 14C46 14 60 24 56 40C54 46 6 46 4 40Z"
    patch = flat("M5 38C16 42 44 42 56 37C55 45 6 46 5 38Z", "roof_edge")
    cuts = "M18 20 23 30M30 18 34 29M42 20 45 30"
    wide = f'stroke-width="{LINE / size:.2f}"'
    lines = f'<path d="{d}{cuts}" fill="none" stroke="{C["ink"]}" {wide}/>'
    return moved(x, y, size, flat(d, "roof"), patch, lines)


def apple(x: float, y: float, r: float) -> str:
    shine = flat(disc(x - r * 0.35, y - r * 0.3, r * 0.22), "clothes_warm-light")
    return shape(disc(x, y, r), "clothes_warm", shine) + ink(f"M{x} {y - r}q0 -4 3 -6")


def play(x: float, paint: str) -> str:
    d = f"M{x} 14C{x} 11 {x + 3} 10 {x + 5} 12L{x + 26} 29C{x + 29} 31 {x + 29} 33 {x + 26} 35"
    return shape(d + f"L{x + 5} 52C{x + 3} 54 {x} 53 {x} 50Z", paint)


# --- The icons -----------------------------------------------------------------------------------


def log_end(x: float, y: float) -> str:
    return (
        shape(disc(x, y, 12.5), "timber")
        + shape(disc(x, y, 7.5), "path")
        + ink(f"M{x - 2.5} {y}a2.500 2.500 0 1 1 2.500 2.500")
    )


def stone_shape() -> str:
    d = poly((7, 46), (13, 26), (29, 14), (47, 20), (57, 42), (49, 53), (16, 53))
    light = flat(poly((13, 26), (29, 14), (47, 20), (34, 30)), "stone-light")
    dark = flat(poly((34, 30), (47, 20), (57, 42), (49, 53), (38, 53)), "stone-dark")
    return shape(d, "stone", light, dark)


def fibre() -> str:
    stalks = ""
    for i, paint in enumerate(("sage", "grass", "path", "grass", "sage")):
        lean = (i - 2) * 11
        stalks += band(
            f"M{32 - lean * 0.75:g} 57C{32 - lean * 0.2:g} 40 {32 + lean * 0.2:g} 30 {32 + lean:g} 8", paint, 4
        )
    return stalks + band("M22 36C28 39 36 39 42 36", "timber", 5)


def oil() -> str:
    jar = "M22 18C22 24 10 28 10 41C10 52 18 57 32 57C46 57 54 52 54 41C54 28 42 24 42 18Z"
    neck = shape("M20 9H44V17H20Z", "clay")
    drop = shape(
        "M32 29C38 37 41 40 41 44A9 9 0 0 1 23 44C23 40 26 37 32 29Z", "lamplight", flat(disc(29, 45, 2.4), "snow")
    )
    return (
        shape(jar, "clay", flat("M45 27C52 32 54 37 53 43C52 51 46 55 38 56C48 48 49 38 45 27Z", "clay-dark"))
        + neck
        + drop
    )


def wheat() -> str:
    grain = '<g transform="translate({x} {y}) rotate({turn})">{drawn}</g>'
    d = "M0 0C-7 -4 -7 -12 0 -17C7 -12 7 -4 0 0Z"
    drawn = shape(d, "hair_1", flat("M0 0C7 -4 7 -12 0 -17Z", "roof_edge"))
    ear = band("M32 60V20", "roof_edge", 2)
    for y in (49, 37, 25):
        for side in (-1, 1):
            ear += grain.format(x=32 + side * 3, y=y, turn=side * 42, drawn=drawn)
    return ear + grain.format(x=32, y=21, turn=0, drawn=drawn)


def fish() -> str:
    tail = shape("M42 32 58 19C55 28 55 36 58 45Z", "clothes_cool-dark")
    body = "M5 33C12 17 34 14 47 32C34 50 12 48 5 33Z"
    belly = flat("M6 35C16 40 34 40 46 33C34 49 12 47 6 35Z", "clothes_cool-light")
    eye = f'<circle cx="16" cy="30" r="2.600" fill="{C["ink"]}"/>'
    return (
        tail
        + shape("M22 20C27 12 34 12 38 16L36 23Z", "clothes_cool-dark")
        + shape(body, "clothes_cool", belly)
        + ink("M24 24C28 29 28 36 24 41")
        + eye
    )


def basket() -> str:
    berries = apple(21, 26, 7) + apple(43, 26, 7) + shape(disc(32, 23, 7), "leaf")
    body = "M8 30H56L49 55H15Z"
    weave = ink("M11 38.500H53M13 47H51M22 30 25 55M32 30V55M42 30 39 55")
    return (
        band("M12 30C12 2 52 2 52 30", "roof_edge", 3)
        + berries
        + shape(body, "path", flat("M50 30H56L49 55H43Z", "path-dark"))
        + weave
    )


def heart() -> str:
    d = "M32 56C10 42 5 31 7 21C10 9 26 8 32 20C38 8 54 9 57 21C59 31 54 42 32 56Z"
    return shape(d, "clothes_warm", flat("M13 24C14 17 19 15 23 16C18 18 16 22 16 27Z", "clothes_warm-light")) + leaf(
        32, 49, 0, 0.68
    )


def book() -> str:
    cover = shape("M4 16H60V54H4Z", "brick")
    left = shape("M32 18C25 11 14 11 8 13V48C14 46 25 46 32 52Z", "paper")
    right = shape("M32 18C39 11 50 11 56 13V48C50 46 39 46 32 52Z", "paper-light")
    return (
        cover
        + left
        + right
        + ink("M14 22C19 21 23 22 26 24M14 31C19 30 23 31 26 33M38 24C41 22 45 21 50 22M38 33C41 31 45 30 50 31")
    )


def anvil() -> str:
    top = "M4 18H20V14H58V24C48 25 43 30 42 36H46V41H22V36C21 28 8 30 4 18Z"
    block = shape("M14 44H50V57H14Z", "timber") + ink("M26 44V57M39 44V57")
    return block + shape(top, "stone-dark", flat("M20 14H58V19H20Z", "stone-light"))


def sprout() -> str:
    ground = shape("M8 56C14 46 50 46 56 56Z", "timber")
    return (
        band("M32 50C32 42 32 36 32 30", "leaf", 3)
        + leaf(32, 34, -58, 0.86, "grass")
        + leaf(32, 30, 44, 0.86, "grass")
        + ground
    )


def sunflower() -> str:
    petals = ""
    d = "M0 -11C-8 -17 -7 -25 0 -29C7 -25 8 -17 0 -11Z"
    for i in range(10):
        petals += f'<g transform="translate(32 32) rotate({i * 36})">{shape(d, "lamplight")}</g>'
    seeds = ink("M28 29h.1M36 29h.1M32 34h.1M27 36h.1M37 36h.1")
    return petals + shape(disc(32, 32, 12.5), "plank") + seeds


def maple() -> str:
    half = [(32, 6), (37, 17), (45, 12), (44, 24), (57, 22), (52, 31), (59, 36), (46, 41), (47, 48), (34, 45)]
    d = poly(*half, *[(64 - x, y) for x, y in reversed(half[1:])])
    side = flat(poly(*half, (32, 45)), "autumn-dark")
    return (
        band("M32 44C32 51 34 55 37 59", "timber", 2)
        + shape(d, "autumn", side)
        + ink("M32 45V20M32 38 44 30M32 38 20 30")
    )


def bolt() -> str:
    return shape("M34 34H24L18 48H27L22 61L43 43H33Z", "lamplight")


def drops(*places: tuple[float, float]) -> str:
    return "".join(
        shape(
            f"M{x} {y}C{x + 7} {y + 9} {x + 4} {y + 14} {x} {y + 14}C{x - 4} {y + 14} {x - 7} {y + 9} {x} {y}Z",
            "clothes_cool-light",
        )
        for x, y in places
    )


def dry() -> str:
    ground = shape("M4 44H60V58H4Z", "path", flat("M4 52H60V58H4Z", "path-dark"))
    return sun(32, 23, 7, 8) + ground + ink("M18 44 22 50 17 58M22 50H31L36 44M31 50 35 58M46 44 44 51 52 58")


def morning() -> str:
    beams = ""
    for a in (0.35, 0.96, math.pi / 2, math.pi - 0.96, math.pi - 0.35):
        near, far = ((32 + r * math.cos(a), 44 - r * math.sin(a)) for r in (22, 29))
        beams += f"M{near[0]:.1f} {near[1]:.1f}L{far[0]:.1f} {far[1]:.1f}"
    half = shape("M16 44A16 16 0 0 1 48 44Z", "lamplight")
    return band(beams, "lamplight", 2.4) + half + shape("M4 44H60V54C44 58 20 58 4 54Z", "grass")


def next_season() -> str:
    """The four seasons in a circle."""
    whole = ""
    for i, paint in enumerate(("sky", "grass", "lamplight", "autumn")):
        whole += f'<g transform="rotate({i * 90 - 90} 32 32)">{shape("M32 32V6A26 26 0 0 1 58 32Z", paint)}</g>'
    return whole + shape(disc(32, 32, 8), "paper")


def days() -> str:
    page = shape("M9 13H55V57H9Z", "paper-light")
    top = shape("M9 13H55V25H9Z", "clothes_warm")
    dots = ink("M20 35h.1M32 35h.1M44 35h.1M20 46h.1M32 46h.1M44 46h.1", 'style="stroke-width:5.5"')
    return page + top + band("M21 8V17M43 8V17", "stone", 2.4) + dots


def clay() -> str:
    big = shape(
        "M8 45C6 32 18 20 31 20C46 20 58 32 56 45C54 55 11 55 8 45Z",
        "clay",
        flat("M44 25C54 31 58 41 55 47C52 53 40 53 32 53C44 46 48 36 44 25Z", "clay-dark"),
    )
    return (
        big
        + ink("M19 34C23 29 28 28 33 29M17 42C20 39 23 38 27 38")
        + shape("M36 13C36 7 50 7 51 14C52 21 38 22 36 13Z", "clay-light")
    )


# --- What the god does ---------------------------------------------------------------------------


def gift(*inside: str) -> str:
    """Something that looks out of the crate that the god sends, with its red ribbon."""
    crate = shape("M8 35H56V59H8Z", "path", flat("M9.500 48H54.500V57.500H9.500Z", "path-dark"))
    rim = shape("M4 31H60V40H4Z", "path-light")
    ribbon = shape("M27 31H37V59H27Z", "clothes_warm", flat("M33 32.500H35.500V57.500H33Z", "clothes_warm-dark"))
    return "".join(inside) + crate + rim + ribbon


def from_above(*under: str) -> str:
    """The sun stands over whatever is blessed."""
    beams = ""
    for a in (0.30, 0.94, math.pi / 2, math.pi - 0.94, math.pi - 0.30):
        near, far = ((32 + r * math.cos(a), 5 + r * math.sin(a)) for r in (15.5, 21))
        beams += f"M{near[0]:.1f} {near[1]:.1f}L{far[0]:.1f} {far[1]:.1f}"
    return band(beams, "lamplight", 2.4) + shape("M21 4A11 11 0 0 0 43 4Z", "lamplight") + "".join(under)


def spark(x: float, y: float, r: float) -> str:
    """A small light with four points."""
    n = r * 0.36
    d = f"M{x:g} {y - r:g}L{x + n:g} {y - n:g}L{x + r:g} {y:g}L{x + n:g} {y + n:g}L{x:g} {y + r:g}"
    return shape(d + f"L{x - n:g} {y + n:g}L{x - r:g} {y:g}L{x - n:g} {y - n:g}Z", "lamplight")


def ears() -> str:
    """Three ears of wheat on their field."""
    stalks = ""
    for x, top, turn in ((14, 30, -14), (50, 30, 14), (32, 32, 0)):
        d = "M0 22C-9 16 -9 3 0 -6C9 3 9 16 0 22Z"
        ear = shape(d, "hair_1", flat("M0 22C9 16 9 3 0 -6Z", "roof_edge")) + ink("M-5 9 0 14 5 9")
        stem = band("M0 27V22", "leaf", 2)
        stalks += f'<g transform="translate({x} {top}) rotate({turn} 0 24)">{stem}{ear}</g>'
    return stalks + shape("M4 61C10 53 54 53 60 61Z", "timber")


def frame() -> str:
    """A house that's only beams yet."""
    behind = band("M16 57V41M48 57V41M32 57V34", "path", 3.4)
    roof = band("M9 45 32 29 55 45", "path", 4)
    return behind + band("M16 47H48", "path", 3.4) + roof + shape("M7 56H57V61H7Z", "stone")


def healed() -> str:
    d = "M32 60C15 49 11 41 13 33C15 25 27 24 32 33C37 24 49 25 51 33C53 41 49 49 32 60Z"
    shine = flat("M17 36C17 31 21 29 24 30C21 31 19.500 34 19.500 38Z", "clothes_warm-light")
    return shape(d, "clothes_warm", shine)


def bow() -> str:
    """The sky's lights over the hills: an omen."""
    curtains = ""
    for x, low, paint in ((11, 41, "lamplight"), (26, 44, "clothes_warm-light"), (41, 41, "clothes_cool-light")):
        d = f"M{x} {low}C{x + 5} 32 {x - 4} 25 {x + 2} 15L{x + 11} 15C{x + 6} 25 {x + 14} 32 {x + 9} {low}Z"
        curtains += flat(d, paint)
    hills = flat(
        "M6.500 43C16 36 25 39 32 44C41 36 50 37 57.500 43C53 54 43 59.500 32 59.500C21 59.500 11 54 6.500 43Z",
        "leaf-dark",
    )
    edge = ink("M6.500 43C16 36 25 39 32 44C41 36 50 37 57.500 43") + ink(disc(32, 32, 28))
    return flat(disc(32, 32, 28), "night") + curtains + hills + edge


def arrow(top: float, points_up: bool) -> str:
    """Which way the land goes. It's 26 high."""
    d = poly((32, 0), (46, 14), (37.5, 14), (37.5, 26), (26.5, 26), (26.5, 14), (18, 14))
    turn = "" if points_up else " rotate(180 32 13)"
    return f'<g transform="translate(0 {top:g}){turn}">{shape(d, "lamplight")}</g>'


def land(top: str, inner: str) -> str:
    """A slice of the island: grass on earth. `top` is the ground's line, and `inner` the same, lower down."""
    earth = shape(f"M4 60V46{top}V60Z", "path", flat(f"M5.500 58.500V54{inner}V58.500Z", "path-dark"))
    return earth + band(f"M4 46{top}", "leaf", 5)


def raised() -> str:
    hill = land("C17 46 17 32 32 32C47 32 47 46 60 46", "C19 54 20 45 32 45C44 45 45 54 58.500 54")
    return hill + arrow(1, True)


def lowered() -> str:
    d = "C17 37 17 51 32 51C47 51 47 37 60 37"
    hollow = shape(
        f"M4 60V37{d}V60Z",
        "path",
        flat("M5.500 58.500V52C20 52 22 57 32 57C42 57 44 52 58.500 52V58.500Z", "path-dark"),
    )
    return hollow + band(f"M4 37{d}", "leaf", 5) + arrow(15, False)


def fir(x: float, foot: float, size: float) -> str:
    trunk = shape("M-3.500 -10H3.500V0H-3.500Z", "timber")
    lower = shape("M0 -34L15 -8H-15Z", "leaf", flat("M0 -32L13 -9.500H4Z", "leaf-dark"))
    upper = shape("M0 -47L11 -25H-11Z", "leaf", flat("M0 -44L9 -26.500H3Z", "leaf-dark"))
    return f'<g transform="translate({x:g} {foot:g}) scale({size:g})">{trunk}{lower}{upper}</g>'


def grove() -> str:
    """Trees that have just come out of the ground."""
    trees = fir(14, 54, 0.72) + fir(50, 54, 0.72) + fir(32, 57, 0.94)
    ground = shape("M4 58C14 50 50 50 60 58V60H4Z", "leaf")
    return trees + ground + spark(8, 13, 6.5) + spark(56, 13, 6.5)


def stream() -> str:
    """Water that springs up on a hill and winds down to whoever looks."""
    hill = "M4 60C3 34 15 13 32 13C49 13 61 34 60 60Z"
    shade = flat("M58.500 58.500C59 36 49 16 35 14.500C46 24 50 40 49 58.500Z", "leaf-dark")
    run = "M30 22C39 24 40 29 31 32C20 36 18 41 29 45C36 48 27 54 19 60"
    run += "H48C52 50 47 44 38 40C33 37 47 36 47 29C47 23 39 19 32 19Z"
    glint = flat(
        "M25 37.500C22 39.500 23 41.500 29 43C35 45 38 48 37 52C40 47 36 42.500 30 41C26 40 25 39 25 37.500Z",
        "clothes_cool-light",
    )
    return shape(hill, "leaf", shade) + shape(run, "clothes_cool", glint) + spark(32, 10, 7)


def dreaming() -> str:
    moon = "M36 6C25 9 21 20 26 28C31 36 43 37 49 29C39 31 31 20 36 6Z"
    return shape(moon, "lamplight") + spark(53, 13, 8) + cloud("snow", "sky", 60)


ICONS = {
    # Named after the files in content/powers.
    "powers": {
        "gift_food": lambda: gift(loaf(3, 4, 0.72), apple(46, 22, 10)),
        "gift_wood": lambda: gift(
            moved(2, 8, 0.94, log_end(18, 20)), moved(2, 8, 0.94, log_end(45, 20)), log_end(32, 15)
        ),
        "gift_stone": lambda: gift(moved(10, -2, 0.72, stone_shape())),
        "gift_tools": lambda: gift(moved(-3, 3, 0.74, turned(-22, hammer())), moved(16, 3, 0.74, turned(20, axe()))),
        "bless_field": lambda: from_above(ears()),
        "bless_building": lambda: from_above(frame()),
        "heal": lambda: from_above(healed(), spark(9, 24, 7.5), spark(56, 22, 6.5)),
        "bring_rain": lambda: sun(43, 22, 6) + cloud("rain-light", "rain", 43) + drops((17, 46), (32, 49), (46, 46)),
        "clear_sky": lambda: moved(8, 1, 0.9, sun(32, 26, 11)) + moved(0, 22, 0.62, cloud("snow", "sky", 60)),
        "calm_storm": lambda: (
            cloud("rain", "rain-dark", 38)
            + band(
                "M8 48C14 43 20 43 26 48C32 53 38 53 44 48C49 44 53 44 57 47M16 58C21 54 26 54 31 58C36 61 41 61 46 57",
                "clothes_cool-light",
                3,
            )
        ),
        "raise_land": raised,
        "lower_land": lowered,
        "plant_forest": grove,
        "carve_stream": stream,
        "omen": bow,
        "dream": dreaming,
    },
    "items": {
        "food": lambda: loaf(2, 12, 0.82) + apple(43, 41, 12.5) + leaf(45, 27, 62, 0.42),
        "wood": lambda: log_end(18, 43) + log_end(46, 43) + log_end(32, 20),
        "stone": stone_shape,
        "tool": lambda: smaller(turned(-42, hammer()) + turned(42, axe())),
        "clay": clay,
        "fibre": fibre,
        "ore": lambda: (
            stone_shape()
            + shape(disc(23, 38, 5.5), "orange")
            + shape(disc(38, 42, 4.5), "orange")
            + shape(disc(35, 26, 4), "orange")
        ),
        "lamp_oil": oil,
    },
    "jobs": {
        "builder": lambda: turned(35, hammer()),
        "farmer": wheat,
        "fisher": lambda: turned(-18, fish()),
        "gatherer": basket,
        "healer": heart,
        "scholar": book,
        "stonecutter": lambda: turned(35, pick()),
        "toolmaker": anvil,
        "woodcutter": lambda: smaller(turned(35, axe()), 0.94),
        "baker": lambda: (
            loaf(2, 15, 1.0) + ink("M20 24C16 18 24 14 20 7M32 22C28 16 36 12 32 5M44 24C40 18 48 14 44 7")
        ),
    },
    "seasons": {"spring": sprout, "summer": sunflower, "autumn": maple, "winter": lambda: flake(32, 32, 25, 4)},
    "weather": {
        "clear": lambda: sun(32, 32, 13),
        "cloudy": lambda: sun(40, 24, 8) + cloud("snow", "sky", 52),
        "clear_night": lambda: moon(30, 32, 20) + star(49, 20, 4) + star(51, 42, 3),
        "cloudy_night": lambda: moon(42, 22, 14) + cloud("snow", "sky", 52),
        "rain": lambda: cloud("rain-light", "rain", 38) + drops((19, 43), (33, 47), (46, 43)),
        "storm": lambda: cloud("rain", "rain-dark", 38) + bolt() + drops((49, 43)),
        "snow": lambda: cloud("snow", "sky", 36) + flake(18, 49, 7, 2) + flake(34, 53, 7, 2) + flake(49, 48, 7, 2),
        "drought": dry,
    },
    "answers": {
        "yes": lambda: band("M12 34 26 48 53 16", "leaf", 8),
        "no": lambda: band("M15 15 49 49M49 15 15 49", "clothes_warm", 8),
        # For on a green and a red button.
        "yes_light": lambda: band("M12 34 26 48 53 16", "paper", 8),
        "no_light": lambda: band("M15 15 49 49M49 15 15 49", "paper", 8),
    },
    "speeds": {
        "idle": lambda: band("M22 14V50M42 14V50", "amber", 8),
        "normal": lambda: play(19, "grass"),
        "fast": lambda: play(6, "roof") + play(29, "roof"),
        "until_morning": morning,
        "until_season": next_season,
        "days": days,
    },
}


# --- The frames ----------------------------------------------------------------------------------


def rough(wide: float, high: float, inset: float, round_: float, wave: float, seed: int) -> str:
    """A rounded rectangle whose edges aren't quite straight, like paper torn along a ruler. Near the
    corners only, so the part between them can stretch."""
    draw = random.Random(seed)
    points = []
    for corner, (x, y) in enumerate(((1, 0), (1, 1), (0, 1), (0, 0))):
        middle = (
            inset + round_ if not x else wide - inset - round_,
            inset + round_ if not y else high - inset - round_,
        )
        for step in range(5):
            a = math.pi / 2 * (corner - 1 + step / 4)
            r = round_ + draw.uniform(-wave, wave) * (0 < step < 4)
            points.append((middle[0] + r * math.cos(a), middle[1] + r * math.sin(a)))
    middles = [((a[0] + b[0]) / 2, (a[1] + b[1]) / 2) for a, b in zip(points, points[1:] + points[:1], strict=True)]
    d = f"M{middles[-1][0]:.1f} {middles[-1][1]:.1f}"
    for point, middle in zip(points, middles, strict=True):
        d += f"Q{point[0]:.1f} {point[1]:.1f} {middle[0]:.1f} {middle[1]:.1f}"
    return d + "Z"


def box(x: float, y: float, wide: float, high: float, r: float) -> str:
    return (
        f"M{x + r:g} {y:g}H{x + wide - r:g}q{r:g} 0 {r:g} {r:g}V{y + high - r:g}q0 {r:g} {-r:g} {r:g}"
        f"H{x + r:g}q{-r:g} 0 {-r:g} {-r:g}V{y + r:g}q0 {-r:g} {r:g} {-r:g}Z"
    )


def shadow(d: str, down: float = 4) -> str:
    """Soft, by a few wide and very thin lines on top of each other."""
    layers = "".join(f'<path d="{d}" stroke-width="{w}"/>' for w in (2, 5, 8, 11))
    dark = C["dark_wood"]
    look = f'fill="{dark}" fill-opacity="0.10" stroke="{dark}" stroke-opacity="0.09"'
    return f'<g transform="translate(0 {down})" {look}>{layers}</g>'


def paper() -> str:
    d = rough(112, 112, 9, 11, 1.6, 3)
    inner = box(17, 17, 78, 78, 6)
    line = f'<path d="{inner}" fill="none" stroke="{C["ink"]}" stroke-width="2" stroke-opacity="0.55"/>'
    edge = f'<path d="{d}" fill="none" stroke="{C["path-dark"]}" stroke-width="2"/>'
    return shadow(d) + flat(d, "path") + flat(rough(112, 112, 11.5, 10, 1.6, 4), "paper") + edge + line


def note() -> str:
    """A slip of paper with one corner turned up."""
    d = "M10 8H86V72L70 88H10Z"
    fold = shape("M86 72H73C71 72 70 73 70 75V88Z", "path").replace(
        f'stroke-width="{LINE}"', 'stroke-width="2" stroke-opacity="0.550"'
    )
    edge = f'<path d="{d}" fill="none" stroke="{C["ink"]}" stroke-width="2" stroke-opacity="0.55"/>'
    return shadow(d) + flat(d, "paper") + edge + fold


def grain(x: float, y: float, wide: float, count: int, step: float, seed: int, paint: str, strong: float = 0.7) -> str:
    draw = random.Random(seed)
    lines = ""
    for i in range(count):
        at = y + (i + 0.5) * step + draw.uniform(-1, 1)
        lines += f"M{x} {at:.1f}H{x + wide}"
    return f'<path d="{lines}" fill="none" stroke="{C[paint]}" stroke-width="1.5" stroke-opacity="{strong}"/>'


def gleam(d: str, paint: str, wide: float = 2, strong: float = 1.0) -> str:
    """Light along an edge."""
    look = f'stroke="{C[paint]}" stroke-width="{wide}" stroke-opacity="{strong}"'
    return f'<path d="{d}" fill="none" {look}/>'


def nail(x: float, y: float) -> str:
    return flat(disc(x, y, 3.2), "dark_wood") + flat(disc(x - 0.8, y - 0.8, 1.1), "stone-light")


def board() -> str:
    """A notice board: planks in a frame of beams."""
    d = box(8, 8, 112, 112, 8)
    planks = flat(box(20, 20, 88, 88, 0), "plank")
    for y in (48, 80):
        planks += f'<path d="M20 {y}H108" stroke="{C["timber"]}" stroke-width="2"/>'
    planks += grain(20, 56, 88, 1, 14, 5, "timber", 0.25) + grain(20, 84, 88, 1, 6, 6, "timber", 0.25)
    beams = flat(d + box(26, 26, 76, 76, 3), "timber", 'fill-rule="evenodd"')
    shine = f'<path d="M14 12.500H114" stroke="{C["plank"]}" stroke-width="2" stroke-opacity="0.7"/>'
    dark = f'<path d="M26 28H102" stroke="{C["dark_wood"]}" stroke-width="4" stroke-opacity="0.350"/>'
    line = f'<path d="{d}{box(26, 26, 76, 76, 3)}" fill="none" stroke="{C["ink"]}" stroke-width="2"/>'
    return (
        shadow(d) + planks + dark + beams + shine + line + nail(17, 17) + nail(111, 17) + nail(17, 111) + nail(111, 111)
    )


def sign() -> str:
    """A wooden sign for one line, like the time and the weather."""
    d = "M20 8H108L118 18V46L108 56H20L10 46V18Z"
    lines = grain(22, 10, 84, 3, 15, 9, "dark_wood")
    shine = f'<path d="M21 11.500H107" stroke="{C["plank"]}" stroke-width="2"/>'
    edge = f'<path d="{d}" fill="none" stroke="{C["ink"]}" stroke-width="2"/>'
    return shadow(d) + flat(d, "timber") + lines + shine + edge + nail(20, 32) + nail(108, 32)


def button(paint: str, state: str) -> str:
    low = 3 if state == "down" else 0
    if state == "off":
        side, top, dark = "stone-dark", "stone", 0.5
    else:
        side, top, dark = f"{paint}-dark", paint if state != "over" else f"{paint}-warm", 1.0
    foot = (
        flat(box(5, 9, 54, 42, 10), side)
        + f'<path d="{box(5, 9, 54, 42, 10)}" fill="none" stroke="{C["ink"]}" stroke-width="2"/>'
    )
    face = box(5, 5 + low, 54, 40, 10)
    line = f'<path d="{face}" fill="none" stroke="{C["ink"]}" stroke-width="2"/>'
    shine = gleam(f"M14 {8.5 + low}H50", f"{paint}-light" if state != "off" else "stone-light")
    return f'<g opacity="{dark}">{foot}{flat(face, top)}{shine}{line}</g>'


def ribbon() -> str:
    """For a title. The tails and the folds stay, the middle stretches."""
    red, dark = "clothes_warm", "clothes_warm-dark"
    tails = shape("M4 18H34V50H4L13 34Z", dark) + shape("M156 18H126V50H156L147 34Z", dark)
    folds = shape("M22 42H34V50Z", "brick-dark") + shape("M138 42H126V50Z", "brick-dark")
    middle = "M22 8H138V42H22Z"
    line = (
        f'<path d="M22 13H138M22 37H138" stroke="{C["clothes_warm-light"]}" stroke-width="1.5" stroke-opacity="0.8"/>'
    )
    return (tails + folds + shape(middle, red, line)).replace(f'stroke-width="{LINE}"', 'stroke-width="2"')


def seal() -> str:
    """Wax with the god's sign in it, the same small sun as on the gifts."""
    draw = random.Random(12)
    points = []
    for i in range(18):
        a = math.tau * i / 18
        r = 40 + draw.uniform(-2.5, 3.5) * (1 if i % 2 else -0.6)
        points.append((48 + r * math.cos(a), 48 + r * math.sin(a)))
    middles = [((a[0] + b[0]) / 2, (a[1] + b[1]) / 2) for a, b in zip(points, points[1:] + points[:1], strict=True)]
    d = f"M{middles[-1][0]:.1f} {middles[-1][1]:.1f}"
    for point, middle in zip(points, middles, strict=True):
        d += f"Q{point[0]:.1f} {point[1]:.1f} {middle[0]:.1f} {middle[1]:.1f}"
    d += "Z"
    ring = f'<path d="{disc(48, 48, 27)}" fill="{C["clothes_warm-dark"]}"/>'
    stamp = f'<path d="{rays(48, 48, 14, 21, 8)}" stroke="{C["clothes_warm-light"]}" stroke-width="4"/>'
    stamp += flat(disc(48, 48, 9.5), "clothes_warm-light")
    shine = gleam("M19 38C22 28 28 22 37 18", "clothes_warm-light", 3, 0.8)
    return shadow(d, 2) + shape(d, "clothes_warm", ring, stamp, shine).replace(
        f'stroke-width="{LINE}"', 'stroke-width="2"'
    )


def ring() -> str:
    """Round a portrait. The middle is open."""
    hole = disc(80, 80, 60)
    outer = disc(80, 80, 73)
    wood = flat(outer + hole, "timber", 'fill-rule="evenodd"')
    shine = gleam("M24 52A62 62 0 0 1 80 11.5", "plank", 3)
    line = f'<path d="{outer}{hole}" fill="none" stroke="{C["ink"]}" stroke-width="2"/>'
    leaves = "".join(leaf(80 + side * 4, 151, side * turn, 0.62) for side in (-1, 1) for turn in (100, 64))
    return wood + shine + line + leaves + apple(80, 147, 6.5)


def behind() -> str:
    """What's behind a face, a bit of sky and hill, as big as the hole in the ring."""
    clip = f'<clipPath id="round"><path d="{disc(64, 64, 64)}"/></clipPath>'
    hills = flat("M0 78C32 60 56 70 80 66C100 62 116 54 128 58V128H0Z", "grass-light")
    hills += flat("M0 94C32 80 72 92 128 76V128H0Z", "grass")
    return f'<defs>{clip}</defs><g clip-path="url(#round)">{flat("M0 0H128V128H0Z", "sky-light")}{hills}</g>'


def field() -> str:
    """Where text is typed."""
    d = box(3, 3, 58, 42, 7)
    dip = f'<path d="M9 7H55" stroke="{C["path-dark"]}" stroke-width="3" stroke-opacity="0.8"/>'
    return flat(d, "paper-light") + dip + f'<path d="{d}" fill="none" stroke="{C["ink"]}" stroke-width="2"/>'


def rule() -> str:
    """A line between two parts of a page."""
    ends = flat(disc(6, 6, 3), "ink") + flat(disc(58, 6, 3), "ink")
    return ends + f'<path d="M6 6H58" stroke="{C["ink"]}" stroke-width="2"/>'


def blossom(x: float, y: float, size: float) -> str:
    """Five round petals, like on a cherry tree."""
    petal = shape("M0 -4C-13 -10 -12 -27 -3 -28L0 -25L3 -28C12 -27 13 -10 0 -4Z", "blossom")
    petals = "".join(f'<g transform="rotate({i * 72})">{petal}</g>' for i in range(5))
    middle = shape(disc(0, 0, 6), "lamplight")
    return f'<g transform="translate({x:g} {y:g}) scale({size:g})">{petals}{middle}</g>'


def berries(x: float, y: float, r: float = 6) -> str:
    drawn = ""
    for dx, dy in ((-0.9, 0.3), (0.9, 0.1), (0.0, 1.5)):
        at = (x + dx * r, y + dy * r)
        shine = flat(disc(at[0] - r * 0.3, at[1] - r * 0.3, r * 0.25), "clothes_warm-light")
        drawn += shape(disc(*at, r), "clothes_warm", shine)
    return drawn


def twig(x: float, y: float, turn: float, size: float) -> str:
    """A piece of a fir's branch, that grows from a point."""
    needles = "".join(f"M0 {-y}L{side * (15 - y * 0.2):.1f} {-y - 9}" for y in range(4, 44, 6) for side in (-1, 1))
    thick = f'<path d="{needles}M0 0V-52" stroke="{C["ink"]}" stroke-width="8"/>'
    green = f'<path d="{needles}M0 -40V-52" stroke="{C["leaf"]}" stroke-width="4.5"/>'
    wood = f'<path d="M0 0V-42" stroke="{C["timber"]}" stroke-width="3"/>'
    return f'<g transform="translate({x:g} {y:g}) rotate({turn:g}) scale({size:g})">{thick}{green}{wood}</g>'


# The photo's corner in the drawing below. The photo is to the right of it and under it.
PHOTO_CORNER = 76


def photo_corner(season: str) -> str:
    """What grows round the upper left corner of a photo. Mirrored it fits the others."""
    c = PHOTO_CORNER
    along = [(c + 28, 62, 1), (c + 66, 72, -1), (c + 104, 60, 1), (c + 138, 70, -1)]
    drawn = ""
    for upright in (False, True):
        way = f"M{c - 6} {c - 6}C{c + 30} {c - 26} {c + 58} {c + 8} {c + 92} {c - 10}"
        way += f"S{c + 140} {c - 14} {c + 158} {c - 6}"
        arm = band(way, "timber" if season == "winter" else "leaf-dark", 3)
        for i, (x, y, side) in enumerate(along):
            size = 1.0 - i * 0.12
            if season == "winter":
                arm += twig(x - 14, y + 4, 90 - side * 32, size * 0.95)
            else:
                paint = ("autumn", "lamplight")[i % 2] if season == "autumn" else ("leaf", "grass")[i % 2]
                arm += leaf(x - 8, y + 4, 90 - side * 48, size * 0.95, paint)
            if season == "spring" and i in (1, 3):
                arm += blossom(x + 8, y - 6 * side, 0.52)
            if season in ("autumn", "winter") and i in (1, 3):
                arm += berries(x - 10, y + 2, 5.5)
            if season == "summer" and i == 2:
                arm += moved(x - 16, y - 22, 0.62, sunflower())
        drawn += f'<g transform="matrix(0 1 1 0 0 0)">{arm}</g>' if upright else arm
    if season == "spring":
        drawn += blossom(c - 22, c + 6, 0.8) + blossom(c + 8, c - 22, 0.7) + blossom(c - 6, c - 4, 1.15)
    elif season == "summer":
        drawn += moved(c - 58, c - 58, 1.65, sunflower())
    elif season == "autumn":
        drawn += moved(c - 58, c - 32, 1.0, turned(-60, maple())) + moved(c - 40, c - 58, 1.25, turned(24, maple()))
    else:
        for turn in (-45, -88, -2, 135):
            drawn += twig(c - 6, c - 6, turn, 0.95)
        drawn += berries(c - 6, c - 10, 9)
    return drawn


def photo_seal() -> str:
    """The seal on two ends of ribbon, for the lower right corner of a photo."""
    tails = shape("M66 84L40 168L58 160L70 174L92 90Z", "clothes_warm-dark")
    tails += shape("M78 88L92 176L106 164L122 170L104 84Z", "clothes_warm")
    return tails + moved(10, 0, 1.5, seal())


def other() -> str:
    """For whatever has no icon of its own yet: a plain sack."""
    bag = "M24 22C10 32 6 46 12 54C18 59 46 59 52 54C58 46 54 32 40 22Z"
    top = shape("M22 8C27 12 37 12 42 8L39 21H25Z", "wall_shaded")
    return shape(
        bag, "wall_shaded", flat("M42 25C52 34 56 46 51 53C48 57 40 57 34 57C46 50 48 38 42 25Z", "path-dark")
    ) + (top + band("M24 22H40", "timber", 2.4))


def pin() -> str:
    shine = flat(disc(12.5, 10.5, 2.2), "clothes_warm-light")
    under = flat(disc(18, 19, 7), "ink", 'fill-opacity="0.250"')
    return (under + shape(disc(15, 14, 8), "clothes_warm", shine)).replace(f'stroke-width="{LINE}"', 'stroke-width="2"')


C |= {
    "plank": mix("path", "timber", 0.52),
    "wood": mix("path", "timber", 0.25),
    "yes": mix("leaf", "sage", 0.25),
    "no": mix("clothes_warm", "brick", 0.5),
}
for name in ("wood", "yes", "no"):
    C |= {
        f"{name}-dark": mix(name, "ink", 0.35),
        f"{name}-light": mix(name, "snow", 0.4),
        f"{name}-warm": mix(name, "lamplight", 0.3),
    }

# How it's drawn, how big, and what stays as it is when it stretches: left, top, right, bottom.
# Then how far away from the edge the things in it begin.
FRAMES = {
    "paper": (paper, (112, 112), (26, 26, 26, 26), (28, 26, 28, 28)),
    "note": (note, (96, 96), (18, 16, 30, 30), (20, 18, 20, 22)),
    "board": (board, (128, 128), (30, 32, 30, 32), (38, 38, 38, 38)),
    "sign": (sign, (128, 64), (28, 20, 28, 20), (34, 13, 34, 11)),
    "ribbon": (ribbon, (160, 56), (40, 0, 40, 0), (46, 10, 46, 13)),
    "field": (field, (64, 48), (12, 12, 12, 12), (14, 8, 14, 8)),
    "rule": (rule, (64, 12), (12, 0, 12, 0), (0, 0, 0, 0)),
}
for kind, paint in (("button", "wood"), ("button_yes", "yes"), ("button_no", "no")):
    for state in ("", "over", "down", "off"):
        inside = (16, 11, 16, 13) if state == "down" else (16, 8, 16, 16)
        FRAMES["_".join(filter(None, (kind, state)))] = (
            lambda paint=paint, state=state: button(paint, state),
            (64, 56),
            (16, 16, 16, 18),
            inside,
        )
# These don't stretch.
PARTS = {
    "other": (other, (64, 64)),
    "seal": (seal, (96, 96)),
    "pin": (pin, (30, 30)),
    "ring": (ring, (160, 164)),
    "behind": (behind, (128, 128)),
    "photo_seal": (photo_seal, (164, 180)),
}
for season in ("spring", "summer", "autumn", "winter"):
    PARTS[f"photo_{season}"] = (lambda season=season: photo_corner(season), (244, 244))


def picture(drawn: str, wide: int, high: int) -> str:
    drawn = drawn.replace("/><", "/>\n<")
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{wide}" height="{high}" viewBox="0 0 {wide} {high}" '
        f'stroke-linecap="round" stroke-linejoin="round" fill="none">\n{drawn}\n</svg>\n'
    )


def pictures() -> dict[str, str]:
    """Every file this makes, and what's in it."""
    files = {}
    for kind, icons in ICONS.items():
        for name, drawn in icons.items():
            files[f"{kind}/{name}.svg"] = picture(drawn(), 64, 64)
    for name, (drawn, size, *_) in {**FRAMES, **PARTS}.items():
        files[f"frames/{name}.svg"] = picture(drawn(), *size)
    about = {name: {"keeps": list(keeps), "inside": list(inside)} for name, (_, _, keeps, inside) in FRAMES.items()}
    # Its planks repeat. If they stretched, they'd smear.
    about["board"]["repeats"] = True
    files["frames.json"] = json.dumps(about, indent=2) + "\n"
    return files


if __name__ == "__main__":
    for name, text in pictures().items():
        path = HERE / name
        path.parent.mkdir(exist_ok=True)
        path.write_text(text, encoding="utf-8", newline="\n")
    print(f"drew {len(pictures())} files")

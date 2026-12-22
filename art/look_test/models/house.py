"""Homes: small thatched cottages, no two the same.

blender --background --factory-startup --python models/house.py -- <folder> [first] [last]

House 1 is `house.glb`, the others are `house_02.glb` and so on. A house's number is all
it takes to make it again.
"""

import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import kit
import shell as parts

BUDGET = (25000, 6000, 1500)


def plan(number: int) -> dict:
    """What sets one house apart from the next."""
    if number == 1:
        return {
            "shell": parts.Shell(left=2.25, right=2.25, ridge=4.45),
            "frame": "braced",
            "door": "clothes_cool",
            "shutters": "clothes_cool",
            "chimney": (1.15, 0.85, 1.0),
            "windows": [(1, -0.95, 0.86, 0.84), (1, 1.0, 1.10, 0.62), (-1, 0.0, 0.90, 0.80)],
            "marks": [("crack", 1.05, 1.92, 0.5), ("hole", 1.62, 0.76, 1.0), ("patch", -1.50, 1.12, 1.0)]
            + [("crack", -1.18, 0.95, 0.4), ("crack", -0.55, 2.90, 0.3)],
            "moss": 40,
        }
    draw = random.Random(number * 7919)
    # A third of them have a side where the roof runs on down over a low wing.
    wing = draw.choice([0, 0, -1, 1])
    half = draw.uniform(1.95, 2.5) if wing == 0 else draw.uniform(1.85, 2.05)
    far = half + draw.uniform(0.75, 0.95)
    paints = ["clothes_cool", "clothes_warm", "green", "path", "dark_wood", "clothes_cool"]
    door = draw.choice(paints[:5])
    shell = parts.Shell(
        left=far if wing < 0 else half,
        right=far if wing > 0 else half,
        depth=draw.uniform(3.7, 4.1),
        ridge=half + draw.uniform(2.05, 2.25),
        crooked=draw.uniform(0.6, 1.25),
    )
    windows = []
    for side in (-1, 1):
        if side == wing:
            continue
        y = draw.uniform(-1.0, -0.8)
        big = draw.uniform(0.74, 0.86)
        windows.append((side, y, 0.88, big))
        if draw.random() < 0.6:
            windows.append((side, -y + draw.uniform(-0.1, 0.1), 1.0, draw.uniform(0.60, 0.72)))
    # A little one beside the door, on the roomier side.
    side = draw.choice((-1, 1))
    if wing == 0 and half > 2.2 and draw.random() < 0.7:
        windows.append((0, side * (half - 0.70), 0.95, 0.56))
    marks = []
    if draw.random() < 0.6:
        marks.append(("hole", -side * (half - 0.62), 0.74, draw.uniform(0.75, 1.0)))
    if draw.random() < 0.6:
        marks.append(("patch", side * draw.uniform(0.3, 0.6), half * 0.4 + 2.3, 1.0))
    for _ in range(draw.randint(1, 3)):
        marks.append(("crack", draw.choice((-1, 1)) * draw.uniform(1.15, half - 0.35), draw.uniform(1.5, 1.9), 0.45))
    return {
        "shell": shell,
        "frame": draw.choice(["braced", "crossed", "plain"]),
        "door": door,
        "shutters": draw.choice([door, *paints]),
        "chimney": (
            draw.choice((-1, 1)) * draw.uniform(0.35, half * 0.6),
            draw.uniform(-0.5, 1.1),
            draw.choice((-1, 1)),
        ),
        "windows": windows,
        "marks": marks,
        "moss": draw.choice([0, 16, 40, 72]),
    }


def build(folder: str, number: int) -> None:
    own = plan(number)
    shell = own["shell"]
    house = kit.Building("house" if number == 1 else f"house_{number:02}", seed=number * 31 + 11, part="foundation")
    parts.foundation(house, shell)
    parts.step(house, shell)
    house.part("walls")
    parts.walls(house, shell)
    parts.timbers(house, shell, own["frame"])
    parts.door(house, shell, own["door"])
    parts.lantern(house, shell)
    for side, along, z, size in own["windows"]:
        parts.window(house, shell, side, along, z, size, own["shutters"], flowers=size > 0.7)
    for kind, x, z, size in own["marks"]:
        if kind == "patch":
            parts.patch(house, shell, x, z)
        else:
            getattr(parts, kind)(house, shell, x, z, size)
    house.part("roof")
    parts.roof(house, shell, own["moss"])
    parts.chimney(house, shell, *own["chimney"])
    house.finish(folder, shell.bend, BUDGET, drop=(0.02, 0.09))


if __name__ == "__main__":
    into = kit.start()
    given = [int(word) for word in sys.argv[sys.argv.index("--") + 2 :]]
    first = given[0] if given else 1
    last = given[1] if len(given) > 1 else max(first, 1)
    for number in range(first, last + 1):
        build(into, number)

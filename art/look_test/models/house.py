"""Homes: small thatched cottages, no two the same.

blender --background --factory-startup --python models/house.py -- <folder> [first] [last]

House 1 is `house.glb`, the others are `house_02.glb` and so on. A house's number is all
it takes to make it again.
"""

import math
import random
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit
import shell as parts

BUDGET = (25000, 6000, 1500)
# Four shapes, so a village doesn't look like one house many times: a plain gable, a long
# low one with its door under the eaves, one whose roof runs on down over a lean-to, and
# a tall narrow one with a dormer.
SHAPES = ("gable", "long", "wing", "tall")
PAINTS = ("clothes_cool", "clothes_warm", "green", "path", "dark_wood")


def plan(number: int) -> dict:
    """What sets one house apart from the next."""
    if number == 1:
        return {
            "shape": "gable",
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
    shape = SHAPES[(number - 1) % 4]
    side = draw.choice((-1, 1))
    # Every roof is golden when it's new. What years do to it is in age.py.
    age = ("worn", "worn", "fresh")[number % 3]
    shell = parts.Shell(crooked=draw.uniform(0.6, 1.2), age=age)
    windows, marks = [], []
    if shape == "long":
        shell.left = shell.right = draw.uniform(1.62, 1.78)
        shell.depth, shell.ridge = draw.uniform(4.7, 5.0), shell.right + draw.uniform(2.20, 2.30)
        windows += [(1, -1.62, 0.78, 0.74), (1, 1.62, 0.78, 0.74), (0, 0.0, 0.85, 0.66), (-1, 1.2, 0.9, 0.6)]
        chimney = (0.25 * side, side * draw.uniform(1.2, 1.6), side)
        marks.append(("patch", 0.9 * side, 1.35, 1.0))
    elif shape == "tall":
        shell.left = shell.right = draw.uniform(1.72, 1.86)
        shell.depth, shell.ridge = draw.uniform(3.6, 3.9), shell.right + draw.uniform(2.85, 3.0)
        windows += [(side, 0.0, 0.95, 0.78), (-side, -0.75, 0.95, 0.70), (0, 0.0, 2.98, 0.58)]
        chimney = (-0.55 * side, 1.0, -side)
        marks.append(("crack", -side * 1.25, 2.4, 0.5))
    else:
        half = draw.uniform(2.05, 2.4) if shape == "gable" else draw.uniform(1.80, 1.95)
        far = half + (draw.uniform(0.95, 1.05) if shape == "wing" else 0.0)
        shell.left, shell.right = (far, half) if side < 0 else (half, far)
        shell.depth, shell.ridge = draw.uniform(3.7, 4.1), half + draw.uniform(2.05, 2.2)
        for each in (-1, 1):
            if shape == "wing" and each == side:
                continue
            y = draw.uniform(-1.0, -0.8)
            windows.append((each, y, 0.88, draw.uniform(0.74, 0.86)))
            if draw.random() < 0.5:
                windows.append((each, -y, 1.0, draw.uniform(0.60, 0.72)))
        chimney = (-side * draw.uniform(0.35, half * 0.6), draw.uniform(-0.3, 1.1), draw.choice((-1, 1)))
        if draw.random() < 0.7:
            marks.append(("hole", side * (half - 0.62), 0.74, draw.uniform(0.75, 1.0)))
        marks.append(("crack", -side * draw.uniform(1.15, half - 0.35), draw.uniform(1.5, 1.9), 0.45))
        if draw.random() < 0.6:
            marks.append(("patch", side * draw.uniform(0.3, 0.6), half * 0.4 + 2.3, 1.0))
    door = draw.choice(PAINTS)
    return {
        "shape": shape,
        "side": side,
        "shell": shell,
        "frame": draw.choice(["braced", "crossed", "plain"]),
        "door": door,
        "shutters": draw.choice([door, *PAINTS]),
        "chimney": chimney,
        "windows": windows,
        "marks": marks,
        "moss": {"fresh": 0, "worn": 32}[age],
    }


def roof_of(own: dict) -> parts.Shell:
    """The shell as its roof needs it: with a hole for the dormer of a tall house."""
    return parts.with_dormer(own["shell"], own["side"], -0.35) if own["shape"] == "tall" else own["shell"]


def bend_of(own: dict):
    """How this house has settled, and which way it stands: a long one with its side to the front."""
    shell = own["shell"]

    def bend(at: Vector) -> Vector:
        at = shell.bend(at)
        return Vector((at.y, -at.x, at.z)) if own["shape"] == "long" else at

    return bend


def build(folder: str, number: int) -> None:
    own = plan(number)
    shell, long = own["shell"], own["shape"] == "long"
    house = kit.Building("house" if number == 1 else f"house_{number:02}", seed=number * 31 + 11, part="foundation")
    # A long house has its door in the side. It's built like a front and then moved there.
    face = parts.front_of(shell) if long else shell
    turned = Matrix.Rotation(math.pi / 2, 4, "Z") if long else Matrix()
    parts.foundation(house, shell, gap=1 if long else 0)
    parts.moved(house, turned, lambda: parts.step(house, face))
    house.part("walls")
    parts.walls(house, shell)
    parts.timbers(house, shell, own["frame"], side_door=1 if long else 0)
    parts.moved(house, turned, lambda: parts.door(house, face, own["door"], tall=1.34 if long else 1.5))
    parts.moved(house, turned, lambda: parts.lantern(house, face, z=1.16 if long else 1.42))
    for side, along, z, size in own["windows"]:
        parts.window(house, shell, side, along, z, size, own["shutters"], flowers=size > 0.7)
    if own["shape"] == "tall":
        # The beam of the upper floor.
        for y in (shell.front - 0.03, -shell.front + 0.03):
            house.beam("timber", (-shell.main - 0.08, y, 1.98), (shell.main + 0.08, y, 2.0), 0.17)
    house.part("worn")
    for kind, x, z, size in own["marks"]:
        if kind == "patch":
            parts.patch(house, shell, x, z)
        else:
            getattr(parts, kind)(house, shell, x, z, size)
    house.part("roof")
    tall = own["shape"] == "tall"
    parts.roof(house, roof_of(own))
    house.part("worn")
    parts.moss(house, roof_of(own), own["moss"])
    house.part("roof")
    parts.chimney(house, shell, *own["chimney"])
    if tall:
        parts.dormer(house, shell, own["side"], -0.35, own["shutters"])

    house.finish(folder, bend_of(own), BUDGET, drop=(0.02, 0.09))


if __name__ == "__main__":
    into = kit.start()
    given = [int(word) for word in sys.argv[sys.argv.index("--") + 2 :]]
    first = given[0] if given else 1
    last = given[1] if len(given) > 1 else max(first, 1)
    for number in range(first, last + 1):
        build(into, number)

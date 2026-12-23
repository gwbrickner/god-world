"""Homes, grown up: today's houses rebuilt with tiles, glass and brick.

blender --background --factory-startup --python models/house_tiled.py -- <folder> [first] [last]

House 5 here is house 5 of `house.py` with the same shape, door and timbers, so a family that
rebuilds its home still lives in the same place.
"""

import math
import sys
from dataclasses import replace
from pathlib import Path

from mathutils import Matrix

sys.path.insert(0, str(Path(__file__).parent))
import fine
import house as today
import kit
import shell as parts

BUDGET = (25000, 6000, 1500)
# Where its bricks are: up to a rail all round, in the gables, or both.
BRICKED = ("foot", "gable", "foot", "both")


def build(folder: str, number: int) -> None:
    own = today.plan(number)
    # Straighter walls, but still built by hand.
    shell = own["shell"] = replace(own["shell"], crooked=own["shell"].crooked * 0.28)
    long, tall = own["shape"] == "long", own["shape"] == "tall"
    door_side = 1 if long else 0
    name = "house_tiled" if number == 1 else f"house_tiled_{number:02}"
    home = kit.Building(name, seed=number * 37 + 5, part="foundation")
    face = parts.front_of(shell) if long else shell
    turned = Matrix.Rotation(math.pi / 2, 4, "Z") if long else Matrix()
    bricked = BRICKED[(number * 3) % 4]
    fine.footing(home, shell, door_side)
    parts.moved(home, turned, lambda: fine.steps(home, face))
    home.part("walls")
    parts.walls(home, shell)
    # Windows beside the door, where there's room: glass makes a home bright.
    beside = [] if long or shell.main < 1.9 else [-1, 1] if number % 3 != 0 else [-own["side"]]
    # What's up in the gable stands on its beam, and not in it.
    high = shell.wall + 0.24
    openings = []
    for side, along, z, size in own["windows"]:
        sill, tall_as = (high, size) if side == 0 and z > 2.0 else (max(z, 0.90), size * 1.12)
        if side or z > 2.0:
            openings.append((side, along, sill - 0.09, sill + tall_as + 0.03))
    corners = tuple({-1, 1} - set(beside))
    parts.timbers(home, shell, own["frame"], side_door=door_side, corners=corners, openings=tuple(openings))
    if bricked in ("foot", "both"):
        fine.brick_foot(home, shell, door_side)
    if bricked in ("gable", "both"):
        fine.brick_gable(home, shell)
    parts.moved(home, turned, lambda: fine.door(home, face, own["door"], tall=1.34 if long else 1.5))
    parts.moved(home, turned, lambda: parts.lantern(home, face, z=1.16 if long else 1.42))
    if not long:
        fine.hood(home, Matrix.Translation((0, shell.front - 0.04, (1.99 if tall else shell.wall) + 0.30)), 1.34)
    for side, along, z, size in own["windows"]:
        # A window up in the gable keeps its size. The others let in more light.
        is_loft = side == 0 and z > 2.0
        at = fine.in_wall(shell, side, along, high if is_loft else max(z, 0.90))
        shutters = "" if is_loft and own["frame"] == "braced" else own["shutters"]
        fine.window(home, at, size, size * (1.0 if is_loft else 1.12), shutters, flowers=size > 0.7)
    for side in beside:
        middle = side * (0.90 + shell.main - 0.12) / 2
        fine.window(home, fine.in_wall(shell, 0, middle, 0.92), 0.56, 0.78, own["shutters"], flowers=True, broad=0.17)
    if tall:
        for y in (shell.front - 0.03, -shell.front + 0.03):
            home.beam("timber", (-shell.main - 0.08, y, 1.99), (shell.main + 0.08, y, 1.99), 0.17)
    home.part("roof")
    fine.roof(home, fine.open_for_dormer(shell, own["side"], -0.35) if tall else shell)
    fine.chimney(home, shell, *own["chimney"][:2])
    if tall:
        fine.dormer(home, shell, own["side"], -0.35, own["shutters"])
    home.finish(folder, today.bend_of(own), BUDGET, drop=(0.02, 0.09))


if __name__ == "__main__":
    into = kit.start()
    given = [int(word) for word in sys.argv[sys.argv.index("--") + 2 :]]
    first = given[0] if given else 1
    last = given[1] if len(given) > 1 else max(first, 1)
    for number in range(first, last + 1):
        build(into, number)

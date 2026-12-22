"""What a storehouse has, piled up around it, so you can see from outside how full it is. Each
kind is a model of its own that stands where the storehouse stands, with the same turn: wood along
its left wall, stone along its right one, food at the door. Of `low`, `half` and `full` only one
shows. They lie clear of each other, so a store can have all three.

blender --background --factory-startup --python models/stocks.py -- <folder>
"""

import math
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit
import works

BUDGET = {state: (5900, 1450, 390) for state in ("low", "half", "full")}
DROP = (0.02, 0.05)
SHELL = works.STORE
# Clear of the stones at the foot of the wall, and as deep as the eaves above.
WALL = SHELL.left + 0.24
DEEP = 0.50


def wood(folder: str) -> None:
    pile = kit.Building("stock_wood", seed=61, part="low")
    draw = pile.random
    logs = []
    for row in range(8):
        for i in range(15 - row % 2):
            y = -1.42 + (i + (row % 2) / 2) * 0.203
            at = Matrix.Translation((-WALL - DEEP / 2 + draw.uniform(-0.03, 0.03), y, 0.17 + row * 0.173))
            logs.append((row, i, at @ Matrix.Rotation(math.pi / 2, 4, "Y"), draw.uniform(0.088, 0.103), draw.random()))
    for state, rows, last in (("low", 2, 5), ("half", 5, 9), ("full", 8, 99)):
        pile.part(state)
        for x in (0.10, DEEP - 0.10):
            pile.block("timber-dark", (0.09, 3.1, 0.08), (-WALL - x, 0, 0), bevel=0.02)
        for y in (-1.6, 1.6):
            pile.beam("timber-dark", (-WALL - DEEP / 2, y, 0), (-WALL - DEEP / 2 + 0.03, y * 1.02, 1.55), 0.09, 0.02)
        for row, i, at, thick, tone in logs:
            # The top row isn't finished.
            if row >= rows or row == rows - 1 and i > last:
                continue
            half = DEEP / 2
            pile.add(kit.turned([(thick, -half), (thick, half)], 6), "timber", at.copy(), tone=tone, lods=(0,))
            cut = kit.turned([(thick * 0.84, -half - 0.014), (thick * 0.84, 0)], 6)
            pile.add(cut, "path" if tone < 0.7 else "wall_shaded", at.copy(), tone=tone, lods=(0, 1))
        high = (rows - 1) * 0.173 + 0.09
        wide = 3.0 if rows > 2 else 1.4
        for tall, long in ((high, wide), (high + 0.16, min(3.0, (last + 1) * 0.2))):
            middle = (-WALL - DEEP / 2, -1.5 + long / 2, 0.06)
            pile.block("timber", (DEEP, long, tall), middle, bevel=0.0, lods=(1, 2))
            front = (-WALL - DEEP - 0.004, -1.5 + long / 2, 0.08)
            pile.block("path", (0.01, long - 0.06, tall - 0.04), front, bevel=0.0, lods=(2,))
    pile.finish(folder, SHELL.bend, BUDGET, DROP)


def stone(folder: str) -> None:
    pile = kit.Building("stock_stone", seed=67, part="low")
    draw = pile.random
    blocks = []
    for row in range(4):
        y = -1.45 + row % 2 * 0.12
        while y < 1.35 - row * 0.12:
            long = draw.uniform(0.30, 0.46)
            for deep in (0, 1):
                x = WALL + 0.13 + deep * 0.25 + draw.uniform(-0.012, 0.012)
                spin = (draw.uniform(-1, 1), 0, draw.uniform(-3, 3))
                paint = draw.choice(["stone", "stone", "stone-light", "stone-dark"])
                size = (0.24, long - 0.02, draw.uniform(0.225, 0.245))
                blocks.append((row, paint, size, (x, y + long / 2, row * 0.243), spin, y))
            y += long
    for state, rows, last in (("low", 1, -0.3), ("half", 2, 0.6), ("full", 4, 9.0)):
        pile.part(state)
        for row, paint, size, at, spin, y in blocks:
            if row >= rows or row == rows - 1 and y > last:
                continue
            pile.block(paint, size, at, spin, 0.03, lods=(0, 1) if rows > 1 else None)
        long = min(2.8, last + 1.75)
        if rows > 1:
            middle = (WALL + DEEP / 2, -1.45 + long / 2, 0)
            pile.block("stone", (DEEP, long, rows * 0.243), middle, bevel=0.0, lods=(2,))
        # Rough ones, not yet squared.
        for i in range(2 + rows):
            lump = kit.blob(draw.uniform(0.11, 0.17), 0.75, 0.25, 1, i * 3.1)
            at = Matrix.Translation((WALL + draw.uniform(0.1, 0.4), 1.42 + (i % 3) * 0.13 - 0.1, 0.09 + i // 3 * 0.16))
            pile.add(lump, draw.choice(["stone-light", "stone-dark"]), at)
    pile.finish(folder, SHELL.bend, BUDGET, DROP)


def filled(pile: kit.Building, x: float, y: float, z: float, turn: float, kind: str) -> None:
    """An open crate, heaped with one thing to eat."""
    works.crate(pile, x, y, z, turn, 0.46)
    draw = pile.random
    paint, size, tall = {
        "apples": ("clothes_warm", 0.075, 1.0),
        "cabbages": ("green-light", 0.115, 0.85),
        "carrots": ("orange", 0.06, 1.5),
        "turnips": ("snow", 0.08, 0.9),
    }[kind]
    for i in range(7 if size > 0.1 else 11):
        spot = Vector((draw.uniform(-0.14, 0.14), draw.uniform(-0.14, 0.14), 0.37 + (0.07 if i > 6 else 0.0)))
        at = works.put(x, y, z, turn) @ Matrix.Translation(spot)
        pile.add(kit.blob(size, tall, 0.06, 1, i * 1.9), paint, at, lods=(0, 1) if i % 2 == 0 else (0,))


def onions(pile: kit.Building, x: float, top: float) -> None:
    """A string of them under the eaves."""
    draw, y = pile.random, SHELL.front - 0.13
    pile.add(kit.tube([Vector((x, y, top)), Vector((x, y, top - 0.72))], [0.014, 0.012], 4), "path-dark", lods=(0, 1))
    for i in range(12):
        side = Vector((0.055 * math.cos(i * 2.2), -0.03 + 0.03 * math.sin(i * 2.2), -0.12 - i * 0.052))
        paint = draw.choice(["path-dark", "clay-light", "path"])
        at = Matrix.Translation(Vector((x, y, top)) + side)
        pile.add(kit.blob(0.056, 1.05, 0.05, 1, i), paint, at, lods=(0, 1) if i % 3 == 0 else (0,))


def food(folder: str) -> None:
    pile = kit.Building("stock_food", seed=71, part="low")
    front = SHELL.front
    # x, how far in front of the wall, how high, and its size.
    sacks = [(1.36, 0.36, 0, 1.0), (1.80, 0.32, 0, 0.92), (2.16, 0.42, 0, 0.95), (1.58, 0.70, 0, 0.9)]
    sacks += [(2.0, 0.73, 0, 0.98), (1.56, 0.34, 0.42, 0.88), (1.98, 0.36, 0.42, 0.86), (1.80, 0.52, 0.76, 0.8)]
    crates = [(-1.36, 0.33, 0, 6, "apples"), (-1.88, 0.32, 0, -5, "cabbages"), (-1.42, 0.775, 0, -5, "carrots")]
    crates += [(-1.94, 0.77, 0, 4, "turnips"), (-1.88, 0.34, 0.39, 14, "apples")]
    for state, bags, boxes, strings in (("low", 1, 1, 0), ("half", 4, 3, 1), ("full", 8, 5, 3)):
        pile.part(state)
        for x, y, z, size in sacks[:bags]:
            works.sack(pile, x, front - y, z, size, "wall_shaded" if size > 0.9 else "path")
        for x, y, z, turn, kind in crates[:boxes]:
            filled(pile, x, front - y, z, turn, kind)
        for x in (-1.24, 1.62, -1.55)[:strings]:
            onions(pile, x, 1.86)
        if bags > 1:
            works.sack(pile, 0, front - 0.66, 1.90)  # on its way up to the loft
    pile.finish(folder, SHELL.bend, BUDGET, DROP)


if __name__ == "__main__":
    into = kit.start()
    for build in (wood, stone, food):
        build(into)

"""What the years do to a home with a tiled roof: `house_tiled_age_03` lies over `house_tiled_03`,
at the same place and with the same turn. It has the states of `age.py`: `old` for a house that has
stood for many years, and `empty` for one where nobody lives.

blender --background --factory-startup --python models/tiled_age.py -- <folder> [first] [last]
"""

import math
import sys
from dataclasses import replace
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import age
import fine
import house as today
import kit
import shell as parts

# As in `fine.roof` and `fine.tiled`, so that a tile here lies right on one of the roof's.
REACH, OVER = 0.44, 0.36
ACROSS, COURSE, THICK = 0.27, 0.28, 0.045
# How far out from the roof's own slope the tiles are at their highest.
TOP = 0.215
WEATHERED = ("clay-dark", "clay-dark", "clay-dark", "timber-light")
NEW = ("clay-light", "clay-light", "orange")


class Tiles:
    """One half of the roof, by row (0 at the eaves) and place in the row."""

    def __init__(self, shell: parts.Shell, side: int):
        self.side, self.shell = side, shell
        eaves = shell.half(side) / parts.SLOPE + REACH
        self.long = eaves - 0.02
        self.wide = shell.depth + 2 * OVER + 0.04
        self.at = fine.slope_of(shell, side, eaves + 0.03)
        self.count = max(round(self.wide / ACROSS), 1)
        self.across = self.wide / self.count
        self.rows = max(math.ceil((self.long - 0.05) / COURSE), 1)

    def place(self, row: int, i: int, up: float = 0.012) -> Matrix:
        x = (i + 0.5 - 0.5 * (row % 2)) * self.across - self.wide / 2
        return self.at @ Matrix.Translation((x, row * COURSE, THICK * 1.1 + up))

    def is_free(self, row: int, i: int) -> bool:
        if not (0 <= row < self.rows - 1 and row % 2 <= i < self.count):
            return False
        return not (self.shell.covered and self.shell.covered(self.place(row, i) @ Vector((0, 0.05, 0))))

    def lay(self, house: kit.Building, row: int, i: int, paint: str, how=None, up=0.012, lods=(0, 1)) -> None:
        """A tile over the one that's there, or `how` moved from it."""
        if not self.is_free(row, i):
            return
        reach = min(COURSE * 1.25, self.long - row * COURSE)
        lean = Matrix.Rotation(-THICK * 1.05 / (COURSE * 1.7), 4, "X")
        at, tone = self.place(row, i, up) @ (how or Matrix()) @ lean, house.random.uniform(0.3, 0.7)
        for level in lods:
            one = fine.tile(self.across - 0.010, reach, THICK, 4 if level == 0 else 2)
            house.add(one, paint, at.copy(), closed=False, lods=(level,), tone=tone)

    def near(self, down: float, y: float) -> tuple[int, int]:
        """The tile that lies so far down from the ridge, and there along the house."""
        row = round((self.long - down) / COURSE)
        return row, round((y * self.side + self.wide / 2) / self.across - 0.5 + 0.5 * (row % 2))


def weather(house: kit.Building, halves: list[Tiles], streaks: int) -> None:
    """Darker tiles in streaks down the roof, where the rain runs."""
    draw = house.random
    for k in range(streaks):
        half = halves[k % 2]
        i, row = draw.randrange(1, half.count), half.rows - draw.randint(2, max(half.rows // 2, 3))
        for step in range(draw.randint(3, 6)):
            half.lay(house, row - step, i, draw.choice(WEATHERED), lods=(0, 1) if step % 3 == 0 else (0,))
            if draw.random() < 0.45:
                half.lay(house, row - step, i + draw.choice((-1, 1)), draw.choice(WEATHERED), lods=(0,))


def moss(house: kit.Building, halves: list[Tiles], beds: int, size: float) -> None:
    """Small cushions along the lower edges of the tiles, where the wet stays."""
    draw = house.random
    for k in range(beds):
        half = halves[k % 3 % 2]
        row, i = draw.randrange(0, max(half.rows - 3, 1)), draw.randrange(1, half.count)
        for j in range(12):
            r, c = row + (0, 0, 0, 1, 1, 2, -1)[j % 7], i + (0, 1, -1, 0, 1, 0, 0)[j % 7]
            if not half.is_free(r, c):
                continue
            cushion = kit.blob(size * draw.uniform(0.045, 0.10), 0.45, 0.12, 1, j * 1.7 + k)
            at = half.place(r, c, 0.055) @ Matrix.Translation((draw.uniform(-0.12, 0.12), draw.uniform(0.0, 0.09), 0))
            paint = draw.choice(["green", "green-dark", "green-dark"])
            house.add(cushion, paint, at, lods=(0, 1) if j == 0 else (0,))


def slipped(house: kit.Building, half: Tiles, row: int, i: int, turn: float, down: float) -> None:
    """A tile that has come loose, and the dark place where it was."""
    if not half.is_free(row, i):
        return
    gap = kit.layered([(-0.11, 0.05), (0.11, 0.05), (0.11, 0.27), (-0.11, 0.27)], [(1.0, 0.0)], True)
    flat = half.place(row, i, 0.050) @ Matrix.Rotation(-math.pi / 2, 4, "X")
    house.add(gap, "dark_wood-deep", flat @ Matrix.Scale(-1, 4, Vector((0, 0, 1))), tone=0.2, closed=False, lods=(0,))
    how = Matrix.Translation((0.03, -down, 0.02)) @ Matrix.Rotation(turn, 4, "Z")
    half.lay(house, row, i, house.random.choice(("clay", "clay-dark")), how, 0.035)


def mended(house: kit.Building, half: Tiles, row: int, i: int) -> None:
    """New tiles, still bright, where the rain came in."""
    for r in range(4):
        for c in range(-2, 3):
            if (r in (0, 3)) and abs(c) == 2:
                continue
            half.lay(house, row + r, i + c, house.random.choice(NEW), lods=(0, 1, 2) if c % 2 == 0 else (0, 1))


def hole(house: kit.Building, half: Tiles, down: float, y: float) -> None:
    """Tiles have fallen in. The rafters and laths show, and what's left hangs over the edge."""
    draw, shell, side = house.random, half.shell, half.side
    out, up = Vector((side, 0, 1)).normalized(), Vector((-side, 0, 1)).normalized()
    along = (-out).cross(up)
    place = Matrix.Translation(shell.on_roof(side, down, TOP + 0.02, y))
    place = place @ Matrix((along, -out, up)).transposed().to_4x4()
    outline = kit.ragged(draw, 0.62, 0.50, 13, 0.20)
    dark = kit.layered(outline, [(1.0, 0.0)], True)
    house.add(dark, "dark_wood-deep", place, tone=0.2, closed=False, lods=(0, 1, 2))

    def bar(a: tuple, b: tuple, thick: float, paint: str) -> None:
        ends = [shell.on_roof(side, down + d, TOP + 0.03, y + e) for d, e in (a, b)]
        house.add(kit.tube(ends, [thick, thick * 0.9], 4), paint, lods=(0, 1))

    for e in (-0.22, 0.24):
        bar((-0.36, e), (0.34, e + 0.02), 0.042, "timber")
    for d in (-0.26, 0.0, 0.25):
        bar((d, -0.46 + abs(d)), (d + 0.02, 0.44 - abs(d) * 0.8), 0.022, "timber-light")
    row, i = half.near(down, y)
    for k, (r, c) in enumerate(((2, -1), (2, 0), (2, 1), (1, -2), (1, 2), (0, -3), (0, 3), (-1, -2), (-1, 2), (-2, 0))):
        how = Matrix.Translation((0, draw.uniform(-0.07, 0.0), 0.0)) @ Matrix.Rotation(
            draw.uniform(-0.28, 0.28), 4, "Z"
        )
        half.lay(house, row + r, i + c, draw.choice(("clay", "clay-dark")), how, 0.045 + 0.004 * (k % 3))


def fallen(house: kit.Building, shell: parts.Shell, side: int, y: float) -> None:
    """Broken tiles on the ground under the hole."""
    draw = house.random
    for i in range(9):
        out = draw.uniform(0.42, 1.0)
        at = Vector((side * (shell.half(side) + out), y + draw.gauss(0, 0.45), 0.012 + 0.02 * (i % 3)))
        how = Matrix.Rotation(draw.uniform(0, math.tau), 4, "Z") @ Matrix.Rotation(draw.uniform(-0.25, 0.25), 4, "X")
        piece = fine.tile(0.25, draw.uniform(0.16, 0.32), THICK, 4)
        paint = draw.choice(("clay", "clay-dark", "clay-warm"))
        house.add(piece, paint, Matrix.Translation(at) @ how, closed=False, lods=(0, 1) if i < 4 else (0,), tone=0.5)


def windows_of(own: dict, number: int) -> list[tuple]:
    """Side, along, sill, width and height, as `house_tiled.py` builds them."""
    shell, found = own["shell"], []
    for side, along, z, size in own["windows"]:
        sill = max(z, 0.90) if z < 2.0 else z
        found.append((side, along, sill, size, size * (1.0 if z > 2.0 else 1.12)))
    if own["shape"] != "long" and shell.main >= 1.9:
        for side in [-1, 1] if number % 3 != 0 else [-own["side"]]:
            found.append((0, side * (0.90 + shell.main - 0.12) / 2, 0.92, 0.56, 0.78))
    return found


def ivy(house: kit.Building, own: dict, windows: list, side: int, tall: float, leaves: int) -> None:
    """Up a side wall from its front corner, round the windows."""
    shell = own["shell"]
    middle = shell.depth / 2 - 0.62

    def is_free(x: float, z: float) -> bool:
        y = middle + x * side
        if abs(y) > shell.depth / 2 - 0.02 or z > shell.ridge - shell.half(side) - 0.12:
            return False
        for each, along, sill, wide, high in windows:
            if each == side and abs(y - along) < wide * 0.95 + 0.06 and sill - 0.28 < z < sill + high + 0.1:
                return False
        return True

    at = fine.in_wall(shell, side, middle, 0.0) @ Matrix.Translation((0, -0.06, 0))
    fine.creeper(house, at, 1.5, tall, leaves, is_free)


def tufts(house: kit.Building, shell: parts.Shell, count: int, tall: tuple, walls: tuple) -> None:
    draw = house.random
    for i in range(count):
        where = walls[i % len(walls)]
        half = shell.depth / 2 if where in (1, -1) else shell.main
        along = draw.uniform(0.42 if where == 0 else 0.0, 0.97) * half * draw.choice((-1, 1))
        age.weeds(house, age.beside(shell, where, along, draw.uniform(0.16, 0.34)), draw.uniform(*tall), 4)


def build(folder: str, number: int) -> None:
    own = today.plan(number)
    shell = own["shell"] = replace(own["shell"], crooked=own["shell"].crooked * 0.28)
    long, tall = own["shape"] == "long", own["shape"] == "tall"
    name = "house_tiled_age" if number == 1 else f"house_tiled_age_{number:02}"
    house = kit.Building(name, seed=number * 59 + 3, part="old")
    draw = house.random
    own.setdefault("side", 1)
    covered = fine.open_for_dormer(shell, own["side"], -0.35) if tall else shell
    halves = [Tiles(covered, side) for side in (-1, 1)]
    side, y = age.quiet_side(own)
    quiet = halves[side > 0]
    windows = windows_of(own, number)
    ivy_side = -own["side"] if own["shape"] == "wing" else -1 if long else draw.choice((-1, 1))

    weather(house, halves, 15)
    moss(house, halves, 9, 1.0)
    mended(house, quiet, *(at - k for at, k in zip(quiet.near(1.3, y), (1, 0), strict=True)))
    for turn, down in ((0.3, 0.06), (-0.22, 0.09), (0.16, 0.05)):
        half = draw.choice(halves)
        slipped(house, half, draw.randrange(2, half.rows - 2), draw.randrange(2, half.count - 1), turn, down)
    ivy(house, own, windows, ivy_side, 1.9, 90)
    tufts(house, shell, 9, (0.16, 0.28), (0, 1, -1))

    house.part("empty")
    weather(house, halves, 18)
    moss(house, halves, 14, 1.15)
    hole(house, quiet, 1.35, y)
    for turn, down in ((0.42, 0.12), (-0.35, 0.16), (0.2, 0.08), (-0.5, 0.2), (0.3, 0.1), (-0.15, 0.07)):
        half = draw.choice(halves)
        slipped(house, half, draw.randrange(1, half.rows - 2), draw.randrange(2, half.count - 1), turn, down)
    fallen(house, shell, side, y)
    ivy(house, own, windows, ivy_side, 2.5, 120)
    for each, along, z, wide, high in windows:
        if each == 0 and z > 2:
            continue  # nobody climbs up to the gable for that
        age.boards(house, parts.window_place(shell, each, along, z + (high - wide) / 2), wide)
    face = parts.front_of(shell) if long else shell

    def across() -> None:
        for z, turn in ((0.62, 9), (1.16, -13)):
            at = (0.02, face.front - 0.245, z)
            house.block("path-dark", (1.24, 0.045, 0.16), at, (0, turn, 0), 0.012, lods=(0, 1, 2))
        for x in (-0.42, -0.12, 0.16, 0.45):
            age.weeds(house, Vector((x, face.front - 0.62, 0.0)), draw.uniform(0.3, 0.5), 4)

    parts.moved(house, Matrix.Rotation(math.pi / 2, 4, "Z") if long else Matrix(), across)
    tufts(house, shell, 13, (0.3, 0.6), (0, 1, -1, 2))
    house.finish(folder, today.bend_of(own), age.BUDGET, drop=(0.02, 0.06))


if __name__ == "__main__":
    into = kit.start()
    given = [int(word) for word in sys.argv[sys.argv.index("--") + 2 :]]
    first = given[0] if given else 1
    for each in range(first, max(first, *given[1:2] or [1]) + 1):
        build(into, each)

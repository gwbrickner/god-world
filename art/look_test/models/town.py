"""What a village of the next era has for everybody: a school and a market hall.

blender --background --factory-startup --python models/town.py -- <folder> [school] [market_hall]
"""

import math
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import fine
import grand
import kit
import shell as parts
import stocks
from grand import facing


def moved(x: float, y: float, z: float) -> Matrix:
    return Matrix.Translation((x, y, z))


def only_far(thing: kit.Building, paint: str, size: tuple, at: Matrix) -> None:
    """One plain block for the far level, in place of many small ones that are left out there."""
    thing.keep = True
    thing.box(paint, size, at, 0.0, lods=(2,))
    thing.keep = False


def corner_stones(thing: kit.Building, x: float, y: float, low: float, high: float) -> None:
    """Cut stones over a pillar, where two rows of arches meet. `x` and `y` are the outer corner."""
    rows = round((high - low) / 0.30)
    tall = (high - low) / rows
    for row in range(rows):
        a, b = (0.36, 0.42) if row % 2 else (0.42, 0.36)
        at = (x - math.copysign(a / 2 - 0.03, x), y - math.copysign(b / 2 - 0.03, y), low + row * tall)
        thing.block(thing.random.choice(fine.CUT), (a, b, tall * 0.98), at, bevel=0.03)


def arches(
    thing: kit.Building, at: Matrix, pitch: float, count: int, spring: float, top: float, floor: float, ends=True
) -> None:
    """A row of round arches on square pillars. `at` is the middle of its foot, with -y out."""
    radius, wide = pitch / 2 - 0.18, pitch / 2
    for i in range(count):
        here = at @ moved((i - (count - 1) / 2) * pitch, 0, 0)
        bow = grand.arc(radius, spring, 14)
        wall = [(wide, spring), (wide, top), (-wide, top), (-wide, spring), *reversed(bow)]
        thing.add(grand.prism(wall, 0.30), "wall_lit", here, tone=0.5)
        grand.arch_stones(thing, here, radius, spring, 0.15, 0.09, foot=spring)
    for i in range(count + 1):
        if not ends and i in (0, count):
            continue
        x = (i - count / 2) * pitch
        only_far(thing, "stone-light", (0.34, 0.34, spring - floor), at @ moved(x, 0.15, floor))
        thing.box("stone", (0.44, 0.44, 0.16), at @ moved(x, 0.15, floor - 0.01), 0.03)
        tall = (spring - floor - 0.28) / 3
        for row in range(3):
            size = (0.31 + 0.02 * (row % 2), 0.31 + 0.02 * (row % 2), tall * 0.985)
            thing.box(thing.random.choice(fine.CUT), size, at @ moved(x, 0.15, floor + 0.14 + row * tall), 0.03)
        thing.box("stone-light", (0.42, 0.40, 0.15), at @ moved(x, 0.15, spring - 0.15), 0.04)


def bricks_round(thing: kit.Building, at: Matrix, low: float, high: float, reach, hole) -> None:
    """Bricks on a wall. `reach` says how far they go to both sides at a height, and `hole` how
    wide half of the window in the middle is there."""
    draw = thing.random
    rows = round((high - low) / 0.115)
    tall = (high - low) / rows
    for row in range(rows):
        z = low + row * tall
        most, gap = reach(z + tall / 2), hole(z + tall / 2)
        x = -most - (0.14 if row % 2 else 0.0)
        while x < most - 0.02:
            a, b = max(x, -most), min(x + 0.28, most)
            x += 0.28
            for c, d in ((a, min(b, -gap)), (max(a, gap), b)) if gap else ((a, b),):
                if d - c < 0.05:
                    continue
                one = fine.brick(d - c - 0.012, tall - 0.012, 0.028 + draw.uniform(-0.005, 0.006))
                spot = moved((c + d) / 2, 0.0, z)
                paint = draw.choice(fine.BRICKS)
                thing.add(one, paint, at @ spot, closed=False, lods=(0,), tone=draw.uniform(0.25, 0.75))


def bell(thing: kit.Building, at: Matrix, size: float) -> None:
    """A bronze bell on a wooden yoke. `at` is where it hangs from."""
    shape = [(0.50, -1.0), (0.46, -0.94), (0.36, -0.70), (0.30, -0.35), (0.24, -0.14), (0.10, -0.04), (0.0, -0.03)]
    thing.add(kit.turned([(r * size, z * size) for r, z in shape], 14), "lamplight-dark", at.copy())
    thing.add(kit.blob(0.10 * size, 1.0, 0.0, 1), "stone-deep", at @ moved(0, 0, -1.02 * size), lods=(0,))
    thing.box("timber-dark", (0.60, 0.12, 0.10), at @ moved(0, 0, -0.03), 0.02)


STEP = 0.42


def stepped_gable(school: kit.Building, at: Matrix, half: float, low: float, ridge: float, is_front: bool) -> None:
    """A gable of bricks that goes up in steps over the roof, a slab of stone on each of them.
    On the front one hangs the bell."""
    first = low + 0.62  # how high the outermost step is
    count = int((half - 0.55) / STEP) + 1
    edges = [(half - i * STEP, first + i * STEP) for i in range(count)]
    outline = [(-half, low), (half, low)]
    for x, z in edges:
        outline += [(x, z), (x - STEP, z)]
    outline += [(-x, z) for x, z in reversed(outline[2:])]
    school.add(grand.prism(outline, 0.32), "clay-light", at, tone=0.5)
    top = edges[-1][1]

    def reach(z: float) -> float:
        return next((x for x, high in edges if z < high), 0.0)

    sill, radius, high = low + 0.42, 0.42, 0.78

    def hole(z: float) -> float:
        up = z - sill
        if up < 0.0 or up > high + radius:
            return 0.0
        return radius + 0.05 if up < high else math.sqrt(radius**2 - (up - high) ** 2) + 0.05

    face = at @ moved(0, -0.004, 0)
    bricks_round(school, face, low + 0.02, top, reach, hole)
    school.box("clay-light", (half * 1.1, 0.04, top - low - 0.1), at @ moved(0, 0, low), 0.0, lods=(1, 2))
    school.box("clay-light", (half * 1.7, 0.04, first - low), at @ moved(0, 0, low), 0.0, lods=(1, 2))
    for x, z in edges:
        for side in (-1, 1):
            place = at @ moved(side * (x - STEP / 2 + 0.03), 0.16, z)
            school.box("stone-light", (STEP + 0.10, 0.44, 0.10), place, 0.03)
    grand.tall_window(school, at @ moved(0, 0, sill), radius * 2, high + radius, "")
    school.spot("light", at @ Vector((0, -0.5, sill + 0.6)))
    if not is_front:
        return
    # Two posts and an arch over them, and the bell in between.
    foot, spring, gap = top + 0.08, top + 0.62, 0.31
    for side in (-1, 1):
        school.box("clay-light", (0.24, 0.32, spring - foot), at @ moved(side * (gap + 0.12), 0.16, foot), 0.02)
        only_far(school, "clay-light", (0.24, 0.32, spring - foot + 0.02), at @ moved(side * (gap + 0.12), 0.16, foot))
        bricks = at @ moved(side * (gap + 0.12), -0.002, 0)
        fine.bricks(school, bricks, -0.12, 0.12, foot, spring)
    wide = gap + 0.24
    head = [(wide, spring), (wide, spring + 0.44), (-wide, spring + 0.44), (-wide, spring)]
    school.add(grand.prism(head + list(reversed(grand.arc(gap, spring, 12))), 0.32), "clay-light", at, tone=0.5)
    grand.arch_stones(school, at, gap, spring, 0.12, 0.09, foot=spring)
    school.box("stone-light", (wide * 2 + 0.18, 0.48, 0.10), at @ moved(0, 0.16, spring + 0.44), 0.03)
    peak = kit.extruded([(-wide - 0.02, 0), (wide + 0.02, 0), (0, 0.34)], 0.38, 0.02)
    school.add(peak, "clay", at @ moved(0, 0.16, spring + 0.53))
    ball = kit.turned([(0.06, 0.0), (0.04, 0.10), (0.09, 0.19), (0.08, 0.28), (0.02, 0.36), (0.0, 0.40)], 10)
    school.add(ball, "stone-light", at @ moved(0, 0.16, spring + 0.82), lods=(0, 1))
    only_far(school, "lamplight-dark", (0.30, 0.28, 0.34), at @ moved(0, 0.16, spring - 0.22))
    bell(school, at @ moved(0, 0.16, spring + 0.20), 0.44)


def letter(thing: kit.Building, at: Matrix, lines: list, size: float) -> None:
    """Chalk on a slate, from lines between points in a square."""
    for line in lines:
        for (a, b), (c, d) in zip(line, line[1:], strict=False):
            start, end = Vector((a * size, 0, b * size)), Vector((c * size, 0, d * size))
            way = end - start
            turn = Matrix.Rotation(math.atan2(way.x, way.z), 4, "Y")
            place = at @ Matrix.Translation(start) @ turn
            thing.box("snow", (0.020, 0.010, way.length), place, 0.0, lods=(0,))


CHALK = {
    "A": [[(0, 0), (0.4, 1), (0.8, 0)], [(0.17, 0.4), (0.63, 0.4)]],
    "B": [[(0, 0), (0, 1), (0.5, 0.9), (0.5, 0.6), (0, 0.52), (0.6, 0.4), (0.6, 0.1), (0, 0)]],
    "C": [[(0.7, 0.85), (0.4, 1), (0.1, 0.8), (0, 0.5), (0.1, 0.2), (0.4, 0), (0.7, 0.15)]],
    "fish": [[(0, 0.5), (0.4, 0.8), (0.9, 0.5), (1.3, 0.8), (1.3, 0.2), (0.9, 0.5), (0.4, 0.2), (0, 0.5)]],
    "house": [
        [(0, 0), (0, 0.6), (0.5, 1.1), (1, 0.6), (1, 0), (0, 0)],
        [(0.35, 0), (0.35, 0.4), (0.65, 0.4), (0.65, 0)],
    ],
}


def bench(thing: kit.Building, x: float, y: float, z: float, wide: float) -> None:
    """Low enough for a child."""
    thing.block("timber-light", (wide, 0.26, 0.055), (x, y, z + 0.235), bevel=0.018, lods=(0, 1))
    only_far(thing, "timber", (wide, 0.24, 0.28), moved(x, y, z))
    for side in (-1, 1):
        thing.block("timber", (0.07, 0.22, 0.24), (x + side * (wide / 2 - 0.16), y, z), bevel=0.015)


def abacus(thing: kit.Building, at: Matrix) -> None:
    """Beads on wires, to count with."""
    for x in (-0.17, 0.17):
        thing.box("timber-dark", (0.03, 0.05, 0.34), at @ moved(x, 0, 0), 0.008, lods=(0, 1))
    for z in (0.0, 0.31):
        thing.box("timber-dark", (0.37, 0.05, 0.03), at @ moved(0, 0, z), 0.008, lods=(0, 1))
    for row, paint in enumerate(("clothes_warm", "lamplight", "clothes_cool", "orange")):
        z, split = 0.075 + row * 0.065, 2 + (row * 3) % 4
        for i in range(7):
            x = -0.135 + i * 0.034 + (0.066 if i >= split else 0.0)
            thing.add(kit.blob(0.021, 1.0, 0.0, 1), paint, at @ moved(x, 0, z), lods=(0,))


def book(thing: kit.Building, at: Matrix, paint: str) -> None:
    thing.box(paint, (0.24, 0.18, 0.05), at.copy(), 0.010, lods=(0, 1))
    thing.box("snow", (0.225, 0.185, 0.03), at @ moved(0.004, -0.004, 0.010), 0.003, lods=(0,))


SCHOOL_BUDGET = (50000, 12000, 2800)


def school(folder: str) -> None:
    """One tall room under a stepped gable with a bell, and beside it an open porch, where one can
    see the children learn."""
    home = kit.Building("school", seed=1524, part="foundation")
    walls = parts.Shell(left=2.3, right=2.3, depth=5.4, ridge=5.25, crooked=0.0)
    half, front, wall, paint = Vector((2.3, 2.7)), -2.7, walls.wall, "clothes_warm"
    floor, out = 0.18, 4.35  # the porch: how high its floor is, and where it ends
    home.block("stone", (half.x * 2 + 0.22, half.y * 2 + 0.22, 0.36), (0, 0, -0.04), bevel=0.05)
    home.block("stone-light", (1.8, 0.50, 0.17), (0, front - 0.27, -0.02), bevel=0.04)
    home.block("stone-light", (1.45, 0.38, 0.33), (0, front - 0.20, -0.02), bevel=0.04)
    deep = 4.86
    grand.footing(home, half.x * 2 + 0.18, half.y * 2 + 0.18)
    grand.footing(home, out - half.x + 0.12, deep - 0.04, (half.x + out) / 2 + 0.08)
    home.block("stone", (1.7, 0.42, 0.40), (0, front - 0.27, -0.36), bevel=0.0)
    home.block("stone", (out - half.x + 0.16, deep, floor), ((half.x + out) / 2 + 0.08, 0, 0), bevel=0.04)
    for i in range(4):
        for j in range(9):
            tone = home.random.choice(("path-light", "path", "clay-light")) if (i + j) % 2 else "wall_shaded-warm"
            at = (half.x + 0.34 + i * 0.47, -2.05 + j * 0.51, floor)
            home.block(tone, (0.455, 0.495, 0.018), at, bevel=0.0, lods=(0,))
    home.part("walls")
    home.block("wall_lit", (half.x * 2, half.y * 2, wall - 0.24), (0, 0, 0.28), bevel=0.05)
    for at, left, right, side in fine.sides_of(walls):
        if side == 1:
            continue  # the porch
        for a, b in [(left, -0.72), (0.72, right)] if side == 0 else [(left, right)]:
            home.box("clay-light", (b - a - 0.1, 0.05, 0.52), at @ moved((a + b) / 2, 0, 0.30), 0.0, lods=(1, 2))
            fine.bricks(home, at @ moved(0, -0.004, 0), a + 0.05, b - 0.05, 0.32, 0.82)
            home.box("stone-light", (b - a, 0.13, 0.07), at @ moved((a + b) / 2, 0, 0.82), 0.02)
    grand.corners(home, half, 0.32, wall - 0.02)
    for turn, y in ((0, front), (180, -front)):
        home.box(
            "stone-light", (half.x * 2 + 0.22, 0.44, 0.14), facing(0, y, wall - 0.02, turn) @ moved(0, 0.12, 0), 0.03
        )
        stepped_gable(home, facing(0, y, 0, turn), half.x + 0.10, wall + 0.12, walls.ridge, turn == 0)
    grand.fine_door(home, facing(0, front, 0.31, 0), 1.0, 1.72, paint)
    home.spot("door", (0, front - 0.85, 0))
    for x in (-1.52, 1.52):
        grand.tall_window(home, facing(x, front, 0.98, 0), 0.60, 1.40, paint, broad=0.25)
        home.spot("light", (x, front - 0.55, 1.6))
        grand.lamp(home, facing(x * 0.505, front, 1.72, 0))
    for y in (-1.6, 0.0, 1.6):
        grand.tall_window(home, facing(-half.x, y, 1.02, -90), 0.66, 1.42, paint, flowers=y == 0.0)
        home.spot("light", (-half.x - 0.55, y, 1.6))
    for x in (-1.0, 0.75):
        grand.tall_window(home, facing(x, -front, 1.02, 180), 0.66, 1.42, paint)
        home.spot("light", (x, -front + 0.55, 1.6))
    fine.creeper(home, facing(1.98, -front + 0.05, 0.3, 180), 0.9, 2.7, 280, lambda x, z: x < 0.24)
    # The porch: arches along its side and at its front end, a wall with the slate at the back.
    pitch, spring, top = 1.52, 1.16, 2.02
    length = pitch * 3
    arches(home, facing(out, 0, 0, 90), pitch, 3, spring, top, floor)
    across = out - 0.15 - half.x
    middle = half.x + across / 2
    radius = across / 2 - 0.20
    end = facing(middle, -length / 2 - 0.15, 0, 0)
    bow = grand.arc(radius, spring, 14)
    outline = [(across / 2, spring), (across / 2, top), (-across / 2, top), (-across / 2, spring), *reversed(bow)]
    home.add(grand.prism(outline, 0.30), "wall_lit", end, tone=0.5)
    grand.arch_stones(home, end, radius, spring, 0.15, 0.09, foot=spring)
    home.box("stone-light", (0.22, 0.32, spring - floor), end @ moved(-across / 2 + 0.11, 0.15, floor), 0.03)
    corner_stones(home, out, -length / 2 - 0.15, spring, top)
    home.block("wall_lit", (across + 0.25, 0.26, top - floor), (middle + 0.05, length / 2, floor), bevel=0.03)
    back = facing(middle, length / 2 - 0.13, 0, 0)
    fine.bricks(home, facing(middle, length / 2 + 0.13, 0, 180), -across / 2, across / 2, floor + 0.02, 0.78)
    # The slate, with today's letters.
    home.box("timber", (1.36, 0.06, 0.92), back @ moved(0, -0.03, 0.78), 0.02)
    home.box("stone-deep", (1.24, 0.03, 0.80), back @ moved(0, -0.06, 0.84), 0.008)
    board = back @ moved(0, -0.080, 0)
    for i, name in enumerate("ABC"):
        letter(home, board @ moved(-0.50 + i * 0.36, 0, 1.28), CHALK[name], 0.26)
    letter(home, board @ moved(-0.46, 0, 0.93), CHALK["fish"], 0.26)
    letter(home, board @ moved(0.16, 0, 0.92), CHALK["house"], 0.24)
    home.box("timber", (1.30, 0.10, 0.03), back @ moved(0, -0.09, 0.78), 0.008, lods=(0, 1))
    # Benches, and the teacher's table beside the slate.
    for y in (-1.45, -0.55, 0.35):
        bench(home, middle - 0.02, y, floor, 1.35)
        for x in (-0.34, 0.34):
            home.spot("seat", (middle + x, y, floor + 0.29), 180)
    home.spot("work", (middle - 0.1, length / 2 - 0.72, floor), 0)
    table = Vector((out - 0.62, length / 2 - 0.62, floor))
    home.block("timber", (0.52, 0.62, 0.06), table + Vector((0, 0, 0.48)), bevel=0.015)
    for x in (-0.19, 0.19):
        for y in (-0.24, 0.24):
            home.block("timber-dark", (0.06, 0.06, 0.49), table + Vector((x, y, 0)), bevel=0.012)
    abacus(home, Matrix.Translation(table + Vector((-0.02, 0.10, 0.54))))
    for i, cover in enumerate(("clothes_cool", "clothes_warm", "green")):
        turn = Matrix.Rotation(0.3 * i - 0.2, 4, "Z")
        book(home, Matrix.Translation(table + Vector((0.02, -0.17, 0.54 + i * 0.052))) @ turn, cover)
    # Bags on pegs along the wall of the house.
    rail = facing(half.x, 0, 0, 90)
    home.box("timber", (2.6, 0.05, 0.09), rail @ moved(-0.5, -0.02, 1.12), 0.012)
    for i in range(6):
        x = -1.6 + i * 0.44
        home.box("dark_wood", (0.03, 0.10, 0.03), rail @ moved(x, -0.07, 1.15), 0.006, lods=(0,))
        if i in (1, 4):
            continue
        cloth = ("timber", "clothes_cool", "orange", "green", "clothes_warm", "timber")[i]
        strap = [Vector((-0.07, -0.05, 0.92)), Vector((0, -0.10, 1.17)), Vector((0.07, -0.05, 0.92))]
        home.add(kit.tube(strap, [0.012] * 3, 4), "timber-dark", rail @ moved(x, 0, 0), lods=(0,))
        home.box(cloth, (0.22, 0.09, 0.19), rail @ moved(x, -0.06, 0.75), 0.03, 0.9)
        home.box(cloth + "-dark", (0.23, 0.03, 0.10), rail @ moved(x, -0.105, 0.84), 0.012, lods=(0,))
    home.spot("light", (middle, -length / 2 - 0.4, 1.7))
    home.part("roof")
    fine.roof(home, walls, 0.36, -0.30)
    # The porch's own roof leans on the house.
    low, high = Vector((out + 0.32, 0, top + 0.02)), Vector((half.x, 0, wall - 0.42))
    rise, run = high.z - low.z, low.x - high.x
    lean, long = math.atan2(rise, run), math.hypot(rise, run)
    side = moved(low.x, 0, low.z) @ Matrix.Rotation(math.pi / 2, 4, "Z") @ Matrix.Rotation(lean, 4, "X")
    home.box("timber-dark", (length + 0.62, long, 0.07), side @ moved(0, long / 2, 0.0), 0.0, lods=(0, 1))
    home.box(fine.TILES[0], (length + 0.64, long, 0.16), side @ moved(0, long / 2, 0.0), 0.0, lods=(2,))
    fine.tiled(home, side @ moved(0, -0.02, 0.03), length + 0.66, long + 0.02)
    for x in (-1, 1):
        home.box(
            "timber", (0.07, long, 0.17), side @ moved(x * (length / 2 + 0.32), long / 2, -0.06), 0.02, lods=(0, 1)
        )
    for i in range(10):
        home.box("timber", (0.09, 0.42, 0.10), side @ moved((i - 4.5) * 0.5, 0.26, -0.10), 0.02, lods=(0,))
    fine.chimney(home, walls, 0.0, 1.55, foot=4.6, above=0.72)
    home.dry = 1.9
    home.finish(folder, lambda at: grand.wobble(at) + Vector((-1.0, 0.20, 0)), SCHOOL_BUDGET, drop=(0.02, 0.08))


def cloth_over(thing: kit.Building, at: Matrix, wide: float, deep: float, high: float, paint: str) -> None:
    """A stall's table under a striped cloth that hangs down in front."""
    thing.box("timber", (wide, deep, 0.06), at @ moved(0, 0, high - 0.06), 0.015)
    for x in (-1, 1):
        for y in (-1, 1):
            spot = at @ moved(x * (wide / 2 - 0.10), y * (deep / 2 - 0.08), 0)
            thing.box("timber-dark", (0.08, 0.08, high - 0.05), spot, 0.0, lods=(0, 1))
    count = round(wide / 0.17)
    for i in range(count):
        x = (i + 0.5) / count * (wide + 0.04) - (wide + 0.04) / 2
        tone = paint if i % 2 == 0 else "wall_lit-light"
        broad = (wide + 0.04) / count
        thing.box(tone, (broad, deep + 0.05, 0.018), at @ moved(x, 0, high), 0.0, lods=(0, 1))
        for y in (-1, 1):
            hang = moved(x, y * (deep / 2 + 0.025), high - 0.26 + 0.02 * (i % 2))
            thing.box(tone, (broad, 0.018, 0.27), at @ hang, 0.0, lods=(0, 1))
    only_far(thing, paint, (wide, deep, high), at)


def loaf(thing: kit.Building, at: Matrix, seed: float) -> None:
    thing.add(kit.blob(0.105, 0.62, 0.05, 1, seed), "path-dark", at @ Matrix.Diagonal((1.5, 1, 1, 1)), lods=(0, 1))
    for i in range(3):
        cut = at @ moved(-0.07 + i * 0.07, 0, 0.052) @ Matrix.Rotation(0.5, 4, "Z")
        thing.box("path-light", (0.018, 0.12, 0.014), cut, 0.0, lods=(0,))


def cheese(thing: kit.Building, at: Matrix, size: float) -> None:
    thing.add(
        kit.turned([(size * 0.94, 0.0), (size, 0.02), (size, 0.09), (size * 0.94, 0.11)], 16),
        "lamplight",
        at,
        lods=(0, 1),
    )


def jug(thing: kit.Building, at: Matrix, size: float, paint: str) -> None:
    shape = [(0.07, 0.0), (0.12, 0.08), (0.13, 0.16), (0.08, 0.27), (0.06, 0.32), (0.085, 0.36), (0.07, 0.36)]
    thing.add(kit.turned([(r * size, z * size) for r, z in shape], 12), paint, at.copy())
    grip = [Vector((0.07, 0, 0.31)), Vector((0.17, 0, 0.29)), Vector((0.18, 0, 0.18)), Vector((0.12, 0, 0.12))]
    thing.add(kit.tube([p * size for p in grip], [0.016 * size] * 4, 5), paint, at.copy(), lods=(0,))


def scales(thing: kit.Building, at: Matrix) -> None:
    """Two bowls on a beam, a little heavier on one side."""
    thing.add(
        kit.turned([(0.10, 0.0), (0.09, 0.03), (0.02, 0.05), (0.018, 0.46), (0.0, 0.50)], 10), "lamplight-dark", at
    )
    left, right = Vector((-0.24, 0, 0.42)), Vector((0.24, 0, 0.48))
    thing.add(kit.tube([left, right], [0.013, 0.013], 5), "lamplight-dark", at.copy(), lods=(0, 1))
    for tip in (left, right):
        foot = tip - Vector((0, 0, 0.25))
        for a in (0.3, 2.4, 4.5):
            rim = foot + Vector((0.095 * math.cos(a), 0.095 * math.sin(a), 0.03))
            thing.add(kit.tube([tip, rim], [0.005, 0.005], 4), "stone-deep", at.copy(), lods=(0,))
        bowl = kit.turned([(0.03, 0.0), (0.08, 0.012), (0.105, 0.04), (0.09, 0.036)], 12)
        thing.add(bowl, "lamplight", at @ Matrix.Translation(foot), lods=(0, 1))


def rolls_of_cloth(thing: kit.Building, at: Matrix, paints: list) -> None:
    for i, paint in enumerate(paints):
        row = 0 if i < 3 else 1
        x = (i - 1) * 0.19 if row == 0 else (i - 3.5) * 0.19
        lying = at @ moved(x, 0.27, 0.09 + row * 0.155) @ Matrix.Rotation(math.pi / 2, 4, "X")
        thing.add(kit.turned([(0.088, 0.0), (0.09, 0.01), (0.09, 0.53), (0.088, 0.54)], 12), paint, lying, lods=(0, 1))
        thing.add(kit.turned([(0.025, -0.02), (0.025, 0.56)], 6), "timber-light", lying, lods=(0,))


HALL_BUDGET = (50000, 12000, 2800)


def ship_vane(thing: kit.Building, at: Matrix) -> None:
    """A small golden ship that turns with the wind, for people who came over the sea."""
    thing.add(kit.tube([Vector((0, 0, 0)), Vector((0, 0, 0.62))], [0.022, 0.014], 6), "stone-deep", at.copy())
    hull = [(-0.26, 0.30), (-0.17, 0.18), (0.17, 0.18), (0.30, 0.34), (0.16, 0.28), (-0.16, 0.27)]
    sails = [[(-0.14, 0.32), (0.02, 0.32), (-0.02, 0.62)], [(0.05, 0.33), (0.21, 0.35), (0.04, 0.58)]]
    for shape in (hull, *sails):
        thing.add(kit.extruded(shape, 0.025, 0.0), "lamplight", at.copy())


def market_hall(folder: str) -> None:
    """Everybody sells under its arches, and above them is the village's own room, where it's
    decided what's fair. A lantern burns on its roof at night."""
    hall = kit.Building("market_hall", seed=1546, part="foundation")
    pitch, floor, spring, top = 2.16, 0.20, 1.36, 2.48
    half = Vector((pitch * 1.5 + 0.15, pitch + 0.15))
    hall.block("stone", (half.x * 2 + 0.42, half.y * 2 + 0.42, floor), (0, 0, 0), bevel=0.05)
    hall.block("stone-light", (half.x * 2 + 0.95, half.y * 2 + 0.95, 0.10), (0, 0, -0.02), bevel=0.04)
    grand.footing(hall, half.x * 2 + 0.89, half.y * 2 + 0.89)
    draw = hall.random
    for i in range(12):
        for j in range(8):
            wide, deep = (half.x * 2 - 0.1) / 12, (half.y * 2 - 0.1) / 8
            at = ((i - 5.5) * wide, (j - 3.5) * deep, floor)
            tone = draw.choice(("path-light", "wall_shaded-warm", "path", "stone-light"))
            hall.block(tone, (wide - 0.014, deep - 0.014, 0.018), at, bevel=0.0, lods=(0,))
    hall.part("walls")
    for turn, away, count in ((0, half.y, 3), (180, half.y, 3), (90, half.x, 2), (-90, half.x, 2)):
        out = Matrix.Rotation(math.radians(turn), 4, "Z") @ moved(0, -away, 0)
        arches(hall, out, pitch, count, spring, top, floor, ends=turn in (0, 180))
    for x in (-half.x, half.x):
        for y in (-half.y, half.y):
            corner_stones(hall, x, y, spring, top)
    hall.box("timber", (half.x * 2 - 0.3, half.y * 2 - 0.3, 0.10), moved(0, 0, top - 0.06), 0.02)
    for i in range(7):
        x = (i - 3) * 0.92
        hall.block("timber-dark", (0.15, half.y * 2 - 0.5, 0.15), (x, 0, top - 0.20), bevel=0.0, lods=(0, 1))
    grand.ledge(hall, half, top, 0.13, 0.07)
    # The room above, a little wider than what it stands on, in timber and brick.
    room = half + Vector((0.16, 0.16))
    low, high = top + 0.13, top + 1.50
    for i in range(14):
        for y in (-1, 1):
            x = (i - 6.5) * 0.52
            hall.block("timber", (0.13, 0.34, 0.13), (x, y * (half.y + 0.10), low - 0.02), bevel=0.0, lods=(0,))
    low += 0.10
    hall.block("wall_lit", (room.x * 2, room.y * 2, high - low), (0, 0, low), bevel=0.03)
    for turn, away, wide, count in (
        (0, room.y, room.x, 3),
        (180, room.y, room.x, 3),
        (90, room.x, room.y, 2),
        (-90, room.x, room.y, 2),
    ):
        wall = Matrix.Rotation(math.radians(turn), 4, "Z") @ moved(0, -away, 0)
        sill = low + 0.46
        for z, thick in ((low, 0.17), (sill - 0.13, 0.12), (high - 0.17, 0.17)):
            hall.box("timber", (wide * 2 + 0.10, 0.14, thick), wall @ moved(0, -0.01, z), 0.025)
        fine.bricks(hall, wall @ moved(0, -0.004, 0), -wide + 0.12, wide - 0.12, low + 0.16, sill - 0.12)
        hall.box("clay-light", (wide * 2 - 0.2, 0.05, 0.24), wall @ moved(0, 0, low + 0.14), 0.0, lods=(1, 2))
        spread = pitch if count == 3 else pitch * 1.02
        posts = [-wide, wide]
        for i in range(count):
            x = (i - (count - 1) / 2) * spread
            posts += [x - 0.56, x + 0.56]
            fine.window(hall, wall @ moved(x, -0.01, sill), 0.98, high - sill - 0.18, "", flowers=turn == 0)
        for x in posts:
            hall.box("timber", (0.15, 0.15, high - low), wall @ moved(x, -0.015, low), 0.025)
        # Braces like a V in the plaster between the windows.
        for i in range(count + 1):
            a = -wide if i == 0 else (i - 1 - (count - 1) / 2) * spread + 0.56
            b = wide if i == count else (i - (count - 1) / 2) * spread - 0.56
            if b - a < 0.42:
                continue
            for p, q in ((a + 0.05, (a + b) / 2), (b - 0.05, (a + b) / 2)):
                ends = [wall @ Vector((p, -0.02, high - 0.2)), wall @ Vector((q, -0.02, sill))]
                hall.beam("timber", ends[0], ends[1], 0.10, 0.0, lods=(0, 1))
    # Stalls under the arches. The middle stays free to walk through.
    stalls = [
        (-pitch, -0.95, "clothes_warm"),
        (pitch, -0.95, "clothes_cool"),
        (-pitch, 1.05, "green"),
        (pitch, 1.05, "orange"),
    ]
    high_up = 0.62
    for i, (x, y, paint) in enumerate(stalls):
        here = moved(x, y, floor)
        cloth_over(hall, here, 1.36, 0.62, high_up, paint)
        hall.spot("work", (x, y + 0.62 if y < 0 else y + 0.60, floor), 0)
        goods = here @ moved(0, 0, high_up + 0.02)
        if i == 0:
            for k in range(6):
                spot = goods @ moved(-0.46 + (k % 3) * 0.27, -0.14 + 0.24 * (k // 3), 0.05)
                loaf(hall, spot @ Matrix.Rotation(draw.uniform(-0.4, 0.4), 4, "Z"), k * 2.1)
            for k, (dx, dy, z) in enumerate(((0.42, 0.08, 0.0), (0.42, 0.08, 0.112), (0.45, -0.17, 0.0))):
                cheese(hall, goods @ moved(dx, dy, z), (0.17, 0.15, 0.11)[k])
        elif i == 1:
            rolls_of_cloth(
                hall, goods @ moved(-0.32, 0, 0), ["clothes_warm", "lamplight", "clothes_cool", "green", "snow"]
            )
            scales(hall, goods @ moved(0.36, 0.0, 0))
        elif i == 2:
            for k, (dx, dy, size) in enumerate(
                ((-0.45, 0.05, 1.0), (-0.16, 0.10, 0.8), (0.12, 0.02, 1.1), (0.42, 0.08, 0.9))
            ):
                jug(
                    hall,
                    goods @ moved(dx, dy, 0) @ Matrix.Rotation(k * 1.4, 4, "Z"),
                    size,
                    ("clay", "clothes_cool-light", "clay-light", "path")[k],
                )
        else:
            for k in range(3):
                cheese(hall, goods @ moved(-0.42 + k * 0.30, 0.10, 0), 0.12)
            for k in range(4):
                loaf(hall, goods @ moved(-0.42 + k * 0.29, -0.16, 0.05), 5 + k * 1.3)
    # A steep stair up to the room, at the back.
    start, climb = Vector((-1.05, 1.55, floor)), Vector((1.75, 0, top - floor))
    for y in (-0.30, 0.30):
        hall.beam("timber", start + Vector((0, y, 0)), start + climb + Vector((0, y, 0)), 0.09, 0.0)
        rail = Vector((0.10, y, 0.46))
        hall.beam("timber-light", start + rail, start + climb * 0.80 + rail, 0.05, 0.0, lods=(0, 1))
        for k in (0.04, 0.42, 0.78):
            post = start + climb * k + Vector((0.08, y, 0))
            hall.block("timber", (0.05, 0.05, 0.50), post, bevel=0.0, lods=(0, 1))
    for i in range(9):
        at = start + climb * ((i + 0.8) / 10)
        hall.block("timber-light", (0.24, 0.58, 0.04), at, bevel=0.0, lods=(0, 1))
    hall.block("dark_wood", (0.95, 0.74, 0.03), start + climb + Vector((-0.30, 0, -0.10)), bevel=0.0, lods=(0, 1))
    front = -half.y
    for x, y, turn, kind in (
        (-pitch - 0.97, -0.98, 92, "apples"),
        (-pitch + 0.98, -0.94, 86, "cabbages"),
        (pitch - 0.98, -0.98, 95, "carrots"),
        (pitch + 0.97, -0.92, 88, "turnips"),
    ):
        stocks.filled(hall, x, y, floor, turn, kind)
    for x in (-pitch, 0, pitch):
        grand.lamp(hall, facing(x + pitch / 2, front, 1.62, 0)) if x < pitch else None
        hall.spot("light", (x, -0.3, 1.9))
    hall.part("roof")
    low = high + 0.06
    ridge = grand.hip_roof(hall, room + Vector((0.40, 0.40)), low, 0.70, 0.0)
    # Eight sided, open to all winds, with a light in it. It's what one knows the hall by, so it
    # stays as it is from any distance.
    foot = ridge - 0.42
    only_far(hall, "wall_lit", (0.80, 0.80, 0.90), moved(0, 0, foot + 0.50))
    hall.keep = True
    turret = moved(0, 0, foot)
    eighth = Matrix.Rotation(math.pi / 8, 4, "Z")
    hall.add(kit.turned([(0.62, 0.0), (0.62, 0.50), (0.70, 0.53), (0.70, 0.60)], 8), "wall_lit", turret @ eighth)
    for i in range(8):
        turn = Matrix.Rotation(math.tau * i / 8, 4, "Z") @ eighth
        hall.box("wall_lit", (0.11, 0.11, 0.70), turret @ turn @ moved(0.54, 0, 0.58), 0.02)
        rail = [
            turret @ (Matrix.Rotation(math.tau * k / 8, 4, "Z") @ eighth @ Vector((0.55, 0, 0.80))) for k in (i, i + 1)
        ]
        hall.beam("wall_lit", rail[0], rail[1], 0.05, 0.01, lods=(0,))
    hall.add(
        kit.turned([(0.0, 0.62), (0.15, 0.66), (0.19, 0.80), (0.15, 0.96), (0.0, 1.02)], 8), "lamplight", turret.copy()
    )
    hall.add(kit.turned([(0.66, 1.26), (0.70, 1.30), (0.70, 1.36)], 8), "wall_lit", turret @ eighth)
    dome = [
        (0.76, 1.36),
        (0.74, 1.42),
        (0.60, 1.50),
        (0.58, 1.62),
        (0.52, 1.82),
        (0.36, 2.02),
        (0.16, 2.16),
        (0.06, 2.34),
        (0.0, 2.46),
    ]
    hall.add(kit.turned(dome, 8), "clothes_cool", turret @ eighth)
    ship_vane(hall, turret @ moved(0, 0, 2.38) @ Matrix.Rotation(-0.35, 4, "Z"))
    hall.keep = False
    hall.spot("light", (0, -0.75, foot + 0.85))
    hall.dry = 2.3
    hall.finish(folder, grand.wobble, HALL_BUDGET, drop=(0.02, 0.08))


if __name__ == "__main__":
    into = kit.start()
    chosen = sys.argv[sys.argv.index("--") + 2 :]
    for make in (school, market_hall):
        if not chosen or make.__name__ in chosen:
            make(into)

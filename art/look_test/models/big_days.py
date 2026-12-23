"""What comes out on the big days: a wedding, a festival and a funeral. big_days.gd puts it up.

blender --background --factory-startup --python models/big_days.py -- <folder> [names]

Legs, posts and poles go on below the ground, so all of it can stand on a slope. What hangs
has its origin where it's tied, and hangs down from there.
"""

import math
import sys
from itertools import pairwise
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit
from places import put

# The paint `lamplight` glows in the dark, so only flames and lanterns have it.
PETALS = ("snow", "clothes_warm-light", "hair_1")
# The colours that cloth comes in, each a part of its own.
CLOTHS = {"red": "clothes_warm", "blue": "clothes_cool", "yellow": "hair_1", "green": "green"}


def flower(thing: kit.Building, at: Vector, out: Vector, size: float, paint: str) -> None:
    """Five petals round a heart, looking along `out`. From afar it's one ball."""
    turn = Matrix.Translation(at) @ out.to_track_quat("Z", "Y").to_matrix().to_4x4()
    for k in range(5):
        petal = turn @ Matrix.Rotation(k * math.tau / 5, 4, "Z") @ Matrix.Translation((size * 0.62, 0, 0))
        thing.add(
            kit.blob(size * 0.52, 0.45, 0.0, 1), paint, petal @ Matrix.Rotation(-0.35, 4, "Y"), tone=0.5, lods=(0,)
        )
    heart = "hair_1" if paint != "hair_1" else "orange"
    thing.add(kit.blob(size * 0.36, 0.8, 0.0, 1), heart, turn @ Matrix.Translation((0, 0, size * 0.16)), lods=(0,))
    thing.add(kit.blob(size * 0.92, 0.6, 0.0, 1), paint, turn, lods=(1,))


def leaf(thing: kit.Building, at: Vector, way: Vector, size: float, paint: str) -> None:
    turn = Matrix.Translation(at + way * size * 0.7) @ way.to_track_quat("X", "Z").to_matrix().to_4x4()
    thing.add(kit.blob(size, 1.0, 0.0, 1), paint, turn @ Matrix.Diagonal((1.15, 0.52, 0.30, 1)), lods=(0,))


def greenery(thing: kit.Building, points: list[Vector], thick: float, leaves: int, flowers: int, size=0.07) -> None:
    """A bough along these points, with leaves all round and flowers on both sides, most of them in front."""
    draw = thing.random
    thing.add(kit.tube(points, [thick] * len(points), 5), "green-dark", lods=(0, 1, 2))

    def on(share: float) -> tuple[Vector, Vector]:
        far = share * (len(points) - 1)
        i = min(int(far), len(points) - 2)
        return points[i].lerp(points[i + 1], far - i), (points[i + 1] - points[i]).normalized()

    for i in range(leaves):
        at, along = on((i + draw.uniform(0.1, 0.9)) / leaves)
        side = along.cross(Vector((0.3, 1.0, 0.2))).normalized()
        out = Matrix.Rotation(i * 2.4, 3, along) @ side
        way = (out + along * draw.uniform(-0.7, 0.7)).normalized()
        leaf(
            thing, at + out * thick * 0.5, way, draw.uniform(0.8, 1.2) * size, ("green", "green-light", "leaves")[i % 3]
        )
    for i in range(flowers):
        at, along = on((i + draw.uniform(0.25, 0.75)) / flowers)
        out = Vector((draw.uniform(-0.5, 0.5), 1.0 if i % 5 in (1, 3) else -1.0, draw.uniform(-0.2, 0.7)))
        out = (out - along * out.dot(along)).normalized()
        flower(thing, at + out * (thick + size * 0.45), out, size * draw.uniform(0.85, 1.2), PETALS[i % 3])


def ribbon(thing: kit.Building, at: Vector, paint: str, size: float = 1.0) -> None:
    """A bow with two tails, in front of whatever it's tied to."""
    for side in (-1, 1):
        loop = kit.blob(0.075 * size, 1.0, 0.0, 1)
        turn = Matrix.Translation(at + Vector((side * 0.075 * size, 0, 0.012))) @ Matrix.Rotation(side * -0.35, 4, "Y")
        thing.add(loop, paint, turn @ Matrix.Diagonal((1.1, 0.5, 0.62, 1)), tone=0.6, lods=(0, 1))
        tail = [at, at + Vector((side * 0.05, -0.01, -0.14)) * size, at + Vector((side * 0.075, 0.0, -0.30)) * size]
        band = kit.tube(tail, [0.022 * size, 0.034 * size, 0.040 * size], 4)
        thing.add(band, paint, tone=0.4, lods=(0, 1))
    thing.add(kit.blob(0.036 * size, 0.9, 0.0, 1), paint, Matrix.Translation(at + Vector((0, -0.03, 0))), lods=(0,))


def flower_arch(folder: str) -> None:
    """Two bent boughs tied together at the top, for a couple to stand under."""
    arch = kit.Building("flower_arch", seed=701)
    way = [Vector((-0.92, 0, -0.45)), Vector((-0.90, 0, 0.0)), Vector((-0.93, 0.0, 0.62)), Vector((-0.90, 0.0, 1.22))]
    way += [
        Vector((-0.90 * math.cos(a), 0.0, 1.22 + 0.86 * math.sin(a))) for a in [math.pi * i / 10 for i in range(1, 10)]
    ]
    way += [Vector((0.90, 0.0, 1.22)), Vector((0.95, 0.0, 0.62)), Vector((0.90, 0, 0.0)), Vector((0.93, 0, -0.45))]
    arch.add(kit.tube(way, [0.062] * len(way), 7), "timber", lods=(0, 1, 2))
    # Full at the top, with bare wood at the foot.
    greenery(arch, way[2:-2], 0.075, 120, 46, 0.082)
    for side in (-1, 1):
        ribbon(arch, Vector((side * 0.93, -0.13, 1.18)), "snow", 1.25)
        for i in range(5):
            stone = kit.blob(0.085, 0.8, 0.15, 1, i + side)
            angle = math.tau * i / 5 + side
            at = put(side * 0.91 + 0.13 * math.cos(angle), 0.12 * math.sin(angle), 0.01)
            arch.add(stone, ("stone", "stone-light")[i % 2], at, lods=(0, 1))
    arch.spot("couple", (-0.27, 0.0, 0.0), 90)
    arch.spot("couple", (0.27, 0.0, 0.0), -90)
    arch.finish(folder, budget=(11000, 2600, 420), drop=(0.0, 0.0))


def garland(folder: str) -> None:
    """Half a metre of it, along x. Strings.hang puts as many in a row as it takes."""
    piece = kit.Building("garland", seed=709)
    greenery(piece, [Vector((x * 0.13 - 0.26, 0, 0)) for x in range(5)], 0.022, 15, 5, 0.062)
    piece.finish(folder, budget=(1500, 300, 24), drop=(0.0, 0.0))


# How far a door garland comes down on each side in every year, as a share of the way from the
# middle of the door's top to just above the ground.
YEARS = (0.46, 0.54, 0.61, 0.68, 0.74, 0.79, 0.84, 0.88, 0.92, 0.96, 1.0)


def round_the_door(share: float, draw=None) -> Vector:
    """A point on a door's frame: 0 is the middle of its top, -1 and 1 are low on both sides."""
    side = -1 if share < 0 else 1
    far = abs(share) * 1.96
    bend, half, rise, top = 0.74, 0.51, 0.40, -0.06
    if far < bend:
        angle = far / bend * math.pi / 2
        at = Vector((side * half * math.sin(angle), 0.0, top - rise + rise * math.cos(angle)))
    else:
        at = Vector((side * half, 0.0, top - rise - (far - bend)))
    if draw:
        at += Vector((draw.uniform(-0.014, 0.014), draw.uniform(-0.008, 0.004), draw.uniform(-0.014, 0.014)))
    return at


def drop_shape(long: float, wide: float, thick: float):
    """A leaf or a petal with a point at both ends, in only eight triangles. It grows along x."""
    part = bmesh.new()
    ends = [part.verts.new((x, 0, 0)) for x in (0.0, long)]
    rim = [part.verts.new((long * 0.45, y, z)) for y, z in ((wide, 0), (0, thick), (-wide, 0), (0, -thick))]
    for i in range(4):
        part.faces.new((ends[0], rim[(i + 1) % 4], rim[i]))
        part.faces.new((ends[1], rim[i], rim[(i + 1) % 4]))
    part.normal_update()
    return part


def door_garland(folder: str) -> None:
    """Hangs round the door of a married couple. `year_0` is from their wedding, and every year
    after it adds a part: a few more leaves and flowers, and a bit more down both sides. The
    origin is just above the top in the middle, on the face of the door's frame."""
    bough = kit.Building("door_garland", seed=761, part="year_0")
    draw = bough.random

    def twig(low: float, high: float, thick: float) -> None:
        steps = max(2, round((high - low) * 9))
        way = [round_the_door(low + (high - low) * i / steps, draw) for i in range(steps + 1)]
        bough.add(kit.tube(way, [thick] * len(way), 4), "green-dark", lods=(0,))
        bough.add(kit.tube([way[0], *way[2:-1:2], way[-1]], [thick] * (2 + len(way[2:-1:2])), 3), "green", lods=(1, 2))

    def hang(at: Vector, along: Vector, size: float, count: int, thick: float) -> None:
        for _ in range(count):
            out = Vector((draw.uniform(-1, 1), draw.uniform(-1.0, -0.15), draw.uniform(-0.8, 0.8))).normalized()
            way = (out + along * draw.uniform(-0.8, 0.8) + Vector((0, 0, -0.25))).normalized()
            turn = Matrix.Translation(at + out * thick) @ way.to_track_quat("X", "Z").to_matrix().to_4x4()
            long = size * draw.uniform(1.7, 2.5)
            bough.add(drop_shape(long, long * 0.30, long * 0.11), draw.choice(GREENS), turn, lods=(0,))

    def bloom(share: float, size: float, paint: str, is_plain=True) -> None:
        out = Vector((draw.uniform(-0.45, 0.45), -1.0, draw.uniform(-0.1, 0.5))).normalized()
        at = round_the_door(share) + out * (0.04 + size * 0.25)
        turn = Matrix.Translation(at) @ out.to_track_quat("Z", "Y").to_matrix().to_4x4()
        for k in range(5):
            petal = turn @ Matrix.Rotation(k * math.tau / 5, 4, "Z") @ Matrix.Rotation(-0.30, 4, "Y")
            bough.add(drop_shape(size * 1.25, size * 0.44, size * 0.20), paint, petal, tone=0.5, lods=(0,))
        heart = turn @ Matrix.Translation((0, 0, size * 0.18))
        bough.add(kit.blob(size * 0.36, 0.8, 0.0, 1), "hair_1" if paint != "hair_1" else "orange", heart, lods=(0,))
        if is_plain:
            bough.add(kit.blob(size * 0.92, 0.6, 0.0, 1), paint, turn, lods=(1,))

    GREENS = ("green", "green-light", "leaves")
    reach = YEARS[0]
    twig(-reach, reach, 0.020)
    for i in range(21):
        share = -reach + 2 * reach * (i + 0.5) / 21
        along = (round_the_door(share + 0.02) - round_the_door(share - 0.02)).normalized()
        hang(round_the_door(share), along, 0.056, 1, 0.012)
    for i, share in enumerate((-0.40, -0.21, 0.21, 0.40)):
        bloom(share, 0.056, PETALS[i % 2])
    ribbon(bough, round_the_door(0.0) + Vector((0, -0.055, 0.0)), "snow", 0.85)
    for year in range(1, len(YEARS)):
        bough.part(f"year_{year}")
        before, reach = YEARS[year - 1], YEARS[year]
        for side in (-1, 1):
            low, high = sorted((side * (before - 0.01), side * reach))
            twig(low, high, 0.020)
            hang(round_the_door(side * reach), Vector((0, 0, -1)), 0.058, 2, 0.010)
            # Fuller all the way, a little farther out than the years before.
            for k in range(3):
                share = side * reach * ((k + (year * 0.382) % 1.0) / 3.0)
                hang(round_the_door(share, draw), Vector((side, 0, -0.3)).normalized(), 0.064, 1, 0.022 + 0.004 * year)
            bloom(
                side * reach * ((year * 0.618 + 0.25 * side) % 1.0),
                draw.uniform(0.052, 0.070),
                PETALS[year % 3],
                year not in (5, 10),
            )
        if year in (5, 10):
            # A ribbon for five years, and one for ten.
            for side in (-1, 1):
                at = round_the_door(side * (0.40 if year == 5 else 0.72)) + Vector((0, -0.075, 0))
                ribbon(bough, at, "clothes_warm-light" if year == 5 else "hair_1", 0.62)
    budget = {"year_0": (800, 260, 60), **{f"year_{y}": (260, 70, 30) for y in range(1, len(YEARS))}}
    budget |= {f"year_{y}": (480, 190, 30) for y in (5, 10)}
    bough.finish(folder, budget=budget, drop=(0.0, 0.0))


def string(folder: str) -> None:
    """Half a metre of string, along x."""
    piece = kit.Building("string", seed=711)
    piece.add(kit.tube([Vector((-0.255, 0, 0)), Vector((0.255, 0, 0))], [0.011] * 2, 5), "path", lods=(0, 1, 2))
    piece.finish(folder, budget=(30, 20, 20), drop=(0.0, 0.0))


def paper_lantern(folder: str) -> None:
    """A round lantern that glows. The bands above and below come in four colours."""
    lamp = kit.Building("paper_lantern", seed=713, part="light")
    side = [(0.075, -0.40), (0.135, -0.35), (0.165, -0.25), (0.135, -0.15), (0.075, -0.10)]
    lamp.add(kit.turned(side, 12), "lamplight", lods=(0, 1, 2), tone=0.6)
    hook = [Vector((0, 0, 0.0)), Vector((0.012, 0, -0.05)), Vector((0, 0, -0.09))]
    lamp.add(kit.tube(hook, [0.009] * 3, 5), "dark_wood", lods=(0, 1))
    for name, paint in CLOTHS.items():
        lamp.part(name)
        paint = "orange" if name == "yellow" else paint
        lamp.add(
            kit.turned([(0.060, -0.075), (0.092, -0.105), (0.128, -0.150), (0.10, -0.150)], 12), paint, lods=(0, 1, 2)
        )
        lamp.add(
            kit.turned([(0.10, -0.350), (0.128, -0.350), (0.092, -0.395), (0.060, -0.425)], 12), paint, lods=(0, 1, 2)
        )
        lamp.add(kit.tube([Vector((0, 0, -0.41)), Vector((0, 0, -0.53))], [0.010, 0.022], 5), paint, lods=(0,))
    lamp.spot("light", (0, 0, -0.25))
    lamp.finish(folder, budget={"light": (300, 160, 60), **dict.fromkeys(CLOTHS, (300, 130, 50))}, drop=(0.0, 0.0))


# A folded paper boat, from end to end: x, how wide it is, how high its rim and its bottom are.
# The water is at z = 0.
FOLDS = [(-0.27, 0.0, 0.205, 0.05), (-0.17, 0.085, 0.120, -0.03), (0.0, 0.125, 0.092, -0.045)]
FOLDS += [(-x, wide, rim, low) for x, wide, rim, low in reversed(FOLDS[:2])]


def paper_side(way: int, low: float, high: float, out: float):
    """One side of the boat, from `low` to `high` of its height, `out` metres from the paper."""
    part = bmesh.new()
    rows = []
    for x, wide, rim, bottom in FOLDS:
        row = []
        for share in (low, high):
            y = way * (wide * (0.50 + 0.50 * share) + out)
            row.append(part.verts.new((x, y, bottom + (rim - bottom) * share)))
        rows.append(row)
    for a, b in pairwise(rows):
        corners = (a[0], b[0], b[1], a[1])
        part.faces.new(corners if (way < 0) == (out >= 0) else corners[::-1])
    return part


def lantern_boat(folder: str) -> None:
    """A paper boat with a small lantern, for the evening after a funeral. The band around it
    has the colour of a family. `light` is what glows, so it can go out by itself."""
    boat = kit.Building("lantern_boat", seed=757, part="boat")
    for way in (-1, 1):
        boat.add(paper_side(way, 0.0, 1.0, 0.0), "wall_lit-light", closed=False, tone=0.55, lods=(0, 1, 2))
        boat.add(paper_side(way, 0.12, 1.0, -0.006), "wall_lit", closed=False, tone=0.4, lods=(0, 1))
    floor = bmesh.new()
    left, right = (
        [floor.verts.new((x, s * wide * 0.6, low + 0.03)) for x, wide, _, low in FOLDS[1:-1]] for s in (-1, 1)
    )
    ends = [floor.verts.new((x, 0.0, low)) for x, _, _, low in (FOLDS[0], FOLDS[-1])]
    for i in range(2):
        floor.faces.new((left[i], left[i + 1], right[i + 1], right[i]))
    floor.faces.new((ends[0], left[0], right[0]))
    floor.faces.new((left[-1], ends[1], right[-1]))
    boat.add(floor, "wall_lit", closed=False, tone=0.35, lods=(0, 1, 2))
    low, high = 0.0, 0.215
    posts = [(x * 0.062, y * 0.062) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for x, y in posts:
        stick = [Vector((x, y, low - 0.005)), Vector((x * 0.92, y * 0.92, high + 0.012))]
        boat.add(kit.tube(stick, [0.0085, 0.0075], 5), "dark_wood", lods=(0, 1))
    for z, wide in ((low + 0.008, 0.136), (high, 0.128)):
        for k in range(4):
            turn = Matrix.Rotation(k * math.pi / 2, 4, "Z") @ Matrix.Translation((0, -wide / 2, z))
            boat.add(kit.rounded((wide, 0.013, 0.013), 0.003, 1.0), "dark_wood", turn, lods=(0,))
    boat.part("light")
    boat.add(
        kit.rounded((0.116, 0.116, high - low - 0.006), 0.012, 0.94),
        "lamplight",
        Matrix.Translation((0, 0, low)),
        tone=0.65,
    )
    for name, paint in CLOTHS.items():
        boat.part(name)
        for way in (-1, 1):
            boat.add(paper_side(way, 0.60, 0.86, 0.004), paint, closed=False, tone=0.5, lods=(0, 1, 2))
    boat.spot("light", (0, 0, 0.12))
    budget = {"boat": (900, 260, 60), "light": (200, 60, 24), **dict.fromkeys(CLOTHS, (40, 30, 20))}
    boat.finish(folder, budget=budget, drop=(0.0, 0.0))


def cloth(outline: list[tuple[float, float]], thick: float, wave: float, step: float = 0.16):
    """A hanging cloth in the x-z plane with soft folds, deeper toward its foot."""
    sheet = kit.extruded(outline, thick, 0.0, step)
    low = min(vert.co.z for vert in sheet.verts)
    for vert in sheet.verts:
        fall = vert.co.z / low
        vert.co.y += wave * fall * math.sin(vert.co.x * 11.0 + vert.co.z * 3.0)
    return sheet


def pennant(folder: str) -> None:
    """A three-cornered flag for a string, in four colours."""
    flag = kit.Building("pennant", seed=719, part="red")
    for name, paint in CLOTHS.items():
        flag.part(name)
        shape = cloth([(-0.125, -0.36), (0.0, -0.36), (0.0, -0.36), (0.125, 0.0), (-0.125, 0.0)][2:], 0.014, 0.018)
        flag.add(shape, paint, lods=(0, 1, 2), tone=0.5)
    flag.finish(folder, budget=dict.fromkeys(CLOTHS, (120, 60, 16)), drop=(0.0, 0.0))


def banner(folder: str) -> None:
    """A tall pole with a crossbar. banner_cloth hangs from its spot `cloth`."""
    pole = kit.Building("banner", seed=727)
    pole.add(kit.turned([(0.062, -0.70), (0.058, 1.2), (0.044, 3.05)], 9), "timber", lods=(0, 1, 2))
    pole.beam("timber-light", (-0.47, -0.055, 2.80), (0.47, -0.055, 2.84), 0.062, 0.016, lods=(0, 1, 2))
    pole.add(kit.blob(0.095, 1.0, 0.0, 2), "hair_1", Matrix.Translation((0, 0, 3.12)), lods=(0, 1, 2))
    pole.add(kit.turned([(0.066, 2.98), (0.075, 3.01), (0.066, 3.05)], 9), "roof-dark", lods=(0,))
    rope = [Vector((0.085 * math.cos(a), 0.075 * math.sin(a) - 0.025, 2.82 + 0.03 * math.sin(a * 2))) for a in range(7)]
    pole.add(kit.tube(rope, [0.014] * 7, 5), "path", lods=(0,))
    for i in range(7):
        angle = math.tau * i / 7
        size = pole.random.uniform(0.11, 0.15)
        at = put(0.17 * math.cos(angle), 0.17 * math.sin(angle), 0.02, i * 50)
        pole.add(kit.blob(size, 0.75, 0.16, 1, i), ("stone", "stone-light", "stone-dark")[i % 3], at, lods=(0, 1))
    pole.spot("cloth", (0, -0.10, 2.80))
    pole.spot("string", (0, 0, 2.95))
    pole.finish(folder, budget=(1500, 420, 90), drop=(0.0, 0.0))


def banner_cloth(folder: str) -> None:
    """A long cloth with a swallowtail and a sun on it, in four colours."""
    flag = kit.Building("banner_cloth", seed=733, part="red")
    for name, paint in CLOTHS.items():
        flag.part(name)
        light = "hair_1" if name != "yellow" else "clothes_warm"
        shape = [(-0.36, 0.0), (-0.34, -1.52), (0.0, -1.22), (0.34, -1.52), (0.36, 0.0)]
        flag.add(cloth(shape, 0.022, 0.045), paint, lods=(0, 1, 2), tone=0.5)
        hem = [(-0.37, -0.09), (-0.37, -0.17), (0.37, -0.17), (0.37, -0.09)]
        flag.add(cloth(hem, 0.034, 0.004), light, lods=(0, 1), tone=0.5)
        # The sun stands a little off the cloth, on both sides, so the folds don't swallow it.
        for face in (-1, 1):
            sun = Matrix.Translation((0.0, face * 0.034, -0.62)) @ Matrix.Rotation(math.pi / 2, 4, "X")
            flag.add(kit.turned([(0.125, -0.012), (0.125, 0.012)], 14), light, sun.copy(), lods=(0, 1), tone=0.6)
            for i in range(8):
                ray = sun @ Matrix.Rotation(math.tau * i / 8, 4, "Z") @ Matrix.Translation((0.19, 0, -0.01))
                flag.box(light, (0.075, 0.036, 0.018), ray, 0.0, lods=(0,))
        for x in (-0.26, 0.0, 0.26):
            flag.box("path", (0.05, 0.10, 0.10), Matrix.Translation((x, 0.045, -0.03)), 0.0, lods=(0,))
    flag.finish(folder, budget=dict.fromkeys(CLOTHS, (900, 240, 40)), drop=(0.0, 0.0))


def loaf(thing, at: Matrix, long: float) -> None:
    thing.add(
        kit.blob(0.10, 1.0, 0.03, 2), "roof", at @ Matrix.Diagonal((long, 0.85, 0.72, 1)), lods=(0, 1, 2), tone=0.3
    )
    for i in (-1, 0, 1):
        cut = at @ Matrix.Translation((i * 0.055 * long, 0, 0.066)) @ Matrix.Rotation(0.5, 4, "Z")
        thing.add(kit.blob(0.035, 1.0, 0.0, 1), "wall_lit", cut @ Matrix.Diagonal((0.45, 1.3, 0.35, 1)), lods=(0,))


def bowl(thing, at: Matrix, wide: float, paint: str) -> None:
    side = [(wide * 0.45, 0.0), (wide * 0.55, 0.012), (wide, 0.075), (wide * 0.92, 0.080), (wide * 0.5, 0.030)]
    thing.add(kit.turned(side, 12), paint, at, lods=(0, 1, 2))


def long_table(folder: str) -> None:
    """A trestle table for six, with a cloth down its middle. The food is a part of its own."""
    table = kit.Building("long_table", seed=739, part="table")
    draw = table.random
    top = 0.60
    for i, y in enumerate((-0.27, 0.0, 0.27)):
        long = 2.5 + draw.uniform(-0.06, 0.06)
        table.block(
            ("timber-light", "path-dark", "timber-light")[i], (long, 0.255, 0.055), (0, y, top - 0.055), bevel=0.016
        )
    for x in (-0.86, 0.86):
        table.block("timber", (0.10, 0.74, 0.07), (x, 0, top - 0.125), bevel=0.016)
        for y in (-1, 1):
            table.beam("timber", (x - 0.15 * y, y * 0.45, -0.65), (x + 0.03 * y, y * 0.16, top - 0.08), 0.075, 0.016)
    table.beam("timber", (-0.86, 0, 0.27), (0.86, 0, 0.27), 0.065, 0.014)
    for drop in (-1, 1):
        table.block("clothes_warm", (0.030, 0.34, 0.20), (drop * 1.275, 0, top - 0.185), bevel=0.006)
        table.block("wall_lit", (0.034, 0.34, 0.035), (drop * 1.275, 0, top - 0.165), bevel=0.0, lods=(0,))
    table.block("clothes_warm", (2.58, 0.34, 0.018), (0, 0, top - 0.001), bevel=0.004)

    table.part("food")
    high = top + 0.018
    # In the middle: a pie, a cheese, bread, fruit and fish.
    pie = [(0.12, 0.0), (0.165, 0.055), (0.172, 0.075), (0.150, 0.085), (0.10, 0.105), (0.02, 0.115)]
    table.add(kit.turned(pie, 14), "roof", put(0.02, 0.0, high), lods=(0, 1, 2), tone=0.4)
    for i in range(3):
        slit = put(0.02, 0, high + 0.108, i * 60) @ Matrix.Translation((0.055, 0, 0))
        table.add(
            kit.blob(0.028, 1.0, 0.0, 1), "clothes_warm-dark", slit @ Matrix.Diagonal((1.2, 0.45, 0.3, 1)), lods=(0,)
        )
    table.add(
        kit.turned([(0.125, 0.0), (0.135, 0.02), (0.135, 0.09), (0.125, 0.10)], 14),
        "roof-light",
        put(0.46, 0.03, high),
        lods=(0, 1, 2),
    )
    table.block("wall_lit", (0.09, 0.075, 0.072), (0.44, -0.20, high), (0, 0, 25), 0.012, lods=(0, 1))
    loaf(table, put(-0.44, 0.07, high + 0.062, 20), 1.5)
    loaf(table, put(-0.36, -0.10, high + 0.055, -15), 1.25)
    bowl(table, put(-0.82, 0.0, high), 0.155, "timber-light")
    for i in range(8):
        r = 0.075 if i < 6 else 0.02
        at = put(-0.82 + r * math.cos(i * 1.05), r * math.sin(i * 1.05), high + (0.085 if i < 6 else 0.135))
        table.add(
            kit.blob(0.050, 0.95, 0.0, 1), ("clothes_warm", "green-light", "clothes_warm")[i % 3], at, lods=(0, 1)
        )
    table.block("timber-light", (0.36, 0.17, 0.022), (0.88, 0.02, high), (0, 0, 8), 0.008, lods=(0, 1))
    for i, y in enumerate((-0.035, 0.055)):
        fish = put(0.88, y, high + 0.048, 8 + i * 9)
        table.add(
            kit.blob(0.10, 1.0, 0.0, 2),
            "clothes_cool-light",
            fish @ Matrix.Diagonal((1.25, 0.36, 0.30, 1)),
            lods=(0, 1),
        )
        table.add(
            kit.blob(0.045, 1.0, 0.0, 1),
            "clothes_cool",
            fish @ Matrix.Translation((-0.145, 0, 0)) @ Matrix.Diagonal((0.7, 0.35, 1.0, 1)),
            lods=(0,),
        )
    # A plate and a cup for each of the six.
    for i, x in enumerate((-0.80, 0.0, 0.80)):
        for y in (-1, 1):
            plate = put(x + 0.03 * y, y * 0.275, top + 0.002)
            table.add(
                kit.turned([(0.055, 0.0), (0.105, 0.014), (0.095, 0.020), (0.05, 0.008)], 12),
                "wall_lit",
                plate,
                lods=(0, 1),
            )
            cup = put(x + 0.17 * y, y * 0.25, top)
            table.add(
                kit.turned([(0.036, 0.0), (0.042, 0.085), (0.034, 0.085), (0.030, 0.06)], 9),
                ("orange", "clay")[i % 2],
                cup,
                lods=(0, 1),
            )
            bite = put(x + 0.03 * y + 0.01, y * 0.275, top + 0.034, i * 40)
            table.add(kit.blob(0.042, 0.65, 0.05, 1, i), ("roof", "clothes_warm", "path")[i], bite, lods=(0,))
    jug = [(0.055, 0.0), (0.085, 0.05), (0.080, 0.11), (0.045, 0.17), (0.058, 0.205), (0.045, 0.205)]
    table.add(kit.turned(jug, 12), "clay", put(-0.13, 0.12, high), lods=(0, 1, 2))
    grip = [Vector((x, 0, z)) for x, z in ((0.05, 0.18), (0.115, 0.165), (0.115, 0.09), (0.08, 0.07))]
    table.add(kit.tube(grip, [0.012] * 4, 5), "clay", put(-0.13, 0.12, high, 50), lods=(0,))
    table.finish(folder, budget={"table": (2200, 600, 200), "food": (6500, 1700, 300)}, drop=(0.0, 0.0))


def long_bench(folder: str) -> None:
    """A split log on four legs, for three. They look to the front."""
    bench = kit.Building("long_bench", seed=743)
    bench.block("timber-light", (2.3, 0.33, 0.085), (0, 0, 0.335), (0.6, 0, 0), 0.030)
    for x in (-0.88, 0.88):
        for y in (-1, 1):
            bench.beam("timber", (x * 1.06, y * 0.19, -0.65), (x, y * 0.085, 0.36), 0.075, 0.016)
    for x in (-0.80, 0.0, 0.80):
        bench.spot("seat", (x, 0.0, 0.42))
    bench.finish(folder, budget=(900, 260, 120), drop=(0.0, 0.0))


def stage(folder: str) -> None:
    """A small stage: planks on posts, a step in front and a frame behind for a garland."""
    deck = kit.Building("stage", seed=751)
    draw = deck.random
    high = 0.36
    for i in range(9):
        y = -0.92 + i * 0.23
        size = (3.2 + draw.uniform(-0.08, 0.08), 0.218, 0.06)
        deck.block(draw.choice(["timber-light", "path-dark", "timber-light"]), size, (0, y, high - 0.06), bevel=0.014)
    for x in (-1.45, 0.0, 1.45):
        deck.beam("timber", (x, -1.0, high - 0.12), (x, 1.0, high - 0.12), 0.11, 0.02)
        for y in (-0.90, 0.90):
            deck.beam("timber", (x, y, -0.75), (x, y, high - 0.06), 0.13, 0.025)
    # Cloth in scallops along the front.
    for i in range(8):
        x = -1.40 + i * 0.40
        swag = [(-0.21, 0.0), (-0.16, -0.12), (0.0, -0.17), (0.16, -0.12), (0.21, 0.0)]
        at = Matrix.Translation((x, -1.055, high - 0.02))
        deck.add(cloth(swag, 0.026, 0.006), ("clothes_warm", "wall_lit")[i % 2], at, lods=(0, 1, 2), tone=0.5)
    deck.block("timber", (0.95, 0.30, 0.95), (0.85, -1.26, -0.77), bevel=0.03)
    for side in (-1, 1):
        deck.beam("timber", (side * 1.48, 1.02, -0.75), (side * 1.44, 1.02, 2.32), 0.12, 0.025)
        deck.beam("timber", (side * 1.45, 1.02, 1.80), (side * 0.98, 1.02, 2.22), 0.075, 0.016)
        ribbon(deck, Vector((side * 1.45, 0.93, 2.05)), "clothes_warm", 1.3)
    deck.beam("timber", (-1.68, 1.02, 2.27), (1.68, 1.02, 2.29), 0.115, 0.025)
    for x, y in ((-0.75, 0.10), (0.0, 0.25), (0.75, 0.10)):
        deck.spot("stand", (x, y, high))
    for side in (-1, 1):
        deck.spot("string", (side * 1.42, 0.93, 2.22))
    deck.finish(folder, budget=(5200, 1400, 400), drop=(0.0, 0.0))


def candles(folder: str) -> None:
    """Three candles on a flat stone. The flames are a part of their own."""
    group = kit.Building("candles", seed=757, part="candles")
    slab = kit.blob(0.21, 0.28, 0.10, 2, 3.0)
    group.add(slab, "stone", put(0, 0, 0.005), lods=(0, 1, 2))
    spots = ((-0.085, 0.01, 0.20, 0.040), (0.055, 0.06, 0.13, 0.043), (0.045, -0.075, 0.085, 0.045))
    for x, y, tall, r in spots:
        wax = [(r * 1.25, 0.0), (r, 0.018), (r * 0.96, tall), (r * 0.72, tall + 0.006), (r * 0.5, tall - 0.012)]
        group.add(kit.turned(wax, 10), "wall_lit", put(x, y, 0.045), lods=(0, 1, 2), tone=0.7)
        drip = [Vector((r * 0.9, 0, tall)), Vector((r * 1.03, 0, tall * 0.72)), Vector((r * 1.03, 0, tall * 0.55))]
        group.add(kit.tube(drip, [0.010, 0.012, 0.014], 5), "wall_lit", put(x, y, 0.045, x * 900), lods=(0,), tone=0.8)
        wick = [Vector((0, 0, tall - 0.01)), Vector((0.004, 0, tall + 0.028))]
        group.add(kit.tube(wick, [0.005] * 2, 4), "dark_wood", put(x, y, 0.045), lods=(0,))
    group.part("burning")
    for x, y, tall, _ in spots:
        flame = [(0.004, 0.0), (0.020, 0.022), (0.017, 0.045), (0.003, 0.085)]
        group.add(kit.turned(flame, 8), "lamplight-light", put(x, y, 0.045 + tall + 0.012), lods=(0, 1, 2), tone=0.9)
    group.spot("light", (0, 0, 0.30))
    group.finish(folder, budget={"candles": (900, 260, 90), "burning": (200, 100, 60)}, drop=(0.0, 0.0))


def bouquet(folder: str) -> None:
    """Flowers tied with a ribbon. It lies along x, on the ground or across somebody's arms."""
    bunch = kit.Building("bouquet", seed=761)
    draw = bunch.random
    for i in range(13):
        spread = Vector((0, 0.60 * (i / 6 - 1.0) * 0.30, 0.055 + 0.075 * (i % 3) / 2))
        head = Vector((draw.uniform(0.17, 0.30) - abs(spread.y) * 0.4, spread.y, spread.z))
        tie = Vector((-0.10, spread.y * 0.12, 0.045 + spread.z * 0.1))
        foot = Vector((-0.27 + draw.uniform(-0.03, 0.03), -spread.y * 0.45, 0.03 + 0.02 * (i % 2)))
        bunch.add(kit.tube([foot, tie, head], [0.009, 0.009, 0.007], 4), "green", lods=(0, 1))
        out = (head - tie).normalized() + Vector((0, 0, 0.55))
        flower(bunch, head, out.normalized(), 0.052, PETALS[i % 3])
        if i % 2:
            way = Vector((0.6, spread.y * 5, 0.35)).normalized()
            leaf(bunch, tie.lerp(head, 0.55), way, 0.05, ("green", "green-light")[i % 4 // 2])
    ball = kit.blob(0.15, 1.0, 0.1, 1)
    bunch.add(ball, "clothes_warm-light", put(0.18, 0, 0.09) @ Matrix.Diagonal((0.7, 1.2, 0.55, 1)), lods=(2,))
    knot = Matrix.Translation((-0.10, 0, 0.048)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
    bunch.add(kit.turned([(0.044, -0.03), (0.050, 0.0), (0.044, 0.03)], 9), "clothes_cool", knot, lods=(0, 1, 2))
    for side in (-1, 1):
        tail = [
            Vector((-0.10, side * 0.03, 0.07)),
            Vector((-0.13, side * 0.10, 0.05)),
            Vector((-0.20, side * 0.13, 0.015)),
        ]
        bunch.add(kit.tube(tail, [0.012, 0.018, 0.020], 4), "clothes_cool", lods=(0,))
    bunch.finish(folder, budget=(3300, 700, 90), drop=(0.0, 0.0))


MAKE = (
    flower_arch,
    garland,
    door_garland,
    string,
    paper_lantern,
    lantern_boat,
    pennant,
    banner,
    banner_cloth,
    long_table,
    long_bench,
    stage,
    candles,
    bouquet,
)

if __name__ == "__main__":
    into = kit.start()
    chosen = sys.argv[sys.argv.index("--") + 2 :]
    for make in MAKE:
        if not chosen or make.__name__ in chosen:
            make(into)

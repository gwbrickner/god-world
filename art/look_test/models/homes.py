"""Things that say who lives in a house: toys, the family's cloth, nets, books, herbs and bread.

blender --background --factory-startup --python models/homes.py -- <folder> [names]

They stand with their back to a wall, which is in the direction of +y, at most 0.45 m from their
middle. `family_cloth` and `herbs` hang: their middle is where they're nailed to the wall.
"""

import math
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import items
import kit
import works
import yard

put = works.put


def ring(radius: float, count: int, high=0.0) -> list[Vector]:
    """Points around the z axis. The last one is the first one again."""
    turns = [math.tau * i / count for i in range(count + 1)]
    return [Vector((radius * math.cos(a), radius * math.sin(a), high)) for a in turns]


def moved(at: Matrix, points: list[Vector]) -> list[Vector]:
    return [at @ point for point in points]


def leaning(x: float, y: float, back: float, side: float = 0.0) -> Matrix:
    """Stands there and leans so many degrees against the wall, and to the side."""
    turn = Matrix.Rotation(math.radians(side), 4, "Y")
    return put(x, y, 0.0) @ Matrix.Rotation(math.radians(-back), 4, "X") @ turn


def basket(thing: kit.Building, at: Matrix, radius: float, high: float) -> None:
    """Woven: bands that bulge one over the other, and a plaited rim."""
    bands = 4
    for i in range(bands):
        r = radius * (0.80 + 0.20 * (i + 1) / bands)
        low, top = high * i / bands, high * (i + 1) / bands
        profile = [(r * 0.94, low), (r, (low + top) / 2), (r * 0.96, top)]
        thing.add(kit.turned(profile, 14), "path" if i % 2 else "path-dark", at.copy())
    thing.add(kit.tube(moved(at, ring(radius, 14, high)), [0.016] * 15, 5), "path-dark", lods=(0, 1))


def toy_horse(thing: kit.Building, at: Matrix) -> None:
    """On wheels, with a string to pull it along."""
    outline = [(-0.125, 0.05), (-0.075, 0.05), (-0.060, 0.12), (0.050, 0.12), (0.065, 0.05), (0.115, 0.05)]
    outline += [(0.115, 0.18), (0.150, 0.25), (0.205, 0.235), (0.225, 0.275), (0.160, 0.345), (0.130, 0.375)]
    outline += [(0.115, 0.335), (0.060, 0.235), (-0.090, 0.225), (-0.130, 0.185)]
    thing.add(kit.extruded(outline, 0.070, 0.010), "timber-light", at.copy())
    thing.box("clothes_warm", (0.100, 0.084, 0.075), at @ put(-0.015, 0, 0.158), 0.012, lods=(0, 1))
    mane = [Vector((0.122, 0, 0.355)), Vector((0.088, 0, 0.315)), Vector((0.050, 0, 0.250))]
    thing.add(kit.tube(moved(at, mane), [0.014, 0.024, 0.012], 5), "hair_3")
    tail = [Vector((-0.125, 0, 0.205)), Vector((-0.170, 0, 0.170)), Vector((-0.175, 0, 0.095))]
    thing.add(kit.tube(moved(at, tail), [0.010, 0.018, 0.005], 5), "hair_3")
    for side in (-1, 1):
        thing.add(kit.blob(0.009, 1.0, 0.0, 1), "eyes", at @ put(0.172, side * 0.036, 0.292), lods=(0,))
    thing.box("timber", (0.330, 0.115, 0.022), at @ put(0, 0, 0.034), 0.006)
    for x in (-0.11, 0.11):
        for side in (-1, 1):
            flat = at @ put(x, side * 0.068, 0.036) @ Matrix.Rotation(math.pi / 2, 4, "X")
            thing.add(kit.turned([(0.036, -0.011), (0.036, 0.011)], 10), "clothes_cool", flat)
    string = [(0.165, 0.0, 0.045), (0.26, -0.03, 0.012), (0.34, 0.03, 0.008), (0.41, -0.01, 0.008)]
    thing.add(kit.tube(moved(at, [Vector(p) for p in string]), [0.006] * 4, 4), "wall_shaded", lods=(0,))


def ball(thing: kit.Building, at: Matrix, radius: float) -> None:
    """Sewn from leather, in three colours."""

    def band(low: float, top: float) -> list[tuple[float, float]]:
        steps = [low + (top - low) * i / 3 for i in range(4)]
        return [(max(radius * math.cos(a), 0.002), radius * math.sin(a)) for a in steps]

    for paint, low, top in (("clothes_cool", -1.57, -0.32), ("wall_lit", -0.32, 0.32), ("clothes_warm", 0.32, 1.57)):
        thing.add(kit.turned(band(low, top), 14), paint, at.copy(), tone=0.6)


def toys(folder: str) -> None:
    """Somebody small was called in to supper."""
    heap = kit.Building("toys", seed=701)
    toy_horse(heap, put(-0.20, -0.12, 0.0, 24))
    ball(heap, put(0.30, -0.20, 0.105) @ Matrix.Rotation(0.6, 4, "X") @ Matrix.Rotation(0.4, 4, "Y"), 0.105)
    # A hoop leans on the wall, with its stick.
    hoop = leaning(0.16, 0.22, 16) @ put(0, 0, 0.29) @ Matrix.Rotation(math.pi / 2, 4, "X")
    heap.add(kit.tube(moved(hoop, ring(0.275, 22)), [0.015] * 23, 6), "path-dark", lods=(0, 1, 2))
    stick = leaning(0.50, 0.18, 17, 6)
    heap.add(kit.tube([stick @ Vector((0, 0, z)) for z in (0.0, 0.46)], [0.012, 0.010], 5), "timber-light")
    # Building blocks, two on top of each other.
    for x, y, z, turn, paint in (
        (0.02, 0.06, 0.0, 14, "green"),
        (0.13, 0.03, 0.0, -20, "roof"),
        (0.07, 0.05, 0.088, 38, "clothes_cool"),
        (0.10, -0.32, 0.0, 52, "clothes_warm"),
    ):
        heap.box(paint, (0.088, 0.088, 0.088), put(x, y, z, turn), 0.009)
    heap.finish(folder)


def family_cloth(folder: str) -> None:
    """A woven cloth on a rod beside the door, in the family's colour (`own_accent`)."""
    cloth = kit.Building("family_cloth", seed=703)
    wide, tall, across, down = 0.46, 0.78, 12, 14

    def at(u: float, v: float, out: float = 0.0) -> Vector:
        """A point of the cloth, so far across and down, and so far in front of it."""
        points = 0.085 * abs(math.sin(math.pi * u * 3)) * max(v * 4 - 3, 0.0)
        wave = 0.014 * v * math.sin(u * 8.0 + 0.7) + 0.030 * v * (1 - v)
        return Vector(((u - 0.5) * wide, -0.022 - wave - out, -v * (tall - 0.085) - points))

    def paint(i: int, j: int) -> str:
        if i in (0, across - 1) or j in (1, 11):
            return "wall_lit"
        return "own_accent-dark" if j in (0, 10, 12) else "own_accent"

    parts = {}
    back = bmesh.new()
    for i in range(across):
        for j in range(down):
            part = parts.setdefault(paint(i, j), bmesh.new())
            corners = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
            part.faces.new([part.verts.new(at(a / across, b / down)) for a, b in corners])
            back.faces.new([back.verts.new(at(a / across, b / down, -0.007)) for a, b in reversed(corners)])
    # A flower sewn on in the middle.
    heart = Vector((0.5, 0.42))
    flower, bud = bmesh.new(), bmesh.new()
    for k in range(8):
        turn = k * math.tau / 8
        long = 0.30 if k % 2 == 0 else 0.22
        petal = [(0.04, 0.0), (long * 0.62, 0.30), (long, 0.0), (long * 0.62, -0.30)]
        spots = [
            heart + Vector((far * math.sin(turn + a), -far * math.cos(turn + a) * wide / tall)) for far, a in petal
        ]
        flower.faces.new([flower.verts.new(at(spot.x, spot.y, 0.005)) for spot in spots])
        rim = heart + Vector((0.085 * math.sin(turn), -0.085 * math.cos(turn) * wide / tall))
        bud.verts.new(at(rim.x, rim.y, 0.009))
    bud.faces.new(list(bud.verts)[::-1])
    parts |= {"wall_lit-light": flower, "roof": bud}
    for name, part in parts.items():
        bmesh.ops.remove_doubles(part, verts=part.verts, dist=0.0001)
        cloth.add(part, name, tone=0.6, closed=False, lods=(0, 1, 2))
    bmesh.ops.remove_doubles(back, verts=back.verts, dist=0.0001)
    cloth.add(back, "own_accent-dark", tone=0.3, closed=False, lods=(0, 1))
    rod = [Vector((-0.29, -0.022, 0.008)), Vector((0.29, -0.022, 0.004))]
    cloth.add(kit.tube(rod, [0.015, 0.015], 6), "timber", lods=(0, 1, 2))
    for side in (-1, 1):
        cloth.add(kit.blob(0.026, 1.0, 0.0, 1), "timber-dark", put(side * 0.295, -0.022, 0.006), lods=(0, 1))
        cloth.beam("stone-deep", (side * 0.20, 0.02, 0.028), (side * 0.20, -0.034, 0.028), 0.018, 0.004, lods=(0, 1))
    cloth.finish(folder)


def net(folder: str) -> None:
    """A fisher's net, hung over two poles to dry, with its floats."""
    rack = kit.Building("net", seed=705)
    high = 1.24
    for x in (-0.66, 0.66):
        rack.beam("timber", (x * 1.05, 0.10, -0.06), (x, 0.16, high + 0.10), 0.062, 0.016)
    rack.beam("timber-light", (-0.76, 0.12, high), (0.76, 0.12, high + 0.02), 0.048, 0.012)

    def hang(u: float, v: float) -> Vector:
        """The net at so much of its width and of its height."""
        sag = 0.10 * math.sin(math.pi * u * 3) ** 2 * (1 - v)
        fall = 0.98 + 0.06 * math.sin(u * 7.0)
        belly = 0.10 + 0.16 * v * v + 0.025 * math.sin(u * 11.0 + v * 3)
        return Vector(((u - 0.5) * 1.30 * (1 - 0.10 * v), 0.16 - belly, high - 0.03 - sag - fall * v))

    # The threads cross at a slant, so it hangs in diamonds.
    count, rows = 11, 9
    for i in range(count + 1):
        for way in (-1, 1):
            line = []
            for k in range(rows + 1):
                u = i / count + way * k / count / 2 * 1.0
                near = abs((u % 2.0 + 2.0) % 2.0)
                line.append(hang(near if near <= 1.0 else 2.0 - near, k / rows))
            far = (0, 1) if i % 2 == 0 else (0,)
            rack.add(kit.tube(line, [0.0065] * len(line), 3), "path", lods=far)
    for v, thick in ((0.0, 0.012), (1.0, 0.013)):
        rope = [hang(i / 14, v) for i in range(15)]
        rack.add(kit.tube(rope, [thick] * 15, 4), "path-dark", lods=(0, 1, 2) if v else (0, 1))
    for i in range(6):
        spot = hang((i + 0.5) / 6, 1.0)
        lean = Matrix.Translation(spot) @ Matrix.Rotation(math.pi / 2, 4, "Y")
        cork = kit.turned([(0.022, -0.045), (0.036, -0.02), (0.036, 0.02), (0.022, 0.045)], 8)
        rack.add(cork, "clay" if i % 2 else "clothes_warm", lean)
    veil = bmesh.new()
    grid = [[veil.verts.new(hang(i / 6, k / 3)) for k in range(4)] for i in range(7)]
    for one, other in zip(grid, grid[1:], strict=False):
        for k in range(3):
            if (k + grid.index(one)) % 2:
                veil.faces.new((one[k], one[k + 1], other[k + 1], other[k]))
    rack.add(veil, "path", tone=0.3, closed=False, lods=(2,))
    for i in range(7):
        # Tied to the pole.
        knot = hang(i / 6, 0.0)
        up = Vector((knot.x, 0.105, high + 0.012))
        rack.add(kit.tube([knot, up], [0.009, 0.011], 4), "path-dark", lods=(0, 1))
    # A float and a coil of rope wait on the ground.
    for i in range(3):
        coil = moved(put(0.36, -0.20, 0.018 + i * 0.026), ring(0.125 - 0.012 * i, 14))
        rack.add(kit.tube(coil, [0.017] * 15, 5), "path-dark", lods=(0, 1) if i < 2 else (0,))
    rack.finish(folder)


def drying_fish(folder: str) -> None:
    """Today's catch on a pole between two forks, and a tub for the next."""
    rack = kit.Building("drying_fish", seed=707)
    draw = rack.random
    for x in (-0.58, 0.58):
        for side in (-1, 1):
            rack.beam("timber", (x, 0.08 + side * 0.24, -0.05), (x * 0.99, 0.08 - side * 0.05, 1.12), 0.055, 0.014)
        lash = kit.turned([(0.052, 0.96), (0.062, 0.985), (0.052, 1.01)], 8)
        rack.add(lash, "path", put(x * 0.99, 0.08, 0), lods=(0,))
    rack.beam("timber-light", (-0.72, 0.08, 1.03), (0.72, 0.08, 1.05), 0.045, 0.012)
    for i in range(6):
        at = put(-0.42 + i * 0.17, 0.08, 1.06, draw.uniform(-16, 16))
        works.fish(rack, at, draw.uniform(0.84, 1.02))
    tub = [(0.150, 0.0), (0.185, 0.17), (0.195, 0.175), (0.176, 0.170), (0.166, 0.13)]
    rack.add(kit.turned(tub, 14), "timber-light", put(0.24, -0.24, 0.0))
    iron = [(0.166, 0.055), (0.178, 0.06), (0.182, 0.085), (0.172, 0.09)]
    rack.add(kit.turned(iron, 14), "stone-deep", put(0.24, -0.24, 0.0), lods=(0, 1))
    rack.add(kit.turned([(0.165, 0.12), (0.165, 0.135)], 12), "clothes_cool-light", put(0.24, -0.24, 0.0))
    for x, y, turn, lean, paint in (
        (0.19, -0.25, 15, -24, "stone-dark"),
        (0.28, -0.20, 70, 18, "clothes_cool-light"),
        (0.27, -0.29, -30, 26, "stone"),
    ):
        # Tails that stick out of the water.
        up = put(x, y, 0.10, turn) @ Matrix.Rotation(math.radians(lean), 4, "Y")
        rack.add(kit.turned([(0.032, 0.0), (0.012, 0.085)], 6), paint, up.copy())
        tail = kit.extruded([(-0.012, 0.07), (0.012, 0.07), (0.055, 0.155), (0, 0.125), (-0.055, 0.155)], 0.014, 0.0)
        rack.add(tail, paint, up.copy(), lods=(0, 1))
    rack.finish(folder)


def book(thing: kit.Building, at: Matrix, size: tuple[float, float, float], paint: str) -> None:
    """Its covers stand out over the pages on three sides."""
    wide, deep, thick = size
    thing.box("wall_lit", (wide - 0.018, deep - 0.012, thick - 0.012), at @ put(0.003, 0, 0.006), 0.0)
    for z in (0.0, thick - 0.008):
        thing.box(paint, (wide, deep, 0.008), at @ put(0, 0, z), 0.0, lods=(0, 1))
    thing.box(paint, (0.012, deep, thick), at @ put(-wide / 2, 0, 0), 0.0, lods=(0, 1))


def books(folder: str) -> None:
    """A scholar's small table, left as it was: an open book, more to read, and a letter begun."""
    desk = kit.Building("books", seed=709)
    top = 0.52
    for x in (-0.32, 0.32):
        for y in (-0.10, 0.22):
            desk.beam("timber", (x * 1.06, y * 1.1, -0.04), (x, y, top), 0.052, 0.014)
        desk.beam("timber-dark", (x, -0.08, 0.17), (x, 0.20, 0.17), 0.036, 0.01, lods=(0, 1))
    for i, y in enumerate((-0.085, 0.065, 0.215)):
        desk.block("timber-light", (0.82, 0.146, 0.034), (0, y, top), (0, 0, (0.8, -0.5, 0.4)[i]), 0.008)
    on = top + 0.035
    high = on
    for paint, size, turn in (
        ("clothes_cool", (0.21, 0.16, 0.046), 8),
        ("clothes_warm", (0.19, 0.15, 0.038), -10),
        ("green", (0.17, 0.13, 0.042), 17),
    ):
        book(desk, put(-0.26, 0.12, high, turn), size, paint)
        high += size[2]
    # The open book: two leaves that bulge up from its middle.
    here = put(0.03, 0.01, on, -7)
    desk.box("hair_3", (0.33, 0.215, 0.010), here.copy(), 0.0)
    for side in (-1, 1):
        steps = [(0.0, 0.012), (0.03, 0.034), (0.08, 0.038), (0.155, 0.020)]
        outline = [(side * x, z) for x, z in steps] + [(side * 0.155, 0.010), (0.0, 0.010)]
        desk.add(kit.extruded(outline, 0.200, 0.0), "wall_lit", here.copy(), tone=0.7)
        for row in range(5):
            wide = 0.095 if row < 4 else 0.055
            place = here @ put(side * 0.088 - (0.095 - wide) / 2, 0.066 - row * 0.032, 0.0362)
            tilt = Matrix.Rotation(math.radians(side * 9), 4, "Y")
            desk.box("hair_3-light", (wide, 0.007, 0.003), place @ tilt, 0.0, lods=(0,))
    # Paper, ink and a quill, and two scrolls.
    desk.box("wall_lit", (0.16, 0.21, 0.004), put(0.30, 0.00, on, 16), 0.0, lods=(0, 1))
    desk.box("wall_shaded", (0.16, 0.21, 0.003), put(0.32, 0.01, on, 4), 0.0, lods=(0,))
    desk.add(kit.turned([(0.030, 0.0), (0.033, 0.025), (0.018, 0.045), (0.022, 0.052)], 9), "eyes", put(0.22, 0.17, on))
    quill = [Vector((0.22, 0.17, on + 0.03)), Vector((0.255, 0.165, on + 0.11)), Vector((0.31, 0.16, on + 0.19))]
    desk.add(kit.tube(quill, [0.004, 0.016, 0.003], 4), "snow", lods=(0, 1))
    for x, y, z, turn in ((0.33, 0.22, 0.022, 4), (0.34, 0.255, 0.022, -5)):
        roll = put(x, y, on + z, turn) @ Matrix.Rotation(math.pi / 2, 4, "Y")
        desk.add(kit.turned([(0.021, -0.10), (0.021, 0.10)], 8), "wall_lit", roll, lods=(0, 1))
        desk.add(kit.turned([(0.0235, -0.012), (0.0235, 0.012)], 8), "clothes_warm", roll, lods=(0,))
    # A stool, and one more book on the ground beside it.
    stool = put(-0.06, -0.30, 0.0)
    for i in range(3):
        a = i * math.tau / 3 + 0.5
        foot, head = (
            Vector((0.13 * math.cos(a), 0.13 * math.sin(a), 0)),
            Vector((0.07 * math.cos(a), 0.07 * math.sin(a), 0.27)),
        )
        desk.add(kit.tube(moved(stool, [foot, head]), [0.020, 0.022], 6), "timber")
    desk.add(kit.turned([(0.135, 0.265), (0.145, 0.285), (0.135, 0.305)], 12), "timber-light", stool)
    book(desk, put(0.27, -0.27, 0.0, 28), (0.20, 0.15, 0.045), "roof")
    desk.finish(folder)


def herbs(folder: str) -> None:
    """Bunches on a string, to hang under the eaves. Each hangs upside down, tied at its stalks."""
    line = kit.Building("herbs", seed=711)
    draw = line.random

    def rope(x: float) -> Vector:
        return Vector((x, -0.055, -0.085 * (1 - (x / 0.62) ** 2)))

    line.add(kit.tube([rope(-0.62 + 1.24 * i / 12) for i in range(13)], [0.008] * 13, 4), "path-dark", lods=(0, 1, 2))
    for side in (-1, 1):
        line.beam("timber-dark", (side * 0.62, 0.02, 0.0), (side * 0.62, -0.075, 0.012), 0.026, 0.006)
    kinds = (("green", "clothes_cool-light"), ("green-light", "snow"), ("green-dark", "clothes_warm-light"))
    for i in range(6):
        leaf, flower = kinds[i % 3]
        top = rope(-0.50 + i * 0.20) + Vector((0, -0.004, 0.026))
        long = draw.uniform(0.24, 0.34)
        line.add(
            kit.turned([(0.017, -0.055), (0.022, -0.04), (0.017, -0.025)], 7),
            "path",
            Matrix.Translation(top),
            lods=(0,),
        )
        for k in range(9):
            a, wide = k * 2.4, 0.018 + 0.052 * math.sqrt(k / 9)
            way = Vector((math.cos(a), math.sin(a) * 0.62, 0)) * wide
            deep = long * draw.uniform(0.78, 1.0)
            stalk = [top + way * 0.25, top + way * 0.2 - Vector((0, 0, 0.045)), top + way * 1.05 - Vector((0, 0, deep))]
            far = (0, 1) if k < 5 else (0,)
            line.add(kit.tube(stalk, [0.005, 0.005, 0.004], 3), "path-dark" if k % 3 == 0 else leaf, lods=far)
            tuft = kit.blob(0.030, 1.5, 0.2, 1, k + i * 9)
            tip = Matrix.Translation(stalk[2] + Vector((0, 0, 0.03)))
            line.add(tuft, flower if k % 2 else leaf, tip @ Matrix.Rotation(draw.uniform(-0.3, 0.3), 4, "Y"), lods=far)
        far = kit.turned([(0.010, 0.0), (0.030, -long * 0.4), (0.085, -long * 0.85), (0.03, -long * 1.05)][::-1], 5)
        line.add(far, leaf, Matrix.Translation(top), lods=(2,))
    line.finish(folder)


def clothesline(folder: str) -> None:
    """As `washing`, but each piece is a part of its own, `cloth_1` to `cloth_6`: as many hang there as
    people live in the house. With fewer, the ones in the middle hang first."""
    line = kit.Building("clothesline", seed=2)

    def hang(x: float) -> float:
        return 1.60 - 0.13 * (1.0 - (x / 1.7) ** 2)

    for x in (-1.7, 1.7):
        line.beam("timber", (x, 0, -0.08), (x * 1.03, 0.0, 1.76), 0.105, 0.03)
        line.beam("timber", (x * 1.02, -0.26, 1.58), (x * 1.02, 0.26, 1.60), 0.075, 0.02)
    rope = [Vector((-1.72 + 3.44 * i / 16, 0, hang(-1.72 + 3.44 * i / 16))) for i in range(17)]
    line.add(kit.tube(rope, [0.011] * 17, 6), "wall_shaded")
    tub = [(0.20, 0.0), (0.27, 0.20), (0.285, 0.21), (0.255, 0.205), (0.24, 0.12)]
    line.add(kit.turned(tub, 18), "timber-light", put(0.4, -0.55, 0.0))
    iron = [(0.232, 0.07), (0.247, 0.075), (0.255, 0.105), (0.24, 0.11)]
    line.add(kit.turned(iron, 18), "stone-deep", put(0.4, -0.55, 0.0))
    line.add(kit.blob(0.19, 0.55, 0.3, 2, 2), "snow", put(0.4, -0.55, 0.17))
    for number, (x, wide, tall, paint, kind) in enumerate(
        (
            (-0.26, 0.44, 0.52, "clothes_cool", "shirt"),
            (0.33, 0.38, 0.66, "snow", "sheet"),
            (-0.84, 0.36, 0.60, "wall_lit", "sheet"),
            (0.80, 0.34, 0.58, "timber-light", "trousers"),
            (-1.33, 0.36, 0.48, "clothes_warm", "shirt"),
            (1.31, 0.36, 0.44, "green", "shirt"),
        ),
        1,
    ):
        line.part(f"cloth_{number}")
        at = put(x, 0, hang(x) - 0.005)
        if kind == "trousers":
            line.add(yard.cloth(wide, 0.18, number * 1.3, 0.0, 8, 2), paint, at.copy(), tone=0.6)
            for side in (-1, 1):
                leg = at @ put(side * wide * 0.27, -0.004, -0.15) @ Matrix.Rotation(-side * 0.05, 4, "Y")
                line.add(yard.cloth(wide * 0.44, tall - 0.15, number + side, 0.0, 4, 5), paint, leg, tone=0.5)
        else:
            line.add(yard.cloth(wide, tall, number * 1.3, 0.0, 10, 7), paint, at.copy(), tone=0.6)
        if kind == "shirt":
            for side in (-1, 1):
                sleeve = at @ put(side * wide * 0.50, 0.012, -0.015) @ Matrix.Rotation(-side * 0.34, 4, "Y")
                line.add(yard.cloth(0.14, 0.26, number * 1.3, 0.0, 4, 3), paint, sleeve, tone=0.5)
        for side in (-1, 1):
            peg = x + side * wide * 0.40
            line.add(kit.rounded((0.024, 0.04, 0.085), 0.007, 1.0), "timber-light", put(peg, 0, hang(peg) - 0.045))
    line.finish(folder, budget=(6000, 1500, 400))


def farm_tools(folder: str) -> None:
    """A hoe and a fork lean on the wall behind two sacks of grain, and a hat waits for the morning."""
    corner = kit.Building("farm_tools", seed=715)
    works.sack(corner, -0.26, 0.02, 0.0, 0.92, "wall_shaded")
    works.sack(corner, 0.10, -0.06, 0.0, 0.80, "path")
    items.handled(corner, "hoe", leaning(0.36, 0.08, 14, -5) @ put(0, 0, 0, 200))
    fork = leaning(0.50, 0.06, 15, 5)
    corner.add(kit.tube([fork @ Vector((0, 0, 0)), fork @ Vector((0, 0, 0.84))], [0.018, 0.020], 7), "path-dark")
    bar = [fork @ Vector((x, 0, 0.84 + 0.02 * abs(x) * 10)) for x in (-0.075, 0.0, 0.075)]
    corner.add(kit.tube(bar, [0.012, 0.015, 0.012], 5), "stone-dark")
    for x in (-0.075, 0.0, 0.075):
        tine = [Vector((x, 0, 0.845)), Vector((x, -0.02, 0.95)), Vector((x, -0.008, 1.06))]
        corner.add(kit.tube(moved(fork, tine), [0.011, 0.010, 0.004], 5), "stone")
    # The straw hat on the sack's neck.
    hat = put(0.10, -0.06, 0.40, 0) @ Matrix.Rotation(0.18, 4, "X")
    corner.add(
        kit.turned([(0.200, 0.0), (0.205, 0.010), (0.105, 0.032), (0.095, 0.095), (0.055, 0.118)], 14), "roof", hat
    )
    corner.add(kit.turned([(0.107, 0.030), (0.109, 0.050), (0.100, 0.055)], 14), "clothes_warm", hat, lods=(0, 1))
    # Grain that ran out of a hole.
    for i in range(9):
        a, far = i * 2.4, 0.035 * math.sqrt(i + 1)
        grain = put(-0.30 + far * math.cos(a), -0.27 + far * 0.6 * math.sin(a), 0.004, i * 40)
        corner.add(kit.blob(0.016, 0.5, 0.0, 1), "roof", grain, lods=(0,))
    corner.finish(folder)


def loaf(thing: kit.Building, at: Matrix, size: float) -> None:
    """With three cuts that opened in the oven."""
    long, wide, high = 0.165 * size, 0.108 * size, 0.074 * size
    bread = kit.blob(1.0, 1.0, 0.0, 2)
    for vert in bread.verts:
        vert.co = Vector((vert.co.x * long, vert.co.y * wide, max(vert.co.z, -0.3) * high))
    thing.add(bread, "hair_1", at.copy(), tone=0.55)
    for i in range(3):
        line = []
        for k in range(5):
            y = (k - 2) * 0.30
            x = (i - 1) * 0.46 + y * 0.30
            line.append(at @ Vector((x * long, y * wide, math.sqrt(max(1 - x * x - y * y, 0.0)) * high)))
        thing.add(kit.tube(line, [0.003, 0.010, 0.012, 0.010, 0.003], 4), "wall_lit", lods=(0,))


def bread_basket(folder: str) -> None:
    """A baker's corner: loaves in a basket, an open sack of flour, and the peel."""
    corner = kit.Building("bread_basket", seed=717)
    here = put(-0.22, -0.06, 0.0, 10)
    basket(corner, here, 0.23, 0.20)
    corner.add(kit.turned([(0.20, 0.10), (0.20, 0.155)], 12), "wall_lit", here.copy(), tone=0.7)
    for x, y, z, turn, size in (
        (-0.07, -0.06, 0.185, 20, 0.82),
        (0.09, -0.02, 0.185, 75, 0.80),
        (-0.04, 0.09, 0.185, -15, 0.80),
        (0.02, 0.02, 0.265, 48, 0.86),
    ):
        loaf(corner, here @ put(x, y, z, turn), size)
    for side in (-1, 1):
        long = [
            Vector((side * 0.05, side * 0.08, 0.14)),
            Vector((side * 0.13, side * 0.15, 0.36)),
            Vector((side * 0.17, side * 0.19, 0.44)),
        ]
        corner.add(kit.tube(moved(here, long), [0.027, 0.030, 0.021], 7), "hair_1", tone=0.45)
    # The sack is rolled down, and the flour stands in it as a small hill.
    flour = put(0.26, 0.02, 0.0)
    shape = [(0.15, 0.0), (0.205, 0.09), (0.20, 0.23), (0.185, 0.29), (0.215, 0.31), (0.205, 0.345), (0.165, 0.335)]
    corner.add(kit.turned(shape, 12), "wall_shaded", flour)
    corner.add(kit.turned([(0.17, 0.27), (0.165, 0.325), (0.10, 0.365), (0.02, 0.385)], 12), "snow", flour)
    scoop = flour @ put(0.03, -0.05, 0.36, 40) @ Matrix.Rotation(0.5, 4, "Y")
    corner.add(kit.tube(moved(scoop, [Vector((0, 0, 0)), Vector((0.15, 0, 0.0))]), [0.012, 0.014], 6), "timber")
    corner.add(kit.blob(0.050, 0.55, 0.0, 1), "timber-light", scoop @ put(-0.03, 0, 0.0))
    # The peel that the loaves go into the oven on.
    peel = leaning(0.02, 0.16, 11, 3)
    corner.add(kit.tube(moved(peel, [Vector((0, 0, 0.0)), Vector((0, 0, 0.80))]), [0.017, 0.018], 6), "timber")
    blade = [
        (-0.03, 0.0),
        (0.03, 0.0),
        (0.105, 0.08),
        (0.11, 0.26),
        (0.07, 0.34),
        (-0.07, 0.34),
        (-0.11, 0.26),
        (-0.105, 0.08),
    ]
    corner.add(kit.extruded(blade, 0.020, 0.004), "timber-light", peel @ put(0, 0, 0.78))
    corner.finish(folder)


def cart(folder: str) -> None:
    """A hand cart that rests on its legs. The part `load` is what lies in it."""
    wagon = kit.Building("cart", seed=719)
    floor = 0.40
    for i in range(5):
        wagon.block("timber-light", (0.99, 0.142, 0.034), (0, (i - 2) * 0.148, floor), (0, 0, 0), 0.008)
    for side in (-1, 1):
        y = side * 0.385
        # The shafts go on in front as handles.
        shaft = [(-0.52, y * 0.94, floor - 0.035), (0.50, y * 0.94, floor - 0.035), (1.02, y * 0.80, floor + 0.07)]
        for one, other in zip(shaft, shaft[1:], strict=False):
            wagon.beam("timber", one, other, 0.055, 0.014)
        grip = [Vector((0.98, y * 0.808, floor + 0.092)), Vector((1.14, y * 0.77, floor + 0.12))]
        wagon.add(kit.tube(grip, [0.026, 0.024], 7), "path-dark", lods=(0, 1))
        for x in (-0.46, 0.0, 0.46):
            wagon.beam("timber", (x, y, floor - 0.02), (x * 1.05, y * 1.10, floor + 0.27), 0.042, 0.010, lods=(0, 1))
        for z in (0.06, 0.19):
            lean = Matrix.Rotation(-side * 0.14, 4, "X")
            wagon.box("timber-light", (1.03, 0.024, 0.105), put(0, y * (1 + z * 0.35), floor + z) @ lean, 0.007)
        wagon.beam("timber", (0.42, y * 0.90, floor), (0.46, y * 0.92, -0.02), 0.045, 0.012)
    for x, lean in ((-0.51, -0.12), (0.51, 0.12)):
        for z in (0.06, 0.19):
            wagon.box(
                "timber-light",
                (0.024, 0.76, 0.105),
                put(x * (1 + z * 0.2), 0, floor + z) @ Matrix.Rotation(lean, 4, "Y"),
                0.007,
            )
    axle = [Vector((-0.12, -0.56, 0.33)), Vector((-0.12, 0.56, 0.33))]
    wagon.add(kit.tube(axle, [0.028, 0.028], 7), "timber-dark")
    for side in (-1, 1):
        wheel = put(-0.12, side * 0.50, 0.33) @ Matrix.Rotation(math.pi / 2, 4, "X")
        rim = bmesh.new()
        rings = []
        for r, z in ((0.285, -0.026), (0.335, -0.026), (0.335, 0.026), (0.285, 0.026)):
            rings.append([rim.verts.new(p + Vector((0, 0, z))) for p in ring(r, 18)[:-1]])
        for one, other in zip(rings, [*rings[1:], rings[0]], strict=True):
            for i in range(18):
                j = (i + 1) % 18
                rim.faces.new((one[i], one[j], other[j], other[i]))
        wagon.add(rim, "timber", wheel, lods=(0, 1, 2))
        for i in range(8):
            spoke = wheel @ Matrix.Rotation(i * math.tau / 8, 4, "Z")
            line = [spoke @ Vector((0.05, 0, 0)), spoke @ Vector((0.295, 0, 0))]
            wagon.add(kit.tube(line, [0.019, 0.015], 5), "timber-light", lods=(0, 1) if i % 2 else (0, 1, 2))
        wagon.add(kit.turned([(0.05, -0.05), (0.064, -0.03), (0.064, 0.03), (0.05, 0.05)], 9), "timber-dark", wheel)
    wagon.part("load")
    on = floor + 0.035
    works.sack(wagon, -0.28, 0.17, on, 0.78, "wall_shaded")
    works.sack(wagon, -0.30, -0.18, on, 0.72, "path")
    works.crate(wagon, 0.13, 0.12, on, 8, 0.36)
    for i, (x, y) in enumerate(((0.05, 0.05), (0.20, 0.06), (0.08, 0.20), (0.22, 0.19))):
        wagon.add(kit.blob(0.066, 0.9, 0.05, 1, i), ("green-light", "roof")[i % 2], put(x, y, on + 0.30), lods=(0, 1))
    for x, y, size in ((0.10, -0.22, 0.12), (0.34, -0.20, 0.095)):
        pumpkin = kit.blob(size, 0.78, 0.0, 2)
        for vert in pumpkin.verts:
            rib = 0.91 + 0.09 * abs(math.cos(math.atan2(vert.co.y, vert.co.x) * 4))
            vert.co.x, vert.co.y = vert.co.x * rib, vert.co.y * rib
        wagon.add(pumpkin, "orange", put(x, y, on + size * 0.72))
        stalk = [Vector((x, y, on + size * 1.40)), Vector((x + 0.02, y + 0.01, on + size * 1.40 + 0.06))]
        wagon.add(kit.tube(stalk, [0.014, 0.010], 5), "green-dark", lods=(0, 1))
    wagon.finish(folder, budget=(6000, 1500, 400))


MAKERS = (toys, family_cloth, net, drying_fish, books, herbs, clothesline, farm_tools, bread_basket, cart)

if __name__ == "__main__":
    into = kit.start()
    chosen = sys.argv[sys.argv.index("--") + 2 :]
    for make in MAKERS:
        if not chosen or make.__name__ in chosen:
            make(into)

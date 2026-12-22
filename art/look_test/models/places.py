"""Places in the village that nobody lives in. The well is its heart.

blender --background --factory-startup --python models/places.py -- <folder> [names]
"""

import math
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit
import shell as parts


def put(x: float, y: float, z: float, turn: float = 0.0) -> Matrix:
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(turn), 4, "Z")


def bucket(thing: kit.Building, at: Matrix, full: bool = True) -> None:
    """A small wooden bucket with two hoops and a rope handle."""
    outside = [(0.115, 0.0), (0.155, 0.25), (0.135, 0.25), (0.125, 0.19)]
    thing.add(kit.turned(outside, 11), "timber-light", at.copy())
    for z, r in ((0.05, 0.126), (0.18, 0.147)):
        ring = [(r - 0.01, z - 0.018), (r + 0.007, z - 0.014), (r + 0.007, z + 0.014), (r - 0.01, z + 0.018)]
        thing.add(kit.turned(ring, 11), "stone-deep", at.copy(), lods=(0,))
    if full:
        thing.add(kit.turned([(0.128, 0.19), (0.130, 0.205)], 11), "clothes_cool-light", at.copy(), lods=(0,))
    loop = []
    for i in range(9):
        angle = math.pi * i / 8
        loop.append(Vector((0.145 * math.cos(angle), 0, 0.23 + 0.20 * math.sin(angle))))
    thing.add(kit.tube(loop, [0.012] * 9, 5), "path-dark", at.copy(), lods=(0,))


def well(folder: str) -> None:
    """A ring of old stones with a windlass, a small thatched roof and a lantern."""
    place = kit.Building("well", seed=61)
    draw = place.random
    # Flat stones round it, worn by everybody who ever fetched water here.
    for ring, (radius, count) in enumerate(((1.10, 13), (1.42, 15))):
        for i in range(count):
            if ring == 1 and draw.random() < 0.35:
                continue
            angle = 360 * (i + draw.uniform(-0.15, 0.15)) / count
            size = (draw.uniform(0.38, 0.50), draw.uniform(0.27, 0.34), 0.14)
            far = radius + draw.uniform(-0.04, 0.05)
            at = Matrix.Rotation(math.radians(angle), 4, "Z") @ put(0, -far, -0.09, draw.uniform(-9, 9))
            place.box(draw.choice(["stone-light", "stone", "stone-dark"]), size, at, 0.045)
    # The wall: three rows of rough stones and a flatter one on top.
    for row in range(4):
        count, top = 12, row == 3
        for i in range(count):
            angle = 360 * (i + 0.5 * (row % 2) + draw.uniform(-0.08, 0.08)) / count
            wide = math.tau * 0.80 / count * (1.03 if top else draw.uniform(0.94, 1.03))
            size = (wide, 0.36 if top else draw.uniform(0.27, 0.32), 0.13 if top else 0.235)
            at = Matrix.Rotation(math.radians(angle), 4, "Z")
            at = at @ put(0, -0.79 - draw.uniform(-0.02, 0.03), row * 0.215 - 0.02, draw.uniform(-3, 3))
            paint = "stone-light" if top else draw.choice(["stone", "stone", "stone-light", "stone-dark"])
            place.box(paint, size, at, 0.05)
    place.add(kit.turned([(0.67, -0.02), (0.67, 0.40)], 20), "clothes_cool-dark", tone=0.3)
    for i in range(9):
        angle = draw.uniform(0, math.tau)
        at = put(0.93 * math.cos(angle), 0.93 * math.sin(angle), draw.uniform(0.02, 0.5))
        place.add(kit.blob(draw.uniform(0.05, 0.10), 0.55, 0.2, 1, i), "green", at, lods=(0,))
    # Two posts, a windlass between them and the bucket on its rope.
    for side in (-1, 1):
        x = side * 0.98
        place.beam("timber", (x, 0, -0.05), (x - side * 0.03, 0.02, 2.06), 0.15)
        for y in (-0.30, 0.30):
            place.beam("timber-dark", (x, 0, 1.62), (x - side * 0.02, y * 1.15, 1.93), 0.08, 0.02, lods=(0, 1))
    place.beam("timber", (-1.22, 0, 2.30), (1.22, 0.01, 2.33), 0.11, 0.03)
    for side in (-1, 1):
        for x in (-0.96, 0.96):
            place.beam("timber", (x, side * 0.66, 1.80), (x, side * -0.02, 2.36), 0.09, 0.025, lods=(0, 1))
    roller = [Vector((-1.10, 0, 1.36)), Vector((0, 0, 1.36)), Vector((1.16, 0, 1.36))]
    place.add(kit.tube(roller, [0.085, 0.09, 0.085], 9), "timber-light", lods=(0, 1, 2))
    for i in range(7):
        coil = kit.turned([(0.09, -0.02), (0.112, -0.012), (0.112, 0.012), (0.09, 0.02)], 10)
        turn = put(-0.13 + i * 0.042, 0, 1.36) @ Matrix.Rotation(math.radians(90 + draw.uniform(-5, 5)), 4, "Y")
        place.add(coil, "path-dark", turn, lods=(0,))
    crank = [
        Vector(at)
        for at in ((1.12, 0, 1.36), (1.22, 0, 1.36), (1.23, -0.12, 1.16), (1.24, -0.20, 1.05), (1.40, -0.20, 1.05))
    ]
    place.add(kit.tube(crank, [0.026] * 5, 7), "stone-deep", lods=(0, 1))
    place.add(
        kit.tube([Vector((0.05, -0.1, 1.36)), Vector((0.05, -0.1, 0.98))], [0.014] * 2, 5), "path-dark", lods=(0, 1)
    )
    bucket(place, put(0.05, -0.1, 0.58, 20))
    bucket(place, put(-0.52, -0.60, 0.76, 60))
    bucket(place, put(1.32, -0.95, 0.03, -30), full=False)
    # The roof: long straw like on the houses, from the ridge almost to the eaves.
    straw = kit.Straw(draw, blunt=0.62)
    for side in (-1, 1):
        out = Vector((0, side * 0.64, 0.77))
        for row, (near, far) in enumerate(((0.10, 1.00), (-0.06, 0.80), (-0.12, 0.42))):
            count = 27
            for i in range(count):
                x = -1.31 + 2.62 * (i + 0.5 + draw.uniform(-0.35, 0.35)) / count
                up = 2.44 + row * 0.040
                root = Vector((x, side * near, up - near * 0.82))
                reach = far + draw.uniform(-0.11, 0.09)
                tip = Vector((x + draw.uniform(-0.07, 0.07), side * reach, up - reach * 0.82))
                straw.bundle(root, tip, out, draw.uniform(0.12, 0.18), draw.uniform(0.05, 0.08), under=True)
        # Loose straws that slipped out.
        for _ in range(40):
            x, y = draw.uniform(-1.25, 1.25), draw.choice([0.97, 0.97, 0.78, 0.40])
            a = Vector((x, side * (y - 0.12), 2.53 - (y - 0.12) * 0.82))
            drop = draw.uniform(0.08, 0.20)
            b = Vector((x + draw.uniform(-0.08, 0.08), side * (y + drop), 2.55 - (y + drop) * 0.86))
            place.add(kit.tube([a, b], [0.010, 0.003], 3), draw.choice(straw.paints), lods=(0,))
    straw.add_to(place, lods=(0, 1))
    ridge = [Vector((-1.36, 0, 2.52)), Vector((0, 0, 2.47)), Vector((1.36, 0, 2.53))]
    place.add(kit.tube(ridge, [0.095, 0.085, 0.095], 7), "roof", tone=0.6, lods=(0, 1))
    for x in (-0.95, -0.32, 0.32, 0.95):
        tie = kit.turned([(0.10, -0.03), (0.108, 0.0), (0.10, 0.03)], 8)
        place.add(tie, "path-dark", put(x, 0, 2.50) @ Matrix.Rotation(math.pi / 2, 4, "Y"), lods=(0,))
    for side in (-1, 1):
        slab = Matrix.Translation((0, side * 0.46, 2.08)) @ Matrix.Rotation(-side * 0.687, 4, "X")
        place.box("roof", (2.6, 1.16, 0.10), slab, lods=(2,))
    parts.lantern(place, parts.Shell(depth=0.14), x=-0.98, z=1.28)
    place.spot("work", (0.0, -1.30, 0.0), 180)
    place.spot("work", (1.35, 0.35, 0.0), 90)
    place.spot("work", (-1.35, 0.2, 0.0), -90)

    def bend(at: Vector) -> Vector:
        # It has leaned a little ever since the first winter.
        up = max(at.z - 0.8, 0.0)
        return at + Vector((0.045 * up, 0.02 * up, 0.0))

    place.finish(folder, bend, budget=(12000, 3000, 800), drop=(0.03, 0.09))


def mound(place: kit.Building) -> None:
    """The bed of a grave, edged with small stones."""
    draw = place.random
    bed = kit.blob(1.0, 0.16, 0.06, 2, 2.0)
    for vert in bed.verts:
        vert.co.x *= 0.40
        vert.co.y = vert.co.y * 0.80 - 0.10
    place.add(bed, "grass", lods=(0, 1, 2))
    for i in range(16):
        angle = math.tau * (i + draw.uniform(-0.2, 0.2)) / 16
        at = put(0.47 * math.cos(angle), 0.88 * math.sin(angle) - 0.10, -0.02, math.degrees(angle))
        size = (0.13, draw.uniform(0.17, 0.25), draw.uniform(0.09, 0.14))
        place.box(draw.choice(["stone", "stone-light", "stone-dark"]), size, at, 0.035)


def posy(place: kit.Building, at: Vector, count: int = 9) -> None:
    """Flowers that somebody brought. A part of its own, so they can come and go."""
    draw = place.random
    for i in range(count):
        off = Vector((draw.gauss(0, 0.10), draw.gauss(0, 0.07), 0))
        tip = at + off * 1.5 + Vector((0, 0, draw.uniform(0.12, 0.20)))
        place.add(kit.tube([at + off * 0.5, tip], [0.010, 0.007], 3), "green", lods=(0,))
        paint = ("snow", "clothes_warm", "lamplight")[i % 3]
        place.add(kit.blob(0.042, 0.7, 0.1, 1, i), paint, Matrix.Translation(tip), lods=(0, 1))


def graves(folder: str) -> None:
    """Three kinds, small and gentle: a round stone, a wooden marker with a roof, and a cairn."""
    stone = kit.Building("grave", seed=111)
    mound(stone)
    head = kit.extruded(kit.arch(0.58, 0.82, 0.29), 0.17, 0.04, 0.5)
    stone.add(head, "stone-light", put(0, 0.80, -0.05, 2) @ Matrix.Rotation(-0.06, 4, "X"), lods=(0, 1, 2))
    stone.add(kit.blob(0.11, 0.4, 0.2, 1, 1), "green", put(-0.17, 0.80, 0.70), lods=(0, 1))
    # A small sun, cut into the stone.
    sun = put(0.0, 0.705, 0.50)
    disc = kit.turned([(0.062, -0.012), (0.062, 0.012)], 10)
    stone.add(disc, "stone-deep", sun @ Matrix.Rotation(math.pi / 2, 4, "X"), lods=(0,))
    for i in range(8):
        ray = sun @ Matrix.Rotation(math.tau * i / 8, 4, "Y") @ Matrix.Translation((0, 0, 0.09))
        stone.box("stone-deep", (0.022, 0.024, 0.065), ray, 0.0, lods=(0,))
    stone.part("flowers")
    posy(stone, Vector((0.05, 0.45, 0.12)))
    stone.finish(folder)

    wood = kit.Building("grave_02", seed=113)
    mound(wood)
    wood.beam("timber", (0, 0.80, -0.1), (0.02, 0.82, 1.02), 0.12, 0.03)
    wood.block("timber-light", (0.52, 0.055, 0.26), (0.01, 0.73, 0.50), (0, 2, 0), 0.02)
    for z in (0.57, 0.67):
        wood.block("dark_wood", (0.34, 0.012, 0.022), (0.01, 0.70, z), (0, 2, 0), 0.0, lods=(0,))
    for side in (-1, 1):
        slab = Matrix.Translation((0.02 + side * 0.15, 0.80, 1.0)) @ Matrix.Rotation(side * 0.72, 4, "Y")
        wood.box("roof-dark", (0.42, 0.34, 0.055), slab, 0.018)
    wood.part("flowers")
    posy(wood, Vector((-0.08, 0.42, 0.12)))
    wood.finish(folder)

    cairn = kit.Building("grave_03", seed=117)
    mound(cairn)
    high = -0.04
    for i, (wide, tall) in enumerate(((0.56, 0.20), (0.44, 0.19), (0.35, 0.16), (0.24, 0.15), (0.15, 0.12))):
        pebble = kit.blob(1.0, 1.0, 0.10, 2, i * 2.0)
        for vert in pebble.verts:
            vert.co = Vector((vert.co.x * wide / 2, vert.co.y * wide * 0.42, (vert.co.z + 1.0) * tall / 2))
        at = put(cairn.random.uniform(-0.025, 0.025), 0.78, high, i * 37)
        cairn.add(pebble, ("stone-dark", "stone", "stone-light", "stone", "stone-light")[i], at, lods=(0, 1, 2))
        high += tall * 0.88
    cairn.part("flowers")
    posy(cairn, Vector((0.02, 0.40, 0.12)))
    cairn.finish(folder)


def monument(folder: str) -> None:
    """The monument to mistakes: a stone that leaned and had to be propped up (decision 0054)."""
    stone = kit.Building("monument", seed=127)
    draw = stone.random
    for i in range(13):
        angle = 360 * i / 13
        at = Matrix.Rotation(math.radians(angle), 4, "Z") @ put(0, -1.12, -0.06, draw.uniform(-8, 8))
        size = (draw.uniform(0.44, 0.52), draw.uniform(0.34, 0.46), 0.16)
        stone.box(draw.choice(["stone", "stone-light", "stone-dark"]), size, at, 0.05)
    bed = kit.turned([(0.95, -0.03), (0.90, 0.05)], 16)
    stone.add(bed, "grass", lods=(0, 1, 2))
    lean = put(0.10, 0.05, 0.0) @ Matrix.Rotation(0.20, 4, "Y")
    slab = [(-0.50, -0.05), (0.50, -0.05), (0.46, 1.30), (0.34, 1.92), (0.05, 2.12), (-0.26, 1.98), (-0.47, 1.40)]
    stone.add(kit.extruded(slab, 0.36, 0.07, 0.4), "stone", lean.copy(), lods=(0, 1, 2))
    for i, wide in enumerate((0.55, 0.62, 0.48, 0.58, 0.30)):
        line = lean @ Matrix.Translation((-0.31 + wide / 2, -0.185, 1.50 - i * 0.19))
        stone.box("stone-deep", (wide, 0.02, 0.04), line, 0.0, lods=(0, 1))
    stone.beam("timber", (1.12, -0.05, 0.0), (0.66, 0.04, 1.42), 0.15, 0.04)
    stone.beam("timber", (0.98, 0.42, 0.0), (0.66, 0.14, 1.30), 0.12, 0.03)
    stone.block("timber-dark", (0.16, 0.42, 0.10), (0.66, 0.06, 1.36), (0, 12, 0), 0.025)
    for z in (0.72, 0.80):
        ring = [(0.10, z), (0.115, z + 0.03), (0.10, z + 0.06)]
        stone.add(kit.turned(ring, 8), "path-dark", put(0.90, -0.01, 0), lods=(0,))
    for i in range(6):
        moss = put(-0.36 + 0.10 * i, 0.02 * i, 0.06 + 0.03 * i)
        stone.add(kit.blob(0.12, 0.5, 0.25, 1, i), "green", moss, lods=(0, 1))
    for x, tall in ((-0.45, 0.17), (-0.30, 0.11), (-0.58, 0.09)):
        stone.add(kit.turned([(0.042, 0.04), (0.040, 0.05 + tall)], 7), "wall_lit", put(x, -0.62, 0), lods=(0, 1))
        flame = kit.turned([(0.006, 0.0), (0.020, 0.025), (0.003, 0.075)], 5)
        stone.add(flame, "lamplight", put(x, -0.62, 0.055 + tall), lods=(0, 1))
    stone.spot("light", (-0.44, -0.72, 0.35))
    stone.part("flowers")
    posy(stone, Vector((0.32, -0.60, 0.04)))
    stone.spot("seat", (0.0, -1.70, 0.0), 180)
    stone.finish(folder, budget=(12000, 3000, 900))


def open_fire(folder: str) -> None:
    """A ring of stones with a fire in it: burning, glowing or cold. fire.gd adds what moves."""
    place = kit.Building("open_fire", seed=503, part="stones")
    draw = place.random
    place.add(kit.turned([(0.56, -0.03), (0.50, 0.015), (0.30, 0.035)], 14), "stone-deep", tone=0.35, lods=(0, 1, 2))
    for i in range(11):
        angle = 360 * (i + draw.uniform(-0.14, 0.14)) / 11
        size = (draw.uniform(0.25, 0.31), draw.uniform(0.18, 0.23), draw.uniform(0.15, 0.23))
        out = put(0, -draw.uniform(0.50, 0.55), -0.05, draw.uniform(-14, 14))
        at = Matrix.Rotation(math.radians(angle), 4, "Z") @ out
        at = at @ Matrix.Rotation(draw.uniform(-0.12, 0.12), 4, "X")
        place.box(draw.choice(["stone", "stone-light", "stone-dark"]), size, at, 0.055, lods=(0, 1, 2))
    # Two more pieces of wood, for later.
    for x, turn in ((0.86, 62), (0.98, 74)):
        log = put(x, 0.34, 0.05, turn) @ Matrix.Rotation(math.pi / 2, 4, "Y")
        place.add(kit.turned([(0.045, -0.24), (0.050, 0.0), (0.045, 0.24)], 9), "timber", log)
        place.add(kit.turned([(0.036, -0.246), (0.036, 0.246)], 9), "path", log)

    def embers(count: int, far: float, paints: tuple, high: float = 0.055) -> None:
        for i in range(count):
            angle, r = i * 2.4, far * (i / count) ** 0.5
            lump = kit.blob(draw.uniform(0.035, 0.060), 0.7, 0.25, 1, i)
            at = put(r * math.cos(angle), r * math.sin(angle), high)
            place.add(lump, paints[i % len(paints)], at, lods=(0, 1))

    def stick(a: tuple, b: tuple, thick: float, burnt: float) -> None:
        a, b = Vector(a), Vector(b)
        mid = a.lerp(b, 1 - burnt)
        place.add(kit.tube([a, a.lerp(mid, 0.5), mid], [thick, thick * 1.05, thick], 7), "timber", lods=(0, 1, 2))
        place.add(kit.tube([mid, mid.lerp(b, 0.6), b], [thick * 1.02, thick * 0.9, thick * 0.5], 7), "stone-deep")

    place.part("burning")
    embers(10, 0.33, ("stone-deep", "stone-dark"))
    for i in range(6):
        angle = math.tau * i / 6 + draw.uniform(-0.2, 0.2)
        foot = (0.36 * math.cos(angle), 0.36 * math.sin(angle), 0.045)
        top = (-0.05 * math.cos(angle + 0.5), -0.05 * math.sin(angle + 0.5), draw.uniform(0.27, 0.34))
        stick(foot, top, draw.uniform(0.036, 0.044), 0.55)
    place.part("glowing")
    embers(16, 0.34, ("stone-deep", "stone-dark"))
    for angle, reach in ((0.3, 0.05), (2.2, -0.02), (3.9, 0.10), (5.2, 0.02)):
        foot = (0.37 * math.cos(angle), 0.37 * math.sin(angle), 0.055)
        stick(foot, (reach * math.cos(angle), reach * math.sin(angle), 0.10), 0.036, 0.6)
    place.part("cold")
    ash = kit.blob(0.30, 0.22, 0.12, 2, 4)
    place.add(ash, "stone-light", put(0, 0, 0.03), tone=0.8, lods=(0, 1, 2))
    embers(9, 0.30, ("stone-deep", "stone-dark"), 0.075)
    for angle, reach in ((0.7, 0.10), (2.9, 0.02), (4.6, 0.12)):
        foot = (0.36 * math.cos(angle), 0.36 * math.sin(angle), 0.06)
        stick(foot, (reach * math.cos(angle), reach * math.sin(angle), 0.105), 0.032, 0.7)
    for turn in (0, 90, 180, 270):
        side = Matrix.Rotation(math.radians(turn), 4, "Z") @ Vector((0.0, -0.95, 0.0))
        place.spot("work", side, turn + 180)
    place.spot("light", (0.0, 0.0, 0.55))
    place.spot("smoke", (0.0, 0.0, 0.62))
    budget = dict.fromkeys(("burning", "glowing", "cold"), (1500, 450, 130))
    place.finish(folder, budget={"stones": (3500, 900, 260), **budget}, drop=(0.02, 0.06))


if __name__ == "__main__":
    into = kit.start()
    chosen = sys.argv[sys.argv.index("--") + 2 :]
    for make in (well, graves, monument, open_fire):
        if not chosen or make.__name__ in chosen:
            make(into)

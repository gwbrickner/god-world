"""Places in the village that nobody lives in. The well is its heart.

blender --background --factory-startup --python models/places.py -- <folder> [names]
"""

import math
import sys
from pathlib import Path

import bmesh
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


def rim_stone(place: kit.Building, paint: str, size, at: Matrix, is_grooved: bool) -> None:
    """A flat stone with cuts across it, so that dips and a groove can be worn into it."""
    tone = place.random.random()
    half = size[0] / 2
    fine = [half * x for x in (-0.6, -0.3, 0.0, 0.3, 0.6)]
    if is_grooved:
        fine = [half * -0.6, -0.045, -0.024, 0.0, 0.024, 0.045, half * 0.6]
    for bevel, cuts, levels in ((0.05, fine, (0,)), (0.0, [0.0], (1, 2))):
        stone = kit.rounded(size, bevel, 1.0)
        for x in cuts:
            shape = stone.verts[:] + stone.edges[:] + stone.faces[:]
            bmesh.ops.bisect_plane(stone, geom=shape, plane_co=(x, 0, 0), plane_no=(1, 0, 0))
        place.add(stone, paint, at.copy(), tone=tone, within=levels)


def well_marks(folder: str) -> None:
    """What is carved into the well, 7 cm high: a sprout for a birth and two rings for a wedding.
    Their front is +y in here, so that they lie flat, and they're as deep as a chisel goes."""
    signs = kit.Building("well_marks", seed=71, part="birth")

    def line(points: list, thick: float = 0.0052) -> None:
        way = [Vector((x, 0.0, y)) for x, y in points]
        # Almost flat: a cut has no thickness, only a dark bottom.
        flat = Matrix.Diagonal((1.0, 0.22, 1.0, 1.0))
        signs.add(kit.tube(way, [thick] * len(way), 4), "stone-dark", flat, tone=0.0, lods=(0, 1, 2))

    line([(0.0, -0.034), (0.002, -0.012), (-0.001, 0.010)])
    for side in (-1, 1):
        leaf = [(0.0, 0.002), (0.012, 0.022), (0.027, 0.031), (0.027, 0.014), (0.0, 0.002)]
        line([(side * x, y) for x, y in leaf])
    line([(-0.012, -0.034), (0.012, -0.034)])
    signs.part("wedding")
    for x, y in ((-0.012, -0.004), (0.012, 0.004)):
        ring = [(x + 0.021 * math.cos(a), y + 0.021 * math.sin(a)) for a in (math.tau * i / 10 for i in range(11))]
        line(ring)
    signs.finish(folder, budget={"birth": (200, 120, 90), "wedding": (200, 120, 90)}, drop=(0.0, 0.0))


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
    # The wall: three rows of rough stones and a flatter one on top. That one is a part of its
    # own, because the years wear it down (worn_well.gd).
    faces = []
    for row in range(4):
        count, top = 12, row == 3
        for i in range(count):
            angle = 360 * (i + 0.5 * (row % 2) + draw.uniform(-0.08, 0.08)) / count
            wide = math.tau * 0.80 / count * (1.03 if top else draw.uniform(0.94, 1.03))
            size = (wide, 0.36 if top else draw.uniform(0.27, 0.32), 0.13 if top else 0.235)
            at = Matrix.Rotation(math.radians(angle), 4, "Z")
            at = at @ put(0, -0.79 - draw.uniform(-0.02, 0.03), row * 0.215 - 0.02, draw.uniform(-3, 3))
            paint = "stone-light" if top else draw.choice(["stone", "stone", "stone-light", "stone-dark"])
            if top:
                place.part("rim")
                rim_stone(place, paint, size, at, is_grooved=i == 0)
                place.part("body")
                if i == 0:
                    place.spot("groove", at @ Vector((0, 0, size[2])), angle)
                continue
            place.box(paint, size, at, 0.05)
            turn = math.degrees(at.to_euler().z)
            faces.append((-row, angle, at @ Vector((0, -size[1] / 2, size[2] / 2)), turn))
    # Where a sign can be carved: stone after stone, the row that one sees best first.
    for _, _, at, turn in sorted(faces, key=lambda face: (face[0], face[1])):
        place.spot("mark", at, turn)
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


def mound(place: kit.Building, paint: str = "grass") -> None:
    """The bed of a grave, edged with small stones."""
    draw = place.random
    bed = kit.blob(1.0, 0.16, 0.06, 2, 2.0)
    for vert in bed.verts:
        vert.co.x *= 0.40
        vert.co.y = vert.co.y * 0.80 - 0.10
    place.add(bed, paint, lods=(0, 1, 2))
    for i in range(16):
        angle = math.tau * (i + draw.uniform(-0.2, 0.2)) / 16
        at = put(0.47 * math.cos(angle), 0.88 * math.sin(angle) - 0.10, -0.02, math.degrees(angle))
        size = (0.13, draw.uniform(0.17, 0.25), draw.uniform(0.09, 0.14))
        place.box(draw.choice(["stone", "stone-light", "stone-dark"]), size, at, 0.035)


def fresh_grave(folder: str) -> None:
    """The grave while the funeral goes on: fresh earth and a spade, with no stone yet. The stones
    round it are the ones that `grave` has, so only the grass and the stone come afterwards."""
    place = kit.Building("fresh_grave", seed=111)
    mound(place, "timber-dark")
    draw = place.random
    for i in range(26):
        angle, far = draw.uniform(0, math.tau), math.sqrt(draw.random())
        x, y = 0.33 * far * math.cos(angle), 0.70 * far * math.sin(angle) - 0.10
        at = put(x, y, 0.155 * math.sqrt(1.0 - 0.8 * far * far), draw.uniform(0, 360))
        clod = kit.blob(draw.uniform(0.035, 0.075), 0.65, 0.22, 1, i)
        place.add(clod, draw.choice(["timber-dark", "timber", "timber-dark"]), at, lods=(0, 1) if i < 9 else (0,))
    # What was left over lies beside it, and the spade stands in it.
    heap = put(1.12, 0.12, -0.02, 20)
    for i, (x, y, size) in enumerate(((0, 0, 0.24), (0.17, 0.10, 0.16), (-0.13, 0.13, 0.15), (0.05, -0.17, 0.13))):
        place.add(kit.blob(size, 0.62, 0.14, 2, i * 3.0), "timber-dark", heap @ put(x, y, 0.02), lods=(0, 1, 2))
    spade = heap @ put(0.02, 0.02, 0.05, 30) @ Matrix.Rotation(0.20, 4, "X")
    place.box("stone-dark", (0.17, 0.03, 0.22), spade, 0.012, lods=(0, 1))
    place.add(
        kit.tube([spade @ Vector((0, 0, 0.18)), spade @ Vector((0, 0, 0.84))], [0.02, 0.017], 6),
        "timber-light",
        lods=(0, 1, 2),
    )
    grip = [spade @ Vector((-0.075, 0, 0.85)), spade @ Vector((0.075, 0, 0.85))]
    place.add(kit.tube(grip, [0.019, 0.019], 6), "timber-light", lods=(0, 1))
    place.finish(folder)


def posy(place: kit.Building, at: Vector, count: int = 9) -> None:
    """Flowers that somebody brought. A part of its own, so they can come and go."""
    draw = place.random
    for i in range(count):
        off = Vector((draw.gauss(0, 0.10), draw.gauss(0, 0.07), 0))
        tip = at + off * 1.5 + Vector((0, 0, draw.uniform(0.12, 0.20)))
        place.add(kit.tube([at + off * 0.5, tip], [0.010, 0.007], 3), "green", lods=(0,))
        paint = ("snow", "clothes_warm", "hair_1")[i % 3]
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


def campfire(folder: str) -> None:
    """The middle of a village that has no well yet: a big fire with a pot over it, seats all
    round, and the ship's bell to call everybody. Burning, glowing or cold, like `open_fire`."""
    place = kit.Building("campfire", seed=521, part="stones")
    draw = place.random
    place.add(kit.turned([(0.98, -0.03), (0.86, 0.018), (0.45, 0.040)], 18), "stone-deep", tone=0.35, lods=(0, 1, 2))
    for i in range(15):
        angle = 360 * (i + draw.uniform(-0.14, 0.14)) / 15
        size = (draw.uniform(0.31, 0.37), draw.uniform(0.23, 0.30), draw.uniform(0.19, 0.29))
        at = Matrix.Rotation(math.radians(angle), 4, "Z")
        at = at @ put(0, -draw.uniform(0.86, 0.92), -0.05, draw.uniform(-14, 14))
        at = at @ Matrix.Rotation(draw.uniform(-0.12, 0.12), 4, "X")
        place.box(draw.choice(["stone", "stone-light", "stone-dark"]), size, at, 0.065, lods=(0, 1, 2))

    # Three poles with a pot between them.
    top = Vector((0.0, 0.02, 2.02))
    for i in range(3):
        angle = math.radians(30 + 120 * i)
        foot = Vector((1.13 * math.cos(angle), 1.13 * math.sin(angle), -0.05))
        end = top + (top - foot).normalized() * draw.uniform(0.20, 0.32)
        place.add(kit.tube([foot, foot.lerp(end, 0.5), end], [0.050, 0.045, 0.032], 7), "timber", lods=(0, 1, 2))
    for i in range(4):
        ring = kit.turned([(0.075, -0.02), (0.10, 0.0), (0.075, 0.02)], 8)
        place.add(ring, "path", put(0, 0.02, 1.96 + 0.035 * i), lods=(0, 1) if i == 1 else (0,))
    chain = [Vector((0, 0.02, 1.95)), Vector((0, 0.02, 1.42))]
    place.add(kit.tube(chain, [0.013] * 2, 5), "stone-deep", lods=(0, 1))
    pot = [(0.02, 0.0), (0.16, 0.03), (0.235, 0.12), (0.245, 0.22), (0.20, 0.31), (0.225, 0.345), (0.195, 0.345)]
    pot += [(0.18, 0.29)]
    place.add(kit.turned(pot, 14), "stone-deep", put(0, 0.02, 0.92), tone=0.2, lods=(0, 1, 2))
    place.add(kit.turned([(0.18, 0.27), (0.182, 0.285)], 12), "orange-dark", put(0, 0.02, 0.92), lods=(0, 1))
    loop = [Vector((0.215 * math.cos(a), 0.02, 1.24 + 0.19 * math.sin(a))) for a in (math.pi * i / 8 for i in range(9))]
    place.add(kit.tube(loop, [0.012] * 9, 5), "stone-deep", lods=(0, 1))

    # Seats: two logs, a bench from the ship's boards, and stones. The gaps are for those who stand.
    def around(angle: float, far: float) -> Matrix:
        return Matrix.Rotation(math.radians(angle), 4, "Z") @ Matrix.Translation((0, -far, 0))

    for angle in (48, 228):
        at = around(angle, 2.05) @ put(0, 0, 0, draw.uniform(-5, 5))
        lying = at @ Matrix.Translation((0, 0, 0.17)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
        place.add(kit.turned([(0.19, -0.66), (0.20, 0.0), (0.185, 0.66)], 11), "timber", lying, lods=(0, 1, 2))
        place.add(kit.turned([(0.155, -0.668), (0.155, 0.668)], 11), "path", lying.copy(), lods=(0, 1))
        place.box("timber-light", (1.24, 0.20, 0.03), at @ Matrix.Translation((0, 0, 0.345)), 0.012, lods=(0, 1))
        for x in (-0.38, 0.38):
            place.box("stone-dark", (0.17, 0.44, 0.13), at @ Matrix.Translation((x, 0, -0.04)), 0.045, lods=(0, 1))
    at = around(132, 2.05)
    for x in (-0.46, 0.46):
        place.box("stone", (0.27, 0.34, 0.33), at @ put(x, 0, -0.03, draw.uniform(-9, 9)), 0.06)
    for y, paint in ((-0.105, "clothes_cool"), (0.105, "timber-light")):
        plank = at @ put(draw.uniform(-0.05, 0.05), y, 0.30, draw.uniform(-1.5, 1.5))
        place.box(paint, (1.42, 0.20, 0.06), plank, 0.014, lods=(0, 1, 2))
    at = around(312, 2.05)
    for x, size in ((-0.36, (0.56, 0.44, 0.37)), (0.34, (0.60, 0.46, 0.38))):
        place.box(draw.choice(["stone", "stone-light"]), size, at @ put(x, 0, -0.03, draw.uniform(-14, 14)), 0.10)
    for angle in (48, 132, 228, 312):
        for x in (-0.34, 0.34):
            spot = around(angle, 2.05) @ Vector((x, 0.0, 0.35))
            place.spot("seat", spot, angle + 180)

    # Wood for the evening, on the right.
    at = around(90, 2.30) @ put(0, 0, 0, 8)
    for row, count in enumerate((4, 3, 2)):
        for i in range(count):
            x = (i - (count - 1) / 2) * 0.155
            log = at @ Matrix.Translation((x, draw.uniform(-0.04, 0.04), 0.07 + 0.13 * row))
            log = log @ Matrix.Rotation(math.pi / 2, 4, "X")
            place.add(kit.turned([(0.072, -0.30), (0.076, 0.0), (0.070, 0.30)], 8), "timber", log)
            place.add(kit.turned([(0.056, -0.306), (0.056, 0.306)], 8), "path", log.copy(), lods=(0, 1))

    # The ship's bell on a post, with a strip of her sail.
    foot, head = Vector((0.04, 2.38, -0.1)), Vector((0.0, 2.34, 2.10))
    place.add(kit.tube([foot, foot.lerp(head, 0.5), head], [0.085, 0.078, 0.066], 8), "timber-light", lods=(0, 1, 2))
    place.beam("timber", (-0.10, 2.34, 1.92), (0.62, 2.34, 1.96), 0.08, 0.02)
    place.beam("timber", (0.03, 2.34, 1.60), (0.36, 2.34, 1.93), 0.06, 0.015, lods=(0, 1))
    bell = [(0.030, 0.30), (0.085, 0.27), (0.105, 0.16), (0.125, 0.06), (0.165, 0.0), (0.145, 0.0), (0.10, 0.08)]
    place.add(kit.turned(bell[::-1], 14), "roof-light", put(0.50, 2.34, 1.57), tone=0.85, lods=(0, 1, 2))
    place.add(
        kit.tube([Vector((0.50, 2.34, 1.94)), Vector((0.50, 2.34, 1.85))], [0.018] * 2, 5), "stone-deep", lods=(0,)
    )
    place.add(kit.tube([Vector((0.50, 2.34, 1.66)), Vector((0.50, 2.33, 1.22))], [0.012] * 2, 5), "path", lods=(0, 1))
    place.add(kit.blob(0.035, 1.0, 0.0, 1, 1), "path-dark", put(0.50, 2.33, 1.22), lods=(0,))
    for i, paint in enumerate(("clothes_warm", "wall_lit", "clothes_warm")):
        strip = put(-0.17 - 0.012 * i, 2.34, 1.80 - 0.21 * (i + 1), 0)
        place.box(paint, (0.17 - 0.03 * i, 0.018, 0.215), strip, 0.006, lods=(0, 1))

    def embers(count: int, far: float, high: float) -> None:
        for i in range(count):
            angle, r = i * 2.4, far * (i / count) ** 0.5
            lump = kit.blob(draw.uniform(0.05, 0.085), 0.7, 0.25, 1, i)
            at = put(r * math.cos(angle), r * math.sin(angle), high)
            place.add(lump, ("stone-deep", "stone-dark")[i % 2], at, lods=(0, 1))

    def stick(angle: float, out: float, inner: float, top: float, thick: float, burnt: float) -> None:
        a = Vector((out * math.cos(angle), out * math.sin(angle), 0.07))
        b = Vector((inner * math.cos(angle + 0.4), inner * math.sin(angle + 0.4), top))
        mid = a.lerp(b, 1 - burnt)
        place.add(kit.tube([a, a.lerp(mid, 0.5), mid], [thick, thick * 1.05, thick], 7), "timber", lods=(0, 1, 2))
        place.add(kit.tube([mid, mid.lerp(b, 0.6), b], [thick * 1.02, thick * 0.9, thick * 0.5], 7), "stone-deep")

    place.part("burning")
    embers(14, 0.55, 0.07)
    for i in range(8):
        stick(math.tau * i / 8 + draw.uniform(-0.2, 0.2), 0.66, -0.07, draw.uniform(0.40, 0.52), 0.060, 0.5)
    place.part("glowing")
    embers(22, 0.58, 0.07)
    for angle, inner in ((0.3, 0.08), (1.6, 0.14), (2.7, -0.04), (3.9, 0.16), (5.2, 0.04)):
        stick(angle, 0.68, inner, 0.13, 0.054, 0.6)
    place.part("cold")
    place.add(kit.blob(0.52, 0.20, 0.12, 2, 4), "stone-light", put(0, 0, 0.03), tone=0.8, lods=(0, 1, 2))
    embers(13, 0.52, 0.10)
    for angle, inner in ((0.7, 0.16), (2.9, 0.03), (4.6, 0.20)):
        stick(angle, 0.66, inner, 0.13, 0.050, 0.7)
    for turn in (0, 90, 180, 270):
        place.spot("work", Matrix.Rotation(math.radians(turn), 4, "Z") @ Vector((0.0, -1.50, 0.0)), turn + 180)
    place.spot("light", (0.0, 0.0, 0.85))
    place.spot("smoke", (0.0, 0.0, 1.0))
    budget = dict.fromkeys(("burning", "glowing", "cold"), (1900, 550, 150))
    place.finish(folder, budget={"stones": (9500, 2400, 720), **budget}, drop=(0.012, 0.045))


def waterhole(folder: str) -> None:
    """The first water, dug by hand: a hole with a bank of earth, and then a rim of stones to
    kneel on. A real well needs masons. The game has no holes in the ground, so the bank is
    what makes it deep."""
    place = kit.Building("waterhole", seed=541, part="shaft")
    draw = place.random
    waves = [draw.uniform(0, math.tau) for _ in range(3)]

    def rough(part, wide: float = 0.05):
        # Dug with a spade, so it isn't round.
        for vert in part.verts:
            angle = math.atan2(vert.co.y, vert.co.x)
            out = 1 + wide * (math.sin(2 * angle + waves[0]) + 0.6 * math.sin(3 * angle + waves[1]))
            vert.co.x, vert.co.y = vert.co.x * out, vert.co.y * out
            if vert.co.z > 0.14:
                vert.co.z += 0.035 * math.sin(4 * angle + waves[2])
        return part

    # From the grass up over the bank and down to the water.
    bank = [(1.36, -0.06), (1.22, 0.06), (1.03, 0.20), (0.88, 0.235), (0.76, 0.19)]
    place.add(rough(kit.turned(bank + [(0.70, 0.02)], 22)), "path-dark", tone=0.35, closed=False, lods=(0, 1, 2))
    wall = [(0.80, -0.03), (0.80, 0.186), (0.765, 0.192), (0.70, 0.01)]
    place.add(rough(kit.turned(wall, 22)), "dark_wood", tone=0.4, lods=(0, 1, 2))
    place.add(rough(kit.turned([(0.735, 0.0), (0.735, 0.115)], 22)), "clothes_cool-dark", tone=0.3, lods=(0, 1, 2))
    for x, y, turn, long in ((-0.20, 0.22, 12, 0.34), (0.16, -0.10, 6, 0.42), (-0.05, -0.34, 16, 0.24)):
        place.box("clothes_cool-light", (long, 0.030, 0.004), put(x, y, 0.114, turn), 0.0, lods=(0,))
    # The earth that came out of it, and what already grows on it.
    for x, y, size, i in ((0.98, 0.72, 0.36, 1), (1.18, 0.44, 0.25, 2), (0.66, 1.02, 0.24, 3)):
        place.add(kit.blob(size, 0.62, 0.16, 2, i), "path-dark", put(x, y, 0.08), lods=(0, 1, 2))
    for i in range(12):
        clod = kit.blob(draw.uniform(0.04, 0.075), 0.75, 0.25, 1, i)
        angle, far = draw.uniform(0, math.tau), draw.uniform(1.12, 1.45)
        place.add(
            clod, draw.choice(["path-dark", "path"]), put(far * math.cos(angle), far * math.sin(angle), 0.03), lods=(0,)
        )
    for _ in range(9):
        angle, far = draw.uniform(0.2, 1.5), draw.uniform(1.0, 1.4)
        root = Vector((far * math.cos(angle), far * math.sin(angle), 0.16))
        for _ in range(3):
            tip = root + Vector((draw.uniform(-0.09, 0.09), draw.uniform(-0.09, 0.09), draw.uniform(0.14, 0.24)))
            place.add(kit.tube([root, root.lerp(tip, 0.6), tip], [0.016, 0.012, 0.002], 3), "green", lods=(0,))

    place.part("rim")
    count = 13
    for i in range(count):
        angle = 360 * (i + draw.uniform(-0.14, 0.14)) / count
        size = (draw.uniform(0.35, 0.42), draw.uniform(0.27, 0.35), draw.uniform(0.12, 0.17))
        at = Matrix.Rotation(math.radians(angle), 4, "Z")
        at = at @ put(0, -0.90 - draw.uniform(-0.03, 0.05), 0.175, draw.uniform(-9, 9))
        at = at @ Matrix.Rotation(draw.uniform(-0.10, 0.04), 4, "X")
        place.box(draw.choice(["stone", "stone-light", "stone", "stone-dark"]), size, at, 0.05, lods=(0, 1, 2))
    # A broad flat stone in front, for the knees, and steps up to it.
    place.box("stone-light", (0.82, 0.44, 0.17), put(0.0, -1.24, -0.03, 3), 0.04)
    place.box("stone", (0.50, 0.22, 0.10), put(0.10, -1.49, -0.05, -5), 0.035)
    # A bucket on a rope, tied to a forked branch.
    post = [Vector((-1.10, 0.10, -0.1)), Vector((-1.05, 0.08, 0.55)), Vector((-0.92, 0.04, 0.98))]
    place.add(kit.tube(post, [0.058, 0.052, 0.040], 7), "timber", lods=(0, 1, 2))
    fork = [Vector((-1.05, 0.08, 0.55)), Vector((-1.18, 0.12, 0.80)), Vector((-1.20, 0.14, 1.02))]
    place.add(kit.tube(fork, [0.042, 0.036, 0.022], 6), "timber", lods=(0, 1))
    for i in range(3):
        ring = kit.turned([(0.05, -0.014), (0.068, 0.0), (0.05, 0.014)], 8)
        place.add(ring, "path", put(-1.055, 0.08, 0.44 + 0.03 * i), lods=(0,))
    rope = [Vector((-1.04, 0.03, 0.46)), Vector((-0.98, -0.30, 0.30)), Vector((-0.80, -0.62, 0.345))]
    rope += [Vector((-0.66, -0.78, 0.47)), Vector((-0.55, -0.83, 0.70))]
    place.add(kit.tube(rope, [0.014] * 5, 5), "path-dark", lods=(0, 1))
    bucket(place, put(-0.55, -0.83, 0.325, 30))
    # Somebody has already planted reeds beside it.
    for i in range(7):
        root = Vector((-0.86 + 0.07 * i, 1.12 + 0.05 * math.sin(i * 2.1), 0.05))
        tip = root + Vector((draw.uniform(-0.10, 0.10), draw.uniform(-0.05, 0.12), draw.uniform(0.40, 0.62)))
        place.add(kit.tube([root, root.lerp(tip, 0.6), tip], [0.018, 0.014, 0.003], 4), "green", lods=(0, 1))
    place.spot("work", (0.0, -1.42, 0.10), 180)
    place.spot("work", (1.42, -0.40, 0.0), 106)
    place.finish(folder, budget={"shaft": (3000, 900, 300), "rim": (4500, 1300, 420)}, drop=(0.015, 0.05))


if __name__ == "__main__":
    into = kit.start()
    chosen = sys.argv[sys.argv.index("--") + 2 :]
    for make in (well, well_marks, graves, fresh_grave, monument, open_fire, campfire, waterhole):
        if not chosen or make.__name__ in chosen:
            make(into)

"""Small things that people make, carry and leave lying about.

blender --background --factory-startup --python models/items.py -- <folder> [names]
"""

import math
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit


def put(x: float, y: float, z: float, turn: float = 0.0) -> Matrix:
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(turn), 4, "Z")


def lantern(folder: str) -> None:
    """A lantern with a ring to carry it by. It stands on the ground just as well."""
    thing = kit.Building("lantern", seed=211)
    thing.block("stone-deep", (0.24, 0.24, 0.045), (0, 0, 0), (0, 0, 0), 0.015)
    thing.block("lamplight", (0.165, 0.165, 0.24), (0, 0, 0.045), (0, 0, 0), 0.03)
    for x in (-0.09, 0.09):
        for y in (-0.09, 0.09):
            thing.beam("stone-deep", (x, y, 0.03), (x, y, 0.30), 0.026, 0.006, lods=(0, 1))
    thing.block("stone-deep", (0.26, 0.26, 0.10), (0, 0, 0.285), (0, 0, 0), 0.02, 0.45)
    ring = [Vector((0.065 * math.sin(a * 0.7), 0, 0.445 - 0.065 * math.cos(a * 0.7))) for a in range(10)]
    thing.add(kit.tube(ring, [0.011] * 10, 5), "stone-deep", lods=(0,))
    thing.spot("light", (0, 0, 0.42))
    thing.finish(folder, budget=(600, 250, 120))


def carried_and_stack(name: str, seed: int, carried, stack) -> kit.Building:
    """One file for what one villager carries, held at the bottom, and for a stack of it."""
    thing = kit.Building(name, seed=seed, part="carried")
    carried(thing)
    thing.part("stack")
    stack(thing)
    return thing


def finished(thing: kit.Building, folder: str) -> None:
    thing.finish(folder, budget={"carried": (1500, 450, 120), "stack": (3400, 950, 300)}, drop=(0.03, 0.08))


def log(thing: kit.Building, at: Matrix, radius: float, long: float) -> None:
    """A log along x, with pale ends."""
    lies = at @ Matrix.Rotation(math.pi / 2, 4, "Y")
    side = [(radius, -long / 2), (radius * 1.04, 0.0), (radius * 0.98, long / 2)]
    thing.add(kit.turned(side, 9), "timber", lies.copy(), lods=(0, 1, 2))
    ends = [(radius * 0.78, -long / 2 - 0.006), (radius * 0.78, long / 2 + 0.006)]
    thing.add(kit.turned(ends, 9), "path", lies, lods=(0, 1))


def rope_round(thing: kit.Building, at: Matrix, wide: float, high: float, thick: float = 0.012) -> None:
    """A rope tied round something that lies along x."""
    ring = [at @ Vector((0, wide * math.cos(math.tau * i / 12), high * math.sin(math.tau * i / 12))) for i in range(13)]
    thing.add(kit.tube(ring, [thick] * 13, 5), "path", lods=(0, 1))


def wood(folder: str) -> None:
    def few(it) -> None:
        for y, z in ((-0.055, 0.05), (0.055, 0.05), (0.0, 0.135)):
            log(it, put(it.random.uniform(-0.01, 0.01), y, z), 0.050, 0.44)
        for x in (-0.11, 0.12):
            rope_round(it, put(x, 0, 0.082), 0.112, 0.108)

    def many(it) -> None:
        for row, count in enumerate((5, 4, 3, 2)):
            for i in range(count):
                y = (i - (count - 1) / 2) * 0.172
                log(
                    it,
                    put(it.random.uniform(-0.05, 0.05), y, 0.085 + row * 0.148),
                    it.random.uniform(0.078, 0.088),
                    0.95,
                )
        for x in (-0.34, 0.34):
            for side in (-1, 1):
                stake = [Vector((x, side * 0.47, -0.05)), Vector((x, side * 0.44, 0.42))]
                it.add(kit.tube(stake, [0.030, 0.024], 6), "timber-light", lods=(0, 1))

    finished(carried_and_stack("wood", 431, few, many), folder)


def stone(folder: str) -> None:
    def few(it) -> None:
        it.block("stone", (0.28, 0.20, 0.17), (0, 0, 0), (2, 0, 3), 0.032)

    def many(it) -> None:
        for row, spots in enumerate(
            (((-0.32, 0.0), (0.02, 0.05), (0.36, -0.02)), ((-0.17, 0.02), (0.20, 0.0)), ((0.0, 0.03),))
        ):
            for x, y in spots:
                size = (it.random.uniform(0.30, 0.35), it.random.uniform(0.34, 0.42), 0.215)
                paint = it.random.choice(["stone", "stone-light", "stone-dark"])
                it.block(paint, size, (x, y, row * 0.21), (0, 0, it.random.uniform(-9, 9)), 0.036)
        for _ in range(9):
            x, y = it.random.uniform(-0.6, 0.6), it.random.choice([-1, 1]) * it.random.uniform(0.26, 0.38)
            it.add(kit.blob(it.random.uniform(0.03, 0.055), 0.6, 0.3, 1, x), "stone-light", put(x, y, 0.02), lods=(0,))

    finished(carried_and_stack("stone", 433, few, many), folder)


def clay(folder: str) -> None:
    def few(it) -> None:
        # On a board, because it sticks to everything.
        it.block("timber-light", (0.36, 0.24, 0.025), (0, 0, 0), (0, 0, 0), 0.008)
        for x, y, z, size in ((-0.08, 0.0, 0.07, 0.085), (0.08, 0.02, 0.065, 0.078), (0.0, 0.0, 0.145, 0.070)):
            it.add(kit.blob(size, 0.78, 0.14, 2, x * 9), "skin_4-light" if z > 0.1 else "skin_4", put(x, y, z))

    def many(it) -> None:
        for i in range(24):
            high = i / 24
            far, angle = 0.46 * (1 - high) ** 0.7, i * 2.4
            size = it.random.uniform(0.13, 0.18)
            at = put(far * math.cos(angle) * 1.15, far * math.sin(angle), 0.05 + high * 0.36)
            it.add(kit.blob(size, 0.72, 0.14, 2, i), it.random.choice(["skin_4", "skin_4-light", "skin_4"]), at)
        # A wet cloth keeps it soft.
        cloth = kit.blob(0.27, 0.42, 0.10, 2, 2)
        it.add(cloth, "clothes_cool-light", put(0.02, 0.0, 0.42, 20))

    finished(carried_and_stack("clay", 439, few, many), folder)


def sheaf(thing: kit.Building, at: Matrix, long: float, wide: float, count: int) -> None:
    """Reeds or straw tied in the middle, along z."""
    for i in range(count):
        angle, far = i * 2.4, wide * math.sqrt((i + 0.5) / count)
        x, y = far * math.cos(angle), far * math.sin(angle)
        line = [
            at @ Vector((x * 1.25, y * 1.25, 0)),
            at @ Vector((x * 0.72, y * 0.72, long * 0.45)),
            at @ Vector((x * 1.9, y * 1.9, long * thing.random.uniform(0.9, 1.04))),
        ]
        paint = ("path", "near_hills", "green-light", "path-light")[i % 4]
        thing.add(kit.tube(line, [0.020, 0.021, 0.008], 5), paint, lods=(0, 1) if i % 3 else (0, 1, 2))
    tie = [(wide * 0.84, -0.02), (wide * 0.95, 0.0), (wide * 0.84, 0.02)]
    thing.add(kit.turned(tie, 10), "timber-dark", at @ Matrix.Translation((0, 0, long * 0.45)), lods=(0, 1, 2))


def fibre(folder: str) -> None:
    def few(it) -> None:
        lies = Matrix.Translation((-0.27, 0, 0.095)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
        sheaf(it, lies, 0.54, 0.075, 15)

    def many(it) -> None:
        # Sheaves that lean on each other to dry.
        for i in range(6):
            angle = math.tau * i / 6
            foot = Matrix.Translation((0.34 * math.cos(angle), 0.34 * math.sin(angle), 0.0))
            lean = Matrix.Rotation(angle, 4, "Z") @ Matrix.Rotation(-0.36, 4, "Y")
            sheaf(it, foot @ lean, 0.86, 0.105, 13)

    finished(carried_and_stack("fibre", 443, few, many), folder)


def lump(thing: kit.Building, at: Matrix, size: float, seed: float) -> None:
    """A dark stone with rusty ore in it."""
    thing.add(kit.blob(size, 0.8, 0.24, 2, seed), "stone-dark", at.copy())
    for k in range(3):
        angle = seed * 2.1 + k * 2.2
        spot = Matrix.Translation(
            (size * 0.72 * math.cos(angle), size * 0.72 * math.sin(angle), size * (0.28 + 0.12 * k))
        )
        turn = Matrix.Rotation(angle, 4, Vector((1, 0.4, 0.7)).normalized())
        edge = size * thing.random.uniform(0.42, 0.62)
        thing.box(
            ("clay", "orange", "lamplight-dark")[k], (edge, edge, edge * 0.8), at @ spot @ turn, 0.012, lods=(0, 1)
        )


def tub(thing: kit.Building, radius: float, high: float) -> None:
    side = [(radius * 0.78, 0.0), (radius * 0.98, high), (radius * 0.86, high), (radius * 0.70, 0.03)]
    thing.add(kit.turned(side, 14), "timber-light", lods=(0, 1, 2))
    for z in (0.25, 0.80):
        r = radius * (0.80 + 0.19 * z)
        hoop = [(r - 0.004, z * high - 0.013), (r + 0.010, z * high), (r - 0.004, z * high + 0.013)]
        thing.add(kit.turned(hoop, 14), "stone-deep", lods=(0, 1))


def ore(folder: str) -> None:
    def few(it) -> None:
        tub(it, 0.165, 0.15)
        for x, y, z in ((-0.055, 0.03, 0.135), (0.06, 0.04, 0.140), (0.0, -0.055, 0.145), (0.0, 0.01, 0.195)):
            lump(it, put(x, y, z), 0.066, x * 40 + z * 9)

    def many(it) -> None:
        for i in range(17):
            high = i / 17
            far, angle = 0.46 * (1 - high) ** 0.75, i * 2.4
            lump(
                it,
                put(far * math.cos(angle) * 1.1, far * math.sin(angle), 0.06 + high * 0.33),
                it.random.uniform(0.12, 0.155),
                i,
            )

    finished(carried_and_stack("ore", 449, few, many), folder)


def handled(thing: kit.Building, kind: str, at: Matrix) -> None:
    """A tool that stands on the end of its handle."""
    long = {"axe": 0.62, "hammer": 0.40, "hoe": 0.95, "pick": 0.78, "spade": 0.86}[kind]
    thing.add(
        kit.tube([at @ Vector((0, 0, 0)), at @ Vector((0, 0, long))], [0.019, 0.021], 7), "path-dark", lods=(0, 1, 2)
    )
    if kind == "axe":
        blade = [(0.0, -0.045), (0.10, -0.075), (0.15, -0.09), (0.165, 0.0), (0.15, 0.09), (0.10, 0.06), (0.0, 0.045)]
        thing.add(kit.extruded(blade, 0.030, 0.006), "stone", at @ Matrix.Translation((-0.02, 0, long - 0.07)))
    elif kind == "hammer":
        thing.box("stone-dark", (0.17, 0.075, 0.075), at @ Matrix.Translation((0, 0, long - 0.05)), 0.012)
    elif kind == "hoe":
        thing.box("stone-dark", (0.045, 0.15, 0.022), at @ Matrix.Translation((0.03, 0, long - 0.03)), 0.006)
        thing.box("stone", (0.020, 0.16, 0.15), at @ Matrix.Translation((0.065, 0, long - 0.15)), 0.006)
    elif kind == "pick":
        line = [at @ Vector((x, 0, long - 0.03 - 1.1 * x * x)) for x in (-0.24, -0.12, 0.0, 0.12, 0.24)]
        thing.add(kit.tube(line, [0.006, 0.024, 0.032, 0.024, 0.006], 6), "stone-dark")
    else:
        leaf = [(-0.075, 0.0), (0.075, 0.0), (0.082, 0.14), (0.045, 0.22), (0.0, 0.24), (-0.045, 0.22), (-0.082, 0.14)]
        thing.add(kit.extruded(leaf, 0.022, 0.005), "stone", at @ Matrix.Translation((0, 0, long - 0.05)))


def tool(folder: str) -> None:
    def few(it) -> None:
        # A carpenter's box with a round handle.
        it.block("timber-light", (0.40, 0.20, 0.025), (0, 0, 0), (0, 0, 0), 0.006)
        for y in (-0.092, 0.092):
            it.block("path-dark", (0.40, 0.022, 0.105), (0, y, 0.0), (0, 0, 0), 0.006)
        for x in (-0.19, 0.19):
            it.block("timber", (0.022, 0.20, 0.23), (x, 0, 0), (0, 0, 0), 0.02, 0.8)
        it.add(kit.tube([Vector((-0.19, 0, 0.20)), Vector((0.19, 0, 0.20))], [0.016, 0.016], 7), "path", lods=(0, 1))
        lies = Matrix.Translation((-0.17, -0.035, 0.065)) @ Matrix.Rotation(math.radians(76), 4, "Y")
        handled(it, "hammer", lies)
        it.box("stone-light", (0.30, 0.012, 0.085), put(0.02, 0.045, 0.06, 3), 0.0)
        it.box("clothes_warm", (0.09, 0.03, 0.07), put(-0.13, 0.045, 0.085, 3), 0.015)

    def many(it) -> None:
        # They lean on a rail, ready for the morning.
        for x in (-0.55, 0.55):
            it.beam("timber", (x, 0.16, -0.03), (x, 0.16, 0.74), 0.075, 0.018)
        it.beam("timber-light", (-0.64, 0.16, 0.60), (0.64, 0.16, 0.62), 0.06, 0.015)
        for i, kind in enumerate(("axe", "hoe", "spade", "pick", "axe")):
            lean = Matrix.Rotation(math.radians(-17), 4, "X") @ Matrix.Rotation(
                math.radians((-3, 4, -2, 3, -4)[i]), 4, "Y"
            )
            handled(it, kind, put(-0.42 + 0.21 * i, -0.06, 0.0) @ lean)

    finished(carried_and_stack("tool", 457, few, many), folder)


def food(folder: str) -> None:
    """One basket. Show what's in it: berries, nuts, mushrooms, fish, crops or meat."""
    it = kit.Building("food", seed=461, part="basket")
    draw = it.random
    for row in range(6):
        z, r = 0.012 + row * 0.030, 0.128 + 0.011 * row
        for i in range(16):
            # Woven: each rod goes in front of one stake and behind the next.
            a, b = math.tau * i / 16, math.tau * (i + 1) / 16
            off = 0.007 if (i + row) % 2 else -0.007
            line = [
                Vector(((r + d) * math.cos(t), (r + d) * math.sin(t), z))
                for t, d in ((a, 0), ((a + b) / 2, off), (b, 0))
            ]
            it.add(kit.tube(line, [0.0145, 0.0165, 0.0145], 4), ("path", "path-dark")[(i // 2 + row) % 2], lods=(0,))
    it.add(kit.turned([(0.125, 0.0), (0.185, 0.185), (0.170, 0.185), (0.115, 0.02)], 14), "path-dark", lods=(1, 2))
    it.add(kit.turned([(0.118, 0.004), (0.172, 0.120)], 14), "dark_wood", lods=(0,))
    rim = [Vector((0.184 * math.cos(math.tau * i / 18), 0.184 * math.sin(math.tau * i / 18), 0.190)) for i in range(19)]
    it.add(kit.tube(rim, [0.017] * 19, 6), "timber-light", lods=(0, 1))
    for side in (-1, 1):
        ear = [
            Vector((side * x, y, z))
            for x, y, z in ((0.185, -0.055, 0.19), (0.215, -0.03, 0.235), (0.215, 0.03, 0.235), (0.185, 0.055, 0.19))
        ]
        it.add(kit.tube(ear, [0.013] * 4, 5), "timber", lods=(0, 1))

    def heap(count: int, size: float, make) -> None:
        for i in range(count):
            share = (i + 0.5) / count
            far, angle = 0.150 * math.sqrt(share), i * 2.39996
            make(i, Vector((far * math.cos(angle), far * math.sin(angle), 0.165 + 0.065 * (1 - share) + size * 0.3)))

    it.part("berries")
    heap(
        48,
        0.03,
        lambda i, at: it.add(
            kit.blob(0.030, 1.0, 0.0, 1),
            ("clothes_warm", "clothes_warm-light", "clothes_warm-dark")[i % 3],
            Matrix.Translation(at),
        ),
    )
    for x, y in ((0.08, -0.09), (-0.10, 0.03)):
        it.add(kit.blob(0.045, 0.25, 0.1, 1, x), "green", put(x, y, 0.235), lods=(0, 1))
    it.part("nuts")
    heap(
        40,
        0.035,
        lambda i, at: it.add(
            kit.blob(0.034, 1.12, 0.0, 1), ("path-dark", "hair_3-light", "hair_1-dark")[i % 3], Matrix.Translation(at)
        ),
    )
    it.part("mushrooms")

    def cap(i: int, at: Vector) -> None:
        turn = (
            Matrix.Translation(at)
            @ Matrix.Rotation(draw.uniform(-0.7, 0.7), 4, "X")
            @ Matrix.Rotation(draw.uniform(-0.7, 0.7), 4, "Y")
        )
        it.add(kit.turned([(0.020, -0.045), (0.016, 0.0)], 6), "wall_lit", turn.copy(), lods=(0, 1))
        shape = [(0.012, -0.006), (0.052, -0.004), (0.052, 0.010), (0.034, 0.032), (0.010, 0.040)]
        it.add(kit.turned(shape, 8), ("clay", "hair_3-light", "lamplight-dark")[i % 3], turn)

    heap(15, 0.05, cap)
    it.part("fish")
    for i in range(5):
        shape = [(-0.17, 0.0), (-0.08, -0.042), (0.06, -0.040), (0.12, -0.012), (0.185, -0.055), (0.17, 0.0)]
        shape += [(0.185, 0.055), (0.12, 0.012), (0.06, 0.040), (-0.08, 0.042)]
        lies = put(0.03 * (i - 2), 0.052 * (i - 2), 0.215 + 0.012 * (i % 2), 160 + 16 * i)
        lies = (
            lies
            @ Matrix.Rotation(math.radians(16), 4, "Y")
            @ Matrix.Rotation(math.radians(20 if i % 2 else -24), 4, "X")
        )
        it.add(
            kit.extruded(shape, 0.045, 0.014), ("clothes_cool-light", "stone-light", "clothes_cool")[i % 3], lies.copy()
        )
        for side in (-1, 1):
            it.add(
                kit.blob(0.008, 1.0, 0.0, 1),
                "eyes",
                lies @ Matrix.Translation((-0.115, side * 0.020, 0.012)),
                lods=(0,),
            )
    it.part("crops")
    for i in range(7):
        angle = i * 2.4
        foot = Vector((0.07 * math.cos(angle), 0.07 * math.sin(angle), 0.14))
        tip = foot + Vector((0.13 * math.cos(angle), 0.13 * math.sin(angle), 0.17))
        if i % 2:
            it.add(kit.tube([foot, foot.lerp(tip, 0.6), tip], [0.020, 0.034, 0.008], 7), "orange", lods=(0, 1, 2))
            for k in range(3):
                leaf = tip + Vector((0.03 * math.cos(k * 2.1), 0.03 * math.sin(k * 2.1), 0.07))
                it.add(kit.tube([foot.lerp(tip, 0.85), leaf], [0.012, 0.003], 4), "green", lods=(0, 1))
        else:
            it.add(kit.tube([foot, tip], [0.008, 0.007], 4), "path", lods=(0, 1))
            for k in range(6):
                grain = foot.lerp(tip, 0.72 + 0.09 * k) + Vector((0.012 * (-1) ** k, 0, 0))
                it.add(kit.blob(0.020, 1.5, 0.0, 1), "lamplight-dark", Matrix.Translation(grain), lods=(0, 1))
    for x, y in ((-0.06, -0.06), (0.07, -0.05), (0.0, 0.07)):
        it.add(kit.blob(0.068, 0.82, 0.06, 2, x), "green-light", put(x, y, 0.215))
    it.part("meat")
    for x, y, turn in ((-0.05, 0.0, 30), (0.065, 0.035, -50), (0.02, -0.08, 110)):
        lies = put(x, y, 0.225, turn) @ Matrix.Rotation(math.radians(74), 4, "Y")
        leg = [(0.020, -0.105), (0.058, -0.055), (0.066, 0.0), (0.040, 0.060), (0.018, 0.090)]
        it.add(kit.turned(leg, 9), "clay", lies.copy())
        it.add(kit.turned([(0.013, 0.08), (0.013, 0.165)], 6), "wall_lit", lies.copy(), lods=(0, 1))
        it.add(kit.blob(0.024, 0.8, 0.0, 1), "wall_lit", lies @ Matrix.Translation((0, 0, 0.17)), lods=(0, 1))
    inside = {name: (900, 300, 80) for name in ("berries", "nuts", "mushrooms", "fish", "crops", "meat")}
    it.finish(folder, budget={"basket": (2500, 500, 120), **inside}, drop=(0.03, 0.06))


def oil(folder: str) -> None:
    """A jug of lamp oil."""
    jug = kit.Building("oil", seed=463)
    side = [(0.055, 0.0), (0.095, 0.05), (0.105, 0.12), (0.075, 0.20), (0.036, 0.25), (0.034, 0.295), (0.050, 0.315)]
    jug.add(kit.turned(side, 14), "clay", lods=(0, 1, 2))
    jug.add(kit.turned([(0.099, 0.085), (0.108, 0.10), (0.107, 0.125), (0.098, 0.14)], 14), "lamplight", lods=(0, 1))
    jug.add(kit.turned([(0.030, 0.29), (0.034, 0.345), (0.026, 0.352)], 8), "path-dark", lods=(0, 1))
    grip = [Vector((x, 0, z)) for x, z in ((0.036, 0.27), (0.10, 0.275), (0.125, 0.22), (0.092, 0.155))]
    jug.add(kit.tube(grip, [0.013] * 4, 6), "clay", lods=(0, 1))
    jug.finish(folder, budget=(700, 300, 120))


def keepsakes(folder: str) -> None:
    """What people make for each other and keep."""
    spoon = kit.Building("spoon", seed=467)
    line = [Vector((0, 0.10, 0.012)), Vector((0, 0.02, 0.016)), Vector((0, -0.055, 0.012))]
    spoon.add(kit.tube(line, [0.011, 0.008, 0.012], 7), "path-dark", lods=(0, 1, 2))
    bowl = kit.blob(0.034, 0.55, 0.0, 2)
    for vert in bowl.verts:
        vert.co.y *= 1.35
        if vert.co.z > 0:
            vert.co.z *= -0.35
    spoon.add(bowl, "path", Matrix.Translation((0, -0.085, 0.022)))
    for x, y in ((-0.010, 0.112), (0.010, 0.112), (0.0, 0.098)):
        # A little heart at the end of the handle.
        spoon.add(kit.blob(0.013, 0.7, 0.0, 1), "clothes_warm", Matrix.Translation((x, y, 0.014)))
    spoon.finish(folder, budget=(500, 200, 80), drop=(0.0, 0.0))
    cup = kit.Building("cup", seed=479)
    side = [(0.034, 0.0), (0.046, 0.02), (0.045, 0.085), (0.038, 0.085), (0.036, 0.022)]
    cup.add(kit.turned(side, 14), "orange", lods=(0, 1, 2))
    cup.add(kit.turned([(0.0455, 0.045), (0.0485, 0.052), (0.0455, 0.059)], 14), "wall_lit", lods=(0, 1))
    grip = [Vector((x, 0, z)) for x, z in ((0.043, 0.072), (0.074, 0.066), (0.072, 0.034), (0.045, 0.026))]
    cup.add(kit.tube(grip, [0.0075] * 4, 6), "orange", lods=(0, 1))
    cup.finish(folder, budget=(500, 200, 80), drop=(0.0, 0.0))
    wreath = kit.Building("wreath", seed=487)
    ring = [Vector((0.205 * math.cos(math.tau * i / 20), 0.195 * math.sin(math.tau * i / 20), 0.0)) for i in range(21)]
    wreath.add(kit.tube(ring, [0.017] * 21, 5), "green", lods=(0, 1, 2))
    for i in range(26):
        angle = math.tau * i / 26
        at = Vector((0.212 * math.cos(angle), 0.202 * math.sin(angle), 0.010 * (-1) ** i))
        turn = (
            Matrix.Translation(at)
            @ Matrix.Rotation(angle + 0.6 * (-1) ** i, 4, "Z")
            @ Matrix.Diagonal((1.6, 0.7, 0.4, 1))
        )
        wreath.add(kit.blob(0.026, 1.0, 0.0, 1), ("green", "green-light")[i % 2], turn, lods=(0, 1))
    for i in range(9):
        angle = math.tau * i / 9
        middle = Vector((0.222 * math.cos(angle), 0.212 * math.sin(angle), 0.016))
        paint = ("snow", "clothes_warm-light", "snow")[i % 3]
        for k in range(5):
            petal = Vector(
                (-math.sin(angle) * math.cos(k * 1.257), math.cos(angle) * math.cos(k * 1.257), math.sin(k * 1.257))
            )
            wreath.add(kit.blob(0.017, 0.8, 0.0, 1), paint, Matrix.Translation(middle + petal * 0.021), lods=(0,))
        out = Vector((math.cos(angle), math.sin(angle), 0))
        wreath.add(kit.blob(0.014, 1.0, 0.0, 1), "lamplight", Matrix.Translation(middle + out * 0.008), lods=(0,))
        wreath.add(kit.blob(0.030, 1.0, 0.0, 1), paint, Matrix.Translation(middle), lods=(1,))
    wreath.finish(folder, budget=(3000, 900, 120), drop=(0.0, 0.0))


def lead(folder: str) -> None:
    """The rope to an animal somebody leads: a metre of it, hanging through. lead.gd puts it
    between a hand and a neck."""
    rope = kit.Building("lead", seed=491)
    line = [Vector((0, -i / 10, -0.12 * 4 * (i / 10) * (1 - i / 10))) for i in range(11)]
    rope.add(kit.tube(line, [0.012] * 11, 5), "path-dark", lods=(0, 1, 2))
    rope.finish(folder, budget=(120, 120, 120), drop=(0.0, 0.0))


if __name__ == "__main__":
    into = kit.start()
    chosen = sys.argv[sys.argv.index("--") + 2 :]
    for make in (lantern, wood, stone, clay, fibre, ore, tool, food, oil, keepsakes, lead):
        if not chosen or make.__name__ in chosen:
            make(into)

"""What the god sends down: a crate, a sack and a bundle, each with a ribbon and a small sun.

blender --background --factory-startup --python models/gifts.py -- <folder> [names]

Each has a part for `closed` and one for `open`, and one for each thing that can be in it, named
like the items: food, wood, stone and tool. What's in it only shows when it's open.
"""

import math
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit
from big_days import loaf
from items import handled, log
from places import put

RIBBON = "clothes_warm"
ALL = (0, 1, 2)


def seal(thing: kit.Building, at: Matrix, size: float = 1.0) -> None:
    """The god's mark: a small sun that glows a little in the dark. It looks along -y."""
    face = at @ Matrix.Rotation(math.pi / 2, 4, "X")
    thing.add(
        kit.turned([(0.046 * size, -0.010), (0.040 * size, 0.014)], 12), "lamplight", face.copy(), lods=(0, 1), tone=0.7
    )
    for i in range(8):
        ray = face @ Matrix.Rotation(math.tau * i / 8, 4, "Z") @ Matrix.Translation((0.066 * size, 0, 0.0))
        thing.box("lamplight", (0.026 * size, 0.015 * size, 0.010), ray, 0.0, lods=(0,))


def bow(thing: kit.Building, at: Matrix, size: float = 1.0) -> None:
    """A big bow that stands up, with two tails."""
    for side in (-1, 1):
        ring = []
        for i in range(8):
            a = math.tau * i / 7
            out = 0.105 * (1 - math.cos(a)) / 2 * 1.5
            ring.append(at @ (Vector((side * (0.012 + out), 0.0, 0.030 + 0.052 * math.sin(a) + out * 0.42)) * size))
        band = kit.tube(ring, [0.022 * size] * 8, 4)
        thing.add(band, RIBBON, lods=(0, 1), tone=0.6)
        tail = [Vector((0, 0, 0.02)), Vector((side * 0.07, -0.05, 0.022)), Vector((side * 0.13, -0.12, 0.006))]
        thing.add(
            kit.tube([at @ (p * size) for p in tail], [0.018 * size, 0.024 * size, 0.026 * size], 4),
            RIBBON,
            lods=(0,),
            tone=0.4,
        )
    thing.add(
        kit.blob(0.034 * size, 0.9, 0.0, 1), RIBBON, at @ Matrix.Translation((0, 0, 0.03 * size)), lods=(0, 1), tone=0.8
    )


def contents(thing: kit.Building, high: float, wide: float, flat: bool = False) -> None:
    """A heap of each thing, `wide` metres to each side of the middle. Tools stick out, or lie `flat`."""
    w = wide / 0.24
    thing.part("food")
    loaf(thing, put(-0.10 * w, 0.06 * w, high + 0.070, 35), 1.35 * w)
    loaf(thing, put(0.03 * w, 0.13 * w, high + 0.075, -20), 1.15 * w)
    for i in range(6):
        a = i * 1.05
        at = put((0.10 + 0.07 * math.cos(a)) * w, (-0.06 + 0.075 * math.sin(a)) * w, high + 0.045 + 0.045 * (i % 2))
        thing.add(
            kit.blob(0.056, 0.95, 0.0, 1), ("clothes_warm", "green-light", "clothes_warm")[i % 3], at, lods=(0, 1)
        )
    for i in range(3):
        root = put((-0.13 + 0.05 * i) * w, -0.12 * w, high + 0.05 + 0.01 * i, 60 + 14 * i) @ Matrix.Rotation(
            1.35, 4, "Y"
        )
        thing.add(
            kit.turned([(0.006, -0.10), (0.024, 0.02), (0.030, 0.075), (0.012, 0.09)], 7),
            "orange",
            root.copy(),
            lods=(0, 1),
        )
        for k in (-1, 0, 1):
            leaf = kit.tube([Vector((0, 0, 0.085)), Vector((k * 0.03, 0.01, 0.17))], [0.010, 0.005], 3)
            thing.add(leaf, "green", root.copy(), lods=(0,))

    thing.part("wood")
    long = 0.46 * w
    for i, (y, z) in enumerate(((-0.13, 0.05), (0.0, 0.045), (0.13, 0.05), (-0.065, 0.135), (0.07, 0.13))):
        log(thing, put(0.01 * (-1) ** i, y * w, high + z, (-1) ** i * 4), 0.058 * w, long)

    thing.part("stone")
    draw = thing.random
    for i, (x, y, z) in enumerate(
        ((-0.12, -0.10, 0), (0.12, -0.08, 0), (-0.10, 0.12, 0), (0.12, 0.12, 0), (0.0, 0.01, 0.115))
    ):
        size = (draw.uniform(0.18, 0.22) * w, draw.uniform(0.15, 0.18) * w, 0.125)
        thing.box(
            ("stone", "stone-light", "stone-dark")[i % 3],
            size,
            put(x * w, y * w, high + z, draw.uniform(-16, 16)),
            0.026,
            lods=ALL,
        )

    thing.part("tool")
    stuck = (("axe", 0.08, -0.03, 168, -50), ("hammer", 0.10, -0.12, -28, 74), ("pick", 0.02, 0.12, 6, -58))
    lying = (("axe", 0.02, 0.0, 14, -88), ("hammer", 0.06, -0.17, -20, 88), ("pick", 0.0, 0.17, 6, -88))
    for kind, x, y, turn, lean in lying if flat else stuck:
        at = put(x * w, y * w, high + (0.02 if flat else 0.05), turn) @ Matrix.Rotation(math.radians(lean), 4, "Y")
        handled(thing, kind, at @ Matrix.Diagonal((0.62, 0.62, 0.62, 1)) @ Matrix.Translation((0, 0, -0.22)))


def finished(thing: kit.Building, folder: str) -> None:
    budget = {"closed": (1500, 420, 150), "open": (1500, 420, 150)}
    budget |= dict.fromkeys(("food", "wood", "stone", "tool"), (500, 140, 60))
    thing.finish(folder, budget=budget, drop=(0.0, 0.0))


def gift_crate(folder: str) -> None:
    box = kit.Building("gift_crate", seed=801, part="closed")
    size, tall = 0.58, 0.44

    def sides() -> None:
        for side in range(4):
            turn = Matrix.Rotation(side * math.pi / 2, 4, "Z")
            for i in range(3):
                board = turn @ Matrix.Translation((0, -size / 2, 0.012 + i * tall / 3))
                box.box(
                    ("path", "path-dark", "path", "timber-light")[(side + i) % 4],
                    (size - 0.02, 0.035, tall / 3 - 0.010),
                    board,
                    0.008,
                    lods=ALL,
                )
            post = turn @ Matrix.Translation((size / 2 - 0.02, -size / 2 + 0.02, 0.0))
            box.box("timber", (0.085, 0.085, tall + 0.012), post, 0.016, lods=ALL)

    def band(turn: float, low: float) -> None:
        for side in (0, 180):
            at = put(0, 0, 0, turn + side) @ Matrix.Translation((0, -size / 2 - 0.022, low))
            box.box(RIBBON, (0.085, 0.012, tall + 0.03 - low), at, 0.0, lods=ALL)

    def lid(at: Matrix) -> None:
        for i in range(4):
            board = at @ Matrix.Translation(((i - 1.5) * 0.152, 0, 0))
            box.box(("path", "path-dark")[i % 2], (0.146, size + 0.05, 0.036), board, 0.008, lods=ALL)
        for turn in (0, 90):
            strip = at @ put(0, 0, 0.034, turn)
            box.box(RIBBON, (0.085, size + 0.062, 0.010), strip, 0.0, lods=ALL)
        bow(box, at @ Matrix.Translation((0, 0, 0.04)), 1.35)

    sides()
    band(0, 0.0)
    band(90, 0.0)
    lid(Matrix.Translation((0, 0, tall)))
    seal(box, Matrix.Translation((0, -size / 2 - 0.034, tall * 0.52)), 1.3)
    box.part("open")
    sides()
    box.block("timber-light", (size - 0.05, size - 0.05, 0.03), (0, 0, tall - 0.13), bevel=0.0)
    seal(box, Matrix.Translation((0, -size / 2 - 0.024, tall * 0.52)), 1.3)
    lean = (
        put(size / 2 + 0.20, 0.03, 0.035, 5)
        @ Matrix.Rotation(math.radians(-66), 4, "Y")
        @ Matrix.Translation((0.27, 0, 0))
    )
    lid(lean)
    contents(box, tall - 0.10, 0.235)
    finished(box, folder)


def gift_sack(folder: str) -> None:
    bag = kit.Building("gift_sack", seed=809, part="closed")

    def soft(profile: list, sides: int = 14) -> None:
        skin = kit.turned(profile, sides)
        for vert in skin.verts:
            angle = math.atan2(vert.co.y, vert.co.x)
            fold = 1.0 + 0.045 * math.sin(angle * 5 + 0.6) * kit.smoothstep(0.06, 0.36, vert.co.z)
            vert.co.x *= fold
            vert.co.y *= fold * 0.94
        bag.add(skin, "wall_shaded", lods=ALL, tone=0.75)

    foot = [(0.10, 0.0), (0.225, 0.018), (0.268, 0.11), (0.262, 0.22)]
    soft([*foot, (0.205, 0.335), (0.098, 0.415), (0.078, 0.450), (0.105, 0.500), (0.150, 0.565), (0.085, 0.535)])
    bag.add(kit.turned([(0.080, 0.420), (0.098, 0.432), (0.098, 0.458), (0.080, 0.470)], 12), RIBBON, lods=ALL)
    bow(bag, Matrix.Translation((0, -0.085, 0.430)) @ Matrix.Rotation(0.9, 4, "X"), 1.15)
    seal(bag, Matrix.Translation((0, -0.243, 0.17)) @ Matrix.Rotation(-0.05, 4, "X"), 1.35)
    bag.part("open")
    # The top is rolled down.
    soft([*foot, (0.232, 0.300), (0.236, 0.335), (0.262, 0.345), (0.268, 0.315), (0.250, 0.300)])
    bag.add(kit.blob(0.215, 0.12, 0.0, 2), "wall_shaded-dark", Matrix.Translation((0, 0, 0.285)), lods=ALL)
    seal(bag, Matrix.Translation((0, -0.243, 0.16)) @ Matrix.Rotation(-0.05, 4, "X"), 1.35)
    bow(bag, put(0.30, -0.24, 0.004, 40), 1.1)
    contents(bag, 0.290, 0.165)
    finished(bag, folder)


def gift_bundle(folder: str) -> None:
    wrap = kit.Building("gift_bundle", seed=811, part="closed")
    lump = kit.blob(0.27, 0.80, 0.05, 2, 5.0)
    for vert in lump.verts:
        vert.co.z = max(vert.co.z, -0.17)
        near = kit.smoothstep(0.06, 0.24, vert.co.z)
        vert.co.x *= 1.0 - 0.45 * near
        vert.co.y *= 1.0 - 0.45 * near
        vert.co.z += 0.03 * near
    wrap.add(lump, "clothes_cool", Matrix.Translation((0, 0, 0.17)), lods=ALL, tone=0.55)
    # The four corners of the cloth stand up out of the knot.
    for i in range(4):
        a = math.tau * (i + 0.5) / 4
        way = Vector((math.cos(a), math.sin(a), 0))
        ear = [way * 0.03 + Vector((0, 0, 0.37)), way * 0.10 + Vector((0, 0, 0.445)), way * 0.19 + Vector((0, 0, 0.46))]
        wrap.add(kit.tube(ear, [0.040, 0.052, 0.012], 5), "clothes_cool-light", lods=ALL, tone=0.6)
    wrap.add(kit.turned([(0.060, 0.350), (0.086, 0.362), (0.086, 0.388), (0.060, 0.400)], 12), RIBBON, lods=ALL)
    bow(wrap, Matrix.Translation((0, -0.075, 0.365)) @ Matrix.Rotation(0.9, 4, "X"), 1.1)
    seal(wrap, Matrix.Translation((0, -0.262, 0.17)), 1.3)
    wrap.part("open")
    # Spread out on the ground, with soft folds and its corners turned up a little.
    sheet = kit.extruded([(-0.42, -0.42), (0.42, -0.42), (0.42, 0.42), (-0.42, 0.42)], 0.022, 0.0, 0.14)
    for vert in sheet.verts:
        x, y, z = vert.co.x, vert.co.z, vert.co.y
        far = max(abs(x), abs(y)) / 0.42
        pull = 1.0 - 0.10 * (1 - abs(abs(x) - abs(y)) / 0.42) * 0 - 0.07 * math.cos(2 * math.atan2(y, x)) ** 2 * far
        lift = 0.018 + 0.060 * (abs(x * y) / 0.176) ** 2 + 0.012 * far * math.sin(x * 21 + y * 13)
        vert.co = Vector((x * pull, y * pull, z + lift))
    wrap.add(sheet, "clothes_cool", put(0, 0, 0, 12), lods=ALL, tone=0.55)
    bow(wrap, put(0.40, -0.38, 0.004, 35), 1.1)
    seal(wrap, put(-0.22, -0.34, 0.050) @ Matrix.Rotation(-math.pi / 2, 4, "X"), 1.2)
    contents(wrap, 0.030, 0.225, flat=True)
    finished(wrap, folder)


MAKE = (gift_crate, gift_sack, gift_bundle)

if __name__ == "__main__":
    into = kit.start()
    chosen = sys.argv[sys.argv.index("--") + 2 :]
    for make in MAKE:
        if not chosen or make.__name__ in chosen:
            make(into)

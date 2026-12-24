"""What people ask for and put up beside the store: a hand mill, and a roof for the cart.

blender --background --factory-startup --python models/sheds.py -- <folder>
"""

import math
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit
import works

put = works.put


def ring(radius: float, z: float, count: int = 16, middle: tuple[float, float] = (0.0, 0.0)) -> list[Vector]:
    """A closed round line, for rope and hoops."""
    turns = [math.tau * i / count for i in range(count + 1)]
    return [Vector((middle[0] + radius * math.cos(a), middle[1] + radius * math.sin(a), z)) for a in turns]


def trodden(thing: kit.Building, wide: float, deep: float) -> None:
    """Bare earth where people stand all day, with a ragged edge and crumbs on the grass."""
    draw = thing.random
    edge = []
    for i in range(44):
        a = math.tau * i / 44
        # Rather a rounded square than a circle.
        square = 1.0 / max(abs(math.cos(a)), abs(math.sin(a))) ** 0.45
        far = square * (0.93 + 0.04 * math.sin(a * 3 + wide) + draw.uniform(-0.03, 0.03))
        edge.append((wide * far * math.cos(a), deep * far * math.sin(a)))
    earth = bmesh.new()
    top = [earth.verts.new((x * 0.94, y * 0.94, 0.020)) for x, y in edge]
    foot = [earth.verts.new((x, y, -0.012)) for x, y in edge]
    earth.faces.new(top)
    for i in range(len(edge)):
        j = (i + 1) % len(edge)
        earth.faces.new((foot[i], foot[j], top[j], top[i]))
    thing.add(earth, "path-dark", tone=0.5, closed=False, lods=(0, 1, 2))
    for i in range(14):
        x, y = edge[(i * 17) % len(edge)]
        out = draw.uniform(1.02, 1.09)
        thing.add(
            kit.blob(draw.uniform(0.02, 0.045), 0.35, 0.2, 1, i), "path-dark", put(x * out, y * out, 0.006), lods=(0,)
        )


def straw_roof(thing: kit.Building, turn: Matrix, long: float, ridge: float, sides: tuple, rows: int = 4) -> None:
    """Bundles of straw from the eaves up, on a ridge along x that `turn` can turn. Each of the two
    `sides` says how far out its eaves are, and how high."""
    draw = thing.random
    straw = kit.Straw(draw)
    flat = turn.to_3x3()
    count = round(long / 0.092)
    for side, (out, low) in zip((-1, 1), sides, strict=True):
        slope = Vector((0, side * out, low - ridge))
        up = Vector((0, side * (ridge - low), out)).normalized()
        for row in range(rows):
            near = 0.72 * (rows - 1 - row) / (rows - 1)
            for i in range(count):
                x = long * ((i + draw.uniform(0.32, 0.68)) / count - 0.5)
                lift = up * (0.035 + row * 0.022)
                root = Vector((x, 0, ridge)) + slope * near + lift
                tip = (
                    Vector((x + draw.uniform(-0.04, 0.04), 0, ridge))
                    + slope * (near + 0.34 + draw.uniform(0, 0.05))
                    + lift
                )
                straw.bundle(turn @ root, turn @ tip, flat @ up, 0.155, 0.07, under=True)
        # Laths carry it, and from afar a slab stands for it.
        for share in (0.30, 0.86):
            at = Vector((0, 0, ridge)) + slope * share - up * 0.02
            line = [turn @ (at + Vector((x, 0, 0))) for x in (-long / 2 + 0.03, long / 2 - 0.03)]
            thing.add(kit.tube(line, [0.026, 0.026], 6), "timber", lods=(0, 1))
        lean = Matrix.Rotation(math.atan2(low - ridge, side * out) + (math.pi if side < 0 else 0.0), 4, "X")
        middle = Matrix.Translation(Vector((0, 0, ridge)) + slope * 0.52)
        thing.box("roof", (long, slope.length * 1.04, 0.09), turn @ middle @ lean, lods=(2,))
    straw.add_to(thing, lods=(0, 1))
    # A roll of straw along the ridge, tied down.
    roll = [turn @ Vector((x, 0, ridge + 0.095)) for x in (-long / 2 - 0.02, -long / 6, long / 6, long / 2 + 0.02)]
    thing.add(kit.tube(roll, [0.075, 0.088, 0.086, 0.074], 8), "roof-dark", lods=(0, 1, 2))
    for i in range(5):
        x = (i - 2) * long * 0.22
        band = [turn @ Vector((x, 0.093 * math.cos(a), ridge + 0.095 + 0.093 * math.sin(a))) for a in turns(12)]
        thing.add(kit.tube(band, [0.014] * 13, 5), "path-light", lods=(0,))


def turns(count: int) -> list[float]:
    return [math.tau * i / count for i in range(count + 1)]


def lashing(thing: kit.Building, x: float, y: float, z: float, radius: float) -> None:
    """Rope round a post, three times."""
    for i in range(3):
        thing.add(kit.tube(ring(radius, z + i * 0.032, 10, (x, y)), [0.019] * 11, 5), "path", lods=(0,))


def grain_sack(thing: kit.Building, x: float, y: float, size: float) -> None:
    """Open, rolled down, and full of grain."""
    at = put(x, y, 0.015)
    shape = [(0.15, 0.0), (0.205, 0.09), (0.20, 0.23), (0.185, 0.29), (0.215, 0.31), (0.205, 0.345), (0.165, 0.335)]
    thing.add(kit.turned([(r * size, z * size) for r, z in shape], 12), "wall_shaded", at.copy())
    heap = [(0.17, 0.27), (0.165, 0.325), (0.10, 0.365), (0.02, 0.385)]
    thing.add(kit.turned([(r * size, z * size) for r, z in heap], 12), "roof-light", at.copy())


# How far out the mill's arms reach, where on them somebody pushes, and how far behind.
ARM, PUSHES_AT, BEHIND = 0.98, 0.80, 0.30


def hand_mill(folder: str) -> None:
    """Two round stones on a block, under a small roof. The upper one is the part `stone`, with two
    arms. It turns round the model's own middle, against the clock seen from above, and whoever
    is at `work` or `work_2` walks behind an arm and pushes it. Nothing stands in their way."""
    mill = kit.Building("hand_mill", seed=708, part="block")
    draw = mill.random
    trodden(mill, 1.27, 1.12)
    # The block: two rows of rough stones, and a slab on them.
    mill.add(kit.turned([(0.40, 0.0), (0.38, 0.22)], 12), "stone-dark", lods=(0, 1, 2))
    for row in range(2):
        for i in range(9):
            at = Matrix.Rotation(math.tau * (i + 0.5 * row) / 9, 4, "Z") @ put(0.375, 0, -0.01 + row * 0.115)
            size = (0.14, 0.265 + draw.uniform(-0.03, 0.02), 0.12)
            mill.box(draw.choice(["stone", "stone", "stone-light", "stone-dark"]), size, at, 0.035, lods=(0, 1))
    slab = kit.turned([(0.465, 0.0), (0.485, 0.02), (0.485, 0.05), (0.465, 0.07)], 14)
    for vert in slab.verts:
        vert.co.xy *= 1.0 + 0.03 * math.sin(3 * math.atan2(vert.co.y, vert.co.x) + 1.0)
    mill.add(slab, "stone-light", put(0, 0, 0.225), lods=(0, 1, 2))

    mill.part("stones")
    mill.add(kit.turned([(0.355, 0.29), (0.37, 0.305), (0.37, 0.385), (0.355, 0.40)], 24), "stone", lods=(0, 1, 2))
    # Flour runs out between the stones, all round.
    flour = kit.turned([(0.455, 0.290), (0.425, 0.312), (0.375, 0.335)], 24)
    for vert in flour.verts:
        vert.co.xy *= 1.0 + 0.035 * math.sin(5 * math.atan2(vert.co.y, vert.co.x))
    mill.add(flour, "snow", lods=(0, 1, 2))
    # A bowl for it, a sack of grain, and ears that wait: all outside the round that people walk.
    bowl = put(1.27, 0.14, 0.0)
    shape = [(0.09, 0.0), (0.16, 0.06), (0.195, 0.15), (0.205, 0.155), (0.19, 0.145), (0.17, 0.11)]
    mill.add(kit.turned(shape, 14), "clay-light", bowl.copy(), lods=(0, 1, 2))
    mill.add(kit.turned([(0.18, 0.11), (0.12, 0.155), (0.02, 0.19)], 14), "snow", bowl.copy(), lods=(0, 1))
    grain_sack(mill, -1.28, 0.20, 0.92)
    for i in range(7):
        a = i * 0.9
        foot = Vector((-1.24 + 0.05 * math.cos(a), -0.28 + 0.05 * math.sin(a), 0.02))
        top = foot + Vector((0.09 * math.cos(a), 0.09 * math.sin(a), draw.uniform(0.42, 0.50)))
        mill.add(kit.tube([foot, foot.lerp(top, 0.5), top], [0.020, 0.013, 0.020], 5), "roof", lods=(0, 1))
        ear = kit.turned([(0.012, 0.0), (0.032, 0.05), (0.004, 0.14)], 5)
        mill.add(ear, "roof-light", Matrix.Translation(top), lods=(0, 1))
    mill.add(kit.tube(ring(0.070, 0.20, 12, (-1.24, -0.28)), [0.020] * 13, 5), "path", lods=(0, 1))

    mill.part("stone")
    # With an eye that the grain goes in at, and a rope round it.
    upper = [(0.330, 0.405), (0.350, 0.420), (0.350, 0.500), (0.320, 0.525), (0.13, 0.540), (0.105, 0.515)]
    mill.add(kit.turned(upper, 24), "stone-light", lods=(0, 1, 2))
    mill.add(kit.turned([(0.108, 0.513), (0.07, 0.533), (0.01, 0.547)], 14), "roof-light", lods=(0, 1))
    for i in range(8):
        # The furrows that somebody cut into it.
        a = math.tau * (i + 0.5) / 8
        line = [Vector((r * math.cos(a), r * math.sin(a), z)) for r, z in ((0.16, 0.539), (0.31, 0.528))]
        mill.add(kit.tube(line, [0.007, 0.007], 4), "stone-dark", lods=(0,))
    mill.add(kit.tube(ring(0.353, 0.460, 24), [0.013] * 25, 5), "path", lods=(0, 1))
    for side in (-1, 1):
        arm = [Vector((side * r, 0, z)) for r, z in ((0.13, 0.560), (0.36, 0.557), (0.70, 0.553), (ARM, 0.550))]
        mill.add(kit.tube(arm, [0.030, 0.029, 0.026, 0.030], 8), "timber", lods=(0, 1, 2))
        # It lies between pegs, and rope holds it down.
        for r in (0.17, 0.30):
            for y in (-0.045, 0.045):
                mill.box("timber-dark", (0.028, 0.028, 0.095), put(side * r, y, 0.505), 0.007, lods=(0,))
            band = [Vector((side * (r + 0.012), 0.062 * math.cos(a), 0.560 + 0.036 * math.sin(a))) for a in turns(10)]
            mill.add(kit.tube(band, [0.013] * 11, 5), "path-light", lods=(0,))

    mill.part("roof")
    for x in (-1, 1):
        for y in (-0.80, 0.80):
            mill.beam("timber", (x * 1.02, y, -0.06), (x * 0.97, y * 0.98, 1.50), 0.105, 0.03, lods=(0, 1, 2))
            lashing(mill, x * 0.973, y * 0.98, 1.37, 0.072)
        mill.beam("timber", (x * 0.98, -1.04, 1.47), (x * 0.98, 1.04, 1.49), 0.095, 0.028, lods=(0, 1, 2))
    for y in (-0.80, 0.80):
        mill.beam("timber", (-1.12, y, 1.45), (1.12, y + 0.01, 1.43), 0.090, 0.026, lods=(0, 1, 2))
        mill.beam("timber", (0, y, 1.46), (0, y, 2.02), 0.080, 0.022, lods=(0, 1))
        for x in (-1, 1):
            mill.beam("timber-dark", (x * 0.98, y, 1.05), (x * 0.62, y, 1.43), 0.060, 0.018, lods=(0, 1))
    mill.beam("timber", (0, -1.06, 2.02), (0, 1.06, 2.03), 0.085, 0.024, lods=(0, 1))
    straw_roof(mill, Matrix.Rotation(math.pi / 2, 4, "Z"), 2.16, 2.06, ((1.30, 1.33), (1.30, 1.33)))
    for name, side in (("work", 1), ("work", -1)):
        mill.spot(name, (side * PUSHES_AT, -side * BEHIND, 0.0), 180 if side > 0 else 0)
    mill.finish(folder, budget=(12000, 2950, 880), drop=(0.0, 0.0))


def cart_shelter(folder: str) -> None:
    """A roof that comes down low at the back, on posts, with room for the cart between them."""
    shed = kit.Building("cart_shelter", seed=709, part="posts")
    draw = shed.random
    trodden(shed, 1.24, 1.24)
    # Ruts that the wheels left.
    for side in (-1, 1):
        rut = kit.extruded([(-0.045, 0.0), (0.045, 0.0), (0.03, 0.008), (-0.03, 0.008)], 1.45, 0.0)
        shed.add(rut, "path-deep", put(side * 0.50, -0.28, 0.019, side * 1.2), lods=(0, 1))
    for x in (-1, 1):
        for y, high in ((-0.95, 1.71), (0.98, 1.24)):
            shed.beam("timber", (x * 1.22, y, -0.06), (x * 1.18, y, high), 0.115, 0.032, lods=(0, 1, 2))
            lashing(shed, x * 1.182, y, high - 0.13, 0.078)
        # A rail at the side, that the shafts rest on when it rains in.
        shed.beam("timber-light", (x * 1.21, -0.95, 0.58), (x * 1.21, 0.98, 0.56), 0.060, 0.018, lods=(0, 1))
    # Boards at the back, with gaps where one is missing or shorter.
    for z in (0.32, 0.98):
        shed.beam("timber", (-1.22, 0.99, z), (1.22, 0.99, z + 0.01), 0.060, 0.018, lods=(0, 1))
    for i in range(12):
        high = 1.16 - (0.34 if i == 8 else 0.0) + draw.uniform(-0.05, 0.03)
        at = put(-1.10 + i * 0.20, 1.045, 0.03 + (0.02 if i % 3 else 0.0), draw.uniform(-1, 1))
        lean = Matrix.Rotation(math.radians(draw.uniform(-1.4, 1.4)), 4, "Y")
        shed.box(
            draw.choice(["timber-light", "timber-light", "timber"]), (0.183, 0.035, high), at @ lean, 0.010, lods=(0, 1)
        )
    shed.box("timber-light", (2.38, 0.035, 1.15), put(0, 1.045, 0.03), 0.0, lods=(2,))
    # A coil of rope and a bucket of grease for the axle hang on it.
    for i in range(4):
        a = put(-0.62, 0.945 - i * 0.012, 0.72) @ Matrix.Rotation(math.pi / 2, 4, "X")
        coil = [a @ p for p in ring(0.125 + 0.009 * (i % 2), 0.0, 16)]
        shed.add(kit.tube(coil, [0.017] * 17, 5), "path-light", lods=(0, 1) if i == 0 else (0,))
    shed.beam("timber-dark", (-0.62, 0.99, 0.85), (-0.62, 0.87, 0.88), 0.030, 0.008, lods=(0, 1))
    spare_wheel(shed, put(0.72, 0.90, 0.315) @ Matrix.Rotation(math.pi / 2 - 0.20, 4, "X"))
    # Two blocks that keep the wheels from rolling.
    for x, y, turn in ((-0.86, -0.74, 25), (0.90, -0.60, -40)):
        wedge = kit.extruded([(-0.11, 0.0), (0.11, 0.0), (-0.11, 0.12)], 0.10, 0.008)
        shed.add(wedge, "timber-dark", put(x, y, 0.018, turn), lods=(0, 1))

    shed.part("roof")
    for y, z in ((-0.95, 1.73), (0.98, 1.26)):
        shed.beam("timber", (-1.40, y, z), (1.40, y + 0.01, z + 0.02), 0.100, 0.028, lods=(0, 1, 2))
    for x in (-1.18, 0.0, 1.18):
        shed.beam("timber", (x, -0.42, 2.09), (x, 1.24, 1.18), 0.075, 0.020, lods=(0, 1))
        shed.beam("timber", (x, -0.36, 2.09), (x, -1.18, 1.62), 0.075, 0.020, lods=(0, 1))
    for x in (-1, 1):
        shed.beam("timber-dark", (x * 1.18, -0.95, 1.30), (x * 0.80, -0.95, 1.71), 0.062, 0.018, lods=(0, 1))
    straw_roof(shed, Matrix.Translation((0, -0.40, 0)), 2.84, 2.15, ((0.90, 1.63), (1.72, 1.17)))
    shed.spot("cart", (0.0, 0.05, 0.0), 0)
    shed.finish(folder, budget=(11900, 2950, 880), drop=(0.0, 0.0))


def spare_wheel(shed: kit.Building, at: Matrix) -> None:
    """Like the cart's own, and one spoke short."""
    rim = bmesh.new()
    rings = []
    for r, z in ((0.250, -0.024), (0.295, -0.024), (0.295, 0.024), (0.250, 0.024)):
        rings.append([rim.verts.new(p + Vector((0, 0, z))) for p in ring(r, 0.0, 18)[:-1]])
    for one, other in zip(rings, [*rings[1:], rings[0]], strict=True):
        for i in range(18):
            j = (i + 1) % 18
            rim.faces.new((one[i], one[j], other[j], other[i]))
    shed.add(rim, "timber", at.copy(), lods=(0, 1, 2))
    for i in range(7):
        spoke = at @ Matrix.Rotation(i * math.tau / 8, 4, "Z")
        line = [spoke @ Vector((0.04, 0, 0)), spoke @ Vector((0.262, 0, 0))]
        shed.add(kit.tube(line, [0.018, 0.014], 5), "timber-light", lods=(0, 1))
    shed.add(kit.turned([(0.045, -0.045), (0.058, -0.03), (0.058, 0.03), (0.045, 0.045)], 9), "timber-dark", at.copy())


if __name__ == "__main__":
    into = kit.start()
    chosen = sys.argv[sys.argv.index("--") + 2 :]
    for make in (hand_mill, cart_shelter):
        if not chosen or make.__name__ in chosen:
            make(into)

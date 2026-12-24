"""Where the village works: storehouse, workshop, bakery and drying rack, with their tools.

blender --background --factory-startup --python models/works.py -- <folder>
"""

import math
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit
import shell as parts

BUDGET = (25000, 6000, 1500)
DROP = (0.02, 0.09)
# The storehouse, which stocks.py piles things up around.
STORE = parts.Shell(left=2.08, right=2.08, depth=3.14, ridge=4.2, crooked=0.75)


def put(x: float, y: float, z: float, turn: float = 0.0) -> Matrix:
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(turn), 4, "Z")


def sack(thing: kit.Building, x: float, y: float, z: float, size: float = 1.0, paint: str = "wall_shaded") -> None:
    """A full sack, tied at the neck."""
    draw = thing.random
    shape = [(0.17, 0.0), (0.235, 0.10), (0.22, 0.30), (0.13, 0.42), (0.055, 0.47), (0.10, 0.56)]
    lean = Matrix.Rotation(draw.uniform(-0.12, 0.12), 4, "X") @ Matrix.Rotation(draw.uniform(-0.12, 0.12), 4, "Y")
    at = put(x, y, z, draw.uniform(0, 90)) @ lean @ Matrix.Scale(size, 4)
    thing.add(kit.turned(shape, 9), paint, at)
    thing.add(kit.turned([(0.066, 0.45), (0.072, 0.47), (0.066, 0.49)], 8), "timber", at, lods=(0,))


def crate(thing: kit.Building, x: float, y: float, z: float, turn: float, size: float = 0.5) -> None:
    at = put(x, y, z, turn)
    thing.box("timber-dark", (size - 0.05, size - 0.05, size * 0.8 - 0.03), at.copy(), 0.0)
    for quarter in range(4):
        side = at @ Matrix.Rotation(quarter * math.pi / 2, 4, "Z")
        for row in range(3):
            plank = side @ Matrix.Translation((0, -size / 2 + 0.01, row * size * 0.27 + 0.01))
            thing.box("timber-light", (size, 0.04, size * 0.25), plank, 0.012, lods=(0,))


def loaf(thing: kit.Building, at: Matrix, size: float = 1.0) -> None:
    """With three cuts that opened in the oven."""
    long, wide, high = 0.165 * size, 0.108 * size, 0.074 * size
    bread = kit.blob(1.0, 1.0, 0.0, 2)
    for vert in bread.verts:
        vert.co = Vector((vert.co.x * long, vert.co.y * wide, max(vert.co.z, -0.3) * high))
    thing.add(bread, "hair_1", at.copy(), tone=0.55, lods=(0, 1, 2))
    for i in range(3):
        line = []
        for k in range(5):
            y = (k - 2) * 0.30
            x = (i - 1) * 0.46 + y * 0.30
            line.append(at @ Vector((x * long, y * wide, math.sqrt(max(1 - x * x - y * y, 0.0)) * high)))
        thing.add(kit.tube(line, [0.003, 0.010, 0.012, 0.010, 0.003], 4), "wall_lit", lods=(0,))


def sign(house: kit.Building, shell: parts.Shell, x: float, z: float) -> Matrix:
    """A board hanging from an iron arm. Returns the middle of the board, for its picture."""
    y = shell.front - 0.50
    house.beam("stone-deep", (x, shell.front, z + 0.46), (x, y - 0.24, z + 0.46), 0.045, 0.012, lods=(0, 1))
    house.beam("stone-deep", (x, shell.front, z + 0.16), (x, y + 0.10, z + 0.44), 0.03, 0.01, lods=(0,))
    for dy in (-0.15, 0.15):
        house.beam("stone-deep", (x, y + dy, z + 0.36), (x, y + dy, z + 0.45), 0.02, 0.005, lods=(0,))
    house.block("timber-light", (0.06, 0.52, 0.40), (x, y, z - 0.03), (0, 2, 0), 0.02, lods=(0, 1, 2))
    return Matrix.Translation((x, y, z + 0.17))


def storehouse(folder: str) -> None:
    """Boarded, with wide doors and a hoist to the loft. The goods at the door are a part of
    their own, so an empty store looks empty."""
    house = kit.Building("storehouse", seed=17, part="foundation")
    shell = STORE
    parts.foundation(house, shell, door=0.85)
    parts.step(house, shell, 1.8)
    house.part("walls")
    parts.walls(house, shell, "timber-dark")
    parts.boards(house, shell)
    parts.timbers(house, shell, "plain", door=0.96)
    front = shell.front
    # Two wide doors, one of them ajar.
    house.block("dark_wood-deep", (1.56, 0.10, 1.72), (0, front - 0.01, 0.2), bevel=0.0, lods=(0, 1, 2))
    house.beam("timber", (-0.98, front - 0.10, 1.98), (0.98, front - 0.10, 1.96), 0.18)
    for side, turn in ((-1, 0), (1, 24)):
        hinge = put(side * 0.78, front - 0.12, 0.2, turn * side)
        for i in range(3):
            plank = hinge @ Matrix.Translation((-side * (0.13 + i * 0.255), 0, 0))
            house.box("path-dark", (0.245, 0.07, 1.66), plank, 0.02, lods=(0, 1))
        for z in (0.28, 1.28):
            across = hinge @ Matrix.Translation((-side * 0.385, -0.055, z))
            house.box("timber", (0.72, 0.05, 0.12), across, 0.015, lods=(0, 1))
        slant = hinge @ Matrix.Translation((-side * 0.70, -0.055, 0.36)) @ Matrix.Rotation(side * 0.60, 4, "Y")
        house.box("timber", (0.10, 0.045, 1.12), slant, 0.012, lods=(0,))
    house.spot("door", (0.0, front - 0.75, 0.0))
    # The loft: a hatch, a beam with a rope, and a sack on its way up.
    house.block("dark_wood-deep", (0.62, 0.10, 0.72), (0, front - 0.02, 2.56), bevel=0.0, lods=(0, 1))
    for x in (-0.36, 0.36):
        house.beam("timber", (x, front - 0.06, 2.50), (x, front - 0.06, 3.32), 0.10, 0.02, lods=(0, 1))
    house.beam("timber", (0, front + 0.4, 3.50), (0, front - 0.87, 3.56), 0.15)
    for end in (-1, 1):
        house.beam("timber", (end * 0.62, front - 0.05, 2.52), (end * 0.42, front - 0.05, 2.52), 0.05, 0.01, lods=(0,))
    rope = [Vector((0, front - 0.66, 3.52)), Vector((0.01, front - 0.66, 2.75)), Vector((0, front - 0.66, 2.42))]
    house.add(kit.tube(rope, [0.018] * 3, 5), "wall_shaded", lods=(0, 1))
    parts.lantern(house, shell, 1.30, 1.42)
    house.part("goods")
    sack(house, 0, front - 0.66, 1.90)
    for x, y, z, size in ((1.45, -0.34, 0, 1.0), (1.86, -0.30, 0, 0.9), (1.66, -0.26, 0.40, 0.85)):
        sack(house, x, front + y, z, size, "wall_shaded" if size > 0.86 else "path")
    crate(house, -1.42, front - 0.36, 0, 8, 0.56)
    crate(house, -2.0, front - 0.32, 0, -6, 0.46)
    crate(house, -1.52, front - 0.34, 0.45, 20, 0.40)
    house.part("roof")
    parts.roof(house, shell)
    parts.moss(house, shell, 24)
    house.finish(folder, shell.bend, BUDGET, DROP)


# Where the workshop's tools hang.
TOOLS_AT, TOOLS_APART = 0.20, 0.36


def tools(house: kit.Building) -> None:
    """What hangs on the workshop's rail, one by one: hammer, axe, saw, pick and spade."""

    def head(outline: list, thick: float, paint: str, x: float, z: float) -> None:
        house.add(kit.extruded(outline, thick, 0.006), paint, put(x, 1.815, z), lods=(0, 1, 2))

    def handle(x: float, low: float, high: float) -> None:
        house.beam("timber-light", (x + 0.012, 1.815, low), (x, 1.815, high), 0.042, 0.012, lods=(0, 1, 2))

    at = [TOOLS_AT + i * TOOLS_APART for i in range(5)]
    house.part("goods_1")
    handle(at[0], 1.06, 1.63)
    head([(-0.12, -0.05), (0.12, -0.05), (0.12, 0.05), (-0.12, 0.05)], 0.09, "stone-dark", at[0], 1.60)
    house.part("goods_2")
    handle(at[1], 0.92, 1.66)
    blade = [(-0.05, -0.04), (0.04, -0.04), (0.14, -0.12), (0.175, 0.0), (0.14, 0.10), (0.04, 0.045), (-0.05, 0.045)]
    head(blade, 0.045, "stone", at[1], 1.60)
    house.part("goods_3")
    head([(-0.07, 0.0), (0.08, 0.0), (0.06, 0.13), (-0.04, 0.15)], 0.045, "timber-light", at[2], 1.53)
    saw = [(-0.025, -0.52), (0.025, -0.53), (0.065, 0.02), (-0.065, 0.02)]
    head(saw, 0.014, "stone-light", at[2], 1.53)
    house.part("goods_4")
    handle(at[3], 0.90, 1.65)
    pick = [(-0.21, -0.075), (-0.05, -0.03), (0.05, -0.03), (0.21, -0.075), (0.06, 0.045), (-0.06, 0.045)]
    head(pick, 0.055, "stone-dark", at[3], 1.61)
    house.part("goods_5")
    handle(at[4], 1.02, 1.63)
    head([(-0.075, -0.02), (0.075, -0.02), (0.075, 0.02), (-0.075, 0.02)], 0.04, "timber-light", at[4], 1.63)
    spade = [(0.0, -0.25), (0.08, -0.18), (0.09, 0.02), (-0.09, 0.02), (-0.08, -0.18)]
    head(spade, 0.022, "stone", at[4], 1.05)


def workshop(folder: str) -> None:
    """Open at the front, with a forge at the back wall. Its tools are models of their own
    that stand on the `work` spots."""
    house = kit.Building("workshop", seed=23, part="foundation")
    shell = parts.Shell(left=2.24, right=2.24, depth=4.3, ridge=4.45, crooked=0.8)
    parts.foundation(house, shell, door=1.9)
    house.part("walls")
    # Walls round the back half, and only posts in front.
    back = parts.Shell(left=2.24, right=2.24, depth=0.22, ridge=4.45)
    outline = [(-2.24, 0.24), (2.24, 0.24), (2.24, 2.21), (0, 4.45), (-2.24, 2.21)]
    house.add(kit.extruded(outline, back.depth, 0.04, 0.7), "wall_lit", put(0, 2.05, 0), lods=(0, 1, 2))
    for side in (-1, 1):
        house.block("wall_lit", (0.2, 2.2, 1.98), (side * 2.14, 1.0, 0.24), bevel=0.04)
        house.block("timber-light", (0.12, 2.0, 0.16), (side * 2.2, -1.1, 0.72), bevel=0.03)
        house.block("timber-light", (0.10, 2.0, 0.44), (side * 2.2, -1.1, 0.26), bevel=0.03)
        house.beam("timber", (side * 2.22, -0.10, 0.25), (side * 2.22, -0.10, 2.2), 0.2)
        brace = (side * 1.55, shell.front, 2.12)
        house.beam("timber", (side * 2.16, shell.front, 1.45), brace, 0.13)
    parts.timbers(house, shell, "plain", door=0.98)
    # Boards close the gable over the open front.
    parts.boards(house, shell, foot=shell.wall, sides=False)
    house.block("timber-light", (2.2, 0.06, 1.05), (0, shell.front, shell.wall), bevel=0.0, lods=(2,))
    draw = house.random
    # The forge: a stone hearth with glowing coals, under a hood that leads to the chimney.
    for row, (tall, slip) in enumerate(((0.30, 0.0), (0.28, 0.2), (0.26, 0.0))):
        for i in range(4):
            width = 0.40
            at = (-1.45 + (i - 1.5) * width + slip * 0.4, 1.12, 0.24 + row * 0.28)
            paint = draw.choice(["stone", "stone-light", "stone-dark"])
            house.block(paint, (width - 0.015, 0.34, tall), at, (0, 0, draw.uniform(-3, 3)), 0.05, lods=(0,))
    house.block("stone", (1.6, 0.95, 0.82), (-1.4, 1.48, 0.24), bevel=0.05)
    house.block("dark_wood-deep", (1.2, 0.66, 0.05), (-1.4, 1.44, 1.04), bevel=0.0, lods=(0, 1))
    for i in range(16):
        ember = kit.blob(draw.uniform(0.05, 0.085), 0.7, 0.25, 1, i)
        spot = put(-1.4 + draw.gauss(0, 0.22), 1.42 + draw.gauss(0, 0.12), 1.10)
        house.add(ember, draw.choice(["lamplight", "lamplight", "stone-deep", "roof"]), spot, lods=(0, 1))
    hood = [(0.62, 1.72), (0.60, 1.80), (0.36, 2.35), (0.34, 3.0)]
    house.add(kit.turned(hood, 4), "stone-dark", put(-1.4, 1.52, 0, 45))
    # A rail on the back wall, with two pegs for each tool.
    house.block("timber", (1.86, 0.06, 0.12), (0.92, 1.90, 1.44), bevel=0.02, lods=(0, 1))
    for i in range(5):
        for side in (-0.035, 0.035):
            x = TOOLS_AT + i * TOOLS_APART + side
            house.beam("timber-light", (x, 1.90, 1.50), (x, 1.79, 1.52), 0.022, 0.006, lods=(0, 1))
    parts.lantern(house, shell, 1.22, 1.45)
    house.spot("light", (-1.4, 1.0, 1.4))
    house.spot("work", (0.10, -0.35, 0.24))
    house.spot("work", (1.55, 0.95, 0.24), 0)
    house.spot("work", (1.45, -1.15, 0.24), 90)
    house.spot("door", (0.0, shell.front - 0.65, 0.0))
    house.part("roof")
    parts.roof(house, shell, reach=0.38)
    parts.moss(house, shell, 40)
    parts.chimney(house, shell, -1.25, 1.35, 0.8)
    tools(house)
    house.dry = 1.75
    house.finish(folder, shell.bend, BUDGET, DROP)


def bakery(folder: str) -> None:
    """A warm house with a big round oven at its side, a counter and a loaf on the sign."""
    house = kit.Building("bakery", seed=29, part="foundation")
    shell = parts.Shell(left=2.0, right=2.0, depth=4.6, ridge=4.45, crooked=0.9)
    front = shell.front
    parts.foundation(house, shell)
    parts.step(house, shell)
    house.block("stone", (2.0, 2.9, 0.32), (2.65, -0.05, -0.1), bevel=0.08)
    house.part("walls")
    parts.walls(house, shell)
    parts.timbers(house, shell, "crossed")
    parts.door(house, shell, "clothes_warm")
    parts.window(house, shell, -1, -0.95, 0.88, 0.84, "clothes_warm")
    parts.window(house, shell, -1, 1.05, 0.95, 0.70, "clothes_warm", False)
    board = sign(house, shell, -1.42, 2.16)
    for face in (-1, 1):
        loaf(house, board @ Matrix.Translation((face * 0.03, 0, 0)) @ Matrix.Rotation(math.pi / 2, 4, "Z"), 1.1)
    parts.lantern(house, shell, 0.86, 1.42)
    parts.crack(house, shell, 1.35, 1.85, 0.5)
    # A counter beside the door, with today's bread.
    house.block("timber-light", (0.95, 0.46, 0.09), (-1.42, front - 0.24, 0.86), (0, 1, 0), 0.03)
    for x in (-1.80, -1.04):
        house.beam("timber", (x, front - 0.40, 0.0), (x, front - 0.36, 0.86), 0.09, 0.02)
    # Four lie side by side, and two on top of them.
    bread = [(-1.76, -0.24, 0.0, 84), (-1.535, -0.22, 0.0, 97), (-1.31, -0.25, 0.0, 88), (-1.085, -0.23, 0.0, 102)]
    bread += [(-1.62, -0.24, 0.085, 12), (-1.24, -0.22, 0.085, -14)]
    for i, (x, y, z, turn) in enumerate(bread):
        house.part(f"goods_{i + 1}")
        loaf(house, put(x, front + y, 0.975 + z, turn))
    house.part("oven")
    draw = house.random
    middle = put(2.66, -0.10, 0.20)
    base = kit.turned([(0.98, 0.0), (0.96, 0.62), (0.90, 0.66)], 18)
    house.add(base, "stone-dark", middle)
    for row in range(2):
        for i in range(11):
            angle = math.tau * (i + 0.5 * row) / 11
            place = middle @ Matrix.Rotation(angle, 4, "Z") @ Matrix.Translation((0.90, 0, 0.01 + row * 0.31))
            paint = draw.choice(["stone", "stone", "stone-light", "stone-dark"])
            size = (0.24, 0.50 + draw.uniform(-0.04, 0.03), 0.30)
            house.box(paint, size, place, 0.05, lods=(0,))
    dome = kit.blob(0.94, 0.98, 0.035, 3, 4.0)
    for vert in dome.verts:
        vert.co.z = max(vert.co.z, -0.04)
    house.add(dome, "roof-dark", middle @ Matrix.Translation((0, 0, 0.62)), tone=0.75, lods=(0, 1))
    house.add(kit.turned([(0.93, 0.6), (0.80, 1.1), (0.42, 1.48)], 8), "roof-dark", middle, tone=0.75, lods=(2,))
    # Its mouth faces the front: an arch of bricks round the glow.
    mouth = middle @ Matrix.Translation((0, -0.90, 0.60))
    house.add(kit.extruded(kit.arch(0.62, 0.52, 0.30), 0.34, 0.0), "dark_wood-deep", mouth, lods=(0, 1, 2))
    glow = mouth @ Matrix.Translation((0, -0.02, 0.0))
    house.add(kit.extruded(kit.arch(0.46, 0.30, 0.20), 0.34, 0.0), "lamplight", glow, lods=(0, 1, 2))
    for i in range(9):
        angle = math.pi * i / 8
        at = mouth @ Matrix.Translation((0.40 * math.cos(angle), 0, 0.20 + 0.36 * math.sin(angle)))
        at = at @ Matrix.Rotation(math.pi / 2 - angle, 4, "Y")
        house.box(draw.choice(["clay", "clay-light"]), (0.13, 0.42, 0.15), at, 0.025, lods=(0, 1))
    house.box("stone-light", (0.86, 0.34, 0.12), middle @ Matrix.Translation((0, -1.06, 0.50)), 0.04)
    # The peel, for getting bread out, leans on the wall.
    house.beam("timber-light", (1.72, front - 0.24, 0.0), (1.60, front - 0.08, 1.55), 0.045, 0.014, lods=(0, 1))
    house.block("timber-light", (0.30, 0.04, 0.38), (1.60, front - 0.09, 1.5), (4, -4, 0), 0.015, lods=(0, 1))
    parts.chimney(house, shell, 2.80, 0.98, 0.2, 0.78, foot=0.2, above=0.45, course=0.37)
    house.spot("light", (2.66, -1.45, 1.1))
    house.spot("work", (2.66, -1.95, 0.0))
    house.part("roof")
    parts.roof(house, shell)
    parts.moss(house, shell, 24)

    def bend(at: Vector) -> Vector:
        return shell.bend(at) + Vector((-0.70, 0.0, 0.0))

    house.dry = 1.75
    house.finish(folder, bend, BUDGET, DROP)


def fish(rack: kit.Building, at: Matrix, size: float) -> None:
    """Hung by the tail, split and drying."""
    paint = rack.random.choice(["stone-light", "stone", "clothes_cool-light"])
    body = kit.blob(0.085 * size, 1.0, 0.0, 1)
    for vert in body.verts:
        vert.co.y *= 0.42
        vert.co.z *= 2.0
        vert.co.x *= 1.0 - 0.35 * max(vert.co.z / (0.17 * size), 0.0)
    rack.add(body, paint, at @ Matrix.Translation((0, 0, -0.24 * size)), tone=0.5)
    tail = kit.extruded([(-0.012, 0.0), (0.012, 0.0), (0.07, 0.12), (0, 0.075), (-0.07, 0.12)], 0.02, 0.0)
    rack.add(tail, "stone-dark", at @ Matrix.Translation((0, 0, -0.10 * size)), lods=(0, 1))


def drying_rack(folder: str) -> None:
    """Two crossed ends, poles between them, and a small roof of reeds against the rain."""
    rack = kit.Building("drying_rack", seed=31, part="frame")
    draw = rack.random
    for x in (-1.22, 1.22):
        for side in (-1, 1):
            rack.beam("timber", (x, side * 0.62, -0.08), (x + 0.03, -side * 0.10, 1.94), 0.105, 0.03)
        rack.beam("timber-dark", (x - 0.02, -0.42, 0.72), (x - 0.02, 0.42, 0.72), 0.07, 0.02)
        for z in (1.62, 1.66):
            lash = kit.turned([(0.10, z), (0.115, z + 0.03), (0.10, z + 0.06)], 8)
            rack.add(lash, "path", put(x, 0, 0), lods=(0,))
    rack.beam("timber", (-1.42, 0, 1.78), (1.42, 0.02, 1.80), 0.10, 0.03)
    rack.beam("timber", (-1.20, 0.38, 0.45), (1.20, -0.02, 1.52), 0.06, 0.02)
    rack.part("racks")
    for y, z in ((-0.30, 1.22), (0.30, 1.22), (-0.42, 0.74), (0.42, 0.74)):
        pole = [Vector((-1.36, y, z)), Vector((0, y, z - 0.03)), Vector((1.36, y, z))]
        rack.add(kit.tube(pole, [0.030, 0.026, 0.030], 6), "timber-light", lods=(0, 1, 2))
    straw = kit.Straw(draw)
    for side in (-1, 1):
        out = Vector((0, side * 0.55, 0.83))
        for row, (near, far) in enumerate(((0.26, 0.60), (0.0, 0.34))):
            for i in range(30):
                x = -1.36 + 2.72 * (i + draw.uniform(0.2, 0.8)) / 30
                up = 1.98 + row * 0.04
                root = Vector((x, side * near, up - near * 0.66))
                tip = Vector((x + draw.uniform(-0.04, 0.04), side * (far + draw.uniform(0, 0.08)), up - far * 0.66))
                straw.bundle(root, tip, out, 0.14, 0.07, under=True)
    straw.add_to(rack, lods=(0, 1))
    for side in (-1, 1):
        slab = Matrix.Translation((0, side * 0.31, 1.76)) @ Matrix.Rotation(-side * 0.58, 4, "X")
        rack.box("roof", (2.74, 0.72, 0.09), slab, lods=(2,))
    # What hangs there comes in eight steps: the fish, the meat below them, and the herbs behind.
    for i in range(9):
        rack.part(f"goods_{i // 3 + 1}")
        fish(rack, put(-1.05 + i * 0.262, -0.30, 1.20, draw.uniform(-14, 14)), draw.uniform(0.9, 1.15))
    for i in range(8):
        rack.part(f"goods_{i // 4 + 4}")
        strip = put(-1.02 + i * 0.29, -0.42, 0.42, draw.uniform(-9, 9))
        rack.box("clay-dark", (0.085, 0.022, draw.uniform(0.27, 0.32)), strip, 0.008)
    for i in range(7):
        rack.part(f"goods_{min(i // 2, 2) + 6}")
        bunch = kit.turned([(0.03, 0.0), (0.05, -0.08), (0.105, -0.28), (0.02, -0.34)][::-1], 7)
        rack.add(bunch, draw.choice(["green", "green-light", "near_hills"]), put(-1.0 + i * 0.33, 0.30, 1.20))
    rack.spot("work", (0.0, -1.1, 0.0), 180)
    rack.finish(folder, budget=(9000, 2500, 600), drop=(0.02, 0.05))


# A jar's outline, for one that is 1 wide at its belly and 1 high: how wide it is at each height.
JAR = [(0.52, 0.0), (0.60, 0.03), (0.84, 0.22), (0.98, 0.42), (1.0, 0.54), (0.93, 0.68), (0.72, 0.81), (0.55, 0.87)]
JAR += [(0.53, 0.92), (0.62, 0.96), (0.64, 1.0)]


def jar_width(high: float) -> float:
    """How wide a jar is there, as a share of its belly."""
    for (wide, low), (next_wide, top) in zip(JAR, JAR[1:], strict=False):
        if low <= high <= top:
            return wide + (next_wide - wide) * (high - low) / (top - low)
    return JAR[-1][0]


def jar(thing: kit.Building, at: Matrix, belly: float, high: float, paint: str, band: str) -> None:
    """A big clay jar, open at the top, with two handles. `band` is what's painted round it."""
    outline = [(wide * belly, up * high) for wide, up in JAR]
    # Down into its neck, where it's dark.
    outline += [(0.50 * belly, high), (0.44 * belly, 0.90 * high)]
    thing.add(kit.turned(outline, 18), paint, at.copy(), lods=(0, 1, 2))
    dark = kit.turned([(0.45 * belly, 0.905 * high), (0.45 * belly, 0.915 * high)], 14)
    thing.add(dark, "timber-dark", at.copy(), tone=0.0, lods=(0, 1))

    def on(angle: float, up: float, out: float = 0.0) -> Vector:
        far = jar_width(up) * belly + out
        return at @ Vector((far * math.cos(angle), far * math.sin(angle), up * high))

    for up in (0.40, 0.66):
        ring = [on(math.tau * i / 18, up, 0.001) for i in range(19)]
        thing.add(kit.tube(ring, [0.011] * 19, 5), "wall_lit", tone=0.4, lods=(0, 1))
    if band == "zigzag":
        line = [on(math.tau * i / 24, 0.46 if i % 2 else 0.60, 0.001) for i in range(25)]
        thing.add(kit.tube(line, [0.010] * 25, 5), "wall_lit", tone=0.4, lods=(0,))
    elif band == "waves":
        line = [on(math.tau * i / 48, 0.53 + 0.055 * math.sin(math.tau * i / 8), 0.001) for i in range(49)]
        thing.add(kit.tube(line, [0.011] * 49, 5), "wall_lit", tone=0.4, lods=(0,))
    else:
        for i in range(12):
            dot = kit.blob(0.026, 1.0, 0.0, 1)
            thing.add(dot, "wall_lit", Matrix.Translation(on(math.tau * i / 12, 0.53)), tone=0.4, lods=(0,))
    for angle in (0.0, math.pi):
        grip = [on(angle, 0.88, -0.01), on(angle, 0.89, 0.075), on(angle, 0.80, 0.085), on(angle, 0.72, -0.01)]
        thing.add(kit.tube(grip, [0.026, 0.024, 0.024, 0.028], 7), paint, lods=(0, 1))


def clay_jars(folder: str) -> None:
    """A low plank floor that keeps jars off the damp ground, with a ring of rope for each, and one
    jar that lies in front of it. Three big ones and two small ones stand there from the start,
    dark inside. What's in them comes as goods: grain up to the rim, and then a lid."""
    yard = kit.Building("clay_jars", seed=706, part="ground")
    draw = yard.random
    # Trodden earth, and the floor: planks across two logs.
    # Its edge is ragged, and runs out into the grass in crumbs.
    edge = []
    for i in range(52):
        a = math.tau * i / 52
        far = 0.96 + 0.045 * math.sin(a * 3 + 0.8) + 0.035 * math.sin(a * 5 + 2.0) + draw.uniform(-0.028, 0.028)
        edge.append((1.40 * far * math.cos(a), 0.90 * far * math.sin(a)))
    earth = bmesh.new()
    top = [earth.verts.new((x * 0.93, y * 0.93, 0.020)) for x, y in edge]
    rim = [earth.verts.new((x, y, -0.012)) for x, y in edge]
    earth.faces.new(top)
    for i in range(len(edge)):
        j = (i + 1) % len(edge)
        earth.faces.new((rim[i], rim[j], top[j], top[i]))
    yard.add(earth, "path-dark", tone=0.5, closed=False, lods=(0, 1, 2))
    for i in range(16):
        a = i * 2.4
        x, y = 1.44 * math.cos(a) * draw.uniform(0.97, 1.05), 0.93 * math.sin(a) * draw.uniform(0.97, 1.05)
        crumb = kit.blob(draw.uniform(0.022, 0.05), 0.35, 0.2, 1, i)
        yard.add(crumb, "path-dark", put(x, y, 0.006), tone=0.5, lods=(0,))
    for y in (0.06, 0.56):
        log = [Vector((-1.30, y, 0.045)), Vector((0.86, y + 0.02, 0.05))]
        yard.add(kit.tube(log, [0.070, 0.062], 8), "timber", lods=(0, 1, 2))
    for i in range(8):
        size = (0.245, 0.74 + draw.uniform(-0.05, 0.05), 0.045)
        yard.block("timber-light", size, (-1.13 + i * 0.262, 0.31, 0.105), (0, 0, draw.uniform(-2, 2)), 0.012)
    for x, y, size in ((-1.22, -0.36, 0.10), (-1.08, -0.47, 0.07), (1.16, 0.42, 0.11), (1.26, 0.28, 0.07)):
        yard.add(kit.blob(size, 0.62, 0.2, 1, x), "stone", put(x, y, 0.02), lods=(0, 1))

    floor = 0.148

    def rope(x: float, y: float, z: float, radius: float) -> None:
        """What a jar stands in, so that it doesn't rock."""
        turns = [math.tau * i / 16 for i in range(17)]
        ring = [Vector((x + radius * math.cos(a), y + radius * math.sin(a), z)) for a in turns]
        yard.add(kit.tube(ring, [0.026] * 17, 6), "path", lods=(0, 1))

    def capped(at: Matrix, neck: float, paint: str) -> None:
        """Cloth over a jar whose neck is this wide, tied under the rim."""
        shape = [(1.09, -0.53), (0.99, -0.31), (1.03, -0.13), (1.05, 0.04), (0.76, 0.15), (0.09, 0.19)]
        cap = kit.turned([(wide * neck, up * neck) for wide, up in shape], 20)
        cap.verts.ensure_lookup_table()
        for i in range(20):
            # Its hem hangs in folds.
            cap.verts[i].co.xy *= 1.12 if i % 2 else 0.98
            cap.verts[i].co.z += 0.08 * neck if i % 4 == 0 else 0.0
        yard.add(cap, paint, at.copy(), tone=0.6, lods=(0, 1, 2))
        turns = [math.tau * i / 16 for i in range(17)]
        string = [at @ Vector((neck * math.cos(a), neck * math.sin(a), -0.31 * neck)) for a in turns]
        yard.add(kit.tube(string, [0.013] * 17, 5), "path-light", lods=(0, 1))

    yard.part("jars")
    for x, y, belly in ((-0.86, 0.30, 0.40), (-0.05, 0.33, 0.345), (0.62, 0.29, 0.295)):
        rope(x, y, floor + 0.012, belly * 0.62)
    # The one that lies there, held by two stones, with its lid beside it.
    lies = put(1.03, -0.15, 0.292, -32) @ Matrix.Rotation(math.radians(93), 4, "X") @ Matrix.Rotation(0.5, 4, "Z")
    jar(yard, lies, 0.285, 0.66, "clay", "dots")
    for x, y in ((1.05, -0.62), (0.63, -0.34)):
        yard.add(kit.blob(0.075, 0.7, 0.2, 1, x), "stone-dark", put(x, y, 0.045), lods=(0, 1))
    shape = [(0.205, 0.0), (0.215, 0.016), (0.17, 0.048), (0.06, 0.072), (0.030, 0.084), (0.050, 0.112), (0.036, 0.136)]
    beside = put(0.12, -0.42, 0.026, 40) @ Matrix.Rotation(0.05, 4, "X")
    yard.add(kit.turned(shape, 16), "clay-dark", beside, lods=(0, 1))

    # Nobody's jars stand quite straight. Each is a part of its own, so that they come one by one
    # while they're made.
    stand = [
        (put(-0.86, 0.30, floor, 12) @ Matrix.Rotation(0.018, 4, "Y"), 0.40, 1.02, "clay", "zigzag"),
        (put(-0.05, 0.33, floor, -20) @ Matrix.Rotation(-0.022, 4, "X"), 0.345, 0.84, "clay-light", "waves"),
        (put(0.62, 0.29, floor, 35) @ Matrix.Rotation(0.02, 4, "X"), 0.295, 0.68, "clay-dark", "dots"),
        # Two small ones, on the earth in front.
        (put(-0.84, -0.32, 0.015, 60) @ Matrix.Rotation(-0.03, 4, "Y"), 0.205, 0.44, "clay-light", "zigzag"),
        (put(-0.37, -0.40, 0.015, 20) @ Matrix.Rotation(0.03, 4, "X"), 0.18, 0.36, "clay", "waves"),
    ]
    rims = []
    for i, (at, belly, high, paint, band) in enumerate(stand):
        yard.part(f"jars_{i + 1}")
        jar(yard, at, belly, high, paint, band)
        rims.append(at @ Matrix.Translation((0, 0, high)))

    def filled(i: int) -> None:
        """Grain up to the rim, with a small heap in the middle. A lid still fits over it."""
        belly, high = stand[i][1], stand[i][2]
        heap = [(0.455 * belly, -0.075 * high), (0.462 * belly, -0.055 * high)]
        heap += [(0.30 * belly, -0.028 * high), (0.03 * belly, -0.012 * high)]
        yard.add(kit.turned(heap, 14), "roof-light", rims[i].copy(), tone=0.6, lods=(0, 1, 2))

    # First the grain, and then its lid while the next one fills.
    yard.part("goods_1")
    filled(0)
    yard.part("goods_2")
    # A lid of boards, with a stone on it against the rats.
    lid = rims[0]
    yard.add(kit.turned([(0.285, 0.0), (0.295, 0.012), (0.295, 0.040), (0.285, 0.050)], 16), "timber-light", lid.copy())
    for x in (-0.09, 0.09):
        yard.box("timber", (0.045, 0.44, 0.035), lid @ Matrix.Translation((x, 0, 0.045)), 0.008, lods=(0, 1))
    yard.add(kit.blob(0.105, 0.70, 0.18, 2, 3.0), "stone", lid @ Matrix.Translation((0.0, 0.02, 0.112)), lods=(0, 1))
    filled(1)
    yard.part("goods_3")
    capped(rims[1], 0.226, "clothes_cool-light")
    filled(2)
    yard.part("goods_4")
    yard.add(kit.turned(shape, 16), "clay", rims[2].copy(), lods=(0, 1, 2))
    filled(3)
    yard.part("goods_5")
    capped(rims[3], 0.136, "wall_shaded")
    filled(4)
    yard.part("goods_6")
    capped(rims[4], 0.119, "clothes_warm-light")
    yard.spot("work", (-0.35, -0.95, 0.0), 180)
    yard.finish(folder, budget=(11000, 2800, 800), drop=(0.0, 0.0))


def anvil(folder: str) -> None:
    iron = kit.Building("anvil", seed=3)
    iron.add(kit.turned([(0.27, -0.02), (0.25, 0.10), (0.245, 0.46)], 11), "timber")
    iron.add(kit.turned([(0.215, 0.455), (0.21, 0.468)], 11), "path")
    iron.add(kit.turned([(0.262, 0.30), (0.27, 0.33), (0.262, 0.36)], 11), "stone-deep", lods=(0, 1))
    iron.block("stone-dark", (0.34, 0.20, 0.08), (0, 0, 0.465), bevel=0.02)
    iron.block("stone-dark", (0.18, 0.13, 0.11), (0, 0, 0.53), bevel=0.02)
    iron.block("stone", (0.46, 0.18, 0.12), (0.02, 0, 0.63), bevel=0.025)
    horn = kit.turned([(0.075, 0.0), (0.055, 0.12), (0.01, 0.25)], 8)
    iron.add(horn, "stone", put(-0.20, 0, 0.70) @ Matrix.Rotation(-math.pi / 2, 4, "Y"))
    iron.beam("timber-light", (0.10, -0.03, 0.775), (0.42, -0.16, 0.80), 0.032, 0.01)
    iron.block("stone-deep", (0.07, 0.15, 0.07), (0.10, -0.03, 0.745), (0, 0, -22), 0.012)
    iron.block("lamplight", (0.20, 0.035, 0.025), (-0.08, 0.02, 0.75), (0, 0, 12), 0.006, lods=(0, 1))
    iron.finish(folder)


def grindstone(folder: str) -> None:
    wheel = kit.Building("grindstone", seed=4)
    for y in (-0.17, 0.17):
        for x in (-0.30, 0.30):
            wheel.beam("timber", (x * 1.15, y, -0.03), (x * 0.25, y, 0.64), 0.075, 0.02)
        wheel.beam("timber-dark", (-0.33, y, 0.20), (0.33, y, 0.20), 0.06, 0.015)
    side = put(0, 0, 0.60) @ Matrix.Rotation(math.pi / 2, 4, "X")
    wheel.add(kit.turned([(0.30, -0.075), (0.325, -0.05), (0.325, 0.05), (0.30, 0.075)], 20), "stone-light", side)
    wheel.add(kit.turned([(0.035, -0.28), (0.035, 0.24)], 8), "timber-light", side)
    wheel.beam("stone-deep", (0, 0.28, 0.60), (0.12, 0.29, 0.46), 0.035, 0.01)
    wheel.beam("timber-light", (0.12, 0.27, 0.46), (0.12, 0.42, 0.46), 0.045, 0.014)
    wheel.block("timber-light", (0.50, 0.20, 0.10), (0, 0, 0.18), bevel=0.02)
    wheel.block("clothes_cool-light", (0.42, 0.13, 0.02), (0, 0, 0.27), bevel=0.0, lods=(0, 1))
    wheel.finish(folder)


def workbench(folder: str) -> None:
    bench = kit.Building("workbench", seed=6)
    draw = bench.random
    for x in (-0.68, 0.68):
        for y in (-0.22, 0.22):
            bench.beam("timber", (x * 1.05, y * 1.15, -0.03), (x, y, 0.68), 0.09, 0.025)
        bench.beam("timber-dark", (x, -0.24, 0.24), (x, 0.24, 0.24), 0.06, 0.015)
    for i in range(3):
        size = (1.62 + draw.uniform(-0.04, 0.04), 0.20, 0.085)
        bench.block("timber-light", size, (0, (i - 1) * 0.205, 0.68), bevel=0.02)
    bench.block("timber", (0.16, 0.08, 0.20), (-0.60, -0.36, 0.56), bevel=0.02)
    bench.add(kit.tube([Vector((-0.70, -0.42, 0.64)), Vector((-0.50, -0.42, 0.64))], [0.014] * 2, 6), "stone-deep")
    # What they're making: a stool with two legs so far, a saw, a mallet, shavings.
    bench.block("path", (0.34, 0.30, 0.05), (0.40, 0.05, 0.765), (0, 0, 14), 0.02)
    for x, y in ((0.30, -0.04), (0.50, 0.12)):
        bench.beam("path-dark", (x, y, 0.80), (x + 0.02, y, 1.02), 0.045, 0.014)
    bench.block("stone", (0.42, 0.012, 0.10), (-0.18, -0.10, 0.765), (0, 0, 8), 0.0)
    bench.block("timber", (0.11, 0.035, 0.13), (-0.43, -0.13, 0.765), (0, 0, 8), 0.012)
    bench.beam("timber-light", (-0.30, 0.18, 0.795), (0.02, 0.14, 0.795), 0.035, 0.01)
    bench.block("timber-dark", (0.09, 0.17, 0.09), (0.03, 0.14, 0.765), (0, 0, -7), 0.015)
    for _ in range(9):
        curl = kit.tube([Vector((0, 0, 0)), Vector((0.03, 0.01, 0.03)), Vector((0.06, 0, 0.005))], [0.012] * 3, 4)
        spot = put(draw.uniform(-0.6, 0.7), draw.uniform(-0.75, -0.3), 0.012, draw.uniform(0, 360))
        bench.add(curl, "wall_lit", spot, lods=(0,))
    bench.finish(folder)


if __name__ == "__main__":
    into = kit.start()
    chosen = sys.argv[sys.argv.index("--") + 2 :]
    for make in (storehouse, workshop, bakery, drying_rack, clay_jars, anvil, grindstone, workbench):
        if not chosen or make.__name__ in chosen:
            make(into)

"""A first look at the next era: one house, one workshop and one person. Only for a picture.

blender --background --factory-startup --python ideas/renaissance.py -- <folder> [house] [workshop] [adult]

Nothing here is in the game. It shows how the Renaissance could look in the same hand: straight
walls, round arches, cut stone at the corners and tiled roofs, and still rounded and a bit uneven.
"""

import math
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent.parent / "models"))
import kit
import people

TILES = ("clay", "clay", "clay-light", "orange", "clay-warm", "clay-dark")
PALE = ("stone-light", "stone-light", "stone")


def facing(x: float, y: float, z: float, turn: float) -> Matrix:
    """A place on a wall. Its -y looks out, turned by `turn` degrees."""
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(turn), 4, "Z")


def prism(points: list, deep: float) -> bmesh.types.BMesh:
    """A flat outline in x and z, `deep` thick, its front at y = 0."""
    part = bmesh.new()
    front = [part.verts.new((x, 0.0, z)) for x, z in points]
    back = [part.verts.new((x, deep, z)) for x, z in points]
    part.faces.new(front)
    part.faces.new(reversed(back))
    for i in range(len(points)):
        j = (i + 1) % len(points)
        part.faces.new((front[i], back[i], back[j], front[j]))
    part.verts.layers.float.new("boxy")  # its big faces stay flat
    return part


def arc(radius: float, high: float, steps: int) -> list:
    """From the right to the left over a round arch that starts `high` up."""
    turns = [math.pi * i / steps for i in range(steps + 1)]
    return [(radius * math.cos(turn), high + radius * math.sin(turn)) for turn in turns]


def arch_stones(thing: kit.Building, at: Matrix, radius: float, high: float, wide=0.17, deep=0.12, foot=0.0) -> None:
    """Cut stones round an arch, with a bigger one at the top, and posts below."""
    count = max(round(math.pi * radius / 0.20) | 1, 7)
    for i in range(count):
        turn = math.pi * (i + 0.5) / count
        key = i == count // 2
        size = (math.pi * (radius + wide / 2) / count * 0.97, deep + 0.05 * key, wide + 0.07 * key)
        way = Matrix.Rotation(math.pi / 2 - turn, 4, "Y")
        spot = Matrix.Translation((radius * math.cos(turn), -deep / 2 + 0.03, high + radius * math.sin(turn)))
        thing.box(thing.random.choice(PALE), size, at @ spot @ way, 0.022, lods=(0, 1) if not key else None)
    if high > foot:
        rows = max(round((high - foot) / 0.30), 1)
        for side in (-1, 1):
            for i in range(rows):
                tall = (high - foot) / rows
                size = (wide + (0.06 if i % 2 else 0.0), deep, tall * 0.97)
                spot = Matrix.Translation((side * (radius + wide / 2), -deep / 2 + 0.03, foot + i * tall))
                thing.box(thing.random.choice(PALE), size, at @ spot, 0.022, lods=(0, 1))


def corners(thing: kit.Building, half: Vector, low: float, high: float) -> None:
    """Cut stones up every corner, long and short by turns."""
    rows = round((high - low) / 0.30)
    tall = (high - low) / rows
    for sx in (-1, 1):
        for sy in (-1, 1):
            for i in range(rows):
                a, b = (0.52, 0.34) if i % 2 else (0.34, 0.52)
                at = (sx * (half.x - a / 2 + 0.05), sy * (half.y - b / 2 + 0.05), low + i * tall)
                turn = (0, 0, thing.random.uniform(-1.2, 1.2))
                thing.block(thing.random.choice(PALE), (a, b, tall * 0.965), at, turn, 0.035)


def ledge(thing: kit.Building, half: Vector, z: float, tall: float, out: float) -> None:
    """A band of stone all round."""
    thing.block("stone-light", ((half.x + out) * 2, (half.y + out) * 2, tall), (0, 0, z), bevel=0.035)


def window(thing: kit.Building, at: Matrix, wide: float, tall: float, shutters: str, flowers=False) -> None:
    """A tall window with a round top, small panes, a stone frame and shutters. `at` is its sill."""
    radius, high = wide / 2, tall - wide / 2
    outline = [(-radius, 0.0), (radius, 0.0), *arc(radius, high, 8)[0:]]
    thing.add(prism(outline, 0.05), "lamplight", at @ Matrix.Translation((0, -0.02, 0)))
    for x in (-radius / 3, radius / 3):
        top = high + math.sqrt(radius**2 - x**2)
        thing.box("dark_wood", (0.022, 0.03, top), at @ Matrix.Translation((x, -0.03, 0)), 0.004, lods=(0,))
    for i in range(1, 4):
        z = high * i / 3
        thing.box("dark_wood", (wide, 0.03, 0.022), at @ Matrix.Translation((0, -0.03, z)), 0.004, lods=(0,))
    arch_stones(thing, at, radius, high, 0.11, 0.11)
    thing.box("stone-light", (wide + 0.42, 0.24, 0.09), at @ Matrix.Translation((0, -0.07, -0.09)), 0.025)
    for side in (-1, 1):
        # Open, and a little off the wall.
        fold = Matrix.Translation((side * (radius + 0.12), -0.09, 0.0)) @ Matrix.Rotation(side * 0.10, 4, "Z")
        for i in range(3):
            board = Matrix.Translation((side * (0.06 + 0.115 * i), 0, 0.02))
            thing.box(shutters, (0.105, 0.04, high + 0.10 - 0.05 * i), at @ fold @ board, 0.012, lods=(0, 1))
        for z in (0.16, high - 0.14):
            bar = Matrix.Translation((side * 0.17, -0.03, z))
            thing.box(shutters + "-dark", (0.32, 0.03, 0.05), at @ fold @ bar, 0.008, lods=(0,))
    if flowers:
        thing.box("clay", (wide + 0.16, 0.17, 0.13), at @ Matrix.Translation((0, -0.22, 0.0)), 0.03)
        draw = thing.random
        for i in range(9):
            x = (i / 8 - 0.5) * (wide + 0.06)
            spot = at @ Matrix.Translation((x, -0.22 + draw.uniform(-0.05, 0.05), 0.15 + draw.uniform(0, 0.04)))
            thing.add(kit.blob(0.065, 0.9, 0.3, 1, i), "green", spot, lods=(0, 1))
            spot = spot @ Matrix.Translation((draw.uniform(-0.03, 0.03), -0.04, 0.05))
            thing.add(kit.blob(0.034, 0.9, 0.2, 1, i), draw.choice(["clothes_warm", "snow"]), spot, lods=(0,))


def tiled_roof(thing: kit.Building, half: Vector, low: float, slope: float) -> float:
    """A roof with four sides and rows of round tiles. Returns how high its ridge is."""
    draw = thing.random
    rise = half.y * slope
    ridge = half.x - half.y  # half its length
    corner = [Vector((sx * half.x, sy * half.y, low)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    ends = [Vector((-ridge, 0, low + rise)), Vector((ridge, 0, low + rise))]
    body = bmesh.new()
    foot, top = [body.verts.new(at) for at in corner], [body.verts.new(at) for at in ends]
    for face in ((0, 1, 5, 4), (1, 2, 5), (2, 3, 4, 5), (3, 0, 4), (3, 2, 1, 0)):
        body.faces.new([(foot + top)[i] for i in face])
    thing.add(body, "clay-dark", lods=(0, 1, 2))
    long = math.sqrt(half.y**2 + rise**2)
    lean = math.atan2(rise, half.y)
    for turn, wide, flat in ((0, half.x, ridge), (90, half.y, 0.0), (180, half.x, ridge), (270, half.y, 0.0)):
        reach = half.y if turn % 180 == 0 else half.x
        side = Matrix.Rotation(math.radians(turn), 4, "Z") @ Matrix.Translation((0, -reach, low))
        side = side @ Matrix.Rotation(lean, 4, "X")
        for level, across, along in ((0, 0.235, 0.36), (1, 0.52, 0.80)):
            rows = math.ceil(long / along)
            for row in range(rows):
                up = row * along
                here = wide + (flat - wide) * min((up + along * 0.4) / long, 1.0)
                count = max(round(2 * here / across), 1)
                for i in range(count):
                    x = (i + 0.5) / count * 2 * here - here
                    fat = across * 0.56
                    line = [Vector((0, -0.07, 0)), Vector((0, min(along * 1.12, long - up), 0.0))]
                    tile = kit.tube(line, [fat, fat * 0.84], 7 if level == 0 else 5)
                    for vert in tile.verts:
                        vert.co.z = max(vert.co.z, -0.02) * 0.72
                    spot = Matrix.Translation((x + draw.uniform(-0.012, 0.012), up, 0.045 - 0.02 * level))
                    spin = Matrix.Rotation(draw.uniform(-0.035, 0.035), 4, "Z") @ Matrix.Rotation(-0.05, 4, "X")
                    thing.add(tile, draw.choice(TILES), side @ spot @ spin, lods=(level,))
    lines = [(corner[0], ends[0]), (corner[1], ends[1]), (corner[2], ends[1]), (corner[3], ends[0]), tuple(ends)]
    for a, b in lines:
        count = max(round((b - a).length / 0.34), 1)
        for i in range(count):
            p, q = a.lerp(b, i / count), a.lerp(b, (i + 1.12) / count)
            lift = Vector((0, 0, 0.07))
            thing.add(kit.tube([p + lift, q + lift], [0.135, 0.115], 8), draw.choice(TILES[:4]), lods=(0, 1))
    return low + rise


def chimney(thing: kit.Building, x: float, y: float, low: float, high: float) -> None:
    thing.block("wall_lit", (0.52, 0.52, high - low), (x, y, low), bevel=0.04)
    thing.block("stone-light", (0.68, 0.68, 0.12), (x, y, high - 0.02), bevel=0.03)
    for sx in (-1, 1):
        for sy in (-1, 1):
            thing.block("stone", (0.13, 0.13, 0.22), (x + sx * 0.2, y + sy * 0.2, high + 0.09), bevel=0.02, lods=(0, 1))
    for turn in (0, 90, 180, 270):
        cap = prism([(-0.40, 0.0), (0.40, 0.0), (0.0, 0.26)], 0.40)
        for vert in cap.verts:
            if vert.co.z > 0.1:
                vert.co.y = 0.40
        thing.add(cap, "clay", facing(x, y, high + 0.30, turn) @ Matrix.Translation((0, -0.40, 0)))
    thing.spot("smoke", (x, y, high + 0.45))


def baluster(thing: kit.Building, at: Vector, tall: float) -> None:
    shape = [(0.036, 0.0), (0.028, 0.10), (0.060, 0.30), (0.028, 0.72), (0.040, 0.90), (0.036, 1.0)]
    small = kit.turned([(r, z * tall) for r, z in shape], 8)
    thing.add(small, "stone-light", Matrix.Translation(at), lods=(0, 1))


def door(thing: kit.Building, at: Matrix, wide: float, tall: float, paint: str) -> None:
    """Two leaves under a round light, up one step."""
    radius, high = wide / 2, tall - wide / 2
    half_disc = [(-radius, high), (radius, high), *arc(radius, high, 10)[1:-1]]
    thing.add(prism(half_disc, 0.05), "lamplight", at @ Matrix.Translation((0, -0.02, 0)))
    for turn in (45, 90, 135):
        way = Matrix.Translation((0, -0.03, high)) @ Matrix.Rotation(math.radians(90 - turn), 4, "Y")
        thing.box("dark_wood", (0.025, 0.03, radius), at @ way, 0.004, lods=(0,))
    thing.box("dark_wood", (wide, 0.09, 0.07), at @ Matrix.Translation((0, -0.03, high - 0.03)), 0.015)
    for side in (-1, 1):
        leaf = Matrix.Translation((side * wide / 4, -0.03, 0))
        thing.box(paint, (wide / 2 - 0.02, 0.07, high - 0.03), at @ leaf, 0.015)
        for z, h in ((0.12, 0.42), (0.62, high - 0.80)):
            panel = Matrix.Translation((side * wide / 4, -0.075, z))
            thing.box(paint + "-light", (wide / 2 - 0.16, 0.03, h), at @ panel, 0.014, lods=(0, 1))
        knob = Matrix.Translation((side * 0.06, -0.10, 0.62))
        thing.add(kit.blob(0.030, 1.0, 0.0, 1), "lamplight", at @ knob, lods=(0,))
    arch_stones(thing, at, radius, high, 0.19, 0.15)


def house(folder: str) -> None:
    home = kit.Building("house", seed=1503, part="walls")
    draw = home.random
    half = Vector((2.55, 2.15))
    home.block("stone", (half.x * 2 + 0.16, half.y * 2 + 0.16, 0.36), (0, 0, 0), bevel=0.05)
    home.block("path-light", (half.x * 2, half.y * 2, 1.95), (0, 0, 0.30), bevel=0.05)
    home.block("wall_lit", (half.x * 2, half.y * 2, 1.90), (0, 0, 2.20), bevel=0.05)
    corners(home, half, 0.34, 2.14)
    corners(home, half, 2.30, 4.00)
    ledge(home, half, 2.12, 0.16, 0.09)
    ledge(home, half, 3.98, 0.13, 0.12)
    # The door, its step, and a balcony over it.
    front = -half.y
    home.block("stone-light", (1.7, 0.55, 0.17), (0, front - 0.32, 0), bevel=0.05)
    home.block("stone-light", (1.35, 0.34, 0.33), (0, front - 0.20, 0), bevel=0.05)
    door(home, facing(0, front, 0.33, 0), 0.86, 1.58, "clothes_cool")
    home.spot("door", (0, front - 0.6, 0))
    home.block("stone-light", (1.75, 0.62, 0.12), (0, front - 0.31, 2.14), bevel=0.04)
    for x in (-0.68, 0.68):
        home.block("stone", (0.16, 0.42, 0.24), (x, front - 0.20, 1.92), (0, 0, 0), 0.05)
    for i in range(7):
        baluster(home, Vector((-0.76 + i * 0.253, front - 0.54, 2.26)), 0.40)
    for x in (-0.80, 0.80):
        for y in (front - 0.36, front - 0.18):
            baluster(home, Vector((x, y, 2.26)), 0.40)
        home.beam("stone-light", (x, front - 0.60, 2.70), (x, front, 2.70), 0.09, 0.02)
    home.beam("stone-light", (-0.86, front - 0.55, 2.70), (0.86, front - 0.55, 2.70), 0.10, 0.02)
    window(home, facing(0, front, 2.30, 0), 0.62, 1.34, "clothes_cool")
    for x in (-1.62, 1.62):
        window(home, facing(x, front, 2.72, 0), 0.52, 0.94, "clothes_cool", flowers=True)
        window(home, facing(x, front, 0.98, 0), 0.52, 0.86, "clothes_cool")
    for turn, x in ((90, half.x), (-90, -half.x)):
        for y in (-0.95, 0.85):
            window(home, facing(x, y, 2.72, turn), 0.50, 0.92, "clothes_cool", flowers=y < 0)
        window(home, facing(x, -0.95, 0.98, turn), 0.50, 0.84, "clothes_cool")
    # A sundial on the wall.
    dial = facing(half.x, 0.55, 1.45, 90)
    home.add(
        kit.turned([(0.40, 0.0), (0.40, 0.05), (0.36, 0.07)], 20), "snow", dial @ Matrix.Rotation(math.pi / 2, 4, "X")
    )
    ring = [Vector((0.40 * math.cos(a), -0.06, 0.40 * math.sin(a))) for a in (math.tau * i / 24 for i in range(25))]
    home.add(kit.tube(ring, [0.035] * 25, 6), "clothes_warm", dial, lods=(0, 1))
    for i in range(7):
        ray = dial @ Matrix.Rotation(math.radians(90 + 30 * i), 4, "Y") @ Matrix.Translation((0, -0.085, 0.20))
        home.box("dark_wood", (0.022, 0.02, 0.12), ray, 0.004, lods=(0,))
    home.add(kit.tube([Vector((0, -0.05, 0.04)), Vector((0.03, -0.26, -0.10))], [0.018, 0.012], 5), "dark_wood", dial)
    # Ivy in one corner.
    for _ in range(60):
        up = draw.random() ** 1.3
        x = -half.x + 0.08 + abs(draw.gauss(0, 0.30)) * (1.15 - up)
        spot = Matrix.Translation((x, front - 0.10, 0.35 + up * 2.3))
        home.add(
            kit.blob(draw.uniform(0.07, 0.13), 0.7, 0.35, 1, draw.random() * 9),
            draw.choice(["green", "green-dark", "green-light"]),
            spot,
            lods=(0, 1),
        )
    home.part("roof")
    tiled_roof(home, half + Vector((0.42, 0.42)), 4.06, 0.66)
    chimney(home, 1.15, 0.75, 4.3, 5.95)
    home.spot("light", (0.72, front - 0.3, 1.75))
    home.finish(folder, wobble, (60000, 9000, 2500), drop=(0.02, 0.08))


def wobble(at: Vector) -> Vector:
    """Straight, but built by hand."""
    x, y, z = at
    return Vector(
        (x + 0.020 * math.sin(z * 1.3 + 0.6), y + 0.014 * math.sin(z * 1.1 + x * 0.5), z + 0.014 * math.sin(x * 1.1))
    )


def press(shop: kit.Building, at: Matrix) -> None:
    """A press for books: a heavy frame, a wooden screw with a long bar, and a table that slides."""

    def box(paint, size, spot, bevel=0.03, turn=0.0, lods=None):
        shop.box(paint, size, at @ Matrix.Translation(spot) @ Matrix.Rotation(turn, 4, "Z"), bevel, lods=lods)

    for x in (-0.42, 0.42):
        box("timber", (0.17, 0.22, 1.62), (x, 0, 0))
        box("timber-dark", (0.22, 0.62, 0.13), (x, 0, 0))
    box("timber-dark", (1.10, 0.27, 0.22), (0, 0, 1.44))
    box("timber", (0.86, 0.22, 0.13), (0, 0, 1.02))
    turns = [
        Vector((0.075 * math.cos(a), 0.075 * math.sin(a), 0.98 + a * 0.0135)) for a in (i * 0.6 for i in range(56))
    ]
    shop.add(kit.turned([(0.065, 0.80), (0.065, 1.46)], 10), "timber-light", at)
    shop.add(kit.tube(turns, [0.017] * len(turns), 4), "path-dark", at, lods=(0,))
    shop.add(kit.tube([Vector((-0.1, 0.05, 0.94)), Vector((0.62, -0.42, 0.97))], [0.030, 0.024], 7), "timber-light", at)
    box("dark_wood", (0.50, 0.46, 0.10), (0, 0, 0.72))
    box("timber-light", (0.66, 1.45, 0.09), (0, -0.12, 0.52))
    for y in (-0.72, 0.48):
        for x in (-0.24, 0.24):
            box("timber", (0.09, 0.09, 0.54), (x, y, 0), 0.02)
    box("path-light", (0.44, 0.52, 0.025), (0, -0.50, 0.61), 0.004)
    for row in range(7):
        box("dark_wood", (0.32, 0.018, 0.006), (0, -0.70 + row * 0.065, 0.634), 0.001, lods=(0,))


def workshop(folder: str) -> None:
    shop = kit.Building("workshop", seed=1440, part="walls")
    draw = shop.random
    half = Vector((3.05, 2.25))
    front, floor, spring, top = -half.y, 0.20, 1.46, 2.52
    shop.block("stone", (half.x * 2 + 0.22, half.y * 2 + 0.22, floor), (0, 0, 0), bevel=0.05)
    for i in range(6):
        for j in range(3):
            tone = draw.choice(["clay-light", "path-light", "clay-light"])
            shop.block(tone, (0.96, 0.96, 0.03), (-2.5 + i, -1.25 + j * 1.0, floor - 0.005), bevel=0.012, lods=(0,))
    # Walls behind and at the sides, with an arch in each side.
    shop.block("path-light", (half.x * 2, 0.26, top - floor), (0, half.y - 0.13, floor), bevel=0.04)
    for side in (-1, 1):
        shop.block(
            "path-light", (0.26, half.y * 1.0, top - floor), (side * (half.x - 0.13), half.y / 2, floor), bevel=0.04
        )
    pitch = (half.x * 2 - 0.34) / 3
    radius = pitch / 2 - 0.17

    def arcade(at: Matrix, count: int) -> None:
        for i in range(count):
            cx = (i - (count - 1) / 2) * pitch
            bow = arc(radius, spring, 14)
            wide = pitch / 2
            wall = [(wide, spring), (wide, top), (-wide, top), (-wide, spring), *reversed(bow)]
            shop.add(prism(wall, 0.28), "path-light", at @ Matrix.Translation((cx, 0, 0)), tone=0.5)
            arch_stones(shop, at @ Matrix.Translation((cx, 0, 0)), radius, spring, 0.15, 0.09, foot=spring)
        for i in range(count + 1):
            x = (i - count / 2) * pitch
            pillar = [
                (0.19, 0.0),
                (0.19, 0.10),
                (0.145, 0.16),
                (0.135, spring - floor - 0.22),
                (0.15, spring - floor - 0.20),
            ]
            shop.add(kit.turned(pillar, 14), "stone-light", at @ Matrix.Translation((x, 0.14, floor)))
            shop.box("stone-light", (0.40, 0.38, 0.17), at @ Matrix.Translation((x, 0.14, spring - 0.17)), 0.04)
            shop.box("stone", (0.42, 0.42, 0.10), at @ Matrix.Translation((x, 0.14, floor - 0.01)), 0.03)

    arcade(facing(0, front, 0, 0), 3)
    for side in (-1, 1):
        arcade(facing(side * half.x, front + pitch / 2 + 0.14, 0, side * 90), 1)
    shop.box("timber", (half.x * 2 - 0.3, half.y * 2 - 0.3, 0.10), Matrix.Translation((0, 0, top - 0.12)), 0.02)
    ledge(shop, half, top - 0.02, 0.15, 0.09)
    shop.block("wall_lit", (half.x * 2, half.y * 2, 1.05), (0, 0, top + 0.10), bevel=0.05)
    corners(shop, half, top + 0.13, top + 1.10)
    ledge(shop, half, top + 1.10, 0.12, 0.11)
    for i in range(3):
        window(shop, facing((i - 1) * pitch, front, top + 0.27, 0), 0.56, 0.72, "green")
    for side in (-1, 1):
        for y in (-0.9, 0.9):
            window(shop, facing(side * half.x, y, top + 0.27, side * 90), 0.50, 0.68, "green")
    press(shop, facing(0.05, 0.10, floor, 0))
    # Pages on a line to dry, right under the arches at the left.
    line = [Vector((-2.75, -0.30, 1.86)), Vector((-1.9, -0.32, 1.76)), Vector((-1.05, -0.30, 1.86))]
    shop.add(kit.tube(line, [0.012] * 3, 4), "path-dark", lods=(0, 1))
    for i in range(5):
        x = -2.55 + i * 0.33
        z = 1.86 - 0.095 * (1 - ((x + 1.9) / 0.85) ** 2)
        shop.block(
            "snow", (0.25, 0.014, 0.34), (x, -0.31, z - 0.34), (draw.uniform(-5, 5), 0, draw.uniform(-6, 6)), 0.004
        )
        for row in range(4):
            shop.block("stone-dark", (0.17, 0.006, 0.014), (x, -0.327, z - 0.10 - row * 0.05), bevel=0.001, lods=(0,))
    # A desk with books, and a globe.
    shop.block("timber", (1.15, 0.62, 0.09), (1.95, 0.55, floor + 0.62), bevel=0.02)
    for x in (1.48, 2.42):
        for y in (0.33, 0.77):
            shop.block("timber-dark", (0.09, 0.09, 0.62), (x, y, floor), bevel=0.02)
    z = floor + 0.71
    for i, paint in enumerate(("clothes_warm", "clothes_cool", "green", "clothes_warm-dark")):
        shop.block(
            paint, (0.36, 0.26, 0.075), (1.68, 0.60, z + i * 0.078), (0, 0, draw.uniform(-14, 14)), 0.012, lods=(0, 1)
        )
        shop.block("snow", (0.33, 0.265, 0.045), (1.685, 0.59, z + 0.015 + i * 0.078), (0, 0, 0), 0.004, lods=(0,))
    shop.add(
        kit.turned([(0.12, 0.0), (0.10, 0.03), (0.025, 0.06), (0.025, 0.14)], 10),
        "dark_wood",
        Matrix.Translation((2.25, 0.55, z)),
    )
    shop.add(kit.blob(0.17, 1.0, 0.0, 2), "clothes_cool-light", Matrix.Translation((2.25, 0.55, z + 0.29)))
    for i in range(5):
        land = Vector((math.cos(i * 1.9) * 0.135, math.sin(i * 1.9) * 0.135, 0.06 * math.sin(i * 2.7)))
        shop.add(
            kit.blob(0.065, 0.8, 0.3, 1, i),
            "green-light",
            Matrix.Translation(Vector((2.25, 0.55, z + 0.29)) + land),
            lods=(0,),
        )
    hoop = [
        Vector((0.215 * math.cos(a), 0.07 * math.sin(a), 0.205 * math.sin(a)))
        for a in (math.tau * i / 20 for i in range(21))
    ]
    shop.add(kit.tube(hoop, [0.014] * 21, 5), "lamplight", Matrix.Translation((2.25, 0.55, z + 0.29)), lods=(0, 1))
    # The sign: a cog.
    x, y, high = half.x + 0.02, front - 0.45, 2.20
    shop.beam(
        "dark_wood",
        (half.x - 0.25, front + 0.05, high + 0.34),
        (half.x - 0.25, front - 0.85, high + 0.36),
        0.055,
        0.012,
    )
    cog = facing(half.x - 0.25, y, high - 0.10, 90) @ Matrix.Rotation(math.pi / 2, 4, "X")
    shop.add(kit.turned([(0.235, -0.03), (0.235, 0.03)], 20), "lamplight-dark", cog)
    for i in range(10):
        tooth = cog @ Matrix.Rotation(math.tau * i / 10, 4, "Z") @ Matrix.Translation((0.25, 0, -0.03))
        shop.box("lamplight-dark", (0.11, 0.075, 0.06), tooth, 0.012)
    shop.add(kit.turned([(0.10, -0.045), (0.10, 0.045)], 14), "dark_wood", cog)
    for dy in (-0.12, 0.12):
        shop.beam(
            "stone-deep",
            (half.x - 0.25, y + dy, high + 0.10),
            (half.x - 0.25, y + dy, high + 0.34),
            0.018,
            0.003,
            lods=(0,),
        )
    shop.part("roof")
    tiled_roof(shop, half + Vector((0.42, 0.42)), top + 1.19, 0.58)
    chimney(shop, -1.6, 0.8, top + 1.4, 5.45)
    for name, spot in (("work", (0.05, -0.95, floor)), ("work_2", (1.95, -0.05, floor))):
        shop.spot(name.split("_")[0], spot, 180)
    shop.finish(folder, wobble, (80000, 12000, 3000), drop=(0.02, 0.08))


def adult(folder: str) -> None:
    """Somebody from that time, on today's body, so every movement fits."""
    who = kit.Building("adult", seed=9)
    who.bones = {name: (Vector(at), parent) for name, (at, parent) in people.BONES.items()}
    people.body(who)
    people.lids(who)
    # No rolled sleeves, boots with cuffs or scarf: those are today's.
    who.part("doublet")
    who.bone = people.cloth_bone

    def cut(z: float) -> float:
        return people.tunic_radius(max(z, 0.40)) + 0.012 + 0.030 * kit.smoothstep(0.44, 0.36, z)

    people.cloth(who, "own_top", cut, [0.352, 0.345, 0.36, 0.39, *people.UPPER[1:]], lambda angle, z: 0.0)
    for k in range(-1, 2):
        # Seams, and a row of buttons.
        line = [
            Vector((k * 0.062, -0.158 + abs(k) * 0.012, 0.44)),
            Vector((k * 0.066, -0.166 + abs(k) * 0.012, 0.54)),
            Vector((k * 0.045, -0.128, 0.64)),
        ]
        who.add(kit.tube(line, [0.007] * 3, 5), "own_accent" if k else "own_top-dark", lods=(0,))
    for i in range(5):
        z = 0.455 + i * 0.042
        y = -(people.tunic_radius(z) + 0.018) * people.FLAT
        who.add(kit.blob(0.012, 1.0, 0.0, 1), "lamplight", Matrix.Translation((0, y, z)), lods=(0,))
    who.bone = "spine"
    who.add(people.hoop(0.186, 0.428, 0.018, 1.0), "dark_wood")
    who.block("lamplight", (0.05, 0.02, 0.045), (0, -0.176, 0.405), bevel=0.008)
    who.part("breeches")
    for side, name in people.SIDES.items():
        who.bone = f"leg_{name}"
        # Wide ones to the knee, with bright strips.
        for k in range(12):
            a = math.tau * k / 12
            line = [
                Vector((math.cos(a) * r, math.sin(a) * r, z))
                for r, z in ((0.070, 0.355), (0.104, 0.30), (0.106, 0.245), (0.066, 0.195))
            ]
            who.add(
                kit.tube(line, [0.016, 0.031, 0.031, 0.016], 6),
                "own_top" if k % 2 else "own_accent",
                people.put(side * 0.082, 0, 0),
                lods=(0, 1),
            )
        who.add(
            kit.turned([(0.066, 0.19), (0.092, 0.25), (0.090, 0.31), (0.066, 0.36)], 12),
            "own_top-dark",
            people.put(side * 0.082, 0, 0),
        )
        who.add(
            kit.turned([(0.064, 0.178), (0.078, 0.186), (0.064, 0.20)], 12),
            "own_accent-dark",
            people.put(side * 0.082, 0, 0),
        )
    who.part("puffs")
    for name in people.SIDES.values():
        shoulder, elbow, hand = (Vector(people.BONES[f"{joint}_{name}"][0]) for joint in ("arm", "fore", "wrist"))
        way = (elbow - shoulder).normalized()
        turn = Matrix.Translation(shoulder - way * 0.012) @ way.to_track_quat("Z", "Y").to_matrix().to_4x4()
        who.bone = f"arm_{name}"
        for k in range(12):
            a = math.tau * k / 12
            line = [
                Vector((math.cos(a) * r, math.sin(a) * r, z))
                for r, z in ((0.040, -0.040), (0.074, 0.00), (0.080, 0.052), (0.052, 0.104))
            ]
            who.add(
                kit.tube(line, [0.014, 0.023, 0.024, 0.014], 6), "own_top" if k % 2 else "own_accent", turn, lods=(0, 1)
            )
        who.bone = f"fore_{name}"
        end = elbow.lerp(hand, 0.78)
        who.add(kit.blob(0.054, 1.0, 0.0, 1), "own_top", Matrix.Translation(elbow), tone=0.55)
        who.add(kit.tube([elbow, elbow.lerp(end, 0.5), end], [0.052, 0.046, 0.044], 8), "own_top", tone=0.55)
        frill = [end + (hand - elbow).normalized() * d for d in (-0.008, 0.012, 0.022)]
        who.add(kit.tube(frill, [0.045, 0.062, 0.050], 10), "snow")
    who.part("collar")
    who.bone = "spine"
    ruff = people.hoop(0.118, 0.676, 0.026, 0.7, 0.0, 40, 6)
    for vert in ruff.verts:
        a = math.atan2(vert.co.y, vert.co.x)
        vert.co.z += 0.012 * math.sin(a * 13)
    who.add(ruff, "snow", tone=0.8)
    who.part("half_cape")
    who.bone = people.hanging

    def hem(angle: float) -> float:
        return 0.64 - 0.27 * kit.smoothstep(-0.10, 0.45, math.sin(angle + 0.5))

    people.mantle(who, "own_accent-dark", 0.120, hem)
    who.part("beret")
    who.bone = "neck"
    lean = Matrix.Translation(people.HEAD + Vector((0.0, 0.02, 0.095))) @ Matrix.Rotation(0.16, 4, "Y")
    who.add(people.hoop(0.206, 0.0, 0.024, 1.0), "own_top-dark", lean)
    top = kit.blob(1.0, 1.0, 0.05, 3, 2.0)
    for vert in top.verts:
        vert.co = Vector((vert.co.x * 0.272 + 0.030, vert.co.y * 0.258 + 0.01, max(vert.co.z, -0.3) * 0.082 + 0.052))
    who.add(top, "own_top", lean)
    plume = [
        Vector((-0.175, -0.06, 0.03)),
        Vector((-0.225, 0.01, 0.13)),
        Vector((-0.17, 0.12, 0.20)),
        Vector((-0.05, 0.23, 0.18)),
    ]
    fine = [
        plume[0].lerp(plume[1], t) if s == 0 else plume[1].lerp(plume[2], t) if s == 1 else plume[2].lerp(plume[3], t)
        for s in range(3)
        for t in (0, 0.5)
    ]
    who.add(kit.tube([*fine, plume[3]], [0.010, 0.024, 0.034, 0.038, 0.034, 0.024, 0.006], 7), "snow", lean, tone=0.9)
    who.add(kit.blob(0.026, 1.0, 0.0, 1), "lamplight", lean @ Matrix.Translation((-0.185, -0.08, 0.02)))
    people.haircuts(who, ("hair_long",))
    # Shoes instead of boots.
    who.part("body")
    gone = ("timber-light",)
    who.pieces = [
        p for p in who.pieces if not (p["part"] == "body" and p["paint"] in (*gone, "own_accent", "own_top-light"))
    ]
    who.finish(folder, budget=(60000, 9000, 2500), drop=(0.0, 0.0), levels=1)


if __name__ == "__main__":
    into = kit.start()
    chosen = sys.argv[sys.argv.index("--") + 2 :]
    for make in (house, workshop, adult):
        if not chosen or make.__name__ in chosen:
            make(into)

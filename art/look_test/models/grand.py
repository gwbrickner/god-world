"""The new and important buildings of the next era: stone arches, tall windows and fine doors.

blender --background --factory-startup --python models/grand.py -- <folder> [grand_house] [print_shop]
"""

import math
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import fine
import kit
import shell as parts

BUDGET = (50000, 12000, 2800)


def footing(thing: kit.Building, wide: float, deep: float, middle: float = 0.0) -> None:
    """Stone that goes on into the ground, for where it falls away under a big building."""
    thing.block("stone", (wide, deep, 0.41), (middle, 0, -0.37), bevel=0.0)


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
        thing.box(thing.random.choice(fine.CUT), size, at @ spot @ way, 0.022, lods=(0, 1) if not key else None)
    if high > foot:
        rows = max(round((high - foot) / 0.30), 1)
        for side in (-1, 1):
            for i in range(rows):
                tall = (high - foot) / rows
                size = (wide + (0.06 if i % 2 else 0.0), deep, tall * 0.97)
                spot = Matrix.Translation((side * (radius + wide / 2), -deep / 2 + 0.03, foot + i * tall))
                thing.box(thing.random.choice(fine.CUT), size, at @ spot, 0.022, lods=(0, 1))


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
                thing.block(thing.random.choice(fine.CUT), (a, b, tall * 0.965), at, turn, 0.035)


def ledge(thing: kit.Building, half: Vector, z: float, tall: float, out: float) -> None:
    """A band of stone all round."""
    thing.block("stone-light", ((half.x + out) * 2, (half.y + out) * 2, tall), (0, 0, z), bevel=0.035)


def tall_window(
    thing: kit.Building, at: Matrix, wide: float, tall: float, shutters: str, flowers=False, broad: float = 0.0
) -> None:
    """A window with a round top, leaded glass, a stone frame and shutters. `at` is its sill."""
    radius, high = wide / 2, tall - wide / 2
    outline = [(-radius, 0.0), (radius, 0.0), *arc(radius, high, 10)]
    fine.pane(thing, at @ Matrix.Translation((0, -0.02, 0)), wide, tall, outline)
    thing.box("wall_lit", (0.045, 0.05, tall - 0.02), at @ Matrix.Translation((0, -0.045, 0)), 0.008, lods=(0,))
    thing.box("wall_lit", (wide, 0.05, 0.045), at @ Matrix.Translation((0, -0.045, high - 0.02)), 0.008, lods=(0,))
    arch_stones(thing, at, radius, high, 0.11, 0.11)
    thing.box("stone-light", (wide + 0.36, 0.26, 0.09), at @ Matrix.Translation((0, -0.07, -0.09)), 0.025)
    broad = broad or wide * 0.5
    for side in (-1, 1) if shutters else ():
        fold = Matrix.Translation((side * (radius + 0.13), -0.075, 0.0)) @ Matrix.Rotation(side * 0.10, 4, "Z")
        where = at @ fold @ Matrix.Translation((side * broad / 2, 0, 0.0))
        fine.shutter(thing, where, broad, high + radius * 0.45, shutters)
    if flowers:
        fine.flower_box(thing, at, wide + 0.10)


def hip_roof(thing: kit.Building, half: Vector, low: float, slope: float, rounded=0.02) -> float:
    """A roof with four sides, tiled like the homes. Returns how high its ridge is. `rounded` is
    for the rafter ends."""
    rise = half.y * slope
    ridge = half.x - half.y  # half its length
    corner = [Vector((sx * half.x, sy * half.y, low)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    ends = [Vector((-ridge, 0, low + rise)), Vector((ridge, 0, low + rise))]
    for paint, lift, lods in (("timber-dark", 0.0, (0, 1)), (fine.TILES[0], 0.08, (2,))):
        body = bmesh.new()
        up = Vector((0, 0, lift))
        foot, top = [body.verts.new(at + up) for at in corner], [body.verts.new(at + up) for at in ends]
        for face in ((0, 1, 5, 4), (1, 2, 5), (2, 3, 4, 5), (3, 0, 4), (3, 2, 1, 0)):
            body.faces.new([(foot + top)[i] for i in face])
        thing.add(body, paint, lods=lods)
    long, lean = math.hypot(half.y, rise), math.atan2(rise, half.y)
    for turn, wide, flat in ((0, half.x, ridge), (90, half.y, 0.0), (180, half.x, ridge), (270, half.y, 0.0)):
        out = half.y if turn % 180 == 0 else half.x
        side = Matrix.Rotation(math.radians(turn), 4, "Z") @ Matrix.Translation((0, -out, low))
        side = side @ Matrix.Rotation(lean, 4, "X") @ Matrix.Translation((0, -0.04, 0.0))
        back = side.inverted()

        def over_the_hip(at: Vector, back=back, wide=wide, flat=flat) -> bool:
            at = back @ at
            return abs(at.x) > wide + (flat - wide) * at.y / long + 0.02

        fine.tiled(thing, side, wide * 2 + 0.04, long, over_the_hip)
        # Rafter ends under the eaves, as on the homes.
        count = round(wide * 2 / 0.52)
        for i in range(count):
            x = (i + 0.5) / count * (wide * 2 - 0.5) - wide + 0.25
            spot = Matrix.Rotation(math.radians(turn), 4, "Z") @ Matrix.Translation((x, -out + 0.24, low - 0.12))
            thing.box("timber", (0.10, 0.42, 0.12), spot, rounded, lods=(0,))
    lift = Vector((0, 0, 0.10))
    for a, b in ((corner[0], ends[0]), (corner[1], ends[1]), (corner[2], ends[1]), (corner[3], ends[0]), tuple(ends)):
        fine.ridge_tiles(thing, a + lift, b + lift, 0.13)
    for end in ends:
        ball = kit.turned([(0.07, 0.0), (0.05, 0.10), (0.11, 0.20), (0.10, 0.30), (0.03, 0.40), (0.0, 0.48)], 10)
        thing.add(ball, "clay", Matrix.Translation(end + lift), lods=(0, 1))
    return low + rise


def stack(thing: kit.Building, x: float, y: float, low: float, high: float) -> None:
    """The homes' brick chimney, on a roof with four sides."""
    fine.chimney(thing, parts.Shell(ridge=high - 0.9), x, y, foot=low)


def fine_door(thing: kit.Building, at: Matrix, wide: float, tall: float, paint: str) -> None:
    """Two leaves with panels under a half round window, in cut stones."""
    radius, high = wide / 2, tall - wide / 2
    half_disc = [(radius, 0.0), *arc(radius, 0.0, 12)[1:-1], (-radius, 0.0)]
    light = at @ Matrix.Translation((0, -0.02, high))
    fine.pane(thing, light, wide, radius, half_disc, 0.09)
    for turn in (45, 90, 135):
        way = Matrix.Translation((0, -0.045, 0)) @ Matrix.Rotation(math.radians(90 - turn), 4, "Y")
        thing.box("wall_lit", (0.03, 0.04, radius), light @ way, 0.006, lods=(0,))
    thing.box("timber", (wide, 0.12, 0.08), at @ Matrix.Translation((0, -0.03, high - 0.04)), 0.015)
    for side in (-1, 1):
        leaf = Matrix.Translation((side * wide / 4, -0.03, 0))
        thing.box(paint, (wide / 2 - 0.015, 0.07, high - 0.03), at @ leaf, 0.015)
        for z, h in ((0.10, 0.36), (0.54, high - 0.68)):
            panel = Matrix.Translation((side * wide / 4, -0.075, z))
            thing.box(paint + "-dark", (wide / 2 - 0.10, 0.02, h + 0.05), at @ panel, 0.008, lods=(0,))
            inner = Matrix.Translation((side * wide / 4, -0.090, z + 0.03))
            thing.box(paint + "-light", (wide / 2 - 0.17, 0.02, h - 0.01), at @ inner, 0.009, lods=(0,))
        ring = [
            Vector((side * 0.075 + 0.030 * math.sin(a), -0.115, 0.60 + 0.034 * math.cos(a)))
            for a in (math.tau * i / 8 for i in range(9))
        ]
        thing.add(kit.tube(ring, [0.009] * 9, 5), "lamplight", at.copy(), lods=(0,))
    arch_stones(thing, at, radius, high, 0.19, 0.15)


def walls_of(half: Vector) -> parts.Shell:
    """These walls as a `Shell`, for what the homes' parts can already do."""
    return parts.Shell(left=half.x, right=half.x, depth=half.y * 2, ridge=half.x + 4.2, crooked=0.0)


def baluster(thing: kit.Building, at: Vector, tall: float) -> None:
    shape = [(0.036, 0.0), (0.028, 0.10), (0.060, 0.30), (0.028, 0.72), (0.040, 0.90), (0.036, 1.0)]
    small = kit.turned([(r, z * tall) for r, z in shape], 8)
    thing.add(small, "stone-light", Matrix.Translation(at), lods=(0, 1))


def clear_of_windows(x: float, z: float) -> bool:
    """Whoever lives here keeps the ivy off the glass. From the corner where it grows."""
    near = x - 0.53
    return not (abs(near) < 0.44 and (0.55 < z < 1.80 or 2.25 < z))


def grand_house(folder: str) -> None:
    """The home of a family that got rich: two floors of plaster and cut stone, with a balcony."""
    home = kit.Building("grand_house", seed=1503, part="foundation")
    half = Vector((2.55, 2.10))
    front, paint = -half.y, "clothes_cool"
    home.block("stone", (half.x * 2 + 0.20, half.y * 2 + 0.20, 0.36), (0, 0, -0.04), bevel=0.05)
    footing(home, half.x * 2 + 0.16, half.y * 2 + 0.16)
    home.block("stone", (1.6, 0.48, 0.40), (0, front - 0.32, -0.36), bevel=0.0)
    home.block("stone-light", (1.7, 0.60, 0.17), (0, front - 0.32, -0.02), bevel=0.04)
    home.block("stone-light", (1.35, 0.38, 0.33), (0, front - 0.20, -0.02), bevel=0.04)
    home.part("walls")
    home.block("wall_lit", (half.x * 2, half.y * 2, 1.95), (0, 0, 0.28), bevel=0.05)
    home.block("wall_lit", (half.x * 2, half.y * 2, 1.86), (0, 0, 2.20), bevel=0.05)
    # Bricks up to the sills, the same as on the homes around it.
    for at, left, right, side in fine.sides_of(walls_of(half)):
        ends = [(left, -0.66), (0.66, right)] if side == 0 else [(left, right)]
        for a, b in ends:
            thin = Matrix.Translation(((a + b) / 2, 0.0, 0.30))
            home.box("clay-light", (b - a - 0.1, 0.05, 0.56), at @ thin, 0.0, lods=(1, 2))
            fine.bricks(home, at @ Matrix.Translation((0, -0.004, 0)), a + 0.05, b - 0.05, 0.32, 0.86)
            home.box("stone-light", (b - a, 0.13, 0.07), at @ Matrix.Translation(((a + b) / 2, 0, 0.86)), 0.02)
    corners(home, half, 0.32, 2.14)
    corners(home, half, 2.30, 3.96)
    ledge(home, half, 2.12, 0.16, 0.09)
    ledge(home, half, 3.92, 0.14, 0.12)
    fine_door(home, facing(0, front, 0.31, 0), 0.92, 1.62, paint)
    home.spot("door", (0, front - 0.85, 0))
    # The balcony.
    home.block("stone-light", (1.85, 0.66, 0.12), (0, front - 0.33, 2.16), bevel=0.04)
    for x in (-0.76, 0.76):
        home.block("stone", (0.15, 0.40, 0.17), (x, front - 0.20, 2.00), bevel=0.05)
        home.block("stone", (0.15, 0.22, 0.18), (x, front - 0.12, 1.84), bevel=0.05)
    for i in range(7):
        baluster(home, Vector((-0.66 + i * 0.22, front - 0.57, 2.28)), 0.40)
    for x in (-0.84, 0.84):
        home.block("stone-light", (0.13, 0.13, 0.50), (x, front - 0.57, 2.28), bevel=0.02)
        for y in (front - 0.38, front - 0.19):
            baluster(home, Vector((x, y, 2.28)), 0.40)
        home.beam("stone-light", (x, front - 0.50, 2.71), (x, front, 2.71), 0.09, 0.02)
    home.beam("stone-light", (-0.80, front - 0.57, 2.71), (0.80, front - 0.57, 2.71), 0.10, 0.02)
    tall_window(home, facing(0, front, 2.30, 0), 0.66, 1.42, paint)
    for x in (-1.60, 1.60):
        tall_window(home, facing(x, front, 2.74, 0), 0.54, 0.98, paint, flowers=True)
        tall_window(home, facing(x, front, 1.02, 0), 0.54, 0.94, paint)
        home.spot("light", (x, front - 0.55, 1.45))
        home.spot("light", (x, front - 0.55, 3.15))
    for turn, x in ((90, half.x), (-90, -half.x)):
        for y in (-0.92, 0.92):
            tall_window(home, facing(x, y, 2.74, turn), 0.52, 0.96, paint, flowers=y < 0)
        tall_window(home, facing(x, -0.92, 1.02, turn), 0.52, 0.92, paint)
        home.spot("light", (x * 1.2, -0.92, 1.45))
    for x in (-1.3, 1.3):
        tall_window(home, facing(x, half.y, 2.74, 180), 0.52, 0.96, paint)
    # A sundial on the wall.
    dial = facing(half.x, 0.70, 1.52, 90)
    flat = Matrix.Rotation(math.pi / 2, 4, "X")
    home.add(kit.turned([(0.36, 0.0), (0.36, 0.05), (0.32, 0.07)], 20), "wall_lit-light", dial @ flat, lods=(0, 1))
    ring = [Vector((0.36 * math.cos(a), -0.06, 0.36 * math.sin(a))) for a in (math.tau * i / 24 for i in range(25))]
    home.add(kit.tube(ring, [0.035] * 25, 6), "stone-light", dial, lods=(0, 1))
    for i in range(7):
        ray = dial @ Matrix.Rotation(math.radians(90 + 30 * i), 4, "Y") @ Matrix.Translation((0, -0.078, 0.18))
        home.box("dark_wood", (0.022, 0.02, 0.10), ray, 0.004, lods=(0,))
    home.add(kit.tube([Vector((0, -0.05, 0.04)), Vector((0.03, -0.24, -0.09))], [0.018, 0.012], 5), "stone-deep", dial)
    lamps = [facing(x, front, 1.60, 0) for x in (-0.80, 0.80)]
    for at in lamps:
        lamp(home, at)
    # Ivy up one corner of the front and round it.
    fine.creeper(home, facing(-half.x + 0.42, front - 0.05, 0.3, 0), 1.2, 3.1, 460, clear_of_windows)
    fine.creeper(home, facing(-half.x - 0.05, front + 0.34, 0.3, -90), 0.9, 2.4, 240, lambda x, z: x > -0.5)
    home.part("roof")
    hip_roof(home, half + Vector((0.40, 0.40)), 4.06, 0.80)
    stack(home, 1.15, 0.75, 4.6, 6.15)
    home.finish(folder, wobble, BUDGET, drop=(0.02, 0.08))


def lamp(thing: kit.Building, at: Matrix) -> None:
    """A lantern on an iron arm."""
    arm = [Vector((0, 0.0, 0.22)), Vector((0, -0.14, 0.34)), Vector((0, -0.24, 0.30))]
    thing.add(kit.tube(arm, [0.018, 0.015, 0.012], 5), "stone-deep", at.copy(), lods=(0, 1))
    thing.box("lamplight", (0.11, 0.11, 0.17), at @ Matrix.Translation((0, -0.24, 0.02)), 0.015)
    for z, wide, tall in ((-0.01, 0.15, 0.03), (0.19, 0.17, 0.07)):
        thing.box(
            "stone-deep",
            (wide, wide, tall),
            at @ Matrix.Translation((0, -0.24, z)),
            0.012,
            0.6 if z > 0 else 1.0,
            lods=(0, 1),
        )
    for x in (-0.055, 0.055):
        for y in (-0.295, -0.185):
            thing.box("stone-deep", (0.018, 0.018, 0.18), at @ Matrix.Translation((x, y, 0.01)), 0.004, lods=(0,))
    thing.spot("light", at @ Vector((0, -0.40, 0.08)))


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


def print_shop(folder: str) -> None:
    """Books are made here: an open hall with stone arches, and rooms with a view above it."""
    shop = kit.Building("print_shop", seed=1440, part="foundation")
    draw = shop.random
    half = Vector((3.05, 2.25))
    front, floor, spring, top = -half.y, 0.20, 1.46, 2.52
    shop.block("stone", (half.x * 2 + 0.22, half.y * 2 + 0.22, floor), (0, 0, 0), bevel=0.05)
    footing(shop, half.x * 2 + 0.18, half.y * 2 + 0.18)
    # Floor tiles, turned like diamonds, with a pale one every so often.
    shop.block("path-dark", (half.x * 2 - 0.3, half.y * 2 - 0.3, 0.02), (0, 0, floor - 0.005), bevel=0.0, lods=(0,))
    for i in range(12):
        for j in range(8):
            tone = draw.choice(["path-light", "path-light", "path"]) if (i + j) % 2 else "wall_shaded-warm"
            at = (-2.61 + i * 0.475, -1.72 + j * 0.475, floor + 0.004)
            shop.block(tone, (0.462, 0.462, 0.022), at, bevel=0.0, lods=(0,))
    shop.part("walls")
    # Walls behind and at the sides, with an arch in each side.
    shop.block("wall_lit", (half.x * 2, 0.26, top - floor), (0, half.y - 0.13, floor), bevel=0.04)
    for side in (-1, 1):
        shop.block(
            "wall_lit", (0.26, half.y * 1.0, top - floor), (side * (half.x - 0.13), half.y / 2, floor), bevel=0.04
        )
    pitch = (half.x * 2 - 0.34) / 3
    radius = pitch / 2 - 0.17

    def arcade(at: Matrix, count: int) -> None:
        for i in range(count):
            cx = (i - (count - 1) / 2) * pitch
            bow = arc(radius, spring, 14)
            wide = pitch / 2
            wall = [(wide, spring), (wide, top), (-wide, top), (-wide, spring), *reversed(bow)]
            shop.add(prism(wall, 0.28), "wall_lit", at @ Matrix.Translation((cx, 0, 0)), tone=0.5)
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
        tall_window(shop, facing((i - 1) * pitch, front, top + 0.29, 0), 0.56, 0.74, "green", flowers=i == 1)
    for side in (-1, 1):
        for y in (-0.9, 0.9):
            tall_window(shop, facing(side * half.x, y, top + 0.29, side * 90), 0.50, 0.70, "green")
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
    # An open book as the sign, where the street can read it.
    x, y, high = -half.x + 0.34, front - 0.02, 2.36
    arm = [Vector((0, 0.05, 0.0)), Vector((0, -0.40, 0.02)), Vector((0, -0.86, 0.0))]
    shop.add(kit.tube(arm, [0.026, 0.022, 0.016], 6), "stone-deep", Matrix.Translation((x, y, high)), lods=(0, 1))
    book = facing(x, y - 0.46, high - 0.12, 90)
    for dx in (-0.22, 0.22):
        shop.box("stone-deep", (0.014, 0.014, 0.14), book @ Matrix.Translation((dx, 0, -0.02)), 0.003, lods=(0,))
    for way in (-1, 1):
        page = book @ Matrix.Translation((0, 0, -0.42)) @ Matrix.Rotation(way * 0.16, 4, "Z")
        shop.box("clothes_warm", (0.31, 0.07, 0.42), page @ Matrix.Translation((way * 0.155, 0, 0)), 0.014)
        shop.box("wall_lit-light", (0.27, 0.10, 0.36), page @ Matrix.Translation((way * 0.145, 0, 0.03)), 0.012)
        for row in range(4):
            for face in (-0.053, 0.053):
                line = page @ Matrix.Translation((way * 0.145, face, 0.09 + row * 0.07))
                shop.box("dark_wood", (0.19, 0.008, 0.016), line, 0.002, lods=(0,))
    # The closed half of its sides: bricks at the foot, a window, and ivy at one.
    for side in (-1, 1):
        wall = facing(side * half.x, half.y / 2 + 0.12, 0, side * 90)
        fine.bricks(shop, wall @ Matrix.Translation((0, -0.004, 0)), -0.92, 0.98, floor + 0.02, 0.84)
        shop.box("clay-light", (1.9, 0.05, 0.62), wall @ Matrix.Translation((0.03, 0, floor)), 0.0, lods=(1, 2))
        shop.box("stone-light", (1.96, 0.13, 0.07), wall @ Matrix.Translation((0.03, 0, 0.84)), 0.02)
        tall_window(shop, wall @ Matrix.Translation((0.05, 0, 1.02)), 0.62, 1.10, "green")
    behind = facing(0, half.y, 0, 180)
    fine.bricks(shop, behind @ Matrix.Translation((0, -0.004, 0)), -half.x + 0.05, half.x - 0.05, floor + 0.02, 0.84)
    shop.box("stone-light", (half.x * 2, 0.13, 0.07), behind @ Matrix.Translation((0, 0, 0.84)), 0.02)
    for x in (-1.5, 1.5):
        tall_window(shop, behind @ Matrix.Translation((x, 0, 1.02)), 0.62, 1.10, "green")
    corner = facing(half.x - 0.45, half.y + 0.05, 0.0, 180)
    fine.creeper(shop, corner, 1.3, 3.0, 420, lambda x, z: not (0.0 < x < 1.1 and 0.7 < z < 2.3))
    shop.part("roof")
    hip_roof(shop, half + Vector((0.40, 0.40)), top + 1.22, 0.70)
    stack(shop, -1.6, 0.8, top + 1.5, 5.95)
    for name, spot in (("work", (0.05, -0.95, floor)), ("work_2", (1.95, -0.05, floor))):
        shop.spot(name.split("_")[0], spot, 180)
    shop.spot("light", (0, front + 0.6, 1.9))
    shop.dry = 2.4
    shop.finish(folder, wobble, BUDGET, drop=(0.02, 0.08))


if __name__ == "__main__":
    into = kit.start()
    chosen = sys.argv[sys.argv.index("--") + 2 :]
    for make in (grand_house, print_shop):
        if not chosen or make.__name__ in chosen:
            make(into)

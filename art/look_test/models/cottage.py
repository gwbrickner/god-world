"""The first home: a small thatched cottage, more or less crooked.

blender --background --factory-startup --python models/cottage.py -- <folder> [crooked] [name]

`crooked` is 0 for a straight house and 1 for the usual early home.
"""

import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit

WIDTH, DEPTH, WALL = 4.0, 5.0, 2.2
RIDGE = WALL + WIDTH / 2
FRONT = -DEPTH / 2
SLOPE = math.sqrt(0.5)


def build(folder: str, crooked: float, name: str) -> None:
    house = kit.Building(name, seed=11)
    draw = house.random

    def off(most: float) -> float:
        """A small random slip, none at all in a straight house."""
        return draw.uniform(-most, most) * crooked

    # Walls and gables are one piece of plaster.
    half = WIDTH / 2
    outline = [(-half, 0.24), (half, 0.24), (half, WALL), (0.0, RIDGE), (-half, WALL)]
    house.add(kit.extruded(outline, DEPTH, 0.13), "wall_lit")

    house.block("stone-deep", (WIDTH + 0.1, DEPTH + 0.1, 0.4), (0, 0, -0.1), bevel=0.04)
    add_foundation(house, off)
    add_timbers(house, off)
    add_plaster(house)
    add_door(house, off)
    add_lantern(house)
    add_window(house, off, -1.15, 0.86, 0.84)
    # Whoever built this had one small frame left, and put the bench under it.
    add_window(house, off, 1.05, 1.12, 0.62)
    add_bench(house, off, 1.05)
    add_roof(house)
    add_ridge(house)
    add_moss(house)
    add_chimney(house, crooked)
    house.finish(folder, bend=lambda at: bend(at, crooked))


def add_foundation(house: kit.Building, off) -> None:
    draw = house.random
    corners = [
        Vector((-WIDTH / 2, FRONT, 0)),
        Vector((WIDTH / 2, FRONT, 0)),
        Vector((WIDTH / 2, -FRONT, 0)),
        Vector((-WIDTH / 2, -FRONT, 0)),
    ]
    for i, a in enumerate(corners):
        b = corners[(i + 1) % 4]
        along = (b - a).normalized()
        turn = math.degrees(math.atan2(along.y, along.x))
        for low, tall, deep in ((-0.10, 0.26, 0.40), (0.14, 0.20, 0.32)):
            done, length = 0.0, (b - a).length
            while done < length - 0.05:
                width = min(draw.uniform(0.32, 0.66), length - done)
                if length - done - width < 0.26:
                    width = length - done
                middle = a + along * (done + width / 2)
                done += width
                if i == 0 and abs(middle.x) < 0.62:
                    continue  # the doorway
                size = (width + 0.015, deep + draw.uniform(-0.04, 0.04), tall + draw.uniform(-0.03, 0.04))
                paint = draw.choice(["stone", "stone", "stone-light", "stone-dark"])
                at = (middle.x, middle.y, low)
                house.block(paint, size, at, (off(3), off(3), turn + off(4)), 0.07)


def add_timbers(house: kit.Building, off) -> None:
    half = WIDTH / 2
    high = WALL + 0.02
    for x in (-half, half):
        for y in (FRONT, -FRONT):
            house.beam("timber", (x + off(0.03), y, 0.30), (x + off(0.03), y, WALL + 0.05), 0.26)
    for y in (FRONT, -FRONT):
        front = math.copysign(1.0, y)
        out = y + front * 0.03
        house.beam("timber", (-half - 0.16, out, high + off(0.05)), (half + 0.16, out, high + off(0.05)), 0.23)
        house.beam("timber", (off(0.05), out, WALL), (off(0.03), out, RIDGE - 0.12), 0.18)
        for side in (-1, 1):
            foot = (side * 1.22 + off(0.06), out, WALL + 0.08)
            house.beam("timber", foot, (side * 0.09, out, RIDGE - 0.72 + off(0.08)), 0.14)
            # Upright studs beside the door, and a brace into each corner.
            house.beam("timber", (side * 0.82 + off(0.03), out + 0.02, 0.32), (side * 0.86, out + 0.02, high), 0.15)
            brace = (side * (half - 0.08), out + 0.02, 1.25 + off(0.1))
            house.beam("timber", brace, (side * 1.18, out + 0.02, WALL - 0.06), 0.12)
        joints = [(-half, high), (half, high), (0.0, WALL + 0.24), (0.0, RIDGE - 0.6), (-0.84, high), (0.84, high)]
        for x, z in joints:
            for dx, dz in ((-0.05, 0.03), (0.05, -0.04)):
                peg = Matrix.Translation((x + dx, out + front * 0.11, z + dz)) @ Matrix.Rotation(math.pi / 2, 4, "X")
                pin = kit.turned([(0.026, -0.045), (0.026, 0.03), (0.016, 0.045)], 7)
                house.add(pin, "dark_wood", peg)
    for x in (-half, half):
        side = math.copysign(1.0, x)
        out = x + side * 0.02
        house.beam("timber", (out, FRONT, WALL - 0.12 + off(0.04)), (out, -FRONT, WALL - 0.12 + off(0.04)), 0.2)
        house.beam("timber", (out, off(0.05), 0.3), (out, off(0.05), WALL - 0.1), 0.17)
        house.beam("timber", (out, FRONT + 0.1, 0.62), (out, FRONT + 0.52, 0.3), 0.12)
        # Rafter ends poke out under the eaves.
        for i in range(8):
            y = FRONT + 0.25 + i * (DEPTH - 0.5) / 7
            start = (side * (half - 0.15), y, WALL + 0.02)
            house.beam("timber", start, (side * (half + 0.34), y + off(0.03), WALL - 0.43 + off(0.02)), 0.11, 0.03)


def add_plaster(house: kit.Building) -> None:
    """A hole in the plaster with the stones showing, one patched spot and a few cracks."""
    draw = house.random
    spot = Matrix.Translation((1.48, FRONT, 0.72))
    outline = kit.ragged(draw, 0.36, 0.33, 13, 0.16)
    house.add(kit.layered(outline, [(1.0, 0.004)], True), "wall_shaded-dark", spot.copy(), tone=0.1, closed=False)
    lip = [(1.20, 0.0), (1.13, 0.035), (1.05, 0.045), (0.97, 0.004)]
    house.add(kit.layered(outline, lip, False), "wall_lit", spot.copy(), tone=0.45, closed=False)
    for row, (left, count) in enumerate([(-0.25, 2), (-0.33, 3), (-0.29, 3), (-0.17, 2)]):
        x = left
        for _ in range(count):
            width = draw.uniform(0.17, 0.22)
            place = spot @ Matrix.Translation((x + width / 2, 0.02, -0.27 + row * 0.135))
            stone = kit.rounded((width, 0.07, 0.115), 0.03, 1.0)
            house.add(stone, draw.choice(["stone", "stone-light", "stone-dark"]), place)
            x += width + 0.02
    patch = kit.ragged(draw, 0.25, 0.22, 11, 0.13)
    steps_in = [(1.0, 0.0), (0.95, 0.014), (0.80, 0.018)]
    house.add(
        kit.layered(patch, steps_in, True), "wall_shaded-light", Matrix.Translation((-1.38, FRONT, 1.12)), closed=False
    )
    cracks = [
        [(1.05, 1.92), (1.13, 1.78), (1.08, 1.66), (1.19, 1.52), (1.16, 1.42), (1.21, 1.30)],
        [(1.13, 1.78), (1.24, 1.72), (1.29, 1.63), (1.38, 1.60)],
        [(-1.05, 0.52), (-1.12, 0.64), (-1.06, 0.75), (-1.15, 0.86), (-1.12, 0.93)],
        [(-0.55, 2.72), (-0.47, 2.62), (-0.52, 2.50), (-0.46, 2.42)],
    ]
    for crack in cracks:
        house.add(cut(crack), "wall_shaded-deep", closed=False, tone=0.4)


def cut(crack: list[tuple[float, float]]):
    """A crack: a thin dark line in the wall that starts wide and runs out to nothing."""
    part = bmesh.new()
    pairs = []
    for i, (x, z) in enumerate(crack):
        wide = 0.011 * (1.0 - i / (len(crack) - 1)) + 0.0015
        a, b = crack[max(i - 1, 0)], crack[min(i + 1, len(crack) - 1)]
        way = Vector((b[0] - a[0], 0.0, b[1] - a[1])).normalized()
        side = Vector((-way.z, 0.0, way.x)) * wide
        middle = Vector((x, FRONT - 0.007, z))
        pairs.append((part.verts.new(middle - side), part.verts.new(middle + side)))
    for a, b in zip(pairs, pairs[1:], strict=False):
        part.faces.new((a[0], b[0], b[1], a[1]))
    part.normal_update()
    if part.faces[:][0].normal.y > 0:
        bmesh.ops.reverse_faces(part, faces=part.faces[:])
    return part


def add_door(house: kit.Building, off) -> None:
    lean = Matrix.Rotation(math.radians(off(1.6)), 4, "Y")
    at = Matrix.Translation((0.0, FRONT, 0.16)) @ lean
    house.add(kit.extruded(kit.arch(1.14, 1.70, 0.42), 0.24, 0.05), "timber", at)
    house.add(kit.extruded(kit.arch(0.82, 1.52, 0.29), 0.28, 0.02), "clothes_cool-deep", at.copy())
    # Four planks cut from one arched door.
    width, height, rise = 0.80, 1.5, 0.28
    edges = [-0.40, -0.21, 0.005, 0.19, 0.40]
    for left, right in zip(edges, edges[1:], strict=False):
        left, right = left + 0.008, right - 0.008
        top = []
        for i in range(5):
            x = right + (left - right) * i / 4
            top.append((x, height - rise + rise * math.sqrt(max(1 - (x / (width / 2)) ** 2, 0.0))))
        plank = kit.extruded([(left, 0.02), (right, 0.02), *top], 0.34 + house.random.uniform(0, 0.03), 0.022)
        house.add(plank, "clothes_cool", at.copy())
    y = FRONT - 0.185
    for z in (0.52, 1.28):
        # Iron straps, thick at the hinge and round at the tip.
        house.block("stone-deep", (0.60, 0.045, 0.075), (-0.10, y, z), (0, off(1.5), 0), 0.018)
        house.add(kit.blob(0.062, 1.0, 0.0, 2), "stone-deep", Matrix.Translation((0.21, y + 0.01, z + 0.037)))
        for x in (-0.32, -0.12, 0.08):
            house.add(kit.blob(0.02, 1.0, 0.0, 1), "stone", Matrix.Translation((x, y - 0.025, z + 0.037)))
    ring = [Vector((0.28 + 0.052 * math.sin(a), y - 0.03, 0.90 + 0.06 * math.cos(a))) for a in steps(12)]
    house.add(kit.tube(ring, [0.014] * len(ring), 6), "stone-deep")
    house.block("stone-deep", (0.09, 0.05, 0.15), (0.28, y + 0.01, 0.89), (0, 0, 0), 0.02)
    # The step is worn where everybody treads.
    step = kit.rounded((1.32, 0.66, 0.22), 0.08, 0.96)
    for vert in step.verts:
        if vert.co.z > 0.1:
            vert.co.z -= 0.05 * math.exp(-((vert.co.x / 0.28) ** 2))
    house.add(step, "stone-light", Matrix.Translation((0.02, FRONT - 0.36, -0.07)) @ Matrix.Rotation(0.04, 4, "Z"))
    house.block("stone", (0.8, 0.46, 0.14), (0.1, FRONT - 0.86, -0.08), (0, 0, -9), 0.06)


def steps(count: int) -> list[float]:
    return [math.tau * i / count for i in range(count + 1)]


def add_lantern(house: kit.Building) -> None:
    x, y, z = 0.80, FRONT - 0.34, 1.42
    house.beam("stone-deep", (x, FRONT, z + 0.30), (x, y - 0.03, z + 0.33), 0.04, 0.012)
    house.beam("stone-deep", (x, FRONT, z + 0.12), (x, y + 0.13, z + 0.31), 0.03, 0.01)
    house.block("lamplight", (0.12, 0.12, 0.17), (x, y, z + 0.02), (0, 0, 0), 0.02)
    for dx in (-0.065, 0.065):
        for dy in (-0.065, 0.065):
            house.beam("stone-deep", (x + dx, y + dy, z), (x + dx, y + dy, z + 0.21), 0.022, 0.006)
    house.block("stone-deep", (0.17, 0.17, 0.03), (x, y, z - 0.01), (0, 0, 0), 0.01)
    house.block("stone-deep", (0.19, 0.19, 0.08), (x, y, z + 0.20), (0, 0, 0), 0.02, 0.45)


def add_bench(house: kit.Building, off, y: float) -> None:
    """Half a log on two stones, against the sunny wall."""
    x = WIDTH / 2 + 0.55
    for side in (-1, 1):
        house.block("stone", (0.36, 0.28, 0.34), (x, y + side * 0.5, -0.04), (0, off(3), off(12)), 0.08)
    house.block("timber-light", (0.42, 1.55, 0.13), (x, y, 0.29), (off(2), off(2), off(3)), 0.05)
    # A cushion somebody left out.
    house.block("clothes_warm", (0.32, 0.36, 0.10), (x, y + 0.42, 0.42), (0, 0, 8), 0.045)


def add_window(house: kit.Building, off, y: float, z: float, size: float) -> None:
    x = WIDTH / 2
    tilt = off(2.5)
    draw = house.random
    house.block("dark_wood", (0.16, size - 0.04, size - 0.04), (x, y, z + 0.02), (tilt, 0, 0), 0.03)
    for side in (-1, 1):
        house.block("timber", (0.24, 0.12, size), (x, y + side * (size / 2 - 0.06), z), (tilt, 0, 0), 0.03)
    house.block("timber", (0.26, size + 0.14, 0.13), (x, y, z + size - 0.10), (tilt, 0, 0), 0.03)
    pane = size / 2 - 0.13
    for dy in (-1, 1):
        for dz in (0, 1):
            at = (x + 0.02, y + dy * (pane / 2 + 0.022), z + 0.10 + dz * (pane + 0.044))
            house.block("lamplight", (0.18, pane, pane), at, (tilt, 0, 0), 0.02)
    house.block("timber", (0.36, size + 0.24, 0.09), (x + 0.03, y, z - 0.06), (tilt, 0, 0), 0.03)
    # Shutters of two planks and a batten. One always hangs a bit loose.
    for side in (-1, 1):
        loose = tilt + (6.0 if side > 0 else 0.0) * (1 if off(1) != 0 else 0)
        middle = y + side * (size / 2 + 0.19)
        for part in (-1, 1):
            at = (x + 0.05, middle + part * 0.081, z + 0.02)
            house.block("clothes_cool", (0.06, 0.153, size - 0.06), at, (loose, 0, side * 6), 0.02)
        for high in (0.16, size - 0.24):
            house.block(
                "clothes_cool-dark", (0.05, 0.28, 0.06), (x + 0.095, middle, z + high), (loose, 0, side * 6), 0.015
            )
    # A box of flowers on the sill.
    box = (x + 0.22, y, z - 0.03)
    house.block("timber-light", (0.21, size - 0.06, 0.15), box, (tilt, 0, 0), 0.025)
    count = int(size / 0.085)
    for i in range(count):
        at = Vector(
            (x + 0.22 + draw.uniform(-0.05, 0.06), y - size / 2 + 0.09 + i * (size - 0.18) / (count - 1), z + 0.14)
        )
        house.add(kit.blob(draw.uniform(0.065, 0.095), 0.85, 0.25, 1, i), "green", Matrix.Translation(at))
        for _ in range(2):
            petal = at + Vector((draw.uniform(-0.03, 0.09), draw.uniform(-0.06, 0.06), draw.uniform(0.05, 0.11)))
            paint = draw.choice(["clothes_warm", "clothes_warm", "snow", "lamplight"])
            house.add(kit.blob(draw.uniform(0.028, 0.04), 0.8, 0.1, 1, i), paint, Matrix.Translation(petal))


def on_roof(side: int, down: float, up: float, y: float) -> Vector:
    """A point on the roof: how far down the slope, how far out from it, and where along."""
    return Vector((side * max((down + up) * SLOPE, 0.0), y, RIDGE + (up - down) * SLOPE))


def add_roof(house: kit.Building) -> None:
    """Courses of straw bundles from the eaves up, each lying on the one below."""
    draw = house.random
    straw = kit.Straw(draw)
    length = DEPTH + 0.95
    count = 38
    for side in (-1, 1):
        slab = kit.rounded((3.42, length + 0.02, 0.20), 0.07, 1.0)
        middle = on_roof(side, 1.70, 0.0, 0.0)
        house.add(slab, "roof-dark", Matrix.Translation(middle) @ Matrix.Rotation(side * math.pi / 4, 4, "Y"), tone=0.1)
        out = Vector((side * SLOPE, 0.0, SLOPE))
        courses = [(3.62, 0.10), (3.46, 0.15), (2.94, 0.16), (2.42, 0.17), (1.90, 0.18), (1.38, 0.19), (0.90, 0.20)]
        for course, (end, up) in enumerate(courses):
            for i in range(count):
                y = (i + 0.5 + draw.uniform(-0.35, 0.35)) / count * length - length / 2
                hang = draw.uniform(-0.10, 0.13)
                sway = draw.uniform(-0.07, 0.07)
                thick = draw.uniform(0.13, 0.20) if course > 1 else draw.uniform(0.18, 0.27)
                # The eaves hang over a little, like a fringe.
                tip = on_roof(side, end + hang, up - (0.10 if course < 2 else 0.0), y + sway)
                straw.bundle(on_roof(side, end - 0.86, up - 0.08, y), tip, out, draw.uniform(0.17, 0.25), thick)
        # The gable ends: bundles that turn outward over the wall.
        for front in (-1, 1):
            for i in range(20):
                down = 0.12 + i * 0.168 + draw.uniform(-0.05, 0.05)
                root = on_roof(side, down - 0.42, 0.24, front * (length / 2 - 0.42))
                tip = on_roof(side, down + 0.10, 0.13, front * (length / 2 + draw.uniform(0.02, 0.13)))
                straw.bundle(root, tip, out, draw.uniform(0.18, 0.24), draw.uniform(0.15, 0.22), under=True)
        # Loose straws that slipped out.
        for i in range(70):
            end, up = courses[1 + i % 6] if i < 40 else courses[0]
            y = draw.uniform(-length / 2 + 0.1, length / 2 - 0.1)
            a = on_roof(side, end - 0.12, up + 0.10, y)
            b = on_roof(
                side, end + draw.uniform(0.14, 0.30), up + draw.uniform(-0.04, 0.16), y + draw.uniform(-0.1, 0.1)
            )
            house.add(kit.tube([a, (a + b) / 2, b], [0.011, 0.009, 0.003], 3), draw.choice(["roof-straw", "roof"]))
    straw.add_to(house)


def add_ridge(house: kit.Building) -> None:
    """A thick cap of the same straw over the ridge, held down by crossed hazel rods."""
    draw = house.random
    length = DEPTH + 0.95
    straw = kit.Straw(draw)
    top = [Vector((0, y * length / 16, RIDGE + 0.42 + draw.uniform(-0.02, 0.02))) for y in range(-8, 9)]
    house.add(kit.tube(top, [0.10] + [draw.uniform(0.14, 0.17) for _ in top[1:-1]] + [0.10], 8), "roof", tone=0.6)
    count = 38
    for side in (-1, 1):
        out = Vector((side * SLOPE, 0.0, SLOPE))
        for i in range(count):
            y = (i + 0.5 + draw.uniform(-0.3, 0.3)) / count * length - length / 2
            tip = on_roof(side, 0.66 + draw.uniform(-0.05, 0.07), 0.33, y + draw.uniform(-0.03, 0.03))
            straw.bundle(
                on_roof(side, -0.28, 0.33, y),
                tip,
                out,
                0.21,
                draw.uniform(0.10, 0.14),
                under=i in (0, 1, count - 2, count - 1),
            )
        up = 0.475
        for down in (0.08, 0.40):
            rod = [on_roof(side, down, up, -length / 2 + 0.2 + i * (length - 0.4) / 10) for i in range(11)]
            house.add(kit.tube(rod, [0.022] * 11, 5), "timber-light")
        crosses = 13
        for i in range(crosses):
            y = -length / 2 + 0.25 + i * (length - 0.5) / crosses
            wide = (length - 0.5) / crosses
            for a, b in ((0.08, 0.40), (0.40, 0.08)):
                rod = [on_roof(side, a, up + 0.012, y), on_roof(side, b, up + 0.012, y + wide)]
                house.add(kit.tube(rod, [0.016, 0.016], 4), "timber-light")
    straw.add_to(house)


def add_moss(house: kit.Building) -> None:
    """Moss grows on the side the sun doesn't reach, and a little by the chimney."""
    draw = house.random
    spots = [(-1, 1.15, -1.6, 9), (-1, 2.3, 0.6, 11), (-1, 2.9, -2.0, 8), (-1, 1.6, 1.9, 7), (1, 2.95, 2.1, 6)]
    for side, down, y, count in spots:
        for i in range(count):
            at = on_roof(side, down + draw.gauss(0, 0.16), 0.33, y + draw.gauss(0, 0.26))
            turn = Matrix.Rotation(side * math.pi / 4, 4, "Y")
            size = draw.uniform(0.06, 0.15)
            paint = draw.choice(["green", "green-dark", "green-light"])
            house.add(kit.blob(size, 0.45, 0.3, 2, i * 1.7), paint, Matrix.Translation(at) @ turn)


def add_chimney(house: kit.Building, crooked: float) -> None:
    draw = house.random
    at = Matrix.Translation((1.12, 1.05, 2.5)) @ Matrix.Rotation(math.radians(9.0 * crooked), 4, "Y")
    at = at @ Matrix.Rotation(math.radians(-5.0 * crooked), 4, "X")
    high = 0.0
    house.add(kit.rounded((0.66, 0.66, 2.5), 0.05, 0.86), "stone-deep", at.copy())
    while high < 2.40:
        tall = draw.uniform(0.17, 0.27)
        width = 0.92 - 0.10 * high + draw.uniform(-0.04, 0.04) * crooked
        # A ring of stones, with the joints in a new place in every course.
        for quarter in range(4):
            turn = Matrix.Rotation(quarter * math.pi / 2, 4, "Z")
            split = draw.uniform(-0.16, 0.16)
            for left, right in ((-width / 2, split), (split, width / 2 - 0.2)):
                size = (right - left - 0.012, 0.22, tall - 0.012)
                stone = kit.rounded(size, 0.045, 1.0)
                slip = Vector(((left + right) / 2, -width / 2 + 0.11 + draw.uniform(-0.02, 0.02), high))
                paint = draw.choice(["stone", "stone", "stone-light", "stone-dark"])
                house.add(stone, paint, at @ turn @ Matrix.Translation(slip))
        high += tall
    for i in range(4):
        turn = Matrix.Rotation(i * math.pi / 2 + 0.03, 4, "Z")
        slab = kit.rounded((0.62, 0.52, 0.15), 0.055, 1.0)
        house.add(slab, "stone-light", at @ turn @ Matrix.Translation((-0.23, -0.27, high)))
    pot = [
        (0.20, 0.0),
        (0.21, 0.06),
        (0.165, 0.10),
        (0.15, 0.34),
        (0.185, 0.38),
        (0.185, 0.44),
        (0.13, 0.44),
        (0.12, 0.3),
    ]
    house.add(kit.turned(pot, 14), "roof_edge", at @ Matrix.Translation((0.02, 0, high + 0.13)))


def bend(at: Vector, crooked: float) -> Vector:
    """Age: walls belly out, the frame leans and twists, and the ridge sags."""
    x, y, z = at
    belly = math.sin(math.pi * min(max(z / WALL, 0.0), 1.0))
    roof = kit.smoothstep(WALL - 0.4, RIDGE + 0.3, z)
    x *= 1.0 + 0.035 * belly * crooked
    y *= 1.0 + 0.02 * belly * crooked
    x += (0.035 * z + 0.05 * math.sin(y * 0.9 + 0.6) * z / RIDGE) * crooked
    twist = 0.012 * z * crooked
    x, y = x * math.cos(twist) - y * math.sin(twist), x * math.sin(twist) + y * math.cos(twist)
    sag = 0.38 * math.cos(math.pi * min(abs(y - 0.3) / 6.4, 0.5))
    z -= roof * (sag - 0.10) * crooked
    # The eaves wave a little, and the house settles toward its back corner.
    z -= kit.smoothstep(1.0, 2.0, z) * (0.05 * math.sin(y * 1.5 + x) + 0.018 * y) * crooked
    return Vector((x, y, z))


if __name__ == "__main__":
    given = sys.argv[sys.argv.index("--") + 1 :]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    build(given[0], float(given[1]) if len(given) > 1 else 1.0, given[2] if len(given) > 2 else "cottage")

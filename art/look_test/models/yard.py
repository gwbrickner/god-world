"""What stands around a home: wood, water, a fence, vegetables and the washing.

blender --background --factory-startup --python models/yard.py -- <folder>
"""

import math
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit

QUARTER = math.pi / 2


def put(x: float, y: float, z: float) -> Matrix:
    return Matrix.Translation((x, y, z))


def log(thing: kit.Building, place: Matrix, radius: float, length: float) -> None:
    """A log lying along x, with bark and pale cut ends."""
    along = place @ Matrix.Rotation(QUARTER, 4, "Y")
    half = length / 2
    thing.add(kit.turned([(radius, -half), (radius * 1.05, 0), (radius, half)], 7), "timber", along)
    thing.add(kit.turned([(radius * 0.84, -half - 0.012), (radius * 0.84, half + 0.012)], 7), "path", along)
    heart = [(radius * 0.4, -half - 0.018), (radius * 0.4, half + 0.018)]
    thing.add(kit.turned(heart, 6), "wall_shaded", along)


def woodpile(folder: str) -> None:
    """It grows and shrinks: `low`, `half` and `full`. Without any of them only the frame is left."""
    pile = kit.Building("woodpile", seed=3)
    draw = pile.random
    for x in (-0.36, 0.36):
        pile.block("timber-dark", (0.10, 1.75, 0.09), (x, 0, 0), bevel=0.025)
    for y in (-0.86, 0.86):
        pile.beam("timber-dark", (0, y, 0), (0.02, y * 1.05, 0.98), 0.09, 0.025)
    logs = []
    for row in range(5):
        count = 8 - row % 2
        for i in range(count):
            y = (i - (count - 1) / 2) * 0.205 + draw.uniform(-0.012, 0.012)
            place = put(draw.uniform(-0.05, 0.05), y, 0.185 + row * 0.172)
            logs.append((place @ Matrix.Rotation(draw.uniform(-0.04, 0.04), 4, "Z"), draw.uniform(0.084, 0.103)))
    for state, count in (("low", 11), ("half", 23), ("full", len(logs))):
        pile.part(state)
        for place, radius in logs[:count]:
            log(pile, place, radius, 0.86)
    # From afar it's one stack.
    small = {"body": (280, 60, 40), "low": (1100, 300, 100), "half": (2200, 550, 150), "full": (3200, 780, 190)}
    pile.finish(folder, budget=small)


def chopping_block(folder: str) -> None:
    block = kit.Building("chopping_block", seed=9)
    draw = block.random
    block.add(kit.turned([(0.27, -0.03), (0.23, 0.10), (0.22, 0.36), (0.20, 0.38)], 14), "timber")
    block.add(kit.turned([(0.185, 0.3), (0.185, 0.392)], 14), "path")
    block.add(kit.turned([(0.09, 0.3), (0.09, 0.396)], 12), "wall_shaded")
    # The axe, left in the wood.
    grip = [Vector((0.03, 0, 0.47)), Vector((0.24, 0.05, 0.63)), Vector((0.45, 0.10, 0.74)), Vector((0.60, 0.13, 0.78))]
    block.add(kit.tube(grip, [0.023, 0.020, 0.020, 0.026], 8), "timber-light")
    blade = kit.extruded([(-0.10, 0.02), (0.055, -0.035), (0.055, 0.155), (-0.06, 0.12)], 0.045, 0.012)
    block.add(blade, "stone-dark", put(0.0, 0.0, 0.37) @ Matrix.Rotation(0.25, 4, "Z") @ Matrix.Rotation(-1.05, 4, "Y"))
    for i in range(6):
        angle = i * 1.1 + 0.4
        far = draw.uniform(0.40, 0.66)
        turn = Matrix.Rotation(draw.uniform(0, 3), 4, "Z")
        half_log = kit.extruded([(-0.075, 0.0), (0.075, 0.0), (0.05, 0.06), (0.0, 0.082), (-0.05, 0.06)], 0.36, 0.0)
        block.add(
            half_log, draw.choice(["path", "timber"]), put(far * math.cos(angle), far * math.sin(angle), -0.01) @ turn
        )
    for _ in range(16):
        spot = put(draw.gauss(0, 0.34), draw.gauss(0, 0.34), 0.006) @ Matrix.Rotation(draw.uniform(0, 3), 4, "Z")
        block.add(kit.rounded((0.06, 0.025, 0.012), 0.004, 1.0), "path", spot)
    block.finish(folder)


def bench(folder: str) -> None:
    """Half a log on two stones, with a cushion somebody left out. It faces the front."""
    seat = kit.Building("bench", seed=5)
    for side in (-1, 1):
        seat.block("stone", (0.28, 0.36, 0.34), (side * 0.5, 0, -0.04), (3 * side, 2, 8 * side), 0.08)
    seat.block("timber-light", (1.55, 0.42, 0.13), (0, 0, 0.29), (1, 1.2, 0), 0.05)
    seat.block("clothes_warm", (0.36, 0.32, 0.10), (0.42, 0, 0.42), (0, 0, 8), 0.045)
    seat.spot("seat", (-0.40, -0.06, 0.42))
    seat.spot("seat", (0.40, -0.06, 0.42))
    seat.finish(folder)


def barrel(folder: str) -> None:
    """Water stands in it, higher with every step."""
    cask = kit.Building("barrel", seed=4)
    count = 14
    for i in range(count):
        # Each stave is its own bent plank.
        part = kit.rounded((0.142, 0.045, 0.80), 0.014, 1.0)
        for vert in part.verts:
            belly = 1.0 + 0.14 * math.sin(math.pi * vert.co.z / 0.80)
            vert.co.x *= belly
            vert.co.y = vert.co.y - 0.295 * belly
        cask.add(part, "timber-light" if i % 3 else "timber", Matrix.Rotation(math.tau * i / count, 4, "Z"))
    for z, r in ((0.07, 0.322), (0.27, 0.352), (0.53, 0.352), (0.72, 0.324)):
        ring = [(r - 0.02, z - 0.026), (r + 0.008, z - 0.022), (r + 0.008, z + 0.022), (r - 0.02, z + 0.026)]
        hoop = kit.turned(ring, 28)
        # Without its two ends, which would lie across the barrel like lids.
        ends = [face for face in hoop.faces if len(face.verts) > 4]
        bmesh.ops.delete(hoop, geom=ends, context="FACES_ONLY")
        cask.add(hoop, "stone-deep", closed=False)
    cask.add(kit.turned([(0.29, 0.03), (0.29, 0.06)], 24), "timber-dark")
    handle = [Vector((0.17, -0.17, 0.72)), Vector((0.26, -0.26, 0.84)), Vector((0.36, -0.36, 0.92))]
    cask.add(kit.tube(handle, [0.013, 0.013, 0.016], 7), "timber")
    for i, top in enumerate((0.40, 0.52, 0.62, 0.70)):
        cask.part(f"goods_{i + 1}")
        wide = 0.283 + 0.035 * math.sin(math.pi * top / 0.80)
        cask.add(kit.turned([(wide, top - 0.03), (wide, top)], 24), "clothes_cool-light", lods=(0, 1, 2))
    # At the brim there's a ripple and a floating leaf.
    ripple = [
        Vector((0.06 + 0.11 * math.cos(a), 0.11 * math.sin(a), 0.702)) for a in [math.tau * i / 18 for i in range(19)]
    ]
    cask.add(kit.tube(ripple, [0.005] * 19, 5), "snow")
    cask.add(kit.blob(0.045, 0.15, 0.1, 1), "second_leaf", put(-0.12, 0.08, 0.705))
    cask.finish(folder)


def fence_piece(part: kit.Building, whole: bool, at: Matrix, posts: bool = True, boards: bool = True) -> None:
    """Two metres of fence along x. Pieces overlap at their posts."""
    draw = part.random

    def block(paint, size, x, y, z, spin=(0.0, 0.0, 0.0), bevel=0.02, taper=1.0):
        turns = [Matrix.Rotation(math.radians(a), 4, axis) for a, axis in zip(spin, "XYZ", strict=True)]
        part.box(paint, size, at @ put(x, y, z) @ turns[2] @ turns[1] @ turns[0], bevel, taper)

    for x in (-1.0, 1.0) if posts else ():
        fallen = 24 if not whole and x > 0 else draw.uniform(-3, 3)
        block("timber", (0.13, 0.13, 0.86), x, 0, -0.06, (draw.uniform(-3, 3), fallen, 9), 0.035, 0.86)
    if not boards:
        return
    for z in (0.28, 0.56):
        drop = 0.0 if whole else (15 if z > 0.4 else 7)
        length = 2.12 if whole or z < 0.4 else 1.1
        turn = (0, 90 + drop + draw.uniform(-1, 1), 0)
        block("timber-dark", (0.07, 0.07, length), -1.06, -0.03, z, turn, 0.02)
    for i in range(8):
        x = -0.80 + i * 0.228
        tall = draw.uniform(0.64, 0.80)
        if not whole and i in (3, 5, 6):
            # Lying in the grass, where it fell.
            flat = (90 + draw.uniform(-6, 6), 0, draw.uniform(50, 80) * (-1 if i == 6 else 1))
            block("timber-light", (0.124, 0.036, tall), x, -0.04 - 0.045 * i, 0.05, flat, 0.0)
            continue
        if not whole and i in (2, 4):
            tall *= 0.55
        shape = [(-0.062, 0.03), (0.062, 0.03), (0.062, tall - 0.07), (0.0, tall), (-0.062, tall - 0.07)]
        if tall < 0.6:
            shape[3] = (0.03, tall - 0.12)
        lean = Matrix.Rotation(math.radians(draw.uniform(-5, 5) * (1 if whole else 3)), 4, "Y")
        part.add(kit.extruded(shape, 0.036, 0.0), "timber-light", at @ put(x, -0.085, 0) @ lean)
        for z in (0.28, 0.56) if whole else ():
            part.add(kit.blob(0.013, 1.0, 0.0, 1), "stone-deep", at @ put(x, -0.107, z), lods=(0,))


def fence(folder: str) -> None:
    """Both states are in one file. The game shows one of them."""
    part = kit.Building("fence", seed=8)
    for state in ("whole", "broken"):
        part.part(state)
        fence_piece(part, state == "whole", Matrix())
    part.finish(folder)


def cabbage(bed: kit.Building, at: Matrix, size: float) -> None:
    for ring, (count, far, tilt) in enumerate(((7, 0.115, 0.55), (6, 0.075, 0.95), (4, 0.035, 1.25))):
        for i in range(count):
            turn = Matrix.Rotation(math.tau * i / count + ring * 0.5, 4, "Z")
            petal = kit.blob(0.092 * size, 0.22, 0.12, 1, i + ring * 5.0)
            lean = Matrix.Translation((far * size, 0, 0.05 * size + ring * 0.03)) @ Matrix.Rotation(-tilt, 4, "Y")
            bed.add(petal, ["green-dark", "green", "green-light"][ring], at @ turn @ lean)
    bed.add(kit.blob(0.075 * size, 0.95, 0.08, 1, 3), "green-light", at @ put(0, 0, 0.10 * size))


def vegetables(folder: str) -> None:
    """Three rows: cabbages, carrots and pumpkins, with a scarecrow's worth of sticks."""
    bed = kit.Building("vegetables", seed=6)
    draw = bed.random
    for row in range(3):
        y = (row - 1) * 0.74
        for i in range(9):
            clod = kit.blob(draw.uniform(0.22, 0.27), 0.42, 0.22, 1, i + row * 11)
            bed.add(clod, "dark_wood", put(-1.12 + i * 0.28, y + draw.uniform(-0.02, 0.02), 0.0))
    bed.part("greens")
    for i in range(5):
        cabbage(bed, put(-1.0 + i * 0.5, -0.74, 0.08), draw.uniform(0.95, 1.2))
    for i in range(9):
        x = -1.08 + i * 0.27
        bed.add(kit.turned([(0.028, 0.0), (0.038, 0.05), (0.022, 0.075)], 9), "roof", put(x, 0.0, 0.07))
        for k in range(7):
            angle = math.tau * k / 7 + i
            out = Vector((math.cos(angle), math.sin(angle), 0))
            foot = Vector((x, 0, 0.135))
            line = [
                foot,
                foot + out * 0.04 + Vector((0, 0, 0.10)),
                foot + out * 0.11 + Vector((0, 0, draw.uniform(0.13, 0.2))),
            ]
            bed.add(kit.tube(line, [0.010, 0.017, 0.004], 5), draw.choice(["green", "green-dark"]))
    bed.part("pumpkins")
    for i, x in enumerate((-0.85, 0.05, 0.86)):
        size = (0.17, 0.21, 0.15)[i]
        pumpkin = kit.turned(
            [(0.02, 0.05), (0.62, 0.02), (0.96, 0.28), (1.0, 0.62), (0.80, 1.05), (0.42, 1.24), (0.12, 1.14)], 40
        )
        for vert in pumpkin.verts:
            angle = math.atan2(vert.co.y, vert.co.x)
            rib = 0.90 + 0.10 * abs(math.cos(angle * 5))
            vert.co = Vector((vert.co.x * rib, vert.co.y * rib, vert.co.z * 0.92)) * size
        bed.add(pumpkin, "roof", put(x, 0.76, 0.06))
        stalk = [
            Vector((x, 0.76, 0.06 + size)),
            Vector((x + 0.01, 0.76, 0.12 + size)),
            Vector((x + 0.05, 0.77, 0.16 + size)),
        ]
        bed.add(kit.tube(stalk, [0.028, 0.018, 0.022], 7), "green-dark")
        for k in range(5):
            leaf = kit.blob(0.10, 0.16, 0.2, 1, k + i * 5)
            angle = k * 1.3 + i
            bed.add(
                leaf,
                "green-dark",
                put(x + 0.30 * math.cos(angle), 0.76 + 0.24 * math.sin(angle), 0.13) @ Matrix.Rotation(0.3, 4, "X"),
            )
    bed.finish(folder, budget=(6000, 1500, 400), drop=(0.05, 0.10))


def cloth(width: float, tall: float, sway: float, sag: float, across=14, down=9) -> bmesh.types.BMesh:
    """A cloth hanging from a line along x, blown a little toward -y."""
    part = bmesh.new()
    sheets = []
    for thick in (-0.008, 0.008):
        sheet = []
        for j in range(down + 1):
            v = j / down
            row = []
            for i in range(across + 1):
                u = i / across
                wave = 0.035 * v * math.sin(u * 9.0 + sway) + 0.10 * v * v
                x = (u - 0.5) * width * (1.0 - 0.05 * math.sin(math.pi * v))
                z = -v * tall - sag * math.sin(math.pi * u) * (1.0 - v)
                row.append(part.verts.new((x, -wave + thick, z)))
            sheet.append(row)
        sheets.append(sheet)
    front, back = sheets
    for j in range(down):
        for i in range(across):
            part.faces.new((front[j][i], front[j][i + 1], front[j + 1][i + 1], front[j + 1][i]))
            part.faces.new((back[j][i], back[j + 1][i], back[j + 1][i + 1], back[j][i + 1]))

    def rim(sheet: list) -> list:
        return sheet[0] + [row[-1] for row in sheet[1:]] + sheet[-1][-2::-1] + [row[0] for row in sheet[-2:0:-1]]

    a, b = rim(front), rim(back)
    for i in range(len(a)):
        j = (i + 1) % len(a)
        part.faces.new((a[j], a[i], b[i], b[j]))
    return part


def washing(folder: str) -> None:
    line = kit.Building("washing", seed=2)

    def hang(x: float) -> float:
        return 1.60 - 0.13 * (1.0 - (x / 1.7) ** 2)

    for x in (-1.7, 1.7):
        line.beam("timber", (x, 0, -0.08), (x * 1.03, 0.0, 1.76), 0.105, 0.03)
        line.beam("timber", (x * 1.02, -0.26, 1.58), (x * 1.02, 0.26, 1.60), 0.075, 0.02)
    rope = [Vector((-1.72 + 3.44 * i / 16, 0, hang(-1.72 + 3.44 * i / 16))) for i in range(17)]
    line.add(kit.tube(rope, [0.011] * 17, 6), "wall_shaded")
    line.part("clothes")
    for x, wide, tall, paint, sway in (
        (-1.12, 0.62, 0.78, "snow", 0.4),
        (-0.42, 0.40, 0.46, "clothes_warm", 2.0),
        (0.20, 0.50, 0.60, "clothes_cool", 3.4),
        (0.98, 0.74, 0.70, "wall_lit", 1.1),
    ):
        line.add(cloth(wide, tall, sway, 0.0), paint, put(x, 0, hang(x) - 0.005), tone=0.6)
        if paint.startswith("clothes_cool"):
            for side in (-1, 1):
                sleeve = Matrix.Rotation(side * 0.55, 4, "Y")
                line.add(
                    cloth(0.16, 0.30, sway, 0.0), paint, put(x + side * 0.27, -0.01, hang(x) - 0.03) @ sleeve, tone=0.5
                )
        for side in (-1, 1):
            peg = put(x + side * wide * 0.40, 0, hang(x + side * wide * 0.4) - 0.045)
            line.add(kit.rounded((0.024, 0.04, 0.085), 0.007, 1.0), "timber-light", peg)
    line.part("body")
    tub = [(0.20, 0.0), (0.27, 0.20), (0.285, 0.21), (0.255, 0.205), (0.24, 0.12)]
    line.add(kit.turned(tub, 18), "timber-light", put(0.4, -0.55, 0.0))
    line.add(
        kit.turned([(0.232, 0.07), (0.247, 0.075), (0.255, 0.105), (0.24, 0.11)], 18),
        "stone-deep",
        put(0.4, -0.55, 0.0),
    )
    line.add(kit.blob(0.19, 0.55, 0.3, 3, 2), "snow", put(0.4, -0.55, 0.17))
    line.finish(folder)


if __name__ == "__main__":
    into = kit.start()
    for make in (woodpile, chopping_block, bench, barrel, fence, vegetables, washing):
        make(into)

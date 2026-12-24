"""What his anger leaves behind (#725): a hole that the wind has torn in a roof, the cloth that they
pull over it, and a broken tool.

blender --background --factory-startup --python models/hardship.py -- <folder> [names]

`torn_roof` lies on a roof. Its own up is away from the roof, and +y here, -z in the game, is up
the slope. torn_roof.gd finds the place for it on any house.
"""

import math
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit

UP = Vector((0, 0, 1))


def put(x: float, y: float, z: float, turn: float = 0.0) -> Matrix:
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(turn), 4, "Z")


def rim(i: int, count: int, grow: float = 1.0) -> Vector:
    """The hole's torn edge, wider than high."""
    a = math.tau * i / count
    ragged = 1.0 + 0.13 * math.sin(a * 3 + 1.0) + 0.09 * math.sin(a * 7 + 2.0)
    return Vector((0.62 * math.cos(a), 0.46 * math.sin(a), 0.0)) * ragged * grow


def torn_roof(folder: str) -> None:
    roof = kit.Building("torn_roof", seed=371, part="hole")
    draw = roof.random
    # Looking in, it's dark. The rafters and laths behind it still hold, some of them broken.
    dark = bmesh.new()
    top = [dark.verts.new(rim(i, 24) + UP * 0.050) for i in range(24)]
    foot = [dark.verts.new(rim(i, 24, 1.10) - UP * 0.12) for i in range(24)]
    for i in range(24):
        j = (i + 1) % 24
        dark.faces.new((foot[i], foot[j], top[j], top[i]))
    dark.faces.new(top)
    roof.add(dark, "eyes", tone=0.2, lods=(0, 1, 2))
    for x, low, high in ((-0.30, -0.44, 0.44), (0.10, -0.50, 0.06), (0.14, 0.24, 0.50), (0.46, -0.32, 0.32)):
        roof.beam("timber", (x, low, 0.055), (x + 0.01, high, 0.065), 0.075, 0.014)
    for y, left, right in ((0.20, -0.62, -0.10), (0.22, 0.28, 0.60), (-0.12, -0.60, 0.30), (-0.36, -0.10, 0.50)):
        turn = draw.uniform(-0.04, 0.04)
        roof.beam("timber-light", (left, y, 0.095), (right, y + turn, 0.105), 0.040, 0.008, lods=(0, 1))
    # What the wind has torn stands up all around: straw, or on a tiled roof broken tiles.
    roof.part("straw")
    bundles = [kit.Straw(draw, ("roof-straw", "roof", "roof-light", "roof-dark")) for _ in range(2)]
    for i in range(46):
        at = rim(i, 46, draw.uniform(1.02, 1.20))
        out = at.normalized()
        away = (out * draw.uniform(0.4, 1.0) + Vector((draw.uniform(-0.5, 0.5), -0.55, 0))).normalized()
        root = at - out * 0.05 + UP * 0.03
        tip = root + away * draw.uniform(0.20, 0.36) + UP * draw.uniform(0.02, 0.17)
        bundles[i % 3 > 0].bundle(root, tip, UP, draw.uniform(0.06, 0.10), 0.030)
    # A third of them is enough from farther off.
    for straw, lods in zip(bundles, ((0, 1), (0,)), strict=True):
        for paint, part in straw.parts.items():
            roof.add(part, paint, lods=lods)
    far = kit.tube([rim(i, 12, 1.12) + UP * 0.05 for i in range(13)], [0.085] * 13, 4)
    roof.add(far, "roof-straw", lods=(2,))
    roof.part("tiles")
    for i in range(26):
        at = rim(i, 26, draw.uniform(1.00, 1.20))
        turn = Matrix.Rotation(draw.uniform(-0.5, 0.5), 4, "Z") @ Matrix.Rotation(draw.uniform(-0.35, 0.35), 4, "X")
        lies = Matrix.Translation(at + UP * draw.uniform(0.05, 0.10)) @ turn
        size = (draw.uniform(0.12, 0.19), draw.uniform(0.13, 0.22), 0.030)
        near = (0, 1, 2) if i % 2 else (0, 1)
        roof.box("clay" if i % 3 else "clay-dark", size, lies, 0.006, lods=near)
    # A sailcloth over most of it, held by ropes, stones and a plank. The wind lifts a corner.
    roof.part("cloth")
    for steps, lods in ((14, (0,)), (7, (1,)), (4, (2,))):
        sheet = bmesh.new()
        rows = []
        for r in range(steps + 1):
            row = []
            for c in range(steps + 1):
                u, v = c / steps * 2 - 1, r / steps * 2 - 1
                x = 0.86 * u * (1.0 + 0.035 * math.sin(v * 5.0))
                y = 0.68 * v * (1.0 + 0.04 * math.sin(u * 4.0 + 1.0))
                inside = max(1.0 - math.hypot(u, v) ** 2, 0.0)
                # Over the torn edge it's high, and in the middle it hangs through.
                z = 0.055 + 0.21 * min(inside * 3.0, 1.0) - 0.09 * inside**2
                z += 0.016 * math.sin(u * 9 + v * 4) * (0.4 + inside)
                lifted = max(u + v - 1.35, 0.0)
                z += 0.42 * lifted
                row.append((x - 0.16 * lifted, y - 0.12 * lifted, z))
            rows.append(row)
        above = [[sheet.verts.new(at) for at in row] for row in rows]
        below = [[sheet.verts.new((x, y, z - 0.018)) for x, y, z in row] for row in rows]
        for r in range(steps):
            for c in range(steps):
                sheet.faces.new((above[r][c], above[r][c + 1], above[r + 1][c + 1], above[r + 1][c]))
                sheet.faces.new((below[r][c], below[r + 1][c], below[r + 1][c + 1], below[r][c + 1]))
        for i in range(steps):
            for one, other, over, under in (
                ((0, i), (0, i + 1), above, below),
                ((steps, i + 1), (steps, i), above, below),
                ((i + 1, 0), (i, 0), above, below),
                ((i, steps), (i + 1, steps), above, below),
            ):
                a, b = over[one[0]][one[1]], over[other[0]][other[1]]
                sheet.faces.new((under[one[0]][one[1]], under[other[0]][other[1]], b, a))
        roof.add(sheet, "wall_shaded", tone=0.75, lods=lods)
    roof.box("clothes_cool", (0.24, 0.20, 0.012), put(-0.42, -0.36, 0.250, 12) @ Matrix.Rotation(0.10, 4, "Y"), 0.0)
    for x, y, wide in ((-0.74, -0.56, 0.11), (0.70, -0.55, 0.12), (-0.72, 0.53, 0.10), (0.02, -0.62, 0.10)):
        stone = kit.blob(wide, 0.62, 0.2, 2, x * 7)
        roof.add(stone, "stone", put(x, y, 0.105), lods=(0,))
        roof.add(kit.blob(wide, 0.62, 0.1, 1, x), "stone", put(x, y, 0.105), lods=(1,))
        roof.add(kit.blob(wide, 0.62, 0.1, 0, x), "stone", put(x, y, 0.105), lods=(2,))
    roof.beam("timber-light", (-0.80, 0.60, 0.115), (0.44, 0.63, 0.125), 0.095, 0.012, lods=(0, 1, 2))
    budget = {"hole": (900, 500, 120), "straw": (1500, 1000, 200), "tiles": (1500, 700, 340)}
    roof.finish(folder, budget={**budget, "cloth": (1700, 800, 260)}, drop=(0.0, 0.0))


def broken_tool(folder: str) -> None:
    """An axe whose handle has snapped. Both pieces lie where they fell, with splinters."""
    tool = kit.Building("broken_tool", seed=372)
    draw = tool.random

    def splinters(at: Vector, way: Vector) -> None:
        side = way.cross(UP).normalized()
        for i in range(6):
            a = math.tau * i / 6
            foot = at + (side * math.cos(a) + UP * math.sin(a)) * 0.017
            tip = foot + way * draw.uniform(0.04, 0.10) + side * draw.uniform(-0.012, 0.012)
            tool.add(kit.tube([foot - way * 0.02, tip], [0.011, 0.002], 4), "path-light", lods=(0, 1))

    # The head's piece, with its blade in the ground.
    way = Vector((0.93, 0.30, 0.14)).normalized()
    head = Vector((-0.24, 0.03, 0.045))
    end = head + way * 0.25
    tool.add(kit.tube([head - way * 0.05, end], [0.026, 0.024], 8), "path-dark", lods=(0, 1, 2))
    splinters(end, way)
    outline = [(0.0, -0.055), (0.10, -0.085), (0.17, -0.11), (0.19, 0.0), (0.17, 0.11), (0.10, 0.075), (0.0, 0.055)]
    lies = Matrix.Translation(head + UP * 0.012) @ Matrix.Rotation(math.radians(-72), 4, "Z")
    tilted = lies @ Matrix.Rotation(math.radians(-13), 4, "Y") @ Matrix.Rotation(math.pi / 2, 4, "X")
    tool.add(kit.extruded(outline, 0.042, 0.008), "stone", tilted, lods=(0, 1, 2))
    # The long end, a step away.
    way = Vector((0.55, -0.83, 0.0)).normalized()
    start = Vector((0.13, 0.17, 0.026))
    tool.add(
        kit.tube([start, start + way * 0.24, start + way * 0.47], [0.024, 0.023, 0.028], 8), "path-dark", lods=(0, 1, 2)
    )
    splinters(start, -way)
    for _ in range(7):
        chip = put(draw.uniform(-0.12, 0.24), draw.uniform(-0.05, 0.30), 0.008, draw.uniform(0, 180))
        tool.box("path-light", (draw.uniform(0.04, 0.08), 0.013, 0.010), chip, 0.0, lods=(0,))
    tool.finish(folder, budget=(1200, 500, 160), drop=(0.0, 0.0))


if __name__ == "__main__":
    into = kit.start()
    for make in (torn_roof, broken_tool):
        make(into)

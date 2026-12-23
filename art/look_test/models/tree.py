"""Trees: a broad one, a slender birch, a pine and a rare old oak.

blender --background --factory-startup --python models/tree.py -- <folder>
"""

import math
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit

BALLS = [
    (Vector((0.0, 0.0, 3.25)), 1.12),
    (Vector((0.98, 0.15, 2.85)), 0.80),
    (Vector((-0.95, -0.30, 2.98)), 0.84),
    (Vector((0.15, -0.80, 2.72)), 0.74),
    (Vector((-0.15, 0.82, 2.95)), 0.80),
    (Vector((0.18, 0.05, 4.05)), 0.76),
]
MIDDLE = Vector((0.0, 0.0, 2.9))


def leaf(length: float) -> bmesh.types.BMesh:
    """A small folded leaf, thin but closed."""
    part = bmesh.new()
    wide = length * 0.32
    rim = [(0, 0, 0), (wide, length * 0.45, 0.02), (0, length, 0), (-wide, length * 0.45, 0.02)]
    rim = [part.verts.new(point) for point in rim]
    top, low = part.verts.new((0, length * 0.45, -0.012)), part.verts.new((0, length * 0.45, -0.03))
    for i in range(4):
        part.faces.new((rim[i], rim[(i + 1) % 4], top))
        part.faces.new((rim[(i + 1) % 4], rim[i], low))
    return part


def crown(tree: kit.Building, balls=BALLS, middle_of=MIDDLE, paints=("leaves", "second_leaf"), size_of=1.0) -> None:
    draw = tree.random
    first, second = paints
    low = min(at.z - r for at, r in balls)
    tall = max(at.z + r for at, r in balls) - low
    for ball, (middle, radius) in enumerate(balls):
        core = kit.blob(radius * 0.86, 0.92, 0.10, 2, ball)
        tree.add(core, first + "-dark", Matrix.Translation(middle), puff=middle_of, tone=0.2, leafy=True)
        count = int(25 * (radius / size_of) ** 2) + 7
        for i in range(count):
            # Spread evenly over the ball, with a little chance.
            z = 1.0 - 2.0 * (i + 0.5) / count
            angle = i * 2.39996 + draw.uniform(-0.3, 0.3)
            out = Vector((math.sqrt(1 - z * z) * math.cos(angle), math.sqrt(1 - z * z) * math.sin(angle), z))
            at = middle + out * radius * draw.uniform(0.84, 1.0)
            inside = any((at - other).length < size * 0.78 for j, (other, size) in enumerate(balls) if j != ball)
            if inside or (z < -0.75 and at.z < low + tall * 0.2):
                continue
            high = min(max((at.z - low) / tall, 0.0), 1.0)
            tone = min(max(0.18 + high * 0.62 + draw.uniform(-0.16, 0.16), 0.0), 1.0)
            size = draw.uniform(0.29, 0.44) * size_of
            paint = draw.choice([first, first, second] if high < 0.5 else [second, first])
            if high > 0.62 and draw.random() < 0.22:
                paint, tone = second, 1.0
            clump = kit.blob(size, 0.80, 0.26, 1, i * 0.9 + ball * 7)
            tree.add(clump, paint, Matrix.Translation(at), puff=middle_of, tone=tone, leafy=True)
            for _ in range(3):
                way = (out + Vector([draw.gauss(0, 0.62) for _ in range(3)])).normalized()
                lies = (way + Vector((0, 0, -0.5)) + Vector([draw.gauss(0, 0.5) for _ in range(3)])).normalized()
                turn = lies.to_track_quat("Y", "Z").to_matrix().to_4x4()
                place = Matrix.Translation(at + way * size * 0.88) @ turn
                bright = min(tone + draw.uniform(0.0, 0.3), 1.0)
                tree.add(
                    leaf(draw.uniform(0.15, 0.22) * size_of),
                    paint,
                    place,
                    puff=middle_of,
                    tone=bright,
                    lods=(0,),
                    leafy=True,
                )


def trunk(tree: kit.Building) -> None:
    draw = tree.random
    part = bmesh.new()
    sides, rings = 28, []
    heights = [-0.1, 0.0, 0.08, 0.2, 0.36, 0.6, 0.9, 1.25, 1.6, 2.0, 2.4]
    for z in heights:
        flare = 0.20 * math.exp(-max(z, 0.0) * 4.2)
        ring = []
        for k in range(sides):
            angle = math.tau * k / sides
            ridge = 0.026 * (1 if k % 2 else -1) + 0.012 * math.sin(3 * angle + z * 2)
            root = flare * (0.5 + 0.9 * max(math.cos(angle * 5 + 0.7), 0.0))
            r = 0.255 - 0.045 * min(z, 2.0) + root + ridge * (1 + flare * 2)
            twist = angle + z * 0.16
            sway = 0.10 * math.sin(z * 1.1)
            ring.append(part.verts.new((sway + r * math.cos(twist), 0.05 * z + r * math.sin(twist), z)))
        rings.append(ring)
    for a, b in zip(rings, rings[1:], strict=False):
        for k in range(sides):
            j = (k + 1) % sides
            part.faces.new((a[k], a[j], b[j], b[k]))
    part.faces.new(reversed(rings[0]))
    part.faces.new(rings[-1])
    tree.add(part, "timber")
    for i in range(6):
        angle = math.tau * i / 6 + draw.uniform(-0.25, 0.25)
        way = Vector((math.cos(angle), math.sin(angle), 0))
        bent = Vector((-way.y, way.x, 0)) * draw.uniform(-0.14, 0.14)
        far = draw.uniform(0.62, 0.95)
        points = [
            way * 0.20 + Vector((0, 0, 0.17)),
            way * 0.40 + bent * 0.4 + Vector((0, 0, 0.055)),
            way * 0.62 * far + bent + Vector((0, 0, 0.015)),
            way * far + bent * 1.8 + Vector((0, 0, -0.06)),
        ]
        tree.add(kit.tube(points, [0.115, 0.085, 0.055, 0.02], 8), "timber")
    limbs = [
        ([(0.1, 0.08, 1.55), (0.42, 0.10, 2.0), (0.85, 0.15, 2.45)], [0.13, 0.095, 0.05]),
        ([(0.08, 0.08, 1.7), (-0.35, -0.08, 2.15), (-0.8, -0.25, 2.6)], [0.13, 0.095, 0.05]),
        ([(0.1, 0.05, 1.5), (0.14, -0.38, 1.98), (0.18, -0.72, 2.4)], [0.10, 0.075, 0.04]),
        # The bare branch, with a twig.
        (
            [(0.0, 0.05, 1.22), (-0.32, -0.10, 1.42), (-0.62, -0.14, 1.72), (-0.76, -0.2, 2.02)],
            [0.075, 0.055, 0.036, 0.016],
        ),
        ([(-0.40, -0.12, 1.49), (-0.62, -0.28, 1.54), (-0.78, -0.36, 1.66)], [0.032, 0.022, 0.01]),
    ]
    for points, radii in limbs:
        tree.add(kit.tube([Vector(point) for point in points], radii, 9), "timber")
    knot = Matrix.Translation((0.16, -0.17, 0.95)) @ Matrix.Rotation(math.radians(74), 4, "X")
    ring = [(0.055, -0.03), (0.085, 0.02), (0.075, 0.045), (0.045, 0.02)]
    tree.add(kit.turned(ring, 12), "timber-dark", knot)
    for i in range(10):
        angle = draw.uniform(2.2, 4.2)
        z = draw.uniform(0.05, 0.7)
        at = Vector((0.30 * math.cos(angle), 0.30 * math.sin(angle), z)) * (1.0 if z > 0.25 else 1.12)
        at.z = z
        tree.add(kit.blob(draw.uniform(0.04, 0.085), 0.8, 0.3, 1, i), "leaves", Matrix.Translation(at))


def far_trunk(tree: kit.Building) -> None:
    """Call it right after trunk(): from afar the bark and roots are one simple shape."""
    tree.near_only()
    line = [Vector((0, 0, -0.1)), Vector((0.08, 0.05, 1.2)), Vector((0.06, 0.1, 2.5))]
    tree.add(kit.tube(line, [0.40, 0.23, 0.16], 5), "timber", lods=(2,))


def birch(folder: str) -> None:
    """Slender and pale, with a light crown: gold in autumn, bare in winter."""
    tree = kit.Building("tree_02", seed=8)
    draw = tree.random
    line = [Vector((0, 0, -0.1)), Vector((0.02, 0, 0.5)), Vector((0.08, 0.02, 1.5)), Vector((0.02, 0.06, 2.7))]
    line.append(Vector((0.08, 0.05, 4.0)))
    tree.add(kit.tube(line, [0.17, 0.12, 0.10, 0.075, 0.03], 10), "hair_elder-light", tone=0.9)
    for i in range(13):
        # Dark scars on the white bark.
        z = 0.25 + i * 0.19
        angle = draw.uniform(0, math.tau)
        at = Vector((0.02 + 0.03 * z + 0.105 * math.cos(angle), 0.105 * math.sin(angle), z))
        tree.add(kit.blob(0.05, 0.35, 0.1, 1, i), "stone-deep", Matrix.Translation(at), lods=(0,))
    for a, b, r in (((0.06, 0.02, 1.4), (0.5, 0.1, 2.3), 0.05), ((0.05, 0.04, 1.8), (-0.42, -0.1, 2.7), 0.045)):
        tree.add(
            kit.tube(
                [Vector(a), Vector(a).lerp(Vector(b), 0.5) + Vector((0, 0, -0.06)), Vector(b)], [r, r * 0.7, 0.02], 7
            ),
            "hair_elder-light",
        )
    balls = [
        (Vector((0.05, 0.05, 3.9)), 0.62),
        (Vector((0.35, 0.05, 3.1)), 0.66),
        (Vector((-0.38, -0.05, 3.25)), 0.62),
        (Vector((0.02, -0.32, 2.5)), 0.58),
        (Vector((0.05, 0.38, 2.6)), 0.56),
        (Vector((0.08, 0.05, 4.5)), 0.40),
    ]
    crown(tree, balls, Vector((0.05, 0.05, 3.2)), ("near_hills", "near_hills"), 0.8)
    tree.finish(folder, budget=BUDGET, drop=DROP)


def pine(folder: str) -> None:
    """Tiers of drooping boughs. It stays green all year."""
    tree = kit.Building("tree_03", seed=9)
    draw = tree.random
    trunk_line = [Vector((0, 0, -0.1)), Vector((0, 0, 0.3)), Vector((0.03, 0, 2.0)), Vector((0, 0, 4.6))]
    tree.add(kit.tube(trunk_line, [0.24, 0.16, 0.11, 0.03], 10), "timber")
    tiers = 7
    for tier in range(tiers):
        t = tier / (tiers - 1)
        z, radius = 0.95 + t * 3.35, 1.22 * (1.0 - t) ** 0.85 + 0.20
        count = round(5 + radius * 7)
        for i in range(count):
            angle = math.tau * (i + 0.5 * (tier % 2)) / count + draw.uniform(-0.1, 0.1)
            way = Vector((math.cos(angle), math.sin(angle), 0))
            far = radius * draw.uniform(0.88, 1.10)
            # A bough: thick at the trunk, drooping, turned up a little at the tip.
            line = [way * 0.04 + Vector((0, 0, z + 0.36)), way * far * 0.55 + Vector((0, 0, z + 0.14))]
            line += [way * far * 0.9 + Vector((0, 0, z - 0.12)), way * far * 1.06 + Vector((0, 0, z - 0.10))]
            fat = 0.62 * far / (count / 6.0) ** 0.8 + 0.05
            bough = kit.tube(line, [fat * 0.5, fat * 0.95, fat * 0.55, 0.015], 6)
            for vert in bough.verts:
                vert.co.z = z + (vert.co.z - z) * 0.9
            paint = draw.choice(["green-dark", "green-dark", "green"])
            tree.add(bough, paint, puff=Vector((0, 0, z - 0.7)), tone=0.15 + 0.55 * t + draw.uniform(-0.1, 0.2))
    top = kit.turned([(0.16, 4.25), (0.10, 4.6), (0.01, 5.0)], 7)
    tree.add(top, "green", tone=0.8)
    tree.near_only()
    tree.add(kit.tube([Vector((0, 0, -0.1)), Vector((0, 0, 1.4))], [0.24, 0.13], 5), "timber", lods=(2,))
    for i in range(5):
        # From afar: five cones.
        z, wide = 0.85 + i * 0.72, 1.42 * (1.0 - i / 5) ** 0.8
        cone = kit.turned([(wide, z), (wide * 0.30 + 0.02, z + 1.0)], 9)
        tree.add(cone, "green-dark" if i < 4 else "green", tone=0.2 + 0.15 * i, lods=(2,))
    tree.finish(folder, budget=BUDGET, drop=(0.02, 0.10))


def old_oak(folder: str) -> None:
    """A rare old oak, wide and heavy, with a crown of many clumps."""
    tree = kit.Building("old_oak", seed=21)
    trunk(tree)
    for piece in tree.pieces:
        piece["verts"] = [(at * 1.5, tone) for at, tone in piece["verts"]]
    balls = [(at * 1.5, r * 1.5) for at, r in BALLS]
    balls += [(Vector((1.9, -0.9, 4.0)), 0.95), (Vector((-1.8, 0.8, 4.1)), 1.0), (Vector((-0.9, -1.5, 3.9)), 0.9)]
    crown(tree, balls, MIDDLE * 1.5, ("leaves", "second_leaf"), 1.35)
    tree.finish(folder, budget=(9000, 2500, 500), drop=DROP)


BUDGET = (5000, 1500, 300)
DROP = (0.055, 0.12)

if __name__ == "__main__":
    into = kit.start()
    broad = kit.Building("tree", seed=5)
    trunk(broad)
    far_trunk(broad)
    crown(broad)
    broad.finish(into, budget=BUDGET, drop=DROP)
    birch(into)
    pine(into)
    old_oak(into)

"""A broad old tree: a crown of leaf clumps on a trunk with bark, roots and a bare branch.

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


def crown(tree: kit.Building) -> None:
    draw = tree.random
    for ball, (middle, radius) in enumerate(BALLS):
        core = kit.blob(radius * 0.86, 0.92, 0.10, 3, ball)
        tree.add(core, "leaves-dark", Matrix.Translation(middle), puff=MIDDLE, tone=0.2)
        count = int(40 * radius * radius) + 8
        for i in range(count):
            # Spread evenly over the ball, with a little chance.
            z = 1.0 - 2.0 * (i + 0.5) / count
            angle = i * 2.39996 + draw.uniform(-0.3, 0.3)
            out = Vector((math.sqrt(1 - z * z) * math.cos(angle), math.sqrt(1 - z * z) * math.sin(angle), z))
            at = middle + out * radius * draw.uniform(0.84, 1.0)
            inside = any((at - other).length < size * 0.78 for j, (other, size) in enumerate(BALLS) if j != ball)
            if inside or (z < -0.75 and at.z < 2.4):
                continue
            high = min(max((at.z - 2.0) / 2.8, 0.0), 1.0)
            tone = min(max(0.18 + high * 0.62 + draw.uniform(-0.16, 0.16), 0.0), 1.0)
            size = draw.uniform(0.25, 0.40)
            paint = draw.choice(["leaves", "leaves", "second_leaf"] if high < 0.5 else ["second_leaf", "leaves"])
            if high > 0.62 and draw.random() < 0.22:
                paint, tone = "second_leaf", 1.0
            clump = kit.blob(size, 0.80, 0.26, 2, i * 0.9 + ball * 7)
            tree.add(clump, paint, Matrix.Translation(at), puff=MIDDLE, tone=tone)
            for _ in range(5):
                way = (out + Vector([draw.gauss(0, 0.62) for _ in range(3)])).normalized()
                lies = (way + Vector((0, 0, -0.5)) + Vector([draw.gauss(0, 0.5) for _ in range(3)])).normalized()
                turn = lies.to_track_quat("Y", "Z").to_matrix().to_4x4()
                place = Matrix.Translation(at + way * size * 0.88) @ turn
                bright = min(tone + draw.uniform(0.0, 0.3), 1.0)
                tree.add(leaf(draw.uniform(0.13, 0.20)), paint, place, puff=MIDDLE, tone=bright)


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
    for i in range(16):
        angle = draw.uniform(2.2, 4.2)
        z = draw.uniform(0.05, 0.7)
        at = Vector((0.30 * math.cos(angle), 0.30 * math.sin(angle), z)) * (1.0 if z > 0.25 else 1.12)
        at.z = z
        tree.add(kit.blob(draw.uniform(0.04, 0.085), 0.8, 0.3, 1, i), "leaves", Matrix.Translation(at))


if __name__ == "__main__":
    folder = kit.start()
    oak = kit.Building("tree", seed=5)
    trunk(oak)
    crown(oak)
    oak.finish(folder)

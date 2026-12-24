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


def pine(folder: str, name="tree_03", seed=9, tiers=7, low=0.95, tall=5.0, wide=1.42, thick=0.16, budget=None) -> None:
    """Tiers of drooping boughs, from `low` to its tip. It stays green all year."""
    tree = kit.Building(name, seed=seed)
    draw = tree.random
    trunk_line = [Vector((0, 0, -0.1)), Vector((0, 0, 0.3)), Vector((0.03, 0, 0.4 * tall)), Vector((0, 0, 0.92 * tall))]
    tree.add(kit.tube(trunk_line, [thick * 1.5, thick, thick * 0.69, 0.03], 10), "timber")
    for tier in range(tiers):
        t = tier / (tiers - 1)
        z, radius = low + t * (0.86 * tall - low), (wide - 0.20) * (1.0 - t) ** 0.85 + 0.14 * wide
        count = round(5 + radius * 7)
        for i in range(count):
            angle = math.tau * (i + 0.5 * (tier % 2)) / count + draw.uniform(-0.1, 0.1)
            way = Vector((math.cos(angle), math.sin(angle), 0))
            far = radius * draw.uniform(0.88, 1.10)
            # A bough: thick at the trunk, drooping, turned up a little at the tip.
            drop = min(wide / 1.42, 1.0)
            line = [way * 0.04 + Vector((0, 0, z + 0.36 * drop)), way * far * 0.55 + Vector((0, 0, z + 0.14 * drop))]
            line += [
                way * far * 0.9 + Vector((0, 0, z - 0.12 * drop)),
                way * far * 1.06 + Vector((0, 0, z - 0.10 * drop)),
            ]
            fat = 0.62 * far / (count / 6.0) ** 0.8 + 0.035 * wide
            bough = kit.tube(line, [fat * 0.5, fat * 0.95, fat * 0.55, 0.015], 6)
            for vert in bough.verts:
                vert.co.z = z + (vert.co.z - z) * 0.9
            paint = draw.choice(["green-dark", "green-dark", "green"])
            tree.add(bough, paint, puff=Vector((0, 0, z - 0.7)), tone=0.15 + 0.55 * t + draw.uniform(-0.1, 0.2))
    top = kit.turned([(0.11 * wide, 0.85 * tall), (0.07 * wide, 0.92 * tall), (0.01, tall)], 7)
    tree.add(top, "green", tone=0.8)
    tree.near_only()
    foot = [Vector((0, 0, -0.1)), Vector((0, 0, low + 0.45))]
    tree.add(kit.tube(foot, [thick * 1.5, thick * 0.8], 5), "timber", lods=(2,))
    for i in range(5):
        # From afar: five cones.
        apart = (tall - low) / 5.6
        z, out = low - 0.10 + i * apart, wide * (1.0 - i / 5) ** 0.8
        cone = kit.turned([(out, z), (out * 0.30 + 0.02, z + 1.39 * apart)], 9)
        tree.add(cone, "green-dark" if i < 4 else "green", tone=0.2 + 0.15 * i, lods=(2,))
    tree.finish(folder, budget=budget or BUDGET, drop=(0.02, 0.10))


def tall_broad(folder: str) -> None:
    """One that has grown up between others: a long trunk, and a narrow crown high up in the light."""
    tree = kit.Building("tall_tree", seed=31)
    trunk(tree)
    far_trunk(tree)

    def higher(at: Vector) -> Vector:
        return Vector((at.x * 0.96, at.y * 0.96, at.z * (1.0 if at.z < 0.5 else 1.72) - (0.0 if at.z < 0.5 else 0.36)))

    for piece in tree.pieces:
        piece["verts"] = [(higher(at), tone) for at, tone in piece["verts"]]
    balls = [((0.05, 0.05, 4.75), 0.98), ((0.62, 0.20, 4.25), 0.74), ((-0.60, -0.22, 4.40), 0.76)]
    balls += [((0.10, -0.60, 4.15), 0.68), ((-0.10, 0.62, 4.40), 0.70), ((0.12, 0.05, 5.65), 0.80)]
    balls += [((-0.15, 0.10, 6.30), 0.55)]
    crown(tree, [(Vector(at), size) for at, size in balls], Vector((0, 0, 4.8)))
    tree.finish(folder, budget=BUDGET, drop=DROP)


def tall_birch(folder: str) -> None:
    """Thin and very high, with its leaves only near the top."""
    tree = kit.Building("tall_tree_02", seed=32)
    draw = tree.random
    line = [Vector((0, 0, -0.1)), Vector((0.02, 0, 0.5)), Vector((0.12, 0.03, 2.4)), Vector((0.04, 0.10, 4.4))]
    line.append(Vector((0.14, 0.08, 6.0)))
    tree.add(kit.tube(line, [0.19, 0.135, 0.115, 0.08, 0.03], 10), "hair_elder-light", tone=0.9, lods=(0, 1, 2))
    for i in range(18):
        z, angle = 0.25 + i * 0.21, draw.uniform(0, math.tau)
        at = Vector((0.02 + 0.045 * z + 0.115 * math.cos(angle), 0.115 * math.sin(angle), z))
        tree.add(kit.blob(0.055, 0.35, 0.1, 1, i), "stone-deep", Matrix.Translation(at), lods=(0,))
    for a, b in (((0.10, 0.04, 3.0), (0.52, 0.12, 4.0)), ((0.08, 0.06, 3.4), (-0.42, -0.10, 4.4))):
        bent = [Vector(a), Vector(a).lerp(Vector(b), 0.5) + Vector((0, 0, -0.07)), Vector(b)]
        tree.add(kit.tube(bent, [0.05, 0.036, 0.02], 7), "hair_elder-light")
    balls = [((0.10, 0.06, 5.5), 0.62), ((0.40, 0.08, 4.7), 0.64), ((-0.34, -0.05, 4.9), 0.60)]
    balls += [((0.06, -0.30, 4.1), 0.54), ((0.10, 0.40, 4.3), 0.54), ((0.14, 0.08, 6.15), 0.42)]
    crown(
        tree, [(Vector(at), size) for at, size in balls], Vector((0.08, 0.05, 4.9)), ("near_hills", "near_hills"), 0.8
    )
    tree.finish(folder, budget=BUDGET, drop=DROP)


YOUNG = (2600, 900, 220)


def young_broad(folder: str) -> None:
    """As high as a door and a half: a thin straight stem, and its first real crown."""
    tree = kit.Building("young_tree", seed=33)
    line = [Vector((0, 0, -0.1)), Vector((0.0, 0.01, 0.25)), Vector((0.04, 0.0, 0.95)), Vector((0.0, 0.03, 1.75))]
    tree.add(kit.tube(line, [0.105, 0.066, 0.050, 0.024], 9), "timber", lods=(0, 1, 2))
    for a, b in (((0.03, 0.0, 1.0), (0.30, 0.06, 1.45)), ((0.03, 0.01, 1.1), (-0.28, -0.10, 1.55))):
        tree.add(kit.tube([Vector(a), Vector(b)], [0.028, 0.014], 6), "timber", lods=(0, 1))
    balls = [((0.0, 0.0, 1.85), 0.50), ((0.30, 0.08, 1.58), 0.36), ((-0.28, -0.10, 1.66), 0.38)]
    balls += [((0.05, 0.02, 2.28), 0.34)]
    crown(tree, [(Vector(at), size) for at, size in balls], Vector((0, 0, 1.7)), size_of=0.58)
    tree.finish(folder, budget=YOUNG, drop=DROP)


def young_birch(folder: str) -> None:
    """A thin pale whip with a light crown."""
    tree = kit.Building("young_tree_02", seed=34)
    line = [Vector((0, 0, -0.1)), Vector((0.02, 0, 0.6)), Vector((0.06, 0.02, 1.5)), Vector((0.02, 0.04, 2.45))]
    tree.add(kit.tube(line, [0.075, 0.048, 0.038, 0.014], 8), "hair_elder-light", tone=0.9, lods=(0, 1, 2))
    for i in range(6):
        angle = tree.random.uniform(0, math.tau)
        at = Vector((0.03 + 0.046 * math.cos(angle), 0.046 * math.sin(angle), 0.25 + i * 0.2))
        tree.add(kit.blob(0.024, 0.35, 0.1, 1, i), "stone-deep", Matrix.Translation(at), lods=(0,))
    balls = [((0.04, 0.02, 2.15), 0.34), ((0.20, 0.05, 1.70), 0.32), ((-0.18, -0.04, 1.82), 0.32)]
    balls += [((0.03, 0.04, 2.55), 0.22)]
    middle = Vector((0.04, 0.02, 1.9))
    crown(tree, [(Vector(at), size) for at, size in balls], middle, ("near_hills", "near_hills"), 0.52)
    tree.finish(folder, budget=YOUNG, drop=DROP)


def seedlings(folder: str) -> None:
    """The first years, one of each kind, not higher than a knee: easy to step over, and to miss."""
    for name, seed, line, radii, bark, tall, count, long, paint in (
        (
            "seedling",
            35,
            [(0.012, 0, 0.14), (0, 0.01, 0.30)],
            [0.014, 0.010, 0.005],
            "timber-light",
            0.30,
            9,
            0.15,
            "leaves",
        ),
        (
            "seedling_02",
            36,
            [(0.02, 0, 0.22), (0.012, 0.01, 0.46)],
            [0.012, 0.009, 0.004],
            "hair_elder",
            0.46,
            12,
            0.085,
            "near_hills",
        ),
    ):
        tree = kit.Building(name, seed=seed)
        stem = [Vector((0, 0, -0.04)), *(Vector(at) for at in line)]
        tree.add(kit.tube(stem, radii, 5), bark, lods=(0, 1, 2))
        for i in range(count):
            up = 0.30 + 0.70 * i / (count - 1)
            turn = Matrix.Rotation(i * 2.39996, 4, "Z") @ Matrix.Rotation(math.radians(18 + 34 * up), 4, "X")
            size = long * (1.15 - 0.45 * up)
            at = Matrix.Translation((0.006, 0.004, tall * up))
            tone = 0.35 + 0.6 * up
            tree.add(leaf(size), paint, at @ turn, tone=tone, lods=(0, 1, 2), leafy=paint == "leaves")
        tree.finish(folder, budget=(420, 420, 420), drop=(0.0, 0.0))
    fir = kit.Building("seedling_03", seed=37)
    fir.add(kit.tube([Vector((0, 0, -0.04)), Vector((0, 0, 0.12))], [0.016, 0.012], 5), "timber", lods=(0, 1, 2))
    for i in range(4):
        out, z = 0.135 * (1.0 - i / 4.6), 0.06 + 0.085 * i
        tier = kit.turned([(out, z), (out * 0.92, z + 0.018), (out * 0.28, z + 0.125)], 8)
        for k, vert in enumerate(tier.verts):
            # Its boughs end in points.
            if vert.co.z < z + 0.03 and k % 2:
                vert.co.xy *= 0.72
        fir.add(tier, "green-dark" if i < 2 else "green", tone=0.25 + 0.2 * i, lods=(0, 1, 2))
    fir.finish(folder, budget=(420, 420, 420), drop=(0.0, 0.0))


def felled(folder: str) -> None:
    """What lies there once somebody has cut the branches off: a trunk in four pieces, `log_1` to
    `log_4`, which go home one by one from the thin end, and the `branches` in a heap beside it.
    It lies along +z, away from its stump, which stands in the middle."""
    for name, seed, paint, end, leaves, thick, scars in (
        ("felled", 38, "timber", "path", ("leaves", "second_leaf"), (0.235, 0.215, 0.185, 0.15, 0.11), 0),
        (
            "felled_02",
            39,
            "hair_elder-light",
            "wall_shaded",
            ("near_hills", "near_hills"),
            (0.135, 0.12, 0.105, 0.085, 0.06),
            4,
        ),
        ("felled_03", 40, "timber", "path", ("green-dark", "green"), (0.165, 0.15, 0.13, 0.10, 0.07), 0),
    ):
        tree = kit.Building(name, seed=seed, part="branches")
        draw = tree.random
        # The heap: thin branches this way and that, with leaves that still hold on.
        for i in range(9):
            at = Vector((0.95 + draw.uniform(-0.22, 0.22), -2.0 + draw.uniform(-0.55, 0.55), 0.05 + 0.035 * i))
            turn = draw.uniform(-0.9, 0.9) + (math.pi if i % 2 else 0.0)
            way = Vector((math.sin(turn) * 0.55, math.cos(turn), draw.uniform(-0.03, 0.10)))
            long = draw.uniform(0.55, 0.85)
            twig = [at - way * long, at + way * long * 0.2, at + way * long + Vector((0, 0, -0.03))]
            tree.add(kit.tube(twig, [0.032, 0.022, 0.008], 6), paint, lods=(0, 1))
            for k in range(3):
                tip = at + way * long * (0.35 + 0.3 * k)
                clump = kit.blob(draw.uniform(0.15, 0.23), 0.62, 0.30, 1, i * 3 + k)
                tone = draw.uniform(0.2, 0.8)
                is_leafy = leaves[0] == "leaves"
                tree.add(clump, draw.choice(leaves), Matrix.Translation(tip), tone=tone, lods=(0, 1), leafy=is_leafy)
                if k == 1:
                    lump = kit.blob(0.27, 0.62, 0.20, 0, i)
                    tree.add(lump, leaves[i % 2], Matrix.Translation(tip), tone=tone, lods=(2,), leafy=is_leafy)
        from_stump, long = 0.62, 0.86
        for i in range(4):
            tree.part(f"log_{4 - i}")
            # Sawn through, and each piece has rolled a little.
            y, r, next_r = -(from_stump + i * long), thick[i], thick[i + 1]
            x = 0.03 * math.sin(i * 2.1)
            ends = [Vector((x, y - 0.012, r * 0.92)), Vector((x + 0.01, y - long + 0.012, next_r * 0.92))]
            middle = ends[0].lerp(ends[1], 0.5) + Vector((0.012, 0, 0.006))
            tree.add(kit.tube([ends[0], middle, ends[1]], [r, (r + next_r) / 2, next_r], 12), paint, lods=(0, 1))
            tree.add(kit.tube([ends[0], ends[1]], [r, next_r], 6), paint, lods=(2,))
            for at, wide, side in ((ends[0], r, 1), (ends[1], next_r, -1)):
                face = Matrix.Translation(at) @ Matrix.Rotation(-side * math.pi / 2, 4, "X")
                tree.add(kit.turned([(wide * 0.90, -0.006), (wide * 0.88, 0.006)], 12), end, face, lods=(0, 1))
                heart = kit.turned([(wide * 0.45, 0.0), (wide * 0.43, 0.009)], 10)
                tree.add(heart, "wall_shaded" if end == "path" else "path-light", face.copy(), lods=(0,))
            # Where a branch was: a stub, and its pale wound.
            for k in range(2):
                a = draw.uniform(0.35, 2.8)
                out = Vector((math.cos(a), 0, math.sin(a)))
                foot = Vector((x, y - long * (0.3 + 0.4 * k), r * 0.92)) + out * (r + next_r) * 0.40
                tree.add(kit.tube([foot, foot + out * 0.09], [0.040, 0.034], 7), paint, lods=(0,))
                tree.add(kit.blob(0.030, 1.0, 0.0, 1), end, Matrix.Translation(foot + out * 0.082), lods=(0,))
            for k in range(scars):
                a = draw.uniform(0.2, 2.9)
                at = Vector(
                    (x + math.cos(a) * r * 0.97, y - long * (k + 0.5) / scars, r * 0.92 + math.sin(a) * r * 0.97)
                )
                tree.add(kit.blob(0.036, 0.5, 0.1, 1, k), "stone-deep", Matrix.Translation(at), lods=(0,))
        parts = {f"log_{i + 1}": (700, 320, 160) for i in range(4)}
        tree.finish(folder, budget={**parts, "branches": (2600, 1500, 700)}, drop=(0.0, 0.0))


def birch_stump(folder: str) -> None:
    """Thin and white, with a pale top and a few chips."""
    tree = kit.Building("birch_stump", seed=41)
    draw = tree.random
    side = kit.turned([(0.20, -0.05), (0.155, 0.06), (0.135, 0.22), (0.135, 0.36)], 11)
    tree.add(side, "hair_elder-light", tone=0.9, lods=(0, 1, 2))
    for i, (r, paint) in enumerate(((0.118, "wall_shaded"), (0.07, "path-light"))):
        tree.add(kit.turned([(r, 0.36), (r, 0.368 + 0.006 * i)], 11), paint, lods=(0, 1, 2) if i == 0 else (0,))
    for i in range(5):
        a = draw.uniform(0, math.tau)
        at = Vector((0.138 * math.cos(a), 0.138 * math.sin(a), 0.08 + 0.05 * i))
        tree.add(kit.blob(0.034, 0.4, 0.1, 1, i), "stone-deep", Matrix.Translation(at), lods=(0,))
    for _ in range(8):
        far, a = draw.uniform(0.28, 0.62), draw.uniform(0, math.tau)
        chip = Matrix.Translation((far * math.cos(a), far * math.sin(a), 0.0)) @ Matrix.Rotation(
            draw.uniform(0, 3), 4, "Z"
        )
        tree.box("wall_shaded", (0.09, 0.045, 0.02), chip, 0.0, lods=(0,))
    tree.finish(folder, budget=(900, 400, 200), drop=(0.0, 0.0))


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
    # Other ages, for a real forest.
    tall_broad(into)
    tall_birch(into)
    pine(into, "tall_tree_03", 42, tiers=10, low=1.70, tall=7.4, wide=1.38, thick=0.19)
    young_broad(into)
    young_birch(into)
    pine(into, "young_tree_03", 43, tiers=6, low=0.30, tall=2.4, wide=0.92, thick=0.06, budget=YOUNG)
    seedlings(into)
    felled(into)
    birch_stump(into)

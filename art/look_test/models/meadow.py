"""What makes the ground lush: ferns, roots, clumps, low tufts, drifts of flowers, moss and leaves.

The game draws hundreds of each at once, so every one is a single small mesh. Blades and leaves
are bent strips of a few triangles, not tubes.

blender --background --factory-startup --python models/meadow.py -- <folder>
"""

import math
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit

UP = Vector((0, 0, 1))
# Light falls on leaves as if they were one soft mound around this point under the ground.
MOUND = Vector((0, 0, -0.6))
# Not the trees' leaf colour: that one turns orange in autumn, and a meadow only gets paler.
STEMS = "grass-dark"


def around(i: int, start: float = 0.0) -> Vector:
    """The next way out from the middle. Never twice the same, and evenly spread."""
    angle = start + i * 2.4
    return Vector((math.cos(angle), math.sin(angle), 0))


def strip(line: list[Vector], wides: list[float], tones: list[float], both: bool, fold: float = 0.35):
    """A leaf or a blade along a line, folded a little along its middle, with a pointed tip.
    Only what stands up needs `both` sides."""
    part = bmesh.new()
    layer = part.verts.layers.float.new("tone")
    for flip in (False, True) if both else (False,):
        rows = []
        for i, (at, wide, tone) in enumerate(zip(line, wides, tones, strict=True)):
            ahead = line[min(i + 1, len(line) - 1)] - line[max(i - 1, 0)]
            side = ahead.cross(UP)
            side = side.normalized() if side.length > 1e-5 else Vector((1, 0, 0))
            lift = side.cross(ahead).normalized() * wide * fold
            spots = [at] if wide == 0.0 else [at - side * wide + lift, at + side * wide + lift]
            row = [part.verts.new(spot) for spot in spots]
            for vert in row:
                vert[layer] = tone
            rows.append(row)
        for a, b in zip(rows, rows[1:], strict=False):
            face = [*a, *reversed(b)]
            part.faces.new(list(reversed(face)) if flip else face)
    return part


def blade(thing, foot: Vector, way: Vector, tall: float, wide: float, paint: str, tone: float, bend=0.5) -> None:
    """A standing blade of grass. It's dark at the root, so it grows out of the ground."""
    line = [foot, foot + way * tall * bend * 0.3 + UP * tall * 0.58, foot + way * tall * bend + UP * tall]
    part = strip(line, [wide, wide * 0.85, 0.0], [tone * 0.1, tone * 0.75, tone], True)
    thing.add(part, paint, puff=MOUND, closed=False)


def done(thing, folder: str) -> None:
    thing.finish(folder, budget=(600,), levels=1, soft_from=(9999,))


def clumps(folder: str) -> None:
    """More kinds of grass, so that a meadow has high, low and broad spots."""
    full = kit.Building("grass_02", seed=31)
    draw = full.random
    for i in range(28):
        way = around(i)
        foot = way * draw.uniform(0.0, 0.17)
        blade(
            full, foot, way, draw.uniform(0.14, 0.33), 0.015, "grass", draw.uniform(0.35, 0.9), draw.uniform(0.3, 0.7)
        )
    done(full, folder)

    broad = kit.Building("grass_03", seed=37)
    draw = broad.random
    for i in range(13):
        way = around(i)
        paint = STEMS if i % 3 else "grass"
        foot = way * draw.uniform(0.0, 0.05)
        blade(broad, foot, way, draw.uniform(0.13, 0.25), 0.040, paint, draw.uniform(0.5, 0.95), draw.uniform(0.8, 1.3))
    done(broad, folder)

    # It lies on the ground and is only seen from above, so it has one side and costs next to nothing.
    low = kit.Building("ground_tuft", seed=41)
    draw = low.random
    for i in range(30):
        way = around(i)
        far = draw.uniform(0.0, 0.24)
        long, high = draw.uniform(0.10, 0.20), draw.uniform(0.035, 0.085)
        foot = way * far + UP * -0.004
        line = [foot, foot + way * long * 0.5 + UP * high, foot + way * long + UP * high * 0.55]
        tone = draw.uniform(0.35, 0.95)
        strip_ = strip(line, [0.016, 0.021, 0.0], [tone * 0.25, tone * 0.8, tone], False)
        low.add(strip_, "grass", puff=MOUND, closed=False)
    done(low, folder)


def frond(thing, foot: Vector, way: Vector, long: float, rise: float, pairs: int, tone: float) -> None:
    """One leaf of a fern: it goes up, bends over, and its side leaves get shorter to the tip."""
    side = way.cross(UP)

    def at(t: float) -> Vector:
        return foot + way * long * (0.25 * t + 0.75 * t * t) + UP * rise * math.sin(min(t * 2.05, 2.5))

    stem = [at(t) for t in (0.0, 0.35, 0.7, 1.0)]
    thing.add(strip(stem, [0.008, 0.007, 0.005, 0.0], [0.2, 0.4, 0.6, tone], True), "leaves", puff=MOUND, closed=False)
    for k in range(pairs):
        t = 0.20 + 0.74 * k / (pairs - 1)
        size = long * 0.36 * math.sin(math.pi * min(0.30 + 0.70 * (t - 0.2) / 0.8, 0.97)) + 0.012
        ahead = (at(t + 0.03) - at(t)).normalized()
        for turn in (-1, 1):
            out = (side * turn + ahead * 0.55).normalized()
            line = [at(t), at(t) + out * size * 0.45 + UP * 0.006, at(t) + out * size - UP * size * 0.16]
            leaf = strip(line, [0.010, size * 0.27 + 0.006, 0.0], [0.3 * tone, 0.8 * tone, tone], True, 0.2)
            thing.add(leaf, "leaves", puff=MOUND, closed=False)


def ferns(folder: str) -> None:
    big = kit.Building("fern", seed=43)
    draw = big.random
    for i in range(7):
        way = Vector((math.cos(i * math.tau / 7 + draw.uniform(-0.2, 0.2)), math.sin(i * math.tau / 7), 0)).normalized()
        frond(big, way * 0.03, way, draw.uniform(0.40, 0.58), draw.uniform(0.24, 0.38), 6, draw.uniform(0.6, 1.0))
    done(big, folder)

    young = kit.Building("fern_02", seed=47)
    draw = young.random
    for i in range(5):
        way = around(i)
        frond(young, way * 0.02, way, draw.uniform(0.24, 0.36), draw.uniform(0.16, 0.24), 5, draw.uniform(0.7, 1.0))
    for i in range(2):
        # Not unrolled yet.
        foot, high = around(i, 0.9) * 0.05, 0.20 + 0.06 * i
        curl = [foot, foot + UP * high * 0.7]
        for k in range(5):
            turn = k * 1.05
            r = 0.034 - 0.005 * k
            curl.append(foot + UP * (high + r * math.sin(turn)) + around(i, 0.9) * (0.034 - r * math.cos(turn)))
        young.add(kit.tube(curl, [0.010, 0.009, 0.009, 0.008, 0.008, 0.007, 0.005], 4), "green", puff=MOUND, tone=0.8)
    done(young, folder)


def roots(folder: str) -> None:
    """They creep out from under a tree. Its middle is the tree's, so it's put in the same place."""
    for name, seed, many in (("roots", 53, 6), ("roots_02", 59, 4)):
        ring = kit.Building(name, seed=seed)
        draw = ring.random
        for i in range(many):
            angle = math.tau * i / many + draw.uniform(-0.25, 0.25)
            long, wander = draw.uniform(0.6, 1.35), draw.uniform(-0.6, 0.6)
            line, thick = [], []
            for k in range(6):
                t = k / 5
                turn = angle + wander * t * t
                hump = 0.030 * math.sin(k * 2.2 + i) if 0 < k < 5 else 0.0
                high = 0.17 * (1 - t) ** 2 + 0.03 + hump - 0.085 * t
                line.append(Vector((math.cos(turn), math.sin(turn), 0)) * (0.26 + long * t) + UP * high)
                thick.append(0.095 * (1 - t) + 0.020)
            ring.add(kit.tube(line, thick, 5), "timber" if i % 3 else "timber-dark", tone=draw.uniform(0.3, 0.8))
        done(ring, folder)


def star(petals: int, wide: float, cup: float):
    """A flower's face from a few flat petals, seen from above."""
    part = bmesh.new()
    middle = part.verts.new((0, 0, 0))
    rim = []
    for i in range(petals * 2):
        far, high = (wide, cup) if i % 2 == 0 else (wide * 0.66, cup * 0.45)
        angle = math.pi * i / petals
        rim.append(part.verts.new((far * math.cos(angle), far * math.sin(angle), high)))
    for i, vert in enumerate(rim):
        part.faces.new((middle, vert, rim[(i + 1) % len(rim)]))
    return part


def heart(wide: float, high: float):
    part = bmesh.new()
    top = part.verts.new((0, 0, high))
    rim = [part.verts.new((wide * math.cos(k * math.tau / 5), wide * math.sin(k * math.tau / 5), 0)) for k in range(5)]
    for i, vert in enumerate(rim):
        part.faces.new((vert, rim[(i + 1) % 5], top))
    return part


# Yellow is straw, not lamplight: that one is dark wherever no lamp is lit.
# Name, seed, petals, heart, how many petals, how wide, how much of a cup, how high it stands.
DRIFTS = (
    ("daisies", 61, "snow", "roof-straw", 7, 0.078, 0.004, (0.12, 0.24)),
    ("poppies", 67, "clothes_warm", "eyes", 5, 0.082, 0.040, (0.18, 0.34)),
    ("buttercups", 71, "roof-straw", "clay", 5, 0.064, 0.028, (0.13, 0.26)),
    ("cornflowers", 73, "clothes_cool-light", "clothes_cool", 7, 0.070, 0.022, (0.20, 0.35)),
)


def drifts(folder: str) -> None:
    """A whole group of one flower in one mesh, wide enough to be a spot of colour from above."""
    for name, seed, paint, middle, petals, wide, cup, high in DRIFTS:
        group = kit.Building(name, seed=seed)
        draw = group.random
        for i in range(15):
            way = around(i)
            foot = way * 0.46 * math.sqrt((i + 0.4) / 15) + Vector(
                (draw.uniform(-0.05, 0.05), draw.uniform(-0.05, 0.05), 0)
            )
            top = foot + way * 0.03 + UP * draw.uniform(*high)
            stem = strip([foot, top], [0.009, 0.007], [0.1, 0.6], True)
            group.add(stem, STEMS, puff=MOUND, closed=False)
            size = draw.uniform(0.8, 1.2)
            lean = Matrix.Rotation(draw.uniform(-0.45, 0.45), 4, "X") @ Matrix.Rotation(
                draw.uniform(-0.45, 0.45), 4, "Y"
            )
            face = Matrix.Translation(top) @ lean @ Matrix.Rotation(i * 1.7, 4, "Z") @ Matrix.Scale(size, 4)
            group.add(star(petals, wide, cup), paint, face, closed=False, tone=draw.uniform(0.75, 1.0))
            group.add(
                heart(wide * 0.34, 0.016), middle, face @ Matrix.Translation((0, 0, 0.003)), closed=False, tone=0.8
            )
            blade(group, foot, around(i, 1.0), draw.uniform(0.09, 0.17), 0.024, STEMS, 0.6, 0.9)
            line = [foot, foot + around(i, 3.0) * 0.07 + UP * 0.05, foot + around(i, 3.0) * 0.16 + UP * 0.02]
            group.add(strip(line, [0.012, 0.030, 0.0], [0.1, 0.5, 0.7], False), STEMS, puff=MOUND, closed=False)
        done(group, folder)

    tall = kit.Building("yarrow", seed=79)
    draw = tall.random
    for i in range(7):
        # White umbrellas on long stems, for the edge of the wood and along fences.
        way = around(i)
        foot = way * draw.uniform(0.02, 0.22)
        top = foot + way * 0.06 + UP * draw.uniform(0.38, 0.62)
        tall.add(strip([foot, top], [0.011, 0.008], [0.1, 0.7], True), STEMS, puff=MOUND, closed=False)
        for k in range(5):
            spot = top + around(k, i) * (0.0 if k == 0 else 0.066) + UP * draw.uniform(-0.012, 0.012)
            tall.add(heart(0.050, 0.026), "snow", Matrix.Translation(spot), closed=False, tone=draw.uniform(0.5, 1.0))
        for k in range(2):
            leaf = foot.lerp(top, 0.25 + 0.25 * k)
            blade(tall, leaf, around(k, i * 1.3), 0.13, 0.032, STEMS, 0.7, 1.4)
    done(tall, folder)


def moss(folder: str) -> None:
    """Soft low cushions for the shade: by walls, on roots, between stones."""
    for name, seed, many in (("moss", 83, 9), ("moss_02", 89, 5)):
        bed = kit.Building(name, seed=seed)
        draw = bed.random
        wide = 0.05 * many**0.5
        for i in range(many):
            far = wide * 1.35 * math.sqrt(i / many)
            r = draw.uniform(0.085, 0.125) * (1.25 - 0.5 * i / many)
            cushion = kit.blob(r, 0.40, 0.05, 2, i * 2.0 + seed)
            under = [face for face in cushion.faces if all(vert.co.z < r * 0.04 for vert in face.verts)]
            bmesh.ops.delete(cushion, geom=under, context="FACES")
            layer = cushion.verts.layers.float.new("tone")
            for vert in cushion.verts:
                # Dark where two cushions meet.
                vert[layer] = max(0.0, vert.co.z / (r * 0.40)) * draw.uniform(0.75, 1.0)
            place = Matrix.Translation(around(i) * far + UP * -0.012)
            bed.add(cushion, "grass-dark" if i % 3 == 2 else "grass", place, puff=UP * -0.25, closed=False)
        done(bed, folder)


def litter(folder: str) -> None:
    """What falls from a tree: leaves blown together, and a branch after a storm."""
    heap = kit.Building("leaf_drift", seed=97)
    draw = heap.random
    for i in range(46):
        far = 0.42 * math.sqrt(i / 46)
        at = around(i) * far + UP * (0.012 + 0.055 * (1 - far / 0.42) ** 2 + draw.uniform(0, 0.012))
        way = around(i * 3, draw.uniform(0, 6))
        long = draw.uniform(0.07, 0.11)
        line = [at - way * long * 0.5, at + UP * draw.uniform(0.004, 0.02), at + way * long * 0.5]
        leaf = strip(line, [0.004, long * 0.30, 0.0], [0.4, 0.7, 0.9], False, draw.uniform(-0.2, 0.5))
        heap.add(leaf, ("leaves", "leaves-light", "leaves-dark", "roof")[i % 4], closed=False)
    done(heap, folder)

    twig = kit.Building("fallen_branch", seed=101)
    draw = twig.random
    spine = [Vector((-0.50 + 0.25 * k, 0.05 * math.sin(k * 1.7), 0.035 + 0.012 * (k % 2))) for k in range(5)]
    twig.add(kit.tube(spine, [0.034, 0.030, 0.024, 0.017, 0.006], 5), "timber", tone=0.5)
    for k, turn in ((1, 0.8), (2, -0.9), (3, 0.7)):
        way = Vector((math.cos(turn), math.sin(turn), 0))
        end = spine[k] + way * (0.34 - 0.06 * k) + UP * 0.05
        twig.add(
            kit.tube([spine[k], spine[k].lerp(end, 0.5) + UP * 0.02, end], [0.016, 0.012, 0.004], 4), "timber", tone=0.6
        )
        for i in range(6):
            at = spine[k].lerp(end, 0.35 + 0.13 * i)
            out = (way + around(i) * 0.9).normalized()
            long = draw.uniform(0.07, 0.11)
            line = [at, at + out * long * 0.5 + UP * 0.02, at + out * long]
            twig.add(strip(line, [0.004, 0.026, 0.0], [0.4, 0.7, 0.9], True), "leaves", closed=False)
    done(twig, folder)


def toadstools(folder: str) -> None:
    ring = kit.Building("toadstools", seed=103)
    draw = ring.random
    for i in range(6):
        at = around(i) * draw.uniform(0.03, 0.15)
        tall, wide = draw.uniform(0.05, 0.12), draw.uniform(0.030, 0.052)
        ring.add(kit.tube([at, at + UP * tall], [0.013, 0.010], 5), "wall_lit", tone=0.6)
        cap = kit.turned([(wide, 0.0), (wide * 0.82, wide * 0.42), (wide * 0.35, wide * 0.72)], 8)
        ring.add(cap, "clothes_warm" if i % 3 else "roof-dark", Matrix.Translation(at + UP * tall * 0.94), tone=0.7)
    done(ring, folder)


if __name__ == "__main__":
    into = kit.start()
    for make in (clumps, ferns, roots, drifts, moss, litter, toadstools):
        make(into)

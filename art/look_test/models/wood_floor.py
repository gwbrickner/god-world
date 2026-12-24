"""What lies on the floor of a wood, where trees stand close: windflowers in spring, an old trunk and
a stone with moss on them, and twigs with cones.

blender --background --factory-startup --python models/wood_floor.py -- <folder>

The game draws many of each at once, so every one is a single small mesh.
"""

import math
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit
from meadow import MOUND, UP, around, blade, done, star


def cushion(thing: kit.Building, at: Vector, wide: Vector, seed: float, paint: str = "grass-dark") -> None:
    """Moss, darker toward its edge, without the side that nobody sees."""
    soft = kit.blob(1.0, 1.0, 0.10, 2, seed)
    under = [face for face in soft.faces if all(vert.co.z < 0.05 for vert in face.verts)]
    bmesh.ops.delete(soft, geom=under, context="FACES")
    layer = soft.verts.layers.float.new("tone")
    for vert in soft.verts:
        vert[layer] = max(0.0, min(vert.co.z, 1.0)) * 0.9
        vert.co = Vector((vert.co.x * wide.x, vert.co.y * wide.y, vert.co.z * wide.z))
    thing.add(soft, paint, Matrix.Translation(at), puff=UP * -0.25, closed=False)


def windflowers(folder: str) -> None:
    """White stars low over their leaves. In spring they cover the floor before the leaves are out."""
    bed = kit.Building("windflowers", seed=401)
    draw = bed.random
    for i in range(13):
        foot = around(i) * 0.085 * math.sqrt(i + 0.4)
        way = around(i, 0.7)
        blade(bed, foot, way, draw.uniform(0.06, 0.09), 0.034, "grass-dark", draw.uniform(0.4, 0.8), 0.9)
        blade(bed, foot, -way, draw.uniform(0.05, 0.08), 0.030, "grass-dark", draw.uniform(0.4, 0.8), 0.9)
    for i in range(10):
        foot = around(i, 0.5) * 0.088 * math.sqrt(i + 0.3)
        tall = draw.uniform(0.10, 0.145)
        lean = Matrix.Rotation(draw.uniform(-0.4, 0.4), 4, "X") @ Matrix.Rotation(draw.uniform(-0.4, 0.4), 4, "Y")
        top = Matrix.Translation(foot + UP * tall) @ lean @ Matrix.Rotation(i * 1.1, 4, "Z")
        bed.add(kit.tube([foot, foot + UP * tall], [0.004, 0.003], 3), "green", puff=MOUND, tone=0.6)
        bed.add(star(6, 0.036, 0.012), "snow", top, puff=MOUND, tone=0.9, closed=False)
        bed.add(kit.blob(0.009, 0.7, 0.0, 0), "lamplight", top @ Matrix.Translation((0, 0, 0.008)), puff=MOUND)
    done(bed, folder)


def mossy_log(folder: str) -> None:
    """A trunk that fell long ago, half sunk in, hollow at one end, with shelves of fungus."""
    log = kit.Building("mossy_log", seed=411)
    draw = log.random
    line = [Vector((x, 0.09 * math.sin(x * 2.1), 0.075 - 0.02 * abs(x))) for x in (-1.0, -0.5, 0.05, 0.55, 0.95)]
    log.add(kit.tube(line, [0.125, 0.135, 0.13, 0.12, 0.10], 9), "timber-dark", tone=0.55)
    # A broken branch, and the hollow.
    stub = [Vector((0.35, 0.05, 0.13)), Vector((0.43, 0.13, 0.27)), Vector((0.46, 0.15, 0.33))]
    log.add(kit.tube(stub, [0.045, 0.034, 0.012], 5), "timber-dark", tone=0.7)
    hollow = kit.turned([(0.0, 0.0), (0.088, 0.004)], 8)
    end = Matrix.Translation(line[0] + Vector((-0.004, 0, 0.004))) @ Matrix.Rotation(-math.pi / 2, 4, "Y")
    log.add(hollow, "dark_wood", end, tone=0.1, closed=False)
    for i, (x, long) in enumerate(((-0.62, 0.34), (-0.12, 0.30), (0.26, 0.22), (0.68, 0.21))):
        side = 0.09 * math.sin(x * 2.1) + (0.03 if i % 2 else -0.02)
        cushion(log, Vector((x, side, 0.145 - 0.02 * abs(x))), Vector((long, 0.125, 0.075)), i * 3.0)
    for i in range(4):
        shelf = kit.turned([(0.060 - 0.008 * i, 0.0), (0.045 - 0.006 * i, 0.016), (0.0, 0.022)], 7)
        at = Vector((-0.34 + 0.10 * i, -0.125 + 0.02 * (i % 2), 0.06 + 0.035 * (i % 3)))
        log.add(shelf, "roof-light" if i % 2 else "skin_2", Matrix.Translation(at), tone=draw.uniform(0.6, 0.95))
    done(log, folder)


def mossy_stone(folder: str) -> None:
    """A grey one with a green cap, and a small one beside it."""
    stone = kit.Building("mossy_stone", seed=421)
    for i, (x, y, r) in enumerate(((0.0, 0.0, 0.26), (0.27, 0.14, 0.12), (-0.20, -0.22, 0.08))):
        stone.add(
            kit.blob(r, 0.70, 0.18, 2 if i == 0 else 1, i * 4.1), "stone-dark", Matrix.Translation((x, y, r * 0.2))
        )
    cushion(stone, Vector((-0.03, 0.03, 0.125)), Vector((0.215, 0.20, 0.125)), 2.0)
    cushion(stone, Vector((0.26, 0.15, 0.06)), Vector((0.095, 0.09, 0.06)), 5.0, "grass")
    done(stone, folder)


def twigs(folder: str) -> None:
    """Dry sticks and cones, as they lie under old trees."""
    heap = kit.Building("twigs", seed=431)
    draw = heap.random
    for i in range(7):
        at, way = around(i) * draw.uniform(0.05, 0.32), around(i, draw.uniform(0.6, 2.4))
        long = draw.uniform(0.10, 0.24)
        bend = way.cross(UP) * draw.uniform(-0.04, 0.04)
        line = [at - way * long + UP * 0.012, at + bend + UP * 0.026, at + way * long + UP * 0.010]
        heap.add(kit.tube(line, [0.011, 0.012, 0.005], 4), "timber" if i % 3 else "hair_elder", tone=0.5)
        if i % 3 == 0:
            fork = [line[1], line[1] + (way + bend * 14).normalized() * long * 0.6 + UP * 0.012]
            heap.add(kit.tube(fork, [0.008, 0.003], 3), "timber", tone=0.5)
    for i in range(4):
        at = around(i, 1.2) * draw.uniform(0.12, 0.34) + UP * 0.022
        cone = kit.turned([(0.006, -0.040), (0.024, -0.018), (0.021, 0.006), (0.004, 0.036)], 6)
        lies = Matrix.Translation(at) @ Matrix.Rotation(i * 2.0, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "Y")
        heap.add(cone, "timber-dark" if i % 2 else "hair_3-light", lies, tone=0.6)
    done(heap, folder)


if __name__ == "__main__":
    into = kit.start()
    for make in (windflowers, mossy_log, mossy_stone, twigs):
        make(into)

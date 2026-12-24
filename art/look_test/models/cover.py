"""Small things that grow and lie on the ground. The game scatters many of each.

blender --background --factory-startup --python models/cover.py -- <folder>
"""

import math
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit


def blade(thing, foot: Vector, way: Vector, tall: float, wide: float, paint: str, tone: float, lods=(0, 1, 2)) -> None:
    """One blade of grass, bending over at the tip."""
    points = [
        foot,
        foot + way * tall * 0.12 + Vector((0, 0, tall * 0.55)),
        foot + way * tall * 0.5 + Vector((0, 0, tall)),
    ]
    part = kit.tube(points, [wide, wide * 0.8, wide * 0.1], 3)
    # Dark at the root, so it grows out of the ground.
    layer = part.verts.layers.float.new("tone")
    for vert in part.verts:
        vert[layer] = tone * min(vert.co.z / (tall * 0.7), 1.0)
    thing.add(part, paint, puff=Vector((0, 0, -0.6)), lods=lods)


def grass(folder: str) -> None:
    tuft = kit.Building("grass", seed=1)
    draw = tuft.random
    for i in range(9):
        angle = i * 2.4
        way = Vector((math.cos(angle), math.sin(angle), 0))
        blade(
            tuft, way * draw.uniform(0.0, 0.06), way, draw.uniform(0.09, 0.19), 0.010, "grass", draw.uniform(0.4, 0.75)
        )
    tuft.finish(folder, levels=1)


def tall_grass(folder: str) -> None:
    """Meadow grass with seed heads, for drifts that you can see from above."""
    clump = kit.Building("tall_grass", seed=4)
    draw = clump.random
    for i in range(9):
        angle = i * 2.4
        way = Vector((math.cos(angle), math.sin(angle), 0))
        tall = draw.uniform(0.30, 0.52)
        blade(clump, way * draw.uniform(0.02, 0.12), way, tall, 0.013, "near_hills", draw.uniform(0.4, 0.8))
        if i % 3 == 0:
            head = kit.blob(0.020, 2.6, 0.0, 0)
            tip = way * (0.07 + tall * 0.42) + Vector((0, 0, tall * 1.0))
            clump.add(head, "path", Matrix.Translation(tip))
    clump.finish(folder, levels=1)


def dune_grass(folder: str) -> None:
    """Long pale blades that lean away from the wind, in a loose tuft on sand."""
    clump = kit.Building("dune_grass", seed=503)
    draw = clump.random
    for i in range(16):
        angle = i * 2.4
        way = Vector((math.cos(angle) + 0.35, math.sin(angle), 0)).normalized()
        paint = ("near_hills", "grass", "path", "near_hills")[i % 4]
        foot = Vector((math.cos(angle), math.sin(angle), 0)) * draw.uniform(0.01, 0.10)
        blade(clump, foot, way, draw.uniform(0.28, 0.55), 0.015, paint, draw.uniform(0.35, 0.8))
    clump.finish(folder, levels=1)


def washed_up(folder: str) -> None:
    """What the sea leaves at the tide line: a heap of weed, and a shell."""
    weed = kit.Building("seaweed", seed=509)
    draw = weed.random
    for i in range(9):
        angle = i * 2.4
        long, bend = draw.uniform(0.14, 0.30), draw.uniform(-0.9, 0.9)
        line = []
        for k in range(5):
            far = long * k / 4
            turn = angle + bend * k / 4
            line.append(Vector((far * math.cos(turn), far * math.sin(turn), 0.014 + 0.012 * math.sin(k * 1.9 + i))))
        weed.add(kit.tube(line, [0.010, 0.017, 0.015, 0.017, 0.004], 4), ("leaves-deep", "green-dark")[i % 2])
    weed.finish(folder, levels=1)
    shell = kit.Building("shell", seed=521)
    for i in range(7):
        # Ribs that fan out from the hinge.
        angle = (i - 3) * 0.36
        tip = Vector((0.062 * math.sin(angle), -0.062 * math.cos(angle), 0.010))
        middle = Vector((0.034 * math.sin(angle), -0.034 * math.cos(angle), 0.026))
        rib = kit.tube([Vector((0, 0, 0.008)), middle, tip], [0.005, 0.011, 0.009], 5)
        shell.add(rib, ("wall_lit", "skin_1")[i % 2])
    shell.finish(folder, levels=1)


def rock(folder: str) -> None:
    """A few boulders half sunk in the grass."""
    for number, stones_ in enumerate(
        ([(0, 0, 0.42), (0.46, 0.12, 0.22)], [(0, 0, 0.30), (-0.30, 0.2, 0.24), (0.2, 0.3, 0.16)])
    ):
        heap = kit.Building("rock" if number == 0 else "rock_02", seed=number + 3)
        for i, (x, y, r) in enumerate(stones_):
            stone = kit.blob(r, 0.66, 0.22, 2, i * 3.0 + number * 7)
            heap.add(stone, ["stone", "stone-dark", "stone-light"][i], Matrix.Translation((x, y, r * 0.24)))
            moss = kit.blob(r * 0.45, 0.35, 0.3, 1, i)
            heap.add(moss, "green", Matrix.Translation((x - r * 0.25, y, r * 0.78)))
        heap.finish(folder, budget=(1200, 400, 120))


def flowers(folder: str) -> None:
    """Three kinds: daisies, poppies and buttercups. Their leaves have the grass's colour, because
    the trees' one turns orange in autumn. Yellow is straw: lamplight is dark where no lamp is lit."""
    for name, paint, heart, petals, wide in (
        ("daisy", "snow", "roof-straw", 9, 0.030),
        ("poppy", "clothes_warm", "eyes", 5, 0.032),
        ("buttercup", "roof-straw", "clay", 5, 0.030),
    ):
        flower = kit.Building(name, seed=petals)
        draw = flower.random
        for k in range(3):
            angle = k * 2.1 + 0.4
            top = Vector((0.07 * math.cos(angle), 0.07 * math.sin(angle), draw.uniform(0.15, 0.25)))
            flower.add(
                kit.tube([top * 0.15, top * 0.6 + Vector((0, 0, 0.02)), top], [0.008, 0.007, 0.006], 5), "grass-dark"
            )
            face = (
                Matrix.Translation(top)
                @ Matrix.Rotation(draw.uniform(0.15, 0.5), 4, "X")
                @ Matrix.Rotation(angle, 4, "Z")
            )
            for p in range(petals):
                turn = Matrix.Rotation(math.tau * p / petals, 4, "Z")
                petal = kit.blob(wide, 0.30, 0.0, 1)
                flower.add(
                    petal,
                    paint,
                    face @ turn @ Matrix.Translation((wide * 0.95, 0, 0.004)) @ Matrix.Rotation(-0.35, 4, "Y"),
                )
            flower.add(kit.blob(0.018, 0.8, 0.0, 1), heart, face @ Matrix.Translation((0, 0, 0.012)))
        for i in range(5):
            angle = i * 1.3
            way = Vector((math.cos(angle), math.sin(angle), 0))
            blade(flower, way * 0.02, way, draw.uniform(0.07, 0.12), 0.013, "grass-dark", 0.5)
        flower.finish(folder, budget=(260,), levels=1, soft_from=(0,))


def clover(folder: str) -> None:
    patch = kit.Building("clover", seed=7)
    draw = patch.random
    for _ in range(15):
        at = Vector((draw.gauss(0, 0.10), draw.gauss(0, 0.10), draw.uniform(0.03, 0.06)))
        for k in range(3):
            angle = math.tau * k / 3 + at.x * 30
            spot = at + Vector((0.021 * math.cos(angle), 0.021 * math.sin(angle), 0))
            patch.add(
                kit.blob(0.021, 0.3, 0.0, 1), "second_leaf", Matrix.Translation(spot), tone=draw.uniform(0.3, 1.0)
            )
    patch.finish(folder, budget=(240,), levels=1, soft_from=(0,))


def stones(folder: str) -> None:
    pebble = kit.Building("pebbles", seed=5)
    draw = pebble.random
    for i in range(6):
        at = (draw.gauss(0, 0.09), draw.gauss(0, 0.09), 0.006)
        pebble.add(
            kit.blob(draw.uniform(0.014, 0.04), 0.6, 0.15, 1, i),
            draw.choice(["stone", "stone-light"]),
            Matrix.Translation(at),
        )
    pebble.finish(folder, levels=1)
    flag = kit.Building("path_stone", seed=6)
    outline = kit.ragged(draw, 0.27, 0.23, 12, 0.10)
    # Laid flat: a skirt of dark earth, then a thick stone with a rounded edge.
    down = Matrix.Rotation(-math.pi / 2, 4, "X")
    earth = [(1.24, -0.004), (1.12, 0.010), (1.0, 0.004)]
    flag.add(kit.layered(outline, earth, False), "path-dark", down.copy(), tone=0.3, closed=False)
    stone = [(1.0, -0.02), (1.0, 0.030), (0.95, 0.052), (0.84, 0.062)]
    flag.add(kit.layered(outline, stone, True), "stone", down.copy(), tone=0.75, closed=False)
    flag.finish(folder, levels=1)


def fallen_leaf(folder: str) -> None:
    """A curled leaf lying on the ground."""
    leaf = kit.Building("fallen_leaf", seed=3)
    outline = [(-0.045, 0.0), (0.0, -0.022), (0.045, -0.006), (0.052, 0.0), (0.045, 0.006), (0.0, 0.022)]
    flat = Matrix.Rotation(-math.pi / 2, 4, "X")
    curl = [(1.0, 0.024), (0.55, 0.010)]
    leaf.add(kit.layered(outline, curl, True), "leaves", flat, tone=0.6, closed=False)
    leaf.finish(folder, levels=1)


def bush(folder: str) -> None:
    shrub = kit.Building("bush", seed=12)
    draw = shrub.random
    middle = Vector((0, 0, 0.2))
    for i in range(20):
        angle, high = i * 2.4, (i + 0.5) / 20
        far = 0.36 * math.sqrt(1 - high * high)
        at = Vector((far * math.cos(angle), far * math.sin(angle), 0.10 + high * 0.40))
        paint = draw.choice(["leaves", "second_leaf"])
        shrub.add(
            kit.blob(draw.uniform(0.13, 0.19), 0.85, 0.28, 2, i),
            paint,
            Matrix.Translation(at),
            puff=middle,
            tone=0.2 + high * 0.6,
            leafy=True,
        )
        if i % 3 == 0:
            out = at + (at - middle).normalized() * 0.15
            shrub.add(kit.blob(0.028, 1.0, 0.0, 1), "clothes_warm", Matrix.Translation(out))
    shrub.finish(folder, drop=(0.10, 0.22))


if __name__ == "__main__":
    into = kit.start()
    for make in (grass, tall_grass, dune_grass, washed_up, rock, flowers, clover, stones, fallen_leaf, bush):
        make(into)

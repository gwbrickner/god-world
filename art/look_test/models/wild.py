"""What grows or lies about by itself, one of each: a berry bush, mushrooms, a hazel, herbs, loose
stones, a lump of clay and a bit of ore.

blender --background --factory-startup --python models/wild.py -- <folder> [names]

What people take from it is in the parts `goods_1`, `goods_2` and so on. The last one goes first.
What's there after that, like the bush itself, is `body`.
"""

import math
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import items
import kit
import nature
import tree as trees

UP = Vector((0, 0, 1))
PLANT = (3400, 1000, 560)


def put(x: float, y: float, z: float, turn: float = 0.0) -> Matrix:
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(turn), 4, "Z")


def earth(thing: kit.Building, wide: float, paint: str, seed: float, high: float = 0.03) -> None:
    """A low flat spot of bare ground, that sinks into the meadow all around."""
    for detail, lods in ((3, (0,)), (2, (1, 2))):
        spot = kit.blob(1.0, 1.0, 0.16, detail, seed)
        for vert in spot.verts:
            vert.co = Vector((vert.co.x * wide, vert.co.y * wide * 0.86, vert.co.z * high))
        thing.add(spot, paint, tone=0.4, lods=lods)


def berry_bush(folder: str) -> None:
    """One round bush, in red and in blue. The berries sit in bunches that one sees from above."""
    for name, seed, size, paint in (
        ("wild_berries", 301, 1.25, "clothes_warm"),
        ("wild_berries_02", 302, 1.05, "clothes_cool"),
    ):
        bush = kit.Building(name, seed=seed)
        nature.shrub(bush, 0.0, 0.0, size)
        for part in range(5):
            bush.part(f"goods_{part + 1}")
            for i in range(part, 25, 5):
                high = 0.20 + 0.74 * ((i * 0.7549) % 1.0)
                angle = i * 2.4
                far = 0.57 * math.sqrt(1 - high * high) * size
                at = Vector((far * math.cos(angle), far * math.sin(angle), (0.14 + high * 0.58) * size))
                for k in range(3):
                    off = Vector((0.048 * math.cos(k * 2.1), 0.048 * math.sin(k * 2.1), -0.03 * k))
                    berry = kit.blob(0.050, 1.0, 0.0, 1 if k else 2)
                    shade = f"{paint}-light" if k == 0 else paint
                    bush.add(berry, shade, Matrix.Translation(at + off), lods=(0,))
                far_off = kit.blob(0.075, 0.9, 0.0, 0)
                bush.add(far_off, f"{paint}-light", Matrix.Translation(at), lods=(1, 2) if i % 2 else (1,))
        bush.finish(folder, budget=share(PLANT, 5), drop=(0.0, 0.0))


def share(budget: tuple, count: int, goods: float = 0.5) -> dict:
    """The most triangles for each part: `goods` of them for all that people take."""
    parts = {f"goods_{i + 1}": tuple(int(most * goods / count) for most in budget) for i in range(count)}
    return {**parts, "body": tuple(int(most * (1 - goods)) for most in budget)}


def mushrooms(folder: str) -> None:
    """A little family of them in the moss: brown ones with fat stems, and yellow ones."""
    for name, seed, paint, places in (
        (
            "wild_mushrooms",
            311,
            "roof-dark",
            [(0.0, 0.0, 1.05), (0.21, 0.10, 0.72), (-0.19, 0.13, 0.80), (0.07, -0.21, 0.58), (-0.15, -0.14, 0.45)],
        ),
        (
            "wild_mushrooms_02",
            312,
            "lamplight-dark",
            [(0.05, 0.04, 0.66), (-0.13, 0.09, 0.74), (0.19, -0.07, 0.60), (-0.05, -0.17, 0.52), (0.17, 0.19, 0.46)],
        ),
    ):
        ring = kit.Building(name, seed=seed)
        draw = ring.random
        for i in range(5):
            a = i * 2.4
            cushion = kit.blob(draw.uniform(0.13, 0.20), 0.34, 0.25, 1, i + seed)
            at = put(0.20 * math.cos(a), 0.17 * math.sin(a), 0.0)
            ring.add(cushion, "green-dark" if i % 2 else "green", at, tone=draw.uniform(0.2, 0.6), lods=(0, 1, 2))
        for i, (x, y, size) in enumerate(places):
            ring.part(f"goods_{i + 1}")
            nature.mushroom(ring, Vector((x, y, 0.03)), size, paint)
            if size > 0.7:
                nature.mushroom(ring, Vector((x * 1.4 + 0.09, y * 1.2 - 0.09, 0.02)), size * 0.45, paint)
        ring.finish(folder, budget=share((2400, 900, 520), 5, 0.6), drop=(0.0, 0.0))


def nut_tree(folder: str) -> None:
    """One hazel with many stems, low enough to pick from. Its nuts hang at the outside."""
    hazel = kit.Building("wild_nut_tree", seed=321)
    draw = hazel.random
    for i in range(7):
        angle = math.tau * i / 7 + draw.uniform(-0.3, 0.3)
        way = Vector((math.cos(angle), math.sin(angle), 0))
        line = [way * 0.08 - UP * 0.05, way * 0.24 + UP * 0.7, way * 0.64 + UP * 1.6]
        hazel.add(kit.tube(line, [0.075, 0.055, 0.03], 6), "timber", lods=(0, 1, 2) if i % 2 else (0, 1))
    balls = [(Vector((0, 0, 2.15)), 0.72)]
    for i in range(4):
        angle = math.tau * i / 4 + 0.5
        balls.append((Vector((0.64 * math.cos(angle), 0.64 * math.sin(angle), 1.72 + 0.12 * (i % 2))), 0.56))
    trees.crown(hazel, balls, Vector((0, 0, 1.8)), ("second_leaf", "leaves"), 0.92)
    for part in range(5):
        hazel.part(f"goods_{part + 1}")
        for i in range(part, 20, 5):
            middle, radius = balls[1 + i % 4]
            out = Vector((middle.x, middle.y, 0)).normalized()
            out = Matrix.Rotation((i * 0.618 % 1.0 - 0.5) * 2.6, 4, "Z") @ out + UP * (-0.45 + (i % 5) * 0.24)
            at = middle + out.normalized() * (radius + 0.30)
            for k in range(3):
                off = Vector((0.085 * math.cos(k * 2.1 + i), 0.085 * math.sin(k * 2.1 + i), -0.03 * k))
                nut = Matrix.Translation(at + off)
                hazel.add(kit.blob(0.088, 1.15, 0.0, 1), "hair_3-light" if k else "path-dark", nut, lods=(0,))
                husk = kit.turned([(0.02, 0.105), (0.10, 0.075), (0.115, 0.015)], 6)
                hazel.add(husk, "second_leaf", nut.copy(), tone=0.9, lods=(0,))
            hazel.add(kit.blob(0.13, 1.0, 0.0, 0), "path-dark", Matrix.Translation(at), lods=(1, 2) if i % 2 else (1,))
    hazel.finish(folder, budget=share((7000, 1500, 360), 5, 0.35), drop=(0.02, 0.05))


def herbs(folder: str) -> None:
    """A clump of tall stalks with flowers: blue ones, and white ones with wide heads. Cut, only
    short green is left."""
    for name, seed, flower, wide in (
        ("wild_herbs", 331, "clothes_cool-light", False),
        ("wild_herbs_02", 332, "snow", True),
    ):
        clump = kit.Building(name, seed=seed)
        draw = clump.random
        for i in range(16):
            a = i * 2.4
            far = 0.05 + 0.17 * math.sqrt(i / 16)
            foot = Vector((far * math.cos(a), far * math.sin(a), -0.02))
            way = Vector((math.cos(a), math.sin(a), 0))
            high = draw.uniform(0.09, 0.17)
            blade = [foot, foot + way * 0.05 + UP * high, foot + way * 0.13 + UP * high * 1.1]
            tone = draw.uniform(0.2, 0.7)
            clump.add(
                kit.tube(blade, [0.020, 0.016, 0.003], 4), "green", tone=tone, lods=(0, 1, 2) if i % 2 else (0, 1)
            )
        for part in range(4):
            clump.part(f"goods_{part + 1}")
            middle = part * math.tau / 4 + 0.4
            for i in range(6):
                a = middle + draw.uniform(-0.6, 0.6)
                far = 0.04 + 0.15 * math.sqrt((i + 0.5) / 6)
                foot = Vector((far * math.cos(a), far * math.sin(a), 0.0))
                tall = draw.uniform(0.34, 0.54)
                top = foot * draw.uniform(1.5, 2.1) + UP * tall
                bent = foot.lerp(top, 0.5) + UP * 0.03
                near = (0, 1, 2) if i < 2 else (0, 1)
                clump.add(kit.tube([foot, bent, top], [0.010, 0.008, 0.005], 4), "green-dark", lods=near)
                for k in range(2):
                    at = foot.lerp(top, 0.35 + 0.25 * k)
                    turn = Matrix.Translation(at) @ Matrix.Rotation(a + k * 2.6, 4, "Z") @ Matrix.Rotation(0.9, 4, "X")
                    clump.add(trees.leaf(0.075), "green-light", turn, tone=0.6, lods=(0,))
                if wide:
                    head = kit.turned([(0.012, -0.012), (0.062, 0.010), (0.050, 0.030), (0.012, 0.038)], 7)
                    clump.add(head, flower, Matrix.Translation(top), tone=0.8, lods=near)
                else:
                    for k in range(3):
                        bud = kit.blob(0.026 - 0.005 * k, 1.1, 0.1, 1 if k == 0 else 0, i + k)
                        at = Matrix.Translation(top - UP * 0.045 + UP * 0.045 * k)
                        clump.add(bud, flower, at, tone=0.5 + 0.2 * k, lods=near if k != 1 else (0,))
        clump.finish(folder, budget=share((2800, 1000, 560), 4, 0.72), drop=(0.0, 0.0))


def stones(folder: str) -> None:
    """Loose ones that somebody can carry. Under them the ground is bare for a while."""
    for name, seed, places in (
        (
            "wild_stones",
            341,
            [(0.0, 0.05, 0.21), (0.30, -0.06, 0.16), (-0.28, -0.03, 0.17), (0.06, -0.28, 0.13), (0.20, 0.27, 0.13)],
        ),
        (
            "wild_stones_02",
            342,
            [(-0.10, 0.0, 0.24), (0.23, 0.12, 0.17), (0.16, -0.19, 0.14), (-0.30, 0.22, 0.12), (-0.14, -0.30, 0.13)],
        ),
    ):
        heap = kit.Building(name, seed=seed)
        draw = heap.random
        earth(heap, 0.44, "path-dark", seed)
        for i in range(7):
            a = i * 2.4
            pebble = kit.blob(draw.uniform(0.022, 0.045), 0.7, 0.2, 1, i)
            at = put(0.40 * math.cos(a) * draw.uniform(0.6, 1.1), 0.36 * math.sin(a), 0.025)
            heap.add(pebble, "stone-light", at, lods=(0, 1))
        for i, (x, y, r) in enumerate(places):
            heap.part(f"goods_{i + 1}")
            stone = kit.blob(r, 0.72, 0.24, 2, i * 3.1 + seed)
            z = r * 0.42
            heap.add(stone, ("stone", "stone-dark", "stone-light")[i % 3], put(x, y, z, i * 50), lods=(0, 1))
            far = kit.blob(r, 0.72, 0.12, 1, i * 3.1 + seed)
            heap.add(far, ("stone", "stone-dark", "stone-light")[i % 3], put(x, y, z, i * 50), lods=(2,))
        heap.finish(folder, budget=share((3000, 1000, 600), 5, 0.75), drop=(0.0, 0.0))


def clay(folder: str) -> None:
    """After rain near the water: smooth lumps in a wet hollow, with the marks of fingers."""
    hollow = kit.Building("wild_clay", seed=351)
    earth(hollow, 0.50, "skin_4-dark", 4.0)
    wet = kit.blob(1.0, 1.0, 0.10, 2, 9.0)
    for vert in wet.verts:
        vert.co = Vector((vert.co.x * 0.33, vert.co.y * 0.27, vert.co.z * 0.022 + 0.018))
    hollow.add(wet, "skin_4-deep", tone=0.3, lods=(0, 1, 2))
    places = [(-0.05, 0.10, 0.20), (0.24, -0.04, 0.16), (-0.24, -0.12, 0.15), (0.05, -0.23, 0.12)]
    for i, (x, y, r) in enumerate(places):
        hollow.part(f"goods_{i + 1}")
        lump = kit.blob(r, 0.62, 0.13, 3, i * 2.7 + 1)
        for vert in lump.verts:
            for k in range(3):
                # Where a finger went in.
                way = Vector((math.cos(k * 0.55 + i), math.sin(k * 0.55 + i), 0.75)).normalized()
                near = (vert.co.normalized() - way).length
                vert.co *= 1.0 - 0.13 * max(1.0 - near / 0.26, 0.0)
        hollow.add(lump, "skin_4", put(x, y, r * 0.34, i * 70), tone=(0.95, 0.35, 0.75, 0.55)[i], lods=(0, 1))
        hollow.add(kit.blob(r, 0.62, 0.1, 1, i), "skin_4", put(x, y, r * 0.34), lods=(2,))
    hollow.finish(folder, budget=share((3000, 1000, 560), 4, 0.72), drop=(0.0, 0.0))


def ore(folder: str) -> None:
    """On the hills: a broken dark rock, and the rusty pieces that have come off it."""
    crag = kit.Building("wild_ore", seed=361)
    draw = crag.random
    earth(crag, 0.62, "stone-dark", 6.0)
    for x, y, tall, wide, turn in (
        (-0.10, 0.20, 0.30, 0.52, 20),
        (0.27, 0.22, 0.20, 0.38, 65),
        (-0.42, 0.08, 0.13, 0.30, 40),
    ):
        lean = (draw.uniform(8, 20), draw.uniform(-16, 16), turn)
        paint = "stone-deep" if tall > 0.25 else "stone-dark"
        crag.block(paint, (wide, wide * 0.85, tall + 0.14), (x, y, -0.14), lean, 0.05, 0.72)
    for i in range(6):
        chip = kit.blob(draw.uniform(0.025, 0.05), 0.6, 0.3, 1, i)
        crag.add(chip, "stone-dark", put(draw.uniform(-0.5, 0.5), draw.uniform(-0.45, -0.1), 0.03), lods=(0,))
    for i, (x, y, r) in enumerate(
        ((0.05, -0.12, 0.15), (0.34, -0.04, 0.12), (-0.26, -0.18, 0.12), (0.17, -0.33, 0.10))
    ):
        crag.part(f"goods_{i + 1}")
        items.lump(crag, put(x, y, r * 0.5, i * 80), r, i + 1.0)
        crag.add(kit.blob(r, 0.8, 0.1, 1, i), "clay-dark", put(x, y, r * 0.5), lods=(2,))
    crag.finish(folder, budget=share((3400, 1000, 560), 4, 0.7), drop=(0.0, 0.0))


MAKERS = (berry_bush, mushrooms, nut_tree, herbs, stones, clay, ore)

if __name__ == "__main__":
    into = kit.start()
    for make in MAKERS:
        make(into)

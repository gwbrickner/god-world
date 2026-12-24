"""What grows or lies about by itself, one of each: a berry bush, mushrooms, a hazel, herbs, loose
stones, a lump of clay, a bit of ore, and by the water reeds, shells and a shoal of fish.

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
import life
import nature
import tree as trees
from cover import blade

UP = Vector((0, 0, 1))
PLANT = (3400, 1000, 560)
# Where the light on a clump of reeds seems to come from, the same as for the blades.
LOW = Vector((0, 0, -0.6))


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


def reeds(folder: str) -> None:
    """Six sheaves of them. What's cut leaves its stubble, that's `body`. Lower than people, and in no
    paint that falls: they stand all winter."""
    for name, seed, tops in (("wild_reeds", 371, True), ("wild_reeds_02", 372, False)):
        clump = kit.Building(name, seed=seed)
        draw = clump.random
        feet = [Vector((0.06, -0.03, 0))]
        feet += [Vector((math.cos(i * 1.257 + 0.4), math.sin(i * 1.257 + 0.4), 0)) * 0.27 for i in range(5)]
        earth(clump, 0.40, "path-dark", seed, 0.012)
        for foot in feet:
            for k in range(6):
                angle = k * 1.05 + foot.x * 9
                way = Vector((math.cos(angle), math.sin(angle), 0))
                at = foot + way * draw.uniform(0.03, 0.085)
                # Cut off at a slant, a hand above the ground.
                stub = [at, at + way * 0.012 + Vector((0, 0, draw.uniform(0.07, 0.12)))]
                clump.add(kit.tube(stub, [0.011, 0.010], 4), "reed-straw", tone=0.75, puff=LOW, lods=(0,))
            far = kit.turned([(0.085, 0.0), (0.075, 0.085), (0.0, 0.09)], 5)
            clump.add(far, "reed-straw", Matrix.Translation(foot), tone=0.7, puff=LOW, lods=(1, 2))
        for i, foot in enumerate(feet):
            clump.part(f"goods_{i + 1}")
            for k in range(9):
                angle = k * 2.4 + i
                way = Vector((math.cos(angle), math.sin(angle), 0))
                at = foot + way * (0.015 + 0.028 * math.sqrt(k))
                tall = draw.uniform(0.50, 0.80) * (1.0 if tops else 0.86)
                paint = draw.choice(["reed-straw", "reed", "reed-light"])
                lean = way * draw.uniform(0.22, 0.6) + foot * 0.5
                blade(clump, at, lean, tall, 0.018, paint, draw.uniform(0.45, 0.85), (0,))
            far = kit.turned([(0.05, 0.0), (0.115, 0.42), (0.02, 0.70 if tops else 0.60)], 4)
            clump.add(far, ("reed", "reed-light")[i % 2], Matrix.Translation(foot * 1.25), puff=LOW, lods=(1, 2))
            if not tops:
                continue
            for k in range(2):
                angle = i * 1.9 + k * 2.7
                low = foot + Vector((math.cos(angle), math.sin(angle), 0)) * 0.05
                top = low * 1.35 + Vector((0, 0, draw.uniform(0.70, 0.92)))
                clump.add(kit.tube([low, top], [0.008, 0.006], 3), "reed", tone=0.5, puff=LOW, lods=(0,))
                head = kit.turned([(0.006, -0.14), (0.023, -0.12), (0.023, -0.02), (0.005, 0.0)], 6)
                clump.add(head, "hair_3", Matrix.Translation(top), tone=0.55, puff=LOW, lods=(0,))
                if k == 0:
                    far = kit.turned([(0.010, -0.15), (0.032, -0.11), (0.008, 0.0)], 4)
                    clump.add(far, "hair_3", Matrix.Translation(top), tone=0.55, puff=LOW, lods=(1, 2))
        clump.finish(folder, budget=share((4200, 760, 520), 6, 0.78), drop=(0.0, 0.0))


def shells(folder: str) -> None:
    """What the last tide left in a hollow of the sand: cockles, a snail's shell and some weed."""
    drift = kit.Building("wild_shells", seed=381)
    draw = drift.random
    for detail, lods in ((3, (0,)), (2, (1, 2))):
        hollow = kit.blob(1.0, 1.0, 0.18, detail, 3.0)
        for vert in hollow.verts:
            vert.co = Vector((vert.co.x * 0.46, vert.co.y * 0.34, vert.co.z * 0.022))
        drift.add(hollow, "path-dark", tone=0.55, lods=lods)
    for k in range(9):
        weed(drift, put(draw.uniform(-0.36, 0.36), draw.uniform(-0.26, 0.26), 0.022, k * 77), 0.17, k)
    for k in range(8):
        a = k * 2.4
        pebble = kit.blob(draw.uniform(0.016, 0.032), 0.6, 0.2, 1, k)
        drift.add(pebble, "stone-light", put(0.40 * math.cos(a), 0.29 * math.sin(a), 0.018), lods=(0,))
    middles = [(0.02, 0.04), (0.24, -0.05), (-0.23, 0.07), (-0.07, -0.18), (0.13, 0.19)]
    for i, (x, y) in enumerate(middles):
        drift.part(f"goods_{i + 1}")
        for k in range(4):
            angle = k * 2.1 + i * 1.3
            far = 0.0 if k == 0 else 0.088
            at = put(x + far * math.cos(angle), y + far * math.sin(angle), 0.024 + 0.010 * k, angle * 57)
            at = at @ Matrix.Rotation(draw.uniform(-0.35, 0.35), 4, "X") @ Matrix.Scale(draw.uniform(0.56, 0.86), 4)
            paint = nature.SHELLS[(i + k) % len(nature.SHELLS)]
            if k == 3 and i % 2 == 0:
                cone = [(0.006, 0.0), (0.026, 0.055), (0.046, 0.12), (0.040, 0.13), (0.078, 0.25), (0.030, 0.33)]
                lies = at @ Matrix.Translation((0, 0, 0.045)) @ Matrix.Rotation(math.pi / 2 + 0.13, 4, "Y")
                drift.add(kit.turned(cone, 7), paint, lies, lods=(0,))
            else:
                drift.add(nature.cockle(), paint, at, closed=False, lods=(0,))
            if k < 3:
                dome = kit.turned([(0.075, 0.0), (0.055, 0.035), (0.0, 0.05)], 6 - k)
                drift.add(dome, paint, put(x + far * math.cos(angle), y + far * math.sin(angle), 0.016), lods=(1, 2))
    drift.finish(folder, budget=share((4600, 760, 420), 5, 0.8), drop=(0.0, 0.0))


def mussels(folder: str) -> None:
    """On a wet rock that the tide leaves bare: dark blue ones, close together, points down."""
    rock = kit.Building("wild_shells_02", seed=382)
    draw = rock.random
    stones = ((0.0, 0.03, 0.34, 0.62), (0.33, -0.10, 0.18, 0.6), (-0.32, -0.13, 0.15, 0.6))
    for i, (x, y, r, flat) in enumerate(stones):
        rock.add(kit.blob(r, flat, 0.16, 3 if i == 0 else 2, i * 4.7), "stone-dark", put(x, y, r * 0.16), lods=(0,))
        rock.add(kit.blob(r, flat, 0.12, 1, i * 4.7), "stone-dark", put(x, y, r * 0.16), lods=(1, 2))
    for k in range(9):
        a = k * 0.70
        weed(rock, put(0.37 * math.cos(a), 0.36 * math.sin(a) + 0.02, 0.02, k * 40), 0.20, k)
    spots = [(0.02, -0.02), (0.17, 0.10), (-0.17, 0.08), (0.11, -0.17), (-0.11, -0.16)]
    for i, (x, y) in enumerate(spots):
        rock.part(f"goods_{i + 1}")
        for k in range(15):
            far, angle = 0.030 * math.sqrt(k), k * 2.4 + i
            px, py = x + far * math.cos(angle), y + far * math.sin(angle)
            out = min(((px / 0.34) ** 2 + ((py - 0.03) / 0.34) ** 2), 0.9)
            up = 0.040 + 0.34 * 0.62 * math.sqrt(1 - out)
            # Narrow at the hinge, that's how they hold on.
            one = kit.turned([(0.012, 0.0), (0.032, 0.048), (0.030, 0.080), (0.0, 0.104)], 5)
            for vert in one.verts:
                vert.co.x *= 0.62
            tip = Matrix.Rotation(draw.uniform(-0.5, 0.5) - py * 2.2, 4, "X") @ Matrix.Rotation(px * 2.2, 4, "Y")
            shade = ("clothes_cool-deep", "clothes_cool-dark", "stone-deep")[k % 3]
            at = Matrix.Translation((px, py, up)) @ tip @ Matrix.Rotation(draw.uniform(0, 6.28), 4, "Z")
            rock.add(one, shade, at, tone=draw.uniform(0.3, 0.9), lods=(0,))
        up = 0.05 + 0.34 * 0.62 * math.sqrt(1 - min((x / 0.34) ** 2 + ((y - 0.03) / 0.34) ** 2, 0.9))
        heap = kit.blob(0.085, 0.55, 0.22, 1, i * 2.0)
        rock.add(heap, "clothes_cool-deep", put(x, y, up, i * 60), lods=(1, 2))
    rock.finish(folder, budget=share((3500, 900, 560), 5, 0.68), drop=(0.0, 0.0))


def weed(thing: kit.Building, at: Matrix, long: float, i: int) -> None:
    """A bit of seaweed, as wet things lie: all from one spot, and bent."""
    for k in range(3):
        bend = thing.random.uniform(-1.2, 1.2)
        strand, spot = [], Vector((0, 0, 0.006))
        for step in range(4):
            strand.append(spot.copy())
            way = k * 1.9 + bend * step / 2
            spot += Vector((math.cos(way), math.sin(way), 0)) * long / 3
        leaf = kit.tube(strand, [0.009, 0.019, 0.017, 0.004], 4)
        thing.add(leaf, ("green", "leaves-dark", "timber-light")[i % 3], at.copy(), lods=(0,))


# An outline laid down, its x along y.
FLAT = Matrix.Rotation(math.pi / 2, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "X")
# How deep the shoal swims under the origin, which is on the surface.
SHOAL_DEEP = 0.26


def shoal(folder: str) -> None:
    """Small fish close under the water, that swim in a ring to the left. shoal.gdshader moves them.
    The three little ones in the middle, `body`, are always there."""
    ring = kit.Building("wild_fish", seed=391)
    ring.own = "shoal"
    draw = ring.random
    for k in range(3):
        fish(ring, 0.20 + 0.03 * k, k * 2.09, -SHOAL_DEEP - 0.05, 0.55)
    for i in range(6):
        ring.part(f"goods_{i + 1}")
        # From both sides of the ring, so that it's still one when half of them are caught.
        for k in range(2):
            angle = i * 0.52 + k * math.pi + draw.uniform(-0.05, 0.05)
            far = 0.42 if (i + k) % 2 else 0.68
            fish(
                ring,
                far + draw.uniform(-0.04, 0.04),
                angle,
                -SHOAL_DEEP + draw.uniform(-0.05, 0.04),
                draw.uniform(0.85, 1.1),
            )
    ring.finish(folder, budget=share((4200, 1000, 420), 6, 0.86), drop=(0.0, 0.0))


def fish(ring: kit.Building, far: float, angle: float, deep: float, size: float) -> None:
    """One as long as a forearm, its nose to the left as seen from the middle: that's how it turns."""
    at = Matrix.Rotation(angle, 4, "Z") @ Matrix.Translation((far, 0, deep)) @ Matrix.Rotation(math.pi, 4, "Z")
    at = at @ Matrix.Scale(size, 4)
    rows = [(-0.150, 0.010, 0.012), (-0.120, 0.024, 0.030), (-0.065, 0.034, 0.046), (0.0, 0.032, 0.048)]
    rows += [(0.065, 0.020, 0.032), (0.125, 0.006, 0.013)]
    # A dark back, or nobody would see it from above, with sides that shine.
    for paint, low, high in (("clothes_cool-deep", 0.10, 1.0), ("stone-light", -1.0, 0.10)):
        ring.add(life.side_of(rows, low, high), paint, at, tone=0.5, lods=(0,))
    tail = [(-0.004, 0.0), (0.050, 0.044), (0.034, 0.0), (0.050, -0.044)]
    # Flat on the water's side too, so the tail shows from above.
    lies = at @ Matrix.Translation((0, 0.120, 0)) @ FLAT
    ring.add(kit.extruded(tail, 0.006, 0.0), "clothes_cool-dark", lies, tone=0.5, lods=(0,))
    flat = [(-0.150, 0.0), (-0.06, 0.036), (0.06, 0.022), (0.115, 0.006), (0.165, 0.040)]
    flat += [(0.165, -0.040), (0.115, -0.006), (0.06, -0.022), (-0.06, -0.036)]
    ring.add(kit.extruded(flat, 0.03, 0.0), "clothes_cool-deep", at @ FLAT, tone=0.5, lods=(1, 2))


MAKERS = (berry_bush, mushrooms, nut_tree, herbs, stones, clay, ore, reeds, shells, mussels, shoal)

if __name__ == "__main__":
    into = kit.start()
    for make in MAKERS:
        make(into)

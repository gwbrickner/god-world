"""What stands along a stream: reeds and the stones that the water has left bare.

blender --background --factory-startup --python models/brook.py -- <folder>
"""

import math
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit
from cover import blade

# Where the light on a clump seems to come from, the same as for the blades.
UP = Vector((0, 0, -0.6))


def reeds(folder: str) -> None:
    """Lower than people, so nobody is lost behind them. One clump has cattails, the other doesn't.
    No paint of leaves that fall: they stand all winter, and the game draws a clump in one go."""
    for name, seed, tops in (("reeds", 611, 3), ("reeds_02", 617, 0)):
        clump = kit.Building(name, seed=seed)
        draw = clump.random
        for i in range(13 if tops else 10):
            angle = i * 2.4
            way = Vector((math.cos(angle), math.sin(angle), 0))
            foot = way * (0.02 + 0.045 * math.sqrt(i))
            tall = draw.uniform(0.42, 0.72) * (1.0 if tops else 0.78)
            paint = draw.choice(["reed-straw", "reed", "reed-light"])
            blade(clump, foot, way * draw.uniform(0.35, 0.8), tall, 0.017, paint, draw.uniform(0.45, 0.85))
        for i in range(tops):
            angle = 0.7 + i * 2.2
            foot = Vector((math.cos(angle), math.sin(angle), 0)) * 0.06
            top = foot * 2.1 + Vector((0, 0, 0.62 + 0.09 * i))
            clump.add(kit.tube([foot, top], [0.008, 0.006], 3), "reed", tone=0.5, puff=UP)
            head = kit.turned([(0.006, -0.13), (0.022, -0.11), (0.022, -0.02), (0.005, 0.0)], 6)
            clump.add(head, "hair_3", Matrix.Translation(top), tone=0.55, puff=UP)
        clump.finish(folder, levels=1)


def brook_stones(folder: str) -> None:
    """Rounded by the water, dark and wet at the foot. They lie half sunk."""
    heaps = (
        [(0, 0, 0.15), (0.21, 0.07, 0.10), (0.05, -0.18, 0.075)],
        [(0, 0, 0.115), (-0.17, 0.05, 0.08), (0.10, 0.13, 0.06), (0.16, -0.06, 0.045)],
    )
    for number, stones in enumerate(heaps):
        name = "brook_stones" if number == 0 else "brook_stones_02"
        heap = kit.Building(name, seed=619 + number)
        for i, (x, y, r) in enumerate(stones):
            paint = ["stone", "stone-light", "stone-dark", "stone"][i]
            heap.add(kit.blob(r, 0.68, 0.14, 1, i * 2.3 + number * 5), paint, Matrix.Translation((x, y, r * 0.16)))
        first = stones[0][2]
        moss = kit.blob(first * 0.42, 0.35, 0.3, 1, number)
        heap.add(moss, "green", Matrix.Translation((-first * 0.3, first * 0.1, first * 0.66)))
        heap.finish(folder, levels=1)


if __name__ == "__main__":
    into = kit.start()
    for make in (reeds, brook_stones):
        make(into)

"""Small things that people make, carry and leave lying about.

blender --background --factory-startup --python models/items.py -- <folder> [names]
"""

import math
import sys
from pathlib import Path

from mathutils import Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit


def lantern(folder: str) -> None:
    """A lantern with a ring to carry it by. It stands on the ground just as well."""
    thing = kit.Building("lantern", seed=211)
    thing.block("stone-deep", (0.24, 0.24, 0.045), (0, 0, 0), (0, 0, 0), 0.015)
    thing.block("lamplight", (0.165, 0.165, 0.24), (0, 0, 0.045), (0, 0, 0), 0.03)
    for x in (-0.09, 0.09):
        for y in (-0.09, 0.09):
            thing.beam("stone-deep", (x, y, 0.03), (x, y, 0.30), 0.026, 0.006, lods=(0, 1))
    thing.block("stone-deep", (0.26, 0.26, 0.10), (0, 0, 0.285), (0, 0, 0), 0.02, 0.45)
    ring = [Vector((0.065 * math.sin(a * 0.7), 0, 0.445 - 0.065 * math.cos(a * 0.7))) for a in range(10)]
    thing.add(kit.tube(ring, [0.011] * 10, 5), "stone-deep", lods=(0,))
    thing.spot("light", (0, 0, 0.42))
    thing.finish(folder, budget=(600, 250, 120))


if __name__ == "__main__":
    into = kit.start()
    chosen = sys.argv[sys.argv.index("--") + 2 :]
    for make in (lantern,):
        if not chosen or make.__name__ in chosen:
            make(into)

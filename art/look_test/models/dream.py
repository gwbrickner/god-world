"""What stands over the roof of somebody who dreams: a small cloud with a moon on it, and stars.

blender --background --factory-startup --python models/dream.py -- <folder>
"""

import math
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit


def cloud(folder: str) -> None:
    it = kit.Building("dream_cloud", seed=701)
    puffs = [(-0.62, 0.0, 0.10, 0.26), (-0.28, 0.06, 0.24, 0.36), (0.14, -0.02, 0.20, 0.34), (0.52, 0.03, 0.12, 0.27)]
    puffs += [(0.80, 0.0, 0.04, 0.17), (-0.04, -0.20, 0.08, 0.24), (0.30, 0.22, 0.10, 0.22), (-0.42, -0.16, 0.05, 0.20)]
    for i, (x, y, z, r) in enumerate(puffs):
        ball = kit.blob(r, 0.86, 0.05, 2, i * 3.1)
        for vert in ball.verts:
            # A flat foot, like the clouds in the sky. Pressed and not cut, or faces lose their size.
            foot = -r * 0.30 - z * 0.7
            if vert.co.z < foot:
                vert.co.z = foot + (vert.co.z - foot) * 0.22
        it.add(ball, "snow", Matrix.Translation((x, y, z)), puff=Vector((0, 0, -0.3)), tone=0.55)
    # A moon that leans on it, and shines by itself.
    it.part("moon")
    outline = []
    for i in range(13):
        a = math.radians(-118 + 236 * i / 12)
        outline.append((0.30 * math.cos(a), 0.30 * math.sin(a)))
    for i in range(11):
        a = math.radians(98 - 196 * i / 10)
        outline.append((-0.13 + 0.245 * math.cos(a), 0.262 * math.sin(a)))
    moon = kit.extruded(outline, 0.09, 0.02)
    place = Matrix.Translation((0.10, 0.02, 0.70)) @ Matrix.Rotation(math.radians(24), 4, "Y")
    it.add(moon, "lamplight", place, tone=0.6)
    it.finish(folder, budget=(3000, 700, 300))


def star(folder: str) -> None:
    it = kit.Building("dream_star", seed=709)
    outline = []
    for i in range(10):
        a = math.tau * i / 10 + math.pi / 2
        r = 0.115 if i % 2 == 0 else 0.054
        outline.append((r * math.cos(a), r * math.sin(a)))
    it.add(kit.extruded(outline, 0.045, 0.010), "lamplight", tone=0.7)
    it.finish(folder, budget=(400, 0, 0), levels=1)


if __name__ == "__main__":
    cloud(kit.start())
    star(kit.start())

"""Small animals that are only there to look alive. The game draws many of each at once, and
shaders/butterfly.gdshader and shaders/bird.gdshader move their wings, so they need no bones.

blender --background --factory-startup --python models/life.py -- <folder>

Wings are spread, and everything farther out than the hinge is wing: HINGE in the shaders.
"""

import math
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit

FLAT = Matrix.Rotation(-math.pi / 2, 4, "X")


def wing(it, outline: list, thick: float, high: float, paint: str, tone=0.5) -> None:
    """Both wings: an outline seen from above, as (how far out, how far back)."""
    for side in (1, -1):
        shape = kit.extruded([(side * x, back) for x, back in outline], thick, 0.0)
        it.add(shape, paint, Matrix.Translation((0, 0, high)) @ FLAT, tone=tone)


def butterfly(folder: str) -> None:
    it = kit.Building("butterfly", seed=601)
    body = [Vector((0, -0.036, 0.004)), Vector((0, 0.0, 0.0)), Vector((0, 0.040, -0.004))]
    it.add(kit.tube(body, [0.006, 0.008, 0.003], 5), "dark_wood", tone=0.4)
    for side in (1, -1):
        feeler = [Vector((0, -0.034, 0.005)), Vector((side * 0.006, -0.062, 0.020))]
        it.add(kit.tube(feeler, [0.0016, 0.0022], 3), "dark_wood", tone=0.3)
    # The dark edge is a bigger wing under the coloured one.
    fore = [(0.004, 0.004), (0.004, -0.018), (0.050, -0.052), (0.080, -0.050), (0.086, -0.030), (0.066, 0.002)]
    hind = [(0.004, 0.000), (0.056, 0.002), (0.064, 0.022), (0.050, 0.046), (0.030, 0.050), (0.006, 0.022)]
    for outline in (fore, hind):
        middle = (sum(x for x, _ in outline) / 6, sum(y for _, y in outline) / 6)
        small = [
            (max(middle[0] + (x - middle[0]) * 0.90 - 0.002, 0.004), middle[1] + (y - middle[1]) * 0.88)
            for x, y in outline
        ]
        wing(it, outline, 0.0016, 0.003, "dark_wood", 0.6)
        wing(it, small, 0.0040, 0.003, "own_top", 0.62)
    # Bigger than a real one, or nobody would see it.
    it.finish(folder, bend=lambda at: at * 1.25, budget=(400, 0, 0), levels=1)


def sparrow(folder: str) -> None:
    it = kit.Building("sparrow", seed=607)
    lean = Matrix.Rotation(math.radians(-14), 4, "X")
    it.add(kit.blob(1.0, 1.0, 0.03, 2), "timber-light", Matrix.Translation((0, 0.005, 0.078)) @ lean
           @ Matrix.Diagonal((0.044, 0.070, 0.046, 1)), tone=0.5)  # fmt: skip
    it.add(kit.blob(1.0, 1.0, 0.0, 2), "wall_lit", Matrix.Translation((0, -0.016, 0.068))
           @ Matrix.Diagonal((0.037, 0.052, 0.038, 1)), tone=0.6)  # fmt: skip
    it.add(kit.blob(0.034, 1.0, 0.0, 2), "timber", Matrix.Translation((0, -0.056, 0.126)), tone=0.6)
    for side in (1, -1):
        it.add(kit.blob(0.017, 1.0, 0.0, 1), "wall_lit", Matrix.Translation((side * 0.018, -0.068, 0.118)), tone=0.6)
        it.add(kit.blob(0.0062, 1.0, 0.0, 1), "eyes", Matrix.Translation((side * 0.024, -0.079, 0.133)), tone=0.4)
        leg = [
            Vector((side * 0.015, 0.004, 0.045)),
            Vector((side * 0.017, 0.0, 0.002)),
            Vector((side * 0.017, -0.026, 0.002)),
        ]
        it.add(kit.tube(leg, [0.0038, 0.0034, 0.0020], 4), "clay", tone=0.4)
    beak = kit.turned([(0.011, 0.0), (0.001, 0.026)], 5)
    it.add(beak, "dark_wood", Matrix.Translation((0, -0.086, 0.123)) @ Matrix.Rotation(math.radians(98), 4, "X"))
    tail = kit.extruded([(-0.012, 0.050), (0.012, 0.050), (0.024, 0.142), (0.0, 0.130), (-0.024, 0.142)], 0.008, 0.0)
    it.add(tail, "dark_wood", Matrix.Translation((0, 0, 0.086)) @ FLAT, tone=0.5)
    # Long feathers, and a lighter row that covers where they start.
    long = [(0.030, 0.045), (0.030, -0.032), (0.105, -0.040), (0.165, -0.014), (0.178, 0.012), (0.130, 0.036)]
    cover = [(0.030, 0.012), (0.030, -0.034), (0.100, -0.042), (0.130, -0.026), (0.092, 0.004)]
    wing(it, long, 0.006, 0.094, "dark_wood", 0.6)
    wing(it, cover, 0.012, 0.095, "timber-light", 0.6)
    it.finish(folder, budget=(1100, 0, 0), levels=1)


if __name__ == "__main__":
    folder = kit.start()
    butterfly(folder)
    sparrow(folder)

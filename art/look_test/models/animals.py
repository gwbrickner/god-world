"""Chicken, chick, goose, sheep, dog, cat and rat.

blender --background --factory-startup --python models/animals.py -- <folder> [names]

Their coats are `own_hair`, with `own_accent` for patches, so animals.json can colour each
one. They have a few bones: body, neck, head, legs, wings and tail. The front is -y.
"""

import math
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit

BUDGET = (3000, 800, 200)
COAT, PATCH = "own_hair", "own_accent"


class Animal(kit.Building):
    def ball(self, paint, at, size, turn=(0, 0, 0), detail=2, rough=0.0, tone=None, lods=None) -> None:
        """A soft shape with these half sizes. `turn` is in degrees."""
        x, y, z = (math.radians(angle) for angle in turn)
        spin = Matrix.Rotation(z, 4, "Z") @ Matrix.Rotation(y, 4, "Y") @ Matrix.Rotation(x, 4, "X")
        shape = kit.blob(1.0, 1.0, rough, detail, at[0] * 7 + at[1] * 3)
        self.add(shape, paint, Matrix.Translation(at) @ spin @ Matrix.Diagonal((*size, 1)), tone=tone, lods=lods)

    def line(self, paint, points, radii, sides=6, lods=None, tone=None) -> None:
        self.add(kit.tube([Vector(at) for at in points], radii, sides), paint, lods=lods, tone=tone)

    def eyes(self, at, size=0.020, lids=(COAT, COAT)) -> None:
        """Two eyes, and the part `lids` that covers them in sleep. Lids are the paint around
        the right eye and the left one."""
        for side in (-1, 1):
            spot = Vector((side * at[0], at[1], at[2]))
            self.ball("eyes", spot, (size * 0.8, size * 0.8, size * 1.15), detail=2, tone=0.5, lods=(0, 1))
            glint = spot + Vector((side * size * 0.45 + size * 0.2, -size * 0.65, size * 0.45))
            self.ball("snow", glint, (size * 0.28,) * 3, detail=1, tone=1.0, lods=(0,))
            now, self.now = self.now, "lids"
            self.ball(lids[side > 0], spot, (size * 1.05, size * 1.05, size * 1.3), detail=2, lods=(0, 1))
            self.now = now

    def legs(self, wide, front, back, high, radius, paint, foot, hips=None) -> None:
        """Four legs, each a bone of its own from the hip down."""
        for name, y in (("front", front), ("back", back)):
            for end, side in (("left", 1), ("right", -1)):
                self.bone = f"leg_{name}_{end}"
                x = side * wide
                knee = 0.02 if name == "back" else -0.004
                line = [(x, y, high), (x, y + knee, high * 0.5), (x, y, 0.02)]
                self.line(paint, line, [radius * 1.35, radius, radius * 0.9], 7, lods=(0, 1, 2))
                self.ball(foot, (x, y - radius * 0.5, radius * 0.62), (radius * 1.12, radius * 1.5, radius * 0.7))
                if hips and name == "back":
                    self.ball(hips, (x, y + 0.005, high * 0.98), (radius * 1.5, radius * 2.3, high * 0.36))


def four_legged(name: str, seed: int, back: float, front: float, high: float, neck, head, tail, wide: float) -> Animal:
    """The body turns at the hips, so it can sit."""
    animal = Animal(name, seed=seed)
    animal.bones = {"body": ((0, back, high), None), "neck": (neck, "body"), "head": (head, "neck")}
    for end, side in (("left", 1), ("right", -1)):
        animal.bones[f"leg_front_{end}"] = ((side * wide, front, high), "body")
        animal.bones[f"leg_back_{end}"] = ((side * wide, back, high), "body")
    animal.bones["tail"] = (tail, "body")
    return animal


def sheep(folder: str) -> None:
    it = four_legged("sheep", 301, 0.20, -0.20, 0.30, (0, -0.24, 0.52), (0, -0.36, 0.64), (0, 0.40, 0.50), 0.13)
    it.legs(0.13, -0.20, 0.20, 0.32, 0.042, PATCH, PATCH + "-dark")
    it.bone = "body"
    middle, half = Vector((0, 0.02, 0.47)), Vector((0.21, 0.33, 0.19))
    it.ball(COAT + "-dark", middle, half, tone=0.4, lods=(0, 1))
    for i in range(46):
        z = 1 - 2 * (i + 0.5) / 46
        angle = i * 2.39996
        out = Vector((math.sqrt(1 - z * z) * math.cos(angle), math.sqrt(1 - z * z) * math.sin(angle), z))
        at = middle + Vector((out.x * half.x, out.y * half.y, out.z * half.z))
        size = it.random.uniform(0.082, 0.108)
        it.ball(
            COAT, at, (size, size, size * 0.9), detail=1 if i % 3 else 2, rough=0.1, tone=0.35 + 0.5 * z, lods=(0, 1)
        )
    whole = half * 1.24
    it.ball(COAT, middle, whole, detail=2, rough=0.12, tone=0.7, lods=(2,))
    it.bone = "tail"
    it.ball(COAT, (0, 0.40, 0.45), (0.055, 0.06, 0.085), (-20, 0, 0), rough=0.1)
    it.bone = "neck"
    it.ball(COAT, (0, -0.30, 0.56), (0.13, 0.13, 0.14), rough=0.12)
    it.bone = "head"
    it.ball(PATCH, (0, -0.43, 0.62), (0.088, 0.105, 0.115), (28, 0, 0), detail=3)
    it.ball(PATCH, (0, -0.515, 0.565), (0.060, 0.070, 0.058), (20, 0, 0))
    it.ball("skin_1-warm", (0, -0.578, 0.578), (0.026, 0.012, 0.016), detail=1, lods=(0,))
    for side in (-1, 1):
        it.ball(PATCH, (side * 0.135, -0.385, 0.655), (0.070, 0.024, 0.034), (0, side * 24, side * -12))
    for x, y, z in ((0, -0.42, 0.735), (0.062, -0.385, 0.715), (-0.062, -0.385, 0.715), (0, -0.345, 0.74)):
        it.ball(COAT, (x, y, z), (0.062, 0.062, 0.055), rough=0.1, detail=2)
    it.eyes((0.074, -0.492, 0.650), 0.022, (PATCH, PATCH))
    it.spot("back", (0, 0.05, 0.68))
    it.finish(folder, budget=BUDGET, drop=(0.05, 0.10))


def dog(folder: str) -> None:
    it = four_legged("dog", 307, 0.17, -0.15, 0.24, (0, -0.19, 0.36), (0, -0.25, 0.47), (0, 0.25, 0.35), 0.075)
    it.legs(0.075, -0.15, 0.17, 0.27, 0.032, COAT, PATCH, hips=COAT)
    it.bone = "body"
    it.ball(COAT, (0, -0.10, 0.31), (0.115, 0.155, 0.125), detail=3)
    it.ball(COAT, (0, 0.12, 0.305), (0.10, 0.165, 0.105), detail=3)
    it.ball(PATCH, (0.012, 0.055, 0.345), (0.098, 0.115, 0.082), (0, 0, 14), rough=0.05)
    it.ball("wall_lit", (0, -0.205, 0.300), (0.070, 0.062, 0.085), rough=0.05)
    it.bone = "tail"
    it.line(COAT, [(0, 0.25, 0.34), (0, 0.33, 0.42), (0, 0.35, 0.52)], [0.030, 0.034, 0.022], 7)
    it.ball(PATCH, (0, 0.348, 0.54), (0.026, 0.028, 0.045))
    it.bone = "neck"
    it.line(COAT, [(0, -0.15, 0.33), (0, -0.25, 0.47)], [0.090, 0.075], 9)
    it.line("clothes_warm", [(0, -0.198, 0.385), (0, -0.215, 0.405)], [0.092, 0.090], 10, lods=(0, 1))
    it.ball("lamplight", (0, -0.300, 0.368), (0.020, 0.012, 0.022), detail=2, lods=(0,))
    it.bone = "head"
    it.ball(COAT, (0, -0.275, 0.515), (0.112, 0.108, 0.100), detail=3)
    it.ball("wall_lit", (0, -0.385, 0.482), (0.055, 0.075, 0.046), detail=3)
    it.ball("eyes", (0, -0.458, 0.502), (0.024, 0.017, 0.017), tone=0.5)
    it.ball(PATCH, (0.050, -0.325, 0.548), (0.052, 0.052, 0.046), detail=2, lods=(0, 1))
    it.line("clothes_warm", [(0, -0.425, 0.447), (0, -0.440, 0.425)], [0.018, 0.012], 5, lods=(0,))
    for side in (-1, 1):
        it.ball(PATCH, (side * 0.112, -0.262, 0.515), (0.026, 0.050, 0.080), (0, side * -14, 0), detail=2)
    it.eyes((0.050, -0.372, 0.535), 0.018, (COAT, PATCH))
    it.finish(folder, budget=BUDGET, drop=(0.05, 0.10))


def cat(folder: str) -> None:
    it = four_legged("cat", 311, 0.12, -0.10, 0.15, (0, -0.13, 0.235), (0, -0.155, 0.27), (0, 0.18, 0.22), 0.050)
    it.legs(0.050, -0.10, 0.12, 0.17, 0.021, COAT, "wall_lit", hips=COAT)
    it.bone = "body"
    it.ball(COAT, (0, 0.02, 0.195), (0.074, 0.180, 0.075), detail=3)
    it.ball("wall_lit", (0, -0.135, 0.195), (0.045, 0.040, 0.055))
    for i in range(4):
        y = -0.055 + i * 0.062
        arc = []
        for k in range(7):
            angle = math.radians(20 + 140 * k / 6)
            swell = math.sqrt(max(1 - ((y - 0.02) / 0.180) ** 2, 0)) * 1.015
            arc.append((0.074 * swell * math.cos(angle), y, 0.195 + 0.075 * swell * math.sin(angle)))
        it.line(PATCH, arc, [0.003] + [0.012] * 5 + [0.003], 5, lods=(0, 1))
    it.bone = "tail"
    curl = [(0, 0.18, 0.215), (0, 0.25, 0.25), (0, 0.275, 0.33), (0.01, 0.255, 0.40), (0.02, 0.275, 0.45)]
    it.line(COAT, curl, [0.020, 0.021, 0.021, 0.020, 0.014], 7)
    it.ball(PATCH, (0.02, 0.277, 0.452), (0.019, 0.020, 0.030))
    it.bone = "neck"
    it.line(COAT, [(0, -0.10, 0.20), (0, -0.155, 0.275)], [0.058, 0.055], 8)
    it.bone = "head"
    it.ball(COAT, (0, -0.180, 0.310), (0.086, 0.074, 0.070), detail=3)
    it.ball("wall_lit", (0, -0.245, 0.288), (0.034, 0.022, 0.024))
    it.ball("skin_1-warm", (0, -0.268, 0.300), (0.010, 0.007, 0.007), detail=1, lods=(0, 1))
    for side in (-1, 1):
        ear = kit.turned([(0.034, 0.0), (0.020, 0.036), (0.002, 0.070)], 4)
        lean = Matrix.Translation((side * 0.050, -0.172, 0.355)) @ Matrix.Rotation(side * 0.28, 4, "Y")
        it.add(ear, PATCH if side > 0 else COAT, lean @ Matrix.Diagonal((1, 0.6, 1, 1)))
        inner = kit.turned([(0.020, 0.0), (0.001, 0.044)], 4)
        it.add(
            inner,
            "skin_1-warm",
            lean @ Matrix.Translation((0, -0.012, 0.004)) @ Matrix.Diagonal((1, 0.5, 1, 1)),
            lods=(0,),
        )
    for x in (-0.026, 0, 0.026):
        it.line(PATCH, [(x, -0.236, 0.345), (x, -0.205, 0.374)], [0.007, 0.005], 5, lods=(0,))
    it.eyes((0.037, -0.246, 0.318), 0.015)
    it.finish(folder, budget=BUDGET, drop=(0.05, 0.10))


def rat(folder: str) -> None:
    it = four_legged("rat", 313, 0.045, -0.045, 0.045, (0, -0.07, 0.065), (0, -0.09, 0.07), (0, 0.10, 0.045), 0.034)
    it.legs(0.034, -0.045, 0.045, 0.050, 0.010, "skin_1-warm", "skin_1-warm", hips=COAT)
    it.bone = "body"
    it.ball(COAT, (0, 0.025, 0.066), (0.056, 0.088, 0.054), (-6, 0, 0), detail=3)
    it.bone = "tail"
    way = [(0, 0.10, 0.045), (0.02, 0.16, 0.022), (0.06, 0.20, 0.014), (0.05, 0.26, 0.012), (0.01, 0.30, 0.012)]
    it.line("skin_1-warm", way, [0.011, 0.009, 0.008, 0.006, 0.003], 6)
    it.bone = "head"
    it.ball(COAT, (0, -0.085, 0.075), (0.040, 0.055, 0.038), (12, 0, 0), detail=3)
    it.ball(COAT, (0, -0.128, 0.062), (0.021, 0.026, 0.018), (12, 0, 0))
    it.ball("skin_1-warm", (0, -0.155, 0.060), (0.009, 0.008, 0.008), detail=1, tone=0.8)
    for side in (-1, 1):
        it.ball(COAT, (side * 0.036, -0.070, 0.112), (0.026, 0.009, 0.027), (0, 0, side * 18))
        it.ball("skin_1-warm", (side * 0.035, -0.078, 0.112), (0.018, 0.006, 0.019), (0, 0, side * 18), lods=(0, 1))
    it.eyes((0.026, -0.120, 0.086), 0.0085)
    it.finish(folder, budget=BUDGET, drop=(0.04, 0.08))


def bird(name: str, seed: int, high: float, wide: float, neck, head, tail, wing) -> Animal:
    it = Animal(name, seed=seed)
    it.bones = {"body": ((0, 0.0, high), None), "neck": (neck, "body"), "head": (head, "neck")}
    it.bones["tail"] = (tail, "body")
    for end, side in (("left", 1), ("right", -1)):
        it.bones[f"wing_{end}"] = ((side * wing[0], wing[1], wing[2]), "body")
        it.bones[f"leg_{end}"] = ((side * wide, 0.0, high), None)
    return it


def bird_legs(it: Animal, wide: float, high: float, radius: float, toe: float, paint: str, webbed: bool) -> None:
    for end, side in (("left", 1), ("right", -1)):
        it.bone = f"leg_{end}"
        x = side * wide
        it.line(paint, [(x, 0.0, high), (x, 0.012, 0.015)], [radius * 1.2, radius], 6, lods=(0, 1))
        # From afar a plain post, which can't get lost when shapes are simplified.
        it.keep = True
        it.box(paint, (radius * 2.2, radius * 2.2, high), Matrix.Translation((x, 0.006, 0.0)), 0.0, lods=(2,))
        it.keep = False
        if webbed:
            foot = kit.extruded([(0, 0.02), (-toe * 0.62, -toe), (0, -toe * 1.12), (toe * 0.62, -toe)], 0.014, 0.0)
            it.add(foot, paint, Matrix.Translation((x, 0.012, 0.012)) @ Matrix.Rotation(-math.pi / 2, 4, "X"))
            continue
        for angle in (-32, 0, 32, 180):
            way = Vector((math.sin(math.radians(angle)), -math.cos(math.radians(angle)), 0))
            start = Vector((x, 0.012, 0.012))
            it.line(paint, [start, start + way * toe * (0.6 if angle == 180 else 1)], [radius, radius * 0.5], 5, (0, 1))


def chicken(folder: str) -> None:
    """One file for hen and rooster: show the part `hen` or `rooster`."""
    it = bird("chicken", 317, 0.13, 0.050, (0, -0.09, 0.25), (0, -0.13, 0.34), (0, 0.12, 0.25), (0.085, -0.03, 0.25))
    bird_legs(it, 0.050, 0.14, 0.011, 0.060, "lamplight-dark", False)
    it.bone = "body"
    it.ball(COAT, (0, 0.01, 0.21), (0.105, 0.150, 0.110), (-14, 0, 0), detail=3)
    it.ball(COAT + "-light", (0, -0.085, 0.20), (0.078, 0.072, 0.085), rough=0.05)
    for end, side in (("left", 1), ("right", -1)):
        it.bone = f"wing_{end}"
        it.ball(PATCH, (side * 0.098, 0.030, 0.225), (0.026, 0.092, 0.062), (-16, 0, side * 6))
        for i in range(3):
            tip = (side * 0.104, 0.105 + 0.012 * i, 0.245 - 0.026 * i)
            it.ball(PATCH + "-dark", tip, (0.014, 0.046, 0.017), (-16, 0, 0), detail=1, lods=(0, 1))
    it.bone = "neck"
    it.line(COAT, [(0, -0.055, 0.23), (0, -0.108, 0.29), (0, -0.13, 0.36)], [0.088, 0.066, 0.050], 9)
    it.bone = "head"
    it.ball(COAT, (0, -0.135, 0.375), (0.056, 0.058, 0.056), detail=3)
    beak = kit.turned([(0.022, 0.0), (0.014, 0.022), (0.001, 0.046)], 5)
    it.add(beak, "lamplight", Matrix.Translation((0, -0.183, 0.370)) @ Matrix.Rotation(math.radians(100), 4, "X"))
    it.eyes((0.040, -0.170, 0.386), 0.0115)

    it.part("hen")
    for y, size in ((-0.165, 0.015), (-0.140, 0.019), (-0.113, 0.015)):
        it.ball("clothes_warm", (0, y, 0.434), (0.010, size, size * 1.2))
    it.ball("clothes_warm", (0, -0.190, 0.340), (0.010, 0.012, 0.018), lods=(0, 1))
    it.bone = "tail"
    for i in range(5):
        x = (i - 2) * 0.026
        line = [(x * 0.6, 0.10, 0.255), (x, 0.165, 0.315), (x * 1.3, 0.195, 0.355 - abs(x) * 0.6)]
        it.line(PATCH, line, [0.030, 0.027, 0.008], 5)

    it.part("rooster")
    it.bone = "head"
    for i, (y, size) in enumerate(((-0.185, 0.018), (-0.158, 0.024), (-0.128, 0.026), (-0.098, 0.020))):
        it.ball("clothes_warm", (0, y, 0.442 - 0.004 * abs(i - 1.5)), (0.011, size * 0.8, size * 1.5))
    for side in (-1, 1):
        it.ball("clothes_warm", (side * 0.012, -0.186, 0.328), (0.010, 0.014, 0.030))
    it.bone = "tail"
    for i in range(9):
        x = (i % 3 - 1) * 0.030
        tall = 0.13 + 0.035 * (i // 3)
        line = [(x * 0.5, 0.10, 0.25), (x, 0.16, 0.27 + tall)]
        line += [(x * 1.3, 0.235, 0.28 + tall), (x * 1.5, 0.285, 0.18 + tall)]
        it.line(("green-dark", PATCH, "clothes_cool-dark")[i // 3], line, [0.026, 0.024, 0.020, 0.004], 5)
    it.finish(
        folder,
        budget={"body": (2000, 520, 130), "hen": (900, 260, 60), "rooster": (1000, 270, 70), "lids": (170, 28, 0)},
        drop=(0.05, 0.10),
    )


def chick(folder: str) -> None:
    it = bird("chick", 331, 0.04, 0.022, (0, -0.02, 0.09), (0, -0.03, 0.11), (0, 0.05, 0.08), (0.046, 0, 0.08))
    bird_legs(it, 0.022, 0.05, 0.006, 0.026, "lamplight-dark", False)
    it.bone = "body"
    it.ball("lamplight", (0, 0.008, 0.075), (0.050, 0.060, 0.048), rough=0.04)
    for end, side in (("left", 1), ("right", -1)):
        it.bone = f"wing_{end}"
        it.ball("lamplight-dark", (side * 0.047, 0.015, 0.080), (0.010, 0.030, 0.020))
    it.bone = "head"
    it.ball("lamplight", (0, -0.030, 0.128), (0.042, 0.042, 0.040))
    beak = kit.turned([(0.012, 0.0), (0.001, 0.024)], 5)
    it.add(beak, "orange", Matrix.Translation((0, -0.066, 0.124)) @ Matrix.Rotation(math.radians(95), 4, "X"))
    it.eyes((0.028, -0.058, 0.138), 0.009, ("lamplight", "lamplight"))
    it.finish(folder, budget=(900, 300, 100), drop=(0.05, 0.10))


def goose(folder: str) -> None:
    it = bird("goose", 337, 0.17, 0.062, (0, -0.16, 0.32), (0, -0.20, 0.60), (0, 0.22, 0.32), (0.115, -0.05, 0.31))
    bird_legs(it, 0.062, 0.18, 0.015, 0.105, "orange", True)
    it.bone = "body"
    it.ball(COAT, (0, 0.01, 0.275), (0.135, 0.225, 0.130), (-8, 0, 0), detail=3)
    it.ball(COAT, (0, 0.155, 0.300), (0.095, 0.130, 0.085), (-22, 0, 0), detail=2)
    it.bone = "tail"
    for i in range(3):
        it.line(COAT, [(0, 0.20, 0.32), ((i - 1) * 0.05, 0.305, 0.385)], [0.050, 0.010], 6)
    for end, side in (("left", 1), ("right", -1)):
        it.bone = f"wing_{end}"
        it.ball(PATCH, (side * 0.122, 0.035, 0.295), (0.030, 0.155, 0.080), (-10, 0, side * 5), detail=2)
        for i in range(3):
            tip = (side * 0.128, 0.165 + 0.018 * i, 0.325 - 0.034 * i)
            it.ball(PATCH + "-dark", tip, (0.016, 0.068, 0.022), (-14, 0, 0), detail=1, lods=(0, 1))
    neck = [(0, -0.12, 0.27), (0, -0.195, 0.36), (0, -0.180, 0.47), (0, -0.195, 0.59)]
    it.bone = ("body", "neck", 0.25, 0.37)
    it.line(COAT, neck, [0.100, 0.064, 0.046, 0.046], 9)
    it.bone = "head"
    it.ball(COAT, (0, -0.215, 0.615), (0.056, 0.072, 0.056), detail=3)
    it.ball("orange", (0, -0.300, 0.600), (0.030, 0.056, 0.022), (8, 0, 0), detail=2)
    it.ball("orange-dark", (0, -0.268, 0.622), (0.030, 0.024, 0.024), detail=2, lods=(0, 1))
    it.eyes((0.045, -0.250, 0.632), 0.0125)
    it.finish(folder, budget=BUDGET, drop=(0.05, 0.10))


if __name__ == "__main__":
    into = kit.start()
    chosen = sys.argv[sys.argv.index("--") + 2 :]
    for make in (chicken, chick, goose, sheep, dog, cat, rat):
        if not chosen or make.__name__ in chosen:
            make(into)

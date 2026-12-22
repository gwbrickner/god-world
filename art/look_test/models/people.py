"""Villagers: chunky and toy-like, with clothes and a tool that show their trade.

blender --background --factory-startup --python models/people.py -- <folder>
"""

import math
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit

HEAD = Vector((0.0, 0.0, 0.855))
FLAT = 0.84  # bodies are a little flatter from front to back


def tunic_radius(z: float) -> float:
    """How wide the tunic is: out over the hips, in at the belt, out at the chest."""
    table = [(0.25, 0.212), (0.33, 0.196), (0.41, 0.170), (0.46, 0.168), (0.55, 0.176), (0.62, 0.150), (0.67, 0.085)]
    for (a, wide_a), (b, wide_b) in zip(table, table[1:], strict=False):
        if z <= b:
            return wide_a + (wide_b - wide_a) * kit.smoothstep(a, b, z)
    return table[-1][1]


def fold(angle: float, z: float) -> float:
    """Folds that open toward the hem."""
    open_ = kit.smoothstep(0.46, 0.25, z) if z < 0.46 else 0.0
    return 0.020 * open_ * math.sin(angle * 9 + 0.8) + 0.008 * open_ * math.sin(angle * 5)


def tunic(person: kit.Building, paint: str) -> None:
    part = bmesh.new()
    sides = 54
    rings = []
    heights = [0.262, 0.25, 0.256, 0.29, 0.33, 0.37, 0.41, 0.435, 0.46, 0.50, 0.55, 0.59, 0.62, 0.65, 0.67]
    for i, z in enumerate(heights):
        ring = []
        for k in range(sides):
            angle = math.tau * k / sides
            r = tunic_radius(max(z, 0.25)) + fold(angle, z) - (0.02 if i == 0 else 0.0)
            ring.append(part.verts.new((r * math.cos(angle), r * math.sin(angle) * FLAT, z)))
        rings.append(ring)
    for a, b in zip(rings, rings[1:], strict=False):
        for k in range(sides):
            j = (k + 1) % sides
            part.faces.new((a[k], a[j], b[j], b[k]))
    part.faces.new(reversed(rings[0]))
    part.faces.new(rings[-1])
    person.add(part, paint, tone=0.55)


def apron(person: kit.Building, paint: str) -> None:
    """A panel that follows the tunic at the front, with a pocket."""
    for low, high, wide, lift, colour in (
        (0.275, 0.60, 0.92, 0.012, paint),
        (0.325, 0.385, 0.42, 0.024, paint + "-dark" if "-" not in paint else paint),
    ):
        part = bmesh.new()
        across, up = 14, 9
        shells = []
        for out in (lift, lift - 0.012):
            shell = []
            for j in range(up + 1):
                z = low + (high - low) * j / up
                narrow = 1.0 - 0.42 * kit.smoothstep(0.45, 0.60, z)
                row = []
                for i in range(across + 1):
                    angle = -math.pi / 2 + (i / across - 0.5) * 2 * wide * narrow
                    r = tunic_radius(z) + fold(angle, z) * 0.6 + out + 0.006
                    row.append(part.verts.new((r * math.cos(angle), r * math.sin(angle) * FLAT, z)))
                shell.append(row)
            shells.append(shell)
        front, back = shells
        for j in range(up):
            for i in range(across):
                part.faces.new((front[j][i], front[j][i + 1], front[j + 1][i + 1], front[j + 1][i]))
                part.faces.new((back[j][i], back[j + 1][i], back[j + 1][i + 1], back[j][i + 1]))
        rim_front = front[0] + [row[-1] for row in front[1:]] + front[-1][-2::-1] + [row[0] for row in front[-2:0:-1]]
        rim_back = back[0] + [row[-1] for row in back[1:]] + back[-1][-2::-1] + [row[0] for row in back[-2:0:-1]]
        for i in range(len(rim_front)):
            j = (i + 1) % len(rim_front)
            part.faces.new((rim_front[j], rim_front[i], rim_back[i], rim_back[j]))
        person.add(part, colour, tone=0.6)


def hoop(radius: float, z: float, thick: float, tall: float = 1.0, lumps: float = 0.0) -> bmesh.types.BMesh:
    """A ring round the body, for belts, cuffs and scarves."""
    part = bmesh.new()
    around, sides, rings = 28, 8, []
    for i in range(around):
        angle = math.tau * i / around
        fat = thick * (1.0 + lumps * math.sin(angle * 5 + 1.0))
        ring = []
        for k in range(sides):
            turn = math.tau * k / sides
            r = radius + fat * math.cos(turn)
            at = (r * math.cos(angle), r * math.sin(angle) * FLAT, z + fat * tall * math.sin(turn))
            ring.append(part.verts.new(at))
        rings.append(ring)
    for i in range(around):
        a, b = rings[i], rings[(i + 1) % around]
        for k in range(sides):
            j = (k + 1) % sides
            part.faces.new((a[k], a[j], b[j], b[k]))
    return part


def legs(person: kit.Building, trousers: str) -> None:
    for side in (-1, 1):
        x = side * 0.082
        leg = kit.turned([(0.066, 0.10), (0.070, 0.18), (0.076, 0.32)], 12)
        person.add(leg, trousers, Matrix.Translation((x, 0, 0)))
        # Boots with a sole, a turned-down cuff and a round toe.
        turn = Matrix.Translation((x, 0, 0)) @ Matrix.Rotation(side * 0.22, 4, "Z")
        toe = kit.blob(0.078, 0.74, 0.0, 3)
        for vert in toe.verts:
            vert.co.y = vert.co.y * 1.42 - 0.035
            vert.co.z = max(vert.co.z, -0.045)
        person.add(toe, "dark_wood", turn @ Matrix.Translation((0, 0, 0.058)))
        person.add(kit.turned([(0.066, 0.05), (0.068, 0.15), (0.072, 0.165)], 12), "dark_wood", turn)
        person.add(
            kit.turned([(0.070, 0.148), (0.083, 0.152), (0.083, 0.185), (0.070, 0.19)], 12), "timber-light", turn
        )
        sole = kit.turned([(0.081, 0.0), (0.083, 0.010), (0.080, 0.020)], 16)
        for vert in sole.verts:
            vert.co.y = vert.co.y * 1.42 - 0.035
        person.add(sole, "dark_wood-deep", turn)


def arm(person: kit.Building, side: int, points: list, sleeve: str, skin: str) -> None:
    """Shoulder, elbow and hand. The sleeve is rolled up above the elbow."""
    shoulder, elbow, hand = (Vector(point) for point in points)
    end = shoulder.lerp(elbow, 0.92)
    person.add(kit.blob(0.062, 1.0, 0.0, 2), sleeve, Matrix.Translation(shoulder), tone=0.55)
    person.add(kit.tube([shoulder, shoulder.lerp(end, 0.5), end], [0.060, 0.056, 0.058], 12), sleeve, tone=0.55)
    roll = [end + (elbow - shoulder).normalized() * d for d in (-0.018, -0.008, 0.012, 0.022)]
    person.add(kit.tube(roll, [0.058, 0.068, 0.068, 0.056], 12), sleeve + "-light")
    person.add(kit.blob(0.042, 1.0, 0.0, 2), skin, Matrix.Translation(elbow), tone=0.5)
    person.add(kit.tube([elbow, elbow.lerp(hand, 0.6), hand], [0.040, 0.036, 0.030], 12), skin, tone=0.5)
    person.add(kit.blob(0.050, 1.0, 0.0, 2), skin, Matrix.Translation(hand), tone=0.5)
    thumb = hand + Vector((-side * 0.03, -0.028, 0.026))
    person.add(kit.blob(0.021, 1.0, 0.0, 2), skin, Matrix.Translation(thumb), tone=0.5)


def head(person: kit.Building, skin: str) -> None:
    person.add(kit.turned([(0.055, 0.63), (0.055, 0.72)], 12), skin, tone=0.5)
    ball = kit.blob(1.0, 1.0, 0.0, 3)
    for vert in ball.verts:
        # Fuller cheeks than forehead.
        cheek = 1.0 + 0.05 * math.exp(-(((vert.co.z + 0.35) / 0.4) ** 2))
        vert.co = Vector((vert.co.x * 0.192 * cheek, vert.co.y * 0.176 * cheek, vert.co.z * 0.182))
    person.add(ball, skin, Matrix.Translation(HEAD), tone=0.5)
    for side in (-1, 1):
        person.add(
            kit.blob(0.036, 1.15, 0.0, 2), skin, Matrix.Translation(HEAD + Vector((side * 0.194, 0.012, -0.022)))
        )
        person.add(
            kit.blob(0.020, 1.15, 0.0, 1),
            skin + "-warm",
            Matrix.Translation(HEAD + Vector((side * 0.216, -0.004, -0.022))),
        )
        eye = Matrix.Translation(HEAD + Vector((side * 0.070, -0.170, -0.008))) @ Matrix.Diagonal((0.9, 0.5, 1.25, 1))
        person.add(kit.blob(0.022, 1.0, 0.0, 1), "eyes", eye, tone=0.5, lods=(0, 1))
        glint = HEAD + Vector((side * 0.070 + 0.007, -0.1815, 0.005))
        person.add(kit.blob(0.0058, 1.0, 0.0, 1), "snow", Matrix.Translation(glint), tone=1.0, lods=(0,))
        cheek = Matrix.Translation(HEAD + Vector((side * 0.110, -0.143, -0.061)))
        cheek = cheek @ Matrix.Rotation(side * 0.62, 4, "Z") @ Matrix.Diagonal((1.15, 0.17, 0.8, 1))
        person.add(kit.blob(0.032, 1.0, 0.0, 2), skin + "-warm", cheek, tone=0.6)


def hair(person: kit.Building, paint: str, style: str, under: float) -> None:
    """`under` is the height of the hat's rim, which the hair stays below."""
    draw = person.random
    cap = kit.blob(1.0, 1.0, 0.03, 3, 3.0)
    for vert in cap.verts:
        vert.co = Vector((vert.co.x * 0.207, vert.co.y * 0.196, vert.co.z * 0.186))
    for vert in cap.verts:
        vert.co.z = min(vert.co.z, under - 0.03)
    person.add(cap, paint, Matrix.Translation(HEAD + Vector((0, 0.030, 0.036))), tone=0.45)

    def lock(points: list, fat: float) -> None:
        line = [HEAD + Vector((x, y, min(z, under - 0.03 * i))) for i, (x, y, z) in enumerate(points)]
        radii = [fat * k for k in (0.55, 1.0, 0.95, 0.30)]
        person.add(kit.tube(line, radii, 8), paint, tone=draw.uniform(0.3, 0.9))

    # A fringe swept to one side, then locks over the ears and down the neck.
    for i in range(7):
        x = -0.135 + i * 0.043
        lock(
            [
                (0.055 + x * 0.25, -0.07, 0.205),
                (x * 0.8 + 0.01, -0.150, 0.165),
                (x * 1.08 - 0.012, -0.178, 0.112),
                (x * 1.18 - 0.036, -0.176, 0.062 + 0.018 * (i % 2)),
            ],
            0.034,
        )
    for side in (-1, 1):
        for i in range(3):
            y = -0.09 + i * 0.062
            drop = -0.055 if style != "short" else 0.0
            lock(
                [
                    (side * 0.13, y * 0.7, 0.17),
                    (side * 0.192, y, 0.10),
                    (side * 0.212, y + 0.01, 0.03),
                    (side * 0.205, y + 0.018, -0.02 + drop),
                ],
                0.036,
            )
    for i in range(6):
        x = -0.135 + i * 0.054
        end = -0.13 if style != "short" else -0.075
        lock([(x * 0.6, 0.13, 0.17), (x, 0.205, 0.07), (x * 1.05, 0.21, -0.03), (x * 0.95, 0.178, end)], 0.042)
    if style == "bun":
        person.add(kit.blob(0.088, 0.92, 0.12, 3, 1.0), paint, Matrix.Translation(HEAD + Vector((0.0, 0.225, -0.045))))
        ring = kit.tube(
            [
                HEAD + Vector((0.066 * math.cos(a), 0.172, -0.045 + 0.066 * math.sin(a)))
                for a in [math.tau * i / 14 for i in range(15)]
            ],
            [0.014] * 15,
            6,
        )
        person.add(ring, "clothes_warm")


def straw_hat(person: kit.Building) -> None:
    lean = Matrix.Translation(HEAD + Vector((0, 0.026, 0.112))) @ Matrix.Rotation(math.radians(-9), 4, "X")
    shape = [
        (0.20, -0.012),
        (0.350, -0.034),
        (0.360, -0.024),
        (0.222, 0.012),
        (0.208, 0.085),
        (0.165, 0.130),
        (0.06, 0.145),
    ]
    brim = kit.turned(shape, 36)
    for vert in brim.verts:
        angle = math.atan2(vert.co.y, vert.co.x)
        far = max(math.hypot(vert.co.x, vert.co.y) - 0.2, 0.0)
        vert.co.z += far * 0.16 * math.sin(angle * 3 + 0.5)
    person.add(brim, "hair_1", lean, tone=0.8)
    for radius, z in ((0.258, -0.001), (0.304, -0.010), (0.350, -0.020)):
        person.add(
            kit.turned([(radius - 0.006, z), (radius, z + 0.007), (radius + 0.006, z - 0.002)], 36), "hair_1-dark", lean
        )
    person.add(kit.turned([(0.218, 0.012), (0.228, 0.018), (0.221, 0.046), (0.210, 0.048)], 28), "clothes_warm", lean)


def cap(person: kit.Building, paint: str) -> None:
    lean = Matrix.Translation(HEAD + Vector((0, 0.03, 0.095)))
    top = kit.blob(1.0, 1.0, 0.05, 3, 8.0)
    for vert in top.verts:
        vert.co = Vector((vert.co.x * 0.232, vert.co.y * 0.226, max(vert.co.z, -0.1) * 0.165 + 0.02))
        vert.co.x += max(vert.co.z, 0.0) * 0.28
    person.add(top, paint, lean)
    person.add(hoop(0.224, 0.0, 0.028, 1.0, 0.05), paint + "-light", lean)


def basket(person: kit.Building, at: Vector) -> None:
    """Woven bands, a handle and today's vegetables."""
    place = Matrix.Translation(at)
    person.add(kit.turned([(0.075, 0.0), (0.105, 0.09), (0.095, 0.09), (0.07, 0.03)], 18), "hair_1-dark", place)
    for i in range(4):
        z = 0.012 + i * 0.024
        r = 0.078 + 0.030 * (z / 0.09)
        band = [
            Vector(
                (
                    (r + 0.006 * (-1) ** (k + i)) * math.cos(math.tau * k / 18),
                    (r + 0.006 * (-1) ** (k + i)) * math.sin(math.tau * k / 18),
                    z,
                )
            )
            for k in range(19)
        ]
        person.add(kit.tube(band, [0.0115] * 19, 6), "hair_1", place)
    handle = [
        Vector((0.105 * math.cos(a), 0, 0.08 + 0.13 * math.sin(a))) for a in [math.pi * i / 10 for i in range(11)]
    ]
    person.add(kit.tube(handle, [0.011] * 11, 6), "hair_1", place)
    for i, (x, y) in enumerate([(-0.04, -0.03), (0.035, -0.04), (0.0, 0.035), (0.05, 0.02)]):
        person.add(
            kit.blob(0.034, 0.9, 0.05, 2, i),
            ["clothes_warm", "leaves", "clothes_warm", "roof"][i],
            place @ Matrix.Translation((x, y, 0.095)),
        )


def hoe(person: kit.Building, at: Vector) -> None:
    top, foot = at + Vector((-0.20, 0.02, 0.60)), at + Vector((0.09, -0.05, -0.37))
    line = [top.lerp(foot, i / 6) + Vector((0.006 * math.sin(i * 1.7), 0, 0)) for i in range(7)]
    person.add(kit.tube(line, [0.017] * 7, 8), "timber-light")
    person.beam("stone-dark", tuple(top + Vector((0, 0.03, -0.02))), tuple(top + Vector((0, -0.11, 0.0))), 0.022, 0.006)
    person.block("stone-dark", (0.13, 0.02, 0.10), tuple(top + Vector((0, -0.115, -0.085))), (8, 0, 0), 0.007)


def far_figure(who: kit.Building, skin: str, hair_paint: str, top: str, trousers: str, extra: str) -> None:
    """The same villager in a few big shapes, for when they're small on the screen."""
    who.near_only()
    far = {"lods": (2,), "tone": 0.55}
    for side in (-1, 1):
        who.add(kit.turned([(0.085, 0.0), (0.072, 0.30)], 4), trousers, Matrix.Translation((side * 0.082, 0, 0)), **far)
        sleeve = [Vector((side * 0.14, 0, 0.61)), Vector((side * 0.25, 0, 0.49)), Vector((side * 0.20, -0.14, 0.45))]
        who.add(kit.tube(sleeve, [0.060, 0.055, 0.045], 4), top, **far)
    body = kit.turned([(0.215, 0.25), (0.170, 0.44), (0.150, 0.62), (0.07, 0.68)], 7)
    who.add(body, top, **far)
    if extra == "grower":
        who.block("wall_lit", (0.22, 0.03, 0.30), (0, -0.185, 0.28), lods=(2,))
    ball = kit.blob(0.190, 0.95, 0.0, 1)
    who.add(ball, skin, Matrix.Translation(HEAD), **far)
    if extra == "grower":
        who.add(kit.turned([(0.205, 0.78), (0.215, 0.95)], 7), hair_paint, Matrix.Translation((0, 0.045, 0)), **far)
        who.part("hat")
        who.add(kit.turned([(0.355, 0.94), (0.215, 0.98), (0.07, 1.11)], 8), "hair_1", **far)
    else:
        who.add(kit.turned([(0.205, 0.80), (0.215, 0.95)], 7), hair_paint, Matrix.Translation((0, 0.045, 0)), **far)
        who.part("hat")
        who.add(kit.turned([(0.245, 0.94), (0.225, 1.03), (0.08, 1.11)], 8), "clothes_warm", **far)


def person(folder: str, name: str, skin: str, hair_paint: str, style: str, top: str, trousers: str, extra: str) -> None:
    who = kit.Building(name, seed=len(name) * 7)
    legs(who, trousers)
    tunic(who, top)
    who.add(hoop(0.172, 0.438, 0.020, 1.15), "dark_wood")
    who.block("lamplight", (0.058, 0.022, 0.052), (0.0, -0.170, 0.412), bevel=0.008)
    who.block("dark_wood", (0.026, 0.012, 0.024), (0.0, -0.182, 0.426), bevel=0.004)
    head(who, skin)
    hair(who, hair_paint, style, {"grower": 0.115, "woodcutter": 0.105}[extra])
    if extra == "grower":
        apron(who, "wall_lit")
        who.add(hoop(0.098, 0.665, 0.036, 0.9, 0.16), "clothes_cool")
        knot = Matrix.Translation((0.045, -0.115, 0.635)) @ Matrix.Rotation(0.4, 4, "Y")
        who.add(kit.turned([(0.012, 0.03), (0.034, -0.03), (0.026, -0.075)], 8), "clothes_cool", knot)
        arm(who, 1, [(0.150, 0.0, 0.612), (0.250, -0.012, 0.500), (0.215, -0.135, 0.455)], top, skin)
        arm(who, -1, [(-0.150, 0.0, 0.612), (-0.255, 0.0, 0.480), (-0.268, -0.125, 0.400)], top, skin)
        who.part("carried")
        basket(who, Vector((0.235, -0.155, 0.275)))
        who.part("tool")
        hoe(who, Vector((-0.268, -0.150, 0.395)))
        who.part("hat")
        straw_hat(who)
    elif extra == "woodcutter":
        who.part("hat")
        cap(who, "clothes_warm")
        who.part("body")
        who.add(hoop(0.100, 0.665, 0.034, 0.9, 0.12), "wall_shaded")
        for side in (-1, 1):
            strap = [
                Vector((side * 0.10, -0.150, 0.45)),
                Vector((side * 0.098, -0.158, 0.55)),
                Vector((side * 0.085, -0.118, 0.645)),
            ]
            who.add(kit.tube(strap, [0.017] * 3, 6), "timber-light")
        arm(who, 1, [(0.150, 0.0, 0.612), (0.255, 0.0, 0.492), (0.150, -0.185, 0.470)], top, skin)
        arm(who, -1, [(-0.150, 0.0, 0.612), (-0.255, 0.0, 0.492), (-0.170, -0.185, 0.470)], top, skin)
        who.part("carried")
        for i, (x, y, z) in enumerate([(0, 0, 0), (0.0, -0.075, 0.012), (0.0, -0.036, 0.074)]):
            log = Matrix.Translation((-0.02 + x, -0.205 + y, 0.50 + z)) @ Matrix.Rotation(
                math.pi / 2 + 0.06 * i, 4, "Y"
            )
            who.add(kit.turned([(0.040, -0.17), (0.042, 0.0), (0.040, 0.17)], 9), "timber", log)
            who.add(kit.turned([(0.031, -0.176), (0.031, 0.176)], 9), "path", log)
    who.part("body")
    far_figure(who, skin, hair_paint, top, trousers, extra)
    left, right = ((0.215, -0.135, 0.455), (-0.268, -0.125, 0.400))
    if extra == "woodcutter":
        left, right = ((0.150, -0.185, 0.470), (-0.170, -0.185, 0.470))
    who.spot("hand_left", left)
    who.spot("hand_right", right)
    who.spot("back", (0, 0.17, 0.52))
    who.spot("head", (0, 0.02, 1.0))
    who.finish(folder, budget=(6000, 1500, 300), drop=(0.05, 0.16))


if __name__ == "__main__":
    into = kit.start()
    person(into, "grower", "skin_2", "hair_2", "bun", "clothes_warm", "timber", "grower")
    person(into, "woodcutter", "skin_4", "hair_4", "short", "clothes_cool", "dark_wood", "woodcutter")

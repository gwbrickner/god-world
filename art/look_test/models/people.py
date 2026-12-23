"""Villagers: chunky and toy-like, made from one kit.

blender --background --factory-startup --python models/people.py -- <folder> [names]

There's a file for each size: `adult`, `elder`, `child` and `small_child`. Each holds one
body with bones, and every garment, haircut, hat and tool that size can have, as parts. The
game shows the parts it wants and picks the colours of skin, hair, top, legs and family.
`people.json` says which parts a trade wears and how a pose bends the bones.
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
NECK = 0.665
NOWHERE = Vector()
# Each bone's joint, and the bone it hangs on. No bone may share its name
# with a spot. Left is the villager's own left, at +x.
BONES = {
    "hips": ((0.0, 0.0, 0.30), None),
    "spine": ((0.0, 0.0, 0.42), "hips"),
    "neck": ((0.0, 0.0, NECK), "spine"),
    "arm_left": ((0.150, 0.0, 0.612), "spine"),
    "fore_left": ((0.236, -0.004, 0.505), "arm_left"),
    "wrist_left": ((0.262, -0.040, 0.392), "fore_left"),
    "arm_right": ((-0.150, 0.0, 0.612), "spine"),
    "fore_right": ((-0.236, -0.004, 0.505), "arm_right"),
    "wrist_right": ((-0.262, -0.040, 0.392), "fore_right"),
    "leg_left": ((0.082, 0.0, 0.30), "hips"),
    "leg_right": ((-0.082, 0.0, 0.30), "hips"),
}
SIDES = {1: "left", -1: "right"}
HAND = {side: Vector(BONES[f"wrist_{name}"][0]) for side, name in SIDES.items()}


# How much of a long hem stays behind when the legs go up. A robe is narrow, and shoes would
# come through.
SINKS = 0.28
ROBE_SINKS = 0.12


def cloth_bone(at: Vector, sinks: float = SINKS) -> dict:
    """Clothes bend at the waist, and a skirt goes with the legs: at the sides with one, and
    in the middle with both, so it swings when somebody walks and doesn't tear. A long hem goes
    with them only partly in front and behind: it sinks onto the lap of somebody who sits."""
    if at.z > 0.36:
        spine = kit.smoothstep(0.36, 0.52, at.z)
        return {"hips": 1.0 - spine, "spine": spine}
    hips = kit.smoothstep(0.12, 0.34, at.z)
    hips = max(hips, sinks * kit.smoothstep(0.05, 0.16, abs(at.y)) * kit.smoothstep(0.24, 0.10, at.z))
    left = kit.smoothstep(-0.16, 0.16, at.x)
    return {"hips": hips, "leg_left": (1.0 - hips) * left, "leg_right": (1.0 - hips) * (1.0 - left)}


def robe_bone(at: Vector) -> dict:
    return cloth_bone(at, ROBE_SINKS)


def put(x: float, y: float, z: float, turn: float = 0.0) -> Matrix:
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(turn), 4, "Z")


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


def cloth(person: kit.Building, paint: str, radius, heights: list, folds=fold, sides: int = 36) -> None:
    """Something worn round the body: a radius for each height, with folds."""
    cloth_at(person, paint, radius, heights, folds, sides, (0,))
    few = [heights[0], *heights[1:-1][1::2], heights[-1]]
    cloth_at(person, paint, radius, few, lambda angle, z: 0.0, 14, (1,))


def cloth_at(person: kit.Building, paint: str, radius, heights: list, folds, sides: int, lods: tuple) -> None:
    part = bmesh.new()
    rings = []
    for i, z in enumerate(heights):
        ring = []
        for k in range(sides):
            angle = math.tau * k / sides
            r = radius(z) + folds(angle, z) - (0.02 if i == 0 else 0.0)
            ring.append(part.verts.new((r * math.cos(angle), r * math.sin(angle) * FLAT, z)))
        rings.append(ring)
    for a, b in zip(rings, rings[1:], strict=False):
        for k in range(sides):
            j = (k + 1) % sides
            part.faces.new((a[k], a[j], b[j], b[k]))
    part.faces.new(reversed(rings[0]))
    part.faces.new(rings[-1])
    person.add(part, paint, tone=0.55, lods=lods)


UPPER = [0.41, 0.435, 0.46, 0.50, 0.55, 0.59, 0.62, 0.65, 0.67]


def belt(person: kit.Building) -> None:
    person.bone = "spine"
    person.add(hoop(0.176, 0.438, 0.021, 1.15), "dark_wood")
    person.block("lamplight", (0.058, 0.022, 0.052), (0.0, -0.176, 0.412), bevel=0.008)


def garments(person: kit.Building) -> None:
    """Four cuts, so people differ from afar: a tunic, a long dress, a robe and a smock."""
    person.part("tunic")
    person.bone = cloth_bone
    cloth(person, "own_top", lambda z: tunic_radius(max(z, 0.25)), [0.262, 0.25, 0.256, 0.29, 0.33, 0.37, *UPPER])
    belt(person)

    def skirt(z: float) -> float:
        return tunic_radius(z) if z > 0.42 else 0.170 + 0.105 * kit.smoothstep(0.43, 0.07, z) ** 0.8

    def pleats(angle: float, z: float) -> float:
        return 0.016 * kit.smoothstep(0.42, 0.12, z) * math.sin(angle * 11)

    person.part("dress")
    person.bone = cloth_bone
    long = [0.095, 0.08, 0.088, 0.14, 0.20, 0.26, 0.32, 0.37, *UPPER]
    cloth(person, "own_top", skirt, long, pleats)
    person.add(hoop(0.278, 0.098, 0.011, 1.0), "own_accent")
    # A laced bodice in the family's colour.
    person.bone = "spine"
    person.add(hoop(0.170, 0.440, 0.022, 1.5), "own_accent-dark")

    def straight(z: float) -> float:
        return max(tunic_radius(max(z, 0.45)) + 0.006, 0.0) + 0.062 * kit.smoothstep(0.50, 0.05, z)

    def heavy(angle: float, z: float) -> float:
        return 0.013 * kit.smoothstep(0.50, 0.15, z) * math.sin(angle * 7 + 0.5)

    person.part("robe")
    person.bone = robe_bone
    cloth(person, "own_top", straight, [0.065, 0.05, 0.058, 0.12, 0.20, 0.28, 0.35, *UPPER], heavy)
    person.add(hoop(0.242, 0.066, 0.012, 1.0), "own_top-light")
    for x in (-0.022, 0.022):
        # A stole down the front.
        line = [Vector((x * 1.6, -0.178, 0.10)), Vector((x * 1.6, -0.160, 0.40)), Vector((x * 3, -0.128, 0.63))]
        person.add(kit.tube(line, [0.021, 0.020, 0.018], 6), "own_accent")
    person.bone = robe_bone
    person.add(hoop(0.180, 0.43, 0.013, 1.0), "path")
    person.add(kit.tube([Vector((0.09, -0.165, 0.43)), Vector((0.10, -0.205, 0.27))], [0.010, 0.012], 5), "path")


def overclothes(person: kit.Building) -> None:
    """What a trade wears on top."""
    person.part("apron")
    apron(person, "wall_lit")
    person.part("leather")
    apron(person, "timber-light", 1.15, 0.262)
    person.part("straps")
    person.bone = "spine"
    for side in (-1, 1):
        for y in (-1, 1):
            strap = [Vector((side * 0.10, y * 0.150, 0.45)), Vector((side * 0.098, y * 0.158, 0.55))]
            strap.append(Vector((side * 0.085, y * 0.118, 0.645)))
            person.add(kit.tube(strap, [0.017] * 3, 6), "timber-light")
    person.part("vest")
    person.bone = cloth_bone

    def open_front(z: float) -> float:
        return tunic_radius(max(z, 0.33)) + 0.016

    part = bmesh.new()
    rows = []
    for z in (0.33, 0.40, 0.46, 0.54, 0.60, 0.645):
        row = []
        for k in range(25):
            angle = -math.pi / 2 + 0.36 + (math.tau - 0.72) * k / 24
            r = open_front(z)
            row.append(part.verts.new((r * math.cos(angle), r * math.sin(angle) * FLAT, z)))
        rows.append(row)
    for a, b in zip(rows, rows[1:], strict=False):
        for k in range(24):
            part.faces.new((a[k], a[k + 1], b[k + 1], b[k]))
    person.add(part, "timber-light", tone=0.5, closed=False)
    for side in (-1, 1):
        edge = [
            Vector((side * 0.068, -0.172, 0.33)),
            Vector((side * 0.062, -0.158, 0.46)),
            Vector((side * 0.052, -0.13, 0.62)),
        ]
        person.add(kit.tube(edge, [0.013] * 3, 6), "path-dark")
    person.part("shawl")
    person.bone = "spine"

    def shoulders(z: float) -> float:
        return 0.110 + 0.135 * kit.smoothstep(0.69, 0.50, z)

    def points(angle: float, z: float) -> float:
        return 0.007 * math.sin(angle * 8) * kit.smoothstep(0.66, 0.52, z)

    cloth(person, "own_accent", shoulders, [0.505, 0.495, 0.505, 0.55, 0.60, 0.645, 0.68, 0.70], points, 32)
    person.add(kit.blob(0.026, 1.0, 0.0, 1), "lamplight", Matrix.Translation((0.0, -0.155, 0.625)))
    person.part("quill")
    # A feather behind the ear, and ink on the fingers.
    person.bone = "neck"
    vane = [Vector((-0.212, -0.075, 0.015)), Vector((-0.232, 0.03, 0.075)), Vector((-0.228, 0.15, 0.165))]
    person.add(kit.tube([HEAD + at for at in vane], [0.006, 0.024, 0.004], 5), "snow")
    person.add(kit.tube([HEAD + vane[0] + Vector((0, -0.05, -0.025)), HEAD + vane[0]], [0.003, 0.006], 4), "hair_4")
    person.bone = "wrist_right"
    for y, z in ((-0.038, -0.018), (-0.020, -0.036), (-0.043, 0.006)):
        person.add(kit.blob(0.013, 1.0, 0.0, 1), "hair_4", Matrix.Translation(HAND[-1] + Vector((-0.008, y, z))))
    person.part("flour")
    # Where the baker wiped both hands.
    person.bone = cloth_bone
    dabs = ((-0.62, 0.37, 0.022), (0.60, 0.34, 0.026), (0.15, 0.54, 0.017), (-0.14, 0.57, 0.012), (0.02, 0.30, 0.014))
    for i, (angle, z, size) in enumerate(dabs):
        way = Vector((math.sin(angle), -math.cos(angle) * FLAT, 0))
        r = tunic_radius(z) + 0.050 * kit.smoothstep(0.46, 0.33, z) + 0.022
        turn = Matrix.Translation(Vector((way.x * r, way.y * r, z))) @ Matrix.Rotation(angle, 4, "Z")
        dab = kit.blob(size, 1.0, 0.22, 1, i * 2.0)
        for vert in dab.verts:
            vert.co.y *= 0.28
        person.add(dab, "snow", turn, tone=1.0, lods=(0,))
    person.part("satchel")
    person.bone = "spine"
    strap = [(0.105, -0.04, 0.665), (0.05, -0.155, 0.57), (-0.09, -0.165, 0.44), (-0.185, -0.07, 0.37)]
    person.add(kit.tube([Vector(at) for at in strap], [0.014] * 4, 6), "timber-dark")
    strap = [(0.105, 0.04, 0.665), (0.04, 0.155, 0.57), (-0.09, 0.160, 0.44), (-0.185, 0.03, 0.37)]
    person.add(kit.tube([Vector(at) for at in strap], [0.014] * 4, 6), "timber-dark")
    person.block("timber-light", (0.065, 0.17, 0.13), (-0.225, -0.02, 0.255), (0, 0, 0), 0.02)
    person.block("timber", (0.075, 0.18, 0.065), (-0.226, -0.02, 0.325), (0, 0, 0), 0.02)
    for i in range(5):
        stalk = Vector((-0.225, -0.08 + 0.03 * i, 0.38))
        tip = stalk + Vector((-0.02, -0.01, 0.07 + 0.012 * (i % 3)))
        person.add(kit.tube([stalk, tip], [0.006, 0.020], 5), ("green", "near_hills", "green-light")[i % 3])


def apron(person: kit.Building, paint: str, wide_: float = 0.92, low_: float = 0.275) -> None:
    """A panel that follows the tunic at the front, with a pocket."""
    person.bone = cloth_bone
    pocket = paint + "-dark" if "-" not in paint else paint
    for low, high, wide, lift, colour, across, up, lods in (
        (low_, 0.60, wide_, 0.016, paint, 14, 14, (0,)),
        (0.325, 0.385, 0.42, 0.028, pocket, 8, 3, (0,)),
        (low_, 0.60, wide_, 0.026, paint, 6, 5, (1,)),
    ):
        part = bmesh.new()
        shells = []
        for out in (lift, lift - 0.012):
            shell = []
            for j in range(up + 1):
                z = low + (high - low) * j / up
                narrow = 1.0 - 0.42 * kit.smoothstep(0.45, 0.60, z)
                # The belt goes over it.
                tied = 0.016 * math.exp(-(((z - 0.438) / 0.026) ** 2)) if 0 in lods else 0.0
                row = []
                for i in range(across + 1):
                    angle = -math.pi / 2 + (i / across - 0.5) * 2 * wide * narrow
                    r = (
                        tunic_radius(z)
                        + fold(angle, z) * 0.6
                        + out
                        + 0.006
                        - tied
                        + 0.026 * kit.smoothstep(0.43, 0.32, z)
                    )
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
        person.add(part, colour, tone=0.6, lods=lods)


def hoop(
    radius: float, z: float, thick: float, tall: float = 1.0, lumps: float = 0.0, around: int = 28, sides: int = 8
) -> bmesh.types.BMesh:
    """A ring round the body, for belts, cuffs and scarves."""
    part = bmesh.new()
    rings = []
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


def body(person: kit.Building) -> None:
    """Head, arms, legs and scarf. The sleeves and the scarf belong to it too."""
    person.part("body")
    for side, name in SIDES.items():
        x = side * 0.082
        person.bone = f"leg_{name}"
        person.add(
            kit.turned([(0.060, 0.10), (0.062, 0.18), (0.074, 0.25), (0.076, 0.32)], 12), "own_legs", put(x, 0, 0)
        )
        # Boots with a sole, a turned-down cuff and a round toe.
        turn = put(x, 0, 0) @ Matrix.Rotation(side * 0.22, 4, "Z")
        toe = kit.blob(0.078, 0.74, 0.0, 2)
        for vert in toe.verts:
            vert.co.y = vert.co.y * 1.42 - 0.035
            vert.co.z = max(vert.co.z, -0.045)
        person.add(toe, "dark_wood", turn @ Matrix.Translation((0, 0, 0.058)))
        person.add(kit.turned([(0.066, 0.05), (0.068, 0.15), (0.072, 0.165)], 12), "dark_wood", turn)
        cuff = [(0.070, 0.148), (0.083, 0.152), (0.083, 0.185), (0.070, 0.19)]
        person.add(kit.turned(cuff, 12), "timber-light", turn)
    for side in SIDES:
        arm(person, side)
    head(person, "own_skin")
    person.bone = "spine"
    person.add(hoop(0.098, 0.665, 0.036, 0.9, 0.16), "own_accent")
    knot = put(0.045, -0.115, 0.635) @ Matrix.Rotation(0.4, 4, "Y")
    person.add(kit.turned([(0.012, 0.03), (0.034, -0.03), (0.026, -0.075)], 8), "own_accent", knot)
    for side, name in SIDES.items():
        person.bone = f"wrist_{name}"
        person.spot(f"hand_{name}", HAND[side])
    person.bone = "spine"
    person.spot("back", (0, 0.17, 0.52))
    person.bone = "neck"
    person.spot("head", (0, 0.02, 1.0))


def arm(person: kit.Building, side: int) -> None:
    """Shoulder, elbow and hand, hanging. The sleeve is rolled up above the elbow."""
    name = SIDES[side]
    shoulder, elbow, hand = (Vector(BONES[f"{joint}_{name}"][0]) for joint in ("arm", "fore", "wrist"))
    end = shoulder.lerp(elbow, 0.92)
    person.bone = f"arm_{name}"
    person.add(kit.blob(0.062, 1.0, 0.0, 2), "own_top", Matrix.Translation(shoulder), tone=0.55)
    person.add(kit.tube([shoulder, shoulder.lerp(end, 0.5), end], [0.060, 0.056, 0.058], 10), "own_top", tone=0.55)
    roll = [end + (elbow - shoulder).normalized() * d for d in (-0.018, -0.008, 0.012, 0.022)]
    person.add(kit.tube(roll, [0.058, 0.068, 0.068, 0.056], 10), "own_top-light")
    person.add(kit.blob(0.042, 1.0, 0.0, 1), "own_skin", Matrix.Translation(elbow), tone=0.5)
    person.bone = f"fore_{name}"
    person.add(kit.tube([elbow, elbow.lerp(hand, 0.6), hand], [0.040, 0.036, 0.030], 10), "own_skin", tone=0.5)
    person.add(kit.blob(0.050, 1.0, 0.0, 2), "own_skin", Matrix.Translation(hand), tone=0.5)


def head(person: kit.Building, skin: str) -> None:
    person.bone = "neck"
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
        person.add(kit.blob(0.022, 1.0, 0.0, 1), "eyes", eye, tone=0.5, lods=(0,))
        glint = HEAD + Vector((side * 0.070 + 0.007, -0.1815, 0.005))
        person.add(kit.blob(0.0058, 1.0, 0.0, 1), "snow", Matrix.Translation(glint), tone=1.0, lods=(0,))
        # Farther away an eye is a dark dot, too simple to be thinned into a triangle.
        person.add(on_face(side * 0.070, -0.008, 0.019, 0.027, 0.007, 9), "eyes", closed=False, tone=0.5, lods=(1,))
        # Skin on skin, so it can't be seen until they blush.
        cheek = on_face(side * 0.088, -0.056, 0.044, 0.031, 0.0012, 14, 1.0)
        person.add(cheek, skin, closed=False, tone=0.5, lods=(0,))
    person.keep = True
    person.add(mouth(), "eyes", tone=0.5, lods=(0,))
    person.keep = False


def lids(person: kit.Building) -> None:
    """Shut eyes, for sleeping: skin over each eye, and the lashes in a small curve."""
    person.part("lids")
    person.bone = "neck"
    for side in (-1, 1):
        eye = HEAD + Vector((side * 0.070, -0.170, -0.008))
        lid = Matrix.Translation(eye) @ Matrix.Diagonal((1.3, 0.92, 1.45, 1))
        person.add(kit.blob(0.022, 1.0, 0.0, 2), "own_skin", lid, tone=0.5, lods=(0, 1))
        lash = [
            eye + Vector((0.025 * k, -0.0175 + 0.007 * k * k, -0.012 + 0.011 * k * k)) for k in (-1, -0.5, 0, 0.5, 1)
        ]
        person.add(kit.tube(lash, [0.003, 0.0045, 0.005, 0.0045, 0.003], 5), "eyes", tone=0.5, lods=(0, 1))


def skin_at(u: float, v: float, up: float) -> Vector:
    """A place on the face, `u` to the side and `v` up from its middle, and `up` out of it."""
    low = max(1.0 - (u / 0.196) ** 2 - (v / 0.182) ** 2, 0.0)
    cheek = 1.0 + 0.05 * math.exp(-(((v / 0.182 + 0.35) / 0.4) ** 2))
    return HEAD + Vector((u, -0.176 * cheek * math.sqrt(low) - up, v))


def on_face(
    x: float, z: float, wide: float, tall: float, lift: float, sides: int, blush: float = 0.0
) -> bmesh.types.BMesh:
    """A flat oval that lies on the skin, so it never shows at the edge of the face. `blush` is how
    pink its middle can get. Add it with `closed=False`: it faces the right way already."""
    part = bmesh.new()
    pink = part.verts.layers.float.new("blush")
    middle = part.verts.new(skin_at(x, z, lift + 0.0015))
    middle[pink] = blush
    rings = []
    for share in (0.6, 1.0):
        ring = []
        for k in range(sides):
            angle = math.tau * k / sides
            at = skin_at(x + wide * share * math.cos(angle), z + tall * share * math.sin(angle), lift)
            vert = part.verts.new(at)
            # The rim is hardly pink, but the shader has to know that it's part of a cheek.
            vert[pink] = blush * (0.62 if share < 1.0 else 0.02)
            ring.append(vert)
        rings.append(ring)
    for k in range(sides):
        j = (k + 1) % sides
        part.faces.new((middle, rings[0][k], rings[0][j]))
        part.faces.new((rings[0][k], rings[1][k], rings[1][j], rings[0][j]))
    return part


def mouth() -> bmesh.types.BMesh:
    """A small smile. It's as thin as nothing until the game says how much they smile."""
    along = [k / 3 for k in range(-3, 4)]
    fat = [0.0052 * (1.0 - 0.55 * k * k) for k in along]
    line = [skin_at(0.030 * k, -0.088 + 0.013 * k * k, -0.001) for k in along]
    part = kit.tube(line, fat, 6)
    thick = part.verts.layers.float.new("smile")
    for vert in part.verts:
        near = min(range(len(line)), key=lambda k: (vert.co - line[k]).length)
        vert[thick] = (vert.co - line[near]).length
    return part


def haircuts(person: kit.Building, styles: tuple) -> None:
    """Each haircut stays below the rim of a hat. `hair_top` closes the head without one."""
    draw = person.random
    paint = "own_hair"
    person.bone = "neck"

    def lock(points: list, fat: float, most: float = 0.105) -> None:
        line = [HEAD + Vector((x, y, min(z, most - 0.03 * i))) for i, (x, y, z) in enumerate(points)]
        radii = [fat * k for k in (0.55, 1.0, 0.95, 0.30)]
        person.add(kit.tube(line, radii, 6), paint, tone=draw.uniform(0.3, 0.9))

    def round_head(low: float, high: float) -> None:
        cap = kit.blob(1.0, 1.0, 0.03, 2, 3.0)
        for vert in cap.verts:
            vert.co = Vector((vert.co.x * 0.207, vert.co.y * 0.196, vert.co.z * 0.186))
            vert.co.z = min(max(vert.co.z, low), high)
        person.add(cap, paint, Matrix.Translation(HEAD + Vector((0, 0.030, 0.036))), tone=0.45)

    def fringe(count: int = 7, sweep: float = 1.0) -> None:
        for i in range(count):
            x = -0.135 + i * 0.27 / (count - 1)
            line = [(0.055 + x * 0.25, -0.07, 0.205), (x * 0.8 + 0.01, -0.150, 0.165)]
            line.append((x * 1.08 - 0.012 * sweep, -0.178, 0.112))
            line.append((x * 1.18 - 0.036 * sweep, -0.176, 0.062 + 0.018 * (i % 2)))
            lock(line, 0.034)

    def over_ears(drop: float) -> None:
        for side in (-1, 1):
            for i in range(3):
                y = -0.09 + i * 0.062
                line = [(side * 0.13, y * 0.7, 0.17), (side * 0.192, y, 0.10), (side * 0.212, y + 0.01, 0.03)]
                line.append((side * 0.205, y + 0.018, -0.02 - drop))
                lock(line, 0.036)

    def behind(end: float, out: float = 0.0, count: int = 6) -> None:
        for i in range(count):
            x = -0.135 + i * 0.27 / (count - 1)
            line = [(x * 0.6, 0.13, 0.17), (x, 0.205, 0.07), (x * 1.05, 0.21 + out, (end + 0.07) / 2)]
            line.append((x * 0.95, 0.178 + out, end))
            lock(line, 0.042)

    if "hair_short" in styles:
        person.part("hair_short")
        round_head(-0.2, 0.075)
        fringe()
        over_ears(0.0)
        behind(-0.075)
    if "hair_long" in styles:
        person.part("hair_long")
        round_head(-0.2, 0.075)
        fringe(6, -1.0)
        over_ears(0.15)
        behind(-0.27, 0.02, 7)
        # Full, so no light falls through between the locks.
        fall = kit.blob(1.0, 1.0, 0.0, 2)
        for vert in fall.verts:
            vert.co = Vector((vert.co.x * 0.185, vert.co.y * 0.085 + 0.130, vert.co.z * 0.215 - 0.045))
        person.add(fall, paint, Matrix.Translation(HEAD), tone=0.35)
    if "hair_bun" in styles:
        person.part("hair_bun")
        round_head(-0.2, 0.075)
        fringe()
        over_ears(0.05)
        behind(-0.10)
        person.add(kit.blob(0.088, 0.92, 0.12, 2, 1.0), paint, Matrix.Translation(HEAD + Vector((0.0, 0.225, -0.045))))
        ring = [Vector((0.066 * math.cos(a), 0.172, -0.045 + 0.066 * math.sin(a))) for a in [i / 2 for i in range(13)]]
        person.add(kit.tube([HEAD + at for at in ring], [0.014] * 13, 5), "own_accent")
    if "hair_braids" in styles:
        person.part("hair_braids")
        round_head(-0.2, 0.075)
        fringe(6, 0.0)
        over_ears(0.0)
        behind(-0.08)
        for side in (-1, 1):
            for i in range(4):
                bead = HEAD + Vector((side * (0.205 + 0.022 * i), 0.055 - 0.012 * i, -0.055 - 0.052 * i))
                person.add(kit.blob(0.043 - 0.004 * i, 0.9, 0.05, 1, i), paint, Matrix.Translation(bead), lods=(0,))
            # From farther away it's one piece, so that it never comes apart.
            line = [
                HEAD + Vector((side * (0.200 + 0.030 * i), 0.055 - 0.015 * i, -0.040 - 0.080 * i)) for i in range(4)
            ]
            person.add(kit.tube(line, [0.036, 0.040, 0.034, 0.022], 5), paint, lods=(1,))
            tie = HEAD + Vector((side * 0.285, 0.012, -0.246))
            person.add(kit.blob(0.026, 0.7, 0.0, 1), "own_accent", Matrix.Translation(tie), lods=(0,))
            person.add(kit.blob(0.030, 1.3, 0.1, 1), paint, Matrix.Translation(tie - Vector((0, 0, 0.032))), lods=(0,))
    if "hair_ring" in styles:
        # Bald on top, with a crown of hair round the back.
        person.part("hair_ring")
        band = kit.blob(1.0, 1.0, 0.0, 2)
        for vert in band.verts:
            vert.co = Vector((vert.co.x * 0.216, max(vert.co.y * 0.206 + 0.012, -0.055), vert.co.z * 0.098 - 0.022))
        person.add(band, paint, Matrix.Translation(HEAD), tone=0.5)
        for i in range(11):
            angle = -0.30 + (math.pi + 0.60) * i / 10
            way = Vector((math.cos(angle), math.sin(angle), 0))
            line = [(way.x * 0.186, way.y * 0.165, 0.055), (way.x * 0.212, way.y * 0.196, 0.015)]
            line += [(way.x * 0.216, way.y * 0.200, -0.035), (way.x * 0.196, way.y * 0.185, -0.105)]
            lock(line, 0.036)
    if "hair_fringe" in styles:
        # All that shows under a hood or a headscarf.
        person.part("hair_fringe")
        for i in range(6):
            x = -0.105 + i * 0.042
            line = [(x * 0.8, -0.145, 0.125), (x, -0.172, 0.098), (x * 1.12, -0.180, 0.070)]
            line.append((x * 1.25 - 0.008, -0.172, 0.040 + 0.014 * (i % 2)))
            lock(line, 0.028, 0.14)
    if "hair_top" in styles:
        person.part("hair_top")
        round_head(0.03, 0.2)
        for i in range(12):
            angle = math.tau * i / 12
            way = Vector((math.cos(angle), math.sin(angle), 0))
            start_ = Vector((0.035, 0.05, 0.226))
            line = [start_, start_ + way * 0.09 + Vector((0, 0, -0.012))]
            line += [
                Vector((way.x * 0.182, way.y * 0.172 + 0.022, 0.150)),
                Vector((way.x * 0.21, way.y * 0.197 + 0.014, 0.085)),
            ]
            radii = [0.022, 0.045, 0.045, 0.022]
            person.add(kit.tube([HEAD + at for at in line], radii, 6), paint, tone=draw.uniform(0.3, 0.9))
    if "beard" in styles:
        person.part("beard")
        chin = kit.blob(1.0, 1.0, 0.0, 2)
        for vert in chin.verts:
            x, y, z = vert.co
            top = -0.070 + 0.075 * abs(x) ** 3
            vert.co = Vector((x * 0.150, y * 0.075 - 0.112, min(z * 0.098 - 0.128, top)))
        person.add(chin, paint, Matrix.Translation(HEAD), tone=0.45)
        for i in range(5):
            x = -0.084 + i * 0.042
            deep = 1.0 - (abs(x) / 0.115) ** 2
            line = [HEAD + Vector((x * 1.35, -0.150 - 0.02 * deep, -0.095)), HEAD + Vector((x * 1.1, -0.168, -0.15))]
            line.append(HEAD + Vector((x * 0.72, -0.150, -0.195 - 0.050 * deep)))
            person.add(kit.tube(line, [0.028, 0.036, 0.010], 7), paint, tone=draw.uniform(0.4, 0.75))
        for side in (-1, 1):
            line = [HEAD + Vector((side * 0.008, -0.186, -0.062)), HEAD + Vector((side * 0.05, -0.178, -0.075))]
            line.append(HEAD + Vector((side * 0.085, -0.160, -0.092)))
            person.add(kit.tube(line, [0.018, 0.019, 0.006], 6), paint, tone=0.8)


def mantle_radius(wide: float, angle: float, z: float) -> float:
    behind = max(math.sin(angle), 0.0)
    # Wider where the shoulders are, so they stay inside when an arm goes up.
    side = math.cos(angle) ** 2 * kit.smoothstep(0.705, 0.645, z) * (1.0 - 0.6 * kit.smoothstep(0.58, 0.48, z))
    wide_here = (wide - 0.030 * behind) * kit.smoothstep(0.70, 0.50, z) + 0.088 * side
    # And over whatever hangs down in front.
    wide_here += 0.026 * max(-math.sin(angle), 0.0) * kit.smoothstep(0.700, 0.640, z)
    return 0.110 + wide_here + 0.05 * kit.smoothstep(0.48, 0.24, z)


# How far down each row of a mantle's points is, close by.
ROWS = (0.0, 0.16, 0.36, 0.56, 0.78, 1.0)


def mantle(person: kit.Building, paint: str, wide: float, hem, tufts=None, sides: int = 32, rows: tuple = ROWS) -> None:
    """Something round the shoulders that opens downward. `hem` says how far down it goes at
    each angle, and `tufts` how much its surface goes in and out. Inside it's folded back up."""

    def radius(angle: float, z: float) -> float:
        return mantle_radius(wide, angle, z)

    for lods, count, shares in (
        ((0,), sides, rows),
        ((1,), 14, (0.0, 0.35, 0.70, 1.0)),
    ):
        part = bmesh.new()
        tone = part.verts.layers.float.new("tone")
        rings = []
        for i, share in enumerate((*shares, -1.0, -2.0)):
            ring = []
            for k in range(count):
                angle = math.tau * k / count
                low = hem(angle)
                z = 0.705 - (0.705 - low) * max(share, 0.0)
                r = radius(angle, z)
                if share < 0.0:
                    z = low + (0.010 if share == -1.0 else 0.09)
                    r = radius(angle, z) - (0.022 if share == -1.0 else 0.05)
                bump = tufts(k, i) if tufts and lods == (0,) and 0.0 < share else 0.0
                r += 0.016 * bump
                vert = part.verts.new((r * math.cos(angle), r * math.sin(angle) * FLAT, z - 0.008 * bump))
                vert[tone] = 0.55 + 0.35 * bump
                ring.append(vert)
            rings.append(ring)
        for a, b in zip(rings, rings[1:], strict=False):
            for k in range(count):
                j = (k + 1) % count
                part.faces.new((a[k], a[j], b[j], b[k]))
        part.faces.new(reversed(rings[0]))
        part.faces.new(rings[-1])
        person.add(part, paint, lods=lods)


def hanging(at: Vector) -> dict:
    """Bends at the waist, and stays behind the legs."""
    spine = kit.smoothstep(0.34, 0.52, at.z)
    return {"hips": 1.0 - spine, "spine": spine}


def wool(k: int, i: int) -> float:
    """Tufts, one next to the other: from 0 to 1."""
    return 0.5 + 0.5 * math.sin(k * 2.35 + i * 1.9) * math.cos(k * 0.9 - i * 2.6)


def weather_clothes(person: kit.Building) -> None:
    """What people put on for rain and winter, over anything a trade wears."""
    person.part("cape")
    # Goes with the hood. Short in front and at the sides, so arms are free, and long behind.
    person.bone = hanging

    def cape_hem(angle: float) -> float:
        behind = max(math.sin(angle), 0.0)
        return 0.485 - 0.205 * kit.smoothstep(0.10, 0.62, behind) + 0.006 * math.sin(angle * 9)

    mantle(person, "own_accent", 0.140, cape_hem)
    person.bone = "spine"
    person.add(kit.blob(0.027, 1.0, 0.0, 1), "lamplight", Matrix.Translation((0.0, -0.150, 0.632)))

    person.part("sleeves")
    for name in SIDES.values():
        elbow, hand = (Vector(BONES[f"{joint}_{name}"][0]) for joint in ("fore", "wrist"))
        person.bone = f"fore_{name}"
        person.add(kit.blob(0.052, 1.0, 0.0, 1), "own_top", Matrix.Translation(elbow), tone=0.55)
        end = elbow.lerp(hand, 0.80)
        person.add(kit.tube([elbow, elbow.lerp(end, 0.5), end], [0.050, 0.047, 0.048], 8), "own_top", tone=0.55)

    person.part("mittens")
    for side, name in SIDES.items():
        elbow, hand = (Vector(BONES[f"{joint}_{name}"][0]) for joint in ("fore", "wrist"))
        way = (hand - elbow).normalized()
        person.bone = f"wrist_{name}"
        person.add(kit.blob(0.061, 1.05, 0.0, 2), "own_accent", Matrix.Translation(hand + way * 0.006))
        thumb = hand + Vector((-side * 0.030, -0.048, 0.006))
        person.add(kit.blob(0.026, 1.2, 0.0, 1), "own_accent", Matrix.Translation(thumb))
        cuff = [hand - way * d for d in (0.066, 0.047, 0.028)]
        person.add(kit.tube(cuff, [0.050, 0.060, 0.048], 8), "own_accent-light")

    person.part("scarf")
    # Knitted and thick, up to the chin, with one end in front and one behind.
    person.bone = "spine"
    person.add(hoop(0.118, 0.655, 0.046, 0.86, 0.07, 16, 6), "own_accent")
    person.add(hoop(0.112, 0.700, 0.038, 0.80, -0.08, 16, 5), "own_accent-light")
    for x, y in ((0.062, -1), (-0.050, 1)):
        # It lies on the sheepskin.
        ways = ((1.0, 0.125, 0.660), (1.1, 0.196, 0.602), (1.2, 0.236, 0.552), (1.25, 0.256, 0.500))
        line = [Vector((x * wide, y * far, z)) for wide, far, z in ways]
        person.add(flat_band(line, 0.042, 0.020), "own_accent")
        end = line[-1]
        person.block("own_accent-light", (0.088, 0.040, 0.026), tuple(end + Vector((0, 0, 0.018))), bevel=0.0)
        for k in (-1, 0, 1):
            tassel = end + Vector((k * 0.026, 0, 0.004))
            person.add(kit.tube([tassel, tassel + Vector((0, 0, -0.034))], [0.011, 0.007], 3), "own_accent", lods=(0,))

    person.part("fur")
    # A sheepskin round the shoulders, and wool in the boots.
    person.bone = "spine"
    mantle(person, "path", 0.156, lambda angle: 0.492 + 0.010 * math.sin(angle * 6), wool, 24)
    for side, name in SIDES.items():
        person.bone = f"leg_{name}"
        ring = kit.turned([(0.068, 0.148), (0.096, 0.176), (0.070, 0.206)], 10)
        for i, vert in enumerate(ring.verts):
            out = 1.0 + 0.09 * wool(i, 1)
            vert.co = Vector((vert.co.x * out, vert.co.y * out, vert.co.z))
        person.add(ring, "path", put(side * 0.082, 0, 0))


# Where the patches are on the cloak, in the order they're sewn on: the angle round the body, how
# high, how big, and how crooked. Two behind, one on each side in front.
PATCHES = ((70, 0.375, 0.076, 9), (128, 0.500, 0.068, -13), (-50, 0.548, 0.052, 7), (104, 0.275, 0.066, -6))
CLOAK_WIDE = 0.158


def cloak(person: kit.Building) -> None:
    """Handed down from parent to child: heavy brown wool with a sheepskin collar, longer behind
    than a cape and open in front. Whoever gets it sews on a patch in their family's colour."""
    person.part("cloak")
    person.bone = hanging

    def hem(angle: float) -> float:
        behind = max(math.sin(angle), 0.0)
        front = kit.smoothstep(0.88, 1.0, -math.sin(angle))
        return 0.470 - 0.265 * kit.smoothstep(0.05, 0.60, behind) + 0.135 * front + 0.007 * math.sin(angle * 7)

    mantle(person, "timber", CLOAK_WIDE, hem, None, 20, (0.0, 0.20, 0.45, 0.72, 1.0))
    person.bone = "spine"
    collar = hoop(0.128, 0.672, 0.044, 0.80, 0.10, 9, 4)
    person.add(collar, "path", put(0, 0.008, 0), lods=(0,))
    person.add(kit.blob(0.033, 1.0, 0.0, 0), "lamplight", Matrix.Translation((0.0, -0.186, 0.622)))

    def on_it(angle: float, z: float, out: float) -> Vector:
        r = mantle_radius(CLOAK_WIDE, angle, z) + out
        return Vector((r * math.cos(angle), r * math.sin(angle) * FLAT, z))

    for i, (middle, high, size, crooked) in enumerate(PATCHES):
        person.part(f"patch_{i + 1}")
        person.bone = hanging
        around = math.radians(middle)
        turn = math.radians(crooked)
        far = mantle_radius(CLOAK_WIDE, around, high)

        def at(x: float, y: float, out: float, around=around, turn=turn, far=far, high=high) -> Vector:
            along = x * math.cos(turn) - y * math.sin(turn)
            up = x * math.sin(turn) + y * math.cos(turn)
            return on_it(around + along / far, high + up, out)

        # Far away they're too small to see.
        piece = bmesh.new()
        rows = []
        for a in (-1, 0, 1):
            # The edges are turned in, and lie a little lower than the middle.
            rows.append([piece.verts.new(at(a * size, b * size, 0.006 if a or b else 0.014)) for b in (-1, 0, 1)])
        for a, b in zip(rows, rows[1:], strict=False):
            for k in range(2):
                piece.faces.new((a[k], b[k], b[k + 1], a[k + 1]))
        person.add(piece, "own_accent", tone=0.6, closed=False, lods=(0, 1))
        # Big stitches over the edge, flat.
        sewn = bmesh.new()
        for side in range(4):
            for k in (-0.62, 0.0, 0.62):
                rows = []
                for much, out in ((0.72, 0.017), (1.15, 0.007)):
                    pair = []
                    for off in (-0.075, 0.075):
                        x, y = ((k + off, much), (much, k - off), (k - off, -much), (-much, k + off))[side]
                        pair.append(sewn.verts.new(at(x * size, y * size, out)))
                    rows.append(pair)
                for a, b in zip(rows, rows[1:], strict=False):
                    sewn.faces.new((a[0], a[1], b[1], b[0]))
        person.add(sewn, "path-light", closed=False, lods=(0,))


def flat_band(points: list, wide: float, thick: float) -> bmesh.types.BMesh:
    """A strip of cloth that hangs along these points, facing front and back."""
    band = kit.tube(points, [1.0] * len(points), 6)
    for vert in band.verts:
        near = min(points, key=lambda at: (at - vert.co).length)
        off = vert.co - near
        vert.co = near + Vector((off.x * wide, off.y * thick, off.z * thick))
    return band


def straw_hat(person: kit.Building) -> None:
    person.bone = "neck"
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
    person.add(kit.turned([(0.218, 0.012), (0.228, 0.018), (0.221, 0.046), (0.210, 0.048)], 28), "own_accent", lean)


def hats(person: kit.Building, kinds: tuple) -> None:
    person.bone = "neck"
    if "straw_hat" in kinds:
        person.part("straw_hat")
        straw_hat(person)
    if "cap" in kinds:
        person.part("cap")
        lean = Matrix.Translation(HEAD + Vector((0, 0.03, 0.095)))
        top = kit.blob(1.0, 1.0, 0.05, 2, 8.0)
        for vert in top.verts:
            vert.co = Vector((vert.co.x * 0.232, vert.co.y * 0.226, max(vert.co.z, -0.1) * 0.165 + 0.02))
            vert.co.x += max(vert.co.z, 0.0) * 0.28
        person.add(top, "own_accent", lean)
        person.add(hoop(0.224, 0.0, 0.028, 1.0, 0.05), "own_accent-light", lean)
    if "flat_cap" in kinds:
        person.part("flat_cap")
        lean = Matrix.Translation(HEAD + Vector((0, 0.01, 0.105))) @ Matrix.Rotation(0.10, 4, "X")
        crown = kit.blob(1.0, 1.0, 0.0, 2)
        for vert in crown.verts:
            vert.co = Vector((vert.co.x * 0.238, vert.co.y * 0.240, max(vert.co.z, -0.15) * 0.098 + 0.02))
        person.add(crown, "timber-light", lean)
        peak = kit.turned([(0.155, -0.008), (0.165, 0.0), (0.150, 0.012)], 14)
        person.add(peak, "timber", lean @ Matrix.Translation((0, -0.145, -0.002)) @ Matrix.Rotation(0.12, 4, "X"))
        person.add(hoop(0.219, 0.0, 0.018, 1.0), "own_accent", lean)
    if "hood" in kinds:
        person.part("hood")
        shell = kit.blob(1.0, 1.0, 0.0, 3)
        for vert in shell.verts:
            vert.co = Vector((vert.co.x * 0.246, vert.co.y * 0.232 + 0.035, vert.co.z * 0.232 + 0.012))
            vert.co.y = max(vert.co.y, -0.098 - 0.25 * max(vert.co.z - 0.13, 0.0))
            # A point that falls back.
            tip = max(vert.co.z - 0.15, 0.0) / 0.1
            vert.co += Vector((0, 0.085 * tip, 0.035 * tip))
        person.add(shell, "own_accent", Matrix.Translation(HEAD))
        rim = [
            HEAD + Vector((0.206 * math.cos(a), -0.100, 0.012 + 0.196 * math.sin(a)))
            for a in [i * math.tau / 22 for i in range(23)]
        ]
        person.add(kit.tube(rim, [0.021] * 23, 6), "own_accent-light")
        person.add(kit.turned([(0.205, 0.585), (0.215, 0.595), (0.150, 0.665), (0.12, 0.70)], 20), "own_accent")
    if "fur_hat" in kinds:
        # For winter: a woolly brim with flaps over the ears, and the family's colour on top.
        person.part("fur_hat")
        lean = Matrix.Translation(HEAD + Vector((0, 0.03, 0.095)))
        top = kit.blob(1.0, 1.0, 0.0, 2)
        for vert in top.verts:
            vert.co = Vector((vert.co.x * 0.221, vert.co.y * 0.219, max(vert.co.z, -0.1) * 0.152 + 0.03))
        person.add(top, "own_accent", lean)
        person.add(woolly(hoop(0.224, 0.012, 0.042, 1.15, 0.0, 22, 6), 0.006), "path", lean)
        for side in (-1, 1):
            flap = kit.blob(1.0, 1.0, 0.0, 2)
            for vert in flap.verts:
                vert.co = Vector((vert.co.x * 0.036, vert.co.y * 0.078, vert.co.z * 0.105))
            at = HEAD + Vector((side * 0.222, 0.018, 0.010))
            person.add(woolly(flap, 0.004), "path", Matrix.Translation(at) @ Matrix.Rotation(side * 0.10, 4, "Y"))
    if "headscarf" in kinds:
        person.part("headscarf")
        shell = kit.blob(1.0, 1.0, 0.0, 3)
        for vert in shell.verts:
            vert.co = Vector((vert.co.x * 0.243, vert.co.y * 0.222 + 0.026, vert.co.z * 0.226 + 0.008))
            # Open at the front: the edge runs back over the forehead and down past the cheeks.
            vert.co.y = max(vert.co.y, -0.070 - 0.42 * max(vert.co.z - 0.045, 0.0))
        person.add(shell, "own_accent", Matrix.Translation(HEAD))
        rim = []
        for i in range(21):
            angle = -0.24 * math.pi + 1.48 * math.pi * i / 20
            x, z = 0.218 * math.cos(angle), 0.008 + 0.196 * math.sin(angle)
            rim.append(HEAD + Vector((x, -0.074 - 0.42 * max(z - 0.045, 0.0), z)))
        person.add(kit.tube(rim, [0.020] * 21, 6), "own_accent-light")
        for side in (-1, 1):
            tail = [Vector((side * 0.155, -0.070, -0.130)), Vector((side * 0.075, -0.135, -0.185))]
            tail += [Vector((0, -0.160, -0.205)), Vector((-side * 0.045, -0.178, -0.265))]
            person.add(kit.tube([HEAD + at for at in tail], [0.026, 0.026, 0.022, 0.030], 6), "own_accent-light")
    if "brim_hat" in kinds:
        # A fisher's hat that hangs down at the back.
        person.part("brim_hat")
        lean = Matrix.Translation(HEAD + Vector((0, 0.03, 0.105))) @ Matrix.Rotation(-0.12, 4, "X")
        shape = [
            (0.20, -0.012),
            (0.300, -0.030),
            (0.308, -0.018),
            (0.222, 0.012),
            (0.205, 0.09),
            (0.13, 0.142),
            (0.04, 0.15),
        ]
        felt = kit.turned(shape, 28)
        for vert in felt.verts:
            far = max(math.hypot(vert.co.x, vert.co.y) - 0.21, 0.0)
            vert.co.z -= far * (0.75 if vert.co.y > 0 else 0.15) * (0.6 + abs(vert.co.y) * 2)
        person.add(felt, "green-dark", lean)
        person.add(kit.turned([(0.216, 0.010), (0.227, 0.018), (0.220, 0.045), (0.208, 0.048)], 24), "own_accent", lean)
        feather = [Vector((0.215, -0.02, 0.03)), Vector((0.25, 0.03, 0.11)), Vector((0.245, 0.10, 0.17))]
        person.add(kit.tube(feather, [0.008, 0.024, 0.004], 5), "snow", lean)
    if "scholar_cap" in kinds:
        # Soft and dark, and it falls to one side.
        person.part("scholar_cap")
        lean = Matrix.Translation(HEAD + Vector((0, 0.03, 0.100)))
        person.add(hoop(0.219, 0.0, 0.026, 1.1), "own_accent", lean)
        top = kit.blob(1.0, 1.0, 0.04, 2, 4.0)
        for vert in top.verts:
            vert.co = Vector((vert.co.x * 0.262, vert.co.y * 0.258, max(vert.co.z, -0.12) * 0.112 + 0.040))
            vert.co.z -= 0.34 * max(vert.co.x - 0.05, 0.0)
            vert.co.x += 0.025
        person.add(top, "own_top-dark", lean)
    if "linen_cap" in kinds:
        # White linen, gathered by a band, with the hair tucked in at the back.
        person.part("linen_cap")
        lean = Matrix.Translation(HEAD + Vector((0, 0.035, 0.080)))
        top = kit.blob(1.0, 1.0, 0.0, 3)
        for vert in top.verts:
            angle = math.atan2(vert.co.y, vert.co.x)
            soft = 1.0 + 0.030 * math.sin(angle * 11) * (1.0 - abs(vert.co.z))
            back = max(vert.co.y, 0.0)
            vert.co = Vector(
                (vert.co.x * 0.238 * soft, vert.co.y * 0.232 * soft, max(vert.co.z, -0.30 - 0.5 * back) * 0.165)
            )
            vert.co.z += 0.012
        person.add(top, "snow", lean, tone=0.45)
        rim = [(0.214, -0.030), (0.238, -0.028), (0.240, 0.004), (0.216, 0.010)]
        person.add(kit.turned(rim, 24), "wall_lit", lean @ Matrix.Rotation(-0.10, 4, "X"))
        person.add(hoop(0.226, 0.018, 0.011, 1.0), "own_accent", lean @ Matrix.Rotation(-0.10, 4, "X"))


def woolly(part: bmesh.types.BMesh, much: float) -> bmesh.types.BMesh:
    """The same thing with tufts."""
    part.normal_update()
    ways = [vert.normal.copy() for vert in part.verts]
    for vert, way in zip(part.verts, ways, strict=True):
        around = math.atan2(vert.co.y, vert.co.x)
        vert.co += way * much * math.sin(around * 9.0 + vert.co.z * 50.0)
    return part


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


def handle(person: kit.Building, at: Vector, low: float, high: float, paint="timber-light", thick=0.017) -> None:
    line = [at + Vector((0.004 * math.sin(i * 1.7), 0, low + (high - low) * i / 5)) for i in range(6)]
    person.add(kit.tube(line, [thick] * 6, 7), paint)


def tools(person: kit.Building, kinds: tuple) -> None:
    """In the right hand, upright, the way the hand holds them. Baskets hang on the left."""
    right, left = HAND[-1], HAND[1]
    person.bone = "wrist_right"
    if "axe" in kinds:
        person.part("axe")
        handle(person, right, -0.10, 0.42)
        blade = kit.extruded([(-0.035, -0.04), (0.035, -0.04), (0.035, 0.04), (-0.035, 0.04)], 0.045, 0.008)
        top = right + Vector((0, 0, 0.36))
        person.add(blade, "stone-deep", Matrix.Translation(top))
        edge = kit.extruded(
            [(-0.02, -0.035), (0.13, -0.085), (0.155, 0.0), (0.13, 0.075), (-0.02, 0.035)], 0.026, 0.006
        )
        person.add(edge, "stone-light", Matrix.Translation(top) @ Matrix.Rotation(-math.pi / 2, 4, "Z"))
    if "pick" in kinds:
        person.part("pick")
        handle(person, right, -0.10, 0.40)
        top = right + Vector((0, 0, 0.37))
        arc = [
            top + Vector((0, 0.19 * math.sin(a), 0.035 * math.cos(a) - 0.03 * abs(a)))
            for a in (-1.35, -0.7, 0, 0.7, 1.35)
        ]
        person.add(kit.tube(arc, [0.006, 0.026, 0.032, 0.026, 0.006], 6), "stone-dark")
    if "hoe" in kinds:
        person.part("hoe")
        handle(person, right, -0.38, 0.62)
        top = right + Vector((0, 0, 0.60))
        person.beam(
            "stone-dark", tuple(top + Vector((0, 0.03, 0))), tuple(top + Vector((0, -0.11, 0.01))), 0.024, 0.006
        )
        person.block("stone-dark", (0.14, 0.02, 0.10), tuple(top + Vector((0, -0.115, -0.085))), (8, 0, 0), 0.007)
    if "hammer" in kinds:
        person.part("hammer")
        handle(person, right, -0.08, 0.24)
        top = right + Vector((0, 0.0, 0.235))
        person.box("stone-dark", (0.075, 0.17, 0.075), Matrix.Translation(top + Vector((0, 0, -0.03))), 0.012)
    if "mallet" in kinds:
        person.part("mallet")
        handle(person, right, -0.08, 0.22)
        top = right + Vector((0, 0, 0.21))
        person.add(
            kit.turned([(0.062, -0.10), (0.068, 0.0), (0.062, 0.10)], 10),
            "timber-light",
            Matrix.Translation(top) @ Matrix.Rotation(math.pi / 2, 4, "X"),
        )
    if "rod" in kinds:
        person.part("rod")
        line = [Vector((0, 0.05, -0.11)), Vector((0, 0, 0)), Vector((0, -0.24, 0.50)), Vector((0, -0.62, 0.96))]
        person.add(kit.tube([right + at for at in line], [0.018, 0.016, 0.011, 0.005], 6), "path-dark")
        # The line that isn't out is wound round the rod, above the hand.
        wound = [right + Vector((0, -0.24, 0.50)) * share for share in (0.20, 0.23, 0.30, 0.33)]
        person.add(kit.tube(wound, [0.015, 0.024, 0.024, 0.014], 6), "snow")
    if "rod_line" in kinds:  # only while they fish: `parts` in people.gd
        person.part("rod_line")
        string = [right + Vector((0, -0.62, 0.96)), right + Vector((0, -0.70, 0.52)), right + Vector((0, -0.70, 0.20))]
        person.add(kit.tube(string, [0.004] * 3, 3), "snow")
        person.add(kit.blob(0.026, 1.2, 0.0, 1), "clothes_warm", Matrix.Translation(right + Vector((0, -0.70, 0.18))))
    if "herbs" in kinds:
        person.part("herbs")
        for i in range(9):
            way = Vector((0.07 * math.cos(i * 2.4), 0.07 * math.sin(i * 2.4) - 0.02, 0.16 + 0.012 * (i % 4)))
            line = [right + Vector((0, 0, -0.07)), right + way * 0.5, right + way]
            person.add(kit.tube(line, [0.006, 0.010, 0.022], 5), ("green", "near_hills", "green-light")[i % 3])
            if i % 3 == 0:
                person.add(kit.blob(0.022, 1.0, 0.0, 1), "lamplight", Matrix.Translation(right + way * 1.1))
    if "stick" in kinds:
        person.part("stick")
        line = [
            Vector((0, -0.02, -0.385)),
            Vector((0.006, -0.01, -0.1)),
            Vector((0, 0, 0.01)),
            Vector((0, 0.02, 0.055)),
        ]
        # It ends at the hand: any longer, and it would go into a cape.
        line += [Vector((0, 0.07, 0.070)), Vector((0, 0.10, 0.03))]
        person.add(kit.tube([right + at for at in line], [0.017, 0.018, 0.019, 0.021, 0.021, 0.015], 7), "timber")
    if "toy" in kinds:
        # A horse's head on a stick.
        person.part("toy")
        handle(person, right, -0.33, 0.22, "timber-light", 0.018)
        top = right + Vector((0, 0, 0.26))
        neck = [top + Vector((0, 0.02, -0.08)), top + Vector((0, 0, 0.04)), top + Vector((0, -0.02, 0.10))]
        person.add(kit.tube(neck, [0.045, 0.050, 0.040], 8), "path-dark")
        nose = [top + Vector((0, 0.0, 0.10)), top + Vector((0, -0.09, 0.075)), top + Vector((0, -0.15, 0.04))]
        person.add(kit.tube(nose, [0.050, 0.044, 0.036], 8), "path-dark")
        for i in range(5):
            tuft = top + Vector((0, 0.05 - 0.004 * i, -0.05 + 0.045 * i))
            person.add(kit.blob(0.026, 1.0, 0.1, 1, i), "clothes_warm", Matrix.Translation(tuft))
        for side in (-1, 1):
            person.add(
                kit.blob(0.009, 1.0, 0.0, 1), "eyes", Matrix.Translation(top + Vector((side * 0.043, -0.04, 0.105)))
            )
            person.add(
                kit.turned([(0.016, 0.0), (0.004, 0.05)], 5),
                "path-dark",
                Matrix.Translation(top + Vector((side * 0.025, 0.02, 0.135))),
            )
    if "sickle" in kinds:
        # It hooks to the left, so it lies flat when the hand reaches ahead.
        person.part("sickle")
        handle(person, right, -0.07, 0.09)
        hook = ((0.0, 0.08), (-0.022, 0.15), (0.005, 0.215), (0.07, 0.25), (0.135, 0.235), (0.175, 0.185))
        blade = kit.tube([Vector((x, 0, z)) for x, z in hook], [0.013, 0.024, 0.028, 0.026, 0.019, 0.003], 6)
        for vert in blade.verts:
            vert.co.y *= 0.4
        person.add(blade, "stone-light", Matrix.Translation(right))
    if "bread" in kinds:
        person.part("bread")
        loaf = kit.blob(0.052, 0.8, 0.05, 2, 3)
        for vert in loaf.verts:
            vert.co.x *= 1.35
        person.add(loaf, "hair_1-dark", Matrix.Translation(right + Vector((0.02, -0.03, 0.035))))
        for x in (-0.03, 0.0, 0.03):
            cut = [right + Vector((0.02 + x + 0.008 * k, -0.03 + 0.017 * k, 0.070)) for k in (-1, 1)]
            person.add(kit.tube(cut, [0.007, 0.007], 5), "wall_shaded", lods=(0,))
    if "seed_bag" in kinds:
        # Open, on a strap, at the left hip.
        person.part("seed_bag")
        bag = Vector((0.185, -0.115, 0.0))
        person.bone = "hips"
        sack = [(0.030, 0.205), (0.068, 0.215), (0.082, 0.265), (0.070, 0.325), (0.080, 0.35), (0.066, 0.345)]
        person.add(kit.turned(sack, 10), "path", Matrix.Translation(bag))
        person.add(kit.blob(0.064, 0.45, 0.10, 1, 2), "hair_1", Matrix.Translation(bag + Vector((0, 0, 0.335))))
        person.bone = "spine"
        for y in (-1, 1):
            strap = [
                Vector((0.175, y * 0.10, 0.40)),
                Vector((0.06, y * 0.186, 0.53)),
                Vector((-0.09, y * 0.125, 0.655)),
            ]
            person.add(kit.tube(strap, [0.012] * 3, 5), "timber-light")
    if "shovel" in kinds:
        # Wooden, wide and flat: for snow.
        person.part("shovel")
        person.bone = "wrist_right"
        handle(person, right, -0.16, 0.50)
        person.beam(
            "timber-light", tuple(right + Vector((-0.05, 0, -0.16))), tuple(right + Vector((0.05, 0, -0.16))), 0.03
        )
        top = right + Vector((0, 0, 0.60))
        person.block("path-dark", (0.25, 0.022, 0.24), tuple(top + Vector((0, 0, -0.13))), (6, 0, 0), 0.008)
        person.block("stone-dark", (0.255, 0.028, 0.03), tuple(top + Vector((0, 0.012, 0.10))), (6, 0, 0), 0.0)
    if "oars" in kinds:
        # One in each hand, reaching out over the side of a boat.
        person.part("oars")
        for side, name in SIDES.items():
            person.bone = f"wrist_{name}"
            hand = HAND[side]
            line = [hand + Vector((side * x, 0, 0)) for x in (-0.07, 0.10, 0.98)]
            person.add(kit.tube(line, [0.018, 0.020, 0.022], 7), "path")
            person.block(
                "wall_lit", (0.36, 0.022, 0.12), tuple(hand + Vector((side * 1.12, 0, -0.06))), (0, 0, 0), 0.008
            )
    if "bucket" in kinds:
        # Full, held by its rope in front of them with both hands.
        person.part("bucket")
        person.bone = "spine"
        at = Matrix.Translation((0, -0.285, 0.165)) @ Matrix.Scale(0.80, 4)
        person.add(kit.turned([(0.115, 0.0), (0.155, 0.25), (0.135, 0.25), (0.125, 0.19)], 12), "timber-light", at)
        for z, r in ((0.05, 0.126), (0.18, 0.147)):
            hoop = [(r - 0.01, z - 0.018), (r + 0.007, z - 0.014), (r + 0.007, z + 0.014), (r - 0.01, z + 0.018)]
            person.add(kit.turned(hoop, 12), "stone-deep", at)
        person.add(kit.turned([(0.126, 0.19), (0.128, 0.215)], 12), "clothes_cool-light", at)
        loop = [
            Vector((0.145 * math.cos(a), 0, 0.23 + 0.20 * math.sin(a))) for a in (math.pi * i / 8 for i in range(9))
        ]
        person.add(kit.tube([at @ point for point in loop], [0.011] * 9, 5), "path-dark")
    if "rope" in kinds:
        # From their hands over the rim of the well and down. The rest of it lies by their feet.
        person.part("rope")
        person.bone = "hips"
        line = [
            (0.02, -0.10, 0.03),
            (0.02, -0.215, 0.42),
            (0, -0.275, 0.78),
            (0, -0.355, 0.86),
            (0, -0.56, 0.83),
            (0, -0.62, 0.30),
        ]
        person.add(kit.tube([Vector(at) for at in line], [0.012] * len(line), 5), "path-dark")
        for i in range(2):
            ring = [
                Vector(
                    (0.03 + (0.10 - 0.02 * i) * math.cos(a), -0.13 + (0.08 - 0.015 * i) * math.sin(a), 0.012 + 0.02 * i)
                )
                for a in (math.tau * k / 12 for k in range(13))
            ]
            person.add(kit.tube(ring, [0.012] * 13, 5), "path-dark")
    if "basket" in kinds:
        person.part("basket")
        person.bone = "wrist_left"
        basket(person, left + Vector((0.0, 0.0, -0.205)))


def carried(person: kit.Building, kinds: tuple) -> None:
    """Held before the chest with both arms, or on the shoulder."""
    person.bone = "spine"
    if "logs" in kinds:
        person.part("logs")
        for i, (y, z) in enumerate(((0, 0), (-0.078, 0.012), (-0.036, 0.074))):
            log = Matrix.Translation((-0.01, -0.215 + y, 0.505 + z)) @ Matrix.Rotation(math.pi / 2 + 0.06 * i, 4, "Y")
            person.add(kit.turned([(0.040, -0.19), (0.042, 0.0), (0.040, 0.19)], 9), "timber", log)
            person.add(kit.turned([(0.031, -0.196), (0.031, 0.196)], 9), "path", log)
    if "stone" in kinds:
        person.part("stone")
        person.block("stone", (0.27, 0.19, 0.17), (0, -0.265, 0.47), (4, 3, 5), 0.03)
    if "loaves" in kinds:
        person.part("loaves")
        person.block("timber-light", (0.40, 0.24, 0.028), (0, -0.285, 0.475), (0, 0, 0), 0.01)
        for i, (x, y) in enumerate(((-0.11, 0.045), (0.02, 0.05), (0.13, 0.03), (-0.05, -0.05), (0.085, -0.055))):
            loaf = kit.blob(0.055, 0.72, 0.06, 2, i)
            for vert in loaf.verts:
                vert.co.x *= 1.25
            person.add(loaf, ("path-dark", "clay-light", "hair_1-dark")[i % 3], put(x, -0.285 + y, 0.535, i * 40))
    if "book" in kinds:
        person.part("book")
        for side in (-1, 1):
            page = (
                Matrix.Translation((side * 0.075, -0.275, 0.50))
                @ Matrix.Rotation(0.55, 4, "X")
                @ Matrix.Rotation(-side * 0.16, 4, "Y")
            )
            person.box("clothes_warm-dark", (0.155, 0.215, 0.016), page, 0.005)
            person.box("wall_lit", (0.138, 0.195, 0.022), page @ Matrix.Translation((0, 0, 0.012)), 0.006)
            for i in range(4):
                line = page @ Matrix.Translation((0, 0.06 - 0.04 * i, 0.0345))
                person.box("hair_4", (0.10, 0.009, 0.002), line, 0.0, lods=(0,))
    if "plank" in kinds:
        person.part("plank")
        for i in range(2):
            at = Matrix.Translation((-0.185, -0.05, 0.672 + 0.042 * i)) @ Matrix.Rotation(0.03 + 0.03 * i, 4, "Z")
            person.box(
                ("path-dark", "timber-light")[i], (0.115, 1.35, 0.036), at @ Matrix.Rotation(-0.06, 4, "X"), 0.008
            )
    if "baby" in kinds:
        # Wrapped up, its head on their left arm.
        person.part("baby")
        lies = Matrix.Translation((0.02, -0.225, 0.505)) @ Matrix.Rotation(-0.42, 4, "Y")
        wrap = [(-0.17, 0.028), (-0.13, 0.058), (-0.03, 0.074), (0.06, 0.068), (0.10, 0.052)]
        person.add(kit.tube([lies @ Vector((x, 0, 0)) for x, _ in wrap], [r for _, r in wrap], 9), "wall_lit")
        for x, turn in ((-0.09, 0.5), (0.0, -0.4)):
            band = [
                Vector((x + 0.03 * math.sin(a + turn), 0.076 * math.cos(a), 0.076 * math.sin(a)))
                for a in (math.tau * k / 12 for k in range(13))
            ]
            person.add(kit.tube([lies @ at for at in band], [0.007] * 13, 4), "own_accent")
        head = lies @ Matrix.Translation((0.145, -0.004, 0.012))
        person.add(kit.blob(0.080, 1.0, 0.0, 2), "wall_lit", head @ Matrix.Translation((0.012, 0.022, -0.012)))
        person.add(kit.blob(0.070, 1.0, 0.0, 2), "own_skin", head @ Matrix.Translation((0, -0.018, 0.010)))
        # Asleep, with the face up and a little to the front.
        face = head @ Matrix.Translation((0, -0.018, 0.010)) @ Matrix.Rotation(0.95, 4, "X")
        for y in (-0.026, 0.026):
            shut = [(0.004 + 0.005 * k * k, y + 0.011 * k, 0.070 - 0.004 * k * y / 0.026) for k in (-1, 0, 1)]
            person.add(kit.tube([face @ Vector(at) for at in shut], [0.0045] * 3, 4), "eyes")
        person.add(
            kit.tube([head @ Vector((0.05, -0.02, 0.055)), head @ Vector((0.072, -0.03, 0.050))], [0.014, 0.003], 5),
            "own_hair",
        )
    if "bundle" in kinds:
        # Reeds on the back.
        person.part("bundle")
        for i in range(11):
            x, y = 0.075 * math.cos(i * 2.4) * (i / 11) ** 0.5, 0.055 * math.sin(i * 2.4) * (i / 11) ** 0.5
            line = [
                Vector((x - 0.10, 0.225 + y, 0.36)),
                Vector((x, 0.215 + y, 0.60)),
                Vector((x + 0.12, 0.235 + y, 0.90 + 0.02 * (i % 3))),
            ]
            person.add(kit.tube(line, [0.018, 0.022, 0.012], 5), ("near_hills", "path", "green-light")[i % 3])
        for t in (0.46, 0.68):
            at = Matrix.Translation((-0.055 + (t - 0.46) * 0.5, 0.225, t)) @ Matrix.Rotation(0.42, 4, "Y")
            person.add(kit.turned([(0.088, -0.016), (0.097, 0.0), (0.088, 0.016)], 10), "timber-dark", at)


def from_afar(person: kit.Building, parts: list) -> None:
    """Every part again in one or two big shapes, for when people are small on the screen."""
    person.near_only()
    far = {"lods": (2,), "tone": 0.55}

    def ring(shape: list, paint: str, bone, sides: int = 7, at: Vector = NOWHERE) -> None:
        person.bone = bone
        person.add(kit.turned(shape, sides), paint, Matrix.Translation(at), **far)

    person.part("body")
    for side, name in SIDES.items():
        ring([(0.085, 0.0), (0.072, 0.30)], "own_legs", f"leg_{name}", 4, Vector((side * 0.082, 0, 0)))
        shoulder, elbow, hand = (Vector(BONES[f"{joint}_{name}"][0]) for joint in ("arm", "fore", "wrist"))
        person.bone = f"arm_{name}"
        person.add(kit.tube([shoulder, elbow], [0.062, 0.058], 4), "own_top", **far)
        person.bone = f"fore_{name}"
        person.add(kit.tube([elbow, hand], [0.044, 0.046], 4), "own_skin", **far)
    ring([(0.12, 0.68), (0.19, 0.80), (0.185, 0.93), (0.09, 1.03)], "own_skin", "neck", 7)
    ring([(0.125, 0.635), (0.130, 0.69)], "own_accent", "spine", 6)
    upper = [(0.170, 0.44), (0.158, 0.60), (0.08, 0.68)]
    behind = Vector((0, 0.045, 0))
    simple = {
        "tunic": [([(0.215, 0.25), *upper], "own_top", cloth_bone)],
        "dress": [([(0.275, 0.08), *upper], "own_top", cloth_bone)],
        "robe": [([(0.245, 0.05), *upper], "own_top", robe_bone)],
        "shawl": [([(0.25, 0.50), (0.12, 0.70)], "own_accent", "spine")],
        "hair_short": [([(0.195, 0.78), (0.215, 0.94)], "own_hair", "neck")],
        "hair_ring": [([(0.195, 0.78), (0.215, 0.90)], "own_hair", "neck")],
        "hair_long": [([(0.185, 0.62), (0.215, 0.94)], "own_hair", "neck")],
        "hair_bun": [([(0.195, 0.76), (0.215, 0.94)], "own_hair", "neck")],
        "hair_braids": [
            ([(0.225, 0.70), (0.215, 0.94)], "own_hair", "neck"),
            ([(0.02, 0.50), (0.045, 0.72)], "own_hair", "neck", (0.245, 0.02, 0)),
            ([(0.02, 0.50), (0.045, 0.72)], "own_hair", "neck", (-0.245, 0.02, 0)),
        ],
        "bucket": [([(0.092, 0.165), (0.124, 0.365)], "timber-light", "spine", (0, -0.285, 0))],
        "hair_top": [([(0.215, 0.94), (0.17, 1.03), (0.06, 1.075)], "own_hair", "neck")],
        "straw_hat": [([(0.355, 0.94), (0.215, 0.98), (0.07, 1.11)], "hair_1", "neck")],
        "cap": [([(0.245, 0.94), (0.225, 1.03), (0.08, 1.11)], "own_accent", "neck")],
        "flat_cap": [([(0.25, 0.95), (0.20, 1.04), (0.06, 1.06)], "timber-light", "neck")],
        "hood": [([(0.21, 0.60), (0.235, 0.88), (0.17, 1.04), (0.03, 1.12)], "own_accent", "neck")],
        "headscarf": [([(0.21, 0.77), (0.23, 0.92), (0.16, 1.05), (0.05, 1.085)], "own_accent", "neck")],
        "fur_hat": [
            ([(0.262, 0.86), (0.255, 0.99)], "path", "neck"),
            ([(0.225, 0.99), (0.10, 1.11)], "own_accent", "neck"),
        ],
        "cape": [([(0.255, 0.44), (0.12, 0.70)], "own_accent", "spine")],
        "fur": [([(0.265, 0.50), (0.13, 0.70)], "path", "spine")],
        "cloak": [([(0.285, 0.36), (0.14, 0.70)], "timber", hanging)],
        "brim_hat": [([(0.30, 0.92), (0.215, 0.98), (0.07, 1.10)], "green-dark", "neck")],
        "scholar_cap": [([(0.225, 0.95), (0.27, 1.00), (0.10, 1.08)], "own_top-dark", "neck")],
        "linen_cap": [([(0.235, 0.89), (0.23, 1.01), (0.09, 1.10)], "snow", "neck")],
    }
    import finery

    simple |= finery.from_afar(parts)
    for name, shapes in simple.items():
        if name in parts:
            person.part(name)
            for shape, paint, bone, *at in shapes:
                back = (
                    Vector(at[0])
                    if at
                    else behind
                    if name.startswith("hair") or name in ("hood", "headscarf", "round_hood")
                    else Vector()
                )
                sides = 4 if at and "hair" in name else finery.FEWER.get(name, 7)
                ring(shape, paint, bone, sides, back)
    boxes = {
        "apron": ("wall_lit", (0.24, 0.03, 0.32), (0, -0.185, 0.27), cloth_bone),
        "leather": ("timber-light", (0.30, 0.03, 0.33), (0, -0.180, 0.26), cloth_bone),
        "vest": ("timber-light", (0.33, 0.30, 0.26), (0, 0.02, 0.35), "spine"),
        "satchel": ("timber-light", (0.08, 0.18, 0.14), (-0.226, -0.02, 0.26), "spine"),
        "beard": ("own_hair", (0.20, 0.06, 0.16), (0, -0.165, 0.64), "neck"),
        "stone": ("stone", (0.27, 0.19, 0.17), (0, -0.265, 0.47), "spine"),
        "baby": ("wall_lit", (0.36, 0.14, 0.13), (0.02, -0.225, 0.44), "spine"),
        "rope": ("path-dark", (0.03, 0.03, 0.78), (0.01, -0.22, 0.03), "hips"),
        "loaves": ("path-dark", (0.38, 0.22, 0.08), (0, -0.285, 0.48), "spine"),
        "book": ("wall_lit", (0.30, 0.18, 0.04), (0, -0.275, 0.52), "spine"),
        "logs": ("timber", (0.39, 0.15, 0.12), (0, -0.245, 0.48), "spine"),
        "plank": ("path-dark", (0.115, 1.35, 0.08), (-0.185, -0.05, 0.66), "spine"),
        "bundle": ("near_hills", (0.17, 0.13, 0.52), (0, 0.225, 0.37), "spine"),
        "straps": ("timber-light", (0.24, 0.27, 0.03), (0, 0, 0.60), "spine"),
        "seed_bag": ("path", (0.15, 0.15, 0.14), (0.185, -0.115, 0.21), "hips"),
        "basket": ("hair_1", (0.17, 0.17, 0.10), tuple(HAND[1] + Vector((0, 0, -0.205))), "wrist_left"),
    }
    heads = {
        "axe": ("stone-light", (0.04, 0.16, 0.13), (0, -0.05, 0.30)),
        "pick": ("stone-dark", (0.05, 0.34, 0.05), (0, 0, 0.35)),
        "hoe": ("stone-dark", (0.14, 0.12, 0.06), (0, -0.06, 0.55)),
        "hammer": ("stone-dark", (0.075, 0.17, 0.075), (0, 0, 0.20)),
        "mallet": ("timber-light", (0.12, 0.20, 0.12), (0, 0, 0.15)),
        "sickle": ("stone-light", (0.18, 0.02, 0.10), (0.07, 0, 0.14)),
        "bread": ("hair_1-dark", (0.13, 0.09, 0.08), (0.02, -0.03, 0.0)),
        "herbs": ("green", (0.13, 0.13, 0.12), (0, 0, 0.06)),
        "toy": ("path-dark", (0.09, 0.18, 0.14), (0, -0.05, 0.24)),
        "rod": ("path-dark", (0.02, 0.02, 0.9), (0, 0.05, -0.1)),
        "stick": ("timber", (0.035, 0.035, 0.45), (0, 0, -0.38)),
        "shovel": ("path-dark", (0.25, 0.03, 0.24), (0, 0, 0.46)),
    }
    for name, (paint, size, at, bone) in boxes.items():
        if name in parts:
            person.part(name)
            person.bone = bone
            person.block(paint, size, at, (-32, 0, 0) if name == "rod" else (0, 0, 0), 0.0, lods=(2,))
    for name, (paint, size, at) in heads.items():
        if name in parts:
            person.part(name)
            person.bone = "wrist_right"
            turn = (32, 0, 0) if name == "rod" else (0, 0, 0)
            person.block(paint, size, tuple(HAND[-1] + Vector(at)), turn, 0.0, lods=(2,))
            if name in ("axe", "pick", "hoe", "hammer", "toy", "shovel"):
                low = {"hoe": -0.38, "hammer": -0.08, "toy": -0.33}.get(name, -0.24)
                shaft = tuple(HAND[-1] + Vector((0, 0, low)))
                person.block("timber-light", (0.03, 0.03, at[2] - low), shaft, bevel=0.0, lods=(2,))

    if "oars" in parts:
        person.part("oars")
        for side, name in SIDES.items():
            person.bone = f"wrist_{name}"
            hand = HAND[side]
            person.block(
                "path", (1.05, 0.04, 0.04), tuple(hand + Vector((side * 0.45, 0, -0.02))), bevel=0.0, lods=(2,)
            )
            person.block(
                "wall_lit", (0.36, 0.03, 0.12), tuple(hand + Vector((side * 1.12, 0, -0.06))), bevel=0.0, lods=(2,)
            )


# The most triangles a part may have at each level. What somebody wears together has to stay
# under 6000, 1500 and 300: tests/art checks every trade.
BUDGETS = {"body": (2310, 530, 130), "hair": (860, 180, 60), "hat": (650, 150, 60), "garment": (850, 260, 70)}
SMALL = (680, 132, 40)
OWN_BUDGETS = {
    "hair_braids": (860, 250, 60),
    "linen_cap": (460, 140, 60),
    "flour": (130, 60, 20),
    "loaves": (380, 130, 40),
    "hair_fringe": (270, 110, 30),
    "cape": (560, 120, 40),
    "fur": (500, 110, 40),
    "cloak": (370, 90, 40),
    **{f"patch_{i + 1}": (36, 12, 0) for i in range(4)},
    "fur_hat": (500, 120, 48),
    "rod_line": (100, 40, 0),
    "scarf": (400, 70, 20),
    "mittens": (240, 56, 20),
    "sleeves": (130, 44, 20),
    # Renaissance. Together with a beard, a hat and a full basket it's still within the budget.
    "doublet": (750, 250, 60),
    "coat": (750, 250, 60),
    "gown": (1080, 260, 70),
    "jerkin": (832, 254, 52),
    "kirtle": (950, 254, 70),
    "puffs": (200, 48, 0),
    "ruff": (250, 64, 20),
    "half_cape": (200, 48, 24),
    "beret": (580, 90, 60),
    "round_hood": (560, 130, 60),
}
CUTS = ("tunic", "dress", "robe", "gown", "coat", "jerkin", "kirtle")
HATS = ("straw_hat", "cap", "flat_cap", "hood", "fur_hat", "headscarf", "brim_hat", "scholar_cap", "linen_cap")
FINE_HATS = ("beret", "round_hood")
HAIR = ("hair_fringe", "hair_short", "hair_long", "hair_bun", "hair_braids", "hair_ring", "hair_top", "beard")
TOOLS = (
    "axe",
    "pick",
    "hoe",
    "hammer",
    "mallet",
    "rod",
    "rod_line",
    "herbs",
    "basket",
    "stick",
    "toy",
    "sickle",
    "seed_bag",
    "bread",
    "shovel",
    "oars",
    "bucket",
    "rope",
)
LOADS = ("logs", "stone", "loaves", "book", "plank", "bundle", "baby")
# For each size: how big the body and the head are, next to an adult's, and what it leaves out.
SIZES = {
    "adult": (1.0, 1.0, ("toy", "hair_braids")),
    "elder": (0.96, 0.97, ("toy", "hair_braids", "logs", "stone", "plank", "bundle")),
    "child": (
        0.60,
        0.80,
        (
            *("beard", "hair_ring", "robe", "scholar_cap", "linen_cap", "leather", "quill", "flour", *LOADS),
            *("coat", "half_cape", "round_hood"),
        ),
    ),
    "small_child": (
        0.44,
        0.70,
        (
            *("stick", "beard", "hair_ring", "robe", "straw_hat", "leather", *LOADS),
            *("coat", "half_cape", "round_hood"),
        ),
    ),
}
FOR_CHILDREN = ("basket", "toy", "bread", "cap", "straw_hat", "headscarf", "hood", "fur_hat")


def person(folder: str, size: str) -> None:
    import finery  # it builds on what's in here

    body_size, head_size, without = SIZES[size]
    who = kit.Building(size, seed=7)
    who.bones = {name: (Vector(at), parent) for name, (at, parent) in BONES.items()}
    small = "child" in size
    # Older children help with everything, so they need every tool.
    for_children = (*FOR_CHILDREN, *TOOLS) if size == "child" else FOR_CHILDREN

    def has(names: tuple) -> tuple:
        return tuple(
            n for n in names if n not in without and not (small and n in (*HATS, *TOOLS) and n not in for_children)
        )

    body(who)
    lids(who)
    garments(who)
    overclothes(who)
    weather_clothes(who)
    if not small:  # it goes to children who are grown
        cloak(who)
    finery.finer_cuts(who)
    finery.plainer_cuts(who)
    finery.finer_extras(who)
    haircuts(who, has(HAIR))
    hats(who, has(HATS))
    finery.finer_hats(who, tuple(hat for hat in FINE_HATS if hat not in without))
    tools(who, has(TOOLS))
    carried(who, has(LOADS))
    gone = [*without, *(("vest", "straps", "satchel") if small else ())]
    who.pieces = [piece for piece in who.pieces if piece["part"] not in gone]
    parts = list(dict.fromkeys(piece["part"] for piece in who.pieces))
    from_afar(who, parts)
    neck = Vector((0, 0, NECK))

    def fit(at: Vector, on_head: bool) -> Vector:
        return neck * body_size + (at - neck) * head_size if on_head else at * body_size

    order = list(BONES)
    for piece in who.pieces:
        on_head = order.index("neck") in piece["bones"][0]
        piece["verts"] = [(fit(at, on_head), tone) for at, tone in piece["verts"]]
        piece["smile"] = piece["smile"] and [thick * head_size for thick in piece["smile"]]
    who.bones = {name: (fit(at, False), parent) for name, (at, parent) in who.bones.items()}
    who.spots = [(name, fit(at, name == "head"), turn) for name, at, turn in who.spots]

    def budget(part: str) -> tuple:
        if part in OWN_BUDGETS:
            return OWN_BUDGETS[part]
        for names, kind in ((("body",), "body"), (HATS, "hat"), (CUTS, "garment")):
            if part in names:
                return BUDGETS[kind]
        return BUDGETS["hair"] if part.startswith("hair") else SMALL

    who.finish(folder, budget={part: budget(part) for part in parts}, drop=(0.02, 0.16))


if __name__ == "__main__":
    into = kit.start()
    chosen = sys.argv[sys.argv.index("--") + 2 :]
    for each in SIZES:
        if not chosen or each in chosen:
            person(into, each)

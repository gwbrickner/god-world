"""What people wear in the Renaissance, on the same bodies: people.py puts it in with the rest.

For those who are well off: a doublet with wide striped breeches, a gown that opens over a second
skirt, a coat with fur on its edges, striped shoulders, a ruff, half a cape, a beret with a feather
and a round hood with a veil. For everyone else today's clothes, a little changed: a jerkin over a
linen shirt, and a skirt with a laced bodice.
"""

import math

import bmesh
import kit
import people
from mathutils import Matrix, Vector

FRONT = -math.pi / 2


def from_front(angle: float) -> float:
    """How far round the body this is from the middle of the front, in radians."""
    return abs((angle - FRONT + math.pi) % math.tau - math.pi)


def painted(
    person: kit.Building, chooser, radius, heights: list, folds=None, sides: int = 28, lods=(0,), panel=None
) -> None:
    """Something worn round the body, like people.cloth, but in several colours: `chooser` names the
    one for an angle and a height. They share their edges, so it costs no more than one colour.

    `panel` is how far from the middle of the front, in radians, a second colour goes at a height.
    The cloth is laid out so its edge runs smoothly, and the chooser gets an angle of 0 on it."""
    folds = folds or (lambda angle, z: 0.0)
    inside = max(round(sides * 0.09), 1) + 0.5 - 0.5 * (sides % 2)

    def around(k: int, z: float) -> float:
        """The angle of one corner. Half a column off the middle, so the front is flat."""
        off = (k + 0.5) if k < sides / 2 else (k + 0.5) - sides
        if not panel:
            return math.tau * off / sides
        edge, far = panel(z), abs(off)
        if far <= inside:
            return math.copysign(edge * far / inside, off)
        return math.copysign(edge + (math.pi - edge) * (far - inside) / (sides / 2 - inside), off)

    rings = []
    for i, z in enumerate(heights):
        ring = []
        for k in range(sides):
            angle = FRONT + around(k, z)
            r = radius(z) + folds(angle, z) - (0.02 if i == 0 else 0.0)
            ring.append((r * math.cos(angle), r * math.sin(angle) * people.FLAT, z))
        rings.append(ring)
    # Closed below, for when somebody lies down.
    faces = {"own_top-dark": [tuple(reversed(rings[0]))]}
    for a, b in zip(rings, rings[1:], strict=False):
        for k in range(sides):
            j = (k + 1) % sides
            off = k + 1 if k + 1 <= sides / 2 else k + 1 - sides
            z = (a[k][2] + b[k][2]) / 2
            on_panel = panel and abs(off) < inside
            paint = chooser(FRONT if on_panel else FRONT + math.tau * off / sides, z)
            faces.setdefault(paint, []).append((a[k], a[j], b[j], b[k]))
    patchwork(person, faces, lods)


def patchwork(person: kit.Building, faces: dict, lods: tuple, place: Matrix | None = None) -> None:
    """Faces that already look outward, by colour. They're never thinned out: that would tear them
    apart where two colours meet."""
    person.keep = True
    for paint, corners in faces.items():
        part = bmesh.new()
        known = {at: part.verts.new(at) for at in dict.fromkeys(at for face in corners for at in face)}
        for face in corners:
            part.faces.new([known[at] for at in face])
        person.add(part, paint, place, tone=0.55, closed=False, lods=lods)
    person.keep = False


def striped(profile: list, stripes: int, puff: float, paints: tuple) -> dict:
    """A round shape in stripes that bulge: (radius, height) from the bottom up. A stripe is two
    faces wide."""
    count = stripes * 2
    rings = [
        [
            ((r + (puff if k % 2 else 0.0)) * math.cos(a), (r + (puff if k % 2 else 0.0)) * math.sin(a), z)
            for k, a in ((k, math.tau * k / count) for k in range(count))
        ]
        for r, z in profile
    ]
    faces = {}
    for a, b in zip(rings, rings[1:], strict=False):
        for k in range(count):
            j = (k + 1) % count
            faces.setdefault(paints[k // 2 % len(paints)], []).append((a[k], a[j], b[j], b[k]))
    return faces


def few(heights: list) -> list:
    return [heights[0], *heights[1:-1][1::2], heights[-1]]


def finer_cuts(person: kit.Building) -> None:
    """For those who are well off. Each takes the place of a tunic, a dress or a robe."""
    spots = "lamplight"
    person.part("doublet")
    person.bone = people.cloth_bone

    def jacket(z: float) -> float:
        # Close to the body, with a short skirt that stands out.
        return people.tunic_radius(max(z, 0.41)) + 0.010 + 0.034 * kit.smoothstep(0.430, 0.352, z)

    def tabs(angle: float, z: float) -> float:
        return 0.007 * kit.smoothstep(0.42, 0.36, z) * math.sin(angle * 5)

    def seams(angle: float, z: float) -> str:
        off = from_front(angle)
        return "own_accent" if z > 0.44 and 0.42 < off < 0.75 and z < 0.63 else "own_top"

    heights = [0.350, 0.345, 0.375, 0.42, 0.47, 0.53, 0.59, 0.63, 0.655, 0.67]
    painted(person, seams, jacket, heights, tabs, 20)
    painted(person, seams, jacket, few(heights), None, 10, (1,))
    person.bone = "spine"
    person.add(people.hoop(0.180, 0.430, 0.015, 1.15, 0.0, 14, 4), "dark_wood", lods=(0,))
    person.keep = True
    for i in range(4):
        z = 0.468 + i * 0.044
        at = Matrix.Translation((0, -(jacket(z) + 0.003) * people.FLAT, z))
        person.add(kit.blob(0.012, 1.0, 0.0, 0), spots, at, lods=(0,))
    person.block(spots, (0.046, 0.016, 0.042), (0, -0.170, 0.409), bevel=0.0)
    person.keep = False
    for side, name in people.SIDES.items():
        person.bone = f"leg_{name}"
        there = people.put(side * 0.084, 0, 0)
        # To the knee, over the stockings.
        wide = [(0.068, 0.186), (0.100, 0.225), (0.102, 0.295), (0.070, 0.365)]
        patchwork(person, striped(wide, 6, 0.011, ("own_top", "own_accent")), (0,), there)
        patchwork(person, striped([wide[0], (0.106, 0.26), wide[3]], 4, 0.004, ("own_top", "own_accent")), (1,), there)

    def bell(z: float) -> float:
        slim = people.tunic_radius(max(z, 0.44)) - 0.004 * kit.smoothstep(0.40, 0.46, z)
        return slim if z > 0.44 else 0.166 + 0.124 * kit.smoothstep(0.445, 0.16, z) ** 0.62

    def pleats(angle: float, z: float) -> float:
        # Deep ones, but the second skirt in front is smooth.
        return (
            0.013 * kit.smoothstep(0.42, 0.20, z) * math.sin(angle * 7) * kit.smoothstep(0.25, 0.55, from_front(angle))
        )

    def second(z: float) -> float:
        # Wide at the hem, a point at the waist and wide again at the neck.
        return 0.16 + 0.70 * kit.smoothstep(0.45, 0.06, z) if z < 0.445 else 0.16 + 1.9 * (z - 0.445)

    def opens(angle: float, z: float) -> str:
        return "wall_lit" if z > 0.615 else "own_accent" if from_front(angle) < 0.01 else "own_top"

    person.part("gown")
    person.bone = people.cloth_bone
    long = [0.092, 0.080, 0.092, 0.15, 0.21, 0.28, 0.35, 0.40, 0.445, 0.49, 0.54, 0.585, 0.615, 0.645, 0.67]
    painted(person, opens, bell, long, pleats, 30, panel=second)
    painted(person, opens, bell, few(long), None, 14, (1,), second)
    for side in (-1, 1):
        # Gold along the edge, down to the hem and up to the neck.
        line = []
        for z in (0.10, 0.18, 0.28, 0.37, 0.43):
            a = second(z)
            r = bell(z) + 0.004
            line.append(Vector((side * r * math.sin(a), -r * math.cos(a) * people.FLAT, z)))
        person.add(kit.tube(line, [0.009] * 5, 4), spots, lods=(0,))
    person.bone = "spine"
    girdle = people.hoop(0.170, 0.440, 0.012, 1.0, 0.0, 16, 4)
    for vert in girdle.verts:
        # Down to a point in front.
        vert.co.z -= 0.035 * max(0.0, 1.0 - from_front(math.atan2(vert.co.y, vert.co.x)) / 0.9)
    person.add(girdle, spots, lods=(0,))

    def straight(z: float) -> float:
        return people.tunic_radius(max(z, 0.45)) + 0.012 + 0.062 * kit.smoothstep(0.50, 0.05, z)

    def heavy(angle: float, z: float) -> float:
        return 0.011 * kit.smoothstep(0.50, 0.15, z) * math.sin(angle * 7 + 0.5) * min(from_front(angle), 1.0)

    def open_coat(angle: float, z: float) -> str:
        # Fur along the hem.
        return "own_accent" if from_front(angle) < 0.01 else "path" if z < 0.10 else "own_top-dark"

    person.part("coat")
    person.bone = people.robe_bone
    down = [0.065, 0.050, 0.060, 0.10, 0.19, 0.29, 0.38, 0.45, 0.52, 0.58, 0.63, 0.67]
    painted(person, open_coat, straight, down, heavy, 22, panel=lambda z: 0.31)
    painted(person, open_coat, straight, few(down), None, 12, (1,), lambda z: 0.31)
    for side in (-1, 1):
        line, thick = [], []
        for z, a, fat in (
            (0.075, 0.33, 0.020),
            (0.22, 0.33, 0.020),
            (0.37, 0.34, 0.021),
            (0.50, 0.42, 0.028),
            (0.60, 0.62, 0.038),
            (0.655, 1.10, 0.040),
            (0.668, 1.62, 0.036),
        ):
            r = straight(z) + 0.004
            line.append(Vector((side * r * math.sin(a), -r * math.cos(a) * people.FLAT, z)))
            thick.append(fat)
        person.add(kit.tube(line, thick, 5), "path", lods=(0, 1))
    collar = people.hoop(0.118, 0.664, 0.038, 0.9, 0.08, 12, 4)
    person.add(collar, "path", lods=(0,))


def plainer_cuts(person: kit.Building) -> None:
    """Today's tunic and dress, a little changed."""

    def loose(z: float) -> float:
        return people.tunic_radius(max(z, 0.27)) + 0.004

    def shirt(angle: float, z: float) -> str:
        return "wall_lit" if z > 0.655 or (z > 0.45 and from_front(angle) < 0.01) else "own_top"

    def neck(z: float) -> float:
        return 0.13 + 2.0 * max(z - 0.45, 0.0)

    def slit(angle: float, z: float) -> float:
        # It parts in front, below the belt.
        apart = kit.smoothstep(0.40, 0.29, z) * kit.smoothstep(0.35, 0.0, from_front(angle))
        return 0.018 * kit.smoothstep(0.46, 0.27, z) * math.sin(angle * 6 + 0.8) - 0.030 * apart

    person.part("jerkin")
    person.bone = people.cloth_bone
    heights = [0.282, 0.272, 0.280, 0.31, 0.36, 0.41, 0.45, 0.50, 0.55, 0.60, 0.63, 0.65, 0.67]
    painted(person, shirt, loose, heights, slit, 24, panel=neck)
    painted(person, shirt, loose, few(heights), None, 14, (1,), neck)
    laces(person, loose, (0.485, 0.520, 0.555, 0.590), 0.034, "timber-dark")
    person.add(people.hoop(0.178, 0.432, 0.019, 1.1, 0.0, 16, 4), "dark_wood", lods=(0,))
    person.block("lamplight", (0.050, 0.020, 0.046), (0.0, -0.176, 0.408), bevel=0.0)

    def skirt(z: float) -> float:
        return people.tunic_radius(z) if z > 0.42 else 0.170 + 0.100 * kit.smoothstep(0.43, 0.12, z) ** 0.75

    def gathers(angle: float, z: float) -> float:
        return 0.015 * kit.smoothstep(0.42, 0.16, z) * math.sin(angle * 7)

    def bodice(angle: float, z: float) -> str:
        if z > 0.590:
            return "wall_lit"
        if z > 0.435:
            return "wall_lit" if from_front(angle) < 0.01 else "own_accent-dark"
        return "own_accent" if 0.118 < z < 0.165 else "own_top"

    person.part("kirtle")
    person.bone = people.cloth_bone
    long = [0.110, 0.097, 0.118, 0.165, 0.22, 0.29, 0.36, 0.41, 0.455, 0.50, 0.55, 0.59, 0.63, 0.67]
    painted(person, bodice, skirt, long, gathers, 28, panel=neck)
    painted(person, bodice, skirt, few(long), None, 14, (1,), neck)
    laces(person, skirt, (0.460, 0.495, 0.530, 0.565), 0.036, "own_accent")
    person.bone = "spine"
    person.add(people.hoop(0.172, 0.432, 0.012, 1.1, 0.0, 14, 4), "own_accent", lods=(0,))


def laces(person: kit.Building, radius, heights: tuple, wide: float, paint: str) -> None:
    """Crossed over the front, one pair above the other."""
    person.bone = "spine"
    person.keep = True
    for a, b in zip(heights, heights[1:], strict=False):
        for side in (-1, 1):
            ends = [
                Vector((x, -(radius(z) + 0.007) * people.FLAT, z)) for x, z in ((-side * wide, a), (side * wide, b))
            ]
            person.add(kit.tube(ends, [0.0055] * 2, 3), paint, lods=(0,))
    person.keep = False


def finer_extras(person: kit.Building) -> None:
    """Shoulders, ruff and half a cape."""
    person.part("puffs")
    for name in people.SIDES.values():
        shoulder, elbow = (Vector(people.BONES[f"{joint}_{name}"][0]) for joint in ("arm", "fore"))
        way = (elbow - shoulder).normalized()
        turn = Matrix.Translation(shoulder) @ way.to_track_quat("Z", "Y").to_matrix().to_4x4()
        person.bone = f"arm_{name}"
        ball = [(0.030, -0.060), (0.066, -0.038), (0.083, 0.004), (0.080, 0.045), (0.058, 0.082)]
        patchwork(person, striped(ball, 6, 0.010, ("own_top", "own_accent")), (0,), turn)
        patchwork(person, striped([ball[0], ball[2], ball[4]], 3, 0.003, ("own_top", "own_accent")), (1,), turn)

    person.part("ruff")
    person.keep = True
    person.bone = "spine"
    for count, lods in ((30, (0,)), (10, (1,))):
        pleated(person, count, 0.105, 0.196, 0.676, 0.017, 0.013, lods)
    for name in people.SIDES.values():
        elbow, hand = (Vector(people.BONES[f"{joint}_{name}"][0]) for joint in ("fore", "wrist"))
        way = (hand - elbow).normalized()
        turn = Matrix.Translation(elbow.lerp(hand, 0.80)) @ way.to_track_quat("Z", "Y").to_matrix().to_4x4()
        person.bone = f"fore_{name}"
        frill = bmesh.new()
        rings = [
            [
                frill.verts.new((r * math.cos(a), r * math.sin(a), z + (up if k % 2 else -up)))
                for k, a in ((k, math.tau * k / 8) for k in range(8))
            ]
            for r, z, up in ((0.044, -0.012, 0.0), (0.066, 0.012, 0.007), (0.040, 0.014, 0.0))
        ]
        for a, b in zip(rings, rings[1:], strict=False):
            for k in range(8):
                frill.faces.new((a[k], a[(k + 1) % 8], b[(k + 1) % 8], b[k]))
        person.add(frill, "snow", turn, tone=0.8, closed=False, lods=(0,))
    person.keep = False

    person.part("half_cape")
    # Over the left shoulder and down behind, so the right arm is free.
    person.bone = people.hanging

    def hem(angle: float) -> float:
        there = kit.smoothstep(-0.25, 0.60, math.sin(angle + 0.15))
        return 0.640 - 0.290 * there + 0.006 * math.sin(angle * 9)

    people.mantle(person, "own_accent-dark", 0.112, hem, None, 20, (0.0, 0.22, 0.50, 0.78, 1.0))


def pleated(person, count: int, inner: float, outer: float, z: float, thick: float, wave: float, lods: tuple) -> None:
    """A stiff collar in pleats: it goes up and down along its edge."""
    part = bmesh.new()
    rows = []
    for r, up, much in ((inner, 0.010, 0.0), (outer, thick / 2, 1.0), (outer, -thick / 2, 1.0), (inner, -0.012, 0.0)):
        row = []
        for k in range(count):
            a = math.tau * k / count
            high = z + up + wave * much * (1 if k % 2 else -1)
            # A little higher behind the head than under the chin.
            high += 0.014 * math.sin(a) * r / outer
            row.append(part.verts.new((r * math.cos(a), r * math.sin(a) * 0.90, high)))
        rows.append(row)
    for a, b in zip(rows, rows[1:], strict=False):
        for k in range(count):
            j = (k + 1) % count
            part.faces.new((b[k], b[j], a[j], a[k]))
    person.add(part, "snow", tone=0.8, closed=False, lods=lods)


def finer_hats(person: kit.Building, kinds: tuple) -> None:
    person.bone = "neck"
    if "beret" in kinds:
        person.part("beret")
        lean = Matrix.Translation(people.HEAD + Vector((0.0, 0.02, 0.098))) @ Matrix.Rotation(0.16, 4, "Y")
        person.add(people.hoop(0.212, 0.0, 0.024, 1.0, 0.0, 20, 5), "own_accent", lean)
        top = kit.blob(1.0, 1.0, 0.05, 2, 2.0)
        for vert in top.verts:
            at = vert.co
            vert.co = Vector((at.x * 0.276 + 0.026, at.y * 0.262 + 0.01, max(at.z, -0.3) * 0.086 + 0.050))
        person.add(top, "own_top", lean)
        plume = [(-0.180, -0.07, 0.02), (-0.232, -0.02, 0.10), (-0.222, 0.07, 0.17), (-0.150, 0.17, 0.20)]
        plume.append((-0.060, 0.25, 0.16))
        line = [Vector(at) for at in plume]
        thick = [0.010, 0.030, 0.040, 0.034, 0.006]
        fine, soft = [], []
        for i in range(13):
            # Round corners, and a ragged edge.
            t = i / 3
            k = min(max(round(t), 1), 3)
            u = t - k
            a, b, c = line[k - 1], line[k], line[k + 1]
            fine.append(b + (c - a) * 0.5 * u + (a - b * 2 + c) * 0.5 * u * u)
            low = min(int(t), 3)
            fat = thick[low] + (thick[low + 1] - thick[low]) * (t - low)
            soft.append(fat * (1.12 if i % 2 else 0.86))
        person.add(kit.tube(fine, soft, 6), "snow", lean, tone=0.9)
        person.keep = True
        person.add(
            kit.blob(0.026, 1.0, 0.0, 1), "lamplight", lean @ Matrix.Translation((-0.186, -0.09, 0.015)), lods=(0,)
        )
        person.keep = False
    if "round_hood" in kinds:
        # A stiff round edge from ear to ear, a cap behind it, and a veil down the neck.
        person.part("round_hood")
        shell = kit.blob(1.0, 1.0, 0.0, 2)
        for vert in shell.verts:
            at = vert.co
            vert.co = Vector((at.x * 0.247, at.y * 0.222 + 0.028, at.z * 0.224 + 0.010))
            vert.co.y = max(vert.co.y, -0.052 - 0.42 * max(vert.co.z - 0.045, 0.0))
        person.add(shell, "own_top-dark", Matrix.Translation(people.HEAD))
        for thick, forward, out, paint in ((0.028, -0.052, 0.004, "own_top"), (0.011, -0.084, -0.002, "lamplight")):
            edge = []
            for i in range(15):
                a = -0.10 * math.pi + 1.20 * math.pi * i / 14
                x, z = (0.220 + out) * math.cos(a), 0.012 + (0.214 + out) * math.sin(a)
                edge.append(people.HEAD + Vector((x, forward - 0.42 * max(z - 0.045, 0.0), z)))
            ends = [0.6 if i in (0, 14) else 1.0 for i in range(15)]
            person.add(kit.tube(edge, [thick * much for much in ends], 6 if paint == "own_top" else 4), paint)
        veil = bmesh.new()
        rows = []
        for y, z, wide in ((0.190, 0.080, 0.110), (0.246, -0.04, 0.130), (0.236, -0.16, 0.140), (0.232, -0.25, 0.150)):
            row = []
            for off in (0.0, -0.022):
                xs = [i / 3 - 1.0 for i in range(7)]
                row.append(
                    [veil.verts.new((x * wide, y - 0.05 * x * x + off + 0.006 * math.sin(x * 9), z)) for x in xs]
                )
            rows.append(row)
        for a, b in zip(rows, rows[1:], strict=False):
            for k in range(6):
                veil.faces.new((a[0][k], a[0][k + 1], b[0][k + 1], b[0][k]))
                veil.faces.new((a[1][k + 1], a[1][k], b[1][k], b[1][k + 1]))
            for k, j in ((0, 0), (6, 6)):
                veil.faces.new((a[0][k], b[0][j], b[1][j], a[1][k]))
        for row, end in ((rows[0], 1), (rows[-1], -1)):
            for k in range(6):
                veil.faces.new((row[0][k], row[1][k], row[1][k + 1], row[0][k + 1])[::end])
        person.add(veil, "own_top-dark", Matrix.Translation(people.HEAD))


# How many sides those have that must be simpler than the rest.
FEWER = {"ruff": 4, "half_cape": 4, "kirtle": 5}


def from_afar(parts: list) -> dict:
    """The same in one or two shapes, for people.from_afar: the rings, the paint and the bone."""
    upper = [(0.176, 0.44), (0.166, 0.60), (0.08, 0.68)]
    known = {
        "doublet": [
            ([(0.222, 0.345), *upper], "own_top", people.cloth_bone),
        ],
        "gown": [([(0.290, 0.08), *upper], "own_top", people.cloth_bone)],
        "coat": [([(0.260, 0.05), *upper], "own_top-dark", people.robe_bone)],
        "jerkin": [([(0.215, 0.272), *upper], "own_top", people.cloth_bone)],
        "kirtle": [
            ([(0.272, 0.097), (0.170, 0.44)], "own_top", people.cloth_bone),
            ([(0.172, 0.43), (0.166, 0.60), (0.08, 0.68)], "own_accent-dark", "spine"),
        ],
        "ruff": [([(0.190, 0.665), (0.190, 0.700)], "snow", "spine")],
        "half_cape": [([(0.24, 0.42), (0.13, 0.70)], "own_accent-dark", people.hanging)],
        "beret": [([(0.235, 0.94), (0.285, 1.00), (0.10, 1.08)], "own_top", "neck")],
        "round_hood": [([(0.215, 0.72), (0.235, 0.94), (0.10, 1.09)], "own_top-dark", "neck")],
    }
    return {name: shapes for name, shapes in known.items() if name in parts}

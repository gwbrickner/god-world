"""The parts every early building shares: walls, timbers, a thatched roof, doors, windows.

A shell is a gabled building with its ridge along y and its front at -y. The two sides can
reach out to different widths: the roof then runs on down over the wider one, almost to
the ground. Everything is made straight, and `Shell.bend` makes it old.
"""

import math
import random
from collections.abc import Callable
from dataclasses import dataclass, replace

import bmesh
import kit
from mathutils import Matrix, Vector

SLOPE = math.sqrt(0.5)


@dataclass
class Shell:
    left: float = 2.2
    right: float = 2.2
    depth: float = 4.1
    ridge: float = 4.4
    crooked: float = 1.0
    # How old the straw is: fresh, worn or old.
    age: str = "worn"
    # Says of a point on the roof whether another roof covers it, so no straw goes there.
    covered: Callable[[Vector], bool] | None = None
    # The side of the roof that a dormer looks out of: -1, 1, or 0 for none.
    open_side: int = 0

    @property
    def main(self) -> float:
        """Half the width under the even part of the roof."""
        return min(self.left, self.right)

    @property
    def wall(self) -> float:
        return self.ridge - self.main

    @property
    def front(self) -> float:
        return -self.depth / 2

    def half(self, side: int) -> float:
        return self.left if side < 0 else self.right

    def on_roof(self, side: int, down: float, up: float, y: float) -> Vector:
        """A point on the roof: how far down the slope, how far out from it, and where along."""
        return Vector((side * max((down + up) * SLOPE, 0.0), y, self.ridge + (up - down) * SLOPE))

    def bend(self, at: Vector) -> Vector:
        """Age: walls belly out, the frame leans and twists, and the ridge sags."""
        x, y, z = at
        old = self.crooked
        belly = math.sin(math.pi * min(max(z / self.wall, 0.0), 1.0))
        roof = kit.smoothstep(self.wall - 0.4, self.ridge + 0.3, z)
        x *= 1.0 + 0.030 * belly * old
        y *= 1.0 + 0.02 * belly * old
        x += (0.035 * z + 0.05 * math.sin(y * 0.9 + 0.6) * z / self.ridge) * old
        twist = 0.012 * z * old
        x, y = x * math.cos(twist) - y * math.sin(twist), x * math.sin(twist) + y * math.cos(twist)
        sag = 0.36 * math.cos(math.pi * min(abs(y - 0.3) / (self.depth * 1.35), 0.5))
        z -= roof * (sag - 0.10) * old
        # The eaves wave a little, and the house settles toward its back corner.
        z -= kit.smoothstep(1.0, 2.0, z) * (0.05 * math.sin(y * 1.5 + x) + 0.018 * y) * old
        # The middle of the footprint is the middle of the building.
        return Vector((x + (self.left - self.right) / 2, y, z))


# The straw's paints at each age, and the paint of the roof's body.
AGES = {
    "fresh": (("roof-light", "roof-straw", "roof", "roof-straw"), "roof"),
    "worn": (("roof", "roof", "roof-straw", "roof-dark"), "roof-dark"),
    "old": (("roof-deep", "roof-deep", "roof-warm"), "roof-deep"),
}
# An old roof was mended here and there with new bundles.
MENDED = ("roof-dark", "roof-deep", "roof-dark", "roof-warm")


def walls(house: kit.Building, shell: Shell, paint: str = "wall_lit") -> None:
    """Up to the eaves, then a gable at each end. The rafters show until the roof is on."""
    top = [(shell.right, shell.ridge - shell.right)]
    if shell.right > shell.main:
        top.append((shell.main, shell.wall))
    if shell.left > shell.main:
        top.append((-shell.main, shell.wall))
    top.append((-shell.left, shell.ridge - shell.left))
    outline = [(-shell.left, 0.24), (shell.right, 0.24), *top]
    house.add(kit.extruded(outline, shell.depth, 0.06, 0.7), paint, lods=(0,))
    house.add(kit.extruded(outline, shell.depth, 0.0, 1.6), paint, lods=(1, 2))
    gable = [(-shell.main, shell.wall - 0.1), (shell.main, shell.wall - 0.1), (shell.main, shell.wall)]
    gable += [(0.0, shell.ridge), (-shell.main, shell.wall)]
    for end in (-1, 1):
        at = Matrix.Translation((0.0, end * (shell.depth / 2 - 0.11), 0.0))
        house.add(kit.extruded(gable, 0.22, 0.0, 0.7), paint, at, lods=(0,))
        house.add(kit.extruded(gable, 0.22, 0.0, 1.6), paint, at.copy(), lods=(1, 2))
    loft = (shell.main * 2 - 0.3, shell.depth - 0.4, 0.05)
    house.block("timber-light", loft, (0, 0, shell.wall - 0.02), bevel=0.0, lods=(0, 1))
    for i in range(1, 5):
        y = shell.front + shell.depth * i / 5
        for side in (-1, 1):
            foot = (side * (shell.main - 0.05), y, shell.wall - 0.08)
            house.beam("timber", foot, (side * 0.05, y, shell.ridge - 0.14), 0.12, 0.0, lods=(0, 1))


def moved(house: kit.Building, how: Matrix, build) -> None:
    """Runs `build` and moves everything it made, to put a front's things on another side."""
    pieces, spots = len(house.pieces), len(house.spots)
    build()
    for piece in house.pieces[pieces:]:
        piece["verts"] = [(how @ at, tone) for at, tone in piece["verts"]]
    turn = math.degrees(how.to_euler().z)
    for i in range(spots, len(house.spots)):
        name, at, was = house.spots[i]
        house.spots[i] = (name, how @ at, was + turn)


def dormer(house: kit.Building, shell: Shell, side: int, y: float, shutters: str) -> None:
    """A small window with its own gable, looking out of the roof. Build it with the roof."""
    small = dormer_shell(shell)
    out = shell.main + 0.02
    at = Matrix.Translation((side * (out - small.depth / 2), y, shell.wall + 0.05))
    at = at @ Matrix.Rotation(side * math.pi / 2, 4, "Z")

    def build() -> None:
        walls(house, small)
        window(house, small, 0, 0.0, 0.42, 0.56, shutters, False)
        roof(house, small, reach=0.22)

    moved(house, at, build)
    # Where the two roofs meet, bundles run down the valley and cover both edges.
    for level, step, wide in ((0, 0.20, 0.25), (1, 0.42, 0.42)):
        straw = kit.Straw(random.Random(5), AGES[shell.age][0], blunt=0.86 if level == 0 else 0.5)
        for way in (-1, 1):
            down = Vector((side, way, -1)).normalized()
            up = Vector((side, way, 2)).normalized()
            across = down.cross(up)
            top = Vector((side * (shell.main - small.ridge - 0.05), y, shell.wall + 0.05 + small.ridge))
            far = 1.62
            while far > 0.15:
                for k in (-1, 1) if level == 0 else (0,):
                    tip = top + down * (far + 0.07 * k) + across * (k * wide * 0.42) + up * 0.20
                    root = tip - down * 0.62 - up * 0.07
                    straw.bundle(root, tip, up, wide, 0.12, under=True)
                far -= step
        straw.add_to(house, lods=(level,))


def dormer_shell(shell: Shell) -> Shell:
    """The dormer's own little house. Its straw stops where the big roof covers it."""
    small = Shell(left=0.56, right=0.56, depth=1.5, ridge=1.62, crooked=shell.crooked, age=shell.age)

    def under_the_big_roof(at: Vector) -> bool:
        # `at.y` runs back into the big roof, which climbs as steeply as it goes.
        return at.z + 0.05 < at.y + small.depth / 2 - 0.02 + 0.16

    return replace(small, covered=under_the_big_roof)


def with_dormer(shell: Shell, side: int, y: float) -> Shell:
    """The big roof, open where the dormer comes through. Give this one to `roof`."""
    small = dormer_shell(shell)

    def under_the_dormer(at: Vector) -> bool:
        height = at.z - shell.wall - 0.05
        beside = abs(at.y - y)
        return at.x * side > 0 and -0.12 < height < small.ridge + 0.22 - beside and beside < small.left + 0.16

    return replace(shell, covered=under_the_dormer, open_side=side)


def boards(house: kit.Building, shell: Shell, paint: str = "timber-light", foot: float = 0.26, sides=True) -> None:
    """Upright planks all round, for a building that isn't a home. Every one is a bit off."""
    draw = house.random

    def plank(x: float, y: float, turn: float, wide: float, left: float, right: float) -> None:
        paints = [paint, paint, paint + "-dark" if "-" not in paint else paint]
        half = (wide - 0.015) / 2
        shape = [(-half, foot), (half, foot), (half, right), (-half, left)]
        place = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(turn), 4, "Z")
        thick, own = 0.08 + draw.uniform(0, 0.03), draw.choice(paints)
        house.add(kit.extruded(shape, thick, 0.012, 0.9), own, place.copy(), lods=(0,))
        house.add(kit.extruded(shape, thick, 0.0, 9.0), own, place, lods=(1,))

    for y in (shell.front, -shell.front) if sides else (shell.front,):
        x = -shell.left
        while x < shell.right - 0.08:
            wide = min(draw.uniform(0.22, 0.34), shell.right - x)
            if x < 0 < x + wide:
                wide = -x
            left, right = shell.ridge - abs(x), shell.ridge - abs(x + wide)
            if min(left, right) > foot + 0.02:
                plank(x + wide / 2, y, 0, wide, left, right)
            x += wide
    for side in (-1, 1) if sides else ():
        y = shell.front
        while y < -shell.front - 0.08:
            wide = min(draw.uniform(0.22, 0.34), -shell.front - y)
            top = shell.ridge - shell.half(side)
            plank(side * shell.half(side), y + wide / 2, 90, wide, top, top)
            y += wide


def foundation(house: kit.Building, shell: Shell, door: float = 0.62, gap: int = 0) -> None:
    """Two rows of rough stones round a floor of trodden earth. `door` is half the width left
    open for a doorway, in the front, or in the right side when `gap` is 1."""
    draw = house.random
    slip = 3 * shell.crooked
    wide, middle = shell.left + shell.right, (shell.right - shell.left) / 2
    base = (wide + 0.06, shell.depth + 0.06, 0.42)
    house.block("stone-deep", base, (middle, 0, -0.1), bevel=0.04, lods=(0,))
    house.block("stone", (wide + 0.30, shell.depth + 0.30, 0.44), (middle, 0, -0.1), bevel=0.07, lods=(1, 2))
    floor = (wide - 0.36, shell.depth - 0.36, 0.45)
    house.block("path-dark", floor, (middle, 0, -0.1), bevel=0.0, lods=(0, 1))
    corners = [
        Vector((-shell.left, shell.front, 0)),
        Vector((shell.right, shell.front, 0)),
        Vector((shell.right, -shell.front, 0)),
        Vector((-shell.left, -shell.front, 0)),
    ]
    for i, a in enumerate(corners):
        b = corners[(i + 1) % 4]
        along = (b - a).normalized()
        turn = math.degrees(math.atan2(along.y, along.x))
        for low, tall, deep in ((-0.10, 0.26, 0.38), (0.14, 0.20, 0.30)):
            done, length = 0.0, (b - a).length
            while done < length - 0.05:
                width = min(draw.uniform(0.34, 0.70), length - done)
                if length - done - width < 0.28:
                    width = length - done
                at = a + along * (done + width / 2)
                done += width
                if i == gap and abs(at.y if gap else at.x) < door:
                    continue
                size = (width + 0.015, deep + draw.uniform(-0.04, 0.04), tall + draw.uniform(-0.03, 0.04))
                paint = draw.choice(["stone", "stone", "stone-light", "stone-dark"])
                lean = (draw.uniform(-slip, slip), draw.uniform(-slip, slip), turn + draw.uniform(-slip, slip))
                house.block(paint, size, (at.x, at.y, low), lean, 0.07, lods=(0,))


def timbers(
    house: kit.Building,
    shell: Shell,
    frame: str = "braced",
    door: float = 0.84,
    side_door: int = 0,
    corners: tuple = (-1, 1),
    openings: tuple = (),
) -> None:
    """The timber frame. `frame` is the pattern of the front: braced, crossed or plain.
    `side_door` is the side with a door in it, if there is one. `corners` are the sides of the
    front with a brace in the corner: there's no room for one next to a window. `openings` are
    windows that no post stands in front of: the side (0 for the front gable), where along it, and
    from where to where up."""
    draw = house.random

    def off(most: float) -> float:
        return draw.uniform(-most, most) * shell.crooked

    wall, front_y, main = shell.wall, shell.front, shell.main
    high = wall + 0.02
    for side in (-1, 1):
        half = shell.half(side)
        top = shell.ridge - half
        for y in (front_y, -front_y):
            house.beam("timber", (side * half + off(0.03), y, 0.30), (side * half + off(0.03), y, top + 0.05), 0.24)
            if half > main + 0.3:
                house.beam("timber", (side * main, y, 0.30), (side * main + off(0.03), y, high), 0.18)
    for y in (front_y, -front_y):
        front = math.copysign(1.0, y)
        out = y + front * 0.03
        house.beam("timber", (-main - 0.14, out, high + off(0.05)), (main + 0.14, out, high + off(0.05)), 0.22)
        low, top = Vector((off(0.05), out, wall)), Vector((off(0.03), out, shell.ridge - 0.12))
        opening = next(((a, b) for side, _, a, b in openings if side == 0 and y == front_y), None)
        for a, b in [(opening[1], top.z)] if opening else [(wall, top.z)]:
            ends = [low.lerp(top, (z - wall) / (top.z - wall)) for z in (a, b)]
            house.beam("timber", tuple(ends[0]), tuple(ends[1]), 0.18)
        for side in (-1, 1):
            reach = main * 0.61
            if frame == "crossed":
                a = (side * reach, out, wall + 0.08)
                house.beam("timber", a, (side * 0.10, out, wall + 0.92 + off(0.06)), 0.13)
                level = wall + 0.95
                span = shell.ridge - level - 0.12
                inner = side * 0.42 if opening and opening[0] < level < opening[1] else 0.0
                house.beam("timber", (inner, out + 0.01, level), (side * span, out + 0.01, level + off(0.04)), 0.13)
            elif frame == "braced":
                a = (side * reach + off(0.06), out, wall + 0.08)
                house.beam("timber", a, (side * 0.09, out, shell.ridge - 0.72 + off(0.08)), 0.14)
            # Upright studs beside the door, and a brace into each corner.
            stud = (side * (door - 0.02) + off(0.03), out + 0.02, 0.32)
            house.beam("timber", stud, (side * (door + 0.02), out + 0.02, high), 0.15)
            if frame != "plain" and (side in corners or y > 0):
                brace = (side * (main - 0.08), out + 0.02, 1.25 + off(0.1))
                house.beam("timber", brace, (side * (main * 0.60), out + 0.02, wall - 0.06), 0.12)
        joints = [(-main, high), (main, high), (-door, high), (door, high)]
        if not opening:
            joints.append((0.0, wall + 0.24))
        for x, z in joints:
            for dx, dz in ((-0.05, 0.03), (0.05, -0.04)):
                peg = Matrix.Translation((x + dx, out + front * 0.105, z + dz)) @ Matrix.Rotation(math.pi / 2, 4, "X")
                house.add(kit.turned([(0.026, -0.03), (0.024, 0.03)], 6), "dark_wood", peg, lods=(0,))
    for side in (-1, 1):
        half = shell.half(side)
        top = shell.ridge - half
        out = side * (half + 0.02)
        plate = top - 0.12
        house.beam("timber", (out, front_y, plate + off(0.04)), (out, -front_y, plate + off(0.04)), 0.2)
        for y in (-door, door) if side == side_door else (0.0,):
            foot, head = Vector((out, y + off(0.05), 0.3)), Vector((out, y + off(0.05), top - 0.1))
            stretch = [(0.3, head.z)]
            for where, along, a, b in openings:
                if where == side and abs(along - y) < 0.3:
                    stretch = [(0.3, a), (b, head.z)]
            for a, b in stretch:
                ends = [foot.lerp(head, (z - 0.3) / (head.z - 0.3)) for z in (a, b)]
                house.beam("timber", tuple(ends[0]), tuple(ends[1]), 0.17)
        # Rafter ends poke out under the eaves.
        count = max(3, round(shell.depth / 0.72))
        for i in range(count):
            y = front_y + 0.25 + i * (shell.depth - 0.5) / (count - 1)
            start = (side * (half - 0.15), y, top + 0.02)
            end = (side * (half + 0.30), y + off(0.03), top - 0.40 + off(0.02))
            house.beam("timber", start, end, 0.11, 0.03, lods=(0,))


def hole(house: kit.Building, shell: Shell, x: float, z: float, size: float = 1.0) -> None:
    """Where the plaster fell off in lumps and the stones show, right up to the broken edge."""
    draw = house.random
    spot = Matrix.Translation((x, shell.front, z)) @ Matrix.Scale(size, 4)
    count = 22
    outline = []
    for i in range(count):
        # Bites of plaster: long uneven waves with a sharp corner here and there.
        angle = math.tau * i / count
        far = 1.0 + 0.16 * math.sin(angle * 2 + 1.0) + 0.10 * math.sin(angle * 5) + draw.uniform(-0.13, 0.13)
        outline.append((0.40 * far * math.cos(angle), 0.31 * far * math.sin(angle)))
    house.add(kit.layered(outline, [(1.0, 0.003)], True), "stone-deep", spot.copy(), tone=0.8, closed=False)
    lip = [(1.06, 0.0), (1.02, 0.016), (0.985, 0.003)]
    house.add(kit.layered(outline, lip, False), "wall_shaded-light", spot.copy(), tone=0.6, closed=False, lods=(0,))
    for row in range(4):
        level = -0.34 + row * 0.165
        at = -0.46 + draw.uniform(0.0, 0.1)
        while at < 0.44:
            width = draw.uniform(0.17, 0.32)
            middle = (at + width / 2, level + 0.08)
            at += width + 0.014
            # Stones under the plaster stay under it, but the last one touches the edge.
            if (middle[0] / 0.40) ** 2 + (middle[1] / 0.31) ** 2 > 1.05:
                continue
            place = spot @ Matrix.Translation((middle[0], 0.026, level))
            stone = kit.rounded((width, 0.07, draw.uniform(0.145, 0.162)), 0.022, 1.0)
            house.add(stone, draw.choice(["stone", "stone-light", "stone-dark"]), place, lods=(0,))


def patch(house: kit.Building, shell: Shell, x: float, z: float) -> None:
    outline = kit.ragged(house.random, 0.25, 0.22, 11, 0.13)
    steps_in = [(1.0, 0.0), (0.95, 0.014), (0.80, 0.018)]
    at = Matrix.Translation((x, shell.front, z))
    house.add(kit.layered(outline, steps_in, True), "wall_shaded-light", at, closed=False)


def crack(house: kit.Building, shell: Shell, x: float, z: float, length: float) -> None:
    """A thin dark line that starts wide, wanders down and runs out, sometimes with a branch."""
    draw = house.random
    points, way = [(x, z)], draw.choice((-1, 1))
    while length > 0:
        step = draw.uniform(0.10, 0.17)
        x, z = x + way * draw.uniform(0.03, 0.10), z - step
        points.append((x, z))
        way, length = -way, length - step
    house.add(_cut(points, shell.front - 0.007), "wall_shaded-deep", closed=False, tone=0.4, lods=(0,))
    if len(points) > 3:
        a = points[1]
        branch = [a, (a[0] - way * 0.12, a[1] - 0.07), (a[0] - way * 0.18, a[1] - 0.17)]
        house.add(_cut(branch, shell.front - 0.007), "wall_shaded-deep", closed=False, tone=0.4, lods=(0,))


def _cut(points: list[tuple[float, float]], y: float) -> bmesh.types.BMesh:
    part = bmesh.new()
    pairs = []
    for i, (x, z) in enumerate(points):
        wide = 0.011 * (1.0 - i / (len(points) - 1)) + 0.0015
        a, b = points[max(i - 1, 0)], points[min(i + 1, len(points) - 1)]
        way = Vector((b[0] - a[0], 0.0, b[1] - a[1])).normalized()
        side = Vector((-way.z, 0.0, way.x)) * wide
        middle = Vector((x, y, z))
        pairs.append((part.verts.new(middle - side), part.verts.new(middle + side)))
    for a, b in zip(pairs, pairs[1:], strict=False):
        part.faces.new((a[0], b[0], b[1], a[1]))
    part.normal_update()
    if part.faces[:][0].normal.y > 0:
        bmesh.ops.reverse_faces(part, faces=part.faces[:])
    return part


def door(house: kit.Building, shell: Shell, paint: str = "clothes_cool", wide: float = 0.80, tall: float = 1.5) -> None:
    """An arched plank door in a heavy frame."""
    draw = house.random
    y0 = shell.front
    lean = Matrix.Rotation(math.radians(draw.uniform(-1.6, 1.6) * shell.crooked), 4, "Y")
    at = Matrix.Translation((0.0, y0, 0.16)) @ lean
    frame = kit.extruded(kit.arch(wide + 0.34, tall + 0.20, 0.42), 0.24, 0.05)
    house.add(frame, "timber", at.copy(), lods=(0, 1, 2))
    gap = kit.extruded(kit.arch(wide + 0.02, tall + 0.02, 0.29, 8), 0.28, 0.02)
    house.add(gap, paint + "-deep", at.copy(), lods=(0,))
    rise, half = 0.28, wide / 2
    count = max(3, round(wide / 0.2))
    edges = [-half + wide * i / count + (draw.uniform(-0.015, 0.015) if 0 < i < count else 0) for i in range(count + 1)]
    for left, right in zip(edges, edges[1:], strict=False):
        left, right = left + 0.008, right - 0.008
        top = []
        for i in range(4):
            x = right + (left - right) * i / 3
            top.append((x, tall - rise + rise * math.sqrt(max(1 - (x / half) ** 2, 0.0))))
        plank = kit.extruded([(left, 0.02), (right, 0.02), *top], 0.34 + draw.uniform(0, 0.03), 0.022)
        house.add(plank, paint, at.copy(), lods=(0, 1, 2))
    y = y0 - 0.185
    for z in (0.35 * tall, 0.85 * tall):
        # Iron straps, thick at the hinge and round at the tip.
        house.block("stone-deep", (wide * 0.75, 0.045, 0.075), (-wide * 0.12, y, z), (0, 0, 0), 0.018, lods=(0, 1))
        tip = Matrix.Translation((wide * 0.27, y + 0.01, z + 0.037))
        house.add(kit.blob(0.062, 1.0, 0.0, 1), "stone-deep", tip, lods=(0,))
        for x in (-0.40, -0.15, 0.10):
            nail = Matrix.Translation((x * wide, y - 0.025, z + 0.037))
            house.add(kit.blob(0.02, 1.0, 0.0, 1), "stone", nail, lods=(0,))
    ring = []
    for i in range(11):
        a = math.tau * i / 10
        ring.append(Vector((wide * 0.35 + 0.052 * math.sin(a), y - 0.03, 0.6 * tall + 0.06 * math.cos(a))))
    house.add(kit.tube(ring, [0.014] * len(ring), 5), "stone-deep", lods=(0,))
    house.block("stone-deep", (0.09, 0.05, 0.15), (wide * 0.35, y + 0.01, 0.59 * tall), (0, 0, 0), 0.02, lods=(0,))
    house.spot("door", (0.0, y0 - 0.65, 0.0))


def step(house: kit.Building, shell: Shell, wide: float = 1.30) -> None:
    """A big flat stone, worn where everybody treads."""
    slab = kit.rounded((wide, 0.52, 0.24), 0.08, 0.95)
    for vert in slab.verts:
        if vert.co.z > 0.1:
            vert.co.z -= 0.05 * math.exp(-((vert.co.x / 0.28) ** 2))
    turn = Matrix.Rotation(0.03, 4, "Z")
    house.add(slab, "stone-light", Matrix.Translation((0.02, shell.front - 0.17, -0.07)) @ turn, lods=(0, 1))


def lantern(house: kit.Building, shell: Shell, x: float = 0.80, z: float = 1.42) -> None:
    y0 = shell.front
    y = y0 - 0.30
    house.beam("stone-deep", (x, y0, z + 0.30), (x, y - 0.03, z + 0.33), 0.04, 0.012, lods=(0,))
    house.beam("stone-deep", (x, y0, z + 0.12), (x, y + 0.13, z + 0.31), 0.03, 0.01, lods=(0,))
    house.block("lamplight", (0.12, 0.12, 0.19), (x, y, z + 0.01), (0, 0, 0), 0.02, lods=(0, 1, 2))
    for dx in (-0.065, 0.065):
        for dy in (-0.065, 0.065):
            post = (x + dx, y + dy, z)
            house.beam("stone-deep", post, (x + dx, y + dy, z + 0.21), 0.022, 0.006, lods=(0,))
    house.block("stone-deep", (0.17, 0.17, 0.03), (x, y, z - 0.01), (0, 0, 0), 0.01, lods=(0,))
    house.block("stone-deep", (0.19, 0.19, 0.08), (x, y, z + 0.20), (0, 0, 0), 0.02, 0.45, lods=(0, 1))
    house.spot("light", (x, y - 0.12, z + 0.08))


def window_place(shell: Shell, side: int, along: float, z: float) -> Matrix:
    """The middle of a window's sill, with +x out of the wall."""
    if side == 0:
        return Matrix.Translation((along, shell.front, z)) @ Matrix.Rotation(-math.pi / 2, 4, "Z")
    turn = 0.0 if side > 0 else math.pi
    return Matrix.Translation((side * shell.half(side), along, z)) @ Matrix.Rotation(turn, 4, "Z")


def front_of(shell: Shell) -> Shell:
    """For a long house, whose door is in the side: that side as if it was the front."""
    return replace(shell, depth=shell.right * 2)


def window(
    house: kit.Building,
    shell: Shell,
    side: int,
    along: float,
    z: float,
    size: float,
    shutters: str = "clothes_cool",
    flowers: bool = True,
) -> None:
    """A window with panes, shutters and maybe a flower box. `side` is -1 or 1 for the
    sides, and 0 for the front, where `along` is x instead of y."""
    draw = house.random
    tilt = draw.uniform(-2.5, 2.5) * shell.crooked
    base = window_place(shell, side, along, z) @ Matrix.Rotation(math.radians(tilt), 4, "X")

    def block(paint, dims, at, bevel, spin=(0.0, 0.0), lods=(0, 1)):
        turn = Matrix.Rotation(math.radians(spin[1]), 4, "Z") @ Matrix.Rotation(math.radians(spin[0]), 4, "X")
        house.box(paint, dims, base @ Matrix.Translation(at) @ turn, bevel, lods=lods)

    block("dark_wood", (0.16, size - 0.04, size - 0.04), (0, 0, 0.02), 0.03, lods=(0,))
    for end in (-1, 1):
        block("timber", (0.22, 0.12, size), (0, end * (size / 2 - 0.06), 0), 0.03)
    block("timber", (0.24, size + 0.14, 0.13), (0, 0, size - 0.10), 0.03)
    pane = size / 2 - 0.13
    for dy in (-1, 1):
        for dz in (0, 1):
            at = (0.02, dy * (pane / 2 + 0.022), 0.10 + dz * (pane + 0.044))
            block("lamplight", (0.18, pane, pane), at, 0.02, lods=(0,))
    block("lamplight", (0.17, size - 0.2, size - 0.2), (0.02, 0, 0.1), 0.02, lods=(1, 2))
    block("timber", (0.32, size + 0.22, 0.09), (0.03, 0, -0.06), 0.03)
    # Shutters of two planks and two battens. One of them hangs a bit loose.
    for end in (-1, 1):
        loose = (draw.uniform(2.0, 7.0) if end > 0 else 0.0) * shell.crooked
        middle = end * (size / 2 + 0.19)
        for part in (-1, 1):
            at = (0.05, middle + part * 0.081, 0.02)
            block(shutters, (0.06, 0.153, size - 0.06), at, 0.02, (loose, end * 6))
        for high in (0.16, size - 0.24):
            block(shutters + "-dark", (0.05, 0.28, 0.06), (0.09, middle, high), 0.015, (loose, end * 6), lods=(0,))
    if flowers:
        block("timber-light", (0.19, size - 0.06, 0.15), (0.20, 0, -0.03), 0.025)
        before = house.now
        house.part("flowers")
        count = int(size / 0.12)
        for i in range(count):
            at = Vector((0.20 + draw.uniform(-0.03, 0.04), -size / 2 + 0.11 + i * (size - 0.22) / (count - 1), 0.14))
            leaf = kit.blob(draw.uniform(0.08, 0.11), 0.8, 0.25, 1, i)
            house.add(leaf, "green", base @ Matrix.Translation(at), lods=(0, 1))
            for _ in range(3):
                petal = at + Vector((draw.uniform(-0.03, 0.08), draw.uniform(-0.07, 0.07), draw.uniform(0.05, 0.11)))
                paint = draw.choice(["clothes_warm", "clothes_warm", "snow", "lamplight"])
                bud = kit.blob(draw.uniform(0.028, 0.04), 0.8, 0.0, 0)
                house.add(bud, paint, base @ Matrix.Translation(petal), lods=(0,))
        house.part(before)
    house.spot("light", base @ Vector((0.55, 0.0, size / 2)))


def roof(house: kit.Building, shell: Shell, reach: float = 0.60) -> None:
    """Courses of straw bundles, each lying on the one below, and a thick cap on the ridge."""
    draw = house.random
    length = shell.depth + 0.95
    body = AGES[shell.age][1]
    for side in (-1, 1):
        eaves = shell.half(side) / SLOPE + reach
        place = Matrix.Translation(shell.on_roof(side, eaves / 2, 0.0, 0.0))
        place = place @ Matrix.Rotation(side * math.pi / 4, 4, "Y")
        house.box(body, (eaves - 0.04, length + 0.02, 0.20), place, 0.07, lods=(0, 1))
        house.box(AGES[shell.age][0][0], (eaves + 0.06, length + 0.10, 0.36), place, lods=(2,))
    _straw(house, shell, 0, 0.185, 0.54, 1.12, reach)
    _straw(house, shell, 1, 0.27, 1.15, 1.7, reach)
    top = []
    for i in range(-3, 4):
        top.append(Vector((0, i * length / 6, shell.ridge + 0.42 + draw.uniform(-0.02, 0.02))))
    radii = [0.10] + [draw.uniform(0.14, 0.17) for _ in top[1:-1]] + [0.10]
    house.add(kit.tube(top, radii, 6), AGES[shell.age][0][0], tone=0.6, lods=(0, 1))
    house.add(kit.tube(top[::3], [0.2] * 3, 5), AGES[shell.age][0][0], tone=0.6, lods=(2,))
    up = 0.475
    for side in (-1, 1):
        for down in (0.08, 0.40):
            rod = [shell.on_roof(side, down, up, -length / 2 + 0.2 + i * (length - 0.4) / 6) for i in range(7)]
            house.add(kit.tube(rod, [0.022] * 7, 4), "timber-light", lods=(0, 1))
        crosses = round(length / 0.45)
        for i in range(crosses):
            y = -length / 2 + 0.25 + i * (length - 0.5) / crosses
            for a, b in ((0.08, 0.40), (0.40, 0.08)):
                wide = (length - 0.5) / crosses
                rod = [shell.on_roof(side, a, up + 0.012, y), shell.on_roof(side, b, up + 0.012, y + wide)]
                house.add(kit.tube(rod, [0.016, 0.016], 4), "timber-light", lods=(0,))


def moss(house: kit.Building, shell: Shell, count: int, size: float = 1.0) -> None:
    """Cushions of moss, mostly on the side the sun doesn't reach."""
    draw = house.random
    length = shell.depth + 0.95
    for i in range(count):
        if i % 8 == 0:
            side = 1 if i == 8 else -1
            middle = (draw.uniform(1.0, shell.half(side) / SLOPE), draw.uniform(-length * 0.38, length * 0.38))
        at = shell.on_roof(side, middle[0] + draw.gauss(0, 0.17), 0.31, middle[1] + draw.gauss(0, 0.26))
        turn = Matrix.Rotation(side * math.pi / 4, 4, "Y")
        cushion = kit.blob(size * draw.uniform(0.08, 0.17), 0.45, 0.3, 1, i * 1.7)
        paint = draw.choice(["green", "green-dark", "green-light"])
        if shell.covered and shell.covered(at):
            continue
        house.add(cushion, paint, Matrix.Translation(at) @ turn, lods=(0, 1) if i % 3 == 0 else (0,))


def _straw(house: kit.Building, shell: Shell, level: int, gap: float, course: float, fat: float, reach: float) -> None:
    """All the straw for one level of detail: `gap` between bundles, `course` between rows."""
    draw = random.Random(house.random.random())
    straw = kit.Straw(draw, AGES[shell.age][0], blunt=0.86 if level == 0 else 0.30)
    length = shell.depth + 0.95
    spots = []
    if shell.age == "old" and shell.depth > 2.0:
        where = random.Random(round(shell.crooked * 1000))
        spots = [
            shell.on_roof(side, where.uniform(1.2, 2.6), 0.1, where.uniform(-0.3, 0.3) * length) for side in (-1, 1)
        ]
        if shell.open_side:
            # Not beside a dormer: there the straw is all from the same year.
            spots = [spot for spot in spots if spot.x * shell.open_side < 0]

    def lay(root: Vector, tip: Vector, *how, **more) -> None:
        if shell.covered and shell.covered(tip):
            return
        near = min(((tip - spot).length for spot in spots), default=9.0)
        straw.bundle(root, tip, *how, paint=draw.choice(MENDED) if near < 0.6 else "", **more)

    count = round(length / gap)
    for side in (-1, 1):
        out = Vector((side * SLOPE, 0.0, SLOPE))
        eaves = shell.half(side) / SLOPE + reach + 0.02
        courses = [(eaves + 0.16, 0.10)] if level == 0 else []
        while eaves > 0.7:
            courses.append((eaves, 0.15 + 0.01 * len(courses)))
            eaves -= course
        for row, (end, up) in enumerate(courses):
            fringe = level == 0 and row < 2
            for i in range(count):
                y = (i + 0.5 + draw.uniform(-0.35, 0.35)) / count * length - length / 2
                hang, sway = draw.uniform(-0.10, 0.13), draw.uniform(-0.07, 0.07)
                thick = draw.uniform(0.18, 0.27) if fringe else draw.uniform(0.13, 0.20)
                # The eaves hang over a little, like a fringe.
                tip = shell.on_roof(side, end + hang, up - (0.10 if fringe else 0.0), y + sway)
                root = shell.on_roof(side, end - course * 1.65, up - 0.08, y)
                lay(root, tip, out, draw.uniform(0.18, 0.26) * fat, thick)
        # The gable ends: bundles that turn outward over the wall.
        ends = round((shell.half(side) / SLOPE + reach) / (gap * 1.08))
        for front in (-1, 1):
            for i in range(ends):
                down = 0.12 + i * gap * 1.08 + draw.uniform(-0.05, 0.05)
                root = shell.on_roof(side, down - 0.62, 0.24, front * (length / 2 - 0.50))
                tip = shell.on_roof(side, down + 0.26, 0.10, front * (length / 2 + draw.uniform(-0.02, 0.14)))
                lay(root, tip, out, draw.uniform(0.16, 0.22) * fat, draw.uniform(0.11, 0.17), under=True)
        # The cap over the ridge.
        for i in range(count):
            y = (i + 0.5 + draw.uniform(-0.3, 0.3)) / count * length - length / 2
            tip = shell.on_roof(side, 0.66 + draw.uniform(-0.05, 0.07), 0.33, y + draw.uniform(-0.03, 0.03))
            root = shell.on_roof(side, -0.28, 0.33, y)
            last = i in (0, 1, count - 2, count - 1)
            lay(root, tip, out, 0.21 * fat, draw.uniform(0.10, 0.14), under=last)
        # Loose straws that slipped out.
        for i in range(60 if level == 0 and shell.depth > 2.0 else 0):
            end, up = courses[1 + i % (len(courses) - 1)] if i < 30 else courses[0]
            y = draw.uniform(-length / 2 + 0.1, length / 2 - 0.1)
            a = shell.on_roof(side, end - 0.12, up + 0.10, y)
            lift, drift = draw.uniform(-0.04, 0.16), draw.uniform(-0.1, 0.1)
            b = shell.on_roof(side, end + draw.uniform(0.14, 0.30), up + lift, y + drift)
            if shell.covered and shell.covered(b):
                continue
            strand = kit.tube([a, b], [0.011, 0.003], 3)
            house.add(strand, draw.choice(AGES[shell.age][0]), lods=(0,))
    straw.add_to(house, lods=(level,))


def chimney(
    house: kit.Building,
    shell: Shell,
    x: float,
    y: float,
    lean: float = 1.0,
    wide: float = 0.92,
    foot: float | None = None,
    above: float = 0.95,
    course: float = 0.24,
) -> None:
    """Stacked stones with a clay pot, standing through the roof, or on the
    ground if `foot` says so. `course` is about how high a stone is."""
    draw = house.random
    foot = shell.ridge - abs(x) - 0.75 if foot is None else foot
    top = shell.ridge + above - foot
    at = Matrix.Translation((x, y, foot)) @ Matrix.Rotation(math.radians(8.0 * lean * shell.crooked), 4, "Y")
    at = at @ Matrix.Rotation(math.radians(-5.0 * shell.crooked * min(lean, 1.0)), 4, "X")
    core = kit.rounded((wide * 0.72, wide * 0.72, top), 0.05, 0.86)
    house.add(core, "stone-deep", at.copy(), lods=(0,))
    house.box("stone", (wide, wide, top), at.copy(), taper=0.80, lods=(1, 2))
    high = 0.0
    while high < top - 0.06:
        tall = course + draw.uniform(-0.05, 0.05)
        now = wide * (1.0 - 0.20 * high / top) + draw.uniform(-0.04, 0.04) * shell.crooked
        # A ring of stones, with the joints in a new place in every course.
        for quarter in range(4):
            turn = Matrix.Rotation(quarter * math.pi / 2, 4, "Z")
            split = draw.uniform(-0.16, 0.16)
            for left, right in ((-now / 2, split * now / wide), (split * now / wide, now / 2 - 0.2 * now / wide)):
                stone = kit.rounded((right - left - 0.012, 0.22, tall - 0.012), 0.045, 1.0)
                slip = Vector(((left + right) / 2, -now / 2 + 0.11 + draw.uniform(-0.02, 0.02), high))
                paint = draw.choice(["stone", "stone", "stone-light", "stone-dark"])
                house.add(stone, paint, at @ turn @ Matrix.Translation(slip), lods=(0,))
        high += tall
    for i in range(4):
        turn = Matrix.Rotation(i * math.pi / 2 + 0.03, 4, "Z")
        slab = (wide * 0.67, wide * 0.57, 0.15)
        corner = Matrix.Translation((-wide * 0.25, -wide * 0.29, high))
        house.box("stone-light", slab, at @ turn @ corner, 0.055, lods=(0, 1, 2) if i % 2 == 0 else (0, 1))
    pot = [(0.21, 0.0), (0.165, 0.08), (0.15, 0.34), (0.19, 0.38), (0.185, 0.45)]
    # It stands against the sky, so it's never thinned out close by: it became a flat triangle.
    was, house.keep = house.keep, True
    house.add(kit.turned(pot, 8), "clay", at @ Matrix.Translation((0.02, 0, high + 0.13)), lods=(0, 1))
    house.keep = was
    house.add(kit.turned(pot, 8), "clay", at @ Matrix.Translation((0.02, 0, high + 0.13)), tone=0.5, lods=(2,))
    house.spot("smoke", at @ Vector((0.02, 0.0, high + 0.62)))

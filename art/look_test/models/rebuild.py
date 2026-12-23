"""A straw roof on its way to tiles, as a model that lies over the house: `house_rebuild_03` over
`house_03`, at the same place and with the same turn. The family lives in it meanwhile, so one half
of the roof changes from the eaves up, and what's needed stands beside it. Only one of its states
shows: `begun` when the first straw is off, `half`, and `nearly` with one half almost done.

blender --background --factory-startup --python models/rebuild.py -- <folder> [first] [last]
"""

import math
import random
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import fine
import house as homes
import kit
import places
import shell as parts

BUDGET = {"begun": (5900, 1450, 390), "half": (5900, 1450, 390), "nearly": (5900, 1450, 390)}

# The straw reaches this far past the wall, and past each gable.
REACH, OVER = 0.66, 0.60
# How far out from the roof's slope the new one lies, so no straw comes through.
UP = 0.47
# How far the tiles and the bare laths above them reach up from the eaves, as a share of what's
# done, and how much of the tiles and of the old straw lies beside the house.
STATES = {"begun": (0.0, 0.42, 1.0, 0.45), "half": (0.45, 0.72, 0.6, 0.75), "nearly": (0.90, 1.0, 0.2, 1.0)}


def work_side(own: dict) -> int:
    """The half of the roof without the dormer and, if there's a choice, without the chimney."""
    if own["shape"] == "long":
        return -1  # the door is on the other one
    if own["shape"] == "tall":
        return -own["side"]
    return -1 if own["chimney"][0] > 0 else 1


class Slope:
    """The half of the roof they work on. `at` is a point on it: how far up from the eaves, how far
    along the house and how far out."""

    def __init__(self, own: dict):
        self.shell = own["shell"]
        self.side = work_side(own)
        self.eaves = self.shell.half(self.side) / parts.SLOPE + REACH
        # Up to the cap on the ridge, or to the chimney where it stands on this side.
        x = own["chimney"][0] * self.side
        self.long = self.eaves - (max(0.98, (x + 0.42) / parts.SLOPE) if x > 0 else 0.98)
        self.wide = self.shell.depth + 2 * OVER

    def at(self, up: float, along: float, out: float = 0.0) -> Vector:
        return self.shell.on_roof(self.side, self.eaves - up, UP + out, along)

    @property
    def out(self) -> Vector:
        return Vector((self.side, 0, 1)).normalized()


def sheet(
    house: kit.Building, slope: Slope, low: float, high: float, thick: float, paint: str, out: float, ends=None
) -> None:
    """A slab on the slope, in as many pieces along the house as it takes to sag like the roof.
    `ends` is from where to where along the house, or all of it."""
    start, stop = ends or (-slope.wide / 2, slope.wide / 2)
    for lods, pieces in (((0, 1), 1 if ends else 6), ((2,), 1 if ends else 2)):
        part = kit.bmesh.new()
        rings = []
        for i in range(pieces + 1):
            y = start + (stop - start) * i / pieces
            corners = ((low, out - thick), (low, out), (high, out), (high, out - thick))
            rings.append([part.verts.new(slope.at(up, y, far)) for up, far in corners])
        for a, b in zip(rings, rings[1:], strict=False):
            for k in range(4):
                j = (k + 1) % 4
                part.faces.new((a[k], a[j], b[j], b[k]))
        part.faces.new(rings[0][::-1])
        part.faces.new(rings[-1])
        kit.bmesh.ops.recalc_face_normals(part, faces=part.faces)
        house.add(part, paint, tone=0.4, lods=lods)


def new_roof(house: kit.Building, slope: Slope, tiles: float, laths: float) -> None:
    """Tiles from the eaves up, then the bare laths, and the edge of the straw above them."""
    draw, wide = house.random, slope.wide
    done, bare = slope.long * tiles, slope.long * laths
    sheet(house, slope, 0.0, bare, 0.42, "dark_wood-deep", -0.03)
    if done:
        start = fine.slope_of(slope.shell, slope.side, slope.eaves + 0.03, UP - 0.02)
        fine.tiled(house, start, wide + 0.10, done)
        sheet(house, slope, 0.0, done - 0.03, 0.10, fine.TILES[0], -0.005)
    # A board along the eaves and one up each gable hide how thick the straw was.
    line = [slope.at(-0.02, -wide / 2 + wide * i / 6, -0.15) for i in range(7)]
    for a, b in zip(line, line[1:], strict=False):
        house.beam("timber", tuple(a), tuple(b), 0.11, 0.0, lods=(0, 1))
    for end in (-1, 1):
        edge = sorted((end * (wide / 2 - 0.04), end * (wide / 2 + 0.09)))
        sheet(house, slope, -0.05, bare + 0.02, 0.32, "timber", -0.02, edge)
    if bare - done > 0.12:
        for i in range(8):
            y = -wide / 2 + wide * (i + 0.5) / 8
            house.beam(
                "timber", tuple(slope.at(done, y, -0.03)), tuple(slope.at(bare, y, -0.03)), 0.075, 0.0, lods=(0, 1)
            )
        for i in range(max(round((bare - done) / 0.28), 1)):
            up = done + 0.16 + i * 0.28
            if up > bare - 0.04:
                break
            for k in range(3):
                a, b = (-wide / 2 + wide * (k + j) / 3 for j in (0, 1.02))
                rod = [slope.at(up, a, 0.025), slope.at(up + draw.uniform(-0.02, 0.02), (a + b) / 2, 0.025)]
                rod.append(slope.at(up, min(b, wide / 2), 0.025))
                house.add(kit.tube(rod, [0.024] * 3, 4), "timber-light", lods=(0, 1) if i % 2 == 0 else (0,))
    # The straw that's left hangs over the top one.
    for level, gap in ((0, 0.13), (1, 0.42)):
        straw = kit.Straw(random.Random(7), ("roof-dark", "roof", "roof", "roof-straw"))
        for i in range(round(wide / gap)):
            y = -wide / 2 + (i + 0.5) * gap
            hang, sway = straw.draw.uniform(-0.02, 0.30), straw.draw.uniform(-0.09, 0.09)
            tip = slope.at(bare - hang, y + sway, 0.03 + 0.03 * (i % 2))
            straw.bundle(slope.at(bare + 0.42, y, -0.12), tip, slope.out, gap * straw.draw.uniform(1.2, 1.9), 0.10)
        straw.add_to(house, lods=(level,))


def ladder(house: kit.Building, slope: Slope, y: float, most: float) -> None:
    """From the ground over the eaves, so a hand has something to hold on to. Its foot stands
    `most` from the middle of the house at the farthest."""
    edge = slope.at(0.0, y, 0.10)
    foot = Vector((slope.side * min(abs(edge.x) + 0.52, most), y, 0.0))
    top = edge + (edge - foot).normalized() * 0.62
    for dy in (-0.18, 0.18):
        house.beam("timber-light", tuple(foot + Vector((0, dy, -0.05))), tuple(top + Vector((0, dy, 0))), 0.060, 0.018)
    count = round((top - foot).length / 0.25)
    for i in range(1, count):
        rung = foot.lerp(top, i / count)
        a, b = rung - Vector((0, 0.21, 0)), rung + Vector((0, 0.21, 0))
        house.add(kit.tube([a, b], [0.022] * 2, 5), "path-dark", lods=(0, 1))


def stack(house: kit.Building, at: Matrix, share: float) -> None:
    """New tiles on two beams, row on row, with a few that lean against them."""
    draw = house.random
    for x in (-0.36, 0.36):
        house.beam("timber", tuple(at @ Vector((x, -0.34, 0.04))), tuple(at @ Vector((x, 0.34, 0.04))), 0.085, 0.01)
    most = 9
    for column in range(4):
        for row in range(2):
            high = max(round(most * share * draw.uniform(0.82, 1.12)) - (2 if column == 3 else 0), 0)
            x, y = (column - 1.5) * 0.27, (row - 0.5) * 0.36
            for k in range(high):
                slip = Matrix.Translation(
                    (x + draw.uniform(-0.01, 0.01), y + draw.uniform(-0.012, 0.012), 0.11 + k * 0.047)
                )
                turn = Matrix.Rotation(draw.uniform(-0.05, 0.05), 4, "Z")
                size = (0.25, 0.34, 0.040)
                house.box(draw.choice(fine.TILES), size, at @ slip @ turn, 0.0, lods=(0,))
            if high:
                block = Matrix.Translation((x, y, 0.088 + high * 0.0235))
                house.box(
                    fine.TILES[(column + row) % 2 * 10], (0.255, 0.345, high * 0.047), at @ block, 0.0, lods=(1, 2)
                )
    for i in range(3):
        lean = Matrix.Translation((0.66 + i * 0.05, -0.22 + i * 0.2, 0.0)) @ Matrix.Rotation(-0.34, 4, "Y")
        lean = lean @ Matrix.Rotation(math.pi / 2, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "X")
        house.box(
            draw.choice(fine.TILES), (0.25, 0.36, 0.042), at @ lean @ Matrix.Translation((0, 0.18, 0)), 0.0, lods=(0,)
        )


def old_straw(house: kit.Building, at: Vector, size: float) -> None:
    """What came off the roof: grey straw in a heap, thrown down any way."""
    house.add(kit.blob(0.52 * size, 0.62, 0.12, 1, 2.0), "roof-deep", Matrix.Translation(at), lods=(0, 1, 2))
    for level, count in ((0, 46), (1, 14)):
        straw = kit.Straw(random.Random(11), ("roof-dark", "roof-deep", "path-dark", "roof"))
        draw = straw.draw
        for i in range(count):
            angle, low = i * 2.4, i / count
            way = Vector((math.cos(angle), math.sin(angle), 0))
            root = at + way * size * 0.42 * low + Vector((0, 0, size * (0.38 - 0.22 * low)))
            tip = at + way * size * (0.36 + 0.42 * low) + Vector((0, 0, max(size * (0.26 - 0.26 * low), 0.02)))
            tip += Vector((-way.y, way.x, 0)) * draw.uniform(-0.22, 0.22) * size
            out = (way * 0.6 + Vector((0, 0, 1))).normalized()
            straw.bundle(root, tip, out, 0.20 * (1 if level == 0 else 1.8), 0.09)
        straw.add_to(house, lods=(level,))
    for i in range(12):
        angle, far = i * 1.9, house.random.uniform(0.70, 0.92) * size
        a = at + Vector((math.cos(angle) * far, math.sin(angle) * far, 0.012))
        b = a + Vector((math.cos(angle * 3.1), math.sin(angle * 3.1), 0)) * 0.24
        house.add(kit.tube([a, b], [0.010, 0.004], 3), "roof", lods=(0,))


def bundle_of_laths(house: kit.Building, at: Matrix, count: int) -> None:
    for i in range(count):
        row = i // 4
        y, z = (i % 4 - 1.5) * 0.062 + (row % 2) * 0.03, 0.045 + row * 0.052
        ends = [at @ Vector((x + house.random.uniform(-0.05, 0.05), y, z)) for x in (-0.78, 0.78)]
        house.beam("timber-light", tuple(ends[0]), tuple(ends[1]), 0.046, 0.0, lods=(0, 1) if i % 2 == 0 else (0,))


def free_along(own: dict, side: int) -> list[float]:
    """Places along the wall, those farthest from its windows first."""
    windows = [along for each, along, _, _ in own["windows"] if each == side]
    far = own["shell"].depth / 2 - 0.35
    spots = [far * i / 8 for i in range(-8, 9)]
    return sorted(spots, key=lambda y: (-min([abs(y - each) for each in windows] or [1.0]), y))


def build(folder: str, number: int) -> None:
    own = homes.plan(number)
    own.setdefault("side", 1)
    slope = Slope(own)
    shell, side = slope.shell, slope.side
    house = kit.Building(
        "house_rebuild" if number == 1 else f"house_rebuild_{number:02}", seed=number * 67 + 5, part="begun"
    )
    rung = free_along(own, side)[0]
    # The pile goes where there's more room beside the ladder, the straw to the other end.
    way = -1 if rung > 0 else 1
    # Everything stays on the house's own ground, mostly under the eaves.
    wall = shell.half(side)
    most = wall + (2.92 if own["shape"] == "long" else 3.40) - (shell.left + shell.right) / 2
    for state, (tiles, laths, pile, straw) in STATES.items():
        house.part(state)
        house.random = random.Random(number * 101)
        new_roof(house, slope, tiles, laths)
        ladder(house, slope, rung, most)
        turn = Matrix.Rotation(math.pi / 2 + 0.08, 4, "Z")
        stack(house, Matrix.Translation((side * (wall + 0.48), rung + way * 1.12, 0)) @ turn, pile)
        size = 0.48 + 0.32 * straw
        old_straw(house, Vector((side * (most - size * 0.92), rung + way * 2.35, 0.0)), size)
        if laths < 1.0:
            lies = Matrix.Translation((side * (most - 0.16), rung + way * 1.22, 0)) @ Matrix.Rotation(1.5, 4, "Z")
            bundle_of_laths(house, lies, 11 if state == "begun" else 6)
        places.bucket(house, Matrix.Translation((side * (most - 0.3), rung - way * 0.46, 0.0)), full=False)
    house.finish(folder, homes.bend_of(own), BUDGET, drop=(0.02, 0.06))


if __name__ == "__main__":
    into = kit.start()
    given = [int(word) for word in sys.argv[sys.argv.index("--") + 2 :]]
    first = given[0] if given else 1
    for each in range(first, max(first, *given[1:2] or [1]) + 1):
        build(into, each)

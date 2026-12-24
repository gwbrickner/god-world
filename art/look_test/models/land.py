"""Worked land: a field with what grows on it, an animal pen, and a place where someone builds.

blender --background --factory-startup --python models/land.py -- <folder>
"""

import math
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit
import yard
from places import bucket

# The field inside its fence.
HALF = Vector((3.62, 2.62))
ROWS = 7


def put(x: float, y: float, z: float, turn: float = 0.0) -> Matrix:
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(turn), 4, "Z")


def soil(land: kit.Building, half: Vector, high: float, paint: str, lods=(0, 1, 2)) -> None:
    """A low bed of earth with an uneven edge."""
    draw = land.random
    part = bmesh.new()
    rim, top = [], []
    count = 36
    for i in range(count):
        angle = math.tau * i / count
        way = Vector((math.cos(angle), math.sin(angle)))
        # Between a box and an oval, like a bed that somebody dug by eye.
        far = 1.0 / max(abs(way.x) ** 5 + abs(way.y) ** 5, 1e-6) ** 0.2
        far *= draw.uniform(0.965, 1.0)
        rim.append(part.verts.new((way.x * far * half.x, way.y * far * half.y, -0.04)))
        top.append(part.verts.new((way.x * far * (half.x - 0.16), way.y * far * (half.y - 0.16), high)))
    for i in range(count):
        j = (i + 1) % count
        part.faces.new((rim[i], rim[j], top[j], top[i]))
    part.faces.new(top)
    land.add(part, paint, tone=0.4, lods=lods)


def bed(land: kit.Building, high: float, paint: str) -> None:
    """The field's earth: a straight-edged bed, dug along a line, that only wavers a little."""
    draw = land.random
    corners = [
        Vector((x, y, 0)) for x, y in ((-HALF.x, -HALF.y), (HALF.x, -HALF.y), (HALF.x, HALF.y), (-HALF.x, HALF.y))
    ]
    part = bmesh.new()
    rim, top = [], []
    for a, b in zip(corners, corners[1:] + corners[:1], strict=True):
        for i in range(9):
            at = a.lerp(b, i / 9)
            out = Vector(
                (
                    draw.uniform(-0.05, 0.02) * (1 if at.x > 0 else -1),
                    draw.uniform(-0.05, 0.02) * (1 if at.y > 0 else -1),
                    0,
                )
            )
            at += out
            rim.append(part.verts.new((at.x, at.y, -0.04)))
            top.append(part.verts.new((at.x - math.copysign(0.12, at.x), at.y - math.copysign(0.12, at.y), high)))
    for i in range(len(rim)):
        j = (i + 1) % len(rim)
        part.faces.new((rim[i], rim[j], top[j], top[i]))
    part.faces.new(top)
    land.add(part, paint, tone=0.4)


def row_end(y: float) -> float:
    """How far a row reaches along x."""
    return HALF.x - 0.26


def low_fence(land: kit.Building) -> None:
    """Knee-high: posts and one or two rails, with a way in at the front."""
    draw = land.random
    x, y = 3.92, 2.92
    lines = [
        ((-x, -y), (-0.75, -y), 2),
        ((0.75, -y), (x, -y), 2),
        ((x, -y), (x, y), 3),
        ((x, y), (-x, y), 4),
        ((-x, y), (-x, -y), 3),
    ]
    for (ax, ay), (bx, by), count in lines:
        a, b = Vector((ax, ay, 0)), Vector((bx, by, 0))
        posts = [a.lerp(b, i / count) for i in range(count + 1)]
        for post in posts if (ax, ay) in ((-x, -y), (0.75, -y)) else posts[1:]:
            size = (0.11, 0.11, draw.uniform(0.52, 0.60))
            tilt = (draw.uniform(-4, 4), draw.uniform(-4, 4), draw.uniform(0, 40))
            land.block("timber", size, (post.x, post.y, -0.06), tilt, 0.03, taper=0.86)
        for i, (p, q) in enumerate(zip(posts, posts[1:], strict=False)):
            over = (q - p).normalized() * 0.10
            for z in (0.20, 0.38):
                lift = draw.uniform(-0.03, 0.03)
                start_, end = p - over + Vector((0, 0, z + lift)), q + over + Vector((0, 0, z - lift))
                land.beam(
                    ("timber-light", "timber")[(i + round(z * 10)) % 2],
                    tuple(start_),
                    tuple(end),
                    0.055,
                    0.015,
                    (0, 1) if z < 0.3 else None,
                )


def ridges(land: kit.Building, high: float, paint: str) -> list[float]:
    """Ploughed rows along x. Returns where they are."""
    draw = land.random
    places = []
    for row in range(ROWS):
        y = (row - (ROWS - 1) / 2) * 0.74
        places.append(y)
        line = []
        for i in range(17):
            x = row_end(y) * (i / 8 - 1.0)
            line.append(Vector((x, y + draw.uniform(-0.05, 0.05), 0.03 + draw.uniform(-0.015, 0.015))))
        radii = [0.05] + [high * draw.uniform(0.92, 1.10) for _ in line[2:]] + [0.05]
        land.add(kit.tube(line, radii, 7), paint, tone=draw.uniform(0.35, 0.7), lods=(0, 1))
        far = [line[0], line[8], line[-1]]
        land.add(kit.tube(far, [high * 0.8, high, high * 0.8], 4), paint, tone=0.5, lods=(2,))
    return places


def leafy(land: kit.Building, at: Matrix, size: float, paint: str) -> None:
    """A young plant: a few bent leaves."""
    draw = land.random
    for k in range(4):
        angle = math.tau * k / 4 + draw.uniform(-0.3, 0.3)
        out = Vector((math.cos(angle), math.sin(angle), 0))
        line = [
            Vector((0, 0, 0)),
            out * 0.06 * size + Vector((0, 0, 0.13 * size)),
            out * 0.17 * size + Vector((0, 0, 0.17 * size)),
        ]
        land.add(kit.tube(line, [0.012 * size, 0.030 * size, 0.004], 4), paint, at, lods=(0,))


def wheat(land: kit.Building, at: Matrix) -> None:
    """A clump of ripe stalks that spread toward the top, with heavy heads."""
    draw = land.random
    tall = draw.uniform(0.50, 0.62)
    stalks = kit.turned([(0.07, 0.0), (0.12, tall * 0.7), (0.17, tall)], 5)
    land.add(stalks, draw.choice(["path-dark", "hair_1-dark"]), at, tone=draw.uniform(0.3, 0.7), lods=(0,))
    for k in range(4):
        angle = math.tau * k / 4 + draw.uniform(-0.5, 0.5)
        out = Vector((math.cos(angle), math.sin(angle), 0)) * draw.uniform(0.06, 0.16)
        head = kit.blob(0.052, 2.7, 0.0, 0)
        top = out + Vector((0, 0, tall + draw.uniform(0.04, 0.16)))
        lean = Matrix.Translation(top) @ Matrix.Rotation(0.3, 4, Vector((-out.y, out.x, 0)))
        land.add(head, draw.choice(["hair_1", "hair_1-light", "lamplight-dark"]), at @ lean, lods=(0,))


def rows_of(land: kit.Building, y: float, high: float, wide: float, paint: str, lods) -> None:
    """A whole row of plants as one lumpy shape, for the far levels."""
    draw = land.random
    line = [Vector((row_end(y) * (i / 4 - 1.0), y, high * 0.52)) for i in range(9)]
    radii = [wide * draw.uniform(0.85, 1.1) for _ in line]
    row = kit.tube(line, radii, 5)
    for vert in row.verts:
        vert.co.z = max((vert.co.z - high * 0.52) * high * 0.5 / wide + high * 0.52, 0.02)
    land.add(row, paint, tone=draw.uniform(0.4, 0.8), lods=lods)


def stubble(land: kit.Building, at: Matrix) -> None:
    """What the sickle leaves of a clump: a few short straws, cut off slanting."""
    draw = land.random
    for _ in range(4):
        out = put(draw.uniform(-0.07, 0.07), draw.uniform(-0.05, 0.05), 0.0, draw.uniform(0, 360))
        lean = Matrix.Rotation(math.radians(draw.uniform(4, 16)), 4, "X")
        straw = kit.turned([(0.020, 0.0), (0.016, draw.uniform(0.10, 0.17))], 4)
        paint = draw.choice(["path-dark", "hair_1-dark", "path"])
        land.add(straw, paint, at @ out @ lean, tone=draw.uniform(0.3, 0.8), lods=(0,))


def field(folder: str) -> None:
    """Eight by six metres with its fence. The first three parts are the stages it's built in.
    On the turned soil the game then shows one of the crops."""
    land = kit.Building("field", seed=41, part="cleared ground")
    draw = land.random
    # Flat, pale and stony, with weeds coming in.
    bed(land, 0.03, "timber-light")
    for _ in range(46):
        spot = put(draw.uniform(-3.3, 3.3), draw.uniform(-2.3, 2.3), 0.05)
        land.add(kit.blob(draw.uniform(0.06, 0.15), 0.5, 0.25, 1, draw.random() * 9), "timber", spot, lods=(0,))
    for _ in range(14):
        spot = put(draw.uniform(-3.3, 3.3), draw.uniform(-2.3, 2.3), 0.05)
        land.add(kit.blob(draw.uniform(0.05, 0.10), 0.6, 0.2, 1, draw.random() * 9), "stone", spot, lods=(0, 1))
        leafy(land, put(draw.uniform(-3.3, 3.3), draw.uniform(-2.3, 2.3), 0.05), draw.uniform(0.9, 1.5), "green")
    land.part("fence")
    low_fence(land)
    land.part("turned soil")
    bed(land, 0.05, "dark_wood")
    rows = ridges(land, 0.17, "timber-dark")
    # A first green tip on every ridge.
    land.part("planted")
    for y in rows:
        for i in range(17):
            sprout = kit.blob(0.035, 1.3, 0.1, 0)
            land.add(
                sprout,
                "green-light",
                put((row_end(y) - 0.15) * (i / 8 - 1.0) + draw.uniform(-0.05, 0.05), y, 0.22),
                lods=(0, 1),
            )
    land.part("growing")
    for y in rows:
        for i in range(17):
            spot = put((row_end(y) - 0.15) * (i / 8 - 1.0) + draw.uniform(-0.05, 0.05), y, 0.17, draw.uniform(0, 90))
            leafy(land, spot, draw.uniform(1.5, 2.1), draw.choice(["green", "green-light", "green"]))
        rows_of(land, y, 0.42, 0.20, "green", (1, 2))
    # Ripe: gold, and nearly as tall as a child.
    land.part("ripe")
    for row in range(10):
        y = (row - 4.5) * 0.50
        count = round(row_end(y) * 2 / 0.36)
        for i in range(count):
            x = -row_end(y) + 0.1 + (i + 0.5 * (row % 2)) * 0.36
            wheat(land, put(x + draw.uniform(-0.05, 0.05), y + draw.uniform(-0.06, 0.06), 0.04, draw.uniform(0, 72)))
        rows_of(land, y, 0.70, 0.19, draw.choice(["hair_1", "hair_1-dark", "hair_1"]), (1, 2))
    # After the harvest: short straws in the same rows, and loose ones that were left lying.
    land.part("stubble")
    for y in rows:
        for side in (-0.13, 0.13):
            count = round(row_end(y) * 2 / 0.27)
            for i in range(count):
                x = -row_end(y) + 0.12 + i * 0.27 + draw.uniform(-0.05, 0.05)
                stubble(land, put(x, y + side + draw.uniform(-0.03, 0.03), 0.13))
        rows_of(land, y, 0.25, 0.15, "path-dark", (1, 2))
    for _ in range(110):
        lies = put(draw.uniform(-3.4, 3.4), draw.uniform(-2.4, 2.4), 0.185, draw.uniform(0, 180))
        long = draw.uniform(0.10, 0.20)
        straw = kit.tube(
            [Vector((-long, 0, 0)), Vector((0, 0.02, 0.012)), Vector((long, 0, 0))], [0.012, 0.013, 0.010], 4
        )
        land.add(straw, draw.choice(["path", "path-light", "hair_1"]), lies, tone=draw.uniform(0.4, 0.9), lods=(0,))
    for x in (-1.8, 1.8):
        land.spot("work", (x, 0.0, 0.0))
    crop = (20000, 3200, 620)
    budget = {"cleared ground": (3000, 900, 300), "fence": (2900, 900, 460), "turned soil": (1900, 1800, 300)}
    land.finish(
        folder, budget=budget | dict.fromkeys(("planted", "growing", "ripe", "stubble"), crop), drop=(0.004, 0.02)
    )


def animal_pen(folder: str) -> None:
    """Six by five, with a fence that breaks, a gate, a trough, hay and a low shelter."""
    pen = kit.Building("animal_pen", seed=44, part="ground")
    draw = pen.random
    soil(pen, Vector((2.9, 2.4)), 0.02, "path-dark")
    for _ in range(26):
        straw = [Vector((0, 0, 0.0)), Vector((draw.uniform(0.12, 0.25), 0, 0.01))]
        spot = put(draw.uniform(-2.3, 2.3), draw.uniform(-1.9, 1.9), 0.03, draw.uniform(0, 360))
        pen.add(kit.tube(straw, [0.012, 0.008], 3), "lamplight-dark", spot, lods=(0,))
    sides = [(-1.95, -2.26, 0), (1.95, -2.26, 0), (-1.95, 2.3, 180), (0, 2.3, 180), (1.95, 2.3, 180)]
    sides += [
        (-2.83, -1.3, 270),
        (-2.83, 0.4, 270),
        (-2.83, 1.35, 270),
        (2.83, -1.3, 90),
        (2.83, 0.4, 90),
        (2.83, 1.35, 90),
    ]
    # The game builds it in two stages, posts and then fence. "broken" stands for both.
    for part, posts, boards in (("posts", True, False), ("fence", False, True), ("broken", True, True)):
        pen.part(part)
        for i, (x, y, turn) in enumerate(sides):
            yard.fence_piece(pen, part != "broken" or i not in (1, 6, 9), put(x, y, 0, turn), posts, boards)
        for x in (-0.86, 0.86) if posts else ():
            pen.block("timber", (0.17, 0.17, 1.12), (x, -2.3, -0.06), bevel=0.04)
    pen.part("shelter")
    # The gate, a trough, and a lean-to with a thatched roof.
    gate = put(-0.76, -2.32, 0, 12)
    for z in (0.22, 0.46, 0.70):
        pen.box("timber-light", (1.44, 0.05, 0.11), gate @ Matrix.Translation((0.74, 0, z)), 0.015)
    slant = gate @ Matrix.Translation((0.12, 0.05, 0.24)) @ Matrix.Rotation(1.20, 4, "Y")
    pen.box("timber", (0.08, 0.05, 1.32), slant, 0.015)
    for x in (0.55, 1.75):
        pen.block("timber-dark", (0.10, 0.44, 0.24), (x, -1.2, 0.0), bevel=0.02)
    pen.block("timber-light", (1.44, 0.46, 0.20), (1.15, -1.2, 0.16), bevel=0.05, taper=1.0)
    pen.block("clothes_cool-light", (1.26, 0.30, 0.02), (1.15, -1.2, 0.355), bevel=0.0)
    for x in (-2.35, -0.35):
        pen.beam("timber", (x, 0.55, 0), (x, 0.55, 1.10), 0.12, 0.03)
        pen.beam("timber", (x, 1.95, 0), (x, 1.95, 1.52), 0.12, 0.03)
        pen.beam("timber", (x, 0.35, 1.08), (x, 2.10, 1.58), 0.10, 0.03)
    for i in range(7):
        pen.block(
            "timber-light", (0.29, 0.06, 1.44), (-2.22 + i * 0.29, 1.98, 0.02), (0, draw.uniform(-1, 1), 0), 0.015
        )
    thatch = kit.Straw(draw)
    out = Vector((0, -0.27, 0.96))
    for y, z in ((0.62, 1.26), (1.12, 1.41), (1.62, 1.55)):
        for i in range(22):
            x = -2.55 + 2.4 * (i + draw.uniform(0.2, 0.8)) / 22
            tip = Vector((x + draw.uniform(-0.04, 0.04), y - 0.42 + draw.uniform(-0.06, 0.04), z - 0.12))
            thatch.bundle(Vector((x, y + 0.60, z + 0.13)), tip, out, 0.17, 0.10, under=True)
    thatch.add_to(pen, lods=(0, 1))
    slab = put(-1.35, 1.24, 1.30) @ Matrix.Rotation(0.27, 4, "X")
    pen.box("roof", (2.5, 1.95, 0.12), slab, lods=(2,))
    for i in range(3):
        heap = kit.blob((0.42, 0.34, 0.30)[i], 0.72, 0.16, 2, i * 3)
        pen.add(heap, "lamplight-dark", put((-1.9, -1.35, -1.62)[i], (1.45, 1.52, 1.18)[i], 0.14))
    pen.spot("work", (1.15, -0.65, 0.0), 180)
    pen.spot("door", (0.0, -2.9, 0.0))
    pen.spot("seat", (-1.35, 1.1, 0.05))
    pen.finish(folder, budget=(25000, 7000, 1800), drop=(0.012, 0.04))


def building_site(folder: str) -> None:
    """What lies round a building before it's done. scaffold() stands along its walls."""
    site = kit.Building("building_site", seed=47, part="ground")
    draw = site.random
    soil(site, Vector((3.05, 2.55)), 0.015, "path-dark")
    for x in (-2.55, 2.55):
        for y in (-2.15, 2.15):
            site.block(
                "timber-light", (0.07, 0.07, 0.48), (x, y, -0.05), (draw.uniform(-6, 6), draw.uniform(-6, 6), 20), 0.015
            )
    ring = [
        Vector((-2.55, -2.15, 0.34)),
        Vector((2.55, -2.15, 0.34)),
        Vector((2.55, 2.15, 0.34)),
        Vector((-2.55, 2.15, 0.34)),
    ]
    for a, b in zip(ring, ring[1:] + ring[:1], strict=True):
        middle = a.lerp(b, 0.5) - Vector((0, 0, 0.05))
        site.add(kit.tube([a, middle, b], [0.010] * 3, 4), "snow", lods=(0, 1))
    for _ in range(12):
        clod = kit.blob(draw.uniform(0.05, 0.12), 0.6, 0.25, 1, draw.random() * 9)
        site.add(clod, "timber", put(draw.uniform(-2.7, 2.7), draw.uniform(-2.3, 2.3), 0.02), lods=(0,))
    site.part("materials")
    # Logs, stone and a tub of clay, for as long as they last.
    for dx, z in ((0, 0.12), (0.25, 0.12), (0.50, 0.12), (0.125, 0.33), (0.375, 0.33)):
        yard.log(site, put(1.2, 1.35 + dx, z, draw.uniform(-3, 3)), 0.115, 1.9)
    for i in range(11):
        at = (1.0 + draw.uniform(-0.45, 0.45), 0.2 + draw.uniform(-0.35, 0.35), 0.0 if i < 7 else 0.22)
        size = (draw.uniform(0.26, 0.42), draw.uniform(0.24, 0.32), draw.uniform(0.18, 0.26))
        site.block(draw.choice(["stone", "stone-light", "stone-dark"]), size, at, (0, 0, draw.uniform(0, 90)), 0.06)
    tub = [(0.24, 0.0), (0.30, 0.24), (0.31, 0.25), (0.28, 0.24), (0.27, 0.18)]
    site.add(kit.turned(tub, 12), "timber-light", put(-0.35, 0.75, 0.0))
    site.add(kit.blob(0.26, 0.4, 0.2, 2, 3), "clay-dark", put(-0.35, 0.75, 0.17))
    site.beam("timber-light", (-0.35, 0.72, 0.2), (-0.05, 0.60, 0.86), 0.04, 0.012)
    site.spot("work", (0.0, -1.0, 0.0))
    site.finish(folder, budget=(12000, 3500, 900), drop=(0.01, 0.05))


def site_marks(folder: str) -> None:
    """What marks out a new site, in pieces that site_marks.gd puts around any footprint: `earth`,
    2 by 2 metres, that gets stretched, a `peg`, a hewn `post` that lies ready along x, and `begun`:
    the mallet and the ball of string that somebody has left by a corner."""
    marks = kit.Building("site_marks", seed=726, part="earth")
    draw = marks.random
    soil(marks, Vector((1.0, 1.0)), 0.018, "path-dark")
    marks.part("peg")
    marks.block("timber-light", (0.062, 0.062, 0.52), (0, 0, -0.12), (0, 0, 0), 0.012, lods=(0, 1, 2))
    # Its head is split from the mallet, and the string goes round it twice.
    marks.add(kit.blob(0.045, 0.42, 0.25, 1, 2.0), "timber-light", put(0.0, 0.0, 0.402), lods=(0,))
    for z in (0.300, 0.322):
        ring = [Vector((0.050 * math.cos(a), 0.050 * math.sin(a), z)) for a in (math.tau * i / 10 for i in range(11))]
        marks.add(kit.tube(ring, [0.012] * 11, 5), "path-light", lods=(0, 1))
    marks.part("post")
    for x in (-0.72, 0.66):
        marks.block("timber-dark", (0.11, 0.42, 0.07), (x, 0, 0.0), (0, 0, draw.uniform(-6, 6)), 0.012, lods=(0, 1))
    marks.block("timber-light", (2.30, 0.17, 0.165), (0, 0, 0.07), (0, 0, 0.6), 0.022, lods=(0, 1, 2))
    # A tenon at one end, and chips on the ground from cutting it.
    marks.block("timber-light", (0.16, 0.07, 0.09), (1.21, 0.012, 0.108), (0, 0, 0.6), 0.008, lods=(0, 1))
    for _ in range(9):
        chip = (0.055, 0.030, 0.010)
        at = (1.15 + draw.uniform(-0.22, 0.24), draw.uniform(-0.24, 0.24), 0.012)
        marks.block("timber-light", chip, at, (draw.uniform(-14, 14), 0, draw.uniform(0, 180)), 0.0, lods=(0,))
    marks.part("begun")
    head = put(0.0, 0.0, 0.085, 24)
    marks.box("timber", (0.13, 0.25, 0.13), head @ Matrix.Translation((0, 0, -0.065)), 0.022, lods=(0, 1, 2))
    marks.beam("timber-light", (0.05, -0.02, 0.085), (0.44, -0.20, 0.028), 0.036, 0.010, lods=(0, 1))
    marks.add(kit.blob(0.075, 0.9, 0.06, 2, 4.0), "path-light", put(-0.27, -0.12, 0.066), lods=(0, 1, 2))
    tail = [Vector((-0.22, -0.16, 0.03)), Vector((-0.10, -0.25, 0.022)), Vector((0.02, -0.21, 0.022))]
    marks.add(kit.tube([*tail, Vector((0.10, -0.30, 0.02))], [0.010] * 4, 5), "path-light", lods=(0,))
    small = (900, 400, 220)
    marks.finish(folder, budget=dict.fromkeys(("earth", "peg", "post", "begun"), small), drop=(0.03, 0.09))


def scaffold(folder: str) -> None:
    """One bay, 2 metres long, that repeats along a wall of any length. It stands on its own feet,
    so it needs no hole in the wall. The wall is on the +y side, and x runs along it.

    `lower` and `upper` hold the posts at the left and the floor to the next ones. The last bay in
    a row also gets the posts at its right: `lower end` and `upper end`.
    """
    frame = kit.Building("scaffold", seed=113, part="lower")
    draw = frame.random
    near, far = -0.16, -0.84  # The posts next to the wall, and those outside.
    floors = (1.08, 2.18)

    def lash(at: Vector) -> None:
        z = at.z
        rope = kit.turned([(0.052, z - 0.055), (0.072, z - 0.03), (0.072, z + 0.03), (0.052, z + 0.055)], 7)
        frame.add(rope, "path", Matrix.Translation((at.x, at.y, 0)), lods=(0,))

    def posts(x: float, low: float, high: float) -> None:
        floor = floors[0] if low < 1 else floors[1]
        for y in (near, far):
            top = high + draw.uniform(-0.12, 0.10)
            line = [
                Vector((x, y, low)),
                Vector((x + draw.uniform(-0.02, 0.02), y, (low + top) / 2)),
                Vector((x, y, top)),
            ]
            frame.add(kit.tube(line, [0.050, 0.046, 0.040], 7), "timber", lods=(0, 1, 2))
            lash(Vector((x, y, floor - 0.06)))
        if low > 1:
            # The upper posts are tied onto the lower ones.
            for y in (near, far):
                lash(Vector((x, y, low + 0.12)))
        across = ((x + 0.045, near + 0.14, floor - 0.06), (x + 0.045, far - 0.14, floor - 0.06))
        frame.beam("timber-dark", *across, 0.075, 0.02, lods=(0, 1))

    def floor(z: float) -> None:
        for k in range(3):
            y = near - 0.10 - k * 0.225
            long = 2.0 + draw.uniform(0.10, 0.30)
            paint = draw.choice(["timber-light", "path-dark", "timber-light"])
            at = (draw.uniform(-0.06, 0.06), y, z + 0.004 * k)
            frame.block(paint, (long, 0.21, 0.05), at, (0, 0, draw.uniform(-0.8, 0.8)), 0.014, lods=(0, 1, 2))
        rail = z + 0.50
        line = [
            Vector((-1.12, far - 0.06, rail)),
            Vector((0, far - 0.06, rail - 0.03)),
            Vector((1.12, far - 0.06, rail + 0.02)),
        ]
        frame.add(kit.tube(line, [0.034, 0.030, 0.034], 6), "timber-light", lods=(0, 1))

    def brace(low: float, high: float) -> None:
        frame.beam("timber", (-0.98, far - 0.07, low), (0.98, far - 0.07, high), 0.055, 0.016, lods=(0, 1))

    posts(-1.0, -0.12, 2.26)
    floor(floors[0])
    brace(0.12, 1.0)
    frame.part("upper")
    posts(-1.0, 1.98, 3.22)
    floor(floors[1])
    frame.part("lower end")
    posts(1.0, -0.12, 2.26)
    frame.part("upper end")
    posts(1.0, 1.98, 3.22)
    frame.part("ladder")
    foot, top = Vector((0.05, far - 0.78, 0.0)), Vector((0.0, far - 0.12, 2.62))
    for dx in (-0.17, 0.17):
        frame.beam("timber-light", tuple(foot + Vector((dx, 0, -0.04))), tuple(top + Vector((dx, 0, 0))), 0.058, 0.02)
    for i in range(1, 11):
        rung = foot.lerp(top, i / 11)
        a, b = rung - Vector((0.20, 0, 0)), rung + Vector((0.20, 0, 0))
        frame.add(kit.tube([a, b], [0.022] * 2, 5), "path-dark", lods=(0, 1))
    # Where somebody goes up, a bucket waits too.
    bucket(frame, put(0.50, far + 0.24, floors[0] + 0.06, 20) @ Matrix.Scale(0.85, 4), full=False)
    frame.finish(folder, budget=(3000, 900, 300), drop=(0.0, 0.0))


if __name__ == "__main__":
    into = kit.start()
    chosen = sys.argv[sys.argv.index("--") + 2 :]
    for make in (field, animal_pen, building_site, site_marks, scaffold):
        if not chosen or make.__name__ in chosen:
            make(into)

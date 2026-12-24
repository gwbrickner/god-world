"""What they build on a big deposit (#727): a crane in the quarry, a mill at the clay pit, and a mine
under the ore outcrop.

blender --background --factory-startup --python models/deposits.py -- <folder>

Each stands over the model of its deposit, at the same spot with the same turn, and leaves
the places free where that one's rock or clay gets less. deposit_works.gd moves their parts.
"""

import math
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import items
import kit
import sheds
import works

put = works.put
UP = Vector((0, 0, 1))

# The crane: where its wheel's axle is, its mast, how far its jib reaches, and which way it
# points while it takes a block. deposit_works.gd has the same numbers.
AXLE, WHEEL = Vector((-2.60, -0.30, 1.30)), 1.12
MAST, REACH, TAKES = Vector((-2.60, 0.75, 0.0)), 2.5, 8.0
TIP = 3.72


def tread_wheel(crane: kit.Building) -> None:
    """Somebody walks in it, and it winds the rope up."""
    count = 14
    for side in (-1, 1):
        y = AXLE.y + side * 0.36
        ring = [
            Vector(
                (AXLE.x + WHEEL * math.cos(math.tau * i / count), y, AXLE.z + WHEEL * math.sin(math.tau * i / count))
            )
            for i in range(count)
        ]
        for i in range(count):
            crane.beam("timber", ring[i], ring[(i + 1) % count], 0.105, 0.022, lods=(0, 1, 2) if i % 2 == 0 else (0, 1))
            if i % 2:
                crane.beam("timber", ring[i], ring[(i + 1) % count], 0.105, 0.0, lods=(2,))
        # Two pairs of spokes that clasp the axle.
        for turn in (0.0, math.pi / 2):
            for off in (-0.13, 0.13):
                far = math.sqrt(WHEEL**2 - off**2) - 0.03
                way = Vector((math.cos(turn), 0, math.sin(turn)))
                over = Vector((-math.sin(turn), 0, math.cos(turn))) * off
                middle = Vector((AXLE.x, y + side * 0.012 * (1 if turn else -1), AXLE.z)) + over
                crane.beam("timber-light", middle - way * far, middle + way * far, 0.075, 0.016, lods=(0, 1, 2))
    planks = 24
    for i in range(planks):
        angle = math.tau * i / planks
        at = AXLE + Vector((math.cos(angle), 0, math.sin(angle))) * (WHEEL - 0.015)
        lies = Matrix.Translation(at) @ Matrix.Rotation(-angle, 4, "Y")
        crane.box("path" if i % 3 else "path-light", (0.034, 0.66, 0.255), lies, 0.008, lods=(0, 1, 2))
        crane.box("timber", (0.030, 0.60, 0.035), lies @ Matrix.Translation((-0.028, 0, 0)), 0.0, lods=(0,))
    axle = [Vector((AXLE.x, y, AXLE.z)) for y in (-1.02, 0.64)]
    crane.add(kit.tube(axle, [0.085, 0.085], 8), "timber-dark", lods=(0, 1, 2))
    for i in range(6):
        ring = [
            Vector((AXLE.x + 0.135 * math.cos(a), 0.37 + i * 0.036, AXLE.z + 0.135 * math.sin(a)))
            for a in sheds.turns(12)
        ]
        crane.add(kit.tube(ring, [0.024] * 13, 5), "path-light", lods=(0, 1) if i % 2 else (0,))
    crane.add(kit.tube([Vector((AXLE.x, y, AXLE.z)) for y in (0.36, 0.56)], [0.12, 0.12], 8), "path-light")


def quarry_crane(folder: str) -> None:
    """A great wheel under a mast with a swinging arm. The arm takes a block at the rock and puts it
    down on the pile in front."""
    crane = kit.Building("quarry_crane", seed=1021, part="frame")
    draw = crane.random
    # Heavy sills, and at each side of the wheel a trestle that carries its axle.
    for y in (-0.88, 0.24):
        crane.beam("timber", (-3.85, y, 0.09), (-1.40, y, 0.09), 0.17, 0.035, lods=(0, 1, 2))
        for side in (-1, 1):
            foot = (AXLE.x + side * 0.98, y, 0.13)
            crane.beam("timber", foot, (AXLE.x + side * 0.07, y, AXLE.z + 0.02), 0.13, 0.03, lods=(0, 1, 2))
        crane.beam("timber-dark", (-3.16, y, 0.66), (-2.04, y, 0.68), 0.085, 0.02, lods=(0, 1))
        crane.block("timber-dark", (0.34, 0.17, 0.17), (AXLE.x, y, AXLE.z - 0.24), (0, 0, 0), 0.03, lods=(0, 1, 2))
        for side in (-1, 1):
            crane.block("timber-dark", (0.09, 0.17, 0.26), (AXLE.x + side * 0.14, y, AXLE.z - 0.10), (0, 0, 0), 0.02)
    for x in (-3.72, -1.52):
        crane.beam("timber", (x, -1.02, 0.10), (x, 1.55, 0.10), 0.16, 0.035, lods=(0, 1, 2))
    # The mast turns in a socket. Three braces hold its collar.
    crane.beam("timber", (-3.80, MAST.y, 0.12), (-1.44, MAST.y, 0.12), 0.18, 0.035, lods=(0, 1, 2))
    crane.beam("timber", (MAST.x, 0.60, 0.11), (MAST.x, 1.75, 0.11), 0.16, 0.035, lods=(0, 1))
    collar = 1.98
    for foot in ((-3.60, MAST.y), (-1.62, MAST.y), (MAST.x, 1.68)):
        way = (Vector((MAST.x, MAST.y, 0)) - Vector((*foot, 0))).normalized()
        top = MAST - way * 0.14 + UP * (collar - 0.04)
        crane.beam("timber", (*foot, 0.16), top, 0.11, 0.025, lods=(0, 1, 2))
    crane.add(
        kit.turned([(0.13, -0.07), (0.20, -0.06), (0.20, 0.06), (0.13, 0.07)], 12),
        "stone-dark",
        put(MAST.x, MAST.y, collar),
    )
    # Blocks that wait for the cart. The next one comes down on the first of them.
    for x, y, z, turn in ((-1.06, -1.22, 0.02, 4), (-1.82, -1.42, 0.02, -8), (-0.36, -1.52, 0.02, 12)):
        crane.block(draw.choice(["stone", "stone-light"]), (0.64, 0.50, 0.44), (x, y, z), (0, 0, turn), 0.045)

    crane.part("wheel")
    tread_wheel(crane)

    crane.part("jib")
    way = Vector((math.cos(math.radians(TAKES)), math.sin(math.radians(TAKES)), 0))

    def on(out: float, up: float) -> Vector:
        return MAST + way * out + UP * up

    crane.beam("timber", on(0, 0.20), on(0, 4.12), 0.19, 0.045, lods=(0, 1, 2))
    crane.beam("timber", on(-0.95, 2.52), on(REACH + 0.10, TIP + 0.20), 0.15, 0.035, lods=(0, 1, 2))
    crane.beam("timber-light", on(0.02, 2.10), on(1.22, 3.20), 0.10, 0.025, lods=(0, 1, 2))
    crane.beam("timber-light", on(0, 4.02), on(REACH - 0.40, TIP + 0.12), 0.075, 0.018, lods=(0, 1, 2))
    crane.beam("timber-light", on(0, 4.02), on(-0.86, 2.62), 0.075, 0.018, lods=(0, 1))
    # A crate of stones holds the balance.
    turned = Matrix.Translation(on(-0.86, 2.42)) @ Matrix.Rotation(math.radians(TAKES), 4, "Z")
    crane.box("timber-dark", (0.50, 0.46, 0.34), turned, 0.03, lods=(0, 1, 2))
    for i in range(5):
        a = math.tau * i / 5
        stone = kit.blob(draw.uniform(0.10, 0.14), 0.75, 0.2, 1, i)
        at = turned @ put(0.11 * math.cos(a), 0.10 * math.sin(a), 0.36)
        crane.add(stone, draw.choice(["stone", "stone-light"]), at, lods=(0, 1))
    # The rope runs over a roll at the top of the mast and one at the tip.
    line = [on(0.14, 1.55), on(0.14, 3.95), on(0.24, 4.10), on(REACH - 0.02, TIP + 0.34), on(REACH, TIP)]
    crane.add(kit.tube(line, [0.020] * 5, 5), "path-light", lods=(0, 1))
    across = Vector((-way.y, way.x, 0))
    for out, up, wide in ((0.16, 4.02, 0.10), (REACH - 0.02, TIP + 0.20, 0.13)):
        roll = [on(out, up) + across * s for s in (-0.11, 0.11)]
        crane.add(kit.tube(roll, [wide, wide], 10), "timber-dark", lods=(0, 1))
    cap = kit.turned([(0.40, 4.02), (0.36, 4.10), (0.17, 4.36), (0.03, 4.56)], 12)
    crane.add(cap, "roof", Matrix.Translation(MAST), tone=0.5, lods=(0, 1, 2))
    straw = kit.Straw(draw)
    for i in range(26):
        a = math.tau * (i + draw.uniform(-0.3, 0.3)) / 26
        out = Vector((math.cos(a), math.sin(a), 0))
        root, tip = MAST + out * 0.05 + UP * 4.56, MAST + out * draw.uniform(0.43, 0.50) + UP * draw.uniform(3.94, 4.02)
        straw.bundle(root, tip, (out + UP).normalized(), 0.12, 0.05, under=True)
    straw.add_to(crane, lods=(0,))

    # What hangs from it. `rope` gets shorter while `load` goes up.
    crane.part("rope")
    hook = on(REACH, 0.98)
    crane.add(kit.tube([hook, on(REACH, TIP)], [0.020, 0.020], 5), "path-light", lods=(0, 1, 2))
    crane.part("hook")
    curve = [hook + Vector((0.07 * math.sin(a), 0, -0.06 + 0.07 * math.cos(a))) for a in (0, 0.9, 1.8, 2.7, 3.6, 4.3)]
    crane.add(kit.tube(curve, [0.020, 0.024, 0.026, 0.024, 0.018, 0.008], 6), "stone-dark", lods=(0, 1, 2))
    crane.part("load")
    block = (0.62, 0.48, 0.42)
    foot = on(REACH, 0.03)
    slings = []
    crane.box("stone-light", block, Matrix.Translation(foot) @ Matrix.Rotation(math.radians(TAKES), 4, "Z"), 0.045)
    for side in (-1, 1):
        for x, y in ((block[0] / 2 + 0.014, 0), (0, block[1] / 2 + 0.014)):
            low = foot + way * x * side + across * y * side
            slings.append([low + UP * 0.02, low + UP * (block[2] + 0.02), hook - UP * 0.12])
    crane.part("sling")
    for line in slings:
        crane.add(kit.tube(line, [0.019] * 3, 5), "path-dark", lods=(0, 1, 2))

    crane.spot("work", (0.75, 1.05, 0.03), 180)
    crane.spot("work", (2.6, 0.6, 0.03), 180)
    crane.spot("tread", (AXLE.x, AXLE.y, AXLE.z - WHEEL + 0.05), 90)
    crane.finish(folder, budget=(12000, 3000, 900), drop=(0.0, 0.0))


# Where the clay mill stands, and how high its bar is: people push it like the hand mill's.
MILL = Vector((1.62, -2.22, 0.0))


def clay_lump(place: kit.Building, at: Matrix, size: float, seed: float, lods=(0, 1)) -> None:
    place.add(kit.blob(size, 0.75, 0.2, 1, seed), "skin_4" if seed % 2 else "skin_4-light", at, lods=lods)


def clay_works(folder: str) -> None:
    """A tub in which clay gets soft, with a bar that somebody pushes round, and a shed where bricks
    dry."""
    clay = kit.Building("clay_works", seed=1022, part="mill")
    draw = clay.random
    wet = kit.turned([(1.20, -0.02), (1.14, 0.052), (0.02, 0.054)], 26)
    for vert in wet.verts:
        vert.co.xy *= 1.0 + 0.05 * math.sin(3 * math.atan2(vert.co.y, vert.co.x) + 1.0)
    clay.add(wet, "skin_4-light", put(MILL.x, MILL.y, 0.0), tone=0.4, lods=(0, 1, 2))
    # The tub, of staves with two hoops.
    for i in range(14):
        a = math.tau * i / 14
        stave = put(MILL.x, MILL.y, 0.03) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Translation((0.41, 0, 0))
        clay.box(
            "timber" if i % 3 else "timber-light",
            (0.045, 0.178, 0.44 + draw.uniform(0, 0.02)),
            stave,
            0.010,
            lods=(0, 1),
        )
    clay.add(
        kit.turned([(0.43, 0.02), (0.43, 0.45), (0.36, 0.45), (0.36, 0.40)], 12),
        "timber",
        put(MILL.x, MILL.y, 0),
        lods=(2,),
    )
    for z in (0.12, 0.38):
        clay.add(kit.tube(sheds.ring(0.442, z, 18, (MILL.x, MILL.y)), [0.016] * 19, 5), "stone-dark", lods=(0, 1))
    soft = kit.turned([(0.385, 0.33), (0.38, 0.385), (0.22, 0.40), (0.05, 0.385)], 14)
    for vert in soft.verts:
        vert.co.z += 0.018 * math.sin(4 * math.atan2(vert.co.y, vert.co.x) + 9 * vert.co.xy.length)
    clay.add(soft, "skin_4", put(MILL.x, MILL.y, 0), lods=(0, 1, 2))
    # What's ready comes out at its foot, onto a board.
    front = MILL + Vector((-0.40, 0.42, 0.0))
    clay.block("path", (0.46, 0.34, 0.035), (front.x, front.y, 0.05), (0, 0, 45), 0.008, lods=(0, 1))
    for i, (x, y, size) in enumerate(((0, 0, 0.11), (-0.10, 0.02, 0.09), (0.02, 0.11, 0.08))):
        clay_lump(clay, put(front.x + x, front.y + y, 0.13), size, i)

    clay.part("bar")
    clay.add(kit.tube([MILL + UP * 0.20, MILL + UP * 0.64], [0.060, 0.055], 8), "timber-dark", lods=(0, 1, 2))
    bar = [MILL + Vector((r, 0, 0.553)) for r in (-sheds.ARM, -0.4, 0.4, sheds.ARM)]
    clay.add(kit.tube(bar, [0.030, 0.034, 0.034, 0.030], 8), "timber", lods=(0, 1, 2))
    for turn in (0, 90):
        rope = Matrix.Translation(MILL + UP * 0.553) @ Matrix.Rotation(math.radians(turn), 4, "Z")
        band = [rope @ Vector((0.060 * math.cos(a), 0.075 * math.cos(a), 0.050 * math.sin(a))) for a in sheds.turns(10)]
        clay.add(kit.tube(band, [0.015] * 11, 5), "path-light", lods=(0,))

    clay.part("shed")
    left, right, near, back = -2.42, -0.18, -2.66, -1.24
    for x in (left, right):
        for y in (near, back):
            clay.beam("timber", (x, y, -0.05), (x + 0.02, y, 1.38), 0.105, 0.03, lods=(0, 1, 2))
            sheds.lashing(clay, x + 0.02, y, 1.24, 0.072)
        clay.beam("timber", (x, near - 0.16, 1.36), (x, back + 0.16, 1.37), 0.085, 0.024, lods=(0, 1, 2))
        clay.beam("timber", (x, (near + back) / 2, 1.38), (x, (near + back) / 2, 1.90), 0.075, 0.02, lods=(0, 1))
    for y in (near, back):
        clay.beam("timber", (left - 0.12, y, 1.40), (right + 0.12, y, 1.39), 0.085, 0.024, lods=(0, 1, 2))
    middle = Matrix.Translation(((left + right) / 2, (near + back) / 2, 0))
    sheds.straw_roof(clay, middle, right - left + 0.42, 1.92, ((1.10, 1.22), (1.10, 1.22)))
    # Boards along two sides, with bricks and jars that dry in the shade.
    for level, z in enumerate((0.34, 0.70, 1.04)):
        clay.box(
            "path", (0.32, back - near - 0.10, 0.032), put(left + 0.20, (near + back) / 2, z), 0.006, lods=(0, 1, 2)
        )
        for i in range(5):
            if (i + level) % 6 == 4:
                continue
            at = put(left + 0.20, near + 0.20 + i * 0.255, z + 0.032, draw.uniform(-5, 5))
            clay.box(
                draw.choice(["skin_4", "skin_4-light", "clay-light"]), (0.21, 0.125, 0.085), at, 0.012, lods=(0, 1)
            )
    clay.box("path", (1.30, 0.30, 0.032), put(-1.08, near + 0.10, 0.44), 0.006, lods=(0, 1, 2))
    for x in (-1.62, -0.54):
        clay.box("timber", (0.07, 0.24, 0.44), put(x, near + 0.10, 0.0), 0.012, lods=(0, 1))
    for i in range(3):
        works.jar(
            clay,
            put(-1.56 + 0.30 * i, near + 0.10, 0.472),
            0.10,
            0.23,
            "skin_4-light" if i % 2 else "clay-light",
            "clay-dark",
        )
    clay_lump(clay, put(-0.62, near + 0.10, 0.53), 0.10, 3)
    # Boards lead out of the pit, and a sled with clay stands on them.
    for i, (x, y, turn) in enumerate(((-0.86, -0.72, 62), (-0.50, -0.02, 66), (-1.10, -0.70, 63), (-0.74, 0.02, 61))):
        clay.block(
            "path" if i % 2 else "path-light", (0.86, 0.20, 0.035), (x, y, 0.055), (0, 0, turn), 0.010, lods=(0, 1)
        )
    sled = Matrix.Translation((-0.80, -0.42, 0.09)) @ Matrix.Rotation(math.radians(63), 4, "Z")
    for y in (-0.17, 0.17):
        clay.box("timber", (0.66, 0.05, 0.07), sled @ put(0, y, 0), 0.015, lods=(0, 1, 2))
    clay.box("timber-light", (0.52, 0.42, 0.035), sled @ put(0, 0, 0.07), 0.010, lods=(0, 1, 2))
    for i in range(7):
        a = i * 2.4
        far = 0.0 if i == 6 else 0.15
        clay_lump(
            clay,
            sled @ put(far * 1.2 * math.cos(a), far * math.sin(a), 0.16 + 0.11 * (i == 6)),
            0.115,
            i,
            (0, 1, 2) if i % 2 == 0 else (0, 1),
        )

    clay.spot("work", (0.05, 0.62, 0.05), 180)
    for side in (1, -1):
        at = MILL + Vector((side * sheds.PUSHES_AT, -side * sheds.BEHIND, 0.05))
        clay.spot("push", at, 180 if side > 0 else 0)
    clay.spot("mill", MILL)
    clay.finish(folder, budget=(12000, 3000, 900), drop=(0.0, 0.0))


# The mine: the middle of its track, how far it runs, and the way in.
TRACK, ENDS, DOOR = 1.80, -2.42, -0.38


def mine(folder: str) -> None:
    """A tunnel into the rock beside the outcrop, held up by timbers, with an ore cart on a track."""
    pit = kit.Building("mine", seed=1023, part="tunnel")
    draw = pit.random
    # The rock around it, like the outcrop's own.
    rocks = (
        (1.02, 0.50, 1.46, 0.62, -5),
        (2.60, 0.34, 1.50, 0.70, 7),
        (2.52, 1.20, 1.85, 0.95, 4),
        (1.72, 1.66, 2.05, 1.05, -3),
        (1.10, 1.50, 1.60, 0.90, -6),
    )
    for i, (x, y, tall, wide, lean) in enumerate(rocks):
        paint = ("stone-dark", "stone-deep", "stone-dark", "stone", "stone-dark")[i]
        pit.block(
            paint,
            (wide, wide * 0.95, tall + 0.2),
            (x, y, -0.22),
            (draw.uniform(-3, 3), lean, draw.uniform(-14, 14)),
            0.13,
            0.72,
        )
        crown = kit.blob(0.26 + 0.12 * wide, 0.36, 0.3, 1 if i < 2 else 2, i)
        pit.add(crown, "green" if i % 2 else "grass", put(x + 0.03 * lean / 5, y, tall - 0.12), lods=(0, 1, 2))
    pit.block("stone-dark", (1.52, 1.10, 0.62), (TRACK + 0.02, 0.42, 1.24), (4, 2, -3), 0.15, 0.80)
    pit.add(kit.blob(0.60, 0.30, 0.25, 2, 9), "grass", put(TRACK + 0.05, 0.50, 1.80), lods=(0, 1, 2))
    # Inside it's dark: floor, walls and back, seen from within.
    low, high, far = TRACK - 0.47, TRACK + 0.47, 0.98
    room = bmesh.new()
    corners = [
        [room.verts.new((x, y, z)) for x, z in ((low, 0.034), (low, 1.24), (high, 1.24), (high, 0.034))]
        for y in (DOOR + 0.16, far)
    ]
    for i in range(4):
        j = (i + 1) % 4
        room.faces.new((corners[0][i], corners[1][i], corners[1][j], corners[0][j]))
    room.faces.new(corners[1])
    middle = Vector((TRACK, 0.5, 0.6))
    for face in room.faces:
        face.normal_update()
        if face.normal.dot(middle - face.calc_center_median()) < 0:
            face.normal_flip()
    pit.add(room, "eyes", tone=0.1, closed=False, lods=(0, 1, 2))

    pit.part("timbers")
    for i, y in enumerate((DOOR, DOOR + 0.62)):
        near = (0, 1, 2) if i == 0 else (0, 1)
        for side in (-1, 1):
            foot = (TRACK + side * 0.50, y, -0.05)
            pit.beam("timber", foot, (TRACK + side * 0.44, y, 1.20), 0.14, 0.035, lods=near)
            if i == 0:
                brace = (TRACK + side * 0.44, y - 0.01, 0.90)
                pit.beam("timber-light", brace, (TRACK + side * 0.18, y - 0.01, 1.18), 0.070, 0.018, lods=(0, 1))
        pit.beam("timber", (TRACK - 0.68, y, 1.27), (TRACK + 0.68, y, 1.25), 0.16, 0.035, lods=near)
    # A little roof of boards keeps the rain out of it.
    for side in (-1, 1):
        for i in range(4):
            slope = Matrix.Translation((TRACK, DOOR - 0.30 + i * 0.175, 1.78)) @ Matrix.Rotation(
                math.radians(side * 33), 4, "Y"
            )
            board = slope @ Matrix.Translation((side * 0.42, 0, 0.012 * (i % 2)))
            pit.box("path-dark" if (i + side) % 3 else "path", (0.88, 0.19, 0.034), board, 0.008, lods=(0, 1, 2))
        pit.beam(
            "timber", (TRACK + side * 0.60, DOOR - 0.02, 1.25), (TRACK, DOOR - 0.02, 1.70), 0.08, 0.02, lods=(0, 1)
        )
    pit.beam("timber", (TRACK, DOOR - 0.42, 1.78), (TRACK, DOOR + 0.34, 1.80), 0.085, 0.02, lods=(0, 1, 2))
    # A pick leans on the post, and a lantern hangs at the other one.
    lean = put(TRACK - 0.74, DOOR - 0.24, 0.0) @ Matrix.Rotation(math.radians(-15), 4, "X")
    items.handled(pit, "pick", lean)
    lamp = Vector((TRACK + 0.66, DOOR - 0.20, 0.86))
    pit.beam("timber", (TRACK + 0.47, DOOR - 0.02, 1.10), (lamp.x, lamp.y - 0.02, 1.13), 0.045, 0.012, lods=(0, 1))
    pit.add(kit.tube([lamp + UP * 0.26, lamp + UP * 0.17], [0.008, 0.008], 4), "stone-dark", lods=(0,))
    pit.add(
        kit.turned([(0.062, 0.0), (0.066, 0.02), (0.066, 0.13), (0.05, 0.14)], 8),
        "lamplight",
        Matrix.Translation(lamp),
        lods=(0, 1),
    )
    for z, r in ((-0.012, 0.075), (0.135, 0.080)):
        cap = [(r, 0.0), (r, 0.018), (0.02, 0.055 if z > 0 else 0.018)]
        pit.add(kit.turned(cap, 8), "stone-dark", Matrix.Translation(lamp + UP * z), lods=(0, 1))

    pit.part("track")
    bed = [
        (TRACK + side * (0.50 + 0.05 * math.sin(i * 1.9 + side)), DOOR + 0.2 - i * 0.34)
        for side in (-1, 1)
        for i in range(8)
    ]
    left, right = bed[:8], bed[8:]
    earth = bmesh.new()
    outline = left + [(TRACK, ENDS - 0.36)] + right[::-1]
    top = [earth.verts.new((TRACK + (x - TRACK) * 0.93, y, 0.030)) for x, y in outline]
    foot = [earth.verts.new((x, y - (0.04 if y < -2 else 0), -0.02)) for x, y in outline]
    earth.faces.new(top)
    for i in range(len(outline)):
        j = (i + 1) % len(outline)
        earth.faces.new((foot[i], foot[j], top[j], top[i]))
    pit.add(earth, "path-dark", tone=0.4, lods=(0, 1, 2))
    y = 1.1
    while y > ENDS:
        size = (0.72 + draw.uniform(-0.04, 0.04), 0.105, 0.045)
        pit.box(
            "timber-dark", size, put(TRACK, y, 0.022, draw.uniform(-3, 3)), 0.010, lods=(0, 1, 2) if y < 0 else (0, 1)
        )
        y -= 0.30
    for side in (-1, 1):
        pit.beam(
            "path", (TRACK + side * 0.24, 1.2, 0.088), (TRACK + side * 0.24, ENDS, 0.088), 0.050, 0.010, lods=(0, 1, 2)
        )
        pit.block(
            "timber", (0.13, 0.11, 0.17), (TRACK + side * 0.24, ENDS + 0.02, 0.05), (0, 0, 0), 0.03, lods=(0, 1, 2)
        )
    # What isn't ore goes on a heap.
    heap = kit.blob(0.50, 0.55, 0.3, 2, 4)
    pit.add(heap, "stone-dark", put(2.52, -1.02, 0.02), lods=(0, 1, 2))
    for i in range(16):
        a, far = i * 2.4, 0.16 + 0.036 * i
        rock = kit.blob(draw.uniform(0.06, 0.12), 0.75, 0.3, 1, i)
        at = put(2.52 + far * 0.75 * math.cos(a), -1.02 + far * 0.75 * math.sin(a), max(0.30 - 0.42 * far, 0.03))
        pit.add(rock, draw.choice(["stone", "stone-dark", "stone-deep"]), at, lods=(0, 1) if i % 3 == 0 else (0,))

    # The cart at the end of its track. deposit_works.gd takes it into the dark and out again.
    pit.part("cart")
    middle = ENDS + 0.62
    for side in (-1, 1):
        board = put(TRACK + side * 0.245, middle, 0.225) @ Matrix.Rotation(math.radians(side * 8), 4, "Y")
        pit.box("path", (0.035, 0.76, 0.30), board, 0.008, lods=(0, 1, 2))
        end = put(TRACK, middle + side * 0.36, 0.225) @ Matrix.Rotation(math.radians(-side * 5), 4, "X")
        pit.box("path", (0.50, 0.035, 0.30), end, 0.008, lods=(0, 1, 2))
        for y in (-0.36, 0.36):
            corner = put(TRACK + side * 0.262, middle + y, 0.215) @ Matrix.Rotation(math.radians(side * 8), 4, "Y")
            pit.box("stone-dark", (0.045, 0.06, 0.32), corner, 0.006, lods=(0, 1))
        for y in (-0.22, 0.22):
            hub = [Vector((TRACK + side * x, middle + y, 0.185)) for x in (0.205, 0.275)]
            pit.add(kit.tube(hub, [0.095, 0.095], 10), "stone-dark", lods=(0, 1, 2))
    pit.box("timber", (0.44, 0.72, 0.06), put(TRACK, middle, 0.20), 0.012, lods=(0, 1, 2))
    # A bow in front, for two hands.
    front = middle - 0.38
    bow = [
        Vector((TRACK + x, front - y, z))
        for x, y, z in ((-0.23, 0.0, 0.36), (-0.30, 0.34, 0.50), (0.30, 0.34, 0.50), (0.23, 0.0, 0.36))
    ]
    pit.add(kit.tube(bow, [0.017] * 4, 6), "stone-dark", lods=(0, 1))
    pit.part("ore")
    pit.add(
        kit.blob(0.26, 0.55, 0.25, 2, 3),
        "stone-dark",
        put(TRACK, middle, 0.44) @ Matrix.Diagonal((0.82, 1.22, 1, 1)),
        lods=(0, 1, 2),
    )
    for i in range(12):
        a, far = i * 2.4, 0.055 * math.sqrt(i + 0.5) * 1.2
        size = draw.uniform(0.085, 0.13)
        turn = Matrix.Rotation(draw.uniform(0, 3), 4, Vector((1, draw.random(), 1)).normalized())
        at = Matrix.Translation((TRACK + far * math.cos(a), middle + far * 1.5 * math.sin(a), 0.57 - 0.5 * far)) @ turn
        pit.box(
            ("clay", "orange", "stone-dark", "lamplight-dark")[i % 4], (size, size, size * 0.8), at, 0.02, lods=(0, 1)
        )

    pit.spot("work", (0.0, -1.3, 0.02), 180)
    pit.spot("work", (-1.35, -0.95, 0.02), 200)
    pit.spot("door", (TRACK, DOOR - 0.1, 0.03), 0)
    pit.spot("light", lamp + UP * 0.07)
    pit.finish(folder, budget=(12000, 3000, 900), drop=(0.0, 0.0))


if __name__ == "__main__":
    into = kit.start()
    for make in (quarry_crane, clay_works, mine):
        make(into)

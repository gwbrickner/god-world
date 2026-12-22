"""What the next era builds with: roof tiles, glass and brick. Shared by all of its buildings.

They sit on the same `Shell` as the thatched houses, so a home that a family rebuilds keeps its
shape and can still be told from its neighbours.
"""

import math
import sys
from dataclasses import replace
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit
import shell as parts
from shell import SLOPE, Shell

# Mostly one red, so a roof is one thing and not confetti.
TILES = (*("clay",) * 10, "clay-light", *("clay-warm",) * 3, "clay-dark")
BRICKS = (*("clay-light",) * 6, "clay", "clay-dark", "wall_shaded-warm")
CUT = ("stone-light", "stone-light", "stone")


def tile(wide: float, long: float, thick: float, steps: int) -> bmesh.types.BMesh:
    """One flat tile with a round end at y = 0, a little higher in the middle. Only what shows."""
    part = bmesh.new()
    half, bow = wide / 2, wide * 0.42
    rim = [(half, long)] + [
        (half * math.cos(math.pi * i / steps), bow * (1.0 - math.sin(math.pi * i / steps))) for i in range(steps + 1)
    ]
    rim.append((-half, long))
    top = [part.verts.new((x, y, thick + 0.012 * (1 - (x / half) ** 2))) for x, y in rim]
    foot = [part.verts.new((x, y, 0.0)) for x, y in rim]
    part.faces.new(reversed(top))
    # Its straight sides are hidden by the tiles beside it.
    for i in range(1, len(rim) - 2):
        part.faces.new((top[i], top[i + 1], foot[i + 1], foot[i]))
    part.normal_update()
    part.verts.layers.float.new("boxy")
    return part


def tiled(house: kit.Building, at: Matrix, wide: float, long: float, covered=None, paints=TILES, size=1.0) -> None:
    """Rows of tiles on a slope. `at` is the middle of its lower edge: x runs along it, y up the
    slope, and z out of it."""
    draw = house.random
    for level, across, course, thick, steps in ((0, 0.27, 0.28, 0.045, 4), (1, 0.52, 0.56, 0.06, 3)):
        across, course = across * size, course * size
        count = max(round(wide / across), 1)
        across = wide / count
        rows = max(math.ceil((long - 0.05) / course), 1)
        for row in range(rows):
            up = row * course
            shift = 0.5 * (row % 2)
            for i in range(count + row % 2):
                x = (i + 0.5 - shift) * across - wide / 2
                broad = across
                if row % 2 and i in (0, count):
                    # Half a tile at each end.
                    broad, x = across / 2, x + (across / 4 if i == 0 else -across / 4)
                where = at @ Vector((x, up + 0.05, 0.06))
                if covered and covered(where):
                    continue
                reach = min(course * 1.7, long - up)
                turn = Matrix.Rotation(draw.uniform(-0.022, 0.022), 4, "Z")
                lean = Matrix.Rotation(-thick * 1.05 / reach - draw.uniform(0.0, 0.012), 4, "X")
                spot = Matrix.Translation((x, up + draw.uniform(-0.010, 0.010), thick * 1.1))
                paint = draw.choice(paints)
                one = tile(broad - 0.012, reach, thick, steps)
                house.add(one, paint, at @ spot @ turn @ lean, closed=False, lods=(level,), tone=draw.uniform(0.3, 0.7))


def slope_of(shell: Shell, side: int, eaves: float, up: float = 0.10) -> Matrix:
    """The lower edge of a roof, as `tiled` wants it."""
    foot = shell.on_roof(side, eaves, up, 0.0)
    along, climb, out = Vector((0, side, 0)), Vector((-side * SLOPE, 0, SLOPE)), Vector((side * SLOPE, 0, SLOPE))
    turn = Matrix((along, climb, out)).transposed().to_4x4()
    return Matrix.Translation(foot) @ turn


def ridge_tiles(house: kit.Building, a: Vector, b: Vector, fat: float = 0.15) -> None:
    """Round tiles in a row, each a little over the next."""
    count = max(round((b - a).length / 0.40), 1)
    for i in range(count):
        p, q = a.lerp(b, i / count), a.lerp(b, min((i + 1.10) / count, 1.02))
        house.add(kit.tube([p, q], [fat, fat * 0.86], 8), house.random.choice(TILES[:5]), lods=(0, 1))
    house.add(kit.tube([a, b], [fat, fat], 5), TILES[0], lods=(2,))


def roof(house: kit.Building, shell: Shell, reach: float = 0.44, over: float = 0.36, front_only=False) -> None:
    """Both sides in tiles on boards, a board along each gable, and round tiles on the ridge."""
    length = shell.depth + 2 * over
    for side in (-1, 1):
        eaves = shell.half(side) / SLOPE + reach
        place = Matrix.Translation(shell.on_roof(side, eaves / 2, 0.0, 0.0)) @ Matrix.Rotation(
            side * math.pi / 4, 4, "Y"
        )
        if not front_only:
            house.box("timber-dark", (eaves - 0.03, length - 0.02, 0.10), place, 0.0, lods=(0, 1))
            house.box(TILES[0], (eaves, length, 0.20), place, 0.0, lods=(2,))
        tiled(house, slope_of(shell, side, eaves + 0.03), length + 0.04, eaves - 0.02, shell.covered)
        for end in (-1,) if front_only else (-1, 1):
            board = Matrix.Translation(shell.on_roof(side, eaves / 2 + 0.02, -0.11, end * (length / 2 - 0.02)))
            board = board @ Matrix.Rotation(side * math.pi / 4, 4, "Y")
            house.box("timber", (eaves + 0.02, 0.07, 0.22), board, 0.02, lods=(0, 1))
    top = shell.ridge + 0.20
    ridge_tiles(house, Vector((0, -length / 2 - 0.03, top)), Vector((0, length / 2 + 0.03, top)))


def clipped(points: list, rim: list) -> list:
    """A flat shape cut off at the edges of a pane. `rim` goes round it against the clock."""
    for i, a in enumerate(rim):
        b = rim[(i + 1) % len(rim)]
        out = (b[1] - a[1], a[0] - b[0])
        far = [(p[0] - a[0]) * out[0] + (p[1] - a[1]) * out[1] for p in points]
        kept = []
        for k, p in enumerate(points):
            m = (k + 1) % len(points)
            if far[k] <= 0:
                kept.append(p)
            if (far[k] <= 0) != (far[m] <= 0):
                t = far[k] / (far[k] - far[m])
                kept.append((p[0] + (points[m][0] - p[0]) * t, p[1] + (points[m][1] - p[1]) * t))
        points = kept
    return points


def pane(house: kit.Building, at: Matrix, wide: float, tall: float, rim=None, size: float = 0.105) -> None:
    """Small diamonds of glass in lead. `at` is the middle of its foot, with -y out of the wall.
    `rim` is its outline against the clock, if it isn't square."""
    back = bmesh.new()
    rim = rim or [(-wide / 2, 0), (wide / 2, 0), (wide / 2, tall), (-wide / 2, tall)]
    back.faces.new([back.verts.new((x, 0.0, z)) for x, z in rim])
    house.add(back, "stone-deep", at.copy(), closed=False, lods=(0,))
    glass = bmesh.new()
    tone = glass.verts.layers.float.new("tone")
    glass.verts.layers.float.new("boxy")
    high, lead = size * 1.45, 0.91
    for row in range(-1, math.ceil(tall / high) * 2 + 1):
        for i in range(-math.ceil(wide / size), math.ceil(wide / size) + 1):
            x, z = (i + 0.5 * (row % 2)) * size, row * high / 2
            corners = [
                (x - size / 2 * lead, z),
                (x, z - high / 2 * lead),
                (x + size / 2 * lead, z),
                (x, z + high / 2 * lead),
            ]
            corners = clipped(corners, rim)
            if len(corners) < 3:
                continue
            shade = house.random.random()
            verts = [glass.verts.new((a, -0.012, b)) for a, b in corners]
            for vert in verts:
                vert[tone] = shade
            glass.faces.new(verts)
    glass.normal_update()
    house.add(glass, "glass", at.copy(), closed=False, lods=(0,))
    far = bmesh.new()
    far.faces.new([far.verts.new((x, -0.015, z)) for x, z in rim])
    house.add(far, "glass", at.copy(), closed=False, lods=(1, 2))


def shutter(house: kit.Building, at: Matrix, wide: float, tall: float, paint: str) -> None:
    """A framed shutter with a small diamond cut in it. `at` is the middle of its foot."""
    house.box(paint, (wide, 0.045, tall), at.copy(), 0.012, lods=(0, 1))
    for z, high in ((0.05, tall * 0.42), (tall * 0.42 + 0.10, tall * 0.58 - 0.15)):
        inset = at @ Matrix.Translation((0, -0.022, z))
        house.add(brick(wide - 0.10, high, 0.013), paint + "-light", inset, closed=False, lods=(0,))
    gem = bmesh.new()
    z = tall * 0.42 + 0.10 + (tall * 0.58 - 0.15) / 2
    gem.faces.new([gem.verts.new((x, -0.0355, z + y)) for x, y in ((-0.032, 0), (0, -0.05), (0.032, 0), (0, 0.05))])
    house.add(gem, paint + "-deep", at.copy(), closed=False, lods=(0,))


def flower_box(house: kit.Building, at: Matrix, wide: float, paint: str = "clay") -> None:
    """A clay box full of flowers, under a window. `at` is the middle of the sill."""
    draw = house.random
    house.box(paint, (wide, 0.17, 0.14), at @ Matrix.Translation((0, -0.20, -0.04)), 0.025, lods=(0, 1))
    before = house.now
    house.part("flowers")
    count = max(int(wide / 0.10), 3)
    bloom = draw.choice(
        [("clothes_warm", "snow"), ("second", "snow"), ("lamplight", "snow"), ("clothes_warm", "orange")]
    )
    bloom = tuple(paint if paint != "second" else "clothes_warm-light" for paint in bloom)
    for i in range(count):
        x = (i + 0.5) / count * (wide - 0.06) - (wide - 0.06) / 2
        spot = at @ Matrix.Translation((x, -0.20 + draw.uniform(-0.04, 0.03), 0.12 + draw.uniform(0, 0.03)))
        house.add(
            kit.blob(draw.uniform(0.07, 0.10), 0.8, 0.25, 1, i),
            draw.choice(["green", "green-light"]),
            spot,
            lods=(0, 1),
        )
        for _ in range(3):
            petal = Matrix.Translation((draw.uniform(-0.06, 0.06), draw.uniform(-0.08, 0.0), draw.uniform(0.04, 0.10)))
            house.add(kit.blob(draw.uniform(0.026, 0.040), 0.8, 0.0, 0), draw.choice(bloom), spot @ petal, lods=(0,))
    house.part(before)


def window(
    house: kit.Building, at: Matrix, wide: float, tall: float, shutters: str = "", flowers: bool = False, broad=0.0
) -> None:
    """Two casements of leaded glass in a pale frame, set in timber. `at` is the middle of its
    sill, with -y out of the wall."""

    def box(paint, size, x, y, z, bevel=0.015, lods=(0, 1)):
        house.box(paint, size, at @ Matrix.Translation((x, y, z)), bevel, lods=lods)

    for side in (-1, 1):
        box("timber", (0.10, 0.20, tall), side * (wide / 2 - 0.05), 0, 0, 0.02)
    box("timber", (wide + 0.10, 0.22, 0.11), 0, 0, tall - 0.06, 0.025)
    box("stone-light", (wide + 0.18, 0.30, 0.075), 0, -0.03, -0.065, 0.025)
    leaf, high = (wide - 0.20) / 2, tall - 0.08
    for side in (-1, 1):
        x = side * leaf / 2
        for edge in (-1, 1):
            box("wall_lit", (0.040, 0.05, high), x + edge * (leaf / 2 - 0.020), -0.05, 0.01, 0.0, (0,))
        for z in (0.01, high - 0.03):
            box("wall_lit", (leaf, 0.05, 0.045), x, -0.05, z, 0.0, (0,))
        pane(house, at @ Matrix.Translation((x, -0.045, 0.045)), leaf - 0.07, high - 0.08)
    if shutters:
        broad = broad or wide * 0.44
        for side in (-1, 1):
            fold = Matrix.Translation((side * (wide / 2 + 0.015), -0.055, 0.0)) @ Matrix.Rotation(side * 0.10, 4, "Z")
            shutter(house, at @ fold @ Matrix.Translation((side * broad / 2, 0, 0.0)), broad, tall - 0.02, shutters)
    if flowers:
        flower_box(house, at, wide - 0.06)
    house.spot("light", at @ Vector((0.0, -0.55, tall / 2)))


def in_wall(shell: Shell, side: int, along: float, z: float) -> Matrix:
    """The middle of a window's sill as `window` wants it: the front for 0, else a side."""
    return parts.window_place(shell, side, along, z) @ Matrix.Rotation(math.pi / 2, 4, "Z")


def brick(wide: float, tall: float, deep: float = 0.035, slim: float = 0.014) -> bmesh.types.BMesh:
    """The front of a brick, its edges sloping back into the mortar. The middle of its foot is at 0."""
    part = bmesh.new()
    out = [(-wide / 2, 0), (wide / 2, 0), (wide / 2, tall), (-wide / 2, tall)]
    near = [
        (-wide / 2 + slim, slim),
        (wide / 2 - slim, slim),
        (wide / 2 - slim, tall - slim),
        (-wide / 2 + slim, tall - slim),
    ]
    a = [part.verts.new((x, 0.0, z)) for x, z in out]
    b = [part.verts.new((x, -deep, z)) for x, z in near]
    part.faces.new(b)
    for i in range(1, 4):  # nobody looks at a brick from below
        j = (i + 1) % 4
        part.faces.new((a[i], a[j], b[j], b[i]))
    part.normal_update()
    part.verts.layers.float.new("boxy")
    return part


def bricks(house: kit.Building, at: Matrix, left: float, right: float, low: float, high: float, limit=None) -> None:
    """A wall of bricks from `left` to `right`, on a wall with -y out of it. `limit` can
    say how far the bricks go to either side at some height, for a gable."""
    draw = house.random
    rows = max(round((high - low) / 0.115), 1)
    tall = (high - low) / rows
    for row in range(rows):
        z, x = low + row * tall, left - (0.14 if row % 2 else 0.0)
        while x < right - 0.02:
            most = limit(z + tall / 2) if limit else 99.0
            a, b = max(x, left, -most), min(x + 0.28, right, most)
            x += 0.28
            if b - a < 0.05:
                continue
            spot = Matrix.Translation(((a + b) / 2, 0.0, z))
            one = brick(b - a - 0.012, tall - 0.012, 0.028 + draw.uniform(-0.005, 0.006))
            house.add(one, draw.choice(BRICKS), at @ spot, closed=False, lods=(0,), tone=draw.uniform(0.25, 0.75))


def sides_of(shell: Shell) -> list:
    """The four walls: a place with -y out and x along it, its left and right end, and which
    side it is: 0 the front, 1 and -1 the sides, 2 the back."""
    front = -shell.front
    return [
        (Matrix.Translation((0, -front, 0)), -shell.left, shell.right, 0),
        (Matrix.Translation((shell.right, 0, 0)) @ Matrix.Rotation(math.pi / 2, 4, "Z"), -front, front, 1),
        (Matrix.Translation((0, front, 0)) @ Matrix.Rotation(math.pi, 4, "Z"), -shell.right, shell.left, 2),
        (Matrix.Translation((-shell.left, 0, 0)) @ Matrix.Rotation(-math.pi / 2, 4, "Z"), -front, front, -1),
    ]


def brick_foot(house: kit.Building, shell: Shell, door: int, high: float = 0.74, gap: float = 0.84) -> None:
    """Bricks between the posts from the ground stones up to a rail, all round. `door` is the
    side with the door in it."""
    for at, left, right, side in sides_of(shell):
        thin = Matrix.Translation(((left + right) / 2, 0.0, 0.28))
        house.box("path-light", (right - left - 0.06, 0.05, high - 0.28), at @ thin, 0.0, lods=(0,))
        house.box("clay-light", (right - left - 0.06, 0.07, high - 0.28), at @ thin, 0.0, lods=(1, 2))
        out = at @ Matrix.Translation((0, -0.018, 0))
        spans = [(left, -gap), (gap, right)] if side == door else [(left, right)]
        for a, b in spans:
            bricks(house, out, a + 0.05, b - 0.05, 0.30, high)
            ends = [at @ Vector((x, -0.02, high + 0.05)) for x in (a, b)]
            house.beam("timber", ends[0], ends[1], 0.13, 0.03)


def brick_gable(house: kit.Building, shell: Shell) -> None:
    """Bricks in the front gable, between the timbers."""
    for at, _, _, side in sides_of(shell):
        if side != 0:
            continue  # the back is plaster: bricks are dear
        out = at @ Matrix.Translation((0, -0.004, 0))
        # The roof lies over their upper ends.
        bricks(house, out, -shell.main, shell.main, shell.wall + 0.10, shell.ridge - 0.1, lambda z: shell.ridge - z)


def footing(house: kit.Building, shell: Shell, door: int, gap: float = 0.62) -> None:
    """One row of cut stones round the house."""
    draw = house.random
    middle = (shell.right - shell.left) / 2
    wide = shell.left + shell.right
    house.block("stone-dark", (wide + 0.05, shell.depth + 0.05, 0.38), (middle, 0, -0.1), bevel=0.0, lods=(0,))
    house.block("stone", (wide + 0.22, shell.depth + 0.22, 0.40), (middle, 0, -0.1), bevel=0.05, lods=(1, 2))
    house.block("timber-light", (wide - 0.36, shell.depth - 0.36, 0.42), (middle, 0, -0.1), bevel=0.0, lods=(0, 1))
    for at, left, right, side in sides_of(shell):
        left, right = left - 0.09, right + 0.09
        count = round((right - left) / 0.52)
        for i in range(count):
            x = left + (i + 0.5) * (right - left) / count
            if side == door and abs(x) < gap:
                continue
            one = brick((right - left) / count - 0.010, 0.40 + draw.uniform(-0.012, 0.012), 0.10, 0.030)
            house.add(one, draw.choice(CUT), at @ Matrix.Translation((x, 0.0, -0.10)), closed=False, lods=(0,))


def chimney(
    house: kit.Building, shell: Shell, x: float, y: float, wide: float = 0.62, above: float = 0.90, foot=None
) -> None:
    """A straight stack of bricks with a wider top and one or two pots."""
    foot = shell.ridge - abs(x) - 0.55 if foot is None else foot
    top = shell.ridge + above
    deep = wide * 1.25
    core = Matrix.Translation((x, y, foot))
    house.box("path-light", (wide, deep, top - foot), core, 0.0, lods=(0,))
    house.box("clay-light", (wide + 0.05, deep + 0.05, top - foot), core, 0.0, lods=(1, 2))
    for turn, half, broad in ((0, deep / 2, wide), (90, wide / 2, deep), (180, deep / 2, wide), (270, wide / 2, deep)):
        at = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(turn), 4, "Z")
        bricks(house, at @ Matrix.Translation((0, -half, 0)), -broad / 2 - 0.02, broad / 2 + 0.02, foot, top)
    for i, (more, tall, paint) in enumerate(
        ((0.16, 0.09, "clay-light"), (0.28, 0.10, "clay"), (0.20, 0.07, "stone-light"))
    ):
        z = top + (0.0, 0.09, 0.19)[i]
        house.block(
            paint, (wide + more, deep + more, tall), (x, y, z), bevel=0.02, lods=(0, 1, 2) if i == 1 else (0, 1)
        )
    pot = [(0.12, 0.0), (0.105, 0.05), (0.095, 0.26), (0.125, 0.29), (0.12, 0.35)]
    for way in (-1, 1):
        house.add(kit.turned(pot, 8), "clay", Matrix.Translation((x, y + way * deep * 0.24, top + 0.25)), lods=(0, 1))
    house.spot("smoke", (x, y - deep * 0.24, top + 0.68))


def hood(house: kit.Building, at: Matrix, wide: float) -> None:
    """A small tiled roof over a door, on two brackets. `at` is the middle of its upper edge,
    with -y out of the wall."""
    lean = math.radians(34)
    deep = 0.62
    foot = Matrix.Translation((0, -deep * math.cos(lean), -deep * math.sin(lean))) @ Matrix.Rotation(lean, 4, "X")
    house.box(
        "timber-dark", (wide - 0.04, deep, 0.05), at @ foot @ Matrix.Translation((0, deep / 2, -0.05)), 0.0, lods=(0, 1)
    )
    tiled(house, at @ foot, wide, deep, size=0.72)
    house.box("clay", (wide, deep, 0.07), at @ foot @ Matrix.Translation((0, deep / 2, 0.0)), 0.0, lods=(2,))
    for side in (-1, 1):
        x = side * (wide / 2 - 0.10)
        a, b, c = (at @ Vector(p) for p in ((x, 0.0, -0.86), (x, -0.44, -0.40), (x, 0.05, -0.40)))
        house.beam("timber", a, b, 0.08, 0.02, lods=(0, 1))
        house.beam("timber", c, b + (b - c) * 0.12, 0.08, 0.02, lods=(0, 1))


def door(house: kit.Building, shell: Shell, paint: str, wide: float = 0.84, tall: float = 1.52) -> None:
    """A framed door with panels and a small leaded light, under the same round top as ever."""
    y0 = shell.front
    at = Matrix.Translation((0.0, y0, 0.20))
    house.add(kit.extruded(kit.arch(wide + 0.30, tall + 0.17, 0.42), 0.22, 0.04), "timber", at.copy(), lods=(0, 1, 2))
    leaf = kit.extruded(kit.arch(wide, tall, 0.29, 8), 0.30, 0.02)
    house.add(leaf, paint, at.copy(), lods=(0, 1, 2))
    face = at @ Matrix.Translation((0, -0.15, 0))
    for x in (-wide / 4, wide / 4):
        house.box(
            paint + "-light",
            (wide / 2 - 0.11, 0.035, tall * 0.44),
            face @ Matrix.Translation((x, 0, 0.09)),
            0.014,
            lods=(0,),
        )
    light = (wide * 0.56, tall * 0.26)
    frame = face @ Matrix.Translation((0, 0, tall * 0.57))
    house.box(
        paint + "-dark",
        (light[0] + 0.08, 0.05, light[1] + 0.08),
        frame @ Matrix.Translation((0, 0, -0.04)),
        0.012,
        lods=(0, 1),
    )
    pane(house, frame @ Matrix.Translation((0, -0.028, 0)), *light, size=0.085)
    for z in (0.30, 0.78):
        house.box(
            "stone-deep", (0.22, 0.02, 0.045), face @ Matrix.Translation((-wide / 2 + 0.13, -0.02, z)), 0.006, lods=(0,)
        )
    knob = face @ Matrix.Translation((wide / 2 - 0.07, -0.045, 0.74))
    house.add(kit.blob(0.034, 1.0, 0.0, 1), "lamplight", knob, lods=(0,))
    house.spot("door", (0.0, y0 - 0.65, 0.0))


def steps(house: kit.Building, shell: Shell, wide: float = 1.30) -> None:
    """Two cut steps."""
    y = shell.front
    house.block("stone-light", (wide, 0.52, 0.15), (0, y - 0.21, -0.04), bevel=0.035, lods=(0, 1))
    house.block("stone-light", (wide - 0.26, 0.34, 0.27), (0, y - 0.12, -0.04), bevel=0.035, lods=(0, 1))


def dormer(house: kit.Building, shell: Shell, side: int, y: float, paint: str) -> None:
    """A small window with its own tiled gable, looking out of the roof."""
    small = replace(parts.dormer_shell(shell), depth=1.35)
    at = Matrix.Translation((side * (shell.main + 0.02 - small.depth / 2), y, shell.wall + 0.05))
    at = at @ Matrix.Rotation(side * math.pi / 2, 4, "Z")

    def under(spot: Vector) -> bool:
        # The big roof climbs as steeply as this one runs back into it.
        return spot.z < spot.y + small.depth / 2 - 0.02 + 0.10

    def build() -> None:
        parts.walls(house, small)
        for way in (-1, 1):
            x = way * (small.left - 0.02)
            house.beam("timber", (x, small.front - 0.02, 0.1), (x, small.front - 0.02, small.wall + 0.04), 0.12, 0.025)
        house.beam("timber", (-0.62, small.front - 0.02, 1.08), (0.62, small.front - 0.02, 1.08), 0.12, 0.025)
        window(house, in_wall(small, 0, 0.0, 0.42), 0.62, 0.60)
        # Its roof goes back as far as the big one lets it.
        roof(house, replace(small, covered=under), reach=0.16, over=0.20, front_only=True)

    parts.moved(house, at, build)


def open_for_dormer(shell: Shell, side: int, y: float) -> Shell:
    """The big roof without the tiles that a dormer stands in."""

    def under(at: Vector) -> bool:
        height = at.z - shell.wall - 0.05
        beside = abs(at.y - y)
        return at.x * side > 0 and -0.05 < height < 1.62 - beside and beside < 0.60

    return replace(shell, covered=under, open_side=side)


def creeper(house: kit.Building, at: Matrix, wide: float, tall: float, leaves: int, free=None) -> None:
    """Ivy on a wall. It starts at the foot of `at`, whose -y is out of the wall, spreads to both
    sides and thins out toward the top. `free` can say of a point that it may grow there."""
    draw = house.random
    stems = []
    for k in range(5):
        x, z = draw.uniform(-0.10, 0.10), 0.0
        way = (k - 2) * 0.22
        line = [Vector((x, -0.02, z))]
        while z < tall * (1.0 - 0.13 * abs(k - 2)) and abs(x) < wide / 2:
            way += draw.uniform(-0.30, 0.30) - x * 0.25
            x, z = x + way * 0.20, z + 0.20
            if free and not free(x, z):
                break
            line.append(Vector((x, -0.02, z)))
        if len(line) > 1:
            stems.append(line)
            radii = [0.024 * (1.0 - 0.8 * i / len(line)) for i in range(len(line))]
            house.add(kit.tube(line, radii, 4), "timber-dark", at.copy(), lods=(0,))
    for i in range(leaves):
        line = draw.choice(stems)
        where = draw.random() ** 1.25 * (len(line) - 1)
        spot = line[int(where)].lerp(line[min(int(where) + 1, len(line) - 1)], where % 1.0)
        thin = 1.0 - 0.6 * spot.z / tall
        x, z = spot.x + draw.gauss(0, 0.12) * thin, spot.z + draw.gauss(0.02, 0.08)
        if z < 0.03 or (free and not free(x, z)):
            continue
        # A leaf hangs a little off the wall, its tip down.
        size = draw.uniform(0.075, 0.130) * (0.7 + 0.3 * thin)
        leaf = bmesh.new()
        shape = ((0.0, 0.55), (0.62, 0.42), (0.78, -0.10), (0.34, -0.38), (0.0, -1.0), (-0.34, -0.38), (-0.78, -0.10))
        shape = (*shape, (-0.62, 0.42))
        middle = leaf.verts.new((0.0, -0.30 * size, 0.05 * size))
        rim = [leaf.verts.new((a * size, 0.0, b * size)) for a, b in shape]
        for j in range(len(rim)):
            leaf.faces.new((middle, rim[(j + 1) % len(rim)], rim[j]))
        leaf.normal_update()
        if leaf.faces[:][0].normal.y > 0:
            bmesh.ops.reverse_faces(leaf, faces=leaf.faces[:])
        turn = Matrix.Rotation(draw.uniform(-0.7, 0.7), 4, "Y") @ Matrix.Rotation(draw.uniform(-0.45, 0.10), 4, "X")
        place = at @ Matrix.Translation((x, -0.05 - draw.uniform(0.0, 0.07) * thin, z)) @ turn
        paint = draw.choice(["green", "green", "green-dark", "green-light"])
        house.add(leaf, paint, place, closed=False, lods=(0, 1) if i % 3 == 0 else (0,))

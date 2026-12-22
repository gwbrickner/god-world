"""What the years do to a house, as a model that lies over it: `house_age_03` over `house_03`, at
the same place and with the same turn. Only one of its states shows: `old` for a house that has
stood for many years, and `empty` for one where nobody lives.

blender --background --factory-startup --python models/age.py -- <folder> [first] [last]
"""

import math
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import house as homes
import kit
import shell as parts

BUDGET = {"old": (5900, 1450, 390), "empty": (5900, 1450, 390)}

# How long a tuft's blades are, as a share of the tallest.
SHORTEST = 0.55


def beside(shell: parts.Shell, side: int, along: float, out: float = 0.0) -> Vector:
    """A point on the ground next to a wall. `side` is -1 or 1 for the sides, 0 for the front
    and 2 for the back, and `along` runs along that wall."""
    if side in (0, 2):
        return Vector((along, (shell.front - out) * (1 if side == 0 else -1), 0.0))
    return Vector((side * (shell.half(side) + out), along, 0.0))


def weeds(house: kit.Building, at: Vector, tall: float, count: int = 5) -> None:
    """A tuft of grass, and in the high ones a dock with its brown seeds."""
    draw = house.random
    for i in range(count):
        way = Vector((math.cos(i * 2.4), math.sin(i * 2.4), 0.0))
        high = tall * draw.uniform(SHORTEST, 1.0)
        foot = at + way * draw.uniform(0.01, 0.07)
        line = [foot, foot + way * high * 0.14 + Vector((0, 0, high * 0.6)), foot + way * high * 0.42]
        line[2].z += high
        paint = draw.choice(["grass", "grass-dark", "near_hills"])
        house.add(kit.tube(line, [0.017, 0.015, 0.003], 3), paint, lods=(0, 1) if i < 2 else (0,))
    if tall > 0.45:
        stem = [at, at + Vector((0.02, 0.01, tall * 1.25))]
        house.add(kit.tube(stem, [0.012, 0.008], 3), "timber-light", lods=(0, 1))
        house.add(kit.blob(0.035, 2.8, 0.2, 1, tall), "timber-light", Matrix.Translation(stem[1]), lods=(0, 1))


def ivy(house: kit.Building, shell: parts.Shell, side: int, high: float, leaves: int) -> None:
    """It climbs up a corner of the front, and spreads round it onto the side."""
    draw = house.random
    corner = side * shell.half(side)
    top = min(high, shell.ridge - shell.half(side) - 0.15)
    for way in (0.0, 0.5):
        stem = [Vector((corner - side * (0.18 + way * 0.07 * i), shell.front - 0.05, top * i / 4)) for i in range(5)]
        house.add(kit.tube(stem, [0.026, 0.022, 0.02, 0.016, 0.008], 4), "timber-dark", lods=(0, 1))
    for i in range(leaves):
        # Thick at the foot, thin at the top.
        up = draw.random() ** 1.4
        far = draw.uniform(-0.45, 0.62) * (1.0 - 0.5 * up)
        if far < 0:
            at = Vector((corner + side * 0.05, shell.front - far, 0.1 + up * top))
            flat = Matrix.Rotation(math.pi / 2, 4, "Y")
        else:
            at = Vector((corner - side * far, shell.front - 0.07, 0.1 + up * top))
            flat = Matrix.Rotation(math.pi / 2, 4, "X")
        size = draw.uniform(0.075, 0.125)
        tilt = Matrix.Rotation(draw.uniform(-0.5, 0.5), 4, "X") @ Matrix.Rotation(draw.uniform(-0.5, 0.5), 4, "Y")
        leaf = kit.blob(size, 0.42, 0.25, 1, i * 1.3)
        paint = draw.choice(["leaves", "leaves", "leaves-dark", "leaves-light"])
        house.add(
            leaf,
            paint,
            Matrix.Translation(at) @ tilt @ flat,
            lods=(0, 1, 2) if i % 9 == 0 else (0, 1) if i % 3 == 0 else (0,),
        )


def quiet_side(own: dict) -> tuple[int, float]:
    """The half of the roof that has room: away from the dormer and the chimney."""
    x, y, _ = own["chimney"]
    side = -own["side"] if own["shape"] == "tall" else (-1 if x > 0 else 1)
    return side, -0.75 if y > 0 else 0.75


def grey_straw(house: kit.Building, shell: parts.Shell, count: int) -> None:
    """Straw that the weather has turned grey, in streaks down the roof."""
    draw = house.random
    paints = ("path-dark", "path-deep", "roof-dark", "roof-deep")
    near, all_along = kit.Straw(draw, paints), kit.Straw(draw, paints)
    length = shell.depth + 0.7
    for i in range(count):
        side = 1 if i % 2 else -1
        if i % 10 < 2:
            along, down = draw.uniform(-0.5, 0.5) * length, draw.uniform(0.75, 1.3)
        y, low = along + draw.gauss(0, 0.2), down + (i % 10) // 2 * 0.34 + draw.uniform(-0.1, 0.1)
        tip = shell.on_roof(side, low, 0.44, y)
        if low > shell.half(side) / parts.SLOPE + 0.45 or shell.covered and shell.covered(tip):
            continue
        out = Vector((side, 0, 1)).normalized()
        straw = all_along if i % 3 == 0 else near
        straw.bundle(shell.on_roof(side, low - 0.5, 0.35, y), tip, out, 0.22, 0.08)
    near.add_to(house, lods=(0,))
    all_along.add_to(house, lods=(0, 1, 2))


def mended_roof(house: kit.Building, shell: parts.Shell, side: int, y: float) -> None:
    """New straw where the rain came in."""
    straw = kit.Straw(house.random, ("roof-light", "roof-straw"))
    out = Vector((side, 0, 1)).normalized()
    for row in range(3):
        for i in range(5):
            along = y + (i - 2) * 0.25 + (0.06 if row % 2 else -0.03)
            down = 1.62 - row * 0.32
            root, tip = shell.on_roof(side, down - 0.46, 0.42, along), shell.on_roof(side, down, 0.50, along)
            straw.bundle(root, tip, out, 0.28, 0.09)
    straw.add_to(house, lods=(0, 1, 2))
    for i in (-1, 1):
        rod = [shell.on_roof(side, 1.02, 0.60, y - 0.66), shell.on_roof(side, 1.02 + i * 0.03, 0.60, y + 0.66)]
        house.add(kit.tube(rod, [0.022, 0.022], 4), "timber-light", lods=(0, 1))


def hole_in_the_roof(house: kit.Building, shell: parts.Shell, side: int, y: float) -> None:
    """The straw has fallen in, and the laths show."""
    draw = house.random
    out, up = Vector((side, 0, 1)).normalized(), Vector((-side, 0, 1)).normalized()
    along = (-out).cross(up)
    flat = Matrix((along, -out, up)).transposed().to_4x4()
    place = Matrix.Translation(shell.on_roof(side, 1.18, 0.50, y)) @ flat
    outline = kit.ragged(draw, 0.52, 0.42, 13, 0.24)
    dark = kit.layered(outline, [(1.0, 0.0)], True)
    house.add(dark, "dark_wood-deep", place, tone=0.2, closed=False, lods=(0, 1, 2))
    for i in range(3):
        a = shell.on_roof(side, 0.92 + i * 0.26, 0.52, y - 0.42 + abs(i - 1) * 0.12)
        b = shell.on_roof(side, 0.94 + i * 0.26, 0.52, y + 0.42 - abs(i - 1) * 0.12)
        house.add(kit.tube([a, b], [0.028, 0.024], 5), "timber-light", lods=(0, 1))
    straw = kit.Straw(draw, ("roof-deep", "roof-dark", "roof"))
    for i in range(13):
        angle = math.tau * i / 13
        rim = Vector((outline[i][0], 0.0, outline[i][1]))
        turn = Vector((math.cos(angle) + draw.uniform(-0.5, 0.5), 0.0, math.sin(angle) - 0.5)).normalized()
        root = place @ (rim + turn * 0.30 + Vector((0, 0.02, 0)))
        tip = place @ (rim - turn * draw.uniform(0.02, 0.16) + Vector((0, -0.05, 0)))
        straw.bundle(root, tip, out, 0.20, 0.07)
    straw.add_to(house, lods=(0, 1))


def boards(house: kit.Building, base: Matrix, size: float) -> None:
    """Two planks nailed over a window. `base` is the middle of its sill, facing +x."""
    for turn in (24, -19):
        at = (
            base
            @ Matrix.Translation((0.17 + (turn > 0) * 0.045, 0, size / 2))
            @ Matrix.Rotation(math.radians(turn), 4, "X")
        )
        plank = at @ Matrix.Translation((0, 0, -0.075))
        house.box("path-dark", (0.04, size + 0.34, 0.15), plank, 0.012, lods=(0, 1, 2))
        for end in (-1, 1):
            nail = at @ Matrix.Translation((0.025, end * (size / 2 + 0.08), 0))
            house.add(kit.blob(0.018, 1.0, 0.0, 0), "stone-deep", nail, lods=(0,))


def prop(house: kit.Building, shell: parts.Shell, own: dict, side: int) -> None:
    """A pole that holds up a wall that leans, where no window is."""
    taken = [along for each, along, *_ in own["windows"] if each == side]
    y = max(
        (i * 0.2 * (shell.depth / 2 - 0.4) - (shell.depth / 2 - 0.4) for i in range(11)),
        key=lambda at: min([abs(at - along) for along in taken] or [at]),
    )
    top = (shell.ridge - shell.half(side)) * 0.74
    wall = side * (shell.half(side) + 0.06)
    house.beam("timber-light", (wall + side * 0.46, y, 0.0), (wall, y, top), 0.12, 0.03, lods=(0, 1, 2))
    house.beam("timber", (wall, y - 0.32, top), (wall, y + 0.32, top), 0.10, 0.03, lods=(0, 1))
    house.block("stone", (0.24, 0.28, 0.13), (wall + side * 0.44, y, 0), (0, 0, 12), 0.04, lods=(0, 1))


def build(folder: str, number: int) -> None:
    own = homes.plan(number)
    shell, long = own["shell"], own["shape"] == "long"
    house = kit.Building("house_age" if number == 1 else f"house_age_{number:02}", seed=number * 53 + 7, part="old")
    turned = Matrix.Rotation(math.pi / 2, 4, "Z") if long else Matrix()
    draw = house.random
    side, y = quiet_side(own)
    ivy_side = -1 if draw.random() < 0.5 else 1
    if own["shape"] == "wing":
        ivy_side = -own["side"]

    grey_straw(house, homes.roof_of(own), 60)
    parts.moss(house, homes.roof_of(own), 48, 1.25)
    mended_roof(house, shell, side, y)
    ivy(house, shell, ivy_side, 1.9, 46)
    # Never at the lean-to of a wing or at the door of a long house.
    prop(house, shell, own, {"wing": ivy_side, "long": -1}.get(own["shape"], -ivy_side))
    for i in range(9):
        where = (0, 1, -1)[i % 3]
        half = shell.depth / 2 if where else shell.main
        along = draw.uniform(0.45, 0.95) * half * draw.choice((-1, 1))
        weeds(house, beside(shell, where, along, 0.14), draw.uniform(0.16, 0.28), 4)

    house.part("empty")
    grey_straw(house, homes.roof_of(own), 78)
    parts.moss(house, homes.roof_of(own), 40, 1.35)
    hole_in_the_roof(house, shell, side, y)
    ivy(house, shell, ivy_side, 2.6, 60)
    for each, along, z, size in own["windows"]:
        if each == 0 and z > 2:
            continue  # nobody climbs up to the gable for that
        boards(house, parts.window_place(shell, each, along, z), size)
    face = parts.front_of(shell) if long else shell

    def across() -> None:
        for z, turn in ((0.62, 9), (1.16, -13)):
            at = (0.02, face.front - 0.235, z)
            house.block("path-dark", (1.24, 0.045, 0.16), at, (0, turn, 0), 0.012, lods=(0, 1, 2))
        for x in (-0.42, -0.12, 0.16, 0.45):
            weeds(house, Vector((x, face.front - 0.56, 0.0)), draw.uniform(0.3, 0.5), 4)

    parts.moved(house, turned, across)
    for i in range(20):
        where = (0, 1, -1, 2)[i % 4]
        half = shell.depth / 2 if where in (1, -1) else shell.main
        along = (draw.uniform(0.35, 1.0) if where == 0 else draw.uniform(0.0, 1.0)) * half * draw.choice((-1, 1))
        weeds(house, beside(shell, where, along, draw.uniform(0.12, 0.34)), draw.uniform(0.3, 0.62), 4)
    house.finish(folder, homes.bend_of(own), BUDGET, drop=(0.02, 0.06))


if __name__ == "__main__":
    into = kit.start()
    given = [int(word) for word in sys.argv[sys.argv.index("--") + 2 :]]
    first = given[0] if given else 1
    for each in range(first, max(first, *given[1:2] or [1]) + 1):
        build(into, each)

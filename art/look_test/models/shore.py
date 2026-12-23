"""The day everything starts: the wreck the first families came with, a small boat, and what
washed ashore.

blender --background --factory-startup --python models/shore.py -- <folder> [names]
"""

import math
import random
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import kit
import works


def put(x: float, y: float, z: float, turn: float = 0.0) -> Matrix:
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(turn), 4, "Z")


class Hull:
    """The shape of a wooden boat. `t` goes from stern to bow, `s` from one rail (-1) down
    under the keel (0) to the other rail (1). The bow points to +x."""

    def __init__(self, thing: kit.Building, length: float, beam: float, high: float, stern: float, lies: Matrix):
        self.thing, self.length, self.beam, self.high, self.stern, self.lies = thing, length, beam, high, stern, lies

    def half(self, t: float) -> tuple[float, float]:
        """Half the width there, and how high the rail is."""
        full = max(1 - abs(2 * t - 1) ** 2.4, 0.0) ** 0.62
        if t < 0.5:
            full = max(full, self.stern)
        return self.beam * max(full, 0.03), self.high * (1 + 0.42 * (2 * t - 1) ** 2 + 0.25 * t**4)

    def at(self, t: float, s: float, inward: float = 0.0) -> Vector:
        wide, rail = self.half(t)
        angle = s * math.pi / 2
        y, z = wide * math.sin(angle), rail * (1 - max(math.cos(angle), 0.0) ** 1.15)
        out = Vector((0, y / wide**2, (z - rail) / rail**2)).normalized()
        rake = self.length * 0.06 * (z / self.high) * max(2 * t - 1, 0) ** 3
        return Vector((self.length * (t - 0.5) + rake, y, z)) - out * inward

    def plank(self, paint: str, t: tuple, s: tuple, thick: float, lods=None, tone=None) -> None:
        """One bent board of the skin."""
        part = bmesh.new()
        rows = []
        steps = 4
        for i in range(steps + 1):
            along = t[0] + (t[1] - t[0]) * i / steps
            corners = ((s[0], 0.0), (s[1], 0.0), (s[1], thick), (s[0], thick))
            rows.append([part.verts.new(self.at(along, u, deep)) for u, deep in corners])
        for a, b in zip(rows, rows[1:], strict=False):
            for k in range(4):
                j = (k + 1) % 4
                part.faces.new((a[k], a[j], b[j], b[k]))
        part.faces.new(reversed(rows[0]))
        part.faces.new(rows[-1])
        self.thing.add(part, paint, self.lies.copy(), tone=tone, lods=lods)

    def painted(self, paint: str, t: tuple, s: tuple, bare: list, draw, inward: float = -0.007) -> None:
        """A coat of old paint on the boards. It has come off round the places in `bare`."""
        part = bmesh.new()
        rows = 5
        # Where the paint starts and stops, at each height. Between two heights the edge runs slanted.
        edges = []
        for _ in range(rows + 1):
            line = [t[0] + draw.uniform(0.0, 0.03)]
            for middle, half in bare:
                open_at, gap = middle + draw.uniform(-0.006, 0.006), half * draw.uniform(0.05, 1.0)
                line += [open_at - gap, open_at + gap]
            edges.append([*line, t[1]])
        for row in range(rows):
            low, high = (s[0] + (s[1] - s[0]) * (row + k) / rows for k in (0, 1))
            for piece in range(0, len(edges[0]), 2):
                a, b = edges[row][piece : piece + 2], edges[row + 1][piece : piece + 2]
                steps = max(1, round((a[1] - a[0]) / 0.07))
                for i in range(steps):
                    u, v = i / steps, (i + 1) / steps
                    spots = [(a[0] + (a[1] - a[0]) * u, low), (a[0] + (a[1] - a[0]) * v, low)]
                    spots += [(b[0] + (b[1] - b[0]) * v, high), (b[0] + (b[1] - b[0]) * u, high)]
                    part.faces.new([part.verts.new(self.at(*spot, inward)) for spot in spots])
        bmesh.ops.remove_doubles(part, verts=part.verts, dist=0.0005)
        for face in part.faces:
            face.normal_update()
            middle = self.at(0.6, 0.0, 0.0) + Vector((0, 0, self.high))
            outward = (face.calc_center_median() - middle).dot(face.normal) > 0
            if outward != (inward < 0):
                face.normal_flip()
        self.thing.add(part, paint, self.lies.copy(), closed=False, lods=(0, 1))

    def rib(self, paint: str, t: float, s: tuple, radius: float, inward: float, lods=None) -> None:
        line = [self.at(t, s[0] + (s[1] - s[0]) * i / 9, inward) for i in range(10)]
        self.thing.add(
            kit.tube(line, [radius * 0.8] + [radius] * 8 + [radius * 0.7], 5), paint, self.lies.copy(), lods=lods
        )

    def rail(self, paint: str, t: tuple, s: float, radius: float, lods=None) -> None:
        line = [self.at(t[0] + (t[1] - t[0]) * i / 9, s, radius * 0.4) for i in range(10)]
        self.thing.add(kit.tube(line, [radius] * 10, 6), paint, self.lies.copy(), lods=lods)

    def keel(self, paint: str, t: tuple, radius: float) -> None:
        line = [self.at(t[0] + (t[1] - t[0]) * i / 8, 0.0, -radius * 0.4) for i in range(9)]
        line += [self.at(1.0, s, -radius * 0.4) for s in (0.45, 0.75, 1.0)]
        line.append(line[-1] + Vector((radius * 1.5, 0, radius * 3.5)))
        self.thing.add(kit.tube(line, [radius] * len(line), 6), paint, self.lies.copy(), lods=(0, 1, 2))


def cloth(thing: kit.Building, spot, columns: int, rows: int, paints: tuple, lods=(0, 1)) -> None:
    """A piece of cloth in stripes, seen from both sides. `spot(u, v)` says where it hangs."""
    for c in range(columns):
        part = bmesh.new()
        for side in (0.0, 0.012):
            grid = []
            for r in range(rows + 1):
                line = []
                for u in (c / columns, (c + 0.5) / columns, (c + 1) / columns):
                    line.append(part.verts.new(spot(u, r / rows) + Vector((0, 0, side))))
                grid.append(line)
            for a, b in zip(grid, grid[1:], strict=False):
                for k in range(2):
                    face = (a[k], a[k + 1], b[k + 1], b[k])
                    part.faces.new(face if side else face[::-1])
        thing.add(part, paints[c % len(paints)], closed=False, lods=lods)


# How the wreck lies: on its side, half in the sand, with its open side to the island.
LIES = (
    Matrix.Translation((0, 0.6, -0.42))
    @ Matrix.Rotation(math.radians(26), 4, "X")
    @ Matrix.Rotation(math.radians(-5), 4, "Y")
)
STRAKES = 8
CUTS = [0.30, 0.44, 0.58, 0.72, 0.86, 0.995]
SAIL = ("wall_lit", "clothes_warm")
# The sail as a roof: from x to x, the spar it hangs over, and its front edge.
TENT = (-2.55, 2.65)
SPAR = Vector((0.0, -0.60, 2.50))
FRONT = Vector((0.0, -3.72, 1.72))
BEDS = 8


def strakes(ship: kit.Building, hull: Hull, stays) -> None:
    """The boards of the skin. `stays(side, k, i)` says which are still there: `k` counts from the
    keel up and `i` from the stern. A board looks the same in every stage."""
    draw = random.Random(401)
    for side in (-1, 1):
        for k in range(STRAKES):
            low, high = k / STRAKES, (k + 1) / STRAKES
            # Joints never lie next to each other.
            shift = (0.0, 0.055, -0.035)[k % 3]
            mine = [CUTS[0], *[cut + shift for cut in CUTS[1:-1]], CUTS[-1]]
            for i, (a, b) in enumerate(zip(mine, mine[1:], strict=False)):
                lost, rough, tone = draw.random(), draw.uniform(-0.09, 0.09), draw.random()
                paint = draw.choice(["timber", "timber-light", "timber", "path-dark"])
                # Where it broke, planks are missing or stick out.
                if i == 0:
                    if lost < 0.28 and k > 0:
                        continue
                    a += rough
                if side < 0 and i in (2, 3) and k in (3, 4) and (i, k) != (3, 4):
                    continue
                if not stays(side, k, i):
                    continue
                if k == STRAKES - 1:
                    paint = "clothes_cool"
                elif k == STRAKES - 2:
                    paint = "wall_shaded"
                edge = 0.008
                ends, wide = (a + 0.0005, b - 0.0005), (side * (low + edge), side * (high - edge))
                if k < STRAKES - 2:
                    hull.plank(paint, ends, wide, 0.06, (0, 1, 2), tone)
                    continue
                hull.plank(("path-dark", "timber-light")[i % 2], ends, wide, 0.06, (0, 1), tone)
                hull.plank(paint, ends, wide, 0.06, (2,), tone)


def old_paint(hull: Hull) -> None:
    """What the sea has left of the blue and the white under the rails."""
    draw = random.Random(402)
    for side in (-1, 1):
        for k, paint in ((STRAKES - 1, "clothes_cool"), (STRAKES - 2, "wall_lit")):
            wide = (side * (k / STRAKES + 0.006), side * ((k + 1) / STRAKES - 0.006))
            bare = [(0.44 + 0.105 * i + draw.uniform(-0.025, 0.025), draw.uniform(0.006, 0.028)) for i in range(6)]
            hull.painted(paint, (0.36, 0.992), wide, bare, draw)
            if k == STRAKES - 1:
                hull.painted(paint, (0.38, 0.99), wide, bare, draw, 0.067)


def carved_sun(ship: kit.Building, hull: Hull) -> None:
    """On the bow, for luck."""
    nose = LIES @ (hull.at(0.93, -0.72, -0.05))
    face = (
        Matrix.Translation(nose)
        @ Matrix.Rotation(math.radians(-22), 4, "Z")
        @ Matrix.Rotation(math.radians(64), 4, "X")
    )
    ship.add(kit.turned([(0.17, 0.0), (0.17, 0.05), (0.12, 0.09)], 12), "roof-light", face)
    for i in range(8):
        ray = Matrix.Rotation(math.tau * i / 8, 4, "Z") @ Matrix.Translation((0.25, 0, 0.03))
        ship.box("roof-light", (0.10, 0.045, 0.04), face @ ray, 0.0, lods=(0, 1))


def tent(ship: kit.Building, hull: Hull) -> None:
    """The sail, up again as a roof: from the high side of the ship over a spar and out to three
    poles. Below it are poor beds for everybody."""
    draw = random.Random(403)

    def sail(u: float, v: float) -> Vector:
        x = TENT[0] + (TENT[1] - TENT[0]) * u
        back = LIES @ hull.at(0.5 + x / hull.length, 0.99, -0.07)
        # The spar bends a little under it, and between the poles the edge hangs down.
        top = SPAR.z + 0.05 - 0.10 * math.sin(math.pi * u)
        hang = 0.20 * math.sin(math.tau * u) ** 2
        ripple = 0.022 * math.sin(u * 31) + 0.015 * math.sin(v * 17 + u * 9)
        if v < 0.3:
            s = v / 0.3
            y, z = back.y + (SPAR.y - back.y) * s, back.z + 0.05 + (top - back.z - 0.05) * s
            return Vector((x, y, z - 0.10 * math.sin(math.pi * s) + ripple * s))
        if v < 0.92:
            s = (v - 0.3) / 0.62
            y, z = SPAR.y + (FRONT.y - SPAR.y) * s, top + (FRONT.z - hang - top) * s
            return Vector((x, y, z - 0.24 * math.sin(math.pi * s) + ripple * s))
        # A torn hem.
        s = (v - 0.92) / 0.08
        rag = 0.10 + 0.12 * abs(math.sin(u * 23 + 1.0)) + 0.06 * abs(math.sin(u * 57))
        return Vector((x, FRONT.y - 0.05 * s, FRONT.z - hang - rag * s + ripple))

    cloth(ship, sail, 9, 14, SAIL)
    cloth(ship, sail, 9, 5, SAIL, lods=(2,))
    # The ship's own spar, lashed to the stump of the mast.
    line = [Vector((TENT[0] - 0.35, SPAR.y, SPAR.z)), Vector((0.05, SPAR.y, SPAR.z - 0.10))]
    line.append(Vector((TENT[1] + 0.40, SPAR.y, SPAR.z)))
    ship.add(kit.tube(line, [0.05, 0.075, 0.05], 7), "timber", lods=(0, 1, 2))
    foot = LIES @ hull.at(0.55, 0.0, 0.05)
    mast = [foot, foot.lerp(Vector((0.05, SPAR.y, SPAR.z)), 0.5), Vector((0.05, SPAR.y + 0.02, SPAR.z - 0.03))]
    ship.add(kit.tube(mast, [0.16, 0.15, 0.13], 9), "timber-light", lods=(0, 1, 2))
    for x in (-0.05, 0.0, 0.10, 0.15):
        ring = kit.turned([(0.085, -0.02), (0.108, 0.0), (0.085, 0.02)], 8)
        at = Matrix.Translation((x, SPAR.y, SPAR.z - 0.09)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
        ship.add(ring, "path", at, lods=(0,))
    for x in (TENT[0] - 0.22, TENT[1] + 0.27):
        for lean in (-0.34, 0.34):
            a, b = Vector((x, SPAR.y + lean, -0.3)), Vector((x, SPAR.y - lean * 0.16, SPAR.z + 0.16))
            ship.add(kit.tube([a, a.lerp(b, 0.5), b], [0.055, 0.05, 0.038], 6), "timber", lods=(0, 1, 2))
    for i, u in enumerate((0.01, 0.5, 0.99)):
        x = TENT[0] + (TENT[1] - TENT[0]) * u
        a, b = Vector((x + (-0.10, 0.06, 0.10)[i], FRONT.y - 0.14, -0.2)), Vector((x, FRONT.y, FRONT.z + 0.14))
        ship.add(kit.tube([a, a.lerp(b, 0.5), b], [0.052, 0.046, 0.036], 6), "timber-light", lods=(0, 1, 2))
        # A rope to a peg in the sand.
        peg = Vector((x + (-0.35, 0.0, 0.35)[i], FRONT.y - 0.98, 0.06))
        mid = b.lerp(peg, 0.5) - Vector((0, 0, 0.08))
        ship.add(kit.tube([b - Vector((0, 0, 0.12)), mid, peg], [0.013] * 3, 4), "path", lods=(0, 1))
        ship.beam("timber-dark", peg - Vector((0, 0.05, 0.2)), peg + Vector((0, -0.04, 0.10)), 0.05, 0.01, lods=(0, 1))
    # Straw, a blanket and something under the head.
    blankets = [
        "clothes_cool",
        "clay",
        "green",
        "wall_shaded",
        "clothes_warm-dark",
        "path-dark",
        "stone",
        "orange-dark",
    ]
    step = (TENT[1] - TENT[0] - 0.36) / BEDS
    for i in range(BEDS):
        x = TENT[0] + 0.18 + step * (i + 0.5)
        at = put(x + draw.uniform(-0.02, 0.02), -2.93 + draw.uniform(-0.07, 0.07), 0.0, draw.uniform(-5, 5))
        ship.box(draw.choice(["roof", "roof-light", "path"]), (0.53, 1.36, 0.10), at, 0.045)
        for _ in range(5):
            side = draw.choice((-1, 1))
            a = at @ Vector((side * 0.24, draw.uniform(-0.6, 0.6), 0.05))
            b = at @ Vector((side * draw.uniform(0.30, 0.36), draw.uniform(-0.7, 0.7), 0.012))
            ship.add(kit.tube([a, b], [0.012, 0.004], 3), "roof-light", lods=(0,))
        fold = at @ Matrix.Translation((0.0, -0.22 + draw.uniform(-0.04, 0.06), 0.085))
        ship.box(blankets[i], (0.56, 0.80, 0.055), fold, 0.025)
        ship.box("wall_lit", (0.55, 0.12, 0.06), fold @ Matrix.Translation((0, 0.37, 0.004)), 0.025, lods=(0,))
        roll = at @ Matrix.Translation((-0.16, 0.50, 0.13)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
        ship.add(kit.turned([(0.05, 0.0), (0.072, 0.03), (0.072, 0.29), (0.05, 0.32)], 8), "wall_shaded", roll)
        # Whoever sleeps lies around their spot, with the head half a metre behind it: on the roll.
        ship.spot("sleep", at @ Vector((0.0, 0.14, 0.12)), 0)
    # A lantern under the sail, for the night.
    hook = Vector((0.05, FRONT.y + 0.05, FRONT.z - 0.02))
    ship.add(kit.tube([hook, hook - Vector((0, 0, 0.16))], [0.010] * 2, 4), "stone-deep", lods=(0,))
    lamp = Matrix.Translation(hook - Vector((0, 0, 0.42)))
    ship.add(kit.turned([(0.075, 0.03), (0.075, 0.19)], 8), "lamplight", lamp.copy(), lods=(0, 1))
    ship.add(kit.turned([(0.105, 0.0), (0.105, 0.03), (0.08, 0.035)], 8), "stone-deep", lamp.copy(), lods=(0, 1))
    ship.add(kit.turned([(0.11, 0.19), (0.10, 0.215), (0.02, 0.27)], 8), "stone-deep", lamp.copy(), lods=(0, 1))
    ship.spot("light", hook - Vector((0, -0.15, 0.35)))


def barrel(ship: kit.Building, at: Matrix, size: float = 1.0) -> None:
    size = Matrix.Diagonal((size, size, size, 1.0))
    body = [(0.23, 0.0), (0.285, 0.18), (0.30, 0.36), (0.285, 0.54), (0.23, 0.72), (0.205, 0.72), (0.205, 0.69)]
    ship.add(kit.turned(body, 12), "timber-light", at @ size)
    for z, r in ((0.09, 0.262), (0.24, 0.298), (0.48, 0.298), (0.63, 0.262)):
        ring = [(r - 0.012, z - 0.025), (r + 0.010, z - 0.022), (r + 0.010, z + 0.022), (r - 0.012, z + 0.025)]
        ship.add(kit.turned(ring, 12), "stone-deep", at @ size, lods=(0, 1))


def goods(ship: kit.Building) -> None:
    """The small store: what the sea has left them, beside the beds."""
    draw = random.Random(405)
    for x, y, z, turn, size in (
        (-3.45, -2.55, 0.0, 8, 0.62),
        (-3.52, -3.24, 0.0, -9, 0.62),
        (-3.44, -2.72, 0.52, 21, 0.52),
        (-4.20, -2.42, 0.0, -14, 0.56),
    ):
        works.crate(ship, x, y, z, turn, size)
    barrel(ship, put(-4.22, -3.12, 0.0))
    barrel(ship, put(-4.72, -2.86, 0.0, 40), 0.88)
    lying = put(-4.55, -3.80, 0.27, 24) @ Matrix.Rotation(math.pi / 2, 4, "Y") @ Matrix.Translation((0, 0, -0.33))
    barrel(ship, lying, 0.9)
    for i, (x, y) in enumerate(((-3.46, -3.86), (-3.02, -4.02), (-3.22, -3.72))):
        at = put(x, y, 0.19 if i < 2 else 0.42, draw.uniform(0, 360))
        ship.add(kit.blob(0.24, 0.85, 0.10, 2, i), "path-light", at)
        neck = kit.turned([(0.05, 0.17), (0.035, 0.22), (0.085, 0.29)], 8)
        ship.add(neck, "path-light", at.copy(), lods=(0, 1))
        ship.add(kit.turned([(0.03, 0.20), (0.052, 0.215), (0.03, 0.23)], 8), "clothes_warm", at.copy(), lods=(0,))


def stack(ship: kit.Building, at: Matrix, rows: int, wide: int, long: float) -> None:
    """Boards from the ship on two logs, some with paint on them."""
    draw = random.Random(rows * 7 + wide)
    for x in (-0.32 * long, 0.32 * long):
        ship.box("timber-dark", (0.13, 0.27 * wide + 0.1, 0.12), at @ Matrix.Translation((x, 0, -0.02)), 0.02)
    paints = ["timber-light", "timber", "path-dark", "timber", "clothes_cool", "wall_shaded"]
    for row in range(rows):
        for i in range(wide - (row == rows - 1 and wide > 2)):
            size = (long * draw.uniform(0.82, 1.0), 0.235, 0.055)
            y = (i - (wide - 1) / 2) * 0.262
            spot = Matrix.Translation((draw.uniform(-0.08, 0.08), y, 0.10 + 0.066 * row))
            turn = Matrix.Rotation(math.radians(draw.uniform(-3, 3)), 4, "Z")
            ship.box(draw.choice(paints), size, at @ spot @ turn, 0.012)


def sawhorse(ship: kit.Building, at: Matrix) -> None:
    for x in (-0.42, 0.42):
        for side in (-1, 1):
            a, b = at @ Vector((x, side * 0.30, -0.03)), at @ Vector((x, -side * 0.10, 0.62))
            ship.beam("timber", a, b, 0.07, 0.015)
    ship.beam("timber", at @ Vector((-0.55, 0, 0.44)), at @ Vector((0.55, 0, 0.44)), 0.07, 0.015)


def wreck(folder: str) -> None:
    """Half a ship, thrown on the beach. It lies on its side, so one can look in. At first people
    live under its sail, and later they take it apart for the wood: `full`, `half` and `low`.
    Its ribs and keel are always there, and `goods` is the small store."""
    ship = kit.Building("wreck", seed=401, part="bones")
    draw = ship.random
    hull = Hull(ship, 9.4, 1.75, 1.75, 0.55, LIES)
    for t in (0.05, 0.12, 0.19, 0.26):
        # Bare ribs, like fish bones.
        hull.rib("timber-dark", t, (-draw.uniform(0.62, 0.98), draw.uniform(0.70, 1.0)), 0.075, 0.10, (0, 1, 2))
    for t in (0.35, 0.44, 0.53, 0.62, 0.71, 0.80, 0.89):
        hull.rib("timber-dark", t, (-0.98, 0.98), 0.065, 0.12, (0, 1, 2))
    hull.keel("dark_wood", (0.0, 1.0), 0.10)
    ship.spot("work", (-3.0, -4.1, 0.0), 180)
    ship.spot("work", (3.6, -2.6, 0.0), 180)

    ship.part("goods")
    goods(ship)

    ship.part("full")
    strakes(ship, hull, lambda side, k, i: True)
    old_paint(hull)
    for side in (-1, 1):
        hull.rail("dark_wood", (0.34 if side > 0 else 0.42, 1.0), side, 0.075, (0, 1, 2))
    # What's left of the deck, at the bow.
    for i in range(11):
        t = 0.62 + i * 0.032
        if i in (2, 5):
            continue
        a, b = hull.at(t, -0.80, 0.10), hull.at(t, 0.80, 0.10)
        if i == 0:
            b = a.lerp(b, 0.55)
        ship.beam(draw.choice(["path-dark", "timber-light"]), LIES @ a, LIES @ b, 0.24, 0.02)
    carved_sun(ship, hull)
    tent(ship, hull)
    pole = [Vector((3.1, -4.15, 0.13)), Vector((4.2, -3.35, 0.13)), Vector((5.3, -2.7, 0.11))]
    ship.add(kit.tube(pole, [0.14, 0.13, 0.10], 9), "timber-light", lods=(0, 1, 2))
    for i in range(5):
        angle = i * 1.257
        end = pole[0] + Vector((0.02, 0.08 * math.cos(angle), 0.08 * math.sin(angle)))
        tip = end - Vector((draw.uniform(0.14, 0.40), 0.10, 0))
        ship.add(kit.tube([end, tip], [0.055, 0.008], 5), "path", lods=(0, 1))
    for x, y, turn, long in ((3.7, -2.35, 70, 1.2), (-3.5, -1.2, 24, 1.3), (-4.5, 0.2, 8, 1.1)):
        paint = draw.choice(["timber-light", "path-dark", "timber"])
        ship.block(paint, (long, 0.22, 0.06), (x, y, 0.02), (draw.uniform(-4, 4), draw.uniform(-4, 4), turn), 0.015)

    ship.part("half")
    # The sail is down, and the side to the island is open. The other one is next.
    strakes(ship, hull, lambda side, k, i: k <= (2 if side < 0 else 5) and not (side > 0 and k > 3 and i < 2))
    hull.rail("dark_wood", (0.62, 1.0), 1, 0.075, (0, 1, 2))
    stack(ship, put(0.2, -2.95, 0.0, 4), 5, 4, 2.3)
    stack(ship, put(2.75, -3.1, 0.0, -12), 2, 3, 1.7)
    sawhorse(ship, put(-1.75, -3.05, 0.0, 82))
    ship.box("timber-light", (1.7, 0.24, 0.055), put(-1.75, -3.05, 0.60, 6), 0.012)
    # The sail, folded, on the first boards.
    for i, paint in enumerate((SAIL[0], SAIL[1], SAIL[0], SAIL[1], SAIL[0])):
        ship.box(paint, (0.24, 0.62 - 0.02 * i, 0.16), put(-0.30 + 0.23 * i, -2.93, 0.43, 4), 0.05)
    for i, (x, y) in enumerate(((3.9, -2.0), (4.15, -1.72), (4.02, -1.86))):
        log = put(x, y, 0.13 if i < 2 else 0.36, 52) @ Matrix.Rotation(math.pi / 2, 4, "Y")
        ship.add(kit.turned([(0.135, -0.55), (0.14, 0.0), (0.13, 0.55)], 9), "timber-light", log)
        ship.add(kit.turned([(0.105, -0.556), (0.105, 0.556)], 9), "path", log.copy(), lods=(0, 1))

    ship.part("low")
    strakes(ship, hull, lambda side, k, i: k == 0 or (k <= 2 and side > 0 and i > 1) or (k == 1 and i == 3))
    stack(ship, put(0.3, -2.7, 0.0, 7), 2, 3, 2.0)
    sawhorse(ship, put(-1.75, -3.05, 0.0, 82))
    for i, (x, y, turn) in enumerate(((2.4, -2.5, 20), (2.55, -2.75, 28), (2.45, -2.6, 24))):
        a = put(x, y, 0.07 + 0.06 * i, turn)
        line = [
            a @ Vector((-0.8, 0, 0)),
            a @ Vector((-0.3, 0.16, 0)),
            a @ Vector((0.3, 0.16, 0)),
            a @ Vector((0.8, 0, 0)),
        ]
        ship.add(kit.tube(line, [0.055, 0.065, 0.065, 0.05], 5), "timber-dark")

    def sunk(at: Vector) -> Vector:
        # The sand has swallowed what's lower.
        return Vector((at.x, at.y, max(at.z, -0.34)))

    ship.finish(
        folder,
        sunk,
        budget={
            "bones": (2200, 700, 260),
            "goods": (4300, 1000, 260),
            "full": (18000, 4200, 950),
            "half": (9000, 2200, 600),
            "low": (4000, 1100, 350),
        },
        drop=(0.012, 0.045),
    )


def boat(folder: str) -> None:
    """A small rowing boat for two, with the oars laid inside."""
    craft = kit.Building("boat", seed=409, part="boat")
    draw = craft.random
    lies = Matrix.Translation((0, 0, 0.02)) @ Matrix.Rotation(math.radians(5), 4, "X")
    hull = Hull(craft, 2.7, 0.56, 0.52, 0.62, lies)
    strakes = 4
    for side in (-1, 1):
        for k in range(strakes):
            paint = "clothes_warm" if k == strakes - 1 else draw.choice(["timber-light", "path-dark"])
            s = (side * (k / strakes + 0.004), side * ((k + 1) / strakes + 0.012))
            for a, b in ((0.0, 0.34), (0.34, 0.68), (0.68, 0.995)):
                hull.plank(paint, (a, b), s, 0.030 - 0.003 * k, (0, 1, 2))
        hull.rail("timber", (0.0, 1.0), side, 0.030, (0, 1, 2))
    for i in range(5):
        # The flat stern.
        z = 0.10 + i * 0.125
        wide, rail = hull.half(0.0)
        half = wide * math.sqrt(1 - (1 - min(z / rail, 1.0)) ** 1.74)
        place = lies @ Matrix.Translation((-1.34, 0, z - 0.04))
        craft.box("timber" if i % 2 else "timber-light", (0.045, half * 1.96, 0.13), place, 0.01)
    hull.keel("dark_wood", (0.0, 1.0), 0.032)
    for t in (0.16, 0.34, 0.52, 0.70, 0.86):
        hull.rib("timber", t, (-0.95, 0.95), 0.020, 0.045, (0, 1))
    for t in (0.26, 0.60):
        a, b = hull.at(t, -0.72, 0.02), hull.at(t, 0.72, 0.02)
        craft.beam("path-dark", lies @ a, lies @ b, 0.21, 0.02, lods=(0, 1, 2))
        craft.spot("seat", lies @ ((a + b) / 2 + Vector((0, 0, 0.10))), 90)
    for y in (-0.16, 0.0, 0.16):
        craft.box("timber-light", (1.9, 0.13, 0.025), lies @ Matrix.Translation((0.05, y, 0.075)), 0.006)
    rope = [hull.at(0.97, 0.0, 0) + Vector((0.12, 0, 0.62)), Vector((1.62, -0.10, 0.25)), Vector((1.75, -0.35, 0.02))]
    rope += [Vector((2.0, -0.55, 0.02)), Vector((2.15, -0.35, 0.02))]
    craft.add(kit.tube(rope, [0.016] * 5, 5), "path", lods=(0, 1))
    craft.part("oars")
    for y, turn in ((-0.20, 4), (0.17, -5)):
        at = lies @ Matrix.Translation((0.02, y, 0.42)) @ Matrix.Rotation(math.radians(turn), 4, "Z")
        craft.add(kit.tube([Vector((-1.25, 0, 0.10)), Vector((0.75, 0, 0))], [0.024, 0.028], 7), "path", at.copy())
        craft.box("wall_lit", (0.42, 0.13, 0.028), at @ Matrix.Translation((0.92, 0, -0.02)), 0.012)
    craft.finish(folder, budget={"boat": (5000, 1250, 330), "oars": (400, 150, 60)}, drop=(0.02, 0.06))


def crates(folder: str) -> None:
    for name, opened in (("crate", False), ("crate_02", True)):
        box = kit.Building(name, seed=419 + opened)
        draw = box.random
        size, tall = 0.62, 0.52
        for side in range(4):
            turn = Matrix.Rotation(side * math.pi / 2, 4, "Z")
            for i in range(4):
                board = Matrix.Translation((0, -size / 2, 0.012 + i * tall / 4))
                paint = draw.choice(["path-dark", "timber-light", "path-dark"])
                box.box(paint, (size - 0.02, 0.035, tall / 4 - 0.012), turn @ board, 0.008)
            for x in (-1, 1):
                post = Matrix.Translation((x * (size / 2 - 0.045), -size / 2 - 0.022, 0.0))
                box.box("timber", (0.085, 0.028, tall + 0.01), turn @ post, 0.008, lods=(0, 1))
            if side in (0, 2):
                a, b = Vector((-0.23, -size / 2 - 0.024, 0.06)), Vector((0.23, -size / 2 - 0.024, tall - 0.06))
                box.beam("timber", turn @ a, turn @ b, 0.065, 0.008, lods=(0, 1))
        lid = (
            Matrix.Translation((0, 0, tall))
            if not opened
            else (
                Matrix.Translation((0.40, -0.22, 0.01))
                @ Matrix.Rotation(math.radians(18), 4, "Z")
                @ Matrix.Rotation(math.radians(62), 4, "Y")
            )
        )
        for i in range(4):
            board = Matrix.Translation(((i - 1.5) * 0.165, 0, 0))
            box.box(draw.choice(["path-dark", "timber-light"]), (0.155, size + 0.04, 0.035), lid @ board, 0.008)
        for y in (-0.2, 0.2):
            box.box("timber", (size, 0.07, 0.03), lid @ Matrix.Translation((0, y, 0.032)), 0.008, lods=(0, 1))
        if not opened:
            for side in (-1, 1):
                loop = [
                    Vector((side * (size / 2 + 0.02), y, z))
                    for y, z in ((-0.09, 0.36), (-0.06, 0.27), (0.06, 0.27), (0.09, 0.36))
                ]
                box.add(kit.tube(loop, [0.014] * 4, 5), "path", lods=(0,))
        else:
            # Blankets, a jar and what's left of the bread.
            box.box("dark_wood", (size - 0.08, size - 0.08, 0.02), Matrix.Translation((0, 0, 0.30)), 0.0)
            box.box("clothes_cool", (0.30, 0.42, 0.13), put(-0.12, 0.02, 0.31, 6), 0.05)
            box.box("clothes_warm", (0.27, 0.38, 0.10), put(-0.11, 0.0, 0.43, -5), 0.045)
            jar = [(0.05, 0.0), (0.09, 0.05), (0.095, 0.14), (0.055, 0.21), (0.065, 0.25)]
            box.add(kit.turned(jar, 10), "clay", put(0.16, 0.12, 0.31))
            box.add(kit.blob(0.10, 0.62, 0.05, 2, 3), "path-dark", put(0.15, -0.13, 0.37))
        box.finish(folder, budget=(1800, 600, 200))


def small(thing: kit.Building, folder: str) -> None:
    """The game draws many of each at once, so it's one mesh, with one step of detail."""
    thing.finish(folder, budget=(600,), drop=(0.0,), levels=1)


def valve(thing: kit.Building, at: Matrix, size: float, paint: str) -> None:
    """One half of a shell, with its ribs, hollow side down."""
    part = bmesh.new()
    top = part.verts.new((0, -0.02 * size, 0.42 * size))
    rim = []
    for k in range(11):
        angle = math.pi * (-0.12 + 1.24 * k / 10)
        far = size * (1.0 if k % 2 else 0.88)
        rim.append(part.verts.new((far * math.cos(angle), far * math.sin(angle) - 0.35 * size, -0.02)))
    hinge = part.verts.new((0, -0.75 * size, 0.04 * size))
    for k in range(10):
        part.faces.new((rim[k], rim[k + 1], top))
    part.faces.new((hinge, rim[0], top))
    part.faces.new((rim[10], hinge, top))
    thing.add(part, paint, at, tone=0.6, closed=False)


def star(thing: kit.Building, at: Vector, size: float, paint: str, turn: float) -> None:
    for k in range(5):
        way = Vector((math.cos(turn + k * math.tau / 5), math.sin(turn + k * math.tau / 5), 0))
        side = Vector((-way.y, way.x, 0)) * (0.10 if k % 2 else -0.08) * size
        line = [at + Vector((0, 0, 0.022)), at + way * size * 0.55 + side + Vector((0, 0, 0.020))]
        line.append(at + way * size + side * 2.2 + Vector((0, 0, 0.006)))
        thing.add(kit.tube(line, [size * 0.30, size * 0.17, size * 0.05], 6), paint, tone=0.6)


def tide_things(folder: str) -> None:
    """What low tide uncovers. Bigger than real, like everything small in the game."""
    shells = kit.Building("tide_shells", seed=151)
    draw = shells.random
    for i, paint in enumerate(("wall_lit", "clay-light", "skin_1-warm", "wall_shaded", "clothes_cool-light")):
        far, angle = draw.uniform(0.06, 0.34), i * 1.9
        lean = Matrix.Rotation(draw.uniform(-0.3, 0.3), 4, "X")
        size = draw.uniform(0.07, 0.12)
        valve(shells, put(far * math.cos(angle), far * math.sin(angle), 0.0, i * 77) @ lean, size, paint)
    for i in range(3):
        pebble = kit.blob(draw.uniform(0.035, 0.07), 0.6, 0.12, 1, i)
        shells.add(pebble, ("stone", "stone-light", "stone-dark")[i], put(0.12 * i - 0.2, 0.22 - 0.2 * i, 0.012))
    small(shells, folder)

    weed = kit.Building("tide_weed", seed=157)
    draw = weed.random
    # Washed together in one direction, and flat, as wet things lie.
    for i in range(14):
        at = Vector((draw.uniform(-0.26, 0.26), draw.uniform(-0.07, 0.07), 0.05))
        way = draw.gauss(0, 0.55) + (math.pi if i % 2 else 0)
        long, bend, line = draw.uniform(0.22, 0.48), draw.uniform(-1.6, 1.6), []
        for k in range(5):
            line.append(at.copy())
            turned = way + bend * k / 2
            at += Vector((math.cos(turned), math.sin(turned), 0)) * long / 4
            at.z = 0.05 if k < 2 else 0.02
        strand = kit.tube(line, [0.010, 0.024, 0.030, 0.020, 0.005], 4)
        for vert in strand.verts:
            vert.co.z = max(vert.co.z * 0.5 + 0.002 * (i % 5), -0.01)
        paint = ("green-dark", "leaves-dark", "timber-light", "green")[i % 4]
        weed.add(strand, paint, tone=draw.uniform(0.25, 0.7))
    small(weed, folder)

    stick = kit.Building("tide_stick", seed=163)
    line = [
        Vector((-0.62, -0.06, 0.03)),
        Vector((-0.2, 0.05, 0.07)),
        Vector((0.25, 0.0, 0.05)),
        Vector((0.66, 0.12, 0.09)),
    ]
    stick.add(kit.tube(line, [0.028, 0.062, 0.055, 0.014], 7), "hair_elder", tone=0.5)
    stick.add(kit.tube([line[1], Vector((-0.1, 0.26, 0.20))], [0.034, 0.010], 5), "hair_elder", tone=0.6)
    strand = [
        Vector((0.16, -0.10, 0.02)),
        Vector((0.20, 0.0, 0.112)),
        Vector((0.25, 0.12, 0.02)),
        Vector((0.33, 0.26, 0.012)),
    ]
    stick.add(kit.tube(strand, [0.014, 0.028, 0.026, 0.006], 4), "green", tone=0.5)
    for i in range(4):
        shell = kit.turned([(0.030, 0.0), (0.016, 0.022), (0.002, 0.030)], 7)
        stick.add(shell, "wall_shaded", put(-0.24 + 0.06 * i, 0.04 - 0.012 * i, 0.118 + 0.004 * (i % 2)), tone=0.6)
    small(stick, folder)

    stars = kit.Building("sea_star", seed=167)
    star(stars, Vector((0, 0, 0)), 0.17, "orange", 0.3)
    star(stars, Vector((0.31, 0.17, 0)), 0.095, "clay-light", 1.0)
    valve(stars, put(-0.19, 0.20, 0.0, 130), 0.065, "wall_lit")
    small(stars, folder)


if __name__ == "__main__":
    into = kit.start()
    chosen = sys.argv[sys.argv.index("--") + 2 :]
    for make in (wreck, boat, crates, tide_things):
        if not chosen or make.__name__ in chosen:
            make(into)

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

    def plank(self, paint: str, t: tuple, s: tuple, thick: float, lods=None) -> None:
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
        self.thing.add(part, paint, self.lies.copy(), lods=lods)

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


def wreck(folder: str) -> None:
    """Half a ship, thrown on the beach. It lies on its side, so one can look in."""
    ship = kit.Building("wreck", seed=401, part="hull")
    draw = ship.random
    lies = Matrix.Translation((0, 0.6, -0.42)) @ Matrix.Rotation(math.radians(26), 4, "X")
    lies = lies @ Matrix.Rotation(math.radians(-5), 4, "Y")
    hull = Hull(ship, 9.4, 1.75, 1.75, 0.55, lies)
    strakes = 8
    cuts = [0.30, 0.44, 0.58, 0.72, 0.86, 0.995]
    for side in (-1, 1):
        for k in range(strakes):
            low, high = k / strakes, (k + 1) / strakes
            # Joints never lie next to each other.
            shift = (0.0, 0.055, -0.035)[k % 3]
            mine = [cuts[0], *[cut + shift for cut in cuts[1:-1]], cuts[-1]]
            for i, (a, b) in enumerate(zip(mine, mine[1:], strict=False)):
                # Where it broke, planks are missing or stick out.
                if i == 0:
                    if draw.random() < 0.28 and k > 0:
                        continue
                    a += draw.uniform(-0.09, 0.09)
                if side < 0 and i in (2, 3) and k in (3, 4) and (i, k) != (3, 4):
                    continue
                paint = draw.choice(["timber", "timber-light", "timber", "path-dark"])
                if k == strakes - 1:
                    paint = "clothes_cool"
                elif k == strakes - 2:
                    paint = "wall_shaded"
                edge = 0.008
                ends, wide = (a + 0.0005, b - 0.0005), (side * (low + edge), side * (high - edge))
                if k < strakes - 2:
                    hull.plank(paint, ends, wide, 0.06, (0, 1, 2))
                    continue
                hull.plank(("path-dark", "timber-light")[i % 2], ends, wide, 0.06, (0, 1))
                hull.plank(paint, ends, wide, 0.06, (2,))
        for k, paint in ((strakes - 1, "clothes_cool"), (strakes - 2, "wall_lit")):
            wide = (side * (k / strakes + 0.006), side * ((k + 1) / strakes - 0.006))
            bare = [(0.44 + 0.105 * i + draw.uniform(-0.025, 0.025), draw.uniform(0.006, 0.028)) for i in range(6)]
            hull.painted(paint, (0.36, 0.992), wide, bare, draw)
            if k == strakes - 1:
                hull.painted(paint, (0.38, 0.99), wide, bare, draw, 0.067)
    for t in (0.05, 0.12, 0.19, 0.26):
        # Bare ribs, like fish bones.
        hull.rib("timber-dark", t, (-draw.uniform(0.62, 0.98), draw.uniform(0.70, 1.0)), 0.075, 0.10, (0, 1, 2))
    for t in (0.35, 0.44, 0.53, 0.62, 0.71, 0.80, 0.89):
        hull.rib("timber-dark", t, (-0.98, 0.98), 0.065, 0.12, (0, 1))
    hull.keel("dark_wood", (0.0, 1.0), 0.10)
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
        ship.beam(draw.choice(["path-dark", "timber-light"]), lies @ a, lies @ b, 0.24, 0.02)
    mast = [hull.at(0.55, 0.0, 0.05), Vector((0.42, 0.05, 1.3)), Vector((0.36, 0.0, 2.35))]
    ship.add(kit.tube(mast, [0.16, 0.155, 0.145], 9), "timber-light", lies.copy(), lods=(0, 1, 2))
    for i in range(5):
        angle = i * 1.257
        foot = Vector((0.36 + 0.09 * math.cos(angle), 0.09 * math.sin(angle), 2.28))
        tip = foot + Vector((0, 0, draw.uniform(0.14, 0.42)))
        ship.add(kit.tube([foot, tip], [0.055, 0.008], 5), "path", lies.copy(), lods=(0, 1))
    # A carved sun on the bow, for luck.
    nose = lies @ (hull.at(0.93, -0.72, -0.05))
    face = (
        Matrix.Translation(nose)
        @ Matrix.Rotation(math.radians(-22), 4, "Z")
        @ Matrix.Rotation(math.radians(64), 4, "X")
    )
    ship.add(kit.turned([(0.17, 0.0), (0.17, 0.05), (0.12, 0.09)], 12), "lamplight-dark", face)
    for i in range(8):
        ray = Matrix.Rotation(math.tau * i / 8, 4, "Z") @ Matrix.Translation((0.25, 0, 0.03))
        ship.box("lamplight-dark", (0.10, 0.045, 0.04), face @ ray, 0.0, lods=(0, 1))

    ship.part("mast")
    pole = [
        Vector((-4.3, -2.35, 0.16)),
        Vector((-1.2, -2.62, 0.15)),
        Vector((2.2, -2.75, 0.13)),
        Vector((3.7, -2.9, 0.12)),
    ]
    ship.add(kit.tube(pole, [0.15, 0.14, 0.11, 0.08], 9), "timber-light", lods=(0, 1, 2))
    yard = [Vector((1.0, -3.55, 0.09)), Vector((1.35, -2.70, 0.30)), Vector((1.75, -1.35, 0.42))]
    ship.add(kit.tube(yard, [0.06, 0.08, 0.06], 7), "timber", lods=(0, 1, 2))
    coil = []
    for i in range(34):
        far = 0.34 - 0.004 * i
        coil.append(Vector((-2.4 + far * math.cos(i * 0.6), -3.15 + far * math.sin(i * 0.6), 0.035 + 0.0024 * i)))
    ship.add(kit.tube(coil, [0.030] * 34, 5), "path", lods=(0, 1))

    ship.part("sail")
    waves = random.Random(4)
    torn = [waves.uniform(0.70, 1.0) for _ in range(14)]

    def sail(u: float, v: float) -> Vector:
        # From the rail over the ship's side and out across the sand.
        rail = lies @ hull.at(0.47 + 0.24 * u, -1.0, -0.06)
        reach = v * torn[int(u * 13)]
        x = rail.x - 0.35 * reach + 0.14 * math.sin(u * 9 + v * 4)
        y = rail.y - 0.16 - 2.0 * reach
        fall = max(rail.z + 0.05 - 2.9 * reach, 0.0)
        ripple = 0.045 * (1 + math.sin(u * 21 + v * 5)) + 0.03 * math.sin(v * 13)
        return Vector((x, y, fall + max(ripple, 0) + 0.025))

    cloth(ship, sail, 7, 9, ("wall_lit", "clothes_warm"))
    cloth(ship, sail, 7, 3, ("wall_lit", "clothes_warm"), lods=(2,))

    ship.part("planks")
    for x, y, turn, long in (
        (-3.4, -1.4, 24, 1.5),
        (-2.6, -0.5, -38, 1.1),
        (3.9, -1.7, 70, 1.3),
        (-4.4, 0.4, 8, 1.2),
        (4.3, -2.6, -20, 0.8),
    ):
        paint = draw.choice(["timber-light", "path-dark", "timber"])
        ship.block(paint, (long, 0.22, 0.06), (x, y, 0.02), (draw.uniform(-4, 4), draw.uniform(-4, 4), turn), 0.015)
    ship.spot("work", (-2.6, -1.6, 0.0), 180)
    ship.spot("work", (2.9, -1.9, 0.0), 180)

    def sunk(at: Vector) -> Vector:
        # The sand has swallowed what's lower.
        return Vector((at.x, at.y, max(at.z, -0.34)))

    ship.finish(
        folder,
        sunk,
        budget={
            "hull": (18000, 4400, 1050),
            "mast": (1500, 400, 120),
            "sail": (1500, 500, 200),
            "planks": (1000, 300, 100),
        },
        drop=(0.015, 0.05),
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
            box.add(kit.turned(jar, 10), "roof_edge", put(0.16, 0.12, 0.31))
            box.add(kit.blob(0.10, 0.62, 0.05, 2, 3), "path-dark", put(0.15, -0.13, 0.37))
        box.finish(folder, budget=(1800, 600, 200))


if __name__ == "__main__":
    into = kit.start()
    chosen = sys.argv[sys.argv.index("--") + 2 :]
    for make in (wreck, boat, crates):
        if not chosen or make.__name__ in chosen:
            make(into)

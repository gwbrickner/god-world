"""Where people gather: berries, nuts, mushrooms, fish, shells, reeds, clay, stone and ore.

blender --background --factory-startup --python models/nature.py -- <folder> [names]

Each place shows how much is left. Its file holds the states `full`, `half` and `low`, and
the game shows one of them. The rest, like the bushes themselves, is always there.
"""

import math
import random
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import age
import kit
import land as fields
import tree as trees
import yard
from places import bucket

SHARES = {"full": 1.0, "half": 0.5, "low": 0.14}


def put(x: float, y: float, z: float, turn: float = 0.0) -> Matrix:
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(turn), 4, "Z")


def left_over(place: kit.Building, count: int, make, shares=SHARES) -> None:
    """Calls make(i) for as many of `count` things as each state still has. The same ones
    stay, so nothing jumps when the state changes."""
    order = list(range(count))
    random.Random(count).shuffle(order)
    kept = place.random
    for state, share in shares.items():
        place.part(state)
        for i in sorted(order[: max(round(count * share), 1)]):
            place.random = random.Random(i * 31 + 5)
            make(i)
    place.random = kept


def limits(place: kit.Building, states=(12500, 3000, 750), water=(1200, 300, 120)) -> dict:
    """The most triangles for each part. Only one state shows, so each may be as full as `states`."""
    rest = [name for name in dict.fromkeys(piece["part"] for piece in place.pieces) if name not in SHARES]
    wet = "water" in rest
    left = [most - own - wet * sea for most, own, sea in zip((25000, 6000, 1500), states, water, strict=True)]
    return {name: water if name == "water" else tuple(left) for name in rest} | dict.fromkeys(SHARES, states)


def bays(half: Vector, seed: float, share: float = 1.0, count: int = 72, rough: float = 0.030) -> list[Vector]:
    """An outline as nature makes it, with bays and tongues, so that no place looks like a tile laid
    on the meadow from high up. It stays inside `half`. The same seed gives the same bays, and
    `share` pulls them in: that's how a rim of the same width goes all around."""
    edge = []
    for i in range(count):
        angle = math.tau * i / count
        way = Vector((math.cos(angle), math.sin(angle), 0.0))
        far = 1.0 / (abs(way.x) ** 2.4 + abs(way.y) ** 2.4) ** (1 / 2.4)
        far *= 0.90 + 0.050 * math.sin(2 * angle + seed) + 0.055 * math.sin(3 * angle + seed * 2.3)
        far += 0.040 * math.sin(5 * angle + seed * 3.1) + 0.022 * math.sin(11 * angle + seed * 1.7)
        far += rough * math.sin(i * 2.4 + seed)
        far = min(far, 1.0 / max(abs(way.x), abs(way.y))) * share
        edge.append(Vector((way.x * far * half.x, way.y * far * half.y, 0.0)))
    return edge


def ground(
    place: kit.Building, half: Vector, high: float, paint: str, seed: float, rim: str = "path-dark", trodden=None
) -> None:
    """Bare ground: a rim that sinks into the meadow, the ground itself, and grass that comes in.
    None of it grows where `trodden` says so."""
    draw = place.random
    for share, up, color in ((1.0, high * 0.6, rim), (0.90, high, paint)):
        edge = bays(half, seed, share)
        part = bmesh.new()
        low = [part.verts.new(at + Vector((0, 0, -0.04))) for at in edge]
        top = [part.verts.new(at * 0.955 + Vector((0, 0, up))) for at in edge]
        for i in range(len(edge)):
            j = (i + 1) % len(edge)
            part.faces.new((low[i], low[j], top[j], top[i]))
        part.faces.new(top)
        place.add(part, color, tone=0.4, lods=(0, 1, 2))
    edge = bays(half, seed, 0.95)
    for i in range(0, len(edge), 3):
        if draw.random() < 0.72:
            at, before = edge[i] * draw.uniform(0.93, 1.02), len(place.pieces)
            grow(place, at, draw.uniform(0.16, 0.34))
            if trodden and trodden(at):
                # Made first, so that everything after it stays as it was.
                del place.pieces[before:]


def grow(place: kit.Building, at: Vector, tall: float) -> None:
    """A tuft of grass, low from far away."""
    age.weeds(place, at, tall, 4)


def pond(place: kit.Building, half: Vector, seed: float, at=(0.0, 0.0), high=0.024, bank="path-dark") -> list[Vector]:
    """Still water and its wet bank, in a part of its own. shaders/pond.gdshader draws both, and has
    to know of each point how far it is from the edge. `bank` is the paint of its earth. Returns the
    edge."""
    now = place.now
    place.part("water")
    place.ponds.add("water")
    edge = [spot + Vector((*at, 0.0)) for spot in bays(half, seed, 0.97, 48, 0.0)]
    middle = Vector((*at, 0.0))
    sheet = bmesh.new()
    tone = sheet.verts.layers.float.new("tone")
    rows = []
    # A small one has no room for the deepest water.
    inner = min(0.70, 0.9 * min((spot - middle).length for spot in edge))
    # Metres from the edge, and how high: the bank sinks into the meadow.
    for off, up in ((0.62, -0.03), (0.40, high - 0.002), (0.0, high), (-inner / 2, high), (-inner, high)):
        row = []
        for spot in edge:
            way = spot - middle
            vert = sheet.verts.new(middle + way * (1 + off / way.length) + Vector((0, 0, up)))
            vert[tone] = (off + 0.7) / 1.4
            row.append(vert)
        rows.append(row)
    for outer, inner in zip(rows, rows[1:], strict=False):
        for i in range(len(edge)):
            j = (i + 1) % len(edge)
            sheet.faces.new((outer[i], outer[j], inner[j], inner[i]))
    sheet.faces.new(rows[-1])
    place.add(sheet, bank, closed=False, lods=(0, 1, 2))
    place.part(now)
    return edge


def flat(place: kit.Building, edge: list[tuple[float, float]], high: float, paint: str, slope: float = 0.0) -> None:
    """A flat piece of ground with this outline. `slope` softens its edge."""
    part = bmesh.new()
    top = [part.verts.new((x, y, high)) for x, y in edge]
    part.faces.new(top)
    if slope:
        rim = [part.verts.new((x * (1 + slope / 3), y * (1 + slope / 3), -0.03)) for x, y in edge]
        for i in range(len(edge)):
            j = (i + 1) % len(edge)
            part.faces.new((rim[i], rim[j], top[j], top[i]))
    place.add(part, paint, tone=0.4, lods=(0, 1, 2))


def waterline(wide: float, y: float, wave: float, count: int) -> list[tuple[float, float]]:
    """The edge of the water, from left to right. At both ends it lies at `y`."""
    line = []
    for i in range(count + 1):
        x = -wide + 2 * wide * i / count
        end = min(i, count - i, 2) / 2
        line.append((x, y + end * wave * (math.sin(x * 2.1 + 1) + 0.5 * math.sin(x * 4.7))))
    return line


def sea(place: kit.Building, wide: float, y: float, back: float, wave: float = 0.10) -> None:
    """Water whose far side and ends are straight, so it meets the game's sea. The part
    `water` can also be hidden."""
    now = place.now
    place.part("water")
    line = waterline(wide, y, wave, 16)
    flat(place, [*line, (wide, back), (-wide, back)], 0.020, "clothes_cool-light")
    foam = [Vector((x, at + 0.03, 0.026)) for x, at in line]
    place.add(kit.tube(foam, [0.012] + [0.034] * (len(foam) - 2) + [0.012], 5), "snow", lods=(0, 1))
    for i in range(4):
        x, at = wide * (i * 0.47 - 0.72), y + (back - y) * (0.35 + 0.45 * (i % 2))
        ring = [Vector((x + 0.24 * math.cos(a), at + 0.10 * math.sin(a), 0.028)) for a in (0.3, 1.0, 1.8, 2.6)]
        place.add(kit.tube(ring, [0.004, 0.012, 0.012, 0.004], 4), "snow", lods=(0,))
    place.part(now)


def shore(folder: str) -> None:
    """A long beach and the sea, for pictures. In the game the land itself has them."""
    place = kit.Building("shore", seed=109, part="sand")
    line = waterline(20.0, 0.0, 0.35, 60)
    line = [(-150.0, 0.0), *line, (150.0, 0.0)]
    dunes = [(x, -7.4 - 0.8 * math.sin(x * 0.5) - 0.4 * math.sin(x * 1.3)) for x, _ in line]
    flat(place, [*dunes, *[(x, y + 0.6) for x, y in reversed(line)]], 0.012, "path-light")
    place.part("sea")
    flat(place, [*line, (320.0, 320.0), (-320.0, 320.0)], 0.016, "clothes_cool-light")
    for off, thick in ((0.04, 0.045), (0.75, 0.022)):
        foam = [Vector((x, y + off, 0.02)) for x, y in line]
        place.add(kit.tube(foam, [thick] * len(foam), 5), "snow", lods=(0, 1))
    draw = place.random
    for _ in range(110):
        x, at, wide = draw.uniform(-32, 26), 1.6 + 44 * draw.random() ** 1.6, draw.uniform(0.3, 0.7)
        ring = [Vector((x + wide * math.cos(a), at + wide * 0.3 * math.sin(a), 0.018)) for a in (0.3, 1.0, 1.8, 2.6)]
        place.add(kit.tube(ring, [0.004, 0.022, 0.022, 0.004], 4), "snow", lods=(0,))
    place.finish(folder, budget=(6000, 3000, 900), drop=(0.0, 0.0))


def shrub(place: kit.Building, x: float, y: float, size: float) -> None:
    draw = place.random
    middle = Vector((x, y, 0.2 * size))
    # Something to hold it together when the lighter leaves have fallen.
    heart = kit.blob(0.40 * size, 0.85, 0.22, 2, x)
    place.add(heart, "leaves", Matrix.Translation((x, y, 0.30 * size)), puff=middle, tone=0.15, leafy=True)
    for i in range(17):
        angle, high = i * 2.4, (i + 0.5) / 17
        far = 0.40 * math.sqrt(1 - high * high) * size
        at = Vector((x + far * math.cos(angle), y + far * math.sin(angle), (0.10 + high * 0.46) * size))
        clump = kit.blob(draw.uniform(0.15, 0.21) * size, 0.85, 0.28, 2, i + x)
        tone = 0.2 + high * 0.6
        place.add(clump, "leaves", Matrix.Translation(at), puff=middle, tone=tone, leafy=True)


def berry_bushes(folder: str) -> None:
    """Six round bushes on a trodden clearing. The berries are big enough to see from above."""
    place = kit.Building("berry_bushes", seed=71, part="bushes")
    spots = [(-1.7, 0.7, 1.35), (0.0, 1.55, 1.5), (1.75, 0.8, 1.3), (-1.0, -0.9, 1.1), (1.05, -0.85, 1.2)]
    spots.append((0.15, 0.25, 1.0))
    for x, y, size in spots:
        shrub(place, x, y, size)

    def berries(i: int) -> None:
        x, y, size = spots[i % len(spots)]
        high = 0.25 + 0.68 * ((i * 0.618) % 1.0)
        angle = i * 2.4
        far = 0.60 * math.sqrt(1 - high * high) * size
        at = Vector((x + far * math.cos(angle), y + far * math.sin(angle), (0.14 + high * 0.58) * size))
        for k in range(3):
            off = Vector((0.045 * math.cos(k * 2.1), 0.045 * math.sin(k * 2.1), -0.03 * k))
            paint = "clothes_warm" if k else "clothes_warm-light"
            place.add(
                kit.blob(0.048, 1.0, 0.0, 1), paint, Matrix.Translation(at + off), lods=(0, 1) if k else (0, 1, 2)
            )

    # From above only a clear difference shows.
    left_over(place, 96, berries, {"full": 1.0, "half": 0.32, "low": 0.06})
    place.spot("work", (0.0, -1.9, 0.0), 180)
    place.spot("work", (-2.4, -0.5, 0.0), -120)
    place.spot("work", (2.4, -0.5, 0.0), 120)
    place.finish(folder, budget=limits(place), drop=(0.02, 0.05))


def nut_trees(folder: str) -> None:
    """Three hazels with many stems, low enough to pick from."""
    place = kit.Building("nut_trees", seed=73, part="trees")
    draw = place.random
    spots = [(-1.45, 0.7, 1.0), (1.35, 0.9, 1.08), (0.15, -0.95, 0.86)]
    rims = []
    for x, y, size in spots:
        foot = Vector((x, y, 0))
        for i in range(6):
            angle = math.tau * i / 6 + draw.uniform(-0.3, 0.3)
            way = Vector((math.cos(angle), math.sin(angle), 0))
            line = [foot + way * 0.08, foot + way * 0.22 * size + Vector((0, 0, 0.7 * size))]
            line.append(foot + way * 0.62 * size + Vector((0, 0, 1.6 * size)))
            place.add(kit.tube(line, [0.075, 0.055, 0.03], 6), "timber", lods=(0, 1, 2) if i % 2 else (0, 1))
        balls = [(foot + Vector((0, 0, 2.15)) * size, 0.70 * size)]
        for i in range(4):
            angle = math.tau * i / 4 + x
            off = Vector((0.62 * math.cos(angle), 0.62 * math.sin(angle), 1.72 + 0.12 * (i % 2))) * size
            balls.append((foot + off, 0.55 * size))
        trees.crown(place, balls, foot + Vector((0, 0, 1.8 * size)), ("second_leaf", "leaves"), 0.92)
        rims += balls[1:]

    def nuts(i: int) -> None:
        # They hang at the outside of the crown, in a green husk.
        middle, radius = rims[i % len(rims)]
        root = Vector(spots[(i % len(rims)) // 4][:2] + (0,))
        out = (Vector((middle.x, middle.y, 0)) - root).normalized()
        out = Matrix.Rotation((i * 0.618 % 1.0 - 0.5) * 2.6, 4, "Z") @ out + Vector((0, 0, -0.45 + (i % 5) * 0.24))
        at = middle + out.normalized() * (radius + 0.30)
        for k in range(3):
            off = Vector((0.085 * math.cos(k * 2.1 + i), 0.085 * math.sin(k * 2.1 + i), -0.03 * k))
            nut = Matrix.Translation(at + off)
            place.add(kit.blob(0.088, 1.15, 0.0, 1), "hair_3-light" if k else "path-dark", nut, lods=(0, 1))
            husk = kit.turned([(0.02, 0.105), (0.10, 0.075), (0.115, 0.015)], 6)
            place.add(husk, "second_leaf", nut.copy(), tone=0.9, lods=(0,))

    left_over(place, 60, nuts)
    for x, y, turn in ((0.0, -2.2, 180), (-2.3, -0.4, -110), (2.3, -0.2, 110)):
        place.spot("work", (x, y, 0.0), turn)
    place.finish(folder, budget=limits(place), drop=(0.02, 0.05))


def mushroom(place: kit.Building, at: Vector, size: float, paint: str) -> None:
    draw = place.random
    lean = Matrix.Rotation(draw.uniform(-0.2, 0.2), 4, "X") @ Matrix.Rotation(draw.uniform(-0.2, 0.2), 4, "Y")
    turn = Matrix.Translation(at) @ lean @ Matrix.Scale(size, 4)
    stem = [(0.075, -0.02), (0.055, 0.06), (0.05, 0.16)]
    place.add(kit.turned(stem, 7), "wall_lit", turn.copy(), lods=(0, 1))
    cap = [(0.05, 0.13), (0.165, 0.135), (0.17, 0.17), (0.12, 0.24), (0.04, 0.275)]
    place.add(kit.turned(cap, 9), paint, turn, lods=(0, 1, 2))


def mushroom_glade(folder: str) -> None:
    """A mossy log and an old stump, with a ring of mushrooms between them."""
    place = kit.Building("mushroom_glade", seed=77, part="glade")
    draw = place.random
    yard.log(place, put(-0.4, 1.45, 0.24, 9), 0.27, 2.7)
    for i in range(16):
        at = put(-1.6 + i * 0.155, 1.45 + draw.uniform(-0.12, 0.14), 0.47 + draw.uniform(-0.03, 0.02))
        place.add(kit.blob(draw.uniform(0.09, 0.16), 0.42, 0.25, 1, i), draw.choice(["green", "near_hills"]), at)
    stump_shape(place, Vector((1.55, -0.55, 0)), 0.9)
    for i in range(9):
        angle = i * 2.4
        far = 0.35 + 0.2 * i
        frond = put(far * math.cos(angle) * 1.2, far * math.sin(angle), 0, i * 40)
        for k in range(5):
            out = Vector((math.cos(k * 1.26), math.sin(k * 1.26), 0))
            line = [Vector((0, 0, 0)), out * 0.12 + Vector((0, 0, 0.18)), out * 0.32 + Vector((0, 0, 0.13))]
            place.add(kit.tube(line, [0.012, 0.045, 0.004], 4), "green", frond.copy(), lods=(0, 1))

    def grow(i: int) -> None:
        own = place.random
        paint = ("clay", "hair_3-light", "lamplight-dark")[i % 3]
        if i % 5 == 0:
            at = Vector((-1.5 + (i / 5) * 0.29, 1.28 - own.uniform(0, 0.1), 0.42))
        else:
            angle = math.tau * i / 42
            far = 1.15 + own.uniform(-0.16, 0.16)
            at = Vector((far * math.cos(angle) - 0.2, far * math.sin(angle) * 0.85 - 0.25, 0.0))
        mushroom(place, at, own.uniform(0.75, 1.55), paint)
        if own.random() < 0.6:
            mushroom(place, at + Vector((own.uniform(0.12, 0.2), own.uniform(-0.15, 0.15), 0)), 0.65, paint)

    left_over(place, 42, grow)
    place.spot("work", (0.0, -1.9, 0.0), 180)
    place.spot("work", (-1.9, -0.6, 0.0), -90)
    place.finish(folder, budget=limits(place), drop=(0.015, 0.05))


def fishing_spot(folder: str) -> None:
    """A crooked jetty with a net to dry. What's left shows as shadows under the water."""
    place = kit.Building("fishing_spot", seed=79, part="jetty")
    draw = place.random
    sea(place, 2.6, -0.85, 2.6)
    for i in range(14):
        y = -1.72 + i * 0.245
        size = (1.10 + draw.uniform(-0.07, 0.07), 0.225, 0.07)
        turn = (draw.uniform(-1.5, 1.5), draw.uniform(-1.5, 1.5), draw.uniform(-2.5, 2.5))
        place.block(draw.choice(["timber-light", "path-dark", "timber-light"]), size, (0, y, 0.36), turn, 0.018)
    for x in (-0.42, 0.42):
        place.beam("timber-dark", (x, -1.75, 0.31), (x * 1.02, 1.72, 0.31), 0.10, 0.02)
        for y in (-1.1, 0.35, 1.62):
            tall = 0.95 if y > 1 else 0.36
            post = [Vector((x * 1.35, y, -0.36)), Vector((x * 1.38 + draw.uniform(-0.05, 0.05), y, tall))]
            place.add(kit.tube(post, [0.085, 0.075], 8), "timber", lods=(0, 1, 2))
    for x in (0.55,):
        coil = [Vector((x + 0.11 * math.cos(a), 1.62 + 0.11 * math.sin(a), 0.55 + a * 0.008)) for a in range(20)]
        place.add(kit.tube(coil, [0.018] * 20, 5), "path-dark", lods=(0,))
    # A net between two poles on the shore.
    ends = (Vector((-2.05, -1.35, 0)), Vector((-0.95, -1.75, 0)))
    for end in ends:
        place.add(kit.tube([end - Vector((0, 0, 0.1)), end + Vector((0, 0, 1.45))], [0.05, 0.04], 7), "timber")

    def net(t: float, down: float) -> Vector:
        sag = 0.22 * math.sin(math.pi * t) * (1.2 - down * 0.4)
        return ends[0].lerp(ends[1], t) + Vector((0, 0.12 * math.sin(3 * t + down * 2), 1.38 - down * 0.85 - sag))

    for k in range(8):
        line = [net(i / 8, k / 7) for i in range(9)]
        place.add(kit.tube(line, [0.011] * 9, 4), "path", lods=(0, 1) if k % 2 == 0 else (0,))
    for i in range(12):
        line = [net((i + 0.5) / 12, k / 4) for k in range(5)]
        place.add(kit.tube(line, [0.010] * 5, 4), "path", lods=(0,))
    for i in range(5):
        place.add(kit.blob(0.05, 0.8, 0.0, 1), "clay", Matrix.Translation(net((i + 0.5) / 5, 0.0)), lods=(0, 1))
    # A rod that waits for a bite.
    rod = [Vector((-0.3, 1.0, 0.42)), Vector((-0.62, 1.75, 1.25)), Vector((-0.85, 2.25, 1.62))]
    place.add(kit.tube(rod, [0.026, 0.018, 0.008], 6), "path-dark", lods=(0, 1))
    line = [rod[2], Vector((-0.92, 2.32, 0.9)), Vector((-0.95, 2.35, 0.05))]
    place.add(kit.tube(line, [0.005] * 3, 3), "snow", lods=(0,))
    place.add(kit.blob(0.05, 1.2, 0.0, 1), "clothes_warm", Matrix.Translation((-0.95, 2.35, 0.05)), lods=(0, 1))
    bucket(place, put(0.32, -1.25, 0.43, 30))

    def fish(i: int) -> None:
        side = 1 if i % 2 else -1
        # Deep enough that the sea draws no foam around it, and out where it's deep.
        at = put(side * (0.95 + 0.42 * ((i // 2) % 3)), 0.50 + 0.235 * i, -0.19 - 0.03 * (i % 3), 40 + i * 77)
        shape = [(-0.21, 0.0), (-0.08, -0.055), (0.08, -0.05), (0.15, -0.015), (0.24, -0.07), (0.22, 0.0)]
        shape += [(0.24, 0.07), (0.15, 0.015), (0.08, 0.05), (-0.08, 0.055)]
        lying = at @ Matrix.Rotation(math.pi / 2, 4, "X")
        place.add(kit.extruded(shape, 0.008, 0.0), "clothes_cool-deep", lying, lods=(0, 1, 2))

    left_over(place, 9, fish)
    # The sea is behind the front of the model, so whoever fishes or sits here looks the other way.
    place.spot("work", (0.0, 1.35, 0.43), 180)
    place.spot("seat", (0.0, 1.75, 0.43), 180)
    place.finish(folder, budget=limits(place), drop=(0.02, 0.06))


def sand(y: float) -> float:
    """How high the game's beach is at this y, seen from a place with its sea at 1.25."""
    return -0.08 + 0.04 * max(-1.6, min(1.6, 1.25 - y))


SHELLS = (
    "wall_lit",
    "skin_1",
    "wall_lit",
    "path",
    "skin_1-light",
    "wall_lit",
    "clay-light",
    "skin_1",
    "wall_shaded",
    "stone-light",
)


def shell_beach(folder: str) -> None:
    """Driftwood, seaweed and shells that the sea brought. The land has the sand: a sheet of our own
    would lie on it with an edge, and people who fish here stand close to the water."""
    place = kit.Building("shell_beach", seed=83, part="sand")
    draw = place.random
    sea(place, 3.4, 1.25, 2.9, 0.12)
    wood = [Vector((-2.4, -1.5, 0.12)), Vector((-1.6, -1.15, 0.17)), Vector((-0.7, -1.2, 0.12)), Vector((0, -0.9, 0.2))]
    place.add(kit.tube(wood, [0.05, 0.125, 0.11, 0.03], 8), "hair_elder", lods=(0, 1, 2))
    place.add(
        kit.tube([wood[1], Vector((-1.45, -1.5, 0.42)), Vector((-1.2, -1.65, 0.62))], [0.06, 0.04, 0.012], 6),
        "hair_elder",
    )
    for i in range(5):
        pebble = kit.blob(draw.uniform(0.07, 0.17), 0.55, 0.15, 2, i)
        place.add(
            pebble, draw.choice(["stone", "stone-light"]), put(2.3 + draw.uniform(-0.3, 0.6), 0.2 + 0.16 * i, 0.02)
        )
    # How far the last storm came.
    for i in range(26):
        x = -2.9 + 5.8 * (i + draw.uniform(0.1, 0.9)) / 26
        at = put(x, -1.95 + 0.22 * math.sin(x * 1.3) + draw.uniform(-0.13, 0.13), 0.01, draw.uniform(0, 360))
        if i % 4 == 1:
            long = draw.uniform(0.10, 0.22)
            twig = [Vector((-long, 0, 0.012)), Vector((0, 0.03, 0.03)), Vector((long, 0, 0.012))]
            place.add(kit.tube(twig, [0.010, 0.018, 0.008], 5), "hair_elder", at, lods=(0, 1))
        else:
            # A few strands of seaweed, as wet things lie: all from one spot, and bent.
            paint = draw.choice(["green", "leaves-dark", "timber-light"])
            for k in range(draw.choice([3, 4])):
                long, bend = draw.uniform(0.14, 0.30), draw.uniform(-1.2, 1.2)
                strand, spot = [], Vector((0, 0, 0.012))
                for step in range(5):
                    strand.append(spot.copy())
                    way = k * 1.9 + bend * step / 2
                    spot += Vector((math.cos(way), math.sin(way), 0)) * long / 4
                leaf = kit.tube(strand, [0.010, 0.020, 0.024, 0.018, 0.004], 4)
                place.add(leaf, paint, at.copy(), lods=(0, 1) if k == 0 else (0,))

    def shell(i: int) -> None:
        own = place.random
        # The waves leave them in small drifts, and only some lie on their own.
        spot = i if i % 4 == 0 else 60 + i % 9
        apart = 0.0 if i % 4 == 0 else 0.24
        x = -2.5 + 5.0 * ((spot * 0.7549 + 0.3) % 1.0) + own.gauss(0, apart)
        y = min(-1.9 + 2.9 * ((spot * 0.5698 + 0.1) % 1.0) + own.gauss(0, apart * 0.7), 1.0)
        size = own.uniform(0.95, 1.4) if i % 5 == 0 else own.uniform(0.5, 0.95)
        at = put(x, y, 0.012, own.uniform(0, 360)) @ Matrix.Scale(size, 4)
        # Pale, or they'd be stones: cream, rose and sand, and a dark one now and then.
        paint = SHELLS[i % len(SHELLS)]
        if i % 3 == 0:
            # A pointed one, lying on its side.
            cone = [(0.006, 0.0), (0.026, 0.055), (0.022, 0.065), (0.046, 0.12), (0.040, 0.13)]
            cone += [(0.070, 0.19), (0.060, 0.20), (0.078, 0.25), (0.030, 0.33)]
            lies = at @ Matrix.Translation((0, 0, 0.045)) @ Matrix.Rotation(math.pi / 2 + 0.13, 4, "Y")
            place.add(kit.turned(cone, 7), paint, lies, lods=(0, 1))
            return
        # One half of a cockle, hollow side down: ribs from the hinge to a wavy rim.
        fan = bmesh.new()
        hinge = fan.verts.new((0, -0.10, 0.022))
        rows = []
        for out, high in ((0.55, 0.058), (0.86, 0.040), (1.0, 0.0)):
            row = []
            for k in range(13):
                angle, rib = math.pi * (-0.06 + 1.12 * k / 12), k % 2
                far = 0.125 * out * (1.0 if rib else 0.93)
                up = high * (1.0 if rib else 0.78)
                row.append(fan.verts.new((far * math.cos(angle), far * math.sin(angle) - 0.03 * out, up)))
            rows.append(row)
        for k in range(12):
            fan.faces.new((hinge, rows[0][k], rows[0][k + 1]))
            for near, far in ((rows[0], rows[1]), (rows[1], rows[2])):
                fan.faces.new((near[k], far[k], far[k + 1], near[k + 1]))
        # The two ears beside the hinge.
        for near, far in ((rows[0], rows[1]), (rows[1], rows[2])):
            fan.faces.new((hinge, far[0], near[0]))
            fan.faces.new((hinge, near[-1], far[-1]))
        fan.normal_update()
        place.add(fan, paint, at, closed=False, lods=(0, 1))

    left_over(place, 56, shell)
    # The land here goes down to the sea (`client/hills.gd`), and all of it lies on that.
    for piece in place.pieces:
        if piece["part"] != "water":
            piece["verts"] = [(at + Vector((0, 0, sand(at.y))), tone) for at, tone in piece["verts"]]
    place.spot("work", (0.5, 1.2, sand(1.2)), 180)
    place.spot("work", (-1.3, 1.15, sand(1.15)), 172)
    place.finish(folder, budget=limits(place), drop=(0.02, 0.05))


CLUMPS = [
    (0, 0.10),
    *((k, 0.38 + 0.05 * (k % 3)) for k in range(1, 5)),
    *((k, 0.80 + 0.07 * (k % 3)) for k in range(5, 15)),
]
STUBBLE = ["path", "reed-straw", "path-light", "timber-light"]


def reed_bed(folder: str) -> None:
    """Tall reeds in shallow water. Cut ones leave short stubs. The part `water` has the pond and its
    bank, and `bank` what stands and lies there."""
    place = kit.Building("reed_bed", seed=89, part="bank")
    draw = place.random
    middle = Vector((0.0, 0.1, 0.0))
    edge = pond(place, Vector((2.62, 2.42)), 1.3, (middle.x, middle.y))
    for i, spot in enumerate(edge):
        # Grass and rushes hang over the bank, thick in places, and stones lie in between. It stays
        # open where people stand to cut.
        way = (spot - middle).normalized()
        thick = math.sin(i * 0.52 + 0.8) + 0.5 * math.sin(i * 1.27)
        if spot.y < -1.5 and abs(spot.x) < 1.0 or spot.x < -1.9 and -1.6 < spot.y < -0.3:
            continue
        for _ in range(2 if thick > 0.6 else 1 if thick > -0.7 else 0):
            foot = spot + way * draw.uniform(0.12, 0.40) + Vector((-way.y, way.x, 0)) * draw.uniform(-0.14, 0.14)
            grow(place, foot, draw.uniform(0.16, 0.44))
        if thick < 0.1 and draw.random() < 0.55:
            stone = kit.blob(draw.uniform(0.07, 0.17), 0.55, 0.15, 1, i * 0.7)
            foot = spot + way * draw.uniform(-0.12, 0.26)
            paint = draw.choice(["stone", "stone", "stone-light", "stone-warm"])
            place.add(stone, paint, put(foot.x, foot.y, 0.03, i * 37), lods=(0, 1, 2))
    # They grow in clumps with open water between them, never in rings.
    count, spots = 84, []
    middles = [Vector((2.0 * far * math.cos(k * 2.4), 1.75 * far * math.sin(k * 2.4) + 0.12, 0)) for k, far in CLUMPS]
    while len(spots) < count:
        middle = middles[len(spots) % len(middles)]
        spot = middle + Vector((draw.gauss(0, 0.27), draw.gauss(0, 0.24), 0))
        inside = (spot.x / 2.45) ** 2 + ((spot.y - 0.12) / 2.2) ** 2 < 1.0
        if inside and all((spot - other).length > 0.13 for other in spots):
            spots.append(spot)
    for spot in spots:
        # What the sickle leaves: short stalks at a slant, some still green, and a new shoot.
        for _ in range(draw.choice([3, 4, 5])):
            foot = spot + Vector((draw.uniform(-0.10, 0.10), draw.uniform(-0.10, 0.10), -0.02))
            tall = draw.uniform(0.07, 0.26)
            top = foot + Vector((draw.uniform(-0.06, 0.06), draw.uniform(-0.06, 0.06), tall))
            place.add(kit.tube([foot, top], [0.017, 0.013], 4), draw.choice(STUBBLE), lods=(0,))
        if draw.random() < 0.45:
            way = draw.uniform(0, math.tau)
            out = Vector((math.cos(way), math.sin(way), 0))
            line = [spot, spot + out * 0.04 + Vector((0, 0, 0.20)), spot + out * 0.15 + Vector((0, 0, 0.36))]
            place.add(kit.tube(line, [0.012, 0.018, 0.003], 3), "reed-light", tone=0.8, lods=(0, 1))
    for i in range(7):
        # Stalks that nobody picked up lie on the water.
        at = put(draw.uniform(-1.7, 1.7), draw.uniform(-1.3, 1.5), 0.034, draw.uniform(0, 360))
        long = draw.uniform(0.25, 0.5)
        stalk = [Vector((-long, 0, 0)), Vector((0, draw.uniform(-0.05, 0.05), 0.004)), Vector((long, 0, 0))]
        place.add(kit.tube(stalk, [0.014, 0.016, 0.005], 4), STUBBLE[i % 3], at, lods=(0,))

    # Water lilies where the water is open.
    pads = []
    for _ in range(900):
        at = Vector((draw.uniform(-2.2, 2.2), draw.uniform(-1.9, 2.0), 0.032))
        wide = draw.uniform(0.11, 0.19)
        inside = (at.x / 1.95) ** 2 + ((at.y - 0.1) / 1.75) ** 2 < 1.0
        free = all((Vector((at.x, at.y, 0)) - spot).length > wide + 0.13 for spot in spots)
        if len(pads) < 11 and inside and free and all((at - pad).length > wide + far for pad, far in pads):
            pads.append((at, wide))
    for i, (at, wide) in enumerate(pads):
        leaf, turn = bmesh.new(), draw.uniform(0, math.tau)
        rim = [Vector((math.cos(turn + 0.25 + a * 0.578), math.sin(turn + 0.25 + a * 0.578), 0)) for a in range(11)]
        leaf.faces.new([leaf.verts.new(at), *[leaf.verts.new(at + way * wide) for way in rim]])
        place.add(leaf, "reed" if i % 3 else "reed-light", tone=0.6, lods=(0, 1))
        if i % 4 == 0:
            for k in range(7):
                way = Vector((math.cos(k * 0.9), math.sin(k * 0.9), 0))
                petal = [
                    at + way * 0.012,
                    at + way * 0.05 + Vector((0, 0, 0.03)),
                    at + way * 0.075 + Vector((0, 0, 0.075)),
                ]
                place.add(kit.tube(petal, [0.012, 0.026, 0.004], 4), "snow", lods=(0,))
            place.add(
                kit.blob(0.026, 0.8, 0.0, 1), "lamplight", Matrix.Translation(at + Vector((0, 0, 0.035))), lods=(0,)
            )

    def reeds(i: int) -> None:
        own, spot = place.random, spots[i]
        lean = Vector((own.uniform(-0.12, 0.12), own.uniform(-0.12, 0.12), 0))
        tall = own.uniform(1.15, 1.75)
        for k in range(5):
            way = Vector((math.cos(k * 1.26 + i), math.sin(k * 1.26 + i), 0))
            high = tall * own.uniform(0.7, 1.0)
            line = [spot + way * 0.04, spot + way * 0.10 + lean * 0.5 + Vector((0, 0, high * 0.6))]
            line.append(spot + way * own.uniform(0.18, 0.36) + lean + Vector((0, 0, high)))
            paint = own.choice(["reed-straw", "reed", "reed-light"])
            place.add(kit.tube(line, [0.022, 0.026, 0.003], 3), paint, tone=own.uniform(0.3, 0.8), lods=(0,))
        if i % 2 == 0:
            top = spot + lean * 1.1 + Vector((0, 0, tall + 0.12))
            place.add(kit.tube([spot, top], [0.012, 0.008], 3), "reed-light", lods=(0,))
            # As thick as a thumb, round at both ends, with what's left of its flower on top.
            thick = own.uniform(0.030, 0.040)
            line = [(0.012, -0.31), (thick * 0.8, -0.295), (thick, -0.25), (thick, -0.09), (thick * 0.7, -0.05)]
            head = kit.turned([*line, (0.012, -0.03), (0.007, 0.06)], 7)
            place.add(head, "hair_3-light" if i % 4 else "hair_3", Matrix.Translation(top), lods=(0,))
            far = kit.turned([(0.02, -0.30), (0.042, -0.24), (0.036, -0.05)], 4)
            place.add(far, "hair_3-light", Matrix.Translation(top), lods=(1,))
        far = kit.turned([(0.05, 0.0), (0.17, tall * 0.62), (0.03, tall)], 4)
        place.add(far, "reed" if i % 2 else "reed-straw", Matrix.Translation(spot + lean * 0.5), lods=(1, 2))

    left_over(place, count, reeds)
    place.spot("work", (0.0, -2.55, 0.0), 180)
    place.spot("work", (-2.6, -1.0, 0.0), -90)
    place.finish(folder, budget=limits(place), drop=(0.0, 0.0))


# The layers of a cut bank from the bottom, and how high each one is.
CLAY = (("skin_4", 0.40), ("clay-light", 0.36), ("skin_4-light", 0.34))


def arc(line: list[tuple[float, list[tuple[float, float]]]]) -> bmesh.types.BMesh:
    """A solid piece around the pit: for each angle its outline there, as points of (far, high)."""
    part = bmesh.new()
    part.verts.layers.float.new("boxy")
    rings = []
    for angle, outline in line:
        way = Vector((math.cos(angle), 0.98 * math.sin(angle), 0))
        rings.append([part.verts.new(way * far + Vector((0, 0.15, high))) for far, high in outline])
    count = len(rings[0])
    for one, other in zip(rings, rings[1:], strict=False):
        for i in range(count):
            j = (i + 1) % count
            part.faces.new((one[i], one[j], other[j], other[i]))
    part.faces.new(rings[0])
    part.faces.new(rings[-1])
    return part


def cut_bank(place: kit.Building, most: int) -> None:
    """The bank people dig from, `most` layers high: steps with the marks of the spade, dark soil on
    top, and turf that hangs over the edge and runs out into the meadow behind."""
    first, last = 2 + (3 - most) * 9, 178 - (3 - most) * 9
    cells = 17

    def near(turn: float) -> float:
        """0 at both ends of the bank, 1 where it's as high as it gets."""
        return min(max(min(turn - first, last - turn) / 34, 0.0), 1.0)

    def rise(turn: float) -> float:
        now = near(turn)
        return now * now * (3 - 2 * now) + 0.05 * math.sin(turn * 0.11) * now

    def sunk(turn: float, outline: list[tuple[float, float]]) -> tuple[float, list[tuple[float, float]]]:
        """The ends go down into the meadow, and back from the pit."""
        down = (1 - near(turn)) ** 2
        return math.radians(turn), [(far + (2.45 - far) * 0.5 * down, high - 0.24 * down) for far, high in outline]

    def cuts(layer: int) -> list[tuple[float, float]]:
        """Where a layer's face stands at each angle. It jumps from one cut of the spade to the next."""
        own = random.Random(layer + 40)
        line = []
        for i in range(cells):
            far = 1.60 + 0.20 * layer + own.uniform(-0.075, 0.075)
            for end in (i, i + 1):
                turn = first + (last - first) * (end + (0.04 if end == i else -0.04)) / cells
                line.append((turn, far))
        return line

    low = 0.0
    for layer in range(most):
        paint, tall = CLAY[layer]
        high = low + tall
        line = []
        for turn, far in cuts(layer):
            up = rise(turn)
            foot = -0.05 if layer == 0 else low * up - 0.03
            line.append(sunk(turn, [(far, foot), (far + 0.05, high * up), (2.36, high * up), (2.36, foot)]))
        place.add(arc(line), paint, tone=0.35 + 0.2 * layer, lods=(0, 1, 2))
        low = high
    top = cuts(most - 1)
    own = random.Random(most + 60)
    soil, turf = [], []
    for turn, far in top:
        up = rise(turn)
        outline = [(far + 0.03, low * up - 0.01), (far + 0.02, low * up + 0.09)]
        soil.append(sunk(turn, [*outline, (2.34, low * up + 0.09), (2.34, -0.02)]))
        over = far - own.uniform(0.02, 0.07)
        crest = low * up + 0.15
        line = [(over, low * up + 0.07), (over + 0.03, crest - 0.01), (2.38, crest + 0.03)]
        turf.append(sunk(turn, [*line, (2.64, crest * 0.66), (2.90, -0.05), (2.42, -0.05)]))
    place.add(arc(soil), "dark_wood", tone=0.6, lods=(0, 1, 2))
    place.add(arc(turf), "grass", tone=0.55, lods=(0, 1, 2))
    place.random = own
    for i in range(3 + 3 * most):
        turn = first + 26 + (last - first - 52) * (i + own.uniform(0.2, 0.8)) / (3 + 3 * most)
        far = own.uniform(2.02, 2.36) if most > 1 else own.uniform(1.85, 2.36)
        at = Vector((far * math.cos(math.radians(turn)), 0.15 + 0.98 * far * math.sin(math.radians(turn)), 0))
        at.z = low * rise(turn) + 0.14
        grow(place, at, own.uniform(0.14, 0.30))
    # Roots that the spade has laid bare.
    for turn, far in top[5 : len(top) - 5 : 6]:
        angle, up = math.radians(turn + 2.5), low * rise(turn) + 0.06
        way = Vector((math.cos(angle), 0.98 * math.sin(angle), 0))
        side = Vector((-way.y, way.x, 0)) * own.uniform(-0.12, 0.12)
        middle = Vector((0, 0.15, 0))
        line = [
            middle + way * (far + 0.10) + Vector((0, 0, up)),
            middle + way * (far - 0.06) + Vector((0, 0, up - 0.03)),
        ]
        line.append(middle + way * (far - 0.05) + side + Vector((0, 0, up - own.uniform(0.16, 0.28))))
        place.add(kit.tube(line, [0.018, 0.015, 0.004], 4), "timber-light", lods=(0,))
    for i in range(3 + most):
        # Clods that came down lie at its foot.
        angle, far = math.radians(first + 26 + (last - first - 52) * i / (2 + most)), own.uniform(1.36, 1.54)
        clod = kit.blob(own.uniform(0.07, 0.13), 0.7, 0.25, 1, i + 20)
        at = put(far * math.cos(angle), 0.15 + far * math.sin(angle), 0.05)
        place.add(clod, own.choice(["skin_4", "clay-light"]), at, lods=(0, 1))


def clay_pit(folder: str) -> None:
    """A cut bank of red clay with a puddle, planks to walk on and a spade."""
    place = kit.Building("clay_pit", seed=91, part="ground")
    draw = place.random
    # The clay works' mill stands here, and people walk round it (deposits.py).
    mill = Vector((1.62, -2.22))
    ground(place, Vector((3.0, 2.9)), 0.03, "skin_4-light", 4.1, trodden=lambda at: (at.xy - mill).length < 1.25)
    fields.soil(place, Vector((1.9, 1.5)), 0.045, "skin_4")
    pond(place, Vector((1.12, 0.80)), 2.9, (0.72, -0.58), 0.056, "skin_4-dark")
    for i in range(3):
        at = (-1.0 + draw.uniform(-0.05, 0.05), -2.2 + i * 0.32, 0.05)
        place.block("timber-light", (1.7, 0.27, 0.05), at, (0, 0, draw.uniform(-6, 6)), 0.015)
    for i in range(12):
        lump = kit.blob(draw.uniform(0.07, 0.16), 0.7, 0.2, 1, i)
        place.add(lump, "skin_4", put(draw.uniform(-2.4, 2.4), draw.uniform(-2.2, 0.4), 0.04), lods=(0, 1))
    place.beam("timber-light", (1.95, -1.0, 0.1), (2.12, -0.92, 1.05), 0.045, 0.014, lods=(0, 1))
    place.block("stone-dark", (0.24, 0.045, 0.32), (1.90, -1.02, -0.06), (0, 8, 0), 0.015, lods=(0, 1))
    bucket(place, put(-1.5, -1.25, 0.05), full=False)
    for state, most in (("full", 3), ("half", 2), ("low", 1)):
        kept = place.random
        place.part(state)
        cut_bank(place, most)
        place.random = kept
    place.spot("work", (-0.4, 0.4, 0.05), 180)
    place.spot("work", (0.9, 0.55, 0.05), 150)
    place.finish(folder, budget=limits(place), drop=(0.02, 0.05))


def quarry(folder: str) -> None:
    """A stepped rock face, with cut blocks and a tripod for lifting them."""
    place = kit.Building("quarry_1", seed=97, part="ground")
    draw = place.random
    ground(place, Vector((5.1, 4.9)), 0.03, "stone-light", 2.2)
    for i in range(46):
        chip = kit.blob(draw.uniform(0.05, 0.16), 0.6, 0.3, 1, i)
        at = put(draw.uniform(-4.2, 4.2), draw.uniform(-3.9, 1.0), 0.03)
        place.add(chip, draw.choice(["stone", "stone-dark", "stone-light"]), at, lods=(0, 1) if i % 3 == 0 else (0,))
    for x, y, z, turn in ((-2.9, -1.9, 0, 12), (-2.1, -2.0, 0, -7), (-2.5, -1.9, 0.5, 3), (2.6, -2.4, 0, 25)):
        place.block(draw.choice(["stone", "stone-light"]), (0.74, 0.52, 0.48), (x, y, z), (0, 0, turn), 0.045)
    top = Vector((1.0, -0.5, 2.7))
    for i in range(3):
        angle = math.tau * i / 3 + 0.4
        foot = (1.0 + 1.15 * math.cos(angle), -0.5 + 1.15 * math.sin(angle), 0.0)
        place.beam("timber", foot, (top.x - 0.12 * math.cos(angle), top.y - 0.12 * math.sin(angle), 2.85), 0.12, 0.03)
    rope = [top, Vector((1.0, -0.5, 1.5)), Vector((1.0, -0.5, 1.02))]
    place.add(kit.tube(rope, [0.024] * 3, 5), "path-dark", lods=(0, 1))
    place.block("stone-light", (0.62, 0.5, 0.42), (1.0, -0.5, 0.60), (0, 0, 24), 0.045)
    for turn in (24, 114):
        band = put(1.0, -0.5, 0.595, turn) @ Matrix.Translation((0, 0, 0))
        place.box("path-dark", (0.66 if turn == 24 else 0.54, 0.05, 0.435), band, 0.01, lods=(0,))

    # The cliff behind always stands: tall, uneven, with grass on top and boulders at its foot.
    x = -4.6
    for i in range(7):
        wide = draw.uniform(1.15, 1.55)
        tall = (1.9, 2.7, 3.5, 3.9, 3.4, 2.8, 1.9)[i] + draw.uniform(-0.15, 0.15)
        y = 3.95 + draw.uniform(-0.15, 0.2)
        turn = (draw.uniform(1, 4), draw.uniform(-3, 3), draw.uniform(-9, 9))
        low = tall * draw.uniform(0.50, 0.62)
        place.block("stone-dark", (wide + 0.35, 1.55, low), (x + wide / 2, y - 0.12, -0.08), turn, 0.16, 0.94)
        place.block(
            "stone", (wide + 0.15, 1.35, tall - low + 0.2), (x + wide / 2, y + 0.05, low - 0.2), turn, 0.18, 0.86
        )
        for k in range(2):
            tuft = put(x + wide * (0.3 + 0.45 * k), y + draw.uniform(-0.25, 0.25), tall - 0.05)
            place.add(
                kit.blob(draw.uniform(0.42, 0.58), 0.30, 0.25, 2, i * 2 + k), draw.choice(["grass", "green"]), tuft
            )
        x += wide
    boulders = ((-4.35, 2.1, 0.7), (-4.5, 1.1, 0.45), (4.3, 2.2, 0.75), (4.45, 1.2, 0.5), (3.9, 1.0, 0.28))
    for x, y, size in boulders:
        rock = kit.blob(size, 0.85, 0.32, 2, x + y)
        place.add(rock, "stone-dark", put(x, y, size * 0.48, x * 50))

    # Benches of stone in front of it, in courses like the layers of a real rock.
    # For every metre from left to right: how many courses are still there.
    heights = {
        "full": (2, 3, 3, 3, 2, 3, 3, 2),
        "half": (2, 3, 2, 1, 0, 1, 2, 2),
        "low": (1, 1, 0, 0, 0, 0, 0, 1),
    }
    courses = []
    own = random.Random(5)
    for tier in range(3):
        x = -3.85 + own.uniform(0.0, 0.3)
        while x < 3.5:
            wide = min(own.uniform(0.85, 1.75), 3.95 - x)
            courses.append((tier, x + wide / 2, wide, own.randrange(1000)))
            x += wide
    for state, columns in heights.items():
        place.part(state)
        for tier, x, wide, seed in courses:
            if columns[min(max(int(x + 4.0), 0), 7)] <= tier:
                continue
            own = random.Random(seed)
            deep = 1.75 - tier * 0.45 + own.uniform(-0.12, 0.12)
            size = (wide - 0.03, deep, 0.74)
            turn = (own.uniform(-1.5, 1.5), own.uniform(-1.5, 1.5), own.uniform(-4, 4))
            paint = own.choice(["stone", "stone-light", "stone", "stone-dark"])
            place.block(paint, size, (x, 3.45 - deep / 2, tier * 0.70 - 0.04), turn, own.uniform(0.07, 0.13), 0.96)
            if columns[min(max(int(x + 4.0), 0), 7)] == tier + 1 and seed % 3:
                rubble = kit.blob(own.uniform(0.10, 0.20), 0.7, 0.3, 1, seed)
                at = put(x + own.uniform(-0.3, 0.3), 3.45 - deep * 0.7, tier * 0.70 + 0.74)
                place.add(rubble, "stone-light", at, lods=(0, 1))
    place.spot("work", (-1.0, 0.7, 0.03), 180)
    place.spot("work", (2.6, 0.6, 0.03), 180)
    place.finish(folder, budget=limits(place), drop=(0.02, 0.06))


def ore_outcrop(folder: str) -> None:
    """Dark rocks that break out of the ground, with rusty ore in the cracks."""
    place = kit.Building("ore_outcrop", seed=101, part="rock")
    draw = place.random
    # The mine's track comes out here (deposits.py).
    ground(place, Vector((2.5, 2.35)), 0.02, "stone-dark", 5.4, trodden=lambda at: at.x > 1.15 and at.y < 1.3)
    crags = [(0.0, 0.7, 1.9, 0.95), (-1.05, 0.55, 1.35, 0.8), (1.1, 0.6, 1.2, 0.85), (0.5, 1.35, 1.5, 0.8)]
    crags += [(-0.55, -0.25, 0.75, 0.6), (0.85, -0.35, 0.6, 0.55), (-1.55, -0.2, 0.5, 0.45)]
    for i, (x, y, tall, wide) in enumerate(crags):
        turn = (draw.uniform(-9, 9), draw.uniform(-11, 11), draw.uniform(0, 90))
        paint = ("stone-dark", "stone-deep", "stone-dark", "stone")[i % 4]
        place.block(paint, (wide, wide * 0.9, tall + 0.22), (x, y, -0.30), turn, 0.13, 0.55)
        if i < 4:
            moss = kit.blob(0.24, 0.4, 0.3, 1, i)
            place.add(moss, "green", put(x + 0.1, y + 0.12, tall - 0.10), lods=(0, 1))
    for i in range(16):
        chip = kit.blob(draw.uniform(0.05, 0.13), 0.6, 0.3, 1, i)
        place.add(chip, "stone-dark", put(draw.uniform(-2, 2), draw.uniform(-1.9, -0.6), 0.02), lods=(0,))

    def ore(i: int) -> None:
        own = place.random
        x, y, tall, wide = crags[i % len(crags)]
        angle = -math.pi / 2 + (i * 0.618 % 1.0 - 0.5) * 3.6
        high = 0.12 + 0.72 * ((i * 0.381) % 1.0)
        far = wide * 0.5 * (1.02 - 0.42 * high)
        at = Vector((x + far * math.cos(angle), y + far * math.sin(angle), tall * high))
        for k in range(3):
            off = Vector((own.uniform(-0.10, 0.10), own.uniform(-0.05, 0.05), own.uniform(-0.09, 0.09)))
            size = own.uniform(0.11, 0.18)
            turn = Matrix.Rotation(own.uniform(0, 3), 4, Vector((1, own.random(), 1)).normalized())
            paint = ("clay", "orange", "lamplight-dark")[k]
            place.box(paint, (size, size, size * 0.8), Matrix.Translation(at + off) @ turn, 0.03)

    left_over(place, 30, ore)
    place.spot("work", (0.0, -1.3, 0.02), 180)
    place.spot("work", (1.7, -0.4, 0.02), 120)
    place.finish(folder, budget=limits(place), drop=(0.02, 0.06))


def stump_shape(place: kit.Building, at: Vector, size: float) -> None:
    draw = place.random
    where = Matrix.Translation(at) @ Matrix.Scale(size, 4)
    side = kit.turned([(0.46, -0.05), (0.34, 0.09), (0.30, 0.28), (0.31, 0.42)], 13)
    for vert in side.verts:
        angle = math.atan2(vert.co.y, vert.co.x)
        grow = 1.0 + 0.10 * math.cos(angle * 5) * max(0.35 - vert.co.z, 0.0) * 3
        vert.co.x *= grow
        vert.co.y *= grow
        vert.co.z += 0.05 * vert.co.x if vert.co.z > 0.3 else 0.0
    place.add(side, "timber", where.copy(), lods=(0, 1, 2))
    lean = where @ Matrix.Translation((0, 0, 0.42)) @ Matrix.Rotation(-0.05, 4, "Y")
    for i, (r, paint) in enumerate(((0.265, "path"), (0.18, "wall_shaded"), (0.10, "path"))):
        disc = kit.turned([(r, 0.0), (r, 0.008 + 0.006 * i)], 12)
        place.add(disc, paint, lean.copy(), lods=(0, 1, 2) if i == 0 else (0,))
    for i in range(4):
        angle = math.tau * i / 4 + draw.uniform(-0.3, 0.3)
        way = Vector((math.cos(angle), math.sin(angle), 0))
        root = [
            way * 0.30 + Vector((0, 0, 0.10)),
            way * 0.52 + Vector((0, 0, 0.03)),
            way * 0.74 + Vector((0, 0, -0.05)),
        ]
        place.add(kit.tube(root, [0.09, 0.06, 0.02], 6), "timber", where.copy(), lods=(0, 1))


def stumps(folder: str) -> None:
    """What a felled tree leaves: a fresh stump with chips, and an old one that things grow on."""
    fresh = kit.Building("stump", seed=103)
    stump_shape(fresh, Vector((0, 0, 0)), 1.0)
    for _ in range(12):
        far, angle = fresh.random.uniform(0.5, 0.95), fresh.random.uniform(0, math.tau)
        chip = put(far * math.cos(angle), far * math.sin(angle), 0.0, fresh.random.uniform(0, 180))
        fresh.box("path", (0.11, 0.05, 0.022), chip, 0.0, lods=(0,))
    fresh.finish(folder)
    old = kit.Building("stump_02", seed=107)
    stump_shape(old, Vector((0, 0, 0)), 1.12)
    for i in range(10):
        angle = i * 2.4
        at = put(0.33 * math.cos(angle), 0.33 * math.sin(angle), 0.10 + 0.04 * i)
        old.add(
            kit.blob(old.random.uniform(0.07, 0.13), 0.6, 0.25, 1, i), old.random.choice(["green", "near_hills"]), at
        )
    for x, y, z, size in ((0.38, -0.22, 0.02, 0.9), (0.50, -0.10, 0.0, 0.6), (-0.12, 0.08, 0.46, 0.7)):
        mushroom(old, Vector((x, y, z)), size, "clay")
    old.finish(folder)


if __name__ == "__main__":
    into = kit.start()
    chosen = sys.argv[sys.argv.index("--") + 2 :]
    makers = (berry_bushes, nut_trees, mushroom_glade, fishing_spot, shell_beach, reed_bed, clay_pit, quarry)
    for make in (*makers, ore_outcrop, stumps, shore):
        if not chosen or make.__name__ in chosen:
            make(into)

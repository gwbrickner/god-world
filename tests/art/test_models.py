"""Every model must fit the game: docs/art-bible.md, "Made to fit the game".

models.json lists each model with its kind, the content file it belongs to (or its size, while
the game has none yet), the parts that can be switched off, the states of which only one
shows at a time, and the spots it marks. Variants like house_03 share the entry of the name
without its number.
"""

import itertools
import json
import math
import re
import struct
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parents[2]
MODELS = REPO_ROOT / "art" / "look_test" / "models"
PALETTE = REPO_ROOT / "art" / "look_test" / "palette.json"
PEOPLE = json.loads((REPO_ROOT / "art" / "look_test" / "people.json").read_text(encoding="utf-8"))
MOVES = json.loads((REPO_ROOT / "art" / "look_test" / "moves.json").read_text(encoding="utf-8"))
GESTURES = json.loads((REPO_ROOT / "art" / "look_test" / "gestures.json").read_text(encoding="utf-8"))
ANIMAL_MOVES = json.loads((REPO_ROOT / "art" / "look_test" / "animal_moves.json").read_text(encoding="utf-8"))
KNOWN = json.loads((MODELS / "models.json").read_text(encoding="utf-8"))
FILES = sorted(MODELS.glob("*.glb"))

# The most triangles at each level of detail.
BUDGETS = {
    "building": (25000, 6000, 1500),
    # There is one of each in a village.
    "landmark": (50000, 12000, 2800),
    "place": (12000, 3000, 900),
    "land": (25000, 6000, 1500),
    "person": (6000, 1500, 300),
    "animal": (3000, 800, 200),
    "tree": (5000, 1500, 300),
    "old_tree": (9000, 2500, 500),
    "prop": (3500, 1000, 600),
    "big_prop": (6000, 1500, 400),
    "cover": (600,),
}
# People may have more on in the rain and in winter: a scarf, mittens, sleeves, a sheepskin and a
# hat go over everything else. Lead allowed it because it costs little: 60 people walking took
# 2.7 ms a frame that way on Graeson's PC, and 1.9 in summer clothes.
WEATHER_CLOTHES = (7000, 1750, 335)
# Roofs and flower boxes may stick out this far over the footprint.
OVERHANG = 0.6
# The game draws hundreds of each of these, so each is a single mesh with one material.
MEADOW = ["grass", "grass_02", "grass_03", "ground_tuft", "fern", "fern_02", "roots", "roots_02", "moss", "moss_02"]
FLOWERS = ["daisy", "poppy", "buttercup", "daisies", "poppies", "buttercups", "cornflowers", "yarrow"]
LITTER = ["leaf_drift", "fallen_branch", "toadstools"]
TIDE = ["tide_shells", "tide_weed", "tide_stick", "sea_star"]
BROOK = ["reeds", "reeds_02", "brook_stones", "brook_stones_02"]
ALIVE = ["butterfly", "sparrow", "bee", "fish_jumping"]
# How many columns a UV counts in, whatever the palette has by now: COLUMNS in kit.py.
COLUMNS = 180


def base_name(name: str) -> str:
    return re.sub(r"_\d+$", "", name)


class Model:
    """What a .glb holds: its nodes, and each mesh's size, triangles and paints."""

    def __init__(self, path: Path):
        data = path.read_bytes()
        size = struct.unpack_from("<I", data, 12)[0]
        self.gltf = json.loads(data[20 : 20 + size])
        self.blob = data[20 + size + 8 :]
        self.nodes = self.gltf["nodes"]
        self.root = self.nodes[self.gltf["scenes"][0]["nodes"][0]]
        self.meshes = {node["name"]: node["mesh"] for node in self.nodes if "mesh" in node}
        self.spots = [node["name"] for node in self.nodes if "mesh" not in node and node is not self.root]

    def primitives(self, name: str) -> list[dict]:
        return self.gltf["meshes"][self.meshes[name]]["primitives"]

    def triangles(self, name: str) -> int:
        return sum(self.gltf["accessors"][part["indices"]]["count"] // 3 for part in self.primitives(name))

    def bounds(self, names: list[str]) -> tuple[list[float], list[float]]:
        spans = [
            self.gltf["accessors"][part["attributes"]["POSITION"]] for name in names for part in self.primitives(name)
        ]
        low = [min(span["min"][axis] for span in spans) for axis in range(3)]
        high = [max(span["max"][axis] for span in spans) for axis in range(3)]
        return low, high

    def numbers(self, part: dict, kind: str) -> list[tuple]:
        """One of the things a mesh says about each of its points."""
        accessor = self.gltf["accessors"][part["attributes"][kind]]
        view = self.gltf["bufferViews"][accessor["bufferView"]]
        size = {5121: "B", 5123: "H", 5126: "f"}[accessor["componentType"]]
        count = int(accessor["type"].removeprefix("VEC"))
        step = view.get("byteStride", struct.calcsize(f"<{count}{size}"))
        start = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        return [struct.unpack_from(f"<{count}{size}", self.blob, start + step * i) for i in range(accessor["count"])]

    def corners(self, part: dict) -> tuple[int, ...]:
        """Which points its triangles use, three for each."""
        accessor = self.gltf["accessors"][part["indices"]]
        start = self.gltf["bufferViews"][accessor["bufferView"]].get("byteOffset", 0) + accessor.get("byteOffset", 0)
        size = {5123: "H", 5125: "I"}[accessor["componentType"]]
        return struct.unpack_from(f"<{accessor['count']}{size}", self.blob, start)

    def joints(self, name: str) -> set[int]:
        """The bones that move a part."""
        found = set()
        for part in self.primitives(name):
            shares = self.numbers(part, "WEIGHTS_0")
            for which, much in zip(self.numbers(part, "JOINTS_0"), shares, strict=True):
                found |= {bone for bone, share in zip(which, much, strict=True) if share > 0}
        return found

    def columns(self) -> set[int]:
        """Which columns of the palette texture its faces use."""
        found = set()
        for name in self.meshes:
            for part in self.primitives(name):
                accessor = self.gltf["accessors"][part["attributes"]["TEXCOORD_0"]]
                view = self.gltf["bufferViews"][accessor["bufferView"]]
                start = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
                numbers = struct.unpack_from(f"<{accessor['count'] * 2}f", self.blob, start)
                found |= {u * COLUMNS for u in numbers[::2]}
        return found


@pytest.fixture(params=FILES, ids=lambda path: path.stem)
def model(request) -> tuple[str, dict, Model]:
    name = request.param.stem
    assert base_name(name) in KNOWN, f"{name} isn't in models.json"
    return name, KNOWN[base_name(name)], Model(request.param)


@pytest.mark.parametrize("name", MEADOW + FLOWERS + LITTER + BROOK + ALIVE + TIDE)
def test_what_grows_is_drawn_in_one_go(name):
    made = Model(MODELS / f"{name}.glb")
    assert [len(made.primitives(mesh)) for mesh in made.meshes] == [1]


@pytest.mark.parametrize("name", [*FLOWERS, "grass", "grass_02", "grass_03", "ground_tuft"])
def test_meadow_keeps_its_colours(name):
    """The trees' leaves turn orange in autumn, and lamplight is dark where no lamp is lit."""
    order = json.loads(PALETTE.read_text(encoding="utf-8"))["order"]
    used = {order[int(column) // 6] for column in Model(MODELS / f"{name}.glb").columns()}
    assert not used & {"leaves", "second_leaf", "lamplight"}


@pytest.mark.parametrize("name, bank", [("reed_bed", "path"), ("clay_pit", "skin_4")])
def test_still_water_lies_in_its_own_earth(name, bank):
    """The pond's shader takes the colour of the bank from the paint of the water's faces."""
    order = json.loads(PALETTE.read_text(encoding="utf-8"))["order"]
    made = Model(MODELS / f"{name}.glb")
    pond = [material["name"] for material in made.gltf["materials"]].index("pond")
    for level in range(3):
        for part in made.primitives(f"water_lod{level}"):
            assert part["material"] == pond
            assert {order[int(u * COLUMNS) // 6] for u, _ in made.numbers(part, "TEXCOORD_0")} == {bank}


@pytest.mark.parametrize("name", ["reed_bed", "reeds", "reeds_02"])
def test_reeds_follow_the_seasons(name):
    """They have a paint of their own. "green" stays the same all year, and stood bright in the snow."""
    order = json.loads(PALETTE.read_text(encoding="utf-8"))["order"]
    used = {order[int(column) // 6] for column in Model(MODELS / f"{name}.glb").columns()}
    assert "reed" in used
    assert "green" not in used


AT_THE_WALL = ["toys", "net", "drying_fish", "books", "farm_tools", "bread_basket"]


@pytest.mark.parametrize("name", AT_THE_WALL)
def test_things_at_the_wall_fit_there(name):
    """The app puts their middle 0.45 m from the wall, and people walk about a metre from it."""
    made = Model(MODELS / f"{name}.glb")
    low, high = made.bounds(["body_lod0"])
    assert low[2] > -0.45
    assert high[2] < 0.55
    assert max(-low[0], high[0]) < 0.85


def test_a_family_knows_its_cloth():
    """It's woven in the colour that each family has of its own."""
    made = Model(MODELS / "family_cloth.glb")
    for level in range(3):
        places = [spot for part in made.primitives(f"body_lod{level}") for spot in made.numbers(part, "TEXCOORD_0")]
        assert sum(abs(v - 0.5) > 0.01 for _, v in places) > len(places) / 4


def test_the_mill_stone_turns_round_its_middle():
    """The app turns the part `stone` round the model's own middle, so it mustn't wobble."""
    low, high = Model(MODELS / "hand_mill.glb").bounds(["stone_lod0"])
    assert low[0] == pytest.approx(-high[0], abs=0.01)
    assert low[2] == pytest.approx(-high[2], abs=0.01)


HOLDS_GOODS = [name for name, known in KNOWN.items() if "goods_1" in known.get("parts", [])]


@pytest.mark.parametrize("name", HOLDS_GOODS)
def test_what_holds_things_fills_step_by_step(name):
    """Decision 0067: `goods_1` to `goods_n`, four to eight of them, seen also from afar. Without
    any of them there's still something standing there."""
    made = Model(MODELS / f"{name}.glb")
    parts = {re.sub(r"_lod\d$", "", mesh) for mesh in made.meshes}
    goods = {part for part in parts if part.startswith("goods")}
    assert 4 <= len(goods) <= 8
    assert goods == {f"goods_{i + 1}" for i in range(len(goods))}
    assert goods <= set(KNOWN[name]["parts"])
    assert parts - goods
    for part in goods:
        assert all(made.triangles(f"{part}_lod{level}") > 0 for level in range(3)), f"{part} is gone from afar"


def test_what_is_sewn_on_the_cloth_faces_the_street():
    """The game doesn't draw a face from behind, and nobody sees that in Blender."""
    order = json.loads(PALETTE.read_text(encoding="utf-8"))["order"]
    made = Model(MODELS / "family_cloth.glb")
    seen = set()
    for part in made.primitives("body_lod0"):
        points, paints = made.numbers(part, "POSITION"), made.numbers(part, "TEXCOORD_0")
        corners = made.corners(part)
        for a, b, c in zip(corners[::3], corners[1::3], corners[2::3], strict=True):
            paint = order[int(paints[a][0] * COLUMNS) // 6]
            if paint not in ("wall_lit", "roof"):
                continue
            (ax, ay, _), (bx, by, _), (cx, cy, _) = points[a], points[b], points[c]
            assert (bx - ax) * (cy - ay) - (by - ay) * (cx - ax) > 0
            seen.add(paint)
    assert seen == {"wall_lit", "roof"}


@pytest.mark.parametrize("name", ["tree", "old_oak", "bush", "nut_trees", "berry_bushes"])
def test_a_crown_has_painted_leaves(name):
    """Every leaf of a crown is on the surface whose shader paints small leaves and blossoms on it."""
    order = json.loads(PALETTE.read_text(encoding="utf-8"))["order"]
    made = Model(MODELS / f"{name}.glb")
    leaf = [material["name"] for material in made.gltf["materials"]].index("leaf")
    on = {"leaf": set(), "paint": set()}
    for mesh in made.meshes:
        for part in made.primitives(mesh):
            used = {order[int(u * COLUMNS) // 6] for u, _ in made.numbers(part, "TEXCOORD_0")}
            on["leaf" if part["material"] == leaf else "paint"] |= used
    assert "leaves" in on["leaf"]
    assert "second_leaf" not in on["paint"]


def test_the_carts_wheels_turn_round_their_axle():
    """A wheel that isn't centred on the spot would wobble, and one with another radius would slide."""
    made = Model(MODELS / "cart.glb")
    axle = next(node for node in made.nodes if node["name"].endswith("axle"))["translation"]
    for level in range(3):
        far = []
        for piece in made.primitives(f"wheels_lod{level}"):
            far += [math.hypot(x - axle[0], y - axle[1]) for x, y, _ in made.numbers(piece, "POSITION")]
        assert max(far) == pytest.approx(0.335, abs=0.02)
        low, high = made.bounds([f"wheels_lod{level}"])
        assert (low[0] + high[0]) / 2 == pytest.approx(axle[0], abs=0.01)
        assert (low[1] + high[1]) / 2 == pytest.approx(axle[1], abs=0.01)


def test_stubble_is_what_is_left_of_the_grain():
    made = Model(MODELS / "field.glb")
    for level in range(3):
        _, ripe = made.bounds([f"ripe_lod{level}"])
        _, left = made.bounds([f"stubble_lod{level}"])
        assert 0.2 < left[1] < ripe[1] * 0.6


@pytest.mark.parametrize("name, part", [("reed_bed", "water"), ("clay_pit", "ground"), ("ore_outcrop", "rock")])
def test_a_place_is_no_tile_on_the_meadow(name, part):
    """From high up one sees the outline of its ground first. A tile's rim goes out to a corner four times around."""
    made = Model(MODELS / f"{name}.glb")
    ways = 24
    far = [0.0] * ways
    for piece in made.primitives(f"{part}_lod2"):
        for x, y, z in made.numbers(piece, "POSITION"):
            if y < 0.0:
                way = int((math.atan2(z, x) / math.tau + 0.5) * ways) % ways
                far[way] = max(far[way], math.hypot(x, z))
    assert all(far), "the rim goes all the way around"
    mean = sum(far) / ways
    across = sum((r - mean) * math.cos(4 * i * math.tau / ways) for i, r in enumerate(far))
    along = sum((r - mean) * math.sin(4 * i * math.tau / ways) for i, r in enumerate(far))
    assert 2 * math.hypot(across, along) / ways / mean < 0.06, "it has four corners"


def test_every_known_model_exists():
    assert {base_name(path.stem) for path in FILES} == set(KNOWN)


def test_root_and_spots(model):
    name, known, made = model
    assert len(made.gltf["scenes"][0]["nodes"]) == 1
    assert made.root["name"] == name
    assert not {"translation", "rotation", "scale", "matrix"} & set(made.root), "the root must be clean"
    for spot in known.get("spots", []):
        assert spot in made.spots
    for node in made.nodes:
        moved = {"translation", "rotation", "scale", "matrix"} & set(node)
        assert "mesh" not in node or not moved, "a moved part would escape the size check"


@pytest.mark.parametrize("name", [path.stem for path in FILES if path.stem.startswith("wild_")])
def test_wild_things_are_taken_piece_by_piece(name):
    """Every piece is there from afar too, and without them there's still a plant or its ground."""
    made = Model(MODELS / f"{name}.glb")
    parts = KNOWN[base_name(name)]["parts"]
    assert parts[0] == "body" and 4 <= len(parts) - 1 <= 8
    for part in parts:
        for level in range(3):
            assert made.triangles(f"{part}_lod{level}") > 0, f"{part}, level {level}"
    low, high = made.bounds([f"{part}_lod0" for part in parts])
    assert max(abs(edge) for edge in (low[0], low[2], high[0], high[2])) < (1.7 if "tree" in name else 0.85)


def test_only_the_shoal_swims():
    """Its material has the shader that moves it, all of it, or some fish would stand still."""
    for path in FILES:
        made = Model(path)
        names = {material["name"] for material in made.gltf["materials"]}
        assert names == {"shoal"} if path.stem == "wild_fish" else "shoal" not in names, path.stem


def test_a_fish_has_its_tail_upright():
    """Like a fish's, and not like a whale's: at the very end it's much higher than wide."""
    made = Model(MODELS / "fish_jumping.glb")
    points = [at for name in made.meshes for part in made.primitives(name) for at in made.numbers(part, "POSITION")]
    ends = [at for at in points if at[2] < -0.155]
    across, up = (max(at[axis] for at in ends) - min(at[axis] for at in ends) for axis in (0, 1))
    assert up > 0.08 and across < 0.02


def test_nothing_is_there_twice(model):
    """Blender calls a second mesh of the same name `body_lod0.001`. It came from another model."""
    assert not [name for name in model[2].meshes if re.search(r"[._]\d{3}$", name)]


def test_parts(model):
    _, known, made = model
    parts = {re.sub(r"_lod\d$", "", name) for name in made.meshes}
    assert set(known.get("parts", []) + known.get("states", [])) <= parts


def test_a_place_with_nothing_left(model):
    """The game then hides `full`, `half` and `low`, so the rest has to look right by itself."""
    name, known, made = model
    # A stock lies in front of a storehouse, and with nothing left only that is there.
    if "low" in known.get("states", []) and not name.startswith("stock_"):
        always = set(known["parts"]) - {"water"}
        assert always, "nothing would be there"
        assert all(f"{part}_lod{level}" in made.meshes for part in always for level in range(3))


def test_every_house_can_grow_old():
    """`house_age_03` lies over `house_03`, so each house needs its own."""
    houses = {path.stem for path in FILES if base_name(path.stem) == "house"}
    ages = {path.stem.replace("house_age", "house") for path in FILES if base_name(path.stem) == "house_age"}
    assert houses == ages
    tiled = {path.stem for path in FILES if base_name(path.stem) == "house_tiled"}
    ages = {path.stem.replace("_age", "") for path in FILES if base_name(path.stem) == "house_tiled_age"}
    assert tiled == ages
    rebuilt = {path.stem.replace("_rebuild", "") for path in FILES if base_name(path.stem) == "house_rebuild"}
    assert houses == rebuilt


@pytest.mark.parametrize("name", [*(f"house_0{i}" for i in range(2, 9)), "house", "workshop", "bakery"])
def test_the_chimney_pot_stays_round(name):
    """It stands against the sky. Thinned out, it was a flat red triangle on one of the houses."""
    made = Model(MODELS / f"{name}.glb")
    smoke = next(node["translation"] for node in made.nodes if node["name"] == "smoke")
    for level in (0, 1):
        near = set()
        for part in made.meshes:
            if part.endswith(f"_lod{level}"):
                for primitive in made.primitives(part):
                    for x, y, z in made.numbers(primitive, "POSITION"):
                        if abs(x - smoke[0]) < 0.3 and abs(z - smoke[2]) < 0.3 and -0.25 < y - smoke[1] < 0.1:
                            near.add((round(x, 3), round(y, 3), round(z, 3)))
        assert len(near) >= 16, f"level {level}"


@pytest.mark.parametrize("kind", ["wood", "stone", "food"])
def test_a_stock_grows(kind):
    made = Model(MODELS / f"stock_{kind}.glb")
    counts = [made.triangles(f"{state}_lod0") for state in ("low", "half", "full")]
    assert counts[0] * 1.3 < counts[1] < counts[2]
    tops = [made.bounds([f"{state}_lod0"])[1][1] for state in ("low", "half", "full")]
    # The posts at the ends of the wood are as high when there's little.
    assert tops[0] < tops[1] + 0.01 and tops[1] < tops[2] + 0.01


def test_a_store_has_room_for_all_stocks():
    """Wood is on the left, stone on the right and food in front, clear of each other."""
    full = {kind: Model(MODELS / f"stock_{kind}.glb").bounds(["full_lod0"]) for kind in ("wood", "stone", "food")}
    assert full["wood"][1][0] < -2.0 < 2.0 < full["stone"][0][0]
    assert full["food"][0][2] > max(full["wood"][1][2], full["stone"][1][2]) - 0.45


def test_the_wreck_has_a_bed_for_everybody():
    """Eight people wash ashore, and until they have homes they sleep under the sail."""
    made = Model(MODELS / "wreck.glb")
    beds = {node["name"]: node["translation"] for node in made.nodes if node["name"].startswith("sleep")}
    assert len(beds) == 8
    across = sorted(at[0] for at in beds.values())
    assert min(b - a for a, b in zip(across, across[1:], strict=False)) > 0.5


def test_the_wreck_gets_less_as_they_take_it_apart():
    made = Model(MODELS / "wreck.glb")
    for level in range(3):
        counts = [made.triangles(f"{state}_lod{level}") for state in ("low", "half", "full")]
        assert counts[0] * 1.3 < counts[1] and counts[1] * 1.3 < counts[2], f"level {level}"


def test_a_fire_can_burn_glow_and_be_cold():
    """fire.gd shows one of these three, and puts the flames in the middle."""
    for name in ("open_fire", "campfire"):
        assert KNOWN[name]["states"] == ["burning", "glowing", "cold"]


def test_the_sea_can_be_hidden():
    for name in ("fishing_spot", "shell_beach"):
        assert "water" in KNOWN[name]["parts"]


def test_the_beach_has_no_sand_of_its_own():
    """The land is the sand. A sheet of it on top had an edge that threw a shadow (#646)."""
    beach = Model(MODELS / "shell_beach.glb")
    for part in beach.primitives("sand_lod0"):
        spots = beach.numbers(part, "POSITION")
        corners = beach.corners(part)
        for at in range(0, len(corners), 3):
            one, two, three = (spots[i] for i in corners[at : at + 3])
            assert max(math.dist(one, two), math.dist(two, three), math.dist(three, one)) < 1.0
    for node in beach.nodes:
        if node["name"].startswith("work"):
            assert 0 <= 1.25 + node["translation"][2] < 0.2, "dry, and the line still reaches the water"


def test_cut_reeds_leave_clumps_and_open_water():
    """Their stubble stood in rings, evenly spread, like something planted."""
    bed = Model(MODELS / "reed_bed.glb")
    spots = [at for part in bed.primitives("bank_lod0") for at in bed.numbers(part, "POSITION")]
    stalks = {(round(x, 1), round(z, 1)) for x, y, z in spots if 0.06 < y < 0.30 and math.hypot(x, z) < 2.3}
    steps = [0.1 * i for i in range(-15, 16)]
    open_water = max(min(math.dist((x, z), stalk) for stalk in stalks) for x in steps for z in steps)
    assert open_water > 0.35


def test_whoever_fishes_looks_at_the_sea():
    """The front of a spot is its +z, and the sea is on the -z side of the jetty."""
    nodes = {node["name"]: node for node in Model(MODELS / "fishing_spot.glb").nodes}
    for name in ("work", "seat"):
        x, _, z, w = nodes[name].get("rotation", (0, 0, 0, 1))
        assert x * x + z * z < 0.01, "it stands upright"
        assert w * w < 0.01, f"{name} looks at the land"


def test_scaffolding_fits_in_a_row():
    """A bay is 2 metres long, with nothing nearer to the wall than its origin."""
    made = Model(MODELS / "scaffold.glb")
    for floor in ("lower", "upper"):
        for part, side in ((floor, -1), (f"{floor} end", 1)):
            low, high = made.bounds([f"{part}_lod0"])
            posts = low[0] if side < 0 else high[0]
            assert abs(posts - side * 1.0) < 0.25, part
            assert low[2] >= 0.0, f"{part} is in the wall"
        assert made.bounds([f"{floor} end_lod0"])[0][0] > 0.9


def test_levels_and_budget(model):
    _, known, made = model
    if known["kind"] == "person":
        return  # test_everyone_is_within_budget: nobody wears all the parts at once.
    budget = BUDGETS[known["kind"]]
    states = known.get("states", [])
    for level, most in enumerate(budget):
        parts = [name for name in made.meshes if name.endswith(f"_lod{level}")]
        assert parts, f"no level {level}"
        counts = {name.removesuffix(f"_lod{level}"): made.triangles(name) for name in parts}
        # Only one state shows, so the fullest one counts.
        fullest = max((counts.pop(state) for state in states if state in counts), default=0)
        assert sum(counts.values()) + fullest <= most, f"level {level}"
    assert all(re.search(r"_lod[0-2]$", name) for name in made.meshes)


def of_era(cut: str, hat: str, wears: list[str], clothes: dict | None, small: bool, cape: bool) -> tuple:
    """What People.of_era makes of a cut, a hat and what's worn on top."""
    if not clothes:
        return cut, hat, wears
    cut = clothes["cuts"].get(cut, cut)
    if hat and cut in clothes["hats"]:
        hat = "beret" if small else clothes["hats"][cut]
    more = ["half_cape" if cape and part == "puffs" else part for part in clothes["wears"].get(cut, [])]
    return cut, hat, [part for part in wears if part not in clothes["without"]] + more


# Today's clothes, and each era's: for everyone, and for those who are well off, with stripes or a cape.
ERAS = [(None, False)] + [
    (clothes, cape)
    for era in PEOPLE["eras"].values()
    for clothes, cape in ((era["plain"], False), (era["fine"], False), (era["fine"], True))
]


def looks(parts: set[str], weather: bool = False) -> list[set[str]]:
    """Everything somebody of this size can wear together, on a warm dry day or in the weather."""
    found = []
    hair = {part for part in parts if part.startswith("hair_")} - {"hair_top", "hair_fringe"}
    small = "hair_ring" not in parts
    for trade in [*PEOPLE["trades"].values(), {"hat": "", "wears": ["shawl"], "tool": "stick", "load": ""}]:
        for plain_cut, (era, cape) in itertools.product(("tunic", "dress", "robe"), ERAS):
            cut, own_hat, wears = of_era(plain_cut, trade["hat"], trade["wears"], era, small, cape)
            for style in hair:
                for held in (trade["tool"], trade["load"]):
                    top = own_hat or "hair_top"
                    under = "hair_fringe" if own_hat in PEOPLE["covers_hair"] else style
                    beard = "beard" if plain_cut != "dress" else ""
                    if not weather:
                        found.append({"body", cut, under, top, beard, held, *wears} & parts)
                        continue
                    for clothes in PEOPLE["weather"].values():
                        hats = clothes["hats"]
                        hat = hats.get(own_hat, hats.get("*", own_hat))
                        under = "hair_fringe" if hat in PEOPLE["covers_hair"] else style
                        worn = {*wears, *clothes["wears"]} - {*clothes["without"]}
                        found.append({"body", cut, under, hat or "hair_top", beard, held, *worn} & parts)
                        # The one that was handed down, with all of its patches.
                        worn = worn - {"fur", "cape", "shawl", "straps", "puffs", "ruff", "half_cape"} | {"cloak"}
                        worn |= {f"patch_{i}" for i in range(1, 5)}
                        found.append({"body", cut, under, hat or "hair_top", beard, held, *worn} & parts)
    return found


def test_weather_clothes_fit_everyone():
    """Everybody owns them, and a straw hat stays at home in the cold half of the year."""
    weather = PEOPLE["weather"]
    assert set(weather) == {"autumn", "winter", "rain", "storm"}
    for body in ("adult", "elder", "child", "small_child"):
        parts = {re.sub(r"_lod\d$", "", name) for name in Model(MODELS / f"{body}.glb").meshes}
        for clothes in weather.values():
            assert {*clothes["hats"].values(), *clothes["wears"]} <= parts, body
    for season in ("autumn", "winter"):
        assert weather[season]["hats"]["straw_hat"] != "straw_hat"
    assert "straw_hat" not in [hat for clothes in weather.values() for hat in clothes["hats"].values()]


def test_every_eras_clothes_fit_everyone():
    """Whoever wears a cut has it, with what goes on top and a hat."""
    for body in ("adult", "elder", "child", "small_child"):
        parts = {re.sub(r"_lod\d$", "", name) for name in Model(MODELS / f"{body}.glb").meshes}
        small = "child" in body
        for era, cape in ERAS[1:]:
            for cut in ("tunic", "dress") if small else ("tunic", "dress", "robe"):
                now, hat, wears = of_era(cut, "cap", [], era, small, cape and not small)
                assert {now, hat, *wears} <= parts, f"{body} in a {now}"


def test_everyone_is_within_budget(model):
    _, known, made = model
    if known["kind"] != "person":
        return
    for weather, budget in ((False, BUDGETS["person"]), (True, WEATHER_CLOTHES)):
        for level, most in enumerate(budget):
            end = f"_lod{level}"
            counts = {name.removesuffix(end): made.triangles(name) for name in made.meshes if name.endswith(end)}
            fullest = max(looks(set(counts), weather), key=lambda worn: sum(counts[part] for part in worn))
            assert sum(counts[part] for part in fullest) <= most, f"level {level}: {sorted(fullest)}"


def test_every_trade_has_its_parts():
    parts = {re.sub(r"_lod\d$", "", name) for name in Model(MODELS / "adult.glb").meshes}
    paints = set(json.loads(PALETTE.read_text(encoding="utf-8"))["order"])
    for trade in PEOPLE["trades"].values():
        assert {trade["hat"], trade["tool"], trade["load"], *trade["wears"]} - {""} <= parts
    for colours in PEOPLE["colours"].values():
        assert set(colours) <= paints
    bones = {name for name in Model(MODELS / "adult.glb").spots}
    for pose in PEOPLE["poses"].values():
        assert set(pose) - {"down", "left_hand", "right_hand", "left_on_tool"} <= bones


# What a villager can be doing: the words in issue 382, and no others.
DOING = """walk carry chop dig gather fish plant harvest build craft tend talk think eat sit sleep
rest_ill mourn celebrate play""".split()
# The words of issue 444 on top.
DOING += "dance feed lead_animal warm_up hold_baby teach shovel_snow".split()
DOING += "run walk_cane limp walk_tired walk_grumpy".split()
DOING += "comb_beach fetch_water row".split()
# The evening after a funeral (#470).
DOING += ["watch_boats"]
# Only the app says this one: how somebody old goes, who sat down for the sim (#533).
DOING += ["drift_off"]
# Whoever walks round the hand mill (#708).
DOING += ["grind"]
# Whoever goes in front of the hand cart (#709).
DOING += ["pull"]


# What they do when the game says a word that nobody knows here.
QUIET = "stand"


def test_every_doing_has_a_movement():
    assert list(MOVES) == [*DOING, QUIET]


def test_only_grown_ups_hold_a_baby():
    assert [doing for doing, move in MOVES.items() if move.get("grown")] == ["hold_baby"]
    for size in ("child", "small_child"):
        assert "baby_lod0" not in Model(MODELS / f"{size}.glb").meshes


def test_everyone_has_what_the_work_needs():
    """Nobody works with an empty hand. The smallest ones only play, eat and gather."""
    small = {"play", "eat", "gather"}
    for size in ("adult", "elder", "child", "small_child"):
        parts = {re.sub(r"_lod\d$", "", name) for name in Model(MODELS / f"{size}.glb").meshes}
        for doing, move in MOVES.items():
            if (doing == "play" and size in ("adult", "elder")) or (size == "small_child" and doing not in small):
                continue
            if move.get("grown") and "child" in size:
                continue
            assert move["with"] in parts | {"none", "load"} if "with" in move else True, f"{size} {doing}"


@pytest.mark.parametrize("doing", MOVES)
def test_movement(doing):
    move = MOVES[doing]
    assert set(move) <= {
        "seconds",
        "based",
        "with",
        "away",
        "stands",
        "lies",
        "bareheaded",
        "eyes_shut",
        "misses",
        "grown",
        "leans",
        "moments",
    }
    assert 0.5 <= move["seconds"] <= 8.0
    assert move["based"] in PEOPLE["poses"]
    assert 0.3 <= move.get("away", 0.5) <= 1.3
    assert move.get("lies", "side") in {"side", "back"}
    adult = Model(MODELS / "adult.glb")
    child = Model(MODELS / "child.glb")
    parts = {re.sub(r"_lod\d$", "", name) for made in (adult, child) for name in made.meshes}
    assert move.get("with", "none") in parts | {"none", "tool", "load"}
    whole = {"down", "up", "ahead", "turn", "left_hand", "right_hand", "left_on_tool"}
    assert set(move["moments"]) <= whole | set(adult.spots)
    check_moments(move["moments"])


def check_moments(bones: dict) -> None:
    for moments in bones.values():
        when = [moment[0] for moment in moments]
        assert when == sorted(set(when)) and when[0] >= 0 and when[-1] <= 1
        assert len({len(how) if isinstance(how, list) else 0 for _, how, *_ in moments}) == 1
        assert all(len(moment) == 2 or moment[2] in {"even", "fast", "slow"} for moment in moments)


# The game's words for gestures: issue 382, 532 for smile_up and flinch, and 470 for let_go.
GESTURE_WORDS = (
    "wave nod shake_head laugh shrug point argue hug hold_hands propose kiss look_up cheer duck sulk "
    "shiver cough wipe_brow yawn stumble smile_up flinch let_go"
).split()


def test_every_gesture_is_there():
    assert list(GESTURES) == GESTURE_WORDS


def test_long_tools_lean_while_walking():
    """Upright they'd go through a cape. A basket hangs, and is fine as it is."""
    assert [doing for doing, move in MOVES.items() if move.get("leans")] == ["walk"]
    tools = {trade["tool"] for trade in PEOPLE["trades"].values()} - {"", "basket"}
    assert tools <= set(PEOPLE["leans"])


def test_kiss_and_propose_are_not_for_children():
    """gesture_checks.gd tries that they're refused, by a child and with one."""
    assert {word for word, gesture in GESTURES.items() if gesture.get("grown")} == {"kiss", "propose"}


def test_no_picture_shows_them_with_a_child():
    for path in (REPO_ROOT / "art" / "look_test").glob("sheet_*.json"):
        for _, tiles in json.loads(path.read_text(encoding="utf-8")).values():
            for thing in (thing for tile in tiles for thing in tile[3] if isinstance(thing, dict)):
                if GESTURES.get(thing.get("gesture"), {}).get("grown"):
                    assert all("child" not in who.get("size", "adult") for who in thing["pair"]), path.name


@pytest.mark.parametrize("word", GESTURE_WORDS)
def test_gestures(word):
    gesture = GESTURES[word]
    legs = {"up", "down", "turn", "leg_left", "leg_right"}
    known = {
        "seconds",
        "starts",
        "hands",
        "whole",
        "pair",
        "apart",
        "eyes_shut",
        "grown",
        "smile",
        "to_other",
        "moments",
    }
    assert set(gesture) <= known
    assert 1.0 <= gesture["seconds"] <= 4.0
    assert gesture["hands"] in {0, 1, 2}
    assert gesture.get("pair", "face") in {"face", "side"}
    assert ("pair" in gesture) == ("apart" in gesture)
    moved = set(gesture["moments"])
    assert moved <= legs | {"left_hand", "right_hand"} | set(Model(MODELS / "adult.glb").spots)
    # The legs only move in the ones that say so: the others also work while somebody walks.
    assert gesture.get("whole", False) == bool(moved & legs)
    if gesture["hands"] == 1:
        assert not any("left" in bone for bone in moved), "it's written for the right hand"
    check_moments(gesture["moments"])


STANCES = json.loads((REPO_ROOT / "art" / "look_test" / "stances.json").read_text(encoding="utf-8"))


def test_every_stance_is_there():
    """How people stand by each other: issue 532."""
    assert list(STANCES) == ["friend", "couple", "rival", "grief", "comfort"]


def test_a_couple_is_never_with_a_child():
    """stance_checks.gd tries that it's refused, by a child and with one."""
    assert [word for word, stance in STANCES.items() if stance.get("grown")] == ["couple"]
    assert all("blush" not in str(stance) for word, stance in STANCES.items() if word != "couple")


@pytest.mark.parametrize("word", STANCES)
def test_stances(word):
    stance = STANCES[word]
    held = {"spine", "neck", "to", "blush", "smile"}
    meets = {"apart", "turn", "every", "looks", "gaze", "in_turn", "away", "folded", "hand", "then"}
    assert set(stance) <= held | meets | {"slow", "grown"}
    assert set(stance.get("then", {})) <= held
    assert ("looks" in stance) == ("every" in stance) == ("then" in stance) == ("apart" in stance)
    for way in (stance, stance.get("then", {})):
        # Slow and small: nobody notices a stance that they'd have to act.
        assert all(abs(angle) <= 25 for bone in ("spine", "neck") for angle in way.get(bone, []))
        assert abs(way.get("to", 0)) <= 10


# What every animal can do, and what only one kind does: issue 444.
ANIMALS_DO = "stand walk run eat lie sleep".split()
ONLY = {
    "chicken": {"scratch", "flap"},
    "chick": set(),
    "goose": {"hiss", "stretch"},
    "sheep": {"shake"},
    "dog": {"sit", "wag", "bark"},
    "cat": {"sit", "wash", "stretch"},
    "rat": {"sniff"},
}


@pytest.mark.parametrize("kind", ONLY)
def test_animals_move(kind):
    made = Model(MODELS / f"{kind}.glb")
    shared = ANIMAL_MOVES["two" if "wing_left" in made.spots else "four"]
    own = ANIMAL_MOVES[kind]
    assert {*shared, *own} == {*ANIMALS_DO, *ONLY[kind]}
    for doing in {**shared, **own}:
        move = {**shared.get(doing, {}), **own.get(doing, {})}
        assert set(move) <= {"seconds", "stands", "down", "eyes_shut", "moments"}, doing
        assert 0.15 <= move["seconds"] <= 8.0, doing
        assert set(move["moments"]) <= {"up", "ahead"} | set(made.spots), doing
        check_moments(move["moments"])


def test_only_known_animals_move():
    assert set(ANIMAL_MOVES) == {"two", "four", *ONLY}
    assert {name for name, known in KNOWN.items() if known["kind"] == "animal"} == set(ONLY)


def test_nobody_follows_a_wrong_bone():
    """A skirt goes with the legs and the back, and never with an arm."""
    for size in ("adult", "elder", "child", "small_child"):
        made = Model(MODELS / f"{size}.glb")
        skin = made.gltf["skins"][0]
        names = [made.gltf["nodes"][joint]["name"] for joint in skin["joints"]]
        for part in ("tunic_lod0", "tunic_lod1", "dress_lod0", "dress_lod1"):
            followed = {names[joint] for joint in made.joints(part)}
            assert followed <= {"hips", "spine", "leg_left", "leg_right"}, f"{size} {part}"


def test_a_long_hem_sinks_onto_the_lap():
    """In front, a hem stays behind a bit when the legs go up, or it stands there like an arch."""
    for size in ("adult", "elder", "child", "small_child"):
        made = Model(MODELS / f"{size}.glb")
        skin = made.gltf["skins"][0]
        hips = [made.gltf["nodes"][joint]["name"] for joint in skin["joints"]].index("hips")
        for part, least in {"dress_lod0": 0.2, "robe_lod0": 0.08}.items():
            if part not in made.meshes and "child" in size:
                continue  # only grown-ups wear robes
            low, high = made.bounds([part])
            shares = []
            for piece in made.primitives(part):
                places, bones, much = (made.numbers(piece, key) for key in ("POSITION", "JOINTS_0", "WEIGHTS_0"))
                for at, which, share in zip(places, bones, much, strict=True):
                    if at[1] < low[1] + 0.03 * high[1] and at[2] > 0.9 * high[2]:
                        shares.append(sum(s for bone, s in zip(which, share, strict=True) if bone == hips))
            assert shares and min(shares) > least, f"{size} {part}"


def test_stands_on_the_ground(model):
    """What `hangs` has its origin where it's tied. What stands on slopes says how `deep` it goes."""
    _, known, made = model
    low, high = made.bounds([name for name in made.meshes if name.endswith("_lod0")])
    if known.get("hangs"):
        assert -0.05 <= high[1] <= 0.12
        assert low[1] < 0
        return
    if known.get("swims"):  # under its origin, which is on the water
        assert -0.4 <= low[1] < high[1] < -0.1
        return
    assert -known.get("deep", 0.4) <= low[1] <= 0.12
    assert high[1] > 0


def test_paints(model):
    _, _, made = model
    assert {material["name"] for material in made.gltf["materials"]} <= {"paint", "leaf", "pond", "shoal"}
    for column in made.columns():
        assert abs(column % 1.0 - 0.5) < 0.05, "a face lies between two paints"


def test_buildings_fit_the_game(model):
    _, known, made = model
    if "content" in known:
        content = json.loads((REPO_ROOT / "content" / f"{known['content']}.json").read_text(encoding="utf-8"))
    elif "size" in known:
        content = {"footprint": dict(zip("wd", known["size"], strict=True))}
    else:
        return
    if "wild" in content:  # only a name on the map now: what grows there stands by itself (#727)
        return
    # A place in content/ has a radius instead of a footprint.
    wide = content.get("radius", 0) * 2
    footprint = content.get("footprint", {"w": wide, "d": wide})
    parts = {re.sub(r"_lod\d$", "", name) for name in made.meshes}
    assert set(content.get("stages", [])) <= parts
    half = [footprint["w"] / 2, footprint["d"] / 2]
    for part in parts:
        extra = 0.05 if part == "foundation" else OVERHANG + 0.05
        low, high = made.bounds([f"{part}_lod0"])
        for axis, most in zip((0, 2), half, strict=True):
            assert max(-low[axis], high[axis]) <= most + extra, f"{part} is too wide"

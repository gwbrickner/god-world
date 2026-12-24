"""Copies what the game needs from the look test into sim/, and writes what the app has to
know about each model.

    uv run python art/to_game.py            # after a model, a shader or the palette has changed
    uv run python art/to_game.py --check    # only says what differs

Then `godot --headless --path sim --import` makes the .import file of a new model, which goes
into git with it. Two Godot projects can't read each other's files, so these are copies, and
tests/art fails when one isn't the same as here.
"""

import json
import re
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
LOOK_TEST = REPO_ROOT / "art" / "look_test"
CONTENT = REPO_ROOT / "content"
SIM = REPO_ROOT / "sim"

LOOK = [
    "palette.json",
    "palette.gd",
    "paints.gd",
    "model_set.gd",
    "people.json",
    "people.gd",
    "moves.json",
    "moves.gd",
    "gestures.json",
    "gestures.gd",
    "gesture_layer.gd",
    "stances.json",
    "stances.gd",
    "stance_layer.gd",
    "lead.gd",
    "mood.gd",
    "lightning.gd",
    "bolt.gd",
    "site_marks.gd",
    "torn_roof.gd",
    "woods.gd",
    "felling.gd",
    "forest_floor.gd",
    "shaders/wood_face.gdshader",
    "shaders/bolt.gdshader",
    "shaders/strike_cloud.gdshader",
    "shaders/strike_smoke.gdshader",
    "shaders/spark.gdshader",
    "weather_fall.gd",
    "shaders/ground.gdshader",
    "shaders/sky.gdshader",
    "shaders/falling.gdshader",
    "poser.gd",
    "scaffolding.gd",
    "feet.gd",
    "shaders/noise.gdshaderinc",
    "shaders/clouds.gdshaderinc",
    "shaders/paint.gdshaderinc",
    "shaders/painted.gdshaderinc",
    "shaders/foliage.gdshaderinc",
    "shaders/world.gdshaderinc",
    "shaders/wind.gdshaderinc",
    "shaders/land.gdshaderinc",
    "shaders/painted.gdshader",
    "shaders/leaf.gdshader",
    "shaders/smoke.gdshader",
    "shaders/flame.gdshader",
    "shaders/motes.gdshader",
    "shaders/butterfly.gdshader",
    "shaders/bird.gdshader",
    "shaders/bee.gdshader",
    "shaders/fish.gdshader",
    "shaders/shoal.gdshader",
    "shaders/splash.gdshader",
    "shaders/leap.gdshaderinc",
    "shaders/firefly.gdshader",
    "shaders/footprint.gdshader",
    "shaders/water.gdshader",
    "shaders/ring.gdshader",
    "shaders/stream.gdshader",
    "shaders/pond.gdshader",
    "shaders/flood.gdshader",
    "shaders/traces.gdshaderinc",
    "small_life.gd",
    "flock.gd",
    "footprints.gd",
    "water.gd",
    "streams.gd",
    "stream_water.gd",
    "flood_water.gd",
    "low_tide.gd",
    "fire.gd",
    "blessing.gd",
    "landing.gd",
    "growing.gd",
    "ray.gd",
    "healing.gd",
    "glimmer.gd",
    "deposit_works.gd",
    "dream.gd",
    "shaders/ray.gdshader",
    "shaders/healing.gdshader",
    "shaders/glimmer.gdshader",
    "big_days.gd",
    "big_days.json",
    "lantern_boats.gd",
    "wedding_flags.gd",
    "photo_frame.gd",
    "worn_well.gd",
    "animals.gd",
    "animals.json",
    "animal_moves.gd",
    "animal_moves.json",
    "paws.gd",
    "remembered.gd",
    "farewell.gd",
    "shaders/fading.gdshader",
    "shaders/remembered.gdshader",
    "shaders/afloat.gdshader",
    "frames.gd",
    "portrait.gd",
    "ui/frames.json",
]
# The icons and the frames of the app's windows.
LOOK += sorted(path.relative_to(LOOK_TEST).as_posix() for path in (LOOK_TEST / "ui").glob("*/*.svg"))
# Models that stand in the world without a content file of their own.
OTHERS = ["building_site", "grave", "scaffold", "open_fire", "lead", "adult", "elder", "child", "small_child"]
# How a shipwrecked village begins (decision 0063). The fire is its middle until there's a well.
OTHERS += ["wreck", "campfire", "waterhole"]
# What comes out on a big day. big_days.json says what stands where.
OTHERS += ["flower_arch", "garland", "string", "paper_lantern", "lantern_boat", "pennant", "banner", "banner_cloth"]
OTHERS += ["door_garland", "fresh_grave", "well_marks"]
# Trees of every age, and what's left of them when they're felled (woods.gd and felling.gd).
OTHERS += ["tree", "old_oak", "tall_tree", "young_tree", "seedling", "stump", "birch_stump", "felled"]
# What they build on the big deposits (deposit_works.gd).
OTHERS += ["quarry_crane", "clay_works", "mine"]
# What his anger leaves behind (torn_roof.gd).
OTHERS += ["torn_roof", "broken_tool"]
# What grows or lies about by itself, one of each.
OTHERS += ["wild_berries", "wild_mushrooms", "wild_nut_tree", "wild_herbs", "wild_stones", "wild_clay", "wild_ore"]
OTHERS += ["wild_reeds", "wild_shells", "wild_fish"]
# These places are only names on the map since things grow by themselves (#727). An older sim still sends
# them as they were, and then the app has to know how much a full one has.
ONCE_HAD = {"berry_bushes": 60, "forest_1": 600, "mushroom_glade": 60, "nut_trees": 60, "reed_bed": 120}
# Around a building that nobody has worked on yet (site_marks.gd).
OTHERS += ["site_marks"]
# What stands around a house.
OTHERS += ["chopping_block", "barrel", "bench"]
OTHERS += ["washing", "vegetables", "fence", "crate", "crate_02"]
OTHERS += ["toys", "family_cloth", "net", "drying_fish", "books", "herbs"]
OTHERS += ["clothesline", "farm_tools", "bread_basket", "cart"]
# They walk about, in their pens and with their people.
OTHERS += ["sheep", "chicken", "chick", "dog", "goose", "cat"]
# What grows by itself. It's drawn many at a time, so the app needs to know nothing about it.
COVER = ["grass", "tall_grass", "clover", "daisy", "poppy", "buttercup", "fallen_leaf", "rock", "rock_02"]
# The lush ground.
COVER += ["grass_02", "grass_03", "ground_tuft", "fern", "fern_02", "roots", "roots_02", "moss", "moss_02"]
COVER += ["daisies", "poppies", "buttercups", "cornflowers", "yarrow"]
COVER += ["leaf_drift", "fallen_branch", "toadstools"]
# The floor of a wood (forest_floor.gd).
COVER += ["windflowers", "mossy_log", "mossy_stone", "twigs"]
COVER += ["dune_grass", "pebbles"]
# What the sea leaves at low tide (low_tide.gd).
COVER += ["tide_shells", "tide_weed", "tide_stick", "sea_star"]
# Along a stream (stream_water.gd).
COVER += ["reeds", "reeds_02", "brook_stones", "brook_stones_02"]
# Small animals, drawn the same way (small_life.gd and flock.gd).
COVER += ["butterfly", "sparrow", "bee", "fish_jumping"]
# What hangs over the roof of somebody who dreams (dream.gd).
COVER += ["dream_cloud", "dream_star"]
OTHERS += ["long_table", "long_bench", "stage", "candles", "bouquet", "wreath"]
# These places are only names on the map since things grow by themselves (#727). An older sim still sends
# them as they were, and then the app has to know how much a full one has.
ONCE_HAD = {"berry_bushes": 60, "forest_1": 600, "mushroom_glade": 60, "nut_trees": 60, "reed_bed": 120}
# Models have the name of their content file, except for these.
OTHER_NAMES = {"lamp_oil": "oil", "pen": "animal_pen"}
# The look test's classes, and their files.
CLASSES = {
    "Palette": "palette",
    "Paints": "paints",
    "ModelSet": "model_set",
    "BigDays": "big_days",
    "Animals": "animals",
    "AnimalMoves": "animal_moves",
    "Paws": "paws",
    "People": "people",
    "Moves": "moves",
    "Gestures": "gestures",
    "GestureLayer": "gesture_layer",
    "Stances": "stances",
    "StanceLayer": "stance_layer",
    "Poser": "poser",
    "Feet": "feet",
    "Frames": "frames",
    "Lead": "lead",
    "Mood": "mood",
    "Lightning": "lightning",
    "Scaffolding": "scaffolding",
    "SmallLife": "small_life",
    "Flock": "flock",
    "Footprints": "footprints",
    "Water": "water",
    "Streams": "streams",
    "StreamWater": "stream_water",
    "FloodWater": "flood_water",
    "LowTide": "low_tide",
    "Blessing": "blessing",
    "Ray": "ray",
    "Woods": "woods",
}
# What the god sends down.
OTHERS += ["gift_crate", "gift_sack", "gift_bundle"]
# What lies over a house as the years go by, and what a store has piled up around it.
OTHERS += ["house_age", "house_rebuild", "stock_wood", "stock_stone", "stock_food", "woodpile"]
# What a place where people cut wood is drawn with: single trees, and what's left of them.
WOODS = {"trees": ["tree", "old_oak"], "stumps": ["stump"], "bushes": ["bush"]}
# In front of these lies the sea: in the model's own metres, how far along z it begins.
SHORES = {"fishing_spot": 0.85, "shell_beach": -1.25, "wreck": -2.3}
# What has no era is there from the first one on.
FIRST_ERA = "medieval"
# What is built in a later era: how a thing from before looks then, or something new.
STAGES = ["foundation", "walls", "roof"]
LATER = {
    "renaissance": {
        "house": "house_tiled",
        "house_age": "house_tiled_age",
        "grand_house": "grand_house",
        "print_shop": "print_shop",
        "school": "school",
        "market_hall": "market_hall",
    },
}


def for_sim(text: str) -> str:
    """A script of the look test, as it is in the sim: other paths, and no global classes,
    because a server that was never imported doesn't know those."""
    text = re.sub(r"^class_name \w+\n", "", text)
    text = text.replace('"res://', '"res://client/look/')
    # The app has its models by era, and everything from the look test is from the first one.
    text = text.replace('"res://client/look/models/', f'"res://models/{FIRST_ERA}/')
    code = re.sub(r"#.*", "", text)
    used = [name for name in CLASSES if re.search(rf"\b{name}\.|(: |-> |as ){name}\b", code)]
    lines = [f'const {name} := preload("res://client/look/{CLASSES[name]}.gd")\n' for name in used]
    if lines:
        text = text.replace("\nconst ", "\n" + "".join(lines) + "\nconst ", 1)
    return text


def variants(name: str) -> list[str]:
    """`house`, `house_02`, `house_03`: every model of one thing."""
    found = [path.stem for path in (LOOK_TEST / "models").glob(f"{name}*.glb")]
    return sorted(stem for stem in found if re.fullmatch(rf"{name}(_\d\d)?", stem))


def parts(name: str) -> set[str]:
    """The parts a model's meshes are named after: `walls` for `walls_lod0`."""
    data = (LOOK_TEST / "models" / f"{name}.glb").read_bytes()
    size = int.from_bytes(data[12:16], "little")
    return {re.sub(r"_lod\d$", "", node["name"]) for node in json.loads(data[20 : 20 + size])["nodes"]}


def index() -> dict[str, dict[str, dict]]:
    """Era -> content id -> what the app has to know about its models."""
    about = json.loads((LOOK_TEST / "models" / "models.json").read_text(encoding="utf-8"))
    things = {name: {} for name in OTHERS}
    for kind in ("items", "places", "buildings"):
        for path in sorted((CONTENT / kind).glob("*.json")):
            things[path.stem] = json.loads(path.read_text(encoding="utf-8"))
    eras: dict[str, dict[str, dict]] = {}
    for name, content in sorted(things.items()):
        files = variants(OTHER_NAMES.get(name, name))
        resource = dict(content.get("resource", {}))
        if name in ONCE_HAD:
            resource.setdefault("amount", ONCE_HAD[name])
        if not files and resource.get("item") == "wood":
            woods = {kind: [file for tree in names for file in variants(tree)] for kind, names in WOODS.items()}
            eras.setdefault(FIRST_ERA, {})[name] = {**woods, "amount": resource["amount"]}
        if not files:
            continue
        made = about.get(files[0]) or about[re.sub(r"_\d+$", "", files[0])]
        entry: dict = {"files": files}
        # A model in one piece, like the monument, goes up as a whole.
        if "stages" in content and set(content["stages"]) <= parts(files[0]):
            entry["stages"] = content["stages"]
        if "states" in made:
            entry["states"] = made["states"]
        if "amount" in resource:
            entry["amount"] = resource["amount"]
        if name in SHORES:
            entry["shore"] = SHORES[name]
        eras.setdefault(content.get("era", FIRST_ERA), {})[name] = entry
    for era, looks in LATER.items():
        for name, model in looks.items():
            if name in OTHERS:
                shape = {"states": about[model]["states"]}
            else:
                shape = {"stages": things.get(name, {}).get("stages", STAGES)}
            eras.setdefault(era, {})[name] = {"files": variants(model), **shape}
    return eras


def files_of(entry: dict) -> list[str]:
    """Every model that a thing in the game is drawn with."""
    return entry.get("files") or [file for kind in WOODS for file in entry[kind]]


def wanted() -> dict[Path, bytes]:
    """Every file the game should have from here, and what's in it."""
    files = {}
    for name in LOOK:
        text = (LOOK_TEST / name).read_text(encoding="utf-8")
        files[SIM / "client" / "look" / name] = (for_sim(text) if name.endswith(".gd") else text).encode()
    models = index()
    files[SIM / "models" / "models.json"] = (json.dumps(models, indent=2) + "\n").encode()
    for era, things in models.items():
        for entry in things.values():
            for name in files_of(entry):
                files[SIM / "models" / era / f"{name}.glb"] = (LOOK_TEST / "models" / f"{name}.glb").read_bytes()
    for name in COVER:
        files[SIM / "models" / FIRST_ERA / f"{name}.glb"] = (LOOK_TEST / "models" / f"{name}.glb").read_bytes()
    return files


def problems() -> list[str]:
    files = wanted()
    found = [
        f"{path.relative_to(REPO_ROOT).as_posix()} isn't the same as in art/look_test"
        for path, data in files.items()
        if not path.exists() or path.read_bytes().replace(b"\r\n", b"\n") != data.replace(b"\r\n", b"\n")
    ]
    extra = set((SIM / "models").glob("*/*.glb")) - set(files)
    return found + [f"{path.relative_to(REPO_ROOT).as_posix()} is no model of anything" for path in sorted(extra)]


def main() -> int:
    if "--check" not in sys.argv[1:]:
        for path, data in wanted().items():
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
    found = problems()
    print("\n".join(found) or "to_game: the game has the art of the look test")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())

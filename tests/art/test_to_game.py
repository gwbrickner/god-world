"""The game's copies of the art, and its models against content/: art/to_game.py."""

import importlib.util
import json
import re
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
MODELS = REPO_ROOT / "sim" / "models"
CONTENT = REPO_ROOT / "content"

spec = importlib.util.spec_from_file_location("to_game", REPO_ROOT / "art" / "to_game.py")
to_game = importlib.util.module_from_spec(spec)
spec.loader.exec_module(to_game)

KNOWN = json.loads((MODELS / "models.json").read_text(encoding="utf-8"))
FILES = sorted(MODELS.glob("*/*.glb"))


def content(kind: str) -> dict[str, dict]:
    return {path.stem: json.loads(path.read_text(encoding="utf-8")) for path in (CONTENT / kind).glob("*.json")}


def nodes(era: str, name: str) -> list[str]:
    data = (MODELS / era / f"{name}.glb").read_bytes()
    size = int.from_bytes(data[12:16], "little")
    return [node["name"] for node in json.loads(data[20 : 20 + size])["nodes"]]


def test_the_game_has_the_art_of_the_look_test():
    assert not to_game.problems(), "run: uv run python art/to_game.py"


def test_a_change_in_a_copy_is_noticed(tmp_path, monkeypatch):
    monkeypatch.setattr(to_game, "SIM", tmp_path)
    monkeypatch.setattr(to_game, "REPO_ROOT", tmp_path)
    assert len(to_game.problems()) == len(to_game.wanted())
    for path, data in to_game.wanted().items():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
    assert not to_game.problems()
    (tmp_path / "models/medieval/house.glb").write_bytes(b"another house")
    (tmp_path / "models/medieval/castle.glb").write_bytes(b"nobody asked for it")
    assert [line.split()[0] for line in to_game.problems()] == [
        "models/medieval/house.glb",
        "models/medieval/castle.glb",
    ]


def test_every_model_is_named_after_something_in_the_game():
    names = {*content("buildings"), *content("places"), *content("items")}
    names |= {*to_game.OTHERS, *to_game.OTHER_NAMES.values()}
    names |= {*to_game.COVER}
    names |= {model for looks in to_game.LATER.values() for model in looks.values()}
    names |= {name for kind in to_game.WOODS.values() for name in kind}
    assert FILES
    for path in FILES:
        assert path.parent.name in content("eras")
        assert path.stem in names or re.sub(r"_\d\d$", "", path.stem) in names, path.stem
        # Without it, Godot would give it other settings on every PC.
        assert path.with_name(path.name + ".import").exists(), f"import the project, then commit {path.name}.import"


def test_the_models_that_content_names_exist():
    for name, building in content("buildings").items():
        if "model" in building:
            assert (REPO_ROOT / building["model"].replace("res://", "sim/")).exists(), name


def test_what_the_app_shows_is_in_every_file():
    for era, things in KNOWN.items():
        for name, about in things.items():
            for file in to_game.files_of(about):
                found = nodes(era, file)
                for part in about.get("stages", []) + about.get("states", []):
                    # Small things like seedlings have no level for far away.
                    assert f"{part}_lod0" in found, f"{name}: {part}"


def test_the_app_knows_the_words_the_sim_sends():
    """The client's own lists, next to where they come from."""
    snapshot = json.loads((REPO_ROOT / "schemas/messages/client/snapshot.schema.json").read_text(encoding="utf-8"))
    states = snapshot["properties"]["fields"]["items"]["properties"]["state"]["enum"]
    # An empty field shows none of them: only its earth and fence.
    assert set(states) - {"empty"} <= set(KNOWN["medieval"]["field"]["states"])
    library = (REPO_ROOT / "sim/client/model_library.gd").read_text(encoding="utf-8")
    eras = sorted(content("eras").values(), key=lambda era: era["order"])
    assert "ERAS: Array[String] = [" + ", ".join(f'"{era["id"]}"' for era in eras) + "]" in library

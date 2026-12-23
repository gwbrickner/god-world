"""The icons and the frames of the app's windows: art/look_test/ui."""

import importlib.util
import json
import re
import xml.etree.ElementTree as ET
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parents[2]
CONTENT = REPO_ROOT / "content"
UI = REPO_ROOT / "art" / "look_test" / "ui"
IN_GAME = REPO_ROOT / "sim" / "client" / "look" / "ui"

spec = importlib.util.spec_from_file_location("draw", UI / "draw.py")
draw = importlib.util.module_from_spec(spec)
spec.loader.exec_module(draw)

PICTURES = {name: text for name, text in draw.pictures().items() if name.endswith(".svg")}


def test_the_files_are_what_the_script_draws():
    for name, text in draw.pictures().items():
        assert (UI / name).read_text(encoding="utf-8") == text, "run: uv run python art/look_test/ui/draw.py"
    on_disk = {path.relative_to(UI).as_posix() for path in UI.glob("*/*.svg")}
    assert on_disk == set(PICTURES)


def test_icons_are_named_after_something_in_the_game():
    """New content may wait for its icon: Frames.icon shows a plain sack until then."""
    world = json.loads((CONTENT / "config" / "world.json").read_text(encoding="utf-8"))
    weather = (REPO_ROOT / "sim" / "weather.gd").read_text(encoding="utf-8")
    names = {kind: {path.stem for path in (CONTENT / kind).glob("*.json")} for kind in ("items", "jobs")}
    assert set(draw.ICONS["items"]) <= names["items"]
    # The village has a bakery already, and its baker is coming.
    assert set(draw.ICONS["jobs"]) - {"baker"} <= names["jobs"]
    # These are next: weather, omens and dreams (#328, #329).
    soon = {"bring_rain", "clear_sky", "calm_storm", "omen", "dream"}
    assert set(draw.ICONS["powers"]) - soon <= {path.stem for path in (CONTENT / "powers").glob("*.json")}
    assert set(draw.ICONS["seasons"]) == set(world["season_names"])
    # A weather with a sun in its picture has one with a moon.
    kinds = {name.removesuffix("_night") for name in draw.ICONS["weather"]}
    assert kinds <= set(re.findall(r'^const [A-Z]+ := "(\w+)"', weather, re.M))
    assert {"clear_night", "cloudy_night"} <= set(draw.ICONS["weather"])
    assert "other" in draw.PARTS


@pytest.mark.parametrize("name", sorted(PICTURES))
def test_a_picture_is_whole_and_in_the_palettes_colours(name):
    ET.fromstring(PICTURES[name])
    assert set(re.findall(r"#[0-9A-Fa-f]{6}", PICTURES[name])) <= set(draw.C.values())
    assert "http" not in PICTURES[name].replace("http://www.w3.org/2000/svg", "")


@pytest.mark.parametrize("name", sorted(draw.FRAMES))
def test_a_frame_can_stretch(name):
    _, (wide, high), (left, top, right, bottom), _ = draw.FRAMES[name]
    assert left + right < wide
    assert top + bottom < high


@pytest.mark.parametrize("folder", [UI, IN_GAME], ids=["look test", "game"])
def test_icons_are_sharp_on_a_big_screen(folder):
    for name in PICTURES:
        settings = (folder / f"{name}.import").read_text(encoding="utf-8")
        assert ("svg/scale=2.0" in settings) == (not name.startswith("frames/")), name

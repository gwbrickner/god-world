"""The look test's palette.json must hold exactly the art bible's colours."""

import json
import re
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
BIBLE = REPO_ROOT / "docs" / "art-bible.md"
PALETTE = REPO_ROOT / "art" / "look_test" / "palette.json"

SAME_ALL_YEAR = {
    "Walls, lit side": "wall_lit",
    "Walls, shaded side": "wall_shaded",
    "Timber": "timber",
    "Doors, dark wood": "dark_wood",
    "Roofs, golden straw": "roof",
    "Roof edges": "roof_edge",
    "Clay: pots, jugs, rust": "clay",
    "Beaks, carrots, ore": "orange",
    "Stone": "stone",
    "Paths, sand": "path",
    "Clothes, warm": "clothes_warm",
    "Clothes, cool": "clothes_cool",
    "Lamplight, lit windows": "lamplight",
    "Snow": "snow",
    "Window glass, from the Renaissance on": "glass",
}
BY_SEASON = {
    "Sky": "sky",
    "Far hills": "far_hills",
    "Near hills": "near_hills",
    "Grass": "grass",
    "Reeds": "reed",
    "Leaves": "leaves",
    "Second leaf": "second_leaf",
}


def table(heading: str) -> list[list[str]]:
    """The cells of the table under a heading of the bible, header row first."""
    text = BIBLE.read_text(encoding="utf-8")
    section = text.split(f"### {heading}\n", 1)[1].split("\n#", 1)[0]
    rows = [line.strip("| ").split("|") for line in section.splitlines() if line.startswith("|")]
    return [[cell.strip() for cell in row] for row in rows if "---" not in row[0]]


def colour(cell: str) -> str | None:
    found = re.search(r"#[0-9A-Fa-f]{6}", cell)
    return found.group().upper() if found else None


def test_colours_that_stay_the_same_all_year():
    bible = {SAME_ALL_YEAR[use]: colour(cell) for use, cell in table("Same all year")[1:]}
    assert json.loads(PALETTE.read_text(encoding="utf-8"))["constant"] == bible


def test_colours_of_every_season():
    header, *rows = table("Changes with the season")
    # The first header cell is empty, so stripping the row leaves only the seasons.
    seasons = [name.lower() for name in header if name]
    assert seasons == ["spring", "summer", "autumn", "winter"]
    bible: dict[str, dict[str, str]] = {season: {} for season in seasons}
    for use, *cells in rows:
        for season, cell in zip(seasons, cells, strict=True):
            # Winter has bare branches instead of a second leaf colour.
            if value := colour(cell):
                bible[season][BY_SEASON[use]] = value
    assert json.loads(PALETTE.read_text(encoding="utf-8"))["seasons"] == bible


def test_colours_of_the_weather():
    text = BIBLE.read_text(encoding="utf-8").split("### Weather and time of day\n", 1)[1].split("\n## ", 1)[0]
    rows = [line.strip("| ").split("|") for line in text.splitlines() if line.startswith("|")]
    found = {row[0].strip(): colour(row[1]) for row in rows}
    weather = json.loads(PALETTE.read_text(encoding="utf-8"))["weather"]
    assert weather == {"rain": found["Rain"], "dusk": found["Dusk and dawn"]}

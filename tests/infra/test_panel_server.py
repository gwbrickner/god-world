"""infra/panel-server.py serves the panel's files, and nothing else."""

import contextlib
import io
import json
import re
import subprocess
import sys
import zipfile
from pathlib import Path
from urllib.error import HTTPError
from urllib.request import Request, urlopen

import pytest

ROOT = Path(__file__).resolve().parents[2]


@contextlib.contextmanager
def serving(*more):
    command = [sys.executable, ROOT / "infra/panel-server.py", "--port", "0", "--bind", "127.0.0.1", *more]
    with subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True) as server:
        yield re.search(r"http://\S+", server.stdout.readline())[0]
        server.terminate()


@pytest.fixture(scope="module")
def url():
    with serving() as address:
        yield address


@pytest.fixture
def live(tmp_path):
    (tmp_path / "versions/abc1234def").mkdir(parents=True)
    (tmp_path / "current").symlink_to(tmp_path / "versions/abc1234def")
    with serving("--live", tmp_path) as address:
        yield address, tmp_path


def tell(url, body, **headers):
    sent = {"Origin": url.rstrip("/"), "Content-Type": "application/json"} | headers
    with urlopen(Request(url + "updates", data=body.encode(), headers=sent)) as answer:
        return json.load(answer)


def test_every_file_the_page_needs_is_served_with_its_type(url):
    with urlopen(url) as page:
        html = page.read().decode()
        assert page.headers["Content-Type"] == "text/html"
        assert page.headers["Cache-Control"] == "no-cache"
        assert "default-src 'self'" in page.headers["Content-Security-Policy"]
    types = {".css": "text/css", ".mjs": "text/javascript", ".svg": "image/svg+xml"}
    needed = set(re.findall(r'(?:href|src)="([^"]+)"', html)) | {"icons.svg"}
    needed |= {path.name for path in (ROOT / "panel").glob("*.mjs")}
    assert {"style.css", "main.mjs", "favicon.svg"} <= needed
    for name in needed:
        with urlopen(url + name) as file:
            assert file.headers["Content-Type"] == types[Path(name).suffix], name


@pytest.mark.parametrize("path", ["nothing.html", "../CLAUDE.md", "%2e%2e/CLAUDE.md"])
def test_anything_else_is_not_found(url, path):
    with pytest.raises(HTTPError) as error:
        urlopen(url + path)
    assert error.value.code == 404


def test_the_panel_uses_nothing_from_other_sites():
    for path in (ROOT / "panel").iterdir():
        if path.suffix in {".html", ".css", ".mjs", ".svg"}:
            links = set(re.findall(r"(?:https?:)?//[\w.-]+\.\w+", path.read_text()))
            # Build it links to GitHub's new-issue page. Nothing is loaded from there.
            allowed = {"http://www.w3.org"} | ({"https://github.com"} if path.name == "requests.mjs" else set())
            assert links <= allowed, path.name


def test_the_switch_stops_updates_as_live_py_does(live):
    url, folder = live
    with urlopen(url + "updates") as answer:
        assert json.load(answer) == {"frozen": False, "why": "", "version": "abc1234"}
    assert tell(url, '{"frozen": true}')["frozen"]
    assert (folder / "frozen").read_text() == "stopped from the panel\n"
    assert not tell(url, '{"frozen": false}')["frozen"]
    assert not (folder / "frozen").exists()


def test_a_reason_that_is_there_stays(live):
    url, folder = live
    (folder / "frozen").write_text("a wedding\n")
    assert tell(url, '{"frozen": true}')["why"] == "a wedding"


@pytest.mark.parametrize(
    "body, headers, code",
    [
        ('{"frozen": true}', {"Origin": "http://elsewhere.example"}, 403),
        ('{"frozen": true}', {"Content-Type": "text/plain"}, 403),
        ('{"frozen": 1}', {}, 400),
        ('{"frozen": true, "why": "x"}', {}, 400),
        ("nope", {}, 400),
        (" " * 200, {}, 400),
    ],
)
def test_nothing_else_moves_the_switch(live, body, headers, code):
    url, folder = live
    with pytest.raises(HTTPError) as error:
        tell(url, body, **headers)
    assert error.value.code == code
    assert not (folder / "frozen").exists()


def test_other_worlds_have_no_switch(url):
    for ask in (lambda: urlopen(url + "updates"), lambda: tell(url, '{"frozen": true}')):
        with pytest.raises(HTTPError) as error:
            ask()
        assert error.value.code == 404


def test_the_real_worlds_panel_gets_the_folder_of_live_py():
    unit = (ROOT / "infra/systemd/godworld-live-panel.service").read_text()
    assert "--live %h/godworld-live\n" in unit


def back_up(live, kind, name, words):
    for part in ("saves", "memory"):
        (live / "backups" / kind / name / part).mkdir(parents=True)
        (live / "backups" / kind / name / part / "world.sqlite").write_text(words)


def test_his_pc_gets_the_newest_daily_backup(live):
    url, folder = live
    back_up(folder, "daily", "20270101T050700Z", "old")
    back_up(folder, "daily", "20270102T050700Z", "new")
    back_up(folder, "hourly", "20270102T090700Z", "an hour")
    (folder / "backups/daily/20270102T050700Z/saves/way_out").symlink_to("/etc/hostname")
    (folder / "backups/daily/20270102T050700Z/notes.txt").write_text("not the world's")
    with urlopen(url + "backup") as answer:
        assert json.load(answer) == {"name": "20270102T050700Z"}
    with urlopen(url + "backup/20270102T050700Z.zip") as answer:
        assert answer.headers["Content-Type"] == "application/zip"
        pack = zipfile.ZipFile(io.BytesIO(answer.read()))
    assert sorted(pack.namelist()) == ["memory/world.sqlite", "saves/world.sqlite"]
    assert pack.read("saves/world.sqlite") == b"new"


@pytest.mark.parametrize("path", ["20270101T050700Z.zip", "../frozen", "..%2ffrozen", "20270102T050700Z", ""])
def test_no_other_file_of_the_real_world_is_given_out(live, path):
    url, folder = live
    back_up(folder, "daily", "20270101T050700Z", "old")
    back_up(folder, "daily", "20270102T050700Z", "new")
    (folder / "frozen").write_text("a wedding\n")
    with pytest.raises(HTTPError) as error:
        urlopen(url + "backup/" + path)
    assert error.value.code == 404


def test_there_is_no_backup_before_the_first_one_or_on_staging(live, url):
    for address in (live[0], url):
        with pytest.raises(HTTPError) as error:
            urlopen(address + "backup")
        assert error.value.code == 404

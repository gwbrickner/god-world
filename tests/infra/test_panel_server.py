"""infra/panel-server.py serves the panel's files, and nothing else."""

import re
import subprocess
import sys
from pathlib import Path
from urllib.error import HTTPError
from urllib.request import urlopen

import pytest

ROOT = Path(__file__).resolve().parents[2]


@pytest.fixture(scope="module")
def url():
    command = [sys.executable, ROOT / "infra/panel-server.py", "--port", "0", "--bind", "127.0.0.1"]
    with subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True) as server:
        yield re.search(r"http://\S+", server.stdout.readline())[0]
        server.terminate()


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

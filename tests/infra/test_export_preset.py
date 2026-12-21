"""sim/export_presets.cfg: the Windows client preset that infra/export-windows.sh builds."""

import configparser
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def preset() -> configparser.ConfigParser:
    config = configparser.ConfigParser(interpolation=None)
    config.read(ROOT / "sim/export_presets.cfg")
    return config


def test_windows_x86_64_preset():
    config = preset()
    assert config["preset.0"]["name"] == '"Windows Desktop"'
    assert config["preset.0.options"]["binary_format/architecture"] == '"x86_64"'
    assert '"Windows Desktop"' in (ROOT / "infra/export-windows.sh").read_text()


def test_no_credentials_in_the_preset():
    text = (ROOT / "sim/export_presets.cfg").read_text().lower()
    for word in ("password", "identity", "encryption_key", "token", "secret"):
        assert word not in text


def test_the_test_framework_is_not_shipped():
    assert "addons/gut/*" in preset()["preset.0"]["exclude_filter"]


def test_build_output_is_ignored_by_git():
    path = "sim/build/windows/god-world.exe"
    assert subprocess.run(["git", "check-ignore", "-q", path], cwd=ROOT).returncode == 0

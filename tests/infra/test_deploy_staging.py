"""infra/deploy-staging.sh against throwaway git repos and a fake systemctl."""

import os
import shutil
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
GIT_ENV = {
    "GIT_CONFIG_GLOBAL": "/dev/null",
    "GIT_AUTHOR_NAME": "t",
    "GIT_AUTHOR_EMAIL": "t@example.com",
    "GIT_COMMITTER_NAME": "t",
    "GIT_COMMITTER_EMAIL": "t@example.com",
}


class Staging:
    """An origin repo, a dev clone to deploy from, and a home folder to deploy to."""

    def __init__(self, tmp: Path):
        self.home = tmp / "home"
        self.origin = tmp / "origin"
        self.dev = tmp / "dev"
        self.calls = tmp / "systemctl.log"
        self.repo = self.home / "godworld-staging/repo"
        fake_bin = tmp / "bin"
        for folder in (self.home, fake_bin, self.origin / "infra/systemd"):
            folder.mkdir(parents=True)
        systemctl = fake_bin / "systemctl"
        systemctl.write_text(
            f'#!/bin/sh\necho "$@" >> {self.calls}\ncase "$*" in\n'
            '*is-active*"$FAKE_DOWN"*) exit "${FAKE_ACTIVE:-0}" ;;\n'
            '*restart*panel*) exit "${FAKE_PANEL:-0}" ;;\nesac\n'
        )
        systemctl.chmod(0o755)
        self.env = {
            "PATH": f"{fake_bin}:/usr/bin:/bin",
            "HOME": str(self.home),
            "GODWORLD_DEPLOY_WAIT": "0",
            "GODWORLD_STAGING_BRANCH": "main",
            **GIT_ENV,
        }

        for script in ("deploy-staging.sh", "backup-staging.sh"):
            shutil.copy(ROOT / "infra" / script, self.origin / "infra")
        for unit in ("godworld-staging.service", "godworld-brain.service", "godworld-panel.service"):
            shutil.copy(ROOT / "infra/systemd" / unit, self.origin / "infra/systemd")
        self.git(self.origin, "init", "-q", "-b", "main")
        self.commit("first")
        self.git(tmp, "clone", "-q", str(self.origin), str(self.dev))

    def git(self, cwd: Path, *args: str) -> str:
        result = subprocess.run(["git", *args], cwd=cwd, env=self.env, capture_output=True, text=True, check=True)
        return result.stdout.strip()

    def commit(self, name: str) -> None:
        (self.origin / name).write_text(name)
        self.git(self.origin, "add", "-A")
        self.git(self.origin, "commit", "-qm", name)

    def deploy(self, *args: str, **env: str) -> subprocess.CompletedProcess:
        script = self.dev / "infra/deploy-staging.sh"
        return subprocess.run([script, *args], env={**self.env, **env}, capture_output=True, text=True)

    def systemctl_calls(self) -> str:
        return self.calls.read_text() if self.calls.exists() else ""


@pytest.fixture
def staging(tmp_path: Path) -> Staging:
    return Staging(tmp_path)


def test_first_deploy_installs_and_starts(staging):
    r = staging.deploy()
    assert r.returncode == 0, r.stderr
    assert (staging.home / "godworld-staging/saves").is_dir()
    assert (staging.home / ".config/systemd/user/godworld-staging.service").is_file()
    calls = staging.systemctl_calls()
    assert "--user restart godworld-staging.service" in calls
    assert (staging.home / ".config/systemd/user/godworld-brain.service").is_file()
    assert calls.index("restart godworld-brain.service") < calls.index("restart godworld-staging.service")
    assert (staging.home / ".config/systemd/user/godworld-panel.service").is_file()
    assert "--user enable --quiet godworld-panel.service" in calls and "--user restart godworld-panel.service" in calls


def test_second_deploy_updates_to_the_latest_main(staging):
    staging.deploy()
    staging.commit("second")
    r = staging.deploy()
    assert r.returncode == 0, r.stderr
    assert (staging.repo / "second").exists()
    assert "second" in r.stdout


def test_dirty_checkout_is_refused(staging):
    staging.deploy()
    staging.commit("second")
    staging.calls.unlink()
    (staging.repo / "first").write_text("edited")
    r = staging.deploy()
    assert r.returncode == 1 and "local changes" in r.stderr
    assert (staging.repo / "first").read_text() == "edited"
    assert not (staging.repo / "second").exists()
    assert staging.systemctl_calls() == ""


def test_other_branch_is_refused(staging):
    staging.deploy()
    staging.git(staging.repo, "switch", "-qc", "experiment")
    r = staging.deploy()
    assert r.returncode == 1 and "isn't on main" in r.stderr


def test_local_commits_are_not_thrown_away(staging):
    staging.deploy()
    staging.git(staging.repo, "commit", "-q", "--allow-empty", "-m", "local")
    staging.commit("second")
    staging.calls.unlink()
    assert staging.deploy().returncode != 0
    assert staging.git(staging.repo, "log", "-1", "--format=%s") == "local"
    assert staging.systemctl_calls() == ""


def test_dry_run_changes_nothing(staging):
    r = staging.deploy("--dry-run")
    assert r.returncode == 0, r.stderr
    assert "would run: git clone" in r.stdout
    assert list(staging.home.iterdir()) == []
    assert staging.systemctl_calls() == ""


def test_a_world_that_does_not_stay_up_fails_the_deploy(staging):
    r = staging.deploy(FAKE_ACTIVE="3")
    assert r.returncode == 1 and "isn't running" in r.stderr


def test_a_panel_that_does_not_stay_up_fails_the_deploy(staging):
    r = staging.deploy(FAKE_ACTIVE="3", FAKE_DOWN="godworld-panel")
    assert r.returncode == 1 and "godworld-panel.service isn't running" in r.stderr


def test_unknown_option_is_rejected(staging):
    assert staging.deploy("--force").returncode == 2


def test_unit_stops_only_the_launcher_so_the_world_is_saved():
    unit = (ROOT / "infra/systemd/godworld-staging.service").read_text().splitlines()
    assert "KillMode=mixed" in unit
    command = next(line for line in unit if line.startswith("ExecStart="))
    assert "infra/run-server.sh --save-dir" in command
    assert os.access(ROOT / "infra/run-server.sh", os.X_OK)


def test_the_panel_unit_says_where_it_listens():
    unit = (ROOT / "infra/systemd/godworld-panel.service").read_text().splitlines()
    command = next(line for line in unit if line.startswith("ExecStart="))
    assert command == "ExecStart=%h/godworld-staging/repo/infra/panel-server.py --port 8771 --bind 0.0.0.0"
    assert os.access(ROOT / "infra/panel-server.py", os.X_OK)


def test_it_runs_what_graeson_plays_and_not_main(staging):
    del staging.env["GODWORLD_STAGING_BRANCH"]
    staging.git(staging.origin, "branch", "stable")
    assert staging.deploy().returncode == 0
    staging.commit("not for him yet")
    assert staging.deploy().returncode == 0
    head = staging.git(staging.repo, "rev-parse", "HEAD")
    assert head == staging.git(staging.origin, "rev-parse", "stable")
    assert head != staging.git(staging.origin, "rev-parse", "main")
    staging.git(staging.origin, "branch", "-f", "stable", "main")
    assert staging.deploy().returncode == 0
    assert staging.git(staging.repo, "rev-parse", "HEAD") == staging.git(staging.origin, "rev-parse", "main")

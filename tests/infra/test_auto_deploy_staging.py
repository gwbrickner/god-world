"""infra/auto-deploy-staging.sh against throwaway git repos, a fake systemctl and a fake notify.sh."""

import shutil
import subprocess
from pathlib import Path

import pytest
from test_deploy_staging import ROOT, Staging


class AutoDeploy(Staging):
    """A staging world that's already deployed, with nothing new on main."""

    def __init__(self, tmp: Path):
        super().__init__(tmp)
        self.pushes = tmp / "pushes.log"
        shutil.copy(ROOT / "infra/auto-deploy-staging.sh", self.origin / "infra")
        notify = self.origin / "infra/notify.sh"
        notify.write_text(f'#!/bin/sh\n[ -z "$FAKE_NOTIFY_FAILS" ] || exit 1\necho "$@" >> {self.pushes}\n')
        notify.chmod(0o755)
        self.commit("auto-deploy")
        assert self.deploy().returncode == 0
        self.calls.unlink()

    def commit(self, name: str, folder: str = "sim") -> None:
        """A change to the world unless told otherwise: those are what restart it."""
        (self.origin / folder).mkdir(exist_ok=True)
        super().commit(f"{folder}/{name}")

    def check(self, *args: str, **env: str) -> subprocess.CompletedProcess:
        script = self.repo / "infra/auto-deploy-staging.sh"
        return subprocess.run([script, *args], env={**self.env, **env}, capture_output=True, text=True)

    def main(self) -> str:
        return self.git(self.origin, "rev-parse", "main")

    def sent(self) -> list[str]:
        return self.pushes.read_text().splitlines() if self.pushes.exists() else []


@pytest.fixture
def staging(tmp_path: Path) -> AutoDeploy:
    return AutoDeploy(tmp_path)


def test_nothing_happens_while_main_stays_put(staging):
    r = staging.check()
    assert r.returncode == 0, r.stderr
    assert len((r.stdout + r.stderr).splitlines()) == 1
    assert staging.systemctl_calls() == ""


def test_a_new_main_is_deployed_once(staging):
    staging.commit("second")
    r = staging.check()
    assert r.returncode == 0, r.stderr
    assert staging.git(staging.repo, "rev-parse", "HEAD") == staging.main()
    assert staging.systemctl_calls().count("restart godworld-staging") == 1
    staging.check()
    assert staging.systemctl_calls().count("restart godworld-staging") == 1
    assert staging.sent() == []


def test_a_change_outside_the_world_moves_the_checkout_without_a_restart(staging):
    staging.commit("notes.md", folder="docs")
    r = staging.check()
    assert r.returncode == 0, r.stderr
    assert "no restart" in r.stdout
    assert staging.git(staging.repo, "rev-parse", "HEAD") == staging.main()
    assert staging.systemctl_calls() == ""
    staging.commit("more")  # then a world change still deploys
    assert staging.check().returncode == 0
    assert staging.systemctl_calls().count("restart godworld-staging") == 1


@pytest.mark.parametrize("name, folder", [("style.css", "panel"), ("panel-server.py", "infra")])
def test_a_panel_change_restarts_only_the_panel(staging, name, folder):
    staging.commit(name, folder=folder)
    assert "restart only the panel" in staging.check("--dry-run").stdout
    assert staging.systemctl_calls() == ""
    r = staging.check()
    assert r.returncode == 0, r.stderr
    assert staging.git(staging.repo, "rev-parse", "HEAD") == staging.main()
    assert staging.systemctl_calls().splitlines() == ["--user restart godworld-panel.service"]


def test_a_panel_that_does_not_restart_is_pushed_once(staging):
    staging.commit("style.css", folder="panel")
    assert staging.check(FAKE_PANEL="1").returncode == 1
    assert staging.check().returncode == 0
    assert len(staging.sent()) == 1


def test_a_checkout_ahead_of_main_is_not_restarted(staging):
    staging.git(staging.repo, "commit", "-q", "--allow-empty", "-m", "local")
    assert staging.check().returncode == 0
    assert staging.systemctl_calls() == ""


def test_a_refused_deploy_is_retried_but_pushed_once(staging):
    staging.commit("second")
    (staging.repo / "sim/first").write_text("edited")
    for _ in range(3):
        assert staging.check().returncode == 1
    sha = staging.main()
    assert staging.sent() == [
        f"blocked staging deploy failed: {sha[:7]} https://github.com/gwbrickner/god-world/commit/{sha}"
    ]
    staging.git(staging.repo, "checkout", "sim/first")
    assert staging.check().returncode == 0
    assert staging.git(staging.repo, "rev-parse", "HEAD") == sha


def test_a_world_that_does_not_start_is_pushed_once(staging):
    staging.commit("second")
    assert staging.check(FAKE_ACTIVE="3").returncode == 1
    assert staging.check(FAKE_ACTIVE="3").returncode == 0
    assert len(staging.sent()) == 1
    assert staging.systemctl_calls().count("restart godworld-staging") == 1


def test_each_failing_commit_gets_its_own_push(staging):
    for name in ("second", "third"):
        staging.commit(name)
        staging.check(FAKE_ACTIVE="3")
    assert len(staging.sent()) == 2


def test_a_push_that_could_not_be_sent_is_tried_again(staging):
    staging.commit("second")
    staging.check(FAKE_ACTIVE="3", FAKE_NOTIFY_FAILS="1")
    assert staging.sent() == []
    staging.check()
    staging.check()
    assert len(staging.sent()) == 1


def test_an_unreachable_origin_is_not_a_failed_deploy(staging):
    staging.origin.rename(staging.origin.with_name("gone"))
    r = staging.check()
    assert r.returncode == 1 and "can't reach origin" in r.stderr
    assert staging.sent() == [] and staging.systemctl_calls() == ""


def test_dry_run_changes_nothing(staging):
    before = staging.git(staging.repo, "rev-parse", "HEAD")
    staging.commit("second")
    r = staging.check("--dry-run")
    assert r.returncode == 0, r.stderr
    assert "would run: systemctl --user restart" in r.stdout
    assert staging.git(staging.repo, "rev-parse", "HEAD") == before
    assert staging.systemctl_calls() == ""


def test_the_timer_runs_the_script_from_the_staging_checkout():
    units = ROOT / "infra/systemd"
    service = (units / "godworld-staging-deploy.service").read_text().splitlines()
    assert "ExecStart=%h/godworld-staging/repo/infra/auto-deploy-staging.sh" in service
    assert "OnCalendar=*:0/10" in (units / "godworld-staging-deploy.timer").read_text().splitlines()


def test_a_schema_change_restarts_the_world(staging):
    # The sim checks brain messages against schemas/ (#123).
    staging.commit("x.schema.json", folder="schemas")
    assert staging.check().returncode == 0
    assert staging.systemctl_calls().count("restart godworld-staging") == 1

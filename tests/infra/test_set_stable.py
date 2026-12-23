"""infra/set-stable.sh against a throwaway git repo and a fake gh."""

import subprocess

import pytest
from test_deploy_staging import GIT_ENV, ROOT


@pytest.fixture
def world(tmp_path):
    return World(tmp_path)


class World:
    """An origin with three commits on main, and a clone. `red` has the commits whose CI failed."""

    def __init__(self, tmp):
        self.origin, self.clone, self.red = tmp / "origin", tmp / "clone", tmp / "red"
        self.red.write_text("")
        gh = tmp / "bin/gh"
        gh.parent.mkdir()
        gh.write_text(
            '#!/bin/sh\nwhile [ "$1" != --commit ]; do shift; done\n'
            f'if grep -q "$2" {self.red}; then echo false; else echo true; fi\n'
        )
        gh.chmod(0o755)
        self.env = {"PATH": f"{gh.parent}:/usr/bin:/bin", "HOME": str(tmp), **GIT_ENV}
        self.origin.mkdir()
        self.git(self.origin, "init", "-q", "-b", "main")
        self.commits = [self.commit(name) for name in ("one", "two", "three")]
        self.git(tmp, "clone", "-q", str(self.origin), str(self.clone))

    def git(self, cwd, *args):
        done = subprocess.run(["git", *args], cwd=cwd, env=self.env, capture_output=True, text=True, check=True)
        return done.stdout.strip()

    def commit(self, name):
        self.git(self.origin, "commit", "-q", "--allow-empty", "-m", name)
        return self.git(self.origin, "rev-parse", "HEAD")

    def set(self, *args):
        command = [ROOT / "infra/set-stable.sh", *args]
        return subprocess.run(command, cwd=self.clone, env=self.env, capture_output=True, text=True)

    def stable(self):
        return self.git(self.origin, "for-each-ref", "--format=%(objectname)", "refs/heads/stable")


def test_it_moves_forward_to_a_commit_or_to_the_newest(world):
    assert world.set(world.commits[0]).returncode == 0
    assert world.stable() == world.commits[0]
    newest = world.commit("four")
    assert world.set().returncode == 0
    assert world.stable() == newest
    assert "already" in world.set().stdout


def test_it_never_goes_back(world):
    world.set(world.commits[1])
    done = world.set(world.commits[0])
    assert done.returncode == 1
    assert "older" in done.stderr
    assert world.stable() == world.commits[1]


def test_only_what_passed_and_is_on_main(world):
    world.red.write_text(world.commits[2])
    assert "CI hasn't passed" in world.set().stderr
    world.git(world.clone, "commit", "-q", "--allow-empty", "-m", "his own")
    assert "isn't on main" in world.set("HEAD").stderr
    assert "no commit" in world.set("nonsense").stderr
    assert world.stable() == ""

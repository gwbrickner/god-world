"""Your own world to try things in, away from staging (decision 0038).

  make dev                 start a world, a brain and the phone panel, or say where they are
  make dev REAL=1          the same, but the brain thinks with the shared model on :8080
  make status              what's running, where, and the game time
  make stop                stop them; the world saves first

Everything is in ~/.local/share/godworld/dev (or $XDG_DATA_HOME/godworld/dev): the save, the
villagers' memories, the logs, and a file per program with its process id. Each user has their
own, on ports that are free when it starts.
"""

import argparse
import asyncio
import contextlib
import json
import os
import signal
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request
from collections.abc import Iterator
from dataclasses import asdict, dataclass
from pathlib import Path

import websockets

ROOT = Path(__file__).resolve().parents[1]
MODEL_HEALTH = "http://127.0.0.1:8080/health"

# In the order they start. Where each starts looking for a free port.
FIRST_PORTS = {"brain": 9100, "world": 9000, "panel": 9200}
PORTS_TO_TRY = 100

# The first character makes it a name in the kernel, not a file.
LOCK = "\0godworld-dev-start"

START_SECONDS = 60
STOP_SECONDS = 30


class Problem(Exception):
    """Something to tell the user."""


@dataclass(frozen=True)
class Program:
    """One that `make dev` started. The start time tells it from a later one with the same id."""

    pid: int
    started: str
    port: int


def data_dir() -> Path:
    return Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "godworld/dev"


@contextlib.contextmanager
def one_start_at_a_time(seconds: float = 3 * START_SECONDS) -> Iterator[None]:
    """Waits while anyone on this machine is starting theirs. Otherwise two could pick the same free ports.

    The lock is a socket name that only one process can have, and the kernel frees it when that process ends.
    """
    deadline = time.monotonic() + seconds
    with socket.socket(socket.AF_UNIX) as lock:
        while True:
            try:
                lock.bind(LOCK)
                break
            except OSError:
                if time.monotonic() > deadline:
                    raise Problem("someone else's `make dev` has been starting for minutes. Try again later") from None
                time.sleep(0.2)
        yield


def free_port(first: int) -> int:
    for port in range(first, first + PORTS_TO_TRY):
        with socket.socket() as probe:
            probe.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            try:
                probe.bind(("", port))
            except OSError:
                continue
            return port
    raise Problem(f"no free port from {first} to {first + PORTS_TO_TRY - 1}")


def start_time(pid: int) -> str | None:
    """When a process started, in the kernel's own clock ticks. None if it isn't running."""
    try:
        # The name, in brackets, can have spaces in it. After it come the state and the rest.
        fields = Path(f"/proc/{pid}/stat").read_text().rpartition(")")[2].split()
    except OSError:
        return None
    return None if fields[0] == "Z" else fields[19]


def pid_file(folder: Path, name: str) -> Path:
    return folder / f"{name}.json"


def running(folder: Path, name: str) -> Program | None:
    """The program in the pid file, if it's still that one."""
    try:
        program = Program(**json.loads(pid_file(folder, name).read_text()))
    except (OSError, ValueError, TypeError):
        return None
    return program if start_time(program.pid) == program.started else None


def launch(folder: Path, name: str, port: int, command: list[str], cwd: Path = ROOT) -> Program:
    """Starts a program that outlives this one, with its output in a log file."""
    folder.mkdir(parents=True, exist_ok=True)
    with (folder / f"{name}.log").open("w") as log:
        process = subprocess.Popen(
            ["nice", "-n", "19", *command],
            cwd=cwd,
            stdin=subprocess.DEVNULL,
            stdout=log,
            stderr=subprocess.STDOUT,
            start_new_session=True,
        )
    program = Program(process.pid, start_time(process.pid) or "", port)
    pid_file(folder, name).write_text(json.dumps(asdict(program)))
    return program


def wait_until_listening(folder: Path, name: str, program: Program) -> None:
    deadline = time.monotonic() + START_SECONDS
    while time.monotonic() < deadline:
        if running(folder, name) is None:
            break
        with socket.socket() as probe:
            if probe.connect_ex(("127.0.0.1", program.port)) == 0:
                return
        time.sleep(0.2)
    log = folder / f"{name}.log"
    last = "\n".join(log.read_text(errors="replace").splitlines()[-10:])
    raise Problem(f"the {name} didn't start. The end of {log}:\n{last}")


def stop_program(folder: Path, name: str, seconds: float = STOP_SECONDS) -> bool:
    """Asks it to stop and waits. Returns whether there was anything to stop."""
    program = running(folder, name)
    if program is None:
        pid_file(folder, name).unlink(missing_ok=True)
        return False
    os.kill(program.pid, signal.SIGTERM)
    deadline = time.monotonic() + seconds
    while running(folder, name) is not None:
        if time.monotonic() > deadline:
            raise Problem(f"the {name} (process {program.pid}) is still stopping after {seconds:g} s. Try again")
        time.sleep(0.1)
    pid_file(folder, name).unlink(missing_ok=True)
    return True


def commands(folder: Path, ports: dict[str, int], is_real: bool) -> dict[str, tuple[list[str], Path]]:
    """Each program's command line, and the folder it runs in."""
    brain = [sys.executable, "-m", "godworld_brain", "--port", str(ports["brain"])]
    brain += ["--memory-db", str(folder / "memory.sqlite"), "--thought-log", str(folder / "thoughts.jsonl")]
    world = [str(ROOT / "infra/run-server.sh"), "--client-port", str(ports["world"])]
    world += ["--save-dir", str(folder / "saves"), "--brain-url", f"ws://127.0.0.1:{ports['brain']}/v1/sim"]
    panel = [sys.executable, str(ROOT / "infra/panel-server.py"), "--port", str(ports["panel"])]
    return {
        "brain": (brain if is_real else [*brain, "--fake-llm"], ROOT / "brain"),
        "world": (world, ROOT),
        "panel": (panel, ROOT),
    }


def panel_url(panel: Program, world: Program) -> str:
    return f"http://<this VM>:{panel.port}/?port={world.port}"


def start(folder: Path, is_real: bool) -> None:
    already = {name: running(folder, name) for name in FIRST_PORTS}
    if all(already.values()):
        print("It's running already. To change to another brain or a newer build, run `make stop` first.")
    elif any(already.values()):
        raise Problem("only part of it is running. Run `make stop` first")
    else:
        ports = {name: free_port(first) for name, first in FIRST_PORTS.items()}
        try:
            for name, (command, cwd) in commands(folder, ports, is_real).items():
                already[name] = launch(folder, name, ports[name], command, cwd)
                wait_until_listening(folder, name, already[name])
        except Problem:
            stop(folder)
            raise
        print(f"Started your dev world with {'the shared model' if is_real else 'made-up thoughts'}.")
    print(f"Panel: {panel_url(already['panel'], already['world'])}")
    print(f"PC client: <this VM>:{already['world'].port}")
    print(f"Files and logs: {folder}")


def stop(folder: Path) -> None:
    """The world first: it saves, and the brain can still hear what happened last."""
    for name in ("world", "brain", "panel"):
        print(f"{name}: {'stopped' if stop_program(folder, name) else 'not running'}")


async def game_time(port: int) -> str:
    async with websockets.connect(f"ws://127.0.0.1:{port}/v1/client", open_timeout=5, max_size=None) as world:
        body = {"client_version": "make status", "kind": "panel"}
        await world.send(json.dumps({"v": 1, "type": "hello", "id": "status-1", "tick": 0, "body": body}))
        async with asyncio.timeout(5):
            async for text in world:
                body = json.loads(text)["body"]
                if "time_text" in body:
                    return body["time_text"]
    raise OSError("it closed the connection")


def status(folder: Path) -> None:
    programs = {name: running(folder, name) for name in ("world", "brain", "panel")}
    for name, program in programs.items():
        print(f"{name}: " + (f"running on port {program.port}, process {program.pid}" if program else "not running"))
    if programs["world"]:
        try:
            print(f"game time: {asyncio.run(game_time(programs['world'].port))}")
        except (OSError, TimeoutError, ValueError, websockets.WebSocketException) as e:
            print(f"game time: the world doesn't answer ({e or type(e).__name__})")
    if programs["world"] and programs["panel"]:
        print(f"panel: {panel_url(programs['panel'], programs['world'])}")
    try:
        with urllib.request.urlopen(MODEL_HEALTH, timeout=3) as reply:
            print(f"shared model on :8080: {reply.read().decode().strip()}")
    except (urllib.error.URLError, OSError) as e:
        print(f"shared model on :8080: no answer ({e})")


def main() -> None:
    parser = argparse.ArgumentParser(description="Your own world to try things in.")
    parser.add_argument("what", choices=["start", "stop", "status"])
    parser.add_argument("--real", action="store_true", help="think with the shared model on :8080")
    args = parser.parse_args()
    try:
        if args.what == "start":
            with one_start_at_a_time():
                start(data_dir(), args.real)
        elif args.what == "stop":
            stop(data_dir())
        else:
            status(data_dir())
    except Problem as e:
        sys.exit(f"dev: {e}")


if __name__ == "__main__":
    main()

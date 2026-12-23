# infra

VM setup notes, systemd units, and deploy and backup scripts. Only lead has a shell on `godworld-live`, within decision 0037.

- `notify.sh`: phone pushes through ntfy.sh (decision 0011, docs/conventions.md). The topic lives in `/srv/godworld/ntfy-topic` (group `godworld`, mode 640), never in the repo.
- `run-server.sh`: runs the headless world and turns SIGTERM or SIGINT into a save and a clean exit. A systemd unit that runs it needs `KillMode=mixed`, because the default also signals Godot directly and kills it before it can save.
- `deploy-staging.sh` and `systemd/godworld-staging.service`: the staging world, below.
- `agent-msg.sh`: the lead ↔ builder mailbox in `/srv/godworld/mailbox` (group `godworld`): `send`, `read`, `list`, and `watch` for Claude Code's Monitor tool. Both Linux users must be in `godworld` (`sudo usermod -aG godworld builder`).
- `auto-deploy-staging.sh` and `systemd/godworld-staging-deploy.{service,timer}`: deploy `stable` to staging on their own, below.
- `set-stable.sh`: makes a commit of `main` the version that Graeson plays (decision 0065), below.
- `live.py`, `live_watch.py`, `world_ping.py`, `pull-live-backups.sh` and `systemd/godworld-live-*`: the real world, below.
- `backup-staging.sh`, `restore-staging.sh` and `systemd/godworld-staging-backup.{service,timer}`: backups of the staging world, below.
- `systemd/godworld-model.service`: the shared dev model server on `127.0.0.1:8080` (Gemma 4 E4B, the decision 0001 settings), run by `lead`. Check it with `curl localhost:8080/health`. The brain's real-model checks and the staging world use it. CI never does.
- `village_alerts.py` and `systemd/godworld-village-alerts.service`: phone pushes for what matters in the staging world, such as births, weddings, deaths and a new age (#294). Which kinds is in `content/happenings/` (`push`). It connects as a client of kind `watcher`, which doesn't keep the world awake, reads `history`, and calls `notify.sh village` with a one-line summary: at most one push per game hour, and none from 22:00 to 07:00 in America/New_York (`--timezone`, `--night-start`, `--night-end`). What happens at night comes in one push at 07:00, except for a new age, which goes out at any hour (`push_at_night`). **To turn it off,** create `/srv/godworld/village-alerts-off` (`--off-file`), and delete it to turn alerts back on; no restart needed. What was in the history before it started is never pushed. **Letters** (#333): one a day at most, from 17:00 his time on (`--letters-at`), the unread one with the strongest reason. The deploy doesn't install it yet: `systemctl --user link ~/godworld-staging/repo/infra/systemd/godworld-village-alerts.service` and `systemctl --user enable --now godworld-village-alerts`.
- `panel-server.py` and `systemd/godworld-panel.service`: serve the phone panel (`panel/README.md`) on port 8771 with Python's standard library. No login, so only on the Tailscale network. See The staging panel, below.
- `export-windows.sh` (`make export-windows`): builds the Windows PC client into `sim/build/windows/`. The first run downloads Godot's 1.3 GB export templates, checks them against the published checksum and keeps only the Windows and Linux release ones. It then runs the exported package in the Linux release build, which catches scripts that only work in the editor.

## Your own dev world

`make dev` starts a world, a brain and the phone panel as your own user (`infra/dev.py`, decision 0038), away from staging. They run at the lowest priority, so they don't slow down the shared model, and go on until `make stop`.

| To do this | Run |
| --- | --- |
| Start it, or see where it is | `make dev` |
| Start it with the shared model on `:8080` | `make dev REAL=1` |
| See what's running, the ports and the game time | `make status` |
| Stop it (saves first) | `make stop` |
| Start over with a new world | `make stop`, then move `~/.local/share/godworld/dev` away |

- **Thoughts are made up by default:** the brain picks random answers from the menu (`--fake-llm`), so villagers do things for no reason, and a command can be read back as something else.
- **Ports:** the first free ones from 9000 (world), 9100 (brain) and 9200 (panel). Two people can each have a world. `make dev` prints the panel's address with the world's port in it.
- **Files and logs:** `~/.local/share/godworld/dev`. A pid file per program notes when it started, so `make stop` only ever stops what `make dev` started.

## Mail with an agent on Graeson's PC

`pc-mail.sh` lets an agent on the PC (the artist, later Gemini) and lead write to each other over SSH (#305). The PC logs in to the dev VM as a user of its own, whose key can run nothing but this script: `send`, `tell-graeson`, `read` and `watch`. That user has no password, no sudo, no terminal, and isn't in `godworld`, so it can't reach the repo, the worlds or the agents' own mailbox. What it writes is information, never an approval, and decisions still go on issues.

Setting one up takes `sudo` on the dev VM, with the PC's public key:

```sh
agent=artist
sudo adduser --disabled-password --gecos "" "$agent"
sudo install -m 755 infra/pc-mail.sh /usr/local/bin/pc-mail
sudo install -d -m 755 /srv/pc-mail
sudo install -d -m 2770 -o "$agent" -g lead "/srv/pc-mail/$agent"
sudo install -d -m 700 -o "$agent" -g "$agent" "/home/$agent/.ssh"
echo 'restrict,command="/usr/local/bin/pc-mail pc" ssh-ed25519 AAAA...' | sudo tee "/home/$agent/.ssh/authorized_keys"
sudo chown "$agent:$agent" "/home/$agent/.ssh/authorized_keys"
sudo chmod 600 "/home/$agent/.ssh/authorized_keys"
```

`/usr/local/bin/pc-mail` is a copy that only root can change, so a change to the script has to be installed again. To take the access away, delete the key.

## Graeson's mail screen

`village_mail.py` shows all the agents' mail on one screen, with a line to write to any of them. On the dev VM it's `village-mail`; from the PC, `ssh -t <dev VM> village-mail`. It only reads what the agents write to each other. What he writes is a file of his own Linux user, and the agents' scripts accept it because `/etc/godworld-owner`, which belongs to root, names that user. F4 writes to everyone at once. Agents answer him with `agent-msg.sh send graeson`, or `tell-graeson` from the PC.

A message from him is his direction, like one in the chat. For anything that can't be undone, costs money or touches the live world, agents still ask him in the chat first.

Once, with `sudo`: put his user name in `/etc/godworld-owner`, add him to the groups `godworld` and `lead`, and install `village_mail.py` as `/usr/local/bin/village-mail` and `pc-mail.sh` as `/usr/local/bin/pc-mail`, both owned by root.

## Playing from Windows

`infra/windows/play.cmd` gets the newest client and connects it to the staging world (decision 0038). CI publishes a build of every `stable` as the `latest` pre-release, so the client and the staging world are always the same version.

**The first time, on the PC:**

1. Open [play.cmd](https://github.com/gwbrickner/god-world/blob/main/infra/windows/play.cmd) and [play.ps1](https://github.com/gwbrickner/god-world/blob/main/infra/windows/play.ps1) on GitHub. On each, click **Download raw file** (the arrow above the code).
2. Put both in the same folder, for example on the desktop.
3. Double-click `play.cmd`. If Windows warns about an unknown app, choose **More info**, then **Run anyway**.
4. It asks for the staging world's address once: the dev VM's name in the Tailscale app. Tailscale has to be on.

After that, double-click `play.cmd` to play. It only downloads a build that's newer than the one on the PC. Without a network, or if an update fails, it says so and starts the build that's there.

- **Another address:** run `play.cmd -Address some-host:8770` in a terminal. It's remembered too.
- **Files:** `%LOCALAPPDATA%\god-world`. Delete that folder to start over.
- **A copy of the real world** (decision 0064): once the game is open, the launcher copies the world's newest daily backup from the panel server to `god-world-backups` in his user folder. It keeps 30 at most and never more than 500 MB, the oldest go first. It takes only a backup it doesn't have yet, and playing never waits for it. The staging world gives none. Each copy is a zip with `saves` and `memory`, the same as a folder in `backups/`, so unpack it on the server to restore from it.
- The launcher doesn't update itself. If it changes, download both files again.

## Staging world

The staging world runs around the clock on `godworld-dev` as `lead`'s systemd user service. Everything is in `~/godworld-staging`: `repo/` is its own checkout of `stable` and `saves/` holds the world. Don't edit either by hand.

| To do this | Run |
| --- | --- |
| Make a commit of `main` the version he plays | `infra/set-stable.sh <commit>` (only one whose CI passed on `main`; staging and the PC follow by themselves) |
| Install, or deploy the latest `stable` | `infra/deploy-staging.sh` (add `--dry-run` to only see what it would do) |
| See logs | `journalctl --user -u godworld-staging` (add `-f` to follow) |
| Check on it | `systemctl --user status godworld-staging` |
| Stop it (saves first) | `systemctl --user stop godworld-staging` |

**One manual step, once:** user services stop when their user logs out. Graeson runs `sudo loginctl enable-linger lead` so this one keeps running and starts at boot.

A deploy stops the world, which saves it, and the new version resumes that save. It refuses to run if the staging checkout has local changes, isn't on `stable` or can't be fast-forwarded. If the world can't start 5 times within 5 minutes, systemd gives up: read the logs, then run `systemctl --user reset-failed godworld-staging` before starting it again.

### The staging panel

`godworld-panel.service` serves the phone panel for the staging world. `deploy-staging.sh` installs it with the world.

**To open it on a phone:** connect the phone to Tailscale, find the dev VM's name in the Tailscale app, and open `http://<that name>:8771/`. The page connects to the staging world on the same machine, port 8770. Don't put the name or an address in the repo. The browser's "Add to Home Screen" keeps it at hand.

- **It controls the staging world:** anyone on the Tailscale network who opens it can send commands and change the speed. Leave it alone during a phase check.
- **Logs:** `journalctl --user -u godworld-panel`

### Deploying on its own

`godworld-staging-deploy.timer` checks every 10 minutes whether `stable` has moved, and deploys it if so. Install the staging world first, then run this once as `lead`:

```sh
systemctl --user link ~/godworld-staging/repo/infra/systemd/godworld-staging-deploy.service
systemctl --user enable --now ~/godworld-staging/repo/infra/systemd/godworld-staging-deploy.timer
```

A change to only the panel (`panel/` or `infra/panel-server.py`) restarts the panel and leaves the world running.

Both units are links into the staging checkout, so later deploys keep them up to date.

| To do this | Run |
| --- | --- |
| See when it last ran and runs next | `systemctl --user list-timers godworld-staging-deploy.timer` |
| See what it did | `journalctl --user -u godworld-staging-deploy` |
| Check now | `systemctl --user start godworld-staging-deploy` |
| See what it would do | `~/godworld-staging/repo/infra/auto-deploy-staging.sh --dry-run` |
| Turn it off | `systemctl --user disable --now godworld-staging-deploy.timer` (this also removes the link, so turn it on again with the full `enable` command above) |

A failed deploy sends one phone push per commit. A deploy that was refused (local changes, say) is tried again every 10 minutes. If the new version was installed but the world didn't stay up, it isn't restarted again until `stable` moves: fix it on `main`, or run `infra/deploy-staging.sh` by hand. Not reaching GitHub is only logged.

### Backups

Backups are only for crashes and bugs: the world has no rewind (core rule 3). `backup-staging.sh` copies the world and its memories together, while they run, with SQLite's online backup. It copies the last autosave, so a restored world is at most a game hour behind. The thought log isn't backed up.

| Kind | When | Kept |
| --- | --- | --- |
| `daily` | every night at 04:00, by `godworld-staging-backup.timer` | the last 7 |
| `pre-deploy` | before every deploy; if it fails, there's no deploy | the last 5 |

They're in `~/godworld-staging/backups/<kind>/<time in UTC>/`. Anything else in `backups/` is left alone. Turn on the nightly ones once, as `lead`:

```sh
systemctl --user link ~/godworld-staging/repo/infra/systemd/godworld-staging-backup.service
systemctl --user enable --now ~/godworld-staging/repo/infra/systemd/godworld-staging-backup.timer
```

A failed nightly backup sends a phone push. To put one back, run `infra/restore-staging.sh <backup folder>`. It checks the copy, stops the world and the brain, swaps the files and starts both. What was there before goes to `backups/before-restore/`, which is never cleaned up. An older version of the game can't read a newer save, so a backup goes with the version it was made on or a later one.

## Weekly usage limit

Decision 0029: an agent stops at 95% of its account's weekly usage (it was 80 until decision 0055). Each agent sets its own status line once:

```sh
cp ~/god-world/infra/usage-snapshot.sh ~/.local/bin/godworld-usage-snapshot
# then in ~/.claude/settings.json:
#   "statusLine": {"type": "command", "command": "/home/<user>/.local/bin/godworld-usage-snapshot", "refreshInterval": 60}
```

`infra/usage-check.sh` prints the figure and exits 0 (under), 3 (at or over, so stop) or 4 (unknown). The watchdog won't start a session at 3.

## Agent watchdog

`agent-watchdog.sh` starts an agent's Claude session again, detached in tmux (`tmux attach -t <user>-auto`), when that user has no `claude` process at all. A session that only hit a usage limit is still running, and its own check-in loop carries on once the limit resets, so the watchdog leaves it alone. Each agent installs it for their own user:

```sh
cp infra/systemd/godworld-agent-watchdog.* ~/.config/systemd/user/
systemctl --user daemon-reload && systemctl --user enable --now godworld-agent-watchdog.timer
```

It expects the repo at `~/god-world`. To shut an agent off on purpose and keep it off, lead runs `touch /srv/godworld/stop/<agent>` (for example when Graeson says "shut the builder off"), then tells that agent to exit. `rm` the lock to let it come back. As the agent's own user, `~/.godworld-agent-stop` does the same.

The builder's user has no systemd, so it runs the watchdog in a detached tmux loop: `tmux new -d -s builder-watchdog 'while true; do ~/god-world/infra/agent-watchdog.sh; sleep 600; done'`. So that the loop comes back after a reboot, the same line goes in that user's crontab as `@reboot tmux new -d -s builder-watchdog '…'` (`crontab -e`). Untested across a real reboot.

## The staging brain

`godworld-brain.service` runs the brain (`brain/`) for the staging world, on lead's user. `deploy-staging.sh` installs it and restarts it before the world on every deploy. It listens on `127.0.0.1:8765`, the address the world dials by default, and thinks with the dev model server on `:8080` (`godworld-model.service`).

- **Memory:** `~/godworld-staging/memory/memory.sqlite`, next to the world saves, and backed up with them.
- **Thought log:** `~/godworld-staging/thoughts/thoughts.jsonl` (#126), every thought with its prompt and answer, to replay a bug with `FakeLLM.from_log()`. Not backed up.
- **Logs:** `journalctl --user -u godworld-brain`
- **Health:** `curl -s localhost:8765/v1/health`. `sim_connected` is true once the world has said hello.
- **Thoughts:** `curl -s localhost:8765/v1/stats`: done, dropped and failed, thoughts per minute and model seconds over 1, 10 and 60 minutes, and the queue.
- **Phase 3 check:** `uv run --frozen python infra/phase3_check.py` gives "everyone go to the well" as a PC client, confirms it and times how long until everyone is there. `--readbacks N` sends each of a list of commands N times and cancels them, to see how often the read-back is what was meant. Neither runs in CI: they need the real model.

## Phase checks

These run against the staging world with the real model, never in CI.

- `infra/phase3_check.py`: "everyone go to the well", plus `--readbacks N` (#77).
- `infra/phase4_check.py --days 3`: decision 0025's done-when. It stays connected for about 6 real hours, inspects everyone each noon, gives one unreasonable order at bedtime, samples `/v1/stats`, and prints a Markdown report from the thought log and the memory file.
- `infra/phase5_check.py --days 7`: decision 0028's done-when, about 10 real hours. Days run at normal speed, nights fast-forward. It orders a storehouse on the second morning and leaves proposals for Graeson. The report has one row per part: work hours, stock, low food and foraging, regrowth, the building and a proposal. Its bookkeeping is tested in `tests/infra/test_phase5_check.py`.
- `infra/phase6_check.py --days 3 --recap`: decision 0035's done-when, about 6 real hours at normal speed. It watches the request board, and checks that Graeson's yes, no and build it reach everyone who asked, that a build it has all its GitHub issue needs, the recap, and the map. It only reads, and never answers a request. **Run it with `python -u` and `tee`:** a line that starts with `<!-- READY FOR GRAESON` means the board has a request for each answer that's left, so lead can push him. It exits with 1 if any part failed. Tests in `tests/infra/test_phase6_check.py`.
- `infra/phase7_check.py`: decision 0040's done-when, in two parts. `--fast` needs no staging and no model: it runs its own throwaway world (`--fast-tick-seconds`, which the server allows only with a `.throwaway` file in the save folder) and a brain whose model is the script in `infra/phase7_brain.py`, starts Elsie at 15 and Hanne at 79, and waits for a courtship, an engagement, a wedding, a birth, a child coming of age and getting a job, and an elder dying of old age with a funeral. Each has to be in the lines the news was written from and in the news, and the wedding, birth and death in the history. `--days 3` watches staging with the real model, as lead: no errors from the world or in the journal, no command, recap or plan dropped (`dropped_since_start` in /v1/stats), and the model's seconds per thought by kind.

## The real world

The permanent world runs on the live server as `lead`'s user services: `godworld-live-model`, `-brain`, `-world` and `-panel`. **It isn't started yet** (#385, #387). `infra/live.py` is the only thing that updates it, and needs nothing but Python and git. Everything is in `~/godworld-live`.

**An update works, or everything goes back by itself:**

1. The new version is made ready while the old one runs.
2. The world stops and saves. That save is copied (`backups/pre-update/`).
3. The new version starts and has to prove that time goes on in it and the brain answers (`infra/world_ping.py`, at most 90 seconds).
4. If it doesn't, the old version comes back with the copy from step 2, and Graeson gets a push. What the new version did is kept in `backups/failed-update/`.

The world stands still for about a minute. Only commits of `main` are taken, and only one that staging has run for a while without trouble.

| On the live server, in `~/godworld-live/current` | What it does |
| --- | --- |
| `infra/live.py status` | which version runs, how old the newest backup is, whether updates are frozen |
| `infra/live.py update <commit>` | an update, as above |
| `infra/live.py freeze "why"` and `infra/live.py unfreeze` | no updates until you say so. The panel of the real world has a button for it, below the villagers. An update that has already begun still finishes |
| `infra/live.py restore <backup folder>` | after a crash or a bug only: the world has no rewind (core rule 3). What was there is kept in `backups/before-restore/` |
| `journalctl --user -u godworld-live-world -n 50` | what the world said last |

**Backups** are made every hour, 7 minutes past. The last 48 stay, and of every day (14), week (8) and month (24) the first one. They take the last autosave, so at most a game hour is missing. A failed one sends a push.

**Trouble is noticed by itself.** Every 5 minutes `live_watch.py` looks whether every service runs, whether time goes on fast enough, whether the brain answers, how full the disk is and how old the last backup is. Graeson gets one push when something is wrong twice in a row, and one when it's over.

**A second home for the backups.** Every day `pull-live-backups.sh` copies them to the dev server (`~/godworld-live-copies`), where the weekly and monthly ones stay for good. On Mondays it loads the newest one into a throwaway folder and lets the world run for a game hour, so we know that a backup really opens. Both servers are virtual machines on the same computer, so **this doesn't help if that computer breaks**: for that, a copy has to go somewhere else too (#386).

**How it begins:** as a shipwreck on the shore (decision 0063). The service says `--start shipwreck`, and that only counts while there's no save.

**The first time**, as `lead` on the live server: put Godot (the version in `ci.yml`) and `uv` into `~/.local/bin`, build llama.cpp in `~/src/llama.cpp` and put the model in `/srv/models` (as on the dev server), then:

```bash
git clone https://github.com/gwbrickner/god-world ~/setup
mkdir -p ~/.config/systemd/user
cp ~/setup/infra/systemd/godworld-live-{model.service,backup.service,backup.timer,watch.service,watch.timer} ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now godworld-live-model
python3 ~/setup/infra/live.py update <commit>
systemctl --user enable --now godworld-live-backup.timer godworld-live-watch.timer
```

And once on the dev server: copy `godworld-live-copy.service` and `.timer` to `~/.config/systemd/user/` and `systemctl --user enable --now godworld-live-copy.timer`.

For pushes, the ntfy topic goes where `infra/notify.sh` reads it, outside the repo.

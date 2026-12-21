# infra

VM setup notes, systemd units, and deploy and backup scripts. Agents never get a shell on `godworld-live`.

- `notify.sh`: phone pushes through ntfy.sh (decision 0011, docs/conventions.md). The topic lives in `/srv/godworld/ntfy-topic` (group `godworld`, mode 640), never in the repo.
- `run-server.sh`: runs the headless world and turns SIGTERM or SIGINT into a save and a clean exit. A systemd unit that runs it needs `KillMode=mixed`, because the default also signals Godot directly and kills it before it can save.
- `deploy-staging.sh` and `systemd/godworld-staging.service`: the staging world, below.
- `systemd/godworld-model.service`: the shared dev model server on `127.0.0.1:8080` (Gemma 4 E4B, the decision 0001 settings), run by `lead`. Check it with `curl localhost:8080/health`. The brain's real-model checks and the staging world use it. CI never does.
- `export-windows.sh` (`make export-windows`): builds the Windows PC client into `sim/build/windows/`. The first run downloads Godot's 1.3 GB export templates, checks them against the published checksum and keeps only the Windows one.

## Staging world

The staging world runs around the clock on `godworld-dev` as `lead`'s systemd user service. Everything is in `~/godworld-staging`: `repo/` is its own checkout of `main` and `saves/` holds the world. Don't edit either by hand.

| To do this | Run |
| --- | --- |
| Install, or deploy the latest `main` | `infra/deploy-staging.sh` (add `--dry-run` to only see what it would do) |
| See logs | `journalctl --user -u godworld-staging` (add `-f` to follow) |
| Check on it | `systemctl --user status godworld-staging` |
| Stop it (saves first) | `systemctl --user stop godworld-staging` |

**One manual step, once:** user services stop when their user logs out. Graeson runs `sudo loginctl enable-linger lead` so this one keeps running and starts at boot.

A deploy stops the world, which saves it, and the new version resumes that save. It refuses to run if the staging checkout has local changes, isn't on `main` or can't be fast-forwarded. If the world can't start 5 times within 5 minutes, systemd gives up: read the logs, then run `systemctl --user reset-failed godworld-staging` before starting it again.

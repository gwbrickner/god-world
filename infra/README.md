# infra

VM setup notes, systemd units, and deploy and backup scripts. Agents never get a shell on `godworld-live`.

- `notify.sh`: phone pushes through ntfy.sh (decision 0011, docs/conventions.md). The topic lives in `/srv/godworld/ntfy-topic` (group `godworld`, mode 640), never in the repo.
- `run-server.sh`: runs the headless world and turns SIGTERM or SIGINT into a save and a clean exit. A systemd unit that runs it needs `KillMode=mixed`, because the default also signals Godot directly and kills it before it can save.

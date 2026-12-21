# infra

VM setup notes, systemd units, and deploy and backup scripts. Agents never get a shell on `godworld-live`.

- `notify.sh`: phone pushes through ntfy.sh (decision 0011, docs/conventions.md). The topic lives in `/srv/godworld/ntfy-topic` (group `godworld`, mode 640), never in the repo.

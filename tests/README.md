# tests

| Folder | Suite | Make target |
| --- | --- | --- |
| `content/` | Content files vs schemas, plus tests of the checker | `make test-content` |
| `contracts/` | Sim-brain message examples vs `schemas/messages/` | `make test-contracts` |
| `brain/` | Brain service unit tests (fake LLM only, never a real model) | `make test-brain` |
| `sim/` | Godot headless: `smoke.sh` (boots cleanly), `modes.sh` (command-line modes), `client.sh` (a real client, with every message checked against the contract, and the PC client app), `brain.sh` (the real sim against the real brain service, with no model), `test_*.gd` (GUT unit tests, run by `unit.sh` in two halves side by side), `soak.sh` (10 game days, the last 5 with orders and plans, plus a day at each speed and one of speed changes, invariants checked and the world reloaded every game hour; also `make test-soak`) | `make test-sim` |
| `infra/` | Infra script tests (dry runs, never a real push) | `make test-infra` |
| `ci/` | CI tooling (PR title and template check) | `make test-ci` |

`make test` runs all of them.

GUT 9.7.1 is vendored in `sim/addons/gut` (decision 0010), exactly as released. `unit.sh` also fails the run when a test script doesn't parse or no test ran, because GUT itself exits 0 in both cases.

godot-sqlite 4.9 is vendored in `sim/addons/godot-sqlite` (decision 0009) with only the Linux and Windows x86_64 binaries.

# tests

| Folder | Suite | Make target |
| --- | --- | --- |
| `content/` | Content files vs schemas, plus tests of the checker | `make test-content` |
| `contracts/` | Sim-brain message examples vs `schemas/messages/` | `make test-contracts` |
| `brain/` | Brain service unit tests (fake LLM only, never a real model) | `make test-brain` |
| `sim/` | Godot headless smoke and soak tests | `make test-sim` |
| `infra/` | Infra script tests (dry runs, never a real push) | `make test-infra` |
| `ci/` | CI tooling (PR title and template check) | `make test-ci` |

`make test` runs all of them.

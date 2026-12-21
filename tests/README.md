# tests

| Folder | Suite | Make target |
| --- | --- | --- |
| `content/` | Content files vs schemas, plus tests of the checker | `make test-content` |
| `brain/` | Brain service unit tests (fake LLM only, never a real model) | `make test-brain` |
| `sim/` | Godot headless smoke and soak tests | `make test-sim` |

`make test` runs all of them.

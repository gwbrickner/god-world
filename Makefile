# god-world task runner. `make test` runs every test suite; CI runs the same targets.

UV    ?= uv
GODOT ?= godot
PY    := $(UV) run --frozen

.DEFAULT_GOAL := help
.PHONY: help setup test test-content test-brain test-sim test-ci

help: ## List targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-14s %s\n", $$1, $$2}'

setup: ## Create .venv with the pinned Python tools (uv.lock)
	$(UV) sync --frozen

test: test-content test-brain test-sim test-ci ## Run every test suite

test-content: ## Validate content/ against schemas/, and test the checker
	$(PY) python tests/content/validate_content.py
	$(PY) pytest -q tests/content

test-brain: ## Brain service tests
	$(PY) pytest -q tests/brain

test-ci: ## Tests for CI tooling (PR size, PR title and body checks)
	$(PY) pytest -q tests/ci

test-sim: ## Boot the Godot sim headless and require a clean exit
	GODOT=$(GODOT) tests/sim/smoke.sh

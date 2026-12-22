# god-world task runner. `make test` runs every test suite; CI runs the same targets.

UV    ?= uv
GODOT ?= godot
NODE  ?= node
PY    := $(UV) run --frozen

.DEFAULT_GOAL := help
.PHONY: help setup hooks lint test test-content test-contracts test-brain test-sim test-links test-unit test-soak test-panel test-ci test-infra test-art export-windows dev stop status

help: ## List targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-14s %s\n", $$1, $$2}'

setup: ## Create .venv with the pinned Python tools (uv.lock) and install git hooks
	$(UV) sync --frozen
	$(PY) pre-commit install

hooks: ## Install the pre-commit git hook
	$(PY) pre-commit install

lint: ## Run every formatter and linter on all files (same as CI; fixes what it can)
	$(PY) pre-commit run --all-files --show-diff-on-failure

dev: ## Your own world, brain and phone panel, with made-up thoughts (REAL=1: the shared model)
	@GODOT=$(GODOT) $(PY) python infra/dev.py start $(if $(filter 1,$(REAL)),--real)

stop: ## Stop what `make dev` started; the world saves first
	@$(PY) python infra/dev.py stop

status: ## What `make dev` started, the ports, the game time, and the shared model's health
	@$(PY) python infra/dev.py status

test: test-content test-contracts test-brain test-panel test-sim test-ci test-infra test-art ## Run every test suite

test-content: ## Validate content/ against schemas/, and test the checker
	$(PY) python tests/content/validate_content.py
	$(PY) pytest -q tests/content

test-contracts: ## Sim-brain message examples vs schemas/messages/
	$(PY) pytest -q tests/contracts

test-brain: ## Brain service tests
	$(PY) pytest -q tests/brain

test-panel: ## Phone panel tests (Node 18 or later, no packages)
	$(NODE) --test tests/panel/*.test.mjs

test-ci: ## Tests for CI tooling (PR title and body checks)
	$(PY) pytest -q tests/ci

test-sim: test-links test-unit test-soak ## Sim tests, headless: all three of these

test-links: ## The sim's smoke test, command-line modes, PC client link and brain link
	GODOT=$(GODOT) tests/sim/smoke.sh
	GODOT=$(GODOT) tests/sim/modes.sh
	GODOT=$(GODOT) UV=$(UV) tests/sim/client.sh
	GODOT=$(GODOT) UV=$(UV) tests/sim/brain.sh

test-unit: ## The sim's GUT unit tests. UNIT_PART=1/2 runs only the first half of the files
	GODOT=$(GODOT) UNIT_PART=$(UNIT_PART) tests/sim/unit.sh

test-soak: ## 10 game days, and a day at each speed, checking the invariants every game hour (also part of test-sim)
	GODOT=$(GODOT) tests/sim/soak.sh

test-infra: ## Infra script tests (dry runs only)
	$(PY) pytest -q tests/infra

test-art: ## The art bible's colours, that every model fits the game, and that the look test loads
	$(PY) pytest -q tests/art
	GODOT=$(GODOT) tests/art/smoke.sh

export-windows: ## Build the Windows PC client into sim/build/windows/
	GODOT=$(GODOT) infra/export-windows.sh

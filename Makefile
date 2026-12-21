# god-world task runner. `make test` runs every test suite; CI runs the same targets.

UV    ?= uv
PY    := $(UV) run --frozen

.DEFAULT_GOAL := help
.PHONY: help setup test test-content test-brain

help: ## List targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-14s %s\n", $$1, $$2}'

setup: ## Create .venv with the pinned Python tools (uv.lock)
	$(UV) sync --frozen

test: test-content test-brain ## Run every test suite

test-content: ## Validate content/ against schemas/, and test the checker
	$(PY) python tests/content/validate_content.py
	$(PY) pytest -q tests/content

test-brain: ## Brain service tests
	$(PY) pytest -q tests/brain

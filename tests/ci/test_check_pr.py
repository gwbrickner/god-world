from pathlib import Path

from check_pr import check_body, check_title

TEMPLATE = (Path(__file__).resolve().parents[2] / ".github/pull_request_template.md").read_text()

GOOD_BODY = """## What and why
Adds the tick clock.

## Issue
Closes #12

## How it was tested
make test: green

## Risk
Low.

## Docs updated
n/a

## Decisions it depends on
docs/decisions/0002-python-tooling-uv.md
"""


def test_good_title():
    assert check_title("engine: add fixed tick clock") == []


def test_title_needs_known_area():
    assert check_title("feat: add tick clock")
    assert check_title("add tick clock")


def test_title_must_not_carry_issue_number():
    assert check_title("engine: add tick clock (#12)")


def test_title_length_and_period():
    assert check_title("engine: " + "x" * 70)
    assert check_title("engine: add tick clock.")


def test_good_body():
    assert check_body(GOOD_BODY) == []


def test_unfilled_template_fails():
    errors = check_body(TEMPLATE)
    assert any("empty" in e for e in errors)
    assert any("Closes #N" in e for e in errors)


def test_template_has_every_section():
    assert not any("missing section" in e for e in check_body(TEMPLATE))


def test_deleted_section_fails():
    body = GOOD_BODY.replace("## Risk\nLow.\n", "")
    assert any("missing section '## Risk'" in e for e in check_body(body))


def test_comment_only_section_counts_as_empty():
    body = GOOD_BODY.replace("n/a", "<!-- todo -->")
    assert any("Docs updated' is empty" in e for e in check_body(body))


def test_part_of_tracking_issue_allowed():
    assert check_body(GOOD_BODY.replace("Closes #12", "Part of #1")) == []


def test_empty_body_fails():
    assert len(check_body("")) == 6

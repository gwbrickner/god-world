from check_pr_size import count, is_excluded, parse_numstat


def test_excludes_content_and_lockfiles():
    assert is_excluded("content/actions/bake_bread.json")
    assert is_excluded("uv.lock")
    assert is_excluded("panel/package-lock.json")
    assert not is_excluded("sim/main.gd")
    assert not is_excluded("schemas/action.schema.json")
    assert not is_excluded("docs/content/notes.md")


def test_counts_added_plus_deleted_and_skips_excluded():
    numstat = "10\t5\tsim/main.gd\n300\t0\tcontent/items/x.json\n50\t50\tuv.lock\n2\t1\tMakefile\n"
    assert count(parse_numstat(numstat)) == (18, 400)


def test_binary_files_count_zero():
    assert parse_numstat("-\t-\tsim/icon.png\n") == [("sim/icon.png", 0)]


def test_path_with_tabs_in_name_keeps_whole_path():
    assert parse_numstat("1\t1\tdocs/a\tb.md\n") == [("docs/a\tb.md", 2)]

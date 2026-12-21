import pytest


@pytest.fixture(autouse=True)
def no_real_memories(tmp_path, monkeypatch):
    """Keeps tests away from the memories of whoever runs them."""
    monkeypatch.setenv("XDG_DATA_HOME", str(tmp_path / "data"))

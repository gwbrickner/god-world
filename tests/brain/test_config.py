import pytest
from godworld_brain.config import Config, load


def test_defaults():
    assert load([], {}) == Config(host="127.0.0.1", port=8771, llama_url="http://127.0.0.1:8080")


def test_options_beat_the_environment():
    env = {"GODWORLD_BRAIN_HOST": "0.0.0.0", "GODWORLD_BRAIN_PORT": "9000", "GODWORLD_LLAMA_URL": "http://a:1"}
    assert load([], env) == Config("0.0.0.0", 9000, "http://a:1")
    args = ["--host", "::1", "--port", "9001", "--llama-url", "http://b:2"]
    assert load(args, env) == Config("::1", 9001, "http://b:2")


@pytest.mark.parametrize("port", ["70000", "-1", "x", ""])
def test_a_bad_port_is_refused(port):
    with pytest.raises(SystemExit):
        load([f"--port={port}"], {})
    with pytest.raises(SystemExit):
        load([], {"GODWORLD_BRAIN_PORT": port})

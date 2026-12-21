import logging
import os
import sys

import uvicorn

from godworld_brain.app import create_app
from godworld_brain.config import load
from godworld_brain.random_llm import RandomLLM


def main() -> None:
    config = load(sys.argv[1:], os.environ)
    logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")
    llm = RandomLLM() if config.fake_llm else None
    uvicorn.run(create_app(config, llm), host=config.host, port=config.port)


if __name__ == "__main__":
    main()

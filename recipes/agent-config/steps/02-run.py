#!/usr/bin/env python3
"""Fail the build if the agent configuration is invalid TOML or weakens a
signed-update requirement, for example through `extra_config`."""

import os
import pathlib
import sys
import tomllib

root = pathlib.Path(os.environ["RUGIX_ROOT_DIR"])
path = root / "etc/nexigon/agent.toml"
try:
    config = tomllib.loads(path.read_text())
except tomllib.TOMLDecodeError as error:
    sys.exit(f"[ERROR] invalid agent configuration {path}: {error}")

if (root / "usr/lib/nexigon-os/require-signed-updates").exists():
    updates = config["integrations"]["rugix"]["system-updates"]
    if updates.get("use-bundle-hash", False):
        sys.exit("[ERROR] this image requires signed system updates, but the agent accepts them by hash")

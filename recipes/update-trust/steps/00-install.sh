#!/usr/bin/env bash

set -euo pipefail

install -D -m 644 "${RECIPE_INPUTS_DIR}/bundle-root" /etc/rugix/bundle-root.crt
cat >/etc/rugix/ctrl.toml <<'TOML'
[signatures]
roots = ["/etc/rugix/bundle-root.crt"]
TOML

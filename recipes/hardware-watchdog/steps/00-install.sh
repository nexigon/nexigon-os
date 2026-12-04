#!/usr/bin/env bash

set -euo pipefail

# systemd ignores these settings on devices without a watchdog.
install -D -m 644 "${RECIPE_DIR}/files/10-watchdog.conf" -t /etc/systemd/system.conf.d

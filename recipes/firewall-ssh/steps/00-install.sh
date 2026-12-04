#!/usr/bin/env bash

set -euo pipefail

for rules in initial defaults; do
    cat >>/etc/nexigon/agent.toml <<TOML

[integrations.firewall.${rules}.rules.ssh]
description = "SSH for development"
protocol = "tcp"
ports = ["22"]
TOML
done

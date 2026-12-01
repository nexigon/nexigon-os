#!/usr/bin/env bash

set -euo pipefail

# The rules apply before and after pairing, so that the VM test reaches the
# device over SSH throughout.
for rules in initial defaults; do
    cat >>/etc/nexigon/agent.toml <<TOML

[integrations.firewall.${rules}.rules.ssh]
description = "SSH for VM validation"
protocol = "tcp"
ports = ["22"]
TOML
done

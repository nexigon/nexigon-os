#!/usr/bin/env bash

set -euo pipefail

case "${RECIPE_PARAM_ENABLED}" in
    false) exit 0 ;;
    true) ;;
    *) echo "nexigon-network.enabled must be true or false" >&2; exit 1 ;;
esac

apt-get install -y --no-install-recommends network-manager wpasupplicant
systemctl disable systemd-networkd.service systemd-networkd.socket systemd-networkd-wait-online.service
systemctl enable NetworkManager.service

install -D -m 0644 "${RECIPE_DIR}/files/dns.conf" /etc/NetworkManager/conf.d/20-nexigon-dns.conf
install -D -m 0644 "${RECIPE_DIR}/files/networkmanager.toml" /etc/rugix/state/networkmanager.toml
cat >> /etc/nexigon/agent.toml <<'CONFIG'

[integrations.network]
enabled = true
CONFIG

#!/usr/bin/env bash

set -euo pipefail

# Installing systemd-resolved links /etc/resolv.conf to its stub file. Seed
# that file so that name resolution keeps working for the rest of the build.
mkdir -p /run/systemd/resolve
cat /etc/resolv.conf >/run/systemd/resolve/stub-resolv.conf

apt-get install -y --no-install-recommends \
    network-manager \
    wpasupplicant \
    systemd-resolved \
    systemd-timesyncd

systemctl disable systemd-networkd.service systemd-networkd.socket systemd-networkd-wait-online.service
systemctl enable NetworkManager.service systemd-resolved.service systemd-timesyncd.service
ln -sf /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf

install -D -m 0644 "${RECIPE_DIR}/files/dns.conf" /etc/NetworkManager/conf.d/20-nexigon-dns.conf
install -D -m 0644 "${RECIPE_DIR}/files/networkmanager.toml" /etc/rugix/state/networkmanager.toml

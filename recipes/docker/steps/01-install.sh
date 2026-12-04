#!/usr/bin/env bash

set -euo pipefail

install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
chmod 0644 /etc/apt/keyrings/docker.asc

cat >/etc/apt/sources.list.d/docker.sources <<SOURCES
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: $(. /etc/os-release && echo "${VERSION_CODENAME}")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
SOURCES

apt-get update
apt-get install -y --no-install-recommends \
    docker-ce \
    docker-ce-cli \
    containerd.io \
    docker-compose-plugin

docker compose version >/dev/null

install -D -m 755 \
    "${RECIPE_DIR}/files/rugix-docker-runtime-components" \
    -t /usr/libexec/rugix
install -D -m 644 \
    "${RECIPE_DIR}/files/docker.toml" \
    -t /etc/rugix/state
install -D -m 644 \
    "${RECIPE_DIR}"/files/*.service \
    -t /usr/lib/systemd/system

systemctl enable \
    docker.service \
    rugix-docker-runtime-components.service \
    rugix-apps-restore-units.service \
    rugix-apps-recover.service

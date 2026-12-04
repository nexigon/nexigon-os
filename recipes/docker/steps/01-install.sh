#!/usr/bin/env bash

set -euo pipefail

# Docker's release key, fingerprint 9DC8 5822 9FC7 DD38 854A E2D8 8D81 803C 0EBF CD88.
install -D -m 644 "${RECIPE_DIR}/files/docker.asc" /etc/apt/keyrings/docker.asc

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

# The local log driver rotates container logs, by default at 20 MB with five
# files per container, which bounds the log space of each container.
install -D -m 644 "${RECIPE_DIR}/files/daemon.json" /etc/docker/daemon.json
install -D -m 644 "${RECIPE_DIR}/files/docker.toml" -t /etc/rugix/state
systemctl enable docker.service

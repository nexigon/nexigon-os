#!/usr/bin/env bash

set -euo pipefail

install -D -m 755 \
    "${RECIPE_DIR}/files/rugix-docker-runtime-components" \
    -t /usr/libexec/rugix
install -D -m 644 \
    "${RECIPE_DIR}"/files/*.service \
    -t /usr/lib/systemd/system

systemctl enable \
    rugix-docker-runtime-components.service \
    rugix-apps-restore-units.service \
    rugix-apps-recover.service

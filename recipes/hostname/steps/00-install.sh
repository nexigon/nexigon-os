#!/usr/bin/env bash

set -euo pipefail

if [[ ! "${RECIPE_PARAM_PREFIX}" =~ ^[a-z0-9]([a-z0-9-]{0,40}[a-z0-9])?$ ]]; then
    echo "[ERROR] parameter 'prefix' must consist of lowercase letters, digits, and inner hyphens, not '${RECIPE_PARAM_PREFIX}'" >&2
    exit 1
fi

install -d /usr/libexec/nexigon
sed "s|@PREFIX@|${RECIPE_PARAM_PREFIX}|" "${RECIPE_DIR}/files/nexigon-configure-hostname" \
    >/usr/libexec/nexigon/nexigon-configure-hostname
chmod 755 /usr/libexec/nexigon/nexigon-configure-hostname
install -D -m 644 "${RECIPE_DIR}/files/nexigon-configure-hostname.service" -t /etc/systemd/system
systemctl enable nexigon-configure-hostname.service

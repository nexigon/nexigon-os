#!/usr/bin/env bash

set -euo pipefail

# Written by the require-signed-updates recipe of the Secure Boot layers.
REQUIRE_SIGNED_UPDATES=/usr/lib/nexigon-os/require-signed-updates

require_boolean() {
    case "$2" in
        true | false) ;;
        *)
            echo "[ERROR] parameter '$1' must be 'true' or 'false', not '$2'" >&2
            exit 1
            ;;
    esac
}

# Formats a list separated by whitespace as a TOML array of strings.
toml_string_array() {
    local items=() item
    for item in $1; do
        items+=("\"${item}\"")
    done
    local IFS=","
    printf '[%s]' "${items[*]}"
}

require_boolean provisioning "${RECIPE_PARAM_PROVISIONING}"
require_boolean terminal "${RECIPE_PARAM_TERMINAL}"
require_boolean apps_bundle_hash "${RECIPE_PARAM_APPS_BUNDLE_HASH}"

system_updates_bundle_hash="${RECIPE_PARAM_SYSTEM_UPDATES_BUNDLE_HASH}"
case "${system_updates_bundle_hash}" in
    auto)
        if [ -e "${REQUIRE_SIGNED_UPDATES}" ]; then
            system_updates_bundle_hash=false
        else
            system_updates_bundle_hash=true
        fi
        ;;
    true)
        if [ -e "${REQUIRE_SIGNED_UPDATES}" ]; then
            echo "[ERROR] this image requires signed system updates; system_updates_bundle_hash must not be 'true'" >&2
            exit 1
        fi
        ;;
    false) ;;
    *)
        echo "[ERROR] parameter 'system_updates_bundle_hash' must be 'auto', 'true', or 'false', not '${system_updates_bundle_hash}'" >&2
        exit 1
        ;;
esac

provisioning_endpoints=""
if [ -n "${RECIPE_PARAM_PROVISIONING_ENDPOINTS}" ]; then
    provisioning_endpoints="endpoints = $(toml_string_array "${RECIPE_PARAM_PROVISIONING_ENDPOINTS}")"
fi

system_updates_path=""
if [ -n "${RECIPE_PARAM_SYSTEM_UPDATES_PATH}" ]; then
    system_updates_path="path = \"${RECIPE_PARAM_SYSTEM_UPDATES_PATH}\""
fi

mkdir -p /etc/nexigon
cat >/etc/nexigon/agent.toml <<CONFIG
#:schema https://raw.githubusercontent.com/nexigon/nexigon/refs/heads/main/schemas/nexigon-agent.schema.json

fingerprint-script = "/usr/libexec/nexigon/nexigon-device-fingerprint"

${RECIPE_PARAM_EXTRA_CONFIG}

# Accept a pairing token on TCP port 6947 while the device has no credentials.
[provisioning]
enabled = ${RECIPE_PARAM_PROVISIONING}
${provisioning_endpoints}

[commands]
enabled = true

[terminal]
enabled = ${RECIPE_PARAM_TERMINAL}
user = "root"

[integrations.rugix.system-updates]
enabled = true
use-bundle-hash = ${system_updates_bundle_hash}
${system_updates_path}

[integrations.rugix.apps]
enabled = true
use-bundle-hash = ${RECIPE_PARAM_APPS_BUNDLE_HASH}

[integrations.systemd]
enabled = true

[integrations.system-runtime]
enabled = true

[integrations.docker]
enabled = true
exec = true
stacks = true

[integrations.network]
enabled = true
protected-interfaces = $(toml_string_array "${RECIPE_PARAM_PROTECTED_INTERFACES}")

[integrations.firewall]
enabled = true
manage = true

[integrations.firewall.initial.rules.pairing]
description = "Pairing with Nexigon"
protocol = "tcp"
ports = ["6947"]

# Let apps reach services on the device and ports that other apps publish.
[integrations.firewall.defaults.rules.apps]
description = "Traffic from apps"
interfaces = ["docker0", "br-*"]
CONFIG

install -D -m 644 "${RECIPE_DIR}/files/nexigon-firewall.service" -t /etc/systemd/system
install -D -m 755 "${RECIPE_DIR}/files/nexigon-firewall-restore" -t /usr/libexec/nexigon
install -D -m 644 "${RECIPE_DIR}/files/nexigon-firewall-fallback.nft" -t /usr/share/nexigon
systemctl enable nexigon-firewall

# The ruleset of Debian's nftables service begins with `flush ruleset`, which
# would delete the firewall of Nexigon Agent.
systemctl disable nftables.service

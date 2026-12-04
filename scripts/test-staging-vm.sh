#!/usr/bin/env bash

set -euo pipefail

VM_DIR=".staging-vm"
KEY_PATH="${VM_DIR}/id_ed25519"
SSH_PARAM_FILE="${VM_DIR}/ssh.toml"
LOG_PATH="${VM_DIR}/run.log"
SYSTEM="${NEXIGON_STAGING_VM_SYSTEM:-nexigon-os-efi-amd64-dev}"
SSH_PORT="${NEXIGON_STAGING_VM_SSH_PORT:-2222}"
NEXIGON_CLI="${NEXIGON_CLI:-nexigon-cli}"

mkdir -p "${VM_DIR}"

if [ ! -f "${KEY_PATH}" ]; then
    ssh-keygen -t ed25519 -f "${KEY_PATH}" -q -N "" -C "nexigon-os-staging-vm"
fi

public_key=$(cat "${KEY_PATH}.pub")
cat >"${SSH_PARAM_FILE}" <<EOF
["core/ssh"]
root_authorized_keys = "${public_key}"
EOF

ssh_cmd=(
    ssh
    -i "${KEY_PATH}"
    -p "${SSH_PORT}"
    -o BatchMode=yes
    -o ConnectTimeout=5
    -o StrictHostKeyChecking=no
    -o UserKnownHostsFile=/dev/null
    "root@127.0.0.1"
)

run_cli() {
    if [ -n "${NEXIGON_CLI_CONFIG:-}" ]; then
        "${NEXIGON_CLI}" --config "${NEXIGON_CLI_CONFIG}" "$@"
    else
        "${NEXIGON_CLI}" "$@"
    fi
}

# Invoked indirectly by the EXIT trap.
# shellcheck disable=SC2329
cleanup() {
    if [ -n "${vm_pid:-}" ] && kill -0 "${vm_pid}" >/dev/null 2>&1; then
        kill "${vm_pid}" >/dev/null 2>&1 || true
        wait "${vm_pid}" >/dev/null 2>&1 || true
    fi
    if [ -n "${created_device_id:-}" ] \
        && [ "${NEXIGON_STAGING_KEEP_DEVICE:-false}" != true ]; then
        run_cli devices delete "${created_device_id}" >/dev/null 2>&1 || true
    fi
    if [ -n "${pairing_key_id:-}" ] && [ "${pairing_key_redeemed:-false}" != true ]; then
        revoke_input=$(jq -nc \
            --arg pairing_key_id "${pairing_key_id}" \
            '{pairingKeyId: $pairing_key_id}')
        run_cli actions execute projects_RevokeDevicePairingKey \
            "${revoke_input}" >/dev/null 2>&1 || true
    fi
}
trap cleanup EXIT

echo "[INFO] starting ${SYSTEM}; log: ${LOG_PATH}"
./run-bakery run \
    --param-file params/staging.toml \
    --param-file "${SSH_PARAM_FILE}" \
    "${SYSTEM}" >"${LOG_PATH}" 2>&1 &
vm_pid=$!

echo "[INFO] waiting for SSH on 127.0.0.1:${SSH_PORT}"
for _ in $(seq 1 180); do
    if "${ssh_cmd[@]}" true >/dev/null 2>&1; then
        break
    fi
    if ! kill -0 "${vm_pid}" >/dev/null 2>&1; then
        echo "[ERROR] VM exited before SSH became available" >&2
        tail -n 120 "${LOG_PATH}" >&2 || true
        exit 1
    fi
    sleep 2
done

if ! "${ssh_cmd[@]}" true >/dev/null 2>&1; then
    echo "[ERROR] timed out waiting for SSH" >&2
    tail -n 120 "${LOG_PATH}" >&2 || true
    exit 1
fi

echo "[INFO] checking staged agent configuration"
"${ssh_cmd[@]}" 'grep -q "https://staging.nexigon.dev" /etc/nexigon/agent.toml'

echo "[INFO] checking NetworkManager and the systemd recipe migration"
"${ssh_cmd[@]}" 'test ! -e /etc/nexigon/agent/commands/nexigon.systemd.list-units.toml'
"${ssh_cmd[@]}" 'systemctl is-active --quiet NetworkManager && systemctl is-active --quiet systemd-resolved'
"${ssh_cmd[@]}" '! systemctl is-active --quiet systemd-networkd.service'
"${ssh_cmd[@]}" 'LC_ALL=C nmcli -t -f TYPE,STATE device status | grep -Fxq ethernet:connected'

echo "[INFO] checking Rugix Apps runtime"
"${ssh_cmd[@]}" 'systemctl is-active --quiet docker'
"${ssh_cmd[@]}" 'docker compose version >/dev/null'
"${ssh_cmd[@]}" 'systemctl is-enabled --quiet rugix-apps-recover.service'
"${ssh_cmd[@]}" 'systemctl is-enabled --quiet rugix-apps-restore-units.service'
"${ssh_cmd[@]}" 'systemctl is-enabled --quiet rugix-docker-runtime-components.service'
"${ssh_cmd[@]}" 'systemctl is-active --quiet rugix-apps-restore-units.service'
runtime_components_result=$("${ssh_cmd[@]}" \
    'systemctl show --property=Result --value rugix-docker-runtime-components.service')
test "${runtime_components_result}" = success
"${ssh_cmd[@]}" 'grep -Fq "id = \"runtime.docker\"" /run/rugix/components/docker.toml'
"${ssh_cmd[@]}" 'grep -Fq "id = \"runtime.docker-compose\"" /run/rugix/components/docker.toml'
"${ssh_cmd[@]}" 'systemctl is-active --quiet rugix-apps-recover.service'

echo "[INFO] checking Docker logs, hostname, and watchdog"
"${ssh_cmd[@]}" 'test "$(docker info --format "{{.LoggingDriver}}")" = local'
"${ssh_cmd[@]}" 'hostname | grep -Eq "^nexigon-[a-z0-9]{8}$"'
"${ssh_cmd[@]}" 'test "$(systemctl show --property=RuntimeWatchdogUSec --value)" = 10s'

echo "[INFO] checking Nexigon Rugix commands and OTA configuration"
"${ssh_cmd[@]}" 'sed -n "/^\[integrations.rugix.apps\]/,/^$/p" /etc/nexigon/agent.toml | grep -q "enabled = true"'
"${ssh_cmd[@]}" 'sed -n "/^\[integrations.rugix.apps\]/,/^$/p" /etc/nexigon/agent.toml | grep -q "use-bundle-hash = true"'
"${ssh_cmd[@]}" 'test ! -e /usr/libexec/nexigon/nexigon-rugix-apps-deploy'
"${ssh_cmd[@]}" 'test ! -e /etc/nexigon/agent/commands/nexigon.rugix-apps.deploy.toml'
"${ssh_cmd[@]}" 'sed -n "/^\[integrations.rugix.system-updates\]/,/^$/p" /etc/nexigon/agent.toml | grep -q "enabled = true"'
"${ssh_cmd[@]}" 'sed -n "/^\[integrations.rugix.system-updates\]/,/^$/p" /etc/nexigon/agent.toml | grep -q "use-bundle-hash = true"'
"${ssh_cmd[@]}" 'test ! -e /usr/bin/nexigon-rugix-ota'
"${ssh_cmd[@]}" 'test ! -e /etc/nexigon/agent/commands/nexigon.ota.check.toml'
"${ssh_cmd[@]}" 'test ! -e /lib/systemd/system/nexigon-rugix-ota.timer'
"${ssh_cmd[@]}" 'systemctl is-enabled --quiet nexigon-rugix-watchdog.timer'
"${ssh_cmd[@]}" 'systemctl is-active --quiet nexigon-rugix-watchdog.timer'

echo "[INFO] checking the initial firewall rules"
"${ssh_cmd[@]}" 'systemctl is-active --quiet nexigon-firewall'
"${ssh_cmd[@]}" 'nft list chain inet nexigon input | grep -q "policy drop"'
"${ssh_cmd[@]}" 'nft list chain inet nexigon input | grep -q "tcp dport 6947 accept"'
"${ssh_cmd[@]}" 'nft list chain inet nexigon input | grep -q "tcp dport 22 accept"'

echo "[INFO] waiting for provisioning endpoint"
for _ in $(seq 1 60); do
    if "${ssh_cmd[@]}" 'curl -fsS http://127.0.0.1:6947/' >/dev/null 2>&1; then
        break
    fi
    sleep 2
done

"${ssh_cmd[@]}" 'curl -fsS http://127.0.0.1:6947/'
echo

pairing_key="${NEXIGON_STAGING_PAIRING_KEY:-}"
if [ -z "${pairing_key}" ]; then
    if [ -z "${NEXIGON_STAGING_PROJECT_ID:-}" ]; then
        echo "[INFO] readiness check passed; set NEXIGON_STAGING_PROJECT_ID to issue a key and test full staging pairing"
        exit 0
    fi
    if [ -z "${NEXIGON_CLI_CONFIG:-}" ]; then
        echo "[ERROR] NEXIGON_CLI_CONFIG is required to issue a staging pairing key" >&2
        exit 1
    fi

    echo "[INFO] issuing a one-time staging pairing key"
    create_input=$(jq -nc \
        --arg project_id "${NEXIGON_STAGING_PROJECT_ID}" \
        '{projectId: $project_id, name: "nexigon-os-staging-vm", validForSecs: 600}')
    pairing_info=$(run_cli actions execute \
        projects_CreateDevicePairingKey "${create_input}")
    pairing_key_id=$(jq -er \
        '.Ok.pairingKeyId | select(type == "string" and length > 0)' \
        <<<"${pairing_info}")
    pairing_key=$(jq -er \
        '.Ok.pairingKey | select(type == "string" and length > 0)' \
        <<<"${pairing_info}")
    pairing_key_issued=true
fi

echo "[INFO] redeeming staging pairing key"
printf '%s' "${pairing_key}" \
    | "${ssh_cmd[@]}" 'curl -fsS --data-binary @- http://127.0.0.1:6947/pair'
echo
pairing_key_redeemed=true
pairing_key=""

echo "[INFO] checking provisioned credentials"
"${ssh_cmd[@]}" 'test -s /var/lib/nexigon/agent/credentials.json'
"${ssh_cmd[@]}" 'grep -q "https://staging.nexigon.dev" /var/lib/nexigon/agent/credentials.json'

echo "[INFO] waiting for agent service after pairing"
for _ in $(seq 1 60); do
    if "${ssh_cmd[@]}" 'systemctl is-active --quiet nexigon-agent'; then
        break
    fi
    sleep 2
done

if ! "${ssh_cmd[@]}" 'systemctl is-active --quiet nexigon-agent'; then
    echo "[ERROR] nexigon-agent did not remain active after pairing" >&2
    "${ssh_cmd[@]}" 'journalctl -u nexigon-agent --no-pager -n 120' >&2 || true
    exit 1
fi

if [ "${pairing_key_issued:-false}" = true ]; then
    echo "[INFO] waiting for the paired device to connect to Nexigon staging"
    query_input=$(jq -nc \
        --arg project_id "${NEXIGON_STAGING_PROJECT_ID}" \
        '{projectId: $project_id}')

    for _ in $(seq 1 60); do
        pairing_keys=$(run_cli actions execute \
            projects_QueryDevicePairingKeys "${query_input}")
        device_id=$(jq -er \
            --arg pairing_key_id "${pairing_key_id}" \
            'first(.Ok.pairingKeys[] | select(.pairingKeyId == $pairing_key_id) | .deviceId) // empty' \
            <<<"${pairing_keys}" 2>/dev/null || true)

        if [ -n "${device_id}" ]; then
            created_device_id=${device_id}
            device_info=$(run_cli devices info "${device_id}")
            if jq -e '.isConnected == true' <<<"${device_info}" >/dev/null; then
                echo "[INFO] staging pairing and authenticated device connection passed"
                device_connected=true
                break
            fi
        fi
        sleep 2
    done

    if [ "${device_connected:-false}" != true ]; then
        echo "[ERROR] paired device did not become connected in Nexigon staging" >&2
        "${ssh_cmd[@]}" 'journalctl -u nexigon-agent --no-pager -n 120' >&2 || true
        exit 1
    fi
fi

echo "[INFO] waiting for native Rugix system update and app status"
for _ in $(seq 1 60); do
    if "${ssh_cmd[@]}" 'nexigon-agent device properties get dev.nexigon.ota.status' \
        | jq -e '.result == "Found" and .value.updater.name == "rugix"' >/dev/null \
        && "${ssh_cmd[@]}" 'nexigon-agent device properties get dev.nexigon.rugix-apps.status' \
        | jq -e '.result == "Found" and (.value.apps | type == "object") and (.value.rugixCtrlVersion | type == "string")' >/dev/null; then
        native_status_ready=true
        break
    fi
    sleep 2
done

if [ "${native_status_ready:-false}" != true ]; then
    echo "[ERROR] native Rugix integrations did not publish system update and app status" >&2
    "${ssh_cmd[@]}" 'journalctl -u nexigon-agent --no-pager -n 120' >&2 || true
    exit 1
fi

echo "[INFO] waiting for the firewall to close the pairing port"
for _ in $(seq 1 60); do
    if "${ssh_cmd[@]}" 'nexigon-agent device properties get dev.nexigon.firewall.status' \
        | jq -e '.result == "Found" and .value.managed.origin == "configured"' >/dev/null \
        && input_chain="$("${ssh_cmd[@]}" 'nft list chain inet nexigon input')" \
        && grep -q "policy drop" <<<"${input_chain}" \
        && grep -q "tcp dport 22 accept" <<<"${input_chain}" \
        && ! grep -q "dport 6947" <<<"${input_chain}"; then
        firewall_configured=true
        break
    fi
    sleep 2
done

if [ "${firewall_configured:-false}" != true ]; then
    echo "[ERROR] the firewall did not apply the device's configuration" >&2
    "${ssh_cmd[@]}" 'nft list table inet nexigon; journalctl -u nexigon-agent --no-pager -n 120' >&2 || true
    exit 1
fi

check_integration_report() {
    local property=$1
    local expected=$2

    for _ in $(seq 1 60); do
        if "${ssh_cmd[@]}" "nexigon-agent device properties get '${property}'" \
            | jq -e ".result == \"Found\" and (.value | ${expected})" >/dev/null; then
            return
        fi
        sleep 2
    done

    echo "[ERROR] no expected report for ${property}" >&2
    "${ssh_cmd[@]}" 'journalctl -u nexigon-agent --no-pager -n 120' >&2 || true
    return 1
}

echo "[INFO] checking native integration reports"
check_integration_report dev.nexigon.systemd.status '.systemdVersion | type == "string"'
check_integration_report dev.nexigon.system-runtime.report 'any(.healthNodes[]; .id == "nexigon.agent.hub" and .healthy == "yes")'
check_integration_report dev.nexigon.docker.status '.engine.version | type == "string"'
check_integration_report dev.nexigon.network.status '.interfaces | length > 0'

echo "[INFO] staging pairing test passed"

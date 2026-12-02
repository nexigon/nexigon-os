# Nexigon OS

Nexigon OS is a ready-to-flash Debian image built with Rugix Bakery. Devices
boot unpaired, expose the local provisioning endpoint, and can be paired with a
Nexigon project using a one-time pairing key. Every release target contains the
Nexigon Agent Git build `v0.7.0-7-gd169ac1`, Docker and Docker Compose, the Rugix Apps
runtime, and Rugix A/B system updates with Rugix Ctrl 1.4.1.

## Systems

- `nexigon-os-efi-amd64`: generic 64-bit x86 EFI systems.
- `nexigon-os-efi-arm64`: generic 64-bit ARM EFI systems.
- `nexigon-os-efi-amd64-vm`: x86 EFI VM with SSH for staging validation. Its
  firewall allows SSH.
- `nexigon-os-rpi5`: Raspberry Pi 5, Raspberry Pi 4, and CM4 with recent
  firmware.
- `nexigon-os-rpi4`: Raspberry Pi 4 and CM4 with a bundled Pi 4 firmware
  update.

Raspberry Pi images include `rpi-fw-crypto`, provided by the `rpifwcrypto`
package, to access the Raspberry Pi firmware cryptography service.

## Build

From the repository root, use mise with a supported container runtime.
Nix is not required. Build all images and full-system update bundles:

```sh
mise run build
```

Build one target:

```sh
mise run build nexigon-os-efi-amd64
```

Artifacts are written to `debian/build/<system>/`. The important outputs are
`system.img`, `system.rugixb`, `system.rugixb-hash`, the SPDX and CycloneDX
SBOMs, and `system-build-info.json`.

To build and compress an image with staging Agent configuration and an
explicit version, then collect its release artifacts under `dist/<system>/`:

```sh
SYSTEM=nexigon-os-efi-amd64 VERSION=build-example mise run build:release
SYSTEM=nexigon-os-efi-amd64 mise run release:collect
```

Release builds require host `xz` for compression and `sudo` to restore
ownership of the build outputs.
For other Bakery commands, run `mise run bakery -- <args>`.

## Device Integrations

Standard and staging images enable the same device integrations. To open
their management pages on a compatible self-hosted Nexigon Hub, set the
corresponding keys to `true` under `[instance.features]`.

| Nexigon Hub setting | What the image provides |
| --- | --- |
| `systemd` | Nexigon Agent manages units and reads journal logs through the built-in integration. |
| `firewall` | An early boot service restores the agent's nftables rules before networking starts. |
| `system-runtime` | Nexigon Agent evaluates System Runtime records for the **Health** and **Components** pages. Its own records include the Agent component and a Nexigon Hub connectivity check. |
| `docker` | Nexigon Agent manages the Docker Engine already used by Rugix Apps. Compose stack management and container consoles are enabled. |
| `network` | NetworkManager manages Ethernet and Wi-Fi with systemd-resolved for DNS. |

On upgrade, the built-in systemd integration replaces the legacy
`nexigon-systemd` commands. Enable the `systemd` setting to keep the
**Services** page available. If subscriptions apply, the plan must also
include Device Commands.

The initial firewall rules allow pairing on TCP port 6947. After pairing and
the first successful configuration check, the image defaults allow traffic
from Docker bridges. The VM also allows SSH before and after pairing. Use
`dev.nexigon.firewall.config` to add or override rules, including removing an
image default. The firewall always accepts reply traffic, DHCP replies, and
essential ICMP.
Before updating a device that relies on direct inbound access, configure the
rules for the services it needs in Nexigon Hub.

Nexigon Agent tests network changes under a NetworkManager checkpoint. It
opens a fresh connection to Nexigon Hub before saving the profile and rolls
back the change if the test fails. Rugix preserves confirmed profiles and
NetworkManager state across A/B updates. To keep maintenance links under local
control, list their names in `protected-interfaces` under `[integrations.network]`
when customizing the image.

## Staging VM Test

VM tests require host OpenSSH and `jq`; full pairing also requires Nexigon
CLI and its configuration. Run a local EFI VM against
`https://staging.nexigon.dev`:

```sh
mise run test:vm
```

The smoke test checks the staged Agent and Rugix configuration, NetworkManager,
the initial firewall rules, the pairing endpoint, Docker and Compose, Rugix
Apps services, and the Rugix update watchdog.
To test full pairing, use a host-side Nexigon CLI configuration with an
organization API token and identify the destination project.

```sh
NEXIGON_CLI_CONFIG="/private/path/cli.toml" \
NEXIGON_STAGING_PROJECT_ID="project-id" \
    mise run test:vm
```

The script uses the organization token only through the host-side CLI. It
issues a short-lived one-time pairing key, sends only that key to the VM, and
then verifies that the device connects, the firewall closes the pairing port
while keeping SSH reachable, and the agent publishes Rugix, systemd, System
Runtime, Docker, and network reports. Cleanup revokes unused keys and deletes
the device created by the test. Set `NEXIGON_STAGING_KEEP_DEVICE=true` to
retain it for inspection. If you have an existing pairing key, you can pass it
directly. The device remains in Nexigon Hub for you to inspect or delete.

```sh
NEXIGON_STAGING_PAIRING_KEY="..." mise run test:vm
```

## Pairing

After flashing and booting, create a pairing key in Nexigon Hub and send it to
the device:

```sh
curl --data "PAIRING-KEY" http://DEVICE_ADDRESS:6947/pair
```

The device hostname is set at boot from stable device identity data and follows
`nexigon-<suffix>`.

## Applications

Nexigon OS uses Docker as the runtime for Rugix Apps. Nexigon Agent manages
the apps listed in the device property `dev.nexigon.rugix-apps.config`, which the
device's **Applications** tab in Nexigon Hub edits, and reports their status in
`dev.nexigon.rugix-apps.status`. For example, the following configuration runs the
latest release of an app:

```json
{ "apps": { "python-web-server": { "path": "REPOSITORY/python-web-server/latest" } } }
```

When upgrading an existing device, copy `dev.nexigon.apps.config` to
`dev.nexigon.rugix-apps.config` in Nexigon Hub before installing the new image.
The Agent no longer reads the old property. Update callers of
`nexigon.apps.check` to use `nexigon.rugix-apps.check`. The Agent publishes
status under the new name automatically.

The agent installs the bundle named `<app>-<arch>.rugixb` for the device's
architecture, such as `x86_64` or `aarch64`. When the bundle asset includes a
Rugix bundle hash at `metadata.rugix.bundleHash`, the agent passes it to Rugix
Ctrl. Without this metadata, Rugix Ctrl performs its normal signature
verification.

For apps that the configuration does not list, the agent also exposes commands
for starting, stopping, rolling back, and removing them.

## OS Updates

Nexigon Agent manages system updates through its native Rugix integration,
reports progress in `dev.nexigon.ota.status`, and accepts immediate checks through
the `nexigon.ota.check` command. It checks for updates every four hours, with up
to five minutes of random delay, and honors maintenance windows configured in
`dev.nexigon.ota.config`. The legacy `nexigon-rugix-ota` service and timer are
not installed.

No update is installed until the device property `dev.nexigon.ota.config` supplies
a Nexigon version path:

```json
{ "path": "REPOSITORY/nexigon-os/staging" }
```

Replace `REPOSITORY` with the path name or ID of the repository.

The selected package version must have `metadata.imageVersion` and contain one
bundle named `<system>.rugixb` for each target. Bundle assets can carry
`metadata.rugix.bundleHash`; when absent, Rugix Ctrl verifies the bundle's
signature instead. Nexigon Agent commits successful boots after connecting to
Nexigon Hub; an uncommitted update reboots back to the previous system after
the watchdog's 30-minute timeout.

## Staging Publication

The GitHub Actions workflow builds all release targets with
`params/staging.toml` and can publish the resulting images, update bundles,
hashes, SBOMs, and build information to `https://staging.nexigon.dev`.

Configure these repository settings:

- Variable `NEXIGON_STAGING_REPOSITORY`: destination repository name or ID.
  Leaving this unset disables staging publication.
- Variable `NEXIGON_STAGING_PACKAGE`: destination package name; defaults to
  `nexigon-os`.
- Secret `NEXIGON_STAGING_TOKEN`: token used by Nexigon CLI.

The organization token remains in a temporary CLI configuration on the GitHub
runner and is never embedded in an image or passed to a VM. Publication needs
repository view and asset permissions plus package view and version
permissions; creating the `nexigon-os` package on its first run additionally
needs package-management permission.

Each build receives a locked version tag. The newest build of a branch also
receives `latest-build-<branch>`, and the newest `main` build receives the
`staging` tag.

The publisher is idempotent for assets already attached to a build version. It
also checks that every target's embedded release version matches the Nexigon
version before uploading anything. The destination repository must have
working S3-compatible asset storage configured. Link it to every project whose
devices should be able to install these artifacts.

## Prototype Security Model

Nexigon OS uses Rugix bundle hashes for application and OS updates when they are
available. The staging publisher includes these hashes in asset metadata
received through the device's authenticated Nexigon connection. This verifies
download integrity, but is not an independent publisher signature: an account
or service able to replace both an artifact and its metadata remains trusted.
When hash metadata is absent, normal Rugix signing and configured trust roots
apply.

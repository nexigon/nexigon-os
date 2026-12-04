# Nexigon OS

> [!CAUTION]
> This is a prototype. **Do not use in production.** Layers, recipe
> parameters, and images may still change in incompatible ways.

Nexigon OS is a Debian-based operating system for devices managed with
[Nexigon](https://nexigon.cloud). Flash an image, pair the device with your
Nexigon project, and manage it from Nexigon Hub: deploy Docker Compose stacks
and [Rugix Apps](https://rugix.org), configure the network and firewall, and
install system updates with automatic rollback. Most devices run the official
images unchanged.

When the operating system itself must change, build a custom image on the same
layers. This repository is a [Rugix Bakery](https://rugix.org/docs/bakery/)
repository with the layers and recipes of Nexigon OS and project templates for
EFI systems and Raspberry Pi, including variants with Secure Boot and a
verified root filesystem:

```sh
./run-bakery init --template-repo https://github.com/nexigon/nexigon-os.git efi
```

The [Nexigon OS documentation](https://docs.nexigon.dev/os/) explains how to
install and pair devices, build custom images, and set up Secure Boot.

## Repository Layout

| Path                  | Content                                                                        |
| --------------------- | ------------------------------------------------------------------------------ |
| `layers/`             | Layers of Nexigon OS: `base`, the platform layers, and the Secure Boot layers. |
| `recipes/`            | Recipes that the layers run, such as `agent-config` for Nexigon Agent.         |
| `mixins/`             | The `dev-ssh` mixin for development images.                                    |
| `templates/`          | Project templates, registered in `rugix-templates.toml`.                       |
| `rugix-bakery.toml`   | The official systems.                                                          |
| `params/staging.toml` | Parameters with which the VM test pairs with Nexigon Hub staging.              |
| `scripts/`            | Build, release, publication, and test scripts.                                 |

## Development

Install [mise](https://mise.jdx.dev/) and Docker or Podman. ARM64 systems need
ARM64 emulation on x86 hosts.

| Command                                                    | Purpose                                                                            |
| ---------------------------------------------------------- | ---------------------------------------------------------------------------------- |
| `mise run build [<system>...]`                             | Build images and update bundles of the official systems into `build/`.             |
| `TEMPLATE=<template> mise run test:template`               | Build a template against this checkout, with fresh keys for Secure Boot templates. |
| `mise run test:vm`                                         | Boot `nexigon-os-efi-amd64-dev` and check its services and pairing endpoint.       |
| `mise run test:publisher`                                  | Check the staging and GitHub release publication scripts without publishing.       |
| `SYSTEM=<system> VERSION=<version> mise run build:release` | Build and compress a release image.                                                |
| `SYSTEM=<system> mise run release:collect`                 | Collect release artifacts into `dist/`.                                            |
| `mise run bakery -- <args>`                                | Run any Rugix Bakery command.                                                      |

Release builds require `xz` and `sudo`. `mise run test:vm` requires OpenSSH and
`jq`. To also test pairing against `https://staging.nexigon.dev`, set
`NEXIGON_CLI_CONFIG` to a Nexigon CLI configuration with an organization token
and `NEXIGON_STAGING_PROJECT_ID` to the destination project. The test then
issues a one-time pairing key, checks the integration reports of the device,
and deletes the device afterward. Set `NEXIGON_STAGING_KEEP_DEVICE=true` to keep
it, or pass an existing key in `NEXIGON_STAGING_PAIRING_KEY`.

## Releases

The GitHub Actions workflow builds the official systems and all templates. For
pushes to branches and tags, it publishes the images, update bundles, hashes,
SBOMs, and build information to `https://staging.nexigon.dev`. Tags also create
a GitHub release with these files.

Configure these repository settings for staging publication:

- Variable `NEXIGON_STAGING_REPOSITORY`: destination repository name or ID.
  Leaving it unset disables staging publication.
- Variable `NEXIGON_STAGING_PACKAGE`: destination package name; defaults to
  `nexigon-os`.
- Secret `NEXIGON_STAGING_TOKEN`: token used by Nexigon CLI.

The token stays in a temporary Nexigon CLI configuration on the runner and is
never embedded in an image. Publication needs repository view and asset
permissions plus package view and version permissions; creating the package on
the first run also needs package-management permission. The destination
repository needs S3-compatible asset storage and must be linked to every project
whose devices install these releases.

Each build receives a locked version tag. The newest build of a branch also
receives `latest-build-<branch>`, and the newest `main` build receives
`staging`. Before they upload anything, both publishers check that every
system's built-in version matches the release and that assets already
published under the release are identical to the local ones. A retry therefore
uploads only missing assets, and a release never mixes artifacts of different
builds. GitHub releases are created only after staging publication succeeded,
if it is configured. If publication fails, use **Re-run failed jobs**, which
reuses the artifacts of the run. Re-running all jobs builds new artifacts,
which the publishers reject for an existing release. Bundle assets carry their Rugix bundle hash in
`metadata.rugix.bundleHash`, which the official images use to verify downloads.

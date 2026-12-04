# Nexigon OS with Secure Boot for Raspberry Pi

This project builds a custom [Nexigon OS](https://docs.nexigon.dev/os/) image
for Raspberry Pi 4, Compute Module 4, and Pi 5, with signed boot, a verified
root filesystem, and signed system updates. The layer in `layers/device.toml`
builds on the `nexigon-os/rpi-secure-boot` layer, trusts the update root in
`keys/`, and runs the example recipe in `recipes/example/`.

Generate development keys once, then build the image and the signed update
bundle into `build/rpi/`. On an x86 host, this requires ARM64 emulation:

```sh
./generate-keys.sh
./run-bakery bake system rpi --release-version 1.0
```

Keep `keys/` for all builds: devices accept only images and updates signed with
the keys that they were set up with. Each device's bootloader must be
provisioned with `keys/boot.key` and enforce signed boot, which can require
irreversible changes to the device.
[Secure Boot on Raspberry Pi](https://docs.nexigon.dev/os/guides/secure-boot-rpi)
explains how to provision the bootloader and publish signed updates.

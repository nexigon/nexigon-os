# Nexigon OS for Raspberry Pi

This project builds a custom [Nexigon OS](https://docs.nexigon.dev/os/) image
for Raspberry Pi 4, Compute Module 4, and Pi 5. The layer in
`layers/device.toml` builds on the `nexigon-os/rpi` layer and runs the example
recipe in `recipes/example/`, which installs a package and a file. To include a
bootloader update for Raspberry Pi 4 and Compute Module 4 devices with old
firmware, use `nexigon-os/rpi4-firmware-update` as parent instead.

Build the image and its update bundle into `build/rpi/`. On an x86 host, this
requires ARM64 emulation:

```sh
./run-bakery bake system rpi --release-version 1.0
```

[Build a Custom Image](https://docs.nexigon.dev/os/guides/custom-image)
explains the project, how to change the configuration of Nexigon Agent, and how
to publish releases for devices.

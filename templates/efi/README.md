# Nexigon OS for EFI Systems

This project builds a custom [Nexigon OS](https://docs.nexigon.dev/os/) image
for 64-bit x86 or ARM systems with UEFI firmware. The layer in
`layers/device.toml` builds on the `nexigon-os/efi` layer and runs the example
recipe in `recipes/example/`, which installs a package and a file.

Build the image and its update bundle into `build/efi/`:

```sh
./run-bakery bake system efi --release-version 1.0
```

[Build a Custom Image](https://docs.nexigon.dev/os/guides/custom-image)
explains the project, how to change the configuration of Nexigon Agent, how to
test the image in a virtual machine, and how to publish releases for devices.

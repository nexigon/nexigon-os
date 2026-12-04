# Nexigon OS with Secure Boot for EFI Systems

This project builds a custom [Nexigon OS](https://docs.nexigon.dev/os/) image
for systems with UEFI firmware, with Secure Boot, a verified root filesystem,
and signed system updates. The layer in `layers/device.toml` builds on the
`nexigon-os/efi-secure-boot` layer, trusts the update root in `keys/`, and runs
the example recipe in `recipes/example/`.

Generate development keys once, then build the image and the signed update
bundle into `build/efi/`:

```sh
./generate-keys.sh
./run-bakery bake system efi --release-version 1.0
```

Keep `keys/` for all builds: devices accept only images and updates signed with
the keys that they were set up with. A device's firmware must trust
`keys/boot.cer` and enforce Secure Boot.
[Secure Boot on EFI](https://docs.nexigon.dev/os/guides/secure-boot-efi)
explains how to set up the firmware, test the image in a virtual machine, and
publish signed updates.

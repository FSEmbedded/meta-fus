# meta-fsup

The A/B update integration for the F&S distributions: RAUC system
configuration and bundles, the fs-updater library, client and service, the
health check and slot confirmation, the application slot and container,
the removable-medium door, the hawkBit client and the A/B partition layouts.

## Dependencies

All on branch `scarthgap`:

| Layer | Collection |
|---|---|
| poky `meta` | `core` |
| meta-openembedded `meta-oe` | `openembedded-layer` |
| meta-rauc | `rauc` |
| meta-fus `meta-fus-bsp` | `fus-bsp-release` |
| meta-fus `meta-fus-sdk` | `fus-sdk-release` |

## Activation

`tools/fus-setup-release.sh` adds this layer to `conf/bblayers.conf`, next to
`meta-fus-bsp` and `meta-fus-sdk`. The F&S distributions (`fus-imx-wayland`,
`fus-imx-xwayland`) load `conf/distro/include/fus-update-features.inc` from
here as soon as the layer is in the build; A/B then takes effect on every
machine that declares it (`fus-update-ab` in `MACHINE_FEATURES`).

Build switches, set in `local.conf`:

| Setting | Effect |
|---|---|
| default | A/B slots and the update framework |
| `FUS_UPDATE = "0"` | A/B slots without the update framework |
| `FUS_UPDATE_AB = "0"` | no A/B: the vendor partition layout, no update framework |

Without this layer the F&S distributions build only with
`FUS_UPDATE_AB = "0"`; any other setting stops the parse with a message.

## Bootloader environment block

A U-Boot update leaves the stored environment as it is. To bring variables to
devices in the field, `fus-bootloader-bundle` carries an optional block:

```
FUS_BOOTLOADER_ENV_FILE = "/path/outside/the/layer/bootloader-env.txt"
```

The file holds one `name=value` per line, applied in a single store by
`fw_setenv -s`. `name=` deletes a variable; blank lines and lines starting with
`#` are skipped. The build stops on any other line, and so does the install.
The rules:

- names only from `[A-Za-z0-9_-]`, each name once;
- at most 1022 bytes per line, comment lines included, the last line ends with a line feed, no CR or NUL;
- no `\` in a value: U-Boot drops it when it imports the environment;
- reserved names may be neither set nor deleted: every variable whose wrong
  value breaks both slots alike (A/B and update state, the boot flow and its
  update checks, load addresses, the serial console the recovery path needs),
  the MAC addresses, the serial number and the hook's own marker. The list
  is `is_env_denied` in `recipes-core/bundles/files/install-check`.
  `extra` stays free: `set_bootargs` appends it to the kernel command line.

The install checks the block, a clean read of the current environment, both
copies free of `.flags`, both boot partitions writable and 1 KiB left free in the smaller copy for
the variables U-Boot adds on boot; any of these fails the install before
U-Boot is written. After U-Boot is written and read back, the block is stored,
every line is read back, and `fus_env_block` is set to the block's SHA-256
last. If a step after the U-Boot write fails, U-Boot is new and the
environment old; installing the same bundle again repeats the block. The
journal names the variables set and deleted, never their values.

Back to the default environment: `env default -a; saveenv` at the U-Boot
prompt. Neither tool runs under a timeout: BusyBox in poky lacks `timeout`.

## Host tools and tests

`scripts/` holds the tools that build and check bundles without BitBake
(`fus-mk-fw-bundle.sh`, `fus-mk-app-bundle.sh`, `fus-verify-bundle.sh`) and
`fus-update-gen-certs.sh` for the signing material. `tests/` holds their
tests and the contract tests of the layer's shell code; each suite runs on
its own, without a build directory.

## Unsupported combinations

Other distributions, `poky` included: the bbappends here (os-release, rauc,
rauc-conf, rauc-hawkbit-updater) are not gated on a distribution. A custom
distribution must set systemd as the init manager and require
`conf/distro/include/fus-update-features.inc` itself.

## Maintainer

F&S Elektronik Systeme GmbH. Send patches and bug reports to the meta-fus
maintainers.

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

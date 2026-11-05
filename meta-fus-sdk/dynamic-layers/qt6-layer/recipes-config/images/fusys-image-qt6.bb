# Copyright (C) 2026 F&S Elektronik Systeme GmbH
# Released under the MIT license (see COPYING.MIT for the terms)

### WARNING:
###  FOR EVALUATION AND TESTING ONLY
###  Open root login, and a development keyring for update signatures, or
###  none (the build warns).
###  DO NOT USE in production or mission-critical environments — build a
###  product image on fusys-image-core and provision real credentials and a
###  real keyring instead.

DESCRIPTION = "F&S evaluation image with A/B update and QT6 support: the evaluation payload (graphics, \
multimedia, connectivity, diagnostics) on top of the hardened A/B base, plus the example \
application and the auto-update client. Read-only squashfs rootfs, writable /etc via overlayfs, \
persistent /data."
LICENSE = "MIT"

# the A/B base brings core-image, the read-only rootfs, overlayfs-etc and
# the update runtime floor; this recipe adds the evaluation payload.
require recipes-config/images/fusys-image-eval.bb

CORE_IMAGE_EXTRA_INSTALL += " \
    packagegroup-qt6-fsimx \
"

IMAGE_NAME_SUFFIX = "-qt6"


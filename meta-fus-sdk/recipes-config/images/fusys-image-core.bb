# Copyright (C) 2026 F&S Elektronik Systeme GmbH
# Released under the MIT license (see COPYING.MIT for the terms)

DESCRIPTION = "Minimal hardened RAUC A/B production base image. Builds on the bare core image plus \
the A/B machinery only — no evaluation tools, no debug-tweaks, no package management, no example \
application. Product images `require` this and add their own application. The \
build-wide hardening (security flags) comes with the distro."
LICENSE = "MIT"

# bare core image + the A/B machinery where A/B is in effect; elsewhere a
# plain core image with the machine's own layout. fus-update.bbclass
# enforces read-only-rootfs + overlayfs-etc and pulls the A/B runtime
# floor, with RAUC on top where the update framework is on. does not
# require the vendor evaluation image, so none of its payload comes along.
inherit core-image
# Plain inherit, not inherit_defer: the class must apply ahead of this
# recipe's body and of the images that require it.
inherit ${@bb.utils.contains('COMBINED_FEATURES', 'fus-update-ab', 'fus-update', '', d)}

IMAGE_LINGUAS = ""

# coexists with the evaluation image in one deploy: skip the fixed
# emmc-${MACHINE}.sysimg flash alias (it can belong to only one image).
# images built on this inherit the setting and re-enable it deliberately.
FUS_EMMC_SYSIMG_ALIAS = "0"

EXTRA_IMAGE_FEATURES:remove = "debug-tweaks"

CORE_IMAGE_EXTRA_INSTALL += " \
    auditd \
"

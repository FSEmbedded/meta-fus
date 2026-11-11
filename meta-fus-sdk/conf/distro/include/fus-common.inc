# Common settings for all F&S boards

DISTRO_NAME = "FUS i.MX Release Distro"

MKUBIFS_ARGS ??= "-m 2048 -e 126976 -c 2048"

# Remove image_types_fsl because there is a awk command which search after a
# point(.) in the devicetrees. But we have 2 points in the devicetree
# picocom1.2.dtb so the awk command find the first point, so the new name is
# picocom1 instead of picocom1.2. And thats why you get an error at compile
# time. Thats why we copy the image_types_fsl and rename it as image_types_fus
# and changed the line in the original file from
# "DTS_BASE_NAME=`basename ${DTS_FILE} | awk -F "." '{print $1}'`" to
# "DTS_BASE_NAME=`basename ${DTS_FILE} | awk -F ".dtb" '{print $1}'`"
# The Original file will be find in sources/meta-fsl-arm/classes/
# image_types_fsl.bbclass
IMAGE_CLASSES:remove = "image_types_fsl"
IMAGE_CLASSES += "image_types_fus"
IMAGE_NAME_SUFFIX ?= ""

CORE_IMAGE_EXTRA_INSTALL:append = " fs-startscript "

# Remove Kernel Image from rootfs
RRECOMMENDS:${KERNEL_PACKAGE_NAME}-base = ""

# This is necessary because there will be some debian packages created and
# these packages must be lower case. Basically we set CONFIG_LOCALVERSION to
# "-F+S". This appends the string "-F+S". Due to the string is upper case we
# need to set variable to convert it to lower case.
KERNEL_MODULE_PACKAGE_SUFFIX = "${@legitimize_package_name(d.getVar('KERNEL_VERSION'))}"

INHERIT:append ?= " image-buildinfo create-spdx cyclonedx-export"

# cyclonedx-export silently skips the unpatched-vulnerability export if the
# NVD database was never fetched; inherit_defer pulls in cve-check but not
# this dependency. Gate on the same switch, off by default.
do_populate_cyclonedx[depends] += "${@bb.utils.contains('CYCLONEDX_INCLUDE_UNPATCHED_VULNS', '1', 'cve-update-nvd2-native:do_unpack', '', d)}"

# do not use ptest for qtbase and qtdeclarative.
# set to 0 in local.conf to use
DISABLE_PTEST:pn-qtbase ??= "1"
DISABLE_PTEST:pn-qtdeclarative ??= "1"
DISABLE_PTEST:pn-qtlanguageserver ??= "1"
DISABLE_PTEST:pn-qtwayland ??= "1"

DISTRO_FEATURES:remove:pn-qtbase = "${@bb.utils.contains('DISABLE_PTEST:pn-qtbase', '1', 'ptest', '', d)}"
DISTRO_FEATURES:remove:pn-qtdeclarative = "${@bb.utils.contains('DISABLE_PTEST:pn-qtdeclarative', '1', 'ptest', '', d)}"
DISTRO_FEATURES:remove:pn-qtlanguageserver = "${@bb.utils.contains('DISABLE_PTEST:pn-qtlanguageserver', '1', 'ptest', '', d)}"
DISTRO_FEATURES:remove:pn-qtwayland = "${@bb.utils.contains('DISABLE_PTEST:pn-qtwayland', '1', 'ptest', '', d)}"

# From meta-imx/meta-imx-sdk/conf/distro/include/fsl-imx-base.inc
POKY_DEFAULT_DISTRO_FEATURES:remove = "${POKY_DEFAULT_DISTRO_FEATURES_IMX_REMOVE}"
POKY_DEFAULT_DISTRO_FEATURES_IMX_REMOVE             ?= "wayland"
POKY_DEFAULT_DISTRO_FEATURES_IMX_REMOVE:mx6-nxp-bsp ?= "wayland vulkan"
POKY_DEFAULT_DISTRO_FEATURES_IMX_REMOVE:mx7-nxp-bsp ?= "wayland vulkan"
DISTRO_FEATURES:remove = "pulseaudio"

include conf/distro/include/fus-cve-exclusions.inc

# SPDX_ORG = "F&S Elektronik Systeme GmbH (info@fs-net.de)"
SPDX_PRETTY ?= "1"
SPDX_INCLUDE_SOURCES ?= "0"
SPDX_ARCHIVE_SOURCES ?= "0"
SPDX_ARCHIVE_PACKAGED ?= "0"
SPDX_INCLUDE_COMPILED_SOURCES:pn-linux-fus-debug  ?= "1"

CYCLONEDX_SPEC_VERSION ?= "1.6"
# adding non-runtime packages is broken in meta-cyclonedx revision
# 372b152f94397b68dd9d9c4f5ee06b24c2c7fa1d, so keep runtime-only.
CYCLONEDX_RUNTIME_PACKAGES_ONLY ?= "1"
CYCLONEDX_EXTRA_RUNTIME_RECIPES:append = "u-boot-fus"
CYCLONEDX_EXTRA_RUNTIME_RECIPES:append:mx8-generic-bsp= " imx-atf optee-os"

# the class defaults to one shared export dir, so two images -- or one image
# for two machines -- built in the same TMPDIR collide on the bom/vex files.
# keep the export next to the image it describes: per machine and per image.
CYCLONEDX_EXPORT_DIR = "${DEPLOY_DIR_IMAGE}/cyclonedx-export/${IMAGE_BASENAME}"

# switch init manager to systemd; overlayfs.bbclass requires systemd.
DISTRO_FEATURES:append = " systemd"
VIRTUAL-RUNTIME_init_manager ?= "systemd"
DISTRO_FEATURES_BACKFILL_CONSIDERED += "sysvinit"

# Policy: the A/B update channel, which makes security updates deliverable
# over the support period. It comes with the update layer and is on by
# default; FUS_UPDATE_AB and FUS_UPDATE turn it off. Without the layer only
# FUS_UPDATE_AB = "0" parses, so a missing layer never yields an image without
# updates by accident. `require` so a wrong path fails the parse.
require ${@'conf/distro/include/fus-update-features.inc' \
    if 'fsup-release' in d.getVar('BBFILE_COLLECTIONS').split() \
    else '' if not bb.utils.to_boolean(d.getVar('FUS_UPDATE_AB'), True) \
        and not bb.utils.to_boolean(d.getVar('FUS_UPDATE'), False) \
    else bb.fatal('the update layer meta-fsup is not in the build: add it to conf/bblayers.conf (tools/fus-setup-release.sh does), or set FUS_UPDATE_AB = "0" (and no FUS_UPDATE = "1") in local.conf for a build without updates')}

# If image is activated, we need to install the package containing the signed
# Kernel and devicetrees
IMAGE_INSTALL:append = "${@bb.utils.contains('DISTRO_FEATURES', 'fus-image-signing', ' linux-fus-signed-images', '', d)}"

FS_KERNEL_HARDENING ??= "1"
FS_KERNEL_DEBUG ??= "0"

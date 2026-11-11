SUMMARY = "RAUC bundle carrying only the bootloader, for the F&S update standard image"

# shared bundle policy (version, verity format, signing, install hook).
require recipes-core/bundles/fus-bundle-common.inc

# the device's bootloader slot exists only with this flag (rauc-conf.bbappend).
REQUIRED_MACHINE_FEATURES = "fus-update-bootloader"

# u-boot filepaths, for unsigned and signed bootloader
filepath_unsigned = "Firmware/uboot-${UBOOT_CONFIG_BASENAME}.fs"
filepath_signed = "Signed_Images/u-boot-fus/uboot-${UBOOT_CONFIG_BASENAME}-signed.fs"

# type boot ships the deployed file unchanged; the install hook writes it.
RAUC_BUNDLE_SLOTS = "bootloader"
RAUC_SLOT_bootloader = "u-boot-fus"
RAUC_SLOT_bootloader[type] = "boot"
filepath = "${@bb.utils.contains('DISTRO_FEATURES', 'fus-image-signing', "${filepath_signed}", "${filepath_unsigned}", d)}"
RAUC_SLOT_bootloader[file] = "${filepath}"
RAUC_SLOT_bootloader[depends] = "u-boot-fus:do_deploy"
RAUC_SLOT_bootloader[hooks] = "install"

# the suffix lets fs-updater-lib route this bundle past slot staging; the
# hook's install-check stage accepts it only for a bootloader-only manifest.
RAUC_BUNDLE_COMPATIBLE:append = "-bootloader"
RAUC_BUNDLE_HOOKS[hooks] = "install-check"

# Optional U-Boot environment block: a file of name=value lines (see the
# meta-fsup README) that the install hook applies after U-Boot is written and
# read back. Outside the layer, like the signing material; empty = none.
FUS_BOOTLOADER_ENV_FILE ?= ""
RAUC_BUNDLE_EXTRA_FILES += "${@'fus-bootloader-env.txt' if d.getVar('FUS_BOOTLOADER_ENV_FILE') else ''}"
do_bootloader_env() {
    rm -f ${WORKDIR}/fus-bootloader-env.txt
    f="${FUS_BOOTLOADER_ENV_FILE}"
    [ -n "$f" ] || return 0
    [ -f "$f" ] || bbfatal "FUS_BOOTLOADER_ENV_FILE '$f' does not exist"
    cp "$f" ${WORKDIR}/fus-bootloader-env.txt
    why=$(sh ${WORKDIR}/install-check env-check ${WORKDIR}/fus-bootloader-env.txt 2>&1) ||
        bbfatal "FUS_BOOTLOADER_ENV_FILE '$f': $why"
}
do_bootloader_env[file-checksums] += "${@fus_file_checksums(d, 'FUS_BOOTLOADER_ENV_FILE')}"
addtask bootloader_env after do_template_install_hook before do_configure

# host-side contract test of the hook's bootloader branch; nothing test-related ships.
SRC_URI += "file://test-install-check-bootloader.sh"
do_test_install_hook() {
    sh ${WORKDIR}/test-install-check-bootloader.sh ${WORKDIR}/install-check
}
addtask test_install_hook after do_template_install_hook before do_configure

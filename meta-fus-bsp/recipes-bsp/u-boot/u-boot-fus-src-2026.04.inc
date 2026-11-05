# Use this to build from local source
#SRC_URI = "git://${DL_DIR}/u-boot-fus;branch=${SRCBRANCH};protocol=file"
SRC_URI = "git://github.com/FSEmbedded/u-boot-fus;branch=${SRCBRANCH};protocol=https"

SRCBRANCH = "uboot-fus-2026.04"
SRCREV = "34f2b0e102e4540f0925a912d605f6c77f21fb6e"

UBOOT_VERSION = "2026.04"

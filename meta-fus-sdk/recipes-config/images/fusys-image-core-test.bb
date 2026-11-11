# Copyright (C) 2026 F&S Elektronik Systeme GmbH
# Released under the MIT license (see COPYING.MIT for the terms)


require recipes-config/images/fusys-image-core.bb

IMAGE_FEATURES:append = " debug-tweaks"

update_issue() {

    local WARNING_TEXT="
----------------------------------------------------------
                 FOR TESTING PURPOSES ONLY
     This image is for testing only!
DO NOT USE in production or mission-critical environments!
----------------------------------------------------------
"
    echo -e "${WARNING_TEXT}" >> ${IMAGE_ROOTFS}${sysconfdir}/issue
    echo -e "${WARNING_TEXT}" >> ${IMAGE_ROOTFS}${sysconfdir}/issue.net

    bbwarn "$WARNING_TEXT"
    if ${@bb.utils.contains_any('CORE_IMAGE_EXTRA_INSTALL', 'openssh', 'true', 'false', d)}; then
        echo -e "Banner /etc/issue.net" >> ${IMAGE_ROOTFS}${sysconfdir}/ssh/sshd_config
    fi
}

ROOTFS_POSTPROCESS_COMMAND += "update_issue; "

CORE_IMAGE_EXTRA_INSTALL += " \
    lynis \
    openscap \
    scap-security-guide \
"

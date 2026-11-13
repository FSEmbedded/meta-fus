# Remove packages from default distro features that are considered unsecure.

DISTRO_FEATURES:remove = " \
    debuginfod \
    nfs \
    zeroconf \
"

# Add meta-security layer
DISTRO_FEATURES:append = " security"

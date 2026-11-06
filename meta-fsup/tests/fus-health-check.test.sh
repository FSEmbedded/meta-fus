#!/bin/sh
# fus-health-check.test.sh -- the health probe runner against a fake probe dir.
#
# Hardening tests for the gate: a probe that fails or cannot run must fail the
# run, so boot-complete.target is not reached and the slot is not marked good.
set -u

DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
# shellcheck disable=SC1091
. "${DIR}/fus-test-lib.sh"
fus_test_init
fail=0

FILES="${DIR}/../recipes-core/fus-health/files"
RUNNER="${FILES}/fus-health-check"
UNIT="${FILES}/fus-health-check.service"
LAYOUT="${DIR}/../conf/include/fus-update-layout.inc"
for f in "${RUNNER}" "${UNIT}" "${LAYOUT}"; do
    [ -f "${f}" ] || skip "layer file missing: ${f}"
done

mkdir -p "${TMP}/bin"
printf '#!/bin/sh\nexit 0\n' > "${TMP}/bin/logger"
chmod +x "${TMP}/bin/logger"
PATH="${TMP}/bin:${PATH}"
D="${TMP}/health.d"
export FUS_HEALTH_DIR="${D}"

fresh() { rm -rf "${D}" && mkdir -p "${D}"; }
probe() { # probe <name> <exit code> [mode]
    printf '#!/bin/sh\nexit %s\n' "$2" > "${D}/$1"
    chmod "${3:-755}" "${D}/$1"
}

rm -rf "${D}"
rc_is "missing dir passes (the package always creates it)" 0 sh "${RUNNER}"
fresh
rc_is "empty dir passes" 0 sh "${RUNNER}"
probe 10-a 0
rc_is "passing probe passes" 0 sh "${RUNNER}"
probe 20-b 3
rc_is "failing probe fails the run" 1 sh "${RUNNER}"
fresh
probe 10-a 0
probe 20-nox 0 644
rc_is "probe without the x bit fails the run" 1 sh "${RUNNER}"
fresh
probe 10-a 0
ln -s "${D}/nothere" "${D}/30-dangling"
rc_is "dangling link fails the run" 1 sh "${RUNNER}"

# The unit and the layer agree on the dir the probes are installed into.
has "unit passes the layer's dir" "Environment=FUS_HEALTH_DIR=@@HEALTH_DIR@@" "${UNIT}"
layer_dir=$(sed -n 's/^FUS_UPDATE_HEALTH_DIR *?= *"\(.*\)"$/\1/p' "${LAYOUT}")
has "runner default = layer default" "FUS_HEALTH_DIR:-${layer_dir}}" "${RUNNER}"

echo "---"
if [ "${fail}" = 0 ]; then echo "ALL PASS"; else echo "FAILURES"; fi
exit "${fail}"

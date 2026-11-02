#!/bin/sh
# Host-side contract test for the install-check hook: the bootloader branch of
# its slot-install stage with and without an environment block, its
# install-check and env-check stages. Nothing here ships to any image: it runs
# the hook against stub `fsimage` / `fw_printenv` / `fw_setenv` / `sysctl`
# binaries and asserts per case the exit code, which steps ran and the
# resulting environment.
# Usage: test-install-check-bootloader.sh <install-check>
set -u

HOOK=${1:?usage: $0 <path-to-install-check>}

tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT INT TERM

mkdir "$tmp/bin" "$tmp/mnt" "$tmp/hooktmp"
PATH="$tmp/bin:$PATH"
TMPDIR="$tmp/hooktmp"
RAUC_BUNDLE_MOUNT_POINT="$tmp/mnt"
RAUC_IMAGE_NAME=uboot.fs
RAUC_SLOT_NAME=bootloader.0
export PATH TMPDIR RAUC_BUNDLE_MOUNT_POINT RAUC_IMAGE_NAME RAUC_SLOT_NAME
IMG="$tmp/mnt/uboot.fs"

# mkimg <type> <descr>: a 64-byte image header (type field with a CRC in its
# last 4 bytes, like the real one) and a small payload.
mkimg() {
    {
        printf 'FSLX'; head -c 12 /dev/zero
        printf '%s' "$1"; head -c $((12 - ${#1})) /dev/zero; printf '\275\063\131\062'
        printf '%s' "$2"; head -c $((32 - ${#2})) /dev/zero
        printf 'AAAAAAAAAAAAAAAA'
    } > "$IMG"
}

# Stub fw_printenv: the file urs holds update_reboot_state, or FAIL; a full
# dump prints the file env, failing or warning as the file dumpmode says.
STUB=$tmp
export STUB
cat > "$tmp/bin/fw_printenv" <<'EOF'
#!/bin/sh
[ "$(cat "$STUB/urs")" = FAIL ] && exit 1
[ "${1:-}" = -n ] && { cat "$STUB/urs"; exit 0; }
case "$(cat "$STUB/dumpmode")" in
rc) exit 1 ;;
warn) echo "Cannot read environment, using default" >&2 ;;
warn-late) grep -q fw_setenv "$STUB/calls" && echo "Cannot read environment, using default" >&2 ;;
esac
cat "$STUB/env"
EOF
# Stub fw_setenv: applies -s <file> or one name/value pair to the file env the
# way libubootenv does (comments, blank and '='-less lines skipped, empty value
# deletes); the file setmode selects the failure.
cat > "$tmp/bin/fw_setenv" <<'EOF'
#!/bin/sh
echo fw_setenv >> "$STUB/calls"
case "$(cat "$STUB/setmode")" in
rc) echo "Error storing the env" >&2; exit 1 ;;
nowrite) [ "$1" = -s ] && exit 0 ;;
marker-rc) [ "$1" = -s ] || exit 1 ;;
marker-nowrite) [ "$1" = -s ] || exit 0 ;;
esac
if [ "$1" = -s ]; then src=$2; else src=$STUB/set.one; printf '%s=%s\n' "$1" "$2" > "$src"; fi
awk 'NR == FNR {
        e = index($0, "=")
        if ($0 == "" || $0 ~ /^#/ || e == 0) next
        n = substr($0, 1, e - 1); set[n] = substr($0, e + 1); order[++k] = n; next
    }
    { if (substr($0, 1, index($0, "=") - 1) in set) next; print }
    END { for (i = 1; i <= k; i++) if (set[order[i]] != "") print order[i] "=" set[order[i]] }' \
    "$src" "$STUB/env" > "$STUB/env.tmp" && mv "$STUB/env.tmp" "$STUB/env"
EOF

# Environment fixture: a redundant pair on two boot partitions, as rendered on
# eMMC, fake sysfs force_ro files, and the hook pointed at both.
mkdir "$tmp/dev" "$tmp/sys" "$tmp/sys/mmcblk2boot0" "$tmp/sys/mmcblk2boot1"
printf 'bootdelay=3\nold_var=gone\nupdate_reboot_state=0\n' > "$tmp/env.base"
sed -e "s|^FW_ENV_CONFIG=.*|FW_ENV_CONFIG=$tmp/fw_env.config|" \
    -e "s|^SYS_BLOCK=.*|SYS_BLOCK=$tmp/sys|" "$HOOK" > "$tmp/hook"
if [ "$(grep -c "^[A-Z_]*=$tmp/" "$tmp/hook")" -ne 2 ]; then
    echo "FAIL: hook paths not redirected"
    exit 1
fi
BLOCK="$tmp/mnt/fus-bootloader-env.txt"
env_config() { # env_config <offset> <size>
    printf '# rendered\n%s\t%s\t%s\t0x200\n%s\t%s\t%s\t0x200\n' \
        "$tmp/dev/mmcblk2boot0" "$1" "$2" "$tmp/dev/mmcblk2boot1" "$1" "$2" > "$tmp/fw_env.config"
}
env_reset() {
    rm -f "$BLOCK"
    cp "$tmp/env.base" "$tmp/env"
    echo ok > "$tmp/setmode"
    : > "$tmp/dumpmode"
    env_config 0x0 0x4000
    for d in mmcblk2boot0 mmcblk2boot1; do
        head -c 32768 /dev/zero > "$tmp/dev/$d"
        echo 0 > "$tmp/sys/$d/force_ro"
    done
}
env_reset

# Stub fsimage: logs each subcommand; the file mode selects the failure.
# Output lines are copied from a board run, including the load indentation.
cat > "$tmp/bin/fsimage" <<EOF
#!/bin/sh
echo "\$1" >> "$tmp/calls"
mode=\$(cat "$tmp/mode")
case "\$1" in
arch)
    [ "\$mode" = arch-fail ] && exit 1
    [ "\$mode" = arch-empty ] && exit 0
    echo fsimx8mm ;;
save)
    echo "Saving copy 1 to mmcblk2:"
    case "\$mode" in
    save-rc) echo "Saving U-Boot complete"; exit 1 ;;
    save-incomplete) echo "Saving U-Boot incomplete!" ;;
    *) echo "Saving U-Boot complete" ;;
    esac ;;
load)
    # load rewrites the header; model that with a zeroed one.
    { head -c 64 /dev/zero; tail -c +65 "$IMG"; } > "\$3"
    case "\$mode" in
    load-rc) echo "  Both copies are identical"; exit 1 ;;
    load-differ) echo "  Images differ" ;;
    load-mismatch) echo "  Both copies are identical"; printf B >> "\$3" ;;
    *) echo "  Both copies are identical" ;;
    esac ;;
esac
exit 0
EOF
# Stub sysctl logs into the same call list, so the cache drop is asserted to
# sit between save and load and never reaches the build host; sync is inert.
cat > "$tmp/bin/sysctl" <<EOF
#!/bin/sh
echo sysctl >> "$tmp/calls"
[ "\$(cat "$tmp/mode")" != drop-fail ]
EOF
printf '#!/bin/sh\n' > "$tmp/bin/sync"
chmod 0755 "$tmp/bin/fw_printenv" "$tmp/bin/fw_setenv" "$tmp/bin/fsimage" \
    "$tmp/bin/sysctl" "$tmp/bin/sync"

# env_check <unchanged|applied|not-applied>: the environment after a case.
env_check() {
    case "$1" in
    unchanged) cmp -s "$tmp/env" "$tmp/env.base" || echo "  environment changed" ;;
    not-applied)
        ! grep -q '^fus_env_block=' "$tmp/env" || echo "  marker set"
        tail -n 1 "$tmp/stderr" | grep -q 'environment block NOT applied' ||
            echo "  no one-line verdict"
        ;;
    applied)
        sum=$(sha256sum "$BLOCK" | awk '{ print $1 }')
        grep -qx "fus_env_block=$sum" "$tmp/env" || echo "  marker missing"
        while IFS= read -r l; do
            case "$l" in '' | '#'*) continue ;; esac
            if [ -n "${l#*=}" ]; then
                grep -qxF -e "$l" "$tmp/env" || echo "  '$l' not set"
            elif grep -q "^${l%%=*}=" "$tmp/env"; then
                echo "  '${l%%=*}' not deleted"
            fi
        done < "$BLOCK"
        ;;
    esac
}

fails=0
run_case() {
    # run_case <name> <slot-class> <urs> <fsimage-mode> <expect-rc> <expect-calls> [env-state]
    name=$1
    : > "$tmp/calls"
    printf '%s\n' "$3" > "$tmp/urs"
    printf '%s\n' "$4" > "$tmp/mode"
    RAUC_SLOT_CLASS=$2 sh "$tmp/hook" slot-install >/dev/null 2>"$tmp/stderr"
    rc=$?
    calls=$(tr '\n' ' ' < "$tmp/calls")
    ok=1
    [ "$rc" -eq "$5" ] || { echo "  exit code $rc, expected $5"; ok=0; }
    [ "${calls% }" = "$6" ] || { echo "  calls [${calls% }], expected [$6]"; ok=0; }
    [ -z "$(ls -A "$tmp/hooktmp")" ] || { echo "  read-back temp dir left behind"; ok=0; }
    why=$(env_check "${7:-unchanged}")
    [ -z "$why" ] || { echo "$why"; ok=0; }
    env_reset
    if [ "$ok" -eq 1 ]; then
        echo "PASS: $name"
    else
        echo "FAIL: $name"; sed 's/^/  | /' "$tmp/stderr"
        fails=$((fails + 1))
    fi
}

mkimg U-BOOT fsimx8mm
run_case "write and read-back succeed"    bootloader 0    ok              0 "arch save sysctl load"
run_case "empty reboot state rejected"    bootloader ''   ok              1 ""
run_case "update in progress rejected"    bootloader 2    ok              1 ""
run_case "unreadable env rejected"        bootloader FAIL ok              1 ""
run_case "save exit code non-zero fails"  bootloader 0    save-rc         1 "arch save"
run_case "save success line missing"      bootloader 0    save-incomplete 1 "arch save"
run_case "cache drop failure fails"       bootloader 0    drop-fail       1 "arch save sysctl"
run_case "load exit code non-zero fails"  bootloader 0    load-rc         1 "arch save sysctl load"
run_case "differing copies fail"          bootloader 0    load-differ     1 "arch save sysctl load"
run_case "read-back payload mismatch"     bootloader 0    load-mismatch   1 "arch save sysctl load"
run_case "other slot class skips fsimage" appfs      0    ok              1 ""
mkimg NBOOT fsimx8mm
run_case "NBoot image never written"      bootloader 0    ok              1 "arch"
mkimg "$(printf 'U-BOOT\nX')" fsimx8mm
run_case "LF cannot cut the type field"   bootloader 0    ok              1 "arch"
mkimg U-BOOT "$(printf 'fsimx8mm\nX')"
run_case "LF cannot cut the board name"   bootloader 0    ok              1 "arch"
mkimg U-BOOT fsimx8mp
run_case "image for other board rejected" bootloader 0    ok              1 "arch"
mkimg U-BOOT ''
run_case "arch failure rejected"          bootloader 0    arch-fail       1 "arch"
run_case "empty arch rejected"            bootloader 0    arch-empty      1 "arch"

# Environment block. Every rejection before the U-Boot write leaves the calls at
# "arch" and the environment as it was; knobs set before a case last for it only.
env_case() {
    # env_case <name> <block, printf %b> <expect-rc> <expect-calls> [env-state] [fsimage-mode]
    printf '%b' "$2" > "$BLOCK"
    run_case "$1" bootloader 0 "${6:-ok}" "$3" "$4" "${5:-unchanged}"
}
mkimg U-BOOT fsimx8mm
W="arch save sysctl load"
A="$W fw_setenv fw_setenv"
X=$(head -c 1020 /dev/zero | tr '\000' x)
env_case "block applied, marker after" \
    '# c\n\nfus_a=1\nfus_b=x=y z\nextra=quiet\nold_var=\nnone=\n' 0 "$A" applied
env_case "1022-byte line accepted"        "a=$X\n"            0 "$A" applied
env_case "1023-byte line rejected"        "a=${X}x\n"         1 arch
env_case "long comment cannot hide a line" "a=1\n#${X}xxBOOT_ORDER=A\n" 1 arch
env_case "line without = rejected"        'a=1\nfoo\n'        1 arch
env_case "empty name rejected"            '=1\n'              1 arch
env_case "space in name rejected"         'a b=1\n'           1 arch
env_case "tab in name rejected"           'a\tb=1\n'          1 arch
env_case "dot name rejected"              '.flags=a:sr\n'     1 arch
env_case "hash in name rejected"          'serial#=1\n'       1 arch
env_case "non-ASCII name rejected"        '\0303\0244=1\n'    1 arch
env_case "CRLF rejected"                  'a=1\r\n'           1 arch
env_case "leading NUL rejected"           '\0000a=1\n'        1 arch
env_case "NUL inside a line rejected"     'a=1\0000b=2\n'     1 arch
env_case "missing last LF rejected"       'a=1\nb=2'          1 arch
env_case "duplicate name rejected"        'a=1\na=2\n'        1 arch
env_case "backslash in value rejected"    'a=x\\y\n'          1 arch
env_case "block without variable"         '# only\n\n'        1 arch
for v in 'BOOT_ORDER=A B' update_reboot_state= application=B 'bootcmd=run x' bootdelay=0 \
    bootfile=Image stdout=null ethaddr= eth1addr=00:11:22:33:44:55 bootcmd_mmc=x \
    bsp_bootcmd=x scan_dev_for_boot=x fus_env_block=0 fus_env_block_x=1 console=ttymxc0 \
    baudrate=9600 sercon=x initrd_addr=0 installcheck=x updatedev=x mtdids=x; do
    env_case "reserved ${v%%=*} rejected" "fus_a=1\n$v\n" 1 arch
done
printf 'a=1\n' > "$tmp/good.txt"
ln -s "$tmp/good.txt" "$BLOCK"
run_case "symlinked block rejected"       bootloader 0 ok 1 arch
printf 'a=1\n' > "$BLOCK"
run_case "update in flight, block kept"   bootloader 2 ok 1 ""
printf 'a=1\n' > "$BLOCK"
RAUC_BUNDLE_MOUNT_POINT=
run_case "empty mount point fails early"  bootloader 0 ok 1 ""
RAUC_BUNDLE_MOUNT_POINT="$tmp/mnt"
echo warn > "$tmp/dumpmode"
env_case "default env warning rejected"   'a=1\n'             1 arch
echo rc > "$tmp/dumpmode"
env_case "unreadable env dump rejected"   'a=1\n'             1 arch
{ printf 'bootdelay=3\000.flags=BOOT_ORDER:sr\000'; head -c 32768 /dev/zero; } \
    > "$tmp/dev/mmcblk2boot1"
env_case ".flags in a copy rejected"      'a=1\n'             1 arch
echo 1 > "$tmp/sys/mmcblk2boot0/force_ro"
env_case "locked boot0 rejected"          'a=1\n'             1 arch
echo 1 > "$tmp/sys/mmcblk2boot1/force_ro"
env_case "locked boot1 rejected"          'a=1\n'             1 arch
rm "$tmp/sys/mmcblk2boot1/force_ro"
env_case "unknown lock state rejected"    'a=1\n'             1 arch
rm "$tmp/dev/mmcblk2boot1"
env_case "missing env device rejected"    'a=1\n'             1 arch
env_config 0x100 0x4000
env_case "unaligned env rejected"         'a=1\n'             1 arch
: > "$tmp/fw_env.config"
env_case "no env device rejected"         'a=1\n'             1 arch
env_config 0x0 0x1000
env_case "block beyond the reserve"       "a=$X\nb=$X\nc=$X\n" 1 arch
printf '%s\t0x0\t0x4000\n%s\t0x0\t0x1000\n' "$tmp/dev/mmcblk2boot0" "$tmp/dev/mmcblk2boot1" \
    > "$tmp/fw_env.config"
env_case "smaller second copy decides"    "a=$X\nb=$X\nc=$X\n" 1 arch
env_case "block fits both copies"         "a=$X\nb=$X\nc=$X\n" 0 "$A" applied
env_case "U-Boot write failure, env kept" 'a=1\n'             1 "arch save" unchanged save-rc
echo rc > "$tmp/setmode"
env_case "store failure reported"         'a=1\n'             1 "$W fw_setenv" not-applied
echo nowrite > "$tmp/setmode"
env_case "silent no-write caught"         'a=1\n'             1 "$W fw_setenv" not-applied
echo nowrite > "$tmp/setmode"
env_case "silent no-delete caught"        'old_var=\n'        1 "$W fw_setenv" not-applied
echo warn-late > "$tmp/dumpmode"
env_case "warning after the store caught" 'a=1\n'             1 "$W fw_setenv" not-applied
echo marker-rc > "$tmp/setmode"
env_case "marker store failure reported"  'a=1\n'             1 "$A" not-applied
echo marker-nowrite > "$tmp/setmode"
env_case "marker read-back required"      'a=1\n'             1 "$A" not-applied

# The install-check stage runs the way RAUC starts it: by path from the
# bundle root, so the hook finds manifest.raucm next to itself.
mkdir "$tmp/bundle"
cp "$HOOK" "$tmp/bundle/install-check"
check_case() {
    # check_case <name> <system-compatible> <manifest-compatible> <image-sections> <expect-rc> [raw-section]
    printf '[update]\ncompatible=%s\n' "$3" > "$tmp/bundle/manifest.raucm"
    for s in $4; do printf '\n[image.%s]\nfilename=x\n' "$s"; done >> "$tmp/bundle/manifest.raucm"
    [ -z "${6:-}" ] || printf '\n%b\nfilename=x\n' "$6" >> "$tmp/bundle/manifest.raucm"
    RAUC_SYSTEM_COMPATIBLE=$2 RAUC_MF_COMPATIBLE=$3 \
        sh "$tmp/bundle/install-check" install-check >/dev/null 2>"$tmp/stderr"
    rc=$?
    # RAUC reports only the last stderr line, so the verdict must fit on one.
    if [ "$rc" -eq "$5" ] && [ "$(wc -l < "$tmp/stderr")" -le 1 ]; then
        echo "PASS: $1"
    else
        echo "FAIL: $1"; echo "  exit code $rc, expected $5, stderr on one line"; sed 's/^/  | /' "$tmp/stderr"
        fails=$((fails + 1))
    fi
}

S=fus-update-fsimx8mm
check_case "bootloader-only bundle accepted"   "$S" "$S-bootloader"    bootloader          0
check_case "bootloader bundle writing more"    "$S" "$S-bootloader"    "bootloader rootfs" 10
check_case "bootloader suffix without image"   "$S" "$S-bootloader"    ""                  10
check_case "app bundle accepted"               "$S" "$S-appfs"         appfs               0
check_case "unsuffixed compatible rejected"    "$S" "$S"               bootloader          10
check_case "other system's bootloader bundle"  "$S" "other-bootloader" bootloader          10
check_case "empty system compatible rejected"  ""   "-bootloader"      bootloader          10
check_case "stock bundle sections accepted"    "$S" "$S-bootloader"    bootloader          0  '[bundle]\nformat=verity\n\n[hooks]\nhooks=install-check;'
check_case "indented image header"             "$S" "$S-bootloader"    bootloader          10 ' \t[image.rootfs]'
check_case "CR-terminated image header"        "$S" "$S-bootloader"    bootloader          10 '[image.rootfs]\r'
check_case "custom handler section"            "$S" "$S-bootloader"    bootloader          10 '[handler]'

# env-check is the build-time gate on the same rules.
stage_case() { # stage_case <name> <file> <expect-rc> [stderr-regex]
    sh "$HOOK" env-check "$2" >/dev/null 2>"$tmp/stderr"
    rc=$?
    if [ "$rc" -eq "$3" ] && [ "$(wc -l < "$tmp/stderr")" -le 1 ] &&
        { [ -z "${4:-}" ] || grep -q -e "$4" "$tmp/stderr"; }; then
        echo "PASS: $1"
    else
        echo "FAIL: $1"; echo "  exit code $rc, expected $3"; sed 's/^/  | /' "$tmp/stderr"
        fails=$((fails + 1))
    fi
}
printf 'BOOT_ORDER=A B\n' > "$tmp/bad.txt"
stage_case "env-check accepts a valid block"   "$tmp/good.txt"  0
stage_case "env-check rejects a reserved name" "$tmp/bad.txt"   1
stage_case "env-check rejects a missing file"  "$tmp/none.txt"  1
printf 'a b=x\\y\n' > "$tmp/two.txt"
stage_case "env-check names the first fault"   "$tmp/two.txt"   1 "name 'a b'"

if [ "$fails" -ne 0 ]; then
    echo "install-check bootloader contract test: $fails case(s) FAILED"
    exit 1
fi
echo "install-check bootloader contract test: all cases passed"

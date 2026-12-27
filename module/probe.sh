#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Exact device, firmware and original driver checks for the Houji port.
export PATH=/system/bin:/vendor/bin
export LC_ALL=C

fail() { printf '%s\n' "$*" >&2; exit 2; }

[ "$#" = 1 ] && [ "$1" = --check ] || fail 'Usage: probe.sh --check'
[ "$(id -u)" = 0 ] || fail 'Root is required.'
[ "$(getprop ro.product.device)" = houji ] &&
    [ "$(getprop ro.product.model)" = 23127PN0CC ] &&
    [ "$(getprop ro.build.version.sdk)" = 36 ] &&
    [ "$(getprop ro.build.version.incremental)" = OS3.0.302.0.WNCCNXM ] &&
    [ "$(getprop ro.mi.xms.version.incremental)" = C06 ] &&
    [ "$(uname -r)" = 6.1.138-android14-11-g0c3d559bcd85-ab14529422 ] ||
    fail 'Expected Xiaomi 14 houji, Android 16, HyperOS C06 and the supported kernel.'
case "$(magisk -v)" in
    R6687BB53-kitsune|R6687BB53-kitsune:*) ;;
    *) fail 'This module requires Kitsune Mask R6687BB53-kitsune.' ;;
esac
[ "$(magisk -V)" = 27001 ] &&
    [ "$(cat /proc/sys/kernel/modules_disabled)" = 0 ] &&
    [ -x /vendor/bin/iw ] && [ -x /data/adb/magisk/busybox ] ||
    fail 'Kitsune 27001 or a required WLAN operation is unavailable.'
ko=/vendor_dlkm/lib/modules/qca_cld3_kiwi_v2.ko
ini=/vendor/etc/wifi/kiwi_v2/WCNSS_qcom_cfg.ini
[ "$(readlink -f /vendor/lib/modules/qca_cld3_kiwi_v2.ko)" = "$ko" ] ||
    fail 'Unexpected WLAN module path.'
printf '%s\n' \
    "ba73ef9cef7edb439d2ee6416d9d6ad55327292a680e2362523f3b05634c3b90  $ko" \
    "c675c32b4f0e6cb6379c801297bc8cffc835ce07c9ac3155645844e4d4b3b8d5  $ini" |
    sha256sum -c - >/dev/null || fail 'The original WLAN module or configuration hash differs.'
grep -Eq '^gCountryCodePriority[[:space:]]*=[[:space:]]*1[[:space:]]*$' "$ini" ||
    fail 'The original configuration does not use the driver country code.'
for options in /vendor/lib/modules/modules.options /vendor_dlkm/lib/modules/modules.options; do
    if [ -f "$options" ] && grep -Eiq '^[^#]*qca.cld3.kiwi.v2' "$options"; then
        fail 'An existing driver option prevents a verified stock rollback.'
    fi
done
echo 'Verified Xiaomi 14 houji C06 / Kitsune 27001 / original WLAN driver.'

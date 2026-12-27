# SPDX-License-Identifier: GPL-3.0-only
[ "$BOOTMODE" = true ] || abort "! Install from running Android with Kitsune Mask."
[ "${KSU:-false}" != true ] || abort "! This package targets Kitsune Mask 27001."
[ "$MAGISK_VER_CODE" = 27001 ] && [ "$MAGISK_VER" = R6687BB53-kitsune ] ||
    abort "! Installer version mismatch. Expected R6687BB53-kitsune (27001)."

ui_print "- Verifying the device, firmware and original WLAN files"
if ! result=$(/system/bin/sh "$MODPATH/probe.sh" --check 2>&1); then
    abort "! $result"
fi
ui_print "- $result"

if ! (
    umask 077
    cd "$MODPATH" || exit 1
    mkdir baseline || exit 1
    cd baseline || exit 1
    for name in kiwi_v2 qca6750; do
        src="/vendor/etc/wifi/$name/WCNSS_qcom_cfg.ini"
        /system/bin/sha256sum "$src" >> vendor-config.sha256 || exit 1
        cp "$src" "$name.ini" || exit 1
        /system/bin/cmp -s "$src" "$name.ini" || exit 1
    done
    /system/bin/sha256sum -c vendor-config.sha256 >/dev/null || exit 1
    /system/bin/sha256sum kiwi_v2.ini qca6750.ini > copies.sha256 || exit 1
    /system/bin/sha256sum -c copies.sha256 >/dev/null || exit 1
    /system/bin/sha256sum /vendor_dlkm/lib/modules/qca_cld3_kiwi_v2.ko > driver.sha256
); then
    abort "! Could not preserve and verify the WLAN baseline."
fi

for script in action.sh service.sh six-mode.sh probe.sh; do
    set_perm "$MODPATH/$script" 0 0 0755 || abort "! Cannot set permissions for $script."
done
if ! (
    umask 077
    current=$(cat /data/adb/modules/fabhotspot_houji_v030/six.preference 2>/dev/null) || current=off
    [ "$current" = on ] || current=off
    printf '%s\n' "$current" > "$MODPATH/six.preference"
); then
    abort "! Cannot initialize the 6 GHz setting."
fi
ui_print "- Install the companion APK and enable it in the LSPosed System Framework scope."
ui_print "- A fresh installation uses stock Wi-Fi until you turn on 6 GHz in the App."

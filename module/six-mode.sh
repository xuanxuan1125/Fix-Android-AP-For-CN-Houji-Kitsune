#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Opt-in runtime port of Batten1226's US argument for the original Xiaomi 14 driver.
set -o pipefail
export PATH=/system/bin:/vendor/bin
export LC_ALL=C
umask 077

module_dir=${0%/*}
driver=qca_cld3_kiwi_v2
ko=/vendor_dlkm/lib/modules/qca_cld3_kiwi_v2.ko
sys=/sys/module/$driver
iw=/vendor/bin/iw
property=debug.fabhotspot.houji.six
preference="$module_dir/six.preference"
receipt="$module_dir/six-hook.ready"
owner="$module_dir/six-mode.owner"
failure="$module_dir/six-mode.error"
startup_attempt="$module_dir/six-boot.attempt"
operation=${1:-status}

read_pref() {
    if [ "$(cat "$preference" 2>/dev/null)" = on ]; then echo on; else echo off; fi
}

emit() {
    printf 'PREFERENCE=%s\nSTATE=%s\nDETAIL=%s\n' "$(read_pref)" "$1" "$2"
}

put() {
    printf '%s\n' "$2" > "$1.$$" && mv -f "$1.$$" "$1"
}

uptime_seconds() {
    local elapsed remainder
    read -r elapsed remainder < /proc/uptime || return 1
    printf '%s\n' "${elapsed%%.*}"
}

country_arg() { cat "$sys/parameters/country_code" 2>/dev/null; }

is_stock() {
    [ "$(cat "$sys/initstate" 2>/dev/null)" = live ] || return 1
    local arg
    arg=$(country_arg) || return 1
    [ "$arg" = '(null)' ] || [ -z "$arg" ]
}
is_us() {
    [ "$(cat "$sys/initstate" 2>/dev/null)" = live ] && [ "$(country_arg)" = US ]
}
owns_driver() { [ "$(cat "$owner" 2>/dev/null)" = "$boot" ]; }

set_gate() {
    setprop "$property" "$1" && [ "$(getprop "$property")" = "$1" ]
}

current_phy() {
    local device phy
    for device in /sys/class/ieee80211/phy*/device; do
        [ "$(cat "$device/vendor" 2>/dev/null)" = 0x17cb ] || continue
        [ "$(cat "$device/device" 2>/dev/null)" = 0x1107 ] || continue
        phy=${device%/device}
        printf '%s\n' "${phy##*/}"
        return
    done
    return 1
}

client_channels() {
    local phy reg enabled
    phy=$(current_phy) || return 1
    reg=$(timeout 4 "$iw" reg get 2>/dev/null) || return 1
    printf '%s\n' "$reg" | awk -v label="phy#${phy#phy}" '
        $1 ~ /^phy#[0-9]+$/ { selected = ($1 == label) }
        selected && $1 == "country" && $2 == "US:" { found = 1 }
        END { exit !found }
    ' || return 1
    [ "$(timeout 4 cmd wifi get-country-code 2>/dev/null)" = 'Wifi Country Code = US' ] ||
        return 1

    # Passive client discovery may use no-IR channels. Only disabled channels are excluded.
    enabled=$(timeout 4 "$iw" phy "$phy" info 2>/dev/null | awk '
        $1 == "*" && $2 >= 5925 && $2 <= 7125 && $3 == "MHz" && $0 !~ /disabled/ { print $2 }
    ') || return 1
    [ -n "$enabled" ] || return 1
    timeout 4 cmd wifi get-allowed-channel -b 8 2>/dev/null | ENABLED="$enabled" awk '
        BEGIN {
            n = split(ENVIRON["ENABLED"], frequencies, /[[:space:]]+/)
            for (i = 1; i <= n; i++) enabled[frequencies[i]] = 1
        }
        /^Allowed ch in / {
            client = ($0 ~ /^Allowed ch in (STA mode|all modes):/)
            sub(/^.*:/, "")
        }
        client { for (i = 1; i <= NF; i++) if ($i in enabled && !counted[$i]++) count++ }
        END { if (count > 0) print count; else exit 1 }
    '
}

hook_identity() {
    local pid
    pid=$(pidof system_server) || return 1
    case "$pid" in ''|*[!0-9]*) return 1 ;; esac
    printf '%s %s\n' "$boot" "$pid"
}

hook_ready() {
    local identity
    identity=$(hook_identity) || return 1
    [ "$(cat "$receipt" 2>/dev/null)" = "$identity" ] && return 0
    timeout 4 logcat -d --pid="${identity##* }" -s FabHotspotHoujiSix:I 2>/dev/null |
        awk '/6 GHz country hook attached/ { found = 1 } END { exit !found }' || return 1
    [ "$(hook_identity)" = "$identity" ] || return 1
    put "$receipt" "$identity"
}

radio_state() {
    timeout 4 cmd wifi status 2>/dev/null | awk '
        /^Wifi is (enabled|disabled)$/ { print $3; count++ }
        END { if (count != 1) exit 1 }
    '
}

ap_idle() {
    local registered links
    registered=$(timeout 4 service check android.hardware.wifi.hostapd.IHostapd/default 2>/dev/null) ||
        return 1
    [ "$registered" = 'Service android.hardware.wifi.hostapd.IHostapd/default: not found' ] ||
        return 1
    [ "$(getprop init.svc.hostapd)" != running ] || return 1
    links=$(timeout 4 "$iw" dev 2>/dev/null) || return 1
    ! printf '%s\n' "$links" | grep -Eq '^[[:space:]]*type[[:space:]]+AP([[:space:]]|$)'
}

set_radio() {
    local now deadline
    [ "$(radio_state)" = "$1" ] && return 0
    timeout 6 cmd wifi set-wifi-enabled "$1" >/dev/null 2>&1 || return 1
    now=$(uptime_seconds) || return 1
    deadline=$((now + 10))
    while now=$(uptime_seconds) && [ "$now" -lt "$deadline" ]; do
        [ "$(radio_state)" = "$1" ] && return 0
        sleep 1
    done
    return 1
}

no_country_override() {
    local override
    override=$(timeout 8 dumpsys -t 6 wifi 2>/dev/null | awk '
        /^[[:space:]]*mOverrideCountryCode:/ { print $2; count++ }
        END { if (count != 1) exit 1 }
    ') || return 1
    [ "$override" = null ]
}

unload() {
    [ -d "$sys" ] || return 0
    [ "$(radio_state)" = disabled ] && ap_idle &&
        [ "$(cat "$sys/refcnt" 2>/dev/null)" = 0 ] || return 1
    timeout 12 /system/bin/rmmod "$driver" && [ ! -d "$sys" ]
}

restore_stock() {
    set_gate '' || return 1
    if ! is_stock; then
        [ "$(radio_state)" = disabled ] && ap_idle && unload || return 1
        timeout 12 /system/bin/insmod "$ko" || return 1
        is_stock || return 1
    fi
    rm -f "$owner"
}

record_error() {
    put "$failure" "$boot $1" || :
    emit error "$1"
    exit 2
}

show_status() {
    local detail count
    detail=$(cat "$failure" 2>/dev/null)
    case "$detail" in "$boot "*) emit error "${detail#* }"; return ;; esac
    if [ "$(read_pref)" = off ]; then
        if is_stock && [ "$(getprop "$property")" != active ]; then
            emit stock '正在使用原厂 WLAN 驱动。'
        else
            emit error '原厂状态未确认。可重试关闭，或重启以恢复原厂驱动。'
        fi
    elif owns_driver && is_us && [ "$(getprop "$property")" = active ] && hook_ready; then
        if [ "$(radio_state)" = disabled ]; then
            emit pending '驱动已准备好，Wi-Fi 开关仍处于关闭状态。'
        elif count=$(client_channels); then
            emit active "系统和 WLAN 驱动均为 US，已报告 $count 个 6 GHz 客户端信道。"
        else
            emit pending '驱动已准备好，正在等待系统和 6 GHz 信道。'
        fi
    else
        emit pending '正在等待本次开机的 LSPosed 或空闲的 Wi-Fi。'
    fi
}

prior_radio=
radio_changed=0
driver_changed=0
recover() {
    local reason="$1"
    trap - HUP INT TERM
    if [ "$driver_changed" = 1 ]; then
        set_gate '' || :
        if ! is_stock && [ "$(radio_state)" != disabled ]; then
            ap_idle && set_radio disabled ||
                record_error "$reason 驱动状态未确认，请重启恢复。"
        fi
        restore_stock ||
            record_error "$reason 原厂驱动回退未确认，请保持 Wi-Fi 关闭并重启。"
    fi
    if [ "$radio_changed" = 1 ] && ! set_radio "$prior_radio"; then
        record_error "$reason 未能恢复先前的 Wi-Fi 开关状态。"
    fi
    record_error "$reason"
}

apply_pref() {
    local want="$1"
    rm -f "$failure" || record_error '无法清理上次切换结果。'
    if [ "$want" = off ] && is_stock && [ "$(getprop "$property")" != active ]; then
        show_status
        return
    fi
    timeout 8 /system/bin/sh "$module_dir/probe.sh" --check >/dev/null 2>&1 ||
        record_error '系统版本、驱动路径或原厂文件校验与支持的版本不符。'
    [ "$(getprop sys.boot_completed)" = 1 ] || {
        emit pending 'Android 尚未完成开机。'
        return
    }
    if [ "$want" = on ]; then
        hook_ready || {
            emit pending '请在 LSPosed 中启用 App，勾选系统框架并重启。'
            return
        }
        if owns_driver && is_us && [ "$(getprop "$property")" = active ]; then
            show_status
            return
        fi
        is_stock && [ "$(getprop "$property")" != active ] ||
            record_error '未检测到原厂驱动状态。请先恢复原厂或重启。'
        no_country_override || record_error '系统已有国码覆盖，或无法确认覆盖状态。'
    elif ! owns_driver; then
        record_error '该驱动状态由其他版本设置。请重启恢复原厂驱动。'
    fi
    ap_idle || record_error '热点服务忙或状态不明，请结束热点后重试。'
    prior_radio=$(radio_state) || record_error '无法读取当前 Wi-Fi 开关状态。'
    trap 'recover "切换中断。"' HUP INT TERM
    if [ "$prior_radio" = enabled ]; then
        radio_changed=1
        set_radio disabled || recover 'Wi-Fi 未能关闭。'
    fi
    ap_idle || recover '热点服务未进入空闲状态。'
    if [ "$want" = on ]; then
        set_gate '' || recover '无法初始化框架开关。'
        put "$owner" "$boot" || recover '无法记录驱动切换。'
        driver_changed=1
        unload || recover '原厂 WLAN 驱动仍在使用或拒绝卸载。'
        timeout 12 /system/bin/insmod "$ko" country_code=US ||
            recover '原厂 WLAN 驱动未接受 US 参数。'
        is_us && hook_ready || recover '无法验证 US 驱动或本次开机的框架 Hook。'
        set_gate active || recover '无法激活框架的 6 GHz 开关。'
    else
        driver_changed=1
        restore_stock || recover '未能恢复原厂 WLAN 驱动。'
    fi
    if [ "$radio_changed" = 1 ]; then
        set_radio "$prior_radio" || recover '未能恢复先前的 Wi-Fi 开关状态。'
    fi
    if [ "$want" = on ]; then
        hook_ready || recover '系统框架重启，已尝试恢复原厂模式。'
    fi
    trap - HUP INT TERM
    show_status
}

wait_for_boot() {
    local now deadline
    now=$(uptime_seconds) || return 1
    deadline=$((now + 85))
    # Record the active system_server proof before the log buffer rotates.
    while now=$(uptime_seconds) && [ "$now" -lt "$deadline" ]; do
        if hook_ready; then
            [ "$(read_pref)" = on ] || return 1
            if [ "$(getprop sys.boot_completed)" = 1 ] && radio_state >/dev/null && ap_idle; then
                return 0
            fi
        fi
        sleep 1
    done
    [ "$(read_pref)" != on ] || emit pending '本次启动未等到有效的 Hook 或 Wi-Fi 空闲状态。'
    return 1
}

[ "$(id -u)" = 0 ] || { emit error '需要 Root 权限。'; exit 2; }
case "$operation:${2:-}:$#" in
    status::0|status::1|enable::1|disable::1|boot::1|enable:--locked:2|disable:--locked:2|boot:--locked:2) ;;
    *) emit error '无效的模块命令。'; exit 2 ;;
esac
[ ! -e "$module_dir/disable" ] && [ ! -e "$module_dir/remove" ] ||
    { emit error 'Kitsune 模块已停用或等待卸载。'; exit 2; }
boot=$(cat /proc/sys/kernel/random/boot_id) || { emit error '无法读取开机标识。'; exit 2; }

if [ "$operation" = status ]; then
    show_status
    exit
fi
if [ "$#" = 1 ]; then
    if [ "$operation" = boot ]; then
        wait_for_boot || exit 0
    fi
    # Preserve stdin for Android Binder commands. The tested Kitsune BusyBox owns the lock.
    exec /data/adb/magisk/busybox flock -n "$module_dir/six-mode.lock" /system/bin/sh "$0" "$operation" --locked
fi

case "$operation" in
    enable)
        put "$preference" on || record_error '无法保存开启设置。'
        apply_pref on
        ;;
    disable)
        put "$preference" off || record_error '无法保存原厂模式设置。'
        apply_pref off
        ;;
    boot)
        [ "$(read_pref)" = on ] || exit 0
        [ "$(cat "$startup_attempt" 2>/dev/null)" != "$boot" ] || exit 0
        put "$startup_attempt" "$boot" || record_error '无法记录本次开机恢复。'
        apply_pref on
        ;;
esac

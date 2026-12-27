# SPDX-License-Identifier: GPL-3.0-only
"""Exercise the real module state machine against isolated shell fixtures."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
GIT_SHELL = Path("C:/Program Files/Git/bin/sh.exe")
SH = str(GIT_SHELL) if GIT_SHELL.exists() else "sh"

MOCKS = r'''
id() { echo 0; }
pidof() { echo "$SYSTEM_SERVER"; }
timeout() { shift; "$@"; }
getprop() {
    case "$1" in
        debug.fabhotspot.houji.six) cat "$FIXTURE/gate" ;;
        sys.boot_completed) echo 1 ;;
        init.svc.hostapd) [ "$AP_RUNNING" != yes ] || echo running ;;
    esac
}
setprop() { printf '%s\n' "$2" > "$FIXTURE/gate"; }
logcat() {
    [ "$HOOK_READY" = yes ] && echo '6 GHz country hook attached'
}
service() {
    if [ "$AP_RUNNING" = yes ]; then
        echo 'Service android.hardware.wifi.hostapd.IHostapd/default: found'
    else
        echo 'Service android.hardware.wifi.hostapd.IHostapd/default: not found'
    fi
}
validate_fixture() { [ "$BASELINE_OK" = yes ]; }
mock_lock() { shift 2; "$@"; exit $?; }
sleep() {
    read -r value unused < "$FIXTURE/uptime"
    echo "$((${value%%.*} + 20)).00 0.00" > "$FIXTURE/uptime"
}
cmd() {
    [ "$1" = wifi ] || return 1
    case "$2" in
        status) echo "Wifi is $(cat "$FIXTURE/radio")" ;;
        set-wifi-enabled)
            echo "wifi-$3" >> "$FIXTURE/operations"
            echo "$3" > "$FIXTURE/radio"
            ;;
        get-country-code)
            if [ "$FRAMEWORK_US" = yes ] && [ "$(cat "$FIXTURE/gate")" = active ]; then
                echo 'Wifi Country Code = US'
            else
                echo 'Wifi Country Code = CN'
            fi
            ;;
        get-allowed-channel)
            echo 'Allowed ch in all modes:'
            if [ "$ALLOWED" = yes ]; then
                echo '5955 6135 7115 6135'
            fi
            ;;
        *) return 1 ;;
    esac
}
iw() {
    case "$1" in
        dev)
            if [ "$AP_RUNNING" = yes ]; then echo '  type AP'; fi
            ;;
        reg)
            echo 'global'
            echo 'country 00: DFS-UNSET'
            echo 'phy#1 (self-managed)'
            if [ "$PHY_US" = yes ] && [ "$(cat "$FIXTURE/driver/parameters/country_code")" = US ]; then
                echo 'country US: DFS-FCC'
            else
                echo 'country CN: DFS-UNSET'
            fi
            ;;
        phy)
            printf '%s\n' ' * 5955 MHz [1]' ' * 6135 MHz [37] (no IR)' ' * 7115 MHz [233] (disabled)'
            ;;
        *) return 1 ;;
    esac
}
dumpsys() {
    if [ "$LARGE_DUMP" = yes ]; then
        awk 'BEGIN { for (i = 0; i < 15000; i++) print "test framework dump padding" }'
    fi
    echo "mOverrideCountryCode: $COUNTRY_OVERRIDE"
}
rmmod() {
    [ "$1" = qca_cld3_kiwi_v2 ] || return 1
    echo remove >> "$FIXTURE/operations"
    rm -f "$FIXTURE/driver/parameters/country_code" "$FIXTURE/driver/initstate" "$FIXTURE/driver/refcnt"
    rmdir "$FIXTURE/driver/parameters" "$FIXTURE/driver"
}
insmod() {
    [ "$1" = "$FIXTURE/stock.ko" ] || return 1
    if [ "$2" = "country_code=US" ]; then
        echo load-us >> "$FIXTURE/operations"
        [ "$LOAD_US" = yes ] || return 1
        arg=US
    else
        echo load-stock >> "$FIXTURE/operations"
        arg='(null)'
    fi
    mkdir -p "$FIXTURE/driver/parameters"
    echo "$arg" > "$FIXTURE/driver/parameters/country_code"
    echo live > "$FIXTURE/driver/initstate"
    echo 0 > "$FIXTURE/driver/refcnt"
}
'''

class SixModeTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.reboot("boot-one")
        script = (ROOT / "module/six-mode.sh").read_text(encoding="utf-8")
        replacements = {
            "export PATH=/system/bin:/vendor/bin": MOCKS,
            "/sys/class/ieee80211/phy*/device": "$FIXTURE/radio_sys/phy*/device",
            "/sys/module/$driver": "$FIXTURE/driver",
            "/vendor_dlkm/lib/modules/qca_cld3_kiwi_v2.ko": "$FIXTURE/stock.ko",
            "/proc/sys/kernel/random/boot_id": "$FIXTURE/boot",
            "/proc/uptime": "$FIXTURE/uptime",
            "/system/bin/sh \"$module_dir/probe.sh\"": "validate_fixture",
            "exec /data/adb/magisk/busybox flock": "mock_lock",
            "/system/bin/sh": "sh",
            "/system/bin/insmod": "insmod",
            "/system/bin/rmmod": "rmmod",
            "/vendor/bin/iw": "iw",
        }
        for real, simulated in replacements.items():
            script = script.replace(real, simulated)
        (self.root / "controller.sh").write_text(script, encoding="utf-8", newline="\n")

    def put(self, name, value):
        target = self.root / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(value + "\n", encoding="utf-8", newline="\n")

    def reboot(self, identity, radio="enabled"):
        for name, value in (
            ("boot", identity), ("uptime", "30.00 0.00"), ("gate", ""), ("radio", radio),
            ("driver/initstate", "live"), ("driver/refcnt", "0"),
            ("driver/parameters/country_code", "(null)"),
            ("radio_sys/phy1/device/vendor", "0x17cb"),
            ("radio_sys/phy1/device/device", "0x1107"),
            ("operations", ""),
        ):
            self.put(name, value)

    def run_mode(self, action, **changes):
        env = dict(os.environ, FIXTURE=self.root.as_posix(),
                   SYSTEM_SERVER="1234", HOOK_READY="yes", AP_RUNNING="no",
                   BASELINE_OK="yes", PHY_US="yes", FRAMEWORK_US="yes",
                   ALLOWED="yes", COUNTRY_OVERRIDE="null", LARGE_DUMP="no",
                   LOAD_US="yes")
        env.update(changes)
        return subprocess.run([SH, "./controller.sh", action], cwd=self.root, env=env,
                              capture_output=True, text=True, encoding="utf-8", timeout=40)

    def assert_state(self, result, preference, status, rc=0):
        self.assertEqual(result.returncode, rc, result.stdout + result.stderr)
        self.assertIn(f"PREFERENCE={preference}\nSTATE={status}\n", result.stdout)

    def values(self, relative):
        path = self.root / relative
        return path.read_text(encoding="utf-8").strip() if path.exists() else ""

    def operations(self):
        return self.values("operations").splitlines()

    def test_fresh_install_boot_only_records_the_hook(self):
        self.assertEqual(self.run_mode("boot").returncode, 0)
        self.assertEqual(self.operations(), [])
        self.assertEqual(self.values("six-hook.ready"), "boot-one 1234")
        self.assert_state(self.run_mode("status"), "off", "stock")

    def test_on_persists_across_boot_and_restores_once(self):
        result = self.run_mode("enable", LARGE_DUMP="yes")
        self.assert_state(result, "on", "active")
        self.assertIn("2 个 6 GHz", result.stdout)
        self.assertEqual(self.operations(), ["wifi-disabled", "remove", "load-us", "wifi-enabled"])
        self.reboot("boot-two")
        self.assert_state(self.run_mode("boot", SYSTEM_SERVER="5678"), "on", "active")
        self.assertEqual(self.values("six-hook.ready"), "boot-two 5678")
        expected = ["wifi-disabled", "remove", "load-us", "wifi-enabled"]
        self.assertEqual(self.run_mode("boot", SYSTEM_SERVER="5678").returncode, 0)
        self.assertEqual(self.operations(), expected)

    def test_disable_restores_stock_and_stays_off_after_boot(self):
        self.assert_state(self.run_mode("enable"), "on", "active")
        self.assert_state(self.run_mode("disable"), "off", "stock")
        self.assertEqual(self.values("gate"), "")
        self.assertEqual(self.values("driver/parameters/country_code"), "(null)")
        self.reboot("boot-two")
        self.assertEqual(self.run_mode("boot", SYSTEM_SERVER="5678").returncode, 0)
        self.assertEqual(self.operations(), [])
        self.assert_state(self.run_mode("status"), "off", "stock")

    def test_saved_on_boot_leaves_wifi_off(self):
        self.put("six.preference", "on")
        self.reboot("boot-two", radio="disabled")
        self.assert_state(self.run_mode("boot"), "on", "pending")
        self.assertEqual(self.operations(), ["remove", "load-us"])
        self.assertEqual(self.values("radio"), "disabled")
        self.assertEqual(self.values("gate"), "active")
        self.put("radio", "enabled")
        self.assert_state(self.run_mode("status"), "on", "active")

    def test_stale_hook_receipt_cannot_enable_driver(self):
        self.put("six-hook.ready", "boot-one 1234")
        self.reboot("boot-two")
        self.assert_state(self.run_mode("enable", HOOK_READY="no"), "on", "pending")
        self.assertEqual(self.operations(), [])
        result = self.run_mode("boot", HOOK_READY="no")
        self.assert_state(result, "on", "pending")
        self.assertEqual(self.operations(), [])

    def test_busy_hotspot_and_unsupported_driver_do_not_touch_radio(self):
        self.assert_state(self.run_mode("enable", AP_RUNNING="yes"), "on", "error", 2)
        self.assertEqual(self.operations(), [])
        self.assert_state(self.run_mode("enable", BASELINE_OK="no"), "on", "error", 2)
        self.assertEqual(self.operations(), [])
        self.assert_state(self.run_mode("enable", COUNTRY_OVERRIDE="CN"), "on", "error", 2)
        self.assertEqual(self.operations(), [])

    def test_failed_us_reload_recovers_stock_and_previous_wifi_state(self):
        self.assert_state(self.run_mode("enable", LOAD_US="no"), "on", "error", 2)
        self.assertEqual(self.operations(), ["wifi-disabled", "remove", "load-us", "load-stock", "wifi-enabled"])
        self.assertEqual(self.values("driver/parameters/country_code"), "(null)")
        self.assertEqual(self.values("radio"), "enabled")
        self.assertEqual(self.values("gate"), "")
        self.assert_state(self.run_mode("enable"), "on", "active")

    def test_preference_and_driver_argument_do_not_claim_active_without_real_channels(self):
        self.assert_state(self.run_mode("enable", ALLOWED="no"), "on", "pending")
        self.assert_state(self.run_mode("status", PHY_US="no"), "on", "pending")
        self.assert_state(self.run_mode("status", FRAMEWORK_US="no"), "on", "pending")
        self.assert_state(self.run_mode("status", HOOK_READY="no", SYSTEM_SERVER="6789"), "on", "pending")
        self.assert_state(self.run_mode("status"), "on", "active")


class ArchiveTests(unittest.TestCase):
    def test_zip_layout_and_shell_syntax(self):
        with tempfile.TemporaryDirectory() as path:
            paths = [Path(path) / name for name in ("module.zip", "rebuilt.zip")]
            for archive in paths:
                subprocess.run([sys.executable, str(ROOT / "tools/build_module.py"), str(archive)],
                               check=True, timeout=20)
            self.assertEqual(paths[0].read_bytes(), paths[1].read_bytes())
            with ZipFile(paths[0]) as archive:
                self.assertIsNone(archive.testzip())
                self.assertEqual(set(archive.namelist()), {
                    "LICENSE", "NOTICE.md", "action.sh", "customize.sh", "module.prop", "probe.sh",
                    "service.sh", "six-mode.sh", "skip_mount",
                })
                self.assertEqual(archive.read("skip_mount"), b"")
                for name in (name for name in archive.namelist() if name.endswith(".sh")):
                    data = archive.read(name)
                    self.assertNotIn(b"\r", data)
                    self.assertNotIn(b"start-softap", data)
                    self.assertNotIn(b"stop-softap", data)
                    subprocess.run([SH, "-n"], input=data, check=True, timeout=10)


if __name__ == "__main__":
    unittest.main()

#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
umask 077
module_dir=${0%/*}
exec /system/bin/sh "$module_dir/six-mode.sh" boot > "$module_dir/six-boot.log" 2>&1

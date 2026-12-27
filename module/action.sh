#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
module_dir=${0%/*}
exec /system/bin/sh "$module_dir/six-mode.sh" status

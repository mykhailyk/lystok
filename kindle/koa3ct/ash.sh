#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# koa3ct: run a shell command inside the running Android 8.1 container as root, with zygote's
# environment (BOOTCLASSPATH etc.) and the unlimited stack ART needs on VMSPLIT_2G.
# Usage: sh /mnt/base-us/koa3ct/ash.sh '<command>'
P=$(cat /tmp/koa3ct/pid 2>/dev/null); [ -n "$P" ] && kill -0 $P 2>/dev/null || { echo "koa3ct is not running"; exit 1; }
Z=$(nsenter -t $P -m -p /system/bin/pidof zygote 2>/dev/null | cut -d' ' -f1)
ulimit -s unlimited
exec nsenter -t $P -m -p /system/bin/sh -c "
  for kv in \$(/system/bin/cat /proc/${Z:-1}/environ | /system/bin/tr '\\0' '\\n'); do export \"\$kv\"; done
  export PATH=/sbin:/system/sbin:/system/bin:/system/xbin:/vendor/bin
  $1"

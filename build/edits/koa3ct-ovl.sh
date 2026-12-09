#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Run a command as "builder" in the x86 AOSP chroot with an overlay on top of Codex's AOSP tree.
# Codex's ~/koa3-aosp-src (incl. out/) is the read-only lower layer; all writes go to
# ~/koa3-81ct/ovl/upper. The overlay exists only inside a private mount namespace of this process,
# so Codex sees nothing. Serialised with Codex builds via /run/lock/koa3-aosp-build.lock.
# Usage (VM, root): koa3ct-ovl.sh '<bash command run in /src>'
set -euo pipefail
LOW=${KOA3_AOSP_SRC:-$HOME/koa3-aosp-src}
OV=${KOA3_OVL:-$HOME/koa3-81ct/ovl}
R=/srv/koa3-aosp-x86
[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
mkdir -p "$OV/upper" "$OV/work"
exec 9>/run/lock/koa3-aosp-build.lock
flock -n 9 || { echo "another AOSP build holds the lock"; exit 75; }
export LOW OV R CMD="$1"
unshare -m --propagation private bash -c '
  set -e
  mount -t overlay overlay -o "lowerdir=$LOW,upperdir=$OV/upper,workdir=$OV/work" "$R/src"
  chroot "$R" /usr/sbin/runuser -u builder -- /bin/bash -lc "cd /src && $CMD"
'

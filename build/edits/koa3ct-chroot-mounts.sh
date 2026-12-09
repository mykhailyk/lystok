#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# koa3ct: (re)create the x86 AOSP chroot mounts after a VM reboot (dev/proc/sys, build-share).
# Without /proc in the chroot, /dev/fd is dangling and the Jack server fails ("Communication error
# with Jack server (23)", "tee: /dev/fd/63"). Idempotent. Usage (VM, root): koa3ct-chroot-mounts.sh
set -euo pipefail
root=/srv/koa3-aosp-x86
for fs in dev proc sys; do
    mkdir -p "$root/$fs"
    if ! mountpoint -q "$root/$fs"; then mount --rbind "/$fs" "$root/$fs"; mount --make-rslave "$root/$fs"; fi
done
# Codex's AOSP tree, read-only, for host tools (simg2img) used by make-koa3ct-images-vm.sh; builds
# mount their own overlay on /src inside a private namespace (koa3ct-ovl.sh)
mkdir -p "$root/src"
mountpoint -q "$root/src" || { mount --bind ${KOA3_AOSP_SRC:-$HOME/koa3-aosp-src} "$root/src"; mount -o remount,bind,ro "$root/src"; }
mkdir -p "$root/build-share"
mountpoint -q "$root/build-share" || mount --bind /mnt/build-share "$root/build-share"
ls "$root/dev/fd/" >/dev/null && echo "chroot mounts ok"

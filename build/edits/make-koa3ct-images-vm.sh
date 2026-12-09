#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# After the overlay build: export system.img and a 64 MiB ext4 root.img made from ramdisk.img
# into /mnt/build-share/koa3ct-images/ (VM, root). Reads the overlay upper layer first, then lower.
set -euo pipefail
OV=${KOA3_OVL:-$HOME/koa3-81ct/ovl}/upper/out/target/product/koa3
LOW=${KOA3_AOSP_SRC:-$HOME/koa3-aosp-src}/out/target/product/koa3
O=/mnt/build-share/koa3ct-images
mkdir -p $O
pick() { if [ -f $OV/$1 ]; then echo $OV/$1; else echo "NOTE: $1 from lower (unchanged)" >&2; echo $LOW/$1; fi; }
SYS=$(pick system.img); RD=$(pick ramdisk.img)
if file $SYS | grep -q "Android sparse"; then
  cp $SYS $O/system.sparse.img
  chroot /srv/koa3-aosp-x86 /src/out/host/linux-x86/bin/simg2img /build-share/koa3ct-images/system.sparse.img /build-share/koa3ct-images/system.img
  rm -f $O/system.sparse.img
else cp $SYS $O/system.img; fi
file $O/system.img
W=$(mktemp -d); trap 'rm -rf $W' EXIT
# Lystok identity in Settings > About (Build number): rewrite /build.prop inside system.img
V=${LYSTOK_VERSION:-$(cat /mnt/build-share/LYSTOK_VERSION 2>/dev/null || echo dev)}
debugfs -R "dump /build.prop $W/build.prop" $O/system.img 2>/dev/null
sed -i "s|^ro.build.display.id=.*|ro.build.display.id=Lystok $V (Android 8.1.0, $(date -u +%Y%m%d))|" $W/build.prop
grep -q "^ro.lystok.version=" $W/build.prop || echo "ro.lystok.version=$V" >> $W/build.prop
chmod 644 $W/build.prop
debugfs -w -R "rm /build.prop" $O/system.img >/dev/null 2>&1
debugfs -w -R "write $W/build.prop /build.prop" $O/system.img >/dev/null 2>&1
debugfs -R "cat /build.prop" $O/system.img 2>/dev/null | grep -E "^ro.build.display.id|^ro.lystok" || { echo "build.prop rewrite failed"; exit 1; }
e2fsck -fn $O/system.img >/dev/null || { echo "system.img check failed"; exit 1; }
mkdir $W/root; (cd $W/root && zcat $RD | cpio -id --quiet)
# stock Kindle kernel already has mxc_epdc_v2_fb loaded: drop ramdisk insmod lines (koa3ct)
sed -i '/^[[:space:]]*insmod .*mxc_epdc_v2_fb/d; s|^# The panel module and its waveform are part of the Android ramdisk.|# koa3ct: EPDC module comes from the stock Kindle kernel.|' $W/root/init.koa3.rc
# koa3ct: no mount_all / fs_mgr in the container, so nobody sets ro.crypto.state and zygote-start never fires
grep -q "koa3ct: crypto" $W/root/init.koa3.rc || printf '\n# koa3ct: crypto state (no fs_mgr mount_all in the container)\non post-fs-data\n    setprop ro.crypto.state unencrypted\n    trigger nonencrypted\n' >> $W/root/init.koa3.rc
# koa3ct: 512 MB device, Kindle OS alongside: Android low-RAM mode (fewer cached apps, no recents
# thumbnails, smaller caches)
PD=$W/root/prop.default; [ -f $PD ] || PD=$W/root/default.prop
grep -q "^ro.config.low_ram=" $PD || echo "ro.config.low_ram=true" >> $PD
for kv in dalvik.vm.dex2oat-Xmx=128m dalvik.vm.dex2oat-Xms=32m qemu.hw.mainkeys=0 ro.hw_timeout_multiplier=5 debug.sf.nobootanimation=1 ro.zygote.disable_gl_preload=true; do sed -i "/^${kv%%=*}=/d" $PD; echo "$kv" >> $PD; done
for d in system data dev proc sys; do [ -d $W/root/$d ] || mkdir -p $W/root/$d; done
# koa3ct: the host binds its "koa3ct" memory cgroup on /dev/memcg; mounting the memory hierarchy
# here would expose (and move Android into) the Kindle's root cgroup
sed -i '/mount cgroup none \/dev\/memcg memory/d' $W/root/init.rc
# koa3ct: real KOA3 hardware features (Wi-Fi, portrait/landscape panel, multi-touch); without them
# Google Play hides many apps (Abuk etc.). Read by SystemConfig from /oem/etc/permissions.
mkdir -p $W/root/oem/etc/permissions && install -m 644 /mnt/build-share/koa3-features.xml $W/root/oem/etc/permissions/koa3-features.xml
rm -f $O/root.img; mke2fs -q -t ext4 -L koa3ct-root -d $W/root -b 4096 $O/root.img 64M
e2fsck -fn $O/root.img >/dev/null
cd $O && sha256sum system.img root.img > SHA256SUMS && cat SHA256SUMS
ls -la $O

#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Container-specific edits of device/amazon/koa3 (run inside the overlay, cwd=/src)
set -euo pipefail
D=device/amazon/koa3
sed -i '/insmod .*mxc_epdc_v2_fb.ko/d; s|^# The panel module and its waveform are part of the Android ramdisk.|# koa3ct: stock Kindle kernel already has mxc_epdc_v2_fb loaded (container).|' $D/rootdir/init.koa3.rc.in
mkdir -p $D/overlay-ct/frameworks/base/core/res/res/values
cat > $D/overlay-ct/frameworks/base/core/res/res/values/config.xml <<'X'
<?xml version="1.0" encoding="utf-8"?>
<!-- koa3ct: Android runs in a container sharing the Kindle network namespace; the Kindle (wifid)
     owns Wi-Fi. Android treats the existing wlan0 link as Ethernet (redroid fix-networking). -->
<resources>
    <string translatable="false" name="config_ethernet_iface_regex">wlan\\d</string>
</resources>
X
grep -q 'koa3ct container' $D/koa3.mk || cat >> $D/koa3.mk <<'X'

# koa3ct container variant (Android 8.1 on the stock Kindle kernel, redroid patches)
PRODUCT_PACKAGE_OVERLAYS += device/amazon/koa3/overlay-ct
PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.ethernet.xml:system/etc/permissions/android.hardware.ethernet.xml
PRODUCT_PROPERTY_OVERRIDES += ro.koa3.container=1
X
grep -n "insmod\|koa3ct" $D/rootdir/init.koa3.rc.in; tail -6 $D/koa3.mk; ls frameworks/native/data/etc/android.hardware.ethernet.xml

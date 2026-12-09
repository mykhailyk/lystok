#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# koa3ct: own apps and product defaults (run inside the overlay, cwd=/src)
set -euo pipefail
D=device/amazon/koa3
rm -rf packages/apps/Koa3Kindle
cp -r /build-share/koa3ct-apps/Koa3Kindle packages/apps/Koa3Kindle
grep -q 'koa3ct apps' $D/koa3.mk || cat >> $D/koa3.mk <<'X'

# koa3ct apps and defaults
PRODUCT_PACKAGES += Koa3Kindle
# E-Ink shows ~7 updates/s: 10 Hz frames are enough and halve CPU composition (2026-12-08)
PRODUCT_PROPERTY_OVERRIDES += debug.pw3.vsync_hz=10
X
# device overlay: white default wallpaper, no dreams, Kindle-only quick settings tiles
rm -rf $D/koa3ct-overlay
cp -r /build-share/koa3ct-apps/overlay $D/koa3ct-overlay
grep -q 'koa3ct look' $D/koa3.mk || cat >> $D/koa3.mk <<'X'

# koa3ct look: device overlay, wifi-only (hides mobile network, data plan, airplane mode)
PRODUCT_PACKAGE_OVERLAYS += device/amazon/koa3/koa3ct-overlay
PRODUCT_PROPERTY_OVERRIDES += ro.radio.noril=yes
X
tail -12 $D/koa3.mk; ls packages/apps/Koa3Kindle; find $D/koa3ct-overlay -type f

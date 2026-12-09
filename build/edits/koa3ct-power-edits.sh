#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# koa3ct: the Kindle (powerd) owns system suspend; Android in the container must never write /sys/power/state.
set -e
f=system/core/libsuspend/autosuspend.c
grep -q 'koa3ct: suspend is owned' $f || sed -i '/^int autosuspend_enable(void)$/,/^{$/{s|^{$|{\n    ALOGI("autosuspend_enable ignored (koa3ct: suspend is owned by the Kindle host)");\n    return 0;|}' $f
sed -n '/^int autosuspend_enable(void)/,/^}/p' $f | head -8
D=device/amazon/koa3/overlay-ct/frameworks/base/packages/SettingsProvider/res/values
mkdir -p $D
cat > $D/defaults.xml <<'X'
<?xml version="1.0" encoding="utf-8"?>
<!-- koa3ct: E-Ink reader in a container; the Kindle decides when to sleep. -->
<resources>
    <integer name="def_screen_off_timeout">1800000</integer>
</resources>
X
cat $D/defaults.xml | tail -3

#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# koa3ct: libraries/HALs the minimal koa3 product lacks but zygote/system_server need in 8.1:
# libcompiler_rt (zygote preloads it) and a software audio HAL (AudioSystem waits for audioserver forever).
# Run in /src inside the overlay (koa3ct-ovl.sh). Idempotent.
set -e
D=device/amazon/koa3
grep -q 'koa3ct audio' $D/koa3.mk || cat >> $D/koa3.mk <<'X'
# koa3ct audio + zygote preload libs (software audio, as redroid 8.1)
PRODUCT_PACKAGES += libcompiler_rt \
    android.hardware.audio@2.0-service android.hardware.audio@2.0-impl \
    android.hardware.audio.effect@2.0-impl audio.primary.default audio.r_submix.default
USE_XML_AUDIO_POLICY_CONF := 1
PRODUCT_COPY_FILES += \
    frameworks/av/services/audiopolicy/config/audio_policy_configuration_generic.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy_configuration.xml \
    frameworks/av/services/audiopolicy/config/primary_audio_policy_configuration.xml:$(TARGET_COPY_OUT_VENDOR)/etc/primary_audio_policy_configuration.xml \
    frameworks/av/services/audiopolicy/config/r_submix_audio_policy_configuration.xml:$(TARGET_COPY_OUT_VENDOR)/etc/r_submix_audio_policy_configuration.xml \
    frameworks/av/services/audiopolicy/config/audio_policy_volumes.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy_volumes.xml \
    frameworks/av/services/audiopolicy/config/default_volume_tables.xml:$(TARGET_COPY_OUT_VENDOR)/etc/default_volume_tables.xml
X
M=$D/manifest.xml
grep -q 'android.hardware.audio<' $M || python3 - $M <<'P'
import sys
p=sys.argv[1]; s=open(p).read()
add='''    <hal format="hidl">
        <name>android.hardware.audio</name>
        <transport>hwbinder</transport>
        <version>2.0</version>
        <interface><name>IDevicesFactory</name><instance>default</instance></interface>
    </hal>
    <hal format="hidl">
        <name>android.hardware.audio.effect</name>
        <transport>hwbinder</transport>
        <version>2.0</version>
        <interface><name>IEffectsFactory</name><instance>default</instance></interface>
    </hal>
'''
i=s.rindex('</manifest>'); open(p,'w').write(s[:i]+add+s[i:])
P
tail -14 $D/koa3.mk | head -4; grep -c '<hal' $M

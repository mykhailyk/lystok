#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# koa3ct: touch input and the Settings homepage on the Kindle.
#  - Stale touches: Flutter apps (KSD, Yakaboo) draw in software on the Cortex-A7 and can be busy for
#    seconds. Taps made meanwhile wait in the dispatcher and then fire as a cascade. AOSP drops input
#    only after 10 s; in the container an event that waited 1.5 s is dropped (it would hit a screen
#    the user no longer sees). persist.koa3.stale_input_ms overrides (0 = AOSP behaviour).
#  - Settings homepage: every entry of Network & internet is hidden in the container
#    (koa3ct-settings-edits.py), so drop its tile. The activity itself stays (apps open it).
# Usage (inside the overlay, cwd = AOSP root): python3 koa3ct-input-edits.py
import sys

ID = "frameworks/native/services/inputflinger/InputDispatcher.cpp"
IR = "frameworks/native/services/inputflinger/InputReader.cpp"
CM = "frameworks/base/packages/SettingsLib/src/com/android/settingslib/drawer/CategoryManager.java"
EDITS = [
    (ID, "#include <log/log.h>\n", "#include <log/log.h>\n#include <cutils/properties.h>  // koa3ct\n"),
    (ID,
     "    return currentTime - entry->eventTime >= STALE_EVENT_TIMEOUT;\n",
     "    // koa3ct: in the container a touch that waited 1.5 s is stale (koa3ct-input-edits.py)\n"
     "    static const nsecs_t koa3Stale = [] {\n"
     "        if (!property_get_bool(\"ro.koa3.container\", false)) return STALE_EVENT_TIMEOUT;\n"
     "        const int64_t ms = property_get_int64(\"persist.koa3.stale_input_ms\", 1500);\n"
     "        return ms > 0 ? nsecs_t(ms) * 1000000LL : STALE_EVENT_TIMEOUT;\n"
     "    }();\n"
     "    return currentTime - entry->eventTime >= koa3Stale;\n"),
    (CM,
     "            filterDuplicateTiles(mCategoryByKeyMap);\n        }\n",
     "            filterDuplicateTiles(mCategoryByKeyMap);\n"
     "            if (android.os.SystemProperties.getBoolean(\"ro.koa3.container\", false)) {\n"
     "                // koa3ct: Network & internet has nothing to show, the Kindle owns the network\n"
     "                for (DashboardCategory category : mCategories) {\n"
     "                    for (java.util.Iterator<Tile> it = category.tiles.iterator(); it.hasNext(); ) {\n"
     "                        final Tile t = it.next();\n"
     "                        if (t.intent != null && t.intent.getComponent() != null && t.intent.getComponent()\n"
     "                                .getClassName().endsWith(\"$NetworkDashboardActivity\")) it.remove();\n"
     "                    }\n"
     "                }\n"
     "            }\n"
     "        }\n"),
    # Touch flip: when the Oasis is turned around, the launcher (koa3ct.sh) flips the framebuffer
    # 180 degrees like the Kindle window manager does and sets sys.koa3.touch_flip=1; the touch
    # controller has no flip of its own, so the raw coordinates are mirrored here. Android's own
    # rotation is not used: apps that lock portrait force rotation 0.
    (IR, "#include <log/log.h>\n",
     "#include <log/log.h>\n#include <cutils/properties.h>  // koa3ct\n"),
    (IR,
     "void TouchInputMapper::cookPointerData() {\n"
     "    uint32_t currentPointerCount = mCurrentRawState.rawPointerData.pointerCount;\n",
     "// koa3ct: 180-degree touch flip that follows the Kindle's framebuffer rotation (koa3ct-input-edits.py)\n"
     "static bool koa3TouchFlip() {\n"
     "    char v[PROPERTY_VALUE_MAX];\n"
     "    property_get(\"sys.koa3.touch_flip\", v, \"0\");\n"
     "    return v[0] == '1';\n"
     "}\n\n"
     "void TouchInputMapper::cookPointerData() {\n"
     "    uint32_t currentPointerCount = mCurrentRawState.rawPointerData.pointerCount;\n"
     "    if (koa3TouchFlip()) {\n"
     "        for (uint32_t i = 0; i < currentPointerCount; i++) {\n"
     "            RawPointerData::Pointer& p = mCurrentRawState.rawPointerData.pointers[i];\n"
     "            p.x = mRawPointerAxes.x.maxValue + mRawPointerAxes.x.minValue - p.x;\n"
     "            p.y = mRawPointerAxes.y.maxValue + mRawPointerAxes.y.minValue - p.y;\n"
     "        }\n"
     "    }\n"),
]
for rel, old, new in EDITS:
    s = open(rel, encoding="utf-8").read()
    if new in s:
        print("already:", rel); continue
    if s.count(old) != 1:
        sys.exit("ERROR: anchor not found in " + rel)
    open(rel, "w", encoding="utf-8").write(s.replace(old, new)); print("patched:", rel)

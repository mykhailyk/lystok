#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# koa3ct: UI rendering for an E-Ink reader without a GPU (ported from VeraDroid's 7.1 patches).
# - hwui's GL pipeline on SwiftShader keeps RenderThread at 90% CPU on the i.MX7D; plain software
#   Canvas drawing is much cheaper. Off unless persist.koa3.hwui=true.
# - no edge glow on lists (extra E-Ink refreshes and ghosting). On unless persist.koa3.edge_glow=true.
import sys
P = [
    ("frameworks/base/core/java/android/view/ThreadedRenderer.java",
     "    public static boolean isAvailable() {\n        if (sSupportsOpenGL != null) {",
     "    public static boolean isAvailable() {\n"
     "        if (!android.os.SystemProperties.getBoolean(\"persist.koa3.hwui\", false)) {\n"
     "            return false; // koa3ct: no GPU, software rendering (SwiftShader GL is far slower)\n"
     "        }\n"
     "        if (sSupportsOpenGL != null) {"),
    ("frameworks/base/core/java/android/widget/EdgeEffect.java",
     "    public boolean draw(Canvas canvas) {\n        update();\n",
     "    public boolean draw(Canvas canvas) {\n"
     "        if (!android.os.SystemProperties.getBoolean(\"persist.koa3.edge_glow\", false)) { // koa3ct e-ink\n"
     "            mState = STATE_IDLE;\n"
     "            return false;\n"
     "        }\n"
     "        update();\n"),
    # Without hwui GL a Config.HARDWARE bitmap cannot be drawn ("Software rendering doesn't support
    # hardware bitmaps"); image loaders (Coil/Glide) request it on API 26+. Decode to ARGB_8888 in app
    # processes only: system_server (TaskSnapshotLoader) needs a real HARDWARE bitmap.
    ("frameworks/base/graphics/java/android/graphics/BitmapFactory.java",
     "        static void validate(Options opts) {\n            if (opts == null) return;\n",
     "        static void validate(Options opts) {\n            if (opts == null) return;\n"
     "            if (opts.inPreferredConfig == Bitmap.Config.HARDWARE\n"
     "                    && android.os.Process.myUid() >= android.os.Process.FIRST_APPLICATION_UID\n"
     "                    && !android.os.SystemProperties.getBoolean(\"persist.koa3.hwui\", false)) {\n"
     "                // koa3ct: software rendering. RGB_565 halves photo memory on a grey E-Ink\n"
     "                // panel (Yakaboo covers: 150 -> 240+ MB); Skia keeps ARGB_8888 for images with alpha.\n"
     "                opts.inPreferredConfig = Bitmap.Config.RGB_565;\n"
     "            }\n"),
    # Bitmap.copy(HARDWARE) in app processes only (Launcher3 ShadowDrawable crashed, 2026-12-11):
    # system_server needs real HARDWARE bitmaps (getGraphicBuffer abort, build 13).
    ("frameworks/base/graphics/java/android/graphics/Bitmap.java",
     "            throw new IllegalArgumentException(\"Hardware bitmaps are always immutable\");\n"
     "        }\n"
     "        noteHardwareBitmapSlowCall();\n"
     "        Bitmap b = nativeCopy(mNativePtr, config.nativeInt, isMutable);\n",
     "            throw new IllegalArgumentException(\"Hardware bitmaps are always immutable\");\n"
     "        }\n"
     "        if (config == Config.HARDWARE\n"
     "                && android.os.Process.myUid() >= android.os.Process.FIRST_APPLICATION_UID\n"
     "                && !android.os.SystemProperties.getBoolean(\"persist.koa3.hwui\", false)) {\n"
     "            config = Config.ARGB_8888; // koa3ct: software rendering cannot draw HARDWARE bitmaps\n"
     "        }\n"
     "        noteHardwareBitmapSlowCall();\n"
     "        Bitmap b = nativeCopy(mNativePtr, config.nativeInt, isMutable);\n"),
    # Every start system_server died once in ActivityManager (handleApplicationWtf ->
    # Settings.Global.getInt -> MemoryIntArray "cannot interact with a closed instance"), costing
    # a restart of ~20 s (2026-12-11/14). A closed generation array is treated like an I/O error:
    # the error handler drops the tracker and the value is read from the provider.
    ("frameworks/base/core/java/android/provider/Settings.java",
     "                return mArray.get(mIndex);\n            } catch (IOException e) {\n",
     "                return mArray.get(mIndex);\n            } catch (IOException | IllegalStateException e) { // koa3ct\n"),
    # The root cause: inside system_server the Settings client and SettingsProvider share one
    # MemoryIntArray object (no parcel in-process), so a client tracker that closes "its" array
    # closes the provider's backing store, and the next addGenerationData() throws (build 28,
    # 2026-12-14). Start a fresh backing store when the old one was closed.
    ("frameworks/base/packages/SettingsProvider/src/com/android/providers/settings/GenerationRegistry.java",
     "    private MemoryIntArray getBackingStoreLocked() {\n        if (mBackingStore == null) {\n",
     "    private MemoryIntArray getBackingStoreLocked() {\n"
     "        if (mBackingStore != null && mBackingStore.isClosed()) { // koa3ct: closed in-process\n"
     "            mBackingStore = null;\n"
     "            mKeyToIndexMap.clear();\n"
     "        }\n"
     "        if (mBackingStore == null) {\n"),
]
for rel, old, new in P:
    s = open(rel, encoding="utf-8").read()
    if new in s: print("already:", rel); continue
    if s.count(old) != 1: sys.exit("ERROR: anchor not found in " + rel)
    open(rel, "w", encoding="utf-8").write(s.replace(old, new)); print("patched:", rel)

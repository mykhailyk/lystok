#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# koa3ct: no app dexopt during boot. In the container every boot ran performDexOptUpgrade for all
# installed apps (86 s of a ~145 s boot on the Kindle's Cortex-A7, 200 s inside the 400 MB memory
# cgroup). Apps are compiled at install time and by the idle background job; ART falls back to the
# JIT/interpreter for a stale oat file. persist.koa3.boot_dexopt=true restores the AOSP behaviour.
import sys
rel = "frameworks/base/services/core/java/com/android/server/pm/PackageManagerService.java"
old = ('    public void updatePackagesIfNeeded() {\n'
       '        enforceSystemOrRoot("Only the system can request package update");\n')
new = old + ('        if (SystemProperties.getBoolean("ro.koa3.container", false)\n'
             '                && !SystemProperties.getBoolean("persist.koa3.boot_dexopt", false)) {\n'
             '            Slog.i(TAG, "koa3ct: boot-time app dexopt skipped");  // koa3ct-pm-edits.py\n'
             '            return;\n'
             '        }\n')
s = open(rel, encoding="utf-8").read()
if new in s: print("already:", rel); sys.exit(0)
if s.count(old) != 1: sys.exit("ERROR: anchor not found in " + rel)
open(rel, "w", encoding="utf-8").write(s.replace(old, new)); print("patched:", rel)

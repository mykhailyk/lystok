#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# koa3ct: SurfaceFlinger must not run SCHED_FIFO here. With no GPU the PW3 composer composes every
# 1264x1680 frame on the CPU inside SurfaceFlinger, and an RT thread starves the whole Kindle
# ("sched: RT throttling activated", network gone, watchdog reboot; 2026-12-08 runs).
# Every `if (sched_setscheduler(..., SCHED_FIFO, ...)` becomes a no-op; threads stay SCHED_OTHER
# at their nice priority (PRIORITY_URGENT_DISPLAY), which is enough for an E-Ink panel.
import re, sys
FILES = [
    "frameworks/native/services/surfaceflinger/main_surfaceflinger.cpp",
    "frameworks/native/services/surfaceflinger/DispSync.cpp",
    "frameworks/native/services/surfaceflinger/SurfaceFlinger.cpp",
    "frameworks/native/services/surfaceflinger/SurfaceFlinger_hwc1.cpp",
]
OLD = "false /* koa3ct: CPU composition, no RT */ && "
# parenthesised: clang -Wunreachable-code (-Werror) accepts (false) as explicitly dead code
MARK = "(false) /* koa3ct: CPU composition, no RT */ && "
pat = re.compile(r"if \((sched_setscheduler\([^;\n]*SCHED_FIFO)")
total = 0
for rel in FILES:
    try:
        s = open(rel, encoding="utf-8").read()
    except FileNotFoundError:
        print("absent:", rel); continue
    if OLD in s and MARK not in s:
        s = s.replace(OLD, MARK); open(rel, "w", encoding="utf-8").write(s); print("remarked:", rel)
    n = len(pat.findall(s))
    if n == 0:
        print("already:" if MARK in s else "none:", rel); continue
    s = pat.sub(lambda m: "if (" + MARK + m.group(1), s)
    open(rel, "w", encoding="utf-8").write(s); total += n
    print("patched %d:" % n, rel)
if total == 0 and not any(MARK in open(f, encoding="utf-8").read() for f in FILES if __import__("os").path.exists(f)):
    sys.exit("ERROR: no SCHED_FIFO call found")

#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# koa3ct: the stock Lab126 EPDC driver has no Android-info ioctl (Readom kernel addition); in the
# container the Kindle has already loaded the waveform and drives the panel, so accept that.
import sys
rel = "device/amazon/pw3/gralloc/framebuffer.cpp"
old = "    if (rc < 0) return -errno;\n#ifdef READOM_KOA3_EPDC\n    return koa3::validStartup(info, screen) ? 0 : -ENOTSUP;"
new = ("    if (rc < 0 && (errno == EINVAL || errno == ENOTTY) &&\n"
       "        property_get_bool(\"ro.koa3.container\", false)) {\n"
       "        ALOGI(\"EPDC: stock Kindle driver (no Android info ioctl), panel already initialised by the host\");\n"
       "        return 0;  // koa3ct\n"
       "    }\n" + old)
s = open(rel).read()
if new in s: print("already:", rel); sys.exit(0)
if s.count(old) != 1: sys.exit("ERROR: anchor not found in " + rel)
open(rel, "w").write(s.replace(old, new)); print("patched:", rel)

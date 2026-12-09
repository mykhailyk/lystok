#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# koa3ct: the Kindle (powerd + its screensaver) owns panel power and the sleep picture.
# In the container Android must not blank /dev/graphics/fb0 nor draw its own sleep picture.
import sys
rel = "device/amazon/pw3/composer/composer.cpp"
old = ("    if(!on&&d->panel)d->panel->sleep(d->framebuffer);\n"
       "    if(ioctl(d->blankFd,FBIOBLANK,on?FB_BLANK_UNBLANK:FB_BLANK_POWERDOWN)<0)return -errno;\n")
new = ("    const bool koa3ct=property_get_bool(\"ro.koa3.container\",false);  // Kindle owns panel power\n"
       "    if(!on&&d->panel&&!koa3ct)d->panel->sleep(d->framebuffer);\n"
       "    if(!koa3ct&&ioctl(d->blankFd,FBIOBLANK,on?FB_BLANK_UNBLANK:FB_BLANK_POWERDOWN)<0)return -errno;\n")
s = open(rel).read()
if new in s: print("already:", rel); sys.exit(0)
if s.count(old) != 1: sys.exit("ERROR: anchor not found in " + rel)
open(rel, "w").write(s.replace(old, new)); print("patched:", rel)

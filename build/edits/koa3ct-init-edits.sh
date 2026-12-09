#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# koa3ct: init on the stock 4.1.15 Kindle kernel (no mmap_rnd_bits, no ambient capabilities)
set -e
f=system/core/init/init.cpp
grep -q 'koa3ct: no mmap_rnd_bits' $f || sed -i 's|^#elif defined(__arm__) \|\| defined(__i386__)$|#elif defined(__arm__) \|\| defined(__i386__)\n    if (access(MMAP_RND_PATH, F_OK) != 0) {\n        LOG(WARNING) << "koa3ct: no mmap_rnd_bits in this kernel (< 4.5), leaving ASLR defaults";\n        return 0;\n    }|' $f
grep -n -A4 'koa3ct: no mmap_rnd_bits' $f | head -6
f=system/core/init/service.cpp
grep -q 'koa3ct: kernel without ambient' $f || python3 - "$f" <<'P'
import sys
p=sys.argv[1]; s=open(p).read()
old='''    if (!CapAmbientSupported()) {
        *err = "capabilities requested but the kernel does not support ambient capabilities";
        return false;
    }'''
new='''    if (!CapAmbientSupported()) {
        // koa3ct: kernel without ambient capabilities (< 4.3): run the service without extra capabilities
        LOG(WARNING) << "capabilities ignored for " << name_ << ": kernel has no ambient capabilities";
        return true;
    }'''
assert old in s; open(p,'w').write(s.replace(old,new))
P
grep -n -B1 -A3 'koa3ct: kernel without ambient' $f

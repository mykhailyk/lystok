#!/bin/bash
# Build staging ashmem from the Amazon 4.1.15 source as out-of-tree module "koa3_ashmem" (/dev/ashmem)
# for the stock KOA3 kernel. Unexported symbols via kallsyms_lookup_name trampolines (TRAMP=...).
set -euo pipefail
K=$HOME/koa3-kernel-build
S=$K/source/drivers/staging/android
W=$HOME/koa3-81ct/kmod/ashmem
TC=/mnt/build-share/aosp-gcc49/bin/arm-linux-androidkernel-
TRAMP="${TRAMP:-}"
rm -rf "$W"; mkdir -p "$W/uapi"; cp "$S"/ashmem.c "$S"/ashmem.h "$W"/; cp "$S"/uapi/ashmem.h "$W"/uapi/
cd "$W"
grep -n -E "device_initcall|module_init|module_exit|^static int __init|^static void __exit" ashmem.c || true
sed -i 's|^device_initcall(ashmem_init);|module_init(ashmem_init);|' ashmem.c
grep -q 'module_exit' ashmem.c || cat >> ashmem.c <<'X'

static void __exit koa3_ashmem_exit(void)
{
	unregister_shrinker(&ashmem_shrinker);
	misc_deregister(&ashmem_misc);
	kmem_cache_destroy(ashmem_range_cachep);
	kmem_cache_destroy(ashmem_area_cachep);
}
module_exit(koa3_ashmem_exit);
X
grep -q MODULE_LICENSE ashmem.c || echo 'MODULE_LICENSE("GPL");' >> ashmem.c
if [ -n "$TRAMP" ]; then
  sed -i '/^static int __init ashmem_init(void)/,/^{/{s|^{|{\n\tif (koa3_tramp_resolve()) return -ENOENT;|}' ashmem.c
  sed -i '0,/^#include/s|^#include|int koa3_tramp_resolve(void);\n#include|' ashmem.c
  { printf '%s\n' '#include <linux/module.h>' '#include <linux/kallsyms.h>'
    for s in $TRAMP; do
      printf 'void *koa3a_p_%s;\n' "$s"
      printf 'asm(".text\\n.align 2\\n.global %s\\n.type %s,%%function\\n%s:\\n\\tldr ip, =koa3a_p_%s\\n\\tldr ip, [ip]\\n\\tbx ip\\n.ltorg\\n");\n' "$s" "$s" "$s" "$s"
    done
    printf '%s\n' 'int koa3_tramp_resolve(void) {'
    for s in $TRAMP; do printf '  koa3a_p_%s = (void *)kallsyms_lookup_name("%s");\n  if (!koa3a_p_%s) { pr_err("koa3_ashmem: missing %s\\n"); return -1; }\n' "$s" "$s" "$s" "$s"; done
    printf '%s\n' '  return 0;' '}'; } > koa3_tramp.c
  printf 'obj-m := koa3_ashmem.o\nkoa3_ashmem-objs := ashmem.o koa3_tramp.o\n' > Kbuild
else
  printf 'obj-m := koa3_ashmem.o\nkoa3_ashmem-objs := ashmem.o\n' > Kbuild
fi
echo 'ccflags-y += -I$(src)' >> Kbuild
make -C "$K/source" O="$K/output" ARCH=arm CROSS_COMPILE="$TC" KCFLAGS='-fno-pic -fno-pie' M="$W" modules 2>&1 | grep -E "WARNING|error|Error|LD \[M\]" || true
ls -la "$W"/*.ko 2>/dev/null || true

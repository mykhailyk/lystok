#!/bin/bash
# Build Readom/Codex Oreo binder (multi-device, SG, FDA) as an out-of-tree module "koa3_binder"
# for the STOCK KOA3 kernel 4.1.15-lab126 (config identical to device /proc/config.gz).
# Unexported kernel symbols are reached through ARM trampolines filled by kallsyms_lookup_name().
set -euo pipefail
S=$HOME/koa3-android81/linux-android81/drivers/android
K=$HOME/koa3-kernel-build
W=$HOME/koa3-81ct/kmod/binder
TC=/mnt/build-share/aosp-gcc49/bin/arm-linux-androidkernel-
TRAMP="${TRAMP:-}"
rm -rf "$W"; mkdir -p "$W"; cp "$S"/binder.c "$S"/binder.h "$S"/binder_trace.h "$W"/; cp -r "$S"/uapi "$W"/
cd "$W"
sed -i 's|^device_initcall(binder_init);|module_init(binder_init);|' binder.c
sed -i 's|debugfs_create_dir("binder", NULL)|debugfs_create_dir("koa3_binder", NULL)|' binder.c
sed -i 's|create_singlethread_workqueue("binder")|create_singlethread_workqueue("koa3_binder")|' binder.c
# forget the context-manager uid when the manager goes away (restartable container; VeraDroid did the same)
sed -i 's|^\(\t*\)context->binder_context_mgr_node = NULL;$|\1context->binder_context_mgr_node = NULL;\n\1context->binder_context_mgr_uid = INVALID_UID;   /* koa3 */|' binder.c
grep -q 'binder_context_mgr_uid = INVALID_UID;   /\* koa3 \*/' binder.c || { echo "mgr uid reset not applied"; exit 1; }
cat >> binder.c <<'X'

static void __exit koa3_binder_exit(void)
{
	struct binder_device *device;
	struct hlist_node *tmp;

	hlist_for_each_entry_safe(device, tmp, &binder_devices, hlist) {
		misc_deregister(&device->miscdev);
		hlist_del(&device->hlist);
		kfree(device);
	}
	debugfs_remove_recursive(binder_debugfs_dir_entry_root);
	destroy_workqueue(binder_deferred_workqueue);
}
module_exit(koa3_binder_exit);
MODULE_DESCRIPTION("Oreo binder for KOA3 Android 8.1 container (stock 4.1.15-lab126)");
X
if [ -n "$TRAMP" ]; then
  sed -i '/^static int __init binder_init(void)/,/^{/{s|^{|{\n\tif (koa3_tramp_resolve()) return -ENOENT;|}' binder.c
  sed -i '0,/^#include/s|^#include|int koa3_tramp_resolve(void);\n#include|' binder.c
  {
    printf '%s\n' '#include <linux/module.h>' '#include <linux/kallsyms.h>'
    for s in $TRAMP; do
      printf 'void *koa3_p_%s;\n' "$s"
      printf 'asm(".text\\n.align 2\\n.global %s\\n.type %s,%%function\\n%s:\\n\\tldr ip, =koa3_p_%s\\n\\tldr ip, [ip]\\n\\tbx ip\\n.ltorg\\n");\n' "$s" "$s" "$s" "$s"
    done
    printf '%s\n' 'int koa3_tramp_resolve(void) {'
    for s in $TRAMP; do
      printf '  koa3_p_%s = (void *)kallsyms_lookup_name("%s");\n  if (!koa3_p_%s) { pr_err("koa3_binder: missing %s\\n"); return -1; }\n' "$s" "$s" "$s" "$s"
    done
    printf '%s\n' '  return 0;' '}'
  } > koa3_tramp.c
  echo 'obj-m := koa3_binder.o
koa3_binder-objs := binder.o koa3_tramp.o' > Kbuild
else
  echo 'obj-m := koa3_binder.o
koa3_binder-objs := binder.o' > Kbuild
fi
echo 'ccflags-y += -I$(src) -DCONFIG_ANDROID_BINDER_DEVICES="\"binder,hwbinder,vndbinder\""' >> Kbuild
# Codex/Readom KOA3 Android 8.1 userspace uses TARGET_USES_64_BIT_BINDER := false (protocol 7)
[ "${BINDER32:-1}" = 1 ] && echo 'ccflags-y += -DCONFIG_ANDROID_BINDER_IPC_32BIT=1' >> Kbuild
make -C "$K/source" O="$K/output" ARCH=arm CROSS_COMPILE="$TC" KCFLAGS='-fno-pic -fno-pie' M="$W" modules 2>&1 | tail -40
ls -la "$W"/*.ko 2>/dev/null || true

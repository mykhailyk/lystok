# Architecture

```
Kindle (stock kernel 4.1.15-lab126, FW 5.18.2.1.1)
├─ Kindle userspace: powerd, wifid, cmd, (framework/UI paused while Android shows)
├─ koa3ct.sh (host launcher, busybox sh)
│   ├─ insmod koa3_binder32.ko (k81binder/hwbinder/vndbinder), koa3_ashmem.ko
│   ├─ loop-mount system.img (ro), root.img, data.img (ext4) from /mnt/us/koa3ct
│   ├─ unshare -m -p --fork → pivot_root → Android /init
│   ├─ guards: memory (2 s), activity/battery/route/RT/logs (10 s), switch file
│   └─ power bridge: powerd goingToScreenSaver/outOfScreenSaver → Android SLEEP/WAKEUP
└─ Android 8.1 container (same network namespace as the Kindle)
    ├─ netd no-op, EthernetNetworkFactory + Koa3HostNet: Kindle wlan0 as "Ethernet"
    ├─ libcore: AF_INET6 → AF_INET fallback (kernel without IPv6)
    ├─ hwui GL off (software Canvas), HARDWARE bitmaps → RGB_565 for apps
    ├─ SurfaceFlinger without SCHED_FIFO; PW3 composer composes luma on the CPU
    ├─ gralloc/framebuffer: EPDC region updates on /dev/graphics/fb0 (stock mxc_epdc driver)
    └─ Koa3Kindle app: writes /data/system/koa3ct.switch (pause) or powers Android off
```

## Lifecycle

| Action | What happens | Time |
|---|---|---|
| Start (library scriptlet) | pause Kindle UI, mount, boot Android | ~2 min |
| Pause (app) | Android screen off, SIGSTOP all container processes, Kindle UI back; volumd stays stopped | ~20 s |
| Resume (scriptlet again) | pause Kindle UI, SIGCONT, Android screen on | ~20 s |
| Power off (app / power menu) | Android shuts down; launcher sees the container exit, frees loops/modules, Kindle UI back | ~40 s |
| USB cable while paused | launcher stops Android completely before USB drive mode | — |
| Kindle restart | always plain Kindle | — |

## Memory budget (512 MB)

Kindle with UI paused ~40 MB RSS; Android system ~150 MB; one app 80–110 MB (ReadEra,
PocketBook, Абук, Aurora). zram is raised from 128 to 256 MB while Android runs and restored on
stop. `ro.config.low_ram=true`, `max_cached_processes=1`, `dalvik.vm.heapsize=160m`,
`dex2oat` heap 128 MB, installs use the `extract` filter.

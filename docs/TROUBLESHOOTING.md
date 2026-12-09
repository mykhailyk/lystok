# Troubleshooting and lessons learned

The Kindle Oasis 3 has 512 MB RAM, a dual Cortex-A7 and no GPU. Most problems come from that.
The launcher keeps its logs on the Kindle in `/mnt/us/koa3ct/logs/`
(`koa3ct.log`, `logcat.txt`, `dmesg.txt`, `free.txt`; dumps every 60 s).

## The Kindle freezes (no touch, no network)

Causes found so far, each with its fix:

| Symptom | Cause | Fix |
|---|---|---|
| Freeze ~1 min after starting from the library | Android inherited open file descriptors from the Kindle scriptlet runner; zygote aborted in a loop (`Unable to construct file descriptor table`) | `koa3ct.sh` closes every fd > 2 before starting |
| Freeze during boot or animations, `sched: RT throttling activated` in dmesg | SurfaceFlinger threads run `SCHED_FIFO`; with CPU composition they starve the whole system | `koa3ct-sf-edits.py` removes the RT calls; the launcher also demotes them every 10 s |
| Freeze while a heavy app loads (swap at 0) | RAM + 256 MB zram exhausted | memory guards in the launcher (kill-all at low swap, kill -9 the biggest app below 24 MB swap); `max_cached_processes=1` |
| Freeze ~90 s into a boot started from the library | the Kindle went to sleep mid-boot | screensaver blocked until `boot_completed` |
| Silent freeze while Aurora Store or a heavy app loads (no kernel message) | Android could take the Kindle's last memory; Android's init had even moved itself into the Kindle's root memory cgroup | Android runs in its own memory cgroup (`koa3ct`, 400 MB, `use_hierarchy=1`, bound on the container's `/dev/memcg`, init.rc no longer mounts the hierarchy); `min_free_kbytes` 16 MB, `page-cluster` 0, frames capped at 10 Hz |

Recovery: hold the power button ~40 s. Android never starts by itself.

## Apps

- **Aurora Store** crashes with `Software rendering doesn't support hardware bitmaps`:
  `koa3ct-ui-edits.py` decodes `Config.HARDWARE` bitmaps of apps as `RGB_565` (not for
  system_server, whose task snapshots need real hardware bitmaps).
- **Google sign-in in Aurora** crashed with `pthread_create ... couldn't allocate mapped space`:
  the 2 GB address space (VMSPLIT_2G) is tight; `dalvik.vm.heapsize=160m` helps.
- **App not offered by Google Play** ("v (0)"): the device advertised too few features. Real
  KOA3 features are declared in `koa3-features.xml` (Wi-Fi, portrait/landscape, multi-touch).
  Apps needing Android 9+, a camera or Google Play Services still will not install/work.
- **Flutter apps** (e.g. Yakaboo) render through software OpenGL and can need >250 MB.
- **Network lost after a Wi-Fi reconnect**: fixed in `koa3ct-net-edits.py` (no second network
  agent while connected).

- **Slow apps and tap cascades**: Flutter apps (KSD, Yakaboo) draw in software and can be busy
  for seconds; taps made meanwhile used to fire later as a cascade. In the container the input
  dispatcher drops events that waited 1.5 s (`persist.koa3.stale_input_ms`, 0 = AOSP's 10 s;
  `koa3ct-input-edits.py`). `settings put system show_touches 1` marks every registered tap.

## Kindle library

- Scriptlets disappear from the library after Android ran: the catalog drops them while the UI
  is paused. The launcher re-adds `/mnt/us/documents/*.sh` with
  `lipc-set-prop com.lab126.scanner reScanFile <path>` when the Kindle UI comes back.

## Sleep and battery

- The screen never sleeps and the battery drains: `powerd preventScreenSaver` was left at 1
  (it is set during boot so the Kindle does not suspend mid-start). After `boot_completed` the
  launcher's logger enforces `KOA3CT_PREVENT_SS` (default 0) every 10 s.
- To keep the Kindle awake temporarily (long copies, tests) `touch /tmp/koa3ct/keepawake`; the
  guard honours it for at most 30 minutes, then deletes it.
- The Kindle never sleeps while Android is open: do not count touch interrupts, the cyttsp5
  controller raises one every 2 s even when idle. The launcher resets the Kindle timer only when
  Android's own `mLastUserActivityTime` (`dumpsys power`) changes.
- Sleep screen pictures must be 8-bit grey PNGs (eips); convert with `tools/png8.py`.
- A white Kindle screen after wake: redraw the home screen with
  `lipc-set-prop com.lab126.appmgrd start app://com.lab126.KPPMainApp?view=KPP_HOME`.

## Boot time

- ~85 s of every boot went to `UpdatePackagesIfNeeded` (app dexopt because the runtime reports a
  pruned dalvik-cache after each container start); `koa3ct-pm-edits.py` skips it in the container.

## Build VM

- After a VM reboot run `koa3ct-chroot-mounts.sh` first (Jack fails without `/proc` in the chroot).
- Keep free space on the host: a full host disk turns the VM filesystem read-only.

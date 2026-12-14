# Changelog

## 0.2.0 (2026-12-14)

- Auto-rotate by 180 degrees from the accelerometer (the Kindle window manager is paused while
  Android runs); touch input is mirrored in the flipped position. `KOA3CT_AUTOROTATE=0` turns it off.
- Installed apps are compiled ahead of time once (`speed`); apps too big for dex2oat's 10-minute
  watchdog keep the JIT and are not retried.
- CPU minimum raised to the top frequency while Android is awake, restored on sleep and stop.
- Wi-Fi is reconnected 20 s after wake if the Kindle dropped it; zram uses two streams.
- Apps that ask for hardware bitmaps no longer crash (Launcher3 shadows).
- system_server no longer dies once at every start (closed settings generation array).

## 0.1.0 (2026-12-09)

First public version.

- Android 8.1 in a container on the stock Kindle Oasis 3 kernel (firmware 5.18.2.1.1).
- Start screen with name and version; "Back to Kindle" app (pause / power off) with an about line.
- Boot in under a minute (no boot-time dexopt, no real-time SurfaceFlinger threads).
- Kindle sleep/wake bridge, sleep pictures, automatic sleep after 10 minutes without touches.
- 400 MB memory cgroup, zram and guards so the Kindle stays responsive.
- E-Ink defaults: white wallpaper, trimmed Settings and quick settings, Touch marks tile, late
  taps dropped after 1.5 s.
- Library entries restored after Android stops; full screen refresh when the library is back.
- APKs copied into `koa3ct/apps/` are installed at the next start (a fresh Android has no store).

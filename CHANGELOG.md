# Changelog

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

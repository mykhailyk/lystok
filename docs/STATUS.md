# Status

Lystok 0.2.0, December 2026. Tested on one Kindle Oasis 3 (firmware 5.18.2.1.1).

## What was achieved

- **Android without flashing.** Android 8.1 runs in a container on the stock Kindle kernel. No
  bootloader, kernel, partition or system file of the Kindle is changed; restarting the Kindle
  gives the stock system back.
- **Fast enough to use.** Boot to the home screen in 43-59 s (it was about 4 minutes: boot-time app
  dexopt is skipped, SurfaceFlinger runs without real-time threads, CPU composition at 10 Hz).
- **Back and forth without reboots.** Pause (Android stays in memory) and resume in about 20 s each
  way; power off returns the Kindle library in about 40 s. The library keeps its entries.
- **The Kindle stays safe.** Android lives in a 400 MB memory cgroup with zram and guards; heavy
  apps that used to freeze the whole device now only slow Android down.
- **Behaves like an e-reader.** Power button and automatic sleep after 10 minutes, a sleep picture
  that costs no power, Android follows the Kindle's sleep/wake, the frontlight follows Android's
  brightness slider, the battery level is real, Wi-Fi is the Kindle's own connection.
- **Turns with the Kindle.** The page keys can be on either side: the screen turns by 180 degrees
  from the accelerometer and touch input is mirrored to match.
- **Apps start faster.** Installed apps are compiled ahead of time (`speed`) once per system build;
  apps too large for dex2oat's 10-minute watchdog (Librarius) keep the JIT.
- **Made for E-Ink.** White wallpaper, no animations, Settings without entries that cannot work in a
  container, touch marks (switchable from quick settings), and late taps dropped instead of
  firing as a cascade.

## Tested apps

| App | Result |
|---|---|
| ReadEra | works |
| PocketBook Reader | works |
| KOReader | works |
| FBReader | works |
| Moon+ Reader | works |
| Абук (Abuk) | works (after Google sign-in in Aurora) |
| Librarius | works; first start takes up to 1.5 min, taps take 2-4 s under memory pressure |
| КСД (KSD) | works but slow: a Flutter app drawing in software (95 % CPU) |
| Via browser | works; the system WebView is 61 (2017), some modern sites break |
| Aurora Store | works (anonymous or own account; device spoofing needed for some apps) |
| Yakaboo | not usable: Flutter, needs more than 250 MB and is too slow |
| Firefox | does not fit: 230 MB download, too much storage and memory |

Formats checked with the bundled readers: EPUB, FB2, TXT, PDF, DOCX.

## Known problems

- **Memory.** 512 MB are shared with the Kindle; one reading app at a time. Apps that need more
  than ~250 MB are stopped by the guard.
- **Flutter apps are slow.** They render on the CPU (no GPU), several seconds per screen.
- **Old WebView.** Android 8.1's WebView 61 cannot be updated by Play; browsers and in-app web pages
  that need newer web features fail.
- **No Google Play Services.** Apps that sign in or buy through Google may not work.
- **USB.** Plugging into a computer in drive mode while Android runs would pull the storage from
  under it; a paused Android is stopped first, a running one is not.
- **First boot after an update** takes up to 2 minutes, and the apps are compiled again in the
  background for up to an hour (they open more slowly until then).
- **Freezes.** Whole-device freezes under heavy load were seen before the memory cgroup; none
  since. A forced restart (hold the power button ~40 s) always recovers.
- **Only one device tested.** Other Kindle models and firmware versions are unknown territory.
- **Build reproducibility.** Building needs the AOSP 8.1 tree with the KOA3 device tree and about
  150 GB of disk; prebuilt images are in the GitHub releases. A clean install from the release
  package (empty `data.img`) was tested: boot in 70 s, defaults applied, APK drop-in works.

<h1 align="center">Lystok</h1>

<p align="center"><b>Android 8.1 next to the stock system of a jailbroken Kindle Oasis 3.</b><br>
Third-party reading apps on the E-Ink screen, and the normal Kindle back at any time.</p>

<p align="center">
  <img src="docs/img/splash.png" alt="Lystok start screen" width="300">
  &nbsp;&nbsp;
  <img src="docs/img/home.png" alt="Android home screen on the Kindle" width="300">
</p>

- Maintainer: [@mykhailyk](https://github.com/mykhailyk)
- Version: 0.2.0 (see [CHANGELOG.md](CHANGELOG.md))
- License: GPL-3.0-or-later ([LICENSE](LICENSE), [THIRD_PARTY.md](THIRD_PARTY.md))

> Lystok is not affiliated with, endorsed or sponsored by Amazon. "Kindle" and "Kindle Oasis" are
> trademarks of Amazon.com, Inc. or its affiliates and are used here only to name the device.
> This repository contains no Amazon firmware, kernel images, kernel modules or files extracted
> from Amazon software. Jailbreaking and running third-party software is at your own risk.

> **Experimental, no warranty.** Lystok is a hobby project tested on one device. It is provided
> "as is", without warranty of any kind (GPL-3.0, sections 15-16). It does not flash anything,
> but you can still lose data on the Kindle. There is no guaranteed support: issues and pull
> requests are welcome, answers come when time allows.

## What it is

Nothing is flashed: no bootloader, kernel or partition changes. Android runs as a container
(`unshare` + `pivot_root`) on the **stock Kindle kernel** (4.1.15-lab126, firmware 5.18.2.1.1),
from image files on the Kindle user storage. The Kindle UI is paused while Android runs and comes
back when Android pauses or stops; restarting the Kindle always gives the plain Kindle back.

*Lystok* is Ukrainian for "a leaf", as in a page of a book.

| Device | Firmware | Android | State |
|---|---|---|---|
| Kindle Oasis 3 (2019, KOA3) | 5.18.2.1.1, jailbroken | 8.1.0 (AOSP, userdebug) | works on the author's device |

Other models and firmware versions are untested. See [docs/STATUS.md](docs/STATUS.md) for the
tested apps, what was achieved and the known problems.

## Features

- Boots to the Android home screen in about 1 minute, with a start screen while it boots.
- E-Ink output through a CPU composer (the i.MX7D has no usable GPU), partial refresh of the
  changed areas, 10 frames/s.
- Touch, page-turn keys, and the power button: the Kindle sleeps and wakes, Android follows. The
  Kindle sleeps after 10 minutes without touches; a sleep picture is shown (E-Ink keeps it without
  power) and the Android page comes back on wake.
- The screen turns by 180 degrees with the Kindle (accelerometer), and touches follow it.
- Installed apps are compiled ahead of time in the background once per system build, and the
  CPU stays at its top frequency while Android is awake.
- Network: Android uses the Kindle's own Wi-Fi connection (seen as Ethernet inside Android).
- Google Play apps through Aurora Store; no Google Play Services.
- **Back to Kindle** app: *Pause* (Android stays in memory, Kindle UI back in ~20 s, resume in
  ~20 s) or *Power off* (Kindle UI back in ~40 s). No Kindle reboot needed.
- Memory safety for the Kindle: Android runs in its own 400 MB memory cgroup with zram, plus
  guards that stop runaway apps, so the Kindle itself keeps working under memory pressure.
- E-Ink-friendly defaults: white wallpaper, no animations, Settings and quick settings without the
  entries a container cannot use, brightness slider drives the Kindle frontlight, touch marks
  (a mark flashes where a tap landed; *Touch marks* quick settings tile), and taps that waited
  more than 1.5 s behind a busy app are dropped instead of firing later.

## How it works

```
Kindle Oasis 3: stock Linux 4.1.15-lab126, stock firmware
├─ Kindle UI, framework (cvm), library ............ paused while Android runs
├─ powerd, wpa_supplicant/Wi-Fi, volumd ........... keep running (Kindle owns power and Wi-Fi)
├─ koa3ct.sh (busybox sh, root) ................... launcher: kindle/koa3ct/
│   ├─ binder + ashmem out-of-tree modules ........ build/kmod/
│   ├─ memory cgroup "koa3ct" (400 MB), zram, guards
│   ├─ power bridge: Kindle sleep/wake -> Android, sleep picture, activity -> Kindle timer
│   └─ unshare (mount, pid) + pivot_root -> Android /init
└─ Android 8.1 (root.img, system.img, data.img)
    ├─ CPU composer -> EPDC framebuffer (8-bit luma, E-Ink update ioctls)
    ├─ hostnet: Kindle wlan0 registered as is, netd changes are no-ops
    └─ Back to Kindle app (pause / power off)
```

Details: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). Problems and fixes found on the way:
[docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md).

## Repository layout

| Path | Contents |
|---|---|
| `kindle/koa3ct/` | launcher run on the Kindle (`koa3ct.sh start\|stop\|pause\|resume\|status`), `ash.sh` (shell inside Android), start/stop screens |
| `kindle/scriptlets/` | Kindle library entries: "Lystok: Start Android", optional key-only SSH on/off |
| `kindle/koa3-ssh/` | example `allow.txt` / `authorized_keys` for the SSH scriptlets |
| `build/edits/` | edits applied to an AOSP 8.1 tree in an overlay, build command, image packaging |
| `build/apps/` | "Back to Kindle" system app, device overlay (wallpaper, configs) |
| `build/kmod/` | binder/ashmem out-of-tree modules for the stock kernel |
| `tools/` | `make-splash.swift` (start screens), `png8.py` (sleep pictures), `check.sh` (static checks) |
| `docs/` | architecture, status, troubleshooting |

## Requirements

- Kindle Oasis 3, firmware 5.18.2.1.1, **jailbroken**, with a way to run `.sh` documents from the
  library (scriptlets).
- About 4 GB free on the Kindle (images: system 1 GB, data 2 GB, root 64 MB, swap optional).
- `vdkaf` from [VeraDroid](https://github.com/xyc0677/veradroid): answers the Kindle framework's
  `frameworkStarted` while the Kindle UI is paused. Not included; see `VDKAF=` in `koa3ct.sh`.
- To build the images: an x86-64 Linux machine or VM (Lima on Apple Silicon works), about 150 GB of
  disk, an AOSP 8.1 tree with a KOA3 device tree (see [Building](#building)), and the Amazon KOA3
  kernel GPL source release for the binder/ashmem modules.

## Building

Prebuilt images are attached to the [GitHub releases](https://github.com/mykhailyk/lystok/releases)
(`lystok-<version>-koa3.zip` with `INSTALL.txt`). To build them yourself:

1. **AOSP tree.** Lystok builds on an AOSP 8.1.0 tree prepared for the Kindle by
   [Readom](https://github.com/hbyxabc/readom) (Apache-2.0): Readom's `device/amazon/pw3` display
   stack (EPDC panel, CPU composer) plus a KOA3 device tree (`device/amazon/koa3`), published as
   the `koa3` branch of [mykhailyk/readom](https://github.com/mykhailyk/readom/tree/koa3). Container-specific framework patches come from
   [redroid-patches](https://github.com/remote-android/redroid-patches) (android-8.1.0_r81).
2. **Lystok edits.** Run every script in `build/edits/` (Python `*-edits.py`, shell `*-edits.sh`)
   from the AOSP root. `koa3ct-ovl.sh` runs them in an overlay so the base tree stays untouched:

   ```sh
   export KOA3_AOSP_SRC=/path/to/aosp KOA3_OVL=/path/to/overlay
   sudo bash build/edits/koa3ct-chroot-mounts.sh          # once per VM boot
   sudo bash build/edits/koa3ct-ovl.sh 'python3 /build-share/koa3ct-net-edits.py'   # etc.
   sudo bash build/edits/koa3ct-ovl.sh 'bash /build-share/koa3ct-build-cmd.sh'
   echo 0.2.0 > /build-share/LYSTOK_VERSION
   sudo bash build/edits/make-koa3ct-images-vm.sh         # -> system.img, root.img, SHA256SUMS
   ```
3. **Kernel modules.** `build/kmod/` builds `koa3_binder32.ko` and `koa3_ashmem.ko` against the
   Amazon kernel source for firmware 5.18.2.1.1.

## Installing

Easiest: download the release zip and follow its `INSTALL.txt`. From your own build:

1. Back up the whole Kindle user storage.
2. Copy to `/mnt/us/koa3ct/` on the Kindle: `system.img`, `root.img`, an empty 2 GB ext4
   `data.img` (`mkfs.ext4 -L koa3ct-data data.img 2G`), `kmod/*.ko`, `vdkaf`, everything in
   `kindle/koa3ct/`, and optionally sleep pictures in `screensaver/` (8-bit grey PNG, 1264x1680,
   see `tools/png8.py`).
3. Copy `kindle/scriptlets/KOA3-Android-Start.sh` to `/mnt/us/documents/`.
4. Charge the Kindle, eject USB, open "Lystok: Start Android" in the library.

Installing apps: copy `.apk` files over USB into `koa3ct/apps/`; they are installed the next time
Android starts (then moved to `koa3ct/apps/installed/`). Install a browser or Aurora Store first.

To go back: open **Back to Kindle** in Android, or restart the Kindle. To remove Lystok, delete
`/mnt/us/koa3ct/` and the scriptlet; nothing else on the Kindle is changed.

## Safety

- Keep a backup of the Kindle user storage.
- Do not connect USB in drive mode while Android runs: the images live on the user storage. A
  *paused* Android is stopped automatically when a cable is plugged in.
- Charge first: the launcher refuses to start below ~15 % and stops Android at 10 %.
- The optional SSH scriptlets open key-only access for one listed IP address; read
  [SECURITY.md](SECURITY.md).

### Security of Android 8.1

Android 8.1 has had no security updates since 2021 and its WebView is version 61 (2017). Use
Lystok for reading. Do not use it for banking, payments, important accounts or untrusted APKs.
Android runs as root inside the container and shares the Kindle's network connection, so an app
you install can reach what the Kindle can reach.

## How it was made

Lystok was built by [@mykhailyk](https://github.com/mykhailyk) with AI coding agents:
[OpenAI Codex](https://openai.com/codex/) (the KOA3 device tree and the first boot of Android on
the Kindle) and [Claude Code](https://claude.com/claude-code) by Anthropic (the container
launcher, memory and power work, E-Ink tuning, packaging and documentation). Every change was run
and tested on the real device; commits made with an agent name it as a co-author.

## Credits

Lystok stands on the work of others; see [THIRD_PARTY.md](THIRD_PARTY.md):
[AOSP](https://source.android.com),
[Readom](https://github.com/hbyxabc/readom) (Android 8.1 for Kindle, PW3 display stack),
[VeraDroid](https://github.com/xyc0677/veradroid) (`vdkaf`, the hostnet idea in `Koa3HostNet.java`),
[redroid](https://github.com/remote-android/redroid-patches) (container patches),
[Aurora Store](https://gitlab.com/AuroraOSS/AuroraStore).

## License

Lystok's own code is GPL-3.0-or-later (SPDX headers in the files). Edits to AOSP and Readom files
keep the license of the file they change (Apache-2.0). Third-party components: [THIRD_PARTY.md](THIRD_PARTY.md).

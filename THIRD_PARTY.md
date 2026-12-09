# Third-party components and credits

Lystok's own code is GPL-3.0-or-later. It changes or depends on the following projects.

| Component | Used for | License | Where |
|---|---|---|---|
| [Android Open Source Project](https://source.android.com) 8.1.0 | the Android system | Apache-2.0 (most), others per file | edited by `build/edits/*` (edits keep the file's license) |
| [Readom](https://github.com/hbyxabc/readom) | Android 8.1 for Kindle: `device/amazon/pw3` display stack (EPDC panel, CPU composer), build tooling | Apache-2.0 | base tree; `koa3ct-composer-edits.py`, `koa3ct-display-edits.py` edit its files |
| [VeraDroid](https://github.com/xyc0677/veradroid) by ajie | `vdkaf` (Kindle framework stand-in while the Kindle UI is paused); the hostnet approach | GPL-3.0-or-later | `vdkaf` is a runtime dependency, not included; `build/edits/Koa3HostNet.java` is adapted from `VdHostNet.java` |
| [redroid-patches](https://github.com/remote-android/redroid-patches) | running AOSP in a container (android-8.1.0_r81) | no license file upstream; patches to Apache-2.0 AOSP sources | applied to the base tree |
| Linux binder and ashmem drivers | out-of-tree modules for the stock kernel | GPL-2.0 | `build/kmod/` builds them from the Amazon kernel GPL source release |
| [Aurora Store](https://gitlab.com/AuroraOSS/AuroraStore) | installing Play apps (installed by the user) | GPL-3.0 | not included |
| [Dropbear SSH](https://matt.ucc.asn.au/dropbear/dropbear.html) | optional SSH scriptlets | MIT | not included; a static `dropbearmulti` is expected in `koa3-ssh/` |

Sleep pictures: Lystok ships none. Amazon's own screensaver images stay on the device and are not
redistributed; `tools/png8.py` only converts pictures locally.

"Kindle" and "Kindle Oasis" are trademarks of Amazon.com, Inc. or its affiliates. Lystok is not
affiliated with, endorsed or sponsored by Amazon.

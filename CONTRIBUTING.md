# Contributing

Issues and pull requests are welcome. Lystok is a hobby project tested on one device, so please
include:

- the Kindle model and firmware version;
- what you did and what happened;
- `/mnt/us/koa3ct/logs/koa3ct.log` (and `logcat.txt` / `dmesg.txt` from the same folder when
  Android misbehaves). Check them for personal data first.

Code:

- Shell scripts run under the Kindle's busybox `sh`: keep them POSIX, no bashisms in
  `kindle/`. Comments in English.
- Every AOSP change is a small, re-runnable edit script in `build/edits/` that checks its anchor
  and says `patched:` / `already:`. Guard container-only behaviour with `ro.koa3.container`.
- Run `sh tools/check.sh` before sending a change.
- New files: `SPDX-License-Identifier: GPL-3.0-or-later` header.

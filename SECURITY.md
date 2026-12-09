# Security

## What Lystok changes on the Kindle

- Nothing outside `/mnt/us/koa3ct/` (images, launcher, logs) and `/tmp/koa3ct/` (runtime state).
- While Android runs: two kernel modules (binder, ashmem), a memory cgroup, zram size, two VM
  sysctls (`min_free_kbytes`, `page-cluster`), the Kindle UI paused. All are undone on stop; a
  Kindle restart undoes them in any case.
- Android runs as root inside the container and shares the Kindle's network stack (no network
  namespace on the stock kernel). Treat apps you install in Android as running on the Kindle.

## Optional SSH scriptlets

`Lystok: SSH on` starts Dropbear on `wlan0:2222` for development:

- key-only (no passwords), keys from `koa3-ssh/authorized_keys`;
- one `iptables` ACCEPT rule for the single IP address in `koa3-ssh/allow.txt`;
- switches itself off after 4 hours, with `Lystok: SSH off`, or on a Kindle restart.

Do not use it on untrusted networks. Never commit real keys or addresses: only the `*.example`
files belong in the repository.

## Reporting a problem

Please report security issues privately through GitHub's "Report a vulnerability" (Security tab)
rather than in a public issue.

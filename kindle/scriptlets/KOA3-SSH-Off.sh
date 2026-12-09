#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Name: Lystok: SSH off
# Author: Yurii Mykhailyk (Lystok, GPL-3.0-or-later)
{
PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH; export PATH
K=/mnt/us/koa3-ssh
R=/tmp/koa3-ssh
exec >>"$K/log.txt" 2>&1
echo "==== $(date) ssh-off"
[ -f "$R/server.log" ] && cp "$R/server.log" "$K/server.log"
[ -f "$R/server.pid" ] && kill "$(cat "$R/server.pid")" 2>/dev/null
[ -f "$R/rule.src" ] && iptables -D INPUT -i wlan0 -s "$(cat "$R/rule.src")/32" -p tcp --dport 2222 -j ACCEPT
[ -f "$R/expire.pid" ] && [ "$(cat "$R/expire.pid")" != "$PPID" ] && kill "$(cat "$R/expire.pid")" 2>/dev/null
rm -f "$R/server.pid" "$R/rule.src" "$R/expire.pid" "$R/dropbearmulti" "/var/local/koa3-ssh/auth/authorized_keys" "$R/expire.sh" "$R/passwd" "$R/server.log"
rmdir "$R" 2>/dev/null
iptables -S INPUT > "$K/firewall-off.txt" 2>&1
echo "OFF $(date)" > "$K/status.txt"
[ -x /mnt/us/libkh/bin/fbink ] && /mnt/us/libkh/bin/fbink -q -m -y 30 "SSH OFF" >/dev/null 2>&1
echo "==== ok"
}

#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Name: Lystok: Start Android
# Author: Yurii Mykhailyk (Lystok, GPL-3.0-or-later)
# Starts the Android 8.1 container (koa3ct) on the stock Kindle kernel. Nothing is installed or
# changed on the Kindle system: to return to the normal Kindle, restart the Kindle (Android never
# starts by itself). Refuses to start on a low battery (koa3ct.sh checks it). Log:
# /mnt/us/koa3ct/logs/koa3ct.log
{
PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH; export PATH
B=/mnt/base-us/koa3ct
[ -f $B/koa3ct.sh ] || { echo "koa3ct is missing in $B"; exit 1; }
P=$(cat /tmp/koa3ct/pid 2>/dev/null)
if [ -n "$P" ] && kill -0 "$P" 2>/dev/null; then echo "Android is already running"; exit 0; fi
# detach: the library may kill a scriptlet's process group when it returns
if command -v setsid >/dev/null 2>&1; then
    setsid sh $B/koa3ct.sh start >/dev/null 2>&1 < /dev/null &
else
    nohup sh $B/koa3ct.sh start >/dev/null 2>&1 < /dev/null &
fi
echo "Android is starting (about 2 minutes)"
} 2>&1

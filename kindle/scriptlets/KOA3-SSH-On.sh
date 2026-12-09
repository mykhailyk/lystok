#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Name: Lystok: SSH on
# Author: Yurii Mykhailyk (Lystok, GPL-3.0-or-later)
# Key-only SSH (dropbear) on wlan0:2222 for the Mac listed in koa3-ssh/allow.txt.
# Adds ONE iptables ACCEPT rule for that IP/port; auto-off after 4 hours or by
# "Lystok: SSH off" or by Kindle restart. Nothing persistent except the host
# key in /var/local/koa3-ssh. Log/status: /mnt/us/koa3-ssh/{log,status}.txt
{
PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH; export PATH
K=/mnt/us/koa3-ssh
R=/tmp/koa3-ssh
HK=/var/local/koa3-ssh
exec >>"$K/log.txt" 2>&1
echo "==== $(date) ssh-on uid=$(id -u)"
say() { echo "MSG: $1"; [ -x /mnt/us/libkh/bin/fbink ] && /mnt/us/libkh/bin/fbink -q -m -y 30 "$1" >/dev/null 2>&1; return 0; }
st() { echo "$1" > "$K/status.txt"; }
if [ -f "$R/server.pid" ] && kill -0 "$(cat "$R/server.pid")" 2>/dev/null; then
    # the Kindle framework may have re-applied group permissions: dropbear needs 0700/0600
    chmod 700 "$HK" "$HK/auth" 2>/dev/null; chmod 600 "$HK/auth/authorized_keys" "$HK/hostkey" 2>/dev/null
    # allow.txt changed (new network / new Mac address): move the single ACCEPT rule
    NSRC=$(tr -d '\r\n ' < "$K/allow.txt"); OSRC=$(cat "$R/rule.src" 2>/dev/null)
    if echo "$NSRC" | grep -Eq '^(10|172|192)\.[0-9]+\.[0-9]+\.[0-9]+$' && [ "$NSRC" != "$OSRC" ]; then
        [ -n "$OSRC" ] && iptables -D INPUT -i wlan0 -s "$OSRC/32" -p tcp --dport 2222 -j ACCEPT 2>/dev/null
        iptables -I INPUT 1 -i wlan0 -s "$NSRC/32" -p tcp --dport 2222 -j ACCEPT && echo "$NSRC" > "$R/rule.src"
        say "SSH ON, allowed Mac changed to $NSRC"; exit 0
    fi
    say "SSH already ON: $(cat "$K/status.txt" | head -1)"; exit 0
fi
cd "$K" || { echo "no $K"; exit 1; }
sha256sum -c SHA256SUMS || { st "FAIL checksum"; say "SSH NOT started: checksum"; exit 1; }
SRC=$(tr -d '\r\n ' < allow.txt)
echo "$SRC" | grep -Eq '^(10|172|192)\.[0-9]+\.[0-9]+\.[0-9]+$' || { st "FAIL allow.txt"; say "SSH NOT started: allow.txt"; exit 1; }
IP=$(ifconfig wlan0 2>/dev/null | sed -n 's/.*inet addr:\([0-9.]*\).*/\1/p' | head -1)
[ -n "$IP" ] || { st "FAIL no wlan0 IP (Wi-Fi off?)"; say "SSH NOT started: Wi-Fi not connected"; exit 1; }
mkdir -p "$R" "$HK/auth" && chmod 700 "$R" "$HK" "$HK/auth"
# dropbear refuses keys if root's home (/tmp/root, group-writable on Kindle) is
# writable by group. Run dropbear in a private mount namespace where /etc/passwd
# gives root the home $HK (0700). The Kindle system itself is not changed.
ROOTHOME0=$(grep '^root:' /etc/passwd | cut -d: -f6)
command -v unshare >/dev/null 2>&1 || { st "FAIL no unshare"; say "SSH NOT started: no unshare"; exit 1; }
awk -F: -v OFS=: -v h="$HK" '$1=="root"{$6=h} {print}' /etc/passwd > "$R/passwd" && chmod 644 "$R/passwd"
grep '^root:' "$R/passwd"
RH=$HK
ls -ld "$RH" "$HK" "$HK/auth" "$HK/auth/authorized_keys" 2>&1
cp dropbearmulti "$R/dropbearmulti" && chmod 700 "$R/dropbearmulti"
cp authorized_keys "$HK/auth/authorized_keys" && chmod 600 "$HK/auth/authorized_keys"
[ -f "$HK/hostkey" ] || "$R/dropbearmulti" dropbearkey -t ed25519 -f "$HK/hostkey"
"$R/dropbearmulti" dropbearkey -y -f "$HK/hostkey" > "$K/hostkey-public.txt" 2>&1
iptables -S > "$K/firewall-before.txt" 2>&1
(cd / && exec setsid unshare -m sh -c 'if awk '"'"'$5=="/" && /shared:/{f=1} END{exit !f}'"'"' /proc/self/mountinfo; then echo "root mount is shared: refusing bind"; exit 1; fi; mount --bind "$1/passwd" /etc/passwd && exec "$1/dropbearmulti" dropbear -F -m -D "$2/auth" -p "$3:2222" -P "$1/server.pid" -r "$2/hostkey" -I 1800' sh "$R" "$HK" "$IP") </dev/null >"$R/server.log" 2>&1 &
sleep 3
if ! { [ -s "$R/server.pid" ] && kill -0 "$(cat "$R/server.pid")" 2>/dev/null; }; then
    cat "$R/server.log"; st "FAIL dropbear did not start"; say "SSH NOT started: dropbear"; exit 1
fi
if [ "$(grep '^root:' /etc/passwd | cut -d: -f6)" != "$ROOTHOME0" ]; then
    echo "host /etc/passwd changed: stopping"; kill "$(cat "$R/server.pid")"; sleep 1; umount /etc/passwd 2>/dev/null
    st "FAIL namespace leak"; say "SSH NOT started: namespace leak"; exit 1
fi
echo "host root home unchanged: $ROOTHOME0"
iptables -I INPUT 1 -i wlan0 -s "$SRC/32" -p tcp --dport 2222 -j ACCEPT && echo "$SRC" > "$R/rule.src"
iptables -S INPUT > "$K/firewall-after.txt" 2>&1
cat > "$R/expire.sh" <<'X'
#!/bin/sh
sleep 14400
sh /mnt/us/documents/KOA3-SSH-Off.sh
X
(cd / && exec setsid sh "$R/expire.sh") </dev/null >/dev/null 2>&1 &
echo $! > "$R/expire.pid"
st "ON $IP:2222 from $SRC until $(date -d @$(( $(date +%s) + 14400 )) 2>/dev/null || echo +4h)"
cp "$R/server.log" "$K/server.log"
say "SSH ON: $IP:2222 (key only, 4h)"
echo "==== ok"
}

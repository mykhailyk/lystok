# SPDX-License-Identifier: GPL-3.0-or-later
set -eo pipefail
export LC_ALL=C JAVA_HOME=/src/prebuilts/jdk/jdk8/linux-x86 JAVA_TOOL_OPTIONS=-Xint PW3_BUILD_GOROOT=/opt/go1.10.8-amd64
export PATH="$JAVA_HOME/bin:$PATH"
source build/envsetup.sh >/dev/null
lunch koa3-userdebug >/dev/null
echo "start $(date -u +%FT%TZ)"
# Jack server is a long-lived daemon bound to a shared localhost port: never reuse one from another
# mount namespace (it would see a different /src), and never leave ours running for Codex.
jack_kill() { prebuilts/sdk/tools/jack-admin kill-server >/dev/null 2>&1 || true; pkill -u "$(id -u)" -f jack-launcher >/dev/null 2>&1 || true; }
jack_kill
( while sleep 60; do f=$(df -Pk /src | awk 'NR==2{print $4}'); [ "$f" -lt 4194304 ] && { echo "LOW SPACE $f KB - stopping"; pkill -f ninja; exit 0; }; done ) &
MON=$!; trap "kill $MON 2>/dev/null; jack_kill" EXIT
make -j16 systemimage
rm -f out/target/product/koa3/ramdisk.img
make -j16 ramdisk
echo "done $(date -u +%FT%TZ)"
ls -la out/target/product/koa3/system.img out/target/product/koa3/ramdisk.img

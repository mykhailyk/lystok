#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# koa3ct: Android 8.1 in a container on the STOCK Kindle Oasis 3 kernel (4.1.15-lab126).
# Usage: koa3ct.sh start|stop|status
# Nothing outside /mnt/base-us/koa3ct and /tmp/koa3ct is written. All container mounts live in a
# private mount namespace and disappear with it. Kernel modules are unloaded on stop.
# Requires: VeraDroid stopped (it uses its own binder module/device names).
PATH=/usr/bin:/bin:/usr/sbin:/sbin; export PATH
B=/mnt/base-us/koa3ct            # images + modules on the Kindle user store (FAT)
T=/tmp/koa3ct                    # runtime state (tmpfs)
R=$T/root                        # container root mount point
LOG=$B/logs/koa3ct.log
mkdir -p $T $B/logs
log() { echo "[$(date '+%F %T')] $*" | tee -a $LOG; }

container_pid() {   # host pid of the container init (child of the unshare process), from $T/pid
    p=$(cat $T/pid 2>/dev/null); [ -n "$p" ] && kill -0 "$p" 2>/dev/null && { echo $p; return 0; }
    return 1
}

# Kindle UI pause/resume. Besides the library app, the Java framework (cvm, 70-110 MB) and a few
# services are stopped so Android 8.1 fits in 512 MB (as VeraDroid KINDLE_UI=stop). powerd needs
# com.lab126.kaf frameworkStarted=1 for the power key, so VeraDroid's vdkaf stands in for the framework;
# if it does not answer within 12 s the framework is started again (never lose the power key).
KS="mtp stored webreader kfxreader kfxview todo tmd rcm archive scanner stackdumpd statusbar"
VDKAF=/mnt/base-us/veradroid/bin/vdkaf; [ -e /lib/ld-linux-armhf.so.3 ] || VDKAF=/mnt/base-us/veradroid/bin/vdkaf-sf
# The Kindle framework re-applies group permissions under /var/local when it starts; dropbear then
# refuses the key (home /var/local/koa3-ssh must be 0700). Re-apply for 2 minutes after a resume.
sf_no_rt() {    # SurfaceFlinger makes its threads SCHED_FIFO (main thread on every display-on). Here it
                # composes 1264x1680 frames on the CPU (no GPU), so an RT thread starves the whole
                # Kindle: "sched: RT throttling activated", network dead, watchdog reboot (21:28 run).
    for p in $(pidof surfaceflinger 2>/dev/null); do
        for t in /proc/$p/task/*; do
            case "$(awk '{print $41}' $t/stat 2>/dev/null)" in 1|2) chrt -o -p 0 ${t##*/} 2>/dev/null;; esac
        done
    done
}
zram_size() {   # zram_size <MiB>: resize the Kindle's zram swap (runtime only; the Kindle sets 128 MiB at boot)
    want=$(( $1 * 1048576 )); cur=$(cat /sys/block/zram0/disksize 2>/dev/null)
    [ -n "$cur" ] && [ "$cur" != "$want" ] || return 0
    used=$(awk '/zram0/{print $4}' /proc/swaps); ma=$(awk '/^MemAvailable:/{print $2}' /proc/meminfo)
    [ "${ma:-0}" -gt $(( ${used:-0} + 65536 )) ] || { log "zram: not enough free memory to resize (used ${used}k)"; return 0; }
    swapoff /dev/zram0 || { log "zram: swapoff failed"; return 0; }
    # two compression streams: the i.MX7D has two cores (the Kindle leaves one)
    echo 1 > /sys/block/zram0/reset && { echo 2 > /sys/block/zram0/max_comp_streams; true; } && echo $want > /sys/block/zram0/disksize && mkswap /dev/zram0 >/dev/null && swapon /dev/zram0 \
        && log "zram: $(( cur / 1048576 )) -> $1 MiB" || log "zram: resize to $1 MiB failed"
    grep -q zram0 /proc/swaps || { echo $cur > /sys/block/zram0/disksize; mkswap /dev/zram0 >/dev/null; swapon /dev/zram0; }
}

# CPU: the ondemand governor drops to 792 MHz between touches and ramps up only after the next
# sample; Android UI work comes in short bursts. While Android is on screen keep the floor at the
# top step (996 MHz), give the Kindle its own floor back when it sleeps, pauses or stops.
cpu_fast() {
    for c in /sys/devices/system/cpu/cpu[0-9]/cpufreq; do
        [ -f $T/cpufreq.orig ] || cat $c/scaling_min_freq > $T/cpufreq.orig 2>/dev/null
        echo ${KOA3CT_CPU_MIN:-996000} > $c/scaling_min_freq 2>/dev/null
    done
    true
}
cpu_save() {
    [ -f $T/cpufreq.orig ] || return 0
    for c in /sys/devices/system/cpu/cpu[0-9]/cpufreq; do cat $T/cpufreq.orig > $c/scaling_min_freq 2>/dev/null; done
}

# Wi-Fi after wake: with the Kindle UI paused nobody asks the connection manager to reconnect,
# and once the Kindle came back from sleep without Wi-Fi (2026-12-09). 20 s after a wake, if wifid
# is not CONNECTED, ask cmd for the connection like the Kindle UI does.
wifi_check() {
    ( sleep 20; [ -f $T/asleep ] && exit 0
      st=$(lipc-get-prop com.lab126.wifid cmState 2>/dev/null)
      [ "$st" = CONNECTED ] && exit 0
      log "wifi: $st after wake, reconnecting"
      lipc-set-prop com.lab126.cmd ensureConnection wifi 2>/dev/null
      sleep 30; log "wifi: $(lipc-get-prop com.lab126.wifid cmState 2>/dev/null)" ) </dev/null >/dev/null 2>&1 &
}

ssh_perms_guard() {
    ( n=0; while [ $n -lt 24 ]; do
          chmod 700 /var/local/koa3-ssh /var/local/koa3-ssh/auth 2>/dev/null
          chmod 600 /var/local/koa3-ssh/auth/authorized_keys /var/local/koa3-ssh/hostkey 2>/dev/null
          sleep 5; n=$((n+1)); done ) </dev/null >/dev/null 2>&1 &
}
running_jobs() { initctl list 2>/dev/null | awk '$2 ~ /^start\// {print $1}'; }
# Lystok splash (splash-start.png / splash-stop.png, tools/make-splash.swift): who we are and what
# is happening while the screen would otherwise show a frozen Kindle page for a minute
splash() { [ -f $B/splash-$1.png ] && eips -f -g $B/splash-$1.png >/dev/null 2>&1; }

# APKs copied over USB into koa3ct/apps/ are installed when Android has booted, then moved to
# koa3ct/apps/installed/ (a fresh Android has no browser or store, and its own storage is not
# visible over USB). The result of each install is in the log.
apps_install() {
    ls $B/apps/*.apk >/dev/null 2>&1 || return 0
    mkdir -p $B/apps/installed
    for a in $B/apps/*.apk; do
        n=$(basename "$a")
        cat "$a" > /proc/$P/root/data/local/tmp/lystok-install.apk || continue
        r=$(sh $B/ash.sh "pm install -r /data/local/tmp/lystok-install.apk 2>&1" | tail -1)
        sh $B/ash.sh "rm -f /data/local/tmp/lystok-install.apk" >/dev/null 2>&1
        log "apps: $n: $r"
        case "$r" in Success*) mv "$a" "$B/apps/installed/$n" ;; esac
    done
}

# Ahead-of-time compile user apps (filter "speed"). Installs only extract the code and the
# background dexopt job needs an idle maintenance window the Kindle never gives, so reading apps
# ran interpreted/JIT (empty profiles; ReadEra: 12 -> 33 MB of native code, 81 s, 2026-12-11).
# Each APK path is checked once (an update gets a new path; without -f an app that is already
# compiled "speed" returns at once); list in koa3ct/apps/compiled.list. A failure is listed too:
# dex2oat's 570 s watchdog kills very large apps (Librarius, 2026-12-11) and a retry on every
# start only burns ten minutes of CPU; such an app keeps running with the JIT. The list belongs to
# one system build: a new boot image makes every odex stale (kOatBootImageOutOfDate, 2026-12-14),
# so its first line is the build date and a different date starts the list again.
apps_compile() {
    [ "${KOA3CT_COMPILE:-1}" = 1 ] || return 0
    mkdir -p $B/apps; touch $B/apps/compiled.list
    bd="# build $(sh $B/ash.sh "getprop ro.build.date.utc" 2>/dev/null | tr -d '\r')"
    [ "$(head -1 $B/apps/compiled.list)" = "$bd" ] || { echo "$bd" > $B/apps/compiled.list; log "compile: new system build, apps will be compiled again"; }
    for e in $(sh $B/ash.sh "pm list packages -3 -f" 2>/dev/null | sed -n 's/^package://p' | tr -d '\r'); do
        grep -qxF "$e" $B/apps/compiled.list && continue
        pkg=${e##*=}; t=$(date +%s)
        r=$(sh $B/ash.sh "cmd package compile -m speed $pkg 2>&1" | tail -1)
        log "compile: $pkg: $r ($(( $(date +%s) - t )) s)"
        case "$r" in Success*|Failure*) echo "$e" >> $B/apps/compiled.list ;; esac
    done
}

kindle_ui_pause() {
    running_jobs > $T/running0
    cat /proc/sys/kernel/core_pattern > $T/core_pattern; echo "|/bin/true" > /proc/sys/kernel/core_pattern
    ( initctl stop kppmainapp >/dev/null 2>&1 & )      # may hang on this firmware: do not wait for it
    n=0; while initctl status kppmainapp 2>/dev/null | grep -q start/ && [ $n -lt 20 ]; do sleep 1; n=$((n+1)); done
    lipc-set-prop com.lab126.pillow disableEnablePillow disable 2>/dev/null
    # keep the power button working: preventScreenSaver=1 also blocks button sleep. Android input
    # resets the Kindle idle timer instead (activity bridge in ct_start).
    # no Kindle sleep while Android boots (19:46 run started from the library: nobody touched the
    # screen, powerd slept at 90 s mid-boot and Android never finished); the logger sets
    # ${KOA3CT_PREVENT_SS:-0} once boot_completed is seen
    lipc-set-prop com.lab126.powerd preventScreenSaver 1 2>/dev/null
    killall -STOP awesome volumd 2>/dev/null
    DISPLAY=:0 xinput disable kindle-input-pt 2>/dev/null
    for j in $KS; do grep -qx $j $T/running0 && ( initctl stop $j >/dev/null 2>&1 & ); done
    if [ "${KOA3CT_KEEP_FRAMEWORK:-0}" != 1 ] && [ -x $VDKAF ] && grep -qx framework $T/running0; then
        ( initctl stop framework >/dev/null 2>&1 & )
        n=0; while pidof cvm >/dev/null 2>&1 && [ $n -lt 30 ]; do sleep 1; n=$((n+1)); done
        cp $VDKAF $T/vdkaf && chmod 755 $T/vdkaf     # the user store is mounted noexec
        ( cd / && exec $T/vdkaf ) </dev/null >>$B/logs/vdkaf.log 2>&1 &
        echo $! > $T/vdkaf.pid
        n=0; ok=; while [ $n -lt 12 ]; do
            [ "$(lipc-get-prop com.lab126.kaf frameworkStarted 2>/dev/null)" = 1 ] && kill -0 $(cat $T/vdkaf.pid) 2>/dev/null && { ok=1; break; }
            sleep 1; n=$((n+1)); done
        if [ -n "$ok" ]; then log "kindle framework stopped (cvm), vdkaf answers frameworkStarted"
        else log "vdkaf not answering: starting the framework again"; kill $(cat $T/vdkaf.pid) 2>/dev/null; rm -f $T/vdkaf.pid
             rm -f /var/run/upstart/framework.restarts /var/local/upstart/framework.restarts 2>/dev/null; initctl start framework >/dev/null 2>&1; fi
    fi
    log "kindle ui paused (kppmainapp + services stopped, pillow off, awesome stopped)"
}
kindle_ui_resume() {
    [ -f $T/vdkaf.pid ] && { kill $(cat $T/vdkaf.pid) 2>/dev/null; rm -f $T/vdkaf.pid; sleep 1; }
    [ -f $T/core_pattern ] && cat $T/core_pattern > /proc/sys/kernel/core_pattern
    DISPLAY=:0 xinput enable kindle-input-pt 2>/dev/null
    killall -CONT awesome volumd 2>/dev/null
    if [ -s $T/running0 ]; then
        grep -qx framework $T/running0 && ! running_jobs | grep -qx framework && initctl start framework >/dev/null 2>&1
        now=" $(running_jobs | tr '\n' ' ') "; n=0
        for j in $(cat $T/running0); do case "$now" in *" $j "*) continue ;; esac
            rm -f /var/run/upstart/$j.restarts /var/local/upstart/$j.restarts 2>/dev/null
            initctl start $j >/dev/null 2>&1 && n=$((n+1)); done
        log "kindle jobs restarted: $n"
    else
        initctl start kppmainapp >/dev/null 2>&1
    fi
    lipc-set-prop com.lab126.pillow disableEnablePillow enable 2>/dev/null
    n=0; until lipc-probe com.lab126.KPPMainApp 2>/dev/null | grep -qw go || [ $n -ge 60 ]; do sleep 2; n=$((n+1)); done
    lipc-set-prop com.lab126.appmgrd start "app://com.lab126.KPPMainApp?view=KPP_HOME" 2>/dev/null
    # the library repaints only what it changes: parts of the Android page or of the stop screen
    # stayed on the panel (2026-12-11). Flash the whole framebuffer once the library has drawn.
    ( sleep 4; eips -s w=1264,h=1680 -f ) </dev/null >/dev/null 2>&1 &
    lipc-set-prop com.lab126.powerd preventScreenSaver 0 2>/dev/null
    # the library drops the scriptlets from its catalog while the UI is paused: add them back
    # (again after 20 s and 60 s: right after the resume the scanner may not be ready, 2026-12-09)
    ( for d in 0 20 40; do sleep $d
          for f in /mnt/us/documents/*.sh; do [ -f "$f" ] && lipc-set-prop com.lab126.scanner reScanFile "$f" 2>/dev/null; done
      done ) </dev/null >/dev/null 2>&1 &
    rm -f $T/running0
    ssh_perms_guard
    log "kindle ui resumed (library after $((n*2)) s)"
}

modules_load() {
    lsmod | grep -q '^koa3_binder ' || insmod $B/kmod/koa3_binder32.ko devices=k81binder,k81hwbinder,k81vndbinder || return 1
    lsmod | grep -q '^koa3_ashmem ' || insmod $B/kmod/koa3_ashmem.ko || return 1
    n=0; while [ ! -e /dev/k81vndbinder ] || [ ! -e /dev/ashmem ]; do n=$((n+1)); [ $n -gt 10 ] && return 1; sleep 1; done
}
modules_unload() { rmmod koa3_ashmem 2>/dev/null; rmmod koa3_binder 2>/dev/null; }
# busybox mount -o loop does not set autoclear: detach our loops explicitly (only unmounted ones backed by koa3ct images)
loops_free() {
    container_pid >/dev/null && { log "loops_free skipped: container running"; return 0; }
    for l in /sys/block/loop*; do
        b=$(cat $l/loop/backing_file 2>/dev/null); case "$b" in */koa3ct/*.img|*/koa3ct/*.img\ \(deleted\)) ;; *) continue ;; esac
        d=/dev/loop/${l##*loop}; [ -e $d ] || d=/dev/${l##*/}
        grep -q "^$d " /proc/mounts && continue
        losetup -d $d 2>/dev/null && log "detached $d ($b)"
    done
}
misc_minor() { awk -v n="$1" '$2==n {print $1}' /proc/misc; }

ct_pids() {     # host pids of every process in the container's pid namespace
    NS=$(readlink /proc/$1/ns/pid 2>/dev/null) || return 0
    # one ls instead of a readlink per process (600+ on the Kindle: 10-20 s -> <1 s)
    ls -l /proc/[0-9]*/ns/pid 2>/dev/null | awk -v ns="$NS" '$NF==ns {split($(NF-2),a,"/"); print a[3]}'
}
ct_pause() {    # "pause": Android stays in memory, stopped; the Kindle UI comes back in seconds
    P=$(container_pid) || return 1
    [ -f $T/frozen ] && return 0
    sh $B/ash.sh "input keyevent 223" >/dev/null 2>&1   # Android screen off: a resume repaints all
    sleep 2
    cat /sys/class/power_supply/max77796-charger/online > $T/frozen 2>/dev/null || : > $T/frozen
    n=0; for p in $(ct_pids $P); do kill -STOP $p 2>/dev/null && n=$((n+1)); done
    log "android paused ($n processes stopped)"
    cpu_save
    kindle_ui_resume
    # the user store is still in use by the paused Android: keep volumd (USB drive mode) stopped;
    # the USB watcher stops Android completely if a cable is plugged in
    killall -STOP volumd 2>/dev/null
}
ct_resume() {
    P=$(container_pid) || { rm -f $T/frozen; return 1; }
    [ -f $T/frozen ] || return 0
    kindle_ui_pause
    for p in $(ct_pids $P); do kill -CONT $p 2>/dev/null; done
    rm -f $T/frozen; cpu_fast
    sleep 1; sf_no_rt
    sh $B/ash.sh "input keyevent 224; wm dismiss-keyguard" >/dev/null 2>&1
    lipc-set-prop com.lab126.powerd preventScreenSaver ${KOA3CT_PREVENT_SS:-0} 2>/dev/null
    log "android resumed"
}
ct_start() {
    if container_pid >/dev/null; then
        [ -f $T/frozen ] && { ct_resume; return $?; }
        log "already running (pid $(container_pid))"; return 0
    fi
    # close every fd above 2 inherited from the caller (19:46/20:53/21:28 runs started from the
    # library scriptlet: zygote aborted "Unable to construct file descriptor table" in a loop and
    # the Kindle froze); stdio is redirected by the caller
    for fd in $(ls /proc/$$/fd 2>/dev/null); do
        [ "$fd" -gt 2 ] 2>/dev/null && eval "exec $fd<&-" 2>/dev/null
    done
    bl=$(lipc-get-prop com.lab126.powerd battLevel 2>/dev/null)
    [ "$(lipc-get-prop com.lab126.powerd isCharging 2>/dev/null)" != 1 ] && [ -n "$bl" ] && [ "$bl" -le $(( ${KOA3CT_MIN_BATT:-10} + 5 )) ] \
        && { log "battery ${bl}%: charge the Kindle before starting Android"; return 1; }
    [ -f /dev/shm/veradroid/pid ] && kill -0 "$(cat /dev/shm/veradroid/pid)" 2>/dev/null && { log "VeraDroid is running: stop it first"; return 1; }
    for f in system.img root.img data.img kmod/koa3_binder32.ko kmod/koa3_ashmem.ko; do [ -f $B/$f ] || { log "missing $B/$f"; return 1; }; done
    loops_free
    for f in root data; do e2fsck -p $B/$f.img >> $LOG 2>&1; r=$?; [ $r -le 1 ] || { log "e2fsck $f.img rc=$r: run e2fsck -fy manually"; return 1; }; done
    modules_load || { log "module load failed"; modules_unload; return 1; }
    # keep the SSH lifeline when memory runs out (dropbear server and its sessions)
    for p in $(cat /tmp/koa3-ssh/server.pid 2>/dev/null) $(pidof dropbearmulti 2>/dev/null) $(pidof dropbear 2>/dev/null); do
        echo -1000 > /proc/$p/oom_score_adj 2>/dev/null; done
    BM=$(misc_minor k81binder); HM=$(misc_minor k81hwbinder); VM=$(misc_minor k81vndbinder); AM=$(misc_minor ashmem)
    log "start: binder=$BM hwbinder=$HM vndbinder=$VM ashmem=$AM"
    kindle_ui_pause
    splash start
    zram_size ${KOA3CT_ZRAM_MB:-320}
    # more free-page reserve while Android runs: the Kindle keeps 4 MB (min_free_kbytes 4160) and
    # MemFree sits at ~7 MB, so atomic allocations (Wi-Fi RX) can fail under load; every silent
    # whole-Kindle freeze of 2026-12-08 happened while Aurora was downloading. page-cluster 0: no
    # swap readahead on zram (Android default). Old values restored by ct_stop.
    [ -f $T/vm.orig ] || echo "$(cat /proc/sys/vm/min_free_kbytes) $(cat /proc/sys/vm/page-cluster)" > $T/vm.orig
    echo ${KOA3CT_MIN_FREE_KB:-16384} > /proc/sys/vm/min_free_kbytes; echo 0 > /proc/sys/vm/page-cluster
    log "vm: min_free_kbytes $(cat /proc/sys/vm/min_free_kbytes), page-cluster $(cat /proc/sys/vm/page-cluster)"
    # second-tier swap on the Kindle store (18:53 run: Yakaboo, a Flutter app, needs ~250 MB and
    # froze the Kindle on zram alone). Priority below zram, so it is used only when zram is full.
    SWF=$B/swap.img; if [ "${KOA3CT_SWAPFILE_MB:-0}" -gt 0 ]; then
        [ -f $SWF ] || { dd if=/dev/zero of=$SWF bs=1048576 count=${KOA3CT_SWAPFILE_MB:-256} 2>/dev/null && mkswap $SWF >/dev/null 2>&1; }
        grep -q "^$SWF " /proc/swaps || swapon $SWF 2>/dev/null && log "swap file on: $SWF"
    fi
    mkdir -p $R
    export B T R BM HM VM AM
    # memory cgroup for everything Android: at the limit the kernel swaps/reclaims Android's own pages
    # (or kills inside the group) instead of starving the Kindle (silent freezes under Aurora load)
    CG=/sys/fs/cgroup/memory/koa3ct
    if [ "${KOA3CT_MEM_MB:-400}" -gt 0 ] && { [ -d $CG ] || mkdir $CG 2>/dev/null; }; then
        # children left by the previous run (Android creates system/, apps/...) block use_hierarchy;
        # use_hierarchy=1 makes the limit cover them (the Kindle root has 0)
        find $CG -mindepth 1 -depth -type d 2>/dev/null | while read -r d; do rmdir "$d" 2>/dev/null; done
        echo 1 > $CG/memory.use_hierarchy 2>/dev/null
        echo $(( ${KOA3CT_MEM_MB:-400} * 1048576 )) > $CG/memory.limit_in_bytes 2>/dev/null
        echo $$ > $CG/tasks 2>/dev/null && log "memcg: Android limited to $(( $(cat $CG/memory.limit_in_bytes) / 1048576 )) MB (hierarchy $(cat $CG/memory.use_hierarchy))"
    fi
    setsid unshare -m -p -u -i -f --propagation private sh -c '
        set -e
        mount -o loop,noatime $B/root.img $R
        mount -o loop,ro,noatime $B/system.img $R/system
        mount -o loop,noatime,nosuid,nodev $B/data.img $R/data
        mount -t tmpfs -o mode=0755,size=4m tmpfs $R/dev
        # power key belongs to the Kindle (powerd): empty key layouts make Android ignore both power devices
        K=$R/data/system/devices/keylayout; mkdir -p $K
        : > $K/30370000_snvs_snvs-powerkey.kl; : > $K/max77796-key.kl
        chown -R 1000:1000 $R/data/system/devices; chmod 755 $R/data/system/devices $K; chmod 644 $K/*.kl
        cd $R/dev
        mknod -m 666 null c 1 3; mknod -m 666 zero c 1 5; mknod -m 666 full c 1 7
        mknod -m 666 random c 1 8; mknod -m 666 urandom c 1 9; mknod -m 666 tty c 5 0
        mknod -m 666 ptmx c 5 2; mknod -m 600 kmsg c 1 11
        mknod -m 666 binder c 10 $BM; mknod -m 666 hwbinder c 10 $HM; mknod -m 666 vndbinder c 10 $VM
        mknod -m 666 ashmem c 10 $AM
        FM=$(awk "\$2==\"fuse\" {print \$1}" /proc/misc); [ -n "$FM" ] && mknod -m 666 fuse c 10 $FM   # sdcard daemon (/storage/emulated)
        mkdir -p graphics input pts socket koa3
        # Android /dev/memcg = the koa3ct memory cgroup (not the Kindle root hierarchy); init.rc
        # no longer mounts it itself (make-koa3ct-images-vm.sh)
        [ -d /sys/fs/cgroup/memory/koa3ct ] && mkdir -p memcg && mount --bind /sys/fs/cgroup/memory/koa3ct memcg
        mknod -m 660 graphics/fb0 c 29 0; chown 1000:1003 graphics/fb0          # system:graphics (no ueventd coldboot here)
        for e in /dev/input/event*; do n=${e##*event}; mknod -m 660 input/event$n c 13 $((64+n)); chown 0:1004 input/event$n; done
        # hostnet: Android shares the Kindle network stack and only reads it (Koa3HostNet.java)
        { echo iface=wlan0; sed -n "s/^nameserver[[:space:]]*\([0-9.]*\)[[:space:]]*$/dns=\1/p" /etc/resolv.conf; } > koa3/hostnet
        chmod 755 koa3; chmod 644 koa3/hostnet
        hostname koa3ct
        # VMSPLIT_2G: the default top-down mmap layout puts libraries over the ART boot image
        # region (0x70000000+); an unlimited stack selects the legacy bottom-up layout (as VeraDroid).
        ulimit -s unlimited
        # pivot_root, not chroot: with chroot /proc/<pid>/fd and maps show host paths
        # (/var/tmp/koa3ct/root/dev/null) and zygote refuses to fork ("Not whitelisted").
        # The old root stays mounted at /.oldroot inside the container (detaching it via nsenter hung).
        # no crash_dump in the container: when it fails it can crash recursively (fork storm)
        for c in crash_dump32 crash_dump64; do [ -e $R/system/bin/$c ] && mount --bind /dev/null $R/system/bin/$c; done
        cd $R; mkdir -p .oldroot
        pivot_root . .oldroot
        exec /init androidboot.hardware=koa3 androidboot.selinux=permissive
    ' > $T/container.out 2>&1 < /dev/null &
    U=$!
    n=0; P=""; while [ -z "$P" ] && [ $n -lt 20 ]; do
        sleep 1; n=$((n+1))
        for s in /proc/[0-9]*/status; do [ "$(awk '/^PPid/{print $2}' $s 2>/dev/null)" = "$U" ] && P=$(awk '/^Pid/{print $2}' $s) && break; done
    done
    [ -n "$P" ] || { log "container did not start: $(tail -5 $T/container.out)"; return 1; }
    echo $P > $T/pid
    log "container init host pid $P (unshare $U)"
    # sleep screen: E-Ink keeps an image without power, so a screensaver costs nothing. Show a
    # random PNG from $B/screensaver/ once Android has turned its display off. eips reads only
    # 8-bit grey PNGs of 1264x1680: convert pictures (also the stock ones in
    # /usr/share/blanket/screensaver, 4-bit) with tools/png8.py. KOA3CT_SCREENSAVER=off keeps the
    # last Android page.
    ss_show() {
        [ "${KOA3CT_SCREENSAVER:-on}" = off ] && return
        sd=$B/screensaver; ls $sd/*.png >/dev/null 2>&1 || sd=/usr/share/blanket/screensaver
        set -- $(ls $sd/*.png 2>/dev/null | grep -v kids)
        [ $# -gt 0 ] || return
        i=$(( $(date +%s) % $# + 1 )); eval f=\${$i}
        # the Android composer only repaints what changed, so keep its last frame for the wake
        sleep 2; dd if=/dev/fb0 of=$T/fb.save bs=1280 count=1680 2>/dev/null
        eips -f -g "$f" >/dev/null 2>&1 && log "power: screensaver $f" || rm -f $T/fb.save
    }
    ss_hide() {
        [ -f $T/fb.save ] || return
        dd if=$T/fb.save of=/dev/fb0 bs=1280 2>/dev/null; rm -f $T/fb.save
        eips -s w=1264,h=1680 -f >/dev/null 2>&1
    }
    # power bridge: the Kindle sleeps/wakes (powerd); Android follows (SLEEP/WAKEUP keys, full redraw on wake)
    ( lipc-wait-event -m com.lab126.powerd goingToScreenSaver,outOfScreenSaver 2>/dev/null | while read -r ev rest; do
          kill -0 $P 2>/dev/null || break
          [ -f $T/frozen ] && continue
          case "$ev" in
              goingToScreenSaver) sh $B/ash.sh "input keyevent 223" >/dev/null 2>&1; log "power: kindle screensaver -> android sleep"; : > $T/asleep; cpu_save; ss_show ;;
              outOfScreenSaver) rm -f $T/asleep; cpu_fast; wifi_check; ss_hide; sh $B/ash.sh "input keyevent 224" >/dev/null 2>&1; sleep 1; sf_no_rt; log "power: kindle awake -> android wakeup" ;;
          esac
      done ) > /dev/null 2>&1 &
    echo $! > $T/powerbridge.pid
    # auto-rotate 180 degrees: the Oasis is held with the page keys on either side. The Kindle
    # window manager (paused here) normally flips the framebuffer (fb0/rotate 0 or 2) from the
    # bma2x2 accelerometer. Do the same, and tell Android to mirror touch input
    # (sys.koa3.touch_flip, koa3ct-input-edits.py) when the fb is not at the rotation the touch
    # controller matches (KOA3CT_TOUCH_ROT, 0). The cyttsp5 driver does not follow fb0/rotate
    # (tested 2026-12-11: fb 0 + flip 0 correct, fb 2 + flip 0 mirrored, fb 0 + flip 1 mirrored).
    # KOA3CT_TOUCH_FLIP=0 disables the mirroring. Android's own rotation is
    # not used: apps that lock portrait force it back to 0 (2026-12-11). Gravity on +Y = rotation 0,
    # -Y = 2; flat or sideways = no change. KOA3CT_AUTOROTATE=0 turns it off.
    ( TR=${KOA3CT_TOUCH_ROT:-0}; TF=${KOA3CT_TOUCH_FLIP:-1}; CUR=$(cat /sys/class/graphics/fb0/rotate 2>/dev/null || echo 0)
      echo $CUR > $T/rotate0; SYNC=0
      while kill -0 $P 2>/dev/null; do
          if [ -f $T/booted ] && [ $SYNC = 0 ]; then
              [ "$TF" = 1 ] && [ "$CUR" != "$TR" ] && F=1 || F=0
              sh $B/ash.sh "setprop sys.koa3.touch_flip $F" >/dev/null 2>&1 && SYNC=1
              log "rotate: start at fb rotate $CUR, touch flip $F"
          fi
          if [ "${KOA3CT_AUTOROTATE:-1}" = 1 ] && [ $SYNC = 1 ] && [ ! -f $T/frozen ] && [ ! -f $T/asleep ]; then
              set -- $(cat /sys/class/input/input6/value 2>/dev/null) 0 0
              x=${1#-}; y=$2; ay=${y#-}
              if [ "$ay" -gt 600 ] 2>/dev/null && [ "$ay" -gt $((x * 2)) ]; then
                  [ "$y" -gt 0 ] && A=0 || A=2
                  if [ "$A" != "$CUR" ]; then
                      [ "$TF" = 1 ] && [ "$A" != "$TR" ] && F=1 || F=0
                      sh $B/ash.sh "setprop sys.koa3.touch_flip $F" >/dev/null 2>&1
                      echo $A > /sys/class/graphics/fb0/rotate && CUR=$A
                      eips -s w=1264,h=1680 -f >/dev/null 2>&1
                      log "rotate: fb rotate $A, touch flip $F (y=$y)"
                  fi
              fi
          fi
          sleep 1
      done ) </dev/null >/dev/null 2>&1 &
    echo $! > $T/rotate.pid
    # emergency guard (2 s): a crash loop can fork thousands of processes and eat all swap in a
    # minute (run 7: crash_dump storm, Kindle hung). Kill the container before the Kindle suffers.
    ( while kill -0 $P 2>/dev/null; do
          # paused + a cable plugged in (charger online 0 -> 1): "USB drive mode" may follow while the
          # paused Android still uses the user store, so stop Android completely (detached: ct_stop
          # waits for this loop's container to die)
          if [ -f $T/frozen ]; then
              cg=$(cat /sys/class/power_supply/max77796-charger/online 2>/dev/null)
              [ "$cg" = 1 ] && [ "$(cat $T/frozen 2>/dev/null)" = 0 ] && { log "usb: cable plugged while paused, stopping Android"; : > $T/frozen.usb; setsid sh $B/koa3ct.sh stop </dev/null >/dev/null 2>&1 & }
              [ -n "$cg" ] && [ ! -f $T/frozen.usb ] && echo "$cg" > $T/frozen
          fi
          # "Back to Kindle" app: /data/system/koa3ct.switch = pause | off
          SW=/proc/$P/root/data/system/koa3ct.switch
          if [ ! -f $T/frozen ] && [ -f $SW ]; then
              a=$(cat $SW 2>/dev/null); rm -f $SW
              case "$a" in pause) log "switch: pause requested by Android"; ct_pause ;; esac
          fi
          nt=$(awk '{split($4,a,"/"); print a[2]}' /proc/loadavg)
          sf=$(awk '/^SwapFree:/{print $2}' /proc/meminfo); ma=$(awk '/^MemAvailable:/{print $2}' /proc/meminfo)
          # soft guard (11:11 hang: swap 14 MB free, the Kindle thrashed): drop Android background
          # apps when swap + available memory run low, at most once a minute
          if [ ! -f $T/frozen ] && { [ $(( ${sf:-0} + ${ma:-0} )) -lt ${KOA3CT_SOFT_KB:-65536} ] || [ "${sf:-0}" -lt ${KOA3CT_SOFT_SWAP_KB:-20480} ]; } \
              && [ $(( $(date +%s) - ${SOFT:-0} )) -gt 30 ]; then
              SOFT=$(date +%s); log "memory low: swapfree=${sf}k memavail=${ma}k, am kill-all"
              sh $B/ash.sh "am kill-all" >/dev/null 2>&1 &
          fi
          # app guard (16:05 run: Aurora + an install filled all 256 MB of zram while MemAvailable
          # still showed 88 MB; load 60, the Kindle froze): swap almost gone -> kill -9 the biggest
          # Android app process (uid >= 10000, inside the container's pid namespace) from the host
          if [ "${sf:-0}" -lt ${KOA3CT_KILL_SWAP_KB:-8192} ] && [ $(( $(date +%s) - ${AKILL:-0} )) -gt 10 ]; then
              AKILL=$(date +%s); NS=$(readlink /proc/$P/ns/pid)
              big=$(for d in /proc/[0-9]*; do [ "$(readlink $d/ns/pid 2>/dev/null)" = "$NS" ] || continue
                  case "$(tr '\0' ' ' < $d/cmdline 2>/dev/null)" in (com.android.systemui*|com.android.launcher3*|com.android.inputmethod*) continue;; esac
                  awk -v d=${d#/proc/} '/^Uid:/{u=$2} /^VmRSS:/{r=$2} /^VmSwap:/{w=$2} END{if(u>=10000) print r+w, d}' $d/status 2>/dev/null
                  done | sort -n -r | head -1)
              [ -n "$big" ] && nm=$(tr '\0' ' ' < /proc/${big#* }/cmdline 2>/dev/null) && kill -9 ${big#* } 2>/dev/null \
                  && log "app guard: swapfree=${sf}k, killed pid ${big#* } ($nm ${big%% *}k)"
          fi
          if [ "${nt:-0}" -gt 1600 ] || { [ "${sf:-0}" -lt 24576 ] && [ "${ma:-0}" -lt 24576 ]; }; then
              log "EMERGENCY: tasks=$nt swapfree=${sf}k memavail=${ma}k, killing the container"
              kill -9 $P 2>/dev/null; ct_stop; break
          fi
          sleep 2
      done ) > /dev/null 2>&1 &
    ip route > $T/routes.orig 2>/dev/null
    WD=${KOA3CT_WATCHDOG_S:-900}; START=$(date +%s); BOOTED=""
    # persistent diagnostics on the FAT store (survive a hang / forced reboot)
    # (heavy dumps only every ${KOA3CT_DUMP_EVERY:-6}th pass = 60 s: they cost CPU and FAT writes;
    #  written in place, no rename, to spare the FAT)
    ( N=0; while kill -0 $P 2>/dev/null; do
          N=$((N+1)); if [ $((N % ${KOA3CT_DUMP_EVERY:-6})) = 1 ] && [ ! -f $T/frozen ]; then
          dmesg | tail -n 400 > $B/logs/dmesg.txt 2>/dev/null
          nsenter -t $P -m -p /system/bin/logcat -d -v time -t 1500 > $B/logs/logcat.txt 2>/dev/null
          iptables-save > $B/logs/iptables.txt 2>/dev/null
          fi
          free > $B/logs/free.txt
          SRC=$(tr -d '\r\n ' < /mnt/us/koa3-ssh/allow.txt 2>/dev/null)
          [ -n "$SRC" ] && [ -f /tmp/koa3-ssh/server.pid ] && ! iptables -C INPUT -i wlan0 -s $SRC/32 -p tcp --dport 2222 -j ACCEPT 2>/dev/null \
              && iptables -I INPUT 1 -i wlan0 -s $SRC/32 -p tcp --dport 2222 -j ACCEPT && echo "$(date) ssh rule restored" >> $B/logs/net-guard.txt
          ip route > $B/logs/route.txt 2>/dev/null
          # route guard: Android must not touch the Kindle routes; put back anything that disappeared
          while read -r rt; do [ -n "$rt" ] && ! grep -qxF "$rt" $B/logs/route.txt && ip route add $rt 2>/dev/null \
              && echo "$(date) route restored: $rt" >> $B/logs/net-guard.txt; done < $T/routes.orig
          sf_no_rt
          # sleep guard: after boot the Kindle must be allowed to sleep (screen + frontlight off). A
          # forgotten preventScreenSaver=1 kept a Kindle awake for 8 h (2026-12-09). Remote tests keep
          # it awake with $T/keepawake instead, honoured for 30 min only.
          if [ -n "$BOOTED" ] && [ ! -f $T/frozen ]; then
              [ -f $T/keepawake ] && [ $(( $(date +%s) - $(date -r $T/keepawake +%s 2>/dev/null || echo 0) )) -gt 1800 ] && rm -f $T/keepawake
              want=${KOA3CT_PREVENT_SS:-0}; [ -f $T/keepawake ] && want=1
              [ "$(lipc-get-prop com.lab126.powerd preventScreenSaver 2>/dev/null)" != "$want" ] \
                  && lipc-set-prop com.lab126.powerd preventScreenSaver $want 2>/dev/null && log "sleep guard: preventScreenSaver -> $want"
          fi
          # activity bridge: user activity in Android (touch, page keys) resets the Kindle screensaver
          # timer. Android keeps the record (mLastUserActivityTime, 0.1 s to read): IRQ counts do not
          # work, the cyttsp5 touch controller raises an interrupt every 2 s even when idle and the
          # Kindle never slept with Android open (2026-12-09).
          if [ -n "$BOOTED" ] && [ ! -f $T/frozen ]; then
              ac=$(nsenter -t $P -m -p /system/bin/dumpsys power 2>/dev/null | awk -F'[= ]+' '/mLastUserActivityTime=/{print $3; exit}')
              [ -n "$AC0" ] && [ -n "$ac" ] && [ "$ac" != "$AC0" ] && lipc-set-prop com.lab126.powerd touchScreenSaverTimeout 1 2>/dev/null
              AC0=$ac
          fi
          # battery guard: the Kindle must handle a low battery itself (05:30 run: Android was still up
          # at 1 %, powerd's critical-battery path ran under a paused UI and the Kindle hung)
          bl=$(lipc-get-prop com.lab126.powerd battLevel 2>/dev/null); ch=$(lipc-get-prop com.lab126.powerd isCharging 2>/dev/null)
          if [ "${ch:-0}" != 1 ] && [ -n "$bl" ] && [ "$bl" -le "${KOA3CT_MIN_BATT:-10}" ]; then
              log "battery guard: ${bl}% and not charging, stopping Android"; ct_stop; break
          fi
          # watchdog: no boot_completed after $WD s -> stop and give the Kindle back
          if [ -z "$BOOTED" ]; then
              [ "$(nsenter -t $P -m -p /system/bin/getprop sys.boot_completed 2>/dev/null)" = 1 ] && BOOTED=1 && : > $T/booted && cpu_fast && log "boot_completed after $(( $(date +%s) - START )) s" \
                  && { lipc-set-prop com.lab126.powerd preventScreenSaver ${KOA3CT_PREVENT_SS:-0} 2>/dev/null; true; } \
                  && sh $B/ash.sh "settings put system screen_off_timeout 2147483647; settings put global stay_on_while_plugged_in 7; svc power stayon true; locksettings set-disabled true; settings put global window_animation_scale 0; settings put global transition_animation_scale 0; settings put global animator_duration_scale 0; settings put global activity_manager_constants max_cached_processes=${KOA3CT_MAX_CACHED:-1}; setprop persist.logd.size 262144; setprop pm.dexopt.install extract; pm disable-user com.android.statementservice; pm disable-user com.android.wallpaperbackup; pm disable-user com.android.companiondevicemanager; pm disable-user com.android.htmlviewer; pm disable-user com.android.proxyhandler; setprop dalvik.vm.dex2oat-Xmx 128m; setprop dalvik.vm.dex2oat-Xms 32m; settings put global wifi_on 0; settings get system show_touches | grep -q null && settings put system show_touches 1; settings put system accelerometer_rotation 0; settings put system user_rotation 0; settings get secure sysui_qs_tiles | grep -q null && settings put secure sysui_qs_tiles 'battery,dnd,custom(org.koa3ct.kindle/.TouchMarksTile)'; input keyevent 224; wm dismiss-keyguard" >/dev/null 2>&1 \
                  && { ( apps_install; apps_compile ) </dev/null >/dev/null 2>&1 & }
              [ -z "$BOOTED" ] && [ $(( $(date +%s) - START )) -gt $WD ] && { log "watchdog: no boot_completed in $WD s, stopping"; ct_stop; break; }
          fi
          sync; sleep 10
          # Android powered itself off ("Back to Kindle" app, power menu): give the Kindle back
      done
      if [ ! -f $T/stopping ] && [ -f $T/pid ] && ! container_pid >/dev/null; then
          log "android exited by itself, returning to the Kindle"; ct_stop
      fi ) > /dev/null 2>&1 &
}

ct_stop() {
    [ -f $T/stopping ] && return 0
    : > $T/stopping
    P=$(container_pid)
    if [ -n "$P" ]; then
        log "stop: killing container init $P"
        kill -9 $P 2>/dev/null
        n=0; while container_pid >/dev/null && [ $n -lt 30 ]; do sleep 1; n=$((n+1)); done
    fi
    rm -f $T/pid
    [ -f $T/frozen ] || splash stop
    BP=$(cat $T/powerbridge.pid 2>/dev/null); [ -n "$BP" ] && { pkill -P $BP 2>/dev/null; kill $BP 2>/dev/null; }
    rm -f $T/powerbridge.pid
    RP=$(cat $T/rotate.pid 2>/dev/null); [ -n "$RP" ] && kill $RP 2>/dev/null; rm -f $T/rotate.pid $T/rotate0 $T/booted $T/asleep
    echo 0 > /sys/class/graphics/fb0/blank 2>/dev/null    # never leave the panel blanked by Android
    sleep 2
    loops_free
    modules_unload
    lsmod | grep -q koa3_ && log "WARNING: modules still loaded (busy)"
    if [ -f $T/frozen ]; then rm -f $T/frozen $T/frozen.usb; killall -CONT volumd 2>/dev/null; log "stopped while paused (Kindle UI already up)"
    else kindle_ui_resume; fi
    grep -q "^$B/swap.img " /proc/swaps && { swapoff $B/swap.img 2>/dev/null && log "swap file off" || log "swap file busy, left on"; }
    zram_size 128
    cpu_save; rm -f $T/cpufreq.orig
    [ -f $T/vm.orig ] && { read mf pc < $T/vm.orig; echo $mf > /proc/sys/vm/min_free_kbytes; echo $pc > /proc/sys/vm/page-cluster; rm -f $T/vm.orig; }
    losetup -a 2>/dev/null | grep -q koa3ct && log "WARNING: koa3ct loop still attached: $(losetup -a | grep koa3ct)"
    find /sys/fs/cgroup/memory/koa3ct -depth -type d 2>/dev/null | while read -r d; do rmdir "$d" 2>/dev/null; done
    rm -f $T/stopping
    log "stopped"
}

ct_status() {
    P=$(container_pid) && echo "running host_pid=$P" || echo "stopped"
    lsmod | grep koa3_ ; free | head -2
}

case "$1" in start) ct_start ;; stop) ct_stop ;; pause) ct_pause ;; resume) ct_resume ;; status) ct_status ;; ui-pause) kindle_ui_pause ;; ui-resume) kindle_ui_resume ;; *) echo "usage: $0 start|stop|status"; exit 2 ;; esac

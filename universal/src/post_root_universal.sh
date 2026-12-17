#!/system/bin/sh
# post_root_universal.sh - universal post-root setup for the 8T one-file payload.
# Runs as uid 0 in u:r:ksu:s0 after the KernelSU 4.19 LKM is loaded.
# Goal: whatever KernelSU-family manager the user has installed, make it work.
#
# Log: /data/local/tmp/postroot.log (redirected by GL_EXEC).
#
# Strategy:
#   1) load oplus_bypass.ko (kprobe-skip OPLUS_ROOT_CHECK)  -- must be first
#   2) stop oplus_kevents (userspace warning/reboot guard)
#   3) detect which manager APK is installed (KSU / Next / BakaSU / Nova)
#   4) extract ksud from that APK, wire /data/adb/ksu
#   5) register ALL known manager signatures into the KO via `ksud manager add`
#      so the single KO crowns whichever manager the user actually uses
#   6) enable dynamic managers, launch the detected manager
#   7) root command server for ad-hoc work

say() { echo "[postroot $(date +%H:%M:%S)] $*"; }
say "start uid=$(id -u) ctx=$(cat /proc/self/attr/current 2>/dev/null) se=$(getenforce 2>/dev/null)"

TMP=/data/local/tmp
KSD=/data/adb/ksud
mkdir -p /data/adb/ksu/bin 2>/dev/null

# ---------------------------------------------------------------------------
# 1) OPLUS_ROOT_CHECK bypass kprobe module -- load before anything calls su
# ---------------------------------------------------------------------------
say "loading oplus_bypass.ko"
insmod $TMP/oplus_bypass.ko 2>&1
say "insmod rc=$?; modules: $(grep -c oplus_bypass /proc/modules 2>/dev/null)"

# 2) stop the one-shot anti-root detector daemon
setprop ctl.stop oplus_kevents 2>/dev/null
pids=$(pidof oplus_kevent 2>/dev/null)
[ -n "$pids" ] && kill -9 $pids 2>/dev/null
sleep 1
say "oplus_kevents=$(getprop init.svc.oplus_kevents 2>/dev/null)"

# ---------------------------------------------------------------------------
# 3) detect installed manager (first one found wins)
#    All four use the same KernelSU 3.x supercall UAPI this KO implements.
# ---------------------------------------------------------------------------
MGR=""
for p in com.rifsxd.ksunext com.sukisu.nova com.resukisu.resukisu me.weishu.kernelsu; do
    if pm path $p >/dev/null 2>&1; then MGR=$p; break; fi
done
[ -z "$MGR" ] && MGR=com.sukisu.nova   # fallback: the KO's built-in manager
say "manager=$MGR"

APKP=$(pm path $MGR 2>/dev/null | sed 's/^package://' | head -1)
say "apk=$APKP"

# ---------------------------------------------------------------------------
# 4) extract ksud = largest arm64 native lib in the manager APK
# ---------------------------------------------------------------------------
if [ -n "$APKP" ]; then
    LIB=$(unzip -l "$APKP" 2>/dev/null | awk '$4 ~ /^lib\/arm64-v8a\/.*\.so$/ {print $1" "$4}' \
          | sort -nr | head -1 | awk '{print $2}')
    say "ksud lib=$LIB"
    if [ -n "$LIB" ]; then
        unzip -p "$APKP" "$LIB" > $KSD 2>/dev/null
        chmod 755 $KSD 2>/dev/null
        ln -sf $KSD /data/adb/ksu/bin/ksud 2>/dev/null
        ln -sf $KSD /data/adb/ksu/bin/resetprop 2>/dev/null
        ln -sf $KSD /data/adb/ksu/bin/su 2>/dev/null
        say "ksud: $($KSD --version 2>&1 | head -1)"
    fi
fi

# ---------------------------------------------------------------------------
# 5) register all known manager signatures into the KO (dynamic manager).
#    Format: ksud manager add <package> <cert_size> <sha256_of_v2_cert>
#    Extracted from each official release APK; Nova (947ae944..) is built in.
# ---------------------------------------------------------------------------
if [ -x $KSD ]; then
    say "registering dynamic managers"
    $KSD manager clear >/dev/null 2>&1
    $KSD manager add me.weishu.kernelsu    827 c371061b19d8c7d7d6133c6a9bafe198fa944e50c1b31c9d8daa8d7f1fc2d2d6 2>&1
    $KSD manager add com.rifsxd.ksunext    998 79e590113c4c4c0c222978e413a5faa801666957b1212a328e46c00c69821bf7 2>&1
    $KSD manager add com.resukisu.resukisu 887 d3469712b6214462764a1d8d3e5cbe1d6819a0b629791b9f4101867821f1df64 2>&1
    $KSD manager add com.sukisu.nova       860 947ae944f3de4ed4c21a7e4f7953ecf351bfa2b36239da37a34111ad29993eef 2>&1
    $KSD manager set-enabled true 2>&1
    say "manager list:"
    $KSD manager list 2>&1 | head -20
else
    say "WARN: ksud not available, skipping dynamic manager registration"
fi

# ---------------------------------------------------------------------------
# 6) launch the detected manager (only after user 0 leaves Direct Boot)
# ---------------------------------------------------------------------------
comp=""
i=0
while [ $i -lt 15 ]; do
    comp=$(cmd package resolve-activity --brief -a android.intent.action.MAIN \
           -c android.intent.category.LAUNCHER -p $MGR 2>/dev/null | tail -1)
    case "$comp" in */*) break ;; esac
    comp=""; i=$((i+1)); sleep 2
done
if [ -n "$comp" ]; then
    am force-stop $MGR >/dev/null 2>&1
    sleep 1
    am start -n "$comp" >/dev/null 2>&1
    say "launched $comp pid=$(pidof $MGR 2>/dev/null)"
else
    say "manager not resolvable (user 0 still LOCKED?) - unlock and open $MGR manually"
fi

# ---------------------------------------------------------------------------
# 7) optional root self-test (touch /data/local/tmp/selftest)
# ---------------------------------------------------------------------------
if [ -f $TMP/selftest ]; then
    say "== selftest =="
    say "id=$(id -u) ctx=$(cat /proc/self/attr/current 2>/dev/null)"
    if mkdir -p /data/adb/ksu/.selftest 2>/dev/null && rmdir /data/adb/ksu/.selftest 2>/dev/null; then
        say "root-only path writable: YES"
    else
        say "root-only path writable: NO"
    fi
fi

say "done; su test: $(su -c id 2>&1)"

# ---------------------------------------------------------------------------
# 8) root command server
# ---------------------------------------------------------------------------
while :; do
    if [ -f $TMP/rootcmd.sh ]; then
        mv $TMP/rootcmd.sh $TMP/rootcmd.run
        sh $TMP/rootcmd.run > $TMP/rootout 2>&1
        echo "[rootcmd done $(date +%H:%M:%S) rc=$?]" >> $TMP/rootout
    fi
    sleep 1
done

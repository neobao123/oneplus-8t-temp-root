# 把 8T 临时 root 所需的 5 个文件推送到 /data/local/tmp
# 用法：powershell -ExecutionPolicy Bypass -File push.ps1
# 也可设 $env:ADB 指向 adb（默认 D:\ADB\adb.exe）
$ErrorActionPreference = "Stop"
$ADB = if ($env:ADB) { $env:ADB } else { "D:\ADB\adb.exe" }
$base = Split-Path -Parent $MyInvocation.MyCommand.Path

$files = @(
  @{src="preload.so";            dst="/data/local/tmp/preload.so";            mode="644"},
  @{src="kernelsu-8t-v3.0.0.ko"; dst="/data/local/tmp/kernelsu-8t-v3.0.0.ko"; mode="644"},
  @{src="oplus_bypass.ko";       dst="/data/local/tmp/oplus_bypass.ko";       mode="644"},
  @{src="post_root.sh";          dst="/data/local/tmp/post_root.sh";          mode="755"},
  @{src="ksu-setup.sh";          dst="/data/local/tmp/ksu-setup.sh";          mode="755"}
)

foreach ($f in $files) {
  $p = Join-Path $base $f.src
  if (-not (Test-Path $p)) { throw "missing $p" }
  & $ADB push $p $f.dst
  if ($LASTEXITCODE -ne 0) { throw "adb push failed for $($f.src)" }
}

$chmod = "chmod " + ($files | Where-Object { $_.mode -eq "644" } | ForEach-Object { $_.dst }) + " " + ($files | Where-Object { $_.mode -eq "755" } | ForEach-Object { $_.dst }) + "; sync"
& $ADB shell ($chmod -join " ")

Write-Host "pushed to /data/local/tmp ✓"
Write-Host "然后：安装 SukiSU Nova 管理器 APK；用 Shizuku + AAK 启动器选 preload.so 注入，或 adb 手动注入（见 README）"

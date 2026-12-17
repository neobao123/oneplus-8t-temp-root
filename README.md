# OnePlus 8T (KB2005) — 非 GKI 4.19 内核的临时 Root 方案

[![Language: 中文](https://img.shields.io/badge/语言-中文-red)](README.md) [![English](https://img.shields.io/badge/Language-English-blue)](README.md#english) [![License](https://img.shields.io/badge/license-参考借鉴-orange)](README.md#免责声明--使用须知) [![Device](https://img.shields.io/badge/device-OnePlus%208T%20KB2005-green)](README.md#适配环境)

在不解锁 Bootloader、不刷写任何分区、重启即失效的前提下，在一加 8T 上取得临时 root，并热加载 KernelSU 系管理器。核心是一个通过 `LD_PRELOAD` 注入 shell 的 `.so`，其构造函数自动跑完整条利用链。

> **这是一份经验记录，不是通用工具包。请先读[免责声明](#免责声明--使用须知)。**

---

## 效果

真机（KB2005 / OxygenOS 14.0.0.602）实测：

```
$ su -c id
uid=0(root) gid=0(root) groups=0(root) context=u:r:ksu:s0
$ getenforce
Enforcing
```

管理器显示「越狱模式 / 工作中」，`kernelsu` 与 `oplus_bypass` 两个模块均为 Live，全程未解锁 BL、未刷分区，重启后恢复原状。

![SukiSU Nova 越狱模式工作中](docs/verified.png)

---

## 两套载荷（务必区分）

| | `release/` | `universal/` |
|---|---|---|
| 载荷 | `preload.so` | `preload_universal.so` |
| 适用管理器 | **仅 SukiSU Nova** | KernelSU / KernelSU-Next / BakaSU / SukiSU Nova |
| 真机验证 | ✅ 已验证可用 | ⚠️ **未在真机验证** |
| 说明 | 编译期写死 Nova 包名 + 签名 | 运行期把四家签名注册进 KO，自动识别已装管理器 |
| 建议 | 想要稳定可用，用这个 | 想试其它管理器可试，**不保证成功** |

`universal/` 的通用版仅在 PC 侧验证过：产物是合法 arm64 共享库、构造函数入口存在、三份内嵌资源完整、四家证书签名从官方 APK 正确提取。**真机行为（注册后能否 crown 各家管理器、各家 ksud 与 KO 的 UAPI 是否兼容、ksud 文件名探测是否命中）均未实测。** 出问题时看 `/data/local/tmp/postroot.log`。Nova 路径与 `release/` 一致，风险最低。

---

## 做法（三步链路）

1. **提权到 uid 0** — 利用 `cve-2026-43499`（GhostLock）。4.19 内核 `rtmutex.remove_waiter()` 的 UAF，配合 futex PI requeue 构造任意写；用 `perf_event_open` 泄漏 KASLR（`perf_event_paranoid=-1`），把当前进程的 `cred/real_cred` 覆盖为 `init_cred` 并关闭 SELinux。
2. **接上 KernelSU** — 先清零 `sig_enforce`（否则 `CONFIG_MODULE_SIG_FORCE=y` 拒绝未签名模块，返回 errno 126），再加载为 8T 单独编译的 4.19 `kernelsu.ko`（参数 `level=3 allow_shell=1 kln=<kallsyms_lookup_name>`），切入 `u:r:ksu:s0` 后恢复 SELinux Enforcing。
3. **绕过 OPlus secureguard** — OPlus 的 `oplus_invoke_syscall()` 会检测「入口 uid 非 0、BL 锁定、syscall 后 uid 变小」，命中就上报并 `do_group_exit(SIGKILL)` 杀掉 su。`oplus_bypass.ko` 用 kprobe 跳过 `oplus_root_check_succ` 与 `oplus_root_reboot` 的首条指令。

一次开机只能成功一次；失败或验证后重来，先 `adb reboot`。提权期间保持亮屏、别杀注入进程（依赖悬挂指针，否则可能内核 panic）。

---

## 快速开始

部署（PC 端，需 adb）：

```bash
powershell -ExecutionPolicy Bypass -File release\push.ps1     # Windows
# 或
ADB=adb sh release/push.sh                                     # Linux / macOS / WSL
```

触发与验证：

```bash
adb push release/run.sh /data/local/tmp/run.sh
adb shell "sh /data/local/tmp/run.sh"
# 约 30~45 秒后另开终端
adb shell "su -c id"
```

手机端免电脑：装 Shizuku + GhostLock AAK 类启动器，授权后选 `preload.so` 注入 `/system/bin/sh`，保持启动器进程存活。

管理器需自行安装官方 SukiSU-Nova APK（包名 `com.sukisu.nova`）。

---

## 适配环境

| 项 | 值 |
|---|---|
| 机型 | OnePlus 8T，`KB2005`（代号 kebab） |
| 平台 | 骁龙 865 / SM8250，aarch64 |
| 系统 | OxygenOS 14.0.0.602，Android 14 |
| 内核 | `4.19.157-perf+`，PREEMPT，非 GKI |
| 构建指纹 | `OnePlus/OnePlus8T/OnePlus8T:14/UKQ1.230924.001/R.196****:user/release-keys`（已屏蔽部分标识） |

---

## 参考与致谢

- **4.19 内核 / 漏洞参考资料**：[cve-2026-43499-419-poc](https://github.com/173808933/cve-2026-43499-419-poc) — 针对欧加 4.19 内核的实机验证与经验，**非通用 CVE 漏洞项目**，本项目偏移与目标常量由其适配而来。
- ROM payload 解包：[oplus_archive / KB2005_14.0.0.602(EX01)](https://github.com/luk1337/oplus_archive)
- KernelSU late-load（PR #3258）：[tiann/KernelSU](https://github.com/tiann/KernelSU/pull/3258)；本仓库 4.19 LKM 基于 SukiSU-Nova v3.0.0（GPL-3.0）。
- `oplus_bypass.ko` 与胶水代码 GPL-2.0。

### GitHub 加速下载

直连慢/超时时，用 gh-proxy 前缀代理：把选定域名拼在原始 GitHub URL 前面，其余不变。

| 场景 | 域名 |
|---|---|
| 默认首选 | `https://gh-proxy.org/` |
| 仅 IPv4 / 国内普通宽带 | `https://v4.gh-proxy.org/` |
| 纯 IPv6 环境 | `https://v6.gh-proxy.org/` |
| CDN 边缘缓存加速 | `https://cdn.gh-proxy.org/` |
| 上述全部失败时兜底 | `https://axisnow.gh-proxy.org/` |

回退链按顺序串行尝试：`v4/v6（按网络栈）→ gh-proxy.org → cdn.gh-proxy.org → axisnow.gh-proxy.org`，不要并行盲试。

示例：

```
https://gh-proxy.org/https://github.com/owner/repo/releases/download/v1.0/file.zip
https://gh-proxy.org/https://raw.githubusercontent.com/owner/repo/main/file.txt
git clone https://gh-proxy.org/https://github.com/owner/repo.git
```

---

## 免责声明 / 使用须知

**本仓库内容由 AI 整理为经验记录；AI 不能复刻这些内容，只能把你的东西作为参考和借鉴。**

4.19 内核时代全部是 **non-GKI**，每一台设备的内核都不相同，实际取决于内核的构建版本——**即使是同机型、同版本号，内核也可能不同**。因此本仓库里的偏移结果、常量、签名、脚本和整套做法都**不能拿来即用**，只能参考。

> 打个比方：做菜时就算调料、火候和大饭店完全一样，成品依然因人而异。做法相同，不等于做出来的东西完全相同。

仅供授权安全研究 / 学习。请勿用于破坏他人设备或非法用途；因使用造成的任何损失（含数据丢失、变砖）由使用者自负。临时 root 不写分区、不解 BL，重启即失效。

---

---

## English

Non-GKI 4.19 temporary root for the OnePlus 8T (KB2005): gain root without unlocking the bootloader or flashing partitions, then hot-load a KernelSU-family manager. The core is a `.so` injected via `LD_PRELOAD`; its constructor runs the whole chain automatically.

> **This is an experience write-up, not a universal toolkit. Read the [disclaimer](#disclaimer) first.**

### Result

Verified on-device (KB2005 / OxygenOS 14.0.0.602): `su -c id` → `uid=0(root) ... context=u:r:ksu:s0`, `getenforce` → `Enforcing`. Manager shows "built-in / jailbreak mode / working"; both `kernelsu` and `oplus_bypass` modules live. No bootloader unlock, no partition flashing, everything resets on reboot.

### Two payloads — know the difference

| | `release/` | `universal/` |
|---|---|---|
| Payload | `preload.so` | `preload_universal.so` |
| Manager | **SukiSU Nova only** | KernelSU / KernelSU-Next / BakaSU / SukiSU Nova |
| Device-verified | ✅ Yes | ⚠️ **NOT verified on device** |
| Notes | Nova package + signature baked in at build time | Registers four manager signatures at runtime, auto-detects installed manager |
| Advice | Use this for a working setup | Try it for other managers, **no guarantee** |

The universal build was verified on PC only (valid arm64 shared object, constructor present, three embedded assets intact, four certificates correctly extracted). Its on-device behavior is **untested** — check `/data/local/tmp/postroot.log`. The Nova path matches `release/` and carries the least risk.

### How it works

1. **Escalate to uid 0** — `cve-2026-43499` (GhostLock): a `rtmutex.remove_waiter()` UAF on 4.19 plus futex PI requeue yields an arbitrary write; `perf_event_open` leaks KASLR; overwrite `cred/real_cred` with `init_cred` and disable SELinux.
2. **Attach KernelSU** — zero `sig_enforce` first (else module signature enforcement returns errno 126), then load the 8T-specific 4.19 `kernelsu.ko` (`level=3 allow_shell=1 kln=<kallsyms_lookup_name>`), switch to `u:r:ksu:s0`, restore SELinux Enforcing.
3. **Bypass OPlus secureguard** — `oplus_invoke_syscall()` flags privilege escalation and SIGKILLs su; `oplus_bypass.ko` uses kprobes to skip `oplus_root_check_succ` and `oplus_root_reboot`.

Only one successful escalation per boot; reboot to retry. Keep the screen on and the injector process alive (a dangling pointer may panic the kernel otherwise).

### Quick start

```bash
powershell -ExecutionPolicy Bypass -File release\push.ps1     # Windows
ADB=adb sh release/push.sh                                     # Linux / macOS / WSL
adb push release/run.sh /data/local/tmp/run.sh
adb shell "sh /data/local/tmp/run.sh"
adb shell "su -c id"    # after ~30-45s
```

Phone-only: install Shizuku + a GhostLock AAK launcher, authorize, pick `preload.so`, keep the launcher alive. Install the official SukiSU-Nova APK yourself (`com.sukisu.nova`).

### Target

OnePlus 8T `KB2005` (kebab), Snapdragon 865 / SM8250, aarch64, OxygenOS 14.0.0.602 / Android 14, kernel `4.19.157-perf+` (PREEMPT, non-GKI).

### References

- **4.19 kernel / exploit reference**: [cve-2026-43499-419-poc](https://github.com/173808933/cve-2026-43499-419-poc) — device-tested findings for Oppo/OnePlus 4.19 kernels, **not a generic CVE project**; offsets and target constants were adapted from it.
- ROM payload: [oplus_archive / KB2005_14.0.0.602(EX01)](https://github.com/luk1337/oplus_archive)
- KernelSU late-load ([PR #3258](https://github.com/tiann/KernelSU/pull/3258)); the 4.19 LKM here is based on SukiSU-Nova v3.0.0 (GPL-3.0).
- `oplus_bypass.ko` and glue code: GPL-2.0.

**GitHub acceleration**: when direct access is slow, prefix a gh-proxy domain to the original GitHub URL (path unchanged). Preferred `https://gh-proxy.org/`; IPv4-only `https://v4.gh-proxy.org/`; IPv6-only `https://v6.gh-proxy.org/`; CDN `https://cdn.gh-proxy.org/`; fallback `https://axisnow.gh-proxy.org/`. Try serially in that order — never probe in parallel.

### Disclaimer

**This repo was organized by AI as a reference record; AI cannot replicate your content — it can only use your material as reference and inspiration.**

The 4.19 era is entirely **non-GKI**: every kernel differs by build version — **even the same model and the same version number can ship different kernels**. Therefore the offsets, constants, signatures, scripts, and the whole approach here are **not drop-in ready**; reference only.

> Like cooking: even with the same spices and heat as a fine restaurant, the result varies from person to person. Same recipe does not mean identical food.

For authorized security research / learning only. No partition writes, no bootloader unlock, resets on reboot. You are responsible for any loss (including data loss or a bricked device).

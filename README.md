<div align="center">

<img src="images/hero.png" alt="Phicomm N1 · Android TV 9" width="100%">

# Phicomm N1 · Android TV 9

**为斐讯 N1（Amlogic S905D / p230）打造的原生 Android TV 9**

[![Release](https://img.shields.io/github/v/release/dydydd/N1-ATV9?color=4ade80&label=release)](https://github.com/dydydd/N1-ATV9/releases)
[![Platform](https://img.shields.io/badge/platform-Amlogic%20S905D-blue)](#-硬件)
[![Android](https://img.shields.io/badge/Android-9%20%2F%20SDK%2028-3ddc84)](#-已实现)
[![Kernel](https://img.shields.io/badge/kernel-4.9.113%20arm64-orange)](#-内核与启动)
[![License](https://img.shields.io/badge/license-GPL--2.0-lightgrey)](LICENSE)

[已实现](#-已实现) · [截图](#-截图) · [安装](#-安装) · [编译](#-编译) · [原理](#-内核与启动) · [已知问题](#-已知问题与限制) · [救砖](#-救砖)

</div>

---

## 这是什么

斐讯 N1 出厂是 Android 7.1.2 的「盒子」系统（`ro.build.characteristics=mbx,nosdcard`），不是 Android TV。这个项目把它换成了**真正的 Android TV 9**：Google TV 桌面、Google 原生 TV 设置、Leanback 应用生态。

难点在于 N1 的安全启动是开着的（`/sys/class/defendkey/secure_check = encrypt`，boot 分区是 AMLSECU 签名格式），任何未签名的 `boot.img` 都会被拒绝。本项目用「**自编译 arm64 内核 + U-Boot `booti`**」绕过这个限制，而不是破解 bootloader —— 原厂 `bootloader`、`reserved`（MPT 分区表）、`boot`、`recovery` 全部原样保留，随时可以退回去。

<h3 align="center">开机直接进 Google TV，不是盒子 UI</h3>

<img src="images/google-tv-home.jpg" alt="Google TV 桌面" width="100%">

## ✨ 已实现

| 能力 | 状态 | 说明 |
|---|---|---|
| Android TV 9 / SDK 28 | ✅ | `ro.build.characteristics=tv,nosdcard`，Google TV Launcher |
| arm64 内核 | ✅ | 自编译 `Linux 4.9.113`，`ARCH=arm64` |
| 冷启动 / 热重启 | ✅ | 彻底断电再上电、`adb reboot` 均可正常进入系统 |
| 硬件解码 H.264 | ✅ | 720p / 1080p / **4K**，走 `OMX.amlogic.avc.decoder.awesome` |
| 硬件解码 HEVC | ✅ | 8-bit 1080p / **4K**；**10-bit Main10** |
| 硬件解码 VP9 | ✅ | 含 **profile 2 (10-bit)** |
| 硬件解码 MPEG-1/2/4、MJPEG | ✅ | `OMX.amlogic.mpeg2/mpeg4/mjpeg` |
| AVS / AVS2 / VC-1 / Real | ✅ 模块就绪 | arm64 模块开机自动加载，缺样片未实测 |
| GPU 加速 | ✅ | arm64 Mali Utgard r8p0，`GL_MAX_VIEWPORT_DIMS = 4096` |
| 有线网络 | ✅ | `eth0`，DHCP + 外网 + DNS |
| WiFi（AP6255） | ✅ | arm64 `dhd.ko`，5 GHz / 433 Mbps / WPA2 |
| 蓝牙（BCM4345C0） | ✅ | 11 个 profile 全部注册，`state: ON` |
| HDMI 音频 | ✅ | AAC / AC3 / DTS 解码为 PCM 输出到电视 |
| USB ADB + 网络 ADB | ✅ | root shell，`5555` 持久化 |
| 救砖路径 | ✅ | Mask ROM 短接 + USB 烧录，bootloader 未动 |

### 实测硬解矩阵

数据来自 `dumpsys media.metrics`（codec 释放时落盘），全部为 `OMX.amlogic.*.decoder.awesome`：

| 编码 | 分辨率 | 帧 / 丢帧 |
|---|---|---|
| H.264/AVC | 1280×720 | 133 / 0 |
| H.264/AVC | **3840×2160** | 91 / 0 |
| HEVC 8-bit | 1920×1080 | 148 / 0 |
| HEVC 8-bit | **3840×2160** | 91 / 0 |
| **HEVC 10-bit (Main10)** | 1280×720 | 151 / 0 |
| VP9 | 1280×720 | 151 / 0 |
| **VP9 profile 2 (10-bit)** | 1280×720 | 151 / 0 |
| MPEG-2 | 1280×720 | 正常 |
| MPEG-4 Part 2 | 1280×720 | 正常 |
| MJPEG | 1280×720 (AVI) | 126 / 1 |

> MJPEG 必须放在 AVI 等支持的容器里；MJPEG-in-MOV 会因 `MPEG4Extractor` 不支持 JPEG 视频轨报 `-1007`，与解码器无关。

## 📸 截图

<table>
<tr>
<td width="50%"><img src="images/android9-about.jpg" alt="Android 9 系统信息"><br><sub><b>Android 9 / SDK 28</b>，IP、MAC、蓝牙地址全部正常</sub></td>
<td width="50%"><img src="images/iptv-playback.jpg" alt="硬件解码播放"><br><sub><b>IPTV 硬件解码播放</b>，1080p 流畅</sub></td>
</tr>
<tr>
<td width="50%"><img src="images/senplayer.jpg" alt="SenPlayer"><br><sub><b>SenPlayer</b> 等第三方播放器可用</sub></td>
<td width="50%"><img src="images/google-tv-home-2.jpg" alt="Google TV 桌面"><br><sub><b>Google TV 桌面</b>，原生 Leanback 应用</sub></td>
</tr>
</table>

## 🧩 硬件

| 项目 | 参数 |
|---|---|
| 型号 | Phicomm N1（`p230`） |
| SoC | Amlogic S905D（GXL），四核 Cortex-A53 |
| 内存 / 存储 | 2 GB DDR4 / 8 GB eMMC |
| GPU | Mali-450 MP5（Utgard r8p0） |
| WiFi / BT | Ampak AP6255（BCM43455 + BCM4345C0） |
| 有线 | 10/100/1000 M（Realtek PHY，`stmmac` / `dwmac-meson`） |
| 显示 | HDMI 2.0，最大 4K60 |

### 分区布局（原厂 MPT，未修改）

MPT 表在 `reserved` 分区起始（eMMC 偏移 `0x2400000`），不是 MBR。本项目的用法：

| 分区 | 起始 | 大小 | 本固件用途 |
|---|---|---|---|
| `bootloader` | 0 | 4 MB | 原厂，**未改** |
| `reserved` | 36 MB | 64 MB | 原厂 MPT 表，**未改** |
| `cache` | 108 MB | 512 MB | → 写入 ATV9 **vendor**（`p3`） |
| `env` | 628 MB | 8 MB | U-Boot 环境（`bootcmd`） |
| `logo` | 644 MB | 32 MB | 原厂 |
| `recovery` | 684 MB | 32 MB | 原厂（救砖回退用） |
| `rsv` | 724 MB | 8 MB | ATV9 中作为 `/cache` |
| `tee` | 740 MB | 8 MB | 原厂 |
| `crypt` | 756 MB | 32 MB | ATV9 中作为 `/metadata` |
| `misc` | 796 MB | 32 MB | `+1 MB` 内核、`+25 MB` DTB |
| `boot` | 836 MB | 32 MB | 原厂 7.1.2 内核，未被使用 |
| `system` | 876 MB | 1280 MB | ATV9 **system**（`p12`） |
| `data` | 2164 MB | 5292 MB | Android TV 数据 |

**核心思路**：`system` 和 `vendor` 塞进原有的 `system` / `cache` 分区，内核和 DTB 放进 `misc`，U-Boot 环境改成用 `booti` 直接启动。**一个字节的分区表都没有动**，所以救砖永远有路。

## 🚀 安装

有两种刷法，任选一种：

| 方式 | 需要 | 适合 |
|---|---|---|
| **A. 单文件 `.img`**（推荐） | Windows + [USB_Burning_Tool](https://github.com/dydydd/N1-ATV9/releases) | 只想刷机，不想装 Linux 工具链 |
| **B. 分区包 + 脚本** | Linux + `bash`/`libusb` | 想看清每一步、或者要自己改镜像 |

---

### A. 一键烧录（单个 `N1-ATV9-v1.1.0.img`）

镜像已经打包成 Amlogic 官方格式，USB_Burning_Tool 导入 → 点 Start → 短接进 Mask ROM 即可，
全程约 3 分钟，**不需要 Linux、不需要 `update` 命令行**。

| 项 | 值 |
|---|---|
| 文件 | `N1-ATV9-v1.1.0.img`（1,917,766,984 字节） |
| SHA-256 | `bf42e338d2853481a3ff25a1ed9c9d35582e8834bb40729c21c104e087469245` |
| 写入分区 | `bootloader`(原厂签名，逐字节相同)、`cache`=vendor、`env`、`misc`=内核+DTB、`system` |
| 不动分区 | `boot`、`recovery`、`logo`、`tee`、`rsv`、`crypt`、`reserved`(MPT)、`data` |

```text
1. 装驱动：工具目录\Amlogic\USB_Burning_Tool\WorldCup_Device\InstallDriver.exe（管理员）
2. 打开 USB_Burning_Tool → 文件 → 导入烧录包 → N1-ATV9-v1.1.0.img
3. 取消勾选「擦除 bootloader」和「擦除 flash」
4. 点「开始」，然后：拔电 → A-A 线接 靠近 HDMI 的 USB 口 → 短接主板背面两点 → 插电
5. 工具显示「连接成功」后松开镊子，等 100% / 烧录成功
6. 点停止 → 拔电 5 秒 → 插电冷启动（必须冷启动）
```

关键点：

- 镜像里的 `DDR.USB` / `UBOOT.USB` 是**斐讯签名的**启动链，不是底包 s905x 的通用件。用别家的 img 会在 `Romcode/Initialize DDR` 卡住。
- `bootloader` 这一项写的是原厂 4 MiB 签名镜像，与本机现有内容 SHA-256 完全相同（`47671dde…`），即使勾了「擦除 bootloader」也不会变砖。
- `env` 里存着你的 MAC 与序列号。发布镜像用占位值（`AA:BB:CC:DD:EE:01` / `…:02` / `N1ATV9XXXXXXXXX`）避免撞 MAC。刷之前先备份、刷之后写回：

```bash
# 刷机前（原厂系统 adb 可用时）
adb shell 'dd if=/dev/block/env bs=65536 count=1 2>/dev/null' > my-env.bin
python3 scripts/set-env.py --in my-env.bin --print

# 刷完之后写回自己的 MAC / 序列号（images/env.bin 来自固件包或本仓库解出的镜像）
python3 scripts/set-env.py --in N1-ATV9-20261229/images/env.bin \
    --mac FC:7C:02:88:36:D7 --wifi FC:7C:02:88:36:D6 \
    --serial SN1234567890123 --push
```

完整步骤、失败错误码对照、救砖命令见 **[docs/burn-img.md](docs/burn-img.md)**。

---

### B. 分区包 + 脚本

#### 前置

- 一台 Linux PC（脚本依赖 `bash`、`libusb`）
- 一根 **USB 双公头线**
- 一个能短接的东西（镊子 / 回形针）
- 已下载 [Releases](https://github.com/dydydd/N1-ATV9/releases) 里的固件包

#### 1. 进 Mask ROM（USB 烧录模式）

1. 拔掉 N1 电源，**双公头线保持连接**电脑和 N1 靠近 HDMI 的 USB 口
2. 拆开底盖，找到主板背面两个短接点（见下方图片）
3. 镊子持续接触两个触点，**插上电源**，保持约 2 秒后松开

<p align="center">
  <img src="images/n1-short-points.jpg" alt="N1 主板背面短接点" width="560">
  <br>
  <sub>主板背面红圈内两个触点 —— 短接后插电，约 2 秒松开</sub>
</p>

4. PC 端确认识别到 `1b8e:c003`：

```bash
lsusb | grep 1b8e        # 1b8e:c003
```

#### 2. 刷入

```bash
tar -I zstd -xf N1-ATV9-*.tar.zst
cd N1-ATV9-*/
sudo bash scripts/flash_atv9.sh
```

脚本会等待 `2-4-0-0`，自动加载 USB U-Boot，然后写入 `cache`(vendor)、`system`、`misc`(内核+DTB)、`env`(bootcmd)，**不碰 `bootloader` 和 `reserved`**。

#### 3. 冷启动（重要）

```text
拔掉电源 → 等 3 秒 → 插回电源
```

⚠️ **不要只做热复位**。从 Mask ROM 热复位可能仍停在 Mask ROM。必须彻底断电再上电。

#### 4. 验证

```bash
adb devices -l
adb connect 192.168.1.100:5555
adb shell getprop ro.build.version.sdk        # 28
adb shell getprop ro.build.characteristics    # tv,nosdcard
adb shell getprop sys.boot_completed          # 1
```

> ⚠️ **data 分区**：刷机脚本**不写 `data`**，但 Android 7.1.2 → 9 会触发一次 framework 数据重置。
> `/sdcard` 里的照片、视频、文档会保留；**应用数据（登录状态、游戏存档、App 数据库）会丢失**。
> 详见 [docs/install.md — data 分区](docs/install.md#45-data-分区我的旧数据还在吗)。刷机前请自行 `adb pull /sdcard/` 备份。

## 🔨 编译

完整步骤见 [`docs/build.md`](docs/build.md)，概要：

```bash
# 1. 内核（arm64）
git clone https://github.com/Amlogic-Lineage/linux-pie  # 或 khadas-vims-pie 分支
make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- meson64_defconfig
make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- Image dtbs -j$(nproc)

# 2. Mali GPU 模块（arm64）
git clone https://github.com/khadas/android_vendor_amlogic_gpu
# → utgard/r8p0，CONFIG_MALI400=m CONFIG_MALI450=m

# 3. WiFi 模块（arm64）
git clone https://android.googlesource.com/kernel/amlogic-tv-modules/dhd-driver
# → bcmdhd.100.10.315.x

# 4. 媒体解码模块（arm64）—— 本项目的主力工作
git clone -b android-tv-4.9-pie \
  https://android.googlesource.com/kernel/amlogic-tv-modules/media_modules
# 见 media64/BUILD_NOTES.md，需要 pts API 兼容补丁
```

各模块的构建细节、踩坑记录和产物校验值都在 [`media64/BUILD_NOTES.md`](media64/BUILD_NOTES.md)。

## ⚙️ 内核与启动

### 为什么不破解安全启动

N1 的 bootloader 只接受 AMLSECU 签名的 boot 镜像。破解意味着动 `bootloader`，一旦失败就是真砖。本项目改用一条很干净的路径：

```text
U-Boot（原厂，安全启动照旧开着）
  └─ 读 env 里的 bootcmd
      ├─ mmc dev 1
      ├─ mmc read 0x1080000 0x18e800 0xbfd5     # misc +1MB  → arm64 内核
      ├─ mmc read 0x1000000 0x19a800 0x5d       # misc +25MB → p230 DTB
      └─ booti 0x1080000 - 0x1000000
```

U-Boot 的 `booti` 直接跳转到内存里的 arm64 内核，不经过签名校验。**bootloader 一个字节都没改**。

### U-Boot 环境的关键两行

```text
initargs   = root=/dev/mmcblk0p12 rootfstype=ext4 init=/init console=ttyS0,115200 \
             no_console_suspend earlyprintk=aml-uart,0xc81004c0 buildvariant=userdebug \
             androidboot.hardware=amlogic
EnableSelinux = permissive
bootcmd    = mmc dev 1; mmc read 0x1080000 0x18e800 0xbfd5; \
             mmc read 0x1000000 0x19a800 0x5d; booti 0x1080000 - 0x1000000; \
             run recovery_from_flash
```

原厂 `preboot` 保留（里面会跑 `storeargs`，用 `initargs` 拼出完整 `bootargs`）。失败时自动回退 `recovery_from_flash`。

> ⚠️ 原厂 `preboot` 含 `try_auto_burn=update 700 750`，每次开机有约 0.7 秒的 USB 烧录窗口。**正常开机时不要在 PC 上跑 `update identify/scan`**，否则可能抓住这个窗口停在 U-Boot USB 模式。

## 🔧 本次移植解决的主要问题

| 问题 | 根因 | 解决 |
|---|---|---|
| 原厂 32 位解码模块加载不了 | arm64 内核不认 32 位 `.ko` | 从 Amlogic `media_modules` 编译 21 个 arm64 模块 |
| 媒体模块与内核 PTS API 不匹配 | 内核的 `pts_lookup_*` 多一个 `frame_size` 参数 | 用 `-include` 注入兼容头包装 |
| 解码固件版本冲突 | 原厂 `video_ucode.bin` 是 pack v0.0.2，模块只认 v0.0.1 | 换成 media_modules 配套的 885,760 字节固件 |
| 开机后视频全挂 | 同一个 OMX 组件名在两个 XML 里重复声明，`MediaCodecsXmlParser` 解析失败 | 改成单条 `<MediaCodec>` + 多个 `<Type>` |
| 音频没声音 | `defaultOutputDevice=Speaker`，N1 没喇叭 | 改成 `HDMI Out` |
| WiFi 连不上 | 以太网是默认网络时 `hasConnectionRequests()` 为空，`CMD_START_CONNECT` 直接 bail | 先 `ip link set eth0 down` 再连 WiFi |
| 蓝牙"不存在" | 服务名是 `vendor.bluetooth-1-0`，且 HCI 在 `libbt-vendor` 用户空间，不走内核 | 无需内核模块；补 `persist.service.bdroid.bdaddr` 固定 MAC |
| 开机自动进 IPTV | IPTV 应用有 `BootReceiver` | `pm disable com.vesaa.mytv/.BootReceiver` |

## ⚠️ 已知问题与限制

- **WiFi 需要先断开以太网才能连接**（框架层缺陷，见上表）。连上后两者可共存。
- **AC3/DTS 无法源码透传**：取决于电视/功放的 EDID。测试用电视只报 `PCM, 2 ch`，所以解码为 PCM 输出。换支持 AC3/DTS 的电视或加功放即可透传。
- **AVS / AVS2 / VC-1 / Real 缺样片实测**：arm64 模块已加载、OMX 组件已声明，但 ffmpeg 没有这些编码器，无法自造测试片。
- **H.264 MVC 缺样片**：通路就绪（`amvdec_h264mvc` + `h264_mvc` 固件），需要 Blu-ray 3D 的 `.m2ts`。
- **`esplayer` 命令行工具不可靠**：播 H.264 裸流会触发 `amvdec_mh264` 的 `vh264_vf_put` Oops。请用 Gallery / IPTV / 任何走 MediaCodec 的应用。
- **`libmedia_amlogic.so` 缺失**：Amlogic 私有播放器库，公开源拿不到，只影响旧 MediaPlayer/DRM 路径，不影响当前 OMX 硬解。
- **网络 ADB 5555 默认开启且免认证**（`ro.adb.secure=0`）：不在可信局域网时建议关掉。
- **Google 账号登录未验证**：SetupWizard 设为 OPTIONAL，可离线跳过。

## 🩹 救砖

**只要 `bootloader` 和 `reserved` 没坏，N1 永远救得回来。** 它们在本项目里从未被写过。

```bash
# 进 Mask ROM（同上），然后恢复原厂
cd N1-ATV9-*/
N1_BACKUP=/path/to/your/backup bash scripts/restore_stock.sh
```

恢复脚本会写回 `boot`、`recovery`、`cache`、`system`、`misc`、`rsv`、`crypt`、`env`，不动 `bootloader` / `reserved`。

> 刷机前请自己先备份原厂分区。`adb shell` 是 root，`dd if=/dev/block/<part>` 即可。

## 📁 仓库结构

```text
N1-ATV9/
├── images/                  README 截图与 banner
├── docs/
│   ├── install.md           详细安装步骤（含短接点图解）
│   ├── build.md             内核 / Mali / WiFi / 媒体模块编译
│   └── troubleshooting.md   排障手册
├── scripts/
│   ├── flash_atv9.sh        安装脚本（只写 4 个分区）
│   └── restore_stock.sh     恢复原厂脚本
├── patches/                 改过的 vendor 文件（可直接比对）
│   ├── audio_policy_configuration.xml
│   ├── media_codecs_ext.xml
│   ├── init.amlogic.media.rc
│   └── init.amlogic.bluetooth.rc
├── media64/
│   ├── BUILD_NOTES.md       arm64 媒体模块完整构建记录
│   ├── patches/             pts API 兼容头、Makefile 改动
│   └── modules-hashes/      21 个模块的 SHA-256（二进制走 Release）
└── logs/                    实机验证日志
```

## 🙏 致谢

- [Amlogic-Lineage](https://github.com/Amlogic-Lineage) —— 64 位内核源码与设备树
- [Khadas](https://github.com/khadas) —— GPU vendor 驱动、设备树参考
- [AOSP amlogic-tv-modules](https://android.googlesource.com/kernel/amlogic-tv-modules/) —— dhd / media_modules 源码
- slimBOXtv —— Android TV 9 底座
- 以及所有把 N1 玩出花来的社区前辈

## 📄 License

内核模块与衍生自 Amlogic GPL 源码的部分遵循 **GPL-2.0**，详见 [LICENSE](LICENSE)。
文档与脚本同样以 GPL-2.0 发布。

---

<div align="center">

**本项目仅用于个人设备的学习与研究。刷机有风险，操作前请务必备份。**

如果这个项目帮到了你，点个 ⭐ 就是最好的支持。

</div>

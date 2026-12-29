# 安装指南

本文是 `scripts/flash_atv9.sh` 的完整说明，包括短接点位置、每一步的预期输出和失败处理。

## 0. 前置检查

| 项目 | 要求 |
|---|---|
| 系统 | Linux（x86_64）。脚本用到 `bash`、`libusb-1.0`、`zstd` |
| USB 线 | **USB 双公头线**（A-A），普通充电线不行 |
| 工具 | 镊子 / 回形针 / 细金属丝（短接用） |
| 电源 | N1 原装 12V/2A |
| 网络 | 网线接路由器（可选，用于刷完后验证） |

安装依赖：

```bash
# Debian/Ubuntu
sudo apt install libusb-1.0-0 zstd
# Arch
sudo pacman -S libusb zstd
```

## 1. 找到短接点

拆开 N1 底盖：撕掉四个橡胶脚垫，拧下四颗螺丝，取出主板。

主板**背面**有两颗相邻的小触点（靠近 eMMC 一侧）。短接这两点即可让 SoC 跳过 eMMC 启动、直接进入 Mask ROM。

<p align="center">
  <img src="../images/n1-short-points.jpg" alt="N1 主板背面短接点位置" width="640">
  <br>
  <sub><b>红圈内两个触点</b>：用镊子同时接触即可</sub>
</p>

> 短接前请确认板子上没有其他金属异物。只需要接触这两个点，不要碰周围贴片元件。
> 短接时间控制在 2 秒左右，看到 PC 识别到设备后**立即松开并移开**。

## 2. 进入 Mask ROM

顺序很重要：

1. **拔掉 N1 电源**（DC 插头）
2. **双公头线保持连接**：一头接 PC 的 USB 口，一头接 N1 靠近 HDMI 的那个 USB 口
3. 镊子同时接触两个短接点，**保持不动**
4. **插上电源**
5. 电脑上确认识别：

```bash
lsusb | grep 1b8e
# Bus 003 Device 012: ID 1b8e:c003 Amlogic, Inc.
```

6. 看到设备后，**大约 2 秒**松开镊子

### 判断当前模式

用仓库附带的 `update` 工具（在固件包的 `tools/` 里）：

```bash
cd tools
sudo ./update identify
# Mask ROM:     This firmware version is 2-4-0-0
# U-Boot USB:   This firmware version is 0-7-0-16
```

首次短接进入的是 `2-4-0-0`。脚本会自动把它引导到 `0-7-0-16`。

### 常见失败

| 现象 | 原因 | 处理 |
|---|---|---|
| `lsusb` 看不到 `1b8e` | 短接没接触好，或线不对 | 换线、重新短接；确认是 USB 数据线 |
| 一直停在 `2-4-0-0` | 镊子还搭在触点上 | **完全移开**镊子 |
| 看到别的 USB 设备 | 接成了 HDMI 附近的 USB3 口以外 | 换到靠近 HDMI 的口 |

## 3. 刷入

```bash
tar -I zstd -xf N1-ATV9-*.tar.zst
cd N1-ATV9-*/
sudo bash scripts/flash_atv9.sh
```

脚本流程：

```text
1. 等 Mask ROM / U-Boot USB
2. 若是 Mask ROM → 加载 USB U-Boot（最多重试 5 次）
3. 写 vendor  → 旧 cache 分区 (p3)    512 MB
4. 写 system  → p12                1280 MB
5. 写 misc    → 内核 + DTB + BCB     32 MB
6. 写 env     → bootcmd               64 KB
7. 回读校验 env
```

预期输出（关键行）：

```text
发现 Mask ROM
== 加载 USB U-Boot，尝试 1/5 ==
>>> Load bl2 and init DDR
...
after bootstrap: This firmware version is 0-7-0-16
== 写入 vendor 到旧 cache 分区 (p3) ==
== 写入 system 到 p12 ==
== 写入 misc (内核 + DTB + BCB) ==
== 写入 U-Boot env (bootcmd = mmc read + booti) ==
env 校验 OK
================ 写入完成 ================
```

如果中途失败，脚本会停下并说明是哪一步。可以修正后重跑（脚本是幂等的，会重写相关分区）。

## 4. 冷启动（**最容易错的一步**）

```text
拔掉 N1 电源 → 等 3 秒 → 插回电源
```

⚠️ **必须彻底断电**。从 Mask ROM 状态做热复位（`update reset` 或 `adb reboot`）可能仍然停在 Mask ROM，表现为黑屏无反应。

冷启动后 30–60 秒进入 Android TV 9。

## 4.5 data 分区（我的旧数据还在吗）

**本固件不写 `data` 分区**，`flash_atv9.sh` 只动 `cache`(vendor)、`system`、`misc`、`env` 四个分区。

但要注意：Android 7.1.2 → Android 9 **跨了两个大版本**，Android 9 首次启动时无法升级旧的 `/data`，会做一次 framework 数据重置。实际表现是：

| 位置 | 结果 | 说明 |
|---|---|---|
| `/data/data`（应用数据库、登录状态、游戏存档） | ❌ **丢失** | 框架重建，`packages.xml` 变成 `sdkVersion="28"` |
| `/data/system`（系统设置、已装应用清单） | ❌ **丢失** | 同上 |
| `/data/media/0`（即 `/sdcard`，照片/视频/下载文档） | ✅ **保留** | 重置只清 framework 数据，不动用户存储 |

判断依据：

```bash
# framework 数据是不是新的（sdkVersion=28 表示是 Android 9 新建的）
adb shell 'head -3 /data/system/packages.xml'

# 用户存储的目录时间戳（能看到刷机之前的时间就说明保留了）
adb shell 'ls -la /data/media/0'
```

### 刷机前一定要备份 data

**`flash_atv9.sh` 不会备份 data**，请自行处理：

```bash
# 方式一：整分区备份（5.2 GB，最保险）
adb shell 'dd if=/dev/block/data of=/sdcard/data.img bs=4M'   # 需要外部存储
# 或
adb pull /dev/block/data data.img                              # 直接拉到 PC

# 方式二：只备份用户文件（体积小，通常够用）
adb pull /sdcard/ ./sdcard-backup/

# 方式三：旧系统还在时，把关键 App 的数据导出来
adb shell 'run-as <包名> tar -cf /sdcard/<包名>.tar .' 2>/dev/null ||   adb shell 'su -c "tar -cf /sdcard/<包名>.tar /data/data/<包名>"'
```

如果你是**从原厂 Android 7 直接刷过来**，想保住应用数据，只有两条路：

1. **接受**：用户文件保住，应用数据重配（登录、存档会丢）
2. **先降级过渡**：把系统先升到 Android 8 让 `/data` 完成一次升级，再升 9 —— 但本项目没有 Android 8 的中间镜像，实践上不推荐，成本远高于重配

> 已经刷完才发现没备份？`/data/media/0` 里的用户文件通常还在，先 `adb pull /sdcard/ ./backup/` 抢救一遍。

## 5. 验证

```bash
adb devices -l
# CAQDB3XXXXXXXXXX  device usb:3-1 product:franklin model:S905X device:franklin

adb shell getprop ro.build.version.sdk       # 28
adb shell getprop ro.build.characteristics   # tv,nosdcard
adb shell getprop sys.boot_completed         # 1
```

网络 ADB：

```bash
adb connect 192.168.1.100:5555
```

硬解验证：

```bash
adb shell 'logcat -c'
# 播放任意视频
adb shell 'logcat -d | grep -E "OMX\.amlogic|OMX\.google"'
# 出现 OMX.amlogic.*.decoder.awesome = 硬解
# 出现 OMX.google.*                  = 软解
```

更可靠的判据是 `dumpsys media.metrics`：

```bash
adb shell 'dumpsys media.metrics | grep -oE "codec=OMX[^:]+|frames=[0-9]+|dropped=[0-9]+"'
```

## 6. 首次启动异常怎么办

| 现象 | 处理 |
|---|---|
| 屏幕黑但 ADB 通了 | 按遥控器 HOME；或 `adb shell am start -n com.google.android.tvlauncher/.MainActivity` |
| 卡在设置向导 | 本固件已是 `user_setup_complete=1`；若真卡住，`adb shell settings put secure user_setup_complete 1` |
| 一直重启 | 进原厂 recovery 清 data，再冷启动 |
| 数据是旧 Android 7 的 | 建议清 data：`adb shell twrp wipe data` 或恢复出厂 |

## 7. 回退到原厂

```bash
N1_BACKUP=/path/to/backup bash scripts/restore_stock.sh
```

需要备份目录里有：`boot.img`、`recovery.img`、`cache.img`、`system.img`、`misc.img`、`rsv.img`、`crypt.img`、`env.img`。

没有备份的话，可以下载斐讯官方 N1 线刷包用同一套 Mask ROM 流程刷回。

刷回后同样需要**冷启动**。

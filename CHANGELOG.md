# Changelog

本项目遵循 [Semantic Versioning](https://semver.org/lang/zh-CN/)。

## [1.1.0] — 2026-12-29

单文件烧录镜像。不用 Linux、不用 `update` 命令，USB_Burning_Tool 导入 `N1-ATV9-v1.1.0.img`
点 Start 即可刷完。

### Added

- **`N1-ATV9-v1.1.0.img`**（1,917,766,984 B，`fd1b4ca8…`）：Amlogic `AMLIMAGE` v2 格式，
  含 `bootloader` / `cache`(vendor) / `env` / `misc` / `system` 五项，`ampack verify` 通过
- **斐讯签名 USB 启动链**：`DDR.USB` = `u-boot.bin.encrypt.usb.bl2`（48 KiB），
  `UBOOT.USB` = `u-boot.bin.encrypt.usb.tpl`（补零到 768 KiB）。N1 开了安全启动，
  Mask ROM 只认斐讯签名 BL2，通用 s905x 底包的 DDR.USB 会在 `Romcode/Initialize DDR` 失败
- **`meson1.dtb`**：按 `AML_` 容器格式（v2，count=1，载荷从 0x800 起、0xE000 对齐）
  重新封装 `gxl_p230_2g_norepart.dtb`，替换底包里的 s905x 分区表描述
- **烧录专用 dtb**：在 `partitions` 节点里补齐 `bootloader`(4 MiB) / `reserved`(64 MiB) / `env`(8 MiB)
  三条（原 p230 设备树只有 10 条，没有 env 与 bootloader），让烧录工具能识别并写入这两个分区；
  运行时内核用的 dtb（`misc` 里那份）**没有改动**
- **`scripts/set-env.py`**：把发布镜像里的占位 MAC / 序列号替换成你自己设备的，支持
  `--print` / `--out` / `--push`（`dd` 到 `/dev/block/env` + MD5 校验）/ `--display`
- **`scripts/save-env.sh`**：刷机前备份 `env` 分区并打印 MAC、序列号
- **`docs/burn-img.md`**：USB_Burning_Tool 全流程、镜像条目与偏移对照、错误码对照、救砖

### Fixed

| 问题 | 根因 | 修复 |
|---|---|---|
| 发布包 `vendor.img` 里能 grep 到真实蓝牙 MAC | 改文件时 ext4 旧数据块（block `0x7200`）未清零，`icheck` 确认该块已不在任何 inode 上 | 清零该空闲块，复检 `grep fc:7c:02:88:36` 命中数 0 |
| `env.bin` 与实机 `bootargs` 不自洽 | 旧 env 用 `is.bestmode=false` / 576p，且缺 `active_slot` | 从实机 env 重建，仅替换 `serial`/`usid`/`mac`/`ethaddr`/`mac_wifi` 为占位值，`bootcmd`/`initargs`/`storeargs` 与实机逐字节一致 |
| 镜像 `meson1.dtb` 还是 s905x 的 | 首次打包直接复用了底包文件 | 换成 p230 容器 |

### Changed

| 文件 | 旧 SHA-256 | 新 SHA-256 |
|---|---|---|
| `images/vendor.img` | `0b71feb5…` | `39b2c3e171a920b1d81f5e79ff19485fc440f0d818d23746355ea01173becc49` |
| `images/env.bin` | `4eb69f0b…` | `dff3f6533ccd09c3…`（占位 MAC / 序列号） |

## [1.0.0] — 2026-12-29

首个可用版本。斐讯 N1 运行原生 Android TV 9，冷启动验证通过，硬解与网络全通。

### Added

- **arm64 内核**：自编译 `Linux 4.9.113`（Amlogic-Lineage `khadas-vims-pie`），`ARCH=arm64`，支持 COMPAT 运行 32 位用户空间
- **p230 设备树**：基于 `gxl_p230_2g.dts` 适配 N1，分区表保持原厂
- **21 个 arm64 媒体解码模块**：从 Amlogic `media_modules`（`android-tv-4.9-pie`）编译，覆盖 H264/H264MVC/MH264/H265/VP9/MPEG12/MPEG4/MMPEG4/MJPEG/MMJPEG/AVS/AVS2/VC1/Real
- **arm64 Mali Utgard r8p0** GPU 驱动
- **arm64 Broadcom `dhd`** WiFi 驱动（`bcmdhd.100.10.315.x`）
- **U-Boot `booti` 启动方案**：内核与 DTB 存放 `misc`，`bootcmd` 直接 `mmc read` + `booti`，绕过 AMLSECU 安全启动校验，**bootloader 与 reserved 未改动**
- **安装脚本** `scripts/flash_atv9.sh`：Mask ROM → USB U-Boot → 写 vendor/system/misc/env → 回读校验
- **恢复脚本** `scripts/restore_stock.sh`：一键回退原厂分区
- **vendor 补丁**：`audio_policy_configuration.xml`、`media_codecs_ext.xml`、`init.amlogic.media.rc`、`init.amlogic.bluetooth.rc`
- **文档**：安装、编译、排障三份完整手册

### Fixed

| 问题 | 根因 | 修复 |
|---|---|---|
| 原厂 32 位解码模块无法加载 | arm64 内核不认 32 位 `.ko` | 编译 arm64 版本 |
| 模块编译失败 | 内核 `pts_lookup_*` 比媒体分支多 `frame_size` 参数 | `-include` 注入兼容包装 |
| `get firmware fail` | 原厂 `video_ucode.bin` 是 pack v0.0.2，模块只认 v0.0.1 | 换成 media_modules 配套固件 |
| 所有视频无法播放、OMX 服务僵尸化 | 同一 OMX 组件名在两个 XML 重复声明 | 改为单条 `<MediaCodec>` + 多 `<Type>` |
| 音频无声 | `defaultOutputDevice=Speaker`，N1 无喇叭 | 改为 `HDMI Out` |
| WiFi 连不上 | 以太网为默认网络时 `hasConnectionRequests()` 为空 | 先断以太网再连 |
| 蓝牙"不存在" | 服务名 `vendor.bluetooth-1-0`，HCI 在 userspace | 无需内核模块；固定 `persist.service.bdroid.bdaddr` |
| 开机自动进 IPTV | IPTV 应用有 `BootReceiver` | `pm disable com.vesaa.mytv/.BootReceiver` |
| SenPlayer SSL 证书报错 | 系统时间停在 2025-01-30 | 校时 + `Asia/Shanghai` + NTP |
| `esplayer` 播 H.264 触发内核 Oops | `amvdec_mh264` 多实例路径与内核接口不匹配 | 记录为已知问题，改用 MediaCodec 路径 |

### Verified

- 冷启动 / 热重启均正常进入 Android TV 9
- 硬解实测：H.264 720p/4K、HEVC 8-bit 1080p/4K、HEVC **10-bit Main10**、VP9（含 10-bit）、MPEG-2、MPEG-4、MJPEG，全部丢帧 0
- 音频：AAC / AC3 2ch / AC3 5.1 / DTS 5.1 解码为 48 kHz PCM 输出到 HDMI
- 网络：`eth0` DHCP + 外网 + DNS；WiFi 5 GHz 433 Mbps + WPA2；蓝牙 11 个 profile 注册
- ADB：USB + 网络 `5555`，root shell

### Known Issues

- WiFi 需先 `ip link set eth0 down` 才能发起连接（框架层缺陷）
- AC3/DTS 无法源码透传（取决于电视 EDID，测试机仅支持 PCM 2ch）
- AVS / AVS2 / VC-1 / Real / H.264 MVC 缺样片未实测
- `esplayer` 命令行工具播 H.264 裸流会触发内核 Oops
- `libmedia_amlogic.so` 为 Amlogic 私有库，公开源不可得
- 网络 ADB `5555` 默认免认证开启

---

## 版本说明

- **1.0.0** 是首个完整可用版本，覆盖从备份、移植、编译、刷入到救砖的全链路。

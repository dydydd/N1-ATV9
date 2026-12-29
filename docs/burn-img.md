# 一键烧录：`N1-ATV9-v1.1.0.img`

这是**单个可烧录镜像**，用 Amlogic 官方的 **USB_Burning_Tool** 直接导入、点 Start 即可完成
刷机，不需要 Linux、不需要 `update` 命令行、不需要逐条写分区。

镜像下载在 [Releases](https://github.com/dydydd/N1-ATV9/releases)。

| 项 | 值 |
|---|---|
| 文件名 | `N1-ATV9-v1.1.0.img` |
| 大小 | 1,917,766,984 字节（1.79 GiB） |
| SHA-256 | `fd1b4ca8e0db88d626523a4864069359c12ee472b3a7105d384564d06ff18d24` |
| 镜像格式 | Amlogic `AMLIMAGE` v2（与官方固件同格式，`ampack verify` 通过） |
| 适用机型 | 斐讯 N1 / Phicomm p230 / S905D / 2G+8G，**仅此机型** |

---

## 1. 镜像里有什么

烧录只写下面 5 个分区，偏移量与 N1 的真实 MPT 分区表完全一致（未改分区表）：

| 镜像内条目 | 写到分区 | eMMC 偏移 | 大小 | 内容 |
|---|---|---|---|---|
| `system.PARTITION` | `system` (p12) | 876 MiB | 1280 MiB | Android TV 9 系统 |
| `cache.PARTITION` | `cache` (p3) | 108 MiB | 512 MiB | 充当 `/vendor`（21 个 arm64 解码模块、Mali、dhd、音频策略） |
| `misc.PARTITION` | `misc` (p10) | 796 MiB | 32 MiB | arm64 内核 `Image`（偏移 +1 MiB）+ `gxl_p230_2g` DTB（偏移 +25 MiB） |
| `env.PARTITION` | `env` (p4) | 628 MiB | 64 KiB | U-Boot 环境：`bootcmd` = `mmc read` + `booti` |
| `bootloader.PARTITION` | `bootloader` (p1) | 0 | 4 MiB | **原厂签名 bootloader**（与本机现有内容逐字节相同） |
| `DDR.USB` / `UBOOT.USB` | 仅 RAM | — | 48 KiB / 768 KiB | **斐讯签名的 USB 启动链**，供 Mask ROM 校验 |

**不写**：`boot`、`recovery`、`logo`、`tee`、`rsv`、`crypt`、`reserved`（MPT 分区表）、`data`。

> 因为 `boot` 分区保持原厂签名镜像不动，开机才绕道 U-Boot 的 `booti` 直接从 `misc` 里的
> arm64 内核启动——这也是本项目不需要破解安全启动的原因，详见 README「为什么不破解安全启动」。

`DDR.USB` / `UBOOT.USB` 用的是**这台机器自己的**签名 BL2/TPL（`u-boot.bin.encrypt.usb.bl2`
与 `.usb.tpl`），不是底包 s905x 的通用件。斐讯 N1 开了安全启动（
`/sys/class/defendkey/secure_check = encrypt`），Mask ROM 只认斐讯签名的 BL2，用通用镜像会直接
卡在 `Romcode/Initialize DDR`。

---

## 2. 准备

| 项目 | 要求 |
|---|---|
| 电脑 | Windows 10 / 11 x64（虚拟机不行，USB 直通容易掉） |
| 工具 | [USB_Burning_Tool v2.1.6.8](https://github.com/dydydd/N1-ATV9/releases) 或 3.1.0 |
| 驱动 | 工具自带 `WorldCup_Device` 驱动；Win10/11 需先禁用驱动签名强制 |
| 线材 | **USB 双公头线（A-A）**，普通数据线不行 |
| 短接 | 镊子 / 回形针 / 细金属丝 |
| 电源 | N1 原装 12V/2A |
| 备份 | 刷机会覆盖 `env`（里面存着你的 MAC 与序列号），**先看第 3 节** |

### 2.1 安装驱动

1. 解压 USB_Burning_Tool，运行 `USB_Burning_Tool_v2.1.6.8.exe` 安装。
2. 进 `安装目录\Amlogic\USB_Burning_Tool\WorldCup_Device\`，右键 `InstallDriver.exe` → 以管理员运行。
3. 如果提示驱动签名错误：`bcdedit /set testsigning on` 重启，或开机按 F7 选「禁用驱动程序强制签名」。

---

## 3. 刷机前：保住你自己的 MAC

N1 的有线/无线 MAC 与序列号**存在 `env` 分区里**（不在 eFuse），本镜像的 `env` 用的是占位值
`AA:BB:CC:DD:EE:01` / `AA:BB:CC:DD:EE:02` / `N1ATV9XXXXXXXXX`，避免所有人刷完撞 MAC。

刷机前把你的 env 存一份：

```bash
# 设备还跑着原厂 Android 7（adb 已开）时：
adb shell 'dd if=/dev/block/env bs=65536 count=1 2>/dev/null' > my-env.bin
python3 scripts/set-env.py --in my-env.bin --print     # 看 mac / mac_wifi / serial
```

没开 adb 就翻机身贴纸：有线 MAC 印在标签上，无线 MAC 一般是有线 MAC 末位 −1
（例如 `FC:7C:02:88:36:D7` → 蓝牙/无线 `…:D6`）。

刷完之后写回：

```bash
python3 scripts/set-env.py --in ../N1-ATV9-20261229/images/env.bin \
    --mac FC:7C:02:88:36:D7 --wifi FC:7C:02:88:36:D6 \
    --serial SN1234567890123 --push
```

`--push` 会 `dd` 到 `/dev/block/env` 并校验 MD5；冷启动（拔电再插）后生效。

---

## 4. 烧录

### 4.1 导入镜像

1. 打开 USB_Burning_Tool。
2. `文件 → 导入烧录包`，选 `N1-ATV9-v1.1.0.img`。
3. 等校验条跑完（1.8 GB，机械盘约 30 秒，SSD 约 10 秒），列表里应出现：

```
bootloader   PARTITION   4.00 MiB
cache        PARTITION   512.0 MiB
env          PARTITION   64.0 KiB
misc         PARTITION   32.00 MiB
system       PARTITION   1.25 GiB
```

4. **两个勾必须取消**（默认可能是勾上的）：

```
[ ] 擦除 bootloader     ← 取消。镜像里已含原厂签名 bootloader，不需要擦
[ ] 擦除 flash          ← 取消。擦 flash 会连 data 一起清空
```

> 万一你手快勾了「擦除 bootloader」也不会变砖：镜像第 5 项写回的就是原厂 4 MiB 签名
> bootloader，与本机现有内容 SHA-256 完全相同（`47671dde…`）。

5. 点 **开始 / Start**，工具进入「等待连接」。

### 4.2 让盒子进 Mask ROM

1. **拔掉 N1 电源**（DC 头）。
2. 双公头线一头接电脑 USB，一头接 **N1 靠近 HDMI 的那个 USB 口**。
3. 拆开底盖（撕四个脚垫、拧四颗螺丝），找到主板**背面**两个相邻小触点：

<p align="center">
  <img src="../images/n1-short-points.jpg" alt="N1 主板背面短接点" width="640">
  <br>
  <sub><b>红圈内两个触点</b>，镊子同时接触</sub>
</p>

4. 镊子**保持短接**，插上电源。
5. 约 1–2 秒后工具里出现 `连接成功` / `Connect success`，**立刻松开并移开镊子**。
6. 进度条开始走：`初始化 DDR → 下载 BL2 → 下载 UBOOT → 写 bootloader → 写 cache → 写 env → 写 misc → 写 system → 100%`，全程约 **2–4 分钟**（USB2.0）。

成功提示：**`烧录成功 / Burn Successfully`**。

### 4.3 冷启动（必须）

1. 点「停止 / Stop」，关闭工具。
2. **拔掉 N1 电源，等 5 秒，再插上**——从 Mask ROM 热复位会回到 Mask ROM，只有冷启动才会走 eMMC 的 U-Boot。
3. 首次开机 60–120 秒（要重建 `/data`、扫 dex），之后进入 Google TV 桌面。

### 4.4 验证

```bash
adb devices                      # 应有 usb 或 192.168.x.x:5555
adb shell getprop ro.build.version.sdk          # 28
adb shell getprop ro.build.characteristics      # tv,nosdcard
adb shell getprop ro.build.fingerprint | cut -d: -f1
adb shell dumpsys media.audio_flinger | grep -m1 HDMI
adb logcat -d | grep -c 'OMX.amlogic'           # 硬解组件被加载
```

---

## 5. 失败处理

| 现象 | 原因 | 处理 |
|---|---|---|
| `Romcode/Initialize DDR/Read initialize status` | 驱动/线材/USB 口问题；或不是 N1 | 换 USB2.0 口（不要用前置/Hub）、换 A-A 线、重装 WorldCup 驱动 |
| `Romcode/Download BL2/…` 失败 | `DDR.USB` 被拒（不是斐讯签名） | 确认下载的是本仓库 release 的 img，不是第三方 s905x 通用包 |
| 卡在 `Download UBOOT` | USB 传输不稳 | 换口重试；关闭其他占用 USB 的设备 |
| 工具显示 `2-4-0-0` 一直不动 | 短接没松开 / 一直短着 | 移开镊子，拔电 5 秒再上电 |
| 烧到 100% 但开机黑屏 | 只热复位没冷启动 | **拔电** 5 秒再上电 |
| 开机卡在 logo、无 adb | `env` 没写进去 | 用 `scripts/flash_atv9.sh`（Mask ROM + `update`）重写 `env` 与 `misc` |
| 刷完 eth0 无 MAC（`00:00:00:00:00:00`） | 用了占位 env 但没写回 | 跑第 3 节的 `set-env.py --push` |

### 完全失败时的救砖

Mask ROM 永远可进（短接两点），所以最坏情况总能修：

```bash
# Linux + 本仓库 tools/update，短接进 2-4-0-0 后：
cd N1-ATV9-20261229/tools
./update identify
./update partition dev0 system  ../images/system.img normal
./update partition dev0 cache   ../images/vendor.img normal
./update partition dev0 misc    ../images/misc.img   normal
./update partition dev0 env     ../images/env.bin    normal
./update reset        # 然后拔电冷启动
```

回原厂 Android 7（原机备份）：

```bash
./update partition dev0 boot   /home/li/n1-backup/boot.img   normal
./update partition dev0 cache  /home/li/n1-backup/cache.img  normal
./update partition dev0 system /home/li/n1-backup/system.img normal
./update partition dev0 env    /home/li/n1-backup/env.img    normal
```

---

## 6. 这个镜像怎么生成的

镜像由本仓库的脚本从已验证的**设备实机分区**打包而来，可复现：

```bash
# 1) 目录布局（ampack 认这个命名）：<name>.PARTITION / DDR.USB / UBOOT.USB
#    aml_sdc_burn.ini / platform.conf / meson1.dtb
# 2) DDR.USB   = u-boot.bin.encrypt.usb.bl2  (48 KiB, 斐讯签名)
#    UBOOT.USB = u-boot.bin.encrypt.usb.tpl  (619520 B，补零到 768 KiB)
# 3) meson1.dtb = AML_ 容器（v2, count=1），载荷是烧录专用 dtb：
#    p230 设备树 + partitions 节点补 bootloader(4M) / reserved(64M) / env(8M)
#    （运行时内核用的 misc 里那份 dtb 不动）
# 4) aml_sdc_burn.ini 里 erase_bootloader=0 / erase_flash=0
ampack pack upk N1-ATV9-v1.1.0.img --verify
```

`misc` / `cache` / `system` 三项与设备上正在运行的分区逐字节一致（`system` 仅差 5 个
ext4 元数据块：挂载次数与最后挂载时间），`bootloader` 与原厂备份完全相同。

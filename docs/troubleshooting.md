# 排障手册

按现象查。每条都给出**判断依据**和**处理方式**。

---

## 一、刷机相关

### PC 看不到 `1b8e:c003`

```bash
lsusb | grep -i 1b8e
dmesg | tail -20
```

| 原因 | 处理 |
|---|---|
| 线是充电线，没有数据线芯 | 换确认能传数据的双公头线 |
| 短接没接触好 | 重新短接，保持 2 秒 |
| 插的是 N1 的 HDMI 旁边那个口以外 | 认准靠近 HDMI 的 USB 口 |
| PC USB 口供电不足 | 换主板后置 USB 口，别用 hub |

### 一直停在 `2-4-0-0`

```bash
sudo ./update identify
# This firmware version is 2-4-0-0
```

**镊子还搭在触点上**。完全移开，然后断电 3 秒再上电。

### 刷完后黑屏、ADB 不通

按顺序试：

1. **冷启动**：拔电源 → 等 3 秒 → 插回。这一步最容易漏。
2. 若仍黑屏，重新进 Mask ROM，检查 `misc` 里的内核：

```bash
sudo ./update write misc.img 0x1000000
sudo ./update bulkcmd "mmc dev 1"
sudo ./update bulkcmd "mmc read 0x2000000 0x18e000 0x10000"
```

3. 检查 env：

```bash
sudo ./update write env.bin 0x1000000
sudo ./update bulkcmd "mmc dev 1"
sudo ./update bulkcmd "mmc write 0x1000000 0x13A000 0x80"
```

### 开机停在 U-Boot USB 模式（`0-7-0-16`）

原厂 `preboot` 里有 `try_auto_burn=update 700 750`，每次开机会开约 0.7 秒的 USB 烧录窗口。如果这段时间 PC 上有 `update` 工具在轮询，就会被抓住停在 U-Boot。

**正常开机时不要跑 `update identify` / `update scan`。**

已经卡住了：拔电源，确认 PC 上没有 update 进程，再上电。

---

## 二、视频

### 画面卡 / 掉帧 / 软解

先确认走的是硬解还是软解：

```bash
adb shell 'logcat -c'
# 播放视频
adb shell 'logcat -d | grep -E "Component Name OMX|videoDecoderInitialized"'
```

| 输出 | 含义 |
|---|---|
| `OMX.amlogic.avc/hevc/vp9.decoder.awesome` | 硬解 ✅ |
| `OMX.google.*` | 软解 |

更可靠的判据（codec 释放时才落盘，所以要先 `am force-stop` 再读）：

```bash
adb shell 'am force-stop com.android.gallery3d'
adb shell 'dumpsys media.metrics | grep -oE "codec=OMX[^:]+|frames=[0-9]+|dropped=[0-9]+"'
```

**硬解不生效时依次检查**：

```bash
# 1. 模块是否加载（应为 18 个）
adb shell 'lsmod | grep -c amvdec'

# 2. OMX 服务是否活着（必须 running，不能是 stopping）
adb shell 'getprop init.svc.vendor.media.omx'

# 3. 固件版本是否配套
adb shell 'dmesg | grep -E "fw pack|load firmware"'
```

### OMX 服务卡在 `stopping`，所有视频都放不了

这是本项目踩过的最坑的故障。现象：

```bash
adb shell 'getprop init.svc.vendor.media.omx'
# stopping
adb shell 'ps -A | grep omx'
# mediacodec 2950 1 0 0 0 Z [omx@1.0-service]      ← Z = 僵尸
```

**根因**：`/vendor/etc/media_codecs.xml` 和 `/vendor/etc/media_codecs_ext.xml` 里**重复声明了同一个 OMX 组件名**，`MediaCodecsXmlParser` 解析失败，整个 MediaCodecList 崩溃。

后果比想象严重要：不是那一个组件不可用，而是**所有解码器一起消失**，连 8-bit H.264 都播不了。

正确写法是单条声明加多个 `<Type>`：

```xml
<!-- ❌ 错误：两条独立声明 -->
<MediaCodec name="OMX.amlogic.mjpeg.decoder.awesome" type="video/mjpeg" />
<MediaCodec name="OMX.amlogic.mjpeg.decoder.awesome" type="video/x-mjpeg" />

<!-- ✅ 正确：单条 + 多个 Type -->
<MediaCodec name="OMX.amlogic.mjpeg.decoder.awesome">
    <Type name="video/mjpeg" />
    <Type name="video/x-mjpeg" />
</MediaCodec>
```

改之前先 grep 两个文件确认没有同名：

```bash
adb shell 'grep -c "组件名" /vendor/etc/media_codecs.xml /vendor/etc/media_codecs_ext.xml'
```

**已经卡住了**：改回 XML 后必须重启（`adb reboot`），因为僵尸进程清不掉。

### `esplayer` 播 H.264 裸流导致整机重启

```text
Unable to handle kernel paging request
PC is at vh264_vf_put+0x40/0x280 [amvdec_mh264]
Workqueue: threadvdec vh264_work [amvdec_mh264]
Call trace:
  alloc_one_buf_spec+0xac/0x190 [amvdec_mh264]
  vh264_set_params+0x580/0x910 [amvdec_mh264]
```

系统自带的 `esplayer` 是 Amlogic 的老测试工具，走的是 `amvdec_mh264` 多实例路径，与当前内核的 amstream/vdec 接口存在不匹配。

**不要用 `esplayer` 做稳定性测试。** 用 Gallery、IPTV 或任何走 MediaCodec 的应用。

### 某个视频放不出，报 `-1007`

检查容器而不是编码：

| 组合 | 结果 |
|---|---|
| MJPEG in AVI | ✅ 硬解 |
| MJPEG in MOV | ❌ `MPEG4Extractor` 不支持 JPEG 视频轨 |

换容器（`ffmpeg -i in.mov -c copy out.avi`）通常就能解决。

---

## 三、音频

### 完全没声音

```bash
adb shell 'dumpsys media.audio_flinger | grep -E "Output device|Standby|Frames written"'
```

| 现象 | 含义 |
|---|---|
| `Output device: 0x2 (AUDIO_DEVICE_OUT_SPEAKER)` | 走错路了，N1 没喇叭 |
| `Output device: 0x400 (...AUX_DIGITAL\|HDMI)` | ✅ 正确 |
| `Frames written: 0` 且 `Standby: yes` | 没有数据流，查播放器 |

确认策略文件：

```bash
adb shell 'grep -A6 attachedDevices /vendor/etc/audio_policy_configuration.xml'
adb shell 'grep defaultOutputDevice /vendor/etc/audio_policy_configuration.xml'
```

期望：

```xml
<attachedDevices>
    <item>HDMI Out</item>
    ...
</attachedDevices>
<defaultOutputDevice>HDMI Out</defaultOutputDevice>
```

改了之后重启 `audioserver`：

```bash
adb shell 'setprop ctl.restart audioserver'
```

### AC3 / DTS 没有声音但 AAC 正常

先看电视支持什么：

```bash
adb shell 'cat /sys/class/amhdmitx/amhdmitx0/aud_cap'
```

如果只有 `PCM, 2 ch`，说明电视/功放不接受 AC3/DTS 码流，**源码透传在硬件层就不可能**。此时正确行为是解码成 PCM 输出：

```bash
adb shell 'cat /sys/class/audiodsp/digital_raw'   # 0 = PCM（正确）
```

### 播放时音频被视频卡死

现象：起播后 `audio_flinger` 一直 `Standby: yes`，`mediaserver` 的音频解码线程卡在 `OMXClient: IOmx service obtained` 之后不动。

查 OMX 服务里的线程栈：

```bash
adb shell 'for t in /proc/$(pidof media.codec)/task/*; do
  echo "== $t $(cat $t/comm)"; cat $t/stack; done'
```

如果看到 `decoder.awesome` 线程卡在 `amstream_open` 或 `vdec_disconnect`，就是视频解码器把整个 OMX 服务堵死了。**重启**恢复。

如果反复出现，请保存上面的线程栈和 `dmesg | tail -80` 提 issue。

---

## 四、网络

### WiFi 扫得到但连不上

```bash
adb shell 'dumpsys wifi | grep -m1 mWifiInfo'
adb shell 'logcat -d | grep -E "CMD_START_CONNECT|CTRL-EVENT"'
```

看到这条就是本项目记录的那个框架缺陷：

```text
E WifiStateMachine: CMD_START_CONNECT but no requests and not connected, bailing
```

**原因**：以太网作为默认网络时，`WifiStateMachine` 的 `hasConnectionRequests()` 为空，直接放弃连接。

**处理**：先断以太网，连上 WiFi 后再恢复：

```bash
adb shell 'ip link set eth0 down'
# 在设置里连 WiFi
adb shell 'ip link set eth0 up'
```

### `wpa_cli` 连不上控制 socket

```bash
adb shell 'wpa_cli -p /data/misc/wifi/sockets -i wlan0 status'
# Failed to connect to non-global ctrl_ifname: wlan0  error: Connection refused
```

socket 路径错了。supplicant 实际用的是：

```bash
adb shell 'wpa_cli -p /data/vendor/wifi/wpa/sockets -i wlan0 status'
```

`/data/misc/wifi/sockets` 里的是陈旧残留。

### WiFi 模块加载失败，NVRAM 下不进去

```text
_dhdsdio_download_firmware: dongle nvram file download failed
wl_android_wifi_on: Failed
dhd_open : wl_android_wifi_on failed (-35)
```

芯片（BCM43455）落在了坏状态。重新加载模块会触发一次完整的上电时序：

```bash
adb shell 'svc wifi disable; sleep 2; rmmod dhd'
adb shell 'insmod /vendor/lib/modules/dhd.ko \
  firmware_path=/vendor/etc/wifi/6255/fw_bcm43455c0_ag.bin \
  nvram_path=/vendor/etc/wifi/6255/nvram_ap6255.txt'
adb shell 'svc wifi enable'
```

成功标志：

```text
NVRAM version: AP6255_NVRAM_V1.0_29052015
dhdsdio_write_vars: Download, Upload and compare of NVRAM succeeded.
wl_android_wifi_on: Success
```

如果还不行，彻底断电冷启动。

### 有线网络不通

```bash
adb shell 'ip -4 addr show eth0'
adb shell 'cat /sys/class/net/eth0/carrier'   # 1 = 有链路
adb shell 'dmesg | grep -iE "stmmac|dwmac|eth0"'
```

---

## 五、蓝牙

### `getprop init.svc.bluetooth` 是空的

**这是正常的。** 本 ROM 的蓝牙服务名是：

```bash
adb shell 'getprop init.svc.vendor.bluetooth-1-0'
# running
```

### `lsmod | grep -i bt` 什么都没有

**这也是正常的。** 这个 ROM 的 HCI 传输跑在 `libbt-vendor` 用户空间，直接开 `/dev/ttyS1`，内核不参与，所以没有 `hci0`、没有 `hci_uart.ko`、也没有 `hciconfig`/`bluetoothctl`。

判断蓝牙是否真的活着，看这一行 —— 它只在固件 patchram 成功后出现：

```bash
adb shell 'dmesg | grep "ttyS1.*change"'
# meson_uart c11084c0.serial: ttyS1 ... change 115200 to 2000000
```

或者直接问框架：

```bash
adb shell 'dumpsys bluetooth_manager | grep -E "enabled:|state:|address:"'
```

### 重启后蓝牙地址变了

修 `persist.service.bdroid.bdaddr`：

```bash
adb shell 'setprop persist.service.bdroid.bdaddr aa:bb:cc:dd:ee:00'
```

或者已经写进 `patches/init.amlogic.bluetooth.rc` 的话，刷入即可。

> 重启用 `svc bluetooth disable && svc bluetooth enable`，**不要**用 `setprop ctl.restart vendor.bluetooth-1-0` —— HAL 重启期间框架若正在 enable，容易踩到 `event_finish_startup` 的空 future 崩溃。

---

## 六、系统

### 开机自动进某个 App

禁用它的 BootReceiver：

```bash
adb shell 'pm disable <包名>/<BootReceiver组件名>'
```

找组件名：

```bash
adb shell 'dumpsys package <包名> | grep -A3 BOOT_COMPLETED | grep -oE "<包名>/[A-Za-z0-9_.\$]+"'
```

本项目已对 `com.vesaa.mytv` 做了这件事，恢复：

```bash
adb shell 'pm enable com.vesaa.mytv/.BootReceiver'
```

### 内存不够 / 卡顿

```bash
adb shell 'free -m'
adb shell 'dumpsys meminfo | head -25'
```

本项目实测约 1.5 GB / 1.9 GB 已用。大户是 Google Play 服务（约 130 MB）和 Play Store（约 88 MB）。禁用不用的启动器可以省一些：

```bash
adb shell 'pm disable-user --user 0 com.hisight.mslauncher'
```

### ADB 连接不稳定

```bash
adb kill-server
adb start-server
adb connect 192.168.1.100:5555
```

IP 是 DHCP 分配的可能变化，用 `ping` 先确认。

### 系统时间错误导致 HTTPS / SSL 报错

```bash
adb shell 'date'                    # 对比宿主机时间
adb shell 'date -u @$(date +%s)'    # 用宿主机时间设置
adb shell 'setprop persist.sys.timezone Asia/Shanghai'
adb shell 'settings put global auto_time 1'
adb shell 'settings put global ntp_server ntp.aliyun.com'
```

---

## 七、收集诊断信息

提 issue 时请附上：

```bash
{
  echo "=== build ==="; adb shell 'getprop ro.build.display.id; uname -a'
  echo "=== boot ==="; adb shell 'cat /proc/cmdline'
  echo "=== modules ==="; adb shell 'lsmod'
  echo "=== omx ==="; adb shell 'getprop init.svc.vendor.media.omx'
  echo "=== dmesg ==="; adb shell 'dmesg | tail -200'
  echo "=== media ==="; adb shell 'dumpsys media.metrics | tail -40'
  echo "=== wifi ==="; adb shell 'dumpsys wifi | head -80'
} > diag.txt
```

如果涉及卡死，额外抓线程栈：

```bash
adb shell 'for t in /proc/$(pidof media.codec)/task/*; do
  echo "== $t $(cat $t/comm)"; cat $t/stack; done' > stacks.txt
```

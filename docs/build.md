# 编译指南

从头构建本项目所有 arm64 组件。全部在 Linux x86_64 上交叉编译。

## 0. 工具链

```bash
cd /opt
wget https://toolchains.bootlin.com/downloads/releases/toolchains/aarch64/tarballs/aarch64--glibc--stable-2024.05-1.tar.xz
tar -xf aarch64--glibc--stable-2024.05-1.tar.xz
export CROSS64=/opt/aarch64--glibc--stable-2024.05-1/bin/aarch64-buildroot-linux-gnu-
```

内核构建需要 `bc`。如果系统没有：

```bash
mkdir -p ~/local-bin && printf '#!/usr/bin/env python3\nimport sys\n' > ~/local-bin/bc && chmod +x ~/local-bin/bc
export PATH=~/local-bin:$PATH
```

## 1. arm64 内核（4.9.113）

```bash
git clone -b khadas-vims-pie https://github.com/Amlogic-Lineage/linux-pie
cd linux-pie

mkdir -p ../build-arm64
make O=../build-arm64 ARCH=arm64 CROSS_COMPILE=$CROSS64 meson64_defconfig

# 关键配置（用 scripts/config 或直接编辑 .config）
#   CONFIG_ARCH_MESON        必须关闭（用了 Amlogic 私有驱动，开启会重复符号）
#   CONFIG_COMPAT            y   （支持 32 位用户空间）
#   CONFIG_STMMAC_ETH        y
#   CONFIG_DWMAC_MESON       y
#   CONFIG_REALTEK_PHY       y
#   CONFIG_ANDROID_BINDER_IPC y
#   CONFIG_ASHMEM            y
#   CONFIG_SECURITY_SELINUX  y

make O=../build-arm64 ARCH=arm64 CROSS_COMPILE=$CROSS64 \
     HOSTCFLAGS=-fcommon KCFLAGS=-Wno-error Image dtbs -j$(nproc)
```

产物：`build-arm64/arch/arm64/boot/Image`（约 25 MB）、`build-arm64/arch/arm64/boot/dts/amlogic/*.dtb`。

### 设备树

基于 `gxl_p230_2g.dts`，改成适合 N1 的配置。主要改动在 `docs/` 配套的 dts（分区表不改，见 README 的分区章节）。

```bash
make O=../build-arm64 ARCH=arm64 CROSS_COMPILE=$CROSS64 amlogic/gxl_p230_2g.dtb
```

### 已知源码修复点

编译 Amlogic-Lineage 的 4.9 分支时可能遇到：

| 报错 | 修复 |
|---|---|
| `mesongxl.dtsi: spicc:@c1108d80` 语法错误 | 节点名去掉 `@` 前多余的冒号 |
| `pinctrl-meson8b.c` 找不到 `meson8-gpio.h` | 补 `#include` |
| GobiNet 驱动编译失败 | `# CONFIG_USB_NET_GOBI is not set` |

## 2. Mali GPU 模块（arm64）

```bash
git clone --depth 1 https://github.com/khadas/android_vendor_amlogic_gpu vendor_gpu
cp -a vendor_gpu/utgard/r8p0/. mali-build/
cp -a vendor_gpu/utgard/platform mali-build/

make -C build-arm64 M=$PWD/mali-build ARCH=arm64 CROSS_COMPILE=$CROSS64 \
     CONFIG_MALI400=m CONFIG_MALI450=m KCFLAGS='-Wno-error' \
     EXTRA_CFLAGS="-DCONFIG_MALI400=m -DCONFIG_MALI450=m" modules
```

产物：`mali-build/mali.ko`（约 648 KB）。

> 平台目录会被 `platform/Kbuild.amlogic` 根据 `CONFIG_ARCH_MESON8` 选成 `meson_m450`，S905D(GXL) 走这条。

## 3. WiFi 模块（arm64）

```bash
git clone --depth 1 -b android-tv-deadpool-4.9-android10 \
    https://android.googlesource.com/kernel/amlogic-tv-modules/dhd-driver
cd dhd-driver/bcmdhd.100.10.315.x
sed -i 's/ -Werror/ /' Makefile        # 新版 GCC 会报一堆 warning

make -C ../../build-arm64 M=$PWD ARCH=arm64 CROSS_COMPILE=$CROSS64 \
     KCFLAGS='-Wno-error' CONFIG_BCMDHD_SDIO=y \
     CONFIG_CFG80211=y CONFIG_WIRELESS_EXT=y modules
```

产物：`dhd.ko`（约 2.3 MB）。

**需要打一个补丁**：这个分支的 `dhd_config.c` 引用了内核未导出的 `get_ukdev()`，链接会失败。

```c
/* dhd_config.c 顶部，替换 extern 声明 */
static void *get_ukdev(void) { return (void *)0; }
```

并在 `getUnifyKey()` / `kzalloc2getUnifyKey()` 开头加空指针保护。没有 unifykey 时走默认配置，功能不受影响。

## 4. 媒体解码模块（arm64）—— 本项目工作量最大的部分

```bash
git clone --depth 1 -b android-tv-4.9-pie \
    https://android.googlesource.com/kernel/amlogic-tv-modules/media_modules
cd media_modules
```

### 4.1 去掉不需要的目录

`drivers/Makefile` 删除 `amvdec_ports/`（本项目走传统 amvdec，不用 V4L2 状态接口）。

### 4.2 PTS API 兼容

当前内核的 `pts_lookup*` 比这个媒体分支多一个 `u32 *frame_size` 参数。用 `-include` 注入包装：

```c
/* drivers/include/media_compat.h */
#ifndef _AML_MEDIA_COMPAT_H
#define _AML_MEDIA_COMPAT_H
#include <linux/types.h>
#include <linux/amlogic/media/frame_sync/ptsserv.h>

static inline int aml_pts_lookup_offset_us64_compat(u8 type, u32 offset,
        u32 *val, u32 pts_margin, u64 *uS64)
{
    u32 frame_size = 0;
    return pts_lookup_offset_us64(type, offset, val, &frame_size, pts_margin, uS64);
}
static inline int aml_pts_lookup_offset_compat(u8 type, u32 offset,
        u32 *val, u32 pts_margin)
{
    u32 frame_size = 0;
    return pts_lookup_offset(type, offset, val, &frame_size, pts_margin);
}
static inline int aml_pts_lookup_compat(u8 type, u32 *val, u32 pts_margin)
{
    u32 frame_size = 0;
    return pts_lookup(type, val, &frame_size, pts_margin);
}
#define pts_lookup(...) aml_pts_lookup_compat(__VA_ARGS__)
#define pts_lookup_offset_us64(...) aml_pts_lookup_offset_us64_compat(__VA_ARGS__)
#define pts_lookup_offset(...) aml_pts_lookup_offset_compat(__VA_ARGS__)
#endif
```

仓库已附：`media64/patches/media_compat.h`。

### 4.3 编译

```bash
CFG="CONFIG_AMLOGIC_MEDIA_VDEC_MPEG12=m CONFIG_AMLOGIC_MEDIA_VDEC_MPEG4=m \
CONFIG_AMLOGIC_MEDIA_VDEC_MPEG4_MULTI=m CONFIG_AMLOGIC_MEDIA_VDEC_VC1=m \
CONFIG_AMLOGIC_MEDIA_VDEC_H264=m CONFIG_AMLOGIC_MEDIA_VDEC_H264_MULTI=m \
CONFIG_AMLOGIC_MEDIA_VDEC_H264_MVC=m CONFIG_AMLOGIC_MEDIA_VDEC_H265=m \
CONFIG_AMLOGIC_MEDIA_VDEC_VP9=m CONFIG_AMLOGIC_MEDIA_VDEC_MJPEG=m \
CONFIG_AMLOGIC_MEDIA_VDEC_MJPEG_MULTI=m CONFIG_AMLOGIC_MEDIA_VDEC_REAL=m \
CONFIG_AMLOGIC_MEDIA_VDEC_AVS=m CONFIG_AMLOGIC_MEDIA_VDEC_AVS2=m \
CONFIG_AMLOGIC_MEDIA_VENC_H264=m CONFIG_AMLOGIC_MEDIA_VENC_H265=m \
CONFIG_AMLOGIC_MEDIA_ENHANCEMENT_DOLBYVISION=y CONFIG_AMLOGIC_MEDIA_GE2D=y"

make -C ../build-arm64 M=$PWD/drivers ARCH=arm64 CROSS_COMPILE=$CROSS64 \
     KCFLAGS='-Wno-error' $CFG \
     EXTRA_CFLAGS="-I$PWD/drivers/include -include $PWD/drivers/include/media_compat.h" \
     modules
```

产物：21 个 `.ko`，清单见 `media64/modules-hashes/SHA256SUMS`。

### 4.4 固件配套（**容易踩的坑**）

模块的 `firmware_drv.c` 里 `PACK_VERS "v0.0.1"`，因此**必须搭配 media_modules 仓库自带的 `firmware/video_ucode.bin`**（885,760 字节，pack v0.0.0）。

原厂 slimBOXtv 的 `video_ucode.bin` 是 1,706,240 字节 / pack v0.0.2，加载时报：

```text
the pack ver v0.0.2 too higher to unsupport.
get firmware fail.
ammvdec_h264 init failed.
```

两个固件不能混用。

## 5. 打包进 vendor

```bash
# 挂载或解包 vendor.img
cp *.ko                          /path/to/vendor/lib/modules/
cp firmware/video_ucode.bin      /path/to/vendor/lib/firmware/video/video_ucode.bin
```

再应用 `patches/` 下的四个文件：

| 文件 | 改动 |
|---|---|
| `init.amlogic.media.rc` | 删掉不存在的 `amvdec_mmpeg12.ko` |
| `media_codecs_ext.xml` | 新增 `OMX.amlogic.avs2.decoder.awesome`（多 `<Type>` 写法） |
| `audio_policy_configuration.xml` | `attachedDevices` 加 `HDMI Out`，`defaultOutputDevice` 改 `HDMI Out` |
| `init.amlogic.bluetooth.rc` | 固定 `persist.service.bdroid.bdaddr` |

重新打包成 ext4 镜像后，用 `update partition dev0 cache vendor.img normal` 刷入。

## 6. 内核与 DTB 放进 misc

```bash
# misc = 32 MB
#   +1 MB   arm64 Image（25,143,304 字节）
#   +25 MB  DTB（47,238 字节）

dd if=Image of=misc.img bs=1048576 seek=1 conv=notrunc
dd if=gxl_p230_2g.dtb of=misc.img bs=1048576 seek=25 conv=notrunc
```

对应 U-Boot 的块号：

```text
内核：0x18e800，块数 0xbfd5   (25,143,304 / 512)
DTB ：0x19a800，块数 0x5d     (47,238 / 512，向上取整)
```

## 7. 校验

```bash
cd media64/modules-hashes
sha256sum -c SHA256SUMS        # 需要把二进制放在同目录
```

参考值：

```text
Image        05c0836a60e0e70eba4d1ffa1fca170712b62055c6fbd8b87bea57d943c0c1b6
gxl_p230_2g.dtb  fa64ea08c8e5bf1f28014e9b40677b46435a9cbb005126b7e8bd7bce1fe93419
video_ucode  2c3da3e616803eb05a93a9a7a9278885189a1d4786fd7e1a2d141bf5e2ee4f2e
dhd.ko       cc0b1811af86280544b33b0aa96727077fb95f212281e8b48ef1f32acefaed7c
mali.ko      d460fdd8a356216e636307d52063d9d2f75415835583f7e9913b50e591f6a793
```

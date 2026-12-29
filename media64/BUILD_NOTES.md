# arm64 媒体解码模块构建记录

## 来源

- 仓库：`https://android.googlesource.com/kernel/amlogic-tv-modules/media_modules`
- 分支：`android-tv-4.9-pie`（tag `android-tv-9.0.0_r0.1` 同源）
- 目标内核：本包 `images/atv_kernel_Image`，`Linux 4.9.113`，`ARCH=arm64`
- 工具链：`aarch64--glibc--stable-2024.05-1/bin/aarch64-buildroot-linux-gnu-`

## 与上游源码的差异

1. 构建目录 `drivers/Makefile` 去掉了 `amvdec_ports/`（本项目通过 Amlogic OMX 使用传统 amvdec 路径，不需要 V4L2 状态接口）。
2. `drivers/frame_provider/decoder/Makefile` 编译 utils 及全部解码器：mpeg12、mpeg4、vc1、h264、h264_multi、h265、vp9、mjpeg、real、avs、avs2。
3. 当前内核的 PTS API 比该媒体源码分支多一个 `u32 *frame_size` 参数。通过 `-include` 强制包含 `patches/media_compat.h`，为以下函数提供 5/4 参数兼容包装：
   - `pts_lookup`
   - `pts_lookup_offset`
   - `pts_lookup_offset_us64`
4. 固件使用 media_modules 仓库自带的 `firmware/video_ucode.bin`（885,760 字节，pack v0.0.0）。
   原厂 slimBOXtv vendor 的 `video_ucode.bin` 为 1,706,240 字节、pack v0.0.2，与这批模块的 `PACK_VERS "v0.0.1"` 不兼容，不能混用。

## 构建命令

```bash
cd media_modules
CFG="CONFIG_AMLOGIC_MEDIA_VDEC_MPEG12=m \
CONFIG_AMLOGIC_MEDIA_VDEC_MPEG4=m \
CONFIG_AMLOGIC_MEDIA_VDEC_MPEG4_MULTI=m \
CONFIG_AMLOGIC_MEDIA_VDEC_VC1=m \
CONFIG_AMLOGIC_MEDIA_VDEC_H264=m \
CONFIG_AMLOGIC_MEDIA_VDEC_H264_MULTI=m \
CONFIG_AMLOGIC_MEDIA_VDEC_H264_MVC=m \
CONFIG_AMLOGIC_MEDIA_VDEC_H265=m \
CONFIG_AMLOGIC_MEDIA_VDEC_VP9=m \
CONFIG_AMLOGIC_MEDIA_VDEC_MJPEG=m \
CONFIG_AMLOGIC_MEDIA_VDEC_MJPEG_MULTI=m \
CONFIG_AMLOGIC_MEDIA_VDEC_REAL=m \
CONFIG_AMLOGIC_MEDIA_VDEC_AVS=m \
CONFIG_AMLOGIC_MEDIA_VDEC_AVS2=m \
CONFIG_AMLOGIC_MEDIA_VENC_H264=m \
CONFIG_AMLOGIC_MEDIA_VENC_H265=m \
CONFIG_AMLOGIC_MEDIA_ENHANCEMENT_DOLBYVISION=y \
CONFIG_AMLOGIC_MEDIA_GE2D=y"

make -C <kernel-build-dir> M=$PWD/drivers ARCH=arm64 \
  CROSS_COMPILE=<aarch64-toolchain>- \
  KCFLAGS='-Wno-error' $CFG \
  EXTRA_CFLAGS="-I$PWD/drivers/include -include $PWD/drivers/include/media_compat.h" \
  modules
```

## 安装

- 把本目录 `modules/*.ko` 覆盖到 `/vendor/lib/modules/`
- 把 `../images/video_ucode.bin` 放到 `/vendor/lib/firmware/video/video_ucode.bin`
- vendor 的 `init.amlogic.media.rc` 保持原厂加载顺序即可；本包 `images/vendor.img` 已包含这些变更

## 说明

- `vpu.ko` 是 H.265 编码辅助模块，S905D 不支持 HEVC 编码，加载会报 `The chip is not support hevc encoder`；不影响解码。
- `encoder.ko` 会加载；解码验证不依赖它。
- 上游 `android-tv-4.9-pie` 分支的 `mpeg12/` 没有 `vmpeg12_multi.c`（`amvdec_mmpeg12.ko` 只存在于 `android-tv-deadpool-4.9-android10` 分支），所以本包 **不提供 `amvdec_mmpeg12.ko`**，并已从 `init.amlogic.media.rc` 删除该行。MPEG-1/2 单实例解码由 `amvdec_mpeg12.ko` 提供，功能不受影响。

## 产物清单（21 个 arm64 模块）

```
aml_hardware_dmx.ko  amvdec_avs.ko     amvdec_avs2.ko   amvdec_h264.ko
amvdec_h264mvc.ko    amvdec_h265.ko    amvdec_mh264.ko  amvdec_mjpeg.ko
amvdec_mmjpeg.ko     amvdec_mmpeg4.ko  amvdec_mpeg12.ko amvdec_mpeg4.ko
amvdec_real.ko       amvdec_vc1.ko     amvdec_vp9.ko    decoder_common.ko
encoder.ko           firmware.ko       media_clock.ko   stream_input.ko
vpu.ko
```

开机由 `init.amlogic.media.rc` 自动加载 19 个；`vpu.ko` 在 S905D 上因不支持 HEVC 编码而失败，属预期行为。

## vendor 侧配套修改

| 文件 | 修改 |
|---|---|
| `/vendor/lib/modules/*.ko` | 用本目录 arm64 模块覆盖原厂 32 位模块 |
| `/vendor/lib/firmware/video/video_ucode.bin` | 换成 media_modules 配套的 pack v0.0.0（885,760 字节） |
| `/vendor/etc/init/hw/init.amlogic.media.rc` | 删除 `insmod /vendor/lib/modules/amvdec_mmpeg12.ko` |
| `/vendor/etc/media_codecs_ext.xml` | 新增 `OMX.amlogic.avs2.decoder.awesome`（`video/avs2` + `video/x-avs2`） |

### media_codecs XML 陷阱（重要）

同一个 OMX 组件名**不能**用两条独立的 `<MediaCodec name="...">` 重复声明，否则 `MediaCodecsXmlParser` 解析异常，`vendor.media.omx` 会卡在 `stopping`、进程变僵尸，全部硬解失效。正确写法是单条声明加多个 `<Type>`：

```xml
<MediaCodec name="OMX.amlogic.avs2.decoder.awesome">
    <Type name="video/avs2" />
    <Type name="video/x-avs2" />
    ...
</MediaCodec>
```
- 自带的旧 `esplayer` 测试工具在直接播放 H.264 裸流时曾触发 `amvdec_mh264` 的 `vh264_vf_put` Oops / hard lockup；验证硬件解码请使用 Gallery、IPTV 或 OMX 路径。Gallery 的 H.264 30 秒测试和 HEVC/IPTV 测试未见该问题。

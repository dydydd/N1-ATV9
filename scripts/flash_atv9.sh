#!/bin/bash
# N1 Android TV 9 安装脚本
# 运行环境: Linux PC，已连接 N1 的 USB 双公头线。
# 进入方式: 断电 -> 短接主板背面两个触点 -> 上电 -> 电脑识别到 2-4-0-0 -> 松开短接。
# 本脚本只写 system / cache(vendor) / misc / env，不触碰 bootloader 与 reserved(MPT)。
set -u

SELF_DIR="$(cd "$(dirname "$0")" && pwd)"
PKG="$(cd "$SELF_DIR/.." && pwd)"
TOOLS="$PKG/tools"
IMAGES="$PKG/images"

cd "$TOOLS" || { echo "找不到 tools 目录: $TOOLS"; exit 1; }
for f in "$IMAGES/system.img" "$IMAGES/vendor.img" "$IMAGES/misc.img" "$IMAGES/env.bin"; do
  [ -f "$f" ] || { echo "缺少镜像: $f"; exit 1; }
done

ident() {
  timeout 2 ./update identify 2>&1 | tail -1
}

echo "== 等待设备进入 Mask ROM 或 U-Boot USB =="
echo "若一直找不到设备: 拔掉电源，双公头线保持连接；短接主板背面两个触点后插电，"
echo "电脑识别后松开短接，再重新运行本脚本。"
mode=""
for i in $(seq 1 600); do
  out="$(ident)"
  case "$out" in
    *0-7-0-16*) mode=uboot; echo "发现 U-Boot USB"; break ;;
    *2-4-0-0*) mode=maskrom; echo "发现 Mask ROM"; break ;;
  esac
  sleep 0.1
done
if [ -z "$mode" ]; then echo "超时: 没有检测到 Amlogic USB 设备"; exit 2; fi

if [ "$mode" = "maskrom" ]; then
  booted=0
  for n in 1 2 3 4 5; do
    echo "== 加载 USB U-Boot，尝试 $n/5 =="
    timeout 50 bash run-uboot.sh
    sleep 2
    out="$(ident)"
    echo "identify: $out"
    case "$out" in
      *0-7-0-16*) booted=1; break ;;
    esac
    sleep 2
  done
  if [ "$booted" != "1" ]; then
    echo "U-Boot 加载失败。请确认已松开短接，保持供电，然后重试。"
    exit 3
  fi
fi

echo "== 写入 vendor 到旧 cache 分区 (p3) =="
timeout 600 ./update partition dev0 cache "$IMAGES/vendor.img" normal || { echo "vendor 写入失败"; exit 4; }
echo "== 写入 system 到 p12 =="
timeout 900 ./update partition dev0 system "$IMAGES/system.img" normal || { echo "system 写入失败"; exit 5; }

echo "== 写入 misc (内核 + DTB + BCB) =="
timeout 180 ./update write "$IMAGES/misc.img" 0x1000000 || { echo "misc 上传 RAM 失败"; exit 6; }
timeout 10 ./update bulkcmd "mmc dev 1" || { echo "mmc dev 1 失败"; exit 6; }
timeout 20 ./update bulkcmd "mmc write 0x1000000 0x18e000 0x10000" || { echo "misc 写入 eMMC 失败"; exit 6; }

echo "== 写入 U-Boot env (bootcmd = mmc read + booti) =="
timeout 10 ./update write "$IMAGES/env.bin" 0x1000000 || { echo "env 上传 RAM 失败"; exit 7; }
timeout 10 ./update bulkcmd "mmc dev 1" || { echo "mmc dev 1 失败"; exit 7; }
timeout 10 ./update bulkcmd "mmc write 0x1000000 0x13A000 0x80" || { echo "env 写入 eMMC 失败"; exit 7; }

echo "== 回读校验 env =="
timeout 10 ./update bulkcmd "mmc read 0x2000000 0x13A000 0x80" || { echo "env 回读失败"; exit 8; }
rm -f /tmp/n1_atv9_env_verify.bin
timeout 20 ./update mread dev0 mem 0x2000000 normal 0x10000 /tmp/n1_atv9_env_verify.bin || true
if [ -f /tmp/n1_atv9_env_verify.bin ]; then
  if cmp -s /tmp/n1_atv9_env_verify.bin "$IMAGES/env.bin"; then
    echo "env 校验 OK"
  else
    echo "警告: env 回读内容与本包不一致，但写入命令均成功"
  fi
fi

echo
echo "================ 写入完成 ================"
echo "现在必须做一次冷启动：拔掉 N1 电源，等 3 秒，再插回电源。"
echo "冷启动后约 30-60 秒进入 Android TV 9。"
echo "USB ADB: adb devices -l"
echo "网络 ADB: adb connect 192.168.1.100:5555"
echo "若首次启动画面异常，请用原厂 recovery 清除 data 后重试。"
echo "本脚本没有修改 bootloader 或 reserved 分区。"

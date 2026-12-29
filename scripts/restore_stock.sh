#!/bin/bash
# 从原始备份恢复斐讯 N1 原厂系统。
# 默认备份目录: /home/li/n1-backup
# 可通过环境变量覆盖: N1_BACKUP=/path/to/backup ./restore_stock.sh
set -u

SELF_DIR="$(cd "$(dirname "$0")" && pwd)"
PKG="$(cd "$SELF_DIR/.." && pwd)"
TOOLS="$PKG/tools"
BACKUP="${N1_BACKUP:-/home/li/n1-backup}"

cd "$TOOLS" || { echo "找不到 tools 目录: $TOOLS"; exit 1; }

for f in boot.img recovery.img cache.img system.img misc.img rsv.img crypt.img env.img; do
  [ -f "$BACKUP/$f" ] || { echo "缺少原厂备份: $BACKUP/$f"; exit 1; }
done

ident() { timeout 2 ./update identify 2>&1 | tail -1; }

echo "== 从原厂备份恢复 =="
echo "备份目录: $BACKUP"
echo "恢复内容包括: boot, recovery, cache, system, misc, rsv, crypt, env"
echo "不会写入 bootloader / reserved，也不会动 data。"
echo "恢复后建议进入原厂 recovery 执行清除 data/factory reset。"
echo
read -r -p "确认继续? 输入 YES: " ans
[ "$ans" = "YES" ] || { echo "已取消"; exit 0; }

echo "== 等待 Mask ROM 或 U-Boot USB =="
echo "若找不到设备: 断电、短接主板背面两个触点、上电，识别后松开短接。"
mode=""
for i in $(seq 1 600); do
  out="$(ident)"
  case "$out" in
    *0-7-0-16*) mode=uboot; break ;;
    *2-4-0-0*) mode=maskrom; break ;;
  esac
  sleep 0.1
done
if [ -z "$mode" ]; then echo "超时: 没有检测到设备"; exit 2; fi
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
  [ "$booted" = "1" ] || { echo "U-Boot 加载失败"; exit 3; }
fi

write_part() {
  local part="$1" file="$2" tmo="$3"
  echo "== 恢复 $part =="
  timeout "$tmo" ./update partition dev0 "$part" "$file" normal || { echo "$part 写入失败"; exit 4; }
}
write_part boot "$BACKUP/boot.img" 120
write_part recovery "$BACKUP/recovery.img" 120
write_part cache "$BACKUP/cache.img" 300
write_part system "$BACKUP/system.img" 900
write_part misc "$BACKUP/misc.img" 180
write_part rsv "$BACKUP/rsv.img" 60
write_part crypt "$BACKUP/crypt.img" 180

echo "== 恢复 U-Boot env (8MB) =="
timeout 60 ./update write "$BACKUP/env.img" 0x1000000 || { echo "env 上传失败"; exit 5; }
timeout 10 ./update bulkcmd "mmc dev 1" || { echo "mmc dev 1 失败"; exit 5; }
timeout 20 ./update bulkcmd "mmc write 0x1000000 0x13A000 0x4000" || { echo "env 写入失败"; exit 5; }

echo
echo "================ 恢复完成 ================"
echo "现在请拔掉 N1 电源，等 3 秒再插回，进行冷启动。"
echo "原厂系统首次启动可能较慢，建议用 recovery 清除 data 后使用。"
echo "bootloader 与 reserved(MPT) 没有被本脚本修改。"

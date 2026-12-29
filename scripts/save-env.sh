#!/bin/bash
# 刷机前备份 N1 的 U-Boot 环境（MAC / 序列号就存在这里）
# 用途：任何刷机（含 N1-ATV9-v1.1.0.img）都会覆盖 env 分区，
#       先用本脚本存一份，刷完可用 scripts/set-env.py --push 写回。
set -eu

OUT="${1:-n1-env-backup-$(date +%Y%m%d-%H%M%S)}"
SERIAL_PORT="${ADB_SERIAL:-}"

adb_do() {
  if [ -n "$SERIAL_PORT" ]; then adb -s "$SERIAL_PORT" "$@"; else adb "$@"; fi
}

echo "== 检查 adb =="
adb_do get-state >/dev/null 2>&1 || {
  echo "adb 没连上设备。先在盒子上开 adb（原厂 7.1.2：设置里连点版本号 → 打开 adb）" >&2
  exit 1
}

mkdir -p "$OUT"

echo "== 备份 env 分区（64 KiB）=="
adb_do shell 'dd if=/dev/block/env bs=65536 count=1 2>/dev/null' > "$OUT/env.bin"
ls -l "$OUT/env.bin"
python3 - "$OUT/env.bin" <<'PY'
import sys, zlib, struct
d = open(sys.argv[1], 'rb').read()[:0x10000]
if len(d) < 0x10000:
    raise SystemExit('env 读取不完整（%d 字节）' % len(d))
crc = struct.unpack_from('<I', d, 0)[0]
ok = (zlib.crc32(d[4:], 0) & 0xFFFFFFFF) == crc
env = {}
for item in d[4:].split(b'\0'):
    if not item:
        break
    if b'=' in item:
        k, _, v = item.partition(b'=')
        env[k.decode('latin1')] = v.decode('latin1')
print('CRC %s (%08x)' % ('OK' if ok else 'BAD', crc))
for k in ('serial', 'usid', 'mac', 'ethaddr', 'mac_wifi'):
    print('  %-9s = %s' % (k, env.get(k, '<缺失>')))
PY

echo "== 备份分区布局与关键属性 =="
adb_do shell 'cat /proc/partitions' > "$OUT/partitions.txt" 2>/dev/null || true
adb_do shell 'getprop' > "$OUT/getprop.txt" 2>/dev/null || true

echo
echo "已保存到 $OUT/"
echo "刷完本固件后写回你的 MAC / 序列号："
echo "  python3 scripts/set-env.py --in images/env.bin \\"
echo "      --mac <有线MAC> --wifi <无线MAC> --serial <序列号> --push"

#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""N1 U-Boot 环境个性化工具。

发布镜像（N1-ATV9-v1.1.0.img / images/env.bin）里的 MAC 与序列号是占位值，
避免所有刷了同一固件的盒子拿到同一个 MAC。刷完之后可以按本脚本把你自己设备的
MAC / 序列号写回 U-Boot 环境（N1 的 MAC 与序列号就存在 env 分区里，不在 eFuse）。

环境格式：eMMC env 分区开头 64 KiB，前 4 字节是小端 CRC32，后面 0xFFFC 字节是
`key=value\0` 串，CRC 用 zlib.crc32 计算（初值 0）。

用法
----
1) 刷机【之前】先备份你自己的 env（没备份就翻机身贴纸上的 MAC）：

     adb shell 'dd if=/dev/block/env bs=65536 count=1 2>/dev/null' > my-env.bin
     ./set-env.py --in my-env.bin --print

2) 生成一份“带你的 MAC、但 bootcmd 指向 Android TV 9”的 env：

     ./set-env.py --in images/env.bin \
         --mac FC:7C:02:88:36:D7 --wifi FC:7C:02:88:36:D6 \
         --serial SN1234567890123 --out env-mine.bin

3) 写入设备（设备已刷好本固件、adb 有 root）：

     ./set-env.py --in images/env.bin --mac ... --wifi ... --serial ... --push

参数
----
  --in FILE       底板 env（发布包里的 images/env.bin，或你自己的备份）
  --mac MAC       有线 MAC，写入 mac= 与 ethaddr=
  --wifi MAC      无线 MAC，写入 mac_wifi=
  --serial S      序列号，写入 serial= 与 usid=
  --bootcmd CMD   覆盖 bootcmd（默认保持底板里的 ATV9 启动命令）
  --display WxH   设置固定输出分辨率（例如 1920x1080），会关闭 is.bestmode 自动协商
  --print         只打印当前 env 内容
  --out FILE      输出文件
  --push          生成后通过 adb 写回 /dev/block/env（需要 root adbd）
  --serial-port P adb 目标，默认 "-d"（USB 设备）
"""

import argparse
import os
import re
import struct
import subprocess
import sys
import tempfile
import zlib

ENV_BYTES = 0x10000        # 64 KiB
CRC_BYTES = 0x0FFFC        # body 长度
MAC_RE = re.compile(r'^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$')

ATV9_BOOTCMD = (
    'mmc dev 1; '
    'mmc read 0x1080000 0x18e800 0xbfd5; '
    'mmc read 0x1000000 0x19a800 0x5d; '
    'booti 0x1080000 - 0x1000000; '
    'run recovery_from_flash'
)


def load_env(path):
    data = open(path, 'rb').read()
    if len(data) < ENV_BYTES:
        raise SystemExit('%s 不足 %d 字节（实际 %d）' % (path, ENV_BYTES, len(data)))
    data = data[:ENV_BYTES]
    crc_stored = struct.unpack_from('<I', data, 0)[0]
    body = data[4:]
    crc_calc = zlib.crc32(body, 0) & 0xFFFFFFFF
    env = {}
    order = []
    for item in body.split(b'\0'):
        if not item:
            break
        if b'=' in item:
            k, _, v = item.partition(b'=')
            k = k.decode('latin1')
            env[k] = v.decode('latin1')
            order.append(k)
    return env, order, crc_stored, crc_calc


def dump_env(env, order, path):
    parts = []
    seen = set()
    for k in order + [k for k in env if k not in order]:
        if k in seen or k not in env:
            continue
        seen.add(k)
        parts.append((k + '=' + env[k]).encode('latin1') + b'\0')
    body = b''.join(parts) + b'\0'
    if len(body) > CRC_BYTES:
        raise SystemExit('env 内容过长（%d > %d）' % (len(body), CRC_BYTES))
    body = body.ljust(CRC_BYTES, b'\0')
    crc = zlib.crc32(body, 0) & 0xFFFFFFFF
    blob = struct.pack('<I', crc) + body
    assert len(blob) == ENV_BYTES
    assert zlib.crc32(blob[4:], 0) & 0xFFFFFFFF == crc
    with open(path, 'wb') as f:
        f.write(blob)
    return crc


def adb(serial_port, *args, **kw):
    cmd = ['adb']
    if serial_port and serial_port != '-d':
        cmd += ['-s', serial_port]
    elif serial_port == '-d':
        cmd += ['-d']
    cmd += list(args)
    return subprocess.run(cmd, check=kw.pop('check', True),
                          stdout=kw.pop('stdout', subprocess.PIPE),
                          stderr=kw.pop('stderr', subprocess.PIPE), **kw)


def push_env(blob_path, serial_port):
    print('== 检查 adb 连接 ==')
    r = adb(serial_port, 'shell', 'id', check=False)
    out = (r.stdout or b'').decode('utf-8', 'replace')
    if 'uid=0' not in out:
        raise SystemExit('设备没有 root adb（%s）。先在设备上开 adb root，或用 USB 线连接后重试。'
                         % out.strip())
    remote = '/data/local/tmp/env_%.bin'
    print('== 推送 %s ==' % blob_path)
    adb(serial_port, 'push', blob_path, remote)
    print('== 写入 /dev/block/env ==')
    cmd = ('dd if=%s of=/dev/block/env bs=65536 count=1 && sync && '
           'dd if=/dev/block/env bs=65536 count=1 2>/dev/null | md5sum' % remote)
    r = adb(serial_port, 'shell', cmd)
    print((r.stdout or b'').decode('utf-8', 'replace').strip())
    adb(serial_port, 'shell', 'rm -f %s' % remote, check=False)
    print('== 完成：下次冷启动（拔电再插）后生效 ==')


def main():
    ap = argparse.ArgumentParser(add_help=True, description='N1 U-Boot env 个性化')
    ap.add_argument('--in', dest='inp', required=True, help='底板 env 文件')
    ap.add_argument('--mac', help='有线 MAC，如 FC:7C:02:88:36:D7')
    ap.add_argument('--wifi', help='无线 MAC，如 FC:7C:02:88:36:D6')
    ap.add_argument('--serial', help='序列号')
    ap.add_argument('--bootcmd', help='覆盖 bootcmd')
    ap.add_argument('--display', help='固定分辨率，如 1920x1080')
    ap.add_argument('--print', dest='do_print', action='store_true', help='只打印 env')
    ap.add_argument('--out', help='输出文件')
    ap.add_argument('--push', action='store_true', help='写回设备 /dev/block/env')
    ap.add_argument('--serial-port', default='-d', help='adb 目标，默认 -d(USB)')
    args = ap.parse_args()

    env, order, crc_stored, crc_calc = load_env(args.inp)
    print('env 变量数 = %d，CRC 存储=%08x 计算=%08x %s'
          % (len(env), crc_stored, crc_calc,
             'OK' if crc_stored == crc_calc else '（CRC 不匹配，仍可重新封装）'))

    if args.do_print:
        for k in order:
            if k in ('bootcmd', 'initargs', 'bootargs', 'preboot', 'storeargs',
                     'mac', 'ethaddr', 'mac_wifi', 'serial', 'usid',
                     'is.bestmode', 'display_width', 'display_height',
                     'EnableSelinux', 'aml_dt', 'reboot_mode'):
                print('  %-16s = %s' % (k, env[k]))
        if not (args.mac or args.wifi or args.serial or args.bootcmd or args.display or args.push):
            return

    changed = []
    if args.mac:
        if not MAC_RE.match(args.mac):
            raise SystemExit('MAC 格式不对: %s' % args.mac)
        env['mac'] = args.mac.upper()
        env['ethaddr'] = args.mac.lower()
        changed += ['mac', 'ethaddr']
    if args.wifi:
        if not MAC_RE.match(args.wifi):
            raise SystemExit('MAC 格式不对: %s' % args.wifi)
        env['mac_wifi'] = args.wifi.lower()
        changed += ['mac_wifi']
    if args.serial:
        env['serial'] = args.serial
        env['usid'] = args.serial
        changed += ['serial', 'usid']
    if args.bootcmd:
        env['bootcmd'] = args.bootcmd
        changed += ['bootcmd']
    if args.display:
        m = re.match(r'^(\d+)[xX](\d+)$', args.display)
        if not m:
            raise SystemExit('--display 需要 宽x高，如 1920x1080')
        w, h, mode = int(m.group(1)), int(m.group(2)), ''
        for cand in ('1080p60hz', '2160p60hz', '720p60hz', '576cvbs'):
            cw, ch = {'1080p60hz': (1920, 1080), '2160p60hz': (3840, 2160),
                      '720p60hz': (1280, 720), '576cvbs': (720, 576)}[cand]
            if (w, h) == (cw, ch):
                mode = cand
                break
        if not mode:
            raise SystemExit('只支持 1280x720 / 1920x1080 / 3840x2160 / 720x576')
        env['is.bestmode'] = 'false'
        env['outputmode'] = mode
        env['hdmimode'] = mode
        env['display_width'] = str(w)
        env['display_height'] = str(h)
        changed += ['is.bestmode', 'outputmode', 'hdmimode', 'display_width', 'display_height']

    if changed:
        print('已修改: %s' % ', '.join(changed))

    out = args.out
    if not out:
        fd, out = tempfile.mkstemp(prefix='env-', suffix='.bin')
        os.close(fd)
    crc = dump_env(env, order, out)
    print('已写出 %s（%d 字节，CRC=%08x）' % (out, os.path.getsize(out), crc))

    if args.push:
        push_env(out, args.serial_port)
        if not args.out:
            os.unlink(out)


if __name__ == '__main__':
    main()

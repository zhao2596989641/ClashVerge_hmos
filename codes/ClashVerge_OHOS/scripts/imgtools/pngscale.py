#!/usr/bin/env python3
"""纯 zlib 的 RGBA PNG 缩放工具（本机没有 PIL）。

用法：
  python3 pngscale.py in.png out.png 0.90        # 内容按 90% 缩放，画布尺寸不变
  python3 pngscale.py in.png out.png 0.90 --tight # 缩放后按内容重新裁剪到画布中心

为什么按「内容」而不是按「画布」缩：托盘图标由系统按固定盒子渲染，
改画布尺寸往往无效；把图形缩小、四周留白，屏幕上的可见尺寸才会真的变小。
"""
import struct, sys, zlib


def read_png(path):
    data = open(path, 'rb').read()
    assert data[:8] == b'\x89PNG\r\n\x1a\n', 'not png'
    pos = 8
    idat = b''
    w = h = bd = ct = 0
    while pos < len(data):
        ln = struct.unpack('>I', data[pos:pos + 4])[0]
        typ = data[pos + 4:pos + 8]
        body = data[pos + 8:pos + 8 + ln]
        if typ == b'IHDR':
            w, h, bd, ct, _cm, _fm, il = struct.unpack('>IIBBBBB', body)
            assert bd == 8 and ct in (2, 6) and il == 0, f'unsupported: bd={bd} ct={ct} il={il}'
        elif typ == b'IDAT':
            idat += body
        elif typ == b'IEND':
            break
        pos += 12 + ln
    raw = zlib.decompress(idat)
    ch = 4 if ct == 6 else 3
    stride = w * ch
    out = bytearray(w * h * 4)
    prev = bytearray(stride)
    p = 0
    for y in range(h):
        f = raw[p]; p += 1
        line = bytearray(raw[p:p + stride]); p += stride
        if f == 1:
            for i in range(ch, stride):
                line[i] = (line[i] + line[i - ch]) & 0xFF
        elif f == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 0xFF
        elif f == 3:
            for i in range(stride):
                a = line[i - ch] if i >= ch else 0
                line[i] = (line[i] + ((a + prev[i]) >> 1)) & 0xFF
        elif f == 4:
            for i in range(stride):
                a = line[i - ch] if i >= ch else 0
                b = prev[i]
                c = prev[i - ch] if i >= ch else 0
                pa, pb, pc = abs(b - c), abs(a - c), abs(a + b - 2 * c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[i] = (line[i] + pr) & 0xFF
        elif f != 0:
            raise ValueError(f'bad filter {f}')
        prev = line
        for x in range(w):
            s = x * ch
            d = (y * w + x) * 4
            out[d] = line[s]
            out[d + 1] = line[s + 1]
            out[d + 2] = line[s + 2]
            out[d + 3] = line[s + 3] if ch == 4 else 255
    return w, h, out


def write_png(path, w, h, rgba):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw += rgba[y * w * 4:(y + 1) * w * 4]
    comp = zlib.compress(bytes(raw), 9)

    def chunk(typ, body):
        return struct.pack('>I', len(body)) + typ + body + struct.pack('>I', zlib.crc32(typ + body) & 0xFFFFFFFF)

    out = b'\x89PNG\r\n\x1a\n'
    out += chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0))
    out += chunk(b'IDAT', comp)
    out += chunk(b'IEND', b'')
    open(path, 'wb').write(out)


def bbox(w, h, px):
    x0, y0, x1, y1 = w, h, -1, -1
    for y in range(h):
        for x in range(w):
            if px[(y * w + x) * 4 + 3] > 8:
                if x < x0: x0 = x
                if y < y0: y0 = y
                if x > x1: x1 = x
                if y > y1: y1 = y
    if x1 < 0:
        return (0, 0, w - 1, h - 1)
    return (x0, y0, x1, y1)


def sample(w, h, px, fx, fy):
    """双线性采样，越界取透明。"""
    if fx < 0 or fy < 0 or fx > w - 1 or fy > h - 1:
        return (0, 0, 0, 0)
    x0, y0 = int(fx), int(fy)
    x1, y1 = min(x0 + 1, w - 1), min(y0 + 1, h - 1)
    dx, dy = fx - x0, fy - y0
    out = []
    for c in range(4):
        v = (px[(y0 * w + x0) * 4 + c] * (1 - dx) * (1 - dy) +
             px[(y0 * w + x1) * 4 + c] * dx * (1 - dy) +
             px[(y1 * w + x0) * 4 + c] * (1 - dx) * dy +
             px[(y1 * w + x1) * 4 + c] * dx * dy)
        out.append(int(round(v)))
    return tuple(out)


def main():
    src, dst, factor = sys.argv[1], sys.argv[2], float(sys.argv[3])
    w, h, px = read_png(src)
    x0, y0, x1, y1 = bbox(w, h, px)
    print(f'{src}: {w}x{h}, content bbox=({x0},{y0})-({x1},{y1}) = {x1-x0+1}x{y1-y0+1}')
    # 内容中心 → 画布中心，按 factor 缩放
    cx, cy = (x0 + x1) / 2.0, (y0 + y1) / 2.0
    ccx, ccy = (w - 1) / 2.0, (h - 1) / 2.0
    out = bytearray(w * h * 4)
    for y in range(h):
        for x in range(w):
            # 画布坐标 → 源图坐标：先相对画布中心缩放，再映射回内容中心
            sx = cx + (x - ccx) / factor + (ccx - cx)
            sy = cy + (y - ccy) / factor + (ccy - cy)
            r, g, b, a = sample(w, h, px, sx, sy)
            d = (y * w + x) * 4
            out[d] = r
            out[d + 1] = g
            out[d + 2] = b
            out[d + 3] = a
    write_png(dst, w, h, out)
    nx0, ny0, nx1, ny1 = bbox(w, h, out)
    print(f'{dst}: content bbox=({nx0},{ny0})-({nx1},{ny1}) = {nx1-nx0+1}x{ny1-ny0+1}')


main()

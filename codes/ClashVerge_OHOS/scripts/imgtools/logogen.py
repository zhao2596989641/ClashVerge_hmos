#!/usr/bin/env python3
"""从彩色圆角图标里抠出白色猫头，生成纯色（单色）透明 logo。

用法：python3 logogen.py in.png out.png "#317AF7" 0.86
"""
import struct, sys, zlib


def read_png(path):
    data = open(path, 'rb').read()
    pos = 8; idat = b''; w = h = ct = 0
    while pos < len(data):
        ln = struct.unpack('>I', data[pos:pos+4])[0]
        typ = data[pos+4:pos+8]; body = data[pos+8:pos+8+ln]
        if typ == b'IHDR':
            w, h, bd, ct, _, _, il = struct.unpack('>IIBBBBB', body)
        elif typ == b'IDAT':
            idat += body
        elif typ == b'IEND':
            break
        pos += 12 + ln
    raw = zlib.decompress(idat)
    ch = 4 if ct == 6 else 3
    stride = w * ch
    out = bytearray(w * h * 4)
    prev = bytearray(stride); p = 0
    for y in range(h):
        f = raw[p]; p += 1
        line = bytearray(raw[p:p+stride]); p += stride
        if f == 1:
            for i in range(ch, stride): line[i] = (line[i] + line[i-ch]) & 255
        elif f == 2:
            for i in range(stride): line[i] = (line[i] + prev[i]) & 255
        elif f == 3:
            for i in range(stride):
                a = line[i-ch] if i >= ch else 0
                line[i] = (line[i] + ((a + prev[i]) >> 1)) & 255
        elif f == 4:
            for i in range(stride):
                a = line[i-ch] if i >= ch else 0; b = prev[i]; c = prev[i-ch] if i >= ch else 0
                pa, pb, pc = abs(b-c), abs(a-c), abs(a+b-2*c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[i] = (line[i] + pr) & 255
        prev = line
        for x in range(w):
            s = x * ch; d = (y*w + x) * 4
            out[d] = line[s]; out[d+1] = line[s+1]; out[d+2] = line[s+2]
            out[d+3] = line[s+3] if ch == 4 else 255
    return w, h, out


def write_png(path, w, h, rgba):
    raw = bytearray()
    for y in range(h):
        raw.append(0); raw += rgba[y*w*4:(y+1)*w*4]
    comp = zlib.compress(bytes(raw), 9)
    def chunk(t, b):
        return struct.pack('>I', len(b)) + t + b + struct.pack('>I', zlib.crc32(t+b) & 0xFFFFFFFF)
    open(path, 'wb').write(b'\x89PNG\r\n\x1a\n'
                           + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0))
                           + chunk(b'IDAT', comp) + chunk(b'IEND', b''))


def main():
    src, dst, color, ratio = sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4])
    w, h, px = read_png(src)
    # 第一步：用严格阈值找猫头的包围盒。
    # 圆圈边缘的抗锯齿像素是"白但半透明"，用 alpha>=250 + min>=250 排掉，
    # 否则包围盒会撑满整张画布，猫就被缩成小点。
    x0, y0, x1, y1 = w, h, -1, -1
    for y in range(h):
        for x in range(w):
            d = (y*w + x) * 4
            if px[d+3] >= 250 and min(px[d], px[d+1], px[d+2]) >= 250:
                if x < x0: x0 = x
                if y < y0: y0 = y
                if x > x1: x1 = x
                if y > y1: y1 = y
    if x1 < 0:
        raise SystemExit('no white shape found')
    # 第二步：在包围盒内用软阈值生成 alpha（保留抗锯齿边缘）
    mask = bytearray(w*h)
    for y in range(y0, y1+1):
        for x in range(x0, x1+1):
            d = (y*w + x) * 4
            m = min(px[d], px[d+1], px[d+2])
            a = 0 if m <= 190 else (255 if m >= 240 else int((m-190)*255/50))
            mask[y*w + x] = a * px[d+3] // 255
    bw, bh = x1-x0+1, y1-y0+1
    print(f'src {w}x{h}, mask bbox {bw}x{bh} at ({x0},{y0})')
    N = 1024
    target = int(N * ratio)
    scale = target / max(bw, bh)
    tw, th = int(bw*scale), int(bh*scale)
    ox, oy = (N-tw)//2, (N-th)//2
    r = int(color[1:3], 16); g = int(color[3:5], 16); b = int(color[5:7], 16)
    out = bytearray(N*N*4)
    for y in range(th):
        sy = y0 + (y + 0.5) / scale - 0.5
        iy = int(sy); fy = sy - iy
        iy2 = min(iy+1, h-1); iy = max(iy, 0)
        for x in range(tw):
            sx = x0 + (x + 0.5) / scale - 0.5
            ix = int(sx); fx = sx - ix
            ix2 = min(ix+1, w-1); ix = max(ix, 0)
            v = (mask[iy*w+ix]*(1-fx)*(1-fy) + mask[iy*w+ix2]*fx*(1-fy)
                 + mask[iy2*w+ix]*(1-fx)*fy + mask[iy2*w+ix2]*fx*fy)
            d = ((y+oy)*N + (x+ox)) * 4
            out[d] = r; out[d+1] = g; out[d+2] = b
            out[d+3] = 255 if v > 255 else (0 if v < 0 else int(v))
    write_png(dst, N, N, out)
    print('wrote', dst, N, 'x', N, 'content', tw, 'x', th)


main()

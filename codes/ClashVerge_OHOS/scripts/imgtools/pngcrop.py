#!/usr/bin/env python3
"""Minimal PNG crop/scale tool (no third-party deps: zlib + struct only).

Usage: python3 pngcrop.py in.png out.png x y w h [scale]
Only supports 8-bit RGB/RGBA, non-interlaced PNG (what HarmonyOS screenshots use).
"""
import struct
import sys
import zlib


def read_png(path):
    with open(path, 'rb') as fh:
        data = fh.read()
    assert data[:8] == b'\x89PNG\r\n\x1a\n', 'not a png'
    pos = 8
    width = height = bitdepth = colortype = None
    idat = bytearray()
    while pos < len(data):
        length = struct.unpack('>I', data[pos:pos + 4])[0]
        ctype = data[pos + 4:pos + 8]
        payload = data[pos + 8:pos + 8 + length]
        if ctype == b'IHDR':
            width, height, bitdepth, colortype, comp, filt, inter = struct.unpack('>IIBBBBB', payload)
            assert bitdepth == 8, f'unsupported bitdepth {bitdepth}'
            assert inter == 0, 'interlaced not supported'
        elif ctype == b'IDAT':
            idat += payload
        elif ctype == b'IEND':
            break
        pos += 12 + length
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[colortype]
    raw = zlib.decompress(bytes(idat))
    stride = width * channels
    out = bytearray(stride * height)
    prev = bytearray(stride)
    p = 0
    for y in range(height):
        f = raw[p]
        p += 1
        line = bytearray(raw[p:p + stride])
        p += stride
        if f == 1:
            for i in range(channels, stride):
                line[i] = (line[i] + line[i - channels]) & 0xFF
        elif f == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 0xFF
        elif f == 3:
            for i in range(stride):
                left = line[i - channels] if i >= channels else 0
                line[i] = (line[i] + ((left + prev[i]) >> 1)) & 0xFF
        elif f == 4:
            for i in range(stride):
                a = line[i - channels] if i >= channels else 0
                b = prev[i]
                c = prev[i - channels] if i >= channels else 0
                pa = abs(b - c)
                pb = abs(a - c)
                pc = abs(a + b - 2 * c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[i] = (line[i] + pr) & 0xFF
        out[y * stride:(y + 1) * stride] = line
        prev = line
    return width, height, channels, out


def write_png(path, width, height, channels, pixels):
    colortype = {1: 0, 2: 4, 3: 2, 4: 6}[channels]
    stride = width * channels
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        raw += pixels[y * stride:(y + 1) * stride]
    def chunk(tag, payload):
        return (struct.pack('>I', len(payload)) + tag + payload +
                struct.pack('>I', zlib.crc32(tag + payload) & 0xFFFFFFFF))
    out = bytearray(b'\x89PNG\r\n\x1a\n')
    out += chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, colortype, 0, 0, 0))
    out += chunk(b'IDAT', zlib.compress(bytes(raw), 6))
    out += chunk(b'IEND', b'')
    with open(path, 'wb') as fh:
        fh.write(out)


def main():
    src, dst = sys.argv[1], sys.argv[2]
    x, y, w, h = (int(v) for v in sys.argv[3:7])
    scale = int(sys.argv[7]) if len(sys.argv) > 7 else 1
    width, height, ch, px = read_png(src)
    x = max(0, min(x, width - 1))
    y = max(0, min(y, height - 1))
    w = min(w, width - x)
    h = min(h, height - y)
    if scale == 1:
        stride = width * ch
        out = bytearray()
        for row in range(y, y + h):
            out += px[row * stride + x * ch: row * stride + (x + w) * ch]
        write_png(dst, w, h, ch, out)
    else:
        out = bytearray()
        stride = width * ch
        for row in range(y, y + h):
            line = bytearray()
            base = row * stride
            for col in range(x, x + w):
                s = base + col * ch
                pixel = px[s:s + ch]
                for _ in range(scale):
                    line += pixel
            out += line * scale
        write_png(dst, w * scale, h * scale, ch, out)
    print(f'ok {dst} {w}x{h} scale={scale}')


if __name__ == '__main__':
    main()

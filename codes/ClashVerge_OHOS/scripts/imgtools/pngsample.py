#!/usr/bin/env python3
"""Sample pixel colors from a PNG (8-bit RGB/RGBA, non-interlaced)."""
import sys

sys.path.insert(0, __file__.rsplit('/', 1)[0])
from pngcrop import read_png


def avg(px, width, ch, x0, y0, x1, y1):
    stride = width * ch
    r = g = b = a = n = 0
    for y in range(y0, y1):
        base = y * stride
        for x in range(x0, x1):
            s = base + x * ch
            r += px[s]
            g += px[s + 1]
            b += px[s + 2]
            if ch == 4:
                a += px[s + 3]
            n += 1
    if n == 0:
        return (0, 0, 0, 0)
    return (round(r / n), round(g / n), round(b / n), round(a / n) if ch == 4 else 255)


def main():
    path = sys.argv[1]
    width, height, ch, px = read_png(path)
    print(f'{path} {width}x{height} ch={ch}')
    for spec in sys.argv[2:]:
        name, coords = spec.split('=')
        x0, y0, x1, y1 = (int(v) for v in coords.split(','))
        r, g, b, a = avg(px, width, ch, x0, y0, x1, y1)
        print(f'{name:24s} rgb({r:3d},{g:3d},{b:3d}) #{r:02X}{g:02X}{b:02X} a={a}')


if __name__ == '__main__':
    main()

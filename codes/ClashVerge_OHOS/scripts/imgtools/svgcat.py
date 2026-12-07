#!/usr/bin/env python3
"""把单色 SVG（路径）光栅化成纯色 + 透明底的 PNG。

本机没有 PIL / cairosvg / rsvg，所以自己啃路径：
  · 支持 M/L/H/V/Q/C/Z 的**绝对与相对**指令（大小写都认）
  · 曲线按平直度细分（每段固定 24 段，够用）
  · 扫描线 + 非零环绕规则填充，每个像素 4×4 超采样 → 边缘抗锯齿
  · 支持一个文件里**多个 <path>**（如字标 "Clash Verge"），逐个光栅化后取并集

用法：
  # 正方形画布，内容占 canvas×ratio，居中（图标类）
  python3 svgcat.py in.svg out.png 1024 0.94 "#FFFFFF"

  # 紧贴内容输出（字标类，保持原始宽高比）
  python3 svgcat.py in.svg out.png 1024 1.0 "#FFFFFF" tight
"""
import os
import re
import sys

# 同目录的 pnglib（脚本可整体拷到任意位置运行，不依赖本机绝对路径）
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pnglib import write_png  # noqa: E402

SS = 4  # 超采样倍数
CMD_RE = re.compile(r'[MmLlHhVvQqCcSsTtZz]')
NUM_RE = re.compile(r'-?\d*\.?\d+(?:[eE][-+]?\d+)?')


def parse_path(d):
    """返回若干闭合子路径（点列）。"""
    tokens = re.findall(r'[MmLlHhVvQqCcSsTtZz]|-?\d*\.?\d+(?:[eE][-+]?\d+)?', d)
    subpaths = []
    cur = []
    pos = (0.0, 0.0)
    start = (0.0, 0.0)
    ctrl2 = (0.0, 0.0)   # 上一个 C/S 的第二控制点（绝对坐标），S 用它做镜像
    ctrl_ok = False
    cmd = None
    i = 0

    def num():
        nonlocal i
        v = float(tokens[i])
        i += 1
        return v

    while i < len(tokens):
        t = tokens[i]
        if CMD_RE.fullmatch(t):
            cmd = t
            i += 1
            if cmd in 'Zz':
                if cur:
                    subpaths.append(cur)
                    cur = []
                pos = start
                ctrl_ok = False
                continue
            if cmd in 'Mm' and cur:
                subpaths.append(cur)
                cur = []
        elif cmd is None:
            i += 1
            continue

        rel = cmd.islower()
        base = cmd.upper()

        if base == 'M':
            x, y = num(), num()
            pos = (pos[0] + x, pos[1] + y) if rel else (x, y)
            start = pos
            cur = [pos]
            # M 之后的坐标对按 L/l 处理
            cmd = 'l' if rel else 'L'
            ctrl_ok = False
        elif base == 'L':
            x, y = num(), num()
            pos = (pos[0] + x, pos[1] + y) if rel else (x, y)
            cur.append(pos)
            ctrl_ok = False
        elif base == 'H':
            x = num()
            pos = (pos[0] + x, pos[1]) if rel else (x, pos[1])
            cur.append(pos)
            ctrl_ok = False
        elif base == 'V':
            y = num()
            pos = (pos[0], pos[1] + y) if rel else (pos[0], y)
            cur.append(pos)
            ctrl_ok = False
        elif base == 'Q':
            cx, cy, x, y = num(), num(), num(), num()
            p0 = pos
            c1 = (p0[0] + cx, p0[1] + cy) if rel else (cx, cy)
            p2 = (p0[0] + x, p0[1] + y) if rel else (x, y)
            for s in range(1, 25):
                t2 = s / 24
                u = 1 - t2
                cur.append((u*u*p0[0] + 2*u*t2*c1[0] + t2*t2*p2[0],
                            u*u*p0[1] + 2*u*t2*c1[1] + t2*t2*p2[1]))
            pos = p2
            ctrl_ok = False
        elif base == 'C':
            c1x, c1y, c2x, c2y, x, y = num(), num(), num(), num(), num(), num()
            p0 = pos
            p1 = (p0[0] + c1x, p0[1] + c1y) if rel else (c1x, c1y)
            p2 = (p0[0] + c2x, p0[1] + c2y) if rel else (c2x, c2y)
            p3 = (p0[0] + x, p0[1] + y) if rel else (x, y)
            for s in range(1, 25):
                t2 = s / 24
                u = 1 - t2
                cur.append((u**3*p0[0] + 3*u*u*t2*p1[0] + 3*u*t2*t2*p2[0] + t2**3*p3[0],
                            u**3*p0[1] + 3*u*u*t2*p1[1] + 3*u*t2*t2*p2[1] + t2**3*p3[1]))
            pos = p3
            ctrl2 = p2
            ctrl_ok = True
        elif base == 'S':
            # 平滑三次贝塞尔：第一控制点是上一个 C/S 的第二控制点关于当前点的镜像
            c2x, c2y, x, y = num(), num(), num(), num()
            p0 = pos
            c1 = (2*p0[0] - ctrl2[0], 2*p0[1] - ctrl2[1]) if ctrl_ok else p0
            p2 = (p0[0] + c2x, p0[1] + c2y) if rel else (c2x, c2y)
            p3 = (p0[0] + x, p0[1] + y) if rel else (x, y)
            for s in range(1, 25):
                t2 = s / 24
                u = 1 - t2
                cur.append((u**3*p0[0] + 3*u*u*t2*c1[0] + 3*u*t2*t2*p2[0] + t2**3*p3[0],
                            u**3*p0[1] + 3*u*u*t2*c1[1] + 3*u*t2*t2*p2[1] + t2**3*p3[1]))
            pos = p3
            ctrl2 = p2
            ctrl_ok = True
        else:
            i += 1
    if cur:
        subpaths.append(cur)
    return subpaths


def path_bbox(groups):
    xs = [p[0] for sp in groups for path in sp for p in path]
    ys = [p[1] for sp in groups for path in sp for p in path]
    return min(xs), min(ys), max(xs), max(ys)


def rasterize(subpaths, scale, ox, oy, out_w, out_h):
    """在 out_w×out_h 画布上填充；用户坐标 → 画布坐标： (x-ox)*scale, (y-oy)*scale。"""
    W, H = out_w * SS, out_h * SS
    edges = []
    for sp in subpaths:
        n = len(sp)
        for k in range(n):
            x0, y0 = sp[k]
            x1, y1 = sp[(k + 1) % n]
            X0 = (x0 - ox) * scale * SS
            Y0 = (y0 - oy) * scale * SS
            X1 = (x1 - ox) * scale * SS
            Y1 = (y1 - oy) * scale * SS
            if Y0 == Y1:
                continue
            # ⚠️ 方向必须在交换 y 之前记录：交换只是为了扫描线单调，
            # 环绕数（nonzero）靠的仍是原始方向，否则孔洞填不上/整片填不上。
            wind_dir = 1 if Y1 > Y0 else -1
            if Y0 > Y1:
                X0, Y0, X1, Y1 = X1, Y1, X0, Y0
            edges.append((Y0, Y1, X0, X1, wind_dir))
    acc = bytearray(W * H)
    for row in range(H):
        yc = row + 0.5
        xs = []
        for (Y0, Y1, X0, X1, w) in edges:
            if Y0 <= yc < Y1:
                t = (yc - Y0) / (Y1 - Y0)
                xs.append((X0 + (X1 - X0) * t, w))
        if not xs:
            continue
        xs.sort()
        wind = 0
        spans = []
        span_start = 0.0
        for x, w in xs:
            prev = wind
            wind += w
            if prev == 0 and wind != 0:
                span_start = x
            elif prev != 0 and wind == 0:
                spans.append((span_start, x))
        base = row * W
        for (a, b) in spans:
            ia = max(0, int(round(a)))
            ib = min(W, int(round(b)))
            for x in range(ia, ib):
                acc[base + x] = 255
    out = bytearray(out_w * out_h)
    for y in range(out_h):
        for x in range(out_w):
            s = 0
            for dy in range(SS):
                base = (y*SS + dy) * W + x*SS
                for dx in range(SS):
                    s += acc[base + dx]
            out[y*out_w + x] = s // (SS * SS)
    return out


def rasterize_multi(groups, scale, ox, oy, tw, th):
    """多个 <path> 分别填充后取并集（同一颜色、互不重叠的字母/图形都适用）。"""
    acc = bytearray(tw * th)
    for sp in groups:
        one = rasterize(sp, scale, ox, oy, tw, th)
        for i in range(tw * th):
            if one[i] > acc[i]:
                acc[i] = one[i]
    return acc


def main():
    src, dst, canvas, ratio, color = (sys.argv[1], sys.argv[2], int(sys.argv[3]),
                                      float(sys.argv[4]), sys.argv[5])
    tight = len(sys.argv) > 6 and sys.argv[6] == 'tight'
    text = open(src, encoding='utf-8').read()
    # 一个 svg 里可能有多条 path（字标就是每个字母一条）
    raw = re.findall(r'<path\b[^>]*?\sd="([^"]+)"', text, re.S)
    if not raw:
        raise SystemExit(f'no <path d="..."> in {src}')
    groups = []
    for d in raw:
        d = d.replace('&#10;', '\n').replace('&#9;', '\t').replace('&quot;', '"')
        groups.append(parse_path(d))

    x0, y0, x1, y1 = path_bbox(groups)
    bw, bh = x1 - x0, y1 - y0
    scale = (canvas * ratio) / max(bw, bh)
    tw, th = max(1, round(bw * scale)), max(1, round(bh * scale))
    alpha = rasterize_multi(groups, scale, x0, y0, tw, th)
    r, g, b = int(color[1:3], 16), int(color[3:5], 16), int(color[5:7], 16)

    if tight:
        W, H = tw, th
        ox = oy = 0
    else:
        W = H = canvas
        ox, oy = (canvas - tw) // 2, (canvas - th) // 2

    out = bytearray(W * H * 4)
    for y in range(th):
        for x in range(tw):
            a = alpha[y*tw + x]
            if a == 0:
                continue
            d4 = ((y + oy) * W + (x + ox)) * 4
            out[d4] = r; out[d4+1] = g; out[d4+2] = b; out[d4+3] = a
    write_png(dst, W, H, out)
    print(f'{src}: {len(raw)} path(s), bbox {bw:.1f}x{bh:.1f} -> {tw}x{th} '
          f'in {W}x{H} (ratio {ratio}) color {color}')


if __name__ == '__main__':
    main()

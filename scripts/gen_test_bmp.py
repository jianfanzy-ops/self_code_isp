#!/usr/bin/env python3
"""Generate the BMP test images of tb_img_matrix_3x3_gen (no third party package needed).

Usage: python gen_test_bmp.py [out_dir]   (default: ../tb/pic next to this script)

Images (bottom-up rows unless the name ends with _td = top-down, negative height):
    gray_640x480.bmp         8-bit gray with palette
    color_640x480.bmp        24-bit color
    gray_642x480_td.bmp      8-bit, rows padded to 644 bytes, top-down
    color_642x480_td.bmp     24-bit, rows padded to 1928 bytes, top-down
Every image has border markers so a flipped or shifted picture is easy to see:
top line, bottom line, left and right columns have different values, and the
top-left corner has a 32x32 block.
"""
import math
import pathlib
import struct
import sys


def color_pixel(x, y, w, h):
    r = x * 255 // (w - 1)
    g = y * 255 // (h - 1)
    b = 255 - (x + y) * 255 // (w + h - 2)
    cx, cy = w * 0.62, h * 0.55
    d = math.hypot(x - cx, y - cy)
    if d < h * 0.25:
        r, g, b = 240, 200, 40                       # yellow disc
    if (x // 40 + y // 40) % 2 == 0 and x < w * 0.35 and y > h * 0.55:
        r, g, b = 20, 20, 20                         # checkerboard, bottom-left
    if x < 32 and y < 32:
        r, g, b = 255, 0, 255                        # corner marker
    if y == 0:
        r, g, b = 255, 0, 0                          # top line red
    if y == h - 1:
        r, g, b = 0, 0, 255                          # bottom line blue
    if x == 0:
        r, g, b = 0, 255, 0                          # left column green
    if x == w - 1:
        r, g, b = 255, 255, 255                      # right column white
    return r, g, b


def gray_pixel(x, y, w, h):
    d = math.hypot(x - w / 2, y - h / 2)
    v = int(128 + 100 * math.cos(d / 12.0))          # rings
    if y > h * 0.75:
        v = (x // 16) * 255 // ((w - 1) // 16)       # bars, bottom quarter
    if x < 32 and y < 32:
        v = 255
    if y == 0:
        v = 200
    if y == h - 1:
        v = 50
    if x == 0:
        v = 0
    if x == w - 1:
        v = 255
    return max(0, min(255, v))


def write_bmp(path, w, h, bpp, pixel, top_down=False):
    stride = (w * bpp + 31) // 32 * 4
    palette = b"".join(bytes((i, i, i, 0)) for i in range(256)) if bpp == 8 else b""
    off = 14 + 40 + len(palette)
    rows = []
    for r in range(h):
        y = r if top_down else h - 1 - r
        row = bytearray()
        for x in range(w):
            if bpp == 8:
                row.append(gray_pixel(x, y, w, h))
            else:
                cr, cg, cb = color_pixel(x, y, w, h)
                row += bytes((cb, cg, cr))
        row += bytes(stride - len(row))
        rows.append(bytes(row))
    data = b"".join(rows)
    head = struct.pack("<2sIHHI", b"BM", off + len(data), 0, 0, off)
    info = struct.pack("<IiiHHIIiiII", 40, w, -h if top_down else h, 1, bpp, 0, len(data), 2835, 2835,
                       256 if bpp == 8 else 0, 0)
    path.write_bytes(head + info + palette + data)
    print(f"{path}: {w}x{h} {bpp}-bit {'top-down' if top_down else 'bottom-up'}, row {stride} bytes")


def main():
    out = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else pathlib.Path(__file__).resolve().parent.parent / "tb" / "pic"
    out.mkdir(parents=True, exist_ok=True)
    write_bmp(out / "gray_640x480.bmp", 640, 480, 8, None)
    write_bmp(out / "color_640x480.bmp", 640, 480, 24, None)
    write_bmp(out / "gray_642x480_td.bmp", 642, 480, 8, None, top_down=True)
    write_bmp(out / "color_642x480_td.bmp", 642, 480, 24, None, top_down=True)


if __name__ == "__main__":
    main()

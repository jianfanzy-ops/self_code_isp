# Bit-accurate model of medium_filter.sv sort pipeline: checks the 3x3 median, the old "+" (screenshot)
# and the standard "+" 5-point median, edge padding, and writes 8-bit BMP images to ./out. Run: python medf_cross_check.py
import itertools, os, random, struct

PIXEL_WIDTH = 8
PM = (1 << PIXEL_WIDTH) - 1                      # PIXEL_MAX
MODE_3X3, MODE_OLD_CROSS, MODE_NEW_CROSS = '3x3', 'old+', 'new+'
OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'out')
BMP_SCALE = 4                                     # nearest-neighbour zoom of the written images

def s3(a, b, c):                                  # sort(): [MIN, MED, MAX]
    return sorted((a, b, c))

def med3(a, b, c):
    return sorted((a, b, c))[1]

def rtl_median(w, mode):
    """w: window 0 1 2 / 3 4 5 / 6 7 8 (4 = center), same order as matrix_3x3_gen"""
    if mode == MODE_3X3:
        f0, f1, f2 = s3(w[0], w[1], w[2]), s3(w[3], w[4], w[5]), s3(w[6], w[7], w[8])
    elif mode == MODE_OLD_CROSS:                  # screenshot version
        f0, f1, f2 = s3(w[1], w[1], w[1]), s3(w[3], w[4], w[5]), s3(w[7], w[7], w[7])
    else:                                         # RTL now: up/down pair, left/right pair, center padded by 0 / PIXEL_MAX
        f0, f1, f2 = s3(w[1], w[7], w[7]), s3(w[3], w[5], w[5]), s3(0, w[4], PM)
    sec_max = min(f0[2], f1[2], f2[2])            # sort_min of the MAX column
    sec_min = max(f0[0], f1[0], f2[0])            # sort_max of the MIN column
    sec_med = f2[1] if mode == MODE_NEW_CROSS else med3(f0[1], f1[1], f2[1])
    return med3(sec_max, sec_med, sec_min)        # third stage

def ref_median(vals):
    v = sorted(vals)
    return v[len(v) // 2]

def cross(w):
    return (w[1], w[3], w[4], w[5], w[7])

# ---------------------------------------------------------------- BMP output
def write_bmp(name, img, scale=BMP_SCALE):
    """8-bit grayscale BMP (palette), zoomed by scale"""
    os.makedirs(OUT_DIR, exist_ok=True)
    H, W = len(img) * scale, len(img[0]) * scale
    row_len = (W + 3) & ~3
    pal = b''.join(bytes((i, i, i, 0)) for i in range(256))
    off = 14 + 40 + len(pal)
    data = bytearray()
    for y in range(H - 1, -1, -1):                # bottom-up
        src = img[y // scale]
        row = bytes(min(PM, max(0, int(round(src[x // scale])))) for x in range(W))
        data += row + bytes(row_len - W)
    hdr = struct.pack('<2sIHHI', b'BM', off + len(data), 0, 0, off)
    info = struct.pack('<IiiHHIIiiII', 40, W, H, 1, 8, 0, len(data), 2835, 2835, 256, 0)
    path = os.path.join(OUT_DIR, name)
    with open(path, 'wb') as f:
        f.write(hdr + info + pal + data)
    return path

# ---------------------------------------------------------------- window level
def check_windows():
    print('== 1. window level ==')
    rnd = random.Random(1)
    bad = n = 0
    for w in itertools.product(range(4), repeat=9):
        n += 1; bad += rtl_median(w, MODE_3X3) != ref_median(w)
    for _ in range(200000):
        w = [rnd.randint(0, PM) for _ in range(9)]
        n += 1; bad += rtl_median(w, MODE_3X3) != ref_median(w)
    print('3x3  vs 9-point median          : %7d windows, %d mismatches' % (n, bad))
    bad = n = 0
    for up, lf, ct, rt, dn in itertools.product(range(8), repeat=5):
        w = [rnd.randint(0, PM), up, rnd.randint(0, PM), lf, ct, rt, rnd.randint(0, PM), dn, rnd.randint(0, PM)]
        n += 1; bad += rtl_median(w, MODE_NEW_CROSS) != ref_median(cross(w))
    for _ in range(200000):
        w = [rnd.randint(0, PM) for _ in range(9)]
        n += 1; bad += rtl_median(w, MODE_NEW_CROSS) != ref_median(cross(w))
    print('new+ vs 5-point median          : %7d windows, %d mismatches' % (n, bad))
    bad_id = bad5 = n = 0
    for _ in range(200000):
        w = [rnd.randint(0, PM) for _ in range(9)]
        o = rtl_median(w, MODE_OLD_CROSS); n += 1
        bad_id += o != med3(w[1], w[7], med3(w[3], w[4], w[5]))
        bad5 += o != ref_median(cross(w))
    print('old+ vs med3(up,down,med3(l,c,r)): %7d windows, %d mismatches' % (n, bad_id))
    print('old+ vs 5-point median          : %7d windows, %d mismatches (%.1f%%)' % (n, bad5, 100.0 * bad5 / n))
    print('examples (up, left, center, right, down) -> old+ / new+ / 5-point median')
    for up, lf, ct, rt, dn in [(0, 10, 10, 10, 0), (10, 0, 10, 0, 10), (0, 20, 20, 20, 10), (10, 10, 255, 10, 10)]:
        w = [0, up, 0, lf, ct, rt, 0, dn, 0]
        print('   (%3d,%3d,%3d,%3d,%3d) -> %3d / %3d / %3d' % (up, lf, ct, rt, dn,
              rtl_median(w, MODE_OLD_CROSS), rtl_median(w, MODE_NEW_CROSS), ref_median(cross(w))))

# ---------------------------------------------------------------- image level
def window_rtl_pad(img, y, x):
    """Edge padding as medium_filter.sv: first row > last row > SOL > EOL; off-image columns
    otherwise come from the stream (row above's last pixel / row below's first pixel)."""
    H, W = len(img), len(img[0])
    def stream(r, c):
        k = r * W + c
        return img[k // W][k % W] if 0 <= k < H * W else 0
    w = [stream(y + dy, x + dx) for dy in (-1, 0, 1) for dx in (-1, 0, 1)]
    if y == 0:
        w[0], w[1], w[2] = 0, 0, PM
    elif y == H - 1:
        w[6], w[7], w[8] = 0, 0, PM
    elif x == 0:
        w[0], w[3], w[6] = 0, 0, PM
    elif x == W - 1:
        w[2], w[5], w[8] = 0, 0, PM
    return w

def window_mirror(img, y, x):
    H, W = len(img), len(img[0])
    def m(v, n):
        return 1 if v < 0 else (n - 2 if v >= n else v)
    return [img[m(y + dy, H)][m(x + dx, W)] for dy in (-1, 0, 1) for dx in (-1, 0, 1)]

PADS = (('rtlpad', window_rtl_pad), ('mirror', window_mirror))

def filt(img, mode, pad):
    H, W = len(img), len(img[0])
    return [[rtl_median(pad(img, y, x), mode) for x in range(W)] for y in range(H)]

def mode_tag(mode):
    return {MODE_3X3: '3x3', MODE_OLD_CROSS: 'cross_old', MODE_NEW_CROSS: 'cross_new'}[mode]

def check_edges(frames=200):
    print('\n== 2. edge padding, flat image 128 + noise (sigma 10), 64x48, %d frames ==' % frames)
    rnd = random.Random(2); H, W = 48, 64
    zones = {
        'interior': lambda y, x: 0 < y < H - 1 and 0 < x < W - 1,
        'top/bottom row': lambda y, x: y in (0, H - 1) and 0 < x < W - 1,
        'left/right col': lambda y, x: x in (0, W - 1) and 0 < y < H - 1,
        'corner': lambda y, x: y in (0, H - 1) and x in (0, W - 1),
    }
    pts = {z: [(y, x) for y in range(H) for x in range(W) if f(y, x)] for z, f in zones.items()}
    cases = [(m, pn, pf) for m in (MODE_3X3, MODE_NEW_CROSS) for pn, pf in PADS]
    bias = {(m, pn): [[0.0] * W for _ in range(H)] for m, pn, _ in cases}   # per-pixel mean(out - in)
    for k in range(frames):
        img = [[min(PM, max(0, int(round(rnd.gauss(128, 10))))) for _ in range(W)] for _ in range(H)]
        if k == 0:
            write_bmp('edge_input.bmp', img)
        for m, pn, pf in cases:
            out = filt(img, m, pf)
            if k == 0:
                write_bmp('edge_%s_%s.bmp' % (mode_tag(m), pn), out)
            b = bias[(m, pn)]
            for y in range(H):
                for x in range(W):
                    b[y][x] += (out[y][x] - img[y][x]) / frames
    print('mean (output - input) per zone, negative = darker')
    print('%-24s' % 'mode / padding' + ''.join('%16s' % z for z in zones))
    for m, pn, _ in cases:
        b = bias[(m, pn)]
        print('%-24s' % ('%s / %s' % (m, pn)) + ''.join('%16.2f' % (sum(b[y][x] for y, x in pts[z]) / len(pts[z])) for z in zones))
        write_bmp('edge_bias_%s_%s.bmp' % (mode_tag(m), pn), [[128 + 10 * v for v in row] for row in b])
    print('edge_bias_*.bmp: 128 = no change, 1 grey level of bias drawn as 10 levels, darker = output darker')

def check_lines():
    print('\n== 3. 1-pixel lines: background 50, horizontal line row 10 = 200, vertical line col 20 = 200, 32x32 ==')
    H = W = 32
    img = [[200 if (y == 10 or x == 20) else 50 for x in range(W)] for y in range(H)]
    write_bmp('lines_input.bmp', img, scale=8)
    for mode in (MODE_3X3, MODE_OLD_CROSS, MODE_NEW_CROSS):
        out = filt(img, mode, window_mirror)
        write_bmp('lines_%s.bmp' % mode_tag(mode), out, scale=8)
        print('%-5s horizontal line kept: %-5s  vertical line kept: %s' % (
            mode, all(out[10][x] == 200 for x in range(5, 15)), all(out[y][20] == 200 for y in range(20, 30))))

def demo_images():
    print('\n== 4. demo image 128x96: gradient, 1-pixel horizontal / vertical / diagonal lines, 2-pixel bar,'
          ' 3% salt-and-pepper, RTL padding ==')
    rnd = random.Random(3); H, W = 96, 128
    img = [[60 + x // 4 for x in range(W)] for y in range(H)]           # horizontal gradient
    for x in range(W):
        img[30][x] = 220                                                 # 1-pixel horizontal line
    for y in range(H):
        img[y][90] = 220                                                 # 1-pixel vertical line
        if y + 10 < W:
            img[y][y + 10] = 220                                         # 1-pixel diagonal line
    for x in range(20, 70):
        img[60][x] = img[61][x] = 220                                    # 2-pixel horizontal bar
    for y in range(H):
        for x in range(W):
            r = rnd.random()
            if r < 0.015:
                img[y][x] = 0
            elif r < 0.03:
                img[y][x] = PM
    write_bmp('demo_input.bmp', img)
    for mode in (MODE_3X3, MODE_OLD_CROSS, MODE_NEW_CROSS):
        write_bmp('demo_%s.bmp' % mode_tag(mode), filt(img, mode, window_rtl_pad))

if __name__ == '__main__':
    check_windows()
    check_edges()
    check_lines()
    demo_images()
    print('\nBMP files in %s' % OUT_DIR)
    for f in sorted(os.listdir(OUT_DIR)):
        print('   ' + f)

# Bit-accurate model of medium_filter.sv sort pipeline: checks the 3x3 median, the old "+" (screenshot)
# and the proposed standard "+" 5-point median, then edge padding on small images. Run: python medf_cross_check.py
import itertools, random

PIXEL_WIDTH = 8
PM = (1 << PIXEL_WIDTH) - 1                      # PIXEL_MAX
MODE_3X3, MODE_OLD_CROSS, MODE_NEW_CROSS = '3x3', 'old+', 'new+'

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
    else:                                         # proposed: up/down pair, left/right pair, center padded by 0 / PIXEL_MAX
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

# ---------------------------------------------------------------- window level
def check_windows():
    print('== 1. window level ==')
    rnd = random.Random(1)
    # 3x3: exhaustive 0..3 on 9 points + random full range
    bad = n = 0
    for w in itertools.product(range(4), repeat=9):
        n += 1; bad += rtl_median(w, MODE_3X3) != ref_median(w)
    for _ in range(200000):
        w = [rnd.randint(0, PM) for _ in range(9)]
        n += 1; bad += rtl_median(w, MODE_3X3) != ref_median(w)
    print('3x3  vs 9-point median          : %7d windows, %d mismatches' % (n, bad))
    # new cross: exhaustive 0..7 on the 5 used points (corners random) + random full range
    bad = n = 0
    for up, lf, ct, rt, dn in itertools.product(range(8), repeat=5):
        w = [rnd.randint(0, PM), up, rnd.randint(0, PM), lf, ct, rt, rnd.randint(0, PM), dn, rnd.randint(0, PM)]
        n += 1; bad += rtl_median(w, MODE_NEW_CROSS) != ref_median(cross(w))
    for _ in range(200000):
        w = [rnd.randint(0, PM) for _ in range(9)]
        n += 1; bad += rtl_median(w, MODE_NEW_CROSS) != ref_median(cross(w))
    print('new+ vs 5-point median          : %7d windows, %d mismatches' % (n, bad))
    # old cross: equals med3(up, down, med3(left, center, right)), differs from the 5-point median
    bad_id = bad5 = n = 0; first = []
    for _ in range(200000):
        w = [rnd.randint(0, PM) for _ in range(9)]
        o = rtl_median(w, MODE_OLD_CROSS); n += 1
        bad_id += o != med3(w[1], w[7], med3(w[3], w[4], w[5]))
        if o != ref_median(cross(w)):
            bad5 += 1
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

def filt(img, mode, pad):
    H, W = len(img), len(img[0])
    return [[rtl_median(pad(img, y, x), mode) for x in range(W)] for y in range(H)]

def check_edges(frames=30):
    print('\n== 2. edge padding, flat image 128 + noise (sigma 10), 64x48, %d frames ==' % frames)
    rnd = random.Random(2); H, W = 48, 64
    zones = {
        'interior': lambda y, x: 0 < y < H - 1 and 0 < x < W - 1,
        'top/bottom row': lambda y, x: y in (0, H - 1) and 0 < x < W - 1,
        'left/right col': lambda y, x: x in (0, W - 1) and 0 < y < H - 1,
        'corner': lambda y, x: y in (0, H - 1) and x in (0, W - 1),
    }
    pts = {z: [(y, x) for y in range(H) for x in range(W) if f(y, x)] for z, f in zones.items()}
    cases = [(m, pn, pf) for m in (MODE_3X3, MODE_NEW_CROSS) for pn, pf in (('rtl pad', window_rtl_pad), ('mirror', window_mirror))]
    acc = {(m, pn): {z: 0.0 for z in zones} for m, pn, _ in cases}
    for _ in range(frames):
        img = [[min(PM, max(0, int(round(rnd.gauss(128, 10))))) for _ in range(W)] for _ in range(H)]
        for m, pn, pf in cases:
            out = filt(img, m, pf)
            for z in zones:
                acc[(m, pn)][z] += sum(out[y][x] - img[y][x] for y, x in pts[z]) / len(pts[z]) / frames
    print('mean (output - input) per zone, negative = darker')
    print('%-24s' % 'mode / padding' + ''.join('%16s' % z for z in zones))
    for m, pn, _ in cases:
        print('%-24s' % ('%s / %s' % (m, pn)) + ''.join('%16.2f' % acc[(m, pn)][z] for z in zones))

def check_lines():
    print('\n== 3. 1-pixel lines: background 50, horizontal line row 10 = 200, vertical line col 20 = 200, 32x32 ==')
    H = W = 32
    img = [[200 if (y == 10 or x == 20) else 50 for x in range(W)] for y in range(H)]
    for mode in (MODE_3X3, MODE_OLD_CROSS, MODE_NEW_CROSS):
        out = filt(img, mode, window_mirror)
        print('%-5s horizontal line kept: %-5s  vertical line kept: %s' % (
            mode, all(out[10][x] == 200 for x in range(5, 15)), all(out[y][20] == 200 for y in range(20, 30))))

if __name__ == '__main__':
    check_windows()
    check_edges()
    check_lines()

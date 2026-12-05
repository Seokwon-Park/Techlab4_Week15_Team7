# UI-12: green-black brush command textures (pure Python, no PIL)
# Usage: python Tools/UI/gen_cmd_brush_textures.py HitoriProject/Content/UI/JRPG/Textures
import math, random, struct, sys, zlib, os

OUT = sys.argv[1] if len(sys.argv) > 1 else "."

def write_png(path, w, h, px):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            r, g, b, a = px[y * w + x]
            raw += bytes((max(0, min(255, int(r))), max(0, min(255, int(g))),
                          max(0, min(255, int(b))), max(0, min(255, int(a)))))
    def chunk(t, d):
        c = struct.pack(">I", len(d)) + t + d
        return c + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    open(path, "wb").write(data)

class Noise1D:
    def __init__(self, seed, n=256):
        r = random.Random(seed)
        self.v = [r.random() for _ in range(n)]
        self.n = n
    def __call__(self, t):
        i = int(math.floor(t)); f = t - i
        a = self.v[i % self.n]; b = self.v[(i + 1) % self.n]
        f = f * f * (3 - 2 * f)
        return a + (b - a) * f

def smooth(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)

def over(dst, src):
    sr, sg, sb, sa = src
    dr, dg, db, da = dst
    a = sa / 255.0
    oa = a + (da / 255.0) * (1 - a)
    if oa <= 0: return (0, 0, 0, 0)
    f = lambda s, d: (s * a + d * (da / 255.0) * (1 - a)) / oa
    return (f(sr, dr), f(sg, dg), f(sb, db), oa * 255)

GREEN = (86, 232, 124)
GREEN_DK = (24, 120, 62)
INK = (8, 14, 11)

# ---------------------------------------------------------------- command plate
def plate(path, active):
    W, H = 640, 112
    px = [(0, 0, 0, 0)] * (W * H)
    slant = 0.24
    rowN = Noise1D(11)      # dry-brush streaks across rows
    edgeR = Noise1D(23)     # ragged right end
    edgeL = Noise1D(37)
    topN = Noise1D(41)
    for y in range(H):
        sh = (H - 1 - y) * slant
        streak = rowN(y * 0.45) * 0.6 + rowN(y * 1.7 + 50) * 0.4
        for x in range(W):
            # body: slanted plate from left edge to ragged right end
            lx = x - sh
            left = 10 + edgeL(y * 0.6) * 6
            right = W - 84 - sh * 0.0 + edgeR(y * 0.35) * 46 + edgeR(y * 2.1 + 90) * 14
            if lx < left - 2 or x > right + 2:
                continue
            a = smooth(left - 2, left + 2, lx) * (1.0 - smooth(right - 70, right, x) * (0.55 + 0.45 * streak))
            # top / bottom soft brush edge
            vy = y / (H - 1)
            a *= smooth(0.06, 0.16 + 0.05 * topN(x * 0.05), vy) * (1.0 - smooth(0.84, 0.95 + 0.04 * topN(x * 0.04 + 9), vy))
            if a <= 0.01:
                continue
            k = 0.75 + 0.5 * streak
            base = (INK[0] * k + 4, INK[1] * k + 10 * (1 - vy), INK[2] * k + 4)
            if active:
                g = 0.22 * (1 - smooth(0.0, 0.85, (lx - left) / (right - left)))
                base = (base[0] + GREEN[0] * g, base[1] + GREEN[1] * g, base[2] + GREEN[2] * g)
            px[y * W + x] = (base[0], base[1], base[2], 235 * a)
    # keycap block on the left (slanted green chip)
    for y in range(H):
        sh = (H - 1 - y) * slant
        vy = y / (H - 1)
        if vy < 0.14 or vy > 0.86: continue
        for x in range(W):
            lx = x - sh
            if 12 <= lx <= 58:
                a = smooth(12, 15, lx) * (1 - smooth(54, 58 + 3 * edgeR(y * 0.9 + 30), lx))
                a *= smooth(0.14, 0.2, vy) * (1 - smooth(0.8, 0.86, vy))
                g = GREEN if active else GREEN_DK
                shade = 0.82 + 0.18 * rowN(y * 0.8 + 70)
                px[y * W + x] = over(px[y * W + x], (g[0] * shade, g[1] * shade, g[2] * shade, 245 * a))
    # top highlight hairline + bottom swipe
    for x in range(W):
        fade = 1 - smooth(0.25, 0.85, x / W)
        for (yc, th, alpha) in ((17, 1.6, 150 if active else 90), (95, 2.6, 230 if active else 170)):
            yy = yc + (x / W) * (-3 if yc > 50 else 0)
            for y in range(int(yy - 4), int(yy + 5)):
                if 0 <= y < H:
                    sh = (H - 1 - y) * slant
                    if x - sh < 64: continue
                    d = abs(y - yy)
                    a = max(0.0, 1 - d / th) * fade * (0.7 + 0.3 * topN(x * 0.08 + yc))
                    if a > 0:
                        px[y * W + x] = over(px[y * W + x], (GREEN[0], GREEN[1], GREEN[2], alpha * a))
    write_png(path, W, H, px)

# ---------------------------------------------------------------- panel swash
def swash(path):
    W, H = 640, 400
    px = [(0, 0, 0, 0)] * (W * H)
    rnd = random.Random(7)
    n1, n2, n3 = Noise1D(101), Noise1D(202), Noise1D(303)
    # diagonal band from bottom-left to top-right
    ax, ay, bx, by = 30.0, 360.0, 610.0, 70.0
    dx, dy = bx - ax, by - ay
    L = math.hypot(dx, dy); ux, uy = dx / L, dy / L; nx, ny = -uy, ux
    for y in range(H):
        for x in range(W):
            px_, py_ = x - ax, y - ay
            t = (px_ * ux + py_ * uy) / L        # 0..1 along stroke
            s = px_ * nx + py_ * ny              # across stroke
            if t < -0.05 or t > 1.05: continue
            half = 150 * (0.55 + 0.45 * math.sin(max(0, min(1, t)) * math.pi)) * (0.85 + 0.3 * n1(t * 9))
            if abs(s) > half + 6: continue
            streak = n2(s * 0.22 + 40) * 0.65 + n3(s * 0.9) * 0.35
            a = 1 - smooth(half - 18, half + 6, abs(s))
            a *= smooth(-0.05, 0.08 + 0.1 * streak, t) * (1 - smooth(0.82 + 0.1 * streak, 1.05, t))
            a *= 0.55 + 0.45 * streak
            if a <= 0.01: continue
            k = 0.7 + 0.5 * streak
            px[y * W + x] = (INK[0] * k + 2, INK[1] * k + 6, INK[2] * k + 2, 200 * a)
    # thin green accent stroke along the upper edge of the band
    for i in range(1400):
        t = i / 1399
        cx = ax + dx * (0.22 + 0.56 * t) + nx * -118
        cy = ay + dy * (0.22 + 0.56 * t) + ny * -118
        w = 3.4 * math.sin(t * math.pi) ** 1.5
        if w < 0.6: continue
        for oy in range(-5, 6):
            for ox in range(-5, 6):
                x, y = int(cx + ox), int(cy + oy)
                if 0 <= x < W and 0 <= y < H:
                    d = math.hypot(ox, oy)
                    a = max(0.0, 1 - d / max(0.5, w)) * 0.9
                    if a > 0:
                        cur = px[y * W + x]
                        if cur[3] < 255 * a or True:
                            px[y * W + x] = over(cur, (GREEN[0], GREEN[1], GREEN[2], 200 * a * 0.35))
    # splatter dots
    for _ in range(46):
        t = rnd.random(); side = rnd.choice((-1, 1))
        off = side * (130 + rnd.random() * 70)
        cx = ax + dx * t + nx * off; cy = ay + dy * t + ny * off
        r = 1.5 + rnd.random() ** 2 * 6
        col = GREEN if rnd.random() < 0.6 else INK
        for y in range(int(cy - r - 2), int(cy + r + 3)):
            for x in range(int(cx - r - 2), int(cx + r + 3)):
                if 0 <= x < W and 0 <= y < H:
                    d = math.hypot(x - cx, y - cy)
                    a = 1 - smooth(r - 1, r + 1, d)
                    if a > 0:
                        px[y * W + x] = over(px[y * W + x], (col[0], col[1], col[2], 210 * a))
    write_png(path, W, H, px)

plate(os.path.join(OUT, "T_UI_CmdBrushPlate.png"), False)
swash(os.path.join(OUT, "T_UI_CmdBrushSwash.png"))
print("ok")

"""Procedural PBR texture sets (tileable) for ELECTROVERSE.
Run:  python tools/make_textures.py
Writes albedo / normal / roughness PNGs to assets/textures/pbr."""
import os, numpy as np
from PIL import Image, ImageDraw
from concurrent.futures import ProcessPoolExecutor
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures", "pbr")


def noise(n, beta, seed, ax=1.0, ay=1.0):
    """Tileable 1/f^beta noise in 0..1; ax/ay stretch it along x or y."""
    r = np.random.default_rng(seed)
    fx, fy = np.meshgrid(np.fft.fftfreq(n) * n * ax, np.fft.fftfreq(n) * n * ay)
    f = np.sqrt(fx**2 + fy**2); f[0, 0] = 1
    s = np.fft.fft2(r.standard_normal((n, n))) / f**beta; s[0, 0] = 0
    v = np.real(np.fft.ifft2(s)); v = (v - v.mean()) / (v.std() * 6) + 0.5
    return np.clip(v, 0, 1)


def normal(h, k):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k; dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k
    v = np.stack([-dx, dy, np.ones_like(h)], -1); v /= np.linalg.norm(v, axis=-1, keepdims=True)
    return v * 0.5 + 0.5


def save(nm, alb, h, k, rough):
    f = lambda a: Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))
    f(alb).save(f"{ROOT}/{nm}_albedo.png"); f(normal(h, k)).save(f"{ROOT}/{nm}_normal.png"); f(rough).save(f"{ROOT}/{nm}_rough.png")


def mix(a, b, t):
    return np.array(a)[None, None] * (1 - t[..., None]) + np.array(b)[None, None] * t[..., None]


def grey(v):
    return np.repeat(v[..., None], 3, -1)


def scratches(n, count, seed, width=1):
    r = np.random.default_rng(seed); im = Image.new("L", (n, n)); d = ImageDraw.Draw(im)
    for _ in range(count):
        x, y, a, l = r.uniform(0, n), r.uniform(0, n), r.uniform(0, 6.28), r.uniform(10, 120)
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                d.line([x + ox, y + oy, x + ox + np.cos(a) * l, y + oy + np.sin(a) * l], fill=int(r.uniform(60, 200)), width=width)
    return np.asarray(im) / 255.0


def make(nm):
    n = 1024
    if nm == "wood":
        y = np.linspace(0, 1, n, endpoint=False)[:, None]; w = noise(n, 2.6, 1, 0.5, 1.0); w2 = noise(n, 1.2, 40, 0.06, 1.0)
        rings = 0.5 + 0.5 * np.sin(2 * np.pi * (y * 9 + (w - 0.5) * 3.2 + (w2 - 0.5) * 0.9)); fine = noise(n, 0.45, 2, 0.02, 1.0)
        t = np.clip(0.38 * rings + 0.9 * (fine - 0.25), 0, 1)
        save(nm, mix([.74, .58, .40], [.55, .39, .25], t) * (0.94 + 0.12 * grey(noise(n, 1.8, 3))), fine, 1.6, 0.42 + 0.25 * fine)
    elif nm == "laminate":
        a = noise(n, 0.4, 4); b = noise(n, 1.8, 5); s = scratches(n, 90, 5)
        save(nm, grey(0.90 + 0.06 * (a - .5) + 0.04 * (b - .5) - 0.04 * s), a, 0.35, 0.36 + 0.12 * b + 0.15 * s)
    elif nm == "plaster":
        a = noise(n, 1.0, 6); b = noise(n, 1.9, 7)
        save(nm, grey(0.95 + 0.05 * (a - .5) + 0.06 * (b - .5)), a, 3.0, 0.86 + 0.1 * a)
    elif nm == "vinyl":
        p = n // 4; a = noise(n, 0.7, 8); b = noise(n, 1.7, 9); r = np.random.default_rng(3).uniform(-1, 1, (4, 4))
        tone = np.kron(r, np.ones((p, p))); xx, yy = np.meshgrid(np.arange(n), np.arange(n))
        g = np.minimum(np.minimum(xx % p, p - 1 - xx % p), np.minimum(yy % p, p - 1 - yy % p)); seam = np.clip(1 - g / 1.6, 0, 1)
        speck = (noise(n, 0.1, 10) > 0.76) * 1.0
        c = mix([.60, .63, .65], [.52, .55, .58], b) + 0.018 * tone[..., None] + 0.05 * (grey(a) - .5) - 0.12 * grey(speck) * 0.5
        save(nm, c * (1 - 0.45 * grey(seam)), a * 0.12 - seam * 0.6, 1.6, 0.34 + 0.18 * b + 0.3 * seam + 0.1 * scratches(n, 120, 6))
    elif nm == "epoxy":
        a = noise(n, 1.9, 11); b = noise(n, 0.5, 12); s = scratches(n, 200, 7)
        save(nm, mix([.40, .44, .46], [.47, .50, .51], a) + 0.05 * (grey(b) - .5) - 0.05 * grey(s), a + 0.1 * b, 1.2, 0.22 + 0.28 * a + 0.25 * s)
    elif nm == "carpet":
        a = noise(n, 0.15, 13); b = noise(n, 1.5, 14); p = n // 2
        xx, yy = np.meshgrid(np.arange(n), np.arange(n)); chk = ((xx // p + yy // p) % 2) * 0.03
        save(nm, mix([.17, .22, .30], [.24, .30, .39], a) + grey(chk) + 0.04 * (grey(b) - .5), a, 6.0, 0.95 + 0 * a)
    elif nm == "ceiling":
        p = n // 2; xx, yy = np.meshgrid(np.arange(n), np.arange(n)); a = noise(n, 0.3, 15)
        g = np.minimum(np.minimum(xx % p, p - 1 - xx % p), np.minimum(yy % p, p - 1 - yy % p)); rail = np.clip((14 - g) / 3, 0, 1); lip = np.clip(1 - abs(g - 16) / 3, 0, 1)
        pits = (noise(n, 0.45, 16) > 0.71) * 1.0 * (1 - rail)
        save(nm, grey(0.90 - 0.28 * pits + 0.04 * rail - 0.35 * lip + 0.03 * (a - .5)), -pits * 0.5 + rail * 0.6, 2.5, 0.92 - 0.3 * rail)
    elif nm == "brushed":
        a = noise(n, 0.35, 17, 0.02, 1.0); b = noise(n, 1.6, 18)
        save(nm, grey(0.93 + 0.12 * (a - .5) + 0.05 * (b - .5)), a, 0.8, 0.75 + 0.45 * (a - .5) + 0.2 * b)
    elif nm == "powder":
        a = noise(512, 0.5, 19); b = noise(512, 1.8, 20)
        save(nm, grey(0.97 + 0.04 * (a - .5) + 0.03 * (b - .5)), a, 1.6, 0.9 + 0.2 * (b - .5))
    elif nm == "galvanized":
        m = 1024; r = np.random.default_rng(21); pts = r.uniform(0, m, (340, 2)); from scipy.spatial import cKDTree
        P = np.concatenate([pts + [i * m, j * m] for i in (-1, 0, 1) for j in (-1, 0, 1)]); xx, yy = np.meshgrid(np.arange(m), np.arange(m))
        idx = cKDTree(P).query(np.stack([xx, yy], -1).reshape(-1, 2))[1].reshape(m, m) % 340; t = r.uniform(0, 1, 340)[idx]
        save(nm, grey(0.80 + 0.2 * t + 0.05 * (noise(m, .5, 22) - .5)), t * 0.15, 0.6, 0.65 + 0.35 * t)
    elif nm == "concrete":
        a = noise(n, 1.4, 23); b = noise(n, 0.5, 24); pores = (noise(n, 0.7, 25) > 0.80) * 1.0
        save(nm, mix([.52, .52, .51], [.66, .65, .63], a) + 0.05 * (grey(b) - .5) - 0.15 * grey(pores), b * 0.4 - pores, 2.0, 0.82 + 0.14 * b)
    elif nm == "esd":
        a = noise(512, 0.2, 26); xx, yy = np.meshgrid(np.arange(512), np.arange(512)); line = ((xx % 128 < 2) | (yy % 128 < 2)) * 1.0
        save(nm, mix([.10, .27, .33], [.14, .34, .40], a) + 0.10 * grey(line), a, 1.5, 0.80 + 0.1 * a)
    elif nm == "fabric":
        m = 512; xx, yy = np.meshgrid(np.arange(m), np.arange(m)); h = 0.5 + 0.25 * np.sin(xx * 2 * np.pi / 8) * np.where((yy // 8) % 2, 1, -1) + 0.25 * np.sin(yy * 2 * np.pi / 8)
        save(nm, grey(0.8 + 0.25 * (h - .5) + 0.15 * (noise(m, .4, 27) - .5)), h, 2.0, 0.95 + 0 * h)
    elif nm == "hazard":
        m = 256; xx, yy = np.meshgrid(np.arange(m), np.arange(m)); t = ((xx + yy) % m < m // 2) * 1.0; a = noise(m, .8, 28)
        save(nm, mix([.05, .05, .05], [.92, .70, .02], t) * (0.9 + 0.2 * grey(a)), a, 0.5, 0.55 + 0.2 * a)


NAMES = ["wood", "laminate", "plaster", "vinyl", "epoxy", "carpet", "ceiling", "brushed", "powder", "galvanized", "concrete", "esd", "fabric", "hazard"]
if __name__ == "__main__":
    os.makedirs(ROOT, exist_ok=True)
    with ProcessPoolExecutor(6) as ex:
        list(ex.map(make, NAMES))
    print("textures:", len(os.listdir(ROOT)))

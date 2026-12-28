import numpy as np
F = np.float32

def ln(v): return np.sqrt((v * v).sum(-1))
def ell(q, r):
    """q already relative to the centre, in the ellipsoid's axes."""
    r = np.asarray(r, F); k0 = ln(q / r); k1 = ln(q / (r * r))
    return k0 * (k0 - 1) / np.maximum(k1, 1e-6)
def cap(q, a, b, ra, rb):
    a, b = np.asarray(a, F), np.asarray(b, F); ab = b - a
    t = np.clip(((q - a) @ ab) / (ab @ ab), 0, 1)
    return ln(q - a - t[:, None] * ab) - (ra + (rb - ra) * t)
def box(q, h, r=0.0):
    d = np.abs(q) - (np.asarray(h, F) - r)
    return ln(np.maximum(d, 0)) + np.minimum(d.max(-1), 0) - r
def smin(a, b, k):
    h = np.maximum(k - np.abs(a - b), 0) / k
    return np.minimum(a, b) - h * h * k * 0.25
def smax(a, b, k): return -smin(-a, -b, k)
def many(ds, k):
    d = ds[0]
    for e in ds[1:]: d = smin(d, e, k)
    return d
def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def bump(x, w): return np.exp(-(x / w) ** 2)

def _h(ix, iy, iz):
    n = (ix * 374761393 + iy * 668265263 + iz * 1274126177) & 0xffffffff
    n = ((n ^ (n >> 13)) * 1274126177) & 0xffffffff
    return ((n ^ (n >> 16)) & 0xffff).astype(F) / 65535
def noise(p):
    i = np.floor(p).astype(np.int64); f = (p - i).astype(F); f = f * f * f * (f * (f * 6 - 15) + 10); r = 0
    for x in (0, 1):
        for y in (0, 1):
            for z in (0, 1):
                w = (f[:, 0] if x else 1 - f[:, 0]) * (f[:, 1] if y else 1 - f[:, 1]) * (f[:, 2] if z else 1 - f[:, 2])
                r = r + w * _h(i[:, 0] + x, i[:, 1] + y, i[:, 2] + z)
    return r
def fbm(p, o=4): 
    return sum(noise(p * 2 ** i + 17.3 * i) * 0.5 ** (i + 1) for i in range(o)) / (1 - 0.5 ** o)

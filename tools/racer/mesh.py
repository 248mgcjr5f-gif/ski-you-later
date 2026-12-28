import numpy as np, sys
from skimage.measure import marching_cubes
from sdf import *
def polygonise(f, lo, hi, h):
    lo, hi = np.asarray(lo, F), np.asarray(hi, F); n = np.ceil((hi - lo) / h).astype(int) + 1
    # Coarse pass first, so only cells near the surface are evaluated finely.
    vol = np.full(n, 1.0, F); s = 6
    ax = [lo[i] + np.arange(0, n[i] + s, s) * h for i in range(3)]
    g = np.stack(np.meshgrid(*ax, indexing='ij'), -1); c = f(g.reshape(-1, 3).astype(F)).reshape(g.shape[:3])
    near = np.abs(c) < s * h * 1.9; from scipy.ndimage import binary_dilation, zoom
    big = np.repeat(np.repeat(np.repeat(binary_dilation(near), s, 0), s, 1), s, 2)[:n[0], :n[1], :n[2]]
    sg = np.repeat(np.repeat(np.repeat(c, s, 0), s, 1), s, 2)[:n[0], :n[1], :n[2]]; vol[:] = sg
    idx = np.argwhere(big)
    for i in range(0, len(idx), 400000):
        j = idx[i:i + 400000]; vol[j[:, 0], j[:, 1], j[:, 2]] = f(lo + j.astype(F) * F(h))
    v, t, _, _ = marching_cubes(vol, 0.0); return (v * h + lo).astype(F), t.astype(np.int64)
def grad(f, p, e=0.0015):
    k = np.array([[1, -1, -1], [-1, -1, 1], [-1, 1, -1], [1, 1, 1]], F); g = 0
    for d in k: g = g + d[None] * f(p + d * F(e))[:, None]
    return g / np.maximum(ln(g), 1e-9)[:, None]

"""Grows the far mountains: rock is pushed up while water cuts it away, the way
real ranges get their ridges and gullies. Makes one tile of 8192 metres.

    pip install numpy numba scipy pillow
    python make_mountains.py <project folder> [size]

assets/tex/mountain_height.png  height, 0..1, in red (coarse) and green (fine)
assets/tex/mountain_detail.png  what the mesh is too coarse for: slope along x
                                and z (red, green), openness to the sky (blue),
                                gullies where water and snow gather (alpha)
"""
import sys
import numpy as np
from numba import njit
from PIL import Image
from scipy import ndimage

project = sys.argv[1]
N = int(sys.argv[2]) if len(sys.argv) > 2 else 1024
TILE = 8192.0
CELL = TILE / N
rng = np.random.default_rng(12)


def noise(lowest, power, size=N):
    """Tiling noise, -1..1 or so. lowest: waves per tile of the largest shape."""
    f = np.hypot(np.fft.fftfreq(size)[:, None] * size, np.fft.fftfreq(size)[None, :] * size)
    amp = np.where(f >= lowest, 1.0 / np.maximum(f, 1.0) ** power, 0.0)
    z = np.fft.ifft2(np.fft.fft2(rng.standard_normal((size, size))) * amp).real
    return z / np.abs(z).max()


@njit(cache=False)
def drain(z, outlet):
    """For each cell the neighbour it drains to, with pits filled, and the cells
    from low to high (priority flood)."""
    n = z.shape[0]
    total = n * n
    flat = z.ravel()
    to = np.full(total, -1, np.int64)
    done = np.zeros(total, np.uint8)
    order = np.empty(total, np.int64)
    heap_h = np.empty(total + 1)
    heap_i = np.empty(total + 1, np.int64)
    size = 0

    for i in range(total):
        if outlet.ravel()[i]:
            done[i] = 1
            to[i] = i
            k = size
            size += 1
            heap_h[k] = flat[i]; heap_i[k] = i
            while k > 0:
                p = (k - 1) // 2
                if heap_h[k] >= heap_h[p]:
                    break
                heap_h[k], heap_h[p] = heap_h[p], heap_h[k]
                heap_i[k], heap_i[p] = heap_i[p], heap_i[k]
                k = p
    count = 0
    while size > 0:
        h = heap_h[0]; i = heap_i[0]
        size -= 1
        heap_h[0] = heap_h[size]; heap_i[0] = heap_i[size]
        k = 0
        while True:
            c = 2 * k + 1
            if c >= size:
                break
            if c + 1 < size and heap_h[c + 1] < heap_h[c]:
                c += 1
            if heap_h[k] <= heap_h[c]:
                break
            heap_h[k], heap_h[c] = heap_h[c], heap_h[k]
            heap_i[k], heap_i[c] = heap_i[c], heap_i[k]
            k = c
        order[count] = i
        count += 1
        y = i // n; x = i % n
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                j = ((y + dy) % n) * n + (x + dx) % n
                if done[j]:
                    continue
                done[j] = 1
                to[j] = i
                k = size
                size += 1
                heap_h[k] = max(flat[j], h + 1e-4); heap_i[k] = j
                while k > 0:
                    p = (k - 1) // 2
                    if heap_h[k] >= heap_h[p]:
                        break
                    heap_h[k], heap_h[p] = heap_h[p], heap_h[k]
                    heap_i[k], heap_i[p] = heap_i[p], heap_i[k]
                    k = p
    return to, order


@njit(cache=False)
def carve(z, to, order, uplift, strength, cell, steepest, dt):
    """One step of uplift and stream-power erosion, solved from low to high."""
    n = z.shape[0]
    flat = z.ravel()
    lift = uplift.ravel()
    hard = strength.ravel()
    worn = steepest.ravel()
    area = np.full(n * n, cell * cell)
    for k in range(n * n - 1, -1, -1):
        i = order[k]
        if to[i] != i:
            area[to[i]] += area[i]
    for k in range(n * n):
        i = order[k]
        j = to[i]
        if j == i:
            continue
        ax = abs(i % n - j % n); ay = abs(i // n - j // n)
        far = cell * (1.41421 if ax != 0 and ay != 0 else 1.0)
        f = hard[i] * dt * area[i] ** 0.45 / far
        h = (flat[i] + lift[i] * dt + f * flat[j]) / (1.0 + f)
        # Rock steeper than this breaks off.
        flat[i] = min(h, flat[j] + worn[i] * far)
    return area.reshape(n, n)


def grow():
    size = N // 4
    massif = noise(1.5, 2.2, size)
    z = np.maximum(massif * 200, 0) + noise(3, 1.6, size) * 40
    while True:
        cell = TILE / size
        zoom = size // (N // 4)
        big = ndimage.zoom(massif, zoom, order=1, mode="grid-wrap", grid_mode=True)
        uplift = np.clip(0.55 + big * 1.1, 0.0, 1.4)
        outlet = big < np.quantile(big, 0.10)
        rock = 1.0 + 0.55 * noise(6, 1.2, size)
        steep = 1.25 + 0.75 * noise(10, 1.0, size)
        steps = {1: 260, 2: 90, 4: 45}.get(zoom, 25)
        for step in range(steps):
            z += rng.standard_normal(z.shape) * 0.4
            to, order = drain(z, outlet)
            # Rubble makes the feet gentler than the summits.
            worn = steep * np.clip(0.5 + z / 900.0, 0.5, 1.15)
            area = carve(z, to, order, uplift, 0.0058 * rock, cell, worn, 12.0)
            soft = ndimage.gaussian_filter(z, 0.7 , mode="wrap")
            z += (soft - z) * 0.12
        print(size, "height", z.min().round(), z.max().round(), flush=True)
        if size == N:
            return z, area
        z = ndimage.zoom(z, 2, order=1, mode="grid-wrap", grid_mode=True)
        size *= 2


def openness(z):
    """How much of the sky a spot sees, 0..1."""
    seen = np.zeros_like(z)
    for turn in range(16):
        a = turn * np.pi / 8
        horizon = np.zeros_like(z)
        for far in (1, 2, 4, 7, 12, 20, 34):
            dy, dx = round(np.sin(a) * far), round(np.cos(a) * far)
            horizon = np.maximum(horizon, (np.roll(z, (-dy, -dx), (0, 1)) - z) / (np.hypot(dx, dy) * CELL))
        seen += 1.0 / (1.0 + horizon ** 2)
    return seen / 16


z, area = grow()
# Water could only run in eight directions. Bend everything a little, so that
# no two gullies stay parallel by accident.
y, x = np.mgrid[0:N, 0:N].astype(float)
bend = [y + noise(9, 1.5) * 70 / CELL + noise(40, 2.2) * 22 / CELL, x + noise(9, 1.5) * 70 / CELL + noise(40, 2.2) * 22 / CELL]
z = ndimage.map_coordinates(z, bend, order=1, mode="grid-wrap")
area = ndimage.map_coordinates(area, bend, order=1, mode="grid-wrap")
z -= z.min()
top = z.max()
fine = z / top
code = np.round(fine * 65535).astype(np.uint32)
Image.fromarray(np.dstack([code >> 8, code & 255, code * 0]).astype(np.uint8)).save(f"{project}/assets/tex/mountain_height.png", optimize=True)
smooth = ndimage.gaussian_filter(z, 26.0 / CELL, mode="wrap")
rest = z - smooth
gx = (np.roll(rest, -1, 1) - np.roll(rest, 1, 1)) / (2 * CELL)
gz = (np.roll(rest, -1, 0) - np.roll(rest, 1, 0)) / (2 * CELL)
sky = openness(z)
sky = np.clip((sky - 0.45) / 0.5, 0, 1)
gully = np.clip((np.log10(ndimage.gaussian_filter(area, 0.8, mode="wrap")) - 2.6) / 2.4, 0, 1)
planes = [np.clip(gx / 3 + 0.5, 0, 1), np.clip(gz / 3 + 0.5, 0, 1), sky, 0.25 + 0.75 * gully]
Image.fromarray(np.dstack([np.round(p * 255).astype(np.uint8) for p in planes])).save(f"{project}/assets/tex/mountain_detail.png", optimize=True)
print("top", top, "slope p50/p95", np.percentile(np.hypot(*np.gradient(z, CELL)), [50, 95]))

# A look from above, lit from the north-west.
dy, dx = np.gradient(z, CELL)
n = np.dstack([-dx, -dy, np.ones_like(z)])
n /= np.linalg.norm(n, axis=2, keepdims=True)
light = np.clip(n @ (np.array([-0.6, -0.6, 0.55]) / np.linalg.norm([0.6, 0.6, 0.55])), 0, 1)
Image.fromarray(np.uint8(light * sky ** 0.5 * 255)).save("/tmp/mountains_above.png")

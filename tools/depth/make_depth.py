"""Makes every depth map in assets/tex and assets/skier. White is high, black is deep.

    pip install numpy pillow scipy
    python make_depth.py <folder with the Poly Haven maps> <project folder>

The folder holds the 1k "Displacement" PNGs of Snow 02, Rock Face 03 and Cliff
Side, saved as snow_02.png, rock_face_03.png and cliff_side.png.
"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage

source, project = sys.argv[1], sys.argv[2]
rng = np.random.default_rng(7)


def level(h, low=0.5, high=99.5):
    a, b = np.percentile(h, [low, high])
    return np.clip((h - a) / (b - a), 0, 1)


def save(path, *channels):
    planes = [np.round(c * 255).astype(np.uint8) for c in channels]
    Image.fromarray(np.dstack(planes) if len(planes) > 1 else planes[0]).save(f"{project}/{path}")
    print(path, planes[0].shape)


def read(path):
    return np.asarray(Image.open(path)).astype(np.float64)


def noise(size, stretch=(1.0, 1.0), power=1.5):
    """Tiling noise, 0..1. stretch pulls it out along y and x."""
    fy = np.fft.fftfreq(size)[:, None] * size * stretch[0]
    fx = np.fft.fftfreq(size)[None, :] * size * stretch[1]
    f = np.hypot(fy, fx)
    f[0, 0] = 1
    spectrum = np.fft.fft2(rng.standard_normal((size, size))) / f ** power
    spectrum[0, 0] = 0
    return level(np.fft.ifft2(spectrum).real, 1, 99)


def from_normals(nx, ny, blur):
    """Height from a normal map: the surface whose slopes fit best."""
    h, w = nx.shape
    fx = 2j * np.pi * np.fft.fftfreq(w)[None, :]
    fy = 2j * np.pi * np.fft.fftfreq(h)[:, None]
    under = (np.abs(fx) ** 2 + np.abs(fy) ** 2)
    under[0, 0] = 1
    spectrum = (np.conj(fx) * np.fft.fft2(-nx) + np.conj(fy) * np.fft.fft2(ny)) / under
    spectrum[0, 0] = 0
    z = np.fft.ifft2(spectrum).real
    return z - ndimage.gaussian_filter(z, blur)  # Only the relief, not the large shape.


# --- Ground: the depth maps that belong to the photographed snow and rock ----
snow = read(f"{source}/snow_02.png")
rock, strata = read(f"{source}/rock_face_03.png"), read(f"{source}/cliff_side.png")
save("assets/tex/ground_depth.png", level(snow[..., 0] if snow.ndim > 2 else snow), level(rock), level(strata))

# --- Buildings: boards, masonry and shingles. One tile is 2 x 2 metres --------
N = 1024
y, x = np.mgrid[0:N, 0:N] / N
BOARDS = 9
row = np.floor(y * BOARDS).astype(int)
across = y * BOARDS % 1
round_edge = np.clip(np.minimum(across, 1 - across) / 0.07, 0, 1) ** 0.5
grain = noise(N, (1.0, 14.0), 1.1)
set_back = rng.random(BOARDS)[row]
cut = (x + rng.random(BOARDS)[row]) % 1
joint = np.clip(np.minimum(cut, 1 - cut) / 0.004, 0, 1)
boards = (0.62 + 0.16 * set_back + 0.22 * grain) * round_edge * joint

COURSES = 6
row = np.floor(y * COURSES).astype(int)
wobble = (noise(N, power=1.8) - 0.5) * 0.05
stone = np.zeros((N, N))
for r in range(COURSES):
    cuts = (np.arange(5) + rng.uniform(-0.25, 0.25, 5)) / 5 + (r % 2) * 0.1
    here = row == r
    u = (x + wobble)[here] % 1
    v = np.clip((y * COURSES % 1)[here] + wobble[here] * 1.5, 0, 1)
    gap = np.min([np.abs((u - c + 0.5) % 1 - 0.5) for c in cuts], axis=0)
    which = np.sum([u > c % 1 for c in cuts], axis=0) % 5
    edge = np.minimum(gap * COURSES, np.minimum(v, 1 - v))
    stone[here] = np.clip(edge / 0.16, 0, 1) ** 0.55 * (0.62 + 0.24 * rng.random(5)[which])
stone += 0.16 * noise(N, power=1.2) * (stone > 0.05)

ROWS, SHINGLES = 10, 9
row = np.floor(y * ROWS).astype(int)
down = y * ROWS % 1
u = (x * SHINGLES + (row % 2) * 0.5) % SHINGLES
side = u % 1
slot = np.clip(np.minimum(side, 1 - side) / 0.05, 0, 1)
lift = rng.random((ROWS, SHINGLES))[row, u.astype(int)]
shingles = (0.25 + 0.55 * down + 0.12 * lift + 0.08 * grain) * (0.35 + 0.65 * slot)
half = lambda h: ndimage.zoom(level(h, 0, 100), 0.5, order=1)
save("assets/tex/building_depth.png", half(boards), half(stone), half(shingles))

# --- Firs: a round crown, with the branches from the normal map on top -------
colour = Image.open(f"{project}/assets/tex/fir.png").convert("RGBA").resize((1020, 1024), Image.LANCZOS)
colour = np.asarray(colour).astype(np.float64) / 255
normal = read(f"{project}/assets/tex/fir_normal.png") / 127.5 - 1
alpha = colour[..., 3]
fir = np.zeros_like(alpha)
for top in range(0, 1024, 512):
    for left in range(0, 1020, 340):
        cell = (slice(top, top + 512), slice(left, left + 340))
        solid = alpha[cell] > 0.4
        dist = np.abs(np.arange(340) - 169.5)[None, :] / 170
        reach = np.where(solid, dist, 0).max(axis=1)
        reach = ndimage.gaussian_filter1d(ndimage.maximum_filter1d(reach, 25), 9)[:, None] + 1e-3
        crown = np.sqrt(np.clip(1 - (dist / reach) ** 2, 0, 1)) * reach
        branches = from_normals(normal[cell][..., 0] * solid, normal[cell][..., 1] * solid, 9)
        fir[cell] = level(0.7 * crown / max(crown.max(), 1e-3) + 0.5 * (level(branches, 2, 98) - 0.5), 0, 100)
save("assets/tex/fir_depth.png", fir)

# --- Racer: folds, seams, buckles and skin, from the sculpted normal maps ----
skin = []
for name in ("suit", "gear"):
    m = read(f"{project}/assets/skier/{name}_normal.png")[..., :2] / 127.5 - 1
    z = from_normals(m[..., 0], m[..., 1], 14)
    size = np.percentile(np.abs(z), 99.3)
    skin.append(ndimage.zoom(np.clip(z / size * 0.5 + 0.5, 0, 1), 0.5, order=1))
save("assets/skier/racer_depth.png", skin[0], skin[1], np.full_like(skin[0], 0.5))

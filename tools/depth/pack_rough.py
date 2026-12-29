"""Puts the roughness of the photographed rock in the alpha channel of its texture.

    pip install numpy pillow
    python pack_rough.py <folder with the Poly Haven maps> <project folder>

The folder holds the 1k "Rough" PNGs of Rock Face 03 and Cliff Side, saved as
rock_face_03.png and cliff_side.png. Black is polished, white is dull.
"""
import sys
import numpy as np
from PIL import Image

source, project = sys.argv[1], sys.argv[2]
for name, texture in {"rock_face_03": "rock", "cliff_side": "strata"}.items():
    rough = np.asarray(Image.open(f"{source}/{name}.png")).astype(np.float64)
    rough = rough[..., 0] if rough.ndim > 2 else rough
    a, b = np.percentile(rough, [1, 99])
    rough = np.clip((rough - a) / (b - a), 0, 1)
    path = f"{project}/assets/tex/{texture}.png"
    picture = Image.open(path).convert("RGB")
    # From 0.25 up: Godot's import throws away the colour where alpha is 0.
    alpha = Image.fromarray(np.round(64 + rough * 191).astype(np.uint8)).resize(picture.size, Image.LANCZOS)
    picture.putalpha(alpha)
    picture.save(path, optimize=True)
    print(path, picture.size)

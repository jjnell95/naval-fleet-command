"""Build the observer's seamless cloud noise. No weather or mission state is stored here."""

from pathlib import Path

import numpy as np
from PIL import Image


ROOT = Path(__file__).resolve().parents[2]
EDGE = 512


def smooth_noise(random, count):
    # Interpolate a periodic lattice. Sampling at pixel centres puts exactly
    # one sample interval between the last texel and the wrapped first texel.
    axis = (np.arange(EDGE) + 0.5) * count / EDGE
    left = np.floor(axis).astype(int)
    right = (left + 1) % count
    w = axis - left
    blend = w * w * (3.0 - 2.0 * w)
    centres = random.uniform(-1.0, 1.0, (count, count))
    rows = centres[:, left] * (1.0 - blend) + centres[:, right] * blend
    return rows[left] * (1.0 - blend[:, None]) + rows[right] * blend[:, None]


def puffs(random, count):
    # Distance to the nearest scattered centre. Bin the centres so the cost
    # is independent of their number, even for the finest cloud edges.
    pos = (np.arange(EDGE) + 0.5) * count / EDGE
    step = np.floor(pos).astype(int)
    centres = random.uniform(0.10, 0.90, (count, count, 2))
    dist = np.ones((EDGE, EDGE))
    for y in (-1, 0, 1):
        for x in (-1, 0, 1):
            cx = step + x
            cy = step + y
            site = centres[(cy % count)[:, None], cx % count]
            dx = site[:, :, 0] + (cx - pos)
            dy = site[:, :, 1] + (cy - pos)[:, None]
            dist = np.minimum(dist, dx * dx + dy * dy)
    return 1.0 - np.sqrt(dist)


def channel(values):
    z = (values - values.mean()) / values.std()
    return np.clip(np.rint(127.5 + z * 44.0), 0, 255).astype(np.uint8)


def main():
    rng = np.random.Generator(np.random.PCG64(41023))
    banks = sum(0.60**i * smooth_noise(rng, 7 << i) for i in range(6))
    billows = sum(0.56**i * puffs(rng, 13 << i) for i in range(5))
    fringe = sum(0.76**i * smooth_noise(rng, 23 << i) for i in range(5))
    rgb = np.stack([channel(layer) for layer in (banks, billows, fringe)], axis=-1)
    Image.fromarray(rgb).save(ROOT / "assets/ui/cloud_field.png", compress_level=9)


if __name__ == "__main__":
    main()

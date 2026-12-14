#!/usr/bin/env python3
"""Bake soft contact shading for ship models in their normalised glTF frame.

Run from the project root with numpy, scipy, trimesh and Pillow. With no
arguments all surface and submarine models are baked. Pass one or more
platform IDs to update individual hulls, or --check to verify the images.
The generator reads only the game's meshes. It never changes them.
"""
import argparse
import math
from pathlib import Path
import re

import numpy as np
from PIL import Image
from scipy import ndimage
import trimesh


ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/observer/shade"
# A sheet of 12 rows of eight horizontal slices. Leave five empty voxels
# at each end and limit both dimensions to less than 4096 pixels.
SLICES = 96
COLUMNS = 8
PADDING = 5


def ships():
    for path in sorted((ROOT / "data/platforms").rglob("*.tres")):
        text = path.read_text(encoding="utf-8")
        if re.search(r'^domain = "(?:surface|subsurface)"$', text, re.M):
            yield re.search(r'^id = "([^"]+)"$', text, re.M)[1]


def coverage(mesh, size, scale):
    """Distribute triangle area in a centred grid. Thin edges keep partial cover."""
    area = mesh.area_faces * scale ** 2
    triangles = mesh.triangles * scale + size / 2
    # A deterministic, uniform sequence within each triangle. Use the square
    # root of the first coordinate to compensate for the narrowing face.
    count = np.ceil(area * 12).astype(int).clip(1)
    face = np.repeat(np.arange(len(count)), count)
    index = np.arange(len(face)) - np.repeat(np.cumsum(count) - count, count)
    t = np.sqrt((index + .5) / count[face])
    v = t * np.mod(.5 + index * 0.6180339887498949, 1.)
    point = (t - v)[:, None] * triangles[face, 1]
    point += v[:, None] * triangles[face, 2]
    point += (1. - t)[:, None] * triangles[face, 0]
    voxels = np.ravel_multi_index(point.astype(int).T, size)
    mass = np.bincount(voxels, weights=(area / count)[face], minlength=np.prod(size))
    return mass.reshape(size).astype(np.float32)


def field(key):
    path = ROOT / "assets/models" / (key + ".glb")
    mesh = trimesh.load_scene(path, process=False).to_geometry()
    span = mesh.extents
    if not np.allclose(mesh.bounds[1] + mesh.bounds[0], 0., atol=.0001) or abs(span[0] - 10) > .0001:
        raise ValueError(f"{key} must be centred with length 10")
    # Short, high vessels need larger voxels. The shader can recover the
    # scale from the width of a slice without a separate calibration file.
    scale = int(min(32, (SLICES - 2 * PADDING) / span[1], 75 / span[2]))
    size = np.array([scale * 10 + 2 * PADDING, SLICES, 2 * (math.ceil(span[2] * scale * .5) + PADDING)])
    surface = coverage(mesh, size, scale)
    # Blend local and wider cover. Fill closed volumes without letting
    # narrow rails cast the same shadows as solid walls.
    solid = ndimage.binary_fill_holes(surface >= .26)
    density = np.minimum(surface, 1.)
    density[solid & (surface < .26)] = 1.
    near = ndimage.gaussian_filter(density, 1.45)
    wide = ndimage.gaussian_filter(density, 3.8)
    light_loss = .62 * near + .38 * wide
    return np.clip((light_loss - .10) * 1.65, 0., 1.)


def sheet(key):
    loss = field(key)
    x, y, z = loss.shape
    data = (np.rint(loss * 31) * 8).astype("uint8").transpose(1, 2, 0)
    pages = data.reshape(y // COLUMNS, COLUMNS, z, x)
    return Image.fromarray(pages.transpose(0, 2, 1, 3).reshape(-1, x * COLUMNS))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ids", nargs="*")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    allowed = set(ships())
    if unknown := set(args.ids) - allowed:
        parser.error("Unknown hulls " + ", ".join(sorted(unknown)))
    keys = args.ids or sorted(allowed)
    if not args.check:
        OUT.mkdir(parents=True, exist_ok=True)
    failures = []
    for key in keys:
        image = sheet(key)
        path = OUT / f"{key}_shade.png"
        if args.check:
            if not path.exists() or not np.array_equal(image, Image.open(path)):
                failures.append(key)
        else:
            image.save(path, compress_level=9)
        print(f"{key}  {image.width} x {image.height}", flush=True)
    if failures:
        raise SystemExit("Missing or stale shading for " + ", ".join(failures))
    print(f"{len(keys)} hulls {'checked' if args.check else 'baked'}")


if __name__ == "__main__":
    main()

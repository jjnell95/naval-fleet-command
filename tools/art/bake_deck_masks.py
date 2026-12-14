#!/usr/bin/env python3
"""Cut landing surface masks from the original ship meshes.

One greyscale texture per deck, centred on the model's deck origin at four
pixels per metre. Baked only when updating the art. The observer uses this
to stop a parked aircraft's soft shadow reaching beyond the deck edge.
"""
import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
import trimesh


ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/observer/decks"
DENSITY = 4
SAMPLES = 4


def footprint(key, data):
    deck = data.get("helipad") or data["deck_origin"] + [data["deck_scale"]]
    model = trimesh.load_scene(ROOT / f"assets/models/{key}.glb", process=False)
    # All the flight deck surfaces are horizontal in this frame. Exclude
    # the underside and ramps, and allow for slightly raised paint.
    faces = []
    for mesh in model.geometry.values():
        if mesh.visual.material.name != "flight_deck":
            continue
        points = (mesh.triangles - deck[:3]) / deck[3]
        top = (mesh.face_normals[:, 1] > .94) & (np.max(abs(points[:, :, 1]), axis=1) < .38)
        faces.extend(points[top][:, :, (0, 2)])
    if not faces:
        raise ValueError(f"No landing surface on {key}")
    plan = np.asarray(faces) * DENSITY
    centre = np.ceil(np.max(abs(plan), axis=(0, 1))).astype(int) + 5
    image = Image.new("L", tuple(2 * centre * SAMPLES), 0)
    draw = ImageDraw.Draw(image)
    for triangle in (plan + centre) * SAMPLES:
        draw.polygon(triangle.flatten().tolist(), fill=255)
    # Trim the outside edge a fraction before blending down to the final
    # size. Leave a black margin so clamping outside the sheet is safe.
    image = image.filter(ImageFilter.MinFilter(7))
    return image.resize(tuple(2 * centre), Image.Resampling.BOX)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    data = json.loads((ROOT / "tools/art/render_manifest.json").read_text())
    ids = [key for key, item in data.items() if "helipad" in item or "deck_origin" in item]
    if not args.check:
        OUT.mkdir(parents=True, exist_ok=True)
    for key in sorted(ids):
        image = footprint(key, data[key])
        path = OUT / f"{key}_deck_mask.png"
        if args.check:
            if not path.exists() or not np.array_equal(image, Image.open(path)):
                raise SystemExit("Missing or stale deck mask for " + key)
        else:
            image.save(path, compress_level=9)
    print(f"{len(ids)} decks {'checked' if args.check else 'baked'}")


if __name__ == "__main__":
    main()

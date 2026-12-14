#!/usr/bin/env python3
"""Check that each transport's engine nacelles touch the wing or vertical fin.

Run with the same numpy and trimesh environment as build_models.py. The
exporter merges surfaces by material, so test the original parts here.
"""
import numpy as np

from build_models import BUILDERS, Model, platform_specs

# Number of engines mounted beneath wings, number mounted directly in the fin.
AIRCRAFT = {
    "usaf_c17a": (4, 0), "usaf_c5m": (4, 0), "usaf_kc46a": (2, 0),
    "usaf_kc135r": (4, 0), "usn_c40a": (2, 0), "cw90_c141b": (4, 0),
    "cw90_kc10a": (2, 1),
}


def _edges_cross(first, second):
    """Vectorized segment/triangle intersection, including the end points."""
    left = first.verts[first.triangles()[0]]
    right = second.verts[second.triangles()[0]]
    edges = np.stack([left, np.roll(left, 1, axis=1)], axis=2).reshape(-1, 2, 3)
    origin = edges[:, None, 0, :]
    direction = edges[:, None, 1, :] - origin
    start = right[:, 0, :]
    ab, ac = right[:, 1, :] - start, right[:, 2, :] - start

    def dot(a, b):
        return np.einsum("...i,...i->...", a, b)

    h = np.cross(direction, ac)
    det = dot(ab, h)
    nonparallel = np.abs(det) > 1e-11
    scale = np.where(nonparallel, det, 1.)
    s = origin - start
    q = np.cross(s, ab)
    u, v = dot(h, s) / scale, dot(direction, q) / scale
    t = dot(ac, q) / scale
    return np.any(nonparallel & (u >= 0) & (v >= 0) & (u+v <= 1) & (t >= 0) & (t <= 1))


def touches(first, second):
    lo, hi = first.bounds()
    other_lo, other_hi = second.bounds()
    if np.any(lo > other_hi) or np.any(other_lo > hi):
        return False
    return _edges_cross(first, second) or _edges_cross(second, first)


def inspect(model, wing_count, tail_count):
    mounts = model.named("pylon")
    engines = model.named("fan cowling")
    wings = model.named("wing") + model.named("low wing")
    if len(mounts) != wing_count or len(engines) != wing_count + tail_count:
        yield "wrong number of engines or mounting points"
    for n, mount in enumerate(mounts, 1):
        if not any(touches(mount, wing) for wing in wings):
            yield f"pylon {n} misses the wing"
        if sum(touches(mount, pod) for pod in engines) != 1:
            yield f"pylon {n} must meet exactly one engine"
    for n, engine in enumerate(engines, 1):
        if tail_count and any(touches(fin, engine) for fin in model.named("fin")):
            tail_count -= 1
        elif sum(touches(engine, mount) for mount in mounts) != 1:
            yield f"engine {n} has no unique mounting"
    if tail_count:
        yield "tail engine misses the fin"


def main():
    specs = platform_specs()
    problems = []
    for key, counts in AIRCRAFT.items():
        model = Model("naval_paint")
        BUILDERS[key](model, specs[key])
        problems.extend(f"{key}: {item}" for item in inspect(model, *counts))
    if problems:
        raise SystemExit("\n".join(problems))
    print(f"Checked {sum(map(sum, AIRCRAFT.values()))} engines on {len(AIRCRAFT)} airframes.")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Check engine mounts and the moving landing gear of aircraft.

Run with the same numpy and trimesh environment as build_models.py. The
exporter merges surfaces by material, so test the original parts here.
"""
import numpy as np

from build_models import BUILDERS, Model, platform_specs

# Number of engines mounted beneath wings, number mounted directly in the fin.
AIRCRAFT = {
    "usaf_aew_e3": (4, 0),
    "usaf_c17a": (4, 0), "usaf_c5m": (4, 0), "usaf_kc46a": (2, 0),
    "usaf_kc135r": (4, 0), "usn_c40a": (2, 0), "cw90_c141b": (4, 0),
    "cw90_kc10a": (2, 1),
}


# Twinjets supported by mounts on the sides of the cabin.
AFT_ENGINES = {"cw90_c9a", "cw90_c9b", "usaf_c37a", "usn_c37b"}

# Number of tyres on the nose, then on each main assembly (sorted).
WHEELS = {
    "usn_uav_mq25": (2, 1, 1), "usn_uav_mq4c": (1, 2, 2), "rfn_uav_orion": (1, 1, 1),
    "usaf_aew_e3": (2, 4, 4), "usaf_fighter_f15ex": (1, 1, 1), "usaf_fighter_f35a": (1, 1, 1),
    **{sid: (2, 2, 2) for sid in AFT_ENGINES},
    "usaf_c5m": (4, 6, 6, 6, 6), "usaf_c17a": (2, 3, 3, 3, 3),
    "usaf_kc46a": (2, 4, 4), "usaf_kc135r": (2, 4, 4), "cw90_c141b": (2, 4, 4),
    "cw90_kc10a": (2, 2, 4, 4), "usn_transport_c2a": (2, 1, 1),
    "usaf_lc130h": (2, 2, 2), "usn_c40a": (2, 2, 2), "usaf_hc130j": (2, 2, 2),
    "usmc_kc130j": (2, 2, 2), "usaf_c130j30": (2, 2, 2), "uscg_hc130j": (2, 2, 2),
    "cw90_c130h": (2, 2, 2), "uscg_c27j": (2, 2, 2), "uscg_hc144b": (2, 2, 2),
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


def inspect_fuselage_mounts(model):
    mounts = model.named("fuselage mount")
    pods = model.named("fan cowling")
    if len(mounts) != 2 or len(pods) != 2:
        yield "expected two engine pods on the aft cabin"
    for i, part in enumerate(mounts, 1):
        if not any(touches(part, cabin) for cabin in model.named("cabin")):
            yield f"mount {i} misses the cabin"
        if sum(touches(part, pod) for pod in pods) != 1:
            yield f"mount {i} must support one pod"
    for i, pod in enumerate(pods, 1):
        if sum(touches(part, pod) for part in mounts) != 1:
            yield f"pod {i} needs its own mount"


def inspect_gear(model, wanted):
    tyres = model.named("tyre")
    fixed = [p for p in model.parts if p.pivot is None]
    nose, main = [], []
    for name in model.pivots:
        if not name.startswith("LandingGearPivot"):
            continue
        group = [p for p in model.parts if p.pivot == name]
        count = sum(p.name == "tyre" for p in group)
        (nose if name.startswith("LandingGearPivotNose") else main).append(count)
        if sum(p.name == "wheel hub" for p in group) != count:
            yield f"{name} has the wrong number of hubs"
        struts = [p for p in group if p.name in ("oleo sleeve", "oleo ram")]
        if not any(touches(leg, part) for leg in struts for part in fixed):
            yield f"{name} misses the airframe"
    if len(nose) != 1 or tuple(nose + sorted(main)) != wanted or len(tyres) != sum(wanted):
        yield f"expected wheels {wanted}, got nose {nose}, main {main}, total {len(tyres)}"
    if tyres and np.ptp([tyre.bounds()[0][2] for tyre in tyres]) > .01:
        yield "the wheels do not share a ground plane"
    obstacles = fixed + [p for p in model.parts if p.name.startswith("runner")]
    for n, tyre in enumerate(tyres):
        for other in obstacles + tyres[:n]:
            if touches(tyre, other):
                yield f"tyre {n + 1} intersects {other.name}"


def inspect_dome(model):
    supports = model.named("dome support")
    bearing = model.named("dome bearing")
    dome = model.named("rotodome")
    if len(supports) != 2 or len(bearing) != 1 or len(dome) != 1:
        yield "the rotodome needs one bearing and two supports"
        return
    if not touches(dome[0], bearing[0]) or not (dome[0].pivot or "").startswith("RotodomePivot"):
        yield "rotodome must turn on the bearing"
    for leg in supports:
        if not touches(leg, bearing[0]) or not any(touches(leg, p) for p in model.named("cabin")):
            yield "the bearing must sit on supports attached to the cabin"
        if touches(leg, dome[0]):
            yield "support fouls the rotating dome"


def inspect_lettering(model):
    avoid = {"door", "door inset", "porthole", "window", "gear bay", "sponson", "crew door"}
    letters = model.named("service lettering")
    for piece in model.parts:
        if piece.name in avoid and any(touches(piece, stroke) for stroke in letters):
            yield f"service lettering crosses {piece.name}"


def main():
    specs = platform_specs()
    problems = []
    for key in sorted(AIRCRAFT.keys() | WHEELS.keys()):
        model = Model("naval_paint")
        BUILDERS[key](model, specs[key])
        if key in AIRCRAFT:
            problems.extend(f"{key}: {item}" for item in inspect(model, *AIRCRAFT[key]))
        if key == "usaf_aew_e3":
            problems.extend(f"{key}: {item}" for item in inspect_dome(model))
        if key in AFT_ENGINES:
            problems.extend(f"{key}: {item}" for item in inspect_fuselage_mounts(model))
        if key in WHEELS:
            problems.extend(f"{key}: {item}" for item in inspect_gear(model, WHEELS[key]))
        problems.extend(f"{key}: {item}" for item in inspect_lettering(model))
    if problems:
        raise SystemExit("\n".join(problems))
    print(f"Checked {sum(map(sum, AIRCRAFT.values())) + 2*len(AFT_ENGINES)} engines, "
          f"{sum(map(sum, WHEELS.values()))} wheels on {len(WHEELS)} airframes.")


if __name__ == "__main__":
    main()

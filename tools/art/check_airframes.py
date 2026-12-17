#!/usr/bin/env python3
"""Check engine mounts, rotor assemblies and aircraft landing gear.

Run with the same numpy and trimesh environment as build_models.py. The
exporter merges surfaces by material, so test the original parts here.
"""
import numpy as np

from build_models import BUILDERS, Model, platform_specs

# Number of engines mounted beneath wings, number mounted directly in the fin.
AIRCRAFT = {
    "jmsdf_mpa_p1": (4, 0),
    "usaf_aew_e3": (4, 0),
    "usaf_c17a": (4, 0), "usaf_c5m": (4, 0), "usaf_kc46a": (2, 0),
    "usaf_kc135r": (4, 0), "usn_c40a": (2, 0), "cw90_c141b": (4, 0),
    "cw90_kc10a": (2, 1),
}


# Engines mounted directly on the wing and the number of blades at each hub.
PATROL_PROPS = {
    "fra_mpa_atlantic2": (2, 4), "rfn_mpa_il38n": (4, 4),
    "pla_aew_kj500": (4, 6), "pla_mpa_y8q": (4, 6),
}


# Twinjets supported by mounts on the sides of the cabin.
AFT_ENGINES = {"cw90_c9a", "cw90_c9b", "usaf_c37a", "usn_c37b"}

# Number of tyres on the nose, then on each main assembly (sorted).
WHEELS = {
    "usmc_fighter_av8b": (1, 1, 1, 2),
    "fra_mpa_atlantic2": (2, 2, 2), "rfn_mpa_il38n": (2, 4, 4), "jmsdf_mpa_p1": (2, 4, 4),
    "pla_aew_kj500": (2, 4, 4), "pla_mpa_y8q": (2, 4, 4),
    "usn_uav_mq25": (2, 1, 1), "usn_uav_mq4c": (1, 2, 2), "rfn_uav_orion": (1, 1, 1),
    "usaf_aew_e3": (2, 4, 4), "usaf_fighter_f15ex": (1, 1, 1), "usaf_fighter_f35a": (1, 1, 1),
    "usmc_fighter_f35b": (1, 1, 1), "rn_fighter_f35b": (1, 1, 1),
    "jasdf_fighter_f35b": (1, 1, 1), "usn_fighter_f35c": (2, 1, 1),
    **{sid: (2, 2, 2) for sid in AFT_ENGINES},
    "usaf_c5m": (4, 6, 6, 6, 6), "usaf_c17a": (2, 3, 3, 3, 3),
    "usaf_kc46a": (2, 4, 4), "usaf_kc135r": (2, 4, 4), "cw90_c141b": (2, 4, 4),
    "cw90_kc10a": (2, 2, 4, 4), "usn_transport_c2a": (2, 1, 1),
    "usaf_lc130h": (2, 2, 2), "usn_c40a": (2, 2, 2), "usaf_hc130j": (2, 2, 2),
    "usmc_kc130j": (2, 2, 2), "usaf_c130j30": (2, 2, 2), "uscg_hc130j": (2, 2, 2),
    "cw90_c130h": (2, 2, 2), "uscg_c27j": (2, 2, 2), "uscg_hc144b": (2, 2, 2),
}


# Blade counts on each main rotor, tail rotor and number of tyre contacts.
ROTORS = {
    "cw90_ka27": ((3, 3), 0, 4), "rfn_helo_ka27": ((3, 3), 0, 4),
    "rfn_aew_ka31": ((3, 3), 0, 4), "cw90_sh3h": ((5,), 5, 5),
    "jmsdf_helo_sh60k": ((4,), 4, 4),
    "pla_helo_z9c": ((4,), 11, 3), "pla_helo_z20f": ((5,), 4, 4),
    "pla_aew_z18j": ((6,), 5, 4), "pla_helo_z18f": ((6,), 5, 4),
}


def inspect_rotors(model, main, tail, wheels):
    """Count blade tips, check the two levels of a coaxial head and the ground plane."""
    hubs = [k for k in model.pivots if k.startswith("MainRotorPivot")]
    tails = [k for k in model.pivots if k.startswith("TailRotorPivot")]
    if len(hubs) != len(main) or len(tails) != int(tail > 0):
        yield "unexpected number of rotor pivots"
        return
    if len(hubs) == 2:
        a, b = (model.pivots[k] for k in hubs)
        if not np.allclose(a[:2], b[:2]) or abs(a[2]-b[2]) < .5:
            yield "coaxial rotors need separate heights on the same shaft"
        if sum(k.startswith("MainRotorPivotCounter") for k in hubs) != 1:
            yield "one coaxial head must counter-rotate"
    parts = model.named("blade") + model.named("fenestron blade")
    for k, count in zip(hubs + tails, (*main, tail)):
        origin = model.pivots[k]
        blades = [p.verts - origin for p in parts if p.pivot == k]
        if not blades:
            yield f"{k} is missing its blades"
            continue
        # Each blade ends in a separate tip. Check spacing in the plane of
        # rotation, including canted tail rotors, without relying on colour.
        furthest = [v[np.argmax(np.linalg.norm(v, axis=1))] for v in blades]
        radius = max(map(np.linalg.norm, furthest))
        tips = np.array([v for v in furthest if np.linalg.norm(v) > .985*radius])
        if len(tips) != count:
            yield f"{k} expected {count} tips, got {len(tips)}"
            continue
        distances = np.linalg.norm(tips[None, :] - tips[:, None], axis=2)
        chords = 2*radius * np.sin(np.arange(count)*np.pi/count)
        if not np.allclose(np.sort(distances), np.sort(chords), atol=.02):
            yield f"{k} blade tips are uneven"
    tyres = model.named("tyre") + [p for p in model.named("wheel") if p.material == "rubber"]
    if len(tyres) != wheels:
        yield f"expected {wheels} wheels, got {len(tyres)}"
    if tyres and np.ptp([p.bounds()[0][2] for p in tyres]) > .012:
        yield "fixed and moving wheels must share a ground plane"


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


def inspect_props(model, count, blades):
    pods = model.named("turboprop_nacelle")
    hubs = {name: point for name, point in model.pivots.items() if name.startswith("PropellerPivot")}
    if len(pods) != count or len(hubs) != count:
        yield f"expected {count} pods and propellers, got {len(pods)} and {len(hubs)}"
    for i, pod in enumerate(pods, 1):
        if sum(touches(pod, wing) for wing in model.named("wing")) != 1:
            yield f"nacelle {i} must meet exactly one wing"
        lo, hi = pod.bounds()
        if sum(lo[1] < p[1] < hi[1] and lo[2] < p[2] < hi[2] and hi[0] < p[0] < hi[0]+.3
               for p in hubs.values()) != 1:
            yield f"nacelle {i} needs one propeller just ahead of its nose"
    ground = min((p.bounds()[0][2] for p in model.named("tyre")), default=0)
    for name, point in hubs.items():
        parts = [p for p in model.named("propeller_blade") if p.pivot == name]
        if len(parts) != blades:
            yield f"{name} expected {blades} blades, got {len(parts)}"
            continue
        radius = max(np.linalg.norm(p.verts[:, 1:] - point[1:], axis=1).max() for p in parts)
        if point[2] - radius <= ground:
            yield f"{name} clips the ground"


def inspect_fixed_dome(model):
    supports = model.named("dome support")
    cap = model.named("fixed dome")
    if len(supports) != 2 or len(cap) != 1 or cap[0].pivot is not None:
        yield "expected a stationary dome on two supports"
        return
    for leg in supports:
        if not touches(leg, cap[0]) or not any(touches(leg, body) for body in model.named("cabin")):
            yield "dome support must meet both cap and cabin"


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


def inspect_vector_ports(model):
    """All four outlets must stay attached and clear the ground through the turn."""
    axles = {k: v for k, v in model.pivots.items() if k.startswith("JetVectorPivot")}
    if len(axles) != 2 or len(model.named("vector duct")) != 4:
        yield "expected two pairs of turning nozzles"
        return
    ground = min(p.bounds()[0][2] for p in model.named("tyre"))
    for key, origin in axles.items():
        group = [p for p in model.parts if p.pivot == key]
        for name, count in (("vector duct", 2), ("recess", 2), ("vane", 6)):
            if sum(p.name == name for p in group) != count:
                yield f"{key}: expected {count} moving parts named {name}"
        outlets = [p for p in group if p.name == "vector duct"]
        if {np.sign(p.verts[:, 1].mean()) for p in outlets} != {-1, 1}:
            yield f"{key}: one nozzle needed on each side"
        # A point cannot fall farther below the axle than its radial distance.
        delta = np.vstack([p.verts for p in group]) - origin
        if origin[2] - np.hypot(delta[:, 0], delta[:, 2]).max() <= ground:
            yield f"{key}: swivel intersects the deck"


def inspect_lettering(model):
    avoid = {"door", "door inset", "porthole", "window", "gear bay", "sponson", "crew door"}
    letters = model.named("service lettering")
    for piece in model.parts:
        if piece.name in avoid and any(touches(piece, stroke) for stroke in letters):
            yield f"service lettering crosses {piece.name}"


def main():
    specs = platform_specs()
    problems = []
    for key in sorted(AIRCRAFT.keys() | WHEELS.keys() | ROTORS.keys()):
        model = Model("naval_paint")
        BUILDERS[key](model, specs[key])
        if key in ROTORS:
            problems.extend(f"{key}: {item}" for item in inspect_rotors(model, *ROTORS[key]))
        if key in AIRCRAFT:
            problems.extend(f"{key}: {item}" for item in inspect(model, *AIRCRAFT[key]))
        if key in PATROL_PROPS:
            problems.extend(f"{key}: {item}" for item in inspect_props(model, *PATROL_PROPS[key]))
        if key == "pla_aew_kj500":
            problems.extend(f"{key}: {item}" for item in inspect_fixed_dome(model))
        if key == "usmc_fighter_av8b":
            problems.extend(f"{key}: {item}" for item in inspect_vector_ports(model))
        if key == "usaf_aew_e3":
            problems.extend(f"{key}: {item}" for item in inspect_dome(model))
        if key in AFT_ENGINES:
            problems.extend(f"{key}: {item}" for item in inspect_fuselage_mounts(model))
        if key in WHEELS:
            problems.extend(f"{key}: {item}" for item in inspect_gear(model, WHEELS[key]))
        problems.extend(f"{key}: {item}" for item in inspect_lettering(model))
    if problems:
        raise SystemExit("\n".join(problems))
    engines = sum(map(sum, AIRCRAFT.values())) + 2*len(AFT_ENGINES) + sum(n for n, _ in PATROL_PROPS.values())
    wheels = sum(map(sum, WHEELS.values())) + sum(w for _, _, w in ROTORS.values())
    rotors = sum(len(main) + int(tail > 0) for main, tail, _ in ROTORS.values())
    print(f"Checked {engines} engines, {rotors} rotors, {wheels} wheels "
          f"on {len(WHEELS.keys() | ROTORS.keys())} airframes.")


if __name__ == "__main__":
    main()

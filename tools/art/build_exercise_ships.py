"""Original exercise vessels in metres, with the bow on +X and waterline at Z=0."""
import numpy as np

from artkit import split_hull_materials
from build_support_ships import bollards, landing_circle, lifeboat


def _perimeter(aft, bow, beam, z):
    """Chamfer the stern slightly and give the face of a deckhouse broad bridge wings."""
    length = bow - aft
    corners = [(0, -.78), (.035, -1), (.86, -1), (1, -.65),
               (1, .65), (.86, 1), (.035, 1), (0, .78)]
    return np.array([(aft + f * length, side * beam, z) for f, side in corners])


def _house(model, name, tiers, finishes, glazed=()):
    """Loft a complete deckhouse; banded glazing and its posts follow the rake of each face."""
    rings = [_perimeter(*tier) for tier in tiers]
    faces, paints = [], []
    for i, finish in enumerate(finishes):
        for j in range(8):
            k = (j + 1) % 8
            faces.append((8 * i + j, 8 * i + k, 8 * (i + 1) + k, 8 * (i + 1) + j))
            paints.append(finish)
        if i not in glazed:
            continue
        lower, upper = rings[i], rings[i + 1]
        for j in range(8):
            k = (j + 1) % 8
            count = max(1, round(np.linalg.norm(lower[k] - lower[j]) / 2.65))
            for n in range(count):
                t = n / count
                a = lower[j] * (1 - t) + lower[k] * t
                b = upper[j] * (1 - t) + upper[k] * t
                model.rod(a, b, .115, "window post", "airframe_light", 6)
    last = len(tiers) - 1
    faces.extend([tuple(reversed(range(8))), tuple(8 * last + j for j in range(8))])
    surface = model.add(name, np.concatenate(rings), faces, finishes[0])
    surface.face_materials = paints + [finishes[0], finishes[-1]]


def _rail(model, path, height, paint):
    for a, b in zip(path, path[1:]):
        a, b = np.array(a), np.array(b)
        rise = np.array([0, 0, height])
        for fraction in (.46, 1):
            model.rod(a + rise * fraction, b + rise * fraction, .075, "guard rail", paint, 6)
        count = max(1, round(np.linalg.norm(b - a) / 2.2))
        for i in range(count):
            foot = a + (b - a) * i / count
            model.rod(foot, foot + rise, .075, "stanchion", paint, 6)
    last = np.array(path[-1])
    model.rod(last, last + np.array([0, 0, height]), .075, "stanchion", paint, 6)


def _scanner(model, x, y, z):
    model.cylinder(x, y, z, z + .45, .36, 12, "scanner drive", m="radome")
    model.cbox(x, y, z + .57, .32, 2.65, .22, "navigation scanner", "radome")


def _deck_point(hull, x, lateral):
    """Interpolate the deck crown and edge at X; lateral is signed from centre to rail."""
    sections = hull.verts.reshape(-1, 12, 3)
    xs = sections[:, 6, 0]
    crown_y = np.interp(x, xs, sections[:, 6, 1])
    crown_z = np.interp(x, xs, sections[:, 6, 2])
    edge_y = np.interp(x, xs, sections[:, 5, 1])
    edge_z = np.interp(x, xs, sections[:, 5, 2])
    return (x, crown_y + lateral * (edge_y - crown_y), crown_z + abs(lateral) * (edge_z - crown_z))


def kestrel_bay(model, spec):
    length = spec["length_m"]
    for side in (-1, 1):
        hull = model.hull(length, 4.95, 2.3, 3.6, 4.6, stations=36, transom=.91,
                          fullness=.52, bow_power=1.35, y_offset=side * 8.0, name="demihull")
        split_hull_materials(hull, 2.3, deck_material="airframe_light", paint="insignia_blue")
        # Each sharply pointed bow extends beyond the connecting deck.
        x, y, z = _deck_point(hull, 27.0, 0)
        model.cbox(x, y, z + .07, 2.65, 1.04, .14, "mooring plate", "deck_non_skid")
        for dx in (-.68, .68):
            model.cylinder(x + dx, y, z + .12, z + .76, .24, 10, "bollard", m="titanium")
            model.cylinder(x + dx, y, z + .71, z + .84, .31, 10, "bollard cap", m="rubber")
    _house(model, "raised connecting deck",
           [(-36.8, 29, 9.9, 3.7), (-36.5, 27.6, 10.4, 4.8), (-36.2, 27.0, 10.4, 5.35)],
           ["insignia_blue", "rescue_orange"])
    _house(model, "lower passenger saloon",
           [(-30.9, 25.7, 9.9, 5.30), (-30.8, 25.4, 9.87, 6.05),
            (-30.0, 23.7, 9.57, 7.74), (-30.1, 23.8, 9.65, 8.10)],
           ["marking_white", "glazing", "marking_white"], glazed=(1,))
    _house(model, "upper passenger saloon",
           [(-22.0, 22.5, 9.0, 8.08), (-21.8, 22.2, 8.98, 8.63),
            (-21.0, 20.6, 8.64, 10.27), (-21.15, 20.8, 8.77, 10.72)],
           ["marking_white", "glazing", "marking_white"], glazed=(1,))
    _house(model, "raised wheelhouse",
           [(4.0, 16.7, 5.82, 10.69), (4.5, 17.0, 6.02, 11.53),
            (5.0, 17.65, 6.28, 13.08), (4.85, 17.8, 6.42, 13.41)],
           ["marking_white", "glazing", "marking_white"], glazed=(1,))
    # A covered vehicle door/ramp and side passenger gates face the quayside.
    model.cbox(-30.93, 0, 6.54, .22, 8.70, 2.22, "vehicle entrance", "glazing")
    model.plate([(-38,-4.1), (-30.7,-4.1), (-30.7,4.1), (-38,4.1)], 5.14, 5.44,
                "stern loading apron", "deck_non_skid")
    for x in np.linspace(-37.4, -31.4, 9):
        model.stripe((x, -3.75, 5.46), (x, 3.75, 5.46), .11, "airframe_light")
    for side in (-1, 1):
        for x in (-19., 13.):
            model.cbox(x, side * 9.83, 6.52, 2.10, .16, 2.0, "boarding door", "insignia_blue")
            model.cbox(x, side * 9.94, 6.69, 1.38, .08, 1.25, "boarding door glazing", "glazing")
        walkway = [(-35.0, side * 8.9, 5.39), (-32.1, side * 10.02, 5.39), (-31.0, side * 10.02, 5.39)]
        _rail(model, walkway, .95, "airframe_light")
        for x in (-31.0, -20.0, -9.0, 2.0, 13.0):
            model.cbox(x, side * 10.39, 4.51, 7.2, .31, .30, "pier rubbing strake", "rubber")
        upper = [(-29.6, side * 7.6, 8.13), (-28, side * 9.0, 8.13), (-22, side * 9.0, 8.13)]
        _rail(model, upper, .98, "airframe_light")
        for x in (-27.9, -25.9, -23.9):
            for y in (2.6, 5.2):
                model.cbox(x, side * y, 8.58, .63, 1.72, .52, "promenade bench", "rescue_orange")
        # Freestanding exhaust fairings flank the boarding terrace.
        model.vplate([(-26.7,8.18),(-24.9,12.15),(-22.9,12.45),(-22.6,8.18)],
                     side * 6.6 - .72, side * 6.6 + .72, "swept exhaust", "insignia_blue")
        model.cbox(-23.9, side * 6.6, 12.34, 1.56, 1.00, .12, "exhaust outlet", "rubber")
        for x in (-11.8, -8.8):
            model.cylinder(side * 6.35, 11.04, x - 1.1, x + 1.1, .39,
                           12, "liferaft canister", "x", m="radome")
    model.cbox(-2.85, 0, 10.94, 6.8, 5.4, .46, "saloon roof vent", "airframe_light")
    for x in np.linspace(-5.65, -.15, 8):
        model.cbox(x, 0, 11.2, .30, 4.65, .12, "vent slot", "deck_non_skid")
    model.rod((5.3, -1.10, 13.4), (6.15, 0, 16.25), .15, "mast tripod", "titanium", 6)
    model.rod((5.3, 1.10, 13.4), (6.15, 0, 16.25), .15, "mast tripod", "titanium", 6)
    _scanner(model, 6.15, 0, 16.25)
    model.rod((5.50, 0, 13.4), (5.95, 0, 18.5), .09, "aerial", "titanium", 6)


def _deck_crane(model, x, y, deck):
    """A folded handling jib, parked lengthwise outboard of the landing spots."""
    model.cylinder(x, y, deck, deck + 1.5, 1.45, 16, "slewing ring", m="deck_non_skid")
    model.cylinder(x, y, deck + 1.45, deck + 3.3, 1.03, 16, "crane pedestal", m="marking_yellow")
    a = (x, y, deck + 3.0)
    joint = (x + 2.1, y, deck + 9.2)
    tip = (x - 5.1, y, deck + 6.2)
    for side in (-1, 1):
        shift = np.array((0, side * .47, 0))
        model.rod(np.array(a) + shift, np.array(joint) + shift, .34, "crane frame", "marking_yellow", 6)
        model.rod(np.array(joint) + shift, np.array(tip) + shift, .32, "folding jib", "marking_yellow", 6)
    model.rod((x, y, deck + 4.4), (x + .2, y, deck + 8.4), .22, "hydraulic ram", "titanium", 6)
    for p in (joint, tip):
        model.cylinder(p[0], p[2], p[1] - .82, p[1] + .82, .38, 12, "hinge", "y", m="rubber")
    model.rod(tip, (tip[0], y, deck + 3.5), .07, "hoist cable", "hull_black", 5)
    model.cbox(tip[0], y, deck + 3.25, .52, .36, .56, "hook block", "titanium")


def lantern(model, spec):
    hull = model.hull(spec["length_m"], 23.5, 5.2, 5.55, 8.25, stations=38, transom=.88,
                      fullness=.58, bow_power=1.55, name="tender hull")
    split_hull_materials(hull, 5.2, paint="marking_yellow")
    flight_z = 6.67
    pad = [(-57.55,-8.85),(-54.0,-10.70),(-4.10,-10.70),(-4.10,10.70),
           (-54.0,10.70),(-57.55,8.85)]
    model.plate(pad, 5.95, flight_z, "aviation deck", "flight_deck")
    for x in (-44.5, -20.0):
        landing_circle(model, x, 0, flight_z, 8.52)
    for side in (-1, 1):
        model.stripe((-52.9,side * 9.85,flight_z + .08),(-5.0,side * 9.85,flight_z + .08),
                     .24, "marking_yellow")
        for x in (-51., -38., -27., -14., -7.):
            model.cbox(x, side * 10.91, 6.06, 3.0, .75, .66, "deck-edge recess", "naval_paint")
    # Two doors across the full width give the hangar distinct individual berths.
    _house(model, "helicopter hangar",
           [(-5.38, 20.6, 10.16, 6.25), (-5.38, 20.6, 10.16, 14.92),
            (-5.55, 20.9, 10.35, 15.32)], ["marking_white", "airframe_light"])
    for y in (-4.55, 4.55):
        model.cbox(-5.40, y, 10.53, .20, 7.60, 7.30, "hangar door reveal", "glazing")
        for i in range(8):
            model.cbox(-5.53, y, 7.43 + i * .84, .11, 7.20, .73, "hangar door slat", "airframe_light")
        model.cbox(-5.62, y, 14.40, .15, 7.05, .24, "hazard bar", "marking_yellow")
    _house(model, "forward accommodation",
           [(12.0, 36.0, 9.0, 7.50), (12.1, 35.2, 9.0, 12.20),
            (13.0, 34.6, 8.7, 12.83), (13.0, 34.5, 8.7, 16.65)],
           ["marking_white", "insignia_blue", "marking_white"])
    # A clear strip all around the forward bridge and a modest working-ship signal mast.
    _house(model, "pilothouse", [(18.7,33.5,7.8,16.57),(18.6,33.4,7.8,17.73),
                                  (18.0,34.25,8.3,19.39),(17.8,34.45,8.42,19.81)],
           ["marking_white","glazing","marking_white"], glazed=(1,))
    for side in (-1, 1):
        for x in (17.2, 20.6, 24.0, 27.4):
            model.cbox(x, side * 8.75, 14.6, 1.34, .22, 1.12, "cabin window", "glazing")
        for x in (-.95, 2.15, 5.25):
            for z in (11.7,12.30,12.90):
                model.cbox(x, side * 10.2, z, 2.2, .13, .23, "hangar vent", "deck_non_skid")
    model.rod((23.1,-1.38,19.78), (22.3,0,24.5), .25, "mast leg", "titanium", 8)
    model.rod((23.1,1.38,19.78), (22.3,0,24.5), .25, "mast leg", "titanium", 8)
    model.rod((22.3,0,23.9),(21.8,0,26.05),.10, "masthead", "titanium", 8)
    _scanner(model, 22.3, 0, 24.52)
    model.dome(28.0, -3.75, 19.76, 1.20, 16)
    # Put the funnel on one shoulder and the crane on the other for an asymmetric workboat profile.
    model.prism(6.7, 11.8, -8.55, -4.30, 15.3, 20.0, .50, "exhaust trunk", "rescue_orange")
    model.prism(7.25, 11.25, -8.0, -4.85, 19.98, 21.10, .1, "funnel cap", "rubber")
    _deck_crane(model, 6.2, 6.65, 15.35)
    lifeboat(model, .72, -7.45, 16.05, -1, True)
    x, y, z = _deck_point(hull, 42.0, 0)
    model.cbox(x, y, z + .18, 5.6, 3.1, .55, "foredeck hatch", "airframe_light")
    x, y, z = _deck_point(hull, 43.4, .65)
    bollards(model, x, y, z)
    for side in (-1, 1):
        _rail(model, [_deck_point(hull, x, side * .88) for x in (36.5, 39.5, 42.5, 45.5, 48.1)],
              1.02, "airframe_light")


BUILDERS = {"ex_ferry_kestrel_bay": kestrel_bay, "ex_tender_lantern": lantern}

"""Original Exercise Fleet relief vessels. Dimensions in metres, +X forward, Z=0 at sea."""
import math

import numpy as np

from artkit import split_hull_materials
from build_exercise_ships import _deck_point, _house, _rail, _scanner
from build_support_ships import bollards, landing_circle, lifeboat

WHITE, ORANGE, BLUE = "marking_white", "rescue_orange", "insignia_blue"
YELLOW, DARK, STEEL = "marking_yellow", "rubber", "titanium"


def _mast(m, x, base, top):
    """Three supporting legs, twin lanterns on the yard and a clear masthead."""
    yard = base + (top - base) * .52
    for side in (-1, 1):
        m.rod((x+1, 1.1*side, base), (x, 0, yard+.7), .135, "mast leg", STEEL)
        m.rod((x, 0, yard-1), (x, 1.82*side, yard), .08, "yard brace", STEEL)
        m.cylinder(x, 2*side, yard, yard+.38, .18, 8, "lantern", m="signal_amber")
    m.cbox(x, 0, yard, .32, 4.5, .21, "signal yard", WHITE)
    m.rod((x-.6, 0, base), (x, 0, top), .12, "aerial", STEEL)
    m.cbox(x+.48, 0, yard+.84, 1.55, .8, .18, "navigation shelf", WHITE)
    _scanner(m, x+.89, 0, yard+.93)


def _foredeck(m, hull, length, mooring):
    for side in (-1, 1):
        path = [_deck_point(hull, length*t, .93*side) for t in np.linspace(.251, .49, 15)]
        _rail(m, path, 1.0, WHITE)
    bollards(m, *_deck_point(hull, mooring, .57))
    x, y, z = _deck_point(hull, length*.385, 0)
    m.cbox(x, y, z+.12, 2.75, 1.85, .42, "chain locker", "airframe_light")
    for side in (-1, 1):
        m.cylinder(x, side*.56, z+.3, z+.83, .39, 10, "capstan", m=STEEL)
        m.cylinder(x, side*.56, z+.81, z+.92, .49, 10, "capstan head", m=DARK)


def _strake(m, hull, start, end, side, radius, paint):
    """Run the rubbing strip along the upper chine, including its curve at the bow."""
    chine = hull.verts.reshape(-1, 12, 3)[:, 4, :]
    points = [p for p in chine if start <= p[0] <= end]
    for left, right in zip(points, points[1:]):
        m.rod(left*[1, side, 1], right*[1, side, 1], radius, "rubbing strake", paint)


def _flash(m, hull, x, width, sweep):
    """Conform the cutter's pair of white ribbons to both curves of its flared topsides."""
    sections = hull.verts.reshape(-1, 12, 3)
    for side in (-1, 1):
        rows = []
        for level, fraction in ((3, 0), (4, .55), (5, 1)):
            row = []
            for dx in np.linspace(0, width, 7):
                pos = x + dx + sweep*fraction
                y, z = (np.interp(pos, sections[:, level, 0], sections[:, level, axis])
                        for axis in (1, 2))
                row.append((pos, side*(y+.027), z))
            rows.append(row)
        # Shell on both faces so a ribbon is visible from either broadside.
        for lo, hi in zip(rows, rows[1:]):
            for i in range(len(lo)-1):
                points = np.array([lo[i], lo[i+1], hi[i+1], hi[i]])
                m.add("hull stripe", np.vstack([points, points+[0, side*.025, 0]]),
                      [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5),
                       (2, 3, 7, 6), (3, 0, 4, 7)], WHITE)


def breakwater(m, spec):
    length = spec["length_m"]
    hull = m.hull(length, 12.2, spec["draft_m"], 2.55, 5.45, stations=46, transom=.81,
                  fullness=.515, bow_power=1.55, name="high bow cutter hull")
    split_hull_materials(hull, spec["draft_m"], paint=ORANGE)
    _flash(m, hull, 5.0, 1.3, 3.3)
    _flash(m, hull, 7.3, 3.9, 3.3)
    _foredeck(m, hull, length, 21.3)
    _house(m, "raised accommodation",
           [(-11, 14.4, 4.8, 2.7), (-10, 14.25, 4.82, 5.9), (-10, 14, 4.8, 6.42),
            (-9.8, 13.9, 4.77, 7.34)], [WHITE, BLUE, WHITE])
    _house(m, "pilothouse",
           [(-2.4, 11.1, 4.2, 7.31), (-2.1, 11.35, 4.3, 8.36),
            (-2.7, 12.1, 4.76, 10.2), (-2.85, 12.25, 4.91, 10.54)],
           [WHITE, "glazing", ORANGE], glazed=(1,))
    _mast(m, 1.3, 10.54, spec["mast_height_m"])
    m.dome(6.8, 0, 10.51, 1.14, 14)
    for s in (-1, 1):
        _strake(m, hull, -32, 5, s, .145, DARK)
        _strake(m, hull, 15, 31, s, .145, DARK)
        m.cylinder(9.5, 2.8*s, 10.53, 11.26, .27, 10, "searchlight pivot", m=STEEL)
        m.cylinder(2.8*s, 11.39, 9.2, 10, .47, 12, "searchlight", "x", m=BLUE)
        m.cylinder(2.8*s, 11.39, 9.97, 10.06, .39, 12, "lens", "x", m="signal_amber")
        for x in np.linspace(-8.1, 9.6, 10):
            m.cbox(x, 4.877*s, 5.16, 1.07, .16, .78, "cabin light", "glazing")
        y = s*3.65
        m.vplate([(-9.8, 7.3), (-5.8, 7.3), (-7.3, 11.68), (-10.7, 11.68)],
                 y-.79, y+.79, "raked exhaust", ORANGE)
        m.cbox(-9, y, 11.85, 3.51, 1.7, .47, "stack cap", DARK)
        for i in range(3):
            m.cbox(-8.46, 4.46*s, 8.31+i*.43, 2.14, .12, .2, "exhaust vent", DARK)
        _rail(m, [_deck_point(hull, x, s*.94) for x in (-30, -25, -18, -11, -4, 3, 10, 14, 17)], .92, WHITE)
        for x in (-13, -16):
            m.cylinder(4.6*s, 3.9, x-1.2, x+1.2, .43, 10, "raft canister", "x", m=WHITE)
            for dx in (-.78, .78):
                m.cbox(x+dx, 4.6*s, 3.33, .24, .84, .56, "raft cradle", STEEL)
        # High coamings and twin inclined rails cradle the launch on its slip.
        m.vplate([(-33.8, 2.6), (-11.7, 2.7), (-11.7, 5.1), (-33.8, 3.26)],
                 2.82*s-.22, 2.82*s+.22, "slipway coaming", WHITE)
        m.rod((-33.8, 1.3*s, 3), (-11.8, 1.3*s, 4.36), .18, "slipway roller", STEEL)
        m.rod((-26, 1.23*s, 4.42), (-17, 1.23*s, 4.93), .4, "inflatable tube", DARK, 10)
    m.ellipsoid(-21, 0, 4.48, 5.99, 1.48, .90, 16, 8, "rescue launch", ORANGE)
    m.cbox(-20.7, 0, 5.48, 2.75, 1.93, 1.16, "launch windows", "glazing")
    m.cbox(-20.7, 0, 6.09, 3.17, 2.01, .28, "launch roof", ORANGE)
    for y in (-.5, .5):
        m.cbox(-26.65, y, 4.34, .86, .58, 1.21, "outboard", DARK)


def _tyre(m, x, y, z):
    """A hanging rubber fender, open through the middle."""
    verts, faces = [], []
    for i in range(16):
        a = math.tau*i/16
        for j in range(6):
            b = math.tau*j/6
            r = .84 + .28*math.cos(b)
            verts.append((x + r*math.cos(a), y + .36*math.sin(b), z + r*math.sin(a)))
            k, n = i*6, ((i+1) % 16)*6
            faces.append((k+j, n+j, n+(j+1) % 6, k+(j+1) % 6))
    m.add("tyre fender", verts, faces, DARK, 1.2)


def tideway(m, spec):
    length = spec["length_m"]
    hull = m.hull(length, 14, spec["draft_m"], 2.4, 4.4, stations=34, transom=.87,
                  fullness=.64, bow_power=2.45, bow_sharp=False, name="tug hull")
    split_hull_materials(hull, spec["draft_m"], paint=BLUE)
    # The heavy rubbing rail follows the shoulder around the bluff nose.
    for side in (-1, 1):
        edge = [_deck_point(hull, x, side) for x in np.linspace(-22.5, 23, 26)]
        for a, b in zip(edge, edge[1:]):
            m.rod(a, b, .42, "rubbing rail", DARK, 8)
        for x in (-14, -8, -2, 4, 10, 15):
            _, y, z = _deck_point(hull, x, side)
            _tyre(m, x, y+side*.56, z-.54)
            for dx in (-.53, .53):
                m.rod((x+dx, y, z), (x+dx, y+.56*side, z+.24), .12, "shackle", STEEL)
        _rail(m, [_deck_point(hull, x, side*.9) for x in (-17.4, -12, -6, 0, 6, 12, 15)], 1.02, YELLOW)
        m.cylinder(15.7, side*2, 3.98, 4.92, .44, 10, "bow bollard", m=DARK)
        m.cylinder(15.7, side*2, 4.89, 5.03, .6, 10, "bollard cap", m=STEEL)
    for z in (2.85, 3.74, 4.61):
        m.cylinder(22.67, z, -2, 2, .49, 12, "push knee", "y", m=DARK)
    _house(m, "engine house", [(-5.4, 13, 5.2, 2.62), (-5.4, 13, 5.2, 6.7),
                                (-5.5, 13.21, 5.36, 7.1)], [WHITE, BLUE])
    _house(m, "wheelhouse", [(1.26, 10.1, 4.05, 7.06), (1.1, 10.3, 4.1, 8.34),
                             (.32, 10.95, 4.86, 10.4), (.23, 11.05, 4.99, 10.79)],
           [YELLOW, "glazing", WHITE], glazed=(1,))
    _mast(m, 4.75, 10.78, spec["mast_height_m"])
    for s in (-1, 1):
        m.cbox(8, 2.88*s, 11.03, 2.05, 1.4, .56, "roof vent", BLUE)
        for x in (7.42, 8, 8.58):
            m.cbox(x, 2.88*s, 11.36, .32, 1.03, .12, "louvre", STEEL)
        for x in (-1.85, .7, 3.5, 6, 8.5):
            m.cylinder(x, 5.7, 5.13*s-.14, 5.13*s+.14, .46, 12, "porthole", "y", m="glazing")
        m.cylinder(-2.85, 3.24*s, 7.0, 11.7, 1.14, 10, "twin stack", m=BLUE)
        m.cylinder(-2.85, 3.24*s, 11.63, 12.18, 1.19, 10, "exhaust", m=DARK)
        m.cylinder(-2.85, 3.24*s, 10.4, 11.24, 1.16, 10, "stack band", m=YELLOW)
        # The legs hinge at the stern and rake inboard toward the lifting beam.
        foot, knee, head = (-18.4, s*4.94, 3.22), (-20.18, s*4, 8.65), (-21.34, s*3.32, 12.4)
        m.cbox(foot[0], foot[1], 2.96, 2.24, 1.74, 1.37, "hinge foot", BLUE)
        m.rod(foot, head, .7, "sheer leg", YELLOW, 6)
        m.rod((-13, 5.32*s, 2.96), knee, .37, "lifting jack", STEEL)
        m.rod((-13, 5.32*s, 2.96), (-17.6, s*4.47, 6.65), .53, "ram barrel", YELLOW)
        m.cylinder(-18.4, 3.22, 4.94*s-1, 4.94*s+1, .54, 12, "hinge pin", "y", m=STEEL)
        m.cbox(-9.1, 2.14*s, 3.96, 3.7, .71, 2.81, "winch housing", YELLOW)
        m.cylinder(-9.1, 4.49, 1.72*s-.18, 1.72*s+.18, 1.66, 16, "drum rim", "y", m=ORANGE)
        m.rod((-9.9, 1.18*s, 5.58), (-21.32, .51*s, 12.99), .1, "hoist wire", DARK)
    m.cylinder(-9.1, 4.49, -1.76, 1.76, 1.23, 16, "cable drum", "y", m=STEEL)
    for y in np.linspace(-1.43, 1.43, 10):
        m.cylinder(-9.1, 4.49, y-.106, y+.106, 1.29, 16, "wire turns", "y", m=DARK)
    m.cbox(-21.34, 0, 12.4, 1.25, 8, 1.42, "lifting beam", YELLOW)
    for y in (-.5, .5):
        m.cylinder(-21.39, 12.48, y-.27, y+.27, .94, 12, "sheave", "y", m=STEEL)
        m.rod((-22.2, y, 12.48), (-22.2, y*.6, 7.7), .095, "falls", DARK)
    m.cbox(-22.2, 0, 7.49, .97, 1.3, 1.61, "hook block", ORANGE)
    m.cylinder(-22.47, 2.96, -3.74, 3.74, .55, 12, "stern roller", "y", m=STEEL)
    for y in (-3.54, 3.54):
        m.stripe((-21, y, 2.66), (-6.8, y, 2.99), .17, YELLOW)


def solace(m, spec):
    length = spec["length_m"]
    hull = m.hull(length, 26, spec["draft_m"], 7.35, 10.29, stations=48, transom=.86,
                  fullness=.59, bow_power=1.73, name="hospital ship hull")
    split_hull_materials(hull, spec["draft_m"], paint=WHITE)
    _foredeck(m, hull, length, 51)
    # A continuous forward promenade and three rows of glazed wards.
    _house(m, "hospital", [(-44, 43, 11.86, 7.3), (-44, 43, 11.86, 11.6),
                             (-44, 43, 11.86, 13), (-44, 43, 11.86, 16.74),
                             (-44.2, 43.3, 12.17, 17.22)], [WHITE, BLUE, WHITE, "airframe_light"])
    _house(m, "ward block", [(-39.5, 38.2, 8.23, 17.18), (-39.5, 38.2, 8.23, 21.32),
                              (-39.77, 38.5, 8.54, 21.81)], [WHITE, "airframe_light"])
    _house(m, "command deck", [(12, 36, 9.02, 21.72), (12, 36, 9.02, 23.38),
                                (11.72, 37, 9.69, 25.48), (11.5, 37.22, 9.88, 26.05)],
           [WHITE, "glazing", WHITE], glazed=(1,))
    _mast(m, 26.5, 26.01, spec["mast_height_m"])
    for s in (-1, 1):
        _strake(m, hull, -80, 77, s, .28, BLUE)
        for x in np.linspace(-43, 21, 21):
            m.cylinder(x, 6.59, 12.73*s-.22, 12.73*s+.22, .48, 10, "porthole", "y", m="glazing")
        m.dome(20.3, 5.02*s, 26, 1.81, 16)
        for x in np.linspace(-40, 28, 21):
            for z in (10.21, 15.25):
                m.cbox(x, 11.89*s, z, 1.79, .16, 1.14, "ward window", "glazing")
        for x in np.linspace(-34, 25, 19):
            m.cbox(x, 8.24*s, 19.37, 1.95, .17, 1.17, "promenade window", "glazing")
        for x in (-30, -16.5, -3):
            lifeboat(m, x, 11.24*s, 18.42, s, True)
        _rail(m, [(x, 11.79*s, 17.25) for x in (-43, -39, -35.6)], 1.15, WHITE)
        _rail(m, [(x, 11.79*s, 17.25) for x in (3, 16, 26, 30)], 1.15, WHITE)
        # Blue six-rayed stars identify the exercise medical service.
        for x, y, z, span in ((10, 11.99, 12.25, 7.13), (-13.8, 4.46, 26.53, 5.36)):
            m.cylinder(x, z, s*y-.16, s*y+.16, span*.63, 20, "badge disc", "y", m=WHITE)
            for j in range(3):
                center = (x, s*(y+.23+.025*j), z)
                stripe = m.cbox(*center, span*.229, .1, span, "medical service", BLUE)
                stripe.rotate((0, 1, 0), j*math.pi/3, center)
        for x in (-70, -59, -49):
            m.cbox(x, s*10.31, 9.94, 3.32, 1.74, 2.55, "deck extension", WHITE)
        for x in (-38.3, -34.54, -30.78):
            m.cylinder(6.36*s, 22.42, x-1.32, x+1.32, .63, 12, "raft container", "x", m=WHITE)
    # The exhaust trunk sits well forward of the single raised aft landing deck.
    m.vplate([(-21, 21.68), (-5, 21.68), (-9.26, 31.38), (-22.8, 31.38)],
             -4.44, 4.44, "raked funnel", BLUE)
    m.cbox(-16, 0, 31.66, 13.83, 9.02, .72, "funnel cap", DARK)
    for y in (-2.37, 2.37):
        m.cylinder(-17.41, y, 31.83, 32.74, 1.71, 12, "exhaust", m=STEEL)
        m.cylinder(-17.41, y, 32.67, 32.83, 1.47, 12, "outlet", m=DARK)
    for x in (-30.7, 3.85):
        m.prism(x-4.32, x+4.32, -4.1, 4.1, 21.75, 23.67, .18, "air handler", WHITE)
        for y in np.linspace(-3.43, 3.43, 7):
            m.cbox(x, y, 23.72, 7.72, .54, .18, "vent louvre", STEEL)
    m.prism(-79, -43.85, -9.5, 9.5, 7.5, 11.13, .17, "aft receiving ward", WHITE)
    pad = [(-81, -8), (-77, -12.84), (-44, -12.84), (-44, 12.84), (-77, 12.84), (-81, 8)]
    m.plate(pad, 11.0, 11.92, "landing platform", "flight_deck")
    landing_circle(m, -63, 0, 11.92, 10.17)
    for side in (-1, 1):
        m.stripe((-76, side*11.87, 11.96), (-45, side*11.87, 11.96), .31, YELLOW)
        for x in range(-75, -44, 5):
            m.cbox(x, side*12.49, 11.98, .78, .44, .24, "pad edge light", "signal_amber")
    m.cbox(-44.1, 0, 14.22, .25, 6.23, 4.52, "receiving door", BLUE)
    m.cbox(-44.28, 0, 14.2, .14, 5.47, 1.45, "door glass", "glazing")
    m.cbox(-44.39, 0, 14.22, .12, .18, 4.52, "door seam", WHITE)


BUILDERS = {
    "ex_cutter_breakwater": breakwater,
    "ex_tug_tideway": tideway,
    "ex_hospital_solace": solace,
}

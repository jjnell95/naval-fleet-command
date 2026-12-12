"""Exercise Fleet race teams. Original game geometry in metres with +X forward."""
import math

import numpy as np

from artkit import split_hull_materials
from build_air_subs import duct, foil, loft
from build_exercise_ships import _deck_point, _house, _rail
from build_relief_ships import _foredeck, _mast, _strake
from build_support_ships import landing_circle
from build_transport_planes import _vertical_foil

WHITE = "marking_white"
BLUE = "insignia_blue"
GOLD = "marking_yellow"
ORANGE = "rescue_orange"
GRAPHITE = "hull_black"
STEEL = "titanium"


def meridian(m, spec):
    """A blue trimaran with two short outriggers and a full-span aft flight deck."""
    length, draft = spec["length_m"], spec["draft_m"]
    hull = m.hull(length, 14.4, draft, 6.0, 8.4, stations=44, transom=.72,
                  fullness=.5, bow_power=1.46, name="main hull")
    split_hull_materials(hull, draft, paint=BLUE)
    _foredeck(m, hull, length, 40)
    for s in (-1, 1):
        _strake(m, hull, 26, 61, s, .17, WHITE)
        # The outer hulls extend through the after deck, leaving visible tunnels.
        ama = m.hull(94, 6.35, 3.15, 5.6, 6.32, stations=34, x_offset=-16.35,
                     y_offset=16*s, transom=.78, fullness=.58, bow_power=1.66,
                     name="outrigger")
        split_hull_materials(ama, 3.15, paint=BLUE)
        chine = ama.verts.reshape(-1, 12, 3)[:, 4 if s > 0 else 8]
        for a, b in zip(chine[1:-1], chine[2:]):
            m.rod(a, b, .175, "outrigger trim", WHITE)
        for x in (-33, -27.7, -22.4):
            y = s*19.16
            m.vplate([(x-2, 3.16), (x-.01, 3.16), (x+2, 5.77), (x+.01, 5.77)],
                     y-.16, y+.16, "team bars", GOLD)
        edge = [_deck_point(ama, x, s*.88) for x in (11.5, 15, 19, 23, 26, 29)]
        _rail(m, edge, .92, WHITE)
        for i in range(5):
            x1, y1, z1 = edge[i]
            x2, y2, z2 = edge[i+1]
            m.rod((x1, y1, z1-.6), (x2, y2, z2-.6), .18, "bow flash", GOLD)
        for x in (-54, -38, -22, -6, 9):
            m.rod((x, s*6, 3.35), (x, s*13.8, 6.35), .86, "tunnel rib", STEEL, 6)
            m.rod((x, s*14.4, 3.62), (x, s*10, 6.24), .9, "outer rib", STEEL, 6)
    _house(m, "cross deck", [(-61.9, 14.7, 17.62, 5.57), (-62.1, 17.5, 19, 6.82),
                              (-62.1, 17.8, 19, 7.96)], [BLUE, WHITE])
    pad = [(-62.2, -15.8), (-58, -19.4), (-28.5, -19.4), (-28.5, 19.4),
           (-58, 19.4), (-62.2, 15.8)]
    m.plate(pad, 7.91, 8.37, "twin landing deck", "flight_deck")
    m.stripe((-61, 0, 8.41), (-28.6, 0, 8.41), .32, GOLD)
    for s in (-1, 1):
        landing_circle(m, -46.6, 9.58*s, 8.37, 8.16)
        m.stripe((-57.6, 18.31*s, 8.43), (-28.7, 18.31*s, 8.43), .3, WHITE)
        for x in (-56, -52, -48, -44, -40, -36, -32):
            m.cbox(x, 18.95*s, 8.45, .85, .34, .17, "deck lamp", "signal_amber")
    _house(m, "twin hangar", [(-28.84, 6.5, 17.4, 7.92), (-28.84, 6.02, 16.9, 14.24),
                               (-29, 6.3, 17.14, 14.65)], [WHITE, BLUE])
    _house(m, "forward galleries",
           [(-8, 29.4, 13, 7.86), (-8, 27, 12.75, 10.04),
            (-8, 26.5, 12.52, 11.41), (-8, 25.6, 12.33, 14.16)],
           [WHITE, "glazing", WHITE], glazed=(1,))
    _house(m, "wide control bridge",
           [(-6, 18, 14.94, 14.1), (-6, 17.85, 14.42, 15.1), (-6.59, 18.84, 15.51, 17.56),
            (-6.72, 19, 15.68, 18.01)], [BLUE, "glazing", WHITE], glazed=(1,))
    _mast(m, 4.82, 18.01, spec["mast_height_m"])
    m.dome(11.17, 0, 18, 1.68, 16)
    for s in (-1, 1):
        y = 9.58*s
        m.cbox(-28.93, y, 11.17, .24, 10.39, 5.85, "hangar opening", GRAPHITE)
        for i in range(7):
            m.cbox(-29.11, y, 8.85+i*.74, .18, 9.95, .62, "shutter", "airframe_light")
        m.cbox(-29.16, y, 13.85, .22, 10.2, .3, "lintel", GOLD)
        for x in (-23, -19, -15, -11, -7, -3):
            for z in (11.1, 11.8, 12.5):
                m.cbox(x, s*(17.4-(z-8)*.08), z, 2.64, .14, .26, "hangar vent", GRAPHITE)
        _rail(m, [(-28, 18.43*s, 7.96), (-10, 18.43*s, 7.96), (8, 18.43*s, 7.96)], 1.04, WHITE)
        m.dome(3.32, 11.78*s, 18, 1.41, 12)
        # Two backswept stacks stand clear of the helicopter landing circles.
        m.vplate([(-18.3, 14.55), (-10.6, 14.55), (-15.7, 21.82), (-21.16, 21.82)],
                 y-1.93, y+1.93, "swept funnel", BLUE)
        m.cbox(-18.43, y, 21.91, 5.73, 3.99, .5, "stack flash", GOLD)
        m.cbox(-18.43, y, 22.36, 5.28, 3.48, .56, "exhaust trunk", GRAPHITE)
        for x in (-20, -18.43, -16.86):
            m.cbox(x, y, 22.68, .86, 3.03, .13, "grille", STEEL)
        for x in (-25, -21, -17, -13):
            m.cylinder(s*3.16, 15.41, x-1.41, x+1.41, .72, 12, "raft capsule", "x", m=WHITE)
        # Course pennants on the bridge roof repeat the gold stack bands.
        m.stripe((6.9, s*6, 18.07), (10.6, s*9.3, 18.07), .87, GOLD)
        m.stripe((6.9, s*12.6, 18.07), (10.6, s*9.3, 18.07), .87, GOLD)
        m.stripe((3.6, s*4.7, 18.07), (7.3, s*8, 18.07), .37, BLUE)
        m.stripe((3.6, s*11.3, 18.07), (7.3, s*8, 18.07), .37, BLUE)


def raptor(m, spec):
    """A low, two-hull skiff with racing stripes, scoop vents and a raised rear wing."""
    length, draft = spec["length_m"], spec["draft_m"]
    for s in (-1, 1):
        hull = m.hull(length, 2.94, draft, 1.66, 2.1, stations=36, transom=.93,
                      fullness=.48, bow_power=1.7, y_offset=3.32*s, name="skiff hull")
        split_hull_materials(hull, draft, deck_material=GRAPHITE, paint=GRAPHITE)
        # The color transition follows the sheer line along each bow.
        for i, face in enumerate(hull.faces):
            if i % 12 in (4, 5, 6, 7) and len(face) == 4:
                hull.face_materials[i] = ORANGE
        points = [_deck_point(hull, x, 0) for x in (5, 7, 9, 11, 12.6)]
        for a, b in zip(points, points[1:]):
            m.stripe(a, b, .17, WHITE)
        for x in (-5.7, -4.9, -4.1):
            y = s*4.779
            m.vplate([(x-.53, .44), (x-.16, .44), (x+.53, 1.57), (x+.16, 1.57)],
                     y-.069, y+.069, "team bars", WHITE)
        m.cbox(-10.8, s*4.12, 1.85, .74, .19, .18, "lane light", "signal_amber")
        for off in (-.61, .61):
            y = s*3.32+off
            duct(m, -13.63, -13.32, .47, .1, y, .55, STEEL, "waterjet outlet")
            m.cylinder(y, .55, -13.53, -13.41, .35, 16, "jet recess", "x", m="rubber")
    _house(m, "tunnel lid", [(-13.04, 6.6, 3.82, 1.53), (-12.67, 6.5, 3.96, 1.98),
                             (-12.38, 5.56, 3.78, 2.46)], [GRAPHITE, ORANGE])
    _house(m, "pilot capsule",
           [(-7.75, 5.74, 2.61, 2.44), (-6.7, 5.12, 2.52, 2.91),
            (-4.78, 2.67, 2.17, 4.46), (-4.62, 2.38, 2.05, 4.76)],
           [WHITE, "glazing", GRAPHITE], glazed=(1,))
    for s in (-1, 1):
        # Angled orange scoops and rear-facing grille blades on the engine covers.
        y = s*2.49
        m.vplate([(-11.85, 2.42), (-6.69, 2.42), (-7.09, 3.75), (-10.56, 3.75)],
                 y-.92, y+.92, "engine cowl", ORANGE)
        for i in range(6):
            m.cbox(-10.31+i*.58, y, 3.78, .35, 1.36, .14, "cooling grille", GRAPHITE)
        m.vplate([(-12.38, 2.45), (-10.10, 2.45), (-11.74, 5.11), (-12.81, 5.11)],
                 y-.14, y+.14, "spoiler post", GRAPHITE)
        foil(m, [(0, -11.33, 1.84, 5.05, .31), (3.45, -11.52, 1.47, 5.25, .17),
                 (4.37, -11.89, 1.13, 5.33, .11)], "stern foil", ORANGE, s)
        m.vplate([(-13.13, 4.88), (-11.87, 4.88), (-11.48, 5.42), (-13.13, 5.94)],
                 4.37*s-.09, 4.37*s+.09, "foil endplate", GRAPHITE)
        m.stripe((-4.22, .72*s, 4.78), (1.87, .72*s, 4.78), .38, ORANGE)
        m.cbox(-2.95, 1.61*s, 4.88, 1.18, .27, .24, "timing light", "signal_amber")
        for shift in (0, .94):
            m.stripe((-2+shift, s*2.78, 2.49), (-3.06+shift, s*3.69, 2.49), .44, WHITE)
    m.rod((-3.82, 0, 4.71), (-4.53, 0, spec["mast_height_m"]), .084, "aerial", STEEL)
    m.cylinder(-3.88, 0, 4.76, 5.14, .25, 10, "lamp", m="signal_amber")


def _canopy(m, x, z, length, width, height, material, trim):
    m.canopy(x, 0, z, length, width, height, material)
    for fraction in (.25, .59, .82):
        # Match the canopy's curved cross-section at the three frames.
        radius = math.sin(math.pi*fraction)**.65
        bow = [(x+(fraction-.5)*length, width*.507*radius*math.cos(angle),
                z+height*radius*math.sin(angle)) for angle in np.linspace(0, math.pi, 17)]
        for a, b in zip(bow, bow[1:]):
            m.rod(a, b, .028, "cockpit bow", trim, 6)


def _race_wing(m, stations, side, bands):
    """Carry the team livery continuously around both sides of each curved wing.

    A station gives span, leading x, chord, centre height, thickness. Each pair in bands
    specifies the end of a coloured strip as a fraction of the changing wing chord.
    """
    chord = [0, .037, .085, .23, .39, .6, .72, .89, 1]
    half_depth = [0, .26, .4, .5, .46, .34, .25, .12, .014]
    cuts = sorted(set(chord+[f for f, _ in bands]))
    profile = [(u, np.interp(u, chord, half_depth)) for u in cuts]
    profile.extend([(u, -v) for u, v in reversed(profile[1:])])
    n = len(profile)
    verts = [(lead-u*length, side*y, z+v*thickness)
             for y, lead, length, z, thickness in stations for u, v in profile]
    faces, paints = [], []
    for i in range(len(stations)-1):
        for j, (u, _) in enumerate(profile):
            k = (j+1) % n
            midpoint = .5*(u+profile[k][0])
            paints.append(next(color for end, color in bands if midpoint <= end))
            a, b = n*i+j, n*i+k
            faces.append((a, b, b+n, a+n))
    faces += [tuple(reversed(range(n))), tuple(range(len(verts)-n, len(verts)))]
    wing = m.add("race wing", verts, faces, bands[0][1], smooth=52)
    wing.face_materials = paints+[bands[0][1], bands[-1][1]]


def comet(m, spec):
    """Forward-swept show jet with nose canards and one high fin."""
    length = spec["length_m"]
    stations = [(u*length, w, h, z) for u, w, h, z in [
        (-.46, .44, .44, .04), (-.43, .54, .56, .04), (-.35, .72, .68, .07),
        (-.28, .79, .76, .08), (-.18, .86, .81, .03), (-.09, .89, .79, .01),
        (.04, .87, .77, .03), (.16, .78, .75, .04), (.23, .67, .65, .01),
        (.31, .52, .54, -.02), (.40, .37, .37, -.03), (.46, .21, .21, -.06),
        (.5, .02, .02, -.11)]]
    body = loft(m, stations, "aerobatic fuselage", WHITE, 32)
    body.face_materials = []
    # Paint the same meridians along each shrinking section. A world-height cut
    # would produce a staircase where the nose slopes below the cockpit sill.
    for index, face in enumerate(body.faces):
        x = body.verts[list(face), 0].mean()
        meridian = index % 32
        if x > .433*length:
            paint = ORANGE
        elif 18 <= meridian < 30:
            paint = BLUE
        elif meridian in (16, 17, 30, 31):
            paint = ORANGE
        else:
            paint = WHITE
        body.face_materials.append(paint)
    _canopy(m, 1.63, .58, 4.46, 1.31, .86, "canopy_gold", BLUE)
    duct(m, -.5*length, -.454*length, .499, .074, 0, .04, STEEL, "tailpipe")
    m.cylinder(0, .04, -.475*length, -.45*length, .401, 24, "jet recess", "x", m="rubber")
    fin = [(.44, -1.96, 3.82, .29), (1.28, -3.45, 2.32, .23),
           (2.71, -4.68, 1.22, .16), (2.99, -4.94, 1.01, .137),
           (3.25, -5.18, .83, .095), (3.48, -5.41, .65, .062)]
    _vertical_foil(m, fin[:3], 0, "swept fin", BLUE)
    _vertical_foil(m, fin[2:4], 0, "fin band", WHITE)
    _vertical_foil(m, fin[3:], 0, "fin cap", ORANGE)
    for s in (-1, 1):
        # Front faces of the two faired intake pods frame the nose from above.
        intake = [(-3.08, .05, .09, -.11), (-2.26, .27, .29, -.08),
                  (-1, .46, .53, -.08), (.3, .46, .53, -.07),
                  (1.13, .39, .44, -.04), (1.32, .35, .4, -.03)]
        loft(m, intake, "intake fairing", ORANGE, 20).translate((0, s*.825, 0))
        m.ellipsoid(1.318, .825*s, -.03, .034, .31, .344, 20, 6, "air intake", "rubber")
        for i in range(4):
            x = -.71+.17*i
            m.cbox(x, s*1.25, .04, .09, .077, .29, "intake slot", GRAPHITE)
        foil(m, [(.38, 3.94, 1.1, -.016, .17), (1.43, 3.4, .78, .11, .1),
                 (2.04, 3.01, .49, .18, .08), (2.2, 2.81, .31, .2, .035)],
             "foreplane", BLUE, s)
        _race_wing(m, [(.47, -.28, 4.08, -.17, .56), (1.24, -.37, 3.51, -.11, .49),
                       (2.02, -.18, 2.96, -.04, .35), (3.58, .39, 1.98, .16, .22),
                       (4.83, .94, 1.26, .34, .16), (5.42, 1.08, .89, .46, .1),
                       (5.62, .97, .5, .51, .075)], s,
                   [(.11, BLUE), (.16, WHITE), (.52, ORANGE), (.58, WHITE), (.64, BLUE),
                    (.74, WHITE), (.81, ORANGE), (.83, GRAPHITE), (1, ORANGE)])
        m.ellipsoid(.74, 5.6*s, .51, .39, .073, .082, 12, 6, "wingtip light", "signal_amber")
        for shift in (0, .34):
            m.rod((-4.29+shift, .105*s, 1.48), (-5.19+shift, .058*s, 2.58),
                  .065, "fin streak", WHITE, 6)


def manta(m, spec):
    """Crescent flying wing with twin dorsal nacelles and upturned tips."""
    length = spec["length_m"]
    body = [(u*length, w, h, z) for u, w, h, z in [
        (-.37, .06, .03, -.04), (-.25, .82, .22, -.04), (-.075, 1.63, .59, .09),
        (.08, 1.82, .8, .13), (.2, 1.65, .97, .13), (.29, 1.32, .92, .11),
        (.36, 1.15, .69, .0), (.43, .77, .45, -.11),
        (.48, .43, .26, -.18), (.5, .13, .09, -.19)]]
    nose = loft(m, body, "central pod", BLUE, 32)
    nose.face_materials = []
    for face in nose.faces:
        x, _, z = nose.verts[list(face)].mean(axis=0)
        nose.face_materials.append(GOLD if x > 4.31 else WHITE if z < -.24 else BLUE)
    _canopy(m, 2.22, .71, 3.35, 2.08, .91, "glazing", GOLD)
    for s in (-1, 1):
        stations = [(0, 4.59, 8.23, -.05, 1.42), (1.15, 4.11, 7.23, .0, 1.48),
                    (2.56, 3.01, 5.65, .035, 1.26), (3.54, 2.19, 4.81, .07, .97),
                    (4.89, 1.11, 4.06, .11, .84), (6.57, -.28, 3.53, .22, .65),
                    (8.1, -1.48, 3.13, .42, .48), (9.27, -2.46, 2.54, .69, .32),
                    (10.09, -3.11, 1.88, 1.02, .23), (10.47, -3.44, 1.45, 1.48, .14)]
        _race_wing(m, stations, s, [(.075, GOLD), (.135, BLUE), (.20, WHITE),
                                    (.24, BLUE), (.31, WHITE), (.72, BLUE),
                                    (.74, GRAPHITE), (.88, BLUE), (.94, GOLD), (1, BLUE)])
        foil(m, [stations[-1], (10.78, -3.87, .94, 2.27, .11),
                 (10.88, -4.16, .62, 2.77, .066)], "raised wingtip", GOLD, s)
        nacelle = [(-3.27, .47, .4, .57), (-2.68, .59, .53, .56),
                   (-1.83, .68, .64, .52), (-.65, .71, .69, .52),
                   (.53, .69, .71, .51), (1.44, .52, .57, .52)]
        y = 2.19*s
        pod = loft(m, nacelle, "dorsal pod", WHITE, 24).translate((0, y, 0))
        pod.face_materials = [GOLD if i // 24 == 0 else WHITE for i in range(len(pod.faces))]
        duct(m, -3.73, -3.19, .443, .083, y, .57, STEEL)
        m.cylinder(y, .57, -3.5, -3.24, .348, 24, "outlet", "x", m="rubber")
        duct(m, 1.59, 1.38, .535, .089, y, .52, GOLD, "intake lip")
        m.cylinder(y, .52, 1.43, 1.47, .458, 24, "intake recess", "x", m="rubber")
        m.ellipsoid(1.48, y, .52, .13, .14, .14, 12, 5, "spinner", STEEL)
        for t in (-2.51, -2.12, -1.73):
            m.cbox(t, y, 1.14+.11*(t+2.12), .16, .56, .064, "cooling slot", BLUE)


BUILDERS = {
    "ex_flagship_meridian": meridian,
    "ex_skiff_raptor": raptor,
    "ex_air_comet": comet,
    "ex_air_manta": manta,
}

"""Shipboard helicopters, in metres. X forward, Y port, Z up.

Original identification models. Only visible structure and motion live
here. Paint, serial marks and mechanical detail are illustrative.
"""

from build_air_subs import body_panel, foil, loft
from build_lifeline_air import BLUE, DARK, GREY, METAL, SIDES, SKIN, WHITE, YELLOW
from build_livery import stencil
from build_relief_air import belt
from build_rescue_air import blade_set, cabin_door, fixed_wheel, hoist, pod, windows
from build_transport_gear import carriage

RED = "cutter_red"


def tail_band(m, boom, x0, x1, side, paint):
    body_panel(m, 1, boom, [(x0, 0), (x1, 0), (x1, 180), (x0, 180)],
               side, paint, "tail band", 10)


def helix(m, spec):
    """Short boxy cabin, tall coaxial head, endplate fins. No tail rotor."""
    warning = spec["id"] == "rfn_aew_ka31"
    earlier = spec["id"] == "cw90_ka27"
    skin = GREY if warning else SKIN if earlier else BLUE
    trim = RED if earlier else WHITE if warning else GREY
    shell = [(-4.22, .40, .54, .39), (-3.68, .89, .91, .22),
             (-3.01, 1.16, 1.19, .05), (-2.15, 1.28, 1.31, 0),
             (1.84, 1.28, 1.31, 0), (2.83, 1.24, 1.26, -.035),
             (3.54, 1.13, 1.19, -.12), (3.99, .98, 1.01, -.24),
             (4.28, .76, .68, -.45), (4.43, .49, .43, -.53),
             (4.51, .13, .15, -.54)]
    loft(m, shell, "cabin", skin, 32)
    loft(m, [(-7.46, .26, .39, .68), (-6.85, .34, .45, .65),
             (-4.3, .59, .53, .52), (-3.3, .75, .60, .35),
             (-2.52, .91, .62, .24)], "tail", skin, 24)
    loft(m, [(-3.9, .27, .22, 1.08), (-2.08, .98, .52, 1.25),
             (.27, 1.11, .74, 1.42), (2.53, .91, .55, 1.38),
             (3.05, .58, .31, 1.18)], "transmission", skin, 24)
    panes = [[(3.09, 3), (3.65, 3), (4.24, 48), (3.06, 47)],
             [(3.05, 50), (4.15, 56), (3.87, 93), (3.08, 90)],
             [(1.99, 55), (2.93, 49), (2.95, 89), (2.02, 89)],
             [(3.22, 96), (3.87, 99), (3.82, 120), (3.22, 118)],
             [(.67, 60), (1.43, 60), (1.42, 91), (.67, 91)],
             [(-.83, 62), (-.21, 62), (-.21, 90), (-.83, 90)]]
    for s in SIDES:
        windows(m, shell, panes, s)
        cabin_door(m, shell, .50, 1.66, s, 1.31, 1.28)
        belt(m, shell, (-3.7, -3., -2.1, .25, 1.8, 2.9, 3.89), 121, 126, s, trim)
        pod(m, (.89, .64*s, 1.55), 3.72, .48, skin)
        m.cylinder(.65*s, 1.58, 2.52, 2.78, .435, 18, "intake lip", "x", m=METAL)
        m.cylinder(.65*s, 1.58, 2.77, 2.80, .37, 18, "inlet", "x", m=DARK)
        m.rod((-.88, s*.77, 1.45), (-1.32, s*1.38, 1.44), .32, "pipe", METAL, 16)
        m.rod((-1.32, s*1.38, 1.44), (-1.34, s*1.41, 1.44), .26, "outlet", DARK, 16)
        for i in range(5):
            m.cbox(-.61+i*.155, 1.114*s, 1.46, .061, .044, .3, "grille", METAL)
        # Long flotation housings above the fixed undercarriage on the Ka-27.
        if not warning:
            m.ellipsoid(-.6, 1.26*s, -.52, 2.91, .35, .29, 22, 7, "float casing", GREY)
            m.rod((-2.3, 1.55*s, -.55), (1.13, 1.55*s, -.55), .04, "seam", METAL)
            fixed_wheel(m, (2.64, s*.91, -.6), (2.65, s*1.16, -1.84), .245)
            fixed_wheel(m, (-1.74, s*1.31, -.51), (-1.97, s*1.68, -1.73), .355)
            m.rod((-1.95, s*1.68, -1.70), (-.95, s*1.15, -.69), .059, "brace", METAL)
        else:
            m.ellipsoid(-1.8, 1.18*s, -.44, 1.29, .45, .57, 22, 7, "gear fairing", skin)
            carriage(m, (-1.75, 1.38*s, -.64), (-1.95, 1.43*s, -1.73), .355, [1])
        foil(m, [(.0, -5.8, 1.51, .64, .19), (2.1, -6.03, 1.10, .66, .11)],
             "tailplane", skin, s)
        m.vplate([(-5.91, -.36), (-6.67, -.49), (-7.2, 1.95),
                  (-6.42, 1.95), (-5.9, .7)], s*2.06-.068, s*2.06+.068, "fin", skin)
        m.vplate([(-6.43, 1.99), (-7.22, 1.99), (-7.16, 1.78), (-6.34, 1.78)],
                 s*2.06-.074, s*2.06+.074, "fin flash", trim)
        # Compact high-contrast bands on the older paint scheme.
        for x in [-2.92, -2.58] if earlier else [-2.75]:
            body_panel(m, 1, shell, [(x+.15, 35), (x+.31, 35), (x+.16, 118), (x, 118)],
                       s, trim, "rear band", 8)
    if warning:
        # The front pair folds together, about a common athwartships axis.
        for s in SIDES:
            m.ellipsoid(2.74, s*1.06, -.64, .76, .36, .44, 20, 7, "gear fairing", skin)
        mark = m.mark()
        for s in SIDES:
            fixed_wheel(m, (2.77, 1.16*s, -.63), (2.85, 1.17*s, -1.84), .245)
        m.add_pivot("LandingGearPivotNose", (2.77, 0, -.63), m.since(mark))
        m.cylinder(.27, 0, -1.53, -1.05, .66, 20, "turntable", m=METAL)
        m.cbox(.27, 0, -1.58, 5.98, 1.35, .17, "folded panel", BLUE)
        for i in range(7):
            m.cbox(-2.67+i*.98, 0, -1.67, .055, 1.37, .054, "array rib", METAL)
        for s in SIDES:
            m.cbox(.27, s*.68, -1.57, 6.09, .068, .21, "array rail", SKIN)
    else:
        m.ellipsoid(3.31, 0, -1.21, 1.06, .93, .51, 24, 9, "chin dome", WHITE if earlier else GREY)
        m.ellipsoid(-3.22, 0, -.84, .78, .44, .43, 18, 6, "stern dome", GREY)
    # Distinct collars and scissors on a single concentric shaft.
    m.cylinder(.28, 0, 1.85, 3.67, .16, 18, "shaft", m=METAL)
    for z in (2.59, 3.63):
        m.cylinder(.28, 0, z-.28, z-.14, .40, 18, "swashplate", m=GREY)
        for s in SIDES:
            m.rod((.28+s*.32, 0, z-.25), (.28+s*.46, 0, z), .046, "link", METAL)
        blade_set(m, (.28, 0, z), 3, 7.94, .54, YELLOW, reverse=z > 3)


def sea_king(m, spec):
    """A rounded boat hull with a sharp forefoot and outboard wheel floats."""
    shell = [(-5.99, .38, .45, .90), (-4.97, .63, .72, .60),
             (-3.82, .92, .95, .41), (-2.36, 1.21, 1.16, .16),
             (-1.77, 1.27, 1.36, .03), (3.73, 1.29, 1.36, .03),
             (4.74, 1.21, 1.28, .06), (5.53, 1.08, 1.10, .04),
             (6.09, .91, .81, -.06), (6.38, .67, .56, -.10),
             (6.58, .38, .25, -.26), (6.68, .06, .045, -.27)]
    loft(m, shell, "cabin", GREY, 36)
    # A step behind the centre of the hull and two hard chines either side.
    keel = [(-2.06, .58, .38, -.67), (-1.69, .62, .49, -.78),
            (-1.56, .67, .72, -.89), (3.69, .66, .71, -.90),
            (4.89, .65, .59, -.81), (6.04, .46, .37, -.57), (6.66, .022, .022, -.28)]
    loft(m, keel, "keel", WHITE, 8)
    boom = [(-10.66, .17, .19, 1.49), (-9.64, .29, .29, 1.44),
            (-8.2, .39, .39, 1.26), (-5.72, .52, .53, .89), (-4.12, .63, .66, .70)]
    loft(m, boom, "boom", GREY, 24)
    m.fin(-8.33, 1.98, .90, 2.84, 1.94, thickness=.28, z0=1.28, m=GREY)
    m.vplate([(-10.15, 3.93), (-11.12, 3.93), (-11.19, 4.16), (-10.27, 4.16)],
             -.15, .15, "fin cap", BLUE)
    foil(m, [(.04, -9.03, 1.68, 1.62, .21), (2.63, -9.39, 1.04, 1.59, .105)],
         "tailplane", GREY)
    m.ellipsoid(.57, 0, 1.21, 3.78, 1.12, .78, 24, 9, "doghouse", GREY)
    m.cylinder(1.49, 0, 1.37, 2.82, .17, 20, "shaft", m=METAL)
    m.cylinder(1.49, 0, 2.38, 2.49, .49, 18, "pitch collar", m=SKIN)
    blade_set(m, (1.49, 0, 2.82), 5, 9.45, .52, YELLOW)
    blade_set(m, (-10.60, -.35, 3.88), 5, 1.57, .25, RED, tail=True, straight=True)
    m.cylinder(-10.60, 3.88, -.36, .19, .18, 16, "hub shaft", "y", m=METAL)
    m.ellipsoid(6.33, 0, -.19, .52, .76, .51, 24, 8, "nose", DARK)
    m.ellipsoid(-2.61, 0, -.92, .73, .67, .52, 20, 7, "belly dome", WHITE)
    fixed_wheel(m, (-3.96, 0, -.22), (-4.14, 0, -1.80), .22)
    m.rod((-3.32, 0, -.42), (-4.09, 0, -1.53), .053, "tail brace", METAL)
    panes = [[(4.74, 3), (5.52, 4), (5.71, 53), (4.75, 47)],
             [(4.76, 51), (5.57, 57), (5.36, 91), (4.79, 91)],
             [(3.68, 52), (4.62, 51), (4.65, 92), (3.72, 91)],
             [(5.06, 97), (5.87, 86), (5.76, 116), (5.01, 124)],
             [(2.27, 62), (3.19, 62), (3.17, 90), (2.3, 90)],
             [(-.28, 63), (.47, 63), (.47, 90), (-.28, 90)],
             [(-1.53, 65), (-.89, 65), (-.89, 90), (-1.53, 90)]]
    for s in SIDES:
        windows(m, shell, panes, s)
        if s < 0:
            cabin_door(m, shell, 2.0, 3.45, s, 1.36, 1.29)
            hoist(m, (3.17, -1.47, .99), .95)
        pod(m, (2.48, s*.61, 1.72), 4.01, .515, GREY)
        m.rod((.46, .59*s, 1.68), (.04, 1.28*s, 1.54), .35, "pipe", METAL, 18)
        m.rod((.04, 1.28*s, 1.54), (.00, 1.34*s, 1.53), .30, "outlet", DARK, 18)
        belt(m, shell, (-4.9, -3.8, -2.32, -1.73, 3.73, 4.7, 5.52, 6.3), 120, 179, s, WHITE)
        for low, high, paint in [(-8.88, -8.06, BLUE), (-7.87, -7.69, WHITE)]:
            tail_band(m, boom, low, high, s, paint)
        stencil(m, "NAVY", shell, -.49, 2.35, 105, 16, s, DARK)
        m.rod((-1.65, s*.69, -1.27), (3.89, s*.68, -1.27), .073, "chine", SKIN)
        m.rod((3.89, s*.68, -1.27), (6.37, s*.29, -.55), .066, "forefoot", SKIN)
        foil(m, [(.58, 1.94, 2.45, -.48, .32), (2.22, 1.55, 1.61, -.40, .21)],
             "sponson wing", GREY, s)
        m.rod((.84, .94*s, .81), (1.29, 2.13*s, -.06), .101, "brace", METAL)
        m.rod((-.77, .94*s, .72), (-.28, 2.13*s, -.16), .073, "brace", METAL)
        m.ellipsoid(.07, s*2.21, -.42, 2.35, .56, .57, 28, 9, "sponson", GREY)
        m.ellipsoid(.06, s*2.21, -.63, 2.04, .55, .49, 24, 8, "float keel", WHITE)
        m.ellipsoid(-.45, s*2.21, -.29, 2.44, .38, .37, 20, 7, "aft fairing", GREY)
        carriage(m, (1.12, s*2.21, -.65), (1.15, s*2.21, -1.69), .33, [2])


def patrol_hawk(m, spec):
    """SH-60K. Extended, taller cabin, stepped nose, naval tailwheel."""
    shell = [(-3.95, .34, .39, .47), (-3.39, .65, .68, .32),
             (-2.65, 1.04, 1.07, .18), (-1.55, 1.24, 1.25, .08),
             (-.6, 1.29, 1.26, .08), (2.35, 1.29, 1.26, .08),
             (3.51, 1.26, 1.17, .03), (4.5, 1.20, 1.13, .01),
             (5.16, 1.06, .98, -.04), (5.61, .93, .73, -.20),
             (6.23, .71, .45, -.32), (6.61, .39, .29, -.32),
             (6.73, .055, .074, -.35)]
    loft(m, shell, "cabin", GREY, 36)
    boom = [(-8.95, .17, .24, 1.04), (-7.25, .22, .26, .93),
            (-4.62, .34, .38, .70), (-3.12, .49, .51, .44), (-2.36, .66, .63, .31)]
    loft(m, boom, "boom", GREY, 24)
    m.ellipsoid(.87, 0, 1.16, 2.98, 1.24, .58, 26, 8, "roof", GREY)
    m.ellipsoid(6.37, 0, -.29, .51, .51, .39, 22, 7, "nose cap", METAL)
    m.ellipsoid(3.14, 0, -1.18, 1.18, .88, .34, 24, 8, "belly fairing", SKIN)
    m.ellipsoid(5.61, -.48, -.80, .31, .32, .34, 20, 7, "nose bubble", SKIN)
    m.ellipsoid(5.82, -.48, -.87, .14, .20, .16, 14, 6, "glass", DARK)
    panes = [[(4.81, 5), (5.70, 4), (5.55, 49), (4.81, 46)],
             [(4.72, 50), (5.53, 54), (5.42, 84), (4.44, 87)],
             [(3.3, 53), (4.6, 50), (4.32, 87), (3.34, 87)],
             [(2.25, 54), (3.1, 54), (3.1, 86), (2.24, 86)],
             [(.84, 58), (1.70, 58), (1.70, 88), (.84, 88)],
             [(-.35, 58), (.63, 58), (.63, 88), (-.35, 88)]]
    for s in SIDES:
        windows(m, shell, panes, s)
        cabin_door(m, shell, -.52, 1.94, s, 1.26, 1.29)
        belt(m, shell, (-2.9, -1.54, -.6, 2.34, 3.5, 4.49, 5.91), 124, 178, s, SKIN)
        tail_band(m, boom, -6.41, -5.85, s, YELLOW)
        pod(m, (-.16, .88*s, 1.37), 3.31, .50, GREY)
        m.ellipsoid(-.61, 1.2*s, -.37, 1.89, .25, .25, 18, 6, "door sill", SKIN)
        m.ellipsoid(-1.23, s*1.235, .25, .365, .048, .365, 18, 7, "roundel", WHITE)
        m.ellipsoid(-1.23, s*1.244, .25, .305, .051, .305, 18, 7, "disc", RED)
        foil(m, [(.08, -7.08, 1.50, .91, .18), (2.12, -7.48, .84, 1., .09)],
             "tailplane", GREY, s)
        fixed_wheel(m, (3.15, s*.91, -.44), (2.87, s*1.66, -1.34), .33)
        m.rod((2.82, 1.61*s, -1.30), (2.09, 1.04*s, -.38), .051, "leg brace", METAL)
        for x in (-.61, -.44, -.27, -.10, .07):
            m.cbox(x, 1.365*s, 1.45, .075, .071, .26, "grille", METAL)
        for x in (2.1, 3.22):
            belt(m, shell, (x, x+.033), 49, 127, s, METAL)
    hoist(m, (1.72, -1.49, 1.01), 1.)
    for s in SIDES:
        fixed_wheel(m, (-2.82, .06*s, -.04), (-2.96, .11*s, -1.425), .245)
    m.fin(-7.88, 1.04, .62, 2.20, .55, z0=.81, thickness=.27, m=GREY)
    m.vplate([(-8.39, 2.81), (-9.05, 2.81), (-9.07, 3.03), (-8.43, 3.03)],
             -.14, .14, "fin cap", SKIN)
    m.cylinder(1.18, 0, 1.38, 2.51, .17, 18, "shaft", m=METAL)
    m.cylinder(1.18, 0, 2.21, 2.29, .43, 16, "collar", m=SKIN)
    m.cylinder(-8.69, 2.71, -.45, .14, .16, 16, "hub shaft", "y", m=METAL)
    blade_set(m, (1.18, 0, 2.51), 4, 8.20, .52, YELLOW)
    blade_set(m, (-8.69, -.45, 2.71), 4, 1.68, .24, RED, tail=True)


BUILDERS = {
    "cw90_ka27": helix, "rfn_helo_ka27": helix, "rfn_aew_ka31": helix,
    "cw90_sh3h": sea_king, "jmsdf_helo_sh60k": patrol_hawk,
}

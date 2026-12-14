"""Original transport, tanker and rescue models for the two editor periods.

The observer uses X forward, Y port, Z up during construction. The markings
are drawn directly on the curved surfaces. All proportions are for the game.
"""
from build_transport_gear import carriage
from build_air_subs import body_panel, duct, foil, landing_leg, loft
from build_lifeline_air import (BLUE, DARK, GREY, METAL, SIDES, SKIN, WHITE,
                                YELLOW, cabin, fin_flash, panel_lines, turbofan)
from build_livery import stencil
from build_rescue_air import (GLASS, ORANGE, blade_set, cabin_door,
                              fixed_wheel, hercules, hoist, pod, windows)
from build_transport_planes import _engine


def belt(m, shell, points, low, high, side, paint):
    """A long stripe in panels, following the changing radius at each station."""
    for x0, x1 in zip(points, points[1:]):
        body_panel(m, 1, shell, [(x0, low), (x1, low), (x1, high), (x0, high)],
                   side, paint, "belt", 4)


def starlifter(m, spec):
    """Stretched, slim fuselage, four narrow fan pods and a high tailplane."""
    shell = cabin(m, spec["length_m"], 2.10, 1.65, SKIN)
    m.ellipsoid(1.22, 0, 1.57, 6.14, 2.6, 1.12, 32, 12, "wing box", SKIN)
    m.ellipsoid(24.59, 0, -.9, 1.05, .86, .60, 20, 10, "nose", METAL)
    m.fin(-13.4, 10.5, 3.57, 10.12, 8.31, z0=2.24, thickness=.54, m=SKIN)
    m.fin(-21.71, 3.57, 3.32, .39, .24, z0=12.36, thickness=.51, m=BLUE)
    stations = [(.66, 5.81, 9.61, 2.19, 1.28), (4.5, 4.39, 8.62, 2.06, 1.04),
                (11.73, .37, 5.92, 1.68, .65), (18.4, -3.43, 3.42, 1.06, .45),
                (24.15, -6.69, 1.41, .62, .18), (24.39, -6.96, 1.08, .60, .12)]
    for s in SIDES:
        foil(m, stations, side=s)
        panel_lines(m, stations, s, 24.05, GREY)
        for x, y, z in [(5.79, 6.58, -.57), (1.97, 13.54, -.84)]:
            turbofan(m, x, y*s, z, 1.04, stations, GREY)
        # Large landing-gear fairings break up the flat stretch below the cabin windows.
        m.ellipsoid(-1.33, s*1.89, -1.33, 6.11, .99, .88, 28, 12, "fairing", SKIN)
        for i in range(6):
            m.cbox(-2.23 + i*.4, s*2.86, -1.27, .26, .054, .16, "vent", METAL)
        foil(m, [(.05, -19.14, 6.09, 12.10, .72), (4.56, -20.94, 4.16, 12.32, .44),
                 (8.28, -23.10, 2.07, 12.52, .22)], "tailplane", SKIN, s)
        fin_flash(m, (-19.78, 0, 4.22), s, 0, .27, 4.39, BLUE)
        stencil(m, "US AIR FORCE", shell, 7.19, 8.06, 78, 13, s, DARK)
        for x in [-9.18, -8.42, -6.89, -6.14, 2.40, 12.68]:
            body_panel(m, 1, shell, [(x, 89), (x+.24, 89), (x+.24, 98), (x, 98)], s, GLASS, "window", 3)
        for low in (115, 141):
            belt(m, shell, [-21.52, -18.92, -15.0, -12.72, -10.5], low, low+1.32, s, METAL)
        carriage(m, (-2.36, 2.22*s, -1.18), (-2.83, 2.4*s, -3.46), .58, (2, 2))
    carriage(m, (16.52, 0, -1.66), (17.13, 0, -3.57), .47, (2,), nose=True)


def extender(m, spec):
    """A period white and grey trijet with a straight-through tail engine."""
    shell = cabin(m, 54.6, 3.09, 1.01, WHITE)
    m.ellipsoid(-1.63, 0, -1.81, 9.45, 3.20, 1.41, 32, 12, "wing fillet", GREY)
    # Split the vertical tail around the inlet, keeping the fan well visible.
    m.fin(-15.06, 10.97, 6.09, 4.5, 3.87, z0=2.19, thickness=.85, m=GREY)
    m.fin(-20.21, 5.94, 2.99, 7.23, 4.78, z0=7.53, thickness=.72, m=WHITE)
    m.fin(-24.99, 2.99, 2.93, .41, .08, z0=14.76, thickness=.74, m=BLUE)
    pod_x, pod_h = -21.61, 6.91
    turbofan(m, pod_x, 0, pod_h, 1.81, None, GREY)
    wing = [(1.21, 6.64, 14.04, -1.69, 1.82), (8.23, 3.06, 10.93, -.92, 1.28),
            (16.69, -2.15, 6.36, -.03, .86), (23.14, -6.37, 3.16, .89, .48),
            (25.19, -7.52, 2.26, 1.27, .34)]
    for s in SIDES:
        points = [-23.85, -21.78, -17.47, -13.41, -10.37, 0., 14.47, 18.89, 21.29, 23.89]
        for lo, hi, paint in [(98, 176, GREY), (83, 97, BLUE), (79.8, 81.6, BLUE)]:
            belt(m, shell, points, lo, hi, s, paint)
        stencil(m, "US AIR FORCE", shell, 7.47, 12.84, 65, 11, s, DARK)
        for x in [13.42, 12.67, -8.6, -9.32, -10.04]:
            body_panel(m, 1, shell, [(x, 85), (x+.3, 85), (x+.3, 93), (x, 93)], s, GLASS, "window", 4)
        foil(m, wing, "low wing", GREY, s)
        panel_lines(m, wing, s, 25.12, BLUE)
        turbofan(m, 4.67, 9.02*s, -3.37, 1.76, wing, GREY)
        fin_flash(m, (-24.21, 0, 9.82), s, 0, .36, 3.43, BLUE)
        foil(m, [(.32, -17.25, 7.55, 2.33, .85), (4.41, -18.88, 6.32, 2.62, .59),
                 (10.63, -23.02, 2.49, 3.16, .29)], "tailplane", GREY, s)
        carriage(m, (-4.1, s*5., -1.28), (-4.83, s*5.47, -5.53), .72, (2, 2))
    carriage(m, (-4.05, 0, -2.23), (-4.36, 0, -5.60), .65, (2,))
    carriage(m, (17.97, 0, -2.67), (18.76, 0, -5.68), .57, (2,), nose=True)


def skibird(m, spec):
    """One independently articulated runner for each wheel assembly."""
    hercules(m, spec)
    for pivot, origin in m.pivots.items():
        if not pivot.startswith("LandingGearPivot"):
            continue
        nose = "Nose" in pivot
        x = 9.72 if nose else -1.54
        y = 0. if nose else (2.05 if origin[1] > 0 else -2.05)
        length, width = (3.13, 1.09) if nose else (5.89, 1.54)
        start = m.mark()
        # Rolled front and rear edges and a central slot for the exposed tyre.
        outline = [(-.49, .05), (-.32, .0), (.31, .0), (.45, .035),
                   (.51, .092), (.50, .11), (.41, .052), (.30, .025),
                   (-.29, .025), (-.49, .076)]
        slot = .329 if nose else .16
        support = (slot + .048) * width
        top = -2.14 if nose else -2.5
        top_x = x - .15 if nose else x
        m.cylinder(top_x, top, y - support, y + support, .069, 8, "crossbar", "y", m=METAL)
        for side in SIDES:
            a, b = sorted([y+side*d*width for d in [slot, .50]])
            m.vplate([(x+dx*length, -3.13+h*length) for dx, h in outline],
                     a, b, "runner", METAL)
            for d in [-.18, .20]:
                m.rod((top_x, y + support * side, top),
                      (x + d*length, y + support * side, -3.06),
                      .047, "runner brace", METAL)
        for u in (-.349, .349):
            m.cbox(x + u*length, y, -3.04, .20*length, 2*support, .12, "runner shoe", METAL)
        for piece in m.since(start):
            piece.pivot = pivot


def spartan(m, spec):
    """Short, tall transport cabin and two nacelles on a high shoulder wing."""
    shell = cabin(m, 22.7, 1.97, 1.43, WHITE)
    m.ellipsoid(10.80, 0, -.65, .85, .97, .61, 28, 9, "nose", DARK)
    m.ellipsoid(.80, 0, 1.48, 4.06, 2.30, 1.13, 28, 9, "saddle", WHITE)
    m.fin(-4.38, 6.15, 2.34, 6.63, 4.38, z0=1.83, thickness=.33, m=ORANGE)
    m.fin(-8.76, 2.34, 2.34, .31, .17, z0=8.46, thickness=.35, m=BLUE)
    wing = [(.87, 3.69, 5.39, 2.12, .81), (5.45, 3.49, 4.64, 2.16, .63),
            (10.82, 2.07, 3.28, 2.37, .45), (13.83, 1.26, 2.31, 2.41, .27),
            (14.39, .76, 1.62, 2.45, .17)]
    for s in SIDES:
        foil(m, wing[:3], "shoulder", WHITE, s)
        foil(m, wing[2:], "wingtip", ORANGE, s)
        panel_lines(m, wing, s, 14.01, BLUE)
        _engine(m, 5.26, s*4.91, 1.31, 6.65, .91, 2.20, 6, s*.47, GREY, WHITE)
        m.ellipsoid(-.67, s*1.69, -1.19, 4.26, .99, 1.08, 26, 10, "gear bay", GREY)
        foil(m, [(.02, -6.53, 4.26, 1.83, .52), (4.63, -8.34, 2.39, 2.33, .34),
                 (6.02, -8.95, 1.87, 2.54, .22)], "tailplane", WHITE, s)
        stencil(m, "COAST GUARD", shell, .35, 6.0, 84, 10, s, DARK)
        fin_flash(m, (-8.19, 0, 2.58), s, 0, .165, 3.85, WHITE)
        for x, w, paint in [(5.25, 1.37, ORANGE), (4.74, .34, BLUE)]:
            body_panel(m, 1, shell, [(x, 12), (x+w, 12), (x+w-1.8, 153), (x-1.8, 153)],
                       s, paint, "service stripe", 9)
        for x in [-3.93, -3.21, 1.92, 2.67]:
            body_panel(m, 1, shell, [(x, 68), (x+.32, 68), (x+.32, 77), (x, 77)],
                       s, GLASS, "window", 4)
        carriage(m, (-1.19, 1.90*s, -1.63), (-1.42, 2.05*s, -2.72), .47, (1, 1))
    carriage(m, (7.31, 0, -1.40), (7.61, 0, -2.77), .42, (2,), nose=True)


def sea_knight(m, spec):
    """Aft ramp, stepped tandem pylons, fixed tricycle gear and three blades per head."""
    shell = [(-7., .37, .33, 1.03), (-6.33, .85, .62, .81),
             (-5.29, 1.07, .87, .49), (-3.52, 1.28, 1.18, .16),
             (-2.79, 1.32, 1.36, .02), (3.9, 1.29, 1.35, .0),
             (5.07, 1.14, 1.27, .0), (5.86, .93, .96, -.09),
             (6.61, .63, .66, -.27), (6.98, .37, .43, -.34), (7.1, .04, .09, -.35)]
    loft(m, shell, "cabin", SKIN, 36)
    # The first fairing blends into the windscreen. The second is taller
    # and set at the very end of the ramp, directly between the engines.
    for fore, x, h in [(True, 4.86, 2.42), (False, -5.76, 3.35)]:
        base = 1.17 if fore else 1.14
        m.ellipsoid(x, 0, base, 1.26, .79, .48, 23, 10, "pylon foot", SKIN)
        m.cylinder(x, 0, base, h-.36, .71 if fore else .90, 24,
                   "pylon", r_top=.50 if fore else .65, m=SKIN)
        m.cylinder(x, 0, h-.42, h-.27, .52 if fore else .68, 24, "cap", m=METAL)
        m.cylinder(x, 0, h-.32, h, .17, 16, "shaft", m=METAL)
        blade_set(m, (x, 0, h), 3, 7.73, .52, YELLOW, reverse=not fore)
    m.cbox(-.33, 0, 1.31, 9.97, .46, .23, "spine", GREY)
    for side in SIDES:
        windows(m, shell, [
            [(5.71, 6), (6.53, 6), (6.16, 54), (5.45, 54)],
            [(5.37, 58), (6.12, 58), (5.83, 90), (4.82, 90)],
            [(4.36, 59), (5.31, 57), (4.72, 90), (4.29, 90)],
            [(6.33, 60), (6.77, 55), (6.79, 94), (5.99, 98)]], side)
        for x in [-2.61, -1.13, .38, 1.98, 3.28]:
            m.ellipsoid(x, side*1.282, .21, .294, .061, .292, 16, 9, "porthole rim", GREY)
            m.ellipsoid(x, side*1.303, .21, .248, .061, .244, 16, 9, "porthole", GLASS)
        cabin_door(m, shell, 1.49, 2.55, side, 1.35, 1.31)
        stencil(m, "NAVY", shell, -.87, 2.24, 106, 16, side, DARK)
        pod(m, (-4.54, side*.85, 1.48), 3.55, .54, SKIN)
        m.ellipsoid(-2.97, side*1.45, -.54, 1.79, .61, .61, 28, 9, "wheel float", GREY)
        m.rod((-3., side*.48, -.49), (-2.49, side*1.53, -.69), .18, "float bracket", SKIN)
        fixed_wheel(m, (-2.94, side*1.57, -.57), (-2.92, side*1.73, -1.65), .36)
        m.rod((-2.09, side*1.63, -.66), (-2.92, side*1.73, -1.57), .062, "brace", METAL)
        m.rod((-5.19, side*.85, .08), (-3.12, side*1.02, -.84), .033, "ramp seam", METAL)
        for i in range(4):
            m.cbox(-5.98 + i*.15, side*.735, 2.41, .088, .075, .29, "intake slot", DARK)
        fixed_wheel(m, (4.42, side*.16, -.98), (4.39, side*.17, -1.72), .29)
    hoist(m, (2.07, -1.54, 1.01), .92)


def pelican(m, spec):
    """Orange tail boom, deep boat bottom and articulated gear beneath broad floats."""
    shell = [(-5.52, .39, .41, .93), (-4.88, .68, .61, .72), (-3.72, .99, .89, .47),
             (-2.62, 1.19, 1.21, .23), (-1.78, 1.24, 1.42, .05),
             (3.58, 1.29, 1.42, 0.), (4.68, 1.25, 1.39, .06),
             (5.72, 1.08, 1.08, .11), (6.26, .84, .78, -.09),
             (6.73, .43, .54, -.21), (6.91, .03, .06, -.19)]
    loft(m, shell, "cabin", WHITE, 36)
    loft(m, [(-10.94, .16, .19, 1.58), (-9.21, .27, .29, 1.51),
             (-6.46, .41, .39, 1.24), (-4.88, .61, .54, .98),
             (-3.10, .66, .64, .61)], "boom", ORANGE, 24)
    m.fin(-8.6, 2.12, .92, 2.86, 1.97, thickness=.29, z0=1.50, m=ORANGE)
    m.ellipsoid(1.16, 0, 1.28, 3.64, 1.15, .64, 28, 9, "transmission", WHITE)
    m.cylinder(1.72, 0, 1.63, 2.74, .21, 18, "shaft", m=METAL)
    blade_set(m, (1.72, 0, 2.74), 5, 9.34, .54, YELLOW)
    blade_set(m, (-10.93, -.29, 4.18), 5, 1.52, .26, YELLOW, True, True)
    m.ellipsoid(6.34, 0, -.42, .69, .65, .53, 22, 10, "nose", DARK)
    for s in SIDES:
        windows(m, shell, [
            [(5.09, 5), (6.21, 6), (5.99, 48), (5.06, 53)],
            [(5.01, 56), (5.92, 52), (5.62, 91), (4.54, 90)],
            [(3.93, 56), (4.95, 57), (4.47, 91), (3.91, 91)],
            [(2.19, 56), (3.31, 56), (3.29, 90), (2.18, 90)],
            [(.64, 57), (1.72, 57), (1.69, 90), (.65, 90)],
            [(-.71, 58), (.19, 58), (.18, 91), (-.73, 91)]], s)
        pod(m, (2.23, .66*s, 1.77), 3.94, .48, WHITE)
        cabin_door(m, shell, 1.97, 3.53, s, 1.42, 1.31)
        # Reinforced keel and the curved forefoot of the boat hull.
        belt(m, shell, [-3.84, -2.06, .2, 3.70, 4.64, 5.75, 6.55], 128, 179.9, s, ORANGE)
        m.rod((-2.16, .48*s, -1.21), (3.64, .49*s, -1.34), .055, "chine", METAL)
        for a, b, paint in [(-2.68, -1.64, ORANGE), (-1.5, -1.34, BLUE)]:
            body_panel(m, 1, shell, [(a+.52, 5), (b+.52, 5), (b-.46, 135), (a-.46, 135)],
                       s, paint, "service stripe", 10)
        stencil(m, "USCG", shell, .31, 2.02, 106, 14, s, DARK)
        foil(m, [(.79, -.45, 2.52, -.31, .29), (2.47, -.99, 1.47, -.24, .19)],
             "strut wing", WHITE, s)
        m.ellipsoid(-1.62, 2.39*s, -.43, 2.14, .56, .67, 28, 10, "float", ORANGE)
        m.ellipsoid(-1.63, 2.39*s, -.22, 2.02, .58, .53, 28, 10, "float cap", WHITE)
        m.rod((-1.54, 2.32*s, -.05), (-1.48, .99*s, .74), .085, "strut", METAL)
        landing_leg(m, (-1.43, 2.39*s, -.68), (-1.47, 2.39*s, -1.80), .34)
    foil(m, [(.04, -9.26, 1.69, 1.49, .19), (2.76, -9.62, .91, 1.57, .12)],
         "tailplane", ORANGE, 1)
    landing_leg(m, (4.27, 0, -1.05), (4.56, 0, -1.86), .28, True)
    hoist(m, (2.82, -1.52, 1.09), 1.)


BUILDERS = {
    "cw90_c141b": starlifter, "cw90_kc10a": extender,
    "cw90_c130h": hercules, "usaf_lc130h": skibird, "uscg_c27j": spartan,
    "cw90_ch46d": sea_knight, "cw90_hh3f": pelican,
}

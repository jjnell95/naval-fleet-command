"""Original, unarmed aircraft for the support and rescue roster.

X forward, Y to port, Z up. Dimensions here are artistic proportions for
the game's observer. The moving assemblies are separate from the livery.
"""
import math

from build_transport_gear import carriage
from build_air_subs import body_panel, foil, landing_leg, loft
from build_lifeline_air import (BLUE, DARK, GREY, METAL, SIDES, SKIN, WHITE,
                                YELLOW, cabin, fin_flash, panel_lines)
from build_transport_planes import _engine
from build_livery import stencil

GLASS = "glazing"
ORANGE = "rescue_orange"


def hoist(m, origin, scale):
    """Cabin-door fairing, hook and grab rails."""
    x, y, z = origin
    first = m.mark()
    m.cbox(-.1, .26, 0, .52, .54, .12, "bracket", METAL)
    m.ellipsoid(.03, 0, 0, .53, .21, .20, 20, 7, "hoist", GREY)
    m.cylinder(-.27, 0, -.33, -.12, .10, 12, "hook", m=YELLOW)
    m.rod((-.77, .12, -.24), (-1.35, .12, -.24), .032, "door rail", METAL)
    for p in [-1.35, -.77]:
        m.rod((p, .12, -.24), (p, .63, -.27), .034, "standoff", METAL)
    for part in m.since(first):
        part.scale((scale, scale, scale)).translate(origin)


def blade_set(m, hub, count, radius, width, tip, tail=False, straight=False, reverse=False):
    """Continuous twisted profiles, with a swept tip and separate cuffs."""
    mark = m.mark()
    m.ellipsoid(*hub, width*.82, width*.82, width*.40, 16, 6, "hub", METAL)
    for i in range(count):
        rows = [(radius*r, width*x, width*w, width*z, width*t) for r, x, w, z, t in (
            (.026, .13, .27, .0, .16), (.081, .26, .43, .09, .21),
            (.115, .37, .86, .16, .21), (.21, .42, .99, .20, .17),
            (.69, .45, 1., .16, .12), (.91, .40, .96, .10, .10),
            (.95, .36, .91, .04, .085), (1., -.05, .64, -.04, .064))]
        for segment, colour in ((rows[:3], METAL), (rows[2:6], DARK),
                                (rows[5:7], tip), (rows[6:], DARK)):
            part = foil(m, segment, "blade", colour)
            if reverse:
                part.rotate((1, 0, 0), math.pi)
            part.rotate((0, 0, 1), math.tau*i/count + (math.pi/count - .26 if reverse else .26))
            if tail:
                part.rotate((1, 0, 0), math.radians(90 if straight else 74))
            part.translate(hub)
    name = "MainRotorPivotCounter" if reverse else "MainRotorPivot"
    if tail:
        name = "TailRotorPivotFlat" if straight else "TailRotorPivot"
    m.add_pivot(name, hub, m.since(mark))


def pod(m, origin, length, radius, paint):
    x, y, z = origin
    shell = [(-.69, .56, .02), (-.61, .58, .02), (-.32, .94, .08),
             (-.06, 1., .08), (.24, .98, .0), (.45, .90, .0), (.49, .77, .0)]
    loft(m, [(length*u, radius*v, radius*v, radius*h) for u, v, h in shell],
         "cowling", paint, 22).translate(origin)
    for end, size in ((.49, .74), (-.69, .56)):
        m.ellipsoid(x+end*length, y, z, .045, radius*size, radius*size,
                    18, 6, "recess", DARK)
    m.ellipsoid(x+.49*length, y, z, radius*.27, radius*.22, radius*.22,
                12, 4, "fairing", METAL)


def windows(m, shell, panes, side):
    for pane in panes:
        body_panel(m, 1, shell, pane, side, GLASS, "cabin glass", 7)


def cabin_door(m, shell, x0, x1, side, height, width):
    for x in [x0, x1]:
        body_panel(m, 1, shell, [(x, 52), (x+.035, 52), (x+.035, 130), (x, 130)],
                   side, METAL, "door edge", 5)
    for edge in [52, 130]:
        body_panel(m, 1, shell, [(x0, edge), (x1, edge), (x1, edge+1.2), (x0, edge+1.2)],
                   side, METAL, "door edge", 4)
    m.cbox(x1-.22, side*(width+.018), -.05*height, .23, .055, .063,
           "door handle", METAL)
    m.rod((x0, side*.82*width, -height*.78), (x1, side*.82*width, -height*.78),
          .04, "cabin step", METAL)
    for x in [x0, x1]:
        m.rod((x, side*.82*width, -height*.78), (x, side*.6*width, -height*.53),
              .035, "step bracket", METAL)


def fixed_wheel(m, hinge, axle, radius):
    x, y, z = axle
    m.rod(hinge, axle, radius*.23, "fixed gear", METAL, 10)
    for factor, thick, paint in [(1, .30, DARK), (.52, .32, GREY), (.24, .36, METAL)]:
        m.cylinder(x, z, y-thick*radius, y+thick*radius, radius*factor, 18,
                   "wheel", "y", m=paint)


def hawk(m, spec):
    coast = spec["id"] == "uscg_mh60t"
    historical = spec["id"] == "cw90_sh60b"
    navy = historical or spec["id"] == "usn_helo_mh60s"
    skin, band, trim = (WHITE, ORANGE, BLUE) if coast else (BLUE, GREY, METAL)
    if navy:
        skin, band, trim = SKIN, GREY, BLUE
    if historical:
        band, trim = BLUE, WHITE
    shell = [(-3.73, .34, .36, .46), (-3.08, .75, .75, .24), (-2.18, 1.08, 1., .09),
             (-1.26, 1.25, 1.16, .02), (-.6, 1.29, 1.18, .01), (2.3, 1.29, 1.18, .01),
             (3.59, 1.26, 1.15, .03), (4.52, 1.20, 1.13, .01),
             (5.11, 1.07, 1.01, -.015), (5.6, .97, .78, -.17),
             (6.02, .68, .49, -.32), (6.27, .27, .20, -.41), (6.31, .05, .06, -.4)]
    loft(m, shell, "cabin", skin, 36)
    loft(m, [(-8.95, .16, .22, 1.04), (-7.25, .22, .24, .93),
             (-4.62, .32, .34, .69), (-3.12, .50, .44, .44), (-2.36, .68, .51, .35)],
         "boom", band if coast else skin, 22)
    m.ellipsoid(1.3, 0, 1.08, 2.93, 1.28, .50, 24, 8, "cabin roof", skin)
    m.ellipsoid(5.85, 0, -.49, .61, .73, .44, 24, 8, "nose", DARK if coast else METAL)
    panes = [[(4.84, 5), (5.69, 6), (5.57, 50), (4.84, 51)],
             [(4.78, 54), (5.56, 54), (5.39, 84), (4.39, 87)],
             [(3.38, 53), (4.68, 54), (4.30, 87), (3.35, 87)],
             [(2.34, 56), (3.10, 56), (3.11, 88), (2.37, 88)],
             [(1.02, 58), (1.87, 58), (1.87, 89), (1.02, 89)],
             [(.02, 58), (.86, 58), (.86, 89), (.02, 89)]]
    for s in SIDES:
        windows(m, shell, panes, s)
        cabin_door(m, shell, -.19, 2.07, s, 1.18, 1.29)
        for start, end, paint in [(-2.74, -1.73, band), (-1.57, -1.37, trim)]:
            body_panel(m, 1, shell, [(start+.78, 24), (end+.78, 24),
                       (end-.14, 148), (start-.14, 148)], s, paint, "aft stripe", 10)
        body_panel(m, 1, shell, [(3.32, 94), (5.45, 90), (5.07, 129), (3.15, 129)],
                   s, band, "forward panel", 7)
        pod(m, (.05, .88*s, 1.28), 3.32, .51, band if coast else skin)
        m.ellipsoid(-.38, 1.2*s, -.22, 1.98, .24, .25, 18, 6, "door sill", skin)
        foil(m, [(.10, -7.19, 1.37, .91, .16), (2.12, -7.48, .84, 1.0, .08)],
             "tailplane", band if coast else skin, s)
        fixed_wheel(m, (3.12, s*.90, -.45), (2.76, s*1.65, -1.34), .33)
        if coast:
            foil(m, [(1.05, -1.28, .90, -.1, .17), (2.12, -1.37, .52, -.08, .1)],
                 "outboard step", skin, s)
            m.ellipsoid(-1.37, 1.86*s, -.36, 1.24, .32, .38, 22, 8, "float", band)
        service = "USCG" if coast else "NAVY" if navy else "USAF"
        stencil(m, service, shell, 1.02, 1.39, 104, 13, s, DARK if coast or navy else GREY)
        m.rod((2.65, 1.48*s, -1.21), (2.12, 1.04*s, -.36), .045, "leg brace", METAL)
        for x in (-.64, -.39, -.14, .11, .36):
            m.cbox(x, 1.38*s, 1.28, .067, .059, .28, "grille", METAL)
    hoist(m, (1.74, -1.48, .90), 1.)
    if coast or historical:
        fixed_wheel(m, (-2.45, 0, .04), (-2.71, 0, -.93), .24)
    else:
        fixed_wheel(m, (-7.08, 0, .86), (-7.41, 0, -.21), .25)
    m.fin(-7.88, 1.04, .62, 2.20, .55, z0=.81, thickness=.27, m=band if coast else skin)
    m.vplate([(-8.18, 1.95), (-8.94, 1.95), (-8.96, 2.19), (-8.24, 2.19)],
             -.14, .14, "fin stripe", YELLOW if historical else skin if coast else band)
    m.cylinder(1.18, 0, 1.12, 2.36, .17, 18, "rotor shaft", m=METAL)
    blade_set(m, (1.18, 0, 2.36), 4, 8.18, .49, YELLOW)
    blade_set(m, (-8.69, -.39, 2.71), 4, 1.68, .24, WHITE, True)


def shroud(m, centre, paint=ORANGE, blades=10):
    """A hollow fin with a bevel around the fan. Both sides have a real opening."""
    x, y, z = centre
    count = 40
    angles = [math.tau*i/count for i in range(count)]
    # Start inside the lip and trace its cross-section back to the bore.
    profile = [(.57, -.13), (.61, -.19), (.74, -.16), (.83, -.06),
               (.83, .06), (.74, .16), (.61, .19), (.57, .13)]
    vertices, faces = [], []
    for r, dy in profile:
        vertices.extend((x+r*math.cos(a), y+dy, z+r*math.sin(a)) for a in angles)
    for i in range(len(profile)):
        for k in range(count):
            a, b = i*count, ((i+1) % len(profile))*count
            n = (k+1) % count
            faces.append((a+k, b+k, b+n, a+n))
    m.add("fenestron rim", vertices, faces, paint, 60)
    m.rod((x-.61, .14, z), (x+.61, .14, z), .05, "fan brace", WHITE)
    m.rod((x, .14, z+.6), (x, .14, z-.6), .05, "fan brace", WHITE)
    m.cylinder(x, z, -.14, .19, .12, 16, "hub", "y", m=GREY)
    mark = m.mark()
    for i in range(blades):
        blade = foil(m, [(.09, .047, .094, 0, .043), (.55, .09, .12, 0, .026)],
                     "fenestron blade", DARK)
        blade.rotate((0, 0, 1), math.tau*i/blades).rotate((1, 0, 0), math.pi/2).translate(centre)
    m.add_pivot("TailRotorPivotFlat", centre, m.since(mark))


def dolphin(m, spec):
    panther = spec["id"] == "fra_helo_panther"
    period = spec["id"] == "cw90_hh65a"
    haitun = spec["id"] == "pla_helo_z9c"
    skin = GREY if haitun else SKIN if panther else WHITE if period else ORANGE
    shell = [(-2.39, .28, .32, .39), (-1.81, .62, .64, .10),
             (-1.15, .90, .85, -.05), (-.5, 1.03, .93, -.05), (.6, 1.06, .94, -.06),
             (1.78, 1.03, .96, -.05), (2.41, .98, .92, -.08), (2.82, .92, .83, -.16),
             (3.16, .79, .68, -.25), (3.44, .57, .48, -.36), (3.61, .33, .33, -.39),
             (3.68, .04, .07, -.39)]
    loft(m, shell, "cabin", skin, 36)
    loft(m, [(-5.93, .21, .21, .83), (-4.1, .23, .25, .66),
             (-2.32, .32, .31, .41), (-1.74, .44, .43, .31)], "boom", ORANGE if period else skin, 22)
    m.ellipsoid(.28, 0, .89, 1.86, .88, .49, 24, 10, "engine deck", skin)
    panes = [[(2.06, 3), (3.14, 3), (3.1, 41), (2.22, 45)],
             [(2.18, 49), (3.08, 45), (2.90, 88), (1.76, 92)],
             [(.97, 49), (2.06, 50), (1.67, 92), (.99, 92)],
             [(1.72, 97), (2.89, 93), (2.64, 124), (1.77, 127)],
             [(-.05, 56), (.72, 56), (.73, 93), (-.05, 93)],
             [(-.89, 56), (-.19, 56), (-.18, 93), (-.88, 93)]]
    for s in SIDES:
        pod(m, (.04, s*.55, .95), 2.13, .32, skin)
        windows(m, shell, panes, s)
        cabin_door(m, shell, -1., .84, s, .95, 1.04)
        body_panel(m, 1, shell, [(-1.78, 42), (-1.25, 42), (-1.63, 142), (-2.11, 142)],
                   s, BLUE if haitun else GREY if panther else ORANGE if period else WHITE, "diagonal stripe", 9)
        body_panel(m, 1, shell, [(-1.18, 42), (-1.07, 42), (-1.44, 142), (-1.54, 142)],
                   s, BLUE, "diagonal stripe", 7)
        foil(m, [(.14, -3.77, .74, .73, .15), (1.68, -4.07, .52, .85, .08)],
             "tailplane", skin, s)
        m.fin(-4.01, .61, .28, .83, .23, y=1.63*s, z0=.72, thickness=.056, m=skin)
        m.ellipsoid(-.59, .87*s, -.59, 1., .22, .27, 18, 6, "sponson", skin)
        landing_leg(m, (-.75, .81*s, -.58), (-.86, s*1.09, -1.26), .23)
        if haitun:
            body_panel(m, 1, shell, [(-.93, 102), (.71, 102), (.71, 107), (-.93, 107)],
                       s, BLUE, "door stripe", 6)
            # Small, high stub wings and the raised lip of the lateral float.
            foil(m, [(.77, -.48, .79, -.12, .135), (1.9, -.56, .58, -.07, .095)],
                 "stub", SKIN, s)
            m.ellipsoid(-.52, s*1.03, -.59, 1.17, .29, .18, 20, 7, "float", BLUE)
        else:
            stencil(m, "MARINE" if panther else "USCG", shell, -.094, 1.28 if panther else 1.17, 106, 13, s, DARK)
        body_panel(m, 1, shell, [(3.12, 64), (3.56, 48), (3.52, 98), (3.23, 87)],
                   s, DARK, "nose inset", 7)
        for x in (-.71, -.51, -.31, -.11):
            m.cbox(x, .86*s, .97, .064, .058, .23, "grille", DARK)
    hoist(m, (.57, -1.23, .75), .73)
    landing_leg(m, (2.54, 0, -.59), (2.76, 0, -1.3), .19, True)
    if panther:
        m.ellipsoid(3.44, 0, -.40, .68, .68, .56, 20, 8, "nose", BLUE)
    if haitun:
        m.ellipsoid(3.65, 0, -.52, .79, .72, .52, 24, 9, "chin dome", SKIN)
        m.ellipsoid(3.6, 0, -.73, .69, .66, .34, 22, 7, "lower fairing", BLUE)
    shroud(m, (-6.56, 0, 1.06), ORANGE if period else skin, 11 if haitun else 10)
    m.vplate([(-5.94, 1.35), (-6.54, 2.48), (-7.16, 2.48), (-7.27, 1.39),
              (-6.86, 1.76), (-6.33, 1.76)], -.118, .118, "fin", skin)
    m.vplate([(-6.44, 2.31), (-7.17, 2.31), (-7.15, 2.51), (-6.55, 2.51)],
             -.122, .122, "fin cap", "hazard_red" if panther or haitun else WHITE)
    m.cylinder(.48, 0, 1.21, 1.86, .125, 18, "rotor shaft", m=METAL)
    blade_set(m, (.48, 0, 1.86), 4, 5.82, .36, YELLOW)


def stallion(m, spec):
    dragon = spec["id"] == "usn_mh53e"
    skin = BLUE if dragon else SKIN
    shell = [(-7.18, .71, .59, 1.11), (-5.86, 1.47, 1.12, .65),
             (-4.74, 1.68, 1.42, .35), (-3., 1.81, 1.79, .06),
             (3.60, 1.88, 1.91, .0), (5.14, 1.85, 1.87, -.02),
             (6.62, 1.76, 1.8, -.1), (7.36, 1.63, 1.65, -.18),
             (7.92, 1.36, 1.26, -.39), (8.37, 1.03, .83, -.58),
             (8.64, .56, .54, -.61), (8.74, .05, .055, -.6)]
    loft(m, shell, "wide cabin", skin, 40)
    loft(m, [(-13.90, .40, .42, 2.20), (-11.09, .53, .52, 1.99),
             (-8.95, .68, .65, 1.65), (-6.06, 1.05, .93, 1.15),
             (-4.7, 1.33, 1.13, .66)], "boom", skin, 24)
    m.ellipsoid(1.22, 0, 1.67, 4.51, 1.76, 1.08, 24, 10, "engine deck", skin)
    pod(m, (-2.01, 0, 2.11), 4.75, .67, skin)
    m.ellipsoid(8.1, 0, -.79, 1.02, 1.02, .77, 24, 8, "nose", BLUE)
    panes = [[(6.79, 4), (7.97, 4), (7.88, 43), (6.89, 46)],
             [(6.74, 49), (7.82, 48), (7.38, 80), (6.24, 84)],
             [(5.10, 53), (6.57, 51), (6.07, 84), (5.14, 82)],
             [(6.46, 89), (7.64, 85), (7.24, 119), (6.47, 122)]]
    for s in SIDES:
        windows(m, shell, panes, s)
        cabin_door(m, shell, 3.05, 4.84, s, 1.90, 1.85)
        for x in [-3.56, -2.05, -.49, 1.04, 2.37, 3.97]:
            m.cylinder(x, .43, s*1.79-.047, s*1.79+.047, .27, 16, "porthole", "y", m=GLASS)
        pod(m, (1.71, s*1.49, 1.73), 4.90, .79, skin)
        if dragon:
            float_body = [(-6.12,.1,.11,-.64), (-5.14,.69,.58,-.73), (-3.84,.91,.78,-.86),
                          (2.21,.96,.78,-.86), (4.51,.88,.74,-.78), (5.20,.57,.46,-.76),
                          (5.70,.12,.11,-.76)]
        else:
            float_body = [(-5.1,.1,.12,-.82), (-4.63,.49,.45,-.84), (-3,.66,.67,-.89),
                          (2.21,.68,.71,-.85), (3.8,.60,.64,-.83), (4.46,.38,.49,-.87),
                          (4.87,.07,.11,-.89)]
        loft(m, float_body, "sponson", skin if dragon else GREY, 26).translate((0, s*1.83, 0))
        edge = 2.75 if dragon else 2.44
        m.rod((-3.49, s*edge, -.72), (2.69, s*(edge+.01), -.73), .054, "rub strip", METAL if dragon else skin)
        landing_leg(m, (-1.32, s*1.95, -1.2), (-1.61, s*2.19, -2.17), .43)
        m.rod((-5.8, s*.86, -.03), (-3.63, s*1.04, -1.16), .06, "ramp edge", METAL)
        stencil(m, "NAVY" if dragon else "MARINES", shell, -.29, 3.63, 91.5, 11.0, s, GREY if dragon else METAL)
        for x in (-1.85, -.82, .21, 1.24, 2.27, 3.18):
            m.cbox(x, (edge+.05)*s, -.91, .075, .046, .19, "sponson stud", METAL)
        for x in (.31, .55, .79, 1.03, 1.27):
            m.cbox(x, 2.26*s, 1.75, .068, .07, .45, "grille", METAL)
        m.rod((3.36, s*1.73, .77), (4.76, s*1.78, .77), .044, "door track", METAL)
    landing_leg(m, (6.44, 0, -1.28), (6.92, 0, -2.26), .34, True)
    m.fin(-12.11, 1.79, 1.17, 3.20, 1.44, z0=2.07, thickness=.42, m=skin)
    m.fin(-13.53, 1.19, 1.1, .32, .14, z0=5.24, thickness=.43, m=YELLOW if dragon else BLUE)
    foil(m, [(.09, -13.01, 1.96, 4.41, .25), (1.7, -13.28, 1.84, 4.40, .19),
             (4.96, -13.88, 1.14, 4.41, .10)], "tailplane", skin, 1)
    m.cylinder(1.76, 0, 2.32, 3.60, .25, 22, "rotor shaft", m=METAL)
    blade_set(m, (1.76, 0, 3.6), 7, 11.99, .77, GREY)
    blade_set(m, (-14.02, -.43, 4.83), 4, 2.34, .38, YELLOW, True, True)


def hercules(m, spec):
    # Short cabin and independently positioned undercarriage. Kept separate
    # from the stretched Air Force transport so all four props clear the body.
    air_force = spec["id"] != "usmc_kc130j"
    polar = spec["id"] == "usaf_lc130h"
    blades = {"cw90_c130h": 4, "usaf_lc130h": 8}.get(spec["id"], 6)
    flash = ORANGE if polar else BLUE
    shell = cabin(m, 29.8, 2.06, 1.0, SKIN)
    m.fin(-6.1, 7.22, 2.41, 6.69, 5.56, z0=1.24, thickness=.39, m=ORANGE if polar else SKIN)
    m.fin(-11.65, 2.41, 2.16, .37, .27, z0=7.92, thickness=.39, m=METAL)
    m.ellipsoid(1.26, 0, 1.35, 4.49, 2.23, 1.05, 26, 10, "saddle", SKIN)
    station = [(.51, 4.06, 6.21, 1.76, .96), (6.25, 3.92, 5.68, 1.9, .73),
               (11.42, 3.05, 4.45, 2., .53), (17.77, 1.78, 3.04, 2.14, .34),
               (19.92, 1.22, 2.31, 2.21, .21), (20.24, .97, 1.92, 2.24, .16)]
    for s in SIDES:
        stencil(m, "USAF" if air_force else "MARINES", shell, 3.01, 4.16, 85, 13, s, METAL)
        if air_force and blades != 4:
            for a, b in [(-5.18, -4.57), (-4.27, -4.14)]:
                body_panel(m, 1, shell, [(a, 23), (b, 23), (b-.48, 122), (a-.48, 122)], s,
                           flash, "rear stripe")
        for x in [-3.0, -2.22, -1.44]:
            body_panel(m, 1, shell, [(x, 80), (x+.29, 80), (x+.29, 89), (x, 89)],
                       s, GLASS, "cargo window", 4)
        if polar:
            foil(m, station[:3], material=SKIN, side=s)
            foil(m, station[2:4], material=ORANGE, side=s)
            foil(m, station[3:], material=SKIN, side=s)
        else:
            foil(m, station, material=SKIN, side=s)
        panel_lines(m, station, s, 19.72, GREY)
        for x, y, z, phase in [(5.62, 5.09, 1.29, .18), (4.88, 10.09, 1.37, .56)]:
            _engine(m, x, s*y, z, 7., .82, 2.09, blades, s*phase, SKIN, YELLOW, paddle=blades == 4)
        m.ellipsoid(-.29, s*1.84, -1.12, 4.62, .81, .92, 24, 9, "sponson", SKIN)
        foil(m, [(.06, -8.16, 5.19, 1.29, .67), (4.7, -9.71, 3.45, 1.62, .41),
                 (7.97, -11.43, 2.67, 1.89, .21)], "tail", SKIN, s)
        fin_flash(m, (-10.55, 0, 2.22), s, 0, .20, 3.34, BLUE if blades == 6 and air_force else GREY)
        carriage(m, (-1.32, 1.86*s, -1.16), (-1.54, 2.05*s, -2.65), .55, (1, 1))
    carriage(m, (9.32, 0, -1.27), (9.72, 0, -2.74), .46, (2,), nose=True)


def sentry(m, spec):
    """Short high-wing transport with a rising loading ramp and an orange tail."""
    shell = cabin(m, 21.0, 1.49, 1.47, WHITE)
    m.fin(-4.94, 4.99, 1.96, 5.23, 2.97, z0=1.27, thickness=.29, m=ORANGE)
    m.fin(-7.89, 2., 1.83, .28, .19, z0=6.43, thickness=.31, m=BLUE)
    m.ellipsoid(.68, 0, 1.27, 3.75, 1.69, .85, 26, 8, "saddle", WHITE)
    m.ellipsoid(10.07, 0, -.52, .58, .63, .45, 16, 8, "nose", DARK)
    wing = [(.01,3.54,4.32,1.58,.72), (4.2,3.32,4.22,1.55,.61),
            (8.2,2.98,3.11,1.73,.36), (12.89,2.35,1.39,2.15,.17)]
    for s in SIDES:
        foil(m, wing, "wing", WHITE, s)
        panel_lines(m, wing, s, 12.89, ORANGE)
        _engine(m, 4.45, s*4.26, .93, 5.05, .68, 1.76, 4, s*.47, WHITE, YELLOW)
        foil(m, [(.02,-6.59,3.46,2.13,.46), (5.47,-8.18,1.61,2.53,.18)],
             "tailplane", WHITE, s)
        fin_flash(m, (-7.66,0,1.65), s, 0, .15, 3.11, BLUE)
        for a, b, paint in [(4.01,4.98,ORANGE), (3.67,3.87,BLUE)]:
            body_panel(m, 1, shell, [(a,8),(b,8),(b-1.18,157),(a-1.18,157)], s,
                       paint, "diagonal stripe", 14)
        stencil(m, "USCG", shell, -.22, 3.07, 88, 18, s, BLUE)
        for x in (-4.01, -2.56, -1.21, .14, 1.49):
            body_panel(m, 1, shell, [(x,51),(x+.36,51),(x+.36,68),(x,68)], s, GLASS, "window")
        m.ellipsoid(-.34, 1.42*s, -.92, 3.13, .61, .65, 22, 8, "wheel housing", WHITE)
        carriage(m, (-.63,1.42*s,-1.09), (-.91,1.66*s,-2.05), .417, (1, 1))
    carriage(m, (6.60,0,-1.06), (6.96,0,-2.15), .317, (2,), nose=True)


BUILDERS = {
    "usaf_hc130j": hercules,
    "uscg_hc144b": sentry,
    "usn_mh53e": stallion,
    "cw90_sh60b": hawk, "pla_helo_z9c": dolphin,
    "usn_helo_mh60s": hawk,
    "usaf_hh60w": hawk,
    "uscg_mh60t": hawk,
    "cw90_hh65a": dolphin,
    "uscg_mh65e": dolphin,
    "fra_helo_panther": dolphin,
    "usmc_ch53k": stallion,
    "usmc_kc130j": hercules,
}

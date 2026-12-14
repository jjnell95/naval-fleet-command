"""Original shipboard helicopter models for the observer and reference cards.

Cross-sections run forward along X. Window frames and service lettering
follow the cabin skin. The folded and running models share pivot points.
"""
from build_air_subs import body_panel, foil, landing_leg, loft
from build_lifeline_air import BLUE, DARK, GREY, METAL, SIDES, SKIN, WHITE, YELLOW
from build_rescue_air import (blade_set, cabin_door, fixed_wheel, hoist, pod,
                              stencil, windows)


def tail(m, root, tip, width, blade, cap, side):
    x0, z0 = root
    x1, z1 = tip
    length = x0-x1
    loft(m, [(x1+.12, .17, .16, z1-.74), (x1+.95, .22, .24, z1-.86),
             (x0-.45*length, width*.48, width*.56, z0+(z1-.85-z0)*.44),
             (x0, width, width*.97, z0)], "tail boom", SKIN, 24)
    for s in SIDES:
        foil(m, [(.07, x1+1.92, 1.16, z1-.92, .21), (2.05, x1+1.60, .62, z1-.83, .084)],
             "horizontal stabilizer", SKIN, s)
    m.vplate([(x1-.42, z1+.36), (x1+.35, z1+.36), (x1+1.32, z1-.90),
              (x1+.26, z1-1.05)], -.16, .16, "tail", SKIN)
    m.vplate([(x1-.4, z1+.32), (x1+.41, z1+.32), (x1+.56, z1+.096),
              (x1-.27, z1+.096)], -.169, .169, "flash", cap)
    m.cylinder(x1, z1, -.38, .38, .13, 12, "tail hub", "y", m=METAL)
    blade_set(m, (x1, side*.38, z1), 4, blade, blade*.144, YELLOW, True, True)


def cabin(m, shell, nose, rear, width, height, name, s):
    f = nose
    panes = [[(f*.68, 4), (f*.88, 4), (f*.87, 42), (f*.69, 44)],
             [(f*.684, 49), (f*.86, 47), (f*.78, 85), (f*.592, 85)],
             [(f*.415, 49), (f*.652, 48), (f*.568, 86), (f*.405, 85)],
             [(f*.195, 57), (f*.366, 56), (f*.366, 88), (f*.19, 88)],
             [(.01, 57), (f*.157, 57), (f*.157, 88), (.01, 88)],
             [(f*.59, 91), (f*.77, 91), (f*.71, 110), (f*.59, 110)]]
    windows(m, shell, panes, s)
    cabin_door(m, shell, -.21, f*.385, s, height, width)
    for x in [-.93, rear+.67]:
        body_panel(m, 1, shell, [(x-.31, 61), (x+.31, 61), (x+.31, 87), (x-.31, 87)],
                   s, "glazing", "porthole")
    stencil(m, name, shell, f*.175, f*.336, 101, 10, s, BLUE)
    for x, w, paint in [(.11, .37, BLUE), (.62, .10, WHITE)]:
        body_panel(m, 1, shell, [(rear-.47+x, 24), (rear-.47+x+w, 24),
                   (rear-.97+x+w, 138), (rear-.97+x, 138)], s, paint, "aft band")
    m.rod((f*.408, s*width*.95, height*.17), (f*.408, s*width*.81, -height*.69),
          .026, "door frame", METAL)
    m.cbox(f*.49, s*width*.981, -.10, .23, .07, .05, "latch", METAL)


def merlin(m, spec):
    # Pronounced chin and a wide, deep cabin with three cowlings and long sponsons.
    shell = [(-6.19, .47, .47, 1.07), (-5.48, .85, .67, .75),
             (-4.52, 1.13, .92, .46), (-3.27, 1.43, 1.36, .12),
             (-1.05, 1.54, 1.51, 0), (2.93, 1.54, 1.50, .02), (4.39, 1.48, 1.46, .02),
             (5.28, 1.39, 1.39, -.07), (5.97, 1.31, 1.26, -.22),
             (6.46, 1.17, .92, -.45), (7.07, .69, .67, -.56),
             (7.29, .26, .37, -.59), (7.35, .09, .13, -.60)]
    loft(m, shell, "cabin", SKIN, 40)
    m.ellipsoid(5.87, 0, -1.09, 1.64, 1.21, .62, 24, 8, "chin", BLUE)
    m.ellipsoid(-.22, 0, 1.28, 4.42, 1.42, .82, 20, 10, "housing", SKIN)
    pod(m, (-1.22, 0, 1.97), 4.43, .68, GREY)
    for s in SIDES:
        cabin(m, shell, 7.35, -3.06, 1.54, 1.51, "NAVY", s)
        pod(m, (1.03, s*1.13, 1.72), 3.69, .59, SKIN)
        for j in range(7):
            m.cbox(.07+j*.19, s*1.69, 1.73, .089, .055, .41, "louvre", METAL)
        m.ellipsoid(-1.27, s*1.70, -.99, 2.88, .57, .50, 22, 8, "sponson", SKIN)
        m.ellipsoid(-1.06, s*1.77, -1.24, 1.53, .49, .34, 20, 8, "well", GREY)
        landing_leg(m, (-1.68, s*1.89, -1.26), (-1.92, s*2.02, -2.14), .41)
    if spec["id"] == "rn_aew_crowsnest":
        m.cbox(.25, 1.74, .15, 1.14, 1.35, .63, "fairing", SKIN)
        m.ellipsoid(.25, 2.55, .02, 1.32, 1.0, 1.20, 24, 12, "side cover", BLUE)
    hoist(m, (2.49, -1.81, 1.10), 1.10)
    landing_leg(m, (4.52, 0, -1.17), (4.85, 0, -2.21), .34, True)
    tail(m, (-4.11, .83), (-11.89, 2.90), .70, 1.98, WHITE, -1)
    m.cylinder(1.03, 0, 1.84, 3.21, .207, 14, "shaft", m=METAL)
    blade_set(m, (1.03, 0, 3.21), 5, 9.31, .55, GREY)


def nh90(m, spec):
    shell = [(-4.78, .28, .28, .96), (-4.16, .64, .52, .70),
             (-3.04, .99, .90, .31), (-1.94, 1.32, 1.19, .04),
             (.27, 1.38, 1.21, .03), (2.16, 1.38, 1.20, .03),
             (3.73, 1.34, 1.21, -.01), (4.19, 1.25, 1.08, -.06),
             (4.94, 1.06, .82, -.29), (5.48, .67, .54, -.48),
             (5.81, .28, .25, -.48), (5.91, .05, .08, -.49)]
    loft(m, shell, "cabin", SKIN, 16)
    m.ellipsoid(5.39, 0, -.64, .75, .8, .42, 20, 8, "nose", GREY)
    m.ellipsoid(-.09, 0, 1.11, 3.25, 1.36, .66, 22, 8, "housing", SKIN)
    for s in SIDES:
        cabin(m, shell, 5.91, -2.31, 1.38, 1.21, "MARINE", s)
        pod(m, (.32, 1.06*s, 1.32), 3.05, .51, SKIN)
        for j in range(5):
            m.cbox(.21+.19*j, s*1.56, 1.36, .077, .043, .25, "inset", METAL)
        m.ellipsoid(-1.27, s*1.27, -.85, 1.92, .41, .39, 16, 7, "sponson", SKIN)
        landing_leg(m, (-1.25, s*1.36, -.91), (-1.68, s*1.66, -1.68), .334)
    hoist(m, (2.02, -1.52, 1.0), .9)
    landing_leg(m, (3.89, 0, -.91), (4.16, 0, -1.75), .264, True)
    tail(m, (-3.21, .61), (-9.55, 2.40), .57, 1.58, BLUE, 1)
    m.cylinder(.72, 0, 1.26, 2.46, .19, 14, "shaft", m=METAL)
    blade_set(m, (.72, 0, 2.46), 4, 8.14, .49, WHITE)


def wildcat(m, spec):
    shell = [(-3.60, .34, .34, .53), (-2.81, .61, .52, .4),
             (-2.11, .99, .94, .12), (-1.21, 1.108, 1.1, .04),
             (2.39, 1.12, 1.12, 0), (3.05, 1.03, 1., -.02),
             (3.76, .81, .72, -.17), (4.23, .47, .49, -.32), (4.44, .05, .12, -.32)]
    loft(m, shell, "cabin", SKIN, 24)
    m.ellipsoid(4.02, 0, -.49, .88, .88, .63, 24, 8, "nose", BLUE)
    m.ellipsoid(.69, 0, 1.03, 2.23, 1.07, .59, 20, 8, "cowling", SKIN)
    for s in SIDES:
        cabin(m, shell, 4.44, -1.96, 1.12, 1.11, "NAVY", s)
        pod(m, (.08, .69*s, 1.26), 2.49, .39, SKIN)
        m.ellipsoid(-.93, s*1.13, -.62, 1.14, .44, .36, 16, 8, "sponson", GREY)
        fixed_wheel(m, (-.58, s*1.23, -.56), (-.85, s*1.66, -1.43), .31)
    fixed_wheel(m, (2.72, 0, -.68), (2.96, 0, -1.49), .25)
    hoist(m, (1.48, -1.30, .88), .76)
    tail(m, (-2.23, .27), (-7.72, 1.97), .49, 1.11, YELLOW, 1)
    m.cylinder(.59, 0, 1.37, 2.03, .16, 12, "shaft", m=METAL)
    blade_set(m, (.59, 0, 2.03), 4, 6.33, .39, GREY)


BUILDERS = {
    "rn_helo_merlin_hm2": merlin,
    "rn_aew_crowsnest": merlin,
    "nato_helo_nh90_nfh": nh90,
    "rn_helo_wildcat": wildcat,
}

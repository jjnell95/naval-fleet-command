"""Original F-35 recognition meshes for the command screen and observer.

X forward, Y port, Z up. All five models use the same fuselage stations and
moving gear. The carrier wing, lift equipment and markings belong to their
variants. All dimensions and motions are illustrative.
"""

import math

import numpy as np

from build_air_subs import body_panel, duct, foil, glazed_canopy, loft, wing_panel, wing_point
from build_lifeline_air import BLUE, DARK, GREY, METAL, SIDES
from build_livery import tail_code
from build_transport_gear import carriage

SKIN = "airframe_slate"
MARINE = "usmc_fighter_f35b"
BRITISH = "rn_fighter_f35b"
JAPANESE = "jasdf_fighter_f35b"
AIR_FORCE = "usaf_fighter_f35a"
NAVY = "usn_fighter_f35c"
LIFT = (MARINE, BRITISH, JAPANESE)


def _fuselage(m, key):
    lift = key in LIFT
    shell = [(-6.14, .76, .73, -.09), (-5.20, 1.05, .87, -.02),
             (-3.70, 1.37, .92, .03), (-1.71, 1.53, .98, .025),
             (.37, 1.55, 1.02, .0), (1.67, 1.40, 1.01, .02),
             (2.61, 1.00, 1.01, .022), (3.41, .875, .98, .021),
             (4.26, .814, .89, -.034), (5.0, .766, .727, -.112),
             (5.69, .702, .60, -.16), (6.1, .627, .53, -.174),
             (6.95, .42, .35, -.171), (7.57, .18, .144, -.15),
             (7.85, .022, .016, -.142)]
    loft(m, shell, "cabin", SKIN, 36)
    loft(m, [(x, y+.012, h+.012, z) for x, y, h, z in shell[-5:]], "radome", "airframe", 36)
    # Continuous chine between the radome and the two high intakes.
    for s in SIDES:
        stations = [(2.16, .63, .29, .17), (3.23, .54, .20, .15),
                    (4.09, .42, .11, .11), (5.38, .26, .056, -.046),
                    (6.12, .20, .039, -.10), (7.68, .026, .017, -.138)]
        edge = loft(m, stations, "chine", SKIN, 16)
        for i, y in enumerate([1.07, .78, .582, .537, .465, .086]):
            edge.verts[i*16:i*16+16, 1] += y*s
        for x in (5.38, -2.59, -4.37):
            body_panel(m, 1, shell, [(x, 0), (x+.045, 0), (x-.119, 58), (x-.164, 58)],
                       s, BLUE, "panel edge", 7)
        body_panel(m, 1, shell, [(4.0, 62), (4.67, 63), (4.46, 67), (4.05, 66)],
                   s, BLUE, "cockpit warning", 5)
        body_panel(m, 1, shell, [(4.52, 68), (4.86, 68), (4.74, 77), (4.66, 77)],
                   s, DARK, "rescue stencil", 5)
    if not lift:
        # Aft walkway and the angled joint across the engine access panel.
        for s in SIDES:
            body_panel(m, 1, shell, [(-3.5, 23), (.05, 32), (.0, 35), (-3.50, 26)],
                       s, "airframe", "walkway", 8)
    # Optical window below the nose.
    m.prism(5.14, 5.99, -.25, .25, -.89, -.51, .08, "chin fairing", BLUE)
    m.prism(5.43, 5.93, -.192, .192, -.946, -.78, .055, "sensor glass", "canopy_gold")
    spine = [(-5.24, .12, .13, .69), (-3.49, .43, .20, .838),
             (-1.39, .687, .22, .864), (.53, .76, .205, .885),
             (2.29, .694, .226 if lift else .292, .953),
             (2.75, .596, .253, .967), (3.18, .46, .22, .964)]
    loft(m, spine, "spine", SKIN, 24)
    if key == AIR_FORCE:
        for s in SIDES:
            body_panel(m, 1, spine, [(.62, .0), (1.97, .0), (1.81, 25), (.78, 25)],
                       s, "airframe", "refuelling door", 6)
    glazed_canopy(m, [(2.58, .23, .195, 1.04), (2.78, .474, .376, .988),
                 (3.11, .54, .482, .969), (3.64, .573, .577, .894),
                 (4.08, .546, .58, .813), (4.61, .445, .498, .683),
                 (5.02, .325, .365, .562), (5.36, .224, .209, .474),
                 (5.72, .027, .017, .431)], [1])


def _shoulder(m, s):
    # Broad fairing tapering into the long narrow afterbody beside the engine.
    shapes = [(-7.37, .081, .075, .092), (-6.8, .241, .154, .13),
              (-5.20, .45, .284, .214), (-3.84, .584, .473, .174),
              (-2.41, .645, .66, .024), (-1.12, .754, .711, -.076),
              (1.18, .762, .747, -.04), (2.39, .656, .653, -.044),
              (2.99, .587, .54, -.054), (3.24, .545, .528, -.062)]
    fairing = loft(m, shapes, "inlet fairing", SKIN, 20)
    for row, y in enumerate([1.05, 1.08, 1.21, 1.316, 1.372, 1.368, 1.279, 1.265, 1.21, 1.18]):
        ring = fairing.verts[row*20:row*20+20]
        if row >= 7:
            # Rake the lip aft outboard and give it a faceted lower edge.
            ring[:, 0] += .37 * ring[:, 2] - .30 * ring[:, 1]
        ring[:, 1] = s * (y + ring[:, 1])
    # Tilt the dark throat with the lip, leaving a narrow highlight on its rim.
    inlet = m.ellipsoid(0, 0, 0, .066, .484, .469, 24, 9, "intake", DARK)
    inlet.verts[:, 0] += .37 * inlet.verts[:, 2] - s * .30 * inlet.verts[:, 1]
    inlet.translate((3.242, 1.18*s, -.062))
    m.ellipsoid(3.216, .884*s, -.06, .354, .207, .46, 20, 8, "intake bump", SKIN)
    # Inner bay fairing and the thin trailing edge where it meets the nozzle.
    loft(m, [(-5.61, .092, .063, -.156), (-3.19, .535, .297, -.405),
             (-1.62, .656, .384, -.51), (.99, .629, .333, -.543),
             (2.49, .194, .188, -.385)], "bay fairing", SKIN, 20).translate((0, .94*s, 0))

def _insignia(m, key, wing, s):
    """Keep low-visibility markings flat against the wing, even on the swept tips."""
    us = key in (AIR_FORCE, NAVY, MARINE)
    if us and s < 0:
        return
    rows = np.asarray(wing)
    y = 3.75 if key == NAVY else 3.38
    x = wing_point(rows, y, .425, s)[0]

    def point(dx, dy, level):
        le, chord = (np.interp(y+dy, rows[:, 0], rows[:, i]) for i in (1, 2))
        return wing_point(rows, y+dy, (le-x-dx)/chord, s, .011+level*.009)

    def disc(radius, paint, level, star=False):
        count = 10 if star else 24
        pts = [point(0, 0, level)]
        faces = []
        for i in range(count):
            a = i * math.tau / count
            r = radius * (.404 if star and i % 2 else 1.)
            pts.append(point(r*math.cos(a), r*math.sin(a), level))
            face = (0, i+1, (i+1) % count+1)
            faces.append(face if s > 0 else face[::-1])
        m.add("wing insignia", pts, faces, paint, smooth=80)

    if us:
        for side in SIDES:
            pts = [point(a, b*side, 0) for a, b in
                   ((-.118, .19), (.118, .19), (.118, .566), (-.118, .566))]
            m.add("wing bar", pts, [(0, 1, 2, 3) if side > 0 else (0, 3, 2, 1)], DARK)
        disc(.287, DARK, 1)
        disc(.271, GREY, 2, star=True)
    elif key == JAPANESE:
        disc(.318, GREY, 0)
        disc(.279, "hazard_red", 1)
    else:
        disc(.338, GREY, 0)
        disc(.292, BLUE, 1)
        disc(.13, DARK, 2)

def _wing(m, key, s):
    # The larger carrier wing has a break at the folding outer section.
    carrier = key == NAVY
    tip = 6.55 if carrier else 5.35
    wing = [(1.12, 2.51, 6.91, .177, .67), (2.04, 1.59, 5.78, .136, .49),
            (tip, -2.66 if carrier else -1.78, 1.78 if carrier else 1.56, .06, .081)]
    foil(m, wing, "wing", SKIN, s)
    for start, end, paint, label in [(.02, .045, BLUE, "leading edge"),
                                      (.163, .173, DARK, "flap hinge"),
                                      (.706, .718, DARK, "aileron seam"),
                                      (.947, .989, "airframe", "trailing edge")]:
        wing_panel(m, wing, [(2.04, start), (tip, start), (tip, end), (2.04, end)],
                   s, paint, label)
    for y in (2.23, tip*.72):
        wing_panel(m, wing, [(y, .7), (y+.036, .7), (y+.036, .99), (y, .99)],
                   s, BLUE, "trailing edge seam")
    _insignia(m, key, wing, s)
    if carrier:
        for y, paint in [(5.13, BLUE), (5.18, GREY)]:
            wing_panel(m, wing, [(y, .04), (y+.045, .04), (y+.045, .94), (y, .94)],
                       s, paint, "wing fold")
    tail = [(.94, -4.26, 3.52, .067, .28), (1.79, -4.91, 2.94, .039, .192),
            (4.06 if carrier else 3.47, -6.19, 1.36, -.075, .067)]
    foil(m, tail, "stabilator", SKIN, s)
    span = tail[-1][0]
    wing_panel(m, tail, [(1.8, .038), (span, .038), (span, .09), (1.8, .065)],
               s, BLUE, "tail leading edge")


def _fin(m, key, s):
    tilt = -s*.46
    y, bottom, height, width = 1.23*s, .23, 2.54 if key == NAVY else 2.35, .112
    m.fin(-3.38, 3.68, 1.45, height, 2.11, y, tilt, width, SKIN, z0=bottom)

    def trim(points, material, label):
        w = .5*width+.006
        detail = m.vplate(points, -w, w, label, material)
        detail.rotate((1, 0, 0), tilt, (0, 0, bottom)).translate((0, y, 0))

    for a, b, low, high, paint in [(.00, 1., .91, 1., BLUE), (.0, 1., .873, .902, GREY),
                                    (.775, .797, .06, .85, BLUE), (.036, .067, .14, .85, BLUE)]:
        trim([(-3.38-2.11*v-u*(3.68-2.23*v), bottom+v*height)
              for u, v in ((a, low), (b, low), (b, high), (a, high))], paint, "fin trim")
    code = {MARINE: "VK", NAVY: "NE", AIR_FORCE: "LF"}.get(key)
    if code:
        tail_code(m, code, -5.54, y, 1.52, .114, s, width, tilt, bottom)
    elif key in (BRITISH, JAPANESE):
        # A muted concentric roundel and a single disc separate the B operators.
        rings = [(.413, GREY), (.367, BLUE), (.169, DARK)] if key == BRITISH else [
            (.39, GREY), (.334, "hazard_red")]
        for level, (radius, paint) in enumerate(rings):
            w = .5*width+.009+level*.008
            mark = m.cylinder(-5.49, 1.42, -w, w, radius, 28, "roundel", "y", m=paint)
            mark.rotate((1, 0, 0), tilt, (0, 0, bottom)).translate((0, y, 0))

def _nozzle(m, lift):
    if lift:
        m.ellipsoid(-6.07, 0, -.085, .701, .687, .681, 28, 13, "exhaust joint", BLUE)
    mark = m.mark()
    duct(m, -7.55, -6.11, .694, .042, z=-.09, material=METAL)
    m.cylinder(0, -.09, -6.84, -6.80, .65, 32, "exhaust well", "x", m=DARK)
    for a in range(16):
        # Overlapping, tapered petals around the open exhaust.
        petal = m.plate([(-7.56, -.077), (-7.43, -.136), (-6.59, -.125),
                         (-6.59, .125), (-7.43, .136), (-7.56, .077)],
                        .573, .605, "nozzle petal", BLUE)
        petal.verts[:, 2] -= .032*(petal.verts[:, 0]+7.56)
        petal.rotate((1, 0, 0), a*math.tau/16, (0, 0, -.09))
    if lift:
        m.add_pivot("JetVectorPivotExhaust", (-6.12, 0, -.09), m.since(mark))


def _fan(m):
    # The flat well blends into the spine. Its lid opens at the aft edge.
    x = 1.03
    m.prism(-.12, 2.18, -1.05, 1.05, .414, 1.184, .143, "fan fairing", SKIN)
    m.cylinder(x, 0, 1.17, 1.189, .86, 40, "fan casing", m=GREY)
    m.cylinder(x, 0, 1.178, 1.194, .793, 40, "fan inlet", m=DARK)
    mark = m.mark()
    for i in range(22):
        blade = m.plate([(x+.122, -.022), (x+.763, -.162), (x+.785, -.041), (x+.128, .014)],
                        1.195, 1.202, "fan blade", GREY)
        blade.rotate((0, 0, 1), i*math.tau/22, (x, 0, 0))
    m.cylinder(x, 0, 1.191, 1.209, .172, 20, "fan hub", r_top=.136, m=GREY)
    m.add_pivot("LiftFanPivot", (x, 0, 1.195), m.since(mark))
    mark = m.mark()
    m.plate([(.015, -.886), (1.872, -.878), (2.072, -.617), (2.072, .617),
             (1.872, .878), (.015, .886)], 1.222, 1.267, "fan door", SKIN)
    m.plate([(.112, -.79), (1.827, -.79), (1.987, -.561), (1.987, .561),
             (1.827, .79), (.112, .79)], 1.211, 1.226, "door lining", BLUE)
    for s in SIDES:
        m.plate([(.21, s*.815), (1.754, s*.815), (1.715, s*.775), (.21, s*.775)],
                1.264, 1.276, "door seam", BLUE)
        m.rod((.152, .74*s, 1.209), (1.748, .74*s, 1.209), .038, "lid brace", SKIN, 6)
        m.cylinder(.02, 1.219, .491*s-.108, .491*s+.108, .086, 12, "hinge", "y", m=BLUE)
    m.add_pivot("LiftDoorPivot", (.02, 0, 1.219), m.since(mark))


def lightning(m, spec):
    key = spec["id"]
    lift = key in LIFT
    _fuselage(m, key)
    _nozzle(m, lift)
    if lift:
        _fan(m)
    for s in SIDES:
        _shoulder(m, s)
        _wing(m, key, s)
        _fin(m, key, s)
        carriage(m, (-.71, s*1.18, -.39), (-1.41, s*1.62, -1.725), .385, [1])
    carriage(m, (4.14, 0, -.53), (4.4, 0, -1.815), .295, [2 if key == NAVY else 1], nose=True)


BUILDERS = {key: lightning for key in (*LIFT, AIR_FORCE, NAVY)}

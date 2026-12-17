"""Original US Air Force recognition models. X forward, Y port, Z up in metres."""
import math

from build_air_subs import (body_panel, cockpit, deck_trim, duct, foil, jet_body, jet_engine,
                            landing_leg, lightning, loft)
from build_lifeline_air import (BLUE, DARK, GREY, METAL, SIDES, SKIN, WHITE, YELLOW, cabin,
                                panel_lines, wing_mount)
from build_livery import STENCIL, stencil
from build_transport_gear import carriage


def _tail_code(m, label, x, y, z, size, side, width, tilt=0.0, origin_z=0):
    """Short low-visibility codes on the outer face of the fin."""
    y1 = side*(width*.5 + .009)
    for i, letter in enumerate(label):
        for path in STENCIL[letter]:
            points = [(6*i+int(a)-5, 3-int(b)) for a, b in zip(path[::2], path[1::2])]
            for (a, b), (c, d) in zip(points, points[1:]):
                t = .47 / math.hypot(c-a, d-b)
                u, v = (d-b)*t, (a-c)*t
                corners = [(a+u, b+v), (c+u, d+v), (c-u, d-v), (a-u, b-v)]
                paint = m.vplate([(x-side*size*r, z+size*h) for r, h in corners],
                                 y1-.006, y1+.006, "tail code", DARK)
                paint.rotate((1, 0, 0), tilt, (0, 0, origin_z)).translate((0, y, 0))


def _bands(m, leading, root, tip, sweep, height, z0, y, thickness, colours):
    """Paint two bands and the hinge of a rudder on both sides of a tapered fin."""
    for v, h, a, b, material in [(.81, .04, 0, 1, colours[0]), (.86, .135, 0, 1, colours[1]),
                                   (.09, .71, .74, .76, METAL)]:
        points = [(leading - sweep*t - u*(root + (tip-root)*t), z0 + height*t)
                  for u, t in [(a, v), (b, v), (b, v+h), (a, v+h)]]
        w = thickness*.5 + .006
        m.vplate(points, y-w, y+w, "rudder trim", material)


def _sentry_pod(m, wing, x, y, z):
    """Long, narrow engine with a short intake lip and a separate exhaust."""
    aft, fore, attach = wing_mount(wing, abs(y))
    pylon = [(aft, attach), (x-1.32, z+.35), (x+.63, z+.29), (x+.24, z+.96), (fore, attach)]
    m.vplate(pylon, y-.093, y+.093, "pylon", SKIN)
    cowl = [(-2.30, .43), (-1.84, .57), (-1.72, .63), (-.73, .71),
            (.42, .78), (1.45, .78), (1.84, .73), (1.90, .68)]
    m.revolve([(x+t, rad) for t, rad in cowl], 28, "fan cowling", SKIN).translate((0, y, z))
    duct(m, x+1.84, x+2.06, .73, .058, y, z, GREY, "inlet")
    m.cylinder(y, z, x+1.92, x+1.93, .63, 24, "fan well", "x", m=DARK)
    for i in range(16):
        blade = m.plate([(x+1.94, y+.06), (x+1.98, y+.14), (x+1.97, y+.63), (x+1.94, y+.62)],
                        z-.023, z+.023, "fan", METAL)
        blade.rotate((1, 0, 0), math.tau*i/16, (x, y, z))
    m.ellipsoid(x+1.97, y, z, .20, .15, .15, 14, 6, "hub", METAL)
    duct(m, x-2.69, x-2.13, .46, .045, y, z, METAL, "rear rim")
    m.cylinder(y, z, x-2.46, x-2.42, .40, 24, "exhaust", "x", m=DARK)


def _rotodome(m):
    # A black lenticular fairing with a single white stripe that wraps both
    # faces and the rim. Sample across the stripe so the edge stays straight.
    center = (-6.22, 0, 4.73)
    for side in SIDES:
        pylon = m.vplate([(-8.2, 1.35), (-6.85, 3.99), (-5.55, 3.99), (-4.5, 1.35)],
                         -.115, .115, "dome support", SKIN)
        pylon.rotate((1, 0, 0), side*.225, (0, 0, 1.35)).translate((0, side*1.03, 0))
    m.cylinder(center[0], 0, 3.87, 4.14, 1.09, 24, "dome bearing", m=METAL)
    mark = m.mark()
    shell = [(center[0]+x, width, height, center[2]) for side in SIDES
             for x, width, height in [(side*4.57*math.sin(t), 4.57*math.cos(t), .79*math.cos(t))
                                      for t in [math.radians(i) for i in range(10, 90, 5)] + [1.569]]]
    shell.extend([(center[0]+x, 4.54, .785, center[2]) for x in (-.52, .52)])
    dome = loft(m, sorted(shell), "rotodome", DARK, segs=48)
    dome.face_materials = [WHITE if abs(dome.verts[list(face), 0].mean() - center[0]) < .52
                           else DARK for face in dome.faces]
    m.add_pivot("RotodomePivot", center, m.since(mark))


def sentry(m, spec):
    L = spec["length_m"]
    shell = cabin(m, L, 1.97, .49, SKIN)
    wing = [(1.18, 5.38, 10.89, -1.17, 1.26), (7.48, 1.55, 7.74, -.59, .93),
            (14.35, -3.21, 4.85, .16, .57), (21.76, -8.14, 2.12, .89, .25),
            (22.2, -8.66, 1.37, .94, .16)]
    m.ellipsoid(-1.61, 0, -1.41, 7.66, 2.20, .87, 28, 10, "keel", SKIN)
    m.fin(-11.64, 10.86, 2.94, 8.78, 7.38, thickness=.40, z0=.98, m=SKIN)
    _bands(m, -11.64, 10.86, 2.94, 7.38, 8.78, .98, 0, .40, (WHITE, BLUE))
    m.rod((-18.52, 0, 9.61), (-23.91, 0, 9.61), .17, "fin aerial", GREY, 12)
    for side in SIDES:
        _tail_code(m, "OK", -18.42, 0, 6.21, .213, side, .40)
        stencil(m, "US AIR FORCE", shell, .139*L, 9.6, 62, 12.5, side, DARK)
        m.ellipsoid(16.39, side*1.80, -.51, 1.84, .27, .43, 22, 8, "cheek", GREY)
        foil(m, wing, side=side)
        panel_lines(m, wing, side, 21.7, GREY)
        for x, y, z in [(3.31, 7.26, -3.13), (-1.92, 14.38, -2.15)]:
            _sentry_pod(m, wing, x, side*y, z)
        foil(m, [(.47, -14.13, 7.31, .65, .78), (9.04, -20.35, 2.59, 1.86, .18)],
             "tail", SKIN, side)
        carriage(m, (-1.63, side*2.48, -1.02), (-3.07, side*3.22, -4.63), .57, (2, 2))
    carriage(m, (15.49, 0, -1.57), (16.12, 0, -4.76), .44, (2,), nose=True)
    for x in (2.97, 7.78, 10.45):
        m.fin(x, .71, .32, .59, .39, thickness=.08, z0=1.83, m=GREY, name="aerial")
    _rotodome(m)


def _eagle_intake(m, side):
    """Swept rectangular inlet ramps with chamfered lips and a recessed throat."""
    ring = [(-.60, -.32), (-.54, -.58), (.54, -.58), (.64, -.41),
            (.64, .43), (.55, .59), (-.54, .59), (-.60, .40)]
    points = [(x + z*sweep, side*(y0 + y*scale), -.16 + z*scale)
              for x, y0, scale, sweep in [(-2, .76, .92, 0), (.39, 1.25, 1.03, .2),
                                          (2.60, 1.425, 1, .49), (2.60, 1.425, .87, .49),
                                          (2.28, 1.425, .82, .49)] for y, z in ring]
    faces = [(i*8+j, i*8+(j+1)%8, (i+1)*8+(j+1)%8, (i+1)*8+j)
             for i in range(4) for j in range(8)]
    # Close both caps so the exporter can wind both mirrored intakes outward.
    faces.extend((tuple(range(32, 40)), tuple(range(7, -1, -1))))
    lip = m.add("intake", points, faces, SKIN)
    lip.face_materials = [SKIN]*16 + [GREY]*8 + [DARK]*9 + [SKIN]


def eagle(m, spec):
    L = spec["length_m"]
    body = jet_body(m, L, width=.039, height=.038, broad=.059)
    cockpit(m, L, x=.206, length=.258, width=.064, base=.036, height=.046, twin=True)
    # The air brake and spine run aft from the back seat between the intakes.
    m.ellipsoid(-.72, 0, .57, 2.77, .57, .26, 24, 10, "spine", SKIN)
    m.ellipsoid(-.32, 0, .71, 1.68, .47, .14, 24, 8, "speed brake", GREY)
    wing = [(.70, 2.11, 7.36, .35, .51), (1.83, 1.48, 6.49, .29, .43),
            (6.14, -2.90, 2.10, .18, .117), (6.5, -3.35, 1.17, .16, .06)]
    for side in SIDES:
        _eagle_intake(m, side)
        # Small repeated details give the airframe a scale in the close camera.
        for i in range(5):
            x = .91 + .147*i
            y = side*(1.91 + .158*(x-.346)/2.17)
            vent = m.vplate([(0, -.38), (.066, -.38), (.21, -.17), (.144, -.17)],
                            -.018, .018, "inlet vent", DARK)
            vent.rotate((0, 0, 1), side*.073).translate((x, y, 0))
        body_panel(m, L, body, [(.219, 79), (.275, 79), (.275, 83), (.219, 83)],
                   side, GREY, "formation strip", 3)
        jet_engine(m, L, side*.76, -.08, .722, front=-.012, back=-.481)
        foil(m, wing, side=side)
        deck_trim(m, body, L, wing, side, GREY)
        foil(m, [(1.03, -5.12, 4.14, -.08, .26), (2.10, -5.64, 4.00, -.13, .23),
                 (4.31, -7.77, 1.58, -.25, .078)], "stabilator", SKIN, side)
        # Twin booms carry the upright fins outboard of the engines.
        loft(m, [(-9.42, .13, .103, .12), (-7.02, .28, .49, .23),
                 (-4.79, .38, .68, .15), (-1.39, .35, .43, .08),
                 (1.41, .12, .19, .06)], "tail boom", SKIN, 18).translate((0, side*1.43, 0))
        fin_y = side*1.44
        m.fin(-4.51, 4.63, 1.82, 3.48, 2.47, y=fin_y, z0=.25, thickness=.13, m=SKIN)
        _bands(m, -4.51, 4.63, 1.82, 2.47, 3.48, .25, fin_y, .13, (YELLOW, BLUE))
        _tail_code(m, "ET", -7.12, fin_y, 2.12, .097, side, .13)
        m.rod((-6.81, fin_y, 3.71), (-8.47, fin_y, 3.71), .135 if side > 0 else .069,
              "fin pod", GREY, 12)
        landing_leg(m, (-.45, side*.96, -.39), (-1.47, side*1.36, -1.77), .39)
    landing_leg(m, (4.17, 0, -.39), (4.82, 0, -1.88), .28, nose=True)


def lightning_a(m, spec):
    lightning(m, spec, variant="A")
    L = spec["length_m"]
    for side in SIDES:
        _tail_code(m, "LF", -5.60, side*L*.078, 1.53, .075, side, .11, -side*.46, .23)


BUILDERS = {
    "usaf_aew_e3": sentry,
    "usaf_fighter_f15ex": eagle,
    "usaf_fighter_f35a": lightning_a,
}

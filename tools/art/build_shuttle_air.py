"""Original passenger transports for the 1990 and modern rosters.

The C-9 has a long straight cabin, stubby swept wings and slender nacelles.
The shorter C-37 has oval windows, upturned wingtips and broader, higher
engine pods. The scale, finishes and service markings are illustrative.
"""
import math

from build_air_subs import body_panel, duct, foil, loft, wing_panel
from build_lifeline_air import SIDES, DARK, GREY, METAL, WHITE, YELLOW
from build_livery import stencil
from build_transport_gear import carriage

BLUE = "insignia_blue"
RED = "hazard_red"
WINDOW = "glazing"


def _raised(shell, extra):
    return [(x, ry+extra, rz+extra, h) for x, ry, rz, h in shell]


def _band(m, shell, s, ends, angles, paint, name):
    # Split at each change in the fuselage profile and take the stripe
    # around the radome, tapering it as the tail cone narrows.
    lo, hi = ends
    a, b = angles
    cuts = [lo] + [x for x, *_ in shell if lo < x < hi] + [hi]
    for x0, x1 in zip(cuts, cuts[1:]):
        body_panel(m, 1, shell, [(x0, a), (x1, a), (x1, b), (x0, b)], s, paint, name, 3)


def _door(m, shell, x, width, s, small):
    lower = 122 if small else 119
    # Four thin seams leave the underlying livery unbroken.
    for along in (x-width/2, x+width/2):
        corners = [(along-.022,52),(along+.022,52),(along+.022,lower),(along-.022,lower)]
        body_panel(m, 1, shell, corners, s, METAL, "door", 5)
    for edge in (52, lower):
        _band(m, shell, s, (x-width/2, x+width/2), (edge-1, edge+1), METAL, "door")


def _skin(m, shell, length, small, navy):
    """Colour the loft faces themselves. No overlapping skins at range."""
    segs = 48
    part = loft(m, shell, "cabin", WHITE, segs=segs)
    bottom = "airframe_blue" if small else "airframe"
    if navy:
        bottom = WHITE if small else GREY
    def colour(i):
        # Each 48-face ring starts at the starboard side and runs over
        # the entire crown before reaching the underside of the cabin.
        angle = math.tau*((i % segs) + .5) / segs
        section = i // segs
        if section < len(shell)-1 and not small and not navy and shell[section][0] >= .47 * length:
            return DARK
        return bottom if math.sin(angle) < -.22 else WHITE
    part.face_materials = [colour(i) for i in range(len(part.faces)-2)] + [
        WHITE, DARK if not small and not navy else WHITE]


def _cabin(m, length, radius, small, navy):
    # A pronounced nose break under the C-9 windscreen and a cleaner,
    # longer nose and raised tail cone for the business jet.
    shoulder = .204 if small else .307
    sections = [
        (-.50, .018, .03, .85), (-.466, .26, .24, .70), (-.397, .58, .51, .49),
        (-.335, .83, .75, .25), (-.262, .979, .951, .048),
        (-.209, 1, 1, 0), (shoulder, 1, 1, 0),
        (.33 if small else .375, .936, .935, -.04),
        (.385 if small else .411, .81, .75, -.126),
        (.426 if small else .443, .65, .51, -.27),
        (.472, .406, .315, -.321), (.49, .254, .19, -.34),
        (.5, .043, .041, -.361)]
    shell = [(length*x, radius*w, radius*h, radius*z) for x, w, h, z in sections]
    _skin(m, shell, length, small, navy)
    glass = _raised(shell, .031)
    for s in SIDES:
        aft, fore = (-.385*length, .404*length)
        if small or navy:
            _band(m, shell, s, (aft, fore), (92, 99 if navy else 101), BLUE, "cheatline")
            _band(m, shell, s, (aft, fore), (103, 106), YELLOW if small else RED, "pinstripe")
        else:
            _band(m, shell, s, (aft, fore), (97, 105), DARK, "cheatline")
        if not small:
            # A broad opening ahead of the wing is part of the C-9 silhouette.
            if s > 0:
                _door(m, shell, .217*length, .101*length, s, False)
            _door(m, shell, .298*length, .88, s, False)
            for x in (-.059, -.028):
                _door(m, shell, x*length, .78, s, False)
        else:
            _door(m, shell, .195*length, .81, s, True)
        front = .432 if small else .446
        rear = front - (.094 if small else .082)
        for panel in [
                [(front-.032, 5), (front, 6), (front-.005, 53), (front-.032, 48)],
                [(front-.035, 48), (front-.008, 57), (front-.031, 72), (front-.058, 67)],
                [(front-.062, 53), (front-.039, 48), (front-.061, 68), (rear, 71)]]:
            body_panel(m, length, glass, panel, s, WINDOW, "windscreen", 7)
        if small:
            # Six lights on the earlier Gulfstream, seven on the longer row.
            xs = [(.13-.057*i)*length for i in range(7 if navy else 6)]
            dims = (.348, .048, .237)
        else:
            xs = [(.275-.0168*i)*length for i in range(32) if i not in (18, 20)]
            dims = (.126, .044, .161)
        for x in xs:
            # Interpolate the cabin taper so the last windows stay flush.
            for (x0, w0, h0, z0), (x1, w1, h1, z1) in zip(shell, shell[1:]):
                if x0 <= x <= x1:
                    t = (x-x0)/(x1-x0)
                    w, h, z = (a+(b-a)*t for a, b in ((w0, w1), (h0, h1), (z0, z1)))
                    break
            pane = m.ellipsoid(0, 0, 0, *dims, 12, 6, "window", WINDOW)
            pane.rotate((1, 0, 0), s*.213).translate((x, s*(.977*w+.012), z+.22*h))
        label = "NAVY" if navy else "US AIR FORCE"
        stencil(m, label, shell, .022*length, 4.0 if navy else 8.0, 55 if small else 42,
                12, s, BLUE if small or navy else DARK)
    if small:
        m.ellipsoid(-.218*length, 0, .979*radius, 1.25, .47, .295, 20, 8, "fairing", WHITE)
    for x in (.09, -.14):
        m.fin(length*x, .42, .17, .405, .20, thickness=.05, z0=radius*.96, m=GREY, name="aerial")


def _nacelle(m, x, y, z, length, radius, s, navy):
    """A swept mounting shelf holds the pod away from the rear cabin."""
    inner = .46*abs(y)
    mount = [(x-.225*length, inner*s), (x-.265*length, y*.977),
             (x+.021*length, y), (x+.187*length, inner*s)]
    m.plate(mount, z-.12, z+.12, "fuselage mount", GREY)
    shell = [(-.49, .578), (-.42, .78), (-.307, .92), (-.145, .981), (.284, 1),
             (.426, .981), (.469, .954), (.486, .897)]
    m.revolve([(x+u*length, r*radius) for u, r in shell], 24, "fan cowling", WHITE).translate((0, y, z))
    duct(m, x+.465*length, x+.5*length, .957*radius, .116*radius, y, z, METAL, "intake rim")
    duct(m, x-.508*length, x-.407*length, .773*radius, .095*radius, y, z, METAL, "rear rim")
    duct(m, x-.185*length, x-.151*length, .992*radius, .064*radius, y, z, BLUE if navy else GREY, "trim")
    m.cylinder(y, z, x-.495*length, x-.481*length, .672*radius, 24, "exhaust", "x", m=DARK)
    face = x+.488*length
    m.cylinder(y, z, face-.014, face, .841*radius, 28, "intake", "x", m=DARK)
    for i in range(16):
        blade = m.plate([(face, y+.12*radius), (face+.034, y+.2*radius),
                         (face+.03, y+.8*radius), (face, y+.77*radius)],
                        z-.016, z+.016, "fan", METAL)
        blade.rotate((1, 0, 0), math.tau*i/16, (face, y, z))
    m.ellipsoid(face, y, z, .259*radius, .21*radius, .21*radius, 12, 5, "hub", GREY)


def _tail(m, length, small, navy):
    high = 5.28 if small else 6.48
    fore, aft = (-.275*length, -.413*length) if small else (-.318*length, -.437*length)
    base, width = (.045, .16) if small else (.13, .185)
    chord, tip = (.155*length, .062*length)
    m.fin(fore, chord, tip, high-base, fore-aft, thickness=2*width, m=WHITE, z0=base)
    m.ellipsoid(aft-.51*tip, 0, high, tip*.747, .28, .246, 20, 6, "tail fairing", WHITE)
    m.ellipsoid(aft-.56*tip, 0, high+.184, .13, .074, .115, 9, 4, "tail light", RED)
    for s in SIDES:
        tail = [(0., aft+.036*length, .127*length, high, .259),
                (.086*length, aft+.003*length, .105*length, high-.12, .214),
                (.164*length, aft-.068*length, .05*length, high-.31, .076)]
        foil(m, tail, "tail", GREY, s)
        wing_panel(m, tail, [(.016*length, .70), (.16*length, .70),
                             (.16*length, .722), (.016*length, .722)], s, METAL, "hinge")
        if small:
            bands = ((.651, .214, BLUE), (.881, .041, YELLOW)) if navy else ((.71, .064, YELLOW), (.802, .13, BLUE))
        elif navy:
            bands = ((.68, .21, BLUE), (.894, .028, RED))
        else:
            bands = ((.766, .047, DARK), (.842, .052, DARK))

        def point(t, u):
            return (fore+(aft-fore)*t - u*(chord+(tip-chord)*t), base+(high-base)*t)

        for h, thick, paint in bands:
            pairs = [point(h, .034), point(h, .959), point(h+thick, .965), point(h+thick, .034)]
            m.vplate(pairs, s*(width+.004), s*(width+.018), "tail band", paint)


def _jet(m, spec):
    name = spec["id"]
    small = "c37" in name
    navy = name in ("usn_c37b", "cw90_c9b")
    length = spec["length_m"]
    r = 1.232 if small else 1.677
    _cabin(m, length, r, small, navy)
    _tail(m, length, small, navy)
    ground = -2.58 if small else -3.34
    if small:
        wing = [(.49, 1.83, 5.83, -.93, .60), (4.15, .37, 4.05, -.59, .42),
                (10.22, -3.64, 2.51, .018, .266), (13.43, -5.55, 1.4, .54, .14),
                (13.86, -5.94, 1.2, .87, .106), (14.25, -6.85, .51, 2.64, .09)]
        engine = (-.319*length, 2.07, .705, 3.97, .79)
    else:
        wing = [(.68, 1.454, 6.57, -1.28, .84), (4.15, .43, 4.51, -.94, .536),
                (8.87, -1.54, 3.12, -.375, .36), (13.97, -3.91, 1.72, .23, .174),
                (14.25, -4.18, 1.18, .26, .133)]
        engine = (-.32*length, 2.473, .566, 5.84, .736)
    m.ellipsoid(-1.51, 0, -.795*r, .153*length, r*1.231, .437*r, 22, 8, "wing root", GREY)
    for s in SIDES:
        x, y, z, size, rad = engine
        _nacelle(m, x, y*s, z, size, rad, s, navy)
        foil(m, wing, "low wing", GREY, s)
        for left, right in zip(wing, wing[1:]):
            y0, y1 = max(left[0], r*1.2), right[0]
            if small and y1 > 13.5:
                wing_panel(m, wing, [(y0,.061),(y1,.061),(y1,.907),(y0,.907)], s, BLUE, "wingtip")
                continue
            for line in (.13, .725):
                wing_panel(m, wing, [(y0,line),(y1,line),(y1,line+.013),(y0,line+.013)],
                           s, METAL, "hinge")
            for start in (y0, .5*(y0+y1)):
                wing_panel(m, wing, [(start,.725),(start+.055,.725),(start+.055,.98),(start,.98)],
                           s, METAL, "control panel")
        wheel = .436 if small else .517
        start = (-1.37, 2.04*s, -.82) if small else (-2.23, 2.41*s, -1.11)
        carriage(m, start, (start[0]-.257, start[1]*1.111, ground+wheel), wheel, (2,))
    wheel = .325 if small else .379
    carriage(m, (.325*length, 0, -.741*r), (.342*length, 0, ground+wheel), wheel, (2,), nose=True)


BUILDERS = {
    "cw90_c9a": _jet,
    "cw90_c9b": _jet,
    "usaf_c37a": _jet,
    "usn_c37b": _jet,
}

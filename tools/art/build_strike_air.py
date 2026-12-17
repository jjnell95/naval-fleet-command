"""Original observer models. X forward, Y port, Z up in metres.

The pose rig uses pivots in build space. These are illustrative exterior
shapes and markings. The simulation never reads the model geometry.
"""

import math

from build_air_subs import body_panel, duct, foil, loft, wing_panel
from build_lifeline_air import BLUE, DARK, GREY, METAL, SIDES, SKIN, WHITE
from build_livery import stencil
from build_transport_gear import carriage


def _glazing(m, rows, bows, paint="canopy_gold"):
    """Fair each sloping sill into the spine, with a separate curved windscreen."""
    # (X, half width at sill, crown above sill, sill elevation). Pull the
    # hidden half of the glass flat so it can't bulge below the cockpit.
    canopy = loft(m, rows, "canopy", paint, 28)
    for i, (x, width, height, z) in enumerate(rows):
        rib = canopy.verts[i*28:(i+1)*28, 2]
        below = rib < z
        rib[below] = z + (rib[below]-z)*.05
        if i in bows:
            arch = [(x, (width+.004)*math.cos(j*math.pi/16),
                     z + (height+.006)*math.sin(j*math.pi/16)) for j in range(17)]
            for p, q in zip(arch, arch[1:]):
                m.rod(p, q, .022, "canopy frame", SKIN, 6)
    # The seat fairing has a broad top and blends into the curved sides
    # below the rails. A thin line of gasket follows the glazing.
    support = loft(m, [(x, width+.05, min(width*.6+.12, .44), z-.015)
                       for x, width, _, z in rows], "cockpit sill", SKIN, 24)
    for i, (x, width, _, z) in enumerate(rows):
        rib = support.verts[i*24:(i+1)*24, 2]
        high = rib > z
        rib[high] = z + (rib[high]-z)*.09
        if i:
            prev, w, _, h = rows[i-1]
            for s in SIDES:
                m.rod((prev, s*w, h+.026), (x, s*width, z+.026), .019, "glazing seal", DARK)


def _ports(m, x, z, y, size, paint, group):
    """The left and right ducts rotate together about one transverse axis."""
    mark = m.mark()
    for s in SIDES:
        # A circular joint, elbow and open pipe. Keep the recess and vanes
        # on the same hinge as the rim, even when the ports face down.
        m.cylinder(x, z, s*y-.38, s*y+.38, size*1.08, 24, "swivel", "y", m=paint)
        m.ellipsoid(x, y*s, z, size*.84, .36, size, 22, 8, "elbow", paint)
        duct(m, x-.70, x-.12, size, .033, y*s, z, paint, "vector duct")
        m.cylinder(y*s, z, x-.44, x-.41, size*.90, 22, "recess", "x", m=DARK)
        for h, width in ((-.48, 1.58), (.0, 1.86), (.48, 1.58)):
            m.cbox(x-.54, y*s, z+h*size, .21, size*width, .032, "vane", paint)
    m.add_pivot("JetVectorPivot"+group, (x, 0, z), m.since(mark))


def harrier(m, spec):
    """AV-8B Plus. High shoulder, scooped intakes, centre gear and outriggers."""
    shell = [(-6.98, .08, .14, .42), (-6.49, .19, .24, .43),
             (-5.37, .29, .36, .35), (-3.56, .45, .48, .17),
             (-2.66, .66, .63, -.04), (-1.51, .95, .87, -.08),
             (-.58, 1.07, .98, -.05), (.77, 1., 1.03, 0.),
             (1.81, .81, .96, .02), (2.52, .69, .91, .08),
             (3.72, .61, .813, -.04), (4.58, .55, .68, -.18),
             (5.38, .49, .50, -.34), (5.89, .45, .43, -.40),
             (6.44, .34, .31, -.47), (6.93, .17, .14, -.50),
             (7.14, .027, .026, -.52)]
    loft(m, shell, "cabin", SKIN, 36)
    loft(m, [(5.38, .51, .51, -.34), (5.9, .46, .445, -.4),
             (6.48, .35, .32, -.45), (6.96, .16, .13, -.50),
             (7.14, .035, .038, -.52)], "radome", BLUE, 28)
    loft(m, [(-4.55, .12, .14, .61), (-1.22, .47, .33, .68),
             (1.43, .45, .32, .80), (2.94, .42, .19, .89),
             (3.56, .24, .15, .72)], "spine", SKIN, 22)
    _glazing(m, [(2.68, .287, .33, .73), (2.94, .427, .48, .733),
                 (3.41, .501, .61, .711), (3.93, .49, .637, .66),
                 (4.22, .459, .587, .62), (4.45, .394, .485, .566),
                 (4.84, .306, .32, .434), (5.19, .182, .13, .306),
                 (5.42, .034, .03, .145)], [1, 4])
    # The refuelling probe is stowed against the left intake.
    m.rod((1.88, 1.31, .64), (3.14, .92, .46), .085, "probe fairing", SKIN, 12)
    m.rod((3.08, .94, .466), (3.43, .884, .425), .061, "probe tip", METAL, 12)
    m.vplate([(-.78, .97), (-.44, .91), (-.63, 1.31), (-.73, 1.31)],
             -.019, .019, "aerial", BLUE)
    m.fin(-3.76, 2.81, .99, 2.90, 1.87, z0=.51, thickness=.164, m=SKIN)
    m.vplate([(-5.49, 3.16), (-6.64, 3.16), (-6.65, 3.45), (-5.65, 3.45)],
             -.085, .085, "tip band", DARK)
    m.vplate([(-5.37, 2.99), (-6.64, 2.99), (-6.64, 3.10), (-5.44, 3.10)],
             -.087, .087, "squadron stripe", WHITE)
    m.ellipsoid(-6.97, 0., .42, .15, .20, .16, 14, 5, "tail fairing", BLUE)
    # Gear contact plane 1.94 m below the datum. The main pair is on the
    # centreline, leaving the small wing wheels to steady the aeroplane.
    carriage(m, (3.94, 0, -.59), (4.17, 0, -1.672), .268, [1], nose=True)
    carriage(m, (-1.12, 0, -.63), (-1.21, 0, -1.554), .386, [2])
    for s in SIDES:
        # Forward intakes with raised lips and curved banks of blow-in doors.
        y = 1.0*s
        pod = [(-.38, .52, .56, .04), (.84, .66, .79, .03),
               (1.96, .66, .77, .06), (2.64, .61, .70, .12),
               (2.80, .58, .68, .13)]
        loft(m, pod, "inlet housing", SKIN, 30).translate((0, y, 0))
        m.ellipsoid(2.79, y, .13, .057, .53, .61, 24, 10, "intake shadow", DARK)
        m.ellipsoid(2.81, s*.63, .13, .14, .19, .64, 18, 8, "splitter", GREY)
        for a in range(30, 153, 20):
            body_panel(m, 1, pod, [(1.85, a), (2.21, a), (2.23, a+15), (1.83, a+15)],
                       s, BLUE, "intake door", 4).translate((0, y, 0))
        wing = [(.44, 1.43, 3.98, .75, .31), (1.57, .67, 3.01, .63, .25),
                (3.63, -.64, 1.85, .27, .16), (4.36, -1.09, 1.42, .16, .11),
                (4.63, -1.26, 1.06, .12, .073)]
        foil(m, wing, "wing", SKIN, s)
        wing_panel(m, wing, [(1.63, .69), (4.27, .70), (4.27, .72), (1.63, .71)],
                   s, BLUE, "aileron seam")
        m.ellipsoid(-1.51, 3.63*s, .13, 1.09, .21, .24, 24, 8, "outrigger pod", BLUE)
        carriage(m, (-1.23, s*3.63, .14), (-1.49, s*3.68, -1.738), .202, [1])
        foil(m, [(.14, -4.44, 2.19, .42, .19), (2.24, -5.71, .95, .08, .084)],
             "stabilator", SKIN, s)
        body_panel(m, 1, shell, [(3.09, 111), (5.38, 102), (5.38, 172), (3.15, 175)],
                   s, GREY, "belly", 9)
        stencil(m, "MARINES", shell, -3.89, 1.78, 98, 29, s, DARK)
        body_panel(m, 1, shell, [(3.50, 76), (3.99, 74), (4.07, 77), (3.50, 80)],
                   s, DARK, "rescue arrow", 5)
        body_panel(m, 1, shell, [(4.26, 70), (4.53, 70), (4.42, 85), (4.39, 85)],
                   s, BLUE, "warning triangle", 5)
        # A narrow leading-edge strip and two joints follow the wing surface.
        wing_panel(m, wing, [(1.61, .021), (4.28, .021), (4.28, .052), (1.61, .052)],
                   s, BLUE, "leading edge")
        for y in (2.06, 3.38):
            wing_panel(m, wing, [(y, .69), (y+.022, .69), (y+.022, .99), (y, .99)],
                       s, BLUE, "trailing edge seam")
        m.ellipsoid(-.07, .94*s, -.12, 2.12, .25, .58, 24, 8, "shoulder", SKIN)
        m.cbox(-1.62, s*1.08, -.19, 1.16, .12, .67, "heat shield", BLUE)
        m.rod((2.57, .45*s, -.65), (-1.83, .45*s, -.72), .113, "belly strake", GREY)
    _ports(m, .49, -.24, 1.42, .361, GREY, "Forward")
    _ports(m, -1.64, -.16, 1.17, .323, METAL, "Aft")


BUILDERS = {
    "usmc_fighter_av8b": harrier,
}

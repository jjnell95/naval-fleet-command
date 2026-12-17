"""Original recognition models for the three Northern Passage escorts.

Work in metres from the waterline, with the bow on +X and port on +Y.
Each mast contour and superstructure should read at chart-pane scale.
"""
import math

import numpy as np

from build_escorts import (BLACK, DECK, GLASS, GREY, PAINT, SIDES, WHITE, aft_deck,
                           fittings, grating, hatch, hull, life_ring, octagon, pipe_runs,
                           rails, steps, wheelhouse)
from build_support_ships import bollards


def launch(m, x, y, z, side):
    """Open rigid inflatable in a shaded recess, with falls and a short davit."""
    m.cbox(x, y-side*1.28, z+.93, 8.91, .22, 3.93, "well", DECK)
    m.ellipsoid(x, y, z, 3.87, 1.08, .70, 14, 6, "inflated collar", "rubber")
    m.ellipsoid(x-.1, y, z+.35, 3.26, .79, .47, 12, 5, "cockpit", GREY)
    m.cbox(x+.76, y, z+.98, 1.06, 1.36, .75, "console", PAINT)
    m.cbox(x+.76, y, z+1.44, .65, 1.30, .49, "windscreen", GLASS)
    m.cbox(x-3.59, y, z+.67, .64, 1.14, 1.05, "outboard", BLACK)
    m.cbox(x-1.4, y+side*.9, z+.18, .45, .25, .55, "reflector", "rescue_orange")
    for dx in (-2.2, 2.2):
        a = (x+dx, y-side*1.24, z-.68)
        b = (x+dx, y-side*1.21, z+2.44)
        c = (x+dx, y, z+2.54)
        m.rod(a, b, .21, "davit", GREY, 6)
        m.rod(b, c, .18, "arm", PAINT, 6)
        m.rod(c, (x+dx, y, z+.51), .058, "falls", BLACK, 4)


def forebody(m, length, section, banks, scale):
    """Rising forecastle with anchor gear, dark hatch coamings and a faceted cover."""
    for t, width, span in banks:
        x, z = length*(t-.5), section(t)[1]
        octagon(m, x-span/2, x+span/2, width/2, z-.43, z+.44, .43, name="hatch surround", finish=GREY)
        for side in SIDES:
            for fore in SIDES:
                m.cbox(x+fore*span*.242, side*width*.242, z+.48,
                       span*.45, width*.45, .14, "flush lids", DECK)
    x, z = length*.343, section(.843)[1]
    m.cylinder(x, 0, z-.58, z+.36, 2.84*scale, 12, "raised coaming", m=DECK)
    octagon(m, x-2.94*scale, x+2.44*scale, 2.28*scale, z+.25, z+3.04*scale,
            .97*scale, .83*scale, -.36*scale, name="foredeck cover")
    m.rod((x+scale, 0, z+1.99*scale), (x+8.78*scale, 0, z+2.61*scale),
          .176*scale, "barrel", "titanium", 8)
    for side in SIDES:
        for t in (.911, .945):
            w, z = section(t)
            x, y = length*(t-.5), side*.52*w
            m.cylinder(x, y, z-.3, z+.73, .55, 8, "windlass", m=GREY)
            m.cylinder(x, y, z+.69, z+.91, .71, 8, "head", m=BLACK)
        m.rod((length*.412, side*1.38, section(.912)[1]+.28),
              (length*.46, side*.65, section(.96)[1]+.29), .13, "cable", BLACK, 5)
    m.mast(length*.488, 0, section(.988)[1]-.08, section(.988)[1]+3.38, .106, m=GREY)


def panel(m, x, z, radius, width, height, slope, angle):
    """Recessed octagonal panel parallel to a face of the tapered mast."""
    for extent, depth, finish in ((.23, .06, DECK), (.12, .11, GREY), (0., .15, PAINT)):
        a, b = width*.5+extent, height*.5+extent
        c = min(a, b)*.42
        outline = [(-a+c, -b), (a-c, -b), (a, -b+c), (a, b-c),
                   (a-c, b), (-a+c, b), (-a, b-c), (-a, -b+c)]
        verts = [(radius+dx-v*slope, u, v) for dx in (-.10, depth) for u, v in outline]
        faces = [tuple(reversed(range(8))), tuple(range(8, 16))]
        for i in range(8):
            j = (i+1) % 8
            faces.append((i, j, j+8, i+8))
        part = m.add("panel", verts, faces, finish)
        part.rotate((0, 0, 1), angle).translate((x, 0, z))


def halyards(m, x, z, width, tall):
    """Yardarms, supports, signal halyards and an offset flagstaff."""
    for side in SIDES:
        y = side*width
        m.rod((x, 0, z), (x, y, z), .172, "yard", PAINT, 6)
        m.rod((x, y*.94, z), (x, y*.32, z-1.78), .098, "stay", GREY, 5)
        m.mast(x, y, z, z+2.3, .071, m=BLACK)
        for offset in (0, .57, 1.14):
            m.rod((x, y-side*offset, z), (x, y-side*(.32+offset*.44), z-tall),
                  .041, "signal halyard", BLACK, 4)
    y = width-.24
    m.mast(x, y, z, z+3.48, .092, m=GREY)
    m.flag_top = np.array([x, y, z+3.37])


def stern(m, length, x, half, height, cabin=False):
    """Single recessed hangar, inset windows, safety nets and deck tie-downs."""
    z = 5.66
    aft_deck(m, -.494*length, x-.04, z, half*2, x, 1)
    roof = z+height
    octagon(m, x, x+20.2, half-.18, z-.61, roof, 1.16, .73, name="hangar")
    octagon(m, x-.05, x+20.3, half-.72, roof-.17, roof+.11, 1.10, finish=DECK)
    for side in SIDES:
        y = side*(half-.45)
        m.cbox(x-.08, side*4.05, z+1.26, .27, 1.30, 2.33, "door surround", DECK)
        m.cbox(x-.25, side*4.05, z+1.26, .15, 1.06, 2.07, "hangar access", GREY)
        m.cbox(x-.34, side*4.05, z+1.81, .13, .64, .6, "door window", GLASS)
        m.cbox(x-.39, side*3.56, z+4.61, .34, .28, 2.02, "warning", "marking_yellow")
        for j in range(3):
            m.cbox(x-.58, side*3.56, z+4.01+j*.59, .10, .29, .25, "bands", BLACK)
        rails(m, x+1.16, x+14.1, side*(half-.9), roof+.12)
        pipe_runs(m, x+1.69, x+11.98, y-side*.23, z+height-2.43, side)
        hatch(m, x+4.38, y, z+1.01, side)
        grating(m, x+9.4, y, z+2.82, 5.65, 2.17, side)
        life_ring(m, x+2.31, y+side*.12, z+1.38)
        m.cbox(x+14.82, y, z+2.4, 4.46, .28, 2.87, "recess", DECK)
        for dx in (13.81, 15.83):
            m.cbox(x+dx, y+side*.22, z+2.4, 1.92, .19, 2.52, "locker", GREY)
        m.cbox(x+4.26, y*.66, roof+.61, 2.56, 1.46, .97, "roof locker", PAINT)
        m.mast(x+4.26, y*.66, roof+1, roof+5.53, .089, m=BLACK)
        for xx in np.linspace(-.494*length+3.74, x-3.74, 6):
            m.cylinder(xx, side*(half-1.55), z, z+.06, .21, 6, "tie down", m=BLACK)
    if not cabin:
        # A low row of deck floodlights and a warning rail over the door.
        m.cbox(x-.49, 0, z+6.83, .38, 7.91, .19, "rail", DECK)
        for y in (-3.57, -1.82, 1.82, 3.57):
            m.cbox(x-.62, y, z+6.56, .34, .60, .36, "lamp", WHITE)
        return roof
    # Glazed flying control cabin over the shutter.
    octagon(m, x, x+4.3, 2.21, roof, roof+1.18, .82)
    octagon(m, x, x+4.3, 2.21, roof+1.16, roof+2.03, .82, -.25, finish=GLASS)
    octagon(m, x-.4, x+4.7, 2.61, roof+2., roof+2.27, .93, finish=GREY)
    for y in (-1.3, 0, 1.3):
        m.rod((x, y, roof+1.14), (x-.25, y, roof+2.05), .09, "window post", PAINT, 5)
    return roof


def nansen(m, spec):
    length = spec["length_m"]
    section = hull(m, length, 16.8, 4.6)
    forebody(m, length, section, [(.749, 4.18, 6.4)], .77)
    roof = stern(m, length, -38.56, 7.38, 7.23, cabin=True)
    # An aft raked funnel with a black cap, paired channels and slatted sides.
    octagon(m, -24.51, -10.26, 6.65, 5.18, 12.84, 1.4, .56, name="funnel base")
    octagon(m, -22.24, -10.91, 4.66, 12.61, 19.15, 1.42, 1.19, -2.08, name="funnel")
    octagon(m, -23.28, -14, 3.63, 18.97, 19.85, 1.21, .13, -.18, finish=BLACK)
    octagon(m, -13.32, 2.22, 4.78, 5.04, 10.2, 1.23, .26, name="waist")
    octagon(m, -12.63, 2.11, 7.34, 10.07, 10.53, .8, name="boat deck", finish=DECK)
    for side in SIDES:
        y = side*6.22
        launch(m, -5.26, y, 6.96, side)
        m.cylinder(-19.27, side*1.55, 19.77, 20.42, 1.17, 10, "rim", m=DECK)
        m.cylinder(-19.27, side*1.55, 20.38, 20.49, .93, 10, "exhaust", m=BLACK)
        grating(m, -17.6, side*4.32, 14.96, 5.94, 2.42, side)
        grating(m, -15.42, side*6.39, 9.17, 4.36, 4.14, side, 8)
        hatch(m, -12.48, side*6.57, 6.67, side)
        rails(m, -10.8, -.6, side*7.18, 10.54)
        m.rod((-10.76, side*7.06, 5.34), (-10.76, side*7.06, 10.29), .21, "post", PAINT, 6)
        for i in range(4):
            x = -8.39+i*1.35
            m.rod((x, side*.52, 10.79), (x, side*4.32, 12.84), .63, "canister", GREY, 4)
            m.rod((x, side*4.33, 12.85), (x, side*4.54, 12.96), .58, "cap", DECK, 4)
    m.cylinder(-29.66, 0, roof, roof+1.51, 1.62, 10, "aft pedestal", m=PAINT)
    m.dome(-29.66, 0, roof+1.49, 1.27)
    m.mast(-26.28, 0, roof, 21.6, .14, 5.26, m=GREY)
    fittings(m, -23.17, 4.73, 13.64, 3)
    # Two stepped, sloping tiers below a broad glazed bridge.
    octagon(m, -.84, 27.84, 7.93, 5.18, 10.46, 2.24, .58, -.27)
    octagon(m, -.53, 26.67, 7.43, 10.39, 14.87, 2.23, .65, -.71)
    octagon(m, -.35, 25.65, 7.13, 14.66, 15.02, 2.16, finish=DECK)
    for side in SIDES:
        grating(m, 6.66, side*7.63, 8.28, 6.36, 2.59, side, 6)
        life_ring(m, 11.43, side*7.98, 7.28)
        hatch(m, 14.12, side*7.81, 7.38, side)
        for i in range(5):
            m.cbox(13.14+i*2.28, side*7.04, 13.63, 1.25, .26, .78, "port", GLASS)
        pipe_runs(m, 15.83, 24.31, side*7.86, 7.52, side)
        steps(m, 31.15, side*5.27, 6.41, 3.93, side, -4.56)
        grating(m, 5.06, side*7.16, 12.43, 4.84, 2.76, side)
        m.cbox(3.27, side*5.29, 15.31, 3.19, 3.21, .62, "balcony", GREY)
        m.dome(3.27, side*5.29, 15.58, 1.32)
        m.mast(20.16, side*4.56, 18.17, 22.22, .11, m=GREY)
        m.cylinder(21.6, side*3.48, 18.12, 18.86, .43, 8, "mount", m=PAINT)
        m.cylinder(side*3.48, 19.21, 21.23, 22.17, .44, 10, "lamp", axis="x", m=GREY)
        m.cylinder(side*3.48, 19.21, 22.12, 22.23, .38, 10, "lens", axis="x", m=GLASS)
    wheelhouse(m, 21.74, 14.94, 12.21, True)
    octagon(m, 13.48, 18.29, 2.48, 18.13, 18.73, .67, .18, name="roof locker")
    m.mast(16.12, 0, 18.66, 20.18, .28, m=GREY)
    m.cbox(16.12, 0, 20.27, .48, 4.34, .34, "scanner", WHITE)
    bollards(m, 37.93, 4.63, section(.783)[1])
    # Substantial square array tower. The plates and their dark reveal
    # follow the slope on all four faces, below a separate topmast.
    x = 7.54
    octagon(m, x-5.63, x+5.63, 5.63, 14.89, 18.91, 1.13, 1.13)
    octagon(m, x-4.5, x+4.5, 4.5, 18.86, 27.66, .98, .94)
    for i in range(4):
        panel(m, x, 23.29, 4.026, 4.52, 4.29, .94/8.8, i*math.pi/2)
    octagon(m, x-3.8, x+3.8, 3.8, 27.56, 27.96, .98, finish=DECK)
    octagon(m, x-3.7, x+3.7, 3.7, 27.91, 28.31, .98)
    m.cylinder(x, 0, 28.12, 32.15, 1.34, 8, "topmast", r_top=.46, m=PAINT)
    m.cbox(x, 0, 32.1, 1.39, 5.3, .45, "scanner", DECK)
    m.mast(x, 0, 32.04, 36.71, .138, 3.22, m=GREY)
    m.sphere(x, 0, 36.75, .34, 8, m=WHITE)
    halyards(m, x-1.58, 28.63, 6.78, 10.43)
    for side in SIDES:
        m.dome(x+1.63, side*2.08, 28.26, .71)
        m.mast(x-2, side*2.24, 28.28, 32.73, .097, m=BLACK)
    m.posts = [(25.71, -3.34, 17.28, -6., -16.),
               (-length*.463, 5.12, 7.58, 26., 3.5),
               (-39.41, 1.71, roof+2.02, 176., -14.)]


def gorshkov(m, spec):
    """Tall spire, recessed panels, a flush waist and two small aft platforms."""
    length = spec["length_m"]
    section = hull(m, length, 16.40, 4.7)
    forebody(m, length, section, [(.718, 7.72, 6.01), (.777, 6.1, 6.82)], 1.14)
    roof = stern(m, length, -40.56, 7.43, 7.71)
    for side in SIDES:
        y = side*4.36
        m.cylinder(-34.41, y, roof, roof+1.13, 1.86, 10, "plinth", m=GREY)
        octagon(m, -35.93, -33.27, 1.48, roof+1.07, roof+2.72, .41,
                .36, .15, y=y, name="cover")
        m.rod((-35.47, y, roof+1.91), (-38.17, y, roof+2.41), .21, "barrel", DECK, 8)
    m.cylinder(-35, 0, roof-.12, roof+1.37, 1.98, 10, "base", m=PAINT)
    m.dome(-35, 0, roof+1.25, 1.68)
    octagon(m, -32.46, -21.17, 2.31, roof-.13, roof+2.38, 1.14, .39)
    m.mast(-27.43, 0, roof+2.21, 23.94, .33, 7.93, m=GREY)
    for side in SIDES:
        m.rod((-26, side*1.74, roof+2.32), (-27.43, 0, 21.47), .17, "stay", DECK, 6)
        m.mast(-27.43, side*3.55, 21.63, 24.71, .09, m=BLACK)
    # One broad exhaust casing, set into the after superstructure.
    octagon(m, -24.03, -6.39, 7.49, 5.21, 13.46, 1.81, 1.14, .38)
    octagon(m, -22.34, -8.14, 6.51, 13.06, 19.78, 1.82, 2.31, -.94)
    octagon(m, -21.14, -11.14, 4.42, 19.66, 20.74, 1.14, .37, -.25, finish=BLACK)
    for side in SIDES:
        y = side*6.95
        hatch(m, -11.66, y+side*.32, 6.99, side)
        grating(m, -16.71, y, 9.03, 5.88, 3.95, side, 8)
        m.cbox(-16.33, side*5.76, 14.65, 7.35, .42, 1.68, "intake", DECK)
        for i in range(11):
            m.cbox(-19.56+i*.64, side*5.98, 14.65, .18, .14, 1.62, "vane", PAINT)
        m.cylinder(-16.02, side*1.69, 20.63, 21.13, 1.44, 10, "uptake", m=DECK)
    octagon(m, -9.43, 5.29, 4.64, 5.14, 11.1, 1.14, .47)
    octagon(m, -10.02, 6.14, 7.45, 10.97, 11.43, 1.58, finish=DECK)
    for side in SIDES:
        y = side*6.02
        launch(m, -2.8, y, 7.42, side)
        rails(m, -8.6, 3.68, side*7.34, 11.45)
        m.cbox(2.61, y, 8.27, 1.88, 2.52, 5.48, "pillar", PAINT)
        m.rod((-7.84, side*7.15, 5.34), (-7.84, side*7.15, 11.17), .23, "support", PAINT, 6)
        life_ring(m, 2.63, side*7.36, 7.38)
        m.cbox(-4.32, side*3.4, 12.12, 6.65, 3.68, 1.42, "work deck", PAINT)
        m.dome(-6.18, side*3.43, 12.71, 1.61)
    # A continuous forward block with a deep bridge fascia, separate wings
    # and a high, clipped pyramid above the large rectangular array faces.
    octagon(m, 3.39, 26.84, 7.94, 5.18, 14.9, 2.45, 1.24, -1.02)
    for side in SIDES:
        grating(m, 8.4, side*7.48, 8.73, 4.41, 2.93, side)
        hatch(m, 19.82, side*7.74, 7.39, side)
        for j in range(6):
            m.cbox(10.4+j*2.04, side*7.08, 12.92, 1.16, .22, .62, "window", GLASS)
        m.cbox(4.53, side*5.64, 14.02, 3.41, 2.96, .41, "wing", GREY)
        m.dome(4.53, side*5.64, 14.21, 1.23)
        m.mast(17.71, side*4.57, 18.06, 23.11, .11, m=BLACK)
    wheelhouse(m, 21.11, 14.86, 11.92)
    x = 9.
    octagon(m, x-5.72, x+5.72, 5.72, 14.63, 18.65, 1.44, .65, -.18)
    octagon(m, x-5., x+5., 5., 18.48, 24.74, 1.18, 1.14)
    for i in range(4):
        panel(m, x, 21.74, 4.42, 4.44, 3.72, 1.14/6.26, i*math.pi/2)
    octagon(m, x-4.09, x+4.09, 4.09, 24.56, 25.11, 1.21, .08, finish=DECK)
    octagon(m, x-3.96, x+3.96, 3.96, 25, 31.71, 1.01, 2.53)
    for side in SIDES:
        m.rod((x, 0, 28.94), (x, side*5.14, 28.94), .25, "yard", GREY, 6)
        m.rod((x, side*2.57, 26.41), (x, side*5.14, 28.94), .13, "brace", PAINT, 5)
        m.mast(x, side*4.74, 28.91, 31.74, .13, m=DECK)
        m.dome(13.8, side*3.78, 18.21, .85)
    halyards(m, x-1.14, 25.14, 7.22, 9.91)
    m.cylinder(x, 0, 31.57, 32.31, 1.86, 8, "drum", m=DECK)
    m.cbox(x, 0, 32.8, 1.86, 4.23, 1.46, "scanner", GREY)
    m.cbox(x+.92, 0, 32.81, .24, 4.14, 1.13, "face", DECK)
    m.mast(x, 0, 33.46, 36.24, .13, 1.81, m=BLACK)
    m.posts = [(25.11, -3.42, 17.15, -7., -15.),
               (-length*.467, 5.16, 7.66, 24., 4.),
               (-41.44, 1.52, roof+1.89, 176., -14.)]


def steregushchiy(m, spec):
    """Compact low house with a round white cap above its angular mast."""
    length = spec["length_m"]
    section = hull(m, length, 13., 3.7)
    forebody(m, length, section, [(.749, 4.16, 5.78)], .84)
    roof = stern(m, length, -31.17, 5.92, 6.85)
    # Two low shoulders and a raked stack share the hangar's roof.
    octagon(m, -22.13, -11.5, 3.83, roof-.15, 16.32, 1.36, 1.16, -.98)
    octagon(m, -22.21, -13.43, 2.86, 16.21, 17.07, .99, .25, -.14, finish=BLACK)
    octagon(m, -30., -24.4, 1.72, roof, 13.42, .68, .33)
    m.mast(-26.38, 0, 13.27, 19.64, .19, 5.76, m=PAINT)
    m.dome(-29., 0, 13.33, .84)
    for side in SIDES:
        y = side*3.64
        m.cylinder(-27.21, y, roof, roof+.83, 1.34, 10, "platform", m=DECK)
        m.cylinder(-27.21, y, roof+.78, roof+2.07, 1.07, 10, "cover", r_top=.74, m=GREY)
        m.rod((-27.97, y, roof+1.41), (-30.48, y, roof+1.78), .135, "barrel", DECK, 6)
        grating(m, -16.83, side*3.32, 14.08, 5.98, 1.42, side, 4)
        m.rod((-24.27, side*1.07, roof), (-26.38, 0, 17.78), .095, "stay", BLACK, 5)
    # A shallow break at the waist, with a boat on one side and raft
    # racks and an open companionway on the other.
    octagon(m, -12.43, 2.48, 3.78, 5.05, 9.52, 1.05, .38)
    octagon(m, -12.58, 2.63, 5.81, 9.45, 9.88, 1.16, finish=DECK)
    launch(m, -6.28, -4.94, 6.59, -1)
    steps(m, -8.08, 4.73, 5.32, 4.53, 1, 4.24)
    hatch(m, -9.63, 3.74, 6.56, 1)
    life_ring(m, -8.04, 3.87, 6.84)
    for side in SIDES:
        rails(m, -10.89, .18, side*5.72, 9.89)
        m.cbox(-1.17, side*4.58, 7.53, 1.78, 2.51, 4.42, "bulkhead", PAINT)
        for i in range(4):
            x = -9.36+i*1.17
            m.rod((x, side*.4, 10.18), (x, side*4.48, 11.51), .55, "tube", GREY, 8)
            m.rod((x, side*4.47, 11.51), (x, side*4.67, 11.57), .49, "cover", DECK, 8)
    fittings(m, -3.95, 3.62, 10.62, 2)
    # Straight, low forward face. Keep the roof narrow enough for
    # the slanted mast feet to be distinct in a head-on view.
    octagon(m, -.91, 21.51, 6.23, 5.18, 12.37, 1.86, 1.42, -1.31)
    for side in SIDES:
        grating(m, 6.24, side*5.78, 7.85, 4.63, 2.23, side)
        hatch(m, 14.9, side*5.94, 6.99, side)
        for i in range(5):
            m.cbox(7.13+i*1.97, side*5.19, 10.96, 1.21, .21, .61, "window", GLASS)
        m.cbox(1.31, side*4.11, 11.68, 2.68, 2.34, .31, "balcony", GREY)
        m.dome(1.31, side*4.11, 11.81, .92)
    wheelhouse(m, 14.56, 12.14, 9.33)
    x = 5.42
    octagon(m, x-4.31, x+4.31, 4.31, 12.17, 15.64, 1.03, .87)
    octagon(m, x-3.52, x+3.52, 3.52, 15.52, 20.61, .92, 1.28)
    for i in range(4):
        panel(m, x, 18.14, 2.88, 2.47, 2.31, 1.28/5.09, i*math.pi/2)
    octagon(m, x-2.49, x+2.49, 2.49, 20.52, 20.98, .54, finish=DECK)
    halyards(m, x-1.08, 20.88, 5.37, 7.39)
    m.cylinder(x, 0, 20.86, 22.27, 1.66, 10, "pedestal", r_top=1.51, m=GREY)
    m.sphere(x, 0, 23.67, 2.23, 18, name="spherical radome")
    m.mast(x, 0, 25.74, 29.46, .14, 3.64, m=BLACK)
    for side in SIDES:
        m.mast(x-1.12, side*2.1, 20.64, 26.73, .072, m=GREY)
        m.mast(12.55, side*3.43, 15.23, 18.82, .091, m=GREY)
    m.posts = [(18.57, -2.37, 14.58, -6., -18.),
               (-length*.461, 4.05, 7.43, 24., 5.),
               (-32.14, 1.43, roof+1.89, 175., -16.)]


BUILDERS = {
    "rnon_ffg_fridtjof_nansen": nansen,
    "rfn_ffg_admiral_gorshkov": gorshkov,
    "rfn_fsg_steregushchiy": steregushchiy,
}

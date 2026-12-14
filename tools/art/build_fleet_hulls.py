"""Original exterior models for Fleet Builder. Bow +X, port +Y, water Z=0.

These are stylised, unfitted hulls. Deck markings, doors, working areas
and bridges are composed for the observer and printed reference cards.
"""
import math

import numpy as np

from artkit import split_hull_materials
from build_escorts import (BLACK, DECK, GLASS, GREY, PAINT, SIDES, WHITE,
                           grating, hatch, life_ring, octagon, pipe_runs, steps)
from build_lifeline_ships import rails, round_top
from build_support_ships import bollards, landing_circle, lifeboat, windows

YELLOW = "marking_yellow"
RED = "hazard_red"
FLIGHT = "flight_deck"
CHALK = "airframe_light"


def shell(m, length, beam, draft, aft, fore, *, end=.51, flare=1.03,
          stern=.83, bow=1.68, rake=.04, offset=(0., 0.), marked=True):
    """Loft a hard chine and a smooth upper strake with a real boot stripe.

    Share the deck outline with the safety rails and the hull number anchors.
    The stem can lean in either direction without folding the last station.
    """
    rings = []
    count = 48
    for i in range(count+1):
        t = i/count
        after = max(0., 1.-t/.20)**2
        nose = max(0., (t-end)/(1.-end))
        half = beam*.5*(1.-(1.-stern)*after)*(1.-.974*nose**bow)
        deck = aft+(fore-aft)*max(0., (t-.43)/.57)**2.22
        keel = -draft*(1.-.62*after-.73*nose**3)
        x = (t-.5)*length+offset[0]
        delta = length*rake*nose**2.65
        wl = x-max(0., delta)
        cap = x+min(delta, 0.)
        row = [(wl-.27*delta, 0, keel),
               (wl-.23*delta, half*.57, .91*keel),
               (wl-.08*delta, half*.89, keel*.54),
               (wl, half*.96, -.39), (wl, half*.97, .43),
               (wl+.45*delta, half*(.48+.51*flare), .46*deck),
               (cap, half*flare, deck), (cap, 0, deck)]
        row += [(xx, -y, z) for xx, y, z in reversed(row[1:-1])]
        rings.append([(xx, y+offset[1], z) for xx, y, z in row])
    n = len(rings[0])
    edges = []
    for i in range(count):
        for k in range(n):
            a = n*i+k
            b = n*i+(k+1) % n
            edges.append((a, b, b+n, a+n))
    last = count*n
    edges.extend([tuple(range(n-1, -1, -1)), tuple(range(last, last+n))])
    shape = m.add("hull", np.reshape(rings, (-1, 3)), edges, PAINT, smooth=32)
    split_hull_materials(shape, draft)
    if marked:
        index = 41
        p = np.asarray(rings[index][5])
        forward = np.subtract(rings[index+1][5], rings[index-1][5])
        up = np.subtract(rings[index][6], rings[index][4])
        normal = np.cross(up, forward)
        m.bow_mark = (p, normal/np.linalg.norm(normal))
    return [r[6] for r in rings]


def guard(m, edge, start, step=2):
    for side in SIDES:
        prev = None
        for i in range(start, len(edge)):
            x, y, z = edge[i]
            y = side*(y-.12)
            if i % step == 0:
                m.rod((x, y, z), (x, y, z+1.), .069, "upright", PAINT, 5)
            if prev is not None:
                for h in (.46, .98):
                    m.rod((prev[0], prev[1], prev[2]+h), (x, y, z+h),
                          .058, "guard line", PAINT, 4)
            prev = (x, y, z)


def staff(m, x, y, z, h):
    m.cylinder(x, y, z, z+h, .15, 8, "staff", m=PAINT)
    m.sphere(x, y, z+h, .21, m=WHITE)
    m.flag_top = np.array([x, y, z+h-.25])


def tower(m, x, y, z, h, wide):
    """Open tripod and tiered bridges on the island roof."""
    for s in SIDES:
        for dx in [-.68, .68]:
            m.rod((x+wide*dx, y+s*wide, z), (x-.68+dx*.53, y+s*.53, z+h),
                  .23, "tower leg", PAINT)
        for j in range(4):
            a = j/4
            b = (j+1)/4
            m.rod((x-.68*a+(wide*(1-a)+.53*a)*.68, y+s*(wide*(1-a)+.53*a), z+h*a),
                  (x-.68*b-(wide*(1-b)+.53*b)*.68, y+s*(wide*(1-b)+.53*b), z+h*b),
                  .125, "brace", PAINT)
    for f in [.34, .63, .89]:
        level = z+h*f
        w = wide*(2.-f)
        m.cbox(x-.68*f, y, level, 2.5, 2*w, .41, "yard", PAINT)
        m.cbox(x-.68*f, y, level+.25, 2.25, 2*w, .11, "tread", DECK)
        for s in SIDES:
            m.cylinder(x-.68*f, y+s*(w-.28), level, level+2., .11, 7, "pole", m=GREY)
    m.cbox(x-.68, y, z+h, 2.64, 3.32, .52, "platform", PAINT)
    m.dome(x-.68, y, z+h+.18, 1.14)


def consoles(m, x, y, z, length, width):
    octagon(m, x-length*.5, x+length*.5, width*.5, z, z+3.3, 1.3, -.34, y=y)
    octagon(m, x-length*.5-.51, x+length*.5+.51, width*.5+.51, z+3.3,
            z+3.62, 1.4, y=y, finish=DECK)
    octagon(m, x-length*.5-.47, x+length*.5+.47, width*.5+.47, z+3.62,
            z+3.94, 1.35, y=y)
    for s in SIDES:
        for at in np.arange(-length*.5+1.88, length*.5-1.4, 1.42):
            m.cbox(x+at, y+s*(width*.5+.21), z+2.11, 1.13, .18,
                   1.17, "wheelhouse glass", GLASS).rotate((1, 0, 0), -s*.10,
                                                          (x+at, y+s*(width*.5+.21), z+2.11))
        for dy in np.arange(-width*.5+1.96, width*.5-1.44, 1.54):
            m.cbox(x+s*(length*.5+.22), y+dy, z+2.11, .21, 1.23,
                   1.15, "wheelhouse glass", GLASS)


def doors(m, x, y, z, width, height):
    m.cbox(x, y, z+height*.5, .18, width, height, "door recess", BLACK)
    for i in range(int(height/.6)):
        m.cbox(x-.11, y, z+.34+.6*i, .12, width-.4, .54, "roller door", GREY)
    for s in SIDES:
        m.cbox(x-.17, y+s*(width*.5-.04), z+.86, .35, .35, 1.72, "post", YELLOW)


def boxes(m, xs, y, z, s, amount=4):
    for x in xs:
        m.cbox(x, y, z, 1.44*amount, 1.35, .46, "rack", DECK)
        for i in range(amount):
            xx = x+(i-(amount-1)*.5)*1.41
            m.cylinder(xx, z+.63, y-.62, y+.62, .52, 8, "canister", "y", m=CHALK)
            m.cylinder(xx, z+.63, y+s*.51-.064, y+s*.51+.064, .54, 8,
                       "retaining strap", "y", m=GREY)


def flight_lines(m, a, b, y, w, z):
    for s in SIDES:
        m.stripe((a, y+s*w, z), (b, y+s*w, z), .24, WHITE)
        for x in np.arange(a+.6, b, 4.6):
            m.stripe((x, y+s*(w+.19), z), (x+.94, y+s*(w+.95), z), .25, YELLOW)
    for x in [a, b]:
        m.stripe((x, y-w, z), (x, y+w, z), .23, WHITE)


def crane(m, x, y, z, span):
    m.cylinder(x, y, z-.2, z+6.8, 1.65, 12, "pedestal", m=GREY)
    m.cylinder(x, y, z+6.78, z+7.34, 2.25, 16, "turntable", m=DECK)
    m.cbox(x, y, z+9., 4.72, 4.03, 3.55, "crane", PAINT)
    m.cbox(x-1, y, z+10., 3.04, 4.18, 1.03, "cab", GLASS)
    for s in SIDES:
        top = (x+1.57, y+s*.82, z+14.57)
        m.rod((x+1.43, y+s*1.25, z+10.74), top, .27, "post", PAINT)
        for h in [0., 1.05]:
            m.rod((x-1., y+s*.82, z+8.45+h), (x-span, y+s*.66, z+12.+h), .32, "jib", PAINT)
        m.rod(top, (x-span, y+s*.66, z+13.12), .085, "cable", DECK)
    for t in np.linspace(0., 1., 9):
        m.cbox(x-1.-t*(span-1.), y, z+8.96+3.55*t, .24, 1.8, 1.1, "tie", PAINT)
    m.rod((x-span, y, z+12.72), (x-span, y, z+8.73), .081, "hoist", BLACK)
    m.cbox(x-span, y, z+8.53, .78, .62, 1.24, "block", YELLOW)


def dock_ship(m, spec):
    cargo = spec["id"] == "usn_lsd_harpers_ferry"
    L = spec["length_m"]
    sheer = shell(m, L, 25.8, 6.4, 9.45, 11.1, end=.66, stern=.94)
    guard(m, sheer, 26)
    # Dark stern door with an inset sill, side galleries and raised working deck.
    doors(m, -L/2-.09, 0, 1.6, 15.84, 7.75)
    for s in SIDES:
        m.box(-91, -37, min(8*s, 11.78*s), max(8*s, 11.78*s), 9.4, 12.69,
              "gallery", PAINT)
        m.cbox(-65, s*11.7, 10.2, 54., 1.5, .36, "walk", DECK)
        rails(m, -90.44, -40, s*12.42, 10.35)
        grating(m, -72., 11.81*s, 11.31, 6.72, 1.53, s)
        boxes(m, [-78, -53], s*12.95, 10.19, s)
        life_ring(m, -42., 12.48*s, 11.26)
    m.cbox(-66.3, 0, 12.65, 51, 25.1, .65, "overhang", PAINT)
    m.cbox(-66.3, 0, 13.01, 51, 25., .12, "flight deck", FLIGHT)
    m.helipad = (-54., 0., 13.11)
    m.landing_offsets = [(0., 0., 0.), (-24., 0., 0.)]
    m.deck_lamps = [(x+54., .18, s*11.) for s in SIDES for x in np.linspace(-89., -43., 12)]
    flight_lines(m, -90., -42., 0, 11., 13.15)
    for x in [-78., -54.]:
        landing_circle(m, x, 0, 13.14, 7.97)
    # The cargo variant carries the block aft. The other keeps the open
    # well, an extra crane and a low working deck in the middle.
    a = -32 if cargo else -9
    m.box(a, 38, -10.94, 10.94, 9.1, 15.8, "lower deckhouse", PAINT)
    m.cbox((38+a)/2, 0, 15.8, 38-a+.82, 22.6, .40, "roof", DECK)
    for s in SIDES:
        for x in range(a+3, 36, 12):
            grating(m, x, 10.99*s, 13.26, 4.21, 2.15, s)
            hatch(m, x+3.75, 10.99*s, 11.1, s)
        rails(m, a+.8, 37., 11.20*s, 16.)
        steps(m, 13.1, 11.56*s, 9.9, 6.05, s, 5.)
        lifeboat(m, 22.55, 11.72*s, 17.27, s, True)
        pipe_runs(m, a+1., 7., 11.04*s, 14.83, s)
        m.cbox(16., s*7.35, 18.17, 8.3, 3.69, 4.46, "funnel", PAINT)
        m.cbox(16., s*7.35, 20.65, 8.38, 3.71, .53, "funnel rim", BLACK)
        m.dome(15., s*7.3, 20.90, 1.18)
    if cargo:
        for x in (-25, -15):
            for y in (-5, 5):
                m.cbox(x, y, 16.34, 8.97, 7.40, .69, "cargo hatch", GREY)
                m.cbox(x, y, 16.72, 8.71, 7.08, .13, "recess", DECK)
        crane(m, -8.7, -7.04, 16., 19.)
    else:
        for s in SIDES:
            m.box(-39.63, -9., min(9.*s, 12.*s), max(9.*s, 12.*s),
                  9.17, 13.05, "side deck", PAINT)
            crane(m, -16.38, s*9.87, 13., 19.63)
            for x in [-34., -29., -24.]:
                m.cbox(x, s*5.12, 10., 4.15, 3., 1.23, "deck block", GREY)
    m.box(23., 39., -8.33, 8.33, 15.87, 23.4, "upper block", PAINT)
    for z in [18., 21.65]:
        windows(m, 23., 39., 8.36, z, 8)
        m.cbox(31., 0, z-1.51, 16.97, 17.72, .29, "gallery", GREY)
    consoles(m, 33.23, 0, 23.37, 12.2, 21.74)
    m.posts = [(40.04, -4.82, 25.54, -6., -15.),
               (-88., 7.28, 15.27, 9., 4.),
               (-42.77, -6.22, 15.38, 190., -3.8)]
    tower(m, 30.3, 0, 27.31, 11.8, 2.42)
    staff(m, 32.2, -3.4, 27.31, 11.)
    for s in SIDES:
        m.dome(31., s*7., 27.31, 1.72)
        boxes(m, [46, 55], s*10.29, 10.56, s)
        lifeboat(m, 51., s*7., 11.53, s, False)
        for x in [46., 53., 61.]:
            m.cbox(x, s*3.26, 10.63, 5.7, 3.12, 1.17, "foredeck locker", PAINT)
    bollards(m, 72., 5., 10.64)


def wasp(m, spec):
    L = spec["length_m"]
    shell(m, L, 32.3, 8., 13.8, 17.1, end=.66, stern=.94, flare=1.05)
    doors(m, -L*.5-.08, 0, 1.13, 16.7, 11.62)
    octagon(m, -127.91, 97., 15.39, 13.5, 18.36, 2.9, name="enclosed deck")
    footprint = [(-128, -17), (-123, -19), (-83, -19), (-77, -20.12),
                 (78, -20.12), (100, -16.17), (122, -12.66), (127.8, -10.5),
                 (127.8, 10.5), (118, 14.29), (71, 19.12), (-119, 19.12), (-128, 15.4)]
    m.plate(footprint, 17.66, 19.20, "deck rim", PAINT)
    m.plate(footprint, 19.20, 19.47, "deck", FLIGHT)
    m.deck_height = 19.47
    m.posts = [(48.6, -8.17, 33.42, -13., -11.),
               (-124.3, -7.53, 22.35, -6.3, 1.15),
               (-16.6, -2.88, 33.38, 192., -9.)]
    z = 19.54
    for a, b in zip(footprint, footprint[1:]+footprint[:1]):
        m.stripe((a[0]*.99, a[1]*.956, z), (b[0]*.99, b[1]*.956, z), .22, WHITE)
    for x in range(-124, 111, 6):
        m.cbox(x, 7.65, z, 3.65, .28, .04, "landing track", WHITE)
        m.cbox(x, -3.3, z, 4.26, .23, .04, "taxi line", YELLOW)
    for x in range(-108, 110, 27):
        m.circle(x, 7.65, z+.025, 8.03, .28, WHITE)
        for s in SIDES:
            m.stripe((x-1.5, 7.65+s*1.07, z+.03), (x+1.5, 7.65+s*1.07, z+.03), .32, WHITE)
            m.stripe((x, 7.65+s*7.6, z+.03), (x, 7.65+s*9.6, z+.03), .35, YELLOW)
        m.stripe((x, 6.58, z+.03), (x, 8.72, z+.03), .27, WHITE)
    for x in [-88., -56., 78.]:
        for s in SIDES:
            m.stripe((x+s*9., -15., z), (x+s*9., -5., z), .28, YELLOW)
            m.stripe((x-9., -10.+s*5., z), (x+9., -10.+s*5., z), .28, YELLOW)
    for s in SIDES:
        lift = -55. if s == 1 else -88.
        octagon(m, lift-10.6, lift+10.6, 6., 17.62, 19.36, 1.75, y=s*23., finish=PAINT)
        octagon(m, lift-10.57, lift+10.57, 5.96, 19.36, 19.49, 1.75, y=s*23., finish=DECK)
        flight_lines(m, lift-9.5, lift+9.5, s*22.22, 4.05, z+.01)
        m.cbox(lift, 15.5*s, 15.44, 19., .4, 5.32, "lift recess", BLACK)
        for x in [lift-7.66, lift+7.66]:
            m.rod((x, s*15., 10.9), (x, s*25.25, 17.78), .67, "lift brace", PAINT)
        m.cbox(-20., 16.74*s, 12.71, 174., 3.55, .67, "catwalk", PAINT)
        for x in [-103, -80, -48, -20, 9, 37, 62]:
            if abs(x-lift) < 14:
                continue
            m.cbox(x, s*16.14, 15.21, 17., 3.44, 4.63, "gallery", PAINT)
            grating(m, x+4.11, 17.93*s, 15.24, 4.05, 1.9, s)
            hatch(m, x-.28, 17.94*s, 14.51, s)
            boxes(m, [x-4.], s*18.36, 13.56, s)
            m.cbox(x, 16.64*s, 9.6, 16.3, .39, 2.78, "boat bay", DECK)
            for p in [-5., 0., 5.]:
                m.cbox(x+p, s*16.91, 9.6, .52, .51, 3.02, "bay pier", PAINT)
        for x in [-22., 32.]:
            lifeboat(m, x, s*18., 10.49, s, False)
    island = -12.94
    octagon(m, -35., 50., 6.45, 19.38, 25., 2.28, .56, y=island)
    for x in [-22.35, 19.41]:
        octagon(m, x-5.3, x+5.3, 4.17, 24.92, 35., .82, .32, -1., island)
        octagon(m, x-6.37, x+4.37, 3.95, 34.86, 36., .82, y=island, finish=BLACK)
        for s in SIDES:
            grating(m, x, island+s*4., 29.6, 6.44, 4.31, s, 8)
            m.cbox(x-.9, island+s*2., 36.25, 4.57, 1.8, .67, "stack cap", GREY)
    for x in [-3., 38.1]:
        octagon(m, x-8.9, x+8.9, 5.75, 24.89, 31.1, 1.25, y=island)
        for s in SIDES:
            grating(m, x-1.91, island+s*5.78, 26.6, 7.51, 1.73, s)
            hatch(m, x+4., island+s*5.77, 26.36, s)
        consoles(m, x, island, 31.1, 18.38, 13.68)
        tower(m, x-2.5, island, 35.04, 14.1, 2.75)
        m.dome(x+4.34, island, 35.04, 2.35)
    staff(m, 36., island-4.61, 35.02, 13.25)
    for x in [-32., 9., 26., 47.]:
        m.dome(x, island-1., 25.14, 2.0)
    rails(m, -34., 48., island+6.21, 25.02)


def pad(m, x, length, width, z, radius, side=False):
    octagon(m, x, x+length, width*.5, z-.58, z-.12, 1.7, name="pad rim")
    octagon(m, x, x+length, width*.5, z-.12, z, 1.7, finish=FLIGHT)
    flight_lines(m, x+1.02, x+length-1.02, 0, width*.5-1.35, z+.068)
    spots = [-width*.23, width*.23] if side else [0.]
    # The two painted marks on Independence are too close together
    # for two visiting tiltrotors. Use one at a time.
    m.helipad = (x+.45*length, spots[0], z+.04)
    m.deck_lamps = [(dx-.45*length, .18, spots[0]-s*(width*.5-1.35))
                    for s in SIDES for dx in np.linspace(2., length-2., 8)]
    for y in spots:
        landing_circle(m, x+.45*length, y, z+.05, radius)
        m.stripe((x+1., y, z+.09), (x+length*.45-radius-.44, y, z+.09), .29, YELLOW)
        for s in SIDES:
            m.stripe((x+length*.45+radius+.33, y+radius*.62*s, z+.09),
                     (x+length-1.64, y+radius*.62*s, z+.09), .27, WHITE)


def floodlights(m, x, y, z):
    for s in SIDES:
        m.cylinder(x, y*s, z, z+2.45, .13, 7, "lamp post", m=PAINT)
        m.cbox(x, y*s, z+2.76, .47, 1.36, .73, "floodlight", GREY)
        for dy in [-.31, .31]:
            m.cbox(x-.26, y*s+dy, z+2.76, .095, .52, .51, "lamp", WHITE)


def trimaran(m, spec):
    L = spec["length_m"]
    shell(m, L, 12.4, 4.2, 6.07, 8.97, end=.39, stern=.82, bow=1.42, rake=.067)
    for s in SIDES:
        shell(m, 64., 4.29, 3.2, 5.5, 6.58, end=.35, stern=.86,
              bow=1.25, rake=.093, offset=(-30.5, s*13.27), marked=False)
    # Faceted crossdeck, leaving daylight between the three sterns.
    outline = [(-63., -15.44), (-10., -15.44), (26., -8.9), (44., -4.42),
               (60.45, -.83), (60.45, .83), (44., 4.42), (26., 8.9),
               (-10., 15.44), (-63., 15.44)]
    m.plate(outline, 4.43, 7.66, "crossdeck", PAINT)
    m.plate(outline, 7.66, 7.81, "tread", DECK)
    for s in SIDES:
        m.rod((-58., s*5.7, 3.16), (-58., s*13.22, 5.11), .52, "brace", PAINT)
        m.cbox(-56.28, s*15.41, 5.82, 7.35, .24, 1.57, "transom recess", BLACK)
        for i in range(3):
            m.cbox(-59.+i*2.72, s*15.58, 5.82, .48, .26, 1.74, "brace", PAINT)
        rails(m, -51.72, -24.25, s*15.21, 7.75)
        boxes(m, [-47., -34.], s*15.56, 6.23, s)
        m.cbox(-7.5, s*15., 6.31, 12.77, .64, 2.08, "boat alcove", BLACK)
        life_ring(m, -17., s*15.44, 6.18)
        m.rod((2., 12.9*s, 7.13), (39., 4.63*s, 7.78), .42, "knuckle", GREY)
    pad(m, -62.45, 38., 29.72, 8.26, 5.26, True)
    doors(m, -63.54, 0, 1.16, 8.8, 4.65)
    octagon(m, -23.77, 23.51, 12.69, 7.69, 15.43, 4.23, 2.86, -2.71)
    octagon(m, -25.64, 16., 9.99, 15.43, 15.73, 2.32, finish=DECK)
    for s in SIDES:
        doors(m, -24.8, 4.35*s, 8.25, 7.39, 6.31)
        for x in (-13., -4., 4.):
            grating(m, x, s*11.07, 12.57, 6.33, 2.28, s, 7)
        m.rod((-22., s*11.61, 10.79), (7., s*11.61, 10.79), .25, "walk", GREY)
        rails(m, -18.41, -2.61, s*9.62, 15.79)
        m.box(-13., -4., min(s*2., s*6.), max(s*2., s*6.), 15.6, 16.92, "flush vent", GREY)
        m.cbox(-8.49, 4.*s, 17.03, 8.54, 3.47, .22, "recess", BLACK)
        m.dome(-17.27, s*5.44, 15.78, 1.5)
    floodlights(m, -23.5, 7.4, 15.75)
    consoles(m, 8., 0, 15.67, 12., 15.37)
    m.posts = [(15.4, -3.35, 18.05, -5., -14.),
               (-59.5, 10.13, 10.38, 13., 7.7),
               (-26.3, 3.61, 17.8, 174., -12.)]
    octagon(m, -.58, 7.7, 3.16, 19.42, 26.69, 1.32, 1.98, -1.17)
    m.mast(1.94, 0, 26.44, 32.52, .27, 5.11)
    staff(m, 5.21, -3.52, 19.61, 8.26)
    bollards(m, 34.17, 3.77, 8.22)


def freedom(m, spec):
    edge = shell(m, spec["length_m"], 16.69, 4.33, 5.91, 8.98, end=.50, stern=.92,
                 flare=1.105, bow=1.63, rake=.068)
    guard(m, edge, 32, 1)
    doors(m, -58.04, 0, 1.11, 9.9, 4.36)
    pad(m, -57.82, 28.1, 16.93, 6.29, 5.63)
    octagon(m, -29.39, 24.39, 8.73, 5.9, 12.67, 2.14, 1.46, -1.48)
    doors(m, -30.27, 0, 6.33, 9.67, 5.8)
    octagon(m, -30.51, 21.17, 7.46, 12.60, 12.91, 2.16, finish=DECK)
    floodlights(m, -28.61, 5.75, 12.91)
    for s in SIDES:
        rails(m, -28.66, -14.71, 7.21*s, 12.9)
        boxes(m, [-43.05], 8.86*s, 4.48, s)
        life_ring(m, -28.94, s*8.53, 8.36)
        m.cbox(-18., s*8.24, 8.77, 12., .68, 3.32, "boat alcove", BLACK)
        lifeboat(m, -18., s*8.36, 8.56, s, False)
        for x in [-6., 12.36]:
            grating(m, x, 8.12*s, 9.96, 6.79, 2.37, s, 7)
        m.rod((-26.91, s*8.77, 7.04), (19., s*8.77, 7.04), .14, "rail", GREY)
        for i in range(3):
            m.cbox(1.+i*2.31, s*8.15, 9.39, 1.54, .46, 1.52, "recess", GREY)
        m.dome(-23.63, 4.8*s, 12.91, 1.23)
        octagon(m, -16., -3., 1.94, 12.86, 16.65, 1.49, .46, -1.4, y=3.71*s)
        m.cbox(-10.91, 3.71*s, 16.73, 8.97, 2.53, .22, "exhaust rim", BLACK)
        for x in [-14., -12., -10., -8.]:
            m.cbox(x, 3.71*s, 16.91, .26, 2.66, .18, "grille", GREY)
    octagon(m, -1., 21., 6.92, 12.87, 15.94, 2.59, .57, -1.44)
    consoles(m, 10.4, 0, 15.91, 12.77, 13.98)
    m.posts = [(17.63, -3.33, 18.17, -5., -13.7),
               (-55.45, -5.73, 8.49, -9., 7.8),
               (-31.18, -2.79, 14.81, 185., -13.)]
    tower(m, 7.36, 0, 19.85, 8.8, 2.63)
    staff(m, 10.67, -3.3, 19.85, 7.96)
    bollards(m, 39., 3.58, 7.74)


def zumwalt(m, spec):
    edge = shell(m, spec["length_m"], 25.99, 7.96, 7.88, 10.2,
                 end=.49, stern=.94, flare=.80, bow=1.12, rake=-.052)
    pad(m, -92.22, 43.41, 19.03, 8.34, 6.25)
    m.posts = [(24.92, -2.61, 28.01, -4., -13.7),
               (-89.7, 7.28, 10.53, 9., 10.3),
               (-50., 2.66, 19.49, 177., -11.)]
    octagon(m, -48.51, 30., 10.44, 7.77, 17.35, 3.93, 1.78, -1.25)
    doors(m, -49.05, 0, 8.36, 13.31, 8.38)
    octagon(m, -49.32, 27.37, 8.87, 17.24, 17.58, 2.78, finish=DECK)
    octagon(m, -33.88, 25.6, 8.36, 17.54, 26.67, 3.16, 2.05, -2.01)
    octagon(m, .97, 21.55, 6.32, 26.65, 28.65, 2.53, .44, -.17, finish=GLASS)
    octagon(m, -31.23, 19.95, 5.93, 28.65, 31.61, 3.21, .72, -.54)
    octagon(m, -32.32, 3.3, 6.37, 26.61, 28.77, 1.24, .41, -.38)
    octagon(m, -15.64, 4.26, 5.13, 31.60, 34.64, 2.21, .68, -.79)
    octagon(m, -11.09, -.18, 2.72, 34.41, 37.13, 1.6, .31, finish=GREY)
    m.mast(-6., 0., 37.12, 42.26, .27, 2.93)
    staff(m, -22.24, -3., 31.61, 6.91)
    for s in SIDES:
        for x in np.linspace(3., 18., 10):
            m.rod((x, 6.34*s, 26.65), (x-.16, 5.9*s, 28.68), .12, "frame", PAINT)
        for x in [-31., -14., 4., 19.]:
            grating(m, x, 9.61*s, 13.07, 5.76, 2.05, s, 6)
        m.cbox(-66., 10.81*s, 6.38, 21., .34, 1.37, "recess", DECK)
        for x in [-75., -71., -67., -63., -59.]:
            m.cbox(x, 11.*s, 6.37, .32, .31, 1.58, "post", PAINT)
        m.cbox(-13., 7.25*s, 22.47, 36.03, .12, .29, "panel line", GREY)
        m.cbox(-12., 7.24*s, 22.79, 35.32, .11, .12, "panel line", CHALK)
        for x in range(-39, 21, 5):
            m.cbox(x, 9.84*s, 11.39, 3.61, .13, .26, "opening", GREY)
    floodlights(m, -45., 6.73, 17.62)
    guard(m, edge, 32)


def boats(m, spec):
    """Two raised walkways and cabin silhouettes for the patrol exercises."""
    period = spec["id"] == "cw90_sturgeon"
    L = spec["length_m"]
    r = 4.8 if period else 5.1
    skin, ink, chalk = "submarine_coating", "sub_walkway", "sub_stencil"
    body = [(-.469, .14), (-.436, .25), (-.408, .38), (-.367, .59),
            (-.319, .78), (-.272, .91), (-.205, .985), (-.156, 1.),
            (.26, 1), (.33, .998), (.381, .98), (.412, .945), (.443, .88),
            (.46, .802), (.477, .661), (.489, .50), (.496, .31), (.5, .085)]
    m.revolve([(x*L, y*r) for x, y in body], 64, "hull", skin)
    m.waterline_z = r*.48
    round_top(m, 2., r*.84, L*.548, r*.96, r*.20, skin)
    round_top(m, 2., r*1.034, L*.523, r*.56, .088, ink)
    x = L*(.155 if period else .195)
    h = 7.1 if period else 5.48
    width = 2.77 if period else 2.5
    length = 9.11 if period else 12.14
    roof = h+r
    round_top(m, x, r-.1, length, width, h+.1, skin)
    round_top(m, x+.35, roof-.03, length*.61, width*.66, .21, ink)
    round_top(m, x+.35, roof+.16, length*.55, width*.56, .09, BLACK)
    for s in SIDES:
        for i in range(4):
            m.cbox(x+.53+i*.49, s*width*.49, roof-1.25, .35, .12, .39, "window", GLASS)
        for a in [-.205, -.16, -.129, .02, .054, .31]:
            m.ellipsoid(a*L, s*r*.66, r*.743, .52, .13, .14, 14, 5, "recess", BLACK)
        for a in np.arange(.06, .61, .084):
            m.cbox(-.164*L, s*r*math.cos(a), r*math.sin(a), .43, .1, .084, "scale", chalk)
        m.plate([(-.385*L, .13*s), (-.448*L, .13*s), (-.452*L, s*r*1.49),
                 (-.421*L, s*r*1.49)], -.21, .23, "stern", skin)
        m.fin(-.388*L, L*.058, L*.025, r*1.4, L*.042, thickness=.53, z0=0.,
              name="stern", m=skin).rotate((1, 0, 0), math.pi if s < 0 else 0.)
        if period:
            m.plate([(x-2.1, 0), (x+2., 0), (x+1.1, s*6.72), (x-1.74, s*6.72)],
                    r+2.83, r+3.21, "fin", skin)
        else:
            m.plate([(.32*L, 0.), (.357*L, 0.), (.348*L, s*6.64), (.326*L, s*6.64)],
                    -.16, .19, "fin", skin)
    for at in [-.175, .259, .336]:
        z = r*(.978 if at == .336 else 1.047)
        m.cylinder(at*L, 0, z-.32, z+.074, .79, 28, "hatch", m=ink)
        m.circle(at*L, 0, z+.1, .61, .062, chalk, 24)
    m.revolve([(-.5*L, .06), (-.492*L, .43), (-.474*L, .68), (-.46*L, .76)], 24, "hub", ink)
    m.propeller(-.47*L, 0, 0, 2.41, 6, "titanium")


BUILDERS = {
    "usn_lhd_wasp": wasp,
    "usn_lsd_whidbey_island": dock_ship,
    "usn_lsd_harpers_ferry": dock_ship,
    "usn_lcs_freedom": freedom,
    "usn_lcs_independence": trimaran,
    "usn_ddg_zumwalt": zumwalt,
    "usn_sub_los_angeles": boats,
    "cw90_sturgeon": boats,
}

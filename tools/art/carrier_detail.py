"""Original exterior details for flight decks, crews and islands.

Use a few strong colour bands at the size of the command pane. Balconies,
gallery openings and small deck vehicles stand up to a closer orbit.
"""
import math

import numpy as np

from build_escorts import (BLACK, DECK, GLASS, GREY, PAINT, SIDES, WHITE,
                           grating, hatch, octagon, steps)
from build_fleet_hulls import RED, YELLOW, consoles, shell, staff, tower
from build_lifeline_ships import rails


def waterline(m, length, beam, draft, top, high_sides=False):
    if high_sides:
        shell(m, length, beam, draft, top-.74, top, end=.70, stern=.96,
              flare=1.01, bow=1.3, rake=.033)
        return
    shell(m, length, beam, draft, top-2.0, top, end=.56, stern=.93,
          flare=1.11, bow=1.48, rake=.048)


def balcony(m, aft, fore, y, z, width, fence=True):
    for h, colour in [(0.0, PAINT), (.36, DECK)]:
        m.cbox((aft+fore)*.5, y, z+h, fore-aft, width, .33, "ledge", colour)
    if fence:
        for side in SIDES:
            rails(m, aft+.2, fore-.2, y+side*(width*.5-.1), z+.55)


def island(m, aft, fore, z, ford, old):
    """A stepped island, a separate glazed flight office and a flag hoist."""
    middle = (aft+fore)*.5
    y = -27.0 if ford else -25.9
    w = 4.96 if ford else 5.36
    octagon(m, aft, fore, w, z-.25, z+10.4, 1.7, .21, y=y)
    # A nearly black line under each overhang puts the decks in relief.
    for h in (3.5, 10.4):
        balcony(m, aft-.4, fore+.5, y, z+h, w*2+.98, False)
    for side in SIDES:
        face = y+side*w
        hatch(m, fore-3.8, face, z+1.50, side)
        hatch(m, aft+4.4, face, z+1.50, side)
        grating(m, middle+2.2, face, z+1.65, 7., 1.84, side, 4)
        grating(m, aft+6.0, face, z+7.19, 5.92, 3.41, side, 8)
        for row in (1.3, 8.6):
            for j in range(3):
                m.cbox(fore-4.-2.03*j, face, z+row, 1.15, .19, .77, "portlight", GLASS)
        for delta in (-5.54, 5.49):
            m.cylinder(middle+delta, face, z+.12, z+10.48, .181, 7, "pipe", m=GREY)
        # This is deliberately blank in the reference gallery. Only the
        # player ship gets an individual number in the observer.
        m.cbox(middle, face, z+7.03, 9.43, .20, 5.8, "number board", PAINT)
    m.island_board = (middle, y, z+7.03, w+.17)
    if ford:
        octagon(m, aft+2., fore-.4, w-.54, z+10.6, z+15.4, 1.74, .31, y=y)
        consoles(m, middle+1., y, z+15.4, fore-aft-2.4, 12.6)
        octagon(m, middle-6.9, middle+5.62, 4.01, z+19.22, z+25.82,
                1., 1.24, -.5, y, name="upper deck")
        balcony(m, middle-6.34, middle+4.8, y, z+25.8, 7.41, False)
        tower(m, middle, y, z+26.05, 11.4, 2.65)
        m.dome(aft+4.31, y+1.55, z+19.33, 1.81)
        m.dome(aft+4.31, y-1.97, z+19.33, 1.35)
        staff(m, middle-4.1, y-2.6, z+26.33, 10.4)
    else:
        # The upper bridge overhangs the front, the smaller office looks aft.
        octagon(m, aft+2., fore-1., w-.39, z+10.7, z+13.46, 1.5, .12, y=y)
        balcony(m, aft-2.83, fore+1.2, y, z+13.26, 13.72, False)
        consoles(m, middle+.3, y, z+13.61, fore-aft-2.1, 11.92)
        consoles(m, fore-5.64, y-.69, z+17.55, 13.27, 9.5)
        consoles(m, aft+1.47, y+5.14, z+13.67, 8.91, 6.9)
        tower(m, middle-1.12, y, z+17.53, 19.6, 3.86)
        staff(m, middle-2.89, y-4.98, z+17.31, 16.21)
        for side in SIDES:
            m.dome(aft+8., y+side*3.04, z+17.57, 1.86 if old else 2.20)
            m.rod((fore-2.6, y+3.18*side, z+21.28), (fore-4.1, y+3.18*side, z+26.23),
                  .15, "post", PAINT, 6)
        # A second open support and the short yard distinguish the older deck.
        xx = aft+2.31
        tower(m, xx, y-1.4, z+17.56, 10.57 if old else 13.8, 2.2)
        if old:
            balcony(m, xx-1.48, xx+1.48, y-1.4, z+26.5, 10.6, False)
        else:
            m.dome(fore-5.83, y, z+21.51, 1.69)
    # Open passage on the flight-deck side.
    balcony(m, aft+2., middle-4.4, y+w+1.18, z+4.04, 2.96)
    steps(m, aft+4., y+w+1.03, z+.1, 4.47, 1, 6.2)


def gallery(c, lifts):
    """Hangar doors in shadow, vertical ribs and life-raft lockers."""
    m = c.m
    for side in SIDES:
        for t in np.arange(.077, .913, .038):
            if any(s == side and a-.024 < t < b+.024 for a, b, s in lifts):
                continue
            x = c.x(t)
            y = side*c._edge_y(t, side)
            # A short section follows the correct tangent on the inclined port lip.
            slope = side*(c._edge_y(t+.009, side)-c._edge_y(t-.009, side)) / (c.L*.018)
            if abs(slope) > .45:
                continue
            start = m.mark()
            m.cbox(0, side*.079, 15.41, 10.93, .45, 1.93, "gallery recess", GREY)
            for j in (-3.5, 0., 3.5):
                m.cbox(j, side*.38, 15.24, 2.7, .44, 1.30, "locker", PAINT)
                m.cbox(j, side*.64, 15.27, .37, .18, 1.20, "lash", GREY)
            m.cbox(0, side*.68, 17.05, 12.66, 1.41, .24, "passage", PAINT)
            m.cbox(0, side*1.23, 17.67, 12.65, .12, .15, "lifeline", DECK)
            for j in (-5.80, -.04, 5.7):
                m.cbox(j, side*1.22, 17.44, .13, .15, .89, "stanchion", PAINT)
            for part in m.since(start):
                part.rotate((0, 0, 1), math.atan(slope))
                part.translate((x, y, 0))
            if abs(y) > 27.0 and t < .7:
                # Brackets project under the overhang, above the boot stripe.
                m.rod((x, side*20.7, 7.34), (x, y-side*1.7, 14.54), .69, "brace", GREY, 6)
        for t in (.136, .38, .49, .598):
            if any(s == side and a-.04 < t < b+.04 for a, b, s in lifts):
                continue
            x = c.x(t)
            y = side*(21.1 if t > .19 else 20.87)
            m.cbox(x, y, 9.21, 18., 1.4, 5.46, "side platform", PAINT)
            grating(m, x, y+side*.8, 9.22, 14., 2.93, side, 6)
    for t0, t1, side in lifts:
        x = c.x((t0+t1)*.5)
        width = (t1-t0)*c.L
        y = side*(c._edge_y((t0+t1)*.5, side)+.14)
        m.cbox(x, y, 15.16, width, 1.56, 5.5, "opening", BLACK)
        m.cbox(x, y+side*.82, 16.92, width-.4, .26, 1.51, "roller", GREY)
        for i in range(5):
            m.cbox(x, y+side*.98, 16.32+.31*i, width-.4, .14, .091, "slat", PAINT)
        for s in SIDES:
            m.cbox(x+s*width*.49, y+side*.58, 14.79, .81, 1.59, 6.34, "guide", PAINT)
            m.rod((x+s*width*.31, side*19., 7.12), (x+s*width*.4, y, 12.52), .51, "arm", PAINT, 6)
        m.cbox(x, y+side*.58, 12.13, width+.55, 1.82, .69, "lip", PAINT)
        for sign in SIDES:
            m.cbox(x+width*.23*sign, y+side*.96, 12.67, 3.11, .38, .36, "caution", YELLOW)
    m.cbox(c.x(.002), 0, 15.3, 1.29, 29.7, 2.7, "fantail walk", GREY)
    for k in range(11):
        m.cbox(c.x(.002)-.68, (k-5)*2.63, 15.3, .32, 1.93, 1.68, "stern port", BLACK)
    m.cbox(c.x(.008)-1.7, 0, 13.95, 3.52, 33., .36, "fantail", PAINT)
    for s in SIDES:
        m.rod((c.x(.029), s*15., 7.52), (c.x(.002), s*14., 14.24), .62, "stern support", PAINT, 6)


def markings(c, ford):
    m, z, x = c.m, c.top+.065, c.x
    m.deck_height = c.top
    m.deck_number = (x(.94), .14, z+.17)
    # A shoulder on each side of the angled strip, worn rubber in the
    # touchdown area, yellow edge hashes and a striped round-down at the stern.
    for side in SIDES:
        line = 12.85*side
        m.stripe((x(.018), line-.64, z), (x(.56), line+27.97, z), .35, YELLOW)
        for j in range(18):
            t = .04+j*.0276
            y = line+(x(t)-x(.03))*.158
            m.stripe((x(t), y, z+.012), (x(t)+1.8, y+side*.86, z+.012), .26, WHITE)
        for j in range(3):
            start = .059+j*.018
            end = .35-.07*j
            a, b = (.65+.69*j)*side, (.49+.7*j)*side
            m.stripe((x(start), (x(start)-x(.03))*.158+a, z),
                     (x(end), (x(end)-x(.03))*.158+b, z), .4, DECK)
        for j in range(7):
            k = x(.584+j*.052)
            y = side*(10.96 if j < 6 else 9.6)
            m.stripe((k, y, z), (k+4.1, y, z), .32, YELLOW)
        for t in (.71, .79):
            xx = x(t)
            m.stripe((xx, side*5.24, z), (xx, side*10.14, z), .40, WHITE)
            for d in range(4):
                start = side*(5.51+d*1.30)
                m.stripe((xx, start, z), (xx-1.35, start, z), .52, WHITE)
    for j in range(25):
        y = -11.8+j*.98
        m.stripe((x(.002), y, z), (x(.010), y+.33, z), .77, YELLOW if j % 2 else RED)
    for t in (.175, .202, .23, .26):
        y = (x(t)-x(.03))*.158
        m.stripe((x(t), y-11.6, z+.018), (x(t), y+11.6, z+.018), .2, BLACK)
    for t, y in [(.07, 15.0), (.31, -23.0), (.49, 37.2), (.525, -15.2), (.695, -17.)]:
        tractor(m, x(t), y, z+.09)
    # Pairs of figures, scaled to the deck. The few coloured jackets and
    # vehicles give the eye a scale reference even with the air wing away.
    for j, (t, y) in enumerate([(.069, 13.), (.493, 35.1), (.50, -14.7), (.75, -11.), (.643, -14.6)]):
        for i, dx in enumerate((0., 1.55)):
            crew(m, x(t)+dx, y+.37*i, z+.04, 1.-2.*i, YELLOW if j % 2 else RED)


def crew(m, x, y, z, facing, jacket):
    """Vest, belt, cranial helmet and boots. A relaxed pair alongside a tug."""
    for side in SIDES:
        ankle = (x+.14*side, y+.18*side, z+.15)
        knee = (x+.07*side+.065*facing, y+.14*side, z+.54)
        hip = (x, y+.113*side, z+.91)
        m.cbox(ankle[0]+facing*.058, ankle[1], z+.082, .285, .135, .17, "boot", BLACK)
        m.rod(ankle, knee, .078, "trousers", DECK, 5)
        m.rod(knee, hip, .102, "trousers", DECK, 5)
        elbow = (x-.045*facing, y+side*.297, z+1.086)
        hand = (x+.18*facing, y+side*.193, z+(.998 if side==1 else .94))
        m.rod((x, y+side*.18, z+1.33), elbow, .081, "sleeve", jacket, 5)
        m.rod(elbow, hand, .065, "sleeve", jacket, 5)
        m.rod(hand, (hand[0]+.107*facing, hand[1], hand[2]-.044), .058, "glove", DECK, 5)
        m.cbox(x-.148*facing, y+.108*side, z+1.229, .031, .065, .358, "vest stripe", WHITE)
        m.cylinder(x, z+1.584, y+.10*side-.034, y+.10*side+.034, .072, 6, "ear cup", "y", m=BLACK)
    m.cbox(x, y, z+.96, .294, .39, .23, "waist", DECK)
    m.prism(x-.185, x+.18, y-.25, y+.25, z+1.012, z+1.425, .042, "vest", jacket)
    m.cbox(x, y, z+1.132, .34, .48, .066, "life vest strap", GREY)
    m.cylinder(x, y, z+1.41, z+1.64, .089, 8, "balaclava", m=DECK)
    m.ellipsoid(x, y, z+1.665, .158, .138, .134, 8, 4, "helmet", WHITE)
    m.cbox(x+.11*facing, y, z+1.6, .094, .197, .084, "visor", GLASS)


def tractor(m, x, y, z):
    m.cbox(x, y, z+.65, 4.18, 2.04, .75, "tractor", YELLOW)
    m.cbox(x, y, z+.26, 4.41, 2.14, .18, "bumper", DECK)
    m.cbox(x-.46, y+.29, z+1.07, .79, .84, .16, "seat", DECK)
    m.cbox(x-.78, y+.29, z+1.37, .169, .84, .69, "back", DECK)
    m.cbox(x+.78, y, z+1.21, .66, 1.92, .54, "console", YELLOW)
    m.cbox(x+.43, y, z+1.30, .064, 1.16, .25, "panel", DECK)
    m.cbox(x+1.69, y, z+1.07, .6, 1.8, .172, "bonnet", YELLOW)
    for side in SIDES:
        m.cbox(x+2.105, y+side*.65, z+.77, .074, .26, .166, "lamp", WHITE)
        for dx in (-1.45, 1.45):
            for offset, width, radius, paint in [(1.03, .35, .436, BLACK), (1.21, .06, .214, GREY)]:
                yy = y+side*offset
                m.cylinder(x+dx, z+.434, yy-width*.5, yy+width*.5, radius, 10, "wheel", "y", m=paint)


def small_island(m, aft, fore, y, width, z, h, start, flag=True):
    """Terraced island with a separate overhanging wheelhouse and gallery."""
    mid, w = .5*(aft+fore), width*.5
    octagon(m, aft, fore, w, z-.24, z+h, 1.31, .23, y=y)
    balcony(m, aft-.49, fore+.63, y, z+3.21, width+1.12, False)
    balcony(m, aft-.42, fore+.5, y, z+h-.19, width+1.84, False)
    consoles(m, (start+fore)*.5, y, z+h+.39, fore-start, width+1.14)
    for sign in SIDES:
        face = y+sign*w
        hatch(m, aft+2.73, face, z+1.37, sign)
        hatch(m, fore-3.18, face, z+1.37, sign)
        grating(m, mid, face, z+1.75, 7.6, 2.18, sign)
        grating(m, aft+5.4, face, z+5.55, 5.17, 2.84, sign, 6)
        for xx in np.arange(mid+.5, fore-1.56, 1.86):
            m.cbox(xx, face, z+h-2.17, 1.35, .34, 1.06, "window", GLASS)
        for xx in [mid-4.12, mid+4.12]:
            m.cylinder(xx, face, z+.1, z+h-.17, .16, 6, "drain", m=GREY)
        rails(m, aft+.26, fore-.25, face+.68*sign, z+h+.34)
        if h >= 11.:
            rails(m, aft+.26, fore-.25, face+.31*sign, z+3.74)
    if flag:
        staff(m, fore-2.45, y+w-.26, z+h+4.05, 6.24)


def small_deck(c, lane, at, lifts, high_sides=False):
    """Scale the gallery and edge lighting to this ship's actual deck outline."""
    m, z, x = c.m, c.top, c.x
    m.deck_height = z
    m.deck_lamps = []
    for sign in SIDES:
        for i in range(1, 25):
            t = i/25
            edge = c._edge_y(t, sign)
            m.deck_lamps.append((x(t), .26, -sign*(edge-1.26)))
            # Scupper openings, coamings and safety walk on the outside
            # of the deck. Match the angle of the narrowing bow.
            if t < .073 or t > .90 or any(a-.037 < t < b+.037 and s == sign for a, b, s in lifts):
                continue
            slope = sign*(c._edge_y(t+.014, sign)-c._edge_y(t-.014, sign))/(.028*c.L)
            y = sign*(edge-.16)
            span = c.L*.0375
            start = m.mark()
            m.cbox(0, 0, z-3.44, span*.81, .48, 1.77, "gallery", GREY)
            m.cbox(0, sign*.19, z-3.46, span*.72, .21, 1.32, "opening", BLACK)
            for d in (-.27, .04, .26):
                m.cbox(d*span, sign*.43, z-3.42, .27, .45, 1.79, "divider", PAINT)
            m.cbox(0, sign*.77, z-4.44, span, 1.98, .29, "walk", DECK)
            m.cbox(0, sign*1.52, z-3.44, span, .104, .11, "rail", GREY)
            for d in (-.39, 0, .39):
                m.cbox(d*span, sign*1.52, z-3.96, .12, .11, 1.06, "upright", PAINT)
            for part in m.since(start):
                part.rotate((0, 0, 1), math.atan(slope))
                part.translate((x(t), y, 0))
            if edge > c.B*.56 and t < .7 and i%2 == 0:
                m.rod((x(t), sign*c.B*.47, 6.26), (x(t), y, z-4.59), .56, "support", PAINT, 6)
        for t in (.154, .30, .417, .56, .663):
            if any(a-.06 < t < b+.06 and s == sign for a, b, s in lifts):
                continue
            y = sign*c.B*(.494 if high_sides else .523)
            xx = x(t)
            m.cbox(xx, y, z-9.18, 14.26, 1.1, 5.25, "recess", PAINT)
            if high_sides and .26 < t < .62:
                m.cbox(xx, y+sign*.57, z-9.18, 13.26, .26, 4.43, "boat bay", BLACK)
                m.ellipsoid(xx, y+sign*.79, z-9.86, 5.09, 1.13, 1.32, 12, 6, "lifeboat", RED)
                m.cbox(xx-.17, y+sign*1.11, z-8.97, 5.33, 1.17, 1.11, "canopy", WHITE)
                m.cbox(xx-.17, y+sign*1.64, z-8.96, 4.96, .16, .71, "windows", GLASS)
                for s in SIDES:
                    m.cbox(xx+3.2*s, y+sign*1.13, z-7.96, .25, .35, 2.98, "davit", GREY)
                    m.cbox(xx+3.2*s, y+sign*.52, z-6.66, .36, 1.53, .3, "arm", PAINT)
            else:
                grating(m, xx, y+sign*.57, z-9.11, 11.97, 3.17, sign)
        for j in range(11):
            xx = x(.063+j*.064)
            y = sign*(c._edge_y(.063+j*.064, sign)-2.)
            m.stripe((xx, y, z+.09), (xx+2.41, y, z+.09), .3, YELLOW)
    for t0, t1, s in lifts:
        t = .5*(t0+t1)
        y = s*(c._edge_y(t, s)-.21)
        size = (t1-t0)*c.L
        m.cbox(x(t), y, z-5.77, size, 1.16, 6.88, "recess", BLACK)
        for i in range(6):
            m.cbox(x(t), y+s*.65, z-2.39-.37*i, size, .19, .29, "shutter", GREY)
        for sign in SIDES:
            m.cbox(x(t)+sign*.48*size, y+s*.76, z-5.97, .87, .85, 7.85, "lift guide", PAINT)
        m.cbox(x(t), y+s*.42, z-9.4, size+.5, 1.97, .37, "platform", DECK)
    for k in range(19):
        y = (k-9)*.74
        m.stripe((x(.002), y, z+.12), (x(.012), y+.33, z+.12), .57, YELLOW if k%2 else RED)
    tractor(m, x(at), lane, z+.03)
    for dx, dy, coat in [(3.18, .19, RED), (4.56, .78, YELLOW), (-2.8, .17, WHITE)]:
        crew(m, x(at)+dx, lane+dy, z+.03, -1 if dx>4 else 1, coat)

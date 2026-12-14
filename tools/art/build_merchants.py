"""Civilian traffic for the observer. Original meshes, metres, Z up, bow +X.

All four vessels represent generic trades in the existing scenarios. No
specific vessel, company, nationality or hull identifier is implied.
"""
import numpy as np

from build_escorts import (BLACK, DECK, GLASS, GREY, PAINT, SIDES, WHITE,
                           grating, hatch, life_ring, octagon, steps)
from build_lifeline_ships import rails
from build_support_ships import bollards, lifeboat

RED, BLUE, YELLOW = "hull_red", "merchant_blue", "marking_yellow"
SAFETY, ORANGE, GREEN = "hazard_red", "rescue_orange", "working_green"


def hull(m, length, beam, draft, z, rise, end, paint, floor, stern, rake, bulb):
    """Broad, straight sides with a curved run into the transom. The
    forefoot continues forward below the water. Share the sheer line
    with the edge rails so posts meet the deck even on the short bow.
    """
    stations = []
    edge = []
    n = 60
    for i in range(n+1):
        t = i/n
        front = max(0., (t-end)/(1.-end))
        rear = max(0., 1.-t/.19)
        ext = front**2.45
        x = length*(t-.5)
        h = z + rise*max(0., (t-.76)/.24)**2.4
        width = beam*.5*(1.-(1.-stern)*rear**2)*(1.-.967*front**2.07)
        beam_wl = width*(.99-.19*front-.08*rear**2)
        wl = x-rake*ext
        keel = -draft*(1.-.67*rear**2-.23*front**3)
        foot = max(0., beam*.058*(1.-front**12))
        half = [(wl+bulb*.55*ext, beam_wl*.56, keel),
                (wl+bulb*.86*ext, max(foot, beam_wl*.85), keel*.89),
                (wl+bulb*ext, max(foot, beam_wl*.95), keel*.68),
                (wl, beam_wl, -.23), (wl, beam_wl, min(1., z*.21)),
                (wl+(x-wl)*.4, beam_wl*.54+width*.46, h*.54),
                (x, width, h-.24), (x, width, h)]
        edge.append(half[-1])
        stations.extend(half+[(xx, -y, zz) for xx, y, zz in reversed(half)])
    faces, materials = [], []
    band = ["antifouling"]*3 + ["boot_topping", paint, paint, BLACK]
    for i in range(n):
        for j, finish in enumerate(band+[floor]+band[::-1]+["antifouling"]):
            a = i*16+j
            b = i*16+(j+1)%16
            faces.append((a, b, b+16, a+16))
            materials.append(finish)
    for i in [0, n]:
        for j, finish in enumerate(band):
            a, b = i*16+j, i*16+15-j
            f = (a, a+1, b-1, b)
            faces.append(f if i == 0 else f[::-1])
            materials.append(finish)
    part = m.add("hull", stations, faces, paint, smooth=34)
    part.face_materials = materials
    for side in SIDES:
        previous = None
        for i, (x, y, h) in enumerate(edge):
            if i % 2 and 11 < i < 47:
                continue
            y = side*(y-.12)
            m.rod((x, y, h), (x, y, h+1.), .064, "upright", GREY, 4)
            if previous is not None:
                for f in (1., .49):
                    m.rod((previous[0], previous[1], previous[2]+f), (x, y, h+f),
                          .053, "safety rail", GREY, 4)
            previous = (x, y, h)
            # Shielded lamps at intervals on the walkways. The visible
            # lens uses the existing day/night finish, with no extra Light3D.
            if i in (4, 14, 24, 34, 44, 52) or (length < 60. and i == 59):
                m.cbox(x, y, h+.82, .41, .23, .31, "walkway lamp", "terminal_glow")
                m.cbox(x, y, h+.99, .48, .29, .091, "hood", DECK)
    # Rails and transom fairleads. Leave the trawler's net roller clear.
    tail = edge[0][0]+.19
    gap = 3.03 if length < 60. else 0.
    for s in SIDES:
        outer = edge[0][1]-.16
        count = max(2, round((outer-gap)/2.5))
        for i in range(1, count):
            y = s*(gap+(outer-gap)*i/count)
            m.cylinder(tail, y, z, z+1.07, .073, 5, "rail post", m=GREY)
        for h in (.52, 1.04):
            m.rod((tail, s*gap, z+h), (tail, s*outer, z+h), .065, "stern rail", WHITE, 5)
        if not gap:
            y = s*outer*.68
            m.cbox(tail+.15, y, z+.43, .48, 1.98, .82, "fairlead", GREY)
            m.cbox(tail+.4, y, z+.48, .14, 1.28, .37, "slot", BLACK)
    if not gap:
        m.cylinder(tail, 0., z, z+1.08, .073, 5, "rail post", m=GREY)
    m.merchant = True


def windows(m, x, y, z, span, count, ahead, h=.85):
    """A row of individually framed lights, on either end or side."""
    pitch = span/count
    for i in range(count):
        offset = pitch*(i-(count-1)*.5)
        w = min(pitch*.74, 1.43*h)
        m.cbox(x if ahead else x+offset, y+offset if ahead else y, z,
               .11 if ahead else w, w if ahead else .11, h, "windows", GLASS)


def yard(m, x, z, height, scale=1.):
    top = z+height
    m.cylinder(x, 0, z, top, .29*scale, 8, "mast", r_top=.12*scale, m=WHITE)
    for f, w in ((.40, 3.8), (.72, 2.44)):
        at = z + f*height
        m.cbox(x, 0, at, .24*scale, w*2*scale, .18*scale, "yard", WHITE)
        for sign in SIDES:
            y = w*scale*sign
            m.rod((x, 0, at-1.1*scale), (x, y*.77, at), .077*scale, "brace", WHITE)
            m.cylinder(x, y, at, at+.42*scale, .16*scale, 6, "lantern", m=GREY)
    for s in SIDES:
        m.rod((x, s*2.3*scale, z), (x, 0, top-.7*scale), .044*scale, "stay", BLACK, 4)


def house(m, face, z, width, brim, floors, stack_color):
    """After accommodation, open bridge wings, companionways and boats."""
    a = face-16.8
    roof = z + floors*2.85
    ledge = roof+3.32
    octagon(m, a, face, width, z-.16, roof, 1.14, finish=WHITE)
    for j in range(floors):
        level = z+2.85*j
        windows(m, face+.022, 0., level+1.72, width*1.6, 8, True, .73)
        windows(m, a-.033, 0., level+1.72, width*1.6, 7, True, .73)
        for s in SIDES:
            windows(m, a+8.2, s*(width+.02), level+1.67, 12.4, 6, False, .73)
            m.cbox(a+8., s*(width+.48), level+.1, 16.6, 1.2, .21, "gallery", WHITE)
            rails(m, a, face-.5, s*(width+1.), level+.2)
    x = face-4.42
    m.cbox(x, 0., roof, 11.62, brim*2, .52, "bridge wings", WHITE)
    m.cbox(x, 0., roof+.30, 11.5, brim*2-.18, .15, "walkway", GREEN)
    octagon(m, x-5., x+5., width+.5, roof, ledge, .72, finish=WHITE)
    windows(m, x+5.032, 0., roof+2.23, 2*width-.8, 12, True, 1.5)
    windows(m, x-5.04, 0., roof+2.23, 2*width-1., 10, True, 1.23)
    octagon(m, x-5.45, x+5.5, width+1., ledge-.21, ledge+.16, .88, finish=WHITE)
    for s in SIDES:
        windows(m, x, s*(width+.521), roof+2.21, 8.15, 5, False, 1.44)
        for dx in (-5.69, 5.74):
            m.cbox(x+dx, s*(width+brim)*.5, roof+.81, .2, brim-width, 1., "wing rail", WHITE)
        m.cbox(x, s*(brim-.1), roof+.84, 11.48, .24, 1.1, "wing end", WHITE)
        m.cbox(x+1.9, s*(brim-.42), roof+1.52, .83, .71, .78, "stand", GREY)
        m.rod((face-7., s*width, roof-4.32), (face-7., s*(brim-.25), roof), .29, "brace", WHITE)
        lifeboat(m, a+5.4, s*(width+3.11), z+3.81, s, True)
        life_ring(m, face-2.6, s*(width+1.12), z+4.1)
        m.cylinder(x, s*5.25, ledge+.12, ledge+1.64, .26, 8, "pedestal", m=WHITE)
        m.sphere(x, s*5.25, ledge+1.82, .74, 10, WHITE)
    yard(m, x+.4, ledge+.14, 8.08)
    # Funnel aft of the house. A light band separates the coloured uptake and cap.
    stack = a-3.2
    octagon(m, stack-3.54, stack+3.35, 3.62, z-.06, ledge-3.5, .87, finish=WHITE)
    for s in SIDES:
        grating(m, stack, s*3.63, roof-3., 4.6, 2.21, s, 5)
    for lo, hi, finish in [(-3.5, .82, stack_color), (.82, 1.46, WHITE), (1.46, 2.77, BLACK)]:
        p = stack-lo*.23
        octagon(m, p-3.32, p+3.15, 3.32, ledge+lo, ledge+hi, .97, shift=(lo-hi)*.23, finish=finish)
    for s in SIDES:
        m.cylinder(stack-1., s*1.47, ledge+2.6, ledge+3.48, 1.06, 12, "funnel cap", m=DECK)
    return (x+5.04, -brim+2.6, roof+2.46, 0., -10.5)


def hold(m, x, z, length, width, cover, period=False):
    """Raised coaming, individual steel leaves and their edge hinges."""
    m.cbox(x, 0., z+.67, length, width, 1.48, "coaming", GREY if period else RED)
    n = 5 if period else 6
    dx = length/n
    for i in range(n):
        at = x-length*.5+dx*(i+.5)
        m.cbox(at, 0., z+1.69, dx-.13, width+.68, .61, "hatch cover", cover)
        for s in SIDES:
            m.cbox(at, s*width*.5, z+.73, .34, .67, 1.51, "stiffener", PAINT)
            if i in [0, n-1]:
                m.cbox(at, s*(width*.5+.33), z+1.24, .34, .18, .23, "corner lamp", "terminal_glow")
            m.cbox(at, s*(width*.5+.36), z+1.65, .73, .38, .32, "hinge", DECK)
            m.cbox(at, s*width*.36, z+1.96, dx-.31, .2, .16, "rib", RED if period else cover)


def crane(m, x, z, forward):
    """A folded pedestal crane with a tapered boom and an offset cab."""
    m.cylinder(x, 0., z, z+5., 1.86, 14, "pedestal", m=WHITE)
    m.cylinder(x, 0., z+4.9, z+5.66, 2.24, 14, "turntable", m=BLACK)
    octagon(m, x-2., x+2., 2.1, z+5.6, z+10.1, .64, .33, name="cab", finish=YELLOW)
    m.cbox(x, -2.2, z+8.22, 2.27, 1.28, 2.84, "cab", YELLOW)
    m.cbox(x, -2.24, z+8.76, 2.34, 1.32, 1.18, "windscreen", GLASS)
    foot = np.array([x, 0., z+6.63])
    tip = np.array([x+forward*21.2, 0., z+3.88])
    head = (x-forward*1.3, 0., z+12.93)
    for s in SIDES:
        m.rod((x, s*1.31, z+9.43), head, .33, "shears", YELLOW)
        m.rod((head[0], s*.18, head[2]), tuple(tip+[0., s*.47, .23]), .077, "cable", BLACK, 5)
        m.rod(tuple(foot+[0., s*.88, -.21]), tuple(tip+[0., s*.44, -.24]), .27, "beam", YELLOW)
    corners = []
    for point, w in [(foot, 1.06), (tip, .43)]:
        corners.extend([tuple(point+[0., y*w, v*w*.75]) for y, v in [(-1, -1), (-1, 1), (1, 1), (1, -1)]])
    m.add("jib", corners, [(0, 1, 2, 3), (7, 6, 5, 4)]+[(i, i+4, (i+1)%4+4, (i+1)%4) for i in range(4)], YELLOW)
    m.cbox(*tip, 1.14, 1.8, 1.04, "pulley", YELLOW)
    m.cbox(*tuple(tip-[0., 0., 1.19]), .43, .95, 1.42, "crutch", BLACK)


def windlass(m, x, y, z, scale=1.):
    for s in SIDES:
        m.cbox(x, s*y, z+.19, 2.9*scale, 3.14*scale, .42, "bedplate", RED)
        m.cylinder(x, z+1.07*scale, s*y-1.27*scale, s*y+1.27*scale, .61*scale, 12,
                   "rope drum", axis="y", m=GREY)
        for off in (-1.02, -.29, 1.02):
            k = s*y+off*scale
            m.cylinder(x, z+1.07*scale, k-.115, k+.115, .86*scale, 12,
                       "windlass", axis="y", m=BLACK)
            m.cbox(x, k, z+.58*scale, 1.15*scale, .23, 1.07*scale, "bearing", DECK)
        m.cylinder(x+2.54*scale, s*y, z-.11, z+.68, .66*scale, 10, "roller", m=BLACK)
        m.rod((x, s*y, z+1.46*scale), (x+2.54*scale, s*y, z+.56), .13, "cable", PAINT)


def bulker(m, spec):
    z = 8.66
    hull(m, spec["length_m"], 32.2, 10.8, z, 2.72, .77, BLUE, RED, .79, 6.2, 7.5)
    bridge = house(m, -64., z, 9.8, 15.2, 5, SAFETY)
    for i in range(5):
        hold(m, -47.6+27.2*i, z, 21.6, 20.6 if i != 4 else 18.4, "hazard_red")
        if i != 4:
            crane(m, -34.+27.2*i, z, -1 if i < 2 else 1)
    for s in SIDES:
        for i in range(8):
            x = -53.+i*16.6
            m.cbox(x, s*12.24, z+.65, 2.4, 1.1, 1.24, "vent", WHITE)
            m.cbox(x, s*12.24, z+1.34, 2.56, 1.33, .22, "vent cap", RED)
        m.cbox(2., s*13.95, z+.06, 124., .21, .1, "walkway edge", YELLOW)
    bollards(m, -94., 8.5, z)
    bollards(m, 82., 6.6, z+1.)
    yard(m, 88., z+1.28, 9.4)
    windlass(m, 80.35, 3.11, z+.68)
    windlass(m, -94.67, 3.41, z)
    for s in SIDES:
        for x in (-53., -37., -21., -5., 11., 27., 43., 59.):
            grating(m, x, s*12.78, z+.66, 1.79, .75, s, 4)
            m.cbox(x-1.21, s*12.24, z+.61, .1, .78, .83, "vent", DECK)
            for h in range(4):
                m.cbox(x-1.31, s*12.24, z+.34+.17*h, .13, .75, .057, "slat", GREY)
    m.posts = [bridge, (-60.9, 14.87, z+1.77, 6., -6.), (-97.45, -6., z+1.85, 181., -14.)]


def derricks(m, x, z):
    top = z+16.
    for s in SIDES:
        y = s*3.72
        m.cylinder(x, y, z, top, .76, 10, "kingpost", r_top=.52, m=YELLOW)
        m.cylinder(x, y, top-.52, top+.16, .56, 10, "cap", m=BLACK)
        for q in SIDES:
            end = (x+q*13.72, y*1.46, z+5.1)
            m.rod((x, y, z+2.74), end, .39, "derrick", YELLOW, 8)
            m.rod((x, y, top-.5), end, .069, "fall", BLACK, 5)
            m.rod((x, y, top-1.), (x+q*3.2, y*2.08, z+.1), .055, "shroud", BLACK, 4)
            m.rod(end, (end[0], end[1], z+2.0), .10, "lash", BLACK, 5)
    m.cbox(x, 0., top-2., 1.43, 8.01, .81, "crossbeam", YELLOW)
    m.cbox(x, 0., z+1.93, 3.3, 8., 3.91, "winch house", WHITE)
    windows(m, x+1.68, 0., z+2.86, 6., 4, True)


def breakbulk(m, spec):
    z = 6.64
    hull(m, spec["length_m"], 23.4, 8.6, z, 3.31, .708, RED, DECK, .73, 6.6, 4.8)
    bridge = house(m, -32., z, 6.36, 11.05, 4, BLUE)
    hold(m, -66., z, 16., 12.5, GREEN, True)
    for x in (-16., 7., 30., 53.):
        hold(m, x, z, 17.9, 13.2, GREEN, True)
    for x in (-4.5, 41.5):
        derricks(m, x, z)
    for s in SIDES:
        for i, color in enumerate([WHITE, RED, BLUE, GREEN, RED, WHITE, BLUE]):
            x = -22.+i*10.67
            y = s*8.6
            m.cbox(x, y, z+1.32, 6.18, 2.44, 2.64, "container", color)
            for j in range(9):
                m.cbox(x-2.8+.7*j, y, z+1.32, .11, 2.54, 2.57, "flute", color)
            for off in (-.79, -.33, .33, .79):
                m.cbox(x-3.125, y+off, z+1.35, .12, .073, 2.48, "door rod", DECK)
                m.cbox(x-3.16, y+off+.07, z+1.07, .16, .21, .10, "lock", GREY)
            for d in (-2.97, 2.97):
                m.cbox(x+d, y, z+1.32, .19, 2.61, 2.74, "corner", GREY)
    bollards(m, -76.7, 5., z)
    bollards(m, 68.2, 4., z+1.37)
    yard(m, 67., z+1.16, 9.45)
    windlass(m, 64.55, 2.63, z+.77, .86)
    # A short cross-gallery between the cargo and the after house.
    m.cbox(-30.51, 0., z+2.79, 3.2, 20.63, .24, "gallery", WHITE)
    for s in SIDES:
        steps(m, -25.82, s*7.65, z, 2.85, s, -3.37)
        rails(m, -32., -28.86, s*10.22, z+2.92)
        for y in [1.8, 5.4, 9.78]:
            m.cbox(-29.56, y*s, z+1.43, .37, .37, 2.9, "support", GREY)
    m.posts = [bridge, (-29.43, -9.42, z+4.65, -6., -8.), (-76.9, -1.31, z+1.88, 181., -10.)]


def pipe(m, points, radius, finish):
    for p, q in zip(points, points[1:]):
        m.rod(p, q, radius, "pipe", finish, 9)


def tanker(m, spec):
    z = 8.4
    hull(m, spec["length_m"], 60., 17., z, 3.5, .77, BLACK, GREEN, .68, 7.4, 9.65)
    bridge = house(m, -121., z, 14.4, 27., 6, ORANGE)
    # Two banks of pipes beneath a raised centreline walkway. Individual
    # cross-deck branches turn outward at the amidships manifold.
    for s in SIDES:
        for j, (dist, color) in enumerate([(2.84, GREY), (4.68, WHITE), (6.51, PAINT)]):
            y = s*dist
            x = -9.3+j*6.41
            start = -110.+2.5*j
            stop = 104.+(2-j)*3.6
            pipe(m, [(start, y, z), (start, y, z+1.23), (start+1., y, z+2.),
                     (stop-1., y, z+2.), (stop, y, z+1.), (stop, y, z)], .52, color)
            pipe(m, [(x, y, z+2.), (x, y, z+3.22), (x, y+s*.91, z+4.),
                     (x, s*27.12, z+4.)], .46, color)
            m.cylinder(x, z+4., min(s*26.2, s*27.), max(s*26.2, s*27.), .91,
                       10, "manifold", axis="y", m=RED)
            for dx in (-72., -30., 32., 74.):
                m.cylinder(y, z+2., dx-.23, dx+.23, .72, 10, "flange", axis="x", m=BLACK)
        for j in range(10):
            x = -104.3+j*22.6
            y = s*18.5
            m.cylinder(x, y, z+.06, z+.96, 1.7, 12, "access", m=PAINT)
            m.cylinder(x, y, z+.96, z+1.12, 1.95, 12, "lid", m=GREEN)
            v = x+6.22
            pipe(m, [(v, s*10., z), (v, s*10., z+1.), (v, s*11., z+1.72),
                     (v, s*23.9, z+1.72), (v, s*24.9, z+.77), (v, s*24.9, z)], .21, GREY)
            m.cbox(x, s*26., z+.61, 1.78, 1.32, 1.28, "deck locker", RED)
        # Hose service crane, stowed alongside the loading platform.
        x, y = 14.76*s, s*17.45
        m.cylinder(x, y, z, z+7.8, 1.4, 12, "pedestal", m=WHITE)
        m.cbox(x, y, z+8.1, 3.6, 3.4, 2.2, "cab", YELLOW)
        m.cbox(x, y, z+8.62, 3.68, 3.47, .83, "glass", GLASS)
        tip = (x+s*16., y, z+6.15)
        m.rod((x, y, z+9.31), tip, .66, "boom", YELLOW)
        m.rod((x, y, z+9.31), (x-s*1., y, z+12.), .38, "head", YELLOW)
        m.rod((x-s*1., y, z+12.), tip, .12, "cable", BLACK)
        m.cbox(0., s*22., z+2.03, 25., 15.67, .8, "platform", DECK)
        for dx in (-11.4, 11.4):
            for dy in (16., 27.):
                m.cylinder(dx, dy*s, z, z+1.87, .42, 8, "support", m=GREY)
            rails(m, dx-1., dx+1., s*27.9, z+2.43)
        rails(m, -115., 108., s*1.27, z+4.33)
        for i in range(3, 56, 7):
            m.cbox(-115.+223.*i/56, s*1.27, z+5.22, .42, .19, .25, "catwalk lamp", "terminal_glow")
        m.cbox(-3., s*28.19, z+.061, 230., .22, .12, "safe passage", YELLOW)
    m.cbox(-3.5, 0., z+4.13, 223.42, 2.82, .44, "catwalk", DECK)
    for x in range(-108, 109, 9):
        for s in SIDES:
            m.cbox(x, s*1., z+2., .36, .23, 4., "walk support", WHITE)
        m.cbox(x, 0., z+1.33, .66, 14.82, .35, "pipe bearer", PAINT)
    for x in (-70., 68.):
        m.cylinder(x, 11., z, z+10., .54, 10, "vent", m=WHITE)
        m.cylinder(x, 11., z+9.9, z+11.5, .81, 9, "cap", m=SAFETY)
    yard(m, 135., z+1.01, 14., 1.22)
    windlass(m, 133.44, 6.35, z+.68, 1.38)
    bollards(m, 141., 8., z+1.35)
    bollards(m, -159., 11., z)
    m.posts = [bridge, (-113.6, 0., z+6.23, 0., -4.), (-162.07, -9.5, z+2.08, 173., -12.)]


def trawler(m, spec):
    z = 2.32
    hull(m, spec["length_m"], 10.76, 3.2, z, 2.3, .624, BLUE, GREEN, .85, 2.01, 1.63)
    # Flared wheelhouse with a visor, individual windows, walk-around
    # gallery and two side stacks above the lower deck.
    octagon(m, -.42, 13.1, 4.36, z-.12, 5.7, 1.18, finish=WHITE)
    octagon(m, -.75, 13.24, 4.57, 5.61, 5.86, 1.17, finish=BLUE)
    octagon(m, 2.45, 10.3, 3.32, 5.84, 7.31, .41, finish=WHITE)
    octagon(m, 2.34, 10.44, 3.43, 7.25, 8.66, .5, -.34, finish=GLASS)
    octagon(m, 1.71, 11.05, 4.01, 8.6, 8.96, .57, finish=BLUE)
    for s in SIDES:
        windows(m, 6.45, s*4.38, 4.48, 7.46, 5, False, .82)
        for j in range(6):
            m.rod((2.67+j*1.44, s*3.41, 7.16), (2.53+j*1.5, s*3.84, 8.74),
                  .102, "mullion", WHITE, 6)
        for j in range(6):
            m.rod((10.4 if s > 0 else 2.34, (j-2.5)*1.13, 7.22),
                  (10.84 if s > 0 else 1.94, (j-2.5)*1.21, 8.69), .114, "frame", WHITE)
        hatch(m, 1.51, s*4.41, 3.84, s)
        rails(m, .46, 11.85, s*4.45, 5.84)
        life_ring(m, 3.54, s*4.51, 3.62, .39)
        octagon(m, -.25, 1.56, .65, 5.78, 9.46, .18, .13, -.75, s*2.42, "funnel", BLUE)
        m.cylinder(-.13, s*2.42, 9.31, 9.95, .41, 10, "cap", m=BLACK)
        # Scalloped rub rail and round fenders hung outside the work area.
        for i in range(5):
            x = -3.8-i*2.63
            for t in SIDES:
                m.rod((x+t*.42, s*5.15, z+1.), (x+t*.12, s*5.42, z-.18),
                      .043, "line", BLACK, 4)
            m.ellipsoid(x, s*5.47, z-.66, .49, .39, .77, 10, 5, "fender", ORANGE)
        m.cbox(-7.4, s*5.26, z-.32, 12.81, .23, .21, "rubbing strip", WHITE)
    windlass(m, 15.13, 1.28, z+.16, .54)
    yard(m, 5.21, 8.93, 6.75, .79)
    m.cylinder(7.4, -1.85, 8.98, 9.54, .29, 10, "base", m=PAINT)
    m.sphere(7.4, -1.85, 9.71, .58, 12, WHITE)
    # A net reel on a transverse axle with flanges, wound rope, line
    # guides, a braced yellow A-frame and a roller over the transom.
    at = z+1.77
    m.cylinder(-7.4, at, -3.45, 3.45, .47, 14, "axle", axis="y", m=BLACK)
    m.cylinder(-7.4, at, -2.47, 2.47, 1.35, 18, "net", axis="y", m=DECK)
    for i in range(13):
        y = -2.27+i*.37
        m.cylinder(-7.4, at, y, y+.21, 1.41, 16, "rope", axis="y", m=PAINT)
    m.cylinder(-20.65, z+.18, -2.89, 2.89, .33, 12, "roller", axis="y", m=BLACK)
    for s in SIDES:
        m.cbox(-7.4, s*3.1, z+.84, 2.51, .4, 1.79, "frame", PAINT)
        m.cylinder(-7.4, at, s*2.54-.12, s*2.54+.12, 1.62, 18, "flange", axis="y", m=YELLOW)
        top = (-16.3, s*3.66, z+7.88)
        for foot in (-19.61, -12.28):
            m.rod((foot, s*4.27, z), top, .29, "gantry", YELLOW, 8)
            m.cbox(foot, s*4.27, z+.42, 1.03, .85, .88, "foot", BLUE)
        m.rod((-7.61, s*1.52, at+1.25), (-16.5, s*2.52, z+7.49), .071, "line", DECK)
        m.rod((-16.5, s*2.52, z+7.49), (-20.66, s*1.43, z+.55), .072, "line", DECK)
        m.cbox(-16.3, s*2.51, z+7.42, .52, .46, .89, "block", ORANGE)
        m.cbox(-16.3, s*3.46, z+8.29, .64, .71, .43, "working lamp", "runway_lights")
    m.cbox(-16.3, 0., z+7.91, .72, 8.08, .59, "crossbar", YELLOW)
    for x in (-2.1, -3.5, -10.6):
        for y in [-2.86, -1.56, -.26]:
            m.cbox(x, y, z+.46, 1.27, 1.17, .87, "fish box", BLUE if x < -6 else GREY)
            m.cbox(x, y, z+.89, 1.32, 1.21, .12, "lid", WHITE)
    m.posts = [(11.3, -2., 7.56, -4., -16.), (-.66, 3.7, 7.48, 167., -16.),
               (-17.28, 2.67, 4.16, 188., -13.)]


BUILDERS = {"civ_merchant_bulk": bulker, "cw90_merchant": breakbulk,
            "civ_tanker_vlcc": tanker, "civ_fishing_trawler": trawler}

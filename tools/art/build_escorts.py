"""Original observer models. Metres, bow along +X, port along +Y, sea at z=0.

These are visual approximations. Use large changes in silhouette and banded
materials that still read when the ship is 200 pixels wide in the split view.
"""
import math

import numpy as np

from build_lifeline_ships import rails
from build_support_ships import bollards, landing_circle, lifeboat

SIDES = (-1, 1)
PAINT, DECK, BLACK = "naval_paint", "deck_non_skid", "hull_black"
GLASS, WHITE, GREY = "glazing", "marking_white", "array_face"


def octagon(m, a, b, half, z, top, corners, inset=0, shift=0, y=0, name="house", finish=PAINT):
    """A fore-and-aft chamfered, sloping deckhouse or a thin overhanging roof."""
    def ring(d, dx, h):
        w = half - d
        x0, x1 = a + dx + d, b + dx - d
        c = min(corners, w * .92, (x1 - x0) * .42)
        return [(x0+c, y-w, h), (x1-c, y-w, h), (x1, y-w+c, h),
                (x1, y+w-c, h), (x1-c, y+w, h), (x0+c, y+w, h),
                (x0, y+w-c, h), (x0, y-w+c, h)]

    verts = ring(0, 0, z) + ring(inset, shift, top)
    faces = [tuple(reversed(range(8))), tuple(range(8, 16))]
    for i in range(8):
        j = (i+1) % 8
        faces.append((i, j, j+8, i+8))
    return m.add(name, verts, faces, finish)


def hull(m, length, beam, draft, tall=False, freeboard=None, rise=3.65,
         entry=.50, taper=.28, flush=()):
    """Keel rocker, swept transom, rising sheer and an overhanging stem.

    A loft with shared edges on the shell, separate hard edges at the deck.
    The upper two strakes carry a little extra flare towards the bow.
    `entry` is where the parallel body ends and `taper` how far the stern
    narrows. `flush` lists the (aft, fore) lengths where the superstructure
    is built out to the ship's side and leaves no deck edge to rail off.
    """
    if freeboard is None:
        freeboard = 5.85 if tall else 5.30
    rings = []
    n = 48

    def section(t):
        end = max(0, (t-entry)/(1-entry))
        stern = max(0, 1-t/.235)
        half = (1-taper*stern**2) * (1-.979*end**1.74) * beam*.5
        deck = freeboard + rise * max(0, (t-.36)/.64)**2.25
        return half, deck

    for i in range(n+1):
        t = i/n
        b, deck = section(t)
        prow = max(0, (t-.61)/.39)**2
        after = max(0, 1-t/.17)**2
        keel = -draft * (1-.64*prow-.66*after)
        mid = length * (t-.5)
        wl = mid-6.15*prow+1.95*after
        shell = [
            (wl-.72*prow, .27*b, keel),
            (wl, .74*b, keel*.78),
            (wl, .915*b, keel*.32),
            (wl, .931*b, -.48),
            (wl+.3*prow, .938*b, .66),
            (mid-2.5*prow+.73*after, .968*b, deck*.55),
            (mid-.15*prow, b, deck-.46),
            (mid, b*.998, deck),
        ]
        rings.append(shell + [(x,-y,z) for x,y,z in reversed(shell)])
    verts = sum(rings, [])
    faces, mats = [], []
    colors = ["antifouling"] * 3 + ["boot_topping", PAINT, PAINT, GREY]
    colors += [DECK] + colors[::-1] + ["antifouling"]
    for i in range(n):
        for j, color in enumerate(colors):
            a = i*16+j
            b = i*16+(j+1)%16
            faces.append((a, b, b+16, a+16))
            mats.append(color)
    for i in (0, n):
        for j in range(7):
            f = (16*i+j, 16*i+j+1, 16*i+14-j, 16*i+15-j)
            faces.append(f if i == n else f[::-1])
            mats.append(colors[j])
    m.add("shell", verts, faces, PAINT, 42).face_materials = mats

    # The rail follows the deck edge all the way to the stem. Slender bars
    # need fewer sides here than the foreground rail round the bridge wings.
    for side in SIDES:
        last = None
        for i in range(0, n+1):
            x, y, z = rings[i][7]
            p = (x, side*(y-.10), z)
            if any(a < x < b for a, b in flush):
                last = None
                continue
            if i % 2 == 0 or i > n-8:
                m.rod(p, (x, p[1], z+.98), .069, "rail post", PAINT, 4)
            if last is not None:
                for h in (.48, .98):
                    m.rod((last[0], last[1], last[2]+h), (x, p[1], z+h), .055, "lifeline", PAINT, 4)
            last = p
    # Tangent plane for a painted pennant number. The near shoulder has a
    # smooth side tall enough for two or three figures. Mirror it at runtime.
    c = 41
    p = np.asarray(rings[c][5])
    forward = np.subtract(rings[c+1][5], rings[c-1][5])
    up = np.subtract(rings[c][6], rings[c][4])
    normal = np.cross(up, forward)
    m.bow_mark = (p, normal / np.linalg.norm(normal))
    return section


def marks(model, scale):
    """Use the same centring and axis change as artkit.Model.export."""
    lo, hi = model.bounds()
    center = (lo + hi) * .5

    def gltf(v):
        return [round(float(k), 6) for k in (v[0], v[2], -v[1])]

    detail = {}
    if hasattr(model, "bow_mark"):
        p, n = model.bow_mark
        detail["bow_mark"] = [gltf((p - center)*scale), gltf(n)]
        detail["ensign"] = gltf((model.flag_top - center)*scale)
    # Each observer post is authored on the ship in metres. Store only
    # the resulting camera position and two angles, in GLB coordinates.
    if hasattr(model, "posts"):
        detail["posts"] = [gltf((np.array(p[:3])-center)*scale) + list(p[3:]) for p in model.posts]
    if hasattr(model, "helipad"):
        detail["helipad"] = gltf((np.array(model.helipad)-center)*scale) + [round(float(scale), 8)]
    if hasattr(model, "landing_offsets"):
        detail["landing_offsets"] = [list(row) for row in model.landing_offsets]
    if hasattr(model, "landing_lane"):
        detail["landing_lane"] = [round(float(v), 6) for v in model.landing_lane]
    if hasattr(model, "deck_height"):
        origin = np.asarray([0., 0., model.deck_height])
        detail["deck_origin"] = gltf((origin-center)*scale)
        detail["deck_scale"] = round(float(scale), 8)
    if hasattr(model, "deck_height") or hasattr(model, "merchant"):
        # Deck overhangs and flared bows extend beyond the waterplane.
        # Use the moulded hull's boot stripe to place both ends of the wake.
        hull = model.named("hull")[-1].verts
        stripe = hull[np.abs(hull[:, 2]) <= .5]
        if hasattr(model, "merchant"):
            stripe = stripe - center
        contact = (stripe[:, 0].min(), stripe[:, 0].max(), np.ptp(stripe[:, 1]))
        detail["water_contact"] = [round(float(v * scale), 6) for v in contact]
    if hasattr(model, "deck_lamps"):
        detail["deck_lamps"] = [[round(float(v), 3) for v in row] for row in model.deck_lamps]
    if hasattr(model, "island_board"):
        x, y, z, offset = model.island_board
        detail["flight_numbers"] = [
            gltf((np.asarray(pos)-center)*scale) for pos in
            (model.deck_number, (x, y+offset, z), (x, y-offset, z))]
    return detail


def grating(m, x, y, z, width, height, side, vanes=5):
    """Framed dark recess with horizontal metal louvres."""
    m.cbox(x, y, z, width+.28, .16, height+.25, "coaming", GREY)
    m.cbox(x, y+side*.10, z, width, .10, height, "recess", BLACK)
    for i in range(vanes):
        h = z + ((i+.5)/vanes-.5)*height
        m.cbox(x, y+side*.18, h, width-.12, .18, .08, "slat", PAINT)


def hatch(m, x, y, z, side):
    m.cbox(x, y, z, 1.15, .14, 2.23, "door frame", DECK)
    m.cbox(x, y+side*.09, z, .99, .14, 2.08, "door", GREY)
    m.cbox(x-.24, y+side*.18, z, .36, .13, .14, "handle", BLACK)


def steps(m, x, y, z, rise, side, run=2.5):
    for edge in (-.47, .47):
        for h in (0, 1.0):
            m.rod((x, y+edge, z+h), (x+run, y+edge, z+h+rise), .078, "handrail", PAINT, 5)
    n = math.ceil(rise/.37)
    for i in range(n):
        f = (i+.5)/n
        m.cbox(x+f*run, y, z+f*rise, abs(run)/n+.14, .94, .12, "tread", DECK)
    for f in (0, .5, 1):
        m.rod((x+f*run, y+side*.47, z+f*rise), (x+f*run, y+side*.47, z+1+f*rise),
              .065, "upright", PAINT, 4)


def wheelhouse(m, x, z, width, longer=False):
    """Wrap the bridge in a continuous row of dark outward-canted panes."""
    a, b = x-(10.2 if longer else 8.2), x+3.2
    w = width*.5
    octagon(m, a-1, b+.75, w+1.25, z-.36, z+.05, 2.7, name="bridge wings", finish=DECK)
    octagon(m, a-.9, b+.65, w+1.13, z-.26, z+.16, 2.7, name="wing edge")
    octagon(m, a, b, w, z+.08, z+1.53, 2.3)
    octagon(m, a, b, w, z+1.48, z+2.83, 2.3, -.34, name="bridge glass", finish=GLASS)
    octagon(m, a-.55, b+.59, w+.59, z+2.78, z+3.08, 2.45, name="visor")
    octagon(m, a-.62, b+.66, w+.65, z+3.07, z+3.26, 2.5, name="roof", finish=DECK)
    # Window dividers on the flats and across the angled corners.
    for side in SIDES:
        for i in range(6):
            q = (a+2.3) + i/5*(b-a-4.6)
            m.rod((q, side*w, z+1.45), (q, side*(w+.35), z+2.82), .105, "mullion", PAINT, 5)
        for i in range(1, 3):
            f = 2.3*i/3
            m.rod((b-2.3+f, side*(w-f), z+1.45),
                  (b-1.96+f, side*(w+.34-f), z+2.82), .12, "corner post", PAINT, 5)
        rails(m, a+1.9, b-2.4, side*(w+1.05), z+.16)
        m.cbox(x-1, side*(w+.84), z+1.12, 1.14, .74, 1.6, "wing pedestal", GREY)
        m.cbox(x-1, side*(w+.84), z+1.96, 1.26, .85, .23, "wing hood", DECK)
    for i in range(9):
        y = (i/4-1)*(w-2.3)
        m.rod((b, y, z+1.45), (b+.35, y, z+2.82), .106, "frame", PAINT, 5)
    rails(m, a+2.2, b-2.6, w-.16, z+3.27)
    rails(m, a+2.2, b-2.6, -w+.16, z+3.27)


def exhaust(m, x, z, w, h, rake, double=True):
    octagon(m, x-5.1, x+5.1, w, z, z+h-.35, 1.7, .81, rake, name="stack")
    octagon(m, x-4.4+rake, x+4.4+rake, w-.74, z+h-.57, z+h+.15, 1.55, name="cap", finish=BLACK)
    for side in SIDES:
        grating(m, x+.19*rake, side*(w-.17), z+1.68, 6.1, 2.25, side, 5)
        for pos in (-1.85, 1.85) if double else (0,):
            y = side*(w-.9)*.47
            xx = x+rake+pos
            m.cylinder(xx, y, z+h, z+h+1.24, 1.28, 10, "uptake", r_top=1.2, m=DECK)
            m.cylinder(xx, y, z+h+1.2, z+h+1.39, 1.04, 10, "rim", m=BLACK)


def signal_mast(m, x, z, h, old=False):
    w = 2.22 if old else 2.65
    for side in SIDES:
        for fore in SIDES:
            bot = (x+fore*w*.73, side*w, z)
            tip = (x+fore*.5-1.35, side*.59, z+h*.79)
            m.rod(bot, tip, .28 if old else .36, "leg", PAINT, 6)
        for i in range(4):
            def at(t, f):
                return (x+f*(w*.73*(1-t)+.5*t)-1.35*t, side*(w*(1-t)+.59*t), z+h*.79*t)
            for f in SIDES:
                m.rod(at(i/4, f), at((i+1)/4, -f), .093, "brace", GREY, 4)
        m.rod((x-1.1, side*5.4, z+h*.53), (x-1.35, side*.5, z+h*.91), .065, "wire", BLACK, 4)
        m.rod((x, side*5.68, z-.4), (x-1.35, side*5.3, z+h*.53), .05, "halyard", BLACK, 4)
    for level, spread in ((.28, 9.2), (.53, 12.2), (.77, 6.7)):
        bot = z+h*level
        xx = x-1.72*level
        m.cbox(xx, 0, bot, 1.52, spread, .32, "yard", PAINT)
        m.cbox(xx, 0, bot+.22, 1.59, spread, .13, "yard top", DECK)
        for side in SIDES:
            y = side*(spread*.5-.21)
            m.rod((xx, y, bot), (xx, 0, bot-1.85), .111, "support", PAINT, 5)
            m.cylinder(xx, y, bot, bot+1.81, .081, 5, "pennant staff", m=BLACK)
    m.cylinder(x-1.4, 0, z+h*.77, z+h, .48, 8, "trunk", r_top=.17, m=PAINT)
    m.cbox(x-1.4, 0, z+h*.89, 1, 4.3, .46, "top yard", DECK)
    m.sphere(x-1.4, 0, z+h+.18, .36, 8, m=WHITE)
    # A short staff on the upper yard. On the two-mast hull the forward
    # mast is built last. The observer flies one flag, at that attachment.
    xx, yy = x-1.72*.77, 3.16
    top = z+h*.77+3.76
    m.cylinder(xx, yy, top-3.76, top, .096, 6, "staff", m=GREY)
    m.flag_top = np.array([xx, yy, top-.18])
    for side in SIDES:
        # Signal halyards hung between yards.
        for i in range(3):
            y = 5.42-i*.58
            m.rod((x-.92, side*y, z+h*.53), (x-.43, side*(y-.95), z+h*.28),
                  .045, "line", BLACK, 4)


def aft_deck(m, x0, x1, z, width, hangar_x, doors):
    """Marked pad, paired edge nets and ribbed roller doors to the hangar."""
    half = width*.5
    center = (x0+x1)*.5
    octagon(m, x0, x1, half, z-.78, z, 1.86, name="flight deck", finish="flight_deck")
    m.helipad = (center, 0, z+.045)
    m.deck_lamps = []
    landing_circle(m, center, 0, z+.09, half*.72)
    for side in SIDES:
        y = side*(half-.6)
        m.stripe((x0+1.8, y, z+.09), (x1-1.5, y, z+.09), .21)
        m.stripe((x0+1.8, y, z+.09), (x0+1.8, 0, z+.09), .21)
        m.stripe((x1-1.5, y, z+.09), (x1-1.5, 0, z+.09), .21)
        m.stripe((x0+1.5, side*2.1, z+.08), (x1-1.1, side*2.1, z+.08), .15, "marking_yellow")
        for xx in (x0+2, x1-2):
            m.cbox(xx, side*(half+.17), z, 2.73, 1.5, .34, "safety net", GREY)
        for i in range(7):
            x = x0+2.6+(x1-x0-5)*i/6
            m.cbox(x, side*(half-.19), z+.135, .33, .32, .26, "deck lamp", WHITE)
            m.deck_lamps.append((x-center, .26, -side*(half-.19)))
    for i in range(doors):
        y = 3.63*(i*2-1) if doors == 2 else 0
        m.cbox(hangar_x-.06, y, z+3.11, .2, 6.32, 6.21, "hangar surround", BLACK)
        m.cbox(hangar_x-.23, y, z+3, .18, 5.84, 5.79, "roller door", GREY)
        for j in range(9):
            m.cbox(hangar_x-.34, y, z+.39+.62*j, .13, 5.72, .10, "roller", DECK)
        m.cbox(hangar_x-.45, y, z+6.47, .93, 6.60, .35, "lintel", PAINT)


def fittings(m, x, y, z, count=4):
    for side in SIDES:
        for i in range(count):
            xx = x + i*1.42
            m.cylinder(xx, z, side*y, side*(y+1.44), .57, 7, "life raft", axis="y", m=GREY)
        m.cbox(x+.71*(count-1), side*(y+.59), z-.62, 1.46*count, 1.97, .26, "rack", DECK)


def foredeck(m, length, section, tall):
    """Low scenic deck blocks. The numbers painted on the hull belong to
    individual ships, so identification markings are left to the viewer."""
    # Low relief in the non-skid finish, with boarding steps and tie-downs.
    for t in (.719, .778):
        xx = length*(t-.5)
        half, z = section(t)
        octagon(m, xx-3.39, xx+3.39, half*.72, z-.24, z+.42, .64, name="deck plate", finish=GREY)
        for i in SIDES:
            for j in SIDES:
                m.cbox(xx+1.58*i, j*half*.345, z+.48, 2.98, .64*half, .12, "lid", DECK)
    for t in (.91, .946):
        x = length*(t-.5)
        w, z = section(t)
        for side in SIDES:
            y = w*.47*side
            m.cylinder(x, y, z-.3, z+.71, .55, 10, "capstan", m=GREY)
            m.cylinder(x, y, z+.69, z+.86, .68, 10, "cap", m=BLACK)
    x = length*.346
    z = section(.846)[1]
    octagon(m, x-3.4, x+3.4, 3.10, z-.52, z+.59, 1.2, name="coaming", finish=DECK)
    octagon(m, x-3.2, x+3.15, 2.92, z+.5, z+(2.96 if tall else 3.23),
            1.04, 1.04, -.2, name="deck cover")
    m.cylinder(length*.489, 0, section(.989)[1], section(.989)[1]+3.55, .12, 6, "jack staff", m=BLACK)


def life_ring(m, x, y, z, radius=.50):
    for i in range(12):
        def point(k):
            a = k * math.pi / 6
            return (x+radius*math.cos(a), y, z+radius*math.sin(a))
        m.rod(point(i), point(i+1), .138, "life ring",
              WHITE if i%3 == 1 else "rescue_orange", 4)


def pipe_runs(m, x0, x1, y, z, side):
    for i in range(2):
        h = z+i*.34
        m.rod((x0, y, h), (x1, y, h), .103, "pipe", GREY, 6)
        m.rod((x1, y, h), (x1+.73, y, h+.92), .11, "elbow", GREY, 6)
    for x in np.linspace(x0, x1, 7):
        m.cbox(x, y-side*.07, z+.15, .13, .44, .73, "strap", DECK)


def hangar(m, a, b, half, z, height, long):
    roof = z+height
    octagon(m, a, b, half, z-.9, roof, .95, .33, name="hangar")
    octagon(m, a-.1, b+.1, half+.12, roof-.4, roof+.04, 1.1, finish=DECK, name="roof lip")
    for side in SIDES:
        y = side*half
        for i in range(4 if long else 3):
            xx = a+2.9+i*3.34
            m.cbox(xx, y, z+3, 2.94, .24, 3.94, "panel frame", GREY)
            m.cbox(xx, y+side*.15, z+3, 2.67, .13, 3.70, "access", PAINT)
        hatch(m, b-4.5, y, z+1.16, side)
        pipe_runs(m, a+1.1, b-7.24, y+.13*side, z+5.26, side)
        life_ring(m, b-2.54, y+.18*side, z+1.24)
        m.cbox(a+2.08, y+.1*side, z+1.46, 1.47, .54, 1.1, "cabinet", GREY)
        m.cbox(a+2.08, y+.38*side, z+1.46, .99, .09, .48, "cabinet stripe", "hazard_red")
        grating(m, b-5, y, z+height-2, 4.62, 1.6, side, 4)
        rails(m, a+1, b-1.25, y, roof+.04)
        m.cbox(a+3.74, y*.68, roof+.63, 3.0, 2.14, 1.16, "deck store", PAINT)
        m.cylinder(a+3.74, y*.68, roof+1.21, roof+5.2, .093, 6, "pole", m=BLACK)
    return roof


def burke(m, spec):
    modern = spec["id"].endswith("_iii")
    length = spec["length_m"]
    section = hull(m, length, 20.2, 7.45)
    foredeck(m, length, section, False)
    bollards(m, -15, 8.12, 5.3)
    # Flight deck and enclosed boat bay.
    aft_deck(m, -length*.494, -49.2, 5.68, 16.5, -48.5, 2)
    roof = hangar(m, -48.5, -26, 8.15, 5.6, 8.1, True)
    octagon(m, -42.6, -33.4, 4.22, roof, roof+1.7, 1.2, .3, name="roof shelter")
    m.cylinder(-38.1, 0, roof+1.62, roof+2.1, 2.27, 10, "platform", m=DECK)
    m.dome(-38.1, 0, roof+2.1, 1.34 if modern else 1.02)
    # Central walkway, alcoves, paired raked stacks and side launches.
    octagon(m, -26.2, 12.0, 6.12, 5.07, 10.14, 2.5, .32)
    octagon(m, -26.4, 11.9, 6.53, 10.02, 10.34, 2.7, finish=DECK)
    for x in (-18.9, 3.6):
        exhaust(m, x, 10.28, 5.1, 8.42, -1.51)
    for side in SIDES:
        y = side*7.3
        lifeboat(m, -8.0, y, 7.55, side, False)
        steps(m, -2.32, side*7.08, 5.43, 4.9, side, 3.2)
        hatch(m, -18.0, side*6.06, 6.73, side)
        grating(m, -22.1, side*6.1, 7.78, 4.2, 2.3, side)
        life_ring(m, -16.1, side*6.21, 7.32)
        pipe_runs(m, -23.4, -13.8, side*6.14, 9.21, side)
        m.cbox(5.52, side*6.09, 7.49, 6.54, .25, 3.18, "siding", GREY)
        for px in (3.42, 5.5, 7.6):
            m.cbox(px, side*6.26, 7.55, 1.77, .17, 2.81, "locker", PAINT)
        m.rod((-.61, side*6.36, 9.39), (7.62, side*6.36, 9.39), .174, "conduit", BLACK, 6)
        rails(m, -25.4, -12.9, side*6.26, 10.33)
        rails(m, -2.6, 10.7, side*6.26, 10.33)
    fittings(m, -23, 6.74, 10.35)
    # Sloped forward house. The two generations have different wing widths,
    # bridge silhouettes, roof pieces and topmasts, even at chart-pane size.
    octagon(m, 9.1, 32, 9.63, 5.20, 10.41, 3.11, .78, -.5)
    octagon(m, 9.8, 31, 8.94, 10.26, 17.69, 3.62, .88, -1.13)
    for side in SIDES:
        y = side*8.54
        grating(m, 14, y, 13.06, 4.46, 3.1, side, 7)
        hatch(m, 25, side*9.4, 7.35, side)
        for xx in (13, 15.5, 18, 20.5, 23):
            m.cbox(xx, side*9.24, 8.76, .84, .13, .72, "port", GLASS)
        m.cbox(22.1, y, 13.82, 5.42, .24, 4.12, "inset", GREY)
        m.cbox(21.93, side*8.16, 16.65, 6.92, .7, .26, "drip rail", DECK)
    wheelhouse(m, 23.38, 17.61, 15.18 if modern else 14.06, modern)
    # Bridge, aft flight deck and wake. Positive yaw looks to starboard.
    m.posts = [(27.39, -4.31, 19.86, -7., -16.),
               (-length*.47, 6.08, 7.64, 28., 3.5),
               (-49.5, 1.74, roof+1.89, 177., -13.)]
    octagon(m, 9.5, 17.1, 5.48, 17.21, 21.19, 1.6, .36)
    signal_mast(m, 12.02, 21.07, 17.24 if modern else 15.90)
    for side in SIDES:
        x, y = (11.25 if modern else 9.35), side*5.40
        m.cbox(x, y, 19.37, 3.1, 3.01, .55, "balcony", GREY)
        m.dome(x, y, 19.62, 1.31)
        m.cylinder(23, side*4.63, 20.74, 23.63, .13, 6, "pole", m=GREY)
        if modern:
            m.dome(18.4, side*4.24, 20.81, .72)
    fittings(m, 30.3, 5.97, 7.03, 3)
    for side in SIDES:
        for dx in (31.0, 32.9):
            m.cbox(dx, side*6.36, 6.15, .2, .19, 1.21, "bracket", GREY)
        for x in (14, 17, 20):
            m.cbox(x, side*9.47, 6.8, 2.43, .37, 1.85, "locker", GREY)
            m.cbox(x, side*9.71, 6.82, 2.29, .18, 1.63, "front", PAINT)


def passage(m, a, b, half, z, top):
    """Sheltered passage with a walkway and a continuous row of portholes."""
    octagon(m, a, b, half, z-.55, top, .83)
    octagon(m, a-.30, b+.30, half+.42, top-.26, top+.04, .87, name="eave", finish=DECK)
    for s in SIDES:
        rails(m, a+1, b-1, s*(half+.21), top+.04)
        hatch(m, a+2.34, s*half, z+1.39, s)
        life_ring(m, a+4.19, s*(half+.17), z+1.84)
        pipe_runs(m, a+4.84, b-1.62, s*(half+.11), z+1.86, s)
        for x in np.arange(a+3.26, b-1.9, 1.76):
            y = half*s
            m.cylinder(x, top-.99, y, y+s*.12, .36, 8, "frame", "y", m=GREY)
            m.cylinder(x, top-.99, y+s*.10, y+s*.16, .26, 8, "porthole", "y", m=GLASS)


def perry(m, spec):
    length = spec["length_m"]
    section = hull(m, length, 13.8, 5.26)
    foredeck(m, length, section, False)
    deck = 5.61
    aft_deck(m, -length*.491, -40.2, deck, 12.4, -39.8, 1)
    roof = hangar(m, -39.8, -18.6, 6.25, deck, 7.67, True)
    # One low, almost unbroken deckhouse. Leave a recess on the starboard
    # quarter for the launch. The top of the hangar doubles as the after walk.
    passage(m, -19.23, 23.63, 5.37, 5.65, 9.78)
    octagon(m, -18.95, 23.18, 4.83, 9.58, roof, .78, .16)
    octagon(m, -19.16, 23.46, 5.14, roof-.25, roof+.02, .81, finish=DECK)
    for s in SIDES:
        grating(m, -11.42, s*4.82, 11.69, 6.79, 2.32, s)
        grating(m, 8.62, s*4.82, 11.69, 3.11, 1.68, s)
        rails(m, -18.15, 10.48, s*4.95, roof+.02)
        hatch(m, 12.26, s*4.83, 11.02, s)
        steps(m, 1.83, s*5.27, 9.84, 3.5, s)
        m.dome(-34.4, 2.16*s, roof, .89)
    lifeboat(m, -4.43, -5.38, 10.46, -1, False)
    fittings(m, -6.22, 5.21, 10.45, 3)
    # Compact stack, with an overhanging dark collar and a narrow wake of soot.
    exhaust(m, -12.23, roof-.12, 3.87, 6.54, -1.17, False)
    octagon(m, 10.3, 23.2, 4.74, roof, 15.67, 1.27, .81, name="pilot house")
    wheelhouse(m, 20.2, 15.55, 10.8)
    signal_mast(m, 6.6, roof, 18.38, True)
    m.cylinder(-25.46, .0, roof, roof+8.31, .42, 8, "staff", r_top=.15)
    for i in range(3):
        m.cbox(-25.46, 0, roof+3.15+2*i, .44, 5.24-1.34*i, .17, "cross tree", GREY)
    m.posts = [(24.12, 3.32, 17.8, 4., -16.),
               (-length*.465, 4.45, deck+2.03, 27., 3.8),
               (-40.67, 1.23, roof+1.91, 178., -13.)]


def spruance(m, spec):
    length = spec["length_m"]
    section = hull(m, length, 16.82, 7.19, True)
    foredeck(m, length, section, True)
    deck = 6.16
    aft_deck(m, -length*.49, -55.23, deck, 14.48, -54.77, 1)
    roof = hangar(m, -54.77, -30.12, 7.04, deck, 7.37, True)
    passage(m, -31.66, 33.03, 5.66, 6.05, 10.54)
    # Two widely separated stacks and a high bridge with square wings.
    for x in (-23.83, 8.23):
        exhaust(m, x, 10.54, 4.76, 11.52, -1.14, False)
    octagon(m, -40, -31.12, 4.29, roof-.15, roof+2.15, 1.26, .16)
    signal_mast(m, -35.57, roof+2, 13.78, True)
    octagon(m, 14.2, 33.49, 6.32, 10.42, 17.61, .97, .39)
    octagon(m, 14.4, 33.48, 6.78, 13.67, 13.96, 1.16, finish=DECK)
    wheelhouse(m, 29.31, 17.48, 13.18, True)
    signal_mast(m, 17.3, 17.60, 19.65, True)
    for s in SIDES:
        rails(m, 15.7, 31.8, 6.59*s, 13.96)
        grating(m, 21.3, 6.29*s, 12.46, 7.1, 2.29, s)
        hatch(m, 28.68, 6.12*s, 15.21, s)
        life_ring(m, 26.97, 6.24*s, 15.57)
        pipe_runs(m, 15.4, 25.83, 6.17*s, 16.56, s)
        steps(m, -.23, 6.71*s, 6.04, 4.57, s)
        lifeboat(m, -8.81, s*6.79, 9.12, s, False)
        m.dome(-45., 3.53*s, roof, 1.38)
    fittings(m, -16.2, 5.88, 11.17, 3)
    fittings(m, 4.31, 5.88, 11.17, 4)
    m.posts = [(33.36, 4.11, 19.73, 5., -16.),
               (-length*.46, 5.14, deck+2., 25., 3.5),
               (-55.58, 1.1, roof+1.91, 178., -11.)]


def ticonderoga(m, spec):
    length = spec["length_m"]
    section = hull(m, length, 17.6, 7.23, True)
    foredeck(m, length, section, True)
    aft_deck(m, -length*.493, -55.4, 6.10, 14.12, -54.8, 1)
    roof = hangar(m, -54.8, -30.2, 7.16, 6.05, 8.28, True)
    octagon(m, -44.8, -25, 6.75, roof-.37, 19.16, 1.2, .35)
    octagon(m, -45, -25, 6.95, 19.12, 19.53, 1.5, finish=DECK)
    signal_mast(m, -31.03, 19.49, 13.32, True)
    octagon(m, -30.4, 16.2, 5.21, 5.41, 11.25, 1.1)
    octagon(m, -30.5, 16.3, 5.66, 11.1, 11.42, 1.14, finish=DECK)
    for x in (-19, 4):
        exhaust(m, x, 11.28, 4.87, 10.42, -.99, False)
    for s in SIDES:
        lifeboat(m, -6.98, s*6.44, 8.4, s, False)
        steps(m, -1.5, s*6.55, 6.02, 5.39, s)
        rails(m, -29, -12, s*5.47, 11.42)
        rails(m, -2, 15, s*5.47, 11.42)
        grating(m, -19, s*5.22, 8.45, 5.54, 3.38, s)
        pipe_runs(m, -28, -12.6, s*5.33, 10.55, s)
        pipe_runs(m, 14.45, 28.53, s*7.59, 11.38, s)
        life_ring(m, -14.63, s*5.39, 8.06)
        life_ring(m, 24.45, s*7.74, 8.06)
        if spec["id"] == "cw90_ticonderoga":
            m.cylinder(-42.1, s*3.49, 19.49, 21.84, .89, 10, "pedestal", m=GREY)
            m.dome(-42.1, s*3.49, 21.79, 1.03)
            rails(m, -43.1, -34.4, s*6.74, 19.53)
        else:
            m.dome(-42.3, s*4.35, 19.5, 1.33)
        m.cbox(-36.79, s*6.66, 16.87, 4.94, .3, 3.55, "panel", GREY)
    octagon(m, 10.3, 35.52, 7.57, 5.79, 19.51, 1.25, .44, name="forward house")
    octagon(m, 10.2, 35.8, 7.66, 12.22, 12.52, 1.28, name="ledge", finish=DECK)
    octagon(m, 10.3, 35.38, 7.85, 19.23, 19.68, 1.3, name="bridge deck", finish=DECK)
    wheelhouse(m, 30.1, 19.58, 14.0, True)
    m.posts = [(34., 4.12, 21.82, 5., -16.),
               (-length*.46, 5.14, 8.01, 25., 3.5),
               (-55.53, 1.1, roof+1.91, 178., -11.)]
    signal_mast(m, 15.21, 22.02, 17.91, True)
    octagon(m, 10.6, 20.8, 5.7, 19.48, 22.18, 1.15)
    for side in SIDES:
        hatch(m, 22, side*7.58, 8.11, side)
        grating(m, 15.18, side*7.53, 10, 5.94, 2.78, side)
        m.cbox(28.11, side*7.35, 15.89, 5.43, .34, 4.11, "panel", GREY)
        for x in (18, 20, 22, 24):
            m.cbox(x, side*7.27, 17.35, 1.33, .13, .93, "window", GLASS)
        m.dome(13.30, side*4.66, 22.1, 1.34)
    fittings(m, 4.4, 5.94, 11.48, 4)


BUILDERS = {
    "cw90_perry": perry,
    "cw90_spruance": spruance,
    "cw90_ticonderoga": ticonderoga,
    "usn_ddg_arleigh_burke_iia": burke,
    "usn_ddg_burke_iii": burke,
    "usn_cg_ticonderoga": ticonderoga,
}

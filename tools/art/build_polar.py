"""Original icebreaker hulls, service markings and upper decks, in metres."""

from artkit import split_hull_materials
from build_deep_sea import METAL, deck_crane
from build_escorts import (BLACK, DECK, GLASS, GREY, PAINT, SIDES, WHITE, aft_deck,
                           bollards, grating, hangar, hatch, life_ring, octagon,
                           passage, pipe_runs, signal_mast, wheelhouse)
from build_fleet_hulls import guard, shell, staff
from build_lifeline_ships import rails
from build_livery import STENCIL
from build_maritime import BLUE, ORANGE, YELLOW
from build_support_ships import lifeboat

RED = "cutter_red"


def hull(m, length, beam, floor, fore, rake, stern):
    """Round the shoulders and deeply rake the ice bow.

    Map the stripes to the model's actual plating, including the change in
    slope at the chine. Sample at every station the stripe crosses so the
    stripe does not disappear into the hull around the turn of the bow.
    """
    edge = shell(m, length, beam, 8.5, floor, fore, end=.695, bow=1.48, rake=rake, stern=stern)
    body = m.named("hull")[0]
    split_hull_materials(body, 8.5, paint=RED)
    rings = body.verts.reshape((49, -1, 3))

    def sample(t, h):
        k = 4 if h <= .46 else 5
        f = h / .46 if k == 4 else (h-.46)/.54
        p = (1-f)*rings[:, k] + f*rings[:, k+1]
        index = int(t)
        return p[index] + (t-index)*(p[index+1]-p[index])

    for s in SIDES:
        def point(t, h):
            x, y, z = sample(t, h)
            return x, (y+.072)*s, z
        for begin, width, paint in [(0., 1.12, WHITE), (1.34, .83, BLUE), (2.35, 7.41, WHITE)]:
            verts, faces = [], []
            for i in range(7):
                h = .46*i/3 if i < 4 else .46+.54*(i-3)/3
                for j in range(5):
                    t = 28.76+(h*7.+begin+width*j/4)*48./length
                    verts.append(point(t, h))
                    if i and j:
                        n = len(verts)-1
                        faces.append((n-6, n-5, n, n-1)[::-s])
            m.add("bow ribbon", verts, faces, paint)
        cell = .294
        for i, char in enumerate("U S COAST GUARD"):
            for stroke in STENCIL[char]:
                coords = []
                for x, y in zip(stroke[::2], stroke[1::2]):
                    t = 21.73-s*(i*6+int(x)-44)*cell*48./length
                    coords.append(point(t, .66+(3-int(y))*cell/floor))
                for a, b in zip(coords, coords[1:]):
                    m.rod(a, b, .138, "lettering", WHITE, 5)
    return edge


def white_house(m):
    # Only the topsides. Every face of the shell has its own finish.
    for p in m.parts:
        if p.material == PAINT and p.name != "hull":
            p.material = WHITE


def vent(m, x, y, z, h, rake, wide=False):
    w = 2.29 if wide else 1.85
    octagon(m, x-3.76, x+3.76, w, z-.25, z+h, .91, .36, rake, y, "stack")
    x += rake
    octagon(m, x-3.47, x+3.47, w-.33, z+h-.3, z+h+.78, .89, .05, 0., y, "band", RED)
    octagon(m, x-3.4, x+3.4, w-.36, z+h+.77, z+h+2.37, .88, .13, -.36,
            y, "stack head", BLACK)
    for dx in [-1.65, 1.09]:
        m.cylinder(x+dx, y, z+h+2.33, z+h+3.02, 1.02, 13, "outlet", m=DECK)
        m.cylinder(x+dx, y, z+h+3., z+h+3.04, .82, 13, "outlet", m=BLACK)
    s = 1 if y > 0 else -1
    grating(m, x-rake*.5, y+s*(w-.17), z+h*.48, 4.78, 2.75, s, 7)


def polar(m, spec):
    period = spec["id"] == "cw90_polar"
    edge = hull(m, spec["length_m"], 25.4, 6.26, 11.90, .094, .67)
    m.posts = [(21.17, -5.33, 22.48, -6., -15.),
               (-56.76, 8.84, 8.69, 28., 5.6), (-29.56, -5.84, 16.82, 166., -17.)]
    aft_deck(m, -58.24, -31.24, 6.84, 21.1, -29.98, 2)
    hangar(m, -30., -8.68, 9.6, 6.86, 8.11, True)
    octagon(m, -9.0, 23.38, 10.49, 6.21, 10.76, 1.13)
    passage(m, -11.7, 20.94, 8.1, 10.7, 14.44)
    passage(m, -1.26, 19.12, 7.10, 14.43, 17.34)
    octagon(m, 4.04, 17.36, 7.32, 17.12, 20.16, .83, name="bridge deck")
    wheelhouse(m, 16.72, 20.10, 17.01, True)
    signal_mast(m, 9.16, 23.32, 12.43, period)
    staff(m, 8.24, -6.51, 23.38, 8.12)
    for s in SIDES:
        vent(m, -10.68, s*7.41, 14.44, 10.61, -2.77, True)
        lifeboat(m, 1.23, s*9.4, 12.44, s, not period)
        for x in [6., 11., 15., 19.]:
            m.cylinder(x, 9.30, 10.32*s, 10.60*s, .39, 12, "port", axis="y", m=GLASS)
        hatch(m, -4., s*10.46, 7.96, s)
        pipe_runs(m, -2., 18.81, s*10.58, 7.55, s)
        life_ring(m, 19., s*10.73, 8.4)
        rails(m, -8.1, 21., 10.45*s, 10.8)
        rails(m, 4.62, 16.11, 7.15*s, 20.12)
        m.dome(-20.62, s*5.31, 15.14, 1.26 if period else 1.97)
        # Red deck coaming at the change in freeboard.
        m.cbox(25., s*9.98, 7.78, 5.16, .23, 2.26, "coaming", RED)
        m.cbox(25., s*9.98, 8.94, 5.23, .31, .15, "rail", DECK)
    deck_crane(m, 29.76, -4.76, 7.43, 1, ORANGE)
    deck_crane(m, -14.93, 4.1, 15.0, -1, ORANGE if period else YELLOW)
    octagon(m, 39., 46.9, 3.95, 7.97, 10.42, 1.32, name="locker")
    bollards(m, 45., 5.66, 9.07)
    guard(m, edge, 24)
    white_house(m)


def healy(m, spec):
    """Stepped laboratory, transverse work platform and a clear landing area."""
    edge = hull(m, spec["length_m"], 25.0, 6.22, 10.42, .091, .82)
    m.posts = [(25.22, 5.44, 25.64, 6., -17.),
               (-54.22, -8.47, 8.62, -28., 6.55), (-25.37, 5.72, 16.28, 166., -17.)]
    aft_deck(m, -54.76, -26.65, 6.84, 21.86, -25.76, 2)
    hangar(m, -25.76, -4.11, 10.91, 6.76, 7.59, True)
    passage(m, -4.47, 27.5, 10.81, 6.51, 10.72)
    passage(m, -5.22, 25.05, 9.64, 10.75, 14.53)
    passage(m, -1.75, 21.23, 7.87, 14.56, 17.71)
    passage(m, 2.14, 21.85, 7.14, 17.75, 20.68)
    octagon(m, 7.8, 21.92, 7.49, 20., 23.31, .72, name="bridge foundation")
    wheelhouse(m, 20.86, 23.31, 18.12, True)
    signal_mast(m, 13.22, 26.56, 12.36, True)
    staff(m, 15.47, -6.67, 26.55, 7.37)
    for s in SIDES:
        vent(m, -10.68, 7.16*s, 14.34, 8.16, -1.24)
        lifeboat(m, 4., 9.24*s, 16.17, s, True)
        rails(m, -5.57, 23.75, s*11.68, 7.1)
        m.cbox(9., s*11.34, 6.98, 30.88, 1.11, .27, "promenade", DECK)
        for i in range(7):
            x = 15.37+i*1.12
            m.cylinder(x, 21.9, 7.46*s, 7.62*s, .29, 8, "port", axis="y", m=GLASS)
        m.dome(17.04, s*5.43, 26.72, 1.34)
        m.dome(-4.6, s*5.07, 14.37, 1.47)
        m.cbox(32., s*8.56, 7.92, 8.33, .24, 2.02, "coaming", RED)
        m.cbox(32., s*8.56, 8.97, 8.33, .34, .15, "rail", DECK)
        # A low unfenced working stern with its own A-frame.
        m.cbox(-60.34, 7.12*s, 7.08, 4.67, 2.24, 1.43, "foundation", PAINT)
        m.cylinder(-60.83, 7.98, 5.92*s, 8.32*s, 1.03, 12, "hinge", axis="y", m=GREY)
        m.rod((-61., 7.12*s, 7.88), (-62.46, 5.55*s, 16.92), .66, "frame", BLUE, 8)
        m.rod((-57.13, 7.42*s, 6.72), (-61.91, 6.22*s, 13.59), .26, "strut", GREY, 8)
        m.rod((-57.13, 7.42*s, 6.45), (-60.11, 6.72*s, 10.68), .42, "sleeve", BLUE, 8)
        m.rod((-62.45, 5.55*s, 16.98), (-62.79, 2.11*s, 16.98), .57, "knee", BLUE)
        m.rod((-62., 6.04*s, 14.64), (-62.67, 2.56*s, 16.98), .32, "knee", BLUE)
        m.rod((-62.77, .81*s, 16.98), (-62.77, .22*s, 13.95), .069, "line", BLACK)
    m.cbox(-62.66, 0., 16.99, 1.24, 11.96, 1.07, "crosshead", BLUE)
    m.cylinder(-62.77, 16.71, -.94, .94, 1.01, 14, "drum", axis="y", m=GREY)
    m.cylinder(-62.77, 13.77, -.45, .45, .55, 14, "block", axis="y", m=YELLOW)
    deck_crane(m, -16.41, -6.87, 14.46, -1, BLUE)
    deck_crane(m, 32.89, 2.67, 7.26, 1, BLUE)
    octagon(m, 41., 49.9, 3.46, 7.82, 10.57, 1.17, name="locker")
    bollards(m, 48., 5.66, 9.02)
    guard(m, edge, 25)
    white_house(m)


def storis(m, spec):
    """Offshore vessel conversion. The flight deck stands above the bow."""
    edge = hull(m, spec["length_m"], 24.35, 6.5, 12.4, .071, .89)
    m.posts = [(29.92, -5.1, 26.52, -6., -11.2),
               (32., 9.56, 21.52, 37., 3.2), (6.67, -.34, 18.76, 178., -16.5)]
    # High bow pad. Open truss and deck supports, no roller doors.
    aft_deck(m, 30.4, 54.35, 19.59, 21.62, 0, 0)
    for s in SIDES:
        y = 8.02*s
        for i, x in enumerate([32.4, 41.78, 51.12]):
            low = [9.71, 9.18, 10.47][i]
            m.rod((x-.74, y*(1.-.29*i), low-.71), (x, y, 19.26), .56, "pylon", PAINT, 8)
            m.rod((x-.74, y*(1.-.29*i), low-.71), (x, -y*.53, 19.26), .32, "brace", PAINT)
            if i < 2:
                m.rod((x-.74, y*(1.-.29*i), low-.71), (x+9.34, y, 19.26), .34, "brace", PAINT)
            if s == 1:
                m.cbox(x, 0., 18.88, .71, 19.6, .82, "underbeam", RED)
        m.cbox(42.32, y, 18.89, 22.33, .71, .71, "underbeam", RED)
        m.cbox(30.14, s*7.48, 19.42, 3.42, 1.78, .33, "bridge", DECK)
    octagon(m, 6.46, 32.84, 11.66, 5.27, 10.91, 1.83, name="flared bow", finish=RED)
    passage(m, 8.03, 30.28, 10.76, 10.88, 14.51)
    passage(m, 7.23, 29.44, 10.17, 14.52, 17.13)
    passage(m, 10.06, 29.54, 9.77, 17.13, 19.59)
    passage(m, 13.03, 27.63, 8.97, 19.60, 22.10)
    octagon(m, 14., 26.31, 8.49, 22., 24.18, .97)
    wheelhouse(m, 25.61, 24.2, 19.92, True)
    signal_mast(m, 18.49, 27.44, 9.93)
    staff(m, 19.11, -7.01, 27.44, 6.98)
    m.cbox(-23.92, 0., 6.61, 59.52, 17.98, .23, "working deck", DECK)
    for s in SIDES:
        vent(m, 8.01, 7.26*s, 17.15, 8.91, -.36)
        m.dome(21.0, s*5.97, 27.42, 1.56)
        octagon(m, -51.6, 7.68, 1.58, 6.16, 9.71, .83, y=s*10.38, name="bulwark", finish=RED)
        m.cbox(-21.97, s*10.37, 9.72, 57.82, 3.02, .24, "side passage", DECK)
        rails(m, -50.26, 5.83, s*11.78, 9.84)
        rails(m, -49.3, 3.11, s*8.94, 9.85)
        for i in range(12):
            x = -48.11+i*4.45
            m.cbox(x, s*8.88, 8.16, .36, .48, 3.24, "web", PAINT)
            m.cbox(x, s*11.96, 8.24, 2.41, .15, .94, "opening", BLACK)
            m.cbox(x, s*11.98, 7.78, 2.53, .18, .16, "sill", GREY)
        m.cbox(-24.62, 6.78*s, 6.79, 54.92, .31, .12, "deck stripe", YELLOW)
        m.cbox(-24.62, 2.07*s, 6.79, 54.92, .23, .12, "track", GREY)
        m.cylinder(2.73, 8.84, 2.33*s, 7.0*s, 2.09, 20, "drum", axis="y", m=METAL)
        for y in [2.47, 6.87]:
            m.cylinder(2.73, 8.84, (y-.24)*s, (y+.24)*s, 2.39, 20, "flange", axis="y", m=PAINT)
        m.cbox(2.66, s*4.66, 7.21, 5.62, 5.39, 1.15, "cradle", RED)
        lifeboat(m, -.77, s*10.16, 11.71, s, True)
        deck_crane(m, -9.11 if s>0 else -22.4, 10.39*s, 9.84, -1, YELLOW)
    m.cylinder(-52.71, 6.08, -6.45, 6.45, 1.34, 22, "stern roller", axis="y", m=METAL)
    guard(m, edge, 40)
    white_house(m)


BUILDERS = {
    "uscg_wagb_polar_star": polar,
    "cw90_polar": polar,
    "uscg_wagb_healy": healy,
    "uscg_wagb_storis": storis,
}

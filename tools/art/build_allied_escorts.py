"""Original recognition models for the allied escorts.

Work in metres from the waterline, with the bow on +X and port on +Y.
These ships carry their superstructure out to the hull side, so the
silhouette comes from sloping planes, the masts and the gaps between
blocks. Dimensions are approximate and the fittings are illustrative.
"""
import math

import numpy as np

from build_escorts import (BLACK, DECK, GLASS, GREY, PAINT, SIDES, WHITE, aft_deck,
                           grating, hatch, hull, life_ring, octagon, pipe_runs, rails)
from build_northern_escorts import launch
from build_support_ships import bollards


class Block:
    """A house with sloping faces, clipped at the corners.

    Each end is (aft, fore, half width, aft clip, fore clip). Fittings ask the
    block where its side stands at a height, so they follow the slope.
    """

    def __init__(self, m, z0, z1, low, high=None, finish=PAINT, y=0, name="house"):
        self.m, self.z0, self.z1, self.y = m, z0, z1, y
        self.low = np.asarray(low, float)
        self.high = np.asarray(high if high is not None else low, float)
        self.loft(z0, z1, finish=finish, name=name)

    def at(self, z):
        return self.low + (self.high-self.low) * (z-self.z0) / (self.z1-self.z0)

    def side(self, z):
        return self.at(z)[2]

    def ring(self, z, out=0.):
        a, b, w, back, front = self.at(z) + (-out, out, out, 0, 0)
        y = self.y
        return [(a+back, y-w, z), (b-front, y-w, z), (b, y-w+front, z), (b, y+w-front, z),
                (b-front, y+w, z), (a+back, y+w, z), (a, y+w-back, z), (a, y-w+back, z)]

    def loft(self, z0, z1, out=0., finish=PAINT, name="house", rise=0.):
        """The block between two heights, or a strake standing proud of it."""
        lo, hi = self.ring(z0, out), self.ring(z1, out)
        if rise:
            hi = [(x, y, z+rise) for x, y, z in hi]
        faces = [tuple(reversed(range(8))), tuple(range(8, 16))]
        faces += [(i, (i+1) % 8, (i+1) % 8+8, i+8) for i in range(8)]
        return self.m.add(name, lo+hi, faces, finish)

    def roof(self, lip=.16):
        """Dark non-skid deck with a thin edge."""
        self.loft(self.z1-.16, self.z1, lip, finish=DECK, name="roof", rise=.09)

    def windows(self, z0, z1, aft, pane=1.32):
        """Dark glazing across the front and back along each side to `aft`."""
        m = self.m
        verts, posts = [], []
        for z in (z0, z1):
            _, b, w, _, front = self.at(z) + (0, .07, .07, 0, 0)
            y = self.y
            verts.append([(aft, y-w, z), (b-front, y-w, z), (b, y-w+front, z),
                          (b, y+w-front, z), (b-front, y+w, z), (aft, y+w, z)])
        inner = [[(x-.5, self.y+(y-self.y)*.94, z) for x, y, z in row] for row in verts]
        faces = [(i, i+1, i+7, i+6) for i in range(5)]
        faces += [tuple(j+12 for j in reversed(f)) for f in faces]
        faces += [(i+1, i, i+12, i+13) for i in range(5)]
        faces += [(i+6, i+7, i+19, i+18) for i in range(5)]
        faces += [(0, 6, 18, 12), (11, 5, 17, 23)]
        m.add("bridge glass", verts[0]+verts[1]+inner[0]+inner[1], faces, GLASS)
        for i in range(5):
            p, q = (np.asarray(verts[0][k]) for k in (i, i+1))
            r, s = (np.asarray(verts[1][k]) for k in (i, i+1))
            n = max(1, round(np.linalg.norm(q-p)/pane))
            for j in range(n+1 if i == 4 else n):
                f = j/n
                posts.append((p+(q-p)*f, r+(s-r)*f))
        for a, b in posts:
            m.rod(a, b, .085, "mullion", PAINT, 4)

    def facet(self, face, z, width, height, clip=.24, shift=0.):
        """A framed array lying flat on one of the eight faces. Faces run from
        0 to starboard, forward past 2 on the bow, 4 to port and 6 aft."""
        lo, hi = (np.asarray(self.ring(h)) for h in (z-.5, z+.5))
        j = (face+1) % 8
        centre = (lo[face]+lo[j]+hi[face]+hi[j])/4
        u = lo[j]-lo[face]
        u /= np.linalg.norm(u)
        v = (hi[face]+hi[j]-lo[face]-lo[j])/2
        v -= u*(v@u)
        v /= np.linalg.norm(v)
        n = np.cross(u, v)
        for grow, out, paint in ((.24, .07, DECK), (0., .16, GREY)):
            a, b = width/2+grow, height/2+grow
            c = min(a, b)*2*clip
            outline = [(-a+c, -b), (a-c, -b), (a, -b+c), (a, b-c), (a-c, b), (-a+c, b), (-a, b-c), (-a, -b+c)]
            verts = [centre+u*(p+shift)+v*q+n*d for d in (-.1, out) for p, q in outline]
            faces = [tuple(reversed(range(8))), tuple(range(8, 16))]
            faces += [(i, (i+1) % 8, (i+1) % 8+8, i+8) for i in range(8)]
            self.m.add("array", verts, faces, paint)

    def edge_rails(self, a=None, b=None, inset=.3):
        z = self.z1
        aft, fore, w, back, front = self.at(z)
        for side in SIDES:
            rails(self.m, a if a is not None else aft+back, b if b is not None else fore-front,
                  self.y+side*(w-inset), z+.08)

    def louvre(self, x, z, width, height, vanes=5):
        for side in SIDES:
            grating(self.m, x, self.y+side*(self.side(z)-.03), z, width, height, side, vanes)

    def door(self, x, z, side):
        hatch(self.m, x, self.y+side*self.side(z), z, side)

    def shutter(self, x, z, width, height, side, finish=PAINT, slats=0):
        """A flush panel hiding deck equipment behind the ship's side."""
        m, y = self.m, self.y+side*self.side(z)
        lean = math.atan2(self.side(z+1)-self.side(z), 1.)
        for grow, out, paint in ((.22, .05, DECK), (0., .10, finish)):
            part = m.cbox(x, y, z, width+grow, .12, height+grow, "shutter", paint)
            part.rotate((1, 0, 0), -side*lean, (x, y, z)).translate((0, side*out, 0))
        for i in range(slats):
            h = z+((i+.5)/slats-.5)*height
            m.cbox(x, self.y+side*(self.side(h)+.17), h, width-.2, .07, .08, "slat", GREY)


def gun(m, x, z, length=7.2, scale=1., tilt=.055, y=0, aft=False):
    """Faceted low-profile mounting on a shallow ring."""
    mark = m.mark()
    m.cylinder(x, 0, z-.4, z+.28, 2.3*scale, 14, "gun ring", m=DECK)
    Block(m, z+.2, z+1.25*scale, (x-2.9*scale, x+2.6*scale, 1.86*scale, .7*scale, .9*scale),
          (x-2.75*scale, x+2.35*scale, 2.02*scale, .75*scale, .95*scale), name="gun house")
    Block(m, z+1.25*scale, z+3.0*scale, (x-2.75*scale, x+2.35*scale, 2.02*scale, .75*scale, .95*scale),
          (x-2.05*scale, x+.55*scale, .98*scale, .4*scale, .42*scale), name="gun house")
    breech = np.array((x+1.1*scale, 0, z+1.75*scale))
    axis = np.array((math.cos(tilt), 0, math.sin(tilt)))
    m.rod(breech, breech+axis*2.3*scale, .33*scale, "sleeve", GREY, 8)
    m.rod(breech, breech+axis*length*scale, .135*scale, "barrel", "titanium", 8)
    m.rod(breech+axis*(length-.45)*scale, breech+axis*length*scale, .19*scale, "muzzle", BLACK, 8)
    for part in m.since(mark):
        if aft:
            part.rotate((0, 0, 1), math.pi, (x, 0, z))
        part.translate((0, y, 0))


def cell_bank(m, x0, x1, half, z, rows, columns, wall=.7):
    """Raised coaming round a grid of flush lids."""
    Block(m, z-.6, z+wall, (x0-.8, x1+.8, half+.8, .7, .7), (x0-.45, x1+.45, half+.45, .7, .7),
          name="hatch coaming")
    m.box(x0-.25, x1+.25, -half-.25, half+.25, z+wall-.1, z+wall+.05, "hatch deck", DECK)
    dx, dy = (x1-x0)/rows, 2*half/columns
    for i in range(rows):
        for j in range(columns):
            m.cbox(x0+(i+.5)*dx, -half+(j+.5)*dy, z+wall+.09, dx*.82, dy*.80, .12, "flush lid", GREY)


def close_in(m, x, y, z, ahead=1):
    """White-capped close-range mounting on its own small platform."""
    m.cylinder(x, y, z-.12, z+.18, 1.75, 12, "platform", m=DECK)
    m.cylinder(x, y, z+.1, z+1.15, 1.0, 10, "mounting", r_top=.86, m=GREY)
    for side in SIDES:
        m.cbox(x, y+side*.78, z+1.75, 1.15, .3, 1.7, "cradle", GREY)
    m.cylinder(x-ahead*.15, y, z+1.6, z+3.3, .62, 12, "cover", m=WHITE)
    m.sphere(x-ahead*.15, y, z+3.3, .62, 12, WHITE)
    m.rod((x+ahead*.4, y, z+1.75), (x+ahead*2.15, y, z+1.88), .17, "barrels", BLACK, 8)


def light_gun(m, x, y, z, side):
    m.cylinder(x, y, z, z+1.05, .5, 8, "pedestal", r_top=.36, m=GREY)
    m.cbox(x, y, z+1.45, 1.15, .82, .82, "gun shield", PAINT)
    m.rod((x+.4, y, z+1.5), (x+2.4, y+side*.55, z+1.68), .075, "barrel", BLACK, 6)


def fog_dome(m, x, y, z, r, tall=.8):
    m.cylinder(x, y, z, z+tall, r*.52, 8, "dome pedestal", m=GREY)
    m.sphere(x, y, z+tall+r*.72, r, 12)


def director(m, x, y, z, turn=0., r=1.15):
    """Illuminator dish on a forked mounting."""
    m.cylinder(x, y, z, z+.9, .75, 10, "director base", r_top=.6, m=GREY)
    mark = m.mark()
    for side in SIDES:
        m.cbox(x-.1, y+side*.75, z+1.6, .5, .24, 1.7, "fork", PAINT)
    m.cbox(x-.35, y, z+1.75, .9, 1.1, 1., "drive", PAINT)
    m.cylinder(y, z+1.85, x+.1, x+.55, r*.55, 14, "dish", "x", r_top=r, m=WHITE)
    m.rod((x+.5, y, z+1.85), (x+1.25, y, z+1.85), .09, "feed", BLACK, 5)
    for part in m.since(mark):
        part.rotate((0, 0, 1), turn, (x, y, z))


def raft_rack(m, x, y, z, count=4):
    """Canister rafts on an inclined cradle at the deck edge."""
    for i in range(count):
        m.cylinder(y, z+.62, x+i*1.62, x+i*1.62+1.4, .42, 8, "life raft", "x", m=WHITE)
        m.cbox(x+i*1.62+.7, y, z+.62, .12, .92, .92, "raft strap", DECK)
    m.cbox(x+count*.81, y, z+.14, count*1.62+.3, 1.0, .16, "raft cradle", GREY)


def flagstaff(m, x, y, z, tall=3.6):
    """The ensign hoists on a staff to port of the mast."""
    m.mast(x, y, z, z+tall, .09, m=GREY)
    m.flag_top = np.array([x, y, z+tall-.12])


def yard(m, x, z, half, drop=1.5, whips=(1.,)):
    """Tapered yardarm with braces, end aerials and signal halyards."""
    for side in SIDES:
        m.rod((x, 0, z), (x, side*half, z), .15, "yard", PAINT, 6)
        m.rod((x, side*half*.72, z), (x, side*.5, z-drop), .085, "brace", GREY, 5)
        for f in whips:
            m.mast(x, side*half*f, z-.35, z+1.9, .062, m=BLACK)


def halyards(m, x, half, z, foot, n=3):
    for side in SIDES:
        for i in range(n):
            y = side*(half-.55*i)
            m.rod((x, y, z), (x-.6, y*.72, foot), .036, "signal halyard", BLACK, 4)


def forecastle(m, length, section, gear=(.915, .95), breakwater=None):
    """Capstans, cables, fairleads, a jack staff and an angled breakwater."""
    for t in gear:
        w, z = section(t)
        x = length*(t-.5)
        for side in SIDES:
            y = side*.45*w
            m.cylinder(x, y, z-.25, z+.7, .52, 10, "capstan", m=GREY)
            m.cylinder(x, y, z+.66, z+.86, .68, 10, "cap", m=BLACK)
    (ta, tb) = gear
    for side in SIDES:
        m.rod((length*(ta-.5)+.5, side*.45*section(ta)[0], section(ta)[1]+.16),
              (length*(tb-.5)+3.1, side*.55, section(tb+.018)[1]+.17), .11, "cable", BLACK, 5)
        for t in (ta-.03, ta+.017):
            w, z = section(t)
            m.cbox(length*(t-.5), side*(w-.55), z+.18, 1.3, .42, .42, "fairlead", GREY)
    z = section(.99)[1]
    m.mast(length*.489, 0, z-.1, z+3.3, .095, m=GREY)
    if breakwater:
        w, z = section(breakwater)
        x = length*(breakwater-.5)
        for side in SIDES:
            m.add("breakwater", [(x+1.9, 0, z-.4), (x-1.4, side*w*.86, z-.4), (x-1.65, side*w*.86, z-.4), (x+1.6, 0, z-.4),
                                 (x+2.2, 0, z+1.25), (x-1.1, side*w*.86, z+.85), (x-1.35, side*w*.86, z+.85), (x+1.9, 0, z+1.25)],
                  [f if side < 0 else f[::-1] for f in
                   ((0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0))], PAINT)


def flight_deck(m, length, front, z, width, house, shutter=6.2, doors=1):
    """Landing deck up to the hangar, then the lit front of the hangar itself."""
    aft_deck(m, -.492*length, front-.05, z, width, front, doors)
    a = house.at(z+1.2)[0]
    top = house.z1
    for side in SIDES:
        y = side*min(house.side(z+1.2)-1.9, 3.3*doors+2.1)
        m.cbox(a-.1, y, z+1.26, .27, 1.30, 2.33, "door surround", DECK)
        m.cbox(a-.26, y, z+1.26, .15, 1.06, 2.07, "hangar access", GREY)
        m.cbox(front-.45, side*2.0, z+shutter+.95, .4, .66, .38, "flood lamp", WHITE)
        for xx in np.linspace(-.492*length+3.8, front-3.7, 6):
            m.cylinder(xx, side*(width*.5-1.55), z, z+.06, .21, 6, "tie down", m=BLACK)
    m.cbox(front-.4, 0, min(top-.5, z+shutter+1.35), .3, width*.42, .17, "lamp rail", DECK)


def control_cabin(m, x, y, z):
    """Glazed flying control position looking aft over the deck."""
    octagon(m, x, x+3.6, 1.6, z-.1, z+1.1, .5, y=y)
    octagon(m, x-.03, x+3.6, 1.62, z+1.06, z+1.95, .5, -.18, y=y, finish=GLASS)
    octagon(m, x-.3, x+3.9, 1.95, z+1.92, z+2.15, .6, y=y, finish=GREY)


def funnel(m, z0, z1, low, high, uptakes, louvres=True):
    """Sloping casing under a black lip, with the uptakes standing in it."""
    stack = Block(m, z0, z1, low, high, name="funnel")
    stack.loft(z1-.85, z1, .07, BLACK, "funnel lip", .18)
    if louvres:
        a, b = stack.at((z0+z1)/2)[:2]
        stack.louvre((a+b)/2, z0+(z1-z0)*.42, (b-a)*.52, (z1-z0)*.34, 6)
    for x, y, r in uptakes:
        m.cylinder(x, y, z1-.1, z1+.95, r, 12, "uptake", r_top=r*.93, m=DECK)
        m.cylinder(x, y, z1+.9, z1+1.03, r*.8, 12, "exhaust", m=BLACK)
    return stack


def search_radar(m, x, z, width, height, turn):
    """Broad black volume-search array on a turning pedestal."""
    m.cylinder(x, 0, z-1.6, z-.35, .95, 12, "radar pedestal", r_top=.7, m=GREY)
    mark = m.mark()
    m.cbox(x+.05, 0, z+height*.5, .75, width, height, "search array", BLACK)
    m.cbox(x+.47, 0, z+height*.5, .14, width-.35, height-.35, "array face", "hull_black")
    for i in range(6):
        h = z+(i+.5)*height/6
        m.cbox(x-.55, 0, h, .55, width*.86, .14, "array rib", DECK)
    m.cbox(x-.9, 0, z+height*.42, .8, width*.34, height*.55, "drive housing", GREY)
    m.cbox(x+.1, 0, z+height+.2, .5, width*.55, .28, "beacon bar", GREY)
    for part in m.since(mark):
        part.rotate((0, 0, 1), turn, (x, 0, z))


def type45(m, spec):
    """High slab sides, a globe on a tall tapered tower, a thin after mast
    and a black search array ahead of the hangar."""
    length = spec["length_m"]
    section = hull(m, length, 21.2, 5.6, freeboard=6.7, rise=3.35, entry=.53, taper=.17,
                   flush=[(-46.6, 27.5)])
    forecastle(m, length, section, breakwater=.853)
    bollards(m, 57.5, 3.6, section(.878)[1])
    deck = 6.62
    # The flanks lean in from the deck edge in one plane, broken by the boat bay.
    fore = Block(m, 5.9, 14.1, (1.4, 32.6, 10.35, .5, 4.5), (1.4, 30.7, 9.25, .5, 4.4))
    aft = Block(m, 5.9, 14.1, (-46.2, -12.2, 10.35, 1.2, .5), (-46.2, -12.2, 9.25, 1.2, .5), name="hangar")
    Block(m, 5.9, 11.7, (-13, 2, 5.7, .1, .1), name="boat bay")
    over = Block(m, 11.5, 14.1, (-12.6, 1.8, 9.6, .1, .1), (-12.6, 1.8, 9.25, .1, .1), name="bay roof")
    for block in (fore, aft, over):
        block.roof(.02)
    flight_deck(m, length, -46.2, deck, 18.6, aft)
    for side in SIDES:
        launch(m, -5.4, side*7.6, 8.15, side)
        m.cbox(-5.4, side*8.4, deck+.05, 13.6, 3.6, .16, "bay deck", DECK)
        # Rafts and deck gear stay behind flush panels on these ships.
        for x in (6.4, 11.6):
            fore.shutter(x, 11.9, 4.3, 2.2, side, slats=5)
        fore.shutter(18.4, 9.0, 5.6, 2.6, side)
        fore.shutter(9.2, 8.8, 4.2, 2.4, side, GREY)
        for x in (-17.2, -22.0, -26.8):
            aft.shutter(x, 11.8, 4.0, 2.2, side, slats=5)
        aft.shutter(-33.6, 9.1, 5.8, 3.2, side)
        aft.shutter(-41.4, 11.2, 4.6, 2.4, side, GREY)
        fore.door(24.6, 7.85, side)
        aft.door(-15.3, 7.85, side)
        aft.door(-38.8, 7.85, side)
        life_ring(m, 23.0, side*(fore.side(8.1)+.1), 8.1)
        life_ring(m, -37.2, side*(aft.side(8.1)+.1), 8.1)
        pipe_runs(m, -31, -20, side*(aft.side(9.9)+.08), 9.7, side)
        for i in range(6):
            x = 13.2+i*2.15
            m.cylinder(x, 12.3, *sorted((side*(fore.side(12.3)-.1), side*(fore.side(12.3)+.09))),
                       .3, 8, "porthole", "y", m=GLASS)
        rails(m, -45.2, -13.2, side*8.95, 14.2)
        rails(m, 1.6, 8.9, side*8.95, 14.2)
    # Bridge block. The glazing sits just under a shallow brow.
    house = Block(m, 14.0, 20.9, (4.6, 29.8, 9.2, .8, 4.3), (5.4, 27.8, 7.95, .8, 4.1), name="bridge house")
    house.windows(17.75, 19.45, 18.6)
    house.loft(19.62, 19.92, .42, DECK, "brow")
    house.loft(17.18, 17.4, .12, DECK, "sill")
    house.roof()
    house.edge_rails(7.2, 22.4)
    for side in SIDES:
        house.louvre(9.6, 16.3, 5.0, 2.6, 6)
        house.shutter(15.4, 16.1, 3.2, 1.9, side, GREY)
        house.door(12.9, 15.35, side)
        m.cbox(16.9, side*9.25, 17.25, 3.3, 1.9, .28, "bridge wing", GREY)
        rails(m, 15.4, 18.5, side*10.1, 17.38)
        m.cbox(18.0, side*9.5, 18.0, .7, .7, 1.3, "wing pelorus", PAINT)
        light_gun(m, 3.0, side*7.9, 14.2, side)
        fog_dome(m, 24.2, side*5.6, 20.95, .72, .5)
        m.mast(21.7, side*6.6, 20.9, 25.6, .07, m=BLACK)
    # Navigation scanner and gunnery director on the bridge roof.
    m.cylinder(23.7, 0, 20.9, 22.5, .6, 10, "director base", r_top=.45, m=GREY)
    m.cbox(23.8, 0, 23.0, 1.5, 2.1, 1.15, "director", PAINT)
    m.cylinder(-.5, 23.05, 24.5, 24.68, .34, 10, "lens", "x", m=GLASS)
    # The tower has a broad skirt, then one long taper to the globe.
    skirt = Block(m, 20.8, 25.0, (5.6, 18.6, 5.7, 1.5, 1.5), (6.9, 17.0, 4.35, 1.2, 1.2), name="tower skirt")
    skirt.roof(.1)
    tower = Block(m, 24.9, 36.2, (7.2, 16.6, 4.0, 1.2, 1.2), (9.6, 13.9, 1.95, .7, .7), name="radar tower")
    for z, out in ((28.4, .1), (32.2, .1)):
        tower.loft(z, z+.16, out, DECK, "tower seam")
    tower.louvre(12.0, 26.5, 2.7, 1.5, 4)
    for side in SIDES:
        tower.shutter(11.9, 30.3, 1.7, 2.4, side, GREY)
        m.cbox(12.0, side*4.9, 24.95, 3.4, 2.7, .3, "dome platform", GREY)
        fog_dome(m, 12.0, side*5.1, 25.05, 1.22, .55)
        rails(m, 7.6, 10.0, side*4.05, 25.05)
        # Electronic support housings on brackets below the globe.
        m.cbox(11.8, side*2.95, 33.6, 1.5, 1.5, 1.25, "receiver", GREY)
        m.rod((11.8, side*3.3, 33.1), (11.8, side*2.4, 31.4), .13, "bracket", PAINT, 5)
    m.cbox(15.65, 0, 29.4, .8, 3.3, .24, "scanner step", DECK)
    m.mast(15.8, 0, 29.4, 30.1, .2, m=GREY)
    m.cbox(15.8, 0, 30.3, .35, 2.9, .32, "navigation scanner", WHITE)
    m.cylinder(11.75, 0, 36.1, 36.9, 1.95, 16, "globe collar", r_top=1.7, m=DECK)
    m.sphere(11.75, 0, 38.85, 2.45, 22, "radome", "SAMPSON globe")
    m.cylinder(11.75, 0, 38.76, 38.94, 2.47, 22, "globe seam", m=GREY)
    m.mast(11.75, 0, 41.2, 42.2, .07, m=BLACK)
    # Slim communications mast between the tower and the funnel.
    Block(m, 14.1, 17.6, (-3.2, 1.6, 2.2, .5, .5), (-2.4, .6, 1.4, .4, .4), name="mast house")
    m.cylinder(-.9, 0, 17.4, 36.3, .66, 10, "after mast", r_top=.24, m=PAINT)
    for z, half in ((24.6, 4.3), (29.1, 3.5), (33.2, 2.1)):
        yard(m, -.9, z, half, 1.7, (1., .6))
    halyards(m, -1.0, 4.1, 24.6, 14.5)
    m.cbox(-.9, 0, 36.2, .5, 1.6, .22, "truck", GREY)
    m.mast(-.9, 0, 36.2, 38.1, .06, m=BLACK)
    m.rod((-.9, 0, 27.0), (-3.9, 0, 28.6), .1, "gaff", GREY, 5)
    flagstaff(m, -2.1, 3.0, 24.4, 3.9)
    m.rod((-2.1, 3.0, 24.6), (-.9, 3.0, 24.6), .08, "staff arm", GREY, 5)
    # A broad, squat funnel well aft of the thin mast.
    funnel(m, 14.0, 22.6, (-17.8, -5.0, 4.9, 1.2, 1.2), (-17.0, -7.5, 3.55, 1., 1.),
           [(-14.3, -1.4, 1.05), (-14.3, 1.4, 1.05), (-10.4, 0, 1.2)])
    for side in SIDES:
        m.cbox(-10.4, side*7.0, 14.35, 4.4, 3.4, .5, "weapon platform", GREY)
        close_in(m, -10.4, side*7.0, 14.7)
        m.rod((-20.5, side*6.2, 14.7), (-20.5, side*7.7, 16.6), .5, "decoy tubes", GREY, 8)
        m.rod((-21.7, side*6.2, 14.7), (-21.7, side*7.7, 16.6), .5, "decoy tubes", GREY, 8)
    # Black search array on its own block, forward on the hangar roof.
    plinth = Block(m, 14.0, 18.7, (-31.5, -22.2, 4.6, 1.1, 1.1), (-30.4, -23.4, 3.2, .9, .9), name="array house")
    plinth.roof(.12)
    plinth.louvre(-26.9, 16.1, 4.1, 1.5, 4)
    plinth.edge_rails(-29.3, -24.4)
    search_radar(m, -26.9, 20.4, 8.4, 4.3, math.radians(24))
    control_cabin(m, -45.5, 3.7, 14.1)
    fog_dome(m, -41.4, -4.3, 14.1, .8, .6)
    m.cbox(-37.2, 0, 14.75, 4.2, 3.4, 1.2, "roof locker", PAINT)
    for side in SIDES:
        m.mast(-34.6, side*7.6, 14.1, 20.6, .075, m=BLACK)
    # Silo deck behind its bulwark, then the forward gun.
    cell_bank(m, 35.6, 45.6, 4.0, section(.768)[1], 6, 8, 1.35)
    gun(m, 51.8, section(.841)[1], 7.4, 1.05)
    m.posts = [(29.6, -3.7, 21.6, -7., -14.),
               (-length*.462, 6.2, deck+2.0, 26., 3.5),
               (-47.3, 1.7, 16.1, 176., -13.)]


def tube_packs(m, x, z, length, half=1.6, count=4, spacing=1.35, radius=.52):
    """Crossed racks of round launch tubes, one pack firing over each side."""
    for k, side in enumerate(SIDES):
        for i in range(count):
            row = x+k*count*spacing*.52+(i % 2)*spacing + (0 if k == 0 else 1.5)
            lift = (i//2)*radius*2.15
            a = np.array((row, -side*half, z+.55+lift))
            c = np.array((row, side*(length-half), z+.55+lift+length*.27))
            m.rod(a, c, radius, "launch tube", GREY, 8)
            d = (c-a)/np.linalg.norm(c-a)
            m.rod(c-d*.05, c+d*.16, radius*.94, "tube cover", DECK, 8)
            m.rod(a+d*length*.45, a+d*(length*.45+.22), radius*1.12, "tube band", PAINT, 8)
        for y in (0, side*(length-half)*.62):
            m.cbox(x+k*count*spacing*.52+spacing*.5+(0 if k == 0 else 1.5), y, z+.3+abs(y)*.13,
                   spacing*2.1, .24, .75+abs(y)*.28, "rack", DECK)


def fremm(m, spec):
    """Smooth unbroken flanks, one faceted mast and a single angular funnel."""
    length = spec["length_m"]
    section = hull(m, length, 19.8, 5.1, freeboard=6.2, rise=3.3, entry=.52, taper=.15,
                   flush=[(-42.6, 24.0)])
    forecastle(m, length, section, breakwater=.868)
    bollards(m, 55.2, 3.1, section(.89)[1])
    deck = 6.12
    fore = Block(m, 5.4, 13.3, (-1.6, 29.6, 9.68, .4, 5.0), (-1.6, 27.2, 8.55, .4, 4.7))
    aft = Block(m, 5.4, 13.3, (-42.2, -13.6, 9.68, 1.5, .4), (-42.2, -13.6, 8.55, 1.5, .4), name="hangar")
    Block(m, 5.4, 11.1, (-14.4, -.8, 5.2, .1, .1), name="boat bay")
    over = Block(m, 11.0, 13.3, (-14, -1.2, 8.88, .1, .1), (-14, -1.2, 8.55, .1, .1), name="bay roof")
    for block in (fore, aft, over):
        block.roof(.02)
    flight_deck(m, length, -42.2, deck, 17.4, aft, shutter=6.1)
    for side in SIDES:
        launch(m, -7.6, side*7.1, 7.65, side)
        m.cbox(-7.6, side*7.8, deck+.02, 12.6, 3.5, .16, "bay deck", DECK)
        fore.shutter(5.4, 8.5, 6.4, 2.8, side)
        fore.shutter(3.4, 11.4, 4.0, 1.6, side, slats=4)
        fore.shutter(14.9, 8.4, 4.0, 2.3, side, GREY)
        aft.shutter(-19.2, 8.6, 5.4, 3.0, side, GREY)
        aft.shutter(-19.2, 11.6, 5.2, 1.5, side, slats=4)
        aft.shutter(-27.0, 11.4, 5.6, 1.7, side, slats=4)
        aft.shutter(-35.2, 9.4, 5.2, 3.2, side)
        fore.door(20.2, 7.4, side)
        aft.door(-24.4, 7.4, side)
        aft.door(-39.7, 7.4, side)
        life_ring(m, 18.7, side*(fore.side(7.7)+.1), 7.7)
        life_ring(m, -25.9, side*(aft.side(7.7)+.1), 7.7)
        for i in range(5):
            x = 10.6+i*2.3
            m.cylinder(x, 11.6, *sorted((side*(fore.side(11.6)-.1), side*(fore.side(11.6)+.09))),
                       .28, 8, "porthole", "y", m=GLASS)
        rails(m, -40.6, -14.4, side*8.25, 13.4)
        rails(m, -12.6, 8.4, side*8.25, 13.4)
    # The bridge has a raked face with a deep glazed band and closed wings.
    house = Block(m, 13.2, 19.2, (12.6, 26.5, 8.5, .6, 4.6), (13.2, 23.9, 7.3, .6, 4.2), name="bridge house")
    house.windows(16.35, 17.95, 15.4, 1.42)
    house.loft(18.1, 18.36, .36, DECK, "brow")
    house.loft(15.86, 16.06, .1, DECK, "sill")
    house.roof()
    house.edge_rails(14.2, 19.2)
    for side in SIDES:
        house.door(14.4, 14.55, side)
        m.cbox(14.9, side*8.35, 15.75, 2.9, 1.5, .26, "bridge wing", GREY)
        rails(m, 13.7, 16.2, side*9.0, 15.88)
        m.mast(15.2, side*6.3, 19.2, 24.4, .065, m=BLACK)
        fog_dome(m, 20.7, side*4.9, 19.25, .6, .45)
        light_gun(m, -40.0, side*6.9, 13.35, side)
    m.cylinder(20.2, 0, 19.2, 20.4, .62, 10, "director base", r_top=.5, m=GREY)
    m.cbox(20.3, 0, 21.0, 1.3, 2.0, 1.2, "director", PAINT)
    m.cylinder(-.45, 21.05, 20.9, 21.08, .33, 10, "lens", "x", m=GLASS)
    # Anti-ship tubes cross in the well between the bridge and the mast.
    tube_packs(m, 6.6, 13.3, 7.2)
    # One stout octagonal mast: a broad foot, a slab-sided trunk and the
    # clipped cone that covers the main radar.
    foot = Block(m, 13.2, 18.4, (-6.9, 6.3, 5.8, 1.7, 1.7), (-5.9, 5.1, 4.7, 1.5, 1.5), name="mast foot")
    foot.roof(.12)
    foot.louvre(-.6, 15.9, 5.2, 2.3, 6)
    trunk = Block(m, 18.3, 26.2, (-5.4, 4.6, 4.2, 1.6, 1.6), (-3.8, 3.4, 2.85, 1.15, 1.15), name="mast trunk")
    for z in (20.9, 23.6):
        trunk.loft(z, z+.14, .06, DECK, "mast seam")
    crown = Block(m, 26.2, 27.1, (-3.8, 3.4, 2.85, 1.15, 1.15), (-4.3, 3.9, 3.35, 1.35, 1.35), name="radar step")
    crown.roof(.12)
    cone = Block(m, 27.1, 31.1, (-3.3, 2.9, 2.7, 1.25, 1.25), (-2.0, 1.6, 1.55, .72, .72), GREY, name="radar cover")
    cone.loft(27.1, 27.4, .1, DECK, "cover seam")
    cone.loft(30.8, 31.15, .06, DECK, "cover seam")
    for side in SIDES:
        trunk.shutter(-.3, 22.2, 2.4, 1.7, side, GREY)
        trunk.shutter(-.3, 24.9, 1.9, 1.3, side, DECK)
        m.cbox(-1.2, side*4.45, 19.0, 2.5, 1.9, .28, "aerial shelf", GREY)
        fog_dome(m, -1.2, side*4.6, 19.1, .85, .45)
        rails(m, -5.0, 3.5, side*4.9, 18.5)
    m.cbox(4.35, 0, 22.3, 1.3, 3.0, .24, "scanner step", DECK)
    m.mast(4.7, 0, 22.3, 23.0, .18, m=GREY)
    m.cbox(4.7, 0, 23.2, .34, 2.7, .3, "navigation scanner", WHITE)
    # Topmast behind the cone, with the yards and the ensign.
    m.cylinder(-3.6, 0, 26.6, 35.0, .42, 8, "topmast", r_top=.17, m=PAINT)
    for z, half in ((28.6, 5.1), (32.4, 2.6)):
        yard(m, -3.6, z, half, 1.5, (1., .55))
    halyards(m, -3.7, 4.9, 28.6, 14.2)
    m.cylinder(-3.6, 0, 34.8, 35.7, .55, 10, "direction finder", m=WHITE)
    m.mast(-3.6, 0, 35.7, 37.2, .055, m=BLACK)
    flagstaff(m, -3.6, 3.55, 28.5, 3.7)
    # Angular funnel, with the satellite aerials on its after shoulders.
    funnel(m, 13.2, 21.0, (-25.3, -14.6, 5.0, 1.7, 1.7), (-24.7, -17.3, 3.2, 1.2, 1.2),
           [(-22.6, 0, 1.15), (-19.5, 0, 1.15)])
    for side in SIDES:
        m.cylinder(-28.6, side*4.3, 13.2, 15.0, 1.15, 10, "dome base", r_top=.95, m=GREY)
        m.sphere(-28.6, side*4.3, 16.2, 1.5, 14)
        m.rod((-31.9, side*5.6, 13.7), (-31.9, side*7.2, 15.4), .48, "decoy tubes", GREY, 8)
        m.rod((-33.1, side*5.6, 13.7), (-33.1, side*7.2, 15.4), .48, "decoy tubes", GREY, 8)
        m.mast(-36.4, side*7.2, 13.3, 19.7, .075, m=BLACK)
    m.cbox(-34.3, 0, 14.0, 5.4, 4.4, 1.3, "roof locker", PAINT)
    m.cbox(-34.3, 0, 14.7, 5.6, 4.6, .14, "locker top", DECK)
    control_cabin(m, -41.4, -3.3, 13.35)
    cell_bank(m, 32.4, 41.0, 3.7, section(.77)[1], 4, 8, 1.15)
    gun(m, 48.1, section(.845)[1], 6.6, .88)
    m.posts = [(26.3, -3.0, 20.1, -7., -15.),
               (-length*.46, 5.9, deck+2.0, 26., 3.5),
               (-43.3, 1.6, 15.3, 176., -13.)]


def plated_mast(m, x, z, top, base=2.7, rake=-2.4):
    """Raked, slab-sided mast with three yards and the ship's ensign."""
    mast = Block(m, z, top, (x-base, x+base, base*.86, .9, .9), (x+rake-.75, x+rake+.65, .62, .25, .25), name="plated mast")
    tall = top-z
    for f, half in ((.36, 6.0), (.60, 4.5), (.83, 2.7)):
        h, xx = z+tall*f, x+rake*f
        yard(m, xx, h, half, 1.7, (1., .62) if f < .7 else (1.,))
        mast.loft(h-.1, h+.12, .16, DECK, "yard step")
    halyards(m, x+rake*.36, 5.8, z+tall*.36, z-3.2)
    m.cbox(x+rake*.5+2.1, 0, z+tall*.46, 1.9, 2.7, .22, "scanner step", DECK)
    m.rod((x+rake*.5+2.7, 0, z+tall*.46), (x+rake*.42+1.1, 0, z+tall*.34), .12, "bracket", GREY, 5)
    m.mast(x+rake*.5+2.3, 0, z+tall*.46, z+tall*.46+.85, .2, m=GREY)
    m.cbox(x+rake*.5+2.3, 0, z+tall*.46+1.05, .42, 3.5, .42, "surface scanner", WHITE)
    m.cylinder(x+rake-.05, 0, top-.05, top+1.2, .72, 12, "beacon", r_top=.66, m=WHITE)
    m.mast(x+rake-.05, 0, top+1.1, top+3.2, .07, m=BLACK)
    for side in SIDES:
        m.cbox(x+rake*.7, side*1.5, z+tall*.69, 1.25, 1.1, 1.15, "receiver", GREY)
    h = z+tall*.60
    flagstaff(m, x+rake*.60, 3.3, h, 3.5)
    return mast


def maya(m, spec):
    """Tall eight-sided bridge block with four angled arrays, a plated raked
    mast, two separated funnels and a long hangar with cells in its roof."""
    length = spec["length_m"]
    section = hull(m, length, 22.2, 6.4, freeboard=5.75, rise=4.5, entry=.51, taper=.24)
    forecastle(m, length, section, breakwater=.873)
    bollards(m, 58.4, 4.4, section(.844)[1])
    bollards(m, -18, 9.6, 5.75)
    deck = 5.8
    low = Block(m, 5.3, 11.4, (4.6, 39.6, 9.9, 3.0, 5.6), (5.0, 38.2, 9.3, 3.0, 5.5))
    low.roof(.05)
    house = Block(m, 11.3, 19.0, (6.4, 35.2, 9.3, 5.0, 6.0), (7.7, 32.5, 8.0, 4.4, 5.5), name="array house")
    for face in (1, 3, 5, 7):
        house.facet(face, 15.1, 4.3 if face in (1, 3) else 3.9, 4.2)
    house.roof(.05)
    for side in SIDES:
        house.louvre(14.6, 14.0, 5.2, 3.0, 6)
        house.shutter(21.6, 16.9, 4.2, 1.7, side, GREY)
        house.door(20.4, 12.55, side)
        for i in range(5):
            x = 14.0+i*2.5
            m.cylinder(x, 9.9, *sorted((side*(low.side(9.9)-.1), side*(low.side(9.9)+.09))), .3, 8, "porthole", "y", m=GLASS)
        low.shutter(30.0, 8.6, 4.4, 2.6, side)
        low.louvre(9.4, 8.7, 4.2, 2.7, 6)
        low.door(25.7, 6.9, side)
        low.door(13.4, 6.9, side)
        life_ring(m, 27.4, side*(low.side(7.2)+.1), 7.2)
        pipe_runs(m, 14.8, 23.4, side*(low.side(7.7)+.1), 7.6, side)
        rails(m, 7.4, 32.4, side*9.05, 11.5)
        raft_rack(m, 9.2, side*8.65, 11.5, 3)
    # Bridge above the arrays, wrapped in glass, with open wings.
    bridge = Block(m, 18.9, 22.5, (13.2, 31.2, 7.3, 1.2, 4.2), (13.4, 30.7, 7.0, 1.2, 4.0), name="bridge")
    bridge.windows(20.15, 21.7, 17.2)
    bridge.loft(21.84, 22.1, .5, DECK, "brow")
    bridge.roof(.3)
    bridge.edge_rails(15.2, 24.6)
    for side in SIDES:
        m.cbox(24.6, side*8.4, 18.98, 5.4, 3.0, .3, "bridge wing", GREY)
        m.box(21.9, 27.3, *sorted((side*9.75, side*9.9)), 19.1, 20.25, "wing screen", PAINT)
        m.cbox(25.6, side*9.0, 19.9, .75, .75, 1.4, "wing pelorus", PAINT)
        bridge.door(15.9, 20.05, side)
        fog_dome(m, 28.2, side*4.9, 22.5, .62, .4)
        m.mast(19.2, side*6.2, 22.4, 27.6, .07, m=BLACK)
        m.cbox(9.9, side*6.1, 19.05, 3.6, 3.4, .3, "dome platform", GREY)
        fog_dome(m, 9.9, side*6.2, 19.15, 1.3, .6)
    director(m, 26.2, 0, 22.45)
    close_in(m, 35.3, 0, 11.5)
    Block(m, 18.9, 23.6, (8.2, 17.0, 4.3, 1.2, 1.2), (8.7, 16.0, 3.5, 1., 1.), name="mast house").roof(.12)
    plated_mast(m, 12.2, 23.5, 38.2, 2.9, -2.7)
    # Two funnels a long way apart, with the boats and tubes between them.
    waist = Block(m, 5.3, 10.5, (-32.4, 6.0, 6.5, .6, .6), (-32.4, 6.0, 6.2, .6, .6), name="waist")
    waist.roof(.45)
    waist.edge_rails(-15.2, -8.6, inset=.1)
    for x in (.2, -23.2):
        funnel(m, 10.4, 21.0, (x-5.9, x+5.7, 5.4, 1.6, 1.6), (x-5.2, x+3.3, 3.6, 1.2, 1.2),
               [(x+dx, y, .98) for dx in (-3.1, .9) for y in (-1.5, 1.5)])
        for side in SIDES:
            waist.louvre(x, 7.9, 4.8, 2.9, 7)
    tube_packs(m, -15.2, 10.6, 7.0, 1.6, 4, 1.3, .46)
    for side in SIDES:
        launch(m, -10.8, side*8.6, 7.7, side)
        waist.door(-17.4, 6.9, side)
        waist.door(-5.4, 6.9, side)
        life_ring(m, -18.8, side*(waist.side(7.2)+.1), 7.2)
        for i in range(3):
            m.rod((-30.2, side*(7.6+i*.32), 6.35+i*.62), (-26.6, side*(7.6+i*.32)+side*.6, 6.35+i*.62), .3, "torpedo tube", GREY, 8)
        m.cbox(-28.4, side*7.9, 6.0, 1.4, 1.6, .7, "tube mounting", DECK)
        raft_rack(m, -3.4, side*7.2, 5.7, 3)
    # Long after house: cells forward, directors on a step, then the hangar.
    hang = Block(m, 5.3, 13.4, (-59.0, -31.6, 9.1, 1.0, 1.3), (-59.0, -32.2, 8.35, 1.0, 1.3), name="hangar")
    hang.roof(.08)
    hang.edge_rails(-57.4, -34.0)
    flight_deck(m, length, -59.0, deck, 19.0, hang, shutter=6.1)
    for side in SIDES:
        hang.louvre(-36.2, 10.8, 4.4, 2.3, 5)
        for x in (-42.2, -46.2, -50.2):
            hang.shutter(x, 9.5, 3.5, 4.0, side)
        hang.door(-38.4, 6.95, side)
        hang.door(-55.6, 6.95, side)
        life_ring(m, -54.0, side*(hang.side(7.2)+.1), 7.2)
        pipe_runs(m, -52.6, -40.4, side*(hang.side(12.3)+.08), 12.1, side)
        m.mast(-55.8, side*7.3, 13.4, 19.6, .075, m=BLACK)
    cell_bank(m, -47.6, -40.4, 3.3, 13.4, 4, 8, .45)
    step = Block(m, 13.3, 16.4, (-38.8, -32.6, 3.4, .8, .8), (-38.4, -33.0, 2.9, .7, .7), name="director step")
    step.roof(.1)
    director(m, -35.6, 0, 16.4, math.pi)
    director(m, -50.8, 0, 13.45, math.pi)
    close_in(m, -55.2, 0, 13.5, -1)
    cell_bank(m, 43.6, 54.0, 4.6, section(.787)[1], 4, 8, .5)
    gun(m, 63.0, section(.871)[1], 7.8, 1.02)
    m.posts = [(32.4, -3.0, 21.7, -7., -15.),
               (-length*.464, 6.4, deck+2.0, 26., 3.5),
               (-60.1, 1.7, 15.4, 176., -13.)]


def horizon(m, spec):
    """A pale dome on a stout tower, two raked funnels with a pole mast
    between them, a black search array aft and three small guns."""
    length = spec["length_m"]
    section = hull(m, length, 20.3, 5.4, freeboard=6.45, rise=3.5, entry=.52, taper=.17,
                   flush=[(-46.0, 26.0)])
    forecastle(m, length, section, breakwater=.872)
    bollards(m, 58.6, 3.4, section(.883)[1])
    deck = 6.36
    fore = Block(m, 5.7, 13.6, (-.6, 31.4, 9.92, .4, 4.6), (-.6, 29.2, 8.8, .4, 4.4))
    aft = Block(m, 5.7, 13.6, (-45.6, -13.4, 9.92, 1.3, .4), (-45.6, -13.4, 8.8, 1.3, .4), name="hangar")
    Block(m, 5.7, 11.3, (-14.2, .2, 5.4, .1, .1), name="boat bay")
    over = Block(m, 11.2, 13.6, (-13.8, -.2, 9.14, .1, .1), (-13.8, -.2, 8.8, .1, .1), name="bay roof")
    for block in (fore, aft, over):
        block.roof(.02)
    flight_deck(m, length, -45.6, deck, 17.9, aft)
    for side in SIDES:
        launch(m, -7.0, side*7.3, 7.9, side)
        m.cbox(-7.0, side*8.05, deck+.03, 13.2, 3.5, .16, "bay deck", DECK)
        fore.shutter(5.2, 8.9, 5.6, 3.0, side)
        fore.shutter(5.2, 11.9, 5.4, 1.5, side, slats=4)
        fore.shutter(16.4, 8.6, 4.2, 2.4, side, GREY)
        aft.shutter(-20.2, 8.8, 4.8, 2.8, side, GREY)
        for x in (-19.6, -25.2, -30.8):
            aft.shutter(x, 11.7, 4.5, 1.6, side, slats=4)
        aft.shutter(-37.6, 9.3, 5.4, 3.3, side)
        fore.door(22.0, 7.6, side)
        aft.door(-26.6, 7.6, side)
        aft.door(-42.6, 7.6, side)
        life_ring(m, 20.4, side*(fore.side(7.9)+.1), 7.9)
        life_ring(m, -28.2, side*(aft.side(7.9)+.1), 7.9)
        pipe_runs(m, -34.0, -24.0, side*(aft.side(10.2)+.08), 10.1, side)
        for i in range(6):
            x = 11.0+i*2.2
            m.cylinder(x, 11.8, *sorted((side*(fore.side(11.8)-.1), side*(fore.side(11.8)+.09))),
                       .28, 8, "porthole", "y", m=GLASS)
        rails(m, -44.2, -14.4, side*8.5, 13.7)
        rails(m, -13.0, 6.0, side*8.5, 13.7)
    # Bridge with a flat glazed face and short closed wings.
    house = Block(m, 13.5, 19.8, (6.6, 28.4, 8.7, .7, 3.5), (7.4, 26.2, 7.45, .7, 3.3), name="bridge house")
    house.windows(16.75, 18.45, 17.4, 1.5)
    house.loft(18.62, 18.9, .4, DECK, "brow")
    house.loft(16.22, 16.42, .1, DECK, "sill")
    house.roof()
    house.edge_rails(8.4, 21.8)
    for side in SIDES:
        house.louvre(11.0, 15.8, 4.6, 2.3, 5)
        house.door(14.9, 14.8, side)
        m.cbox(16.0, side*8.75, 16.2, 3.2, 1.8, .28, "bridge wing", GREY)
        rails(m, 14.6, 17.6, side*9.55, 16.34)
        m.cbox(17.0, side*9.0, 16.95, .7, .7, 1.25, "wing pelorus", PAINT)
        fog_dome(m, 23.4, side*5.4, 19.85, .62, .45)
        m.mast(20.4, side*6.4, 19.8, 25.2, .07, m=BLACK)
        light_gun(m, 3.0, side*7.6, 13.65, side)
        # A gunnery director stands on each shoulder of the bridge roof.
        m.cylinder(18.6, side*4.7, 19.8, 21.1, .6, 10, "director base", r_top=.48, m=GREY)
        m.cbox(18.7, side*4.7, 21.7, 1.3, 1.7, 1.15, "director", PAINT)
        m.cylinder(side*4.7, 21.8, 19.3, 19.8, .42, 12, "dish", "x", r_top=.66, m=WHITE)
    # Two-stage tower: a square shoulder, then a short neck under the dome.
    base = Block(m, 19.7, 25.4, (6.8, 17.0, 5.0, 1.2, 1.2), (8.0, 15.3, 3.7, 1., 1.), name="tower base")
    base.roof(.14)
    base.louvre(11.7, 22.0, 3.7, 2.0, 5)
    neck = Block(m, 25.3, 31.6, (8.6, 14.8, 3.1, 1., 1.), (9.6, 13.8, 2.1, .8, .8), name="tower neck")
    neck.loft(28.2, 28.36, .08, DECK, "tower seam")
    for side in SIDES:
        neck.shutter(11.7, 29.9, 1.7, 1.5, side, GREY)
        m.cbox(11.7, side*4.1, 27.0, 2.0, 2.4, .26, "aerial shelf", GREY)
        m.cbox(11.7, side*4.6, 27.8, 1.3, 1.2, 1.4, "receiver", GREY)
        rails(m, 8.6, 14.6, side*3.6, 25.5)
    m.cbox(15.5, 0, 26.7, 1.6, 3.1, .24, "scanner step", DECK)
    m.mast(15.8, 0, 26.7, 27.5, .19, m=GREY)
    m.cbox(15.8, 0, 27.7, .36, 2.9, .34, "navigation scanner", WHITE)
    m.cylinder(11.7, 0, 31.5, 32.3, 2.7, 18, "dome collar", r_top=2.85, m=DECK)
    m.sphere(11.7, 0, 34.0, 3.0, 22, name="radar dome")
    m.mast(11.7, 0, 36.9, 38.0, .07, m=BLACK)
    # The funnels rake aft on either side of the pole mast.
    funnel(m, 13.5, 21.2, (-6.6, 3.0, 3.8, 1.2, 1.2), (-7.4, -.6, 2.6, .9, .9), [(-5.4, 0, .95), (-2.7, 0, .95)])
    funnel(m, 13.5, 21.2, (-26.0, -15.4, 4.4, 1.3, 1.3), (-26.8, -18.9, 3.0, 1., 1.),
           [(-24.6, 0, 1.05), (-21.3, 0, 1.05)])
    Block(m, 13.5, 17.0, (-13.9, -9.3, 2.1, .5, .5), (-13.2, -10.0, 1.4, .4, .4), name="mast house")
    m.cylinder(-11.6, 0, 16.9, 34.6, .72, 10, "main mast", r_top=.26, m=PAINT)
    for z, half in ((24.2, 4.9), (28.4, 3.8), (31.8, 2.2)):
        yard(m, -11.6, z, half, 1.7, (1., .6))
    halyards(m, -11.7, 4.7, 24.2, 14.1)
    m.cylinder(-11.6, 0, 34.5, 35.5, .62, 10, "direction finder", m=WHITE)
    m.mast(-11.6, 0, 35.5, 37.2, .06, m=BLACK)
    m.rod((-12.8, 3.2, 24.2), (-11.6, 3.2, 24.2), .08, "staff arm", GREY, 5)
    flagstaff(m, -12.8, 3.2, 24.1, 3.8)
    # Long launch boxes fire outboard from between the mast and after funnel.
    for side in SIDES:
        for i in range(2):
            x = -9.0+i*1.7
            m.rod((x, side*2.7, 14.4), (x, side*7.4, 15.9), .72, "launch box", GREY, 4)
            m.rod((x, side*7.4, 15.9), (x, side*7.62, 15.97), .66, "box cover", DECK, 4)
        m.cbox(-8.15, side*5.0, 14.0, 3.6, 3.2, .7, "box cradle", DECK)
        m.cylinder(-30.0, side*5.7, 13.6, 15.0, .95, 10, "dome base", r_top=.8, m=GREY)
        m.sphere(-30.0, side*5.7, 16.0, 1.25, 14)
        m.rod((3.4, side*4.6, 14.1), (3.4, side*6.2, 15.9), .48, "decoy tubes", GREY, 8)
    # Search array over the after house, then the third gun on the hangar.
    plinth = Block(m, 13.5, 19.0, (-35.2, -27.0, 4.0, 1., 1.), (-34.0, -28.4, 2.7, .8, .8), name="array house")
    plinth.roof(.12)
    plinth.louvre(-31.1, 15.8, 3.6, 1.6, 4)
    search_radar(m, -31.2, 20.7, 8.4, 4.3, math.radians(-28))
    gun(m, -39.4, 13.75, 6.4, .82, .09, aft=True)
    control_cabin(m, -44.9, 5.4, 13.65)
    for side in SIDES:
        m.mast(-37.0, side*7.4, 13.6, 20.0, .075, m=BLACK)
        # The forward pair stand abreast on a step at the foot of the bridge.
        z = section(.735)[1]
        m.cylinder(35.9, side*4.45, z-.6, z+.75, 2.5, 12, "gun step", m=PAINT)
        gun(m, 35.9, z+.72, 6.4, .82, y=side*4.45)
    cell_bank(m, 41.9, 51.3, 3.5, section(.805)[1], 6, 8, .95)
    m.posts = [(28.4, -3.0, 20.5, -7., -15.),
               (-length*.461, 6.0, deck+2.0, 26., 3.5),
               (-46.7, 1.7, 15.6, 176., -13.)]


def akizuki(m, spec):
    """Arrays split between a storey over the bridge and a tall block on the
    hangar, with a plated mast and two slab funnels between them."""
    length = spec["length_m"]
    section = hull(m, length, 18.3, 5.4, freeboard=5.35, rise=4.2, entry=.51, taper=.23)
    forecastle(m, length, section, breakwater=.872)
    bollards(m, 54.0, 3.4, section(.858)[1])
    bollards(m, -10.5, 7.9, 5.35)
    deck = 5.45
    low = Block(m, 4.9, 11.0, (3.6, 33.2, 8.45, .8, 4.0), (3.6, 31.6, 7.85, .8, 3.9))
    low.roof(.05)
    house = Block(m, 10.9, 16.6, (6.2, 29.8, 7.8, .8, 3.8), (6.6, 28.2, 7.1, .8, 3.6), name="bridge house")
    house.windows(13.9, 15.4, 17.4)
    house.loft(15.55, 15.82, .42, DECK, "brow")
    house.loft(13.4, 13.58, .1, DECK, "sill")
    house.roof()
    house.edge_rails(8.0, 23.4)
    # Above the bridge the front corners are cut back wide for the arrays.
    # Each has a small round-cornered panel beside the large one.
    upper = Block(m, 16.5, 21.4, (9.6, 26.0, 6.6, .9, 5.3), (10.2, 24.6, 5.7, .9, 4.7), name="array storey")
    for face in (1, 3):
        inner = 1.0 if face == 1 else -1.0
        upper.facet(face, 18.95, 3.5, 3.5, .2, -inner*.95)
        upper.facet(face, 18.95, 1.35, 1.35, .3, inner*1.85)
    upper.roof(.1)
    upper.edge_rails(11.6, 19.2)
    for side in SIDES:
        low.shutter(25.6, 8.2, 4.2, 2.5, side)
        low.louvre(8.4, 8.4, 4.4, 2.8, 6)
        low.shutter(14.8, 7.6, 4.0, 3.0, side, GREY)
        low.door(20.8, 6.45, side)
        low.door(10.6, 6.45, side)
        life_ring(m, 22.4, side*(low.side(6.8)+.1), 6.8)
        for i in range(6):
            x = 11.6+i*2.3
            m.cylinder(x, 10.0, *sorted((side*(low.side(10)-.1), side*(low.side(10)+.09))), .28, 8, "porthole", "y", m=GLASS)
        rails(m, 4.8, 27.4, side*7.6, 11.1)
        raft_rack(m, 7.4, side*8.3, 11.0, 3)
        house.door(9.0, 12.1, side)
        house.louvre(12.4, 14.4, 3.5, 2.0, 5)
        m.cbox(22.8, side*8.0, 13.3, 4.6, 2.4, .28, "bridge wing", GREY)
        m.box(20.5, 25.1, *sorted((side*9.08, side*9.22)), 13.4, 14.5, "wing screen", PAINT)
        m.cbox(23.8, side*8.5, 14.1, .7, .7, 1.3, "wing pelorus", PAINT)
        fog_dome(m, 21.2, side*4.0, 21.45, .6, .4)
        m.mast(16.6, side*5.0, 21.4, 26.8, .07, m=BLACK)
        m.cbox(8.0, side*5.6, 16.75, 3.0, 2.8, .28, "dome platform", GREY)
        fog_dome(m, 8.0, side*5.7, 16.85, 1.05, .55)
    close_in(m, 30.3, 0, 11.1)
    Block(m, 16.5, 21.6, (4.7, 9.8, 3.4, .9, .5), (5.2, 9.8, 3.0, .8, .5), name="mast house").roof(.1)
    plated_mast(m, 9.0, 21.4, 34.6, 2.5, -2.3)
    waist = Block(m, 4.9, 9.8, (-29.4, 4.0, 5.6, .5, .5), (-29.4, 4.0, 5.3, .5, .5), name="waist")
    waist.roof(.45)
    waist.edge_rails(-14.4, -9.4, inset=.1)
    funnel(m, 9.7, 19.3, (-6.6, 2.8, 4.7, 1.3, 1.3), (-6.0, .6, 3.2, 1., 1.),
           [(-4.3, -1.2, .95), (-4.3, 1.2, .95), (-1.0, 0, 1.05)])
    funnel(m, 9.7, 18.9, (-26.6, -17.4, 4.7, 1.3, 1.3), (-26.0, -19.4, 3.2, 1., 1.),
           [(-24.2, -1.2, .95), (-24.2, 1.2, .95), (-21.0, 0, 1.05)])
    tube_packs(m, -14.6, 9.9, 6.4, 1.5, 4, 1.25, .44)
    for side in SIDES:
        launch(m, -12.4, side*7.0, 7.1, side)
        for x in (-2.2, -22.4):
            waist.louvre(x, 7.3, 4.6, 2.6, 7)
        waist.door(1.6, 6.45, side)
        waist.door(-17.9, 6.45, side)
        life_ring(m, -6.9, side*(waist.side(6.8)+.1), 6.8)
        for i in range(3):
            m.rod((-28.0, side*(6.5+i*.3), 5.95+i*.6), (-24.5, side*(6.5+i*.3)+side*.55, 5.95+i*.6), .28, "torpedo tube", GREY, 8)
        m.cbox(-26.2, side*6.8, 5.6, 1.3, 1.5, .65, "tube mounting", DECK)
        raft_rack(m, -5.6, side*6.3, 5.3, 3)
    # Hangar, with the after pair of arrays on a wall-like block above it.
    hang = Block(m, 4.9, 12.3, (-51.2, -28.4, 7.9, .9, .9), (-51.2, -28.9, 7.25, .9, .9), name="hangar")
    hang.roof(.08)
    hang.edge_rails(-49.8, -41.2)
    flight_deck(m, length, -51.2, deck, 16.2, hang, shutter=6.0)
    block = Block(m, 12.2, 18.2, (-41.0, -29.4, 6.8, 4.9, .9), (-40.0, -29.8, 5.8, 4.3, .8), name="after array block")
    for face in (5, 7):
        inner = 1.0 if face == 5 else -1.0
        block.facet(face, 15.4, 3.4, 3.4, .2, -inner*.9)
        block.facet(face, 15.4, 1.3, 1.3, .3, inner*1.75)
    block.roof(.1)
    block.edge_rails(-35.0, -30.8)
    for side in SIDES:
        block.louvre(-32.4, 15.0, 3.4, 2.6, 6)
        hang.louvre(-32.6, 9.7, 4.2, 2.3, 5)
        for x in (-38.4, -42.4):
            hang.shutter(x, 8.7, 3.5, 3.7, side)
        hang.door(-35.8, 6.55, side)
        hang.door(-48.2, 6.55, side)
        life_ring(m, -46.4, side*(hang.side(6.9)+.1), 6.9)
        pipe_runs(m, -45.4, -36.2, side*(hang.side(11.3)+.08), 11.1, side)
        m.mast(-33.4, side*4.9, 18.2, 23.8, .075, m=BLACK)
        fog_dome(m, -31.6, side*3.4, 18.25, .95, .55)
    m.cbox(-35.6, 0, 18.75, 3.2, 3.4, 1.0, "roof locker", PAINT)
    close_in(m, -46.4, 0, 12.4, -1)
    control_cabin(m, -50.5, 4.2, 12.35)
    cell_bank(m, 37.4, 46.4, 3.5, section(.777)[1], 4, 8, .5)
    gun(m, 53.2, section(.852)[1], 7.8, .98)
    m.posts = [(29.9, -4.8, 15.1, -8., -14.),
               (-length*.463, 5.5, deck+2.0, 26., 3.5),
               (-52.3, 1.6, 14.4, 176., -13.)]


def covered_boat(m, x, y, z, side):
    """Orange enclosed lifeboat under a pair of gravity davits."""
    m.ellipsoid(x, y, z, 4.7, 1.55, 1.25, 14, 6, "lifeboat", "rescue_orange")
    m.ellipsoid(x-.2, y, z+.62, 3.7, 1.36, 1.15, 14, 6, "canopy", "rescue_orange")
    m.cbox(x-2.0, y, z+1.62, 1.5, 1.5, .75, "steering position", GLASS)
    m.cbox(x, y+side*1.42, z+.12, 8.2, .18, .2, "rubbing strake", BLACK)
    for dx in (-3.0, 3.0):
        foot, knee = (x+dx, y-side*2.1, z-1.8), (x+dx, y-side*1.9, z+2.9)
        tip = (x+dx, y+side*.1, z+3.4)
        m.rod(foot, knee, .24, "davit", PAINT, 6)
        m.rod(knee, tip, .2, "davit", PAINT, 6)
        m.rod(tip, (x+dx, y, z+1.1), .06, "falls", BLACK, 4)


def transfer_rig(m, x, z, tall, hoses):
    """Portal carrying a replenishment station over each side."""
    for side in SIDES:
        y = side*8.3
        Block(m, z-.4, z+tall, (x-1.15, x+1.15, .95, .3, .3), (x-.7, x+.7, .6, .2, .2), y=y, name="kingpost")
        for h in (z+tall*.38, z+tall*.7):
            m.cbox(x, y, h, 3.0, 2.6, .2, "rig platform", DECK)
            rails(m, x-1.4, x+1.4, y+side*1.25, h+.1)
        for i in range(int(tall/1.3)):
            m.cbox(x-1.28+i*.03, y, z+.5+i*1.3, .1, .62, .08, "ladder rung", GREY)
        m.rod((x-5.2, y*.86, z), (x-.5, y, z+tall*.66), .24, "back stay", PAINT, 6)
        m.rod((x, side*2.4, z+tall-.3), (x, y-side*.5, z+tall*.74), .24, "knee brace", PAINT, 6)
        # Outboard arm, with its topping lift and a hose or cargo block.
        tip = (x+.2, side*14.6, z+tall*.84)
        m.rod((x, y, z+tall*.72), tip, .26, "transfer arm", PAINT, 8)
        m.rod((x, y, z+tall), tip, .07, "topping lift", BLACK, 4)
        if hoses:
            for k in (-.55, .55):
                line = [(x+k, side*(8.9+t*5.4), z+tall*(.80-.40*math.sin(math.pi*t)+.01*t)) for t in np.linspace(0, 1, 7)]
                for a, b in zip(line, line[1:]):
                    m.rod(a, b, .17, "fuel hose", "rubber", 5)
            m.cbox(x, side*14.3, z+tall*.8, 1.6, .7, .9, "probe", "marking_yellow")
        else:
            m.rod(tip, (tip[0], tip[1], z+tall*.55), .05, "cargo fall", BLACK, 4)
            m.cbox(tip[0], tip[1], z+tall*.53, .7, .6, .9, "cargo block", "marking_yellow")
    m.cbox(x, 0, z+tall, 1.5, 17.6, 1.25, "rig bridge", PAINT)
    m.cbox(x, 0, z+tall+.7, 1.7, 17.8, .16, "bridge walk", DECK)
    m.mast(x, 0, z+tall+.7, z+tall+4.2, .13, 2.2, m=GREY)
    winches = Block(m, z-.4, z+3.3, (x-3.7, x+3.2, 4.4, .6, .6), (x-3.5, x+3.0, 4.1, .6, .6), name="winch house")
    winches.roof(.1)
    winches.louvre(x, z+1.7, 3.0, 1.5, 4)
    winches.edge_rails(x-2.6, x+2.2)


def deck_crane(m, x, y, z, reach):
    """Slewing pedestal crane stowed with its jib forward."""
    m.cylinder(x, y, z-.4, z+7.0, 1.35, 14, "crane pedestal", r_top=1.15, m=PAINT)
    m.cylinder(x, y, z+6.9, z+7.4, 1.65, 14, "slew ring", m=DECK)
    m.cbox(x-.6, y, z+8.7, 3.5, 2.5, 2.6, "crane house", PAINT)
    m.cbox(x+1.3, y+1.0, z+8.9, 1.3, 1.1, 1.6, "crane cab", GLASS)
    tip = np.array((x+reach, y, z+7.6))
    for side in SIDES:
        heel = np.array((x+.8, y+side*.85, z+8.2))
        end = tip+(0, side*.3, 0)
        m.rod(heel, end, .17, "jib", "marking_yellow", 6)
        for i in range(8):
            a, b = i/8, (i+1)/8
            m.rod(heel+(end-heel)*a, (heel+(end-heel)*b)*(1, -1, 1)+(0, 2*y, 0), .07, "jib lacing", "marking_yellow", 4)
    m.rod((x-1.2, y, z+10.0), (x-.4, y, z+12.6), .16, "gantry", PAINT, 6)
    m.rod((x-.4, y, z+12.6), tip, .055, "luffing rope", BLACK, 4)
    m.rod(tip, tip-(0, 0, 3.2), .05, "hoist rope", BLACK, 4)
    m.cbox(*(tip-(0, 0, 3.5)), .6, .5, .8, "hook block", BLACK)


def container(m, x, y, z, finish, open_sides):
    """A twenty-foot box. Only a side clear of its neighbours is ribbed."""
    m.cbox(x, y, z+1.3, 6.06, 2.42, 2.56, "container", finish)
    for i in range(7):
        for side in open_sides:
            m.cbox(x-2.58+i*.86, y+side*1.235, z+1.3, .22, .06, 2.2, "corrugation", finish)
    for dy in (-.6, .6):
        m.cbox(x+3.06, y+dy, z+1.3, .06, .09, 2.2, "door bar", GREY)


def maud(m, spec):
    """Full-bodied support ship: a stern flight deck, tall accommodation aft
    of amidships and transfer rigs over the working deck forward."""
    length = spec["length_m"]
    section = hull(m, length, 25.9, 7.4, freeboard=9.1, rise=4.3, entry=.63, taper=.10)
    # Fine lines suit an escort. A bulb carries the forefoot of this one.
    m.ellipsoid(79.6, 0, -3.15, 7.4, 1.7, 2.0, 14, 8, "bulb", "antifouling")
    forecastle(m, length, section, (.93, .957), breakwater=.905)
    for side in SIDES:
        # Solid bulwark round the forecastle, standing at the deck edge.
        for i in range(12):
            a, b = .865+i*.0108, .865+(i+1)*.0108
            pts = [(length*(t-.5), side*section(t)[0], section(t)[1]) for t in (a, b)]
            row = [(px, py-side*d, pz+h) for d in (.02, .2) for (px, py, pz) in pts for h in (-.15, 1.35)]
            faces = [(0, 2, 3, 1), (4, 5, 7, 6), (1, 3, 7, 5), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2)]
            m.add("bulwark", row, faces if side < 0 else [f[::-1] for f in faces], PAINT)
    bollards(m, 72, 6.6, section(.893)[1])
    bollards(m, 8, 11.6, 9.1)
    deck = 9.25
    # Hangar for two helicopters across the whole beam.
    hang = Block(m, 8.6, 17.4, (-47.0, -24.0, 12.3, .5, .3), (-47.0, -24.0, 11.9, .5, .3), name="hangar")
    hang.roof(.1)
    hang.edge_rails(-46.0, -25.4)
    flight_deck(m, length, -47.0, deck, 22.6, hang, doors=2)
    for side in SIDES:
        for x in (-43.0, -38.6, -34.2):
            hang.shutter(x, 13.2, 3.7, 4.4, side)
        hang.louvre(-28.2, 13.4, 5.0, 3.4, 7)
        hang.door(-31.8, 10.4, side)
        pipe_runs(m, -45.0, -27.4, side*(hang.side(16.2)+.08), 16.0, side)
        light_gun(m, -44.6, side*10.2, 17.5, side)
        m.mast(-41.5, side*8.8, 17.4, 24.2, .08, m=BLACK)
        fog_dome(m, -36.5, side*8.4, 17.45, 1.35, .8)
    control_cabin(m, -46.2, 0, 17.45)
    # A narrow boat deck lies below the full-beam accommodation decks.
    lower = Block(m, 8.6, 15.4, (-24.4, 4.6, 9.4, .3, 1.6), (-24.4, 4.3, 9.4, .3, 1.6), name="boat deck house")
    house = Block(m, 15.2, 21.6, (-24.2, 5.0, 12.4, .3, 2.2), (-23.8, 4.0, 12.1, .3, 2.1), name="accommodation")
    house.roof(.1)
    house.loft(15.2, 15.42, .16, DECK, "deck edge")
    house.loft(18.3, 18.46, .1, DECK, "deck edge")
    house.edge_rails(-22.8, 1.4)
    for side in SIDES:
        covered_boat(m, -16.0, side*11.6, 11.9, side)
        launch(m, -5.0, side*11.0, 11.1, side)
        for x in (-22.6, -10.6, .6):
            m.cbox(x, side*11.9, 12.2, .55, .7, 6.4, "deck pillar", PAINT)
        lower.door(-9.4, 10.3, side)
        lower.door(2.4, 10.3, side)
        for z in (16.9, 20.0):
            for i in range(12):
                x = -21.6+i*2.05
                m.cylinder(x, z, *sorted((side*(house.side(z)-.1), side*(house.side(z)+.09))), .34, 6, "cabin port", "y", m=GLASS)
    for z in (16.9, 20.0):
        for y in np.linspace(-8.4, 8.4, 7):
            front = house.at(z)[1]
            m.cbox(front+.04, y, z, .12, 1.05, .85, "cabin window", GLASS)
    # Bridge the full width of the ship, on a set-back storey.
    storey = Block(m, 21.5, 24.8, (-17.6, 2.6, 10.6, .8, 1.6), (-17.3, 2.0, 10.4, .8, 1.6), name="bridge storey")
    storey.roof(.1)
    for side in SIDES:
        storey.door(-14.8, 22.8, side)
        storey.louvre(-10.2, 23.1, 4.2, 1.8, 5)
        rails(m, -16.4, -8.4, side*10.0, 24.9)
        m.rod((-3.4, side*9.9, 21.8), (-3.4, side*12.9, 24.8), .2, "wing strut", PAINT, 6)
    bridge = Block(m, 24.7, 28.3, (-8.0, 3.4, 13.5, .8, 2.0), (-7.8, 3.9, 13.6, .8, 2.0), name="bridge")
    bridge.windows(25.9, 27.4, -5.2, 1.6)
    bridge.loft(27.55, 27.82, .5, DECK, "brow")
    bridge.roof(.3)
    bridge.edge_rails(-6.6, 1.0)
    for y in np.linspace(-9.6, 9.6, 7):
        m.cbox(-7.98, y, 26.6, .14, 1.4, .95, "after window", GLASS)
    # Raked slab mast on the bridge roof, with the funnel well abaft it.
    mast = Block(m, 28.2, 38.2, (-5.0, -.2, 1.9, .5, .5), (-5.1, -3.3, .7, .25, .25), name="mast")
    for z, half in ((31.6, 5.2), (34.6, 3.7), (37.3, 2.0)):
        yard(m, -4.2, z, half, 1.5, (1., .6))
        mast.loft(z-.1, z+.1, .14, DECK, "yard step")
    halyards(m, -4.3, 5.0, 31.6, 28.5)
    for z, x in ((32.9, -1.4), (35.8, -2.4)):
        m.cbox(x-.6, 0, z, 2.0, 1.6, .2, "scanner step", DECK)
        m.mast(x, 0, z, z+.75, .16, m=GREY)
        m.cbox(x, 0, z+.95, .36, 3.4, .36, "navigation scanner", "radome")
    m.mast(-4.2, 0, 38.1, 41.4, .09, m=BLACK)
    flagstaff(m, -4.2, 3.0, 34.5, 3.6)
    for side in SIDES:
        fog_dome(m, -.4, side*8.6, 28.4, 1.15, .7)
        m.mast(-6.8, side*10.8, 28.3, 34.4, .075, m=BLACK)
        light_gun(m, 1.8, side*11.2, 28.35, side)
    funnel(m, 17.3, 31.0, (-30.2, -20.6, 4.7, 1.3, 1.3), (-30.6, -23.2, 3.3, 1., 1.),
           [(-28.8, -1.3, .95), (-28.8, 1.3, .95), (-25.4, -1.1, .8), (-25.4, 1.1, .8)])
    # Working deck: rigs, pipes and manifolds, then the crane and cargo.
    z = 9.1
    transfer_rig(m, 15.6, z, 18.6, True)
    transfer_rig(m, 33.4, z, 18.6, False)
    for y in (-6.4, -5.7, 5.7, 6.4):
        m.cylinder(y, z+.75, 6.0, 45.0, .24, 8, "cargo pipe", "x", m=GREY)
    for x in np.arange(8.0, 45.0, 5.2):
        for side in SIDES:
            m.cbox(x, side*6.05, z+.32, .3, 1.5, .7, "pipe saddle", DECK)
    for x in (22.0, 25.4, 28.8):
        for side in SIDES:
            m.cylinder(x, side*2.6, z-.2, z+.85, 1.0, 12, "tank hatch", m=GREY)
            m.cylinder(x, side*2.6, z+.8, z+.95, 1.1, 12, "hatch lid", m=DECK)
            m.cylinder(x, side*9.7, z, z+1.7, .17, 6, "vent", m=PAINT)
            m.sphere(x, side*9.7, z+1.75, .32, 8, PAINT, "vent head")
    for side in SIDES:
        m.cbox(24.6, side*10.6, z+1.1, 4.6, .6, .3, "manifold", GREY)
        for i in range(4):
            m.cylinder(23.0+i*1.1, z+1.1, *sorted((side*10.7, side*11.5)), .24, 8, "coupling", "y", m="hazard_red")
        # Vehicle door in the ship's side, outlined against the plating.
        lean = math.atan2(.41, 3.63)
        for grow, out, finish in ((.3, .02, DECK), (0., .08, PAINT)):
            part = m.cbox(38.0, side*12.62, 6.2, 6.8+grow, .14, 3.9+grow, "side ramp", finish)
            part.rotate((1, 0, 0), -side*lean, (38.0, side*12.62, 6.2)).translate((0, side*out, 0))
    deck_crane(m, 43.2, -3.4, section(.736)[1], 21.5)
    colours = ("merchant_blue", GREY, "hull_red", "working_green")
    for i in range(3):
        for j, y in enumerate((-5.4, -2.7, 0, 2.7, 5.4)):
            x = 51.0+i*6.5
            base = section(x/length+.5)[1]
            for tier in range(2 if (i+j) % 3 == 0 and j != 1 else 1):
                clear = SIDES if tier else {0: (-1,), 4: (1,)}.get(j, ())
                container(m, x, y, base+tier*2.62, colours[(i*2+j+tier) % 4], clear)
    m.posts = [(5.6, -4.8, 26.6, -6., -12.),
               (-length*.468, 7.6, deck+2.0, 24., 3.5),
               (-48.3, 0, 18.4, 178., -13.)]


BUILDERS = {
    "rn_ddg_type45": type45,
    "fra_ffg_fremm": fremm,
    "jmsdf_ddg_maya": maya,
    "ita_ddg_horizon": horizon,
    "jmsdf_dd_akizuki": akizuki,
    "rnon_aux_maud": maud,
}

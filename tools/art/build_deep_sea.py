"""Original science and rescue models. Bow along +X and port along +Y."""
import math

import numpy as np

from artkit import split_hull_materials
from build_escorts import (BLACK, DECK, GLASS, GREY, PAINT, SIDES, WHITE,
                           bollards, grating, hatch, life_ring, octagon,
                           passage, pipe_runs, signal_mast, wheelhouse)
from build_fleet_hulls import guard, shell, staff
from build_lifeline_ships import rails, round_top
from build_livery import stencil
from build_maritime import BLUE, ORANGE, YELLOW
from build_support_ships import lifeboat

METAL = "titanium"
DARK = "submarine_coating"


def port(m, position, axis, radius):
    """Machine a shallow glass dome into three concentric rings."""
    p = np.array(position, float)
    n = np.array(axis, float)
    n *= radius / np.linalg.norm(n)
    for a, b, ratio, finish in [(-.53, .11, 1.31, BLACK), (.08, .21, 1.17, METAL),
                                 (.18, .25, .97, GLASS)]:
        m.rod(p+n*a, p+n*b, radius*ratio, "viewport", finish, 20)


def drive(m, y, z, x, r):
    """A hollow annulus with a recessed centre. No coplanar end caps."""
    verts, faces = [], []
    n = 32
    for i in range(n):
        t = math.tau*i/n
        for a, scale in [(-.47, .91), (-.37, 1.), (.39, 1.), (.5, .91), (.47, .85), (-.4, .85)]:
            verts.append((x+a*r, y+r*math.cos(t)*scale, z+r*math.sin(t)*scale))
        for j in range(6):
            a = i*6
            b = ((i+1) % n)*6
            k = (j+1) % 6
            faces.append((a+j, b+j, b+k, a+k))
    m.add("shroud", verts, faces, METAL, smooth=32)
    m.cylinder(y, z, x-.48*r, x+.57*r, .24*r, 14, "hub", "x", .29*r, DARK)
    m.ellipsoid(x-.45*r, y, z, .24*r, .245*r, .245*r, 10, 5, "cap", GREY)
    for i in range(5):
        part = m.cbox(0, .52*r, 0, .095*r, .68*r, .23*r, "vane", "bronze")
        part.rotate((0, 1, 0), .56)
        part.rotate((1, 0, 0), math.tau*i/5)
        part.translate((x, y, z))


def basket(m):
    """Open grating, two sample tubes and one folded instrument case."""
    floor, lip = -1.12, -.72
    m.cbox(2.8, 0, floor, 1.32, 1.56, .089, "tray", METAL)
    for z in [floor, lip]:
        for side in SIDES:
            m.cbox(2.8, .77*side, z, 1.32, .042, .055, "rim", YELLOW)
            m.cbox(2.8+.64*side, 0, z, .05, 1.56, .055, "rim", YELLOW)
    for side in SIDES:
        for i in range(8):
            m.cbox(2.16+i*.182, side*.77, -.92, .022, .022, .4, "stave", PAINT)
        for i in range(9):
            m.cbox(2.8+side*.64, -.77+.192*i, -.92, .022, .022, .4, "stave", PAINT)
    for y in [-.51, -.22]:
        m.cylinder(2.74, y, -1.09, -.54, .116, 12, "sample tube", m=GREY)
        m.cylinder(2.74, y, -.61, -.54, .127, 12, "cap", m=ORANGE)
    m.cbox(2.87, .34, -.91, .68, .54, .36, "case", DECK)
    m.cbox(2.87, .34, -.746, .68, .54, .057, "lid", YELLOW)


def alvin(m, _spec):
    """White flotation fairing with projecting viewports and a red-orange sail."""
    m.waterline_z = .73
    m.dive_lamps = [(2.05, 1.22*s, 1.20) for s in SIDES]
    skin = [(-3.15, .23), (-3.10, .48), (-2.88, .79), (-2.53, .93),
            (-2.16, 1.11), (-1.78, 1.19), (.81, 1.29), (1.28, 1.2),
            (1.74, 1.05), (2.09, .84), (2.34, .54), (2.43, .28), (2.46, .085)]
    body = m.revolve(skin, 40, "hull", WHITE)
    body.scale((1, 1, .89))
    body.translate((0, 0, .045))
    drive(m, 0, .01, -3.19, .55)
    for y0 in [-.51, .51]:
        m.rod((-3.2, y0, .01), (-2.68, y0, .01), .065, "strut", METAL)
    m.cylinder(0., .01, -3.19, -3.02, .18, 10, "center", axis="x", m=METAL)
    lettering = [(x, r, .89*r, .045) for x, r in skin]
    # Trim a flat belly and shoulders out of the fairing.
    body.verts[:, 2] = np.clip(body.verts[:, 2], -.84, .98)
    octagon(m, -2.41, 1.82, 1.04, -.96, -.51, .31, name="frame", finish=DARK)
    octagon(m, -1.87, 1.20, .84, .76, 1.09, .26, name="roof", finish=WHITE)
    octagon(m, -.68, .98, .64, 1.07, 2.07, .21, .096, .03, name="sail", finish=ORANGE)
    octagon(m, -.58, .91, .55, 2.05, 2.15, .18, name="cap", finish=ORANGE)
    m.cylinder(.21, 0, 2.15, 2.21, .37, 24, "hatch", m=METAL)
    m.cylinder(.21, 0, 2.21, 2.28, .293, 24, "hatch", m=ORANGE)
    m.cylinder(-1.29, .13, 1.06, 1.99, .042, 10, "whip", m=DARK)
    m.cylinder(-1.29, .13, 1.86, 2.06, .088, 8, "cap", m=ORANGE)
    m.cylinder(-1.11, -.41, 1.07, 2.45, .036, 10, "whip", m=METAL)
    m.cylinder(-1.11, -.41, 2.41, 2.55, .061, 8, "cap", m=WHITE)
    port(m, (2.40, 0, .16), (1, 0, .10), .244)
    basket(m)
    for s in SIDES:
        stencil(m, "ALVIN", lettering, -.33, 1.73, 84., 19., s, BLUE)
        port(m, (1.86, s*.90, .27), (.53, s*.85, .13), .205)
        port(m, (2.25, s*.56, .096), (.81, s*.48, 0), .161)
        # Cross rails support the lower frame, the tray and two long skids.
        m.cbox(-.09, s*.87, -1.25, 4.98, .143, .12, "skid", DARK)
        m.cbox(1.08, s*.67, -1.11, 2.61, .124, .12, "rail", GREY)
        for x in [-2.13, -.75, .65, 1.75]:
            m.cbox(x, 0, -.967, .149, 1.97, .117, "crossbeam", METAL)
            m.cbox(x, s*.87, -1.10, .129, .128, .224, "foot", METAL)
        # Offset arms, articulated against the basket. Each hand has three fingers.
        shoulder = (1.46, 1.01*s, -.49)
        elbow = (2.36, 1.32*s, .03 + .17*s)
        wrist = (3.02, .91*s, -.37 + .08*s)
        finger = (3.04, .66*s, -.48 + .08*s)
        for a, b, r in [(shoulder, elbow, .091), (elbow, wrist, .076), (wrist, finger, .058)]:
            m.rod(a, b, r, "sample arm", YELLOW if s == 1 else METAL, 12)
            m.ellipsoid(*a, r*1.56, r*1.56, r*1.56, 14, 6, "joint", DARK)
            m.cylinder(a[0], a[2], s*(abs(a[1])+r*1.38), s*(abs(a[1])+r*1.60),
                       r, 12, "joint cap", axis="y", m=METAL)
        for i in [-1, 0, 1]:
            knuckle = (3.04+i*.082, .53*s, finger[2]-.02)
            m.rod(finger, knuckle, .021, "hand", GREY)
            m.rod(knuckle, (3.04+i*.053, .47*s, finger[2]-.094), .024, "hand", METAL)
        # Outboard drives and the utility racks above the shoulders.
        drive(m, s*1.20, .26, -2.48, .365)
        for z in [.096, .42]:
            m.rod((-1.45, s*.96, z), (-2.35, s*1.20, .26), .076, "pylon", PAINT)
        for x in [-1.43, -.42, .62]:
            m.rod((x, .72*s, .49), (x, 1.22*s, 1.2), .042, "stanchion", DARK)
            m.cylinder(x, .98, s*.89, s*1.16, .133, 12, "can", axis="y", m=YELLOW)
            m.cylinder(x, .98, s*1.15, s*1.19, .13, 12, "end", axis="y", m=BLACK)
        m.rod((-1.62, 1.22*s, 1.2), (1.76, 1.22*s, 1.2), .043, "rack", METAL)
        m.rod((.61, 1.22*s, 1.2), (1.65, .86*s, .71), .044, "strut", METAL)
        m.rod((.79, .75*s, .79), (1.75, 1.22*s, 1.2), .043, "strut", DARK)
        for y, z in [(1.22, 1.20), (.93, .817)]:
            m.cylinder(y*s, z, 1.55, 1.99, .151, 16, "work lamp", axis="x", m=BLACK)
            m.cylinder(y*s, z, 1.95, 2.01, .128, 16, "reflector", axis="x", m=WHITE)
            m.cylinder(y*s, z, 2.01, 2.04, .096, 16, "lens", axis="x", m=YELLOW)


def rescue_vehicle(m, _spec):
    """Low skirt, slender dark casing and a pair of bright fairings."""
    m.waterline_z = .87
    m.dive_lamps = [(7.10, .56*s, .65) for s in SIDES]
    outline = [(-6.93, .119), (-6.90, .31), (-6.83, .53), (-6.71, .77),
               (-6.51, .98), (-6.26, 1.17), (-5.84, 1.34), (-5.25, 1.46),
               (-4.56, 1.51), (-3.71, 1.52), (4.98, 1.52), (5.63, 1.49),
               (6.13, 1.38), (6.55, 1.17), (6.90, .89), (7.15, .58),
               (7.28, .34), (7.33, .08)]
    m.revolve(outline[:7], 48, "tail", ORANGE)
    m.revolve(outline[6:13], 48, "hull", DARK)
    m.revolve(outline[12:], 48, "nose", ORANGE)
    drive(m, 0, 0, -6.98, .92)
    m.cylinder(0, 0, -7.02, -6.77, .24, 14, "tail", axis="x", m=BLACK)
    for s in SIDES:
        stencil(m, "US NAVY", [(-3., 1.52, 1.52, 0.), (3., 1.52, 1.52, 0.)],
                .28, 2.67, 83., 16., s, GREY)
    for x, r in [(-5.25, 1.46), (-2.6, 1.52), (3.29, 1.52), (5.63, 1.49)]:
        m.cylinder(0, 0, x-.054, x+.054, r+.022, 48, "collar", axis="x", m=METAL)
    for a in [0, math.pi*.5, math.pi, -math.pi*.5]:
        brace = m.rod((-6.93, 0, .9), (-5.48, 0, 1.38), .087, "brace", DARK)
        brace.rotate((1, 0, 0), a)
    round_top(m, .5, 1.24, 9.2, 1.58, .39, DARK)
    round_top(m, .5, 1.60, 8.86, 1.13, .063, BLACK)
    round_top(m, .69, 1.63, 2.96, 1.29, .54, DARK)
    round_top(m, .69, 2.14, 2.76, 1.21, .18, ORANGE)
    m.cylinder(.86, 0, 2.31, 2.39, .444, 24, "hatch", m=DARK)
    m.cylinder(.86, 0, 2.38, 2.46, .369, 24, "lid", m=METAL)
    for x, z in [(.12, 2.85), (-.37, 3.15)]:
        m.cylinder(x, 0, 2.03, z, .056, 10, "post", m=METAL)
        m.cylinder(x, 0, z-.11, z+.14, .089, 10, "tip", m=ORANGE)
    for x in [-3.10, 4.32]:
        m.cylinder(x, 0, 1.53, 1.74, .34, 24, "cap", m=METAL)
        m.cylinder(x, 0, 1.74, 1.77, .285, 18, "cap", m=ORANGE)
    # A distinct projecting skirt and rails below the casing.
    m.cylinder(.35, 0, -2.12, -1.08, 1.03, 40, "skirt", r_top=.92, m=DARK)
    for z in [-2.13, -1.84, -1.62]:
        m.cylinder(.35, 0, z, z+.091, 1.085, 40, "rim", m=METAL)
    port(m, (7.27, 0, .24), (1., 0, .11), .329)
    for s in SIDES:
        m.cbox(.32, s*.95, -1.83, 9.43, .16, .21, "rail", DARK)
        m.cbox(.32, s*.95, -1.94, 9.52, .193, .056, "runner", METAL)
        for x in [-4.22, -2.5, .27, 3.11, 4.86]:
            m.rod((x, s*.93, -1.85), (x, s*.69, -1.22), .092, "bracket", METAL)
        for x in [-3.8, 4.5]:
            # Recesses with grilles and individual vanes read from broadside.
            for r, y, finish in [(.469, 1.49, METAL), (.417, 1.54, BLACK)]:
                m.cylinder(x, .0, s*1.36, s*y, r, 24, "ring", axis="y", m=finish)
            for i in range(-3, 4):
                m.cbox(x+i*.102, s*1.55, .0, .032, .034, 2*math.sqrt(.166-(i*.102)**2), "bar", GREY)
        for x in [-3.56, -2.43, -1.25, 0., 1.21, 2.46, 3.55]:
            m.rod((x, s*.64, 1.46), (x, s*.64, 1.77), .032, "stanchion", DARK)
        m.rod((-3.56, s*.64, 1.77), (3.55, s*.64, 1.77), .034, "rail", GREY)
        port(m, (6.90, s*.80, .21), (1., s, .14), .258)
        for z in [-.61, .65]:
            m.cylinder(s*.56, z, 6.65, 7.04, .154, 16, "work lamp", axis="x", m=BLACK)
            m.cylinder(s*.56, z, 7.04, 7.09, .131, 16, "lens", axis="x", m=WHITE)



def stern_frame(m, x, floor, width, height, finish):
    """Open truss with a pair of lines running back to the drum."""
    top = floor+height
    for s in SIDES:
        y = s*(width-.63)
        foot = (x, y, floor+.86)
        head = (x-1.5, y*.64, top)
        m.cbox(x, y, floor+.66, 3.2, 2.2, 1.41, "cradle", finish)
        m.cylinder(x, floor+1.34, y-1.17, y+1.17, .83, 14, "trunnion", axis="y", m=DECK)
        m.rod(foot, head, .79, "frame", finish, 8)
        m.rod((x+5.32, y, floor+.21), (x-.8, y*.81, floor+height*.56),
              .38, "strut", METAL, 8)
        m.rod((x+5.38, y, floor+.16), (x+1.74, y*.89, floor+height*.34),
              .50, "sleeve", finish, 8)
        m.cbox(x+5.20, y, floor+.34, 1.9, 1.56, .76, "pad", DECK)
        m.rod((x-1.1, y*.74, top-2.54), (x-1.5, y*.27, top), .45, "knee", finish)
        m.rod(head, (x-1.5, y, top), .69, "beam end", finish, 8)
        m.cylinder(x-1.50, top, s*.32, s*.92, 1.31, 20, "sheave", axis="y", m=METAL)
        m.cylinder(x-1.50, top, s*.93, s*1.10, 1.45, 20, "flange", axis="y", m=finish)
        m.rod((x-1.85, s*.63, top+1.22), (x+8.15, s*.63, floor+1.72), .066, "line", BLACK)
        m.rod((x-2.8, s*.63, top), (x-2.8, .34*s, top-3.16), .079, "fall", BLACK)
        m.cbox(x+8.07, s*1.94, floor+.82, 2.82, .33, 1.64, "drum support", finish)
        m.cylinder(x+8.07, floor+1.30, s*1.40, s*1.75, 1.23, 16, "rim", axis="y", m=finish)
    m.rod((x-1.5, -width, top), (x-1.50, width, top), .82, "crossbar", finish, 8)
    m.cylinder(x+8.07, floor+1.30, -2.13, 2.13, 1.0, 20, "spool", axis="y", m=METAL)
    m.cylinder(x-2.8, top-3.22, -.38, .38, .49, 16, "block", axis="y", m=YELLOW)
    m.cylinder(x-2.8, 0, top-4.64, top-3.47, .13, 10, "swivel", m=DECK)


def deck_crane(m, x, y, z, d, finish):
    """Offset knuckle boom along the rail."""
    m.cylinder(x, y, z-.22, z+1.96, 1.13, 14, "base", m=finish)
    m.cylinder(x, y, z+1.96, z+2.32, 1.21, 14, "turntable", m=DECK)
    octagon(m, x-1.51, x+1.51, 1.12, z+2.31, z+5.13, .44, .27, y=y, finish=finish)
    for side in SIDES:
        m.cbox(x, y+side*.93, z+3.36, 1.63, .34, 1.12, "cab", GLASS)
    elbow = (x+d*3.21, y, z+8.21)
    end = (x+d*10.45, y, z+6.89)
    m.rod((x, y, z+4.68), elbow, .86, "boom", finish, 7)
    m.rod(elbow, end, .63, "forearm", finish, 7)
    m.rod((x+d*.91, y, z+3.11), (x+d*5.73, y, z+7.84), .27, "rod", METAL)
    m.rod((x+d*.91, y, z+3.11), (x+d*3.71, y, z+5.85), .41, "arm", finish)
    m.cylinder(elbow[0], elbow[2], y-.91, y+.91, .72, 14, "pivot", axis="y", m=DECK)
    m.rod(end, (end[0], y, z+4.63), .078, "fall", BLACK)
    m.cylinder(end[0], y, z+4.01, z+4.69, .32, 12, "block", m=YELLOW)


def atlantis(m, spec):
    """Dark blue flared hull, white midships lab and a clear work deck aft."""
    edge = shell(m, spec["length_m"], 16., 5.6, 4.6, 8.2, end=.64, bow=1.18, rake=.054)
    split_hull_materials(m.named("hull")[0], 5.6, paint=BLUE)
    octagon(m, -19.04, 22.82, 6.80, 4.17, 9.72, .77, name="laboratory")
    octagon(m, -19.26, 23., 6.95, 9.57, 9.91, .77, finish=DECK, name="promenade")
    passage(m, -2.14, 21.93, 5.64, 9.91, 13.36)
    passage(m, 3.84, 19.76, 4.95, 13.40, 16.74)
    wheelhouse(m, 15.03, 16.74, 12.26)
    staff(m, 9.41, -3.84, 20.0, 6.41)
    signal_mast(m, 12.18, 19.99, 9.97, True)
    m.posts = [(19.40, -3.87, 18.99, -8., -18.1),
               (-25.32, -4.03, 6.49, -164., 12.), (-18.85, 1.86, 11.77, 174., -5.)]
    # Paired funnels and a broad corrugated door on the stern.
    for s in SIDES:
        y = s*4.42
        octagon(m, -7.80, -2.71, 1.73, 9.87, 20.15, .69, .36, -1.74, y, "funnel", BLUE)
        octagon(m, -9.20, -4.81, 1.41, 20.01, 21.88, .75, .04, -.30, y, "cap", BLACK)
        m.cylinder(-7.14, y, 21.84, 22.51, .81, 12, "outlet", m=DECK)
        grating(m, -5.94, y+s*1.61, 12.08, 3.02, 2.04, s, 5)
        rails(m, -18.66, 22.14, s*6.83, 9.91)
        for x in [-16., -5., 14.]:
            hatch(m, x, 6.81*s, 6.2, s)
            life_ring(m, x+1.78, 6.98*s, 6.63)
        for x in [-11.67, -9.63, 2.28, 4.23, 6.18, 8.13, 10.08, 16.95, 18.9, 20.85]:
            m.cylinder(x, 8.57, s*6.72, s*6.88, .35, 12, "port", axis="y", m=GLASS)
        lifeboat(m, 2.02, s*6.28, 11.44, s, False)
        rails(m, -39.6, -19., s*7.68, 4.62)
        m.cbox(-29.93, s*3.11, 4.67, 20.45, .23, .11, "deck track", METAL)
        pipe_runs(m, -.92, 12.71, 6.84*s, 5.63, s)
        m.dome(6., s*3.84, 15.8, 1.66)
    m.cbox(-19.17, 0, 7., .32, 7.64, 4.87, "frame", DECK)
    for i in range(12):
        m.cbox(-19.39, 0, 4.9+i*.37, .14, 7.12, .322, "door", GREY)
    stern_frame(m, -36.76, 4.60, 6.45, 12.93, PAINT)
    deck_crane(m, -21.15, 5.26, 4.58, -1, BLUE)
    deck_crane(m, -15.82, -5.24, 9.91, -1, PAINT)
    guard(m, edge, 24)
    bollards(m, 28.1, 4.36, 6.54)
    for part in m.parts:
        if part.material == PAINT and part.name != "hull":
            part.material = WHITE



def pigeon(m, spec):
    """Twin bows, a cut-out working well and the two arched crossbeams."""
    for s in SIDES:
        shell(m, spec["length_m"], 8.05, 4.50, 5.04, 6.41, end=.68, bow=1.27,
              rake=.051, offset=(0., 8.68*s), marked=s == 1)
        # The aft deck is open to the sea between the two hulls.
        octagon(m, -37.86, 2.06, 4.06, 4.67, 5.62, .69, y=s*8.68,
                name="well coaming", finish=DECK)
        rails(m, -36.7, -.84, 12.41*s, 5.61)
        rails(m, -35.86, -.64, 4.94*s, 5.61)
        rails(m, .14, 18.37, 12.32*s, 6.16)
        rails(m, 19.11, 28.72, 10.51*s, 6.16)
        for x in [-29.15, -12.35]:
            y = s*7.28
            octagon(m, x-2.54, x+2.54, 1.97, 5.46, 7.94, .45, y=y, name="foundation")
            m.cylinder(x, 7.74, y-2.11, y+2.11, 1.256, 16, "pin", axis="y", m=DECK)
            m.rod((x, y, 7.64), (x+3.11, y, 17.06), 1.06, "davit", PAINT, 8)
            m.rod((x+4.72, y, 5.60), (x+2.41, y, 14.91), .33, "brace", METAL, 8)
            m.rod((x+4.72, y, 5.60), (x+3.42, y, 10.98), .60, "sleeve", GREY, 8)
            m.rod((x, y, 5.67), (x+4.76, y, 6.23), .45, "foot", DECK)
            m.rod((x+2.03, y, 13.72), (x+3.11, y*.51, 17.06), .56, "knee", PAINT)
            m.rod((x+3.11, y, 17.06), (x+3.11, y, 18.75), .059, "tip", BLACK)
            m.cylinder(x+3.11, y, 18.66, 18.89, .19, 8, "cap", m=ORANGE)
            m.rod((x+3.11, s*.8, 16.68), (x+3.11, s*.27, 13.39), .077, "tackle", BLACK)
            m.cylinder(x+3.11, 16.46, s*.39, s*1.04, 1.03, 16, "pulley", axis="y", m=DECK)
            m.rod((x+3.11, y, 17.06), (x-2.61, s*10.96, 7.51), .071, "stay", BLACK)
            m.cylinder(x-2.64, 6.84, s*10.08, s*11.87, 1.29, 14, "drum", axis="y", m=GREY)
        for x in [-21., -4.56]:
            m.cbox(x, s*10.81, 6.47, 3.34, 2.56, 1.71, "locker", PAINT)
            grating(m, x, s*12.09, 6.41, 2.61, 1., s, 3)
            life_ring(m, x, s*12.26, 6.63)
    for x in [-29.15, -12.35]:
        m.cbox(x+3.11, 0, 17.07, 2.23, 16.69, 1.41, "crosshead", PAINT)
        m.cbox(x+3.11, 0, 17.83, 2.37, 16.87, .25, "walkway", DECK)
        m.cylinder(x+3.11, 13.16, -.42, .42, .57, 14, "block", axis="y", m=YELLOW)
        m.cylinder(x+3.11, 0, 12.37, 13.14, .171, 10, "swivel", m=DECK)
        for s in SIDES:
            for i in range(-4, 5):
                m.cbox(x+3.11+s*1.047, i*1.96, 18.41, .11, .11, 1.14, "post", PAINT)
            m.cbox(x+3.11+s*1.047, 0, 18.97, .087, 16., .093, "rail", PAINT)
    bollards(m, -34.7, 8.01, 5.62)
    m.cbox(-.14, 0, 4.91, 1.36, 16.52, 1.96, "cross deck", PAINT)
    octagon(m, -.86, 27.45, 12.53, 4.99, 6.19, 3.31, name="cross deck")
    octagon(m, -.92, 27.55, 12.64, 6.00, 6.28, 3.31, name="deck", finish=DECK)
    octagon(m, .52, 23.34, 9.67, 6.21, 9.96, 1.10)
    octagon(m, .39, 23.55, 9.86, 9.82, 10.09, 1.14, name="eave", finish=DECK)
    passage(m, 7.41, 21.30, 7.22, 10.04, 13.52)
    wheelhouse(m, 17.35, 13.56, 16.0)
    staff(m, 11.84, -5.5, 16.78, 6.49)
    signal_mast(m, 12.41, 16.82, 10.22, True)
    bollards(m, 27.92, 8.45, 6.24)
    for s in SIDES:
        y = 6.38*s
        octagon(m, 2.82, 6.85, 1.42, 10.04, 17.93, .47, .27, -.61, y, "stack")
        octagon(m, 2.45, 5.99, 1.22, 17.74, 19.09, .45, .06, -.11, y, "cap", BLACK)
        m.cylinder(4.26, y, 19.08, 19.68, .69, 12, "outlet", m=DECK)
        grating(m, 4.51, s*7.75, 12.16, 2.31, 1.78, s)
        hatch(m, 5.2, s*9.66, 7.68, s)
        life_ring(m, 7.48, s*9.84, 7.91)
        pipe_runs(m, 9.12, 18.62, 9.78*s, 7.16, s)
        rails(m, 1.92, 21.84, 9.73*s, 10.11)
        for x in [10.2, 12.3, 14.4, 16.5, 18.6, 20.7]:
            m.cylinder(x, 8.58, 9.51*s, 9.77*s, .37, 12, "ports", axis="y", m=GLASS)
        lifeboat(m, 12.82, s*10.96, 7.89, s, False)
        m.dome(22., s*6.88, 10.21, 1.24)
        deck_crane(m, 3.66, s*10.93, 6.24, -1, PAINT)
    m.posts = [(21.81, -5., 15.96, -14., -18.),
               (-34.97, 5.47, 7.47, 19., 12.5), (1.66, -1.77, 11.89, 180., -6.)]


BUILDERS = {
    "us_hov_alvin": alvin,
    "cw90_mystic": rescue_vehicle,
    "us_agor_atlantis": atlantis,
    "cw90_pigeon": pigeon,
}

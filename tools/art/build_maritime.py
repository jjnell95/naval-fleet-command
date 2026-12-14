"""Original Coast Guard, Military Sealift Command and research craft.

The observer looks from the bridge wing, the landing area and the aft
gallery. Keep paths through all three positions clear of the deck meshes.
"""
import math

import numpy as np

from artkit import split_hull_materials
from build_escorts import (BLACK, DECK, GLASS, GREY, PAINT, SIDES, WHITE,
                           aft_deck, bollards, grating, hangar, hatch, life_ring,
                           octagon, passage, pipe_runs, signal_mast, wheelhouse)
from build_fleet_hulls import guard, shell, staff
from build_lifeline_ships import rails, round_top, stack
from build_livery import STENCIL
from build_support_ships import lifeboat, windows

BLUE = "insignia_blue"
ORANGE = "rescue_orange"
YELLOW = "marking_yellow"


def cutter_marks(m, half):
    """Lay stripes along both hull chines. Use the flat midbody for text."""
    for side in SIDES:
        for x, width, paint in [(14., .96, BLUE), (15.8, 6.85, ORANGE)]:
            verts = []
            for z, flare in [(.48, .97), (3.22, 1.0053), (6.92, 1.03)]:
                start = x+.92*z
                verts.extend([(start+offset, side*(half*flare+.048), z) for offset in (0, width)])
            m.add("cutter stripe", verts, [(0, 1, 3, 2)[::-side], (2, 3, 5, 4)[::-side]], paint)
        cell = .26
        for i, char in enumerate("U S COAST GUARD"):
            for stroke in STENCIL[char]:
                def point(cx, cy):
                    z = 4.68+(3-int(cy))*cell
                    y = half*(1.0053+.0247*(z-3.22)/3.78)+.056
                    return (-1.2-side*(i*6+int(cx)-44)*cell, side*y, z)
                pts = [point(x, y) for x, y in zip(stroke[::2], stroke[1::2])]
                for a, b in zip(pts, pts[1:]):
                    m.rod(a, b, .126, "cutter lettering", BLUE, 5)


def legend(m, spec):
    edge = shell(m, spec["length_m"], 16.8, 5.2, 7., 9.5, end=.73, bow=1.18, rake=.046)
    split_hull_materials(m.named("hull")[0], 5.2, paint=WHITE)
    cutter_marks(m, 8.4)
    m.posts = [(24.12, -3.25, 17.74, -5., -12.5),
               (-62.2, -5.8, 9.47, -15.5, 4.7), (-34.9, 6.2, 16.76, 163., -17.3)]
    aft_deck(m, -63.9, -35.2, 7.55, 16.9, -34., 2)
    hangar(m, -34, -13.55, 8.14, 7.55, 7.58, True)
    octagon(m, -14., 24., 7.06, 6.56, 11.12, 1.13, .42)
    passage(m, 4.34, 22.13, 6.1, 11.1, 15.46)
    wheelhouse(m, 20., 15.46, 12.4)
    signal_mast(m, 11.9, 18.7, 12.75)
    staff(m, 14.7, -3.42, 18.72, 8.05)
    octagon(m, -10., -.1, 3.64, 11., 21., 1.72, .85, -3., name="tapered funnel")
    octagon(m, -12.34, -3.78, 3., 20.75, 23.34, 1.62, .19, -.7, finish=BLACK, name="cap")
    for s in SIDES:
        m.cylinder(-9., s*1.32, 23., 23.56, 1.14, 12, "outlet", m=DECK)
        grating(m, -6.6, s*3.33, 15., 4.25, 2.93, s, 6)
        m.dome(-16.5, s*5.32, 15.1, 1.33)
        lifeboat(m, -2., s*5.95, 12.48, s, False)
        rails(m, -32., -13., s*7.8, 15.13)
        rails(m, -13.2, 22.9, s*6.98, 11.13)
        hatch(m, 8., s*6.87, 8.8, s)
        life_ring(m, 6., s*7.1, 9.3)
        pipe_runs(m, 10., 20., s*6.84, 9.3, s)
    m.cbox(28.1, 0, 8.76, 6.97, 6.9, 1.96, "foredeck locker", DECK)
    bollards(m, 41., 5., 8.65)
    guard(m, edge, 33)
    # White topsides and wheelhouse, with darker walkways for contrast.
    for part in m.parts:
        if part.material == PAINT and part.name != "hull":
            part.material = WHITE


def transfer_frame(m, x, width, floor, height, forward):
    """An arch with crosspieces, pairs of curved hoses and a high footway."""
    top = floor+height
    m.cbox(x, 0, floor+6.65, 2.56, width*2, 1.03, "cross member", PAINT)
    m.cbox(x, 0, floor+7.2, 2.83, width*2, .14, "walkway", DECK)
    for side in SIDES:
        y = side*width
        m.cbox(x, y, floor+height*.5, 2.15, 1.85, height, "post", PAINT)
        m.cbox(x, y, top, 3.7, 2.36, .86, "head", DECK)
        m.cbox(x, y, top-.9, 2.21, 1.95, 1.1, "band", YELLOW)
        m.cbox(x, y, top+.5, 3.2, 2.22, .22, "cap", GREY)
        m.rod((x, y, top-2.24), (x+forward*8.3, y, floor+.48), .1, "stay", BLACK)
        m.rod((x, y, floor+9.), (x-forward*5.52, y, floor), .48, "brace", PAINT)
        m.rod((x, y, top-.44), (x, y-side*3.92, top-8.6), .18, "runner", GREY)
        for dx in (-1.1, 1.1):
            def hose(t):
                return (x+dx, y-side*7.9*t, top-1.43-7.5*math.sin(t*math.pi)-6*t)
            foot = (x+dx, y-side*7.9, floor+.11)
            m.rod(foot, hose(1.), .28, "standpipe", GREY, 7)
            m.rod(hose(0.), (x+dx, y, top-.23), .27, "top", GREY, 7)
            for k in range(9):
                m.rod(hose(k/9), hose((k+1)/9), .23, "hose", BLACK, 6)


def sealift(m, spec):
    supply = spec["id"] == "usns_aoe_supply"
    half = spec["length_m"]*.5
    beam = 32.5 if supply else 29.76
    z = 11.6 if supply else 9.9
    edge = shell(m, 2*half, beam, 8.5, z, z+2.28, end=.71, stern=.89, rake=.024)
    pad = z+2.54
    aft = -half+33.
    front = aft+(46. if supply else 31.)
    top = pad+13.4
    wing = front-3.65
    gallery = pad+(7.94 if supply else 3.87)
    m.posts = [(wing+4.14, -5.57, top+2.11, -3., -11.8),
               (-half+1.5, -9.34, pad+1.9, -18., 5.),
               (aft-.76, 4.7, gallery+1.9, 169., -13.)]
    aft_deck(m, -half-.72, aft-.61, pad, 26.2, aft, 2 if supply else 0)
    octagon(m, -half+.22, front, 12.82, z-.69, pad-.48, 1.51)
    if supply:
        hangar(m, aft, aft+20., 11.86, pad, 7.94, True)
        passage(m, aft+19., front, 12.25, pad-.93, pad+4.38)
    else:
        passage(m, aft, front, 11.85, pad-.93, pad+3.87)
        for y in (-4., 4.):
            m.box(aft-.3, aft+.06, y-2.21, y+2.21, pad+.3, pad+2.7, "door", DECK)
    for i in range(3):
        x = front-17.+i*.55
        w = 10.41-i*.65
        level = pad+4.25+3.05*i
        octagon(m, x, front-i*.39, w, level-.62, level+3.12, .72)
        windows(m, x+1., front-i*.39, w, level+1.75, 7)
        octagon(m, x-.61, front+.44-i*.39, w+.55, level+2.82, level+3.1, .82, finish=DECK)
    wheelhouse(m, wing, top, 22.68, True)
    signal_mast(m, wing-5.3, top+3.2, 10.05, True)
    staff(m, wing-6.34, -6.9, top+3.23, 9.2)
    fore = half*.65
    for s in SIDES:
        if supply:
            stack(m, aft+22., s*7.8, pad+4., 11.5, 5.2, 7.8)
            for offset in (0, 2.1):
                grating(m, aft+21.4, s*10.41, pad+8.11+offset, 5.33, 1.74, s, 4)
        else:
            stack(m, aft+8., s*7., pad+3.6, 12.75, 4.06, 5.4)
        lifeboat(m, front-10., s*13., pad+5.25, s, True)
        rails(m, front+1., half*.48, s*(beam*.48), z+.54)
        rails(m, aft+1., front-1., s*12.12, pad+4.39 if supply else pad+3.91)
        m.dome(wing-2.33, s*8.81, top+3.18, 1.4)
        life_ring(m, front-.94, s*11.8, pad+2.1)
        # Long runs form the strong perspective lines in the bridge view.
        for i in range(3):
            y = s*(3.58+1.21*i)
            m.rod((front-.72, y, z+1.67), (fore, y, z+1.67), .44, "pipe", GREY, 8)
            for x in np.arange(front+2.9, fore, 12.):
                m.cylinder(y, z+1.67, x-.17, x+.17, .59, 8, "collar", "x", m=DECK)
                m.cbox(x, y, z+.65, .55, .54, 1.56, "support", PAINT)
        for x in np.arange(front+6., fore-2., 12.):
            m.cylinder(x, s*8.55, z-.38, z+1.9, 1.92, 12, "coaming", m=PAINT)
            m.cylinder(x, s*8.55, z+1.9, z+2.08, 1.82, 12, "hatch", m=DECK)
    m.box(front-.68, fore+1., -1.63, 1.63, z+3.64, z+4.25, "catwalk", DECK)
    for y in (-1.51, 1.51):
        rails(m, front, fore, y, z+4.24)
    for x in np.arange(front+3., fore, 8.6):
        m.cbox(x, 0, z+1.91, .66, 2.2, 4., "foot", PAINT)
    for x in ([-25, 0, 32, 59] if supply else [-24, 12, 44]):
        transfer_frame(m, x, beam*.397, z+.29, 18.8 if x < 0 or x > 40 else 16.8, 1 if x < 30 else -1)
    octagon(m, fore-6.8, fore+6.7, 9.51, z-.54, z+5.69, .94)
    octagon(m, fore-7., fore+7., 9.78, z+5.61, z+5.91, 1.04, finish=DECK)
    windows(m, fore-6.8, fore+6.7, 9.52, z+4., 5)
    signal_mast(m, fore+1.18, z+5.84, 10.72, True)
    guard(m, edge, 36)
    bollards(m, half*.82, 6., z+1.68)


def research(m, spec):
    """Short orange survey boat and the high black sail of the Dolphin."""
    nr1 = spec["id"] == "cw90_nr1"
    length = spec["length_m"]
    r = 1.96 if nr1 else 2.82
    skin, mat = "submarine_coating", "sub_walkway"
    body = [(-.47, .12), (-.44, .26), (-.41, .45), (-.37, .68),
            (-.29, .95), (-.24, .99), (-.21, 1.), (.307, 1.),
            (.365, .99), (.41, .94), (.444, .823), (.469, .663),
            (.486, .49), (.496, .274), (.5, .075)]
    m.revolve([(x*length, b*r) for x, b in body], 48, "hull", skin)
    m.waterline_z = r*.43
    roof = 3.2 if nr1 else 3.5
    walk = ORANGE if nr1 else skin
    rail = 1.43 if nr1 else 1.20
    round_top(m, 1.0, r*.62, length*.806, rail*2.13, roof-r*.62, walk)
    round_top(m, 1.0, roof-.12, length*.736, 1.62, .18, mat)
    sx = .132*length
    sail = 2.62 if nr1 else 5.42
    top = roof+sail
    round_top(m, sx, roof-.26, 6.25 if nr1 else 5.74, 1.77, sail+.26, walk)
    round_top(m, sx, top-.14, 5.5, 1.75, .27, mat)
    m.cylinder(sx+.8, 0, top, top+.23, .55, 22, "hatch rim", m=BLACK)
    m.cylinder(sx+.8, 0, top+.22, top+.28, .45, 22, "hatch", m=GREY)
    m.cylinder(sx-1.06, 0, top-.21, top+2.16, .094, 8, "post", m=BLACK)
    m.cylinder(sx-1.06, 0, top+2., top+2.28, .118, 8, "lamp", m=WHITE)
    for pos in [-.246, -.018, .284]:
        m.cylinder(pos*length, 0, roof, roof+.16, .64, 24, "access", m=mat)
        m.circle(pos*length, 0., roof+.19, .51, .064, "sub_stencil", 24)
        m.cbox(pos*length, 0., roof+.20, .63, .085, .07, "handle", GREY)
    for s in SIDES:
        for dx in (.23, .72, 1.21):
            m.cbox(sx+dx, s*.795, top-.52, .32, .15, .28, "window", GLASS)
        for i in range(5):
            m.cbox(sx-1.35, s*.903, roof+.31+i*.375, .46, .106, .052, "step", GREY)
        for k in range(12):
            x = -11.4+1.15*k
            m.cbox(x, s*rail*.93, .82*roof, .56, .13, .21, "drain", BLACK)
        m.plate([(-.38*length, 0), (-.452*length, 0),
                 (-.46*length, s*r*1.78), (-.422*length, s*r*1.78)],
                -.185, .185, "tail", skin)
        if nr1:
            # A pair of bogies on each side and a small slatted work platform.
            m.cbox(0., s*.93, -2., 24.2, .47, 1.28, "runner", mat)
            for x in (-9.85, 9.85):
                m.cylinder(x, -2.29, s*.73, s*1.31, .892, 24, "wheel", "y", m=BLACK)
                m.cylinder(x, -2.29, s*1.32, s*1.39, .562, 18, "hub", "y", m=GREY)
                m.cylinder(x, -2.29, s*1.37, s*1.45, .183, 12, "centre", "y", m=skin)
            m.rod((12., s*.94, -1.5), (16., s*1.25, -2.74), .094, "rail", YELLOW)
            m.rod((16., s*1.25, -2.74), (18., s*.9, -1.66), .094, "rail", YELLOW)
            for x in (14.02, 15.2, 16.38):
                m.cylinder(x, -1.06, s*1.43, s*1.78, .42, 16, "port", "y", m=GREY)
                m.cylinder(x, -1.06, s*1.76, s*1.83, .316, 16, "glass", "y", m=GLASS)
        else:
            m.plate([(.294*length, 0), (.332*length, 0), (.32*length, s*4.3),
                     (.29*length, s*4.3)], -.08, .15, "fin", skin)
            for a in np.arange(.0, .68, .088):
                m.cbox(8., s*r*math.cos(a), r*math.sin(a), .28, .092, .06, "scale", WHITE)
    if nr1:
        for x in np.arange(13., 18.95, .45):
            m.cbox(x, 0., -2.63, .12, 2.52, .16, "grate", mat)
    m.fin(-.368*length, 4.4, 2.02, 4.13 if nr1 else 6.01, 2.13, thickness=.46,
          name="rudder", m=skin)
    m.revolve([(-.5*length, .05), (-.485*length, .29), (-.465*length, .442)], 18, "hub", mat)
    m.propeller(-.471*length, 0., 0., 1.61 if nr1 else 2.07, 5, "bronze")


BUILDERS = {
    "cw90_dolphin": research,
    "cw90_nr1": research,
    "uscg_wmsl_legend": legend,
    "usns_tao_kaiser": sealift,
    "usns_aoe_supply": sealift,
}

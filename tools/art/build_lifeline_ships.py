"""Original low-poly Pacific Lifeline fleet. X points forward, z=0 is the sea."""
import math

from artkit import split_hull_materials
from build_support_ships import bollards, landing_circle, lifeboat, windows

SIDES = (-1, 1)
STEEL = "naval_paint"
DARK = "deck_non_skid"
WHITE = "marking_white"
YELLOW = "marking_yellow"


def rails(m, a, b, y, z):
    for h in (.55, 1.08):
        m.rod((a, y, z+h), (b, y, z+h), .065, "rail", STEEL, 5)
    n = math.ceil((b-a)/4)
    for i in range(n+1):
        x = a+(b-a)*i/n
        m.rod((x, y, z), (x, y, z+1.1), .072, "stanchion", STEEL, 5)


def mast(m, x, z, h):
    m.lattice_mast(x, 0, z, z+h, h*.28, .68)
    for height, width in ((.45, 8.5), (.7, 6.0), (.93, 3.2)):
        level = z+h*height
        m.cbox(x, 0, level, 1.25, width, .27, "yard", STEEL)
        for side in SIDES:
            m.cylinder(x, side*width*.46, level, level+1.6, .093, 6, "whip", m="titanium")
    m.cylinder(x, 0, z+h, z+h+2.8, .19, 8, "pole", m=STEEL)
    m.sphere(x, 0, z+h+2.85, .25, m=WHITE)


def bridge(m, x, z, half, floors):
    for i in range(floors):
        level = z+3*i
        width = half-i*.38
        m.box(x-9, x+7, -width, width, level-.18, level+3, "accommodation", STEEL)
        windows(m, x-8.4, x+6.2, width, level+1.7, 7, False)
        if i:
            m.cbox(x-1, 0, level, 17, 2*width+1.2, .32, "gallery", DARK)
    z += 3*floors
    width = half+1.25
    m.box(x-5, x+8, -width, width, z-.25, z+3.35, "wheelhouse", STEEL)
    windows(m, x-5, x+8, width, z+2, 9)
    m.cbox(x+1.5, 0, z+3.4, 14.6, width*2+.9, .4, "bridge roof", DARK)
    m.cbox(x+1.5, 0, z+3.7, 14.7, width*2+.95, .25, "coaming", STEEL)
    for side in SIDES:
        m.dome(x+3, side*(width-3), z+3.85, 1.32)
    return z+3.85


def helideck(m, x, y, z, length, width):
    m.cbox(x, y, z-.36, length, width, .72, "pad", "flight_deck")
    for side in SIDES:
        m.cbox(x, y+side*(width/2-.6), z+.025, length-.9, .16, .05, "edge", WHITE)
        m.cbox(x+side*(length/2-1), y, z+.025, .17, width-1.1, .05, "edge", WHITE)
    landing_circle(m, x, y, z+.04, .385*min(length, width))
    m.stripe((x-length/2+.6, y, z+.09), (x-length*.22, y, z+.09), .28, YELLOW)


def stack(m, x, y, z, h, width, depth):
    m.funnel(x, y, z, h, width, depth, -1.2, STEEL)
    m.funnel(x-1.2, y, z+h-.05, h*.14, width+.1, depth+.1, 0, "rubber")
    for side in SIDES:
        m.cbox(x-1.12, y+side*width*.501, z+h-.55, depth*.95, .16, .6, "stripe", YELLOW)


def john_lewis(m, spec):
    hull = m.hull(spec["length_m"], 32, 9.3, 10, 12, stations=44, transom=.9, fullness=.70)
    split_hull_materials(hull, 9.3)
    m.box(-103, -48, -13.5, 13.5, 9.5, 13.5, "raised quarterdeck", STEEL)
    helideck(m, -99, 0, 14.4, 31, 26)
    roof = bridge(m, -60, 13.5, 11, 4)
    mast(m, -60, roof, 10)
    stack(m, -75, 0, 13.3, 15, 9, 7)
    for side in SIDES:
        lifeboat(m, -67, side*14, 16.5, side, True)
        rails(m, -46, 51, side*15, 10.65)
        for y in (3.7, 5.3):
            m.rod((-47, side*y, 11.65), (73, side*y, 11.65), .48, "pipe", "titanium", 8)
        for x in range(-37, 67, 13):
            m.cylinder(x, side*8.5, 10.1, 11.7, 1.9, 12, "hatch", m=STEEL)
            m.cylinder(x, side*8.5, 11.72, 11.94, 1.72, 12, "lid", m=DARK)
    m.cbox(9, 0, 14.3, 116, 3, .53, "catwalk", DARK)
    for y in (-1.4, 1.4):
        rails(m, -48, 67, y, 14.6)
    for i, x in enumerate((-32, 5, 43)):
        z = 30.5 if i != 1 else 28
        m.cbox(x, 0, 17, 3.2, 29, 1.45, "gantry", STEEL)
        for side in SIDES:
            y = side*12.5
            m.cbox(x, y, (10+z)/2, 2, 1.6, z-10, "kingpost", STEEL)
            m.cbox(x, y, z, 2.45, 3.4, .8, "head", "titanium")
            m.cbox(x, y, z-.75, 2.17, 1.83, .85, "stripe", YELLOW)
            m.rod((x-6.5, y, 11), (x, y, 19), .5, "brace", STEEL)
            m.rod((x, y, z), (x+11, y, 11), .085, "stay", "rubber")
            for k in range(8):
                def hose(t):
                    return (x+1.25, y-side*8*t, z-2-10*math.sin(math.pi*t)-5*t)
                m.rod(hose(k/8), hose((k+1)/8), .21, "hose", "rubber")
    m.cbox(69, 0, 13.5, 14, 19, 6.0, "forward house", STEEL)
    m.cbox(69, 0, 16.6, 14.5, 19.6, .4, "roof", DARK)
    mast(m, 70, 16.9, 12)
    bollards(m, 91, 5, 11.75)


def puller(m, spec):
    hull = m.hull(spec["length_m"], 48, 9, 8.8, 9.6, stations=42, transom=.88, fullness=.72)
    split_hull_materials(hull, 9)
    m.box(-117, -67, -20, 20, 8.3, 17.5, "stern block", STEEL)
    roof = bridge(m, -83, 17.5, 15, 4)
    mast(m, -83, roof, 12)
    stack(m, -101, 0, 17.4, 14, 8, 11)
    m.box(56, 83, -17, 17, 8.4, 21, "forward block", STEEL)
    bridge(m, 68, 21, 13, 1)
    mast(m, 68, 27.8, 8)
    m.cbox(-5, 0, 19.5, 128, 49, 1.45, "flight deck", "flight_deck")
    for side in SIDES:
        y = side*22
        lifeboat(m, -84, side*21, 20, side, True)
        m.cbox(-5, side*24, 20.27, 127, .33, .055, "edge stripe", WHITE)
        for x in range(-63, 56, 17):
            m.cbox(x, y, 14, 1.9, 1.7, 10.4, "support", STEEL)
            m.rod((x, y, 9), (x+7, y, 19), .42, "truss", STEEL)
        for x in (-36, 27):
            landing_circle(m, x, side*11.5, 20.25, 9.1)
            for dx in (-14, 14):
                m.cbox(x+dx, side*11.5, 20.27, .32, 21.5, .07, "edge stripe", YELLOW)
        for x in (-52, -31, 1, 25):
            m.cbox(x, side*16, 10.8, 11, 5.7, 3.6, "cargo", "array_face")
            for offset in range(-4, 5):
                m.cbox(x+offset, side*18.9, 10.8, .14, .17, 3.5, "rib", "titanium")
        rails(m, -63, 58, side*23.7, 9.1)
    for x in range(-62, 56, 6):
        m.cbox(x, 0, 20.27, 3.8, .35, .06, "centre stripe", WHITE)
    m.cylinder(88, 0, 9, 23, 1.5, 12, "crane", m=YELLOW)
    m.rod((88, 0, 22.5), (105, 0, 25), .82, "boom", YELLOW)
    m.rod((88, 0, 29), (105, 0, 25), .12, "stay", "rubber")
    m.rod((88, 0, 22.5), (88, 0, 29), .3, "derrick", YELLOW)
    bollards(m, 102, 5, 9.7)


def spearhead(m, spec):
    for side in SIDES:
        hull = m.hull(spec["length_m"], 7.5, 3.9, 8.6, 9.2, stations=35, transom=.88,
                      fullness=.60, y_offset=side*10.25, tumblehome=1.04)
        split_hull_materials(hull, 3.9)
        m.box(-44, 21, side*13.9-.15, side*13.9+.15, 8.1, 9.2, "rub rail", "rubber")
    m.box(-49, 29, -13.85, 13.85, 6.4, 11.5, "garage", STEEL)
    m.prism(-22, 30, -13.7, 13.7, 11.3, 17.0, .92, "cabin", STEEL, inset_x=3)
    m.box(-21, 26, -12.75, 12.75, 17, 17.35, "roof", DARK)
    m.box(9, 25, -10.8, 10.8, 17, 21, "bridge", STEEL)
    windows(m, 9, 25, 10.8, 19.3, 9)
    m.cbox(17, 0, 21.25, 17, 23, .45, "bridge roof", "titanium")
    mast(m, 6, 17.35, 9)
    for side in SIDES:
        m.dome(16, side*7.4, 21.5, 1.15)
        rails(m, -46, -24, side*13.6, 11.5)
        for i in range(-17, 18, 3):
            m.cbox(i, side*13.43, 13.8, 1.9, .4, 1.07, "cabin glazing", "glazing")
        stack(m, -10, side*9.6, 17.2, 2.7, 2.7, 5.8)
        m.cbox(29.35, side*6.8, 9, .85, 8.7, 3.2, "bow ramp", "array_face")
    helideck(m, -35, 0, 12, 26, 24)
    m.box(-49.4, -49, -8, 8, 7, 11.25, "ramp", "titanium")
    for i in range(-7, 8):
        m.cbox(-49.5, i, 9.1, .2, .12, 4, "ramp rib", STEEL)


def cape_sable(m, spec):
    hull = m.hull(spec["length_m"], 17.8, 5.4, 5.6, 9.1, stations=52,
                  transom=.78, fullness=.54, tumblehome=.99)
    split_hull_materials(hull, 5.4)
    helideck(m, -54, 0, 6.1, 29, 13.4)
    m.hangar(-38.6, -15, 17.5, 5.6, 7.7)
    m.cbox(-38.65, 0, 9.19, .18, 9, 6.64, "door", DARK)
    for i in range(10):
        m.cbox(-38.8, 0, 6.45+i*.61, .16, 8.72, .49, "slat", "array_face")
    m.cbox(-26, 0, 13.36, 22.8, 13.25, .35, "hangar roof", DARK)
    m.prism(-15, 31, -7.8, 7.8, 5.6, 11, .68, "deckhouse", STEEL)
    m.prism(3, 27, -7, 7, 10, 16.4, 1.42, "bridge", STEEL)
    m.box(9, 26.7, -6.1, 6.1, 15.6, 18.2, "pilothouse", STEEL)
    windows(m, 9, 26.7, 6.1, 17.1, 10)
    m.cbox(18, 0, 18.4, 18.6, 13.45, .4, "visor", DARK)
    m.prism(3.3, 12.5, -4.6, 4.6, 14.9, 27, 1.83, "tower", STEEL)
    mast(m, 8, 27, 7)
    stack(m, -5, 0, 10.8, 9, 4.1, 7.7)
    for side in SIDES:
        m.dome(-25, side*4.5, 13.6, 1.28)
        m.cbox(-5, side*7.35, 9.4, 11.5, .76, 3, "boat bay", DARK)
        m.ellipsoid(-5, side*7.69, 9.0, 4, .88, .87, 12, 6, "boat", "rubber")
        rails(m, -37, 26, side*8.24, 6.5)
        m.stripe((-65, side*5.2, 6.17), (-41, side*5.2, 6.17), .25, YELLOW)
    m.prism(32, 44, -4.1, 4.1, 7.1, 8.65, .7, "forward deck", STEEL)
    for x in range(33, 44, 2):
        m.cbox(x, 0, 8.68, 1.6, 6.6, .06, "deck panel", DARK)
    bollards(m, 52, 2.1, 8.45)


BUILDERS = {
    "usns_tao_john_lewis": john_lewis,
    "usn_esb_puller": puller,
    "usns_epf_spearhead": spearhead,
    "usn_escort_cape_sable": cape_sable,
}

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
            def hose(t):
                return (x+1.25, y-side*8*t, z-2-10*math.sin(math.pi*t)-5*t)
            for k in range(8):
                m.rod(hose(k/8), hose((k+1)/8), .21, "hose", "rubber")
            m.rod(hose(1.), (x+1.25, y-side*8, 10.4), .25, "riser", "titanium")
            m.rod(hose(0.), (x+1.25, y, z-.2), .22, "bracket", "titanium")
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
            landing_circle(m, x, side*12.5, 20.25, 9.1)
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


def round_top(m, x, z, length, breadth, height, finish):
    """Soft-shouldered deck fairing with a rounded leading edge."""
    sections = [(0, .84), (.08, .98), (.70, .99), (.88,.96), (.98,.85), (1,.78)]
    points, faces = [], []
    for level, scale in sections:
        for i in range(48):
            angle = math.tau*i/48
            a, b = math.cos(angle), math.sin(angle)
            a = math.copysign(abs(a)**.51, a)
            b = math.copysign(abs(b)**.70, b)
            points.append((x+length*.5*a*scale, breadth*.5*b*(1-.15*a)*scale, z+level*height))
    for i in range(len(sections)-1):
        for j in range(48):
            a = i*48+j
            b = i*48+(j+1)%48
            faces.append((a,b,b+48,a+48))
    faces.extend([tuple(range(47,-1,-1)),tuple(range(len(points)-48,len(points)))])
    m.add("rounded fairing", points, faces, finish, smooth=44)


def patrol_hull(m, spec):
    """Two exterior game silhouettes. +X faces the bow."""
    long = spec["id"] == "usn_sub_ohio"
    L = spec["length_m"]
    R = 6.4 if long else 6.25
    shell, edge, mark = "submarine_coating", "sub_walkway", "sub_stencil"
    section = [(-.48,.10),(-.465,.155),(-.45,.235),(-.423,.42),(-.394,.614),
               (-.36,.788),(-.32,.93),(-.285,.985),(-.236,1),(.265,1),(.326,.997),
               (.38,.976),(.412,.936),(.441,.86),(.462,.77),(.48,.596),(.491,.429),
               (.497,.277),(.499,.15),(.5,.03)]
    m.revolve([(x*L,r*R) for x,r in section], 72, "shell", shell)
    m.waterline_z = R*.43
    # Flat walking surface, a softly rounded fin and an inset bridge rim.
    bridge_x = L*(.228 if long else .135)
    width, height = (3.42,8.6) if long else (3.85,7.6)
    roof = R+height
    if long:
        round_top(m, -5,R*.57, L*.59, R*1.49, R*.61, shell)
        m.cbox(-5,0,R*1.179, L*.412, R*.89, .12, "walkway", edge)
        for side in SIDES:
            for x in range(-40,31,5):
                m.cbox(x,side*2.37,R*1.196,1.9,.105,.064,"walkway marks",mark)
    else:
        round_top(m, .012*L, R*.78, L*.604, R*1.11, R*.265, shell)
        m.cbox(-.024*L,0,R*1.049,L*.476,2.7,.087,"walkway",edge)
    round_top(m, bridge_x,R-.4,16.5 if long else 14,width,height+.4,shell)
    round_top(m, bridge_x+1.3,roof-.035,7.4,1.85,.26,edge)
    round_top(m, bridge_x+1.3,roof+.214,6.8,1.57,.09,"rubber")
    for side in SIDES:
        for x in (1,1.76,2.52,3.28):
            m.cbox(bridge_x+x,side*(width*.474-x*.037),roof-1.75,.51,.18,.39,"glazing","glazing")
        # Recesses and painted details remain distinct on a dark hull.
        for x in (-.26,-.235,-.21,.30,.318,.336):
            m.ellipsoid(L*x,side*.605*R, .78*R, .62,.18,.18,12,5,"recess","rubber")
        for x in (-.275,.37):
            for n in range(6):
                a = .19+.065*n
                m.cbox(L*x,side*(R*math.cos(a)-(.18 if x>0 else 0)),
                       R*math.sin(a),.42 if n%2 else .74,.15,.085,"scale",mark)
        if long:
            m.plate([(bridge_x-2.8,0),(bridge_x+2.9,0),(bridge_x+1.3,side*8.7),
                     (bridge_x-2,side*8.7)],R+2.46,R+2.94,"planes",shell)
        m.plate([(-L*.395,0),(-L*.443,0),(-L*.453,side*10.3),(-L*.423,side*10.3)],
                -.35,.35,"tail",shell)
        m.fin(-L*.397, .045*L, .021*L, 9.1, .029*L, thickness=.68,
              z0=0, name="tail",m=shell).rotate((1,0,0), 0 if side>0 else math.pi)
    for x in (.337,-.305):
        z = R*.98
        m.cylinder(L*x,0,z-.28,z+.14,.96,32,"deck hatch",m=edge)
        m.circle(L*x,0,z+.158,.74,.07,mark)
    if long:
        m.propeller(-.48*L,0,0,3.36,7,"titanium")
    else:
        m.revolve([(-.49*L,2.08),(-.478*L,2.43),(-.454*L,2.36)],40,"stern",edge)
        m.cylinder(0,0,-.493*L,-.49*L,1.92,36,"stern cap","x",m="rubber")
    m.revolve([(-.5*L,.07),(-.496*L,.42),(-.49*L,.64),(-.475*L,.75)],28,"hub",edge)


def blue_ridge(m, spec):
    hull = m.hull(spec["length_m"],33.5,7.5,10.2,12.7,stations=50,transom=.84,fullness=.59)
    split_hull_materials(hull,7.5)
    helideck(m,-72,0,11.3,38,26)
    m.box(-45,43,-10,10,10,15.5,"lower island",STEEL)
    m.box(-41,40,-10.7,10.7,15.5,16.1,"gallery",DARK)
    m.box(-22,26,-8.8,8.8,16,20.1,"island",STEEL)
    for side in SIDES:
        y=side*11
        m.cbox(-12,y,17.5,18.6,5.7,3.46,"annexe",STEEL)
        m.dome(-12,y,19.23,2.45)
        m.dome(28,side*9,16.1,2.7)
        m.dome(-35,side*5,16.1,3.68)
        for x in (-48,-31,-6,15,42):
            bank=side*(12.5 if x in (-48,42) else 14)
            for offset in (-1.8,0,1.8):
                m.cylinder(x+offset,bank,11.7,12.8,.65,12,"rafts",m="airframe_light")
        lifeboat(m,-25,side*14,14,side,True)
        lifeboat(m,8,side*14,15,side,False)
        rails(m,-46,45,side*15.75,11.8)
        rails(m,-80,-55,side*13.2,11.32)
    roof=bridge(m,18,20.15,8.6,1)
    mast(m,16,roof,14.7)
    stack(m,-4,0,19.8,10.4,7,9)
    mast(m,-20,20,17)
    for x,y,z,r in [(40,0,15.5,3.22),(57,0,16,4.6),(-45,0,15.5,2.6)]:
        m.cylinder(x,y,11,z,r*.78,18,"drum",m=STEEL)
        m.dome(x,y,z,r)
    for x in (-51,47):
        for side in SIDES:
            for i in range(5):
                y=side*(5.1+i*1.52)
                m.cylinder(x,y,10.7,12.9,.37,8,"base",m=STEEL)
                m.rod((x,y,12.9),(x,y*1.18,28-i*.7),.105,"whip","titanium",5)
    bollards(m,76,4.7,12.62)


def lewis_clark(m,spec):
    hull = m.hull(spec["length_m"],32.3,9.5,12.5,13.5,stations=42,transom=.89,fullness=.68)
    split_hull_materials(hull,9.5)
    helideck(m,-88,0,13.05,33,28)
    m.box(-70,-35,-13.3,13.3,12.1,23.8,"storehouse",STEEL)
    for side in SIDES:
        m.cbox(-70.07,side*6.1,18.22,.36,9.44,9.45,"door",DARK)
        for i in range(10):
            m.cbox(-70.27,side*6.1,14.18+i*.885,.19,9.1,.765,"shutter","array_face")
        m.cbox(-51,side*13.42,20.5,35,.7,.34,"passage",DARK)
        lifeboat(m,-49,side*13.86,23.1,side,True)
        rails(m,-31,56,side*15.23,13.3)
        for i in range(5):
            x=-26+i*19
            m.cbox(x,side*6.31,14.25,14,10.32,1.61,"cargo bay",STEEL)
            m.cbox(x,side*6.31,15.21,13.62,10.52,.33,"cover",DARK)
            for k in range(10):
                m.cbox(x-5.94+k*1.32,side*6.31,15.49,.29,10.25,.23,"rib",STEEL)
    roof=bridge(m,-44,23.8,10.32,2)
    mast(m,-43,roof,12)
    stack(m,-61,0,23.8,12.1,8.67,8.82)
    for x in (-17,21):
        m.cbox(x,0,29.79,3.8,31,2.62,"gantry",STEEL)
        for side in SIDES:
            y=side*13.91
            m.cbox(x,y,21.38,2.76,2.75,16.58,"post",STEEL)
            m.cbox(x,y,31.76,3.73,3.72,2.35,"platform",DARK)
            m.cbox(x,y,32.04,3.88,3.88,.57,"cap",YELLOW)
            m.rod((x,y,27),(x,y*.37,15.21),.41,"strut",STEEL)
            m.cylinder(x,y,31.8,35.3,.38,9,"pole",m=STEEL)
        rails(m,x-1.6,x+1.6,14.97,31.13)
    for x,side in ((2,1),(40,-1)):
        y=side*7
        m.cylinder(x,y,13,24,2.08,16,"crane pedestal",m=STEEL)
        m.cbox(x,y,25,5.2,4.4,3.76,"cabin",YELLOW)
        m.cbox(x+2.63,y,25.63,.16,3.73,1.17,"glass","glazing")
        m.rod((x,y,24),(x+22,y,27.7),1.28,"boom",YELLOW)
        m.rod((x,y,24),(x-1.81,y,33),.55,"support",YELLOW)
        for dy in (-.61,.61):
            m.rod((x-1.81,y+dy,33),(x+22,y+dy,28.47),.12,"stay","rubber")
    m.box(63,78,-8,8,12.5,17,"deckhouse",STEEL)
    mast(m,69,17,12)
    bollards(m,84,5,13.54)


BUILDERS = {
    "usns_tao_john_lewis": john_lewis,
    "usn_esb_puller": puller,
    "usns_epf_spearhead": spearhead,
    "usn_sub_ohio": patrol_hull,
    "usn_sub_seawolf": patrol_hull,
    "usn_lcc_blue_ridge": blue_ridge,
    "usns_take_lewis_clark": lewis_clark,
}

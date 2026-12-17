"""Original recognition models of patrol and early-warning aircraft.

X points forward, Y to port and Z up. Dimensions are illustrative metres.
The small fins, booms, radomes and engine nacelles distinguish related
airframes at the scale of the observer window.
"""
import math
import numpy as np

from build_air_subs import body_panel, foil, loft, wing_panel
from build_lifeline_air import DARK, GREY, METAL, SIDES, SKIN, WHITE, YELLOW, panel_lines, turbofan
from build_livery import stencil
from build_transport_gear import carriage
from build_transport_planes import _engine, _vertical_foil

GLASS = "glazing"
RED = "cutter_red"


def _emblem(shape, centre, radius, arms):
    """Return adjoining kites in span and chord coordinates on a tapered foil."""
    station, chord = centre
    y, lead, width = np.asarray(shape).T[:3]
    x = np.interp(station, y, lead) - chord * np.interp(station, y, width)

    def point(i):
        angle = math.pi * i / arms
        r = radius if arms != 5 or i % 2 == 0 else radius * .411
        span = station + r * math.cos(angle)
        distance = np.interp(span, y, lead) - x + r * math.sin(angle)
        return span, distance / np.interp(span, y, width)

    for i in range(0, 2*arms, 2):
        yield [centre, point(i-1), point(i), point(i+1)]


def _fin(m, stations, style=""):
    """Rudder seams and recognition marks follow both faces of the vertical foil."""
    _vertical_foil(m,stations,0,"fin",GREY)
    section = [(z,lead,chord,0,thick) for z,lead,chord,thick in stations]
    for s in SIDES:
        def mark(corners, paint, name, offset=0):
            patch = wing_panel(m,section,corners,-s,paint,name)
            patch.rotate((1,0,0), -s*math.pi/2).translate((0,s*offset,0))

        for first, last in zip(stations,stations[1:]):
            a, b = first[0]+.024, last[0]-.024
            mark([(a,.775),(b,.775),(b,.788),(a,.788)],METAL,"rudder joint")
        if not style:
            continue
        centre = (4.744,.405) if style == "star" else (4.343,.393)
        if style == "bars":
            for chord in (.102,.506):
                a, b = chord, chord+.185
                mark([(4.123,a),(4.123,b),(4.582,b),(4.582,a)],RED,"flight bars")
                mark([(4.286,a),(4.286,b),(4.39,b),(4.39,a)],YELLOW,"flight bars",.008)
        border = WHITE if style == "star" else YELLOW
        for radius, paint, offset in [(.859,border,.015),(.682,RED,.026)]:
            for corners in _emblem(stations,centre,radius,5):
                mark(corners,paint,"tail star",offset)


def _deck(m, body, windshield, side, ports):
    """Wrap the glazing around the nose with a narrow centre post."""
    x, width = windshield
    for corners in [
            [(x-.33*width, 3), (x, 6), (x-.027*width, 44), (x-.33*width, 46)],
            [(x-.366*width, 7), (x-.366*width, 46), (x-.48*width, 68), (x-.68*width, 53)],
            [(x-.71*width, 54), (x-.51*width, 72), (x-.86*width, 77), (x-.96*width, 59)]]:
        body_panel(m, 1, body, corners, side, GLASS, "cockpit windows", 6)
    for centre, radius in ports:
        body_panel(m,1,body,[(centre-radius,77),(centre+radius,77),
                            (centre+radius,91),(centre-radius,91)],
                   side,GLASS,"porthole",4)


def _access(m, body, x, width, side, paint):
    for a, b in [(x, x+.036), (x+width-.036, x+width)]:
        body_panel(m,1,body,[(a,64),(b,64),(b,122),(a,122)],side,METAL,"door",4)
    for z in (64,121):
        body_panel(m,1,body,[(x,z),(x+width,z),(x+width,z+1.5),(x,z+1.5)],
                   side,METAL,"door",3)
    body_panel(m,1,body,[(x+.1,87),(x+.28,87),(x+.28,90),(x+.1,90)],
               side,paint,"latch",2)


def _boom(m, x, length, height, radius):
    profile = [(x, radius*.45), (x+.16, radius), (x+length*.29, radius),
               (x+length*.40, radius*.73), (x+length*.73, radius*.91), (x+length,radius*1.68)]
    m.revolve(profile,16,"tail boom",SKIN).translate((0,0,height))
    m.cylinder(0,height,x+.74,x+.82,radius*1.025,16,"sleeve","x",m=METAL)


def _prop_wing(m, wing, engines, radius, blades):
    for side in SIDES:
        foil(m,wing,"wing",GREY,side)
        panel_lines(m,wing,side,wing[-1][0],SKIN)
        for i, (span, front, height, length, width) in enumerate(engines):
            _engine(m,front,side*span,height,length,width,radius,blades,side*(.55+.32*i),
                    GREY,YELLOW,paddle=blades == 4,intake=GLASS)


def atlantique(m, _spec):
    body = [(-12.38,.12,.21,.58),(-10.91,.48,.54,.48),(-8.7,.86,.79,.39),
            (-5.13,1.33,1.15,.33),(-3.9,1.44,1.26,.32),(9.83,1.44,1.26,.32),
            (11.33,1.38,1.24,.32),(12.45,1.26,1.045,.26),(13.57,1.1,.805,.14),
            (14.38,.933,.648,.026),(15.08,.76,.55,-.013),(15.53,.32,.29,-.1)]
    loft(m,body,"cabin",GREY)
    loft(m,[(-9.72,.12,.103,.28),(-6.45,.81,.49,-.34),(-3.4,1.21,.86,-.782),
            (9.8,1.21,.86,-.782),(12.5,1.12,.781,-.622),(14.24,.941,.57,-.432),
            (15.23,.582,.336,-.325)],"lower cabin",SKIN)
    # The lower nose is glazed below the cockpit.
    m.ellipsoid(15.03,0,-.218,.844,.802,.591,26,10,"observation glazing",GLASS)
    m.ellipsoid(9.05,0,-1.35,1.71,1.104,.84,24,9,"belly radome",METAL)
    m.ellipsoid(13.24,0,-1.206,.379,.379,.394,16,7,"ball turret",DARK)
    wing = [(0,4.72,6.25,.02,.82),(4.86,4.34,5.46,.07,.66),
            (10.68,3.42,4.11,.25,.449),(18.55,2.,1.39,.54,.121)]
    _prop_wing(m,wing,[(5.59,6.71,.115,8.69,.862)],2.43,4)
    for s in SIDES:
        _deck(m,body,(13.36,3.0),s,[(-3.02,.166),(7.09,.173),(9.13,.249)])
        _access(m,body,-5.6,.9,s,DARK)
        stencil(m,"MARINE",body,.10,3.81,64,13,s,DARK)
        foil(m,[(.15,-8.63,3.94,.36,.346),(6.91,-10.8,1.174,.592,.129)],"tailplane",GREY,s)
        pod = m.revolve([(-.71,.046),(-.27,.198),(2.24,.198),(2.58,.139),(2.73,.029)],
                        18,"tip pod",METAL)
        pod.translate((0,s*18.51,.54))
        for x in (.66,1.1):
            m.cylinder(s*18.51,.54,x,x+.10,.201,18,"pod band","x",m=WHITE)
        carriage(m,(.37,5.59*s,.08),(.052,5.59*s,-2.98),.53,[2])
        # Small tricolour disc on the fin.
        for y, r, paint in [(.119,.531,RED),(.139,.376,WHITE),(.162,.221,"insignia_blue")]:
            m.cylinder(-10.645,4.532, s*y-.065,s*y+.065,r,24,"fin roundel","y",m=paint)
    carriage(m,(11.44,0,-1.21),(11.84,0,-3.121),.389,[2],nose=True)
    _fin(m,[(.534,-5.32,7.1,.411),(1.65,-7.49,4.79,.391),
                      (6.714,-10.71,1.311,.091)])
    m.revolve([(-12.42,.011),(-12.21,.121),(-10.68,.122),(-10.51,.013)],
              14,"fin tip",SKIN).translate((0,0,6.69))
    _boom(m,-15.876,4.38,.58,.156)


def ilyushin(m, _spec):
    body = [(-15.73,.16,.135,.43),(-14.14,.343,.379,.43),(-12.34,.73,.778,.302),
            (-7.67,1.53,1.61,.03),(-5.29,1.705,1.75,0),(12.41,1.705,1.75,0),
            (14.26,1.603,1.69,.004),(15.83,1.53,1.617,0),(17.23,1.363,1.13,-.139),
            (18.41,1.17,.847,-.328),(19.35,.8,.538,-.375),(19.93,.44,.36,-.373),
            (20.10,.06,.087,-.369)]
    loft(m,body,"cabin",GREY)
    wing = [(.33,6.206,7.67,-.876,1.01),(5.74,5.37,6.51,-.594,.811),
            (10.1,4.01,5.047,-.36,.553),(17.97,1.5,2.094,.628,.186),
            (18.7,1.018,1.328,.817,.103)]
    _prop_wing(m,wing,[(5.68,7.56,-.454,9.43,.85),(10.115,6.19,-.211,6.28,.813)],2.235,4)
    m.ellipsoid(12.78,0,-1.31,2.456,1.394,1.225,26,9,"lower radome",METAL)
    # Short stand and broad, flat cap over the forward cabin on the N variant.
    m.vplate([(13.01,1.529),(14.43,1.54),(14.92,2.704),(13.41,2.711)],
             -.24,.24,"forward support",SKIN)
    m.prism(12.47,15.96,-1.1,1.10,2.475,3.18,.29,"forward cap",METAL)
    for s in SIDES:
        _deck(m,body,(17.56,3.14),s,[(-6.44,.149),(-4.83,.157),(7.79,.239),(10.91,.17)])
        _access(m,body,12.44,.886,s,METAL)
        for i in range(3):
            x = 12.97+i*.88
            m.cbox(x,s*.983,2.72,.688,.111,.264,"panel",SKIN)
        foil(m,[(.17,-9.399,5.811,.836,.443),(7.339,-12.757,2.206,1.101,.157)],
             "tailplane",GREY,s)
        carriage(m,(1.773,5.68*s,-.665),(1.234,5.68*s,-3.125),.556,[2,2])
    carriage(m,(16.12,0,-1.047),(16.364,0,-3.23),.451,[2],nose=True)
    _fin(m,[(.816,-3.57,11.56,.52),(2.435,-8.612,6.35,.422),
                      (6.671,-11.865,2.8,.227)],"star")
    m.cbox(-13.26,0,6.69,2.81,.221,.181,"fin cap",SKIN)
    _boom(m,-20.1,5.58,.43,.164)


def kawasaki(m, _spec):
    body = [(-14.97,.175,.278,.52),(-13.21,.683,.619,.454),(-11.61,.863,.853,.32),
            (-7.764,1.546,1.504,.167),(-4.38,1.868,1.904,0),(11.26,1.868,1.904,0),
            (13.65,1.81,1.869,0),(14.821,1.691,1.638,.046),
            (15.942,1.438,1.305,-.151),(17.17,1.132,.941,-.24),
            (18.362,.726,.643,-.317),(18.92,.28,.31,-.39),(19.0,.04,.053,-.394)]
    loft(m,body,"cabin",GREY)
    wing = [(.901,4.964,8.303,-1.165,.941),(6.215,3.11,6.114,-.938,.79),
            (10.64,1.523,4.483,-.448,.518),(17.153,-.573,1.762,.318,.13),
            (17.7,-.891,1.194,.441,.08)]
    for s in SIDES:
        _deck(m,body,(16.34,3.108),s,[(8.844,.267),(7.73,.176),(-4.951,.29)])
        _access(m,body,10.632,.96,s,METAL)
        foil(m,wing,"low wing",GREY,s)
        panel_lines(m,wing,s,17.7,SKIN)
        for patch in _emblem(wing,(14.907,.421),.779,12):
            wing_panel(m,wing,patch,s,RED,"wing roundel")
        for x,y,z in [(3.53,5.35,-2.039),(1.674,10.39,-1.69)]:
            turbofan(m,x,s*y,z,.866,wing,GREY)
        foil(m,[(.24,-9.256,5.535,1.061,.441),(6.893,-12.82,2.296,1.592,.143)],
             "tailplane",GREY,s)
        m.ellipsoid(.172,s*1.664,-1.344,2.812,.741,.52,21,9,"sponson",SKIN)
        carriage(m,(-.66,2.037*s,-1.17),(-.97,2.967*s,-3.332),.496,[2,2])
        # Red discs and pale edging face outward on both sides of the cabin.
        for y, r, paint in [(1.85,.688,WHITE),(1.892,.561,RED)]:
            m.cylinder(5.57,.342,s*y-.045,s*y+.045,r,28,"roundel","y",m=paint)
        body_panel(m,1,body,[(17.15,5),(17.198,5),(17.198,173),(17.15,173)],
                   s,METAL,"nose joint",8)
    m.ellipsoid(8.835,0,-1.524,2.03,1.274,.678,26,10,"lower radome",SKIN)
    m.ellipsoid(1.71,0,1.842,1.21,.476,.294,20,8,"dorsal cover",WHITE)
    _fin(m,[(.85,-4.83,9.49,.485),(2.427,-7.4,7.131,.386),
                      (7.982,-11.689,2.189,.166)])
    m.revolve([(-14.43,.081),(-14.12,.247),(-11.463,.268),(-11.184,.114)],
              16,"fin cap",SKIN).translate((0,0,8))
    _boom(m,-19,4.856,.52,.18)
    carriage(m,(13.53,0,-1.324),(13.867,0,-3.438),.39,[2],nose=True)


def _shaanxi(m, warning):
    # Common high wing and upswept afterbody. Leave space in the patrol
    # aircraft's overall length for its conspicuous projecting tail boom.
    tail = -16.99 if warning else -13.505
    body = [(tail,.155,.176,1.016),(tail+1.2,.59,.525,.967),
            (tail+2.403,.936,.788,.87),(-8.115,1.51,1.492,.357),
            (-5.561,1.871,1.972,0),(10.214,1.871,1.972,0),
            (12.781,1.846,1.862,.017),(13.919,1.663,1.548,.064),
            (14.881,1.449,1.188,-.073),(16.075,1.121,.827,-.205),
            (16.694,.712,.548,-.216),(17.0,.04,.052,-.238)]
    loft(m,body,"cabin",GREY)
    wing = [(.76,4.728,6.366,1.586,.937),(5.776,4.422,6.029,1.537,.782),
            (10.769,3.401,4.792,1.362,.517),(18.877,1.311,1.924,.935,.134),
            (19.265,.999,1.465,.909,.097)]
    _prop_wing(m,wing,[(5.611,6.836,1.089,7.274,.899),
                       (10.692,5.843,.942,6.449,.873)],2.196,6)
    for s in SIDES:
        _deck(m,body,(15.021,3.19),s,[(-4.327,.198),(5.676,.184),(8.173,.21)])
        _access(m,body,9.774,.964,s,METAL)
        y = 1.837*s
        fairing = [(-5.11,.058,.059,-1.12),(-4.38,.447,.42,-1.17),
                   (-3.286,.705,.693,-1.214),(2.672,.705,.693,-1.214),
                   (3.673,.454,.464,-1.138),(4.392,.058,.067,-1.031)]
        loft(m,fairing,"sponson",SKIN,20).translate((0,y,0))
        carriage(m,(-.612,y,-1.105),(-.714,2.131*s,-2.895),.543,[2,2])
        foil(m,[(.176,tail+5.283,4.876,.902,.47),(7.278,tail+3.195,2.438,1.138,.175)],
             "tailplane",GREY,s)
        if warning:
            m.vplate([(tail+1.2,.047),(tail+3.46,.047),(tail+3.614,1.315),
                      (tail+2.496,2.41),(tail+1.594,2.41)],s*5.397-.075,s*5.397+.075,
                     "tail fence",SKIN)
        else:
            m.vplate([(-8.542,-.26),(-6.7,-.961),(-7.137,-1.613),(-8.746,-1.57)],
                     s*.972-.09,s*.972+.09,"ventral fin",SKIN)
    carriage(m,(11.67,0,-1.356),(11.921,0,-3.006),.432,[2],nose=True)
    _fin(m,[(1.06,tail+11.84,10.968,.588),(2.51,tail+6.824,6.122,.451),
                      (7.515,tail+4.101,2.439,.167)],"bars")
    m.cbox(tail+2.863,0,7.521,2.473,.212,.196,"fin cap",SKIN)


def kj500(m, _spec):
    _shaanxi(m,True)
    # The KJ-500 has a fixed cap, unlike a Sentry. No rotating hinge.
    centre, height = -2.294, 5.282
    for s in SIDES:
        m.vplate([(-3.997,1.33),(-.783,1.663),(-1.308,4.93),(-3.624,4.928)],
                 s*.819-.133,s*.819+.133,"dome support",SKIN)
        m.vplate([(-10.479,.064),(-6.85,-.635),(-6.135,.959),(-10.467,1.513)],
                 s*1.276-.269,s*1.276+.269,"side fairing",SKIN)
    m.ellipsoid(centre,0,height,4.672,4.672,.74,48,12,"fixed dome",GREY)
    m.cylinder(centre,0,height-.094,height+.094,4.689,48,"rim",m=METAL)
    m.ellipsoid(centre,0,height+.678,.718,.718,.193,24,8,"centre fairing",SKIN)
    m.ellipsoid(8.884,0,1.849,1.421,.674,.386,20,8,"dorsal cover",SKIN)


def y8q(m, _spec):
    _shaanxi(m,False)
    _boom(m,-17,4.738,1.016,.184)
    m.ellipsoid(13.142,0,-1.353,2.084,1.542,1.178,32,11,"lower radome",SKIN)
    m.ellipsoid(6.424,0,-1.894,.539,.539,.558,20,8,"ball turret",METAL)
    m.ellipsoid(6.857,0,-2.032,.131,.296,.306,14,6,"lens",GLASS)


BUILDERS = {
    "fra_mpa_atlantic2": atlantique,
    "jmsdf_mpa_p1": kawasaki,
    "pla_aew_kj500": kj500,
    "pla_mpa_y8q": y8q,
    "rfn_mpa_il38n": ilyushin,
}

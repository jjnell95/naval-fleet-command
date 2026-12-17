"""Original recognition silhouettes for the game's eight uncrewed airframes.

X is forward, Y to port and Z up. The shapes suit the small observer camera
and the orthographic reference plates. The assemblies pivot about their hubs.
"""
import math

from build_air_subs import body_panel, duct, foil, loft, wing_panel
from build_lifeline_air import DARK, GREY, METAL, SIDES, SKIN, WHITE, YELLOW, panel_lines
from build_livery import stencil
from build_rescue_air import blade_set, fixed_wheel
from build_transport_gear import carriage

GLASS = "glazing"
RED = "cutter_red"


def _eye(m, x, z, size):
    """Small ball fairing with a dark, recessed lens on the lower nose."""
    m.cylinder(x, 0, z, z + size * 1.38, size * .64, 12, "collar", m=METAL)
    m.ellipsoid(x, 0, z, size, size, size, 20, 9, "fairing", GREY)
    m.ellipsoid(x + size * .8, 0, z - size * .22,
                size * .25, size * .57, size * .54, 16, 7, "lens", GLASS)


def _prop(m, hub, radius, blades, forward=False):
    """A thin, tipped propeller for the small piston aircraft."""
    mark = m.mark()
    sign = 1 if forward else -1
    cap = m.revolve([(-.12, .116), (0, .116), (.13, .085), (.22, .014)], 16, "hub", METAL)
    cap.scale(radius)
    if not forward:
        cap.rotate((0, 0, 1), math.pi)
    cap.translate(hub)
    outline = [(0, .04, .05, 0, .038), (.19, .046, .076, .016, .03),
               (.42, .048, .108, .02, .024), (.86, .027, .082, 0, .018),
               (.93, .021, .078, 0, .015), (1., .01, .043, 0, .01)]
    for i in range(blades):
        for rows, paint in [(outline[:4], DARK), (outline[3:5], YELLOW), (outline[4:], DARK)]:
            p = foil(m, rows, "propeller blade", paint)
            p.scale(radius).rotate((0, 1, 0), sign * math.pi * .5)
            p.rotate((1, 0, 0), i * math.tau / blades + .47).translate(hub)
    m.add_pivot("PropellerPivot", hub, m.since(mark))


def _skids(m, length, gauge, belly, sole):
    for s in SIDES:
        y = s * gauge
        for aft, fore in [((-length*.52, y, sole), (length*.46, y, sole)),
                          ((length*.46, y, sole), (length*.56, y, sole + .054*length))]:
            m.rod(aft, fore, .013*length, "skid", DARK, 10)
        for x in (-.31, .27):
            m.rod((x*length, y, sole), (x*length, .43*y, belly), .014*length,
                  "cross tube", METAL, 10)


def _tail_rotor(m, hub, radius):
    x, y, z = hub
    m.rod((x, 0, z), hub, radius*.056, "rotor shaft", METAL, 12)
    blade_set(m, hub, 2, radius, radius * .135, WHITE, tail=True, straight=True)


def fire_scout(m, _spec):
    body = [(-6.86,.069,.072,.41), (-6.5,.12,.12,.40), (-3.18,.245,.28,.24),
            (-2.56,.34,.38,.18), (-1.4,.53,.66,.03), (-.76,.71,.76,.05),
            (1.11,.74,.81,.02), (1.68,.63,.68,-.05), (2.22,.4,.43,-.13),
            (2.46,.18,.27,-.18), (2.53,.025,.03,-.17)]
    loft(m, body, "rounded cabin and tail boom", SKIN)
    loft(m, [(-2.55,.1,.12,.58),(-1.96,.36,.38,.74),(-1.46,.49,.42,.74),
             (-.48,.52,.44,.78),(.47,.48,.4,.76),(1.14,.28,.29,.65),
             (1.36,.04,.09,.6)], "upper cowling", GREY)
    for s in SIDES:
        stencil(m, "NAVY", body, -.275, 1.41, 91, 23, s, DARK)
        for x in (.58, 1.39):
            body_panel(m,1,body,[(x,57),(x+.025,57),(x+.025,123),(x,123)],
                       s,METAL,"panel edge",4)
        for angle in (56,122):
            body_panel(m,1,body,[(.58,angle),(1.41,angle),(1.41,angle+1.8),(.58,angle+1.8)],
                       s,METAL,"panel edge",3)
        body_panel(m,1,body,[(.73,78),(1.28,78),(1.28,96),(.73,96)],s,GREY,"access panel",4)
        body_panel(m,1,body,[(1.06,98),(1.224,98),(1.224,102),(1.06,102)],s,DARK,"latch",2)
        body_panel(m,1,body,[(-5.86,27),(-5.68,27),(-5.68,155),(-5.86,155)],
                   s,WHITE,"boom band",5)
        duct(m, -2.3, -1.77, .18, .028, y=s*.23, z=.94, name="exhaust")
        for i in range(5):
            m.cbox(-1.47+.115*i, .468*s, .81, .049,.036,.26, "louvre", DARK)
        foil(m, [(0,-4.31,.62,.23,.09),(1.14,-4.53,.40,.24,.054)], "tailplane", SKIN, s)
        m.vplate([(-4.94,-.12),(-4.49,.34),(-4.7,.62),(-5.05,.61)],
                 s*1.12-.027,s*1.12+.027, "end plate", GREY)
    m.vplate([(-6.9,-.6),(-6.46,-.47),(-6.04,.45),(-6.72,1.69),
              (-7.24,1.69),(-6.88,.45)], -.065,.065, "fin", SKIN)
    m.cbox(-6.93,0,1.59,.53,.14,.10,"cap",GREY)
    _skids(m, 3.13, .96, -.46, -1.18)
    _eye(m, 1.93, -.73, .258)
    m.cylinder(0,0,1.06,1.52,.102,16,"rotor mast",m=METAL)
    m.cylinder(0,0,1.18,1.28,.30,16,"swash plate",m=DARK)
    for s in SIDES:
        m.rod((0,s*.23,1.23),(0,s*.32,1.51),.027,"control rod",METAL)
    blade_set(m, (0,0,1.53), 4, 5.34, .33, YELLOW)
    _tail_rotor(m, (-6.66, .24, .5), .86)


def skeldar(m, _spec):
    body = [(-2.21,.037,.035,.104),(-1.88,.061,.058,.085),(-.86,.106,.106,0),
            (-.6,.21,.201,0),(-.39,.285,.25,-.018),(.55,.298,.28,-.027),
            (.82,.25,.238,-.06),(1.06,.13,.154,-.08),(1.13,.03,.048,-.08)]
    loft(m, body, "compact pod and boom", GREY, 22)
    m.prism(-.64,.42,-.22,.22,.11,.358,.058,"engine cover", SKIN)
    for s in SIDES:
        m.cbox(-.027,s*.268,-.09,.52,.07,.15,"side panel",SKIN)
        for i in range(4):
            m.cbox(-.45+.072*i,s*.196,.239,.04,.018,.109,"grille",DARK)
        foil(m, [(.0,-1.49,.28,.04,.036),(.44,-1.55,.18,.064,.027)], "tailplane", GREY, s)
    m.vplate([(-2.16,-.22),(-1.91,.12),(-2.16,.55),(-2.34,.55),(-2.27,.12)],
             -.037,.037,"fin",SKIN)
    _skids(m, 1.49, .397, -.19, -.51)
    _eye(m, .747, -.321, .118)
    m.cylinder(0,0,.29,.625,.039,14,"rotor mast",m=METAL)
    m.cylinder(0,0,.38,.424,.102,14,"rotor collar",m=DARK)
    blade_set(m, (0,0,.628), 2, 2.30, .138, YELLOW)
    _tail_rotor(m, (-2.14,-.109,.16), .36)


def orion(m, _spec):
    body = [(-3.92,.13,.15,.17),(-3.25,.28,.29,.16),(-2,.35,.41,.11),
            (1.73,.52,.56,.05),(2.14,.55,.64,.12),(2.76,.55,.7,.2),
            (3.19,.47,.57,.18),(3.59,.34,.34,.11),(3.83,.19,.23,.1),(3.95,.01,.03,.1)]
    loft(m, body, "humped fuselage", GREY)
    wing = [(0,1.11,1.83,.27,.22),(1.06,1.09,1.79,.32,.21),
            (7.32,.58,.87,.53,.098),(8.04,.5,.65,.59,.063)]
    for s in SIDES:
        foil(m, wing, "long wing", GREY, s)
        panel_lines(m, wing, s, 8.04, SKIN)
        foil(m, [(.10,-2.1,1.27,.16,.139),(1.7,-3.09,.74,1.79,.066)], "V tail", GREY, s)
        m.rod((-3.69, s*1.61, 1.69), (-3.19, s*1.61, 1.69), .018, "tail cap", METAL)
        m.cbox(-3.4,.247*s,.21,.32,.078,.115,"louvre",DARK)
        carriage(m,(-.61,s*.31,-.16),(-.79,s*.94,-1.04),.184,[1])
    carriage(m,(2.24,0,-.36),(2.3,0,-1.08),.144,[1],nose=True)
    _eye(m, 2.99, -.57,.277)
    _prop(m,(-3.9,0,.17),1.08,2)


def orlan(m, _spec):
    body = [(-.93,.019,.024,.011),(-.8,.028,.04,.02),(-.25,.066,.089,.01),
            (.31,.111,.124,0),(.55,.105,.117,0),(.71,.078,.077,.03),(.78,.038,.06,.027)]
    loft(m, body, "tapered fuselage", GREY, 20)
    wing = [(0,.35,.43,.101,.057),(.96,.31,.38,.116,.047),
            (1.53,.225,.239,.241,.03),(1.56,.202,.19,.26,.02)]
    for s in SIDES:
        foil(m,wing,"shoulder wing",GREY,s)
        foil(m,[(0,-.67,.25,.041,.032),(.417,-.82,.145,.104,.016)],"tailplane",SKIN,s)
        wing_panel(m, wing, [(1.36,.01),(1.45,.01),(1.45,.93),(1.36,.93)], s, SKIN, "tip stripe")
        m.cbox(.695,.071*s,.03,.086,.048,.068,"cowl",METAL)
        m.rod((.02,.035*s,-.084),(-.019,.035*s,-.18),.006,"aerial",DARK)
    m.fin(-.596,.33,.154,.307,.21,z0=.028,thickness=.024,m=GREY)
    m.ellipsoid(.24,0,-.116,.051,.048,.036,12,6,"window",GLASS)
    _prop(m,(.825,0,.027),.272,2,True)


def scan_eagle(m, _spec):
    loft(m, [(-.71,.06,.054,.013),(-.52,.093,.083,0),(.11,.108,.116,0),
             (.57,.10,.11,0),(.677,.086,.09,0)], "pod", GREY, 20)
    m.cylinder(0,0,.508,.579,.111,20,"nose ring","x",m=METAL)
    m.ellipsoid(.677,0,0,.12,.088,.096,18,8,"nose",WHITE)
    m.ellipsoid(.753,0,-.039,.05,.052,.051,16,8,"lens",GLASS)
    wing = [(.04,.27,.435,.033,.058),(.64,.011,.33,.07,.038),
            (1.51,-.348,.206,.125,.024),(1.55,-.36,.193,.139,.021)]
    for s in SIDES:
        foil(m, wing, "swept wing", SKIN, s)
        m.fin(-.36,.192,.074,.261,.142,1.542*s,-s*.19,.016,GREY,z0=.133)
        wing_panel(m, wing, [(.42,.24),(.55,.24),(.55,.63),(.42,.63)],s,WHITE,"panel")
        m.rod((-.555,s*1.55,.14),(-.73,s*1.55,.14),.008,"tip fitting",METAL,8)
    _prop(m,(-.76,0,0),.231,2)


def mohajer(m, _spec):
    shell = [(-1.05,.13,.18,.08),(-.8,.27,.29,.064),(-.37,.345,.39,0),
             (1.7,.37,.428,0),(2.39,.276,.33,0),(2.66,.12,.21,.014),
             (2.77,.017,.027,.017)]
    loft(m, shell, "central pod", GREY)
    wing = [(0,.69,1.06,.25,.16),(2.7,.63,.89,.28,.118),
            (4.87,.59,.82,.39,.082),(5.0,.56,.75,.43,.07)]
    for s in SIDES:
        foil(m,wing,"straight wing",GREY,s)
        panel_lines(m,wing,s,5.0,SKIN)
        y = s*1.16
        loft(m,[(-2.76,.049,.052,.36),(-1.92,.062,.06,.33),(-.1,.113,.125,.24),
                (.59,.084,.101,.23),(.71,.02,.036,.22)],"tail boom",SKIN,16).translate((0,y,0))
        m.fin(-1.98,.82,.373,.856,.51,y,thickness=.057,m=GREY,z0=.29)
        m.cbox(-2.62,y,1.046,.39,.06,.067,"fin flash",RED)
        foil(m,[(0,-2.18,.616,.406,.07),(1.17,-2.2,.604,.406,.065)],"tail bridge",GREY,s)
        fixed_wheel(m,(-.16,s*.25,-.19),(-.43,s*.8,-.919),.15)
    fixed_wheel(m,(1.71,0,-.24),(1.94,0,-.958),.111)
    _eye(m,2.26,-.482,.205)
    _prop(m,(-1.16,0,.08),.84,3)


def stingray(m, _spec):
    body = [(-6.61,.53,.53,.14),(-5.3,1.04,.685,.077),(-3.45,1.51,.89,.02),
            (-.16,1.53,1.08,.03),(2.36,1.39,1.045,.05),(4.31,1.14,.9,.025),
            (5.95,.87,.724,-.04),(7.41,.52,.478,-.19),(7.98,.255,.26,-.28),
            (8.22,.054,.059,-.35)]
    loft(m, body, "blended body", GREY)
    # Shallow inlet sunk into the top of the fuselage, single exhaust aft.
    loft(m,[(-4.13,.29,.16,.71),(-2.52,.9,.33,.96),(.31,.87,.283,1.08)],
         "inlet fairing", GREY)
    m.ellipsoid(.319,0,1.179,.041,.74,.149,26,8,"inlet",DARK)
    duct(m,-7.26,-6.52,.552,.049,z=.14)
    m.cylinder(0,.14,-6.77,-6.63,.49,24,"exhaust","x",m=DARK)
    wing = [(.71,4.15,9.63,.09,1.35),(2.44,1.78,6.24,.126,.73),
            (4.76,.886,4.13,.17,.439),(10.95,-1.32,1.58,.374,.131),
            (11.45,-1.55,1.267,.413,.086)]
    for s in SIDES:
        foil(m,wing,"folding wing",SKIN,s)
        panel_lines(m,wing,s,11.45,GREY)
        wing_panel(m,wing,[(4.73,.015),(4.799,.015),(4.799,.97),(4.73,.97)],
                   s,METAL,"fold joint")
        for x in (-2.31,.327):
            m.cbox(x,4.76*s,.331,.399,.093,.121,"hinge",GREY)
        foil(m,[(.78,-2.92,3.52,.266,.306),(3.62,-5.99,1.29,2.733,.13)],
             "V tail",GREY,s)
        stencil(m,"NAVY",body,4.66,1.93,74,23,s,DARK)
        body_panel(m,1,body,[(6.58,2),(6.61,2),(6.61,177),(6.58,177)],
                   s,METAL,"nose joint",8)
        for i in range(4):
            x = 1.3 + i*.134
            body_panel(m,1,body,[(x,27),(x+.067,27),(x+.067,39),(x,39)],
                       s,METAL,"vent",2)
        carriage(m,(-1.57,1.64*s,-.09),(-1.95,1.97*s,-1.867),.409,[1])
    carriage(m,(4.09,0,-.62),(4.29,0,-1.95),.326,[2],nose=True)
    # One hose pod makes the tanker asymmetric in the front and plan plates.
    m.vplate([(-1.97,-.72),(.98,-.72),(.46,-.061),(-1.36,-.061)],
             3.46,3.64,"pylon",GREY)
    pod = m.revolve([(-2.99,.259),(-2.13,.40),(1.1,.40),(1.62,.348),
                     (2.1,.234),(2.272,.093)],24,"refueling pod",GREY)
    pod.translate((0,3.55,-1.013))
    duct(m,-3.27,-2.875,.27,.03,3.55,-1.013,name="hose recess")
    m.cylinder(3.55,-1.013,-3.11,-3.06,.223,18,"hose drum","x",m=DARK)
    m.cylinder(3.55,-1.013,.78,.91,.407,24,"band","x",m=METAL)


def triton(m, _spec):
    body = [(-7.28,.056,.086,.11),(-6.78,.219,.261,.099),(-5.11,.519,.506,.028),
            (-1.77,.767,.834,-.015),(1.13,.851,.886,0),(2.31,.936,1.014,.057),
            (3.93,1.079,1.292,.25),(5.12,1.024,1.426,.337),(5.89,.91,1.337,.292),
            (6.45,.764,1.093,.211),(6.91,.493,.791,.103),(7.16,.263,.42,.067),
            (7.22,.056,.073,.088)]
    loft(m,body,"domed nose and tail cone",SKIN)
    m.ellipsoid(2.44,0,-.681,2.06,.706,.607,32,12,"lower radome",GREY)
    _eye(m,5.76,-1.081,.301)
    jet = m.revolve([(-6.46,.47),(-5.79,.608),(-4.78,.761),(-2.71,.81),(-1.11,.743),
                     (-.94,.69)],30,"dorsal nacelle",WHITE)
    jet.translate((0,0,1.073))
    duct(m,-6.84,-6.28,.513,.064,z=1.073)
    m.cylinder(0,1.073,-6.59,-6.52,.423,24,"exhaust","x",m=DARK)
    duct(m,-1.03,-.582,.712,.097,z=1.073,material=GREY,name="intake lip")
    m.cylinder(0,1.073,-.854,-.81,.594,28,"inlet","x",m=DARK)
    m.ellipsoid(-.787,0,1.073,.214,.18,.18,16,8,"spinner",METAL)
    wing = [(0,1.96,3.16,-.069,.405),(1.924,1.85,2.95,-.064,.386),
            (9.96,.801,1.92,.301,.197),(17.84,-.168,1.045,.715,.094),
            (19.75,-.372,.65,.899,.065),(19.95,-.49,.429,.93,.041)]
    for s in SIDES:
        foil(m,wing,"high aspect wing",WHITE,s)
        panel_lines(m,wing,s,19.95,GREY)
        for y in (4.66,9.96,17.84):
            wing_panel(m,wing,[(y,.015),(y+.048,.015),(y+.048,.94),(y,.94)],
                       s,METAL,"join")
        foil(m,[(.263,-4.88,2.24,.206,.23),(3.46,-6.093,1.071,2.878,.107)],
             "V tail",GREY,s)
        stencil(m,"NAVY",body,3.571,2.31,75,17,s,WHITE)
        body_panel(m,1,body,[(5.96,3),(6,3),(6,172),(5.96,172)],
                   s,METAL,"radome joint",10)
        body_panel(m,1,body,[(-4.14,37),(-3.81,38),(-3.79,132),(-4.12,132)],
                   s,WHITE,"tail band",5)
        m.ellipsoid(-.037,1.61*s,-.155,1.21,.346,.411,20,8,"fairing",SKIN)
        carriage(m,(-.29,1.618*s,-.166),(-.647,1.81*s,-1.83),.284,[2])
    carriage(m,(4.776,0,-.714),(4.91,0,-1.889),.225,[1],nose=True)


BUILDERS = {
    "deu_uas_skeldar": skeldar,
    "irn_uav_mohajer6": mohajer,
    "rfn_uav_orion": orion,
    "rfn_uav_orlan10": orlan,
    "usn_uas_scaneagle": scan_eagle,
    "usn_uav_mq25": stingray,
    "usn_uav_mq4c": triton,
    "usn_uav_mq8c": fire_scout,
}

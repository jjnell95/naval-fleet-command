"""Original aircraft and stylised game pieces for the Pacific Lifeline campaign."""
import math

from build_air_subs import body_panel, cockpit, duct, foil, glazed_panel, landing_leg, loft, wing_panel

SIDES = (-1, 1)
SKIN = "airframe"
GREY = "airframe_light"
BLUE = "airframe_blue"
METAL = "titanium"
DARK = "rubber"
WHITE = "marking_white"
YELLOW = "marking_yellow"


def panel_lines(m, stations, side, tip, flash):
    """Fine hinge lines follow each wing section. A two-stripe flash identifies the flight."""
    inboard = max(stations[0][0], tip*.29)
    for a, b in zip(stations, stations[1:]):
        start, end = max(a[0], inboard), min(b[0], tip*.95)
        if end <= start:
            continue
        for chord in (.12, .77):
            wing_panel(m, stations, [(start, chord), (end, chord), (end, chord+.011), (start, chord+.011)],
                       side, METAL, "hinge")
        for y in (start, (start+end)*.5):
            wing_panel(m, stations, [(y,.78),(y+tip*.005,.78),(y+tip*.005,.98),(y,.98)],
                       side, METAL, "control panel")
    for offset, width in ((.68,.05), (.76,.018)):
        a, b = tip*offset, tip*(offset+width)
        wing_panel(m, stations, [(a,.27),(b,.27),(b+.04*tip,.62),(a+.04*tip,.62)], side, flash, "flight colours")


def fin_flash(m, origin, side, tilt, width, high, colour):
    """Two diagonal bars on the outer face of a fin."""
    for h, thick in ((.46,.12),(.64,.05)):
        points = [(-.04,h),(-.73,h+.115),(-.73,h+.115+thick),(-.04,h+thick)]
        plate = m.vplate([(x*high, z*high) for x,z in points], side*(width+.005), side*(width+.016), "flash", colour)
        plate.rotate((1,0,0), tilt).translate(origin)


def cabin(m, length, radius, rear_rise, paint):
    """Loft sections with a high rear sill on the cargo aircraft."""
    sections = [(x*length, w*radius, h*radius, z*radius) for x, w, h, z in [
        (-.50, .03, .05, rear_rise), (-.47, .33, .32, .93*rear_rise),
        (-.405, .62, .52, .76*rear_rise), (-.32, .86, .70, .48*rear_rise),
        (-.245, .985, .90, .18*rear_rise), (-.19, 1, 1, 0),
        (.265, 1, 1, 0), (.346, .98, .975, -.02), (.39, .90, .89, -.08),
        (.438, .72, .64, -.21), (.47, .52, .43, -.305),
        (.493, .26, .216, -.35), (.50, .034, .04, -.36)]]
    loft(m, sections, "cabin", paint, segs=40)
    for side in SIDES:
        for corners in (
                [(.424, 5), (.458, 9), (.458, 54), (.425, 50)],
                [(.42, 50), (.45, 58), (.436, 76), (.402, 70)],
                [(.396, 53), (.417, 52), (.398, 72), (.372, 70)],
                [(.368, 55), (.392, 53), (.369, 70), (.348, 70)]):
            glazed_panel(m, length, sections, corners, side)
        body_panel(m, length, sections, [(.27, 75), (.31, 75), (.31, 114), (.27, 114)], side, METAL, "door", 4)
        body_panel(m, length, sections, [(.274, 77), (.306, 77), (.306, 112), (.274, 112)], side, paint, "door inset", 4)
        for x in (.225, -.17):
            body_panel(m, length, sections, [(x, 73), (x+.012, 73), (x+.012, 81), (x, 81)],
                       side, "glazing", "porthole", 4)
    return sections


def turbofan(m, x, y, z, r, attachment, paint):
    m.prism(x-1.5*r, x+1.42*r, y-.19*r, y+.19*r, z, attachment, .04, "pylon", paint)
    cowl = [(-1.68, .42), (-1.18, .52), (-.98, .73), (-.58, .98),
            (.22, 1), (.83, .96), (1.06, .9), (1.16, .84)]
    m.revolve([(x+dx*r, rad*r) for dx, rad in cowl], 28, "fan cowling", paint).translate((0,y,z))
    duct(m, x+1.05*r, x+1.26*r, .902*r, .075*r, y, z, GREY, "intake rim")
    m.cylinder(y, z, x+1.16*r, x+1.178*r, .829*r, 32, "fan well", "x", m=DARK)
    for i in range(16):
        angle = math.tau*i/16
        m.rod((x+1.19*r,y,z), (x+1.19*r,y+.80*r*math.cos(angle),z+.80*r*math.sin(angle)),
              .026*r, "blade", METAL, 4)
    m.ellipsoid(x+1.2*r, y, z, .235*r, .18*r, .18*r, 12, 6, "hub", METAL)
    duct(m, x-1.86*r, x-1.38*r, .47*r, .052*r, y, z, METAL, "rear rim")
    m.cylinder(y, z, x-1.72*r, x-1.69*r, .41*r, 18, "exhaust", "x", m=DARK)


def globemaster(m, spec):
    L = spec["length_m"]
    cabin(m, L, 3.58, 1.14, SKIN)
    m.ellipsoid(1, 0, 2.25, 8.55, 3.57, 1.9, 24, 10, "wing fairing", SKIN)
    m.fin(-13, 12.1, 4, 10.9, 8.3, thickness=.64, z0=2.4, m=SKIN)
    m.fin(-21.22, 4.2, 4.0, .34, .15, thickness=.67, z0=13, m=YELLOW)
    for side in SIDES:
        stations = [(1.6, 7, 12.8, 3.2, 1.87), (7, 4.1, 10.7, 2.84, 1.5),
                 (15.7, -.18, 6.4, 2.05, .90), (25.6, -5.9, 2.75, 1.25, .49),
                 (26.4, -6.4, 2.3, 1.55, .32), (26.98, -7.6, 1.1, 4.05, .15)]
        foil(m, stations, side=side)
        panel_lines(m, stations, side, 25.6, BLUE)
        fin_flash(m, (-19.5,0,3.4), side, 0, .32, 4.7, BLUE)
        foil(m, [(.001, -18.1, 8.25, 12.81, .94), (9.4, -23.5, 3.55, 13.23, .35)],
             "T tail", SKIN, side)
        for x, y, z, attach in [(6.2, 7.6, -.7, 2.95), (1.4, 15.8, -1.08, 2.1)]:
            turbofan(m, x, side*y, z, 1.7, attach, SKIN)
        m.ellipsoid(-.6, side*3.47, -1.6, 9.5, 1.18, 1.73, 26, 10, "sponson", SKIN)
        for i in range(7):
            m.cbox(-5+i, 4.65*side, -1.63, .6, .055, .26, "vent", METAL)
        landing_leg(m, (-2.8, 3.61*side, -1.36), (-3.6, 3.83*side, -5.0), .77)
    landing_leg(m, (17.5, 0, -2.75), (18.4, 0, -5.12), .65, True)


def pegasus(m, spec):
    L = spec["length_m"]
    shell = cabin(m, L, 2.63, .62, GREY)
    m.fin(-13.4, 11.2, 3.02, 10.4, 8.25, thickness=.54, z0=1.22, m=SKIN)
    m.fin(-21.65, 3.1, 3.05, .48, .23, thickness=.56, z0=11.53, m=BLUE)
    m.ellipsoid(-.4, 0, -1.85, 9.1, 3.4, 1.2, 28, 8, "keel", SKIN)
    for side in SIDES:
        body_panel(m, L, shell, [(-.28, 78), (.34, 78), (.34, 84), (-.28, 84)], side, BLUE, "stripe", 12)
        stations = [(1.9, 6.1, 12.1, -1.9, 1.24), (9.5, 1.75, 8.9, -.85, .94),
                 (22.2, -5.13, 3.24, .77, .48), (23.75, -6.53, 1.48, 1.00, .24)]
        foil(m, stations, material=GREY, side=side)
        panel_lines(m, stations, side, 23.75, BLUE)
        fin_flash(m, (-20,0,2.8), side, 0, .27, 4.7, BLUE)
        foil(m, [(.4, -16.6, 7.31, 1.55, .68), (10.2, -21.8, 2.9, 2.4, .31)], "tail", SKIN, side)
        turbofan(m, 3.9, side*9.1, -3.61, 1.62, -.73, GREY)
        landing_leg(m, (-1.6, side*4.2, -1.49), (-2.2, side*4.4, -5.68), .69)
    landing_leg(m, (16.9, 0, -1.86), (17.42, 0, -5.82), .55, True)
    m.ellipsoid(-16.6, 0, -.62, 2.68, .78, 1.21, 12, 8, "belly fairing", SKIN)
    m.rod((-16.8,0,-1.2), (-26.85,0,-2.37), .22, "stowed boom", METAL)
    m.rod((-25.8,0,-2.24), (-27.08,0,-2.38), .23, "paint band", YELLOW)
    for side in SIDES:
        m.fin(-22.8, 2.7, .86, 1.91, 1.95, cant=-side*.83, thickness=.10, z0=-1.95, m=SKIN)


def osprey(m, spec):
    """Pods and their rotors have matching local origins at the wing hinge."""
    L = spec["length_m"]
    cabin(m, L, 1.62, .74, SKIN)
    m.cbox(1, 0, 1.31, 4.25, 2.48, .71, "wing fairing", SKIN)
    for side in SIDES:
        stations = [(.01, 2.87, 4.3, 1.49, .63), (7.26, 2.6, 2.84, 1.82, .4)]
        foil(m, stations, side=side)
        panel_lines(m, stations, side, 7.26, BLUE)
        fin_flash(m, (-6.9,side*3.12,1.4), side, 0, .105, 1.64, BLUE)
        foil(m, [(.1, -5.27, 3.2, 1.16, .45), (3.38, -6.4, 2.5, 1.26, .35)], "tail", SKIN, side)
        m.fin(-6.1, 2.52, 1.55, 2.87, .8, y=side*3.12, z0=.55, thickness=.21, m=SKIN)
        m.fin(-6.86, 1.62, 1.59, .31, .10, y=side*3.12, z0=3.38, thickness=.24, m=BLUE)
        m.ellipsoid(-.55, side*1.55, -.66, 4.04, .58, .69, 18, 8, "sponson", SKIN)
        pivot = (1.32, side*7.52, 1.88)
        x, y, z = pivot
        mark = m.mark()
        m.revolve([(-1.6, .35), (-.88, .76), (.5, .78), (1.48, .69), (1.87, .51)],
                  20, "tilt pod", SKIN).translate(pivot)
        m.cylinder(y, z, x-1.76, x-1.52, .39, 18, "pod exhaust", "x", m=DARK)
        m.add_pivot("TiltPodPivot", pivot, m.since(mark))
        mark = m.mark()
        hub = (x+2.1,y,z)
        m.ellipsoid(*hub, .55, .47, .47, 16, 8, "prop hub", SKIN)
        for i in range(3):
            phase = math.tau*i/3+side*.22
            blade = m.plate([(x+2.06,y+.27),(x+2.35,y+.81),(x+2.13,y+5.55),(x+1.77,y+5.72),(x+1.82,y+.66)],
                            z-.074,z+.074,"blade", DARK)
            blade.rotate((1,0,0),phase,hub)
        m.add_pivot("TiltRotorPivot", pivot, m.since(mark))
        landing_leg(m, (-1.4,side*1.52,-.34), (-1.58,side*1.71,-2.16), .39)
    landing_leg(m, (5.2,0,-.97), (5.35,0,-2.26), .29, True)


def concept(m, spec):
    """Two fictional airframes with distinct wing planforms and squadron colours."""
    navy = spec["id"] == "usn_fighter_petrel"
    L = spec["length_m"]
    paint = GREY if navy else BLUE
    sections = [(x*L, w*L, h*L, z*L) for x,w,h,z in [
        (-.495,.035,.021,.0),(-.41,.066,.033,.0),(-.23,.094,.047,0),
        (.06,.087,.051,.0),(.19,.049,.053,.0),(.29,.038,.045,.002),
        (.39,.027,.036,-.003),(.477,.011,.013,-.008),(.5,.001,.001,-.009)]]
    loft(m, sections, "centre body", paint, 36)
    cockpit(m, L, .210, .225, .072, .044, .042, twin=navy)
    if navy:
        m.fin(-2.46, 5.25, 1.73, 3.66, 2.82, z0=.32, thickness=.22, m=paint)
        m.fin(-5.09, 1.85, 1.69, .27, .24, z0=3.76, thickness=.26, m=BLUE)
    for side in SIDES:
        stations = [(.52,3.42,8.72,.17,.83), (2.75,1.27,6.45,.06,.48),
                    (5.78,-1.38,2.41,-.28,.21),(6.87,-2.89,1.27,-.34,.12)] if navy else [
                        (.52,4.42,11.64,.05,1.12), (3.09,.49,7.03,.0,.46),
                        (6.1,-2.68,3.5,.16,.18), (7.1,-4.23,1.52,.26,.09)]
        foil(m, stations, material=paint, side=side)
        panel_lines(m, stations, side, stations[-1][0], BLUE if navy else YELLOW)
        if navy:
            fin_flash(m, (-4.55,0,.87), side, 0, .11, 2.38, BLUE)
        else:
            fin_flash(m, (-5.55,side*1.69,.02), side, -side*.48, .115, 2.54, YELLOW)
        # Small service panels on the upper fuselage ahead of the tail.
        for x in (-.225,-.196,-.167):
            body_panel(m, L, sections, [(x,34),(x+.012,34),(x+.012,52),(x,52)], side, METAL, "vents", 4)
        if navy:
            foil(m, [(.41,-4.02,3.7,-.22,.4), (3.62,-6.09,1.9,-.76,.21)], "tail", BLUE, side)
        else:
            m.fin(-3.24, 4.49, 1.54, 3.38, 2.76, y=side*1.69, cant=-side*.48, z0=.02, thickness=.23, m=SKIN)
            m.fin(-5.91, 1.64, 1.48, .28, .24, y=side*3.14, cant=-side*.48, z0=2.88, thickness=.25, m=YELLOW)
        y = side*L*.044
        m.revolve([(-.47*L,.45), (-.40*L,.61), (-.20*L,.68), (.016*L,.63), (.08*L,.55)],
                  24, "fairing", paint).translate((0,y,-.22))
        duct(m, -.496*L, -.422*L, .54, .085, y, -.18, METAL, "nozzle")
        m.cylinder(y, -.18, -.472*L, -.46*L, .47, 24, "pipe", "x", m=DARK)
        m.cylinder(y, -.22, .078*L, .083*L, .54, 24, "intake", "x", m=DARK)
        landing_leg(m, (-1.87, side*1.03, -.09), (-2.17, side*1.63, -1.72), .37)
    landing_leg(m, (3.37, 0, -.46), (3.46, 0, -1.81), .28, True)


def game_piece(m, spec):
    """Coloured tokens for invented, non-catalogue missile families."""
    shapes = {
        "nfc_bluebird": (BLUE, .49, 4, 1.26),
        "nfc_gull": (YELLOW, .37, 3, 1.07),
        "nfc_whitecap": (GREY, .64, 2, 2.65),
    }
    accent, radius, count, spread = shapes[spec["id"]]
    m.revolve([(-4.9,.74*radius),(-4.6,radius),(2.7,radius),(3.8,.78*radius),(4.7,.34*radius),(5,.025)],
              32, "token", "missile_body")
    for x in (-4.58, 1.95, 2.52):
        m.cylinder(0, 0, x, x+.31, radius*1.028, 32, "band", "x", m=accent)
    for i in range(count):
        m.plate([(-2.9,0),(-2.46,spread),(-1.65,spread),(.69,0)],-.07,.07,
                "swept vane", accent).rotate((1,0,0), math.tau*i/count)
    m.cylinder(0,0,-4.96,-4.75,radius*.79,24,"end cap","x",m=METAL)


BUILDERS = {
    "usaf_c17a": globemaster,
    "usaf_kc46a": pegasus,
    "usn_cmv22b": osprey,
    "usaf_fighter_peregrine": concept,
    "usn_fighter_petrel": concept,
}

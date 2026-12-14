"""Original support aircraft for the Pacific Lifeline campaign."""
import math

from build_transport_planes import _engine
from build_livery import stencil
from build_transport_gear import carriage
from build_air_subs import body_panel, duct, foil, landing_leg, loft, wing_panel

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
    # A patch crosses the nose's changes of curvature. Lift the top skin
    # enough to stay clear of the underlying facets at observer distance.
    glass = [(x, w+radius*.015, h+radius*.015, z) for x,w,h,z in sections]
    for side in SIDES:
        for corners in (
                [(.424, 5), (.458, 9), (.458, 54), (.425, 50)],
                [(.42, 50), (.45, 58), (.436, 76), (.402, 70)],
                [(.396, 53), (.417, 52), (.398, 72), (.372, 70)],
                [(.368, 55), (.392, 53), (.369, 70), (.348, 70)]):
            body_panel(m, length, glass, corners, side, "glazing", "cockpit windows", 10)
        body_panel(m, length, sections, [(.27, 75), (.31, 75), (.31, 114), (.27, 114)], side, METAL, "door", 4)
        body_panel(m, length, glass, [(.274, 77), (.306, 77), (.306, 112), (.274, 112)], side, paint, "door inset", 4)
        for x in (.225, -.17):
            body_panel(m, length, sections, [(x, 73), (x+.012, 73), (x+.012, 81), (x, 81)],
                       side, "glazing", "porthole", 4)
    return sections


def wing_mount(wing, span):
    """Root of the pylon inside the local airfoil, including sweep and dihedral."""
    for a, b in zip(wing, wing[1:]):
        if a[0] <= span <= b[0]:
            t = (span - a[0]) / (b[0] - a[0])
            lead, chord, height = [a[k] + (b[k] - a[k])*t for k in (1, 2, 3)]
            return lead - .22*chord, lead - .065*chord, height
    raise ValueError(f"pylon outside wing at span {span}")


def turbofan(m, x, y, z, r, wing, paint):
    # On a trijet the third cowling sits directly in the base of the fin.
    if wing:
        aft, fore, attach = wing_mount(wing, abs(y))
        pylon = [(aft, attach), (x-1.04*r, z+.42*r), (x+.58*r, z+.62*r),
                 (x+.46*r, z+1.08*r), (fore, attach)]
        m.vplate(pylon, y-.103*r, y+.103*r, "pylon", paint)
    cowl = [(-1.68, .42), (-1.18, .52), (-.98, .73), (-.58, .98),
            (.22, 1), (.83, .96), (1.06, .9), (1.16, .84)]
    m.revolve([(x+dx*r, rad*r) for dx, rad in cowl], 28, "fan cowling", paint).translate((0,y,z))
    duct(m, x+1.05*r, x+1.26*r, .902*r, .075*r, y, z, GREY, "intake rim")
    m.cylinder(y, z, x+1.16*r, x+1.178*r, .829*r, 32, "fan well", "x", m=DARK)
    centre = (x+1.194*r, y, z)
    for i in range(20):
        blade = m.plate([(x+1.185*r,y+.10*r), (x+1.224*r,y+.17*r),
                         (x+1.21*r,y+.82*r), (x+1.184*r,y+.81*r)],
                        z-.022*r, z+.022*r, "fan", METAL)
        blade.rotate((1,0,0), math.tau*i/20, centre)
    m.ellipsoid(x+1.2*r, y, z, .235*r, .18*r, .18*r, 12, 6, "hub", METAL)
    duct(m, x-1.86*r, x-1.38*r, .47*r, .052*r, y, z, METAL, "rear rim")
    m.cylinder(y, z, x-1.72*r, x-1.69*r, .41*r, 18, "exhaust", "x", m=DARK)


def globemaster(m, spec):
    L = spec["length_m"]
    shell = cabin(m, L, 3.58, 1.14, SKIN)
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
        for x, y, z in [(6.2, 7.6, -.7), (1.4, 15.8, -1.08)]:
            turbofan(m, x, side*y, z, 1.7, stations, SKIN)
        m.ellipsoid(-.6, side*3.47, -1.6, 9.5, 1.18, 1.73, 26, 10, "sponson", SKIN)
        for i in range(7):
            m.cbox(-5+i, 4.65*side, -1.63, .6, .055, .26, "vent", METAL)
        stencil(m, "US AIR FORCE", shell, 9.85, 7.86, 87, 8.3, side, DARK)
        for x in (-5.15, -.26):
            carriage(m, (x+.15, 3.43*side, -1.65), (x, 3.68*side, -5.03), .74, (3,))
    carriage(m, (17.5, 0, -2.75), (18.4, 0, -5.12), .65, (2,), nose=True)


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
        turbofan(m, 3.9, side*9.1, -3.61, 1.62, stations, GREY)
        stencil(m, "US AIR FORCE", shell, 8.29, 10.1, 66, 12, side, DARK)
        carriage(m, (-1.6, side*4.2, -1.49), (-2.2, side*4.4, -5.68), .69, (2, 2))
    carriage(m, (16.9, 0, -1.86), (17.42, 0, -5.82), .55, (2,), nose=True)
    m.ellipsoid(-16.6, 0, -.62, 2.68, .78, 1.21, 12, 8, "belly fairing", SKIN)
    m.rod((-16.8,0,-1.2), (-26.85,0,-2.37), .22, "stowed boom", METAL)
    m.rod((-25.8,0,-2.24), (-27.08,0,-2.38), .23, "paint band", YELLOW)
    for side in SIDES:
        m.fin(-22.8, 2.7, .86, 1.91, 1.95, cant=-side*.83, thickness=.10, z0=-1.95, m=SKIN)


def osprey(m, spec):
    """Pods and their rotors have matching local origins at the wing hinge."""
    L = spec["length_m"]
    marine = spec["id"] == "usmc_mv22b"
    air_force = spec["id"] == "usaf_cv22b"
    skin = BLUE if air_force else GREY if marine else SKIN
    flash = GREY if air_force else BLUE
    shell = cabin(m, L, 1.62, .74, skin)
    m.cbox(1, 0, 1.31, 4.25, 2.48, .71, "wing fairing", skin)
    for side in SIDES:
        stations = [(.01, 2.87, 4.3, 1.49, .63), (7.26, 2.6, 2.84, 1.82, .4)]
        foil(m, stations, material=skin, side=side)
        if marine or air_force:
            stencil(m, "MARINES" if marine else "USAF", shell, .27, 3.7, 82, 13, side, flash)
            for cabin_x in (-2.28, -1.26, -.24, .78, 1.8):
                body_panel(m, 1, shell, [(cabin_x, 53), (cabin_x+.41, 53),
                           (cabin_x+.41, 67), (cabin_x, 67)], side, "glazing", "portlight", 5)
            for z in [.08, .53]:
                m.rod((-6.31, side*.89, z), (-4.79, side*1.19, z-.44), .041, "ramp seam", METAL)
            if air_force:
                m.ellipsoid(-.54, side*1.78, -.68, 3.66, .51, .60, 16, 8, "outer blister", skin)
            else:
                m.vplate([(-6.66, 2.13), (-8.56, 2.13), (-8.58, 2.37), (-6.71, 2.37)],
                         side*3.23, side*3.25, "tail stripe", "hazard_red")
        panel_lines(m, stations, side, 7.26, flash)
        fin_flash(m, (-6.9,side*3.12,1.4), side, 0, .105, 1.64, flash)
        foil(m, [(.1, -5.27, 3.2, 1.16, .45), (3.38, -6.4, 2.5, 1.26, .35)], "tail", skin, side)
        m.fin(-6.1, 2.52, 1.55, 2.87, .8, y=side*3.12, z0=.55, thickness=.21, m=skin)
        m.fin(-6.86, 1.62, 1.59, .31, .10, y=side*3.12, z0=3.38, thickness=.24, m=flash)
        m.ellipsoid(-.55, side*1.55, -.66, 4.04, .58, .69, 18, 8, "sponson", skin)
        pivot = (1.32, side*7.52, 1.88)
        x, y, z = pivot
        mark = m.mark()
        m.revolve([(-1.6, .35), (-.88, .76), (.5, .78), (1.48, .69), (1.87, .51)],
                  20, "tilt pod", skin).translate(pivot)
        m.cylinder(y, z, x-1.76, x-1.52, .39, 18, "pod exhaust", "x", m=DARK)
        m.add_pivot("TiltPodPivot", pivot, m.since(mark))
        mark = m.mark()
        hub = (x+2.1,y,z)
        m.ellipsoid(*hub, .55, .47, .47, 16, 8, "prop hub", skin)
        for i in range(3):
            phase = math.tau*i/3+side*.22
            blade = m.plate([(x+2.06,y+.27),(x+2.35,y+.81),(x+2.13,y+5.55),(x+1.77,y+5.72),(x+1.82,y+.66)],
                            z-.074,z+.074,"blade", DARK)
            blade.rotate((1,0,0),phase,hub)
        m.add_pivot("TiltRotorPivot", pivot, m.since(mark))
        landing_leg(m, (-1.4,side*1.52,-.34), (-1.58,side*1.71,-2.16), .39)
    landing_leg(m, (5.2,0,-.97), (5.35,0,-2.26), .29, True)


def galaxy(m, spec):
    """The high cargo floor and long upper flight deck are separate continuous lofts."""
    L = spec["length_m"]
    shell = [(-37.5,.07,.08,3.8),(-33,.84,1.32,2.84),(-28,1.94,2.39,1.79),
             (-23,2.94,3.14,.94),(-18,3.6,3.55,.1),(-14.0,3.7,3.63,0),
             (21,3.7,3.63,0),(29.4,3.46,3.27,-.03),(33.5,2.97,2.56,-.25),
             (35.5,2.09,1.65,-.52),(37.13,1.02,.93,-.71),(37.5,.08,.12,-.77)]
    loft(m, shell, "lower cabin", SKIN, 44)
    roof = [(-24,.09,.1,3.46),(-20,1.8,1.15,3.12),(-15,2.86,1.79,2.61),
            (22,2.86,1.79,2.61),(26,2.71,1.77,2.57),(29.3,2.28,1.45,2.23),
            (31.5,1.3,.89,1.97),(32,.1,.12,1.8)]
    loft(m, roof, "upper cabin", SKIN, 36)
    m.fin(-16,17.9,5.6,13.97,14.6,z0=3.18,thickness=.81,m=SKIN)
    m.fin(-30.44,5.65,5.48,.71,.60,z0=16.91,thickness=.84,m=BLUE)
    stations = [(1.55,9.0,18.19,3.82,2.04),(7.56,5.36,14.87,3.6,1.78),
                (23.3,-3.36,8.41,2.24,1.12),(32.4,-8.95,4.75,1.48,.61),
                (33.8,-10.1,3.68,1.46,.38),(33.95,-10.5,3.24,1.48,.25)]
    for side in SIDES:
        for corners in [[(.365,6),(.395,8),(.396,53),(.364,48)],
                        [(.36,47),(.392,58),(.374,74),(.333,67)],
                        [(.353,49),(.327,65),(.302,64),(.317,52)]]:
            body_panel(m,L,roof,corners,side,"glazing","cockpit",9)
        for x in (-.14,-.064,.13,.20,.26,.28):
            body_panel(m,L,roof,[(x,55),(x+.006,55),(x+.006,67),(x,67)],side,"glazing","porthole",5)
        body_panel(m,L,shell,[(.33,57),(.335,57),(.368,132),(.362,132)],side,METAL,"visor",12)
        body_panel(m,L,shell,[(.20,78),(.22,78),(.22,110),(.20,110)],side,BLUE,"crew door",8)
        foil(m,stations,material=SKIN,side=side)
        panel_lines(m,stations,side,33.8,BLUE)
        for x,y,z in [(7.2,10.7,-.65),(.11,22.56,-1.18)]:
            turbofan(m,x,y*side,z,1.82,stations,SKIN)
        m.ellipsoid(-2,3.57*side,-1.81,11.81,1.32,1.86,28,12,"sponson",SKIN)
        foil(m,[(.001,-25.79,11.37,16.4,1.18),(11.3,-33.68,4.63,16.14,.42)],"T tail",SKIN,side)
        fin_flash(m,(-26.12,0,4.3),side,0,.405,7.49,BLUE)
        stencil(m, "US AIR FORCE", shell, 17.32, 13.4, 66, 12, side, DARK)
        for x in (-7.21, 1.82):
            carriage(m, (x+.4, side*3.48, -1.92), (x, side*3.84, -5.56), .84, (2, 4))
    carriage(m, (24.23, 0, -2.6), (24.86, 0, -5.66), .74, (4,), nose=True)


def hercules(m, spec):
    L = spec["length_m"]
    cabin(m,L,1.98,.86,SKIN)
    m.fin(-7.4,8.3,2.38,6.82,6.16,z0=1.12,thickness=.35,m=SKIN)
    m.fin(-13.48,2.68,2.47,.46,.37,z0=7.77,thickness=.38,m=BLUE)
    m.ellipsoid(2,0,1.39,5.1,2.19,1.04,26,10,"saddle",SKIN)
    stations = [(.5,4.29,5.97,1.72,.97),(6.1,4.12,5.74,1.88,.74),
                (10.81,3.46,4.62,1.98,.56),(17.5,2.17,3.34,2.15,.37),
                (19.32,1.55,2.36,2.18,.25),(20.19,1.1,1.86,2.2,.17)]
    for side in SIDES:
        foil(m,stations,material=SKIN,side=side)
        panel_lines(m,stations,side,19.8,BLUE)
        for x,y,z,phase in [(5.87,5.12,1.32,.2),(5.1,10.14,1.51,.51)]:
            _engine(m,x,y*side,z,7.1,.81,2.11,6,side*phase,SKIN,WHITE)
        m.ellipsoid(-.79,1.8*side,-1.06,4.94,.81,.87,24,9,"sponson",SKIN)
        foil(m,[(.06,-9.45,5.28,1.55,.6),(5.1,-11.9,3.51,1.93,.38),
                (8,-13.4,2.6,2.01,.21)],"tail",SKIN,side)
        fin_flash(m,(-12.11,0,2.1),side,0,.175,3.76,BLUE)
        carriage(m,(-1.92,1.86*side,-1.17),(-2.22,2.04*side,-2.65),.55, (1, 1))
    carriage(m,(10.92,0,-1.27),(11.5,0,-2.74),.46, (2,), nose=True)


def runway_jet(m, spec):
    """A blue-striped Navy twinjet and an Air Force tanker with four underwing engines."""
    L = spec["length_m"]
    navy = spec["id"] == "usn_c40a"
    paint = WHITE if navy else SKIN
    span = 17.88 if navy else 19.94
    cabin_radius = 1.88 if navy else 1.96
    body = cabin(m,L,cabin_radius,.53,paint)
    # Segments follow the curved surface so the stripe doesn't disappear on the tail.
    for side in SIDES:
        for a,b in [(-.382,-.32),(-.32,-.245),(-.245,-.19),(-.19,.265),(.265,.346)]:
            body_panel(m,L,body,[(a,76),(b,76),(b,84),(a,84)],side,BLUE,"cheatline",6)
        if navy:
            for i in range(26):
                if i not in [4,15]:
                    x = -.262+i*.0202
                    m.ellipsoid(x*L,side*(1.92 if x>-.196 else 1.86),.365,.143,.086,.216,9,5,"window","glazing")
        # The main wing and horizontal tail use different sweep and tip profiles.
        if navy:
            stations = [(1.2,3.05,7.93,-1.42,.94),(7.07,.17,5.23,-.73,.63),
                        (14.89,-3.67,2.42,.1,.32),(16.87,-4.63,1.9,.42,.2),
                        (17.31,-4.92,1.62,.88,.16),(span,-5.94,.92,2.97,.11)]
            turbofan(m,2.4,5.49*side,-2.64,1.14,stations,GREY)
        else:
            stations = [(1.12,5.1,10.18,-1.21,1.1),(7.09,.96,7.16,-.69,.87),
                        (14.24,-4.01,4.41,.13,.54),(18.59,-6.83,2.62,.71,.32),
                        (span,-7.71,1.98,.93,.22)]
            for x,y,z in [(3,6.53,-3.17),(-2.58,13.78,-2.2)]:
                turbofan(m,x,y*side,z,1.14,stations,SKIN)
        foil(m,stations,material=GREY if navy else SKIN,side=side)
        panel_lines(m,stations,side,span*.92,BLUE)
        foil(m,[(.4,-L*.32,L*.147,.77,.65),(span*.40,-L*.437,L*.065,1.68,.21)],
             "tail",paint,side)
        fin_flash(m,(-L*.416,0,2.37),side,0,.21,L*.103,BLUE if navy else GREY)
        stencil(m, "NAVY" if navy else "US AIR FORCE", body, .139*L,
                3.88 if navy else 9.6, 56 if navy else 63, 12.5, side, DARK)
        carriage(m, (-.034*L, side*2.6, -1.44), (-.062*L, side*2.98, -4.09 if navy else -4.61),
                 .57, (2,) if navy else (2, 2))
    carriage(m,(.32*L,0,-1.45),(.35*L,0,-4.2 if navy else -4.72),.46, (2,), nose=True)
    m.fin(-.224*L,.243*L,.07*L,L*.201,L*.172,thickness=.42,z0=.82,m=paint)
    m.fin(-.395*L,.075*L,.07*L,.49,.008*L,thickness=.46,z0=.73+L*.201,m=BLUE)
    m.ellipsoid(-.37,0,-1.58,L*.16,2.12,.76,22,8,"keel",paint)
    if not navy:
        m.ellipsoid(-.309*L,0,-.63,2.35,.82,.97,18,8,"housing",SKIN)
        m.rod((-.31*L,0,-1.41),(-.542*L,0,-1.93),.17,"stowed boom",METAL)
        m.rod((-.523*L,0,-1.86),(-.546*L,0,-1.94),.196,"band",YELLOW)
        for side in SIDES:
            m.fin(-.48*L,2.1,.82,1.44,.84,cant=side*.91,thickness=.08,z0=-1.85,m=SKIN)


BUILDERS = {
    "usaf_c17a": globemaster,
    "usaf_kc46a": pegasus,
    "usn_cmv22b": osprey,
    "usmc_mv22b": osprey,
    "usaf_cv22b": osprey,
    "usaf_c5m": galaxy,
    "usaf_c130j30": hercules,
    "usaf_kc135r": runway_jet,
    "usn_c40a": runway_jet,
}

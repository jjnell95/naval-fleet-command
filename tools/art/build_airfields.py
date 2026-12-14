"""Original, shared shore-station art for the two eras, with no real installation layout.

The strip, shoulder lights, apron and tower read in the small observer pane. Close
views add stand markings, small edge lamps and ground equipment. The artwork does not add actors to the chart.
"""
import math

WHITE = "marking_white"
YELLOW = "marking_yellow"
ROOF = "hangar_cladding"
DARK = "deck_non_skid"
EDGE = "runway_lights"
BLUE = "taxi_lights"
WARM = "terminal_glow"
RW = -132.0
TAXI = 13.0


def stripe(m, x0, y0, x1, y1, width, level, mat):
    """An angled strip with a single flat upper face."""
    length = math.hypot(x1 - x0, y1 - y0)
    dx = (y1 - y0) * width / (2 * length)
    dy = (x0 - x1) * width / (2 * length)
    m.plate([(x0 + dx, y0 + dy), (x1 + dx, y1 + dy), (x1 - dx, y1 - dy), (x0 - dx, y0 - dy)],
            level - .13, level, "stripe", mat)


def lamp(m, x, y, colour):
    """A dark foot and a luminous lens. Clear the adjacent shoulder."""
    m.cbox(x, y, .33, 1.32, 1.15, .70, "light foot", DARK)
    m.cbox(x, y, .95, 1.1, .92, .58, "lens", colour)


def strip(m):
    m.prism(-1350, 1350, -344, 344, -5, 0, 7, "verge", "field_turf")
    m.box(-1270, 1270, RW - 54, RW + 54, -.4, .33, "shoulders", "earth_dark")
    m.box(-1240, 1240, RW - 38, RW + 38, .25, .78, "strip", "asphalt")
    for sign in (-1, 1):
        y = RW + sign * 34
        m.cbox(0, y, .93, 2410, 1.55, .2, "edge line", WHITE)
        for x in range(-1220, 1221, 61):
            lamp(m, x, RW + sign * 42, EDGE)
        for i in range(6):
            m.cbox(sign * 1140, RW + (i - 2.5) * 10, .98, 83, 5.7, .21, "threshold", WHITE)
        for side in (-1, 1):
            for x, width in [(994, 5.5), (909, 10), (755, 5.5), (675, 5.5)]:
                m.cbox(sign * x, RW + side * 20, .98, 49, width, .21, "distance bars", WHITE)
        for y in range(-30, 31, 10):
            lamp(m, sign * 1243, RW + y, WARM)
    for x in range(-1050, 1051, 75):
        m.cbox(x, RW, .93, 41, 1.65, .20, "centre line", WHITE)


def taxiway(m, retro):
    left, right = (-740, 538) if retro else (-855, 810)
    m.box(-1180, 1180, TAXI - 22, TAXI + 22, -.1, .30, "taxiway", "taxi_pavement")
    m.box(left, right, TAXI + 16, 306, -.12, .52, "apron", "apron_slab")
    for x in (-1157, -637, -120, 390, 822, 1157):
        x0 = x if abs(x) > 1100 else x - 94
        stripe(m, x0, RW + 38, x, TAXI, 44, .46, "taxi_pavement")
        stripe(m, x0, RW + 40, x, TAXI, 2.85, .76, YELLOW)
    m.cbox(0, TAXI, .64, 2310, 1.3, .10, "taxi line", YELLOW)
    for x in range(-1160, 1161, 80):
        if x < left or x > right:
            lamp(m, x, TAXI + 25, BLUE)
        lamp(m, x, TAXI - 26, BLUE)
    for x in range(left + 64, right - 20, 112):
        stripe(m, x, TAXI, x, 131, .91, .61, YELLOW)
        m.cbox(x, 131, .61, 25, 1.32, .09, "stand", YELLOW)
        m.cbox(x, 174, .62, 86, 1.24, .12, "stop bar", "concrete")
        for sign in (-1, 1):
            # Bay corners and parking box keep the apron legible at eye level.
            m.cbox(x + sign * 46, 102, .57, .67, 79, .08, "bay line", YELLOW)
            m.cbox(x + sign * 39, 63, .58, 14, .7, .09, "bay corner", YELLOW)
            m.cbox(x + sign * 38, 142, .58, 16, .7, .09, "bay corner", YELLOW)
    m.box(-1075, 1063, 312, 328, -.09, .32, "service road", "taxi_pavement")


def hangar(m, x, y, width, retro):
    half = width * .5
    height = 22 if retro else 29
    m.box(x - half, x + half, y, y + 99, .42, height, "shed", "array_face")
    m.cbox(x, y - .5, height * .42, width * .87, 1.9, height * .80, "door recess", DARK)
    for s in (-1, 1):
        for i in range(3):
            door = x + s * width * (.15 + i * .108)
            m.cbox(door, y - 1.7, height * .425, width * .1, 1, height * .77, "door", ROOF)
        m.cbox(x + s * width * .443, y - 1, height * .46, 2.2, 3.8, height * .93, "jamb", "concrete")
    m.cbox(x, y - 1, height * .89, width * .85, 2, 2.4, "window recess", DARK)
    for i in range(12):
        m.cbox(x + (i - 5.5) * width * .069, y - 2, height * .89,
               width * .063, .54, 1.91, "skylight", WARM if i % 4 else "glazing")
    for i in range(-3, 4):
        m.cbox(x + i * width * .102, y - 2.25, height * .425, .54, .35, height * .77, "upright", "concrete")
    m.cbox(x, y - 2.49, height * .59, width * .77, .25, 1.36, "door windows", "glazing")
    if retro:
        # Low barrel roof on the older sheds.
        section = [(x + (half + 2) * math.cos(i * math.pi / 12),
                    height - .5 + 12 * math.sin(i * math.pi / 12)) for i in range(13)]
    else:
        section = [(x - half - 3, height - .5), (x + half + 3, height - .5),
                   (x + half + 3, height + 2), (x, height + 9), (x - half - 3, height + 2)]
    m.vplate(section, y - 4, y + 101, "roof", ROOF)
    for dy in (9, 41, 73):
        m.vplate(section, y + dy, y + dy + 4, "rib", "concrete").translate((0, 0, .85))


def control(m, x, y, retro):
    h = 51 if retro else 71
    m.cbox(x, y + 3, 8.1, 82, 53, 16, "offices", "array_face")
    m.cbox(x, y - 24, 10.4, 77, 2, 4.2, "offices", WARM)
    m.cbox(x, y, 17, 87, 60, 2.3, "cornice", ROOF)
    m.prism(x - 13, x + 13, y - 13, y + 13, 16, h, 4, "tower", "concrete")
    for level in (h - 12, h - 2):
        m.cylinder(x, y, level, level + 3.8, 13, 10, "band", m="hazard_red" if retro else DARK)
    m.cylinder(x, y, h, h + 6, 14, 10, "gallery", r_top=21, m=WHITE)
    m.cylinder(x, y, h + 6, h + 17, 18, 10, "cab", r_top=22, m="tower_glass")
    m.cylinder(x, y, h + 17, h + 20, 24, 10, "canopy", m=DARK)
    m.cylinder(x, y, h + 20, h + 36, 1.4, 6, "mast", m=DARK)
    m.cbox(x, y, h + 37, 4, 4, 4, "beacon", WARM)


def tug(m, x, y):
    m.cbox(x, y, 1.52, 5.6, 2.46, 1.08, "tractor", YELLOW)
    m.cbox(x - 1, y, 2.6, 2.24, 2.3, 1.13, "cab", "glazing")
    m.cbox(x - 1, y, 3.24, 2.48, 2.49, .22, "roof", "concrete")
    m.cbox(x - 1, y, 3.51, .38, .49, .32, "beacon", WARM)
    for off in (-1.79, 1.79):
        m.cylinder(x + off, 1.07, y - 1.32, y + 1.32, .54, 8, "wheel", axis="y", m="rubber")


def facilities(m, retro):
    # Vary the visible roofline, number of stands and terminal for each era.
    bays = [-627, -480, -333, 137, 285, 433] if retro else [-737, -538, -339, 273, 470, 667]
    for n, x in enumerate(bays):
        hangar(m, x, 196, 131 if retro else 172, retro)
        if n % 2:
            for k in range(3):
                m.cbox(x - 34 + k * 18, 158, 4, 14, 10, 7, "crate", "hazard_red" if k == 0 else DARK)
    control(m, -118, 247, retro)
    for x in (-166, -56, 126):
        tug(m, x, 152)
        m.cbox(x + 8.0, 152, 1.37, 5.6, 2.15, .53, "cargo cart", ROOF)
        for off in (-1.77, 1.77):
            m.cylinder(x + 8.0 + off, .86, 150.84, 153.16, .34, 8, "wheel", axis="y", m="rubber")
        for off in (-1.68, 0, 1.68):
            m.cbox(x + 8.0 + off, 152, 2.34, 1.63, 1.77, 1.4, "cargo", "array_face")
    if not retro:
        m.cbox(67, 246, 11, 193, 81, 22, "terminal", "concrete")
        m.cbox(67, 246, 25, 189, 78, 9, "upper floor", "glazing")
        for x in range(-23, 161, 6):
            m.cbox(x, 207, 25, .8, 2, 9, "mullion", ROOF)
            if x % 5 != 0:
                m.cbox(x + 3, 206, 25, 5.22, .42, 4.1, "lit window", WARM)
        m.cbox(67, 246, 31, 205, 86, 3, "sunshade", ROOF)
        for i in range(5):
            m.cbox(-16 + 40 * i, 231, 35, 7, 53, 5, "roof lights", "array_face")
    for x in (-970, 940):
        m.cbox(x, 213, .17, 191, 218, .38, "yard", "earth_dark")
        for i in (-1, 0, 1):
            m.cylinder(x + 52 * i, 233, .34, 19, 22, 16, "tank", m="array_face")
            m.cylinder(x + 52 * i, 233, 19, 23, 22.5, 16, "lid", r_top=13, m=WHITE)
        m.cbox(x, 155, 6.3, 111, 37, 12, "stores", "concrete")
        m.cbox(x, 155, 13, 117, 41, 2, "cover", ROOF)
    for x in ([-554, -404, -218, 211, 357] if retro else [-638, -440, -238, 185, 370, 569]):
        m.cylinder(x, 187, .35, 35, 1.3, 6, "pole", m=DARK)
        m.cbox(x, 187, 34, 18, 5.5, 4.8, "light hood", DARK)
        m.cbox(x, 184, 34, 16, 2.5, 3.6, "floodlight", WARM)


def build(m, spec):
    retro = spec["id"] == "cw90_airfield"
    strip(m)
    taxiway(m, retro)
    facilities(m, retro)


BUILDERS = {"cw90_airfield": build, "shore_air_station": build}

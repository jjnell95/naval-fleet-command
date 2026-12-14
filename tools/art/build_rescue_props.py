"""Build the observer's original rescue basket, seated rider and deck attendant.

    python3 tools/art/build_rescue_props.py

Local pivots are in metres. The two figures have independent shoulders,
elbows, hips, knees and feet, posed by world_rescue_crew.gd.
"""
from pathlib import Path

from artkit import Model

DARK = "boot_topping"
SUIT = "insignia_blue"
ALLOY = "airframe_light"
STEEL = "titanium"
ORANGE = "rescue_orange"
YELLOW = "marking_yellow"
WHITE = "marking_white"
SIDES = (-1, 1)


def basket(m):
    first = m.mark()
    for side in SIDES:
        # Two flotation collars with grab handles and white reflective bands.
        y = side * .408
        m.cylinder(y, .558, -.704, .704, .079, 14, "float", "x", m=ORANGE)
        for x in (-.54, .54):
            m.cylinder(y, .558, x-.056, x+.056, .082, 14, "band", "x", m=WHITE)
            m.rod((x, y, .599), (x, 0, 1.31), .018, "sling", STEEL)
            m.rod((x, 0, 1.31), (0, 0, 1.54), .024, "sling", STEEL)
        for x in (-.76, .76):
            m.rod((x, y*.85, .053), (x, y, .56), .033, "post", ALLOY)
        m.rod((-.763, y*.85, .05), (.763, y*.85, .05), .035, "runner", ALLOY)
        m.rod((-.79, y, .55), (.79, y, .55), .036, "rail", ALLOY)
        m.rod((.76*side, -.404, .55), (.76*side, .404, .55), .036, "rail", ALLOY)
        m.rod((.76*side, -.34, .05), (.76*side, .34, .05), .032, "rail", ALLOY)
        for i in range(-7, 8):
            m.rod((.1*i, y*.85, .064), (.1*i, y, .526), .011, "webbing", STEEL, 4)
            if abs(i) < 4:
                m.rod((side*.76, i*.085, .064), (side*.76, i*.10, .528), .011, "webbing", STEEL, 4)
        for i in range(1, 5):
            r = y*(.85+.03*i)
            m.rod((-.76, r, .05+.1*i), (.76, r, .05+.1*i), .009, "webbing", STEEL, 4)
            m.rod((.76*side, -r, .05+.1*i), (.76*side, r, .05+.1*i), .009, "webbing", STEEL, 4)
    m.cbox(0, 0, .069, 1.47, .685, .052, "pan", DARK)
    m.cbox(-.415, 0, .135, .515, .638, .10, "seat", ORANGE)
    m.cylinder(0, 0, 1.48, 1.64, .069, 10, "swivel", m=YELLOW)
    m.add_pivot("basket", (0, 0, 0), m.since(first))


def torso(m, helper):
    """Immersion suit, flotation collar, webbing, helmet and goggles."""
    jersey = YELLOW if helper else ORANGE
    m.ellipsoid(.0, 0, .026, .145, .192, .139, 14, 8, "seat", SUIT)
    m.ellipsoid(.0, 0, .302, .151, .219, .285, 16, 10, "jersey", SUIT)
    m.ellipsoid(-.089, 0, .342, .096, .20, .245, 14, 8, "back pad", jersey)
    m.cylinder(0, 0, .50, .699, .087, m=DARK)
    for side in SIDES:
        y = side*.109
        m.ellipsoid(.063, y, .351, .125, .103, .216, 14, 8, "flotation cell", jersey)
        m.rod((-.095, y, .49), (.083, y, .518), .063, "shoulder", jersey, 10)
        m.cbox(-.167, y*.72, .38, .018, .056, .181, "vest tape", WHITE)
        m.rod((.145, y, .504), (.193, y, .363), .032, "reflector", WHITE)
        m.cbox(.175, y, .307, .048, .136, .109, "pocket", jersey)
        m.cbox(.185, y, .332, .042, .14, .025, "flap", DARK)
        m.rod((-.123, y, .103), (-.132, y, .176), .023, "loop", DARK)
    for height, width, length in [(.187, .314, .433), (.095, .295, .392)]:
        m.prism(-width*.5, width*.53, -length*.5, length*.5, height-.024, height+.024, 0, "belt", DARK)
        m.cbox(width*.54, 0, height, .021, .074, .049, "buckle", STEEL)
    # Close fitting hood, wrap-around lens, cranial shell, band and ear cups.
    m.ellipsoid(.036, 0, .70, .125, .101, .142, 18, 10, "hood", DARK)
    m.ellipsoid(.042, 0, .763, .151, .137, .127, 20, 12, "helmet", WHITE if helper else YELLOW)
    m.ellipsoid(.10, 0, .767, .145, .137, .035, 16, 8, "peak", WHITE if helper else YELLOW)
    m.ellipsoid(.13, 0, .714, .082, .132, .068, 16, 8, "surround", DARK)
    m.ellipsoid(.149, 0, .719, .082, .116, .051, 18, 8, "visor", "glazing")
    for side in SIDES:
        m.cylinder(.011, .703, .102*side-.031, .102*side+.031, .075, 12, "ear", "y", m=DARK)
        m.cylinder(.011, .703, .133*side-.018, .133*side+.018, .054, 12, "ear shell", "y", m=STEEL)
        m.rod((-.025, .132*side, .712), (-.030, .13*side, .791), .012, "band", DARK)
        m.rod((.022, .110*side, .681), (.115, .057*side, .596), .018, "strap", DARK)
    if helper:
        m.rod((.04, .141, .679), (.19, .081, .627), .008, "microphone", DARK)
        m.ellipsoid(.184, .079, .626, .03, .021, .021, 10, 6, "mic", DARK)


def people(m):
    for person, helper in [("rider", False), ("guide", True)]:
        first = m.mark()
        torso(m, helper)
        m.add_pivot(person+"Body", (0, 0, 0), m.since(first))
        for side in ("L", "R"):
            for joint, length, top, end in [
                    ("Thigh", .437, .11, .079), ("Leg", .420, .083, .059),
                    ("Arm", .322, .083, .060), ("Sleeve", .306, .062, .046)]:
                first = m.mark()
                m.cylinder(0, 0, -length, 0, end, 12, joint, r_top=top, m=SUIT)
                m.ellipsoid(0, 0, 0, top, top, top, 12, 8, joint, SUIT)
                if joint == "Arm":
                    m.cylinder(0, 0, -.198, -.132, .076, 12, "band", m=WHITE)
                if joint == "Leg":
                    m.cylinder(0, 0, -.327, -.282, .073, 12, "band", m=WHITE)
                if joint == "Sleeve":
                    m.ellipsoid(0, 0, -length-.024, .057, .050, .097, 12, 8, "glove", DARK)
                    m.ellipsoid(.042, 0, -length, .030, .045, .047, 10, 6, "thumb", DARK)
                    m.cylinder(0, 0, -length+.025, -length+.048, .054, 10, "cuff", m=WHITE)
                m.add_pivot(person+joint+side, (0, 0, 0), m.since(first))
            first = m.mark()
            m.ellipsoid(.056, 0, -.016, .158, .065, .072, 14, 7, "boot", DARK)
            m.cbox(.061, 0, -.076, .271, .127, .042, "sole", DARK)
            m.cylinder(0, 0, -.031, .088, .071, 12, "boot", m=DARK)
            m.add_pivot(person+"Foot"+side, (0, 0, 0), m.since(first))


def cabin(m):
    first = m.mark()
    # A recessed opening, grab handles, hatch lamp and yellow tread.
    m.cbox(-.48, .686, -.939, 1.76, .053, 1.86, "opening", DARK)
    for x in (-1.363, .406):
        m.cbox(x, .864, -.94, .092, .74, 1.89, "jamb", ALLOY)
        m.cbox(x, .489, -.94, .028, .02, 1.73, "seal", DARK)
        m.cylinder(x, .441, -1.529, -.31, .026, 10, "handle", m=YELLOW)
        for z in (-1.529, -.31):
            m.rod((x, .44, z), (x, .55, z), .027, "standoff", STEEL)
        for i in range(7):
            m.cylinder(x+.035, -.13-.266*i, .481, .505, .009, 6, "fastener", "y", m=STEEL)
    m.cbox(-.48, .855, -1.85, 1.88, .73, .085, "sill", STEEL)
    m.cbox(-.48, .481, -1.845, 1.83, .034, .069, "edge", YELLOW)
    m.cbox(-.48, .838, -.032, 1.86, .69, .113, "header", ALLOY)
    m.cbox(-.48, .562, -.132, .71, .079, .065, "lamp", WHITE)
    m.cbox(-.48, .614, -.189, 1.71, .058, .035, "liner", STEEL)
    # Straps, folded jump seats and a stowed medical pack in the cabin.
    for x in (-1.20, -.855, .28):
        m.cbox(x, .623, -.827, .043, .019, 1.22, "webbing", STEEL)
        m.cbox(x, .58, -1.031, .069, .048, .054, "clip", ALLOY)
    m.prism(-1.288, -.741, .558, .66, -1.78, -1.135, .037, "pack", ORANGE)
    for z in (-1.693, -1.25):
        m.cbox(-1.014, .553, z, .51, .018, .051, "strap", DARK)
    m.cbox(-1.018, .548, -1.405, .177, .017, .044, "patch", WHITE)
    m.cbox(-1.018, .548, -1.405, .044, .017, .177, "patch", WHITE)
    m.add_pivot("door", (0, 0, 0), m.since(first))


def build():
    m = Model()
    basket(m)
    people(m)
    cabin(m)
    first = m.mark()
    m.cbox(0, .39, .147, .21, .94, .118, "arm", ALLOY)
    m.cylinder(0, 0, 0, .132, .099, 12, m=YELLOW)
    m.cylinder(0, .201, -.297, .297, .164, 16, "housing", "x", m=ALLOY)
    m.add_pivot("winch", (0, 0, 0), m.since(first))
    path = Path(__file__).resolve().parents[2] / "assets/observer/rescue.glb"
    path.parent.mkdir(parents=True, exist_ok=True)
    print(path.name, m.export(path, normalise=False))


if __name__ == "__main__":
    build()

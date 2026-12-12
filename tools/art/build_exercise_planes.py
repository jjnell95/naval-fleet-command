"""Original Exercise Fleet aircraft, drawn in metres with the nose along +X."""

import math

from build_air_subs import body_panel, foil, glazed_panel, landing_leg, loft, wing_panel
from build_transport_planes import _propeller, _vertical_foil


WHITE = "marking_white"
BLUE = "insignia_blue"
GOLD = "marking_yellow"


def swiftwing(model, spec):
    """A tandem-seat pusher with a short cockpit pod between two full-length tail booms."""
    length = spec["length_m"]
    body = [(x * length, width, height, z) for x, width, height, z in [
        (-.205, .29, .30, .00), (-.175, .53, .52, .00), (-.10, .68, .66, .00),
        (.02, .73, .75, -.02), (.15, .70, .72, -.02), (.24, .61, .61, -.03),
        (.34, .48, .46, -.10), (.44, .28, .26, -.13), (.50, .028, .03, -.14)]]
    pod = loft(model, body, "cockpit pod", GOLD, 28)
    # The dark belly sweeps around the nose; the cockpit and fin caps repeat that colour.
    pod.face_materials = [
        BLUE if pod.verts[list(face), 2].mean() < -.30 else GOLD for face in pod.faces
    ]
    canopy_x, canopy_length = 1.43, 4.48
    canopy_width, canopy_height, sill = 1.34, .81, .46
    glazing = []
    for i in range(25):
        t = i / 24
        r = max(.012, math.sin(math.pi*t)**.65)
        glazing.append((canopy_x+(t-.5)*canopy_length, r*canopy_width*.5, r*canopy_height, sill))
    glass = loft(model, glazing, "tandem canopy", "trainer_glass", 32)
    # Front and rear windshields have a deeper tint than the two sliding lights.
    glass.face_materials = ["glazing" if glass.verts[list(f), 0].mean() > canopy_x + .29*canopy_length
                            or glass.verts[list(f), 0].mean() < canopy_x - .29*canopy_length
                            else "trainer_glass" for f in glass.faces]
    for fraction, width in ((.21, .023), (.50, .034), (.79, .033)):
        x = canopy_x + (fraction - .5) * canopy_length
        radius = math.sin(math.pi * fraction) ** .65
        bow = [(x, .505 * canopy_width * radius * math.cos(angle),
                sill + 1.005 * canopy_height * radius * math.sin(angle))
               for angle in [math.pi * i / 20 for i in range(21)]]
        for a, b in zip(bow, bow[1:]):
            model.rod(a, b, width, "canopy bow", WHITE, 8)

    for side in (-1, 1):
        # The cream shoulder flash widens around the cabin and disappears into the blue belly.
        body_panel(model, length, body, [(-.142, 87), (.081, 72), (.430, 91), (.027, 103)],
                     side, WHITE, "swept shoulder flash")
        body_panel(model, length, body, [(-.135, 108), (.023, 104), (.408, 95), (.002, 115)],
                     side, BLUE, "fuselage cheatline")
        model.ellipsoid(.88, side*.71, .31, .13, .026, .032, 16, 6,
                        "canopy latch", "titanium")
        wing = [(.34, 1.58, 3.20, -.12, .36), (2.13, 1.18, 2.67, -.09, .29),
                (4.52, .50, 1.89, .05, .19), (4.79, .41, 1.81, .07, .18),
                (5.05, .32, 1.73, .10, .17), (6.00, -.03, 1.35, .20, .12),
                (6.39, -.32, .88, .25, .08)]
        foil(model, wing[:3], "ivory wing", WHITE, side)
        foil(model, wing[2:4], "navy recognition band", BLUE, side)
        foil(model, wing[3:5], "gold tip pinstripe", GOLD, side)
        foil(model, wing[4:6], "outboard panel", WHITE, side)
        foil(model, wing[5:], "clipped tip cap", BLUE, side)
        wing_panel(model, wing, [(.39, .03), (4.51, .03), (4.51, .18), (.39, .56)],
                   side, GOLD, "tapered leading edge")
        wing_panel(model, wing, [(2.21, .83), (5.92, .75), (5.92, .765), (2.21, .845)],
                   side, BLUE, "aileron joint")
        # A port-wing race number faces aft; starboard carries the school's paired insignia bars.
        if side == 1:
            wing_panel(model, wing, [(2.76, .38), (3.63, .38), (3.60, .46), (2.76, .46)],
                       side, BLUE, "flight school number")
            wing_panel(model, wing, [(3.42, .46), (3.60, .46), (3.20, .77), (2.98, .77)],
                       side, BLUE, "flight school number")
        else:
            for y in (2.72, 3.10):
                wing_panel(model, wing, [(y,.38),(y+.21,.38),(y+.39,.72),(y+.18,.72)],
                           side, BLUE, "flight school insignia")
        model.ellipsoid(-.72, side*6.38, .25, .14, .047, .042, 16, 8,
                        "tip navigation lens", "hazard_red" if side == 1 else "signal_cyan")

        boom_y = side * 2.03
        boom = [(-.494 * length, .045, .09, .32), (-4.84, .13, .19, .28),
                (-3.52, .21, .23, .16), (-2.05, .26, .27, .08),
                (-.74, .39, .40, -.01), (.46, .38, .39, -.05),
                (1.24, .23, .28, -.06), (1.58, .03, .06, -.10)]
        fairing = loft(model, boom, "tail boom", GOLD, 28)
        fairing.face_materials = [BLUE if fairing.verts[list(f), 2].mean() < -.08 else GOLD
                                  for f in fairing.faces]
        fairing.translate((0, boom_y, 0))
        fin = [(.20, -3.28, 2.05, .26), (.66, -3.72, 1.54, .22), (1.42, -4.26, 1.04, .16),
               (1.58, -4.37, .93, .15), (1.85, -4.53, .78, .12), (2.11, -4.83, .46, .08)]
        _vertical_foil(model, fin[:3], boom_y, "twin tail", BLUE)
        _vertical_foil(model, fin[2:4], boom_y, "ivory fin flash", WHITE)
        _vertical_foil(model, fin[3:5], boom_y, "upper tail", BLUE)
        _vertical_foil(model, fin[4:], boom_y, "gold fin cap", GOLD)
        foil(model, [(0, -4.37, .98, 1.62, .14), (2.07, -4.39, .92, 1.62, .12)],
             "raised tail bridge", WHITE, side)

    # The open slot behind the pod exposes a single pusher. Its pivot animates in the viewer.
    model.cylinder(0, .04, -2.41, -2.13, .30, 20, "pusher hub", "x", m="titanium")
    _propeller(model, -2.43, 0, .04, 1.07, 4, math.pi / 4, GOLD)
    landing_leg(model, (3.08, 0, -.47), (3.03, 0, -1.27), .244, nose=True)
    for side in (-1, 1):
        landing_leg(model, (-.30, side*2.02, -.24), (-.56, side*2.18, -1.21), .30)
        for i in range(4):
            model.cbox(-1.49 + i * .13, side * .60, .02, .073, .10, .34,
                       "engine cooling slot", "rubber")


def _float(model, y):
    """A hard-chined float with a raised nose, a step in the keel and recessed wheels."""
    sections = [(-4.26, .055, -.01, .10), (-3.85, .23, -.01, .27),
                (-2.78, .35, -.05, .36), (-.40, .48, -.06, .40),
                (-.38, .48, -.28, .40), (1.82, .48, -.23, .40),
                (2.88, .40, -.08, .43), (3.75, .24, .24, .51),
                (4.11, .052, .50, .58)]
    z = -2.33
    verts, faces, colors = [], [], []
    for x, w, keel, deck in sections:
        # Two chines and a slightly crowned walkable lid.
        shoulder = .45 * keel + .55 * deck
        section = [(0, keel), (.80 * w, keel + .08), (w, shoulder), (.79 * w, deck),
                   (0, deck + .04), (-.79 * w, deck), (-w, shoulder), (-.80 * w, keel + .08)]
        verts.extend((x, y + across, z + level) for across, level in section)
    n = 8
    for i in range(len(sections) - 1):
        for j in range(n):
            a, b = i * n + j, i * n + (j + 1) % n
            faces.append((a, b, b + n, a + n))
            colors.append(WHITE if j in (3, 4) else BLUE)
    faces.extend([tuple(reversed(range(n))), tuple(range(len(verts) - n, len(verts)))])
    float_mesh = model.add("stepped amphibious float", verts, faces, BLUE)
    float_mesh.face_materials = colors + [BLUE, BLUE]
    side = 1 if y > 0 else -1
    # An exposed wheel face reads as amphibious without hanging wheels below the floats in flight.
    axle = y + side * .39
    model.cylinder(-.86, z + .08, axle - .07, axle + .07, .245, 16,
                   "retracted main wheel", "y", m="rubber")
    model.cylinder(-.86, z + .08, axle - .08, axle + .08, .111, 12,
                   "wheel hub", "y", m="titanium")
    for x in (1.0, 1.55):
        model.rod((x, y, z + .43), (x, y, z + .57), .035, "float rail", "titanium", 6)
    model.rod((1.0, y, z + .57), (1.55, y, z + .57), .035, "float rail", "titanium", 6)


def petrel(model, spec):
    """High-wing island freighter with a nose propeller and twin amphibious floats."""
    length = spec["length_m"]
    body = [(x * length, w, h, z) for x, w, h, z in [
        (-.49, .05, .13, .52), (-.43, .23, .32, .40), (-.31, .47, .55, .23),
        (-.21, .74, .76, .12), (-.11, .98, .97, .06), (.01, 1.04, 1.07, .04),
        (.14, 1.03, 1.10, .04), (.23, .93, 1.06, .03), (.29, .76, .82, .00),
        (.34, .66, .67, -.02), (.42, .64, .63, -.08), (.446, .47, .46, -.07)]]
    cabin = loft(model, body, "utility cabin", WHITE, 32)
    cabin.face_materials = []
    for face in cabin.faces:
        height = cabin.verts[list(face), 2].mean()
        cabin.face_materials.append(BLUE if height < -.24 else WHITE)
    for side in (-1, 1):
        # Fuselage glazing follows each changing cross section including the sloped windscreen.
        for pane in [[(.208, 5), (.302, 8), (.280, 48), (.205, 45)],
                     [(.147, 48), (.202, 48), (.237, 82), (.147, 82)]]:
            glazed_panel(model, length, body, pane, side)
        for left, right in [(-.166, -.109), (-.099, -.042), (-.032, .025), (.038, .098), (.109, .141)]:
            glazed_panel(model, length, body, [(left, 52), (right, 52), (right, 82), (left, 82)], side)

        wing = [(0, 2.23, 3.52, 1.10, .48), (1.05, 2.22, 3.51, 1.16, .47),
                (4.76, 2.16, 3.27, 1.49, .34), (7.90, 1.65, 2.65, 1.73, .27),
                (8.24, 1.59, 2.57, 1.76, .26), (9.62, 1.24, 2.07, 1.83, .18),
                (9.96, .96, 1.58, 1.86, .11), (10.10, .54, .82, 1.87, .06)]
        foil(model, wing[:4], "high utility wing", WHITE, side)
        foil(model, wing[3:5], "wing recognition band", "marking_yellow", side)
        foil(model, wing[4:], "blue wingtip", BLUE, side)
        for hull_x, wing_x in [(.36, 1.75), (-.88, -.12)]:
            model.rod((hull_x, side * .90, -.56), (wing_x, side * 4.85, 1.43),
                      .077, "lift strut", "airframe_light", 8)
        _float(model, side * 1.87)
        for x, attachment in [(1.69, .95), (-1.51, -.95)]:
            model.rod((x, side * 1.87, -1.92), (attachment, side * .82, -.58),
                      .106, "float support", "airframe_light", 8)
        model.rod((1.62, side * 1.87, -1.94), (-1.0, side * .82, -.58),
                  .048, "float cross brace", "titanium", 6)
        foil(model, [(0, -4.83, 1.91, .39, .23), (2.49, -5.24, 1.46, .63, .15),
                     (3.03, -5.64, .96, .68, .10), (3.16, -5.97, .43, .69, .045)],
             "horizontal tail", WHITE, side)
    fin = [(.37, -3.86, 3.19, .30), (1.15, -4.87, 2.21, .26),
           (2.57, -5.43, 1.52, .20), (2.94, -5.69, 1.10, .14),
           (3.10, -6.01, .56, .08)]
    _vertical_foil(model, fin[:3], 0, "single fin", BLUE)
    _vertical_foil(model, fin[2:], 0, "fin flash", WHITE)
    engine = [(5.88, .61, .56, -.06), (6.22, .71, .68, -.055),
              (6.47, .70, .67, -.055), (6.61, .57, .54, -.055)]
    loft(model, engine, "radial cowling", BLUE, 32)
    model.cylinder(0, -.055, 6.59, 6.74, .40, 24, "cowling aperture", "x", m="rubber")
    _propeller(model, 6.82, 0, -.055, 1.64, 3, .34, WHITE)


BUILDERS = {"ex_air_swiftwing": swiftwing, "ex_air_petrel": petrel}

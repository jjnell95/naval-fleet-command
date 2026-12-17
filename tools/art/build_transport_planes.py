"""Original clean-flight transport aircraft. X forward, Y port and Z up, in metres."""
import math

import numpy as np

from build_transport_gear import carriage
from build_air_subs import foil, glazed_panel, loft


def _propeller(m, x, y, z, radius, blades, phase, tip_colour, paddle=False):
    """A twisted, swept blade section leaves open air between the individual blades."""
    first_blade = m.mark()
    # Radius fraction, sweep, half chord and thickness, all relative to prop radius.
    profile = [(.10, .00, .035, .024), (.29, -.012, .072, .023),
               (.56, .013, .087, .018), (.79, .070, .068, .010),
               (.94, .132, .044, .007), (1.0, .162, .014, .004)]
    if paddle:
        # A squared, broad paddle on the historical Hercules.
        profile = [(.10, .00, .044, .024), (.29, .01, .089, .023),
                   (.56, .02, .097, .018), (.79, .03, .084, .010),
                   (.92, .04, .071, .007), (1.0, .05, .061, .004)]
    for i in range(blades):
        verts, faces, paints = [], [], []
        for r, sweep, chord, thick in profile:
            pitch = (.60 - .45 * r) * chord
            for u, dx in ((-1, pitch), (0, thick), (1, -pitch), (0, -thick)):
                verts.append((x + dx * radius, y + (sweep + u * chord) * radius,
                              z + r * radius))
        for j in range(len(profile) - 1):
            for k in range(4):
                a, b = 4 * j + k, 4 * j + (k + 1) % 4
                faces.append((a, b, b + 4, a + 4))
                paints.append(tip_colour if j == len(profile) - 2 else "rubber")
        end = len(verts) - 4
        faces.extend([(3, 2, 1, 0), (end, end + 1, end + 2, end + 3)])
        blade = m.add("propeller_blade", verts, faces, "rubber", smooth=38)
        blade.face_materials = paints + ["rubber", tip_colour]
        blade.rotate((1, 0, 0), phase + i * math.tau / blades, (x, y, z))
    m.add_pivot("PropellerPivot", (x, y, z), m.since(first_blade))
    m.ellipsoid(x + .045 * radius, y, z, .23 * radius, .17 * radius, .17 * radius,
                24, 10, "spinner", "titanium")


def _engine(m, x, y, z, length, radius, prop_radius, blades, phase, paint, tip_colour, paddle=False, intake="rubber"):
    # Propeller shaft sits above the chin intake on the face of the nacelle.
    sections = [(x - length, .16 * radius, .22 * radius, z + .10 * radius),
                (x - .85 * length, .53 * radius, .61 * radius, z),
                (x - .50 * length, radius, 1.04 * radius, z - .05 * radius),
                (x - .16 * length, radius, 1.04 * radius, z - .11 * radius),
                (x - .04 * length, .92 * radius, .92 * radius, z - .13 * radius),
                (x, .71 * radius, .72 * radius, z - .18 * radius)]
    loft(m, sections, "turboprop_nacelle", paint, 24).translate((0, y, 0))
    m.ellipsoid(x - .01 * radius, y, z - .58 * radius, .09 * radius,
                .56 * radius, .22 * radius, 20, 8, "intake", intake)
    _propeller(m, x + .13 * radius, y, z + .12 * radius, prop_radius, blades, phase, tip_colour, paddle)


def _vertical_foil(m, stations, y, name, paint):
    # Rotate an airfoil onto its edge. Stations specify absolute height, leading edge,
    # chord and thickness. Consecutive colour sections share the same airfoil profile.
    section = [(height, leading, chord, 0, thickness)
               for height, leading, chord, thickness in stations]
    foil(m, section, name, paint).rotate((1, 0, 0), math.pi / 2).translate((0, y, 0))


def _flight_deck(m, length, body, side):
    # Windshields converge at the centre post and turn into separate side windows.
    panes = [[(.384, 3), (.444, 5), (.438, 32), (.374, 37)],
             [(.371, 40), (.435, 35), (.417, 60), (.365, 63)],
             [(.314, 51), (.365, 42), (.359, 65), (.316, 73)]]
    for pane in panes:
        glazed_panel(m, length, body, pane, side)


def _loft_stations(length, fractions):
    return [(x * length, width, height, z) for x, width, height, z in fractions]


def greyhound(m, spec):
    length = spec["length_m"]
    body = _loft_stations(length, [
        (-.50, .09, .12, .86), (-.47, .53, .35, .80), (-.39, .92, .68, .57),
        (-.30, 1.23, 1.00, .31), (-.17, 1.43, 1.27, .07), (.08, 1.48, 1.36, .00),
        (.26, 1.40, 1.34, .01), (.34, 1.31, 1.28, -.01), (.40, 1.14, 1.10, -.06),
        (.45, .85, .80, -.15), (.485, .43, .43, -.21), (.50, .06, .08, -.24)])
    shell = loft(m, body, "cargo_fuselage", "airframe_light", 32)
    # White crown above a continuous grey lower fuselage, typical of carrier delivery aircraft.
    shell.face_materials = ["marking_white" if 2 <= j <= 13 else "airframe_light"
                            for _ in body[:-1] for j in range(32)] + ["airframe_light"] * 2
    for side in (-1, 1):
        _flight_deck(m, length, body, side)
        _ramp_and_crew_door(m, length, body, side)
        for x in (-.12, .15):
            m.ellipsoid(x * length, side * 1.44, .17, .19, .055, .22,
                        16, 8, "cabin_porthole", "glazing")
        wing = [(0, 1.81, 3.24, 1.05, .46), (3.05, 1.82, 3.10, 1.11, .40),
                (4.85, 1.78, 2.98, 1.20, .33), (9.10, 1.00, 2.20, 1.43, .23),
                (12.03, .36, 1.35, 1.53, .12), (12.28, .06, .88, 1.55, .06)]
        foil(m, wing, "shoulder_wing", "airframe_light", side)
        # The outboard panels fold aft at the break just beyond each nacelle.
        span, leading, chord, height, thickness = wing[2]
        fold = [(leading - u * chord, side * span, height + v * thickness + .008)
                for u, v in ((.06, .32), (.22, .50), (.48, .39), (.78, .19), (.98, .02))]
        for a, b in zip(fold, fold[1:]):
            m.rod(a, b, .016, "wing_fold_seam", "airframe", 6)
        carriage(m, (-.49, 3.57*side, .84), (-.64, 3.73*side, -1.92), .47, (1,))
        _engine(m, 2.91, side * 3.57, .81, 5.25, .66, 2.06, 8,
                side * .19, "airframe_light", "marking_yellow")
        foil(m, [(0, -.31 * length, 2.36, .96, .27),
                 (2.85, -.33 * length, 2.00, 1.00, .19),
                 (4.89, -.375 * length, 1.25, 1.03, .09)],
             "tailplane", "airframe_light", side)
        # Four separate vertical tails keep the aircraft low enough for carrier hangars.
        for span, base, top, leading in [(1.91, .87, 3.06, -.320 * length),
                                         (4.49, .21, 3.00, -.346 * length)]:
            stations = [(base, leading - .32, 1.46, .095),
                        (1.05, leading, 1.68, .14),
                        (2.64, leading - .49, 1.26, .105),
                        (top - .12, leading - .68, 1.12, .09),
                        (top, leading - .80, .92, .055)]
            _vertical_foil(m, stations[:3], side * span, "fin", "marking_white")
            _vertical_foil(m, stations[2:4], side * span, "fin_band", "insignia_blue")
            _vertical_foil(m, stations[3:], side * span, "fin_cap", "marking_yellow")
    carriage(m, (5.79, 0, -.89), (6.02, 0, -2.04), .35, (2,), nose=True)


def _shell_point(body, x, angle, side, clearance):
    width, height, centre = [np.interp(x, body[:, 0], body[:, col]) for col in (1, 2, 3)]
    return (x, side * (width + clearance) * math.sin(angle),
            centre + (height + clearance) * math.cos(angle))


def _racing_stripe(m, length, body, side):
    # Subdivide around the barrel so the painted field stays on its curved skin.
    sections = np.asarray(body)
    for centre, width, paint in [(.21, .078, "rescue_orange"), (.144, .021, "insignia_blue")]:
        verts, faces = [], []
        for angle in np.linspace(math.radians(16), math.radians(153), 31):
            offset = centre + .052 * math.cos(angle)
            for u, clearance in ((-.5, .022), (.5, .022), (.5, -.02), (-.5, -.02)):
                verts.append(_shell_point(sections, length * (offset + u * width), angle,
                                          side, clearance))
        for i in range(0, len(verts) - 4, 4):
            for j in range(4):
                a, b = i + j, i + (j + 1) % 4
                faces.append((a, b, b + 4, a + 4))
        last = len(verts) - 4
        faces.extend([(3, 2, 1, 0), (last, last + 1, last + 2, last + 3)])
        m.add("fuselage_stripe", verts, faces, paint, smooth=45)


def _ramp_and_crew_door(m, length, body, side):
    # The rear loading ramp follows the upsweep under the cargo cabin. Its hinge
    # runs across the belly while the door above it opens between the two seams.
    sections = np.asarray(body)
    ramp = [(-.16, angle) for angle in range(180, 125, -6)]
    ramp += [(-.17, 123), (-.22, 119), (-.28, 115), (-.34, 110),
             (-.40, 105), (-.445, 98), (-.46, 95)]
    outlines = [ramp]
    if side == 1:
        outlines.append([(.268, 133), (.277, 130), (.277, 83), (.271, 77),
                         (.247, 77), (.239, 83), (.239, 130), (.246, 133), (.268, 133)])
    for outline in outlines:
        points = []
        for (ax, aa), (bx, ba) in zip(outline, outline[1:]):
            steps = max(1, math.ceil(abs(aa - ba) / 6))
            for k in range(steps):
                t = k / steps
                points.append(_shell_point(sections, length * (ax + (bx - ax) * t),
                                           math.radians(aa + (ba - aa) * t), side, .008))
        x, angle = outline[-1]
        points.append(_shell_point(sections, length * x, math.radians(angle), side, .008))
        for a, b in zip(points, points[1:]):
            m.rod(a, b, .014, "cargo_door_seam", "titanium", 5)


def hercules(m, spec):
    length = spec["length_m"]
    body = _loft_stations(length, [
        (-.50, .10, .13, 1.19), (-.465, .64, .50, 1.03), (-.39, 1.16, .98, .73),
        (-.28, 1.63, 1.52, .30), (-.18, 1.87, 1.86, .04), (.16, 1.91, 1.93, .0),
        (.29, 1.88, 1.94, .01), (.35, 1.74, 1.81, .02), (.40, 1.55, 1.49, -.04),
        (.44, 1.30, .99, -.27), (.46, 1.12, .90, -.34), (.482, .82, .68, -.37),
        (.496, .40, .36, -.43), (.50, .085, .09, -.45)])
    loft(m, body, "cargo_fuselage", "marking_white", 40)
    for side in (-1, 1):
        _flight_deck(m, length, body, side)
        _ramp_and_crew_door(m, length, body, side)
        glazed_panel(m, length, body, [(.411, 73), (.436, 66), (.437, 82), (.414, 88)], side)
        _racing_stripe(m, length, body, side)
        for x in (-.20, -.10, .04):
            m.ellipsoid(x * length, side * 1.86, .12, .23, .08, .23,
                        16, 8, "cabin_porthole", "glazing")
        carriage(m, (-1.32, 1.72*side, -1.13), (-1.54, 1.92*side, -2.49), .55, (1, 1))
        # The long undercarriage blisters and upswept rear hold give the transport its side profile.
        sponson = _loft_stations(length, [(-.225, .05, .08, -.82), (-.19, .40, .32, -.85),
                                          (-.12, .70, .61, -.91), (.03, .71, .62, -.92),
                                          (.08, .56, .47, -.85), (.14, .05, .08, -.67)])
        loft(m, sponson, "gear_sponson", "marking_white", 24).translate((0, side * 1.58, 0))
        wing = [(0, 2.91, 5.11, 1.62, .77), (6.35, 2.88, 5.08, 1.68, .67),
                (10.63, 2.36, 4.25, 1.82, .55), (17.66, 1.03, 2.96, 2.04, .34),
                (19.75, .64, 2.54, 2.11, .22), (20.20, .43, 2.13, 2.14, .12)]
        foil(m, wing[:4], "high_wing", "marking_white", side)
        foil(m, wing[3:], "wing_tip", "rescue_orange", side)
        for span, x, z, phase in [(4.98, 4.71, 1.37, .21), (10.12, 3.99, 1.49, .49)]:
            _engine(m, x, side * span, z, 7.03, .80, 2.08, 6, side * phase,
                    "marking_white", "marking_white")
        tail = [(0, -.308 * length, 4.0, 1.11, .40), (4.96, -.351 * length, 2.92, 1.43, .26),
                (7.82, -.381 * length, 2.23, 1.60, .15)]
        foil(m, tail[:2], "tailplane", "marking_white", side)
        foil(m, tail[1:], "tailplane_tip", "rescue_orange", side)
    carriage(m, (9.32, 0, -1.27), (9.72, 0, -2.58), .46, (2,), nose=True)
    fin = [(1.17, -.185 * length, .285 * length, .48),
           (2.45, -.243 * length, .220 * length, .42),
           (3.06, -.300 * length, .165 * length, .37),
           (6.90, -.409 * length, .076 * length, .16),
           (7.15, -.422 * length, .060 * length, .095)]
    _vertical_foil(m, fin[:2], 0, "dorsal_fillet", "marking_white")
    _vertical_foil(m, fin[1:], 0, "vertical_tail", "rescue_orange")


BUILDERS = {"usn_transport_c2a": greyhound, "uscg_hc130j": hercules}

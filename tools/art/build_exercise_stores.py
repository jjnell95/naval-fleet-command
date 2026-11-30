"""Original exercise equipment for the fictional Flight School fleet."""
import math


def signal_dart(model, spec):
    """A bright capsule with a three-lobed tail, like a visible game counter."""
    model.revolve([(-1.5, .19), (-.85, .27), (.48, .36), (.78, .31), (.88, .22)],
                  24, "white_case", "marking_white")
    model.ellipsoid(.72, 0, 0, .67, .34, .34, 24, 12, "signal_lens", "signal_cyan")
    for x in (-.62, .31):
        model.cylinder(0, 0, x, x + .12, .35, 24, "case_band", "x", m="insignia_blue")
    for i in range(3):
        vane = model.vplate([(-1.45, .10), (-1.55, .67), (-1.20, .70), (-.73, .22)],
                            -.055, .055, "tail_tab", "signal_cyan")
        vane.rotate((1, 0, 0), i * math.tau / 3)


def beacon_burst(model, spec):
    """An amber lantern inside a protective cage on a broad, three-footed base."""
    model.cylinder(0, 0, -.52, -.32, .83, 12, "beacon_base", m="insignia_blue")
    model.cylinder(0, 0, -.33, .32, .46, 24, "amber_globe", m="signal_amber")
    model.cylinder(0, 0, .32, .43, .57, 16, "top_rim", m="titanium")
    model.ellipsoid(0, 0, .40, .40, .40, .18, 20, 8, "cap", "signal_amber")
    for i in range(3):
        angle = i * math.tau / 3
        x, y = math.cos(angle), math.sin(angle)
        model.rod((.70*x, .70*y, -.37), (.52*x, .52*y, .37), .047, "cage", "titanium", 8)
        model.ellipsoid(.73*x, .73*y, -.49, .24, .24, .13, 12, 6, "foot", "rubber")


def prism_guard(model, spec):
    """A violet, faceted lozenge suspended between two silver arcs."""
    model.cylinder(0, 0, -.61, -.44, .58, 8, "mount", m="insignia_blue")
    model.cylinder(0, 0, -.42, .0, .10, 6, "lower_crystal", r_top=.40,
                   m="prism_violet", smooth=0)
    model.cylinder(0, 0, .0, .64, .40, 6, "upper_crystal", r_top=.035,
                   m="prism_violet", smooth=0)
    for side in (-1, 1):
        points = [(side * .37, 0, -.50), (side * .70, 0, -.23),
                  (side * .74, 0, .15), (side * .57, 0, .44)]
        for start, end in zip(points, points[1:]):
            model.rod(start, end, .061, "outer_arc", "titanium", 8)
        model.ellipsoid(side * .57, 0, .45, .08, .08, .09, 12, 6, "arc_tip", "prism_violet")


BUILDERS = {"ex_signal_dart": signal_dart, "ex_beacon_burst": beacon_burst,
            "ex_prism_guard": prism_guard}

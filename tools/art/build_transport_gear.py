"""Original retractable landing gear for cargo aircraft in the observer.

Each main truck or nose unit follows one animated pivot. A row is the
number of wheels across the aircraft, listed from front to back. The
silhouettes are illustrative and share the same two paint materials.
"""
import math

import numpy as np

HUB = "titanium"
TYRE = "rubber"


def _wheel(m, center, radius):
    x, y, z = center
    # Rounded shoulders and a shallow central hub with a visible lip.
    section = [(-.30, .50), (-.29, .79), (-.19, .96), (-.08, 1.0),
               (.08, 1.0), (.19, .96), (.29, .79), (.30, .50)]
    tyre = m.revolve([(a * radius, b * radius) for a, b in section], 12, "tyre", TYRE)
    tyre.rotate((0, 0, 1), math.pi / 2).translate(center)
    m.cylinder(x, z, y - radius*.315, y + radius*.315,
               radius*.485, 12, "wheel hub", "y", m=HUB)


def carriage(m, hinge, axle, radius, rows, nose=False):
    """Build a posed wheel group. All tyres share a common ground plane."""
    mark = m.mark()
    x, y, z = axle
    fore = radius * 1.22 * (len(rows) - 1)
    if fore:
        m.cbox(x, y, z + radius*.24, 2*fore, radius*.36, radius*.38, "truck beam", HUB)
    # Put the strut just inboard of a single wheel or a three-wheel row.
    shift = -math.copysign(radius*.375, y) if not fore and rows[0] % 2 else 0.0
    lower = np.array((x, y + shift, z + (.24 * radius if fore else 0.)))
    upper = np.asarray(hinge)
    middle = lower + (upper - lower) * .52
    m.rod(lower, middle, .139*radius, "oleo ram", HUB, 10)
    m.rod(middle, upper, .235*radius, "oleo sleeve", HUB, 10)
    joint = middle + np.array((-.59, 0, -.54)) * radius
    m.rod(middle + (upper - lower) * .16, joint, .09*radius, "folding brace", HUB, 7)
    m.rod(joint, lower + (upper - lower) * .19, .09*radius, "folding brace", HUB, 7)
    for i, wheels in enumerate(rows):
        cx = x + fore - i * 2.44 * radius
        span = max(abs(shift), radius * (.385 * (wheels - 1) + .11))
        m.cylinder(cx, z, y - span, y + span, .135*radius, 8, "axle", "y", m=HUB)
        for j in range(wheels):
            cy = y + (j - (wheels - 1) * .5) * .77 * radius
            _wheel(m, (cx, cy, z), radius)
    m.add_pivot("LandingGearPivotNose" if nose else "LandingGearPivotMain", hinge, m.since(mark))

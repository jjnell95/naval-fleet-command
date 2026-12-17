"""Paint short service marks on aircraft skins and fins in the observer."""

import math

from build_air_subs import body_panel

# Small vector stencils bent around each cabin. Each stroke has a separate
# outline so the open counters survive at chart and reference resolutions.
STENCIL = {
    "A": ("060110304146", "0343"),
    "C": ("41100105163645",),
    "D": ("00063645413000",),
    "O": ("103041453616050110",),
    "T": ("0040", "2026"),
    " ": (),
    "E": ("40000646", "0333"),
    "F": ("400006", "0333"),
    "G": ("411001051636454323",),
    "I": ("0040", "2026", "0646"),
    "K": ("0006", "400346"),
    "L": ("000646",),
    "M": ("0600234046",),
    "N": ("06004640",),
    "R": ("06003041423303", "2346"),
    "S": ("40100102133344453606",),
    "U": ("000516364540",),
    "V": ("002640",),
    "Y": ("002340", "2326"),
}


def stencil(m, label, shell, centre, width, angle, degrees, s, paint):
    """X increases to the viewer's right on the starboard side."""
    cell = width / (len(label)*6 - 2)
    for i, letter in enumerate(label):
        for path in STENCIL[letter]:
            points = [(i*6+int(x), int(y)) for x, y in zip(path[::2], path[1::2])]
            for (x0, y0), (x1, y1) in zip(points, points[1:]):
                dx, dy = x1-x0, y1-y0
                normal = .46/math.hypot(dx, dy)
                rect = [(x0+dy*normal, y0-dx*normal), (x1+dy*normal, y1-dx*normal),
                        (x1-dy*normal, y1+dx*normal), (x0-dy*normal, y0+dx*normal)]
                patch = [(centre-s*(x*cell-width/2), angle+(y-3)*degrees/6) for x, y in rect]
                body_panel(m, 1, shell, patch, s, paint, "service lettering", 2)


def tail_code(m, label, x, y, z, size, side, width, tilt=0.0, origin_z=0):
    """Short low-visibility codes on the outer face of the fin."""
    y1 = side*(width*.5 + .009)
    for i, letter in enumerate(label):
        for path in STENCIL[letter]:
            points = [(6*i+int(a)-5, 3-int(b)) for a, b in zip(path[::2], path[1::2])]
            for (a, b), (c, d) in zip(points, points[1:]):
                t = .47 / math.hypot(c-a, d-b)
                u, v = (d-b)*t, (a-c)*t
                corners = [(a+u, b+v), (c+u, d+v), (c-u, d-v), (a-u, b-v)]
                paint = m.vplate([(x-side*size*r, z+size*h) for r, h in corners],
                                 y1-.006, y1+.006, "tail code", "rubber")
                paint.rotate((1, 0, 0), tilt, (0, 0, origin_z)).translate((0, y, 0))

"""Deck galleries, working areas and observer stations for support ships.

Coordinates match each original hull in build_support_ships and
build_lifeline_ships. All boats use metres with the bow along X and port
along Y. Keep the wheel contact points, landing circles and lights together.
"""

import numpy as np

from build_escorts import (BLACK, DECK, GLASS, GREY, PAINT, SIDES, WHITE,
                           grating, hatch, life_ring, pipe_runs)
from build_fleet_hulls import boxes, doors, floodlights, guard, staff
from build_lifeline_ships import rails

YELLOW = "marking_yellow"


def finish_hull(m, first, label, catamaran=False):
    # The original bare hulls have a generous crown to their weather
    # decks. Flatten it under laid decking and keep the sheer at the bow.
    for part in m.named("hull"):
        rings = part.verts.reshape(-1, 12, 3)
        rings[:, 6, 2] = rings[:, 5, 2] + .08
    # With two hulls use the port one. Its mirror is the starboard bow.
    hull = max(m.named("hull"), key=lambda shape: shape.verts[:, 1].mean())
    rings = hull.verts.reshape(-1, 12, 3)
    k = round((len(rings)-1)*label)
    p = rings[k, 4]
    forward = rings[k+1, 4]-rings[k-1, 4]
    up = rings[k, 5]-rings[k, 3]
    normal = np.cross(up, forward)
    m.bow_mark = (p, normal/np.linalg.norm(normal))
    edge = rings[:, 5]
    guard(m, edge, round(first*(len(rings)-1)))
    if catamaran:
        guard(m, rings[:, 7], round(first*(len(rings)-1)))


def pad(m, a, b, half, z, centres, n):
    """A local origin on the first spot, with offsets to every other one."""
    x0, y0 = centres[0]
    m.helipad = (x0, y0, z+.085)
    if len(centres) > 1:
        m.landing_offsets = [(x-x0, y0-y, 0) for x, y in centres]
    m.deck_lamps = []
    for s in SIDES:
        y = (half-.21)*s
        for x in np.linspace(a+1.68, b-1.68, n):
            m.cbox(x, y, z+.024, .48, .47, .12, "bezel", DECK)
            m.cbox(x, y, z+.113, .36, .36, .104, "lens", WHITE)
            m.deck_lamps.append((x-x0, .145, y0-y))
        for x in (a+3.72, (a+b)*.5, b-3.72):
            for arm in (-1., 1.):
                m.rod((x+arm*1.2, y, z-.72), (x+arm*1.5, y+s*1.5, z-.14),
                      .083, "bracket", PAINT, 5)
            m.cbox(x, y+s*.84, z-.096, 3.35, 1.4, .185, "net", GREY)
        for x in np.arange(a+2.4, b-1.2, 3.1):
            m.cbox(x, y-s*1.28, z+.073, .49, .16, .04, "tie down", BLACK)
            m.cbox(x, y-s*1.28, z+.099, .22, .146, .04, "cleat", GREY)


def gallery(m, a, b, half, z, paint=PAINT):
    for s in SIDES:
        y = s*half
        m.cbox((a+b)*.5, y, z, b-a, 1.44, .27, "gallery", paint)
        rails(m, a, b, y+s*.66, z+.16)
        for xx in np.linspace(a+.4, b-.39, max(2, int((b-a)*.25))):
            m.rod((xx, y, z), (xx, y-s*1.3, z-1.34), .115, "bracket", GREY, 6)
        life_ring(m, a+1.32, y+s*.74, z+.76, .38)


def hangar_face(m, x, half, z, h, paint=PAINT):
    """Recessed light strips, rails, weather lockers and striped corners."""
    m.cbox(x-.31, 0., z+h, .97, half*2., .38, "lip", paint)
    for s in SIDES:
        y = s*(half-.36)
        m.cbox(x-.31, y, z+h*.5, .86, .58, h, "frame", paint)
        for i in range(5):
            m.cbox(x-.77, y, z+.44+.64*i, .119, .6, .29, "stripe", YELLOW)
        m.cbox(x-.59, y-1.48*s, z+1.08, .74, 1.13, 2.14, "locker", paint)
        m.cbox(x-1., y-1.48*s, z+1.51, .11, .98, .55, "locker band", "hazard_red")
        for offset in (.32, .65):
            m.cbox(x-.65, s*half*offset, z+h-.4, .37, 3.52, .36, "light", BLACK)
            m.cbox(x-.87, s*half*offset, z+h-.41, .09, 3.32, .19, "bulb", WHITE)


def puller(m, length):
    finish_hull(m, .868, .867)
    pad(m, -66., 55., 24.26, 20.23, [(-36., -12.5), (27., 12.5), (-36., 12.5), (27., -12.5)], 20)
    m.posts = [(-73.81, -6.87, 31.81, -5.2, -10.3),
               (-65.22, 2.8, 22.1, 2.1, 2.3),
               (-93.12, 12.8, 31.85, 190., -13.2)]
    staff(m, -84., -9., 33.17, 10.1)
    gallery(m, -91., -70., 14.96, 21.11)
    gallery(m, 57., 81., 17.09, 19.6)
    for s in SIDES:
        boxes(m, [68.12, 78.42], 14.87*s, 21.15, s, 3)
        for xx in [0., 40., -26., -55.]:
            m.cbox(xx, 23.28*s, 18.11, 8.6, 1.67, .48, "gallery floor", DECK)
            m.cbox(xx, 23.91*s, 18.89, 8.66, .33, 1.08, "lifeline", PAINT)
            life_ring(m, xx, 24.23*s, 18.83)
    for y in (-15.85, -5.52, 5.52, 15.85):
        doors(m, -117.05, y, 10., 8.32, 6.45)
    # The walkway links the forward doors with the lower gallery.
    for y in (-9.8, 9.8):
        doors(m, 55.83, y, 20.27, 3.2, 2.61)
    # A lit passage crosses the forward block, visible from the deck.
    m.cbox(58.1, 0., 22.26, 4.35, 34., 2.82, "gallery house", PAINT)
    m.cbox(58.1, 0., 23.63, 5., 34.5, .45, "roof", DECK)
    for y in np.arange(-15., 16., 1.5):
        m.cbox(55.8, y, 22.2, .23, .93, .71, "windows", GLASS)


def san_antonio(m, length):
    finish_hull(m, .815, .886)
    pad(m, -.452*length, -.19*length, 15.08, 11.45, [(-.405*length, 0.), (-.255*length, 0.)], 13)
    m.posts = [(.246*length+1.32, -5.56, 28.17, -8.5, -10.),
               (-.484*length, 10.24, 13.58, 23., 5.55),
               (-.178*length-1.18, 7.65, 22.83, 167., -15.)]
    staff(m, .167*length, -7.66, 29.03, 9.45)
    hangar_face(m, -.178*length, 13.89, 11.45, 8.75)
    gallery(m, -.156*length, -.048*length, 13.65, 20.36)
    floodlights(m, -.164*length, 10.76, 20.52)
    for s in SIDES:
        pipe_runs(m, -8., 60., 12.*s, 18.89, s)
        for x in (-4., 15., 36., 57.):
            grating(m, x, s*12.76, 14.74, 5.65, 2.4, s, 6)
        boxes(m, [13.2, 29., 48.], 10.6*s, 21.48, s, 4)
        rails(m, 54., 64., 10.85*s, 21.18)
    m.cbox(78., 0., 14.23, 8.7, 5.9, 1.74, "locker", PAINT)
    m.cbox(78., 0., 15.08, 9., 6.23, .34, "lip", DECK)


def mercy(m, length):
    finish_hull(m, .793, .90)
    pad(m, -.052*length, .14*length, 15.74, 17.72, [(.045*length, 0.)], 13)
    m.posts = [(-.079*length+1.07, -5.42, 26.14, -4.8, -8.4),
               (.153*length, -10.8, 19.67, 192., 3.),
               (-.431*length, 10.3, 19.64, 194., -7.6)]
    staff(m, -.131*length, -6.01, 27.85, 10.4)
    gallery(m, -.415*length, -.195*length, 13.58, 15.65, WHITE)
    gallery(m, -.16*length, -.085*length, 11.96, 21.14, WHITE)
    hangar_face(m, -.079*length, 10.93, 17.74, 6.39, WHITE)
    for s in SIDES:
        doors(m, -.079*length-.14, 4.1*s, 17.75, 5.61, 4.8)
        flood = s*10.18
        m.cylinder(-.115*length, flood, 27.63, 31.15, .101, 8, "light pole", m=WHITE)
        m.cbox(-.115*length, flood, 31.04, 1.22, .7, .78, "lamp", GREY)
        rails(m, 50., 79., s*9.16, 16.15)
        pipe_runs(m, 48., 78., s*9.61, 14.48, s)
    m.cbox(-.078*length, 0., 20.91, 1.4, 2.34, .69, "marking", "hazard_red")
    m.cbox(-.078*length, 0., 20.91, 1.35, .69, 2.34, "marking", "hazard_red")


def blue_ridge(m, length):
    finish_hull(m, .79, .86)
    pad(m, -90.5, -54., 12.55, 11.3, [(-72., 0.)], 10)
    m.posts = [(27.23, -6.3, 25.86, 3.2, -9.3),
               (-90.75, 9.5, 13.19, 13.5, 6.),
               (-47.72, -1.96, 18.13, 183., -9.76)]
    staff(m, 13.64, -7.35, 26.95, 10.37)
    hangar_face(m, -45.04, 10.05, 10.8, 4.91)
    for s in SIDES:
        doors(m, -45.08, s*3.96, 10.72, 5.42, 4.46)
        gallery_y = 10.44*s
        rails(m, 4., 36., gallery_y, 16.11)
        grating(m, 5., s*8.82, 18., 4.42, 2.8, s, 6)
        for x in (10., 23.):
            hatch(m, x, s*8.8, 17.68, s)
        life_ring(m, 13., s*9.02, 18.22)
        pipe_runs(m, 1., 34., s*10.16, 13.57, s)
        rails(m, -29., -12., s*9.91, 15.7)


def john_lewis(m, length):
    finish_hull(m, .83, .867)
    pad(m, -114., -84., 12.7, 14.4, [(-99., 0.)], 8)
    m.posts = [(-50.78, -9.04, 27.68, -1., -8.54),
               (-113.75, -10.49, 16.25, -34., 3.7),
               (-82.21, 8.89, 19.3, 158., -8.52)]
    staff(m, -58., 8.6, 29.27, 11.48)
    gallery(m, -72., -49., 11.54, 19.41)
    m.cbox(-79.2, 0., 15.49, 4.06, 22., 3.38, "stores", PAINT)
    hangar_face(m, -81.24, 11., 14., 3.48)
    for s in SIDES:
        grating(m, -74.7, 4.56*s, 18.3, 5.6, 2.6, s, 5)
        life_ring(m, -52., 10.89*s, 17.67)
        rails(m, -81., -78., s*10.84, 17.2)
        boxes(m, [-77., -51.], 12.19*s, 13.98, s, 3)


def lewis_clark(m, length):
    finish_hull(m, .862, .88)
    pad(m, -104., -72., 13.76, 13.05, [(-88., 0.)], 9)
    m.posts = [(-35.48, -9.62, 35.42, 8., -6.82),
               (-103.1, 11.2, 15.48, 33.6, 3.52),
               (-71.28, 7.63, 25.71, 159., -17.3)]
    staff(m, -45.1, -7.61, 33.63, 10.41)
    hangar_face(m, -70., 13.48, 13.04, 10.47)
    gallery(m, -68., -36., 13.25, 20.46)
    for s in SIDES:
        grating(m, -61., 4.38*s, 28., 5.45, 2.12, s)
        pipe_runs(m, -68., -37., 13.55*s, 17.12, s)
        rails(m, 64., 77., 7.92*s, 17.03)
        life_ring(m, 69., 8.13*s, 17.54)


def spearhead(m, length):
    finish_hull(m, .81, .81, True)
    pad(m, -48., -22., 11.76, 12., [(-35., 0.)], 8)
    m.posts = [(26.18, -4.54, 19.36, -7., -17.),
               (-48.17, 10.78, 14.19, 39.7, 3.5),
               (-22.71, -6.2, 19.42, 203., -17.5)]
    staff(m, 11.12, -6.76, 21.39, 7.61)
    hangar_face(m, -22.25, 12.87, 12., 5.47)
    for s in SIDES:
        doors(m, -22.27, 3.62*s, 12.04, 4.13, 4.48)
        rails(m, -19., 26., 12.64*s, 17.38)
        rails(m, -42., 17., 14.01*s, 9.48)
        pipe_runs(m, -18., 16., 13.82*s, 11.94, s)
        life_ring(m, 18., s*13.63, 14.23)
        grating(m, 22., 13.37*s, 14.12, 4.25, 2.53, s, 6)
        for x in (-39., -26., -11., 4.):
            m.cbox(x, 13.84*s, 10.58, 6.97, .59, .36, "bumper", BLACK)
            for xx in np.arange(x-3., x+3.1, 1.5):
                m.cbox(xx, 13.95*s, 9.58, .27, .53, 2.11, "rib", GREY)
    m.box(-22.1, -17.3, -12.76, 12.76, 11.74, 17.28, "garage end", PAINT)


BUILDERS = {
    "usn_esb_puller": puller, "usn_lpd_san_antonio": san_antonio,
    "usn_lcc_blue_ridge": blue_ridge, "usns_ah_mercy": mercy,
    "usns_epf_spearhead": spearhead, "usns_tao_john_lewis": john_lewis,
    "usns_take_lewis_clark": lewis_clark,
}

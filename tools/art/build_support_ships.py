"""Original recognition meshes for the San Antonio-class LPD and Mercy-class hospital ship.

Bow is +X, port is +Y and waterline is Z=0. The geometry is drawn for the game's
recognition cameras. Hull stations, deckhouses and fittings are illustrative.
"""
import math

import numpy as np

from artkit import split_hull_materials


def hull_panel(model, hull, x0, x1, z0, z1, side, name, material):
    """Lay painted panels against the hull curvature, including its forward flare."""
    rings = hull.verts.reshape(-1, 12, 3)
    xs = rings[:, 0, 0]
    stations = [x0, *xs[(xs > x0) & (xs < x1)], x1]
    # The topside changes slope halfway up. Follow that bend within large
    # emblems so a long stripe never cuts through the underlying hull.
    levels = np.linspace(z0, z1, max(2, math.ceil((z1 - z0) / .6) + 1))
    verts = []
    faces = []
    for x in stations:
        for z in levels:
            widths = [np.interp(z, r[3:6, 2], r[3:6, 1]) for r in rings]
            width = np.interp(x, xs, widths)
            verts.append((x, side * (width + .10), z))
    for i in range(len(stations) - 1):
        for j in range(len(levels) - 1):
            a = i * len(levels) + j
            b = a + len(levels)
            face = (a, a + 1, b + 1, b)
            faces.append(face if side > 0 else face[::-1])
    model.add(name, verts, faces, material)


def hull_cross(model, hull, x, z, half, side):
    arm = half / 3
    for left, right, low, high in [(-arm, arm, -half, half),
                                   (-half, -arm, -arm, arm), (arm, half, -arm, arm)]:
        hull_panel(model, hull, x + left, x + right, z + low, z + high,
                   side, "hospital hull cross", "hazard_red")


def deck_cross(model, x, y, z, radius):
    arm = radius / 3
    model.box(x-arm, x+arm, y-radius, y+radius, z, z+.05, "hospital deck cross", "hazard_red")
    for sign in (-1, 1):
        model.cbox(x+sign*2*arm, y, z+.025, 2*arm, 2*arm, .05, "hospital deck cross", "hazard_red")


def landing_circle(model, x, y, z, r):
    model.circle(x, y, z+.035, r, .36)
    for sign in (-1, 1):
        model.stripe((x-r*.30, y+sign*r*.20, z+.06),
                     (x+r*.30, y+sign*r*.20, z+.06), .48)
    model.stripe((x, y-r*.20, z+.06), (x, y+r*.20, z+.06), .48)


def windows(model, x0, x1, half_beam, z, count, front=True):
    spacing = (x1-x0) / count
    for side in (-1, 1):
        for i in range(count):
            model.cbox(x0+(i+.5)*spacing, side*(half_beam+.035), z,
                       min(1.55, spacing*.64), .10, .88, "bridge windows", "glazing")
    if front:
        for y in np.arange(-half_beam+1.0, half_beam-.65, 1.65):
            model.cbox(x1+.035, y, z, .10, 1.16, .90, "bridge windows", "glazing")


def bollards(model, x, beam, z):
    for side in (-1, 1):
        y = side * beam
        model.cbox(x, y, z+.09, 3.2, 1.15, .18, "mooring plate", "deck_non_skid")
        for offset in (-.82, .82):
            model.cylinder(x+offset, y, z+.16, z+1.05, .30, 8, "bollard", m="hull_black")
            model.cylinder(x+offset, y, z+.98, z+1.13, .40, 8, "bollard cap", m="hull_black")


def lifeboat(model, x, y, z, side, enclosed):
    hull = "marking_white" if enclosed else "rubber"
    roof = "hazard_red" if enclosed else "naval_paint"
    model.ellipsoid(x, y, z, 4.85, 1.58, 1.15, 12, 6, "boat hull", hull)
    model.ellipsoid(x-.2, y, z+.60, 3.55, 1.38, 1.03, 12, 6, "boat roof", roof)
    model.cbox(x+.9, y, z+1.25, 1.35, 2.28, .64, "launch cabin", "glazing")
    for dx in (-2.9, 2.9):
        a = (x+dx, y-side*1.95, z-.9)
        b = (x+dx, y-side*1.95, z+2.85)
        tip = (x+dx, y, z+2.35)
        model.rod(a, b, .22, "davit", hull, 6)
        model.rod(b, tip, .20, "davit", hull, 6)
        model.rod(tip, (x+dx, y, z+.70), .07, "falls", "titanium", 5)


def mast_enclosure(model, x, z, height, width):
    # Two broad octagonal enclosed masts are the characteristic silhouette of the early LPDs.
    verts = []
    rings = [(0, .95), (.18, 1.0), (.48, .86), (.86, .59), (1, .32)]
    for level, scale in rings:
        for j in range(8):
            angle = (j+.5)*math.pi/4
            verts.append((x+width*scale*math.cos(angle), .88*width*scale*math.sin(angle), z+height*level))
    faces = [tuple(reversed(range(8)))]
    for i in range(len(rings)-1):
        for j in range(8):
            k = (j+1) % 8
            faces.append((8*i+j, 8*i+k, 8*i+k+8, 8*i+j+8))
    faces.append(tuple(range(len(verts)-8, len(verts))))
    model.add("enclosed mast", verts, faces, "naval_paint")
    model.cylinder(x, 0, z+height, z+height+.46, width*.31, 8, "mast cap", m="array_face")
    model.mast(x, 0, z+height+.40, z+height+2.5, .16)


def build_san_antonio(model, spec):
    length = spec["length_m"]
    def x(t):
        return length*(t-.5)

    hull = model.hull(length, 31.9, 7.0, 9.0, 14.3, stations=44, transom=.82,
                      fullness=.64, bow_power=1.48, flare=.98)
    split_hull_materials(hull, 7.0)
    model.ellipsoid(x(.965), 0, -3.3, 9.15, 1.8, 2.55, 12, 6, "bulb", "antifouling")

    deck = 11.45
    pads = [(x(.003),-11.8), (x(.045),-15.4), (x(.32),-15.4), (x(.35),-13.0),
            (x(.35),13.0), (x(.32),15.4), (x(.045),15.4), (x(.003),11.8)]
    model.plate(pads, 9.5, deck, "aft landing deck", "flight_deck")
    for t in (.095, .245):
        landing_circle(model, x(t), 0, deck, 9.5)
    for side in (-1, 1):
        model.stripe((x(.05),side*14.4,deck+.05),(x(.32),side*14.4,deck+.05),.28)
        for t in (.064,.094,.124,.154,.184,.214,.244,.274,.304):
            model.stripe((x(t),side*14.4,deck+.06),(x(t)+1.25,side*13.4,deck+.06),.20,"marking_yellow")
    # Rear ramp in its broad, flat transom. The rolling hangar shutters sit one deck above.
    model.box(x(0)-.11, x(0)+.04,-8.3,8.3,.65,8.30,"well door frame","deck_non_skid")
    for i in range(8):
        model.box(x(0)-.20,x(0)-.12,-7.85,7.85,1.08+i*.83,1.81+i*.83,"well door slats","naval_paint")
    model.prism(x(.322),x(.61),-14.1,14.1,deck-.15,20.55,.60,"hangar house")
    for y, width in [(-4.5,7.0),(4.8,8.5)]:
        model.cbox(x(.322)-.045,y,15.15,.13,width,6.15,"hangar opening","deck_non_skid")
        for i in range(6):
            model.cbox(x(.322)-.13,y,12.60+i*.91,.10,width-.42,.77,"hangar shutter","array_face")
    model.prism(x(.45),x(.82),-13.3,13.3,11.5,21.20,1.8,"sloped forward house")
    model.prism(x(.51),x(.77),-10.6,10.6,20.5,25.55,1.35,"forward deckhouse")
    model.box(x(.63),x(.745),-10.45,10.45,25.5,28.75,"navigation bridge")
    model.box(x(.628),x(.748),-11.1,11.1,28.68,29.1,"bridge visor")
    windows(model,x(.63),x(.745),10.45,27.2,8)
    mast_enclosure(model,x(.635),29.0,14.9,4.95)
    mast_enclosure(model,x(.414),20.4,18.3,4.30)
    # Paired low uptakes with dark wells, a crane, launches behind recessed bay reveals.
    for t, base in [(.475, 20.5), (.560, 25.4)]:
        model.prism(x(t)-2.3,x(t)+2.3,-4,4,base,30.8,.52,"uptake")
        model.cbox(x(t),0,30.86,3.3,6.35,.2,"uptake grille","rubber")
        for sign in (-1,1):
            for i in range(3):
                model.cbox(x(t),sign*3.4,27.0+i*.65,3.25,.27,.23,"louvre","deck_non_skid")
    for side in (-1,1):
        model.cbox(x(.391),side*13.96,15.75,14.6,.38,5.32,"boat bay","deck_non_skid")
        lifeboat(model,x(.39),side*14.13,15.5,side,False)
        for t in (.35,.375,.4,.425,.45):
            model.cylinder(side*12.3,21.4,x(t),x(t)+2.6,.40,8,"raft canister","x",m="radome")
    model.cylinder(x(.465),-7.7,21.12,23.5,1.15,10,"crane pedestal")
    model.rod((x(.465),-7.7,23.4),(x(.386),-9.6,25.7),.58,"handling jib","naval_paint",6)
    for t in (.58,.68):
        model.dome(x(t),5.6,25.4 if t<.60 else 29.0,1.05)
    bollards(model,x(.86),6.2,14.5)
    bollards(model,x(.92),3.1,15.3)


def build_mercy(model, spec):
    length = spec["length_m"]
    def x(t):
        return length*(t-.5)

    white = "marking_white"
    hull = model.hull(length,32.25,9.4,10.5,13.2,stations=48,transom=.69,
                      fullness=.73,bow_power=1.65,bow_sharp=True,m=white)
    split_hull_materials(hull,9.4,deck_material="deck_non_skid",paint=white)
    model.ellipsoid(x(.967),0,-4.15,11.2,2.1,3.0,12,6,"bulb","antifouling")
    for side in (-1,1):
        for t,z,h in [(.12,5.7,4.04),(.47,5.9,4.22),(.82,6.3,4.35)]:
            hull_cross(model,hull,x(t),z,h,side)

    # A converted tanker, with a high after house, an elongated hospital, and the pad amidships.
    model.box(x(.066),x(.42),-13.25,13.25,10.8,17.65,"hospital block",white)
    model.box(x(.120),x(.39),-11.55,11.55,17.62,20.66,"ward deck",white)
    for side in (-1,1):
        for i in range(25):
            model.cylinder(x(.076+i*.0134),14.35,side*13.18,side*13.36,.35,8,"portlight","y",m="glazing")
        for i in range(18):
            model.cbox(x(.132+i*.0137),side*11.58,19.15,1.18,.12,.85,"ward window","glazing")
        for t in (.150,.200,.250,.300):
            lifeboat(model,x(t),side*13.62,18.20,side,True)
    for t, height in [(.082,21.7),(.122,24.0)]:
        model.box(x(t),x(t+.07),-8.3,8.3,17.6,height,"after deckhouse",white)
    model.funnel(x(.147),0,23.85,11.7,6.8,6.7,-.8,m=white)
    model.cbox(x(.147)-.8,0,35.57,6.8,6.8,.49,"funnel rim","hull_black")
    for side in (-1,1):
        model.cbox(x(.147)-.43,side*3.43,30.05,1.15,.20,3.84,"funnel cross","hazard_red")
        model.cbox(x(.147)-.44,side*3.45,30.05,3.65,.22,1.15,"funnel cross","hazard_red")
    model.box(x(.295),x(.420),-9.15,9.15,20.1,24.30,"pilothouse deck",white)
    model.box(x(.333),x(.421),-10.35,10.35,24.28,27.42,"wheelhouse",white)
    model.box(x(.330),x(.424),-11.15,11.15,27.31,27.85,"bridge canopy",white)
    windows(model,x(.333),x(.421),10.35,26.20,9)
    model.lattice_mast(x(.343),0,27.8,35.2,3.9,1.7,white)
    model.mast(x(.343),0,35.05,41.4,.24,8.3,white)
    for side in (-1,1):
        model.dome(x(.317),side*6.4,24.3,1.40)
    # Landing platform with clipping at the corners, rescue paths and an approach stripe.
    z = 17.72
    deck = [(x(.417),-12.6),(x(.444),-16.2),(x(.646),-16.2),(x(.668),-12.6),
            (x(.668),12.6),(x(.646),16.2),(x(.444),16.2),(x(.417),12.6)]
    model.box(x(.416),x(.662),-13.1,13.1,11.4,z-.18,"flight deck galleries",white)
    model.plate(deck,z-.60,z,"landing platform","flight_deck")
    landing_circle(model,x(.545),0,z,11.0)
    for side in (-1,1):
        model.stripe((x(.446),side*15.25,z+.05),(x(.644),side*15.25,z+.05),.35)
        for t in (.438,.464,.490,.516,.542,.568,.594,.62,.646):
            model.cbox(x(t),side*13.18,14.90,2.35,.13,1.05,"gallery opening","glazing")
    # Deckhouses forward, with visible working cranes, kingposts and mooring gear.
    model.box(x(.672),x(.797),-9.5,9.5,12.2,16.15,"forward store",white)
    model.cbox(x(.733),0,16.23,11.6,10.8,.18,"hospital hatch",white)
    deck_cross(model,x(.733),0,16.34,4.3)
    for side,t in [(-1,.695),(1,.750)]:
        y = side*9.55
        model.cylinder(x(t),y,13.1,16.6,1.12,10,"crane foot",m=white)
        model.cylinder(x(t),y,16.55,25.0,.67,8,"crane post",m=white)
        heel = (x(t),y,20.0)
        head = (x(t)+11.0,y-side*3.7,23.6)
        model.rod(heel,head,.52,"cargo jib",white,8)
        model.rod((x(t),y,25.0),head,.12,"topping lift","titanium",6)
        model.rod(head,(head[0],head[1],17.0),.085,"hoist","titanium",5)
    model.mast(x(.875),0,13.9,24.2,.40,5.4,white)
    for t,beam,z in [(.034,7.8,11.0),(.82,8.2,13.0),(.90,4.0,14.0)]:
        bollards(model,x(t),beam,z)


BUILDERS = {
    "usn_lpd_san_antonio": build_san_antonio,
    "usns_ah_mercy": build_mercy,
}

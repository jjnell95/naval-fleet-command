class_name LunarSky
extends RefCounted
## Low-order lunar position for the 3D sky. The periodic terms use the
## mean arguments in Meeus, Astronomical Algorithms, ch. 47. UTC stands in
## for terrestrial time. This is a visual approximation at sea level.
##
## Chart axes are east, up and south. The columns of this basis point
## along those same three axes in the equatorial frame of date. The stars
## use the forward transform and the moon uses its transpose.

const J2000 := 10957.5  # Unix days to 2000-01-01 12:00:00 UTC
const EARTH_RADIUS_KM := 6371.0


static func equator(unix: float, latitude: float, longitude: float) -> Basis:
	var days := unix / 86400.0 - J2000
	var sidereal := deg_to_rad(fposmod(280.46061837 + 360.98564736629 * days + longitude, 360.0))
	var lat := deg_to_rad(latitude)
	var meridian := Vector3(cos(sidereal), sin(sidereal), 0)
	var pole := Vector3(0, 0, 1)
	return Basis(Vector3(-meridian.y, meridian.x, 0),
		meridian * cos(lat) + pole * sin(lat), meridian * sin(lat) - pole * cos(lat))


static func direction(unix: float, frame: Basis) -> Vector3:
	var days := unix / 86400.0 - J2000
	var mean := deg_to_rad(218.316448 + 13.17639648 * days)
	var d := deg_to_rad(297.850192 + 12.19074912 * days) # elongation
	var m := deg_to_rad(134.963396 + 13.06499295 * days) # lunar anomaly
	var s := deg_to_rad(357.529109 + 0.98560028 * days) # solar anomaly
	var f := deg_to_rad(93.272095 + 13.22935024 * days) # argument of latitude
	var slope := deg_to_rad(23.439291 - 0.000000356 * days)
	var e := 2.0 * d
	var lon := mean + deg_to_rad(
		6.2888 * sin(m) + 1.2740 * sin(e - m) + 0.6583 * sin(e) + 0.2136 * sin(2 * m)
		- 0.1851 * sin(s) - 0.1143 * sin(2 * f) + 0.0588 * sin(e - 2 * m)
		+ 0.0571 * sin(e - s - m) + 0.0533 * sin(e + m) + 0.0458 * sin(e - s)
		- 0.0409 * sin(s - m) - 0.0347 * sin(d) - 0.0304 * sin(s + m)
		+ 0.0153 * sin(e - 2 * f) - 0.0125 * sin(m + 2 * f) + 0.0110 * sin(m - 2 * f))
	var lat := deg_to_rad(
		5.1281 * sin(f) + 0.2806 * sin(m + f) + 0.2777 * sin(m - f)
		+ 0.1732 * sin(e - f) + 0.0554 * sin(e - m + f) + 0.0463 * sin(e - m - f)
		+ 0.0326 * sin(e + f) + 0.0172 * sin(2 * m + f) + 0.0093 * sin(e + m - f))
	var distance := (385001.0 - 20905.0 * cos(m) - 3699.0 * cos(e - m)
		- 2956.0 * cos(e) - 570.0 * cos(2 * m) + 246.0 * cos(e - 2 * m))
	var y := cos(lat) * sin(lon)
	var z := sin(lat)
	var geocentric := Vector3(cos(lat) * cos(lon), y * cos(slope) - z * sin(slope),
		y * sin(slope) + z * cos(slope))
	# Subtract the observer's radius before normalizing. Near the horizon
	# this lowers the moon by about a degree, enough to change a moonrise.
	var local := frame.transposed() * geocentric
	local.y -= EARTH_RADIUS_KM / distance
	return local.normalized()


static func fraction(sun: Vector3, moon: Vector3) -> float:
	return clampf((1.0 - moon.dot(sun)) * 0.5, 0.0, 1.0)

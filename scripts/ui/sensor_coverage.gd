class_name SensorCoverage
## What the commander's own sensors cover right now, as discs for the chart to light: everything
## outside them is drawn dark, so turning a radar off, or a contact sitting beyond reach, is
## something you can see at a glance rather than something you have to infer.
##
## Presentation only. It reads the commander's own units (their real positions, as the chart
## already shows them) and the same Detection figures the sensor rings use. It never reads an
## enemy unit or a track's truth.

## How each disc lights the chart. The shader (chart_palette.gdshaderinc) uses the same numbers.
const RADAR_SURFACE := 0.0  # a radar's reach against a ship on the surface: fully lit
const RADAR_AIR := 1.0  # air search beyond the surface horizon: aircraft are seen, ships are not
const SONAR := 2.0  # under water only: lit with a sea-green tint
## The shader holds this many discs. Surface radar is kept first, then sonar, then air search.
const MAX_DISCS := 48


## Direct-path estimates for a target on the same side of the layer, with a noisy ship
## as the passive reference. Only the listener's end of the path is known. A quieter
## target, a layer crossing or a shallower floor at the far end can reduce the range.
## Keep the AI's nominal search radius separate from these local conditions.
class SonarRanges:
	var passive_nm := 0.0
	var active_nm := 0.0  # available if ordered, even when currently passive
	var passive_astern_nm := 0.0
	var active_astern_nm := 0.0

	func _init(u: Unit) -> void:
		if not u.is_engageable():
			return
		var floor_m := Acoustics.bottom_m(u, true)
		var efficiency := u.sensor_efficiency()
		var listening := efficiency * Detection.sonar_environment_factor() * Acoustics.shallow_factor(floor_m, Acoustics.SHALLOW_PASSIVE_FLOOR)
		var ping := efficiency * Acoustics.shallow_factor(floor_m, Acoustics.SHALLOW_ACTIVE_FLOOR)
		for s in u.sensors:
			if s.kind != "sonar" or not Detection.sonar_sensor_ready(u, s, true):
				continue
			var passive := s.passive_sensitivity_nm * Detection.self_noise_factor(u, s) * listening
			var active := s.active_range_nm * ping
			passive_nm = maxf(passive_nm, passive)
			active_nm = maxf(active_nm, active)
			if not Detection.has_baffles(u, s):
				passive_astern_nm = maxf(passive_astern_nm, passive)
				active_astern_nm = maxf(active_astern_nm, active)


## Discs, Vector4(centre x, centre y, radius nm, kind), for every sensor the faction has working.
## Each unit contributes at most one disc of each kind. A boat that has not checked in is left out:
## the commander does not know where it is listening from.
static func discs(units: Array) -> Array[Vector4]:
	var surface: Array[Vector4] = []
	var sonar: Array[Vector4] = []
	var air: Array[Vector4] = []
	for u: Unit in units:
		if u == null or not u.alive or (u.is_aircraft() and not u.in_flight()):
			continue
		if not SubmarineComms.connected(u):
			continue
		var at := SubmarineComms.reported_position(u)
		if u.radar_emitting():
			var efficiency := u.sensor_efficiency()
			var r := Detection.nominal_radar_ring_nm(u) * efficiency
			if r > 0.0:
				surface.append(Vector4(at.x, at.y, r, RADAR_SURFACE))
			var reach := 0.0
			for s: SensorSpec in u.sensors:
				if s.kind == "radar":
					reach = maxf(reach, s.range_air_nm)
			reach *= efficiency
			if reach > r + 1.0:
				air.append(Vector4(at.x, at.y, reach, RADAR_AIR))
		if not u.has_sonar():
			continue
		var ranges := SonarRanges.new(u)
		var listening := maxf(ranges.passive_nm, ranges.active_nm if u.active_sonar_on else 0.0)
		if listening > 0.0:
			sonar.append(Vector4(at.x, at.y, listening, SONAR))
	var out: Array[Vector4] = []
	for group: Array[Vector4] in [surface, sonar, air]:
		group.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.z > b.z)
		for d in group:
			if out.size() >= MAX_DISCS:
				return out
			out.append(d)
	return out


## Whether a world point is inside the lit part of the chart for these discs, and how: "radar",
## "air", "sonar" or "" for dark. For the hover readout and the tests.
static func cover_at(list: Array[Vector4], w: Vector2) -> String:
	var best := ""
	for d in list:
		if w.distance_to(Vector2(d.x, d.y)) > d.z:
			continue
		if d.w == RADAR_SURFACE:
			return "radar"
		if d.w == RADAR_AIR and best != "sonar":
			best = "air"
		elif d.w == SONAR and best == "":
			best = "sonar"
		elif d.w == SONAR and best == "air":
			best = "air + sonar"
	return best

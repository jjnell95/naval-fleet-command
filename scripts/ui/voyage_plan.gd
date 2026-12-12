extends RefCounted
## Shared by the chart and Sailing Orders. Only the platform's own movement plan
## enters the estimate. No simulation ticks or changes to the ship are required.

static func passage_speed(u: Unit) -> float:
	if u == null or u.spec == null:
		return 0.0
	var ordered := u.ordered_speed_kn if u.ordered_speed_kn > 0.0 else u.spec.cruise_speed_kn
	return clampf(ordered, 0.0, u.effective_max_speed())


## The Z clock in the ship readout rolls at midnight. Count days from the
## current watch, even if the mission is already several days old.
static func eta(_simulation: Simulation, seconds_from_now: float) -> String:
	if not is_finite(seconds_from_now) or seconds_from_now < 0.0:
		return "—"
	var current := SimClock.start_unix_time + int(SimClock.sim_time)
	var arrival := current + ceili(seconds_from_now)
	if SimClock.start_unix_time <= 0:
		return Geo.format_duration(arrival)
	var days := floori(arrival / 86400.0) - floori(current / 86400.0)
	return Time.get_time_string_from_unix_time(arrival) + "Z" + (" +%dd" % days if days > 0 else "")


## The current route table keeps a zero speed order stopped. A *new* move,
## in contrast, starts a ship at cruise as Unit.apply_order does.
static func route_eta(sim: Simulation, u: Unit) -> String:
	if u.waypoints.is_empty() or u.ordered_speed_kn <= 0.0 or passage_speed(u) <= 0.0:
		return "—"
	return eta(sim, Terrain.route_length_nm(u.position, PackedVector2Array(u.waypoints)) * 3600.0 / passage_speed(u))


## Meet at distinct points within a joint station instead of plotting two
## hulls on top of each other. Try the centre if the assigned berth is ashore.
static func station_route(u: Unit, station: MissionObjective, ships: Array[Unit] = []) -> PackedVector2Array:
	var berth := station.callsigns.find(u.callsign)
	var slots := station.callsigns.size()
	if slots == 0:
		berth = ships.find(u)
		slots = ships.size()
	if (station.count > 1 or not station.opposed_by.is_empty()) and berth >= 0:
		var angle := TAU * berth / slots
		var offset := minf(0.22, station.radius_nm * 0.55)
		var route := Terrain.sea_route(u.position, station.center + Vector2.LEFT.rotated(angle) * offset)
		if not route.is_empty():
			return route
	return Terrain.sea_route(u.position, station.center)

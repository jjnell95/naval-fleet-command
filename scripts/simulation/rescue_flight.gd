class_name RescueFlight
extends Airlift
## An unarmed evacuation from a friendly ship. No extra mission registry.
## The aircraft's saved booking reserves a party until pickup or recall.
## All distances, times and party sizes are GAMEPLAY_ESTIMATE.

const HOVER_M := 52.0
const APPROACH_NM := 1.25
const PICKUP_NM := 0.008
const MAX_WAITING := 1000

var party := 0


static func passengers(count: int) -> String:
	return "1 person" if count == 1 else "%d people" % count


static func transfer_time(count: int) -> float:
	return 24.0 + 12.0 * count


static func pickup_point(ship: Unit) -> Vector2:
	return ship.position - Geo.heading_to_vector(ship.heading_deg) * (ship.spec.length_m * 0.32 / 1852.0)


static func eligible(ship: Unit, base: Unit) -> bool:
	return ship != null and ship != base and ship.alive and not ship.departed and ship.spec.domain == "surface" and ship.faction == base.faction and ship.awaiting_rescue > 0


static func available(ship: Unit, roster: Array) -> int:
	var count := ship.awaiting_rescue
	for a: Unit in roster:
		if a.rescue_ship == ship and a.alive and not a.departed and a.people_aboard == 0:
			count -= a.rescue_party
	return maxi(0, count)


## One row per ready type at each base. The chart compares the same estimates
## as F3. The order handler always checks the ship and available seats afresh.
class Options:
	var waiting := 0
	var flights: Array[RescueFlight] = []
	var refusal := ""


static func options(ship: Unit, side: String, missions: AirMissionManager, limit := 0) -> Options:
	if ship == null or not ship.alive or ship.departed or ship.faction != side or ship.spec.domain != "surface" or ship.awaiting_rescue < 1:
		return null
	if missions == null or missions.unit_manager == null or not missions.unit_manager.units.has(ship):
		return null
	var offer := Options.new()
	var roster := missions.unit_manager.units
	offer.waiting = available(ship, roster)
	if offer.waiting == 0:
		return offer
	for base: Unit in roster:
		if base == ship or base.faction != side or not base.alive or base.departed or base.embarked.is_empty():
			continue
		var seen := {}
		for a: Unit in base.embarked:
			if not a.ready_to_launch() or a.departed or a.faction != side or a.home != base or a.spec.rescue_seats <= 0 or seen.has(a.spec.id):
				continue
			seen[a.spec.id] = true
			# A shorter menu only needs the quickest flights. Even with
			# instant launch, pickup and landing, both legs take time.
			if limit > 0 and offer.flights.size() == limit:
				var speed := maxf(1.0, a.spec.flight_speed("transit"))
				if 2.0 * _leg_seconds(base, ship, speed) > offer.flights[limit - 1].eta_s:
					continue
			var quote := _quote(base, a.spec.id, ship, missions, offer.waiting)
			if quote.reason == "":
				offer.flights.append(quote)
				if limit > 0:
					offer.flights.sort_custom(_earlier)
					if offer.flights.size() > limit:
						offer.flights.pop_back()
			elif offer.refusal == "":
				offer.refusal = "%s · %s" % [base.callsign, quote.reason]
	if limit <= 0:
		offer.flights.sort_custom(_earlier)
	return offer


static func _leg_seconds(base: Unit, ship: Unit, speed: float) -> float:
	return base.position.distance_to(ship.position) / Geo.knots_to_nm_per_s(speed)


static func _earlier(a: RescueFlight, b: RescueFlight) -> bool:
	if a.eta_s != b.eta_s:
		return a.eta_s < b.eta_s
	if a.party != b.party:
		return a.party > b.party
	return a.aircraft.callsign < b.aircraft.callsign


static func plan(base: Unit, type_id: String, ship: Unit, missions: AirMissionManager) -> RescueFlight:
	return _quote(base, type_id, ship, missions, -1)


static func _quote(base: Unit, type_id: String, ship: Unit, missions: AirMissionManager, waiting: int) -> RescueFlight:
	var flight := RescueFlight.new()
	flight.reason = flight._select(base, type_id, missions, Job.RESCUE)
	if flight.reason == "":
		flight.reason = flight._check_rescue(base, ship, missions.unit_manager.units, waiting)
	return flight


func _check_rescue(base: Unit, ship: Unit, roster: Array, waiting: int) -> String:
	if not eligible(ship, base) or not roster.has(ship):
		return "Choose another friendly ship with people awaiting rescue."
	var spec := aircraft.spec
	party = mini(spec.rescue_seats, waiting if waiting >= 0 else available(ship, roster))
	if party < 1:
		return "All remaining passengers on this ship have a flight coming."
	var speed := maxf(1.0, spec.flight_speed("transit"))
	var trip_s := _leg_seconds(base, ship, speed)
	var work_s := transfer_time(party) + HOVER_M / maxf(spec.altitude_rate_m_s, 1.0)
	var outbound := trip_s * spec.fuel_burn_rate(speed) + work_s * spec.fuel_burn_rate(0.0)
	var inbound := AviationManager.transit_fuel_required(spec, ship.position, spec.cruise_altitude_m, base)
	if outbound + maxf(spec.endurance_s * AviationManager.BINGO_FRACTION, inbound) >= spec.endurance_s:
		return "Not enough endurance for pickup and return."
	eta_s = AviationManager.launch_eta(spec, base) + 2.0 * trip_s + work_s + AviationManager.approach_time(spec, base)
	return ""


static func dispatch(base: Unit, order: Order, missions: AirMissionManager) -> bool:
	var flight := plan(base, order.aircraft_id, order.rescue_ship, missions)
	if flight.reason != "":
		order.receipt = flight.reason
		return false
	var a := missions.aviation_manager.launch(base, flight.aircraft.callsign)
	if a == null:
		order.receipt = "Departure no longer available."
		return false
	a.rescue_ship = order.rescue_ship
	a.rescue_party = flight.party
	a.rescue_elapsed_s = 0.0
	order.receipt = "%s assigned to bring %s back from %s." % [a.callsign, passengers(a.rescue_party), a.rescue_ship.callsign]
	return true


static func release(a: Unit) -> void:
	a.rescue_ship = null
	a.rescue_party = 0
	a.rescue_elapsed_s = 0.0
	a.rescue_slot = -1


## Claim the stern on arrival, not when booked. A distant aircraft cannot
## lock out a nearer one. A recall or loss frees the slot on the next tick.
static func _join_queue(a: Unit, roster: Array) -> void:
	var last := 0
	var behind := false
	for other: Unit in roster:
		if other == a or other.rescue_ship != a.rescue_ship or not other.alive or other.departed:
			continue
		if other.rescue_slot < 0 or other.people_aboard > 0:
			continue
		last = maxi(last, other.rescue_slot)
		if a.rescue_slot < 0 or other.rescue_slot < a.rescue_slot:
			behind = true
	if not behind:
		a.rescue_slot = 0
	elif a.rescue_slot < 0:
		a.rescue_slot = last + 1


static func _aim(a: Unit) -> Vector2:
	var point := pickup_point(a.rescue_ship)
	if a.rescue_slot > 0:
		var angle := fposmod(a.rescue_slot * 137.5, 360.0)
		point += Geo.heading_to_vector(angle) * (0.36 + 0.16 * (a.rescue_slot % 3))
	return point


## The last leg tracks the stern directly. The aircraft can translate while
## turning to match the hull. Movement still applies vertical and terrain limits.
static func approach(a: Unit, dt: float) -> bool:
	var ship := a.rescue_ship
	if ship == null or a.people_aboard > 0 or a.evasion_remaining_s > 0.0:
		return false
	var point := _aim(a)
	var gap := a.position.distance_to(point)
	if a.rescue_slot < 0 or gap > APPROACH_NM:
		return false
	var turn := a.spec.turn_rate_deg_s * dt
	a.ordered_heading_deg = ship.heading_deg if gap < 0.08 else Geo.bearing_deg(a.position, point)
	a.heading_deg = fposmod(a.heading_deg + clampf(Geo.heading_delta(a.heading_deg, a.ordered_heading_deg), -turn, turn), 360.0)
	# A matched ship has advanced one tick by the time the aircraft
	# moves. Do not count that separation as extra closing speed.
	var close := maxf(0.0, gap - Geo.knots_to_nm_per_s(ship.speed_kn) * dt - 0.0001)
	var braking := sqrt(2.0 * a.spec.accel_kn_s * close * 3600.0)
	a.ordered_speed_kn = minf(a.effective_max_speed(), ship.speed_kn + braking)
	a.speed_kn = move_toward(a.speed_kn, a.ordered_speed_kn, a.spec.accel_kn_s * dt)
	a.position = a.position.move_toward(point, Geo.knots_to_nm_per_s(a.speed_kn) * dt)
	a.ordered_altitude_m = HOVER_M if a.rescue_slot == 0 else 110.0
	return true


## An interrupted lift pauses while the aircraft regains its position. The
## source count changes only on a complete lift. Safe landings are scored later.
static func advance(a: Unit, dt: float, aviation: AviationManager) -> void:
	var ship := a.rescue_ship
	if not eligible(ship, a) or ship.awaiting_rescue < a.rescue_party:
		aviation.request_return(a)
		return
	if a.rescue_slot > 0 or (a.rescue_slot < 0 and a.position.distance_to(pickup_point(ship)) <= APPROACH_NM + 0.3):
		_join_queue(a, aviation.unit_manager.units)
	var point := _aim(a)
	var gap := a.position.distance_to(point)
	a.waypoints.assign([point])
	if gap > APPROACH_NM:
		a.ordered_speed_kn = a.spec.flight_speed("transit")
		var descent_nm := Geo.knots_to_nm_per_s(a.ordered_speed_kn) * a.spec.cruise_altitude_m / maxf(a.spec.altitude_rate_m_s, 1.0)
		a.ordered_altitude_m = HOVER_M if gap < descent_nm + APPROACH_NM else a.spec.cruise_altitude_m
		return
	if a.rescue_slot != 0 or gap > PICKUP_NM or a.speed_kn > ship.speed_kn + 3.0:
		return
	if absf(a.altitude_m - HOVER_M) > 1.0 or a.evasion_remaining_s > 0.0:
		return
	a.rescue_elapsed_s += dt
	if a.rescue_elapsed_s < transfer_time(a.rescue_party):
		return
	a.rescue_slot = -1
	a.people_aboard = a.rescue_party
	ship.awaiting_rescue -= a.people_aboard
	aviation.people_picked_up.emit(a, ship, a.people_aboard)
	aviation.request_return(a)

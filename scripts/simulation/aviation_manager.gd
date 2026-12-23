class_name AviationManager
extends Node
## Deck cycle, fuel, tanking and sonobuoys.
##
## An aircraft exists from scenario load but sits in its hangar until launched, so the player can
## see what is available without those airframes being detectable or shootable. Fuel is the real
## constraint: an airframe is only over the contact for as long as its tanks allow, and it has to
## get home afterwards.
##
## The deck is a cycle, not a door. A carrier works several catapults at once and recovers down a
## single angled deck, and everything that lands has to be fuelled, rearmed and respotted before
## it counts as a sortie again. That is what makes a big deck worth having and what stops one
## frigate hangar from flying an unlimited war. A tanker extends the whole thing: an aircraft that
## can reach a basket does not have to go home when it hits bingo.

signal aircraft_launched(aircraft: Unit, parent: Unit)
signal aircraft_recovered(aircraft: Unit, parent: Unit)
signal people_picked_up(aircraft: Unit, ship: Unit, count: int)
signal people_landed(aircraft: Unit, base: Unit, count: int)
signal cargo_delivered(aircraft: Unit, base: Unit, crates: int)
signal evacuation_landed(aircraft: Unit, origin: Unit, base: Unit, count: int)
signal recovery_requested(aircraft: Unit, destination: Unit)
signal aircraft_lost(aircraft: Unit, reason: String)
signal aircraft_bingo(aircraft: Unit)
signal launch_rejected(parent: Unit, reason: String)
signal sonobuoy_deployed(buoy: Sonobuoy, aircraft: Unit)
signal aircraft_ready(aircraft: Unit, parent: Unit)
signal aircraft_tanking(aircraft: Unit, tanker: Unit)
signal aircraft_departed(aircraft: Unit)

const CYCLE_DT := 1.0
## Flight states of an airframe physically aboard its base (besides STOWED, which _run_cycle takes
## first): it shares the base's fate.
const ABOARD_STATES := [Unit.FlightState.LAUNCHING, Unit.FlightState.TURNAROUND, Unit.FlightState.RESERVE]
const RECOVERY_RANGE_NM := 2.5
const BINGO_FRACTION := 0.28  # minimum fuel threshold; distant bases require an earlier return
const LANDING_RESERVE_FRACTION := 0.12
const LANDING_TOLERANCE_NM := 0.08
const FINAL_APPROACH_ALTITUDE_M := 30.0
## Tanking. A receiver at bingo looks for a basket before it looks for the deck, and takes it if
## the tanker is closer than the trip home would cost. GAMEPLAY_ESTIMATE throughout: one transfer
## rate stands in for the whole business of joining, plugging and taking a load.
const REFUEL_RANGE_NM := 3.0  # close enough to be on the basket
const REFUEL_RATE := 8.0  # receiver endurance-seconds gained per simulated second
const TANKER_SEARCH_NM := 180.0  # how far a thirsty aircraft will go looking for give
const TANKER_TOPPED_OFF := 0.92  # unplug at this fraction rather than chasing the last drop
## Fuel to spare over the way home, as a fraction of endurance, before a join is begun: the tanker
## moves round its hold while the receiver flies out.
const TANKER_MARGIN_FRACTION := 0.04
const TANKER_RESERVE := 0.30  # a tanker keeps this much of its own fuel to get home on
## Off-map basing. A 200-mile chart does not contain every airfield an aircraft over it flew from,
## and a scenario that has to place every base on the plot cannot show a raid arriving from an air
## complex 400 miles away. An airframe with no deck of its own heads for the edge it can reach and
## is taken off the board when it crosses: it went home, and it is not coming back this scenario.
const OFF_MAP_MARGIN_NM := 12.0
## Marshal. An aircraft back at its deck while the deck cannot take it (the recovery spot is busy,
## catapults are working, or the flight deck is on fire) holds in a stack astern of the ship at its
## economical speed, rather than flying at the ship at transit speed and burning transit fuel.
## GAMEPLAY_ESTIMATE distances and heights; no real case procedure is represented.
const MARSHAL_RANGE_NM := 8.0
const MARSHAL_ASTERN_NM := 5.0
const MARSHAL_HELO_ASTERN_NM := 3.0
const MARSHAL_SLACK_NM := 2.5
const MARSHAL_ALTITUDE_M := 1500.0
const MARSHAL_HELO_ALTITUDE_M := 150.0
## Fuel margins this close are the same state for the order of recovery.
const MARSHAL_FUEL_BAND_S := 600.0
## A deck this badly on fire suspends flight operations both ways.
const DECK_FIRE_LIMIT := 0.35
const DECK_CLOSED_BELOW := 0.35
## An aircraft launched without orders holds this far ahead of its ship until it is given some.
const DEPARTURE_HOLD_NM := 6.0
const HELICOPTER_TURNAROUND_S := 1800.0
## A deck sending a section off several spots at once fires them one after another, this far
## apart, so the wingman follows the lead out a mile or two behind instead of sitting on it.
const LAUNCH_INTERVAL_S := 15.0
## Height a fixed-wing aircraft has as it leaves the deck. GAMEPLAY_ESTIMATE.
const DEPARTURE_ALTITUDE_M := 30.0

var unit_manager: UnitManager
var sonobuoys: Array[Sonobuoy] = []
## The chart, for deciding when an aircraft with no deck has flown off it. Zero extent means no
## chart was set and nothing is ever considered off-map.
var map_center := Vector2.ZERO
var map_extent_nm := 0.0

var _accum := 0.0
var _next_buoy_id := 1


func clear() -> void:
	sonobuoys.clear()
	_next_buoy_id = 1
	_accum = 0.0


## Deck times are gameplay estimates. Sample the conditions when work
## starts and save the remaining seconds as usual. Shore bases ignore waves.
static func cycle_factor(base: Unit) -> float:
	if base == null:
		return 1.0
	var sea := 0.0 if base.spec.flight_facility() == "airfield" else maxf(0.0, Detection.sea_state - 3.0) * 0.06
	var rain := clampf(float(Detection.environment.get("rain_intensity", 0.0)), 0.0, 1.0)
	var visibility := float(Detection.environment.get("visibility_nm", 20.0))
	var weather := rain * 0.10 + clampf((8.0 - visibility) / 8.0, 0.0, 1.0) * 0.10
	var night := (1.0 - Detection.light) * 0.12
	return 1.0 + (sea + weather + night) * clampf(base.spec.deck_weather_factor, 0.0, 2.0)


static func launch_time(spec: PlatformSpec, base: Unit) -> float:
	return spec.launch_time_s * cycle_factor(base)


## Last aircraft in the chosen section, allowing for launches already in progress.
static func launch_eta(spec: PlatformSpec, base: Unit, count := 1) -> float:
	var last_off := -INF
	for other in base.embarked:
		if other.alive and other.flight_state == Unit.FlightState.LAUNCHING:
			last_off = maxf(last_off, other.state_timer_s)
	var interval := LAUNCH_INTERVAL_S * cycle_factor(base)
	return maxf(launch_time(spec, base), last_off + interval) + maxi(0, count - 1) * interval


static func approach_time(spec: PlatformSpec, base: Unit) -> float:
	return spec.recovery_time_s * cycle_factor(base)


static func deck_closure(base: Unit) -> String:
	if base == null or not base.alive:
		return "BASE LOST"
	if base.fire >= DECK_FIRE_LIMIT:
		return "FLIGHT DECK CLOSED BY FIRE"
	if base.component("flight_deck") < DECK_CLOSED_BELOW:
		return "FLIGHT DECK CLOSED BY DAMAGE"
	return ""


static func launch_suspension(base: Unit) -> String:
	var why := deck_closure(base)
	if why != "":
		return why
	return "FLIGHT OPERATIONS SUSPENDED BY DAMAGE" if base.component("weapons") <= 0.15 else ""


## Preview and execution share this predicate: selecting a type must never launch a different one.
func launch_rejection_reason(parent: Unit, which := "") -> String:
	var suspended := launch_suspension(parent)
	if suspended != "":
		return suspended
	var chosen := _launch_candidate(parent, which)
	if chosen == null:
		return "REQUESTED AIRCRAFT NOT READY" if which != "" else "NO AIRCRAFT AVAILABLE"
	if chosen.faction != parent.faction or chosen.home != parent:
		return "AIRCRAFT NOT ASSIGNED TO BASE"
	if not parent.spec.can_operate(chosen.spec):
		return "INCOMPATIBLE FLIGHT DECK"
	if parent.launch_spots_busy() >= parent.spec.launch_capacity():
		return "%s COMMITTED" % launch_spots_name(parent, chosen.spec).to_upper()
	if parent.recovery_spots_busy() > 0 and parent.spec.flight_facility() != "airfield":
		return "DECK RECOVERING"
	return ""


## What a deck launches from, in words: a carrier's catapults, a field's runways, a ski-jump or
## jump-jet deck's launch spots, a small ship's flight deck. A helicopter leaves a carrier from a
## spot on its flight deck, not a catapult.
static func launch_spots_name(parent: Unit, aircraft: PlatformSpec = null) -> String:
	match parent.spec.flight_facility():
		"catobar": return "flight deck" if aircraft != null and aircraft.can_hover else "catapults"
		"airfield": return "runways"
		"helicopter": return "flight deck"
	return "launch spots"


func _launch_candidate(parent: Unit, which: String) -> Unit:
	var available := parent.stowed_aircraft()
	# Exact airframe selection takes precedence over a platform identifier.
	for a in available:
		if a.callsign == which:
			return a
	for a in available:
		if which == "" or a.spec.id == which:
			return a
	return null


## Reserve stores at acceptance, so the next order cannot spend them again.
## A subsequent landing still uses the chosen role until Standard is ordered.
func prepare_aircraft(base: Unit, order: Order, missions: AirMissionManager) -> bool:
	var quote := SortieFit.preview(base, order.aircraft_id, order.aircraft_count, order.sortie_role, missions)
	if quote.reason != "":
		order.receipt = quote.reason
		return false
	base.aviation_stores = quote.stock
	for i in quote.aircraft.size():
		var a := quote.aircraft[i]
		if a.sortie_original.is_empty():
			a.sortie_original = a.sortie_loadout.duplicate()
		a.sortie_role = order.sortie_role
		a.sortie_loadout = quote.fits[i]
		a.magazines = a.sortie_loadout.duplicate()
		a.weapons.clear()
		for id: String in a.sortie_loadout:
			a.weapons.append(DataDB.weapon(id))
		a.flight_state = Unit.FlightState.TURNAROUND
		a.state_timer_s = quote.duration_s
	order.receipt = "Rearming %d × %s for %s. %s" % [order.aircraft_count, quote.aircraft[0].spec.short_name, SortieFit.ROLES[order.sortie_role], quote.summary()]
	return true


## Book the parking spot with the departure. The occupied spot is visible
## to another dispatch, diversion or return order in this same simulation tick.
func dispatch_airlift(base: Unit, order: Order, missions: AirMissionManager) -> bool:
	var dest := order.recovery_base
	var evacuating := order.type == Order.Type.EVACUATE
	var quote := Airlift.evacuation(base, order.aircraft_id, dest, missions) if evacuating else Airlift.preview(base, order.aircraft_id, dest, missions)
	if quote.reason != "":
		order.receipt = quote.reason
		return false
	var a := launch(base, quote.aircraft.callsign)
	if a == null:
		order.receipt = "Departure no longer available."
		return false
	a.airlift_target_id = dest.id
	a.evacuation_party = quote.passengers_booked
	_set_recovery_base(a, dest)
	var load_text := RescueFlight.passengers(a.evacuation_party) if evacuating else Airlift.manifest(a.airlift_cargo)
	order.receipt = "%s departing for %s with %s." % [a.callsign, dest.callsign, load_text]
	return true


## Sends one requested airframe off the deck. Returns null with a reason on rejection.
func launch(parent: Unit, which := "") -> Unit:
	var reason := launch_rejection_reason(parent, which)
	if reason != "":
		launch_rejected.emit(parent, reason)
		return null
	var chosen := _launch_candidate(parent, which)
	chosen.state_timer_s = launch_eta(chosen.spec, parent)
	chosen.flight_state = Unit.FlightState.LAUNCHING
	chosen.position = parent.position
	chosen.heading_deg = parent.heading_deg
	chosen.ordered_heading_deg = parent.heading_deg
	chosen.returning = false
	chosen.initiative_paused = false
	chosen.patrol_active = false
	chosen.clear_station()  # a new sortie starts with no station until it is given one
	chosen.clear_investigation()
	chosen.clear_attack()  # and no result left over from the last one
	_set_recovery_base(chosen, null)
	chosen.tanking_on = null
	chosen.formation_leader = null
	chosen.waypoints.clear()
	return chosen


## Sends a section off one deck. A strike is not flown by single aircraft trickling off a
## catapult, and a deck that can work several spots should be allowed to use them. Returns the
## airframes actually launched, which may be fewer than asked for.
func launch_flight(parent: Unit, count: int, platform_id := "") -> Array[Unit]:
	var out: Array[Unit] = []
	for i in maxi(count, 1):
		var pick := ""
		if platform_id != "":
			var match_found := false
			for a in parent.stowed_aircraft():
				if a.spec.id == platform_id:
					pick = a.callsign
					match_found = true
					break
			if not match_found:
				break
		# Out of spots part-way through a section is a partial launch, not a refusal to report.
		if not out.is_empty() and launch_rejection_reason(parent, pick) != "":
			break
		var a2 := launch(parent, pick)
		if a2 == null:
			break
		out.append(a2)
	return out


## A destination accepts compatible friendly aircraft and reserves a parking spot immediately.
## Occupancy includes airframes still assigned here and accepted diversions from other bases.
static func recovery_rejection_reason(a: Unit, base: Unit, allow_wait := false) -> String:
	if a == null or not a.alive or not a.is_aircraft():
		return "AIRCRAFT UNAVAILABLE"
	if base == null or not base.alive:
		return "BASE LOST"
	if base.faction != a.faction:
		return "BASE NOT FRIENDLY"
	if not base.spec.can_operate(a.spec):
		return "INCOMPATIBLE FLIGHT FACILITY"
	if not allow_wait and deck_closure(base) != "":
		return deck_closure(base)
	var occupied := base.expected_aircraft
	# Each airframe aboard or inbound adds at most one, so a deck with room for every one of them
	# has room: the count is needed only where it could reach the capacity. Every airborne
	# airframe asks this of its base each cycle, and a field holds a whole wing.
	if occupied + base.embarked.size() + base.inbound_aircraft.size() < base.spec.aircraft_capacity:
		return ""
	for other in base.embarked:
		if other != a and other.alive and (other.recovery_base == null or other.recovery_base == base):
			occupied += 1
	for other in base.inbound_aircraft:
		if other != a and other.alive and other.home != base and other.recovery_base == base:
			occupied += 1
	if occupied >= base.spec.aircraft_capacity:
		return "NO AIRCRAFT CAPACITY"
	return ""


func available_recovery_bases(a: Unit) -> Array[Unit]:
	var out: Array[Unit] = []
	if unit_manager == null or a == null:
		return out
	for base in unit_manager.units:
		if recovery_rejection_reason(a, base) == "":
			out.append(base)
	out.sort_custom(func(left: Unit, right: Unit) -> bool:
		return a.position.distance_squared_to(left.position) < a.position.distance_squared_to(right.position))
	return out


## Orders an airframe to its home, a named alternate, or the nearest compatible alternate.
## No destination preserves off-map return for aircraft whose actual airfield is outside the chart.
func request_return(a: Unit, destination: Unit = null) -> bool:
	if a == null or not a.alive or not a.airborne():
		return false
	if destination != null and recovery_rejection_reason(a, destination) != "":
		return false
	var base := destination if destination != null else _preferred_base(a)
	if a.rescue_ship != null and a.people_aboard == 0:
		RescueFlight.release(a)
	var changed := not a.returning or base != a.recovery_base
	DippingSonar.recover(a)
	a.returning = true
	a.patrol_active = false
	a.clear_investigation()
	a.tanking_on = null
	a.formation_leader = null
	a.waypoints.clear()
	_set_recovery_base(a, base)
	if changed:
		recovery_requested.emit(a, base)
	if base != null:
		_steer_return(a, base)
	else:
		_step_off_map_return(a)
	return true


func _set_recovery_base(a: Unit, base: Unit) -> void:
	if a.recovery_base != null:
		a.recovery_base.inbound_aircraft.erase(a)
	a.recovery_base = base
	if base != null and not base.inbound_aircraft.has(a):
		base.inbound_aircraft.append(a)


func _preferred_base(a: Unit) -> Unit:
	if recovery_rejection_reason(a, a.home) == "":
		return a.home
	var open := _nearest_deck(a)
	return open if open != null else waiting_base(a)


## A temporary closure is not a lost base. Hold nearby and check
## again each cycle if there is no open field to divert to.
static func waiting_base(a: Unit) -> Unit:
	for waiting: Unit in [a.recovery_base, a.home]:
		if recovery_rejection_reason(a, waiting, true) == "" and deck_closure(waiting) != "":
			return waiting
	return null


static func sonobuoy_rejection(a: Unit) -> String:
	if a == null or not a.alive or not a.airborne():
		return "Select an airborne aircraft"
	if a.sonobuoys <= 0 or a.spec.sonobuoy_sensitivity_nm <= 0.0 or a.spec.sonobuoy_life_s <= 0.0:
		return "No sonobuoys aboard"
	if Terrain.is_land(a.position):
		return "Fly over water to drop a sonobuoy"
	return ""


## Search crews leave room for a second bearing. A manual drop is always the commander's call.
func buoy_near(a: Unit, spacing_nm: float, now: float) -> bool:
	for b in sonobuoys:
		if b.faction == a.faction and b.alive_at(now) and b.position.distance_to(a.position) < spacing_nm:
			return true
	return false


func deploy_sonobuoy(a: Unit, now: float) -> Sonobuoy:
	if sonobuoy_rejection(a) != "":
		return null
	a.sonobuoys -= 1
	var b := Sonobuoy.new()
	b.id = _next_buoy_id
	_next_buoy_id += 1
	b.faction = a.faction
	b.settle(a.position)
	b.sensitivity_nm = a.spec.sonobuoy_sensitivity_nm
	b.expires_at = now + a.spec.sonobuoy_life_s
	sonobuoys.append(b)
	sonobuoy_deployed.emit(b, a)
	return b


## Remaining time to the cycle that can complete a deck timer, assuming
## no interruptions. Each pass updates the timers in whole cycles.
func cycle_delay(seconds: float) -> float:
	return maxf(1.0, ceilf(seconds / CYCLE_DT)) * CYCLE_DT - _accum


func tick(dt: float, now: float) -> void:
	_accum += dt
	while _accum >= CYCLE_DT - 1e-6:
		_accum -= CYCLE_DT
		_run_cycle(CYCLE_DT, now)


func _run_cycle(dt: float, now: float) -> void:
	for i in range(sonobuoys.size() - 1, -1, -1):
		if not sonobuoys[i].alive_at(now):
			sonobuoys.remove_at(i)
	for u in unit_manager.tick_roster().aircraft:
		if not u.alive:
			continue
		# Airframes physically aboard share the fate of their base; those flying can divert.
		var state := u.flight_state
		if state == Unit.FlightState.STOWED:
			# Most of a fleet's airframes, most of the time, with nothing else to step.
			if u.home != null and not u.home.alive:
				_lose_aircraft(u, "BASE LOST")
			continue
		if state in ABOARD_STATES and u.home != null and not u.home.alive:
			_lose_aircraft(u, "BASE LOST")
			continue
		match u.flight_state:
			Unit.FlightState.RESERVE:
				u.state_timer_s = maxf(u.state_timer_s - dt, 0.0)
				if u.state_timer_s <= 0.0:
					u.flight_state = Unit.FlightState.STOWED
					aircraft_ready.emit(u, u.home)
			Unit.FlightState.LAUNCHING:
				_step_launch(u, dt)
			Unit.FlightState.AIRBORNE:
				_step_airborne(u, dt)
			Unit.FlightState.RECOVERING:
				_step_recovery(u, dt)
			Unit.FlightState.TURNAROUND:
				_step_turnaround(u, dt)
	_run_tanking(dt)


func _step_launch(a: Unit, dt: float) -> void:
	if a.home != null and launch_suspension(a.home) != "":
		return
	a.state_timer_s -= dt
	if a.state_timer_s > 0.0:
		return
	a.flight_state = Unit.FlightState.AIRBORNE
	a.fuel_s = a.spec.endurance_s
	a.ordered_altitude_m = a.spec.cruise_altitude_m
	a.ordered_speed_kn = a.spec.flight_speed("transit")
	if a.home != null:
		a.position = a.home.position
		a.heading_deg = a.home.heading_deg
		a.ordered_heading_deg = a.home.heading_deg
	if not a.spec.can_hover:
		# Off the catapult or the end of the runway with flying speed and a little height, on the
		# deck's heading: a jet is never a stopped thing at sea level.
		a.speed_kn = maxf(a.speed_kn, a.spec.flight_speed("patrol") * Movement.MIN_FLYING_FRACTION)
		a.altitude_m = maxf(a.altitude_m, DEPARTURE_ALTITUDE_M)
	a.tanker_offload_s = a.spec.tanker_offload_s
	a.tanking_on = null
	if a.rescue_ship != null:
		RescueFlight.advance(a, 0.0, self)
		aircraft_launched.emit(a, a.home)
		return
	if a.airlift_target_id >= 0:
		if a.evacuation_party > 0:
			# Boarding consumes only the seats reserved on this flight.
			a.people_aboard = mini(a.evacuation_party, a.home.awaiting_evacuation)
			a.home.awaiting_evacuation -= a.people_aboard
		aircraft_launched.emit(a, a.home)
		if a.recovery_base == null or not request_return(a, a.recovery_base):
			request_return(a)
		return
	# Launched with no task: it holds ahead of its ship where the commander can see it, rather than
	# flying the ship's heading until it reaches bingo. A mission or an order replaces this at once.
	if a.waypoints.is_empty() and not a.has_station() and a.investigation_track == null and a.attack_track == null and a.home != null:
		var departure := a.home.position + Geo.heading_to_vector(a.home.heading_deg) * DEPARTURE_HOLD_NM
		if a.spec.can_hover:
			a.waypoints.append(departure)
			a.ordered_speed_kn = a.spec.flight_speed("patrol")
		else:
			Movement.enter_hold(a, departure)
	aircraft_launched.emit(a, a.home)


func _burn_fuel(a: Unit, dt: float) -> bool:
	var rate := a.spec.fuel_burn_rate(a.speed_kn)
	a.fuel_s = maxf(a.fuel_s - dt * rate, 0.0)
	if a.fuel_s <= 0.0:
		_lose_aircraft(a, "OUT OF FUEL")
		return false
	return true


func _lose_aircraft(a: Unit, reason: String) -> void:
	a.alive = false
	a.flight_state = Unit.FlightState.STOWED
	a.returning = false
	a.tanking_on = null
	a.formation_leader = null
	_set_recovery_base(a, null)
	aircraft_lost.emit(a, reason)


## GAMEPLAY_ESTIMATE: cruise transit, enough time to descend/recover, and a 12% landing reserve.
## The existing 28% bingo remains a minimum; the transit estimate triggers earlier at long range.
func return_fuel_required(a: Unit, base: Unit) -> float:
	var minimum := a.spec.endurance_s * BINGO_FRACTION
	if base == null:
		return minimum
	return maxf(minimum, transit_fuel_required(a.spec, a.position, a.altitude_m, base))


static func transit_fuel_required(spec: PlatformSpec, origin: Vector2, altitude_m: float, base: Unit) -> float:
	var speed := spec.flight_speed("transit")
	var travel_s := origin.distance_to(base.position) / Geo.knots_to_nm_per_s(maxf(speed, 1.0))
	var approach_s := maxf(approach_time(spec, base), altitude_m / maxf(spec.altitude_rate_m_s, 1.0))
	return travel_s * spec.fuel_burn_rate(speed) + approach_s * spec.fuel_burn_rate(speed * 0.5) + spec.endurance_s * LANDING_RESERVE_FRACTION


## The schedule reads the same threshold as the flight. A tanker may
## still keep a receiver on station when it reaches this level.
func bingo_fuel_required(a: Unit) -> float:
	return return_fuel_required(a, _preferred_base(a))


func _step_airborne(a: Unit, dt: float) -> void:
	if not _burn_fuel(a, dt):
		return
	if not a.returning and a.tanking_on == null and a.fuel_s <= bingo_fuel_required(a):
		var tanker := _find_tanker(a) if a.rescue_ship == null else null
		if tanker != null:
			DippingSonar.recover(a)
			a.tanking_on = tanker
			a.patrol_active = false
			a.clear_investigation()
			a.formation_leader = null
			aircraft_tanking.emit(a, tanker)
		else:
			request_return(a)
			aircraft_bingo.emit(a)
	if a.tanking_on != null and _step_tanking_receiver(a):
		return
	if not a.returning:
		if a.rescue_ship != null:
			RescueFlight.advance(a, dt, self)
		return
	var base := a.recovery_base
	if recovery_rejection_reason(a, base) != "":
		base = _preferred_base(a)
		if base != a.recovery_base:
			_set_recovery_base(a, base)
			recovery_requested.emit(a, base)
	if base == null:
		_step_off_map_return(a)
		return
	var gap := a.position.distance_to(base.position)
	var deck_open := cleared_to_land(a, base)
	if gap <= MARSHAL_RANGE_NM and not deck_open:
		_hold_marshal(a, base)
		return
	_steer_return(a, base)
	if a.dip_phase != DippingSonar.Phase.STOWED:
		return
	if gap <= RECOVERY_RANGE_NM and deck_open:
		a.flight_state = Unit.FlightState.RECOVERING
		a.state_timer_s = approach_time(a.spec, base)
		a.waypoints.clear()
		a.ordered_altitude_m = 0.0


## Whether this deck can take an aircraft aboard right now: a recovery spot free, no launch on the
## catapults (a field's runways do both), and no fire bad enough to stop flight operations. A
## helicopter coming home to a carrier uses the carrier's helicopter spot, clear of the angled deck
## and the catapults; with no aircraft named, the question is about the landing area.
static func deck_can_recover(base: Unit, a: Unit = null) -> bool:
	if deck_closure(base) != "":
		return false
	var helo_spots := base.spec.helicopter_recovery_spots()
	if a != null and a.spec.can_hover and helo_spots > 0:
		return _recovering(base, true) < helo_spots
	var busy := base.recovery_spots_busy() - (_recovering(base, true) if helo_spots > 0 else 0)
	if busy >= base.spec.recovery_capacity():
		return false
	var field := base.spec.flight_facility() == "airfield"
	if base.launch_spots_busy() > 0 and not field:
		return false
	return true


## Airframes on their approach to this deck, helicopters or not.
static func _recovering(base: Unit, helicopters: bool) -> int:
	var n := 0
	for other in base.inbound_aircraft:
		if other.alive and other.flight_state == Unit.FlightState.RECOVERING and other.spec.can_hover == helicopters:
			n += 1
	for other in base.embarked:
		if other.alive and other.flight_state == Unit.FlightState.RECOVERING and other.recovery_base == null and other.spec.can_hover == helicopters:
			n += 1
	return n


## Whether the deck calls this aircraft down now. A free spot goes to whichever of the aircraft
## waiting for that spot has the least fuel to spare, not to the first to reach the ship: a jet
## always gets there before a helicopter, and the one that cannot wait must not be the one that
## does. Fuel states within one band of each other are the same state, and then the first back
## goes first, so the one called down keeps its call while it comes in.
static func cleared_to_land(a: Unit, base: Unit) -> bool:
	if not deck_can_recover(base, a):
		return false
	var shared := not (a.spec.can_hover and base.spec.helicopter_recovery_spots() > 0)
	var best: Unit = null
	var best_band := INF
	for other in base.inbound_aircraft:
		if not other.alive or other.flight_state != Unit.FlightState.AIRBORNE or not other.returning or other.recovery_base != base:
			continue
		if other.position.distance_to(base.position) > MARSHAL_RANGE_NM + MARSHAL_SLACK_NM:
			continue
		if (not (other.spec.can_hover and base.spec.helicopter_recovery_spots() > 0)) != shared:
			continue
		var band := floorf(fuel_margin_s(other) / MARSHAL_FUEL_BAND_S)
		if band < best_band:
			best = other
			best_band = band
	# One still on its way in lands if it gets there with nobody waiting for the spot.
	return best == null or best == a


## Seconds this aircraft could hold before it had to be on the deck: what it has left at its
## economical speed, less the approach itself.
static func fuel_margin_s(a: Unit) -> float:
	return a.fuel_s / maxf(a.spec.fuel_burn_rate(a.spec.flight_speed("patrol")), 0.01) - approach_time(a.spec, a.recovery_base)


## Holding in the marshal stack for this deck: back at the ship and waiting for it.
static func in_marshal(a: Unit) -> bool:
	return a.airborne() and a.returning and a.recovery_base != null and a.position.distance_to(a.recovery_base.position) <= MARSHAL_RANGE_NM + MARSHAL_SLACK_NM and not cleared_to_land(a, a.recovery_base)


## The marshal point: astern of the ship, which is where an aircraft is out of the way of the deck
## and set up for the approach when it is called down. A helicopter holds closer in, just clear of
## the deck: its approach is slow, and the deck should not wait on it.
static func marshal_point(base: Unit, a: Unit = null) -> Vector2:
	var astern := MARSHAL_HELO_ASTERN_NM if a != null and a.spec.can_hover else MARSHAL_ASTERN_NM
	return base.position - Geo.heading_to_vector(base.heading_deg) * astern


func _hold_marshal(a: Unit, base: Unit) -> void:
	a.formation_leader = null
	var point := marshal_point(base, a)
	a.ordered_altitude_m = MARSHAL_HELO_ALTITUDE_M if a.spec.can_hover else minf(MARSHAL_ALTITUDE_M, a.spec.cruise_altitude_m)
	if a.position.distance_to(point) > MARSHAL_SLACK_NM:
		a.waypoints.assign([point])
		a.ordered_speed_kn = a.spec.flight_speed("patrol")
	elif a.spec.can_hover:
		a.waypoints.clear()
		a.ordered_speed_kn = 0.0
	elif a.waypoints.is_empty() or a.waypoints.size() == 1:
		Movement.enter_hold(a, point)


func _steer_return(a: Unit, base: Unit) -> void:
	a.formation_leader = null
	a.waypoints.clear()
	a.waypoints.append(base.position)
	a.ordered_speed_kn = a.spec.flight_speed("transit")
	# Descend progressively near the field instead of arriving at cruise height.
	var distance := a.position.distance_to(base.position)
	a.ordered_altitude_m = minf(a.spec.cruise_altitude_m, maxf(150.0, distance * 150.0))


## Shared with the observer so a visible approach can be drawn between
## cycles. Only _step_recovery advances the flight or announces a landing.
static func approach_speed(a: Unit, base: Unit) -> float:
	var half_transit := a.spec.flight_speed("transit") * 0.5
	if a.spec.can_hover:
		# Always close on a moving deck, even on a fast carrier.
		return minf(a.spec.max_speed_kn, base.speed_kn + half_transit)
	return minf(a.spec.max_speed_kn, maxf(half_transit, base.speed_kn * 1.2))


static func approach_position(a: Unit, base: Unit, speed_kn: float, dt: float) -> Vector2:
	if a.position.distance_to(base.position) <= LANDING_TOLERANCE_NM:
		return a.position
	return a.position.move_toward(base.position, Geo.knots_to_nm_per_s(speed_kn) * dt)


static func approach_altitude(time_left: float, position: Vector2, base: Unit) -> float:
	# Stay above the surface until both the deck cycle and horizontal intercept are complete.
	return 0.0 if time_left <= 0.0 and position.distance_to(base.position) <= LANDING_TOLERANCE_NM else FINAL_APPROACH_ALTITUDE_M


## A simplified controlled approach, not a flight-dynamics model. The airframe remains visible,
## consumes fuel, descends at its stated rate and closes on the moving deck before touchdown.
func _step_recovery(a: Unit, dt: float) -> void:
	if not _burn_fuel(a, dt):
		return
	var base := a.recovery_base
	if recovery_rejection_reason(a, base) != "":
		a.flight_state = Unit.FlightState.AIRBORNE
		a.state_timer_s = 0.0
		request_return(a)
		return
	a.state_timer_s = maxf(a.state_timer_s - dt, 0.0)
	a.speed_kn = approach_speed(a, base)
	a.ordered_speed_kn = a.speed_kn
	if a.position.distance_to(base.position) > LANDING_TOLERANCE_NM:
		a.heading_deg = Geo.bearing_deg(a.position, base.position)
		a.position = approach_position(a, base, a.speed_kn, dt)
	a.ordered_altitude_m = approach_altitude(a.state_timer_s, a.position, base)
	a.altitude_m = move_toward(a.altitude_m, a.ordered_altitude_m, maxf(a.spec.altitude_rate_m_s, 1.0) * dt)
	if a.ordered_altitude_m > 0.0 or a.altitude_m > 0.0:
		return
	var origin := a.home
	var passengers := 0
	var landed := 0
	if a.evacuation_party > 0:
		# A diversion to a different field is still a safe landing.
		# Going back to the same queue must not award any progress.
		passengers = a.people_aboard
		if base == origin:
			origin.awaiting_evacuation += passengers
		elif origin != null:
			origin.people_evacuated += passengers
		a.people_aboard = 0
	elif a.people_aboard > 0 and a.rescue_ship != null:
		# Setting people back down on the ship they were lifted from is not a rescue:
		# they wait again, as an evacuation group does when its flight turns back.
		if base == a.rescue_ship:
			a.rescue_ship.awaiting_rescue += a.people_aboard
		else:
			landed = a.people_aboard
			a.rescue_ship.people_rescued += landed
		a.people_aboard = 0
		RescueFlight.release(a)
	var delivered := 0
	if a.evacuation_party == 0 and a.airlift_target_id == base.id and a.airlift_target_id >= 0 and a.home != base and a.airlift_cargo > 0:
		delivered = a.airlift_cargo
		base.cargo_received += delivered
		base.service_crates += delivered
		a.airlift_cargo = 0
	a.airlift_target_id = -1
	a.evacuation_party = 0
	if a.home != null and a.home != base:
		a.home.embarked.erase(a)
	a.home = base
	a.home_callsign = base.callsign
	if not base.embarked.has(a):
		base.embarked.append(a)
	_set_recovery_base(a, null)
	a.position = base.position
	a.heading_deg = base.heading_deg
	a.flight_state = Unit.FlightState.TURNAROUND
	a.state_timer_s = turnaround_for(a, base)
	if base.service_crates > 0 and a.spec.airlift_capacity == 0:
		a.state_timer_s *= Airlift.SERVICE_FACTOR
		base.service_crates -= 1
	a.returning = false
	a.tanking_on = null
	a.clear_station()  # the sortie is over; any relief is the air mission's to send
	a.clear_investigation()
	a.clear_attack()
	a.altitude_m = 0.0
	a.speed_kn = 0.0
	a.ordered_speed_kn = 0.0
	a.waypoints.clear()
	a.completed_sorties += 1
	var facility := base.spec.flight_facility()
	a.completed_sorties_by_facility[facility] = int(a.completed_sorties_by_facility.get(facility, 0)) + 1
	aircraft_recovered.emit(a, base)
	if passengers > 0 and origin != null:
		evacuation_landed.emit(a, origin, base, passengers)
	if landed > 0:
		people_landed.emit(a, base, landed)
	if delivered > 0:
		cargo_delivered.emit(a, base, delivered)


## Deck time for this airframe aboard this base. The deck's figure is for its own air wing; a
## helicopter recovered aboard a carrier is not struck below and respotted like a strike fighter,
## so it takes no longer than it would on a helicopter deck. GAMEPLAY_ESTIMATE.
static func turnaround_for(a: Unit, base: Unit) -> float:
	var deck := base.spec.turnaround_time_s()
	if a.spec.can_hover:
		deck = minf(deck, HELICOPTER_TURNAROUND_S)
	return deck * cycle_factor(base)


## Fuel, ordnance and a spot on the deck. Until this finishes the airframe is aboard but is not a
## sortie anyone can fly, which is the constraint that makes deck size mean something.
func _step_turnaround(a: Unit, dt: float) -> void:
	if a.home != null and deck_closure(a.home) != "":
		return
	a.state_timer_s -= dt
	if a.state_timer_s > 0.0:
		return
	a.flight_state = Unit.FlightState.STOWED
	a.state_timer_s = 0.0
	a.fuel_s = a.spec.endurance_s
	a.tanker_offload_s = a.spec.tanker_offload_s
	a.mine_neutralisers = a.spec.mine_neutralisers
	# Keep the selected mission fit. A diversion cannot conjure weapons its alternate lacks.
	var fit: Dictionary = a.sortie_loadout
	if a.home != null:
		for wid: String in fit:
			var missing := maxi(int(fit[wid]) - a.magazine_count(wid), 0)
			var available := maxi(int(a.home.aviation_stores.get(wid, 0)), 0)
			var issued := mini(missing, available)
			a.magazines[wid] = a.magazine_count(wid) + issued
			a.home.aviation_stores[wid] = available - issued
		var buoys := mini(maxi(a.spec.sonobuoy_count - a.sonobuoys, 0), a.home.aviation_buoys)
		a.sonobuoys += buoys
		a.home.aviation_buoys -= buoys
	aircraft_ready.emit(a, a.home)


## Any friendly deck or field that can take this aircraft. Losing the ship an aircraft came from
## should cost you the sortie, not automatically the airframe.
func _nearest_deck(a: Unit) -> Unit:
	var bases := available_recovery_bases(a)
	return bases[0] if not bases.is_empty() else null


# --- Air-to-air refuelling -------------------------------------------------------------------

## A tanker with give left, close enough to be worth the detour. The trip has to cost less than
## the fuel the receiver still has, and what the tanker can spare it has to cover the way home from
## there, or it trades a landing for a swim.
func _find_tanker(a: Unit) -> Unit:
	if not a.spec.can_refuel or a.is_tanker():
		return null
	var base := _preferred_base(a)
	var best: Unit = null
	var best_d := INF
	for u in unit_manager.tick_roster().aircraft:
		if u == a or not u.alive or not u.airborne() or u.returning or u.faction != a.faction or not u.is_tanker():
			continue
		var d := a.position.distance_to(u.position)
		if d > TANKER_SEARCH_NM or d >= best_d:
			continue
		# Reaching the basket has to be inside what is left in the tanks, with something spare.
		var reach_nm := Geo.knots_to_nm_per_s(a.spec.flight_speed("transit")) * a.fuel_s
		if d > reach_nm * 0.7:
			continue
		# An aircraft with no deck on the chart has no way home to weigh against it.
		if base != null and _tanker_margin_s(a, u, base) < a.spec.endurance_s * TANKER_MARGIN_FRACTION:
			continue
		best_d = d
		best = u
	return best


## The fuel an aircraft would have to spare over the trip home if it joined on this tanker: what is
## left at the basket, and what the tanker can pass it, less the way back from there. Below zero,
## joining costs it its landing.
func _tanker_margin_s(a: Unit, t: Unit, base: Unit) -> float:
	# The tanker goes on burning its own fuel while the receiver flies out to it.
	var spare := t.fuel_s - _join_s(a, t) * t.spec.fuel_burn_rate(t.speed_kn) - t.spec.endurance_s * TANKER_RESERVE
	var give := maxf(minf(t.tanker_offload_s, spare) - _tanker_promised_s(t, a), 0.0)
	var fuel := minf(_fuel_at_tanker(a, t) + give, a.spec.endurance_s * TANKER_TOPPED_OFF)
	return fuel - _fuel_home_from_tanker(a, t, base)


## What the other aircraft joined on this tanker still need from it to get home.
func _tanker_promised_s(t: Unit, receiver: Unit) -> float:
	var promised := 0.0
	for other in unit_manager.tick_roster().aircraft:
		if other == receiver or other.tanking_on != t or not other.alive or not other.airborne():
			continue
		var base := _preferred_base(other)
		if base != null:
			promised += maxf(_fuel_home_from_tanker(other, t, base) + other.spec.endurance_s * TANKER_MARGIN_FRACTION - _fuel_at_tanker(other, t), 0.0)
	return promised


static func _fuel_home_from_tanker(a: Unit, t: Unit, base: Unit) -> float:
	return maxf(a.spec.endurance_s * BINGO_FRACTION, transit_fuel_required(a.spec, t.position, t.altitude_m, base))


static func _join_s(a: Unit, t: Unit) -> float:
	return a.position.distance_to(t.position) / Geo.knots_to_nm_per_s(maxf(a.spec.flight_speed("transit"), 1.0))


static func _fuel_at_tanker(a: Unit, t: Unit) -> float:
	return a.fuel_s - _join_s(a, t) * a.spec.fuel_burn_rate(a.spec.flight_speed("transit"))


## Steers a thirsty receiver onto its tanker. Returns true while the join is the aircraft's job,
## so the normal return-to-deck logic stays out of the way.
func _step_tanking_receiver(a: Unit) -> bool:
	var t := a.tanking_on
	if a.fuel_fraction() >= TANKER_TOPPED_OFF:
		a.tanking_on = null  # full: unplug and go back to work
		a.returning = false
		a.waypoints.clear()
		# Back to the station the refuelling interrupted, if it is still there to go back to.
		if a.has_station() and unit_manager != null:
			unit_manager.resume_station(a, "Refuelled")
		return false
	if t == null or not t.alive or not t.airborne() or t.returning or not t.is_tanker():
		# The tanker is gone — shot down, or it gave away everything it had. The receiver is
		# below bingo and has just spent fuel joining on it, so it goes home now rather than
		# carrying on as though nothing happened.
		request_return(a)
		return false
	if a.position.distance_to(t.position) > REFUEL_RANGE_NM:
		# Still on the way out, and the tanker no longer has enough for it: turn back at once, while
		# that leaves it better off. Once plugged in it takes whatever is there (_run_tanking).
		var base := _preferred_base(a)
		if base != null:
			var margin := _tanker_margin_s(a, t, base)
			if margin < 0.0 and a.fuel_s - return_fuel_required(a, base) > margin:
				request_return(a)
				return false
	a.waypoints.clear()
	a.waypoints.append(t.position)
	a.ordered_altitude_m = t.altitude_m
	a.ordered_speed_kn = a.spec.flight_speed("transit")
	return true


## Moves fuel from tankers to whoever is plugged in. A tanker keeps a reserve for its own trip
## home; an aircraft cannot drain the last of someone else's tanks and strand them both.
func _run_tanking(dt: float) -> void:
	# Only an airborne aircraft can be plugged in.
	for a in unit_manager.tick_roster().aircraft:
		if a.tanking_on == null or not a.alive or not a.airborne():
			continue  # the cheapest test first: almost nothing is plugged in
		var t: Unit = a.tanking_on
		if not t.alive or not t.airborne() or t.returning or not t.is_tanker():
			request_return(a)
			continue
		if a.position.distance_to(t.position) > REFUEL_RANGE_NM:
			continue
		var spare := maxf(t.fuel_s - t.spec.endurance_s * TANKER_RESERVE, 0.0)
		var give := minf(REFUEL_RATE * dt, minf(t.tanker_offload_s, spare))
		var room := maxf(a.spec.endurance_s - a.fuel_s, 0.0)
		give = minf(give, room)
		# With enough aboard to get home, a receiver leaves what the others joining still need.
		var base := _preferred_base(a)
		if base != null and a.fuel_s >= _fuel_home_from_tanker(a, t, base) + a.spec.endurance_s * TANKER_MARGIN_FRACTION:
			give = minf(give, minf(t.tanker_offload_s, spare) - _tanker_promised_s(t, a))
		if give <= 0.0:
			request_return(a)
			continue
		a.fuel_s += give
		t.tanker_offload_s -= give
		t.fuel_s -= give


# --- Off-map basing --------------------------------------------------------------------------

## Flies an aircraft with nowhere on the chart to land towards the nearest edge, and takes it off
## the board once it is past. A Backfire that came from a field four hundred miles inland leaves
## the same way; it is not lost, it is simply no longer this scenario's problem.
func _step_off_map_return(a: Unit) -> void:
	if map_extent_nm <= 0.0:
		return  # no chart: it will fly until the tanks run dry, as before
	var half := map_extent_nm * 0.5
	var local := a.position - map_center
	if a.dip_phase == DippingSonar.Phase.STOWED and (absf(local.x) > half + OFF_MAP_MARGIN_NM or absf(local.y) > half + OFF_MAP_MARGIN_NM):
		a.alive = false
		a.departed = true
		a.flight_state = Unit.FlightState.STOWED
		_set_recovery_base(a, null)
		a.tanking_on = null
		aircraft_departed.emit(a)
		return
	# Head for whichever edge is closest; that is the way back to wherever it came from.
	var exit_point := a.position
	if half - absf(local.x) <= half - absf(local.y):
		exit_point.x = map_center.x + (half + OFF_MAP_MARGIN_NM * 2.0) * signf(local.x if local.x != 0.0 else 1.0)
	else:
		exit_point.y = map_center.y + (half + OFF_MAP_MARGIN_NM * 2.0) * signf(local.y if local.y != 0.0 else 1.0)
	a.waypoints.clear()
	a.waypoints.append(exit_point)
	a.ordered_speed_kn = a.spec.flight_speed("transit")

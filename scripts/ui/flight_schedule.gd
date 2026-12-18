class_name FlightSchedule
extends RefCounted
## A read-only view of the player's flights. Use the live cycle clocks,
## including the current deck and weather adjustments. The end of the
## approach cycle is not a promise of touchdown on a moving ship.

enum Phase { DEPART, FINAL, RETURN, SERVICE, RESERVE, FLYING }
const HEADINGS := ["LAUNCH", "FINAL", "INBOUND", "SERVICE", "RESERVE", "AIRBORNE"]


class Entry:
	var phase: Phase
	var aircraft: Unit
	var base: Unit
	var seconds := -1.0
	var hold := ""

	func label() -> String:
		if phase == Phase.FLYING and aircraft.tanking_on != null:
			return "TANKING"
		if phase == Phase.RETURN and aircraft.recovery_base == null:
			return "EXITING"
		return HEADINGS[phase]

	func base_name() -> String:
		return FlightSchedule.base_label(base)

	func flight_name() -> String:
		return aircraft.callsign.trim_prefix(base.callsign + " ") if base != null else aircraft.callsign

	func remaining() -> String:
		if hold != "":
			return "HOLD"
		if phase == Phase.RETURN or phase == Phase.FLYING:
			return "Fuel %d%%" % aircraft.fuel_percent()
		if phase == Phase.FINAL and seconds <= 0.0:
			return "CLOSING"
		return FlightSchedule.duration(seconds)

	func explanation(aviation: AviationManager = null) -> String:
		if hold != "":
			return hold.capitalize()
		match phase:
			Phase.DEPART:
				return "Departure in " + remaining()
			Phase.FINAL:
				return "Approach cycle complete, closing with the deck" if seconds <= 0.0 else "Approach cycle remaining %s. Touchdown depends on position and height." % remaining()
			Phase.FLYING:
				if aircraft.tanking_on != null:
					var tanker := aircraft.tanking_on
					var who := " · " + tanker.callsign if tanker.alive and tanker.faction == aircraft.faction else ""
					return remaining() + " · Rendezvous or refuelling" + who
				return _fuel_check(aviation)
			Phase.RETURN:
				if aircraft.recovery_base == null:
					return "Leaving the chart  ·  " + remaining()
				return "Returning for recovery  ·  " + remaining()
			Phase.SERVICE:
				return "Ready after turnaround in " + remaining()
		return "Released from reserve in " + remaining()

	# Resolve the preferred field only for the selected flight. A closed
	# home deck can make this a search through the entire fleet.
	func _fuel_check(aviation: AviationManager) -> String:
		if aviation == null or aircraft.spec.endurance_s <= 0.0:
			return "Airborne  ·  " + remaining()
		var threshold := aviation.bingo_fuel_required(aircraft)
		var rate := aircraft.spec.fuel_burn_rate(aircraft.speed_kn)
		var info := "%s · bingo %d%%" % [remaining(), roundi(threshold * 100.0 / aircraft.spec.endurance_s)]
		if aircraft.fuel_s <= threshold:
			return info + " · Fuel check due"
		if rate <= 0.0:
			return info
		var interval := FlightSchedule.duration((aircraft.fuel_s - threshold) / rate)
		return info + " · ~%s to fuel check at current speed and range" % interval

	func priority() -> float:
		if hold != "":
			return 0.0
		if phase == Phase.RETURN or phase == Phase.FLYING:
			return aircraft.fuel_fraction()
		return seconds


static func base_label(base: Unit) -> String:
	return base.callsign if base != null else "No base on chart"


static func duration(seconds: float) -> String:
	var s := ceili(maxf(0.0, seconds))
	if s >= 3600:
		return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
	return "%02d:%02d" % [s / 60, s % 60]


## Inside the landing tolerance the model holds the position while the
## approach cycle finishes. Its speed setting no longer describes motion.
static func over_landing_site(a: Unit) -> bool:
	if a.flight_state != Unit.FlightState.RECOVERING or not a.alive or a.departed:
		return false
	var base := a.recovery_base
	return base != null and base.alive and base.faction == a.faction \
			and a.position.distance_to(base.position) <= AviationManager.LANDING_TOLERANCE_NM


static func landing_readout(a: Unit) -> String:
	if not over_landing_site(a):
		return ""
	var entry := event_for(a, a.faction)
	if entry == null:
		return ""
	var kind := "Runway" if entry.base.spec.flight_facility() == "airfield" else "Deck"
	return kind + " cycle " + entry.remaining()


static func event_for(a: Unit, side: String) -> Entry:
	if a == null or a.faction != side or not a.alive or a.departed or not a.is_aircraft():
		return null
	var phase: Phase
	var base := a.home
	match a.flight_state:
		Unit.FlightState.LAUNCHING:
			phase = Phase.DEPART
		Unit.FlightState.RECOVERING:
			phase = Phase.FINAL
			if a.recovery_base != null:
				base = a.recovery_base
		Unit.FlightState.AIRBORNE:
			phase = Phase.RETURN if a.returning else Phase.FLYING
			if a.returning:
				base = a.recovery_base
		Unit.FlightState.TURNAROUND:
			phase = Phase.SERVICE
		Unit.FlightState.RESERVE:
			phase = Phase.RESERVE
		_:
			return null
	if base == null or base.faction != side or not base.alive:
		if not a.airborne():
			return null
		base = null
	var entry := Entry.new()
	entry.aircraft = a
	entry.base = base
	entry.phase = phase
	if phase == Phase.FLYING or base == null:
		return entry
	if phase != Phase.RETURN:
		entry.seconds = maxf(0.0, a.state_timer_s)
	if phase == Phase.DEPART:
		entry.hold = AviationManager.launch_suspension(base)
	elif phase != Phase.RESERVE:
		entry.hold = AviationManager.deck_closure(base)
	return entry


var groups: Array[Array] = []
var alerts: Array[Unit] = []


## A base can have a departure queue and a recovery in progress at
## the same time. Give each phase its own line. For a return, put
## the aircraft with the least fuel first, as the landing queue does.
func _init(units: Array[Unit], side: String, include_reserve := false) -> void:
	var by_base := {}
	for a: Unit in units:
		if a.ready_alert > 0 and a.faction == side and a.alive:
			alerts.append(a)
		if a.flight_state == Unit.FlightState.STOWED or (not include_reserve and a.flight_state == Unit.FlightState.RESERVE):
			continue
		# The chart has mission rows already. Keep individual flights in F3.
		if a.flight_state == Unit.FlightState.AIRBORNE and not a.returning:
			continue
		var entry := event_for(a, side)
		if entry == null:
			continue
		if not by_base.has(entry.base):
			by_base[entry.base] = {}
		var phases: Dictionary = by_base[entry.base]
		if not phases.has(entry.phase):
			phases[entry.phase] = []
			groups.append(phases[entry.phase])
		var group: Array = phases[entry.phase]
		group.append(entry)
	for group: Array in groups:
		if group.size() < 2:
			continue
		group.sort_custom(func(a: Entry, b: Entry) -> bool:
			if a.priority() == b.priority():
				return a.aircraft.id < b.aircraft.id
			return a.priority() < b.priority())

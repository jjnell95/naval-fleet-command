class_name FlightSchedule
extends RefCounted
## A read-only view of the player's deck work. Use the live cycle clocks,
## including the current deck and weather adjustments. The end of the
## approach cycle is not a promise of touchdown on a moving ship.

enum Phase { DEPART, FINAL, RETURN, SERVICE, RESERVE }
const HEADINGS := ["LAUNCH", "FINAL", "INBOUND", "SERVICE", "RESERVE"]


class Entry:
	var phase: Phase
	var aircraft: Unit
	var base: Unit
	var seconds := -1.0
	var hold := ""

	func label() -> String:
		return HEADINGS[phase]

	func remaining() -> String:
		if hold != "":
			return "HOLD"
		if phase == Phase.RETURN:
			return "Fuel %d%%" % roundi(aircraft.fuel_fraction() * 100.0)
		if phase == Phase.FINAL and seconds <= 0.0:
			return "CLOSING"
		return FlightSchedule.duration(seconds)

	func explanation() -> String:
		if hold != "":
			return hold.capitalize()
		match phase:
			Phase.DEPART:
				return "Departure in " + remaining()
			Phase.FINAL:
				return "Approach cycle complete, closing with the deck" if seconds <= 0.0 else "Approach cycle remaining %s. Touchdown depends on position and height." % remaining()
			Phase.RETURN:
				return "Returning for recovery  ·  " + remaining()
			Phase.SERVICE:
				return "Ready after turnaround in " + remaining()
		return "Released from reserve in " + remaining()

	func priority() -> float:
		if hold != "":
			return 0.0
		if phase == Phase.RETURN:
			return aircraft.fuel_fraction()
		return seconds


static func duration(seconds: float) -> String:
	var s := ceili(maxf(0.0, seconds))
	if s >= 3600:
		return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
	return "%02d:%02d" % [s / 60, s % 60]


static func event_for(a: Unit, side: String) -> Entry:
	if a == null or a.faction != side or not a.alive or not a.is_aircraft():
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
			if not a.returning:
				return null
			phase = Phase.RETURN
			if a.recovery_base != null:
				base = a.recovery_base
		Unit.FlightState.TURNAROUND:
			phase = Phase.SERVICE
		Unit.FlightState.RESERVE:
			phase = Phase.RESERVE
		_:
			return null
	if base == null or base.faction != side or not base.alive:
		return null
	var entry := Entry.new()
	entry.aircraft = a
	entry.base = base
	entry.phase = phase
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
		group.sort_custom(func(a: Entry, b: Entry) -> bool:
			if a.priority() == b.priority():
				return a.aircraft.id < b.aircraft.id
			return a.priority() < b.priority())

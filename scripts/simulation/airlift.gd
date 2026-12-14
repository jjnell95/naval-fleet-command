class_name Airlift
extends RefCounted
## A read-only quote shared by the Air Operations board, computer and order
## handler. Only an explicit dispatch books the flight and the inbound space.

enum Job { CARGO, RESCUE, EVACUATION }

const SERVICE_FACTOR := 0.75  # GAMEPLAY_ESTIMATE for one subsequent turnaround

var aircraft: Unit
var eta_s := 0.0
var passengers_booked := 0
var reason := ""


static func manifest(crates: int) -> String:
	return "1 service crate" if crates == 1 else "%d service crates" % crates


static func preview(base: Unit, type_id: String, dest: Unit, missions: AirMissionManager) -> Airlift:
	var quote := Airlift.new()
	quote.reason = quote._check(base, type_id, dest, missions)
	return quote


static func evacuation(base: Unit, type_id: String, dest: Unit, missions: AirMissionManager) -> Airlift:
	var quote := Airlift.new()
	quote.reason = quote._check(base, type_id, dest, missions, Job.EVACUATION)
	return quote


## Waiting includes people with seats booked on an aircraft still
## on the ground. A lost or cancelled departure frees those seats.
static func waiting(base: Unit) -> int:
	var remaining := base.awaiting_evacuation
	for a in base.embarked:
		if a.alive and not a.departed and a.home == base and a.flight_state == Unit.FlightState.LAUNCHING:
			remaining -= a.evacuation_party
	return maxi(0, remaining)


## Cargo, evacuation and rescue share a deck queue. Check its bookings before offering
## a particular aircraft to the player or accepting an order for it.
func _select(base: Unit, type_id: String, missions: AirMissionManager, job: Job) -> String:
	if base == null or not base.alive or missions == null or missions.unit_manager == null or missions.aviation_manager == null or not missions.unit_manager.units.has(base):
		return "Departure base unavailable."
	var spec := DataDB.platform(type_id)
	if job == Job.EVACUATION and (spec == null or spec.evacuation_seats <= 0):
		return "Choose an evacuation transport."
	if job == Job.RESCUE and (spec == null or not spec.can_hover or spec.rescue_seats <= 0):
		return "Choose a rescue helicopter or tiltrotor."
	if job == Job.CARGO and (spec == null or spec.airlift_capacity <= 0):
		return "Choose a transport carrying service crates."
	for m in missions.missions:
		if m.active and not m.cancelled and m.base == base and m.platform_id == type_id and m.pending_launches > 0:
			return "A mission is waiting to launch this type."
	for a in base.stowed_aircraft():
		if a.spec == spec and a.home == base and (job != Job.CARGO or a.airlift_cargo > 0) and missions.mission_for(a) == null:
			aircraft = a
			break
	if aircraft == null:
		if job == Job.EVACUATION:
			return "No %s ready for evacuation." % spec.short_name
		return ("No %s ready for rescue." if job == Job.RESCUE else "No loaded %s ready at this base.") % spec.short_name
	var aviation := missions.aviation_manager
	if aviation._launch_candidate(base, aircraft.callsign) != aircraft:
		return "The transport needs a unique callsign."
	var why := aviation.launch_rejection_reason(base, aircraft.callsign)
	if why != "":
		return why.capitalize()
	return ""


func _check(base: Unit, type_id: String, dest: Unit, missions: AirMissionManager, job := Job.CARGO) -> String:
	var why := _select(base, type_id, missions, job)
	if why != "":
		return why
	var spec := aircraft.spec
	if dest == null or dest == base or not missions.unit_manager.units.has(dest):
		return "Choose a different friendly base that can receive this type."
	if job == Job.EVACUATION:
		if base.spec.flight_facility() != "airfield" or dest.spec.flight_facility() != "airfield":
			return "Choose two different friendly airfields."
		passengers_booked = mini(spec.evacuation_seats, waiting(base))
		if passengers_booked == 0:
			return "Everyone waiting here has a seat." if base.awaiting_evacuation > 0 else "No one is waiting for evacuation here."
	why = AviationManager.recovery_rejection_reason(aircraft, dest)
	if why != "":
		return "%s. %s." % [dest.callsign, why.capitalize()]
	if AviationManager.transit_fuel_required(spec, base.position, spec.cruise_altitude_m, dest) > spec.endurance_s:
		return "Destination beyond flight endurance."
	var travel_s := base.position.distance_to(dest.position) / Geo.knots_to_nm_per_s(maxf(1.0, spec.flight_speed("transit")))
	eta_s = AviationManager.launch_eta(spec, base) + travel_s + AviationManager.approach_time(spec, dest)
	return ""

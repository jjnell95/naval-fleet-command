class_name Airlift
extends RefCounted
## A read-only quote shared by the Air Operations board, computer and order
## handler. Only an explicit dispatch books the flight and the inbound space.

const SERVICE_FACTOR := 0.75  # GAMEPLAY_ESTIMATE for one subsequent turnaround

var aircraft: Unit
var eta_s := 0.0
var reason := ""


static func manifest(crates: int) -> String:
	return "1 service crate" if crates == 1 else "%d service crates" % crates


static func preview(base: Unit, type_id: String, dest: Unit, missions: AirMissionManager) -> Airlift:
	var quote := Airlift.new()
	quote.reason = quote._check(base, type_id, dest, missions)
	return quote


func _check(base: Unit, type_id: String, dest: Unit, missions: AirMissionManager) -> String:
	if base == null or not base.alive or missions == null or missions.unit_manager == null or missions.aviation_manager == null or not missions.unit_manager.units.has(base):
		return "Departure base unavailable."
	var spec := DataDB.platform(type_id)
	if spec == null or spec.airlift_capacity <= 0:
		return "Choose a transport carrying service crates."
	for m in missions.missions:
		if m.active and not m.cancelled and m.base == base and m.platform_id == type_id and m.pending_launches > 0:
			return "A mission is waiting to launch this type."
	for a in base.stowed_aircraft():
		if a.spec == spec and a.home == base and a.airlift_cargo > 0 and missions.mission_for(a) == null:
			aircraft = a
			break
	if aircraft == null:
		return "No loaded %s ready at this base." % spec.short_name
	var aviation := missions.aviation_manager
	if aviation._launch_candidate(base, aircraft.callsign) != aircraft:
		return "The transport needs a unique callsign."
	var why := aviation.launch_rejection_reason(base, aircraft.callsign)
	if why != "":
		return why.capitalize()
	if dest == null or dest == base or not missions.unit_manager.units.has(dest):
		return "Choose a different friendly base that can receive this type."
	why = AviationManager.recovery_rejection_reason(aircraft, dest)
	if why != "":
		return "%s. %s." % [dest.callsign, why.capitalize()]
	if AviationManager.transit_fuel_required(spec, base.position, spec.cruise_altitude_m, dest) > spec.endurance_s:
		return "Destination beyond flight endurance."
	var travel_s := base.position.distance_to(dest.position) / Geo.knots_to_nm_per_s(maxf(1.0, spec.flight_speed("transit")))
	eta_s = AviationManager.launch_eta(spec, base) + travel_s + AviationManager.approach_time(spec, dest)
	return ""

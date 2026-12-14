class_name SortieFit
extends RefCounted
## A read-only quote for the next group in deck order. The mission author's fit limits
## the choices, even when the host stocks other types. No stores move until the order
## is checked again by AviationManager and the entire group can be prepared.

const ROLES := {
	"standard": "Standard",
	"air": "Air defence",
	"surface": "Anti-ship",
	"subsurface": "Anti-submarine",
	"land": "Strike",
}

var aircraft: Array[Unit] = []
var fits: Array[Dictionary] = []
var stock: Dictionary = {}
var duration_s := 0.0
var taken := 0
var returned := 0
var reason := ""


static func original(a: Unit) -> Dictionary:
	# Older saves only have the authored sortie_loadout. Keep a separate copy
	# the first time a player changes it. An intentionally empty fit stays empty.
	return a.sortie_loadout if a.sortie_original.is_empty() else a.sortie_original


static func for_role(a: Unit, role: String) -> Dictionary:
	var fit := {}
	var authored := original(a)
	for id: String in authored:
		var item := DataDB.weapon(id)
		if item != null and (role == "standard" or item.target_types.has(role)):
			fit[id] = int(authored[id])
	return fit


static func duration(a: Unit, base: Unit) -> float:
	# GAMEPLAY_ESTIMATE. A ready aircraft needs only part of a full turnaround.
	return ceilf(maxf(30.0, base.spec.rearm_fraction * AviationManager.turnaround_for(a, base)))


static func preview(base: Unit, type_id: String, count: int, role: String, missions: AirMissionManager) -> SortieFit:
	var quote := SortieFit.new()
	quote.reason = quote._check(base, type_id, count, role, missions)
	return quote


func _check(base: Unit, type_id: String, count: int, role: String, missions: AirMissionManager) -> String:
	var closure := AviationManager.launch_suspension(base)
	if closure != "":
		return closure.capitalize()
	if not ROLES.has(role):
		return "Choose a listed role."
	if count <= 0:
		return "Set the number of ready aircraft to rearm."
	# A queued mission owns the next suitable aircraft of this type, even before
	# it has a callsign. Don't change its fit under it.
	for m in missions.missions:
		if m.active and not m.cancelled and m.base == base and m.platform_id == type_id and m.pending_launches > 0:
			return "A mission is waiting to launch this type."
	stock = base.aviation_stores.duplicate()
	var changed := false
	for a in base.stowed_aircraft():
		if a.spec.id != type_id:
			continue
		if a.home != base or a.faction != base.faction or missions.mission_for(a) != null:
			return "%s is already assigned." % a.callsign
		var fit := for_role(a, role)
		if not fit.values().any(func(n: int) -> bool: return n > 0):
			return "%s has no %s loadout in this mission." % [a.callsign, ROLES[role]]
		aircraft.append(a)
		fits.append(fit)
		changed = changed or fit != a.magazines or fit != a.sortie_loadout
		for id: String in a.magazines:
			stock[id] = int(stock.get(id, 0)) + a.magazine_count(id)
		if aircraft.size() == count:
			break
	if aircraft.size() < count:
		return "Only %d ready. Choose a smaller group or wait." % aircraft.size()
	if not changed:
		return "The selected aircraft already carry this loadout."
	for fit in fits:
		for id: String in fit:
			var left := int(stock.get(id, 0)) - int(fit[id])
			if left < 0:
				return "Insufficient base stock for this group. Try fewer aircraft or another role."
			stock[id] = left
	for id: String in stock:
		var delta := int(stock[id]) - int(base.aviation_stores.get(id, 0))
		returned += maxi(delta, 0)
		taken += maxi(-delta, 0)
	duration_s = duration(aircraft[0], base)
	return ""


func summary() -> String:
	if reason != "":
		return reason
	return "Ready in %dm %02ds  ·  Base stock  %d taken, %d returned" % [int(duration_s) / 60, int(duration_s) % 60, taken, returned]

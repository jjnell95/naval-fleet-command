extends RefCounted
## Watch work on the selected deck. The chart hook stays on the ship
## or airfield. Use existing displayed models, including visiting flights.

const Art := preload("res://scripts/ui/world_light_points.gd")
const Field := preload("res://scripts/ui/world_airfield.gd")
const FlightDeck := preload("res://scripts/ui/world_carrier_deck.gd")
const Motion := preload("res://scripts/ui/world_carrier_motion.gd")


static func available(id: String) -> bool:
	return Art.FLIGHT_DECKS.has(id) or Art.HELIPADS.has(id) or Field.supports(id)


## The visible departure for the first few seconds, then the next arrival,
## the launch queue or the first occupied stand. The ordering is independent
## of chart draw order. Never consult an aircraft absent from the picture.
static func subject(deck: FlightDeck, records: Dictionary) -> Dictionary:
	var base := deck.ship
	if base == null or not base.alive or base.departed:
		return {}
	var shore := Field.supports(base.spec.id)
	var best := INF
	var following: Unit
	var body: Node3D
	for rec: Dictionary in records.values():
		var e: Dictionary = rec.get("entry", {})
		if e.get("kind") != "own" or e.get("domain") != "air":
			continue
		var a: Unit = e.get("unit")
		if a == null or not a.alive or a.departed or a.faction != base.faction or not a.in_flight():
			continue
		var node := rec.get("root") as Node3D
		if node == null or not node.visible or not rec.has("pose"):
			continue
		var now := INF
		var age := a.spec.endurance_s - a.fuel_s
		var gap := base.position.distance_to(a.position)
		if a.airborne() and a.home == base and age >= 0.0 and age < 5.0 and a.tanking_on == null:
			if gap < 0.6 and a.altitude_m < (740.0 if shore else 194.0):
				now = age - 6.0
		elif a.flight_state == Unit.FlightState.RECOVERING and (a.recovery_base if a.recovery_base != null else a.home) == base:
			if gap < (1.35 if shore else Motion.RANGE_NM) and a.altitude_m < 195.0:
				now = a.state_timer_s + gap * 10.0
		if not is_finite(now):
			continue
		if now < best or (now == best and a.id < following.id):
			best = now
			following = a
			body = node
	if following != null:
		return {"plane": body, "unit": following, "phase": "Climb" if following.airborne() else "Landing"}
	var first := deck.next_off
	if first != null and deck.parked.has(first):
		return {"plane": deck.parked[first].node, "unit": first, "phase": "Departure"}
	if not deck.parked.is_empty():
		for a: Unit in deck.roster:
			if deck.parked.has(a):
				return {"plane": deck.parked[a].node, "unit": a, "phase": "Parked"}
	return {}


## Work from a clear quarter of the deck. On a bow pad use the forward
## quarter so even the lowest view looks back towards the deckhouse.
## Zoom with the lens to keep the eye above the deck while inspecting.
static func place(shot: Dictionary, deck: FlightDeck, flight: Dictionary, pan: Vector2, lens: float, aspect: float) -> float:
	var level := deck.basis.orthonormalized()
	var id := deck.ship.spec.id
	var centre := deck.position
	var nose := -1.0
	var side := -1.0
	if Art.HELIPADS.has(id):
		var fit: Vector4 = Art.HELIPADS[id]
		nose = 1.0 if fit.x > 0.0 else -1.0
		side = 1.0 if fit.z > 0.0 else -1.0
	elif Field.supports(id):
		centre += level.z * Field.STRIP_Z
		side = 1.0
	var span := 20.0
	var axes := Basis.IDENTITY
	var points: Array = []
	var a: Unit = flight.get("unit")
	if a != null:
		var node := flight.plane as Node3D
		centre = (deck.transform * node.position) if node.get_parent() == deck else node.position
		axes = (deck.basis * node.basis) if node.get_parent() == deck else node.basis
		span = a.spec.length_m
		points = Art.AIRFRAMES.get(a.spec.id, [])
		if Field.supports(id):
			side = 1.0 if (centre - deck.position).dot(level.z) > -30.0 else -1.0
		elif Art.HELIPADS.has(id) and Art.LANDING_OFFSETS.has(id):
			var offset: Vector4 = Art.HELIPADS[id]
			var across := (centre - deck.position).dot(level.z) + offset.z * deck.scale.x
			side = 1.0 if across > 0.0 else -1.0
	var yaw := deg_to_rad(54.0 + pan.x * 0.58)
	var tilt := deg_to_rad(clampf(22.0 + pan.y, 12., 61.))
	var ray := level * Vector3(nose * cos(yaw) * cos(tilt), sin(tilt), side * sin(yaw) * cos(tilt))
	var frame := WorldCamera.outline_fit(points, axes, ray, aspect, 0.71, span * 1.28)
	var target := centre + Vector3(frame.x, frame.y, frame.z)
	var eye := target + ray * frame.w
	shot["eye"] = eye
	shot["look"] = target
	shot["fov"] = WorldCamera.FOV_DEG * lens
	return wrapf(rad_to_deg(atan2(-ray.x, ray.z)), 0.0, 360.0)

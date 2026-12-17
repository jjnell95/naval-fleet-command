extends RefCounted
## A fixed-wing flight and its carrier meet at a point on the chart.
## Display the last stretch along the open part of the ship's deck.
## Only the already visible friendly hull supplies the reference frame.

const Art := preload("res://scripts/ui/world_light_points.gd")
const ROTATE_M := 7.6
const ROTATE_RAD := 0.10
const LEAVE_S := 6.0
const RANGE_NM := 0.8
const CLEAR_M := 0.01
const ROLL_VECTOR := PI * 0.25
const LID_OPEN := deg_to_rad(81.0)
const DESCENT_S := 7.0


## The Harrier has two pairs of ports. The F-35B has a single pivot
## and opens its lift fan inlet before beginning the short takeoff.
static func vector_ports(plane: Node3D, angle: float, opening := -1.0) -> void:
	for pivot: Node3D in plane.get_meta("vector_ports", []):
		pivot.rotation.z = angle
	if plane.has_meta("lift_door"):
		var door: Node3D = plane.get_meta("lift_door")
		door.rotation.z = LID_OPEN * (opening if opening >= 0.0 else smoothstep(0.0, .35, angle))


static func settle(a: Unit, host: Unit, record: Dictionary, plane: Node3D, clearance: float,
		lead: float, gap: float, pad := Vector2.INF) -> void:
	if gap > RANGE_NM or a.faction != host.faction or host.spec.id != record.model_id:
		return
	var inbound := a.flight_state == Unit.FlightState.RECOVERING
	var elapsed := maxf(0.0, a.spec.endurance_s - a.fuel_s) + lead * a.spec.fuel_burn_rate(a.speed_kn)
	if inbound:
		if (a.recovery_base != null and a.recovery_base != host) or AviationManager.deck_closure(host) != "":
			return
	elif a.flight_state != Unit.FlightState.AIRBORNE or a.home != host or elapsed >= LEAVE_S or a.tanking_on != null:
		return
	var blend := (1.0 - smoothstep(0.22, RANGE_NM, gap)) * (1.0 - smoothstep(80.0, 238.0, plane.position.y))
	if not inbound:
		blend *= 1.0 - smoothstep(0.6, LEAVE_S, elapsed)
	if blend <= 0.0:
		return
	var deck := record.root as Node3D
	var fit: Vector4 = Art.FLIGHT_DECKS[record.model_id]
	var origin := deck.transform * Vector3(fit.x, fit.y, fit.z)
	var level := deck.basis.orthonormalized()
	var metre := deck.scale.x * fit.w
	var size := plane.scale
	var x := 0.0
	var z := 0.0
	var track := 0.0
	var lift := 0.0
	var pitch := 0.0
	if inbound and pad.is_finite():
		# A short-takeoff jet brakes to a hover before descending. Track
		# the same clear spot through roll and pitch. An overdue aircraft
		# still has to cover any gap left outside the landing tolerance.
		var left := maxf(0.0, a.state_timer_s - lead)
		var closing := maxf(0.0, left - DESCENT_S)
		# Bound the extra run on long cycles. Brake off the port side,
		# slide in clear of parked aircraft, then come straight down.
		var travel := 240.0 * atan(14.0 * (sqrt(closing * closing + 1.0) - 1.0) / 240.0)
		var remaining := maxf(0.0, gap - AviationManager.LANDING_TOLERANCE_NM) * 1852.0
		travel = maxf(remaining, travel)
		var abeam := 42.0 * tanh(travel / 42.0)
		x = pad.x * metre - (travel - abeam)
		z = pad.y * metre - abeam
		var above := maxf(0.0, plane.position.y - AviationManager.FINAL_APPROACH_ALTITUDE_M)
		var height := 15.0 * smoothstep(0.0, DESCENT_S, left) + 0.08 * travel
		lift = maxf(above, height)
		var vertical := 1.0 - smoothstep(0.0, 200.0, travel)
		vector_ports(plane, PI * 0.5 * vertical * blend)
	elif inbound:
		var left := maxf(0.0, a.state_timer_s - lead)
		# The turn toward home can finish on either side of the deck.
		# Keep advancing while the timer runs and ease to rest in the
		# final seconds. Limit the offset on unusually long recoveries.
		var travel := 38.0 * (sqrt(left * left + 1.0) - 1.0)
		if travel > 310.0:
			travel = 310.0 + (travel - 310.0) * 0.07
		var remaining := maxf(0.0, gap - AviationManager.LANDING_TOLERANCE_NM) * 1852.0
		travel = maxf(travel, remaining)
		var wheel_run := clampf(host.spec.length_m * 0.24, 40.0, 78.0)
		var glide := maxf(0.0, (travel - wheel_run) * 0.095)
		pitch = 0.048 * smoothstep(0.0, 9.0, glide)
		var above := maxf(0.0, plane.position.y - AviationManager.FINAL_APPROACH_ALTITUDE_M)
		lift = maxf(glide, above)
		var lane: Vector4 = Art.LANDING_LANES.get(record.model_id, Vector4.ZERO)
		if lane != Vector4.ZERO:
			# The landing dashes and the animation use the same endpoints.
			# Roll to a stop before the line meets the forward parking area.
			var start := Vector2(lane.x, lane.y)
			var end := Vector2(lane.z, lane.w)
			var axis := start.direction_to(end)
			var point := start.lerp(end, 0.61) * metre - axis * travel
			x = point.x
			z = point.y
			track = -axis.angle()
		else:
			x = -travel
	else:
		# Match the last fully extended frame of the deck animation
		# before easing back into the normal airframe view.
		var drift := plane.position - origin
		drift.y = 0.0
		x = maxf(0.0, drift.dot(level.x))
		lift = ROTATE_M * metre + maxf(0.0, plane.position.y - AviationManager.DEPARTURE_ALTITUDE_M)
		pitch = ROTATE_RAD
		if pad.is_finite():
			vector_ports(plane, ROLL_VECTOR * (1.0 - smoothstep(.25, 4.0, elapsed)) * blend)
	var target := origin + level * Vector3(x, clearance + CLEAR_M * metre + lift, z)
	var attitude := level * Basis(Vector3.UP, track) * Basis(Vector3.BACK, pitch)
	plane.position = plane.position.lerp(target, blend)
	plane.basis = plane.basis.orthonormalized().slerp(attitude, blend).scaled(size)

class_name TowedArray
extends RefCounted
## Surface-ship variable-depth and towed arrays take time to stream and recover. The crew
## handles speed and cable while keeping the commander's route intact. Times/speeds are gameplay
## estimates, not claims about any named sonar. Submarine integrated suites remain hull-relative.
enum Phase { STOWED, STREAMING, LISTENING, RECOVERING }
const STREAM_S := 120.0
const RECOVER_S := 90.0
const QUIET_SPEED_KN := 8.0
const MIN_WATER_M := 25.0

## Recoveries the commander did not order in so many words, since the simulation last asked:
## {unit, event} with event `array_recovering`. The crew says why the array is coming in.
static var events: Array = []


static func requires_deployment(u: Unit, sensor: SensorSpec) -> bool:
	return u.spec.domain == "surface" and sensor.kind == "sonar" and sensor.array_depth_m > 0.0 and not sensor.requires_hover


static func capable(u: Unit) -> bool:
	if u == null or u.spec == null: return false
	for sensor: SensorSpec in u.sensors:
		if requires_deployment(u, sensor): return true
	return false


static func safe_water(u: Unit, peek := false) -> bool:
	var floor_m := Acoustics.bottom_m(u, peek)
	return not Terrain.is_land(u.position) and (floor_m < 0.0 or floor_m >= MIN_WATER_M)


static func rejection(u: Unit, peek := false) -> String:
	if not capable(u): return "No deployable ship sonar fitted."
	if not u.alive or u.component("sensors") <= 0.0: return "Sonar unavailable."
	if u.evasion_remaining_s > 0.0: return "Ship is evading."
	if not safe_water(u, peek): return "Insufficient water beneath the array."
	if u.array_search_active: return "ASW search is already active."
	if u.array_phase == Phase.RECOVERING: return "Array recovery in progress."
	return ""


static func sensor_ready(u: Unit, sensor: SensorSpec, peek := false) -> bool:
	if not requires_deployment(u, sensor): return true
	return u.array_phase == Phase.LISTENING and u.alive and u.component("sensors") > 0.0 and u.speed_kn <= QUIET_SPEED_KN + 0.1 and safe_water(u, peek)


static func search(u: Unit) -> void:
	u.array_search_active = true
	if u.array_phase == Phase.STOWED:
		u.array_phase = Phase.STREAMING
		u.array_timer_s = STREAM_S


static func recover(u: Unit) -> void:
	u.array_crew_started = false
	u.array_search_active = false
	if u.array_phase in [Phase.STOWED, Phase.RECOVERING]: return
	u.array_phase = Phase.RECOVERING
	u.array_timer_s = RECOVER_S


## The array tows on any course: a new course, route, patrol or task is steered at the quiet speed
## with the array streamed, which is how a towed-array ship works. It comes in only for what the
## cable will not take: an evasion, or a speed above the towing limit.
static func on_order(u: Unit, order: Order) -> void:
	if order.type == Order.Type.SET_AUTO_ARRAY:
		u.auto_array = order.automatic
		u.array_manual_hold = false
		if not u.auto_array and u.array_crew_started:
			recover_announced(u)
	elif order.type == Order.Type.ASW_SEARCH:
		u.array_manual_hold = false
		u.array_crew_started = order.origin == "crew"
		search(u)
	elif order.type == Order.Type.RECOVER_TOWED_ARRAY:
		if order.origin == "player" and u.auto_array:
			u.array_manual_hold = true
		recover(u)
	elif order.type == Order.Type.EVADE or (order.type == Order.Type.SET_SPEED and order.speed_kn > QUIET_SPEED_KN + 0.1):
		recover_announced(u)


## The crew recovers the array by itself, and says so.
static func recover_announced(u: Unit) -> void:
	if u.array_phase in [Phase.STOWED, Phase.RECOVERING]:
		u.array_search_active = false
		return
	recover(u)
	if events.size() < 256:
		events.append({"unit": u, "event": "array_recovering"})


static func take_events() -> Array:
	var out := events
	events = []
	return out


static func speed_limit(u: Unit) -> float:
	return QUIET_SPEED_KN if u.array_phase != Phase.STOWED else INF


static func step(u: Unit, dt: float) -> void:
	if u.array_phase == Phase.STOWED: return
	if not u.alive:
		u.array_phase = Phase.STOWED
		u.array_timer_s = 0.0
		u.array_search_active = false
		return
	if u.component("sensors") <= 0.0 or u.evasion_remaining_s > 0.0 or not safe_water(u):
		recover_announced(u)
	# Pay out only after slowing. This prevents a fast ship acquiring an instant quiet-water fix.
	if u.array_phase == Phase.STREAMING and u.speed_kn > QUIET_SPEED_KN + 0.1: return
	if u.array_phase == Phase.LISTENING: return
	u.array_timer_s = maxf(u.array_timer_s - dt, 0.0)
	if u.array_timer_s <= 0.0:
		u.array_phase = Phase.LISTENING if u.array_phase == Phase.STREAMING else Phase.STOWED


static func status(u: Unit) -> String:
	match u.array_phase:
		Phase.STREAMING:
			return "Array: slowing to %d kn" % int(QUIET_SPEED_KN) if u.speed_kn > QUIET_SPEED_KN + 0.1 else "Array: streaming · %ds" % ceili(u.array_timer_s)
		Phase.LISTENING:
			var listening := false
			for s in u.sensors:
				if requires_deployment(u, s) and sensor_ready(u, s, true):
					if u.active_sonar_on and s.active_range_nm > 0.0:
						return "Array: pinging · quiet search"
					listening = true
			return "Array: listening · quiet search" if listening else "Array: unavailable"
		Phase.RECOVERING: return "Array: recovering · %ds" % ceili(u.array_timer_s)
	return "Array: stowed"

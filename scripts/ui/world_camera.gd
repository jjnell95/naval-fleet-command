class_name WorldCamera
extends RefCounted
## The world view's camera, after the four camera modes of the 1990s fleet-command games:
## Tether, Fly-by, Action and Detached. Pure state and geometry with no node in sight, so every
## rule is testable headless; WorldView feeds it the subject's frame each frame and applies the
## shot it returns to the Camera3D.
##
## Action pursues a strike round of ours for its whole flight and then holds on how it ended,
## giving way only to a hit on or the loss of one of ours. Other launches are followed for
## ACTION_FOLLOW_S, fixed events held for ACTION_HOLD_S. The view moves its floating origin to
## whatever Action shows (`advance` first, then the origin, then `frame_shot`), so an event any
## distance off is drawn with its own sea and land around it.
##
## Frames are world dictionaries as WorldScene.focus_frame returns them: {position: Vector3 in
## metres about the floating origin, length, heading, domain, speed_mps}. Places that must hold
## still while that origin slides under them (a fly-by station, a detached eye, an impact being
## watched) are kept in chart coordinates instead: Vector3(nm east, nm north, metres up).

const TETHER := 0
const FLYBY := 1
const ACTION := 2
const DETACHED := 3
const MODE_NAMES: Array[String] = ["Tether", "Fly-by", "Action", "Detached"]

## Tether framing. Azimuth is measured from the subject's bow, clockwise, to the camera, so 180
## is dead astern and the default sits off the port quarter, looking forward past the bridge.
const DEFAULT_AZ := 215.0
const DEFAULT_PITCH := 9.0
const MIN_PITCH := 1.5
const MAX_PITCH := 85.0
const MIN_ZOOM := 0.3
const MAX_ZOOM := 30.0
const TETHER_LENGTHS := 1.9
const TETHER_MIN_HOME_M := 40.0
const TETHER_MAX_M := 90000.0
const FOV_DEG := 58.0  # horizontal: the pane is wide, and the frame should not widen with it
const MIN_LENS_FACTOR := 0.1
const MAX_LENS_FACTOR := 2.0
const FOLLOW_RATE := 3.0
## Fly-by: how far ahead of the subject the camera waits, in seconds of its run and in lengths,
## and how far past it the subject goes before the camera moves on.
const FLYBY_LEAD_S := 20.0
const FLYBY_LEAD_LENGTHS := 3.0
const FLYBY_SIDE_LENGTHS := 0.9
const FLYBY_PAST_LENGTHS := 2.5
const FLYBY_GIVE_UP_LENGTHS := 14.0
## Action: how long a watched event holds the camera, how long a launch is followed, and how
## stale a queued event may grow before it is not worth a cut.
const ACTION_HOLD_S := 6.0
const ACTION_FOLLOW_S := 8.0
const ACTION_QUEUE := 4
const ACTION_STALE_S := 3.0
## A strike round of ours is pursued for its whole flight (a safety cap, in seconds of the
## camera's own clock, stands in for "for ever"), then the camera holds on where it ended.
const ACTION_PURSUE_MAX_S := 1800.0
const ACTION_IMPACT_HOLD_S := 4.5
## The hit, kill or miss that ended a pursued round: reported this recently, this close to where
## the round was last drawn (it is drawn where the plot holds the target, which may be off).
const ACTION_RESOLVE_S := 2.0
const ACTION_RESOLVE_NM := 3.0
## Which events Action cuts to, and which may cut away from a running one. An inbound round the
## plot holds is the least of them; a hit on or the loss of one of ours (OWN_LOSS_BONUS) the most.
const EVENT_PRIORITY := {"destroyed": 4, "hit": 3, "intercept": 2, "launch": 1, "air_launch": 1, "recovery": 1, "inbound": 0}
const OWN_LOSS_BONUS := 3
## Only an event at least this urgent (a hit on one of ours, or its loss) takes the camera off a
## pursued round or the impact it is holding on.
const PURSUIT_PREEMPT := 6
## Events that end a round's run: remembered so a pursuit can hold on what it came to.
const RESOLUTIONS: Array[String] = ["hit", "destroyed", "intercept", "miss"]
const MIN_SHOT_S := 2.5
## An intercept above this is drawn at a larger scale (WorldScene.add_effect).
const HIGH_INTERCEPT_M := 2000.0
const WATCH_LOW_INTERCEPT_M := 350.0
const WATCH_AIR_M := 190.0

var mode := TETHER
## Tether orbit and zoom, remembered for the session whatever the subject.
var orbit_az := DEFAULT_AZ
var orbit_pitch := DEFAULT_PITCH
var zoom := 1.0
## Named angles stay relative to the subject even when the observer dives.
var inspection_view := false
## Fly-by, Action and Detached keep their station and zoom optically, each with its own lens.
var _lens := {FLYBY: 1.0, ACTION: 1.0, DETACHED: 1.0}
## Keep the default horizon composition when this same camera moves between a wide lower pane
## and the full screen. Orbit and zoom remain the player's, in the reference 4:3 frame.
var viewport_aspect := 4.0 / 3.0

var _az := DEFAULT_AZ  # smoothed azimuth, absolute (degrees true, focus to camera)
var _pitch := DEFAULT_PITCH
var _dist := 400.0
var _valid := false
var _cut := true
var _station := Vector3.ZERO  # fly-by eye, chart coordinates
var _station_valid := false
var _station_range_m := 0.0  # how far the subject was from the station when it was placed
var _detached := Vector3.ZERO  # detached eye, chart coordinates
var _detached_valid := false
var _last_eye := Vector3.ZERO  # the previous shot's eye, chart coordinates
var _last_eye_valid := false
var _queue: Array[Dictionary] = []
var _action: Dictionary = {}
var _clock := 0.0
## Counts every change of what Action shows (a new shot, a round's run ending, back to the
## tether), so the view knows when to move its origin and redo its caption without comparing.
var _serial := 0
## The latest hit, kill, intercept or miss, for a pursuit to hold on: {kind, at, time, label, own}.
var _resolution: Dictionary = {}


# --- Modes -------------------------------------------------------------------------------

func set_mode(next: int) -> void:
	next = clampi(next, TETHER, DETACHED)
	if next == mode:
		return
	# An Action shot can be anywhere on the plot; Detached must not freeze the eye out there.
	var from_action := mode == ACTION and not _action.is_empty()
	mode = next
	_station_valid = false
	_action = {}
	_queue.clear()
	_resolution = {}
	_serial += 1
	if mode == DETACHED:
		_detached = _last_eye
		_detached_valid = _last_eye_valid and not from_action
	_cut = true


func cycle_mode() -> void:
	set_mode((mode + 1) % MODE_NAMES.size())


func mode_name() -> String:
	return MODE_NAMES[mode]


## A new subject: the next shot jumps instead of sweeping across the sea, and a fly-by picks a new
## station. The tether orbit is kept; that is the player's own framing.
func cut() -> void:
	_cut = true
	_station_valid = false
	if mode == DETACHED:
		_detached_valid = false


## Drag: `dx`, `dy` in screen pixels.
func orbit(dx: float, dy: float) -> void:
	if mode != TETHER:
		return
	orbit_az = wrapf(orbit_az - dx * 0.35, 0.0, 360.0)
	orbit_pitch = clampf(orbit_pitch + dy * 0.25, MIN_PITCH, MAX_PITCH)


## Wheel: a factor above one pulls back.
func zoom_by(factor: float) -> void:
	if mode == TETHER:
		zoom = clampf(zoom * factor, MIN_ZOOM, MAX_ZOOM)
	else:
		_lens[mode] = clampf(float(_lens[mode]) * factor, MIN_LENS_FACTOR, MAX_LENS_FACTOR)


func reset_framing() -> void:
	if mode == TETHER:
		reset_orbit()
		cut()
	else:
		_lens[mode] = 1.0


## A new scenario: forget events, stations and the detached eye. The mode, orbit and zoom are the
## player's and are kept.
func reset() -> void:
	_queue.clear()
	_action = {}
	_resolution = {}
	_serial += 1
	_station_valid = false
	_detached_valid = false
	_last_eye_valid = false
	_valid = false
	_cut = true


func reset_orbit() -> void:
	inspection_view = false
	orbit_az = DEFAULT_AZ
	orbit_pitch = DEFAULT_PITCH
	zoom = 1.0


## Fixed eyes are chart coordinates (nm east, nm north, metres up), independent of the
## floating origin and viewport size. They belong to the subject that established them.
func capture_view(subject_key: String) -> Dictionary:
	var saved := {"mode": mode, "azimuth": orbit_az, "pitch": orbit_pitch, "zoom": zoom, "lenses": _lens.duplicate()}
	if inspection_view:
		saved["inspection_view"] = true
	if mode == DETACHED and _detached_valid:
		saved["eye_chart"] = _detached
	elif mode == FLYBY and _station_valid:
		saved["eye_chart"] = _station
		saved["station_range_m"] = _station_range_m
	if saved.has("eye_chart"):
		saved["subject"] = subject_key
	return saved


## Earlier camera snapshots used a fixed field of view outside the tether.
func restore_lenses(saved: Dictionary) -> void:
	var lenses: Variant = saved.get("lenses")
	for camera_mode in _lens:
		var factor: Variant = lenses.get(camera_mode) if lenses is Dictionary else null
		_lens[camera_mode] = clampf(factor, MIN_LENS_FACTOR, MAX_LENS_FACTOR) if factor is float and is_finite(factor) else 1.0


func restore_station(saved: Dictionary, subject_key: String) -> void:
	var eye: Variant = saved.get("eye_chart")
	if not eye is Vector3 or not eye.is_finite():
		return
	if subject_key.is_empty() or subject_key != saved.get("subject", ""):
		return
	if mode == DETACHED:
		_detached = eye
		_detached_valid = true
	elif mode == FLYBY:
		var distance: Variant = saved.get("station_range_m")
		if distance is float and is_finite(distance) and distance >= 0.0:
			_station = eye
			_station_valid = true
			_station_range_m = distance


# --- Action events -----------------------------------------------------------------------

## Something Action may cut to. The caller has already decided the player may see it: a launch of
## ours, a hit on something held, an aircraft of ours leaving or reaching a deck, a round the plot
## holds. `key` names an entity to follow (a round, an aircraft), or "" for a fixed point. `extra`
## may carry `own` (it happened to one of ours), `pursue` (a strike round of ours, followed until
## it ends) and `label` (what the caption may call it). A miss is never cut to, but like a hit it
## may be how a pursued round's run ended.
func notify(kind: String, at: Vector3, key := "", extra := {}) -> void:
	if mode != ACTION:
		return
	var own := bool(extra.get("own", false))
	if RESOLUTIONS.has(kind):
		_resolution = {"kind": kind, "at": at, "time": _clock, "label": String(extra.get("label", "")), "own": own, "radius": float(extra.get("radius", 0.0)), "ride": String(extra.get("ride", "")), "behind": extra.get("behind", Vector2.INF)}
	if not EVENT_PRIORITY.has(kind):
		return
	var e := {"kind": kind, "at": at, "key": key, "time": _clock, "priority": event_priority(kind, own), "pursue": bool(extra.get("pursue", false)) and key != "", "label": String(extra.get("label", "")), "own": own, "ride": String(extra.get("ride", "")), "behind": extra.get("behind", Vector2.INF)}
	_queue.append(e)
	_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["priority"]) > int(b["priority"]) or (int(a["priority"]) == int(b["priority"]) and float(a["time"]) > float(b["time"])))
	if _queue.size() > ACTION_QUEUE:
		_queue.resize(ACTION_QUEUE)


## How urgent an event is: its kind's priority, raised when it is a hit on or the loss of one of
## ours. -1 for something Action never cuts to.
static func event_priority(kind: String, own := false) -> int:
	if not EVENT_PRIORITY.has(kind):
		return -1
	var priority := int(EVENT_PRIORITY[kind])
	if own and (kind == "hit" or kind == "destroyed"):
		priority += OWN_LOSS_BONUS
	return priority


## What Action is showing now: {} between events, else the event dictionary.
func action() -> Dictionary:
	return _action


## Changes whenever what Action shows changes; see `_serial`.
func action_serial() -> int:
	return _serial


## The entity Action is following ("" when it watches a fixed point, or shows nothing).
func action_subject_key() -> String:
	if mode != ACTION or _action.is_empty() or not bool(_action["follow"]):
		return ""
	return String(_action["key"])


func _start(e: Dictionary) -> void:
	var shot := e.duplicate()
	shot["since"] = _clock
	var follow: bool = e["key"] != "" and e["kind"] in ["launch", "air_launch", "inbound"]
	var pursue: bool = follow and bool(e.get("pursue", false))
	shot["follow"] = follow
	shot["pursue"] = pursue
	# A pursuit, and the impact it ends in, give way only to a hit on or the loss of one of ours.
	shot["guarded"] = pursue
	shot["until"] = _clock + (ACTION_PURSUE_MAX_S if pursue else (ACTION_FOLLOW_S if follow else ACTION_HOLD_S))
	shot["eye_valid"] = false
	_action = shot
	_serial += 1
	_cut = true


func _next_action() -> void:
	while not _queue.is_empty():
		var e: Dictionary = _queue.pop_front()
		if _clock - float(e["time"]) <= ACTION_STALE_S:
			_start(e)
			return
	if not _action.is_empty():
		_action = {}
		_serial += 1
		_cut = true


# --- The shot ----------------------------------------------------------------------------

## One frame. `subject` is the focus's world frame ({} when there is nothing to look at);
## `lookup` returns the world frame for an entity key, {} when it has gone. Returns
## {eye: Vector3, look: Vector3, fov: float, cut: bool} in world metres, or {} for no shot.
func update(delta: float, origin_nm: Vector2, subject: Dictionary, lookup: Callable) -> Dictionary:
	advance(delta)
	return frame_shot(delta, origin_nm, subject, lookup)


## The first half of `update`: the clock, and which event Action shows. The view calls it on its
## own before it places its floating origin, which goes wherever the shot is.
func advance(delta: float) -> void:
	_clock += delta
	if mode != ACTION:
		return
	if _action.is_empty() or _clock >= float(_action["until"]):
		_next_action()
	elif not _queue.is_empty() and _preempts(_queue[0]) and _clock - float(_action["since"]) >= MIN_SHOT_S:
		_next_action()


func _preempts(e: Dictionary) -> bool:
	var p := int(e["priority"])
	if p <= int(_action["priority"]):
		return false
	return not bool(_action.get("guarded", false)) or p >= PURSUIT_PREEMPT


## The second half of `update`: the shot, about the origin the view chose after `advance`.
func frame_shot(delta: float, origin_nm: Vector2, subject: Dictionary, lookup: Callable) -> Dictionary:
	var shot := {}
	if mode == ACTION and not _action.is_empty():
		shot = _action_shot(delta, origin_nm, lookup)
	if shot.is_empty():
		if subject.is_empty():
			return {}
		match mode:
			FLYBY:
				shot = _flyby_shot(origin_nm, subject)
			DETACHED:
				shot = _detached_shot(origin_nm, subject)
			_:
				shot = _tether_shot(delta, subject)
	var factor := float(shot.get("flight_lens", _lens.get(mode, 1.0)))
	shot["fov"] = FOV_DEG if factor == 1.0 else rad_to_deg(2.0 * atan(tan(deg_to_rad(FOV_DEG * 0.5)) * factor))
	shot["cut"] = _cut
	_cut = false
	_last_eye = to_chart(shot["eye"], origin_nm)
	_last_eye_valid = true
	return shot


func _tether_shot(delta: float, subject: Dictionary) -> Dictionary:
	var target: Vector3 = subject["position"]
	var want_az := wrapf(float(subject.get("heading", 0.0)) + orbit_az, 0.0, 360.0)
	var want_pitch := framed_pitch(orbit_pitch, viewport_aspect)
	# Compose the descending aircraft and the painted landing circle together.
	# A deliberate close zoom returns to the airframe. Do not move the saved orbit.
	var pickup: Dictionary = subject.get("pickup", {})
	var share := float(pickup.get("weight", 0.0)) * smoothstep(0.43, 0.98, zoom)
	if share > 0.0:
		var bow := smoothstep(0.42, 1.0, cos(deg_to_rad(orbit_az)))
		want_pitch += (15.0 + bow * 19.0) * share * smoothstep(MIN_PITCH, 8.0, orbit_pitch) * (1.0 - smoothstep(14.0, 42.0, orbit_pitch))
	var frame_span := framing_length(subject)
	var span := float(subject.get("length", 150.0))
	var following: bool = subject.get("follow_flight", false) == true and subject.has("airframe") and subject.has("own_deck")
	var rate := 1.0 if _cut or not _valid else 1.0 - exp(-FOLLOW_RATE * delta)
	_az = wrapf(_az + Geo.heading_delta(_az, want_az) * rate, 0.0, 360.0)
	if following and subject.has("deck_slope"):
		var slope: float = subject.deck_slope.dot(WorldPresentation.heading_vector(_az))
		want_pitch = maxf(want_pitch, minf(MAX_PITCH, rad_to_deg(atan(slope))))
	_pitch = lerpf(_pitch, want_pitch, minf(rate * 2.0, 1.0))
	var direction := orbit_offset(_az, _pitch, 1.0)
	var want_dist := tether_distance(frame_span, zoom, want_pitch, viewport_aspect)
	var shift := Vector3.ZERO
	if subject.has("model_corners"):
		var fit := model_fit(subject, direction)
		shift = Vector3(fit.x, fit.y, fit.z)
		want_dist = fit.w
	elif subject.has("hull_outline"):
		# Smooth the requested zoom. DiveObserver must choose the actual
		# range after accounting for the room above and below the boat.
		want_dist = span * zoom
	elif subject.has("airframe"):
		# Ease out of the wider shot as a flight leaves its own deck.
		var free := 1.0 if following else 1.0 - smoothstep(span, span * 1.55, frame_span)
		if free > 0.0:
			var fit := outline_fit(subject.airframe, subject.attitude, direction, viewport_aspect, 0.80, span * 1.32)
			shift = Vector3(fit.x, fit.y, fit.z) * free
			want_dist = lerpf(want_dist, maxf(span * 0.62, fit.w * zoom), free)
			if following:
				# Leave enough context to read the pad or the takeoff run.
				var deck_span := float(subject.own_deck.length)
				want_dist *= 1.0 + 1.25 * smoothstep(span, maxf(deck_span, span + 1.0), frame_span)
		if share > 0.0:
			var pair := pickup_fit(subject, direction, viewport_aspect)
			shift = shift.lerp(Vector3(pair.x, pair.y, pair.z), share)
			# Reduce the effect of zoom while acquiring the airframe again so
			# it stays visible throughout the move from deck to door.
			want_dist = lerpf(want_dist, pair.w * maxf(zoom, 0.97), share)
	_dist = lerpf(_dist, want_dist, minf(rate * 2.0, 1.0))
	_valid = true
	# Test clearance along the same orbit ray, including the framing shift.
	target += shift
	var distance := deck_clearance_distance(subject, direction, _dist, shift)
	var shot := {"eye": target + direction * distance, "look": target}
	# Preserve the chosen zoom by narrowing the lens when the hull
	# keeps the eye farther away. Other tethers retain the whole ship.
	if following and distance > _dist:
		shot["flight_lens"] = clampf(_dist / distance, 0.04, 1.0)
	return shot


## Keep the same fill and zoom when a hill forces the eye higher.
func model_fit(subject: Dictionary, direction: Vector3) -> Vector4:
	var span := float(subject.length)
	var fit := outline_fit(subject.model_corners, subject.attitude, direction, viewport_aspect, 0.78, span * 0.85)
	fit.w = clampf(fit.w * zoom, maxf(span * 0.60, TETHER_MIN_HOME_M * MIN_ZOOM), TETHER_MAX_M)
	return fit


static func pickup_fit(subject: Dictionary, direction: Vector3, aspect: float) -> Vector4:
	var service: Dictionary = subject.pickup
	var spot: Vector3 = service.spot - subject.position
	var axes: Basis = service.axes
	var points: Array[Vector3] = []
	for v: Vector3 in subject.airframe:
		points.append(subject.attitude * v)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			points.append(spot + axes * Vector3(8.0 * x, -1.6, 8.0 * z))
	return outline_fit(points, Basis.IDENTITY, direction, aspect, 0.75, subject.length * 1.4)


func _flyby_shot(origin_nm: Vector2, subject: Dictionary) -> Dictionary:
	var target: Vector3 = subject["position"]
	var length := float(subject.get("length", 150.0))
	var heading := float(subject.get("heading", 0.0))
	var here := to_chart(target, origin_nm)
	var here_nm := Vector2(here.x, here.y)
	if not _station_valid or flyby_passed(_station, here_nm, heading, length, _station_range_m):
		_station = flyby_station(here_nm, heading, float(subject.get("speed_mps", 0.0)), length, String(subject.get("domain", "surface")), here.z)
		_station_range_m = ((Vector2(_station.x, _station.y) - here_nm) * WorldPresentation.NM_TO_M).length()
		_station_valid = true
		_cut = true
	return {"eye": to_world(_station, origin_nm), "look": target}


func _detached_shot(origin_nm: Vector2, subject: Dictionary) -> Dictionary:
	var target: Vector3 = subject["position"]
	if not _detached_valid:
		# A fresh hook has no station yet. Use the same deck clearance and framing as Tether.
		_detached = to_chart(_tether_shot(0.0, subject)["eye"], origin_nm)
		_detached_valid = true
	return {"eye": to_world(_detached, origin_nm), "look": target}


func _action_shot(delta: float, origin_nm: Vector2, lookup: Callable) -> Dictionary:
	var a := _action
	if a["follow"]:
		var frame: Dictionary = lookup.call(String(a["key"])) if lookup.is_valid() else {}
		if not frame.is_empty():
			var target: Vector3 = frame["position"]
			a["at"] = to_chart(target, origin_nm)
			var length := maxf(float(frame.get("length", 6.0)), 4.0)
			var dist := clampf(length * 9.0, 60.0, 400.0)
			var az := wrapf(float(frame.get("heading", 0.0)) + 200.0, 0.0, 360.0)
			if not a.has("az"):
				a["az"] = az
			else:
				a["az"] = wrapf(float(a["az"]) + Geo.heading_delta(float(a["az"]), az) * (1.0 - exp(-4.0 * delta)), 0.0, 360.0)
			return {"eye": target + orbit_offset(float(a["az"]), 9.0, dist), "look": target}
		a["follow"] = false
		_serial += 1
		if a["pursue"]:
			_resolve(a)
		else:
			# The round has gone: stay on where it was for a moment, then move on.
			a["until"] = minf(float(a["until"]), _clock + 2.0)
	var riding := String(a.get("ride", "")) != ""
	if riding:
		var frame: Dictionary = lookup.call(String(a["ride"])) if lookup.is_valid() else {}
		if frame.is_empty():
			a["ride"] = ""  # it has gone in; hold on the place
		else:
			var moved := to_chart(frame["position"], origin_nm)
			if a["eye_valid"]:
				a["eye"] += moved - a["at"]
			a["at"] = moved
	var at: Vector3 = a["at"]
	var look := to_world(at, origin_nm) + Vector3(0.0, 8.0, 0.0)
	if not a["eye_valid"]:
		var from: Vector3 = _last_eye if _last_eye_valid else at + Vector3(0.0, -0.5, 200.0)
		var ship: Vector2 = a.get("behind", Vector2.INF)
		if ship.is_finite() and ship.distance_to(Vector2(at.x, at.y)) > 0.02:
			# From beyond the burst, looking back over it at the ship it did not reach.
			from = Vector3(at.x * 2.0 - ship.x, at.y * 2.0 - ship.y, at.z)
		a["eye"] = watch_station(at, from, String(a["kind"]), riding)
		a["eye_valid"] = true
	return {"eye": to_world(a["eye"], origin_nm), "look": look}


# --- Geometry (pure) ---------------------------------------------------------------------

## A just-launched or recovering own aircraft shares the frame with its deck until it climbs
## or separates. The airframe remains the subject; this changes the standoff, never its position.
static func framing_length(subject: Dictionary) -> float:
	var length := float(subject.get("length", 150.0))
	var deck: Dictionary = subject.get("own_deck", {})
	if deck.is_empty():
		return length
	var host_length := float(deck["length"])
	var relative: Vector3 = subject["position"] - deck["position"]
	var separation := Vector2(relative.x, relative.z).length()
	var near := 1.0 - smoothstep(host_length * 0.5, host_length * 2.0, separation)
	var low := 1.0 - smoothstep(float(deck["height"]), float(deck["height"]) + host_length * 0.6, maxf(relative.y, 0.0))
	return maxf(length, lerpf(length, host_length, near * low))


## A small bounding sphere around the known launch/recovery hull keeps even a zoomed-in eye
## outside it. Solve only along the player's existing orbit ray; this is not a world collision
## system and it never queries other units. Far from the deck it leaves the shot unchanged.
static func deck_clearance_distance(subject: Dictionary, direction: Vector3, distance: float, shift := Vector3.ZERO) -> float:
	var deck: Dictionary = subject.get("own_deck", {})
	if deck.is_empty():
		return distance
	var relative: Vector3 = subject["position"] + shift - deck["position"]
	var radius := float(deck["length"]) * 0.65
	if (relative + direction * distance).length_squared() >= radius * radius:
		return distance
	var along := relative.dot(direction)
	var exit_distance := -along + sqrt(maxf(along * along - relative.length_squared() + radius * radius, 0.0))
	return maxf(distance, exit_distance + 2.0)

## KEEP_WIDTH narrows the vertical field in a wide pane. A fixed downward pitch then removes
## almost all sky. Scale its tangent with the vertical field, keeping the horizon at the same
## fraction of the frame. Steep overhead views retain their angle so orbiting still reaches 85°.
static func framed_pitch(pitch_deg: float, aspect: float) -> float:
	var ratio := minf(1.0, (4.0 / 3.0) / maxf(aspect, 0.1))
	var framed := rad_to_deg(atan(tan(deg_to_rad(pitch_deg)) * ratio))
	return lerpf(framed, pitch_deg, smoothstep(25.0, 70.0, pitch_deg))

## At steep pitches the bow and stern can run off the short edge of a wide pane. Allow for
## the nearer end being half a length closer along the horizontal, and leave a little margin.
## Apply zoom after fitting so even a small airframe at the minimum home range can be enlarged.
static func tether_distance(length_m: float, zoom_factor: float, pitch_deg := 0.0, aspect := 4.0 / 3.0) -> float:
	var pitch := deg_to_rad(pitch_deg)
	var half_height_at_one_m := tan(deg_to_rad(FOV_DEG * 0.5)) / maxf(aspect, 0.1)
	var fit_lengths := 0.5 * cos(pitch) + (0.55 * sin(pitch) + 0.1) / half_height_at_one_m
	var home := maxf(TETHER_MIN_HOME_M, length_m * maxf(TETHER_LENGTHS, fit_lengths))
	return clampf(home * zoom_factor, TETHER_MIN_HOME_M * MIN_ZOOM, TETHER_MAX_M)


## Fit a model outline between four perspective planes.
## Along the orbit ray, each vertex needs its depth plus its distance
## across the frame divided by that side's slope. Opposite requirements
## balance at the midpoint. Return the framing shift and home distance.
static func outline_fit(points: Array, axes: Basis, ray: Vector3, aspect: float, fill: float, minimum: float) -> Vector4:
	if points.is_empty():
		return Vector4(0.0, 0.0, 0.0, minimum)
	var right := Vector3.UP.cross(ray).normalized()
	var up := ray.cross(right)
	var horizontal := tan(deg_to_rad(FOV_DEG * 0.5)) * fill
	var vertical := horizontal / maxf(aspect, 0.1)
	var left := -INF
	var rightmost := -INF
	var bottom := -INF
	var top := -INF
	for v: Vector3 in points:
		var p := axes * v
		var depth := ray.dot(p)
		var x := p.dot(right) / horizontal
		var y := p.dot(up) / vertical
		left = maxf(left, depth - x)
		rightmost = maxf(rightmost, depth + x)
		bottom = maxf(bottom, depth - y)
		top = maxf(top, depth + y)
	var shift := right * ((rightmost - left) * horizontal * 0.5) + up * ((top - bottom) * vertical * 0.5)
	var distance := maxf(minimum, maxf(rightmost + left, top + bottom) * 0.5)
	return Vector4(shift.x, shift.y, shift.z, distance)


## Offset from a target to a camera on bearing `az_deg` (true, target to camera), `pitch_deg`
## above the horizontal, `dist_m` away.
static func orbit_offset(az_deg: float, pitch_deg: float, dist_m: float) -> Vector3:
	var dir := WorldPresentation.heading_vector(az_deg)
	var p := deg_to_rad(pitch_deg)
	return dir * cos(p) * dist_m + Vector3(0.0, sin(p) * dist_m, 0.0)


## Where a fly-by camera waits: ahead of the subject along its course and off its starboard side,
## low over the water for a ship and level with an aircraft. Chart coordinates.
static func flyby_station(pos_nm: Vector2, heading_deg: float, speed_mps: float, length_m: float, domain: String, height_m := 0.0) -> Vector3:
	var length := maxf(length_m, 12.0)
	var ahead_m := maxf(speed_mps * FLYBY_LEAD_S, length * FLYBY_LEAD_LENGTHS)
	var side_m := maxf(length * FLYBY_SIDE_LENGTHS, 30.0)
	var fwd := Geo.heading_to_vector(heading_deg)
	var stbd := Geo.heading_to_vector(heading_deg + 90.0)
	var p := pos_nm + (fwd * ahead_m + stbd * side_m) / WorldPresentation.NM_TO_M
	var h := maxf(length * 0.14, 6.0) + 4.0
	if domain == "air":
		h = maxf(height_m, 50.0) + length * 0.4
	return Vector3(p.x, p.y, h)


## True once the subject has run far enough past a fly-by station, or strayed so far from it that
## waiting is pointless. `start_range_m` is how far off the station was placed: a fast subject's
## station is kilometres ahead, and it has not strayed until it is well beyond that.
static func flyby_passed(station: Vector3, pos_nm: Vector2, heading_deg: float, length_m: float, start_range_m := 0.0) -> bool:
	var length := maxf(length_m, 12.0)
	var rel := (pos_nm - Vector2(station.x, station.y)) * WorldPresentation.NM_TO_M
	var along := rel.dot(Geo.heading_to_vector(heading_deg))
	var give_up := maxf(maxf(length * FLYBY_GIVE_UP_LENGTHS, 2500.0), start_range_m * 1.5)
	return along > length * FLYBY_PAST_LENGTHS or rel.length() > give_up


## Where Action stands to watch an event at `at`: along the line from the event back toward the
## previous eye, close enough to see it and a little above. An intercept high up is drawn larger and
## seen from further off; a missile caught low is a small burst, and so is anything done to an
## aircraft (`aloft`). Chart coordinates.
static func watch_station(at: Vector3, from: Vector3, kind: String, aloft := false) -> Vector3:
	var dist := 900.0 if kind == "destroyed" else 650.0
	if aloft:
		dist = WATCH_AIR_M
	elif kind == "intercept":
		dist = 1400.0 if at.z > HIGH_INTERCEPT_M else WATCH_LOW_INTERCEPT_M
	var rel := Vector2(from.x - at.x, from.y - at.y)
	var dir := rel.normalized() if rel.length_squared() > 1e-12 else Vector2(0.0, -1.0)
	var p := Vector2(at.x, at.y) + dir * dist / WorldPresentation.NM_TO_M
	return Vector3(p.x, p.y, maxf(at.z, 0.0) + dist * 0.2)


## A pursued round has gone. If a hit, kill, intercept or miss was reported just now close to
## where it was last drawn, that is how its run ended: hold on that, where the player saw it, and
## let the hold stand in for the queued cut to the same event. Otherwise hold where the round was.
func _resolve(a: Dictionary) -> void:
	a["kind"] = "lost"
	var r := _resolution
	if not r.is_empty() and _clock - float(r["time"]) <= ACTION_RESOLVE_S:
		var at: Vector3 = a["at"]
		var rat: Vector3 = r["at"]
		# An event drawn at a held plot is as far off as that plot is uncertain.
		if Vector2(at.x, at.y).distance_to(Vector2(rat.x, rat.y)) <= maxf(ACTION_RESOLVE_NM, float(r.get("radius", 0.0))):
			a["kind"] = r["kind"]
			a["at"] = rat
			a["label"] = r["label"]
			a["own"] = r["own"]
			a["ride"] = r["ride"]
			a["behind"] = r["behind"]
			for i in range(_queue.size() - 1, -1, -1):
				if _queue[i]["at"] == rat:
					_queue.remove_at(i)
	_resolution = {}
	# A lost round's hold gives way to a witnessed event, so a hit reported a moment later shows.
	a["guarded"] = a["kind"] != "lost"
	a["until"] = _clock + ACTION_IMPACT_HOLD_S


static func to_chart(world: Vector3, origin_nm: Vector2) -> Vector3:
	return Vector3(origin_nm.x + world.x / WorldPresentation.NM_TO_M, origin_nm.y - world.z / WorldPresentation.NM_TO_M, world.y)


static func to_world(chart: Vector3, origin_nm: Vector2) -> Vector3:
	return WorldPresentation.to_world(Vector2(chart.x, chart.y), origin_nm, chart.z)

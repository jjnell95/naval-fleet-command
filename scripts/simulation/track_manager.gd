class_name TrackManager
extends Node
## Maintains per-faction track pictures. Observations arrive from SensorManager; tracks age,
## go stale, dead-reckon, and are eventually dropped. No SimClock access: `now` is passed in.

## These fire from inside the sensor cycle, which works out every unit's position, emissions and
## heights once at its start. A handler must not move a unit, switch a set or change its damage
## there and then; anything of that kind waits for the next decision cycle.
signal track_added(faction: String, track: Track)
signal track_classified(faction: String, track: Track)
signal track_lost(faction: String, track: Track)
## The same two events for the picture one unit keeps to itself while it is off the link: a deep
## submarine's own contacts, which the shared plot never hears of until she reports.
signal local_track_added(observer: Unit, track: Track)
signal local_track_classified(observer: Unit, track: Track)

const BASE_ERROR_NM := 0.3
const ERROR_PER_NM := 0.01
const KINEMATICS_INTERVAL_S := 20.0
const KINEMATICS_WINDOW_S := 300.0
const KINEMATICS_MIN_SPAN_S := 45.0
## An aircraft turns right round inside that window, and one line through both legs is neither. The
## newest looks, this many seconds of them, are fitted on their own as well: when they disagree with
## the rest by more than this many of their own standard deviations, and by a speed worth calling a
## turn, the looks from before are dropped.
const TURN_SPAN_S := 45.0
const TURN_SIGMAS := 4.0
const TURN_MIN_KN := 40.0
const FIRM_BLEND := 0.5  # how hard a firm plot pulls the track onto itself
const BEARING_BLEND := 0.25  # a bearing estimate only nudges it
## A range worked from bearings is first plotted at this quality, and kept until it falls below
## Track.RANGE_HELD_QUALITY. The gap stops a marginal geometry flipping the plot between a fix and
## a bare bearing every time the solution is reworked.
const RANGE_ACCEPT_QUALITY := 0.3
## A contact that has had a range and lost it gets one back only from a solution that has stood
## this long without a break of more than a sensor cycle or so; crossed lines on a fast contact
## rework every second, and a marginal crossing would otherwise toggle the plot.
const RANGE_REACCEPT_DWELL_S := 20.0
## A first range from a marginal solution waits this long for the solution to stand; a sound one
## is taken at once. A crossing that holds for a moment and then falls apart would otherwise throw
## the plot a hundred miles out along the line and back again.
const FIRST_RANGE_DWELL_S := 5.0
const SOLUTION_GAP_S := 2.5
## How long a lookout must hold a contact in sight, without a break, to read its colours from
## further off than he could read its name. GAMEPLAY_ESTIMATE.
const VISUAL_MARKINGS_S := 20.0
const MIN_BEARING_RANGE_NM := 0.3
## A solution this good is plotted at the full bearing blend and feeds the course and speed fit;
## a poorer one pulls the plot less and claims no course.
const SOUND_SOLUTION_QUALITY := 0.6
const HOLDER_SILENT_S := 2.5
## How many times the contact's own likely speed the plot may move toward a new solution, and the
## least it may move however slow the contact.
const SOLUTION_CHASE_FACTOR := 3.0
const MIN_SOLUTION_STEP_NM := 0.05
const LINE_LAG_S := 1.0 / BearingSolution.SMOOTH_GAIN
## How far outside a dropped track's ellipse a new plot may fall and still be the same contact.
const SAME_CONTACT_MARGIN_NM := 2.0
const TMA_DECAY_PER_S := 0.0008  # a solution goes off while contact is lost
const FIRM_HOLD_S := 1.5  # a firm plot this recent outranks any bearing
const HISTORY_INTERVAL_S := 30.0
const HISTORY_LENGTH := 48
## Damage pool assumed for a contact whose class is not yet known, for battle damage assessment.
const GENERIC_HEALTH := 100.0  # GAMEPLAY
## The sources a signature library can match a class from.
const SIGNATURE_SOURCES: Array[String] = ["esm", "sonar_passive", "sonar_active", "sonar_cz", "sonobuoy"]
## The same sources as a set, for the test made on every report filed.
const _SIGNATURE_SOURCE := {"esm": true, "sonar_passive": true, "sonar_active": true, "sonar_cz": true, "sonobuoy": true}
## A radar plot this close on an aircraft accumulates toward a probable type. GAMEPLAY_ESTIMATE.
const RADAR_RECOGNITION_NM := 60.0
const RADAR_RECOGNITION_S := 60.0

## Factions that are not at war with anyone. Their ships classify as NEUTRAL rather than HOSTILE,
## which is what makes identification a decision rather than a formality.
var neutral_factions: PackedStringArray = []
## Authored recognition briefing, scoped by observing faction and platform catalogue id.
## A signature-library match can apply this intelligence; missing IFF never means hostile.
var recognition_affiliations: Dictionary = {}

var _tracks: Dictionary = {}  # faction -> Array[Track]
var _by_target: Dictionary = {}  # picture key -> reported target association -> Track
var _local_keys: Dictionary = {}
var _track_ids: Dictionary = {}
## Contacts a side has dropped from every picture: side and unit key -> the number the track had,
## where it was last plotted, how wide its ellipse was and what had been learnt about it. A new
## plot inside that ellipse is the same contact found again: it takes the number back, and what
## was known with it. Anywhere else it is a new contact and starts from nothing.
var _dropped_ids: Dictionary = {}
## What a plot remembers of a contact it has dropped, should it turn up again where it was.
const REMEMBERED_FIELDS: Array[String] = ["classification", "identity", "domain", "known_class", "known_category", "known_callsign",
	"class_is_probable", "class_evidence", "identity_evidence", "identity_designated", "assumption", "observation_time_s", "signature_time_s", "radar_recognition_s", "damage_estimate"]
var _next_number: Dictionary = {}  # faction -> int
## How many times a report has been filed in a picture, and a range solution worked from a track's
## bearings, for tests and the measuring tools.
var picture_filings := 0
var bearing_solutions_worked := 0
## Invalidate the AI's sorted view even if a signal handler changes the plot mid-decision.
var picture_revision := 0
## When the sensor cycle being filed began. SensorManager spreads a cycle over the ticks of its
## second and sets this before each slice, so the reports of one cycle are merged as one look
## however many ticks they come in over; NAN, or a time outside that second, makes every report
## a cycle of its own, as for a caller filing one directly.
var cycle_at := NAN
const CYCLE_S := 1.0  # SensorManager.SENSOR_DT
## Only the geometry of a bearing needs a working copy. It is consumed
## between signals and never exposed as an observation. The platform
## and sensor details always come from the listener's original report.
var _bearing_geometry := SensorContact.new()
const _EMPTY := {}


func _cycle_for(now: float) -> float:
	if is_nan(cycle_at) or now < cycle_at - 1e-6 or now - cycle_at >= CYCLE_S - 1e-6:
		return now
	return cycle_at


func configure_recognition(brief: Dictionary) -> void:
	recognition_affiliations = brief.duplicate(true)

func get_tracks(faction: String) -> Array:
	return _tracks.get(faction, [])


## If no local observations have been filed, the networked plot is complete.
func has_local_pictures() -> bool:
	return not _local_keys.is_empty()


## The order of the roster breaks ties between reports. Ordinary rosters
## are append-only and assign id = position + 1. A reordered, partial or
## hand-built roster still works by inspecting every unit in its own order.
## The result can be the roster itself. Callers must leave it untouched.
func local_candidates(roster: Array[Unit]) -> Array[Unit]:
	# With at least half as many local entries as units, avoid a large sort.
	if _local_keys.size() * 2 >= roster.size():
		return roster
	var positions := PackedInt32Array()
	for u: Unit in _local_keys:
		var at := u.id - 1
		if at < 0 or at >= roster.size() or roster[at] != u:
			return roster
		positions.append(at)
	positions.sort()
	var ordered: Array[Unit] = []
	for at in positions:
		ordered.append(roster[at])
	return ordered


## Whether a unit keeps a picture of its own beside the shared plot: one that can be off the link
## while it is in the fight (a boat that dives, a ship or aircraft fitted with no datalink) needs
## what its own sensors hold when it gets there. Any other unit is on the link whenever it can
## sense or act (an aircraft with a datalink is off it only on deck, where nothing asks for its
## picture), and the shared plot is the only picture it ever reads.
static func keeps_own_picture(u: Unit) -> bool:
	return u != null and u.spec != null and (not u.spec.has_datalink or u.is_submarine())


## The picture as one unit actually has it, rather than the faction's whole plot.
func tracks_for(u: Unit) -> Array:
	if u == null:
		return []
	if u.datalink_connected():
		return get_tracks(u.faction)
	return _tracks.get(_local_keys.get(u, ""), [])


func find_for(u: Unit, target: Unit) -> Track:
	if u == null:
		return null
	var key: String = u.faction if u.datalink_connected() else _local_keys.get(u, "")
	return find_track(key, target)


func find_track(faction: String, target: Unit) -> Track:
	var index: Dictionary = _by_target.get(faction, _EMPTY)
	var match_track: Track = index.get(target)
	if match_track != null:
		return match_track
	# A complete index also answers misses. A hand-built or legacy plot
	# can still supply tracks without indexing them first.
	var picture := get_tracks(faction)
	if index.size() == picture.size():
		return null
	for t: Track in picture:
		if t.truth == target:
			if not _by_target.has(faction):
				index = {}
			index[target] = t
			_by_target[faction] = index
			return t
	return null


## Convenience path for a firm circular plot, such as radar.
func observe(faction: String, target: Unit, observed_pos: Vector2, quality: float, classify_rate: float, now: float, dt: float, range_nm: float) -> void:
	observe_contact(faction, SensorContact.make(target, observed_pos, BASE_ERROR_NM + ERROR_PER_NM * range_nm, quality, classify_rate, range_nm), now, dt)


func observe_contact(faction: String, c: SensorContact, now: float, dt: float) -> void:
	if keeps_own_picture(c.observer):
		if not _local_keys.has(c.observer):
			_local_keys[c.observer] = "local:%s" % _unit_key(c.observer)
		_observe_picture(_local_keys[c.observer], faction, c, now, dt, false)
	if c.observer == null or c.observer.datalink_connected():
		_observe_picture(faction, faction, c, now, dt, true)


## Picture and track-number keys use the unit's id, which a saved engagement restores; an instance
## id differs from one session to the next. A unit never added to a UnitManager (a test's) has no
## id yet and keeps the instance id, so two such units never share a picture.
static func _unit_key(u: Unit) -> String:
	return str(u.id) if u.id >= 0 else "i%d" % u.get_instance_id()


## A contact report from outside the force (a shore array, an allied patrol aircraft, a signals
## intercept) relayed to the side's networked plot. It is a datum to go and look at and nothing
## more: the position carries the report's own error, nothing is classified from it, the solution
## quality stays at nothing, the firm-plot clock is not started and no velocity is fitted, so no
## weapon, strike or attack can be laid on it. A contact the plot already holds is left alone,
## because the plot's own history is better founded than the report. Returns the new track or null.
func report_intel(faction: String, target: Unit, reported_pos: Vector2, error_nm: float, now: float, source_name: String) -> Track:
	if target == null or find_track(faction, target) != null:
		return null
	var t := _new_track(faction, faction, target, reported_pos, now)
	picture_revision += 1
	t.reported = true
	t.networked = true
	t.last_seen_time = now
	t.error_major_nm = error_nm
	t.error_minor_nm = error_nm
	t.position_error_nm = error_nm
	t.source = "intel"
	t.source_sensor = source_name
	_record_history(t, now, now)
	track_added.emit(faction, t)
	return t


func _new_track(key: String, faction: String, target: Unit, position: Vector2, now: float) -> Track:
	var t := Track.new()
	t.owner_faction = faction
	t.truth = target
	var identity_key := "%s:%s" % [faction, _unit_key(target)]
	if not _track_ids.has(identity_key):
		var dropped: Dictionary = _dropped_ids.get(identity_key, {})
		_dropped_ids.erase(identity_key)
		if not dropped.is_empty() and position.distance_to(dropped["position"]) <= float(dropped["error"]) + SAME_CONTACT_MARGIN_NM:
			_track_ids[identity_key] = dropped["id"]
			var known: Dictionary = dropped.get("known", {})
			for field: String in known:
				t.set(field, known[field])
		else:
			_track_ids[identity_key] = "T%d" % _next_id(faction)
	t.id = _track_ids[identity_key]
	t.position = position
	t.first_seen_time = now
	if not _tracks.has(key):
		_tracks[key] = []
	_tracks[key].append(t)
	var index: Dictionary = _by_target.get(key, {})
	index[target] = t
	_by_target[key] = index
	return t


func _observe_picture(key: String, faction: String, c: SensorContact, now: float, dt: float, shared: bool) -> void:
	picture_filings += 1
	picture_revision += 1
	var cycle := _cycle_for(now)
	var target := c.target
	var t := find_track(key, target)
	var is_new := t == null
	if is_new:
		t = _new_track(key, faction, target, c.position, now)
	var already_this_cycle := (not is_new) and (is_equal_approx(t.last_seen_time, now) or is_equal_approx(t._cycle_at, cycle))
	if not already_this_cycle:
		t._cycle_at = cycle
		var reacquired := not is_new and t.age_s(now) > t.stale_after_s()
		# The side's own first look at a reported contact replaces the report outright: neither its
		# position nor its age is evidence the sensor should be blended with.
		var from_report := t.reported
		t.reported = false
		t._cycle_start_position = t.position
		t._cycle_start_major = t.error_major_nm
		t._cycle_range_held = not is_new and not from_report and not t.is_bearing_only()
		t._cycle_bearing_held = t.bearing_only
		t._cycle_snap = is_new or reacquired or from_report
		t._cycle_has_plot = false
		t._cycle_firm = false
		t._cycle_rank = 0
		t._cycle_ranged_before = _range_carried(t)
		t._cycle_error = INF
		t._cycle_observation_gain = 0.0
		t._cycle_signature_gain = 0.0
		t._cycle_radar_gain = 0.0
		t._cycle_tma_start = t.tma_quality
		if reacquired or from_report:
			_reset_kinematics(t)
	var gain := t.record_contact(c, now, dt, shared)
	_update_classification(faction, t, c, gain)
	var report := _EMPTY
	if c.bearing_only and c.bearing_key != "":
		report = BearingSolution.add(t.bearing_history, c, now, t._bearing_latest)
		if not t.bearing_observers.has(c.bearing_key):
			t.bearing_solution_at = -1.0e9
			t.bearing_observers[c.bearing_key] = true
	if c.bearing_only and not is_new and now - t.last_firm_time <= FIRM_HOLD_S:
		# Something is holding this contact firmly. A bearing, or a convergence-zone ring, from
		# another sensor confirms it is there but must not drag a good plot toward a worse guess.
		return
	var raw := c
	if c.bearing_only:
		c = _bearing_plot(t, c, report, now, dt, is_new)
		if c == null:
			return
	var error := maxf(c.error_major_nm, c.error_minor_nm)
	var firm := not c.bearing_only
	# A bare line's ellipse is only the set's nominal reach, not a measure of where the contact is,
	# so it never displaces a range in the same cycle however small it is drawn.
	var rank := 2 if firm else (1 if c.solution_quality >= Track.RANGE_HELD_QUALITY else 0)
	if t._cycle_has_plot:
		if rank < t._cycle_rank or (rank == t._cycle_rank and error >= t._cycle_error):
			return
	var ranged := firm or (not c.placed and c.solution_quality >= Track.RANGE_HELD_QUALITY)
	if firm and t._cycle_bearing_held:
		# A measured plot replaces whatever the bearings had worked out, outright: blending the two
		# would leave the track between where it is and where it was guessed to be.
		t._cycle_snap = true
		if t._obs_estimated or not t._cycle_range_held:
			_reset_kinematics(t)
	elif ranged and not t._cycle_range_held:
		# The first range on a bare bearing: the line's nominal position was never a place. A plot
		# still carried at a range it lost is one, if a loose one: a sound solution, or one much
		# tighter than the plot's own ellipse, replaces it, but a marginal one is closed on at the
		# contact's own pace, owning up in the ellipse to the distance still to go.
		if not t._cycle_ranged_before or c.solution_quality >= SOUND_SOLUTION_QUALITY or c.error_major_nm * 2.0 <= t._cycle_start_major:
			t._cycle_snap = true
		_reset_kinematics(t)
	t._cycle_has_plot = true
	t._cycle_firm = firm
	t._cycle_rank = rank
	t._cycle_error = error
	if firm:
		t.last_firm_time = now
	if ranged:
		if now - t.range_time > SOLUTION_GAP_S:
			t.range_since = now
		t.range_time = now
	var blend := FIRM_BLEND
	if c.bearing_only:
		blend = BEARING_BLEND * clampf(c.solution_quality / SOUND_SOLUTION_QUALITY, 0.4, 1.0)
	var lag := 0.0
	if t._cycle_snap or c.placed:
		t.position = c.position
	else:
		var step := (c.position - t._cycle_start_position) * blend
		if c.bearing_only:
			# A reworked solution may land miles from the last one. The contact did not move that
			# far in a second, so the plot closes on it no faster than the contact could travel and
			# owns up to the distance still to go.
			step = step.limit_length(maxf(t.error_growth_nm_per_s() * dt * SOLUTION_CHASE_FACTOR, MIN_SOLUTION_STEP_NM))
			lag = (c.position - t._cycle_start_position - step).length()
		t.position = t._cycle_start_position + step
	# A measured range is firm; a passive solution carries only its geometry-derived quality.
	t.tma_quality = 1.0 if firm else c.solution_quality
	t.bearing_only = c.bearing_only
	t.bearing_origin = raw.bearing_origin if raw.bearing_only and raw.bearing_key != "" else Vector2.INF
	t.error_major_nm = c.error_major_nm + lag
	t.error_minor_nm = c.error_minor_nm
	t.error_axis_deg = c.error_axis_deg
	t.position_error_nm = maxf(t.error_major_nm, c.error_minor_nm)
	t.source = raw.source
	t.source_platform = raw.observer.spec.short_name if raw.observer != null and raw.observer.spec != null else ""
	t.source_sensor = raw.sensor_name
	t.source_sensor_id = raw.sensor_id
	if raw.observer != null:
		t.contributors[raw.observer] = now
	t.networked = shared
	t.status = Track.Status.ACTIVE
	t.last_seen_time = now
	_record_history(t, now, cycle)
	if ranged and (firm or c.solution_quality >= SOUND_SOLUTION_QUALITY - 0.1):
		if not firm:
			t._obs_estimated = true
		if not t._obs_times.is_empty() and (is_equal_approx(t._obs_times[-1], now) or t._obs_times[-1] >= cycle - 1e-6):
			# A later look in the same cycle stands for the cycle's measurement.
			t._obs_pos[-1] = c.position
			t._obs_times[-1] = maxf(t._obs_times[-1], now)
		else:
			t._obs_times.append(now)
			t._obs_pos.append(c.position)
		while t._obs_times.size() > 0 and now - t._obs_times[0] > KINEMATICS_WINDOW_S:
			t._obs_times.remove_at(0)
			t._obs_pos.remove_at(0)
		_update_kinematics(t, now)
	elif t.is_bearing_only():
		# No range, so no course and speed. A range still held from an earlier fix keeps its own.
		_reset_kinematics(t)
	if is_new and shared:
		track_added.emit(faction, t)
	elif is_new and raw.observer != null and not raw.observer.datalink_connected():
		local_track_added.emit(raw.observer, t)


## The raw range solution the crew has from this track's bearings, empty when
## they have none. A crew reworks its TMA every ten seconds, and at once when another listener
## joins. Something that may be an aircraft is fixed only by lines taken together, so its fix is
## reworked as the lines come in and never carried forward on a course it does not have: at the
## first line filed at a new moment, and again once half its listeners have filed since. A raid
## heard by a whole force brings in a line per listener each cycle, and crossing every line again
## for each of them made the picture's cost grow with the square of the listeners.
func _bearing_solution(t: Track, c: SensorContact, now: float) -> Dictionary:
	if c.bearing_key == "":
		return _EMPTY
	var limit := _speed_limit_kn(t, c)
	var fast := limit > BearingSolution.SHIP_SPEED_LIMIT_KN
	if fast and t.bearing_observers.size() < 2:
		return _EMPTY  # one listener never crosses its own line
	var due: bool
	if fast:
		t.bearing_lines_since_solution += 1
		due = now > t.bearing_solution_at + 1e-6 or t.bearing_lines_since_solution * 2 > t.bearing_observers.size()
	else:
		due = now - t.bearing_solution_at >= BearingSolution.SAMPLE_INTERVAL_S
	if due:
		bearing_solutions_worked += 1
		t.bearing_lines_since_solution = 0
		t.bearing_solution_cache = BearingSolution.estimate(t.bearing_history, now, limit)
		t.bearing_solution_at = now
	return t.bearing_solution_cache


## The fastest the plot believes this contact can go: nothing for a fixed site, a ship's speed for
## anything known to be on or under the sea, otherwise whatever the reporting set allows for.
func _speed_limit_kn(t: Track, c: SensorContact) -> float:
	match t.mover():
		"land":
			return 0.0
		"surface", "subsurface":
			return minf(c.bearing_speed_limit_kn, BearingSolution.SHIP_SPEED_LIMIT_KN)
		"air":
			return maxf(c.bearing_speed_limit_kn, 1200.0)
	return c.bearing_speed_limit_kn


## What one bearing does to the plot. A good enough solution is plotted as an estimated fix.
## Without one, a range the track already holds is dead-reckoned and slid onto the new line with
## its ellipse growing, until it is too old or too loose to call a range; after that, and for a
## contact that never had one, the plot is only the line, carried at whatever range it last had.
func _bearing_plot(t: Track, raw: SensorContact, report: Dictionary, now: float, dt: float, fresh: bool) -> SensorContact:
	var held := t._cycle_range_held
	var solution := _bearing_solution(t, raw, now)
	var c := _bearing_geometry
	if not solution.is_empty():
		# Age only what the plot uses. The cached fix stays as the crew worked it.
		var age := maxf(now - t.bearing_solution_at, 0.0)
		var quality := maxf(float(solution["quality"]) - TMA_DECAY_PER_S * age, 0.0)
		var usable := held and quality >= Track.RANGE_HELD_QUALITY
		if not held and quality >= RANGE_ACCEPT_QUALITY:
			usable = _solution_stands(t, now, quality)
		if usable:
			# Age can only widen the ellipse. A range already beaten
			# in this cycle needs neither projection nor blending.
			if t._cycle_has_plot and t._cycle_rank >= 1 and float(solution["major"]) >= t._cycle_error:
				return null
			var growth := t.error_growth_nm_per_s()
			c.bearing_only = true
			c.placed = false
			c.error_major_nm = maxf(float(solution["major"]) + growth * age, growth * (age + LINE_LAG_S))
			c.error_minor_nm = solution["minor"]
			c.error_axis_deg = solution["axis"]
			c.solution_quality = quality
			c.position = solution["position"] + (solution.get("velocity", Vector2.ZERO) as Vector2) * age
			return c
	# Every listener's report counts toward the solution. Without a fix
	# only the holder's line can move the plot.
	if raw.bearing_key != "":
		if t.bearing_holder != raw.bearing_key and now - t.bearing_holder_time <= HOLDER_SILENT_S:
			return null
		t.bearing_holder = raw.bearing_key
		t.bearing_holder_time = now
	c.bearing_only = true
	c.error_minor_nm = raw.error_minor_nm
	c.error_axis_deg = raw.error_axis_deg
	c.solution_quality = 0.0
	if fresh:
		c.placed = false
		c.position = raw.position
		c.error_major_nm = raw.error_major_nm
		return c
	c.placed = true
	var start := t._cycle_start_position
	if held and t.has_kinematics:
		start += Geo.heading_to_vector(t.course_deg) * Geo.knots_to_nm_per_s(t.speed_kn) * dt
	var range_nm := raw.range_nm
	c.position = start
	if raw.bearing_key != "":
		var line := float(report.get("smooth", raw.error_axis_deg))
		var along := Geo.heading_to_vector(line)
		# A plot a range once put beyond the line's nominal end stays out there: the line's length
		# is the set's guess, the range was evidence.
		var far := maxf(raw.bearing_range_limit_nm, MIN_BEARING_RANGE_NM)
		range_nm = (start - raw.bearing_origin).dot(along)
		range_nm = maxf(range_nm, MIN_BEARING_RANGE_NM) if t._cycle_ranged_before else clampf(range_nm, MIN_BEARING_RANGE_NM, far)
		c.position = start.lerp(raw.bearing_origin + along * range_nm, BEARING_BLEND)
		c.error_axis_deg = line
		c.error_minor_nm = maxf(range_nm * tan(deg_to_rad(raw.bearing_accuracy_deg * 2.0)), 0.2)
	var major := t._cycle_start_major + t.error_growth_nm_per_s() * dt
	if held:
		# The same measure a solution is graded by, taken off as the ellipse grows.
		var quality := t._cycle_tma_start - t.error_growth_nm_per_s() * dt / maxf(range_nm * 0.5, 0.5)
		if now - t.range_time > t.lost_after_s():
			quality = 0.0
		if quality >= Track.RANGE_HELD_QUALITY:
			c.solution_quality = quality
			c.error_major_nm = maxf(major, c.error_minor_nm)
			return c
	# Only the line is left. Its length is the set's to say, but a plot still carried at a range it
	# lost is no better known for losing it: it keeps the ellipse it had, growing, out to the far end
	# of the line.
	c.error_major_nm = maxf(raw.error_major_nm, c.error_minor_nm)
	if t.range_time > -1.0e8:
		c.error_major_nm = maxf(c.error_major_nm, minf(major, maxf(maxf(raw.bearing_range_limit_nm, raw.error_major_nm), range_nm)))
	return c


## Whether a solution good enough to plot has now stood long enough to be plotted. A contact never
## ranged takes a sound first one at once and a marginal one after a few seconds; one that has had a
## range and lost it waits longer, so a crossing at the edge of usable geometry does not swap the
## plot between a fix and a line each cycle. What the contact had before this cycle decides, not a
## range an earlier look in the same cycle has just given it.
func _solution_stands(t: Track, now: float, quality: float) -> bool:
	if now - t.solution_seen > SOLUTION_GAP_S:
		t.solution_since = now
	t.solution_seen = now
	if t._cycle_ranged_before:
		return now - t.solution_since >= RANGE_REACCEPT_DWELL_S
	return quality >= SOUND_SOLUTION_QUALITY or now - t.solution_since >= FIRST_RANGE_DWELL_S


## Whether the plot stands where a range once put it, carried along the bearings since.
func _range_carried(t: Track) -> bool:
	return t.range_time > -1.0e8


func tick(now: float, dt: float) -> void:
	picture_revision += 1
	var cycle := _cycle_for(now)
	for faction in _tracks.keys():
		var list: Array = _tracks[faction]
		for i in range(list.size() - 1, -1, -1):
			var t: Track = list[i]
			var age := t.age_s(now)
			# Retain the plot through the destruction event so its radio report has a track number.
			if t.confirmed_destroyed or age > t.lost_after_s():
				t.status = Track.Status.LOST
				list.remove_at(i)
				if _by_target.has(faction):
					_by_target[faction].erase(t.truth)
				_release_number(t)
				if not t.confirmed_destroyed:
					track_lost.emit(faction, t)
				continue
			if is_equal_approx(t.last_seen_time, now) or is_equal_approx(t._cycle_at, cycle):
				continue  # looked at this cycle
			if t.has_kinematics and t._last_est_time < t.last_seen_time and t.mover() == "air":
				# Just lost: the last looks may show a turn the interval had not yet let the fit see.
				t._last_est_time = -1.0
				_update_kinematics(t, t.last_seen_time)
			if age > t.stale_after_s():
				t.status = Track.Status.STALE
			# What was heard transmitting two minutes ago is not known to be transmitting now.
			if t.last_esm_time > -1.0e8 and now - t.last_esm_time > Track.EMITTER_MEMORY_S:
				t.last_esm_time = -1.0e9
			# Dead reckoning is worth something while the ellipse is small. Past that the contact
			# has had time to go anywhere in it, and the plot stays where it is and fades.
			if t.has_kinematics and t.domain != "land" and t.position_error_nm < Track.COAST_LIMIT_NM:
				t.position += Geo.heading_to_vector(t.course_deg) * Geo.knots_to_nm_per_s(t.speed_kn) * dt
			var growth := t.error_growth_nm_per_s() * dt
			t.error_major_nm += growth
			t.error_minor_nm += growth
			t.position_error_nm = maxf(t.error_major_nm, t.error_minor_nm)
			t.tma_quality = maxf(t.tma_quality - TMA_DECAY_PER_S * dt, 0.0)


## Battle damage assessment. A hit by this side's own weapon on the unit one of its held tracks
## follows raises that track's estimate by the round's damage over the class's catalogue health
## when the class is known, else over a generic pool. Only the shooter's side learns anything,
## and it learns it from its own hit, not from the target's true health.
func record_hit(faction: String, spec: WeaponSpec, target: Unit) -> void:
	if spec == null or target == null:
		return
	_mark_datum(faction, target)
	var t := find_track(faction, target)
	if t == null or t.status == Track.Status.LOST or t.confirmed_destroyed:
		return
	# Estimated damage cannot confirm destruction: catalogue health and actual damage can
	# differ. Reserve the 100% readout for a confirmed loss.
	t.damage_estimate = minf(t.damage_estimate + 100.0 * spec.damage / assessed_health(t, spec.id), 99.0)


## A hit on a contact nobody is holding tells the shooter's side one thing: its round found
## something where the plot was. Whatever that was is not sailing on at its old course and speed,
## so every picture of that side that holds the contact only as a stale plot keeps it as a fixed
## datum from here, until someone looks again or it ages out.
func _mark_datum(faction: String, target: Unit) -> void:
	for key in _by_target:
		var t: Track = (_by_target[key] as Dictionary).get(target)
		if t != null and t.owner_faction == faction and t.status == Track.Status.STALE:
			_reset_kinematics(t)


## The damage pool a side assumes for a contact: the catalogue health of the class its track
## reports, else GENERIC_HEALTH. `hint_id` picks between catalogues that share a class name.
static func assessed_health(t: Track, hint_id := "") -> float:
	if t.classification >= Track.Classification.CLASS_KNOWN and t.known_class != "":
		var spec := DataDB.platform_by_short_name(t.known_class, hint_id)
		if spec != null and spec.health > 0.0:
			return spec.health
	return GENERIC_HEALTH


## Record a loss only on pictures with a current fix. A stale plot, bearing or unverified
## intelligence report continues to age like any other unwitnessed contact.
func record_kill(target: Unit) -> void:
	picture_revision += 1
	for key in _by_target:
		var index: Dictionary = _by_target[key]
		var t: Track = index.get(target)
		if t != null and t.status == Track.Status.ACTIVE and not t.is_bearing_only() and not t.reported:
			t.confirmed_destroyed = true
			t.damage_estimate = 100.0


func on_weapon_impact(faction: String, spec: WeaponSpec, target: Unit, hit: bool) -> void:
	if hit:
		record_hit(faction, spec, target)


func on_unit_destroyed(target: Unit, _killer_faction: String) -> void:
	record_kill(target)


## Gives up a dropped track's number once no picture of its side holds the contact any longer.
## A contact confirmed destroyed keeps its number: there is nothing left to find again.
func _release_number(t: Track) -> void:
	if t.confirmed_destroyed or t.truth == null:
		return
	for key in _by_target:
		var other: Track = (_by_target[key] as Dictionary).get(t.truth)
		if other != null and other.owner_faction == t.owner_faction:
			return
	var identity_key := "%s:%s" % [t.owner_faction, _unit_key(t.truth)]
	if _track_ids.get(identity_key, "") == t.id:
		_track_ids.erase(identity_key)
		var known := {}
		for field in REMEMBERED_FIELDS:
			known[field] = t.get(field)
		_dropped_ids[identity_key] = {"id": t.id, "position": t.position, "error": t.position_error_nm, "known": known}


func _update_classification(faction: String, t: Track, c: SensorContact, gain: float) -> void:
	var previous_class := t.classification
	var previous_identity := t.identity
	# A measured plot gives a domain at once. A bearing has to be listened
	# to for a while. Later reports need not promote the same class again.
	var recognised := t.observation_time_s >= Track.CLASS_TIMES_S[1]
	if recognised or not c.bearing_only:
		if t.classification < Track.Classification.SURFACE:
			t.classification = Track.Classification.SURFACE
		t.domain = c.target.spec.domain if recognised else _plot_domain(c)
	# Emission/acoustic signature libraries give a probable class, not a hull name or proof of
	# intent. A generic radar range/velocity plot cannot identify an exact platform by waiting.
	if _SIGNATURE_SOURCE.has(c.source):
		t.record_signature(c, gain, faction, recognition_affiliations)
	# Aircraft only, and only close: a firm radar plot held long enough gives a probable type from
	# the return itself. Ships are still not classified by a generic radar plot (see above).
	if c.source == "radar" and c.target.in_flight() and c.range_nm <= RADAR_RECOGNITION_NM and t.classification < Track.Classification.CLASS_KNOWN:
		t.radar_recognition_s += maxf(gain - t._cycle_radar_gain, 0.0)
		t._cycle_radar_gain = maxf(gain, t._cycle_radar_gain)
		if t.radar_recognition_s >= RADAR_RECOGNITION_S:
			t.classification = Track.Classification.CLASS_KNOWN
			t.known_class = c.target.spec.short_name
			t.known_category = c.target.spec.category
			t.class_is_probable = true
			t.class_evidence = "Radar recognition"
			var aff := String(recognition_affiliations.get(faction, {}).get(c.target.spec.id, ""))
			if t.identity_open() and aff in ["HOSTILE", "NEUTRAL", "FRIENDLY"]:
				t.settle_identity(aff, "Scenario recognition brief")
	if c.visual_identification:
		# A look recognises the class and the colours it wears; the name is read only close to.
		t.classification = maxi(t.classification, Track.Classification.CLASS_KNOWN) as Track.Classification
		if c.visual_named:
			t.classification = Track.Classification.IDENTIFIED
			t.known_callsign = c.target.callsign
		t.domain = c.target.spec.domain
		t.known_class = c.target.spec.short_name
		t.known_category = c.target.spec.category
		t.class_is_probable = false
		t.class_evidence = "Visual recognition"
		# Markings provide positive affiliation, independently of a library's probable class. They
		# are read where the name is, close to, or by a lookout who has kept the glasses on her a
		# while: one glance at the limit of a look makes out a shape, which is a class, not a flag.
		var now := t.last_seen_time
		if now - t.visual_seen > SOLUTION_GAP_S:
			t.visual_since = now
		t.visual_seen = now
		if (c.visual_named or now - t.visual_since >= VISUAL_MARKINGS_S) and not t.identity_designated:
			t.settle_identity("NEUTRAL" if neutral_factions.has(c.target.faction) else ("FRIENDLY" if c.target.faction == faction else "HOSTILE"), "Visual markings")
	if t.domain == "land" and t.has_kinematics:
		# Known now to stand ashore: whatever motion was fitted before was the scatter of its plots.
		_reset_kinematics(t)
	if previous_class != t.classification or previous_identity != t.identity:
		if t.networked:
			track_classified.emit(faction, t)
		elif c.observer != null and not c.observer.datalink_connected():
			local_track_classified.emit(c.observer, t)


## What a measured plot is, from the plot alone: something with height is an aircraft; an echo
## from below the surface is a submarine; anything else is on the sea, or ashore if it stands
## where the chart shows a fixed site.
static func _plot_domain(c: SensorContact) -> String:
	if c.altitude_m > 0.0 or (c.source == "visual" and c.target.in_flight()):
		return "air"
	if c.source == "sonar_active":
		return "subsurface" if c.target.depth_m > 0.5 else "surface"
	if c.target.spec.domain == "land":
		return "land"
	return "surface"


const DESIGNATIONS: Array[String] = ["HOSTILE", "NEUTRAL", "FRIENDLY", "UNKNOWN"]
const DESIGNATION_EVIDENCE := "Commander's designation"


## The commander's own call on a contact, entered in his side's plot: the identity stands, with his
## name to it, until he changes it or the contact is seen firing on the side. False, and nothing
## changed, for a contact this side does not hold or an identity that is not one.
func designate(faction: String, t: Track, identity: String) -> bool:
	if t == null or t.owner_faction != faction or t.confirmed_destroyed or t.status == Track.Status.LOST or not DESIGNATIONS.has(identity):
		return false
	var changed := t.identity != identity or t.identity_designated != (identity != "UNKNOWN") or t.assumption == "assumed"
	t.identity = identity
	t.assumption = "declined" if identity == "UNKNOWN" else ""
	t.identity_designated = identity != "UNKNOWN"
	t.identity_evidence = DESIGNATION_EVIDENCE if identity != "UNKNOWN" else ""
	if changed:
		picture_revision += 1
		track_classified.emit(faction, t)
	return true


## The fast-air rule, off unless a side turns it on: an unidentified aircraft the plot has held above
## FAST_AIR_KN, heading for one of the side's ships or bases, for FAST_AIR_HOLD_S is entered as
## hostile, on assumption. Read from the plot alone, so a poor track can be wrong. Crews do not fire
## on an assumption (Track.confirmed_hostile), and any evidence or the commander overrides it.
const FAST_AIR_KN := 500.0
const FAST_AIR_HOLD_S := 25.0  # longer than one velocity estimate stands, so one bad fit is not enough
const FAST_AIR_CONE_DEG := 45.0
const FAST_AIR_EVIDENCE := "Assumed: fast and closing"

signal track_assumed_hostile(faction: String, track: Track)
var assume_fast_air: Dictionary = {}  # faction -> true


func set_assume_fast_air(faction: String, on: bool) -> void:
	if on:
		assume_fast_air[faction] = true
		return
	assume_fast_air.erase(faction)
	for t: Track in get_tracks(faction):
		if t.assumption == "assumed":
			t.settle_identity("UNKNOWN", "")
			picture_revision += 1
		t.fast_since = -1.0


func assume_fast_aircraft(faction: String, own: Array, now: float) -> void:
	if not assume_fast_air.has(faction):
		return
	for t: Track in get_tracks(faction):
		if t.identity != "UNKNOWN" or t.assumption != "":
			continue
		if t.identity_designated or t.classification >= Track.Classification.CLASS_KNOWN or not _fast_and_closing(t, own):
			t.fast_since = -1.0
			continue
		if t.fast_since < 0.0:
			t.fast_since = now
		if now - t.fast_since < FAST_AIR_HOLD_S:
			continue
		t.settle_identity("HOSTILE", FAST_AIR_EVIDENCE)
		t.assumption = "assumed"
		picture_revision += 1
		track_assumed_hostile.emit(faction, t)


static func _fast_and_closing(t: Track, own: Array) -> bool:
	if t.status != Track.Status.ACTIVE or t.reported or t.is_bearing_only() or not t.has_kinematics or t.speed_kn <= FAST_AIR_KN or t.mover() != "air":
		return false
	for u: Unit in own:
		if u.alive and not u.is_aircraft() and u.faction == t.owner_faction and absf(Geo.heading_delta(t.course_deg, Geo.bearing_deg(t.position, u.position))) <= FAST_AIR_CONE_DEG:
			return true
	return false


## Attribute a visibly originating hostile weapon only when the launcher is held locally,
## accurately and freshly. Seeing a distant incoming missile does not reveal its hidden source.
func observe_hostile_launch(observer: Unit, weapon: Weapon, now: float) -> void:
	if observer == null or weapon.shooter == null or weapon.is_interceptor() or weapon.time_alive_s > 3.0:
		return
	if not _holds_launcher(observer, weapon, now):
		return
	var toward := Geo.bearing_deg(weapon.position, observer.position)
	if absf(Geo.heading_delta(weapon.heading_deg, toward)) > 30.0:
		return
	for key in [_local_keys.get(observer, ""), observer.faction if observer.datalink_connected() else ""]:
		var t := find_track(key, weapon.shooter)
		if t != null and not t.confirmed_hostile():
			t.settle_identity("HOSTILE", "Observed hostile launch")
			picture_revision += 1
			t.identity_designated = false
			if t.networked:
				track_classified.emit(observer.faction, t)
			elif not observer.datalink_connected():
				local_track_classified.emit(observer, t)


## Whether the unit itself holds the launcher firmly, accurately and freshly, where the round is:
## on its own picture when it keeps one, else on its own last measured plot in the shared one.
func _holds_launcher(observer: Unit, weapon: Weapon, now: float) -> bool:
	if keeps_own_picture(observer):
		var local := find_track(_local_keys.get(observer, ""), weapon.shooter)
		return local != null and not local.is_bearing_only() and local.age_s(now) <= 2.0 and local.position_error_nm <= 1.0 and local.position.distance_to(weapon.position) <= 1.5
	var t := find_track(observer.faction, weapon.shooter)
	if t == null or not t.firm_looks.has(observer):
		return false
	var look: Array = t.firm_looks[observer]
	return now - float(look[0]) <= 2.0 and float(look[2]) <= 1.0 and (look[1] as Vector2).distance_to(weapon.position) <= 1.5


func _update_kinematics(t: Track, now: float) -> void:
	if t.domain == "land":
		# A fixed site has no course and speed; a fit through its plots would only be their scatter.
		if t.has_kinematics:
			_reset_kinematics(t)
		return
	if t._last_est_time >= 0.0 and now > t._last_est_time and now - t._last_est_time < KINEMATICS_INTERVAL_S:
		return
	var n := t._obs_times.size()
	if n < 2 or t._obs_times[n - 1] - t._obs_times[0] < KINEMATICS_MIN_SPAN_S:
		return
	t._last_est_time = now
	if t.mover() == "air":
		_drop_looks_before_turn(t)
	var fit := _velocity_fit(t, 0)
	if fit.is_empty():
		return
	var vel: Vector2 = fit["velocity"]
	t.speed_kn = vel.length() * 3600.0
	if vel.length() > 1e-6:
		t.course_deg = Geo.vector_to_heading(vel)
	t.has_kinematics = true


## Least-squares line through the looks from `first` on: the velocity (nm a second), the look times'
## summed square spread, and how far the looks scatter about the line on one axis.
static func _velocity_fit(t: Track, first: int) -> Dictionary:
	var end := t._obs_times.size()
	var n := end - first
	if n < 2:
		return {}
	var mean_t := 0.0
	var mean_p := Vector2.ZERO
	for i in range(first, end):
		mean_t += t._obs_times[i]
		mean_p += t._obs_pos[i]
	mean_t /= n
	mean_p /= n
	var sxx := 0.0
	var sxy := Vector2.ZERO
	var spp := 0.0
	for i in range(first, end):
		var dtn := t._obs_times[i] - mean_t
		var from_mean := t._obs_pos[i] - mean_p
		sxx += dtn * dtn
		sxy += from_mean * dtn
		spp += from_mean.length_squared()
	if sxx <= 0.0:
		return {}
	var residual := maxf(spp - sxy.length_squared() / sxx, 0.0)
	return {"velocity": sxy / sxx, "spread": sxx, "sigma": sqrt(residual / maxf(2.0 * n - 4.0, 1.0))}


## Drops an aircraft's looks from before a turn (see TURN_SPAN_S), and notes how fast it was going for
## as long as the plot is still settling from it.
func _drop_looks_before_turn(t: Track) -> void:
	var n := t._obs_times.size()
	var recent := n - 1
	while recent > 0 and t._obs_times[n - 1] - t._obs_times[recent] < TURN_SPAN_S:
		recent -= 1
	var late := _velocity_fit(t, recent)
	var whole := _velocity_fit(t, 0)
	if recent < 1 or late.is_empty() or whole.is_empty():
		return
	# The looks' own scatter, or half the plot's stated two-sigma error when that is more: a set as
	# coarse as that cannot tell a turn from its own noise.
	var sigma := maxf(float(late["sigma"]), t.position_error_nm * 0.5)
	var doubt := sigma / sqrt(float(late["spread"]))
	var change := ((late["velocity"] as Vector2) - (whole["velocity"] as Vector2)).length()
	if change <= maxf(TURN_SIGMAS * doubt, Geo.knots_to_nm_per_s(TURN_MIN_KN)):
		t.turning_speed_kn = 0.0
		return
	t.turning_speed_kn = maxf(maxf(t.turning_speed_kn, t.speed_kn), (late["velocity"] as Vector2).length() * 3600.0)
	t._obs_times = t._obs_times.slice(recent)
	t._obs_pos = t._obs_pos.slice(recent)


func _reset_kinematics(t: Track) -> void:
	t._obs_times.clear()
	t._obs_pos.clear()
	t._obs_estimated = false
	t._last_est_time = -1.0
	t.turning_speed_kn = 0.0
	t.has_kinematics = false
	t.speed_kn = 0.0
	t.course_deg = 0.0


## `cycle` is when the sensor cycle filing it began: a later look in that cycle moves its point.
func _record_history(t: Track, now: float, cycle: float) -> void:
	if not t.history_times.is_empty():
		if is_equal_approx(t.history_times[-1], now) or t.history_times[-1] >= cycle - 1e-6:
			t.history_positions[-1] = t.position
			t.history_times[-1] = maxf(t.history_times[-1], now)
			return
		if now - t.history_times[-1] < HISTORY_INTERVAL_S:
			return
	t.history_times.append(now)
	t.history_positions.append(t.position)
	while t.history_times.size() > HISTORY_LENGTH:
		t.history_times.remove_at(0)
		t.history_positions.remove_at(0)


func _next_id(faction: String) -> int:
	var n: int = _next_number.get(faction, 1001)
	_next_number[faction] = n + 1
	return n


func clear() -> void:
	picture_revision += 1
	_by_target.clear()
	_tracks.clear()
	_local_keys.clear()
	_track_ids.clear()
	_dropped_ids.clear()
	_next_number.clear()

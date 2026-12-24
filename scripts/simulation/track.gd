class_name Track
extends RefCounted
## A faction's perception of one enemy unit. This is what the UI and AI see; the ground-truth
## `truth` link exists only for observation association and DEBUG display.

enum Classification { UNKNOWN, SURFACE, CLASS_KNOWN, IDENTIFIED }
enum Status { ACTIVE, STALE, LOST }

const STALE_AFTER_S := 60.0
## An aircraft not seen for this long is no longer where the plot has it.
const STALE_AFTER_AIR_S := 20.0
## The longest any contact is kept unseen: a submarine, a fixed site, or a report from outside.
const LOST_AFTER_S := 1800.0
const CLASS_TIMES_S: Array[float] = [0.0, 30.0, 180.0, 600.0]  # cumulative observation time
const ERROR_GROWTH_NM_PER_S := 0.004  # ~14 nm/h for a contact not yet known to be anything (GAMEPLAY)
## How long a lost contact is worth keeping depends on how far it can have gone. GAMEPLAY.
const LOST_AFTER_FAST_AIR_S := 120.0
const LOST_AFTER_SLOW_AIR_S := 300.0
const LOST_AFTER_SURFACE_S := 600.0
const SLOW_AIR_KN := 200.0
## The speed a contact is assumed able to wander at while nobody watches it, by what it is. The
## ellipse grows at the faster of this and the speed the plot last measured.
const DRIFT_AIR_KN := 300.0
const DRIFT_SURFACE_KN := 20.0
const DRIFT_SUBSURFACE_KN := 8.0
## Faster than any ship: a plot moving like this is an aircraft whatever else is known of it.
const FASTEST_SHIP_KN := 70.0
## Below this solution quality a bearing-held contact has no range worth plotting.
const RANGE_HELD_QUALITY := 0.2
## A range worked from bearings is current while the crew's solution has given it within this long,
## and settled once it has kept coming without a break for this long. GAMEPLAY_ESTIMATE.
const PASSIVE_RANGE_CURRENT_S := 5.0
const PASSIVE_RANGE_SETTLE_S := 60.0
## The solution quality at which a range worked from bearings is good enough to shoot a missile at.
const FIRE_CONTROL_SOLUTION_QUALITY := 0.5
## Once the ellipse of an unseen contact is this long, moving the plot along its last course is
## no better than leaving it where it is.
const COAST_LIMIT_NM := 5.0
## A look further than this many of its set's own errors from the averaged line is no scatter: the
## contact is crossing faster than the average can follow.
const STEADY_SIGMAS := 3.0

var id := ""
var owner_faction := ""
var truth: Unit  # association/debug only — never read from UI unless Debug.enabled
var position := Vector2.ZERO
var position_error_nm := 1.0  # circular equivalent, kept for panels and legacy callers
## Uncertainty is an ellipse, because a passive sonar bearing is precise across the line of sight
## and almost worthless along it. `error_axis_deg` is the bearing the major axis lies on.
var error_major_nm := 1.0
var error_minor_nm := 1.0
var error_axis_deg := 0.0
var bearing_only := false
var tma_quality := 0.0  # 0 = bearing only, 1 = a range solution worth shooting at
## When a range last came in: a measured plot, or a solution worked from bearings. A contact then
## held on bearings alone keeps that range, dead-reckoned, for as long as it would be kept unseen.
var range_time := -1.0e9
## Since when ranges have kept coming in without a break: how long the current range has stood.
var range_since := -1.0e9
## While the plot holds no range: since when the bearings have kept giving one good enough to
## plot, and when they last did. A range once lost is taken back only when a new one has stood.
var solution_since := -1.0e9
var solution_seen := -1.0e9
## Where the unit holding the contact on a bearing was when it took the last one: the near end of
## the line on the chart. Not finite for a contact that is not held on a bearing.
var bearing_origin := Vector2.INF
## Whose line the plot is following while there is no solution, and when it last reported. One
## listener's line is kept until it loses the contact; taking each in turn would swing the plot
## between them.
var bearing_holder := ""
var bearing_holder_time := -1.0e9
## The last bearing taken by the listener the line follows: the bearing (-1 for none; see
## steadied_bearing), from where and when, by whom, how good, and that listener's key. Kept up while
## a range worked from bearings is plotted too, since the plot can fall back to a bare line with no
## new report, and `error_axis_deg` is by then the axis of an ellipse. Read through
## bearing_observation().
var bearing_deg := -1.0
var bearing_from := Vector2.INF
var bearing_time := -1.0e9
var bearing_by := ""  # the unit's callsign, or the buoy's sensor name
var bearing_unit_id := -1  # -1 for a buoy
var bearing_accuracy := 0.0
var bearing_key := ""
var domain := ""  # "surface" or "subsurface", known once the contact is classified
var altitude_m := -1.0  # held radar altitude; -1 means not measured
var source := "radar"  # sensor that last held it
## Who made the plot the track last took its position from, as this side's own records have it:
## the observing platform's class short name (own units are no secret to their own side) and the
## sensor's display name and catalogue id. The platform is empty for a buoy report, which names
## the buoys as its sensor, and both are empty for a plot that came in from nothing we operate.
var source_platform := ""
var source_sensor := ""
var source_sensor_id := ""
## True while the plot rests only on a contact report from outside the force (a shore array, an
## allied patrol aircraft): a datum to go and look at, never a firing solution. The first plot
## from the side's own sensors replaces it and clears this.
var reported := false
## Battle damage assessment, 0..100: how much of the contact this side reckons it has knocked out,
## the number a salvo is sized by. It moves only with evidence (TrackManager.observe_effect and the
## lookouts' reports), never with a hit nobody saw, and is never a read of the true condition.
var damage_estimate := 0.0
## A recorded destruction on this picture, set only with the assessment "destroyed". Earlier saves
## could estimate 100 on a surviving unit.
var confirmed_destroyed := false
## What this side believes its fire, or anyone's, has done to the contact, weakest first. Every
## step up rests on something a unit of ours saw, heard or measured.
const ASSESSMENTS: Array[String] = ["", "unobserved", "possible", "hit", "damaged", "probable_loss", "destroyed"]
const ASSESSMENT_SOURCES: Array[String] = ["", "lookout", "sonar", "radar", "track behaviour", "weapon timing", "earlier report"]
const ASSESSMENT_CONFIDENCES: Array[String] = ["", "low", "medium", "high"]
const ASSESSMENT_LOG_LENGTH := 16
var assessment := ""
var assessment_source := ""
var assessment_by := ""  # callsign of the unit that reported it
var assessment_time := -1.0e9
var assessment_confidence := ""
var assessment_note := ""
## How the assessment came about: {time, state, source, by, confidence, note}, oldest first.
var assessment_log: Array = []
## The attack this side has rounds on the way for: when its first round left, when the last is due
## from the held range and the round's speed, and whether that time has still to be reckoned with.
## Worked out at launch and never from what became of a round.
var attack_open := false
var attack_launch_s := -1.0e9
var attack_due_s := -1.0e9
var attack_first_due_s := -1.0e9  # when the earliest of them is
var attack_rounds := 0  # how many have left
var attack_weapon := ""  # catalogue id of the last round fired
## The speed the plot gave the contact when the attack opened, or -1 with no measured course.
var attack_baseline_speed_kn := -1.0
## When a lookout last had the contact in sight.
var lookout_time := -1.0e9
## Which of our own units have contributed to this track, and whether any of them is on the
## network. A contact held only by something off the link is ours alone until it reconnects.
var contributors: Dictionary = {}
## Unit -> [time, position, error] of the last measured plot each own unit made of the contact,
## kept on the shared plot for a unit that has no picture of its own (TrackManager.keeps_own_picture).
var firm_looks: Dictionary = {}
## Unit -> when it last held the contact on its own radar: whose scope a return can vanish from.
var radar_looks: Dictionary = {}
var networked := true
var course_deg := 0.0
var speed_kn := 0.0
var has_kinematics := false
## The fastest an aircraft was plotted going either side of a turn the plot is still settling from, and
## 0 on a steady course. Through the turn its own plotted speed falls away to nothing, which says
## nothing of how far it can get once it is lost.
var turning_speed_kn := 0.0
var classification := Classification.UNKNOWN
var identity := "UNKNOWN"  # UNKNOWN | HOSTILE (FRIENDLY / NEUTRAL later)
var status := Status.ACTIVE
var known_class := ""  # filled when classification reaches CLASS_KNOWN
var known_category := ""  # reported classification, never a UI lookup through truth
var known_callsign := ""  # only positive identification, never a timed signature match
var class_is_probable := false
var class_evidence := ""
var identity_evidence := ""
## The commander has declared what this contact is on his own judgement. Nothing a sensor or a
## briefing later says changes it; only another designation does.
var identity_designated := false
## Hostile only by the fast-air rule (TrackManager.assume_fast_aircraft): "assumed" until evidence or
## the commander settles it, "declined" once he has withdrawn it, so the rule leaves it alone.
var assumption := ""
var fast_since := -1.0  # when the plot first held it fast and closing, for that rule
## Since when a lookout has held the contact in sight without a break, and when he last did.
var visual_since := -1.0e9
var visual_seen := -1.0e9
var signature_time_s := 0.0
var _cycle_signature_gain := 0.0
## Close-range radar observation of an aircraft toward a probable type (TrackManager).
var radar_recognition_s := 0.0
var _cycle_radar_gain := 0.0
## Saved bearing measurements, with observer positions and times, for deterministic TMA.
var bearing_history: Array = []
## Each listener's newest report in bearing_history (key -> that report), so a new look finds its
## sample without searching the history. Rebuilt from the history when empty.
var _bearing_latest: Dictionary = {}
var bearing_observers: Dictionary = {}
var bearing_solution_at := -1.0e9
var bearing_solution_cache: Dictionary = {}
## Lines filed on a contact that may be an aircraft since its fix was last crossed.
var bearing_lines_since_solution := 0
var observation_time_s := 0.0
var first_seen_time := 0.0
var last_seen_time := 0.0
## When a measured plot (radar, active sonar, visual) last held this track. A bearing heard in
## the same moment adds nothing to the geometry, so it is not allowed to blur it.
var last_firm_time := -1.0e9
## When this side's own ESM last heard the contact transmit. See `radiating`.
var last_esm_time := -1.0e9
var _obs_times := PackedFloat64Array()  # sliding observation window for kinematics fit
var _obs_pos := PackedVector2Array()
## True once a position worked from bearings has gone into the window: a fit through those is
## thrown away when a measured plot arrives, a fit through measured plots is not.
var _obs_estimated := false
var _last_est_time := -1.0
## When the sensor cycle that last looked at this contact began (TrackManager.cycle_at).
var _cycle_at := -1.0e9
var _cycle_start_position := Vector2.ZERO
var _cycle_start_major := 1.0
var _cycle_range_held := false
var _cycle_bearing_held := false
var _cycle_snap := false
var _cycle_has_plot := false
var _cycle_firm := false
## What the cycle's plot so far stands on: 2 a measurement, 1 a range worked from bearings, 0 a
## bare line. A later look in the cycle replaces it only from as good a footing or better.
var _cycle_rank := 0
## Whether the contact had been given a range before this cycle began: one given in the cycle
## does not make a second look in the same cycle a re-acquisition.
var _cycle_ranged_before := false
var _cycle_error := INF
var _cycle_observation_gain := 0.0
var _cycle_tma_start := 0.0
## Decimated reported positions for the chart. Separate from the velocity-fit window.
var history_positions := PackedVector2Array()
var history_times := PackedFloat64Array()


## Every report contributes to the track, even when its position will lose
## to a firmer plot. Return the observation gain for classification.
func record_contact(c: SensorContact, now: float, dt: float, shared: bool) -> float:
	# Sensor order must not change classification speed, or multiply elapsed time.
	var gain := dt * (0.5 + c.quality) * maxf(c.classify_rate, 0.1)
	if gain > _cycle_observation_gain:
		observation_time_s += gain - _cycle_observation_gain
		_cycle_observation_gain = gain
	var observer := c.observer
	if observer != null:
		contributors[observer] = now
		if shared and not c.bearing_only and not TrackManager.keeps_own_picture(observer):
			# What this unit itself last measured, for a unit with no picture of its own to say so.
			firm_looks[observer] = [now, c.position, maxf(c.error_major_nm, c.error_minor_nm)]
		if c.source == "radar":
			radar_looks[observer] = now
	networked = shared
	if c.altitude_m >= 0.0:
		altitude_m = c.altitude_m
	status = Status.ACTIVE
	last_seen_time = now
	if c.source == "esm":
		last_esm_time = now
	elif c.source == "visual":
		lookout_time = now
	return gain


## Several receivers can report the same signature. Only the strongest
## observation contributes time, but every report can identify a class
## or apply a new recognition brief.
func record_signature(c: SensorContact, gain: float, faction: String, recognition_affiliations: Dictionary) -> void:
	if gain > _cycle_signature_gain:
		signature_time_s += gain - _cycle_signature_gain
		_cycle_signature_gain = gain
	if signature_time_s >= CLASS_TIMES_S[2] and classification < Classification.IDENTIFIED:
		# A signature can establish affiliation even when a lookout already confirmed the class.
		if classification < Classification.CLASS_KNOWN or class_is_probable:
			classification = Classification.CLASS_KNOWN
			var spec := c.target.spec
			known_class = spec.short_name
			known_category = spec.category
			class_is_probable = true
			class_evidence = "Emitter library match" if c.source == "esm" else "Acoustic library match"
		# The brief is read only for a contact whose identity it could still settle: this runs for
		# every intercept of a class already matched.
		if identity_open() and recognition_affiliations.has(faction):
			var brief: Dictionary = recognition_affiliations[faction]
			var affiliation := String(brief.get(c.target.spec.id, ""))
			if affiliation in ["HOSTILE", "NEUTRAL", "FRIENDLY"]:
				settle_identity(affiliation, "Scenario recognition brief")


func range_text_from(origin: Vector2) -> String:
	if is_bearing_only():
		return "RANGE UNRESOLVED"
	return "~%.1f nm ±%.1f" % [origin.distance_to(position), position_error_nm]


func age_s(now: float) -> float:
	return maxf(now - last_seen_time, 0.0)


static func assessment_rank(state: String) -> int:
	return maxi(ASSESSMENTS.find(state), 0)


## Reckoned lost, and not held firmly since: nothing worth another salvo until somebody looks.
func presumed_lost() -> bool:
	return assessment == "probable_loss" and last_firm_time <= assessment_time


## Whether anything has been seen, heard or measured of the contact's damage since `since`. The
## weapon clock running out is not evidence.
func effect_evidence_since(since: float) -> bool:
	for entry: Dictionary in assessment_log:
		if float(entry["time"]) >= since and str(entry["state"]) != "unobserved":
			return true
	return false


## Whether something that happens to the contact at `at` comes when this side's own rounds are expected
## there: from halfway through the first round's flight to half a flight past the last one's time. This
## is all a side has to tell its own hits by.
func own_rounds_expected(at: float) -> bool:
	if attack_launch_s < -1.0e8 or attack_first_due_s < attack_launch_s:
		return false
	return at >= lerpf(attack_launch_s, attack_first_due_s, 0.5) and at <= attack_due_s + maxf(TrackManager.UNOBSERVED_GRACE_S, 0.5 * (attack_due_s - attack_launch_s))


## The most recent sensor position with measured range. The chart can contrast this
## observation with a coasted estimate without consulting the associated unit.
func last_measured_position() -> Vector2:
	if reported or bearing_only or _obs_pos.is_empty():
		return Vector2.INF
	return _obs_pos[-1]


func class_short() -> String:
	match classification:
		Classification.UNKNOWN:
			return "UNK"
		Classification.SURFACE:
			return _domain_short()
	return known_class


func _domain_short() -> String:
	match domain:
		"subsurface":
			return "SUB"
		"air":
			return "AIR"
		"land":
			return "SHORE"
	return "SURF"


## Whether the contact was heard radiating about when it was last held at all: what this side knows
## of its emissions, never a read of the unit's radar switch. An anti-radiation shot needs it.
const EMITTER_MEMORY_S := 120.0


func radiating() -> bool:
	return status != Status.LOST and last_esm_time >= last_seen_time - EMITTER_MEMORY_S


## True when the contact is held on a bearing alone, with no usable range.
func is_bearing_only() -> bool:
	return bearing_only and tma_quality < RANGE_HELD_QUALITY


## Files a bearing as the one the plot stands on. Values only: the sensor pass reuses its report.
func record_bearing(raw: SensorContact, average_deg: float, now: float) -> void:
	var steadied := steadied_bearing(raw.error_axis_deg, average_deg, raw.bearing_accuracy_deg)
	bearing_deg = steadied.x
	bearing_from = raw.bearing_origin
	bearing_time = now
	bearing_by = raw.observer.callsign if raw.observer != null else raw.sensor_name
	bearing_unit_id = raw.observer.id if raw.observer != null else -1
	bearing_accuracy = steadied.y
	bearing_key = raw.bearing_key


## The bearing to show for a look and the running average behind it, and one standard deviation for
## it. The average keeps the line from jumping with every look, but trails a contact that crosses
## quickly: then the look itself is shown. Two deviations always reach the look.
static func steadied_bearing(look_deg: float, average_deg: float, sigma_deg: float) -> Vector2:
	var off := absf(Geo.heading_delta(average_deg, look_deg))
	if off > STEADY_SIGMAS * sigma_deg:
		return Vector2(fposmod(look_deg, 360.0), sigma_deg)
	return Vector2(fposmod(average_deg, 360.0), maxf(sigma_deg, off * 0.5))


func clear_bearing() -> void:
	bearing_deg = -1.0
	bearing_from = Vector2.INF
	bearing_time = -1.0e9
	bearing_by = ""
	bearing_unit_id = -1
	bearing_accuracy = 0.0
	bearing_key = ""


## The bearing the contact is held on, as it was taken. Not valid for a contact held on a measured
## plot, or one with no record of who heard it: nothing may be worked out in its place.
func bearing_observation() -> Dictionary:
	if bearing_only and bearing_deg >= 0.0:
		return {"valid": true, "bearing_deg": bearing_deg, "origin": bearing_from, "time": bearing_time,
			"by": bearing_by, "unit_id": bearing_unit_id, "accuracy_deg": bearing_accuracy}
	var sample := _saved_bearing() if bearing_only else {}
	if sample.is_empty():
		return {"valid": false, "bearing_deg": -1.0, "origin": Vector2.INF, "time": -1.0e9, "by": "", "unit_id": -1, "accuracy_deg": 0.0}
	var listener := _listener_of(String(sample["key"]))
	var steadied := steadied_bearing(float(sample["bearing"]), float(sample.get("smooth", sample["bearing"])), float(sample.get("sigma", 0.0)))
	return {"valid": true, "bearing_deg": steadied.x, "origin": sample["origin"],
		"time": float(sample["time"]), "by": listener.callsign if listener != null else ("Sonobuoy" if String(sample["key"]).begins_with("buoy:") else ""),
		"unit_id": listener.id if listener != null else -1, "accuracy_deg": steadied.y}


## An older save has no bearing_deg. Its history still holds what each listener measured: take the
## newest from the one the line was following, else from where the last bearing was taken.
func _saved_bearing() -> Dictionary:
	for i in range(bearing_history.size() - 1, -1, -1):
		if bearing_holder != "" and bearing_history[i]["key"] == bearing_holder:
			return bearing_history[i]
	for i in range(bearing_history.size() - 1, -1, -1):
		if bearing_origin.is_finite() and bearing_history[i]["origin"] == bearing_origin:
			return bearing_history[i]
	return {}


func _listener_of(key: String) -> Unit:
	for u: Unit in contributors:
		if u != null and key.begins_with("unit:%s:" % TrackManager._unit_key(u)):
			return u
	return null


## The own unit whose bearing the plot is following, wherever it has gone since. Null for a line
## from a buoy, or once that unit has been lost.
func bearing_unit() -> Unit:
	var seen := bearing_observation()
	if not seen["valid"]:
		return null
	for u: Unit in contributors:
		if u != null and u.alive and u.id == int(seen["unit_id"]) and u.callsign == seen["by"]:
			return u
	return null


## What the contact moves like, from what the plot itself holds: its domain once that is known,
## else an aircraft if it has height or more speed than any ship. Empty when nothing says.
## Hostile on evidence or on the commander's word. What a crew needs before it fires unasked; an
## assumption from speed alone is not enough.
func confirmed_hostile() -> bool:
	return identity == "HOSTILE" and assumption != "assumed"


## Whether evidence may still say whose this is: nothing has yet, or only its speed has.
func identity_open() -> bool:
	return not identity_designated and (identity == "UNKNOWN" or assumption == "assumed")


func settle_identity(as_identity: String, evidence: String) -> void:
	identity = as_identity
	identity_evidence = evidence
	assumption = ""


func mover() -> String:
	if domain != "":
		return domain
	if altitude_m > 0.0 or (has_kinematics and speed_kn > FASTEST_SHIP_KN):
		return "air"
	return ""


## How long after it was last held the plot stops counting as current.
func stale_after_s() -> float:
	return STALE_AFTER_AIR_S if mover() == "air" else STALE_AFTER_S


## Whether a weapon that needs a position (anything but a torpedo, or a missile that rides a
## radar's own beam) may be laid on this plot: this side's own sensors are holding it now, and its
## range is measured or soundly worked out. A stale plot is where the contact was, a report from
## outside was never a fire-control solution and a loose estimate is a place to search; a missile
## sent to any of them finds empty sea, or whatever else is there.
## Whether a range worked from bearings is one a captain would shoot on: the crew's solution gives
## it now, not a range carried on after the solution fell apart, and it has stood long enough to be
## seen to settle. A first solution on thin geometry, or one a target's turn has thrown off, lands
## the plot miles short with a small ellipse that says nothing of it, and it is the next few looks
## that show it wandering. A range a measurement gave and the bearings now carry is as good as its
## ellipse says, and a plot that is not on bearings at all is not asked.
func passive_range_credible(now: float) -> bool:
	if not bearing_only:
		return true
	if is_bearing_only():
		return false
	if last_firm_time >= range_time - 1e-6:
		return true
	return now - range_time <= PASSIVE_RANGE_CURRENT_S and now - range_since >= PASSIVE_RANGE_SETTLE_S


func fire_control_quality() -> bool:
	if status != Status.ACTIVE or reported or confirmed_destroyed:
		return false
	return not bearing_only or tma_quality >= FIRE_CONTROL_SOLUTION_QUALITY


## How long the contact is kept after it was last held, and how long a range is trusted once only
## bearings are coming in: two minutes for a jet, ten for a ship, half an hour for a submarine,
## a fixed site or an outside report.
func lost_after_s() -> float:
	if reported:
		return LOST_AFTER_S
	match mover():
		"air":
			return LOST_AFTER_SLOW_AIR_S if has_kinematics and maxf(speed_kn, turning_speed_kn) < SLOW_AIR_KN else LOST_AFTER_FAST_AIR_S
		"subsurface", "land":
			return LOST_AFTER_S
	return LOST_AFTER_SURFACE_S


## How fast the uncertainty grows while the contact is not being ranged, in nm a second.
func error_growth_nm_per_s() -> float:
	var known := speed_kn if has_kinematics else 0.0
	match mover():
		"land":
			return 0.0
		"air":
			# Lost while turning, it may be going any way at its full speed while the plot runs on another.
			if turning_speed_kn > 0.0:
				return Geo.knots_to_nm_per_s(maxf(turning_speed_kn, DRIFT_AIR_KN) + known)
			return Geo.knots_to_nm_per_s(maxf(known, DRIFT_AIR_KN))
		"surface":
			return Geo.knots_to_nm_per_s(maxf(known, DRIFT_SURFACE_KN))
		"subsurface":
			return Geo.knots_to_nm_per_s(maxf(known, DRIFT_SUBSURFACE_KN))
	return ERROR_GROWTH_NM_PER_S


## Classification wording on its own, for panels that already show the track id.
func description() -> String:
	match classification:
		Classification.IDENTIFIED:
			return known_callsign
		Classification.CLASS_KNOWN:
			return known_class
		Classification.SURFACE:
			match domain:
				"subsurface":
					return "SUBSURFACE CONTACT"
				"air":
					return "AIR CONTACT"
				"land":
					return "SHORE INSTALLATION"
			return "SURFACE CONTACT"
	return "UNKNOWN CONTACT"


## Map label: track id plus the shortest useful description.
func label() -> String:
	match classification:
		Classification.IDENTIFIED:
			return known_callsign
		Classification.CLASS_KNOWN:
			return "%s %s" % [id, known_class]
		Classification.SURFACE:
			return "%s %s" % [id, _domain_short()]
	return "%s UNK" % id


## Whether this unit knows about the contact: because it found it, or because someone on the
## network did and this unit is on the network too.
func visible_to(u: Unit) -> bool:
	if u == null or (owner_faction != "" and u.faction != owner_faction):
		return false
	if not networked:
		return contributors.has(u)
	return u.datalink_connected()


func status_short(now: float) -> String:
	match status:
		Status.STALE:
			return "STL %s" % _fmt_age(age_s(now))
		Status.LOST:
			return "LOST"
	return "ACT"


func status_text(now: float) -> String:
	match status:
		Status.STALE:
			return "STALE %s" % _fmt_age(age_s(now))
		Status.LOST:
			return "LOST"
	return "ACTIVE"


static func _fmt_age(s: float) -> String:
	if s < 60.0:
		return "%ds" % int(s)
	return "%dm" % int(s / 60.0)


func class_confidence_text() -> String:
	if classification == Classification.IDENTIFIED:
		return "VISUALLY CONFIRMED"
	if classification >= Classification.CLASS_KNOWN:
		return "PROBABLE CLASS" if class_is_probable else "CLASS CONFIRMED"
	if classification == Classification.SURFACE:
		return "DOMAIN CLASSIFIED"
	return "UNCLASSIFIED"


func solution_text() -> String:
	if reported:
		return "REPORTED DATUM"
	if status == Status.STALE:
		if is_bearing_only():
			return "LAST BEARING"
		return "COASTED ESTIMATE" if has_kinematics else "LAST PLOT"
	if is_bearing_only():
		return "BEARING ONLY"
	return "ESTIMATED FIX" if bearing_only else "MEASURED FIX"

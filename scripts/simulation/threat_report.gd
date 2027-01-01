class_name ThreatReport
extends RefCounted
## One incoming weapon as a side, or one unit out of touch with it, has observed it: what was
## measured, by whom, when, and what follows from that. It is the only thing the displays and the
## defence decisions are given. The round itself stays in WeaponManager; `weapon_id` ties a report
## to it so a later look updates the same report, and nothing outside the simulation follows it.
##
## What each source gives:
##  - radar: a place, a height and, from the second look, a course and speed. Its return tells a
##    ballistic round, a shell and a small anti-air missile from an anti-ship missile, no more.
##  - a lookout: a place, close in.
##  - a torpedo-defence set: a place, inside its own short reach.
##  - an ESM set (the round's own seeker transmitting) and a passive sonar: a bearing, from where
##    the listener was. Two listeners' bearings taken together cross to give a place.
## A type is named only after an ESM set has listened to its seeker for TYPE_DWELL_S, and then as
## probable. Measured places are taken as the set reports them: the stated error is not acted out
## as scatter. A bearing carries a steady error inside the set's accuracy. These, the category and
## the times below are entertainment abstractions, not performance claims.

enum Status { ACTIVE, COASTING, STALE, LOST }

const STATUS_WORDS: Array[String] = ["held", "coasting", "stale", "lost"]
## Seconds a report is carried along its last course after the last look, by category, and seconds
## after which it is dropped altogether. GAMEPLAY_ESTIMATE.
const COAST_S := {"missile": 10.0, "air_missile": 8.0, "ballistic": 20.0, "torpedo": 60.0, "shell": 5.0}
const LOST_S := {"missile": 45.0, "air_missile": 25.0, "ballistic": 60.0, "torpedo": 300.0, "shell": 12.0}
## How fast the error grows unseen, as a share of the round's own speed: it may turn.
const GROWTH_SHARE := 0.25
const TYPE_DWELL_S := 10.0  # GAMEPLAY_ESTIMATE
const FIX_WINDOW_S := 20.0
const LINE_FIX_BASELINE_S := 6.0  # crossed bearings need this long to show a course
const MIN_CROSSING_DEG := 12.0
## Looks closer together than this belong together: the torpedo warning and the sonar watch run in
## different ticks of the same second.
const SAME_LOOK_S := 0.95
## A listener's line is given up for another's after this long without it.
const HOLDER_SILENT_S := 3.0
## A bearing's drift is measured over at least the first of these, and at most the second.
const DRIFT_BASELINE_S := 5.0
const DRIFT_WINDOW_S := 20.0
const MAX_LINES := 4  # bearings crossed in one cycle
const SOURCE_WORDS := {"radar": "radar", "visual": "lookout", "sonar": "sonar", "esm": "ESM", "torpedo_warning": "torpedo warning",
	"crossed": "crossed bearings"}
const CATEGORY_WORDS := {"missile": "missile", "air_missile": "anti-air missile", "ballistic": "ballistic missile", "torpedo": "torpedo", "shell": "gunfire"}

var number := 0  ## the side's number for it, never the round's id, which counts every launch; below zero while only a silent boat has it
var linked_number := 0  ## the rocket's report, for the torpedo it was seen to drop
var faction := ""
var picture := ""  ## the picture that holds it (ThreatManager.picture_key)
var holder: Unit  ## the unit out of touch whose own report this is, or null on the shared picture
var weapon_id := -1  ## association only; -1 for a rocket that has dropped its torpedo unseen
var ended_round := -1  ## the round that rocket was, for the interceptors still going for it
var found_again := false  ## dropped by the side once, and since seen again
var status := Status.ACTIVE
var first_seen_s := 0.0
var last_seen_s := 0.0
var looks := 0  ## cycles in which it was observed
## Who made the look it now rests on, and with what.
var source := ""
var observer: Unit
var observer_name := ""
var category := "missile"
var type_name := ""  ## probable type, from its seeker; empty until earned
var heard_s := 0.0  ## seconds an ESM set has listened to its seeker
## "radar" once its seeker, or the radar lighting its target up, has been heard; "quiet" when a set
## close enough to hear one hears nothing; empty when nobody was placed to say.
var seeker_cue := ""
var close := false  ## a bearing whose strength says the round is close
## The last place, and when it was measured. fix_s below zero: never placed.
var fix_s := -1.0
var position := Vector2.ZERO
var error_nm := 0.0
var altitude_m := -1.0  ## -1 not measured
var has_kinematics := false
var course_deg := 0.0
var speed_kn := 0.0
## The last bearing, who took it and from where.
var bearing_s := -1.0
var bearing_deg := 0.0
var bearing_origin := Vector2.ZERO
var bearing_accuracy_deg := 0.0
var bearing_by := ""
var _bearing_unit_id := -1
## Every listener's own line, for judging whom the round is coming at: unit id -> [first heard,
## bearing then, last heard, bearing now, whether it was loud].
var listeners: Dictionary = {}
var turn_deg_s := 0.0  ## how fast its measured course is swinging
var _earlier_course := -1.0  # the course held before this moment's looks, -1 for none
var _fixes: Array = []  # [time, position, crossed] within FIX_WINDOW_S
var _lines: Array = []  # this cycle's bearings: [origin, bearing, accuracy]
var _cycle_s := -1.0
var _measured_s := -1.0e9
var _cycle_rank := 0
var _cycle_heard := false
var _heard_at_s := -1.0e9


## A look that measured everything a good radar does, course and speed included. What
## ThreatManager.mark_detected files when the caller names no source.
static func exact_measurement(w: Weapon) -> Dictionary:
	return {"source": "radar", "position": w.position, "error_nm": 0.1, "altitude_m": w.flight_altitude_m(), "course_deg": w.heading_deg,
		"speed_kn": w.spec.speed_kn, "cue": {"radar": "radar", "infrared": "quiet"}.get(w.spec.seeker_band(), "")}


## A free-standing report of a round from one such look, for a decision taken on no picture.
static func exact(w: Weapon, now := 0.0) -> ThreatReport:
	var r := ThreatReport.new()
	r.weapon_id = w.id
	r.category = category_of(w.spec)
	r.first_seen_s = now
	r.observe(exact_measurement(w), null, now)
	return r


## The broad kind any set can tell from how the thing moves and sounds.
static func category_of(spec: WeaponSpec) -> String:
	if spec.is_torpedo():
		return "torpedo"
	if spec.is_gun():
		return "shell"
	if spec.type in ["sam", "aam"]:
		return "air_missile"
	return "ballistic" if spec.profile == "ballistic" else "missile"


## Files one look. `m`: source, then position, error_nm, altitude_m, and course_deg and speed_kn when
## the set gives them outright; or bearing_deg, origin, accuracy_deg and close. Either may carry
## heard (its seeker was heard), type_name (what that seeker belongs to) and cue. In one cycle the
## best look stands: a measured place over crossed bearings over a bearing.
func observe(m: Dictionary, by: Unit, now: float) -> void:
	if not _same_time(_cycle_s, now) or status != Status.ACTIVE:
		if now - last_seen_s > coast_s():
			_fixes.clear()
			has_kinematics = false
			turn_deg_s = 0.0
		_cycle_s = now
		_cycle_rank = 0
		_cycle_heard = false
		_lines.clear()
		close = false
		looks += 1
	last_seen_s = now
	status = Status.ACTIVE
	if bool(m.get("heard", false)) and not _cycle_heard:
		_cycle_heard = true
		if now - _heard_at_s <= 2.0:
			heard_s += minf(now - _heard_at_s, 1.0)
		_heard_at_s = now
		if heard_s >= TYPE_DWELL_S and type_name == "":
			type_name = str(m.get("type_name", ""))
	var cue := str(m.get("cue", ""))
	if cue != "" and seeker_cue != "radar":
		seeker_cue = cue
	if m.has("position"):
		var error := float(m["error_nm"])
		if _cycle_rank == 3 and error > error_nm:
			return
		_cycle_rank = 3
		_measured_s = now
		_place(m["position"], error, now, false)
		if float(m.get("altitude_m", -1.0)) >= 0.0:
			altitude_m = m["altitude_m"]
		if m.has("course_deg"):
			has_kinematics = true
			course_deg = m["course_deg"]
			speed_kn = m["speed_kn"]
		_credit(m, by)
		return
	_hear(m, by, now)


func _hear(m: Dictionary, by: Unit, now: float) -> void:
	var loud := bool(m.get("close", false))
	close = close or loud
	var unit_id := by.id if by != null else -1
	var mine: Array = listeners.get(unit_id, [])
	if mine.is_empty() or now - float(mine[2]) > HOLDER_SILENT_S:
		listeners[unit_id] = [now, m["bearing_deg"], now, m["bearing_deg"], loud]
	else:
		if now - float(mine[0]) > DRIFT_WINDOW_S:
			# The start moves up to half a window back, along the line between the two looks held, so
			# the drift is never unknown while she goes on listening.
			var from := now - DRIFT_WINDOW_S * 0.5
			var share := clampf((from - float(mine[0])) / (float(mine[2]) - float(mine[0])), 0.0, 1.0)
			mine[1] = fposmod(float(mine[1]) + Geo.heading_delta(mine[1], mine[3]) * share, 360.0)
			mine[0] = from
		mine[2] = now
		mine[3] = m["bearing_deg"]
		mine[4] = loud
	var measured := now - _measured_s < SAME_LOOK_S
	# One listener's line is shown while it keeps coming: taking each in turn would swing it about.
	if bearing_s < 0.0 or unit_id == _bearing_unit_id or now - bearing_s > HOLDER_SILENT_S:
		_bearing_unit_id = unit_id
		bearing_s = now
		bearing_deg = m["bearing_deg"]
		bearing_origin = m["origin"]
		bearing_accuracy_deg = m["accuracy_deg"]
		bearing_by = by.callsign if by != null else ""
		if _cycle_rank < 2 and not measured:
			_credit(m, by)
	_cycle_rank = maxi(_cycle_rank, 1)
	if not measured and _lines.size() < MAX_LINES:
		for line: Array in _lines:
			_cross(line, [m["origin"], m["bearing_deg"], m["accuracy_deg"]], now)
		_lines.append([m["origin"], m["bearing_deg"], m["accuracy_deg"]])


## Two looks at the one time. Clock times grow, so a tolerance in seconds, not a relative one.
static func _same_time(a: float, b: float) -> bool:
	return absf(a - b) < 0.01


## How fast one listener's bearing has been moving, in degrees a second; INF until it has been heard
## long enough to tell.
func drift_deg_s(unit_id: int) -> float:
	var mine: Array = listeners.get(unit_id, [])
	if mine.is_empty() or float(mine[2]) - float(mine[0]) < DRIFT_BASELINE_S:
		return INF
	return absf(Geo.heading_delta(mine[1], mine[3])) / (float(mine[2]) - float(mine[0]))


func _credit(m: Dictionary, by: Unit) -> void:
	source = m["source"]
	observer = by
	observer_name = by.callsign if by != null else ""


func _place(at: Vector2, error: float, now: float, crossed: bool) -> void:
	if not _fixes.is_empty() and _same_time(_fixes[-1][0], now):
		_fixes.pop_back()
	else:
		# Kept for every look at this moment: a second ship's must not be compared with the first's.
		_earlier_course = course_deg if has_kinematics else -1.0
	while not _fixes.is_empty() and now - float(_fixes[0][0]) > FIX_WINDOW_S:
		_fixes.pop_front()
	# Crossed bearings scatter, so they need a baseline; two measured places a look apart do not.
	var from: Array = []
	for fix: Array in _fixes:
		if bool(fix[2]) == crossed:
			from = fix
			if crossed:
				break
	if not from.is_empty() and (not crossed or now - float(from[0]) >= LINE_FIX_BASELINE_S):
		var step: Vector2 = at - from[1]
		var dt := now - float(from[0])
		speed_kn = step.length() / dt * 3600.0
		if step.length() > 1e-6:
			var course := Geo.vector_to_heading(step)
			turn_deg_s = Geo.heading_delta(_earlier_course, course) / dt if _earlier_course >= 0.0 else 0.0
			course_deg = course
		has_kinematics = true
	_fixes.append([now, at, crossed])
	fix_s = now
	position = at
	error_nm = error


func _cross(a: Array, b: Array, now: float) -> void:
	var da := Geo.heading_to_vector(a[1])
	var db := Geo.heading_to_vector(b[1])
	var sine := da.cross(db)
	if absf(sine) < sin(deg_to_rad(MIN_CROSSING_DEG)):
		return
	var between: Vector2 = (b[0] as Vector2) - (a[0] as Vector2)
	var along_a := between.cross(db) / sine
	var along_b := between.cross(da) / sine
	if along_a <= 0.0 or along_b <= 0.0:
		return
	var error := (along_a * deg_to_rad(float(a[2])) + along_b * deg_to_rad(float(b[2]))) / absf(sine)
	if _cycle_rank == 2 and error >= error_nm:
		return
	_cycle_rank = 2
	source = "crossed"
	_place((a[0] as Vector2) + da * along_a, error, now, true)


func coast_s() -> float:
	return float(COAST_S.get(category, 10.0))


func lost_s() -> float:
	return float(LOST_S.get(category, 45.0))


func age_s(now: float) -> float:
	return maxf(now - last_seen_s, 0.0)


## What the report is worth at `now` once nobody has looked at it this cycle.
func status_unseen(now: float) -> Status:
	var age := age_s(now)
	if age > lost_s():
		return Status.LOST
	return Status.STALE if age > coast_s() else Status.COASTING


func active() -> bool:
	return status == Status.ACTIVE


## Whether the look it rests on now measured a place, so that something can be fired at it.
func placed_now() -> bool:
	return active() and fix_s >= 0.0 and last_seen_s - fix_s < SAME_LOOK_S


## Whether somebody was looking at the round itself, and so would see it end.
func watched() -> bool:
	return active() and last_seen_s - _measured_s < SAME_LOOK_S


## Whether one of the side's interceptors is going for what this report is of.
func chased_by(w: Weapon) -> bool:
	if w.intercept_target == null or w.spec.is_torpedo() != (category == "torpedo"):
		return false
	return w.intercept_target.id == (weapon_id if weapon_id >= 0 else ended_round)


func copy() -> ThreatReport:
	var other := ThreatReport.new()
	for property: Dictionary in get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = get(property["name"])
			other.set(property["name"], value.duplicate(true) if value is Array or value is Dictionary else value)
	return other


## Takes in what another report of the same round adds: the later place, the later bearing, and
## whatever only it had learnt. Neither is thrown away for the other.
func absorb(r: ThreatReport) -> void:
	if r.fix_s > fix_s:
		for field: String in ["fix_s", "position", "error_nm", "has_kinematics", "course_deg", "speed_kn", "turn_deg_s", "_earlier_course", "_measured_s"]:
			set(field, r.get(field))
		_fixes = r._fixes.duplicate(true)
		if r.altitude_m >= 0.0:
			altitude_m = r.altitude_m
	if r.bearing_s > bearing_s:
		for field: String in ["bearing_s", "bearing_deg", "bearing_origin", "bearing_accuracy_deg", "bearing_by", "_bearing_unit_id"]:
			set(field, r.get(field))
	listeners.merge(r.listeners)
	first_seen_s = minf(first_seen_s, r.first_seen_s)
	heard_s = maxf(heard_s, r.heard_s)
	looks = maxi(looks, r.looks)
	if type_name == "":
		type_name = r.type_name
	if seeker_cue != "radar" and r.seeker_cue != "":
		seeker_cue = r.seeker_cue
	if r.last_seen_s > last_seen_s:
		last_seen_s = r.last_seen_s
		status = r.status
		source = r.source
		observer = r.observer
		observer_name = r.observer_name


## Whether there is a place worth plotting: measured, and not so long ago that only a bearing is left.
func has_place() -> bool:
	return fix_s >= 0.0 and last_seen_s - fix_s <= coast_s()


func velocity() -> Vector2:
	return Geo.heading_to_vector(course_deg) * Geo.knots_to_nm_per_s(speed_kn) if has_kinematics else Vector2.ZERO


## The held place carried along the held course, for no longer than the coasting time.
func position_at(now: float) -> Vector2:
	return position + velocity() * clampf(now - fix_s, 0.0, coast_s())


func error_at(now: float) -> float:
	var unseen := maxf(now - fix_s - 1.0, 0.0)
	return error_nm + unseen * GROWTH_SHARE * Geo.knots_to_nm_per_s(speed_kn if has_kinematics else 600.0)


## Direction of the round from `at`: from its held place when it has one, else the bearing as it was
## taken, which is another listener's and is not re-measured from here. NAN with neither.
func bearing_from(at: Vector2, now: float) -> float:
	if has_place():
		return Geo.bearing_deg(at, position_at(now))
	return bearing_deg if bearing_s >= 0.0 else NAN


## Direction of the round from one of the side's own units: as bearing_from, but on a bearing alone her
## own line before anybody else's. Two ships with a torpedo between them hear it on opposite bearings.
func bearing_for(u: Unit, now: float) -> float:
	var line: Array = listeners.get(u.id, [])
	if not has_place() and not line.is_empty() and last_seen_s - float(line[2]) <= HOLDER_SILENT_S:
		return line[3]
	return bearing_from(u.position, now)


## Seconds until it could arrive at a point: [soonest, likely, latest], or [] without a place and speed.
func arrival_s(at: Vector2, now: float) -> Array[float]:
	if not has_place() or not has_kinematics or speed_kn <= 1.0:
		return []
	var v := Geo.knots_to_nm_per_s(speed_kn)
	var d := position_at(now).distance_to(at)
	var error := error_at(now)
	return [maxf(d - error, 0.0) / v, d / v, (d + error) / v]


func likely_arrival_s(at: Vector2, now: float) -> float:
	var arrival := arrival_s(at, now)
	return arrival[1] if not arrival.is_empty() else INF


## The number as it is shown. A boat just back in touch has not had hers numbered yet.
func tag() -> String:
	return "#%d" % number if number > 0 else "#new"


## How sure the kind is: a type heard, a kind seen more than once, or a first look.
func confidence() -> String:
	if type_name != "":
		return "probable"
	return "confirmed" if source in ["visual", "torpedo_warning"] or looks >= 3 else "first look"


## "Missile", "Torpedo", "Probable Kh-35". The same words on every surface.
func label() -> String:
	return "Probable %s" % type_name if type_name != "" else str(CATEGORY_WORDS.get(category, "weapon")).capitalize()


func source_text() -> String:
	var word := str(SOURCE_WORDS.get(source, source))
	return "%s, %s" % [word, observer_name] if observer_name != "" and source != "crossed" else word


## The kind of target an interceptor has to be built for.
func target_class() -> String:
	return "missile" if category == "air_missile" else category


## A fast high round whose seeker nobody hears, coming at someone transmitting, is what an
## anti-radiation missile looks like. It is a suspicion: other high fast missiles look the same
## until their seekers come on.
func may_be_anti_radiation() -> bool:
	return category == "missile" and altitude_m >= 3000.0 and has_kinematics and speed_kn >= 1000.0 and seeker_cue != "radar"

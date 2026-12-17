class_name MissionObjective
extends RefCounted
## One scenario condition, built from scenario JSON. An objective is a predicate that becomes
## true and stays true. The scenario lists them under `victory` and `loss`, so the same predicate
## means opposite things depending on which list it sits in: RED reaching the Atlantic is a loss
## for a NATO picket, while BLUE reaching a rendezvous is a victory for an escort.
##
## The same predicates are the triggers of an operation's events (OperationDirector), which adds a
## few that only make sense there: what a side's own plot holds, what a base has ready to fly,
## whether a ship has been hit or is radiating, and any or all of several. The referee evaluates
## them at truth; what an event then does with the answer is what has to respect the fog.

enum Kind { FORCE_DESTROYED, UNIT_LOST, ALL_UNITS_LOST, REACH_AREA, TIME_ELAPSED, UNKNOWN, AIRCRAFT_RECOVERED, HOLD_AREA, TRACK_HELD, AIRCRAFT_READY, UNIT_DAMAGED, EMITTING, ANY, ALL, TRAINING_TASK, SUPPLIES_DELIVERED, PEOPLE_RESCUED, PEOPLE_EVACUATED }

const KIND_NAMES := {
	"force_destroyed": Kind.FORCE_DESTROYED,
	"unit_lost": Kind.UNIT_LOST,
	"all_units_lost": Kind.ALL_UNITS_LOST,
	"reach_area": Kind.REACH_AREA,
	"time_elapsed": Kind.TIME_ELAPSED,
	"aircraft_recovered": Kind.AIRCRAFT_RECOVERED,
	"hold_area": Kind.HOLD_AREA,
	"track_held": Kind.TRACK_HELD,
	"aircraft_ready": Kind.AIRCRAFT_READY,
	"unit_damaged": Kind.UNIT_DAMAGED,
	"emitting": Kind.EMITTING,
	"any": Kind.ANY,
	"all": Kind.ALL,
	"training_task": Kind.TRAINING_TASK,
	"supplies_delivered": Kind.SUPPLIES_DELIVERED,
	"people_rescued": Kind.PEOPLE_RESCUED,
	"people_evacuated": Kind.PEOPLE_EVACUATED,
}
## How well a side's plot must know a contact for TRACK_HELD: Track.Classification by name.
const CLASSIFICATION_NAMES := {"UNKNOWN": 0, "SURFACE": 1, "CLASS_KNOWN": 2, "IDENTIFIED": 3}
## What a saved engagement keeps of an objective's progress; the rest is rebuilt from its dict.
const PROGRESS_FIELDS := ["complete", "unlocked", "held_since", "held_seconds", "contested", "practice_state", "recovery_baseline"]
const TRAINING_TASKS := ["manual_defence", "manual_intercept", "defence_resolved", "dip_listen", "passive_datum", "active_fix", "authorize_attack", "recover_array"]

var id := ""
var kind: Kind = Kind.UNKNOWN
var text := ""
var chart_label := ""
var faction := ""
## Optional responsibility filter on UNIT_LOST. Empty retains the original any-cause behavior.
## Damage preserves the firing faction through a later fire/flooding loss.
var caused_by := ""
var callsigns := PackedStringArray()
var center := Vector2.ZERO
var radius_nm := 15.0
var count := 1
var max_alive := 0
var seconds := 0.0
## An optional survival clock. Its origin is held_since, already part of saved progress.
var from_contact := false
var complete := false
var facility := ""  # optional airfield or deck filter for aviation training
var after := PackedStringArray()
var unlocked := true
var held_since := -1.0
var held_seconds := 0.0
## A research station is a timed, uncontested hold by a named scientific
## craft, at one of the depths offered on the orders panel.
const SAMPLE_DEPTHS := [60, 200]
const SAMPLE_TOLERANCE_M := 3.0
var sample_depth_m := 0
## A contested circle banks earned time. Losing the circle clears that bank.
var opposed_by := ""
var advantage := 1
var contested := false
var phase_only := false  # enables later tasks but cannot itself end an any-mode mission
## A bonus task: credited by the assessment when done, never needed to win, never blocks a win.
var optional := false
## TRACK_HELD: whose plot (`faction`) must hold the named units, and how well. A stale track does
## not count unless allowed, and neither does a contact report nobody has seen for themselves.
var min_classification := 0
var allow_stale := false
var include_reports := false
## TRACK_HELD with a `center_nm`: the plot must also put the contact inside the area, where the
## side's own track says it is. A side reacting to an enemy's progress reacts to what it can see.
var plotted_in_area := false
## UNIT_DAMAGED: a named unit below this share of its health, or lost.
var health_below := 1.0
## AIRCRAFT_READY: the airframe type at the named bases, by catalogue id or part of one.
var platform := ""
## ANY and ALL: the predicates combined.
var children: Array[MissionObjective] = []
## Deliberate training tasks are assessed by CommandTraining from accepted orders and observed
## outcomes. Their progress is saved with the objective, so loading cannot award or erase credit.
var practice := ""
var practice_state: Dictionary = {}
## AIRCRAFT_RECOVERED behind `after`: each aircraft's matching landings when the task unlocked, by
## callsign. Only a landing made after the prerequisites counts; empty for an ungated task.
var recovery_baseline: Dictionary = {}


## Radius of a reach or hold area that names none. The scenario editor shows the same.
const DEFAULT_AREA_RADIUS_NM := 15.0


static func from_dict(d: Dictionary) -> MissionObjective:
	var o := MissionObjective.new()
	o.id = d.get("id", "")
	o.kind = KIND_NAMES.get(d.get("type", ""), Kind.UNKNOWN)
	if o.kind == Kind.UNKNOWN:
		push_error("MissionObjective: unknown type '%s'" % d.get("type", ""))
	o.text = d.get("text", "")
	o.chart_label = str(d.get("chart_label", "")).strip_edges()
	o.faction = d.get("faction", "")
	o.caused_by = str(d.get("caused_by", ""))
	for c in d.get("callsigns", []):
		o.callsigns.append(str(c))
	var c: Array = d.get("center_nm", [0, 0])
	o.center = Vector2(c[0], c[1])
	o.radius_nm = float(d.get("radius_nm", DEFAULT_AREA_RADIUS_NM))
	o.count = int(d.get("count", 1))
	o.max_alive = int(d.get("max_alive", 0))
	o.seconds = float(d.get("seconds", 0.0))
	o.from_contact = o.kind == Kind.TIME_ELAPSED and bool(d.get("from_contact", false))
	if o.kind == Kind.HOLD_AREA:
		o.sample_depth_m = int(d.get("sample_depth_m", 0))
		o.opposed_by = str(d.get("opposed_by", ""))
		o.advantage = int(d.get("advantage", 1))
	o.facility = str(d.get("facility", ""))
	for prerequisite in d.get("after", []):
		o.after.append(str(prerequisite))
	o.unlocked = o.after.is_empty()
	o.phase_only = bool(d.get("phase_only", false))
	o.optional = bool(d.get("optional", false))
	o.min_classification = int(CLASSIFICATION_NAMES.get(str(d.get("min_classification", "UNKNOWN")), 0))
	o.allow_stale = bool(d.get("allow_stale", false))
	o.include_reports = bool(d.get("include_reports", false))
	o.plotted_in_area = o.kind == Kind.TRACK_HELD and d.has("center_nm")
	o.health_below = float(d.get("health_below", 1.0))
	o.platform = str(d.get("platform", ""))
	o.practice = str(d.get("practice", ""))
	for child in d.get("of", []):
		if typeof(child) == TYPE_DICTIONARY:
			o.children.append(from_dict(child))
	return o


## Why this objective or trigger cannot be built as written, or "". The authoring checks use it
## without raising engine errors, so a bad mission is refused rather than half run.
static func problem(d: Variant) -> String:
	if typeof(d) != TYPE_DICTIONARY:
		return "a condition must be an object"
	for key: String in ["id", "type", "text", "faction", "facility", "caused_by"]:
		if d.has(key) and not d[key] is String:
			return "Objective %s must be text" % key
	for key: String in ["phase_only", "optional", "include_reports", "allow_stale"]:
		if d.has(key) and not d[key] is bool:
			return "Objective %s must be true or false" % key
	for key: String in ["callsigns", "after"]:
		if not d.get(key, []) is Array:
			return "Objective %s must be an array" % key
		for label in d.get(key, []):
			if not label is String:
				return "Objective %s entries must be text" % key
	for key: String in ["seconds", "radius_nm", "count", "max_alive", "health_below"]:
		if d.has(key) and (not _number(d[key]) or float(d[key]) < 0.0):
			return "Objective %s needs a non-negative finite number" % key
	if d.has("center_nm"):
		var center: Variant = d.center_nm
		if not center is Array or center.size() != 2 or not _number(center[0]) or not _number(center[1]):
			return "An objective center needs two finite numbers"
	var kind: Kind = KIND_NAMES.get(str(d.get("type", "")), Kind.UNKNOWN)
	if kind == Kind.UNKNOWN:
		return "unknown condition type '%s'" % d.get("type", "")
	var station_error := station_problem(d)
	if station_error != "":
		return station_error
	if kind == Kind.PEOPLE_EVACUATED:
		var group := float(d.get("count", 1))
		if group < 1 or floorf(group) != group:
			return "Evacuations need a positive whole number of people"
		if d.get("callsigns", []).is_empty() and str(d.get("faction", "")).is_empty():
			return "Evacuations need a departure field or faction"
	if kind == Kind.PEOPLE_RESCUED:
		var people := float(d.get("count", 1))
		if people < 1 or floorf(people) != people:
			return "Rescues need a positive whole number of people"
		if d.get("callsigns", []).is_empty() and str(d.get("faction", "")).is_empty():
			return "Rescues need a ship or faction"
	if kind == Kind.SUPPLIES_DELIVERED:
		var crates := float(d.get("count", 1))
		if crates < 1 or floorf(crates) != crates:
			return "Deliveries need a positive whole number of crates"
		if d.get("callsigns", []).is_empty() and str(d.get("faction", "")).is_empty():
			return "Deliveries need a receiving base or faction"
	if kind == Kind.TRAINING_TASK and str(d.get("practice", "")) not in TRAINING_TASKS:
		return "unknown training task '%s'" % d.get("practice", "")
	if kind in [Kind.ANY, Kind.ALL] or d.has("of"):
		if typeof(d.get("of", [])) != TYPE_ARRAY or (d.get("of", []) as Array).is_empty():
			return "'%s' needs a list of conditions under 'of'" % d["type"]
		for child in d["of"]:
			var why := problem(child)
			if why != "":
				return why
			# Only the manager opens tasks, and it sees the top level alone: a part with
			# its own prerequisite would stay closed and the combined task could never finish.
			if not (child.get("after", []) as Array).is_empty():
				return "A part of '%s' cannot have its own 'after'; put the prerequisite on the combined task" % d["type"]
	if d.has("min_classification") and not CLASSIFICATION_NAMES.has(str(d["min_classification"])):
		return "unknown classification '%s'" % d["min_classification"]
	if kind in [Kind.TRACK_HELD, Kind.AIRCRAFT_READY, Kind.UNIT_DAMAGED, Kind.EMITTING] and (d.get("callsigns", []) as Array).is_empty():
		return "'%s' needs named units" % d["type"]
	if kind == Kind.TRACK_HELD and str(d.get("faction", "")) == "":
		return "'track_held' needs the faction whose plot is asked"
	return ""


static func _number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))


static func research_craft(spec: PlatformSpec) -> bool:
	return spec != null and spec.category in ["research submersible", "research submarine"]


static func sample_depth(value: Variant) -> bool:
	if _number(value):
		for depth: int in SAMPLE_DEPTHS:
			if float(value) == depth:
				return true
	return false


## Shared by the workshop, event conditions and revisions to existing tasks.
static func station_problem(d: Dictionary) -> String:
	if typeof(d.get("type", "")) != TYPE_STRING:
		return "Objective type must be a name"
	if d.has("from_contact"):
		if typeof(d.from_contact) != TYPE_BOOL or d.get("type", "") != "time_elapsed":
			return "Only a timer can specify from_contact as true or false"
		if d.from_contact and str(d.get("faction", "")).is_empty():
			return "A contact timer needs the side whose plot starts the clock"
	if d.get("type", "") != "hold_area":
		for field in ["opposed_by", "advantage", "sample_depth_m"]:
			if d.has(field):
				return "Only a hold area can specify %s" % field
		return ""
	if d.has("sample_depth_m"):
		if not sample_depth(d.sample_depth_m):
			return "A water sample must specify 60 or 200 metres"
		if d.has("opposed_by") or d.has("advantage"):
			return "A sampling station cannot be contested"
		if not d.get("callsigns") is Array or d.callsigns.size() != 1 or not d.callsigns[0] is String \
				or d.callsigns[0].strip_edges().is_empty() or not _number(d.get("count", 1)) or d.get("count", 1) != 1:
			return "A sampling station needs one named research craft"
		if not _number(d.get("seconds")) or float(d.seconds) <= 0.0:
			return "A sampling station needs a positive duration"
		if not d.has("center_nm") or not _number(d.get("radius_nm", DEFAULT_AREA_RADIUS_NM)) or float(d.get("radius_nm", DEFAULT_AREA_RADIUS_NM)) <= 0:
			return "A sampling station needs a location and positive radius"
	if d.has("opposed_by"):
		if d.opposed_by not in ["BLUE", "RED"] or d.get("faction", "") not in ["", "BLUE", "RED"] or d.opposed_by == d.get("faction", ""):
			return "Objective opposed_by must name the other side, BLUE or RED"
	if d.has("advantage"):
		var margin: Variant = d.advantage
		if not d.has("opposed_by"):
			return "Objective advantage needs an opposed_by side"
		if typeof(margin) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(margin)) or int(margin) < 1 or float(margin) != float(int(margin)):
			return "Objective advantage must be a positive whole number"
	return ""


## Every unit callsign a condition names, through any and all, for the authoring checks.
static func named_units(d: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for c in d.get("callsigns", []):
		out.append(str(c))
	for child in d.get("of", []):
		if typeof(child) == TYPE_DICTIONARY:
			out.append_array(named_units(child))
	return out


## Progress as plain data, including the parts of a combined condition.
func progress_state() -> Dictionary:
	var d := {}
	for name: String in PROGRESS_FIELDS:
		var value: Variant = get(name)
		d[name] = value.duplicate(true) if value is Dictionary or value is Array else value
	if not children.is_empty():
		var parts := []
		for c in children:
			parts.append(c.progress_state())
		d["children"] = parts
	return d


func restore_progress(d: Dictionary) -> void:
	for name: String in PROGRESS_FIELDS:
		if d.has(name):
			var value: Variant = d[name]
			set(name, value.duplicate(true) if value is Dictionary or value is Array else value)
	var parts: Array = d.get("children", [])
	for i in mini(parts.size(), children.size()):
		children[i].restore_progress(parts[i])


## Latches once true: a sunk ship does not come back, and a rendezvous once made is made. The
## track manager is needed only to ask what a side's plot holds.
func evaluate(um: UnitManager, now: float, tm: TrackManager = null) -> bool:
	if complete:
		return true
	if not unlocked:
		return false
	complete = _test(um, now, tm)
	return complete


func _test(um: UnitManager, now: float, tm: TrackManager = null) -> bool:
	match kind:
		Kind.FORCE_DESTROYED:
			# Referee needs a threshold, not a roster. Stop when even
			# one more unit than the goal is known to be in play.
			var remaining := max_alive
			for u: Unit in um.units:
				if u.faction == faction and u.is_engageable():
					remaining -= 1
					if remaining < 0:
						return false
			return remaining >= 0
		Kind.UNIT_LOST:
			for name in callsigns:
				var u := _find(um, name)
				if u != null and _lost(u) and (caused_by == "" or u.last_attacker == caused_by):
					return true
			return false
		Kind.ALL_UNITS_LOST:
			for name in callsigns:
				var u := _find(um, name)
				if u == null or not _lost(u):
					return false
			return not callsigns.is_empty()
		Kind.REACH_AREA:
			var n := 0
			for u in _scope(um):
				# A whole-force count means ships and flying aircraft, not airframes riding in a
				# hangar that happens to be inside the box.
				var present: bool = u.alive if not callsigns.is_empty() else u.is_engageable()
				if present and u.position.distance_to(center) <= radius_nm:
					n += 1
			return n >= count
		Kind.TIME_ELAPSED:
			if from_contact and held_since < 0 and tm != null:
				for t: Track in tm.get_tracks(faction):
					if t.status == Track.Status.ACTIVE and not t.reported and not t.is_bearing_only() and t.domain == "surface" and t.identity == "HOSTILE":
						held_since = now
						break
			return now >= deadline()
		Kind.HOLD_AREA:
			return _hold_area(um, now)
		Kind.SUPPLIES_DELIVERED, Kind.PEOPLE_RESCUED, Kind.PEOPLE_EVACUATED:
			return _transport_count(um) >= maxi(count, 1)
		Kind.AIRCRAFT_RECOVERED:
			return _recovered_count(um) >= maxi(count, 1)
		Kind.TRACK_HELD:
			return _held_count(um, tm) >= maxi(count, 1)
		Kind.AIRCRAFT_READY:
			return _ready_count(um) >= maxi(count, 1)
		Kind.UNIT_DAMAGED:
			for name in callsigns:
				var u := _find(um, name)
				if u != null and (_lost(u) or Damage.health_fraction(u) < health_below):
					return true
			return false
		Kind.EMITTING:
			for name in callsigns:
				var u := _find(um, name)
				if u != null and u.alive and u.radar_emitting():
					return true
			return false
		Kind.ANY:
			# Every part is asked every time, so a hold inside an "any" keeps its own clock.
			var any_done := false
			for c in children:
				if c.evaluate(um, now, tm):
					any_done = true
			return any_done
		Kind.ALL:
			var all_done := not children.is_empty()
			for c in children:
				if not c.evaluate(um, now, tm):
					all_done = false
			return all_done
	return false


func deadline() -> float:
	if not from_contact:
		return seconds
	return INF if held_since < 0.0 else held_since + seconds


func reset_hold() -> void:
	contested = false
	held_since = -1.0
	held_seconds = 0.0


func _in_contest(u: Unit) -> bool:
	return u.alive and not u.departed and (u.spec.domain == "surface" or u.in_flight()) and u.position.distance_to(center) <= radius_nm


func _hold_area(um: UnitManager, now: float) -> bool:
	var own := 0
	for u in _scope(um):
		if opposed_by.is_empty():
			if sample_depth_m > 0 and (not research_craft(u.spec) or absf(u.depth_m - sample_depth_m) > SAMPLE_TOLERANCE_M):
				continue
			if u.is_engageable() and u.position.distance_to(center) <= radius_nm:
				own += 1
		elif u.faction != opposed_by and u.faction in ["BLUE", "RED"] and _in_contest(u):
			own += 1
	if own < maxi(1, count):
		reset_hold()
		return false
	if not opposed_by.is_empty():
		# Only the referee compares the two sides. The UI gets no roster or tally.
		var margin := own
		for u in um.units:
			if u.faction == opposed_by and _in_contest(u):
				margin -= 1
		if margin < 0:
			reset_hold()
			return false
		if margin < advantage:
			contested = true
			held_since = -1.0
			return false
	contested = false
	if held_since < 0.0:
		# A fresh hold has no bank. A resumed hold excludes all time spent contested.
		held_since = now - held_seconds
	held_seconds = maxf(now - held_since, 0.0)
	return held_seconds >= seconds


## Named units this side's own plot holds well enough (and, given an area, puts inside it). The
## plot is the faction's networked one, the picture its commander would be acting on.
func _held_count(um: UnitManager, tm: TrackManager) -> int:
	if tm == null:
		return 0
	var held := 0
	for name in callsigns:
		var u := _find(um, name)
		if u == null:
			continue
		var t := tm.find_track(faction, u)
		if t == null or t.status == Track.Status.LOST:
			continue
		if t.status == Track.Status.STALE and not allow_stale:
			continue
		if t.reported and not include_reports:
			continue
		if plotted_in_area and t.position.distance_to(center) > radius_nm:
			continue
		if int(t.classification) >= min_classification:
			held += 1
	return held


## Airframes of the type at the named bases that could be sent now or are already up.
func _ready_count(um: UnitManager) -> int:
	var n := 0
	for name in callsigns:
		var host := _find(um, name)
		if host == null or not host.alive:
			continue
		for a: Unit in host.embarked:
			if a.alive and (platform == "" or a.spec.id.contains(platform)) and (a.ready_to_launch() or a.in_flight()):
				n += 1
	return n


## Short status line for the objectives panel.
func progress(um: UnitManager, now: float) -> String:
	if complete:
		return "done"
	if not unlocked:
		return "awaiting previous task"
	match kind:
		Kind.FORCE_DESTROYED:
			var remaining := um.get_engageable_units(faction).size()
			return "%d remaining · goal %d or fewer" % [remaining, max_alive] if max_alive > 0 else "%d remaining" % remaining
		Kind.ALL_UNITS_LOST:
			var afloat := 0
			for name in callsigns:
				var u := _find(um, name)
				if u != null and u.alive:
					afloat += 1
			return "%d of %d still up" % [afloat, callsigns.size()]
		Kind.UNIT_LOST:
			if caused_by != "":
				return "no attributed losses"
			var lines := PackedStringArray()
			for name in callsigns:
				var u := _find(um, name)
				if u != null:
					lines.append("%s %.0f%%" % [name, Damage.health_fraction(u) * 100.0])
			return ", ".join(lines)
		Kind.REACH_AREA:
			var best := INF
			for u in _scope(um):
				if u.alive:
					best = minf(best, u.position.distance_to(center) - radius_nm)
			return "---" if best == INF else "%.0f nm to go" % maxf(best, 0.0)
		Kind.TIME_ELAPSED:
			if not is_finite(deadline()):
				return "awaiting hostile surface contact"
			return "%s left" % Geo.format_duration(maxf(deadline() - now, 0.0)).trim_prefix("D+0 ")
		Kind.SUPPLIES_DELIVERED:
			return "%d / %d crates delivered" % [_transport_count(um), maxi(count, 1)]
		Kind.PEOPLE_EVACUATED:
			return "%d / %d evacuated" % [_transport_count(um), maxi(count, 1)]
		Kind.PEOPLE_RESCUED:
			return "%d / %d landed safely" % [_transport_count(um), maxi(count, 1)]
		Kind.AIRCRAFT_RECOVERED:
			return "%d / %d aircraft recovered" % [_recovered_count(um), maxi(count, 1)]
		Kind.HOLD_AREA:
			# Rounding to minutes could show a short service complete well before it was.
			var time := "%d / %s s" % [floori(held_seconds), String.num(seconds).trim_suffix(".0")]
			if seconds >= 120.0:
				time = "%s / %s" % [Geo.format_duration(held_seconds).trim_prefix("D+0 "), Geo.format_duration(ceilf(seconds)).trim_prefix("D+0 ")]
			if sample_depth_m > 0:
				return "%s at %d m ± %d m" % [time, sample_depth_m, int(SAMPLE_TOLERANCE_M)]
			return ("Contested · " if contested else "") + "%s on station" % time
		Kind.TRACK_HELD:
			return "not yet located"
		Kind.UNIT_DAMAGED:
			# The referee knows the ship's condition; the panel says only that it has not happened,
			# so a strike task never reads out an enemy's damage before the hit is confirmed.
			return "no hit yet"
		Kind.TRAINING_TASK:
			return str(practice_state.get("status", "awaiting command practice"))
	return ""


## A gated recovery or delivery task counts only landings after its prerequisites.
## The manager calls it on the tick `unlocked` goes from false to true.
func note_unlocked(um: UnitManager) -> void:
	# The parts of a combined task open with it and start their counts on the same tick.
	for c in children:
		c.note_unlocked(um)
	recovery_baseline = {}
	if kind in [Kind.SUPPLIES_DELIVERED, Kind.PEOPLE_RESCUED, Kind.PEOPLE_EVACUATED]:
		for u in um.units:
			var landed := _total_landed(u)
			if landed > 0:
				recovery_baseline[u.callsign] = landed
		return
	if kind != Kind.AIRCRAFT_RECOVERED:
		return
	for a: Unit in um.units:
		if _recovery_candidate(a):
			recovery_baseline[a.callsign] = _landings(a)


## Credit people at their point of departure and crates at the
## receiving base. These counts persist after a change of base.
func _total_landed(u: Unit) -> int:
	if kind == Kind.PEOPLE_EVACUATED:
		return u.people_evacuated
	return u.people_rescued if kind == Kind.PEOPLE_RESCUED else u.cargo_received


func _transport_count(um: UnitManager) -> int:
	var total := 0
	for u in um.units:
		var landed := _total_landed(u)
		if landed > 0 and ((callsigns.is_empty() and u.faction == faction) or callsigns.has(u.callsign)):
			total += maxi(0, landed - int(recovery_baseline.get(u.callsign, 0)))
	return total


func _recovered_count(um: UnitManager) -> int:
	var recovered := 0
	# A recovery is historical. A later aircraft loss does not erase a completed landing.
	for a: Unit in um.units:
		if _recovery_candidate(a) and _landings(a) > int(recovery_baseline.get(a.callsign, 0)):
			recovered += 1
	return recovered


func _recovery_candidate(a: Unit) -> bool:
	if (callsigns.is_empty() and a.faction != faction) or (not callsigns.is_empty() and not callsigns.has(a.callsign)):
		return false
	return a.is_aircraft()


## Landings this aircraft has completed at the kind of facility the task asks for.
func _landings(a: Unit) -> int:
	if facility == "":
		return a.completed_sorties
	var n := int(a.completed_sorties_by_facility.get(facility, 0))
	if facility == "deck":
		for deck_kind in ["catobar", "stobar", "stovl", "helicopter"]:
			n += int(a.completed_sorties_by_facility.get(deck_kind, 0))
	return n


## Sunk, shot down or foundered. An aircraft that flew home off the chart has not been lost.
static func _lost(u: Unit) -> bool:
	return not u.alive and not u.departed


## Units this objective is about: named ships if given, otherwise the whole faction.
func _scope(um: UnitManager) -> Array:
	if callsigns.is_empty():
		# Stand-alone event conditions have no mission manager to supply a default side.
		if faction.is_empty() and not opposed_by.is_empty():
			return um.get_faction_units("BLUE" if opposed_by == "RED" else "RED")
		return um.get_faction_units(faction)
	var out: Array = []
	for name in callsigns:
		var u := _find(um, name)
		if u != null and not out.has(u):
			out.append(u)
	return out


func _find(um: UnitManager, callsign: String) -> Unit:
	for u in um.units:
		if u.callsign == callsign:
			return u
	return null

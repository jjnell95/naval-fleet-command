class_name MissionReports
extends RefCounted
## Progress the commander can read. The referee may count hidden units,
## movements and damage to evaluate an objective. Only the success/failure
## of that task is public. Never turn its scope into an intelligence feed.

const Kind := MissionObjective.Kind


## Keep scenario order within each priority. An open prerequisite can be
## the next task. A locked follow-up or a bonus must not hide that step.
static func current(mm: MissionManager) -> MissionObjective:
	var best: MissionObjective
	var priority := 4
	for o: MissionObjective in mm.victory_objectives:
		if o.complete:
			continue
		var rank := 2 * int(not o.unlocked) + int(o.optional)
		if rank < priority:
			priority = rank
			best = o
			if rank == 0:
				break
	return best


static func summary(mm: MissionManager, um: UnitManager, now: float) -> String:
	var o := current(mm)
	if o == null:
		return "objectives complete" if not mm.victory_objectives.is_empty() else ""
	var note := progress(o, um, mm.player_faction, now)
	var label := ("Bonus · " if o.optional else "") + o.text
	return label if note.is_empty() else "%s  (%s)" % [label, note]


static func progress(o: MissionObjective, um: UnitManager, side: String, now: float) -> String:
	if o.complete or not o.unlocked or o.kind in [Kind.TIME_ELAPSED, Kind.TRACK_HELD, Kind.UNIT_DAMAGED, Kind.TRAINING_TASK]:
		return o.progress(um, now)
	if um == null:
		return ""
	if o.kind == Kind.FORCE_DESTROYED:
		if o.faction == side:
			return o.progress(um, now) if _force_reporting(um, side) else "awaiting check-in"
		# This is the assigned goal, never the actual number remaining.
		return "goal %d or fewer · strength unconfirmed" % o.max_alive if o.max_alive > 0 else "strength unconfirmed"
	if o.kind == Kind.UNIT_LOST and o.caused_by != "":
		return "no attributed losses"
	if o.kind == Kind.HOLD_AREA:
		return o.progress(um, now) if can_time(o, um, side) else "awaiting station report"
	if o.kind not in [Kind.UNIT_LOST, Kind.ALL_UNITS_LOST, Kind.REACH_AREA,
			Kind.AIRCRAFT_RECOVERED, Kind.PEOPLE_EVACUATED, Kind.PEOPLE_RESCUED, Kind.SUPPLIES_DELIVERED]:
		return ""

	# A named scope takes precedence over the default faction. Match
	# callsigns only against our own roster, including earlier losses.
	var subjects: Array[Unit] = []
	var outside := false
	if o.callsigns.is_empty():
		outside = o.faction != side
		if not outside:
			if o.kind != Kind.REACH_AREA:
				return o.progress(um, now)
			for u: Unit in um.units:
				if u.faction == side and (u.is_engageable() or not CommanderPicture.receives_report(u)):
					subjects.append(u)
	else:
		subjects = _named(o, um, side)
		outside = subjects.size() != o.callsigns.size()

	if o.kind == Kind.UNIT_LOST:
		return _condition_reports(subjects, outside)
	if o.kind == Kind.REACH_AREA:
		return _area_reports(o, subjects)
	if outside:
		return "awaiting confirmation"
	if o.kind == Kind.ALL_UNITS_LOST:
		for u: Unit in subjects:
			if not CommanderPicture.receives_report(u):
				return "awaiting check-in"
	return o.progress(um, now)


static func _named(o: MissionObjective, um: UnitManager, side: String) -> Array[Unit]:
	var wanted := {}
	for name in o.callsigns:
		wanted[name] = true
	var roster := {}
	for u: Unit in um.units:
		if u.faction == side and wanted.has(u.callsign):
			roster[u.callsign] = u
			if roster.size() == wanted.size():
				break
	var own: Array[Unit] = []
	for callsign in o.callsigns:
		if roster.has(callsign):
			own.append(roster[callsign])
	return own


static func _force_reporting(um: UnitManager, side: String) -> bool:
	for u: Unit in um.units:
		if u.faction == side and not CommanderPicture.receives_report(u):
			return false
	return true


## An opposing or silent crew's station timer could report its arrival
## even without a contact. A known contested area still shows our clock.
static func can_time(o: MissionObjective, um: UnitManager, side: String) -> bool:
	if um == null:
		return false
	if o.callsigns.is_empty():
		# Contested areas count only surface ships and airborne aircraft.
		return o.faction == side and (not o.opposed_by.is_empty() or _force_reporting(um, side))
	var subjects := _named(o, um, side)
	if subjects.size() != o.callsigns.size():
		return false
	for u: Unit in subjects:
		if not CommanderPicture.receives_report(u):
			return false
	return true


static func _condition_reports(subjects: Array[Unit], outside: bool) -> String:
	var lines := PackedStringArray()
	for u in subjects:
		if not CommanderPicture.receives_report(u):
			var hp: Variant = u.comms_report.get("health")
			if hp == null:
				lines.append("%s awaiting check-in" % u.callsign)
			else:
				var fraction := clampf(float(hp) / maxf(u.spec.health, 1.0), 0.0, 1.0)
				lines.append("%s %.0f%% at last report" % [u.callsign, fraction * 100.0])
		else:
			lines.append("%s %.0f%%" % [u.callsign, Damage.health_fraction(u) * 100.0])
	if outside:
		lines.append("other vessels unconfirmed" if not lines.is_empty() else "awaiting confirmation")
	return ", ".join(lines)


static func _area_reports(o: MissionObjective, subjects: Array[Unit]) -> String:
	var nearest := INF
	var stale := false
	var inside := 0
	for u in subjects:
		if not CommanderPicture.receives_report(u):
			if not u.comms_report.has("position"):
				continue
			stale = true
		elif not u.alive:
			continue
		var gap := SubmarineComms.reported_position(u).distance_to(o.center) - o.radius_nm
		if gap <= 0.0:
			inside += 1
		else:
			nearest = minf(nearest, gap)
	if inside == 0 and not is_finite(nearest):
		return "awaiting position report"
	var note := ""
	if o.count > 1:
		note = "%d / %d inside" % [inside, o.count]
	if inside < o.count and is_finite(nearest):
		var distance := "%.1f nm" % nearest if nearest < 10.0 else "%.0f nm" % nearest
		if nearest < 0.1:
			distance = "<0.1 nm"
		note += " · next %s" % distance if not note.is_empty() else distance + " to go"
	elif note.is_empty():
		note = "inside area"
	return note + (" · last report" if stale else "")

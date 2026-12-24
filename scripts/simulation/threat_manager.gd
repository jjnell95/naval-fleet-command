class_name ThreatManager
extends Node
## Incoming weapons as each side has observed them.
##
## Two things are kept. The detections of this sensor cycle (`_detected`, `_observers`) are rebuilt
## every cycle and answer the physical question of who holds a round right now, which is what a
## launcher or a decoy needs. The reports (ThreatReport) outlive the cycle: a round nobody sees any
## more is carried along its last course with a growing error, goes stale and is dropped, exactly as
## it would be had it been shot down out of sight, and a round found again takes its report up.
##
## Units on the link share one picture. A unit off it has its own, holding only what it saw, which
## joins the shared one when it is back in touch: the link stands in for the task-force air picture.
##
## A round has one number on a side however many of its pictures hold it, given when the commander
## first hears of it, and the signals below come once a round, not once a picture. What a boat below
## the surface and out of touch holds has a private number, below zero, and raises no signal until
## she reports: a gap in the side's numbers would otherwise say that she is being fired at.

## A round the side's commander had no report of before, or one dropped and found again
## (`report.found_again`).
signal threat_detected(faction: String, report: ThreatReport)
## Someone watching the round saw it end: `outcome` is "intercepted", "decoyed", "impact", "payload"
## (a rocket that has dropped its torpedo) or "ended". `by_unit` is the ship credited, if any.
signal threat_closed(faction: String, report: ThreatReport, outcome: String, by_unit: Unit)
## Unseen for so long that the last report of it is dropped. What became of the round is not known.
signal threat_lost(faction: String, report: ThreatReport)

const OUTCOMES := {"INTERCEPTED": "intercepted", "DECOYED": "decoyed", "HIT": "impact"}
const _NONE := {}

var _observers: Dictionary = {}  # faction -> weapon id -> Array[Unit]
var _detected: Dictionary = {}  # faction -> Dictionary[int weapon_id, Weapon]
var _first_seen: Dictionary = {}  # faction -> Dictionary[int weapon_id, float]
var _reports: Dictionary = {}  # picture -> report number -> ThreatReport, in the order they came
var _by_weapon: Dictionary = {}  # picture -> weapon id -> ThreatReport
var _numbers: Dictionary = {}  # faction -> weapon id -> the side's number for it
var _next_number: Dictionary = {}  # faction -> int
var _next_private := 0
var _closed: Dictionary = {}  # faction -> weapon id -> when the side saw it end
var _dropped: Dictionary = {}  # faction -> number -> true, for rounds given up and not found again
## A rocket seen to drop its torpedo: "picture:weapon id" -> the rocket's report number.
var _payloads: Dictionary = {}
var _on_link: Dictionary = {}  # unit id -> whether it was on the link at its last look
## Simulation time, so that a report can be read as it stands now by anyone holding it.
var now_s := 0.0
var revision := 0  # invalidates presentation geometry, including detections while paused


## The picture a unit reads and reports to: its side's while it is on the link, else its own.
static func picture_key(u: Unit) -> String:
	return u.faction if u.datalink_connected() else own_key(u)


static func own_key(u: Unit) -> String:
	return "local:%d" % (u.id if u.id >= 0 else u.get_instance_id())


## A unit whose private picture the commander cannot be told of yet.
static func silent(u: Unit) -> bool:
	return u != null and SubmarineComms.restricted(u) and not SubmarineComms.connected(u)


## Starts a sensor cycle: nothing is held until it is seen again. With the time, reports nobody is
## looking at any more go stale and are dropped, and those of a unit back in touch are shared.
func begin_cycle(now := -1.0) -> void:
	revision += 1
	if now >= 0.0:
		now_s = now
	_observers.clear()
	for faction in _detected.keys():
		_detected[faction] = {}
	for picture: String in _reports.keys():
		var held: Dictionary = _reports.get(picture, _NONE)
		for number: int in held.keys():
			var r: ThreatReport = held[number]
			r.status = ThreatReport.Status.COASTING if now < 0.0 else r.status_unseen(now)
			if r.holder != null and not r.holder.alive:
				_drop(r)
			elif r.status == ThreatReport.Status.LOST:
				_drop(r)
				if r.number > 0 and not _told(r.faction, r.number):
					(_dropped.get_or_add(r.faction, {}) as Dictionary)[r.number] = true
					threat_lost.emit(r.faction, r)
			elif r.holder != null and (r.holder.datalink_connected() or (r.number < 0 and not silent(r.holder))):
				_share(r)


## A unit about to look: one that has just gone off the link keeps what it was last told, as its own.
func note_link(u: Unit) -> void:
	var linked := u.datalink_connected()
	if bool(_on_link.get(u.id, false)) and not linked:
		for r: ThreatReport in (_reports.get(u.faction, _NONE) as Dictionary).values():
			if (_by_weapon.get(own_key(u), _NONE) as Dictionary).has(r.weapon_id):
				continue
			var mine := r.copy()
			mine.holder = u
			mine.picture = own_key(u)
			if silent(u):
				mine.number = _private_number()
			_file(mine)
	_on_link[u.id] = linked


## Files that somebody holds the round this cycle, and what was measured. With no measurement it is
## one that measured everything (ThreatReport.exact_measurement).
func mark_detected(faction: String, w: Weapon, now: float, observer: Unit = null, measurement: Dictionary = {}) -> void:
	if w.phase == Weapon.Phase.DEAD or (observer != null and observer.faction != faction):
		return
	revision += 1
	now_s = now
	var holding := holders(faction, w, now)
	if not holding.has(observer):
		holding.append(observer)
	if w.faction == faction or not reportable(w):
		return
	var picture := faction if observer == null else picture_key(observer)
	var r: ThreatReport = (_by_weapon.get(picture, _NONE) as Dictionary).get(w.id)
	var news := false
	if r == null:
		var told: bool = picture == faction or not silent(observer)
		news = told and (not (_numbers.get(faction, _NONE) as Dictionary).has(w.id) or _gave_up(faction, w.id))
		r = _open(faction, picture, observer if picture != faction else null, w, now, told)
	r.observe(measurement if not measurement.is_empty() else ThreatReport.exact_measurement(w), observer, now)
	if news:
		threat_detected.emit(faction, r)


## Marks the round as held by the side this cycle and gives the list of who holds it, to be added to.
func holders(faction: String, w: Weapon, now: float) -> Array:
	(_detected.get_or_add(faction, {}) as Dictionary)[w.id] = w
	var first: Dictionary = _first_seen.get_or_add(faction, {})
	if not first.has(w.id):
		first[w.id] = now
	return (_observers.get_or_add(faction, {}) as Dictionary).get_or_add(w.id, [])


## A close-in burst is over in a second or two, and an anti-torpedo round is a small short-lived
## thing going for a torpedo: a watch knows either for what it is and reports neither.
static func reportable(w: Weapon) -> bool:
	return w.spec.type != "ciws" and not (w.is_interceptor() and w.spec.is_torpedo())


func _open(faction: String, picture: String, holder: Unit, w: Weapon, now: float, told: bool) -> ThreatReport:
	var r := ThreatReport.new()
	r.number = _side_number(faction, w.id) if told else _private_number()
	r.found_again = told and _gave_up(faction, w.id)
	if r.found_again:
		(_dropped[faction] as Dictionary).erase(r.number)
	r.faction = faction
	r.picture = picture
	r.holder = holder
	r.weapon_id = w.id
	r.category = ThreatReport.category_of(w.spec)
	r.first_seen_s = now
	r.last_seen_s = now
	r.linked_number = int(_payloads.get("%s:%d" % [picture, w.id], 0))
	_payloads.erase("%s:%d" % [picture, w.id])
	_file(r)
	return r


func _side_number(faction: String, weapon_id: int) -> int:
	var numbers: Dictionary = _numbers.get_or_add(faction, {})
	if not numbers.has(weapon_id):
		_next_number[faction] = int(_next_number.get(faction, 0)) + 1
		numbers[weapon_id] = _next_number[faction]
	return numbers[weapon_id]


func _private_number() -> int:
	_next_private += 1
	return -_next_private


func _gave_up(faction: String, weapon_id: int) -> bool:
	var number := int((_numbers.get(faction, _NONE) as Dictionary).get(weapon_id, 0))
	return number > 0 and (_dropped.get(faction, _NONE) as Dictionary).has(number)


## Whether some picture the commander hears from still has this number.
func _told(faction: String, number: int) -> bool:
	for picture: String in _reports:
		var r: ThreatReport = (_reports[picture] as Dictionary).get(number)
		if r != null and r.faction == faction:
			return true
	return false


func _file(r: ThreatReport) -> void:
	(_reports.get_or_add(r.picture, {}) as Dictionary)[r.number] = r
	if r.weapon_id >= 0:
		(_by_weapon.get_or_add(r.picture, {}) as Dictionary)[r.weapon_id] = r


## A picture left empty goes too. Pictures are read in the order they were filed, and a saved game
## knows only those with something in them: one that kept its old place would sort differently there.
func _drop(r: ThreatReport) -> void:
	var held: Dictionary = _reports.get(r.picture, {})
	held.erase(r.number)
	if held.is_empty():
		_reports.erase(r.picture)
	var index: Dictionary = _by_weapon.get(r.picture, {})
	if index.get(r.weapon_id) == r:
		index.erase(r.weapon_id)


## A unit back in touch passes on what it holds. What it adds is put into the force's own report of
## the same round; what the force has since seen the end of is not raised again.
func _share(r: ThreatReport) -> void:
	_drop(r)
	if float((_closed.get(r.faction, _NONE) as Dictionary).get(r.weapon_id, -1.0)) >= r.last_seen_s:
		return
	var news := r.weapon_id < 0 or not (_numbers.get(r.faction, _NONE) as Dictionary).has(r.weapon_id) or _gave_up(r.faction, r.weapon_id)
	if r.number < 0:
		if r.weapon_id >= 0:
			r.number = _side_number(r.faction, r.weapon_id)
		else:
			_next_number[r.faction] = int(_next_number.get(r.faction, 0)) + 1
			r.number = _next_number[r.faction]
	if news and _gave_up(r.faction, r.weapon_id):
		r.found_again = true
		(_dropped[r.faction] as Dictionary).erase(r.number)
	if r.holder.datalink_connected():
		var known: ThreatReport = (_reports.get(r.faction, {}) as Dictionary).get(r.number)
		if known != null:
			known.absorb(r)
			return
		r.picture = r.faction
		r.holder = null
	_file(r)
	if news:
		threat_detected.emit(r.faction, r)


## Rounds held by the side in this cycle, for the physical layer.
func get_threats(faction: String) -> Array[Weapon]:
	var out: Array[Weapon] = []
	for w in _detected.get(faction, {}).values():
		if w.phase != Weapon.Phase.DEAD:
			out.append(w)
	return out


func is_detected(faction: String, w: Weapon) -> bool:
	return w != null and w.phase != Weapon.Phase.DEAD and _detected.get(faction, {}).get(w.id) == w


func visible_to(u: Unit, w: Weapon) -> bool:
	if u == null or not u.alive or not is_detected(u.faction, w):
		return false
	for observer: Unit in _observers.get(u.faction, {}).get(w.id, []):
		if observer == u:
			return true
		if u.datalink_connected() and (observer == null or observer.datalink_connected()):
			return true
	return false


## Whether anybody on the link holds the round this cycle.
func held_on_link(faction: String, w: Weapon) -> bool:
	return is_detected(faction, w) and (_observers.get(faction, _NONE).get(w.id, []) as Array).any(func(u: Unit) -> bool: return u == null or u.datalink_connected())


## Every report of the side: the shared picture first, then those of units out of touch.
func reports(faction: String) -> Array[ThreatReport]:
	var out: Array[ThreatReport] = []
	out.assign((_reports.get(faction, _NONE) as Dictionary).values())
	for picture: String in _reports:
		if picture == faction:
			continue
		for r: ThreatReport in (_reports[picture] as Dictionary).values():
			if r.faction == faction:
				out.append(r)
	return out


## The reports one unit has to go by: its picture's, and, in the second it comes back on the link,
## its own that have still to be passed on.
func reports_for(u: Unit) -> Array[ThreatReport]:
	var out: Array[ThreatReport] = []
	if u == null or not u.alive:
		return out
	out.assign((_reports.get(picture_key(u), _NONE) as Dictionary).values())
	if u.datalink_connected():
		for r: ThreatReport in (_reports.get(own_key(u), _NONE) as Dictionary).values():
			if not (_by_weapon.get(u.faction, _NONE) as Dictionary).has(r.weapon_id):
				out.append(r)
	return out


## Whether this report is one the unit has.
func holds(u: Unit, r: ThreatReport) -> bool:
	return u != null and u.alive and r != null and r.faction == u.faction and (r.holder == u or (r.holder == null and u.datalink_connected()))


## The unit's report on a round, or null. For the simulation, which knows the round.
func report_on(u: Unit, w: Weapon) -> ThreatReport:
	if u == null or not u.alive or w == null:
		return null
	var r: ThreatReport = (_by_weapon.get(picture_key(u), _NONE) as Dictionary).get(w.id)
	return r if r != null else (_by_weapon.get(own_key(u), _NONE) as Dictionary).get(w.id)


## The report a side has on the round one of its interceptors was fired at, or null: the shared
## picture's, or the firing ship's own when she is out of touch. It outlives the round for as long
## as nobody has seen the round end, and never becomes the torpedo a rocket has dropped since.
func report_chased(w: Weapon) -> ThreatReport:
	if w == null or w.intercept_target == null or w.shooter == null:
		return null
	for picture: String in [picture_key(w.shooter), w.faction]:
		var r: ThreatReport = (_by_weapon.get(picture, _NONE) as Dictionary).get(w.intercept_target.id)
		if r != null and r.chased_by(w):
			return r
		for other: ThreatReport in (_reports.get(picture, _NONE) as Dictionary).values():
			if other.chased_by(w):
				return other
	return null


## The report with this number that the unit has, or null.
func numbered(u: Unit, number: int) -> ThreatReport:
	if u == null or not u.alive:
		return null
	var r: ThreatReport = (_reports.get(picture_key(u), _NONE) as Dictionary).get(number)
	return r if r != null else (_reports.get(own_key(u), _NONE) as Dictionary).get(number)


## The round behind a report held this cycle, to launch at it; null when nobody holds it now.
func round_for(r: ThreatReport) -> Weapon:
	if r == null or not r.active():
		return null
	var w: Weapon = (_detected.get(r.faction, _NONE) as Dictionary).get(r.weapon_id)
	return w if w != null and w.phase != Weapon.Phase.DEAD else null


## The round has ended, or dropped its torpedo. A picture that was watching it at that moment closes
## the report on what it saw; so does the unit it hit. A bearing is not watching: all a listener
## learns is that the noise has stopped. Everywhere else nothing changes, and the report ages.
func close(w: Weapon, outcome: String, by_unit: Unit = null) -> void:
	var seen: Dictionary = {}  # faction -> the report the commander is told it from
	for picture: String in _by_weapon:
		var r: ThreatReport = (_by_weapon[picture] as Dictionary).get(w.id)
		if r == null:
			continue
		var struck := outcome == "impact" and w.acquired != null and w.acquired.faction == r.faction and holds(w.acquired, r)
		if r.watched() or struck:
			_drop(r)
			if outcome == "payload":
				_payloads["%s:%d" % [picture, w.id]] = r.number
			if r.number > 0:
				(_closed.get_or_add(r.faction, {}) as Dictionary)[w.id] = now_s
				if not seen.has(r.faction):
					seen[r.faction] = r
		elif outcome == "payload":
			# What the rocket dropped is a new thing to find, under the same id.
			(_by_weapon[picture] as Dictionary).erase(w.id)
			r.weapon_id = -1
			r.ended_round = w.id
	revision += 1
	_release(w)
	if outcome == "payload":
		for faction in _numbers:
			_numbers[faction].erase(w.id)
			(_closed.get(faction, {}) as Dictionary).erase(w.id)
	for faction: String in seen:
		threat_closed.emit(faction, seen[faction], outcome, by_unit)


func on_weapon_defeated(w: Weapon, reason: String, by_unit: Unit) -> void:
	close(w, OUTCOMES.get(reason, "ended"), by_unit)


func on_weapon_resolved(w: Weapon) -> void:
	close(w, OUTCOMES.get(w.dead_reason, "ended"))


func on_payload_delivered(w: Weapon) -> void:
	close(w, "payload")


## Takes a round off every picture outright.
func forget(w: Weapon) -> void:
	revision += 1
	for picture: String in _by_weapon:
		var r: ThreatReport = (_by_weapon[picture] as Dictionary).get(w.id)
		if r != null:
			_drop(r)
	_release(w)
	for faction in _numbers:
		_numbers[faction].erase(w.id)


func _release(w: Weapon) -> void:
	for faction in _observers:
		_observers[faction].erase(w.id)
	for faction in _detected.keys():
		_detected[faction].erase(w.id)
	for faction in _first_seen.keys():
		_first_seen[faction].erase(w.id)


func clear() -> void:
	revision += 1
	now_s = 0.0
	_next_private = 0
	for kept: Dictionary in [_observers, _detected, _first_seen, _reports, _by_weapon, _numbers, _next_number, _closed, _dropped, _payloads, _on_link]:
		kept.clear()


## Every report, for a saved engagement, and back again.
func all_reports() -> Array[ThreatReport]:
	var out: Array[ThreatReport] = []
	for picture: String in _reports:
		out.append_array((_reports[picture] as Dictionary).values())
	return out


func restore_reports(saved: Array[ThreatReport]) -> void:
	_reports.clear()
	_by_weapon.clear()
	for r in saved:
		_file(r)


## A save from before there were reports holds only the cycle's detections. They are taken up as
## they stand and nothing is announced again.
func seed_reports(now: float) -> void:
	now_s = now
	for faction: String in _detected:
		for w: Weapon in _detected[faction].values():
			for observer: Unit in _observers.get(faction, {}).get(w.id, []):
				if w.faction == faction or not reportable(w) or (observer != null and not observer.alive):
					continue
				var picture := faction if observer == null else picture_key(observer)
				var r: ThreatReport = (_by_weapon.get(picture, _NONE) as Dictionary).get(w.id)
				if r == null:
					r = _open(faction, picture, observer if picture != faction else null, w, now, picture == faction or not silent(observer))
				r.observe(ThreatReport.exact_measurement(w), observer, now)

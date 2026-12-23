class_name MissionManager
extends Node
## Evaluates scenario objectives. Victory when every objective in the scenario's `victory` list
## is complete (or any for an explicit victory_mode="any"); defeat when any loss is true.
## Both lists are data,
## so a new scenario needs no code. An operation's events can change them while it is fought
## (apply_update): a task added, moved, completed or withdrawn, always with an order that says so.

signal mission_ended(result: String, summary: String)
signal objective_completed(objective: MissionObjective, is_loss: bool)
## The tasking changed mid-operation. The order itself is the event's radio message; this is for
## the screens that list the objectives, so they read them again.
signal objectives_changed()

enum Result { RUNNING, VICTORY, DEFEAT }

## Mission effectiveness, 0 to 100, the graded result the late-1990s fleet-command games put
## on their debrief and campaign gates. Task accomplishment is most of it, credited only when
## the mission is won, so before any penalty a commanded victory grades 60 to 100 and a defeat
## 0 to 40; keeping the force and hurting the enemy are the rest. Conduct is charged against
## that: every hit the force's own weapons land on a neutral or on one of its own, a neutral
## sunk, rounds spent far beyond what their targets were worth, and a screen left with holes in
## it. All of it is GAMEPLAY tuning.
const TASK_WEIGHT := 60.0
const FORCE_WEIGHT := 20.0
const AIR_LOSS_WEIGHT := 2.0
const ATTRITION_WEIGHT := 20.0
const CIVILIAN_PENALTY := 25.0  # per neutral vessel sunk by the player's weapons, pro rata for damage
## Each hit the player's weapons land on a neutral is a civilian incident, and each on the
## player's own side is fratricide, whatever the damage: either is the kind of thing a board of
## inquiry sits for, so it costs as much as a tenth of the scale.
const NEUTRAL_HIT_PENALTY := 10.0
const OWN_FIRE_HIT_PENALTY := 10.0
## A mission won with no order ever given, where there was an enemy at sea to deal with, was
## won by standing doctrine and the enemy's own choices, not by command: a quarter of the task.
const UNCOMMANDED_TASK_SHARE := 0.25
## Ammunition out of proportion. Each offensive round is priced on the platform-points scale by
## kind; a target may take rounds worth up to AMMUNITION_ALLOWANCE of its own points (a defended
## frigate a dozen missiles, a patrol boat a few) before the excess counts, and rounds at a
## neutral, an own unit or a false contact are all excess. ECONOMY_SCALE of excess costs the
## whole ECONOMY_WEIGHT.
const ECONOMY_WEIGHT := 10.0
const ECONOMY_SCALE := 100.0
const AMMUNITION_ALLOWANCE := 0.5
const ROUND_POINTS := {"asm": 10.0, "torpedo": 12.0, "asw_rocket": 6.0, "bomb": 3.0, "sam": 6.0, "aam": 5.0, "ciws": 0.05, "gun": 0.3}
const DEFAULT_ROUND_POINTS := 5.0
## The orders that count as taking command: those that put a platform somewhere, set it on a
## target or a search, or send aircraft. Emission, rules of engagement, automation switches and
## standing doctrine (the air-defence mode the screen issues to every arrival) leave the fight
## to the crews, so a commander who only flips one of them has still not commanded.
const COMMAND_ORDERS := [Order.Type.MOVE, Order.Type.SET_COURSE, Order.Type.SET_SPEED, Order.Type.STOP,
	Order.Type.SET_DEPTH, Order.Type.SET_ALTITUDE, Order.Type.ENGAGE, Order.Type.LAUNCH_AIRCRAFT, Order.Type.RETURN_TO_BASE,
	Order.Type.DEPLOY_SONOBUOY, Order.Type.FORM_UP, Order.Type.BREAK_FORMATION, Order.Type.DEPLOY_COUNTERMEASURES,
	Order.Type.EVADE, Order.Type.RESUME_PLAN, Order.Type.PATROL, Order.Type.INVESTIGATE, Order.Type.ATTACK,
	Order.Type.RETURN_TO_STATION, Order.Type.AIR_MISSION, Order.Type.GROUP_ATTACK, Order.Type.INTERCEPT,
	Order.Type.DEPLOY_DIPPING_SONAR, Order.Type.ASW_SEARCH, Order.Type.AIRLIFT, Order.Type.RESCUE, Order.Type.EVACUATE]
## Screen discipline. A ship given a formation station on a guide is part of that guide's screen
## until the commander releases her (Break Formation or another assignment); while she is more
## than SCREEN_TOLERANCE_NM from her station the screen has a hole in it. The share of the
## mission the screen was short costs up to SCREEN_WEIGHT: an escort that chases the enemy for
## most of the passage leaves the convoy open for most of it, whatever she earns in attrition.
const SCREEN_WEIGHT := 20.0
const SCREEN_TOLERANCE_NM := 1.5
## Bonus tasks are credited on top, up to this in all, unless the mission was lost. GAMEPLAY: big
## enough to be worth a risk, small enough that skipping them still leaves a full-marks victory.
const BONUS_WEIGHT := 10.0
## What a platform is worth to the balance sheet, by catalogue category; a scenario may give a
## unit its own "points". The figures are the classic order of magnitude: a carrier a thousand,
## an escort a few hundred, an aircraft a few dozen.
const CATEGORY_POINTS := {
	"carrier": 1000, "aircraft carrier": 1000, "amphibious assault ship": 700,
	"cruiser": 450, "destroyer": 400, "frigate": 250, "corvette": 150, "fast attack craft": 80,
	"replenishment ship": 300, "auxiliary": 200, "merchant": 300, "tanker": 300, "fishing vessel": 60,
	"nuclear attack submarine": 450, "diesel-electric attack submarine": 300, "diesel-electric submarine": 300, "midget submarine": 80,
	"coastal missile battery": 200, "ballistic missile battery": 300, "surface-to-air missile site": 200, "shore base": 400, "drone launch site": 120,
	"fighter": 60, "strike fighter": 60, "STOVL fighter": 60, "strike aircraft": 60, "maritime strike bomber": 90,
	"airborne early warning": 120, "airborne early warning helicopter": 80, "maritime patrol aircraft": 90, "maritime patrol": 90, "ASW aircraft": 80,
	"electronic attack": 90, "unmanned aerial refuelling": 60, "unmanned maritime patrol": 50, "unmanned aircraft": 40,
	"ASW helicopter": 50, "surface warfare helicopter": 50, "helicopter": 40, "shipboard rotary-wing drone": 25, "small shipboard drone": 15,
	"armed unmanned aerial vehicle": 30, "small unmanned aerial vehicle": 10,
}
const DOMAIN_POINTS := {"surface": 250, "subsurface": 300, "air": 50, "land": 200}

var unit_manager: UnitManager
## Asked only by objectives about what a side's own plot holds (track_held).
var track_manager: TrackManager
var player_faction := "BLUE"
var briefing := ""
## What the after-action report says was achieved. Without one it names the tasks that were done.
var victory_text := ""
var situation := ""
var victory_objectives: Array[MissionObjective] = []
var loss_objectives: Array[MissionObjective] = []
var result: Result = Result.RUNNING
var victory_mode := "all"
## Unarmed time trials grade completion time in the 20-point attrition slot.
## Par comes from the embedded scenario. Credit is fixed at the winning tick.
var pace_par_s := 0.0
var pace_points := 0.0
var neutral_factions := PackedStringArray()
## Tasking updates received during this engagement, oldest first, as {"time_s", "text"}: the
## live briefing leads with the newest change. A located update keeps its
## original reported position, which never follows the contact.
var tasking_updates: Array = []
## Orders the player's side gave its own units that direct the force (COMMAND_ORDERS).
var orders_given := 0
## Hits the player's own weapons landed on neutrals, oldest first, as {"time_s", "callsign",
## "weapon", "name"}: the debrief lists them. "name" is what the side's plot called the vessel when
## she was struck (Track.label(), or "" with no plot on her), so the debrief names only what the
## commander knew; "callsign" is the truth, for the grade.
var civilian_incidents: Array = []
## Hits the player's own weapons landed on the player's own units.
var own_fire_hits := 0
## Offensive rounds the player's side fired, priced by ROUND_POINTS, by the target unit's id as a
## string ("" for a contact that was nothing).
var rounds_spent: Dictionary = {}
## Seconds of the mission a screen was kept, seconds of it one or more escorts were off station,
## and the time of the last tick they were counted at (negative before the first).
var screen_s := 0.0
var screen_short_s := 0.0
var screen_last_s := -1.0
## The player's ships, aircraft aside, in roster order: the only units _count_screen can count.
## Faction and type are fixed for a unit's life and the roster is only ever added to or emptied, so
## the list stays right until the roster's size or last unit changes (an emptied roster refilled
## to the same size ends on a new unit). Not saved: it is rebuilt from the roster on demand.
var _screen_pool: Array[Unit] = []
var _screen_pool_size := -1
var _screen_pool_last: Unit = null
var _screen_pool_faction := ""


func configure(scenario: Dictionary) -> void:
	result = Result.RUNNING
	tasking_updates.clear()
	orders_given = 0
	civilian_incidents.clear()
	own_fire_hits = 0
	rounds_spent.clear()
	screen_s = 0.0
	screen_short_s = 0.0
	screen_last_s = -1.0
	victory_mode = str(scenario.get("victory_mode", "all"))
	pace_par_s = float(scenario.get("pace_par_s", 0.0))
	pace_points = 0.0
	neutral_factions = PackedStringArray()
	for f in scenario.get("neutral_factions", []):
		neutral_factions.append(str(f))
	victory_objectives.clear()
	loss_objectives.clear()
	var obj: Dictionary = scenario.get("objectives", {})
	briefing = obj.get("text", "")
	victory_text = str(obj.get("victory_text", ""))
	situation = scenario.get("description", "")
	for d in obj.get("victory", []):
		victory_objectives.append(_scoped(MissionObjective.from_dict(d)))
	for d in obj.get("loss", []):
		loss_objectives.append(_scoped(MissionObjective.from_dict(d)))
	if victory_objectives.is_empty():
		push_warning("MissionManager: scenario '%s' defines no victory condition" % scenario.get("id", "?"))


## An area objective that names neither units nor a faction means the player's own force.
## Without this, one written by the scenario editor would scope to nobody and never complete.
func _scoped(o: MissionObjective) -> MissionObjective:
	if o.kind in [MissionObjective.Kind.REACH_AREA, MissionObjective.Kind.HOLD_AREA] and o.faction == "" and o.callsigns.is_empty():
		o.faction = player_faction
	return o


func tick(now: float) -> void:
	if result != Result.RUNNING or unit_manager == null:
		return
	_count_screen(now)
	for o in loss_objectives:
		if not o.complete and _evaluate(o, now):
			objective_completed.emit(o, true)
			_finish(Result.DEFEAT, o.text)
			return
	var done := 0
	var terminal_count := 0
	for o in victory_objectives:
		var counts := not o.phase_only and not o.optional
		if counts:
			terminal_count += 1
		var was := o.complete
		if _evaluate(o, now):
			if counts:
				done += 1
			if not was:
				objective_completed.emit(o, false)
	if done > 0 and (victory_mode == "any" or done == terminal_count):
		if pace_par_s > 0.0:
			var limit := time_limit(loss_objectives)
			if is_finite(limit) and limit > pace_par_s:
				pace_points = ATTRITION_WEIGHT * clampf((limit - now) / (limit - pace_par_s), 0.0, 1.0)
		_finish(Result.VICTORY, _achievement())


## A prerequisite can gate either side's station. Time while the task is closed earns no credit.
func _evaluate(o: MissionObjective, now: float) -> bool:
	var opened := prerequisites_complete(o.after)
	if opened and not o.unlocked:
		o.note_unlocked(unit_manager)
	elif not opened and o.unlocked and not o.complete and o.kind == MissionObjective.Kind.HOLD_AREA:
		o.reset_hold()
	o.unlocked = opened
	return o.evaluate(unit_manager, now, track_manager)


## Only a fixed, unconditional deadline closes a race. A contact timer,
## a conditional task or an opponent arriving early does not set the scale.
static func time_limit(losses: Array[MissionObjective]) -> float:
	var limit := INF
	for o in losses:
		if o.kind == MissionObjective.Kind.TIME_ELAPSED and not o.from_contact and o.after.is_empty():
			limit = minf(o.seconds, limit)
	return limit


func _count_screen(now: float) -> void:
	var dt := now - screen_last_s if screen_last_s >= 0.0 else 0.0
	screen_last_s = now
	if dt <= 0.0:
		return
	var kept := false
	var short := false
	# Every tick, over a roster that in a large battle holds thousands of airframes and the other
	# side's ships: the pool passes over those without asking each one.
	for u: Unit in _screen_candidates():
		if u.station_kind != "formation" or not u.alive or u.departed:
			continue
		var point := u.station_point()
		if not point.is_finite():
			continue
		kept = true
		if u.position.distance_to(point) > SCREEN_TOLERANCE_NM:
			short = true
			break
	if kept:
		screen_s += dt
		if short:
			screen_short_s += dt


## The player's ships that could be keeping a screen (_screen_pool), rebuilt when the roster has
## changed.
func _screen_candidates() -> Array[Unit]:
	var units := unit_manager.units
	var last: Unit = units[-1] if not units.is_empty() else null
	if units.size() != _screen_pool_size or last != _screen_pool_last or player_faction != _screen_pool_faction:
		_screen_pool.clear()
		for u: Unit in units:
			if u.faction == player_faction and not u.is_aircraft():
				_screen_pool.append(u)
		_screen_pool_size = units.size()
		_screen_pool_last = last
		_screen_pool_faction = player_faction
	return _screen_pool


func prerequisites_complete(ids: PackedStringArray) -> bool:
	for id in ids:
		var found := false
		for o in victory_objectives:
			if o.id == id and o.complete:
				found = true
				break
		if not found:
			return false
	return true


## The objective with this id, victory or loss, or null.
func objective(id: String) -> MissionObjective:
	for o in victory_objectives + loss_objectives:
		if o.id == id:
			return o
	return null


## Changes the tasking from an operation event: `add` and `add_loss` new objectives, `complete`
## victory tasks, `remove` any, `update` the text, area, timing, count or bonus status of one by
## id, and replace the `briefing`. `note` is the order that announced it, kept for the briefing.
## A saved engagement replays the updates it had received without announcing them again.
func apply_update(update: Dictionary, now: float, note := "", announce := true, point := Vector2.INF) -> Vector2:
	for d in update.get("add", []):
		victory_objectives.append(_scoped(MissionObjective.from_dict(d)))
	for d in update.get("add_loss", []):
		loss_objectives.append(_scoped(MissionObjective.from_dict(d)))
	for id in update.get("remove", []):
		var gone := objective(str(id))
		if gone != null:
			victory_objectives.erase(gone)
			loss_objectives.erase(gone)
	var changes: Dictionary = update.get("update", {})
	for id: String in changes:
		var o := objective(id)
		if o != null:
			_revise(o, changes[id])
			# A moved, charted station supplies a public position in a
			# plain-language dispatch. A quoted report takes priority.
			if not point.is_finite() and changes[id].has("center_nm") and o.kind in [MissionObjective.Kind.REACH_AREA, MissionObjective.Kind.HOLD_AREA]:
				point = o.center
	for id in update.get("complete", []):
		var o := objective(str(id))
		if o != null and victory_objectives.has(o) and not o.complete:
			o.complete = true
			o.contested = false
			o.unlocked = true
			if announce:
				objective_completed.emit(o, false)
	if update.has("briefing"):
		briefing = str(update["briefing"])
	if note != "":
		if not point.is_finite():
			point = _added_point(update.get("add", []))
		var dispatch := {"time_s": now, "text": note}
		if point.is_finite():
			dispatch["position"] = point
		tasking_updates.append(dispatch)
	if announce:
		objectives_changed.emit()
	return point if note != "" else Vector2.INF


## A dispatch can assign a new station or a rescue that is already on our own plot.
## An enemy or third party named by an objective never supplies its live position.
func _added_point(added: Array) -> Vector2:
	for d: Dictionary in added:
		var task := objective(str(d.get("id", "")))
		if task == null or task.complete or not task.unlocked:
			continue
		if task.kind in [MissionObjective.Kind.REACH_AREA, MissionObjective.Kind.HOLD_AREA] and d.has("center_nm"):
			return task.center
		if task.kind == MissionObjective.Kind.PEOPLE_RESCUED and unit_manager != null:
			for u: Unit in unit_manager.units:
				if task.callsigns.has(u.callsign) and u.faction == player_faction and u.is_engageable() and u.awaiting_rescue > 0:
					return u.position
	return Vector2.INF


## A revised station needs a fresh continuous hold under its new terms.
static func _revise(o: MissionObjective, d: Dictionary) -> void:
	var reset_hold := d.has("center_nm") or d.has("radius_nm") or d.has("seconds")
	if d.has("text"):
		o.text = str(d["text"])
	if d.has("center_nm"):
		var c: Array = d["center_nm"]
		o.center = Vector2(float(c[0]), float(c[1]))
	if d.has("radius_nm"):
		o.radius_nm = float(d["radius_nm"])
	if d.has("seconds"):
		o.seconds = float(d["seconds"])
	if d.has("count"):
		reset_hold = reset_hold or o.count != int(d["count"])
		o.count = int(d["count"])
	if d.has("sample_depth_m") and o.kind == MissionObjective.Kind.HOLD_AREA:
		reset_hold = reset_hold or o.sample_depth_m != int(d["sample_depth_m"])
		o.sample_depth_m = int(d["sample_depth_m"])
	if d.has("opposed_by") and o.kind == MissionObjective.Kind.HOLD_AREA:
		reset_hold = reset_hold or o.opposed_by != str(d["opposed_by"])
		o.opposed_by = str(d["opposed_by"])
	if d.has("advantage") and o.kind == MissionObjective.Kind.HOLD_AREA:
		reset_hold = reset_hold or o.advantage != int(d["advantage"])
		o.advantage = int(d["advantage"])
	if d.has("optional"):
		o.optional = bool(d["optional"])
	if d.has("callsigns"):
		var names := PackedStringArray(d["callsigns"])
		reset_hold = reset_hold or names != o.callsigns
		o.callsigns = names
	if reset_hold:
		o.reset_hold()


## The force's conduct, as the referee sees it: the orders the commander gave, and where the
## force's rounds went. Simulation wires these to the managers that report them.
func listen(weapons: WeaponManager) -> void:
	if unit_manager != null:
		unit_manager.order_issued.connect(record_order)
	weapons.round_fired.connect(record_round)
	weapons.weapon_impact.connect(record_impact)


func record_order(u: Unit, o: Order) -> void:
	if result != Result.RUNNING or u == null or u.faction != player_faction:
		return
	if o.origin == "player" and o.execution_accepted and COMMAND_ORDERS.has(o.type):
		orders_given += 1


func record_round(shooter: Unit, spec: WeaponSpec, track: Track) -> void:
	if result != Result.RUNNING or shooter == null or shooter.faction != player_faction or spec == null:
		return
	var key := str(track.truth.id) if track != null and track.truth != null else ""
	rounds_spent[key] = float(rounds_spent.get(key, 0.0)) + float(ROUND_POINTS.get(spec.type, DEFAULT_ROUND_POINTS))


func record_impact(faction: String, spec: WeaponSpec, target: Unit, hit: bool) -> void:
	if result != Result.RUNNING or not hit or target == null or faction != player_faction:
		return
	if neutral_factions.has(target.faction):
		var held: Track = track_manager.find_track(player_faction, target) if track_manager != null else null
		civilian_incidents.append({"time_s": unit_manager.now_s if unit_manager != null else 0.0,
			"callsign": target.callsign, "weapon": spec.compact_name() if spec != null else "",
			"name": held.label() if held != null and held.status != Track.Status.LOST else ""})
	elif target.faction == player_faction:
		own_fire_hits += 1


## The result line for a win: the scenario's own sentence, or the tasks that won it. The briefing is
## what the commander was asked to do, and read as an order still to be carried out.
func _achievement() -> String:
	if victory_text != "":
		return victory_text
	var done := PackedStringArray()
	for o in victory_objectives:
		if o.complete and not o.phase_only and not o.optional and o.text != "":
			done.append(o.text)
	return ("Task complete: " if done.size() == 1 else "Tasks complete: ") + "  ·  ".join(done) if not done.is_empty() else "All tasks complete."


func _finish(r: Result, summary: String) -> void:
	result = r
	mission_ended.emit("VICTORY" if r == Result.VICTORY else "DEFEAT", summary)


# --- Mission effectiveness ------------------------------------------------------------------

static func platform_points(spec: PlatformSpec, authored := 0) -> int:
	if authored > 0:
		return authored
	if spec == null:
		return 0
	if CATEGORY_POINTS.has(spec.category):
		return int(CATEGORY_POINTS[spec.category])
	return int(DOMAIN_POINTS.get(spec.domain, 100))


## The referee knows the full outcome, including losses no observer saw.
func assessment() -> Dictionary:
	return _score(false, PackedStringArray())


## What is known while commanding. The same task, force and bonus rules
## apply. Attrition, pace and all final adjustments wait for the debrief.
func command_estimate(reported_losses: PackedStringArray) -> Dictionary:
	return _score(true, reported_losses)


func _score(live: bool, reported_losses: PackedStringArray) -> Dictionary:
	var out := {"task_done": 0, "task_total": 0, "task": 0.0, "force": 0.0, "attrition": 0.0, "civilian": 0.0,
		"friendly_points": 0, "friendly_lost": 0.0, "hostile_points": 0, "hostile_earned": 0.0, "neutral_hit": 0,
		"bonus_done": 0, "bonus_total": 0, "bonus": 0.0, "percent": 0,
		"orders_given": orders_given, "commanded": true, "civilian_incidents": [],
		"neutral_hits": 0, "own_fire_hits": 0, "own_fire": 0.0,
		"ammunition_excess": 0.0, "economy": 0.0, "screen_short": 0.0, "screen": 0.0}
	for o in victory_objectives:
		if o.phase_only:
			continue
		if o.optional:
			out["bonus_total"] += 1
			if o.complete:
				out["bonus_done"] += 1
			continue
		out["task_total"] += 1
		if o.complete:
			out["task_done"] += 1
	if result == Result.DEFEAT:
		out["task"] = 0.0  # the task failed, whatever share of it was done
	elif result == Result.VICTORY and (victory_mode == "any" or out["task_total"] == 0):
		out["task"] = TASK_WEIGHT  # one way of winning was taken, which is the whole task
	elif out["task_total"] > 0:
		out["task"] = TASK_WEIGHT * float(out["task_done"]) / float(out["task_total"])
	var allowance := {}
	var available := 0.0
	var force_cost := 0.0
	if unit_manager != null:
		for u in unit_manager.units:
			if live and u.faction != player_faction:
				continue
			var pts := platform_points(u.spec, u.points)
			if u.faction != player_faction and not neutral_factions.has(u.faction):
				allowance[str(u.id)] = AMMUNITION_ALLOWANCE * pts
			if pts <= 0:
				continue
			var harm := _damage_share(u, live, reported_losses)
			if u.faction == player_faction:
				# Grade only the loss since this opening. Keep raw platform
				# totals, enemy attrition and the ammunition budget comparable.
				var lost := pts * maxf(0.0, harm - (1.0 - u.opening_hull))
				out["friendly_points"] += pts
				out["friendly_lost"] += lost
				available += pts * u.opening_hull
				force_cost += lost * (AIR_LOSS_WEIGHT if u.is_aircraft() else 1.0)
				if u.is_aircraft() and lost > 0.0:
					out["air_loss_weight"] = AIR_LOSS_WEIGHT
			elif neutral_factions.has(u.faction):
				if u.last_attacker == player_faction and harm > 0.0:
					out["civilian"] += CIVILIAN_PENALTY * harm
					if not u.alive:
						out["neutral_hit"] += 1
			else:
				out["hostile_points"] += pts
				out["hostile_earned"] += pts * harm
	if live:
		out["pending"] = "Pace" if pace_par_s > 0.0 else "Attrition"
	else:
		_final_adjustments(out, allowance)
	out["force"] = FORCE_WEIGHT * clampf(1.0 - force_cost / available, 0.0, 1.0) if available > 0.0 else FORCE_WEIGHT
	# A bonus taken on the way to a defeat bought nothing.
	if out["bonus_total"] > 0 and result != Result.DEFEAT:
		out["bonus"] = BONUS_WEIGHT * float(out["bonus_done"]) / float(out["bonus_total"])
		if not out["commanded"]:
			out["bonus"] = float(out["bonus"]) * UNCOMMANDED_TASK_SHARE
	var earned := float(out["task"]) + float(out["force"]) + float(out["attrition"]) + float(out.get("pace", 0.0)) + float(out["bonus"])
	var charged := float(out["civilian"]) + float(out["own_fire"]) + float(out["economy"]) + float(out["screen"])
	out["percent"] = clampi(int(round(earned - charged)), 0, 100)
	return out


static func _damage_share(u: Unit, live: bool, reported_losses: PackedStringArray) -> float:
	if live and not SubmarineComms.connected(u):
		if u.callsign in reported_losses:
			return 1.0
		var health := float(u.comms_report.get("health", u.spec.health * u.opening_hull))
		return 1.0 - clampf(health / maxf(u.spec.health, 1.0), 0.0, 1.0)
	# An airframe still aboard a ship that has sunk went down with her, whether or not
	# aviation's once-a-second sweep has marked it yet.
	if u.alive and u.is_aircraft() and not u.in_flight() and u.home != null and not u.home.alive:
		return 1.0
	return 1.0 - Damage.health_fraction(u) if u.alive or u.departed else 1.0


func _final_adjustments(out: Dictionary, allowance: Dictionary) -> void:
	out["civilian_incidents"] = civilian_incidents.duplicate(true)
	out["neutral_hits"] = civilian_incidents.size()
	out["own_fire_hits"] = own_fire_hits
	if orders_given == 0 and int(out["hostile_points"]) > 0:
		out["commanded"] = false
		out["task"] = float(out["task"]) * UNCOMMANDED_TASK_SHARE
	out["civilian"] = float(out["civilian"]) + NEUTRAL_HIT_PENALTY * civilian_incidents.size()
	out["own_fire"] = OWN_FIRE_HIT_PENALTY * own_fire_hits
	var excess := 0.0
	for key: String in rounds_spent:
		excess += maxf(float(rounds_spent[key]) - float(allowance.get(key, 0.0)), 0.0)
	out["ammunition_excess"] = excess
	out["economy"] = ECONOMY_WEIGHT * clampf(excess / ECONOMY_SCALE, 0.0, 1.0)
	if screen_s > 0.0:
		out["screen_short"] = clampf(screen_short_s / screen_s, 0.0, 1.0)
		out["screen"] = SCREEN_WEIGHT * float(out["screen_short"])
	if pace_par_s > 0.0:
		out["pace"] = pace_points
	else:
		out["attrition"] = ATTRITION_WEIGHT * clampf(float(out["hostile_earned"]) / float(out["hostile_points"]), 0.0, 1.0) if out["hostile_points"] > 0 else ATTRITION_WEIGHT


func effectiveness() -> int:
	return int(assessment()["percent"])


## One line for the debrief: "Task 60/60 · Force 17/20 · Attrition 12/20 · Civilian −25 (1
## hit on a neutral) = 64%". An assessment from an older build lacks the conduct figures and
## reads without them.
static func assessment_text(a: Dictionary) -> String:
	var parts := PackedStringArray()
	parts.append("Task %d/%d%s" % [int(round(float(a["task"]))), int(TASK_WEIGHT), "" if bool(a.get("commanded", true)) else " (no orders)"])
	var air := " (air losses ×%d)" % int(a.air_loss_weight) if a.has("air_loss_weight") else ""
	parts.append("Force %d/%d%s" % [int(round(float(a["force"]))), int(FORCE_WEIGHT), air])
	if a.has("pending"):
		parts.append("%s pending" % a.pending)
	elif a.has("pace"):
		parts.append("Pace %d/%d" % [roundi(float(a["pace"])), int(ATTRITION_WEIGHT)])
	else:
		parts.append("Attrition %d/%d" % [int(round(float(a["attrition"]))), int(ATTRITION_WEIGHT)])
	if int(a.get("bonus_total", 0)) > 0:
		parts.append("Bonus %d/%d" % [int(round(float(a.get("bonus", 0.0)))), int(BONUS_WEIGHT)])
	var neutral_hits := int(a.get("neutral_hits", 0))
	if float(a["civilian"]) > 0.0 or neutral_hits > 0:
		var why := " (%d %s on a neutral)" % [neutral_hits, "hit" if neutral_hits == 1 else "hits"] if neutral_hits > 0 else ""
		parts.append("Civilian −%d%s" % [int(round(float(a["civilian"]))), why])
	var own_hits := int(a.get("own_fire_hits", 0))
	if own_hits > 0:
		parts.append("Own fire −%d (%d %s on your force)" % [int(round(float(a.get("own_fire", 0.0)))), own_hits, "hit" if own_hits == 1 else "hits"])
	if float(a.get("economy", 0.0)) >= 0.5:
		parts.append("Ammunition −%d" % int(round(float(a["economy"]))))
	if float(a.get("screen", 0.0)) >= 0.5:
		parts.append("Screen −%d (short %d%%)" % [int(round(float(a["screen"]))), int(round(100.0 * float(a.get("screen_short", 0.0))))])
	return "%s = %d%%" % [" · ".join(parts), int(a["percent"])]

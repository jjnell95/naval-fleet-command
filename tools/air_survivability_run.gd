extends RefCounted
## The aircraft survivability bench: fixed duels on open ocean and samples of shipped scenarios,
## each flown headless over several seeds, with every guided round fired at an aircraft and every
## aircraft's fate recorded. tools/air_survivability.py runs the set, tabulates it and checks it
## against thresholds.
##
## A duel's player-side aircraft are flown with real orders through UnitManager.issue_order and no
## AI; the other side is flown by its AI. "ai" duels and scenario samples have the AI on both
## sides. Each duel carries the kind of recognition brief the shipped scenarios use, so a ship
## calls the aircraft hostile as it would in play.
##
## The logger reads only what exists at every commit since the bench's baseline (signals, units,
## weapons), so the same two files run unchanged against an older tree for a before-and-after.
##
## Arguments after --:
##   --case=<name> [--seeds=A-B]   the case over trials A to B (trial_seed gives each its seed); one
##                                 "[air] {json}" line a trial
##   --list                        every case, one "<name> <kind> <definition>" a line
##   --trace                       also print each round's end and each loss

## name -> [kind, definition]. Kinds:
##   flyby:<ship>:<height m>:<offset nm>:<aircraft>[:press]   a player aircraft on a plain MOVE past an AI
##       ship; with `press`, told to press on (the scenario's auto_evade key off)
##   standoff:<ship>:<aircraft>:<start nm>:<closest nm>[:leave]   in to `closest` of the ship and home
##       again; with `leave`, the commander orders it home the moment it is first fired on
##   helo:<distance nm>:<height m>:<ship>:<helicopter>[:leave]   a player helicopter working a box off an AI
##       ship; with `leave`, ordered out to forty miles the moment it is first fired on
##   bvr:<blue aircraft>:<red aircraft>:<n>   n against n beyond visual range, the AI on both sides
##   raid:<red ships>:<blue ships>:<range nm>   an AI surface group's missiles on the player's ships
##   airraid:<n>:<aircraft>:<blue ships>   an AI strike under an attack_shipping plan on the player's ships
##   scenario:<id>:<cap s>   a shipped scenario, the AI on both sides
const CASES := {
	"transit": ["flyby", "rfn_ffg_admiral_grigorovich:10000:0:usn_fighter_fa18e"],
	"press_on": ["flyby", "rfn_ffg_admiral_grigorovich:10000:0:usn_fighter_fa18e:press"],
	"turn_away": ["standoff", "pla_ddg_type052d:usn_fighter_fa18e:160:60:leave"],
	"standoff": ["standoff", "pla_ddg_type052d:usn_fighter_fa18e:160:60"],
	"helo": ["helo", "15:500:rfn_ffg_admiral_grigorovich:usn_helo_mh60r"],
	"helo_leave": ["helo", "15:500:rfn_ffg_admiral_grigorovich:usn_helo_mh60r:leave"],
	"bvr": ["bvr", "usn_fighter_fa18e:rfn_fighter_su35s:2"],
	"bvr_mirror": ["bvr", "usn_fighter_fa18e:usn_fighter_fa18e:2"],
	"large": ["flyby", "pla_ddg_type052d:8000:0:usn_mpa_p8a"],
	"large_edge": ["flyby", "rfn_ffg_admiral_gorshkov:8000:15:usn_mpa_p8a"],
	"raid": ["raid", "pla_ddg_type055+pla_ddg_type052d+pla_ddg_type052d:usn_ffg_constellation+usn_lpd_san_antonio:18"],
	"airraid": ["airraid", "4:rfn_strike_su34:usn_ddg_arleigh_burke_iia+usn_cg_ticonderoga"],
	"aegis_bastion": ["scenario", "aegis_bastion:5400"],
	"taiwan_strait": ["scenario", "pacific_02_taiwan_strait:5400"],
	"tartus": ["scenario", "med_01_tartus:5400"],
}

var tree: SceneTree
var clock: Node
var sim: Simulation
var trace := false

# One trial's log.
var _shots: Dictionary = {}  # Weapon -> record
var _rounds: Array = []
var _aircraft: Dictionary = {}  # Unit -> record
var _ship_hits := {}  # faction -> hits by anti-ship rounds
var _asm := {}  # faction fired on -> {fired, hit, intercepted, decoyed, other}


func run(t: SceneTree) -> int:
	tree = t
	var args := {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			args[a.get_slice("=", 0).trim_prefix("--")] = a.substr(a.find("=") + 1)
	if OS.get_cmdline_user_args().has("--list"):
		for name: String in CASES:
			print("%s %s %s" % [name, CASES[name][0], CASES[name][1]])
		return 0
	trace = OS.get_cmdline_user_args().has("--trace")
	var name := str(args.get("case", ""))
	if not CASES.has(name):
		print("[air] unknown case '%s'" % name)
		return 2
	clock = tree.root.get_node("SimClock")
	var debug: Node = tree.root.get_node_or_null("Debug")
	if debug != null:
		debug.log_events = false
	clock.set_paused(true)
	var span := str(args.get("seeds", "1-4")).split("-")
	var first := int(span[0])
	var last := int(span[1]) if span.size() > 1 else first
	for index in range(first, last + 1):
		_trial(name, index)
	return 0


## The seed of the Nth trial. Not N itself: the simulation's generators give neighbouring seeds
## related opening draws (over seeds 1 to 16 the third draw is under 0.2 seven times), and a duel
## that turns on two or three rolls then reads well off the chance it was rolled at.
static func trial_seed(index: int) -> int:
	return hash("air survivability %d" % index) & 0x3FFFFFFF


# --- Building a duel ------------------------------------------------------------------------------

static func _ship(platform: String, callsign: String, faction: String, pos: Vector2, heading := 0.0) -> Dictionary:
	return {"platform": platform, "callsign": callsign, "faction": faction, "position_nm": [pos.x, pos.y], "heading_deg": heading, "speed_kn": 10.0}


static func _air(platform: String, callsign: String, faction: String, pos: Vector2, heading := 0.0) -> Dictionary:
	return {"platform": platform, "callsign": callsign, "faction": faction, "position_nm": [pos.x, pos.y], "heading_deg": heading, "speed_kn": DataDB.platform(platform).cruise_speed_kn}


func _unit(callsign: String) -> Unit:
	for u in sim.unit_manager.units:
		if u.callsign == callsign:
			return u
	return null


func _order(callsign: String, o: Order) -> void:
	var u := _unit(callsign)
	if u != null:
		sim.unit_manager.issue_order(u, o)


func _trial(name: String, index: int) -> void:
	var seed := trial_seed(index)
	var kind: String = CASES[name][0]
	var p: PackedStringArray = str(CASES[name][1]).split(":")
	var units: Array = []
	var plans: Array = []
	var orders: Array = []  # [callsign, Order], given once the scenario is loaded
	var autopilot := false
	var cap := 1800.0
	var subjects: Array = []  # callsigns whose loss is the case's result; empty: every aircraft
	var leave_to := Vector2.INF  # standoff with `leave`: where the subject is sent when first fired on
	var scenario_path := ""
	match kind:
		"flyby":
			var off := float(p[2])
			units.append(_ship(p[0], "Red Ship", "RED", Vector2.ZERO))
			units.append(_air(p[3], "Blue 1", "BLUE", Vector2(off, -100), 0))
			if p.size() > 4 and p[4] == "press":
				units[-1]["auto_evade"] = false
			orders.append(["Blue 1", Order.set_altitude(float(p[1]))])
			orders.append(["Blue 1", Order.move(Vector2(off, 100))])
			cap = 200.0 / DataDB.platform(p[3]).cruise_speed_kn * 3600.0 + 600.0
			subjects = ["Blue 1"]
		"standoff":
			var start := float(p[2])
			units.append(_ship(p[0], "Red Ship", "RED", Vector2.ZERO))
			units.append(_air(p[1], "Blue 1", "BLUE", Vector2(0, -start), 0))
			orders.append(["Blue 1", Order.move(Vector2(0, -float(p[3])))])
			orders.append(["Blue 1", Order.move(Vector2(0, -start * 1.5), true)])
			cap = (start * 2.5 - float(p[3]) * 2.0) / DataDB.platform(p[1]).cruise_speed_kn * 3600.0 + 600.0
			subjects = ["Blue 1"]
			if p.size() > 4 and p[4] == "leave":
				leave_to = Vector2(0, -start * 1.5)
		"helo":
			var d := float(p[0])
			units.append(_ship(p[2], "Red Ship", "RED", Vector2.ZERO))
			units.append(_air(p[3], "Blue 1", "BLUE", Vector2(d, -3), 0))
			orders.append(["Blue 1", Order.set_altitude(float(p[1]))])
			var box: Array[Vector2] = [Vector2(d, 3), Vector2(d + 3, 3), Vector2(d + 3, -3), Vector2(d, -3)]
			orders.append(["Blue 1", Order.patrol(box)])
			subjects = ["Blue 1"]
			if p.size() > 4 and p[4] == "leave":
				leave_to = Vector2(40, 0)
		"bvr":
			autopilot = true
			for i in int(p[2]):
				var blue := _air(p[0], "Blue %d" % (i + 1), "BLUE", Vector2(i * 2.0, -80), 0)
				var red := _air(p[1], "Red %d" % (i + 1), "RED", Vector2(i * 2.0, 80), 180)
				blue["patrol_nm"] = [[i * 2.0, 80], [i * 2.0, -80]]
				red["patrol_nm"] = [[i * 2.0, -80], [i * 2.0, 80]]
				units.append(blue)
				units.append(red)
		"raid":
			var k := 0
			for sp: String in p[0].split("+"):
				units.append(_ship(sp, "Red Ship %d" % (k + 1), "RED", Vector2(k * 4.0, float(p[2])), 180.0))
				k += 1
			k = 0
			for sp: String in p[1].split("+"):
				units.append(_ship(sp, "Blue Ship %d" % (k + 1), "BLUE", Vector2(k * 4.0, 0)))
				k += 1
			# The raiders need a fix on the group to shoot at: its radars are on, and so are theirs.
			cap = 2400.0
		"airraid":
			var k := 0
			for sp: String in p[2].split("+"):
				units.append(_ship(sp, "Blue Ship %d" % (k + 1), "BLUE", Vector2(k * 4.0, 0)))
				k += 1
			for i in int(p[0]):
				var striker := _air(p[1], "Red %d" % (i + 1), "RED", Vector2(i * 2.0, 170), 180)
				striker["ai_plan"] = "raid"
				striker["patrol_nm"] = [[0, 0]]
				units.append(striker)
			plans = [{"id": "raid", "faction": "RED", "kind": "attack_shipping", "objective_nm": [0, 0], "area_radius_nm": 60, "budget": 8, "assess_s": 300, "threat_nm": 15}]
			cap = 3600.0
		"scenario":
			autopilot = true
			scenario_path = "res://data/scenarios/%s.json" % p[0]
			cap = float(p[1])
	if scenario_path == "":
		var recognition := {"BLUE": {}, "RED": {}}
		for ud: Dictionary in units:
			recognition["RED" if ud["faction"] == "BLUE" else "BLUE"][ud["platform"]] = "HOSTILE"
		var scenario := {"id": "air_bench", "name": name, "player_faction": "BLUE", "seed": seed, "recognition_affiliations": recognition,
			"ai_plans": plans, "map": {"center_nm": [0, 0], "extent_nm": 400}, "units": units,
			"objectives": {"victory": [{"id": "finish", "type": "time_elapsed", "seconds": 100000}]}}
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://air_bench"))
		scenario_path = "user://air_bench/duel_%d.json" % OS.get_process_id()
		var f := FileAccess.open(scenario_path, FileAccess.WRITE)
		f.store_string(JSON.stringify(scenario))
		f.close()
	sim = Simulation.new()
	sim.seed_override = seed
	sim.ai_plays_player = autopilot
	tree.root.add_child(sim)
	if not sim.load_scenario(scenario_path):
		print("[air] %s" % JSON.stringify({"case": name, "trial": index, "seed": seed, "error": "scenario did not load"}))
		return
	_attach()
	for e: Array in orders:
		_order(e[0], e[1])
	while clock.sim_time < cap:
		clock.advance(1.0)
		if leave_to.is_finite() and _aircraft.has(_unit("Blue 1")):
			_order("Blue 1", Order.move(leave_to))
			leave_to = Vector2.INF
		if kind == "scenario" and sim.mission_manager.result != MissionManager.Result.RUNNING:
			break
		if not subjects.is_empty() and _subjects_done(subjects, kind):
			break
	_finish(name, index, seed, subjects)
	_detach()
	tree.root.remove_child(sim)
	sim.free()
	sim = null


## A duel ends early once its subject is lost, or is clear and nothing is in the air at it.
func _subjects_done(subjects: Array, kind: String) -> bool:
	for callsign: String in subjects:
		var u := _unit(callsign)
		if u != null and u.alive:
			if not sim.weapon_manager.in_flight.is_empty():
				return false
			if kind == "helo" and u.position.x < 38.0:
				return false
			# Past the ship and well clear of it, or home again.
			if kind == "flyby" and u.position.y < 95.0:
				return false
			if kind == "standoff" and (u.position.y > -150.0 or u.heading_deg < 90.0 or u.heading_deg > 270.0):
				return false
	return true


# --- The log --------------------------------------------------------------------------------------

func _attach() -> void:
	_shots = {}
	_rounds = []
	_aircraft = {}
	_ship_hits = {}
	_asm = {}
	sim.weapon_manager.weapon_fired.connect(_on_fired)
	sim.weapon_manager.weapon_resolved.connect(_on_resolved)
	sim.weapon_manager.unit_destroyed.connect(_on_destroyed)
	clock.tick.connect(_on_tick)


func _detach() -> void:
	clock.tick.disconnect(_on_tick)


## How the bench names an airframe's kind. The catalogue's own answer where the build has one.
static func air_class(spec: PlatformSpec) -> String:
	if spec.has_method("air_class"):
		return spec.call("air_class")
	if spec.can_hover:
		return "rotary"
	if spec.health <= 10.0:
		return "small"
	return "fighter" if spec.max_speed_kn >= 550.0 and not spec.category.contains("bomber") else "large"


## Weapon family, for the per-round chance table: by type, guidance and reach.
static func family(spec: WeaponSpec) -> String:
	var heat := spec.guidance.contains("infrared")
	if spec.type == "aam":
		return "AAM infra-red" if heat else "AAM radar"
	if spec.type == "sam":
		if heat:
			return "SAM infra-red"
		return "SAM area (40 nm+)" if spec.max_range_nm >= 40.0 else ("SAM medium" if spec.max_range_nm > 11.0 else "SAM point")
	return spec.type


func _record(a: Unit) -> Dictionary:
	if not _aircraft.has(a):
		_aircraft[a] = {"callsign": a.callsign, "platform": a.spec.id, "class": air_class(a.spec), "faction": a.faction,
			"rounds_at": 0, "hits": 0, "first_shot_s": -1.0, "lost_s": -1.0, "lost": false, "killer": "", "state": 0, "warned": false, "defended": false}
	return _aircraft[a]


func _on_fired(w: Weapon) -> void:
	if w.intercept_target != null or w.target_track == null:
		return
	var target: Unit = w.target_track.truth
	if target == null:
		return
	if not target.is_aircraft():
		if w.spec.type == "asm":
			_asm_count(target.faction, "fired")
			_shots[w] = {"asm": true, "at": target.faction}
		return
	if w.spec.is_gun() or w.spec.type == "ciws":
		return
	if trace:
		var tk := w.target_track
		print("[fire] %5.0f %s at %s d=%.1f kin=%s spd=%.0f crs=%.0f cls=%d known=%s nez=%.1f tgt_hdg=%.0f tgt_spd=%.0f ev=%.1f" % [clock.sim_time, w.spec.id, target.callsign, w.shooter.position.distance_to(tk.position), tk.has_kinematics, tk.speed_kn, tk.course_deg, tk.classification, tk.known_class, Combat.air_no_escape_range_nm(w.spec, tk, w.shooter.position), target.heading_deg, target.speed_kn, target.evasion_remaining_s])
	var record := _record(target)
	record["rounds_at"] += 1
	if float(record["first_shot_s"]) < 0.0:
		record["first_shot_s"] = clock.sim_time
	_shots[w] = {"weapon": w.spec.id, "family": family(w.spec), "shooter": w.shooter.callsign, "target": target.callsign, "class": record["class"],
		"fired_s": clock.sim_time, "launch_nm": w.shooter.position.distance_to(target.position), "reach_nm": w.spec.max_range_nm,
		"warned": false, "pk": -1.0, "sampled_pk": -1.0, "defending": false, "target_unit": target}


func _asm_count(faction: String, key: String) -> void:
	if not _asm.has(faction):
		_asm[faction] = {"fired": 0, "hit": 0, "miss": 0, "intercepted": 0, "decoyed": 0, "other": 0}
	_asm[faction][key] += 1


## Each tick while a round flies: whether its target has been warned of it, and what the chance
## would be if it arrived now (the only record of the chance a build without Weapon.roll_pk leaves).
func _on_tick(_dt: float) -> void:
	for w: Weapon in _shots:
		var r: Dictionary = _shots[w]
		if r.has("asm") or w.phase == Weapon.Phase.DEAD:
			continue
		var target: Unit = w.acquired if w.acquired != null else r["target_unit"]
		if target == null or not target.alive or not target.is_aircraft():
			continue
		if sim.threat_manager.visible_to(target, w):
			r["warned"] = true
			_record(target)["warned"] = true
		if target.in_flight():
			r["sampled_pk"] = Combat.hit_probability(w.spec, target, w.distance_flown_nm)
			r["defending"] = target.evasion_remaining_s > 0.0
			if r["defending"]:
				_record(target)["defended"] = true


func _on_resolved(w: Weapon) -> void:
	if not _shots.has(w):
		return
	var r: Dictionary = _shots[w]
	_shots.erase(w)
	if r.has("asm"):
		match w.dead_reason:
			"HIT":
				_asm_count(r["at"], "hit")
			"MISS":
				_asm_count(r["at"], "miss")
			"INTERCEPTED":
				_asm_count(r["at"], "intercepted")
			"DECOYED":
				_asm_count(r["at"], "decoyed")
			_:
				_asm_count(r["at"], "other")
		return
	var rolled: Variant = w.get("roll_pk")
	var same_pass: bool = w.get("same_pass") == true
	var at_roll := w.dead_reason in ["HIT", "MISS", "PRISM GUARD"] and not same_pass
	if at_roll:
		r["pk"] = float(rolled) if rolled != null and float(rolled) >= 0.0 else float(r["sampled_pk"])
	var hit_unit: Unit = w.acquired if w.acquired != null else r["target_unit"]
	r["reason"] = "SAME PASS" if same_pass else w.dead_reason
	r["flown_share"] = w.distance_flown_nm / maxf(w.spec.max_range_nm, 0.001)
	r["flight_s"] = clock.sim_time - float(r["fired_s"])
	r["impact"] = at_roll or same_pass
	if w.dead_reason == "HIT" and hit_unit != null and hit_unit.is_aircraft():
		_record(hit_unit)["hits"] += 1
	r.erase("target_unit")
	_rounds.append(r)
	if trace:
		print("[tr] %5.0f %s at %s: %s pk=%.2f flown=%.0f%% defending=%s warned=%s alt=%.0f" % [clock.sim_time, r["weapon"], r["target"], r["reason"], r["pk"], float(r["flown_share"]) * 100.0, r["defending"], r["warned"], hit_unit.altitude_m if hit_unit != null else -1.0])


func _on_destroyed(u: Unit, killer_faction: String) -> void:
	if not u.is_aircraft():
		return
	var record := _record(u)
	record["lost"] = true
	record["lost_s"] = clock.sim_time
	record["killer"] = killer_faction
	if trace:
		print("[tr] %5.0f %s LOST" % [clock.sim_time, u.callsign])


func _finish(name: String, index: int, seed: int, subjects: Array) -> void:
	var aircraft: Array = []
	for a: Unit in _aircraft:
		var record: Dictionary = _aircraft[a]
		var state: Variant = a.get("air_damage")
		record["state"] = int(state) if state != null else (1 if a.alive and a.health < a.spec.health else 0)
		record["health"] = a.health / maxf(a.spec.health, 0.001)
		record["subject"] = subjects.is_empty() or subjects.has(a.callsign)
		aircraft.append(record)
	var ships := {}
	for u in sim.unit_manager.units:
		if u.is_aircraft() or u.spec.domain == "land":
			continue
		if not ships.has(u.faction):
			ships[u.faction] = {"ships": 0, "lost": 0, "damaged": 0}
		ships[u.faction]["ships"] += 1
		if not u.alive:
			ships[u.faction]["lost"] += 1
		elif u.health < u.spec.health:
			ships[u.faction]["damaged"] += 1
	print("[air] %s" % JSON.stringify({"case": name, "trial": index, "seed": seed, "end_s": clock.sim_time, "aircraft": aircraft, "rounds": _rounds, "asm": _asm, "ships": ships}))

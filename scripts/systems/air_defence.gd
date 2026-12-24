class_name AirDefence
## Automatic layered self-defence. Ships defend themselves without player orders: the player
## decides emissions, position and magazines, not individual interception shots.
##
## A ship on manual missile defence (`Unit.auto_air_defence` off, the Classic option) keeps its
## area SAMs for the rounds the commander orders intercepted (`order_intercept`, which marks them
## in `Weapon.intercept_cleared`); once cleared, a round is engaged by the same layers, limits and
## fire-control channels as automatic defence would use. An intercept order that names no round is
## a clearance for the raid: it stands for the rounds that arrive later too, until the sky has been
## quiet for RAID_QUIET_S or the ship is put on weapons hold. What stays automatic: the ship's
## self-defence weapons (`WeaponSpec.is_self_defence`: the close-in guns and the point-defence
## missiles), and chaff and flares, which follow `auto_countermeasures` as before. Torpedo defence
## is not affected: the option is about missiles.
##
## Weapons hold stops a ship attacking. It does not stop it defending: interceptors are fired only
## at weapons in flight, and a ship on hold fires them at rounds threatening the force as any other
## would. Hold does withdraw the commander's clearances under manual defence, so the missiles that
## wait for an order go back to waiting.
##
## The doctrine is to defend the ship, not an allowance. What is limited is the number of
## interceptors in the air at one round across the whole force, never the rounds ever fired at it:
## a round that survives is shot at again for as long as it flies. Where time allows the force
## shoots, looks and shoots again; a second round goes up at once only when the first would leave
## no time for another look. Each ship answers with the cheapest layer that can still reach the
## round with that time in hand, so the area missiles are kept for what the point layer cannot
## cover, and rounds built for ballistic targets are kept for them while one is held or the
## magazine is low. Close-in guns fire every time they have cycled while a round is in reach.

const CPA_THREAT_NM := 3.0  # a round passing wider than this is not treated as inbound
const MAX_INTERCEPTORS_PER_THREAT := 2  # in the air against one round at any moment, across the force
## Seconds a round must still have to run, after the interceptors going for it have met it, for the
## force to see the result and get another one out to it. GAMEPLAY_ESTIMATE.
const SECOND_LOOK_S := 10.0
## Rounds of a ballistic-capable missile a ship keeps back from cruise missiles while it has
## anything else that can take them. GAMEPLAY_ESTIMATE.
const BALLISTIC_RESERVE_ROUNDS := 8
## Seconds with no inbound round held after which a clearance to engage the raid lapses.
## GAMEPLAY_ESTIMATE.
const RAID_QUIET_S := 120.0


## What a side can say of an unseen seeker: how far abeam of its course a round of each kind may
## still find a ship, and how far off one is worth weighing at all. GAMEPLAY_ESTIMATE, by category:
## the exact weapon is not known, so neither are its own figures.
const SEEKER_BASKET_NM := {"missile": 6.0, "ballistic": 6.0, "air_missile": 5.0, "torpedo": 3.0, "shell": 3.0}
const NOMINAL_REACH_NM := {"missile": 300.0, "ballistic": 800.0, "air_missile": 80.0, "torpedo": 25.0, "shell": 15.0}
## A round placed once, with no course yet, is taken as coming at the nearest ship inside this.
const FIRST_LOOK_NM := 40.0
const SAME_LINE_NM := 0.5
## A bearing moving slower than this has the listener on the round's track. A torpedo is slower and
## its bearing with it.
const STEADY_BEARING_DEG_S := {"torpedo": 0.015}
const STEADY_BEARING_OTHER_DEG_S := 0.1
const SURE_LOOKS := 3
const NOT_HELD := "That weapon is not held on this unit's picture"


## Closest point of approach of a reported round to `u`, as {cpa_nm, time_s}. Time is negative when
## it has already passed.
static func closest_approach(u: Unit, r: ThreatReport, now: float) -> Dictionary:
	var uv := Geo.heading_to_vector(u.heading_deg) * Geo.knots_to_nm_per_s(u.speed_kn)
	return _relative_approach(r.position_at(now) - u.position, r.velocity() - uv)


static func _relative_approach(rel_pos: Vector2, rel_vel: Vector2) -> Dictionary:
	var speed2 := rel_vel.length_squared()
	if speed2 < 1e-12:
		return {"cpa_nm": rel_pos.length(), "time_s": 0.0}
	var t := -rel_pos.dot(rel_vel) / speed2
	if t < 0.0:
		return {"cpa_nm": rel_pos.length(), "time_s": t}
	return {"cpa_nm": (rel_pos + rel_vel * t).length(), "time_s": t}


## Whether a round of this kind could be meant for this unit at all. No anti-air missile can hurt a
## ship, and nothing else chases an aircraft in flight.
static func may_be_after(r: ThreatReport, u: Unit) -> bool:
	match r.category:
		"air_missile":
			return u.in_flight()
		"torpedo":
			return u.needs_sea_room()
	return not u.in_flight() and not u.submerged()


## Which of a side's units a reported round seems to be coming for: {unit, confidence}, empty when it
## threatens nobody. Worked from how it moves and nothing else. "probable" when its course runs in
## on one ship and on no other nearly as well; "possible" for a first look, a bearing or a choice of
## ships. `candidates` are the units the picture knows the places of.
static func assess(r: ThreatReport, now: float, candidates: Array[Unit], velocities: Dictionary = {}) -> Dictionary:
	if not r.has_place():
		return _assess_bearing(r, candidates)
	var at := r.position_at(now)
	if not r.has_kinematics:
		var nearest: Unit = null
		var least := FIRST_LOOK_NM
		for u: Unit in candidates:
			if may_be_after(r, u) and u.position.distance_to(at) < least:
				nearest = u
				least = u.position.distance_to(at)
		return {"unit": nearest, "confidence": "possible"} if nearest != null else {}
	var gate := maxf(CPA_THREAT_NM, float(SEEKER_BASKET_NM.get(r.category, CPA_THREAT_NM)))
	var reach := float(NOMINAL_REACH_NM.get(r.category, 300.0))
	var velocity := r.velocity()
	var best: Unit = null
	var best_cpa := INF
	var best_time := INF
	var next_cpa := INF
	for u: Unit in candidates:
		if not may_be_after(r, u) or u.position.distance_to(at) > reach:
			continue
		var uv: Vector2 = velocities[u] if velocities.has(u) else Geo.heading_to_vector(u.heading_deg) * Geo.knots_to_nm_per_s(u.speed_kn)
		var cpa := _relative_approach(at - u.position, velocity - uv)
		if float(cpa["time_s"]) <= 0.0:
			continue
		var miss := float(cpa["cpa_nm"])
		if miss > gate:
			next_cpa = minf(next_cpa, miss)
			continue
		# Of two ships about equally on its course, the one it comes to first.
		if best == null or miss < best_cpa - SAME_LINE_NM or (miss < best_cpa + SAME_LINE_NM and float(cpa["time_s"]) < best_time):
			next_cpa = minf(next_cpa, best_cpa)
			best = u
			best_cpa = miss
			best_time = cpa["time_s"]
		else:
			next_cpa = minf(next_cpa, miss)
	if best == null:
		return {}
	var sure := best_cpa <= CPA_THREAT_NM * 0.5 and next_cpa - best_cpa >= 1.0 and r.looks >= SURE_LOOKS and r.active()
	return {"unit": best, "confidence": "probable" if sure else "possible"}


## A bearing says nothing of range, but one that holds steady at a listener is what a round coming at
## her sounds like. Of several listeners it is taken as after the one whose bearing moves least; one
## heard loud is close enough to be hers whatever it does. Until anyone has listened long enough to
## tell, the ship whose line is shown takes a missile as hers. A torpedo is minutes away and gives her
## the time to listen first: a hunter that ran from each one she heard would never reach the boat that
## is firing them at somebody else. When every bearing drifts it is passing.
static func _assess_bearing(r: ThreatReport, candidates: Array[Unit]) -> Dictionary:
	if r.bearing_s < 0.0:
		return {}
	var steady := float(STEADY_BEARING_DEG_S.get(r.category, STEADY_BEARING_OTHER_DEG_S))
	var best: Unit = null
	var least := INF
	var too_soon: Unit = null
	for u: Unit in candidates:
		if not r.listeners.has(u.id) or not may_be_after(r, u):
			continue
		var line: Array = r.listeners[u.id]
		if r.last_seen_s - float(line[2]) > ThreatReport.HOLDER_SILENT_S:
			continue
		var drift := r.drift_deg_s(u.id)
		if bool(line[4]):
			drift = minf(drift, 0.0)
		if is_inf(drift):
			if r.category != "torpedo" and (too_soon == null or u.id == r._bearing_unit_id):
				too_soon = u
		elif drift <= steady and drift < least:
			best = u
			least = drift
	if best == null:
		best = too_soon
	return {"unit": best, "confidence": "possible"} if best != null else {}


## A torpedo known only by its bearing is put down to one ship. The others that hear it loud, each of
## which has to act as if it were hers.
static func others_hearing_loud(unit_manager: UnitManager, r: ThreatReport, first: Unit, faction: String) -> Array[Unit]:
	var out: Array[Unit] = []
	if r.category != "torpedo" or r.has_place() or r.listeners.size() < 2:
		return out
	for u: Unit in _known_units(unit_manager, faction, r.holder):
		if u != first and may_be_after(r, u) and heard_loud(r, u):
			out.append(u)
	return out


## Whether this unit is hearing the round loud.
static func heard_loud(r: ThreatReport, u: Unit) -> bool:
	var line: Array = r.listeners.get(u.id, [])
	return not line.is_empty() and bool(line[4]) and r.last_seen_s - float(line[2]) <= ThreatReport.HOLDER_SILENT_S


## Which of the faction's units a report threatens, or null.
static func threatened_unit(unit_manager: UnitManager, faction: String, r: ThreatReport, now := 0.0) -> Unit:
	return assess(r, now, _known_units(unit_manager, faction, r.holder)).get("unit")


## Own units whose places a picture knows: for one unit's own, itself; for the shared one, everybody
## but a boat below the surface and out of touch.
static func _known_units(unit_manager: UnitManager, faction: String, holder: Unit = null) -> Array[Unit]:
	var out: Array[Unit] = []
	if holder != null:
		if holder.is_engageable():
			out.append(holder)
		return out
	for u: Unit in unit_manager.tick_roster().active:
		if u.faction == faction and u.is_engageable() and (u.datalink_connected() or not u.submerged()):
			out.append(u)
	return out


## Reported rounds threatening this faction, most urgent first: {report, weapon, target, confidence,
## time_s}. `weapon` is the round itself, for launching at and nothing else; displays never see it.
## `time_s` is INF while no place and speed are held. With `observer`, only what that unit has to go
## by. Only rounds held this cycle count, unless `unseen` asks for the coasting and stale as well,
## for the displays: nobody fires at a round he has lost.
static func inbound_threats(unit_manager: UnitManager, threat_manager: ThreatManager, faction: String, observer: Unit = null, unseen := false) -> Array:
	var held := threat_manager.reports(faction) if observer == null else threat_manager.reports_for(observer)
	var out: Array = []
	var known := {}  # picture -> the units it can weigh
	var velocities := {}
	var now := threat_manager.now_s
	for r: ThreatReport in held:
		if not r.active() and not unseen:
			continue
		if not known.has(r.picture):
			known[r.picture] = _known_units(unit_manager, faction, r.holder)
			for u: Unit in known[r.picture]:
				velocities[u] = Geo.heading_to_vector(u.heading_deg) * Geo.knots_to_nm_per_s(u.speed_kn)
		var seems := assess(r, now, known[r.picture], velocities)
		if seems.is_empty():
			continue
		var victim: Unit = seems["unit"]
		if observer != null and observer != victim and others_hearing_loud(unit_manager, r, victim, faction).has(observer):
			victim = observer
		var w := threat_manager.round_for(r)
		if w == null and not unseen:
			continue
		out.append({"report": r, "weapon": w, "target": victim, "confidence": seems["confidence"], "time_s": r.likely_arrival_s(victim.position, now)})
	_sort_by_urgency(out)
	return out


## Imminent arrivals win first. Within one short arrival band a ship with nothing of its own to
## shoot with comes before one that can look after itself, then the high-value units. A round with no
## arrival time yet is ranked as a minute out, or as close when its seeker is loud.
static func _sort_by_urgency(entries: Array) -> void:
	var exposed := {}
	for e: Dictionary in entries:
		var u: Unit = e["target"]
		if not exposed.has(u):
			exposed[u] = u.defensive_weapons().is_empty()
		var t := float(e["time_s"])
		e["rank_s"] = t if is_finite(t) else (5.0 if (e["report"] as ThreatReport).close else 60.0)
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_band := floori(float(a["rank_s"]) / 15.0)
		var b_band := floori(float(b["rank_s"]) / 15.0)
		if a_band != b_band:
			return a_band < b_band
		var a_target: Unit = a["target"]
		var b_target: Unit = b["target"]
		if exposed[a_target] != exposed[b_target]:
			return exposed[a_target]
		if a_target.defence_priority != b_target.defence_priority:
			return a_target.defence_priority > b_target.defence_priority
		if a["rank_s"] != b["rank_s"]:
			return a["rank_s"] < b["rank_s"]
		return (a["report"] as ThreatReport).number < (b["report"] as ThreatReport).number)


## One defence cycle for every unit. Returns the number of interceptors launched.
##
## Ships defend the whole task force, not only themselves: any round closing on a consort is a
## valid target for a ship that can reach it. That is what makes an area-defence escort worth
## stationing near a thinner-skinned ship.
##
## The force allocates as one: the raid is worked through twice. On the first pass every inbound
## round with nothing in the air at it gets one interceptor from the best-placed ship that can take
## it; only then, on the second, are rounds with no time left for a look given their second, and
## the close-in guns their turn. Working one round at a time let the two nearest ships both shoot
## the first round while the second was not answered at all until a launcher came free. Within a
## pass a ship with a guidance channel to spare is asked before a nearer one that is saturated, so
## a raid spreads across the screen instead of queuing on one hull.
##
## `sides`, when given, limits the cycle to those sides' ships: each side's defence is its own, so
## the sides can be worked in different ticks of the second.
static func run_cycle(unit_manager: UnitManager, threat_manager: ThreatManager, weapon_manager: WeaponManager, now: float, sides: Array = []) -> int:
	if _quiet_sky(unit_manager, threat_manager, weapon_manager, sides) and _quiet_cycle(unit_manager, now, sides):
		# What the batch would have left behind: no batch open.
		weapon_manager.end_channel_batch()
		return 0
	weapon_manager.begin_channel_batch()
	var launched := 0
	var by_faction: Dictionary = {}
	for u in unit_manager.tick_roster().active:
		if (not sides.is_empty() and not sides.has(u.faction)) or not u.is_engageable():
			continue
		if u.raid_clearance_until_s >= 0.0 and (now > u.raid_clearance_until_s or u.roe == Unit.Roe.HOLD or u.auto_air_defence):
			u.raid_clearance_until_s = -1.0
		if not by_faction.has(u.faction):
			by_faction[u.faction] = []
		by_faction[u.faction].append(u)
	for faction: String in by_faction:
		# Ships on the link work the shared picture as one force. A ship off it has only what she
		# sees herself, answers it herself and knows only of her own missiles.
		var linked: Array = by_faction[faction].filter(func(u: Unit) -> bool: return u.datalink_connected())
		launched += _defend(linked, faction, null, unit_manager, threat_manager, weapon_manager, now)
		for u: Unit in by_faction[faction]:
			if not u.datalink_connected():
				launched += _defend([u], faction, u, unit_manager, threat_manager, weapon_manager, now)
	weapon_manager.end_channel_batch()
	return launched


## The cycle for the ships that share one picture: the linked force, or one ship alone.
static func _defend(force: Array, faction: String, alone: Unit, unit_manager: UnitManager, threat_manager: ThreatManager, weapon_manager: WeaponManager, now: float) -> int:
	if force.is_empty():
		return 0
	var inbound := inbound_threats(unit_manager, threat_manager, faction, alone if alone != null else force[0])
	_douse_defence_radars(force, inbound, unit_manager, now)
	if inbound.is_empty():
		return 0
	var launched := 0
	# Expiry and radar shutdown run even in a quiet cycle. Only the side
	# with an inbound report needs firing ranges and sorted magazines.
	var airborne := interceptors_airborne(weapon_manager, threat_manager, faction, alone)
	var missiles := {}  # unit -> its missile layers with rounds left, innermost first
	var guns := {}  # unit -> its close-in weapons with rounds left
	var reaches := {}
	for u: Unit in force:
		var layers: Array[WeaponSpec] = []
		var close_in: Array[WeaponSpec] = []
		var reach := 0.0
		for spec: WeaponSpec in u.defensive_weapons():
			reach = maxf(reach, spec.max_range_nm)
			if spec.type == "ciws":
				close_in.append(spec)
			else:
				layers.push_front(spec)
		missiles[u] = layers
		guns[u] = close_in
		reaches[u] = reach * reach
	var ballistic_held := _ballistic_among(inbound)
	_carry_raid_clearances(force, inbound, threat_manager, now)
	for pass_index in 2:
		var first_pass := pass_index == 0
		for entry: Dictionary in inbound:
			var w: Weapon = entry["weapon"]
			var r: ThreatReport = entry["report"]
			var target: Unit = entry["target"]
			if w.phase == Weapon.Phase.DEAD:
				continue
			# Chaff and flares were answered by DefensiveResponse earlier in the same step.
			# A radar the commander switched off is lit by the crew only for a round coming
			# at the ship herself, not to cover a consort.
			if first_pass and not target.radar_on and force.has(target):
				_light_radar_to_defend(target, r, w, unit_manager, weapon_manager, now)
			# A missile chasing an aircraft is the aircraft's to beat with countermeasures and a
			# hard turn; a ship spending interceptors on it is shooting at the wrong thing. And a
			# bearing is nothing to shoot along.
			if target.is_aircraft() or not r.placed_now():
				continue
			# Weapons hold is an order not to attack. A ship holding fire still defends itself
			# and its consorts against a round on its way in.
			var defenders: Array = _rank_defenders(force, r.position_at(now), w, reaches, weapon_manager).filter(func(u: Unit) -> bool: return u.can_fire())
			var tti := float(entry["time_s"])
			var up: Dictionary = airborne.get(w.id, {})
			var count := int(up.get("count", 0))
			# On the first pass the rounds nobody has answered come before any top-up.
			if r.has_kinematics and r.altitude_m >= 0.0 and (count == 0 or not first_pass):
				var shot := _missile_shot(defenders, r, w, tti, count, float(up.get("resolve_s", 0.0)), missiles, ballistic_held, weapon_manager, now)
				if not shot.is_empty() and weapon_manager.launch_interceptor(shot["unit"], shot["spec"], w, 1, now) > 0:
					airborne[w.id] = {"count": count + 1, "resolve_s": maxf(float(up.get("resolve_s", 0.0)), float(shot["meet_s"]))}
					launched += 1
			if not first_pass:
				for u: Unit in defenders:
					launched += _close_in_burst(u, r, w, guns[u], weapon_manager, now)
	return launched


static func _ballistic_among(inbound: Array) -> bool:
	for entry: Dictionary in inbound:
		if (entry["report"] as ThreatReport).category == "ballistic":
			return true
	return false


## A ship with its radar off that has the round inside a missile layer guided by that radar.
## Unless the commander ordered it radar silent, the crew lights the radar and fights, as any crew
## would with a missile on its way in; under the silent order it holds fire and says so once a raid.
## A seeker heard on a bearing is lit up for whatever its range: it is transmitting, so it is near.
static func _light_radar_to_defend(u: Unit, r: ThreatReport, w: Weapon, unit_manager: UnitManager, weapon_manager: WeaponManager, now: float) -> void:
	if not u.has_radar() or u.submerged() or not u.can_fire() or float(u.components.get("sensors", 1.0)) <= 0.15:
		return
	var d := u.position.distance_to(r.position_at(now)) if r.has_place() else -1.0
	var wanted := false
	for spec: WeaponSpec in u.defensive_weapons():
		if spec.requires_radar_support() and built_for(spec, r) and engages_guided(u, w, spec) \
				and (d < 0.0 or (d >= spec.min_range_nm and d <= spec.max_range_nm)):
			wanted = true
			break
	if not wanted:
		return
	if u.emcon == Unit.Emcon.SILENT:
		if u.silent_hold_reported_s < 0.0 or now - u.silent_hold_reported_s > RAID_QUIET_S:
			weapon_manager.self_defence_emcon.emit(u, false)
		u.silent_hold_reported_s = now
		return
	var order := Order.activate_radar()
	order.origin = "crew"
	if unit_manager.issue_order(u, order):
		u.radar_lit_for_defence_s = now
		weapon_manager.self_defence_emcon.emit(u, true)


## Whether no side this cycle works holds a round in its threat picture: then nothing is inbound
## to anyone and the cycle has only its housekeeping to do (_quiet_cycle).
static func _quiet_sky(unit_manager: UnitManager, threat_manager: ThreatManager, weapon_manager: WeaponManager, sides: Array) -> bool:
	for faction: String in weapon_manager.roster_factions(unit_manager):
		if (sides.is_empty() or sides.has(faction)) and not threat_manager.get_threats(faction).is_empty():
			return false
	return true


## run_cycle with nothing inbound for any side: the raid clearances that have lapsed are withdrawn
## and the radars lit for defence put out once their quiet time has run, exactly as the full cycle
## would, but only the few units with either mark set are looked at closely rather than every unit
## on the roster. The full cycle puts the radars out side by side, so when lit radars belong to more
## than one side this gives up (false) and leaves it to the full cycle, which repeats the clearance
## step harmlessly.
static func _quiet_cycle(unit_manager: UnitManager, now: float, sides: Array) -> bool:
	var lit: Array[Unit] = []
	var lit_faction := ""
	for u in unit_manager.tick_roster().active:
		if u.raid_clearance_until_s < 0.0 and u.radar_lit_for_defence_s < 0.0:
			continue
		if (not sides.is_empty() and not sides.has(u.faction)) or not u.is_engageable():
			continue
		if u.raid_clearance_until_s >= 0.0 and (now > u.raid_clearance_until_s or u.roe == Unit.Roe.HOLD or u.auto_air_defence):
			u.raid_clearance_until_s = -1.0
		if u.radar_lit_for_defence_s >= 0.0:
			if lit.is_empty():
				lit_faction = u.faction
			elif u.faction != lit_faction:
				return false
			lit.append(u)
	_douse_defence_radars(lit, [], unit_manager, now)
	return true


## How long a radar the crew lit to fight a round stays on once nothing more is coming at the
## ship, so the next round of the same raid is not met by a dark set. GAMEPLAY_ESTIMATE.
const DEFENCE_RADAR_QUIET_S := 30.0


## A radar the crew lit against a round coming at the ship goes dark again once the threat has
## passed, as the commander had it, unless the commander has given a radar order since
## (WeaponManager clears the mark then).
static func _douse_defence_radars(force: Array, inbound: Array, unit_manager: UnitManager, now: float) -> void:
	for u: Unit in force:
		if u.radar_lit_for_defence_s < 0.0:
			continue
		for entry: Dictionary in inbound:
			if entry["target"] == u:
				u.radar_lit_for_defence_s = now
				break
		if now - u.radar_lit_for_defence_s < DEFENCE_RADAR_QUIET_S:
			continue
		u.radar_lit_for_defence_s = -1.0
		if u.radar_on:
			var order := Order.silence_radar()
			order.origin = "crew"
			unit_manager.issue_order(u, order)


## Defenders that can reach this round, best placed first: a ship already guiding against it or
## with a guidance channel free comes before a saturated one, then the nearest. Channel state is
## read from the cycle's cache, so this costs nothing extra per shot.
static func _rank_defenders(force: Array, at: Vector2, w: Weapon, reaches: Dictionary, weapon_manager: WeaponManager) -> Array:
	var out: Array = []
	var free := {}
	for u: Unit in force:
		if u.position.distance_squared_to(at) <= float(reaches[u]):
			out.append(u)
			free[u] = weapon_manager.channel_available(u, w)
	out.sort_custom(func(a: Unit, b: Unit) -> bool:
		if free[a] != free[b]:
			return free[a]
		return a.position.distance_squared_to(at) < b.position.distance_squared_to(at))
	return out


## Which of a side's ships currently have interceptors in the air against a reported round, in the
## order they fired. For the threat board: the commander sees who has it, not only how many are up.
static func engaging_units(weapon_manager: WeaponManager, r: ThreatReport) -> Array[Unit]:
	var out: Array[Unit] = []
	for w in weapon_manager.in_flight:
		if w.phase != Weapon.Phase.DEAD and w.faction == r.faction and r.chased_by(w) and shares(r, w.shooter) and not out.has(w.shooter):
			out.append(w.shooter)
	return out


## Whether whoever has this report also hears from this ship, and so knows what she has fired.
static func shares(r: ThreatReport, shooter: Unit) -> bool:
	return shooter != null and (shooter.datalink_connected() if r.holder == null else shooter == r.holder)


## The rounds of each missile type a ship keeps back for missiles rather than spend on aircraft,
## and the speed above which a closing aircraft is given a pair at once rather than one round and a
## look. GAMEPLAY_ESTIMATE.
const SAM_RESERVE_FOR_MISSILES := 4
const FAST_AIRCRAFT_KN := 400.0


## Weapons free means the ship fights: a commander's ship on Weapons Free with automatic air
## defence engages identified hostile aircraft that come inside its missile envelope without
## waiting for an attack order. The side keeps one round in the air at a track and launches nothing
## more at it until that round has done its work (shoot, look, shoot); a fast aircraft closing on
## the ship is given two together, since it will be overhead before a look and a second shot. The
## AI's sides already do this through their own controllers, so only the sides named here are
## stepped. Weapons Tight, Hold, manual missile defence (Classic) and anything not identified
## hostile are left to the commander. Reads only the ship's own picture; every shot goes through
## the ordinary envelope checks.
static func engage_hostile_aircraft(unit_manager: UnitManager, track_manager: TrackManager, weapon_manager: WeaponManager, now: float, factions: Array) -> int:
	if factions.is_empty() or track_manager == null:
		return 0
	var fired := 0
	weapon_manager.begin_channel_batch()
	for u: Unit in unit_manager.tick_roster().active:
		if not factions.has(u.faction) or not u.is_engageable() or u.is_aircraft():
			continue
		if u.roe != Unit.Roe.FREE or not u.auto_air_defence or not u.can_fire():
			continue
		var sams := false
		for spec: WeaponSpec in u.weapons:
			if spec.type == "sam" and spec.target_types.has("air") and u.magazine_count(spec.id) > SAM_RESERVE_FOR_MISSILES:
				sams = true
				break
		if not sams:
			continue
		for t: Track in track_manager.tracks_for(u):
			if t.domain != "air" or not t.confirmed_hostile() or t.status != Track.Status.ACTIVE or t.is_bearing_only() or t.confirmed_destroyed:
				continue
			# Rounds already flying or queued at the track, from any ship of the side.
			if weapon_manager.faction_commitment(u.faction, t) > 0:
				continue
			var salvo := aircraft_salvo(u, t)
			for spec: WeaponSpec in u.weapons_for_track(t):
				if spec.type != "sam" or u.magazine_count(spec.id) <= SAM_RESERVE_FOR_MISSILES:
					continue
				if own_aircraft_in_basket(unit_manager, u, spec, t):
					continue
				if not bool(weapon_manager.engagement_check(u, spec, t, now).get("ok", false)):
					continue
				var rounds := mini(salvo, u.magazine_count(spec.id) - SAM_RESERVE_FOR_MISSILES)
				if weapon_manager.launch(u, spec, t, rounds, now):
					fired += rounds
				break
	weapon_manager.end_channel_batch()
	return fired


## Rounds a ship sends together at a hostile aircraft: two at a fast one closing on it, else one.
static func aircraft_salvo(u: Unit, t: Track) -> int:
	if t.speed_kn < FAST_AIRCRAFT_KN:
		return 1
	var toward_ship := (u.position - t.position).normalized()
	return 2 if Geo.heading_to_vector(t.course_deg).dot(toward_ship) > 0.5 else 1


## How far above or below a hostile aircraft's held height an own aircraft is told apart from it
## on the height-finder, so that the two are not one merge on the scope. GAMEPLAY_ESTIMATE.
const MERGE_HEIGHT_SEPARATION_M := 1000.0


## An own aircraft close enough to the contact to be inside the round's seeker basket when it
## opens. A crew firing on its own initiative holds a shot into a merge it cannot sort out on the
## scope; the commander may still order it. The basket is drawn round the plot, widened by the
## plot's own error. Where the plot holds a height, an own aircraft well clear of it above or below
## (a helicopter low over the sea under a drone at height) is no merge.
static func own_aircraft_in_basket(unit_manager: UnitManager, shooter: Unit, spec: WeaponSpec, t: Track) -> bool:
	var reach := spec.acquisition_radius_nm() + maxf(t.position_error_nm, 0.0)
	for u: Unit in unit_manager.tick_roster().aircraft:
		if u == shooter or not u.alive or u.faction != shooter.faction or not u.in_flight() or u.position.distance_to(t.position) > reach:
			continue
		if t.altitude_m >= 0.0 and absf(u.altitude_m - t.altitude_m) > MERGE_HEIGHT_SEPARATION_M:
			continue
		return true
	return false


## Whether this ship may fire this missile at this round now: always on automatic defence, and
## always a self-defence missile; an area missile on manual defence only once the commander has
## ordered the round intercepted, and not while the ship is on weapons hold.
static func engages_guided(u: Unit, w: Weapon, spec: WeaponSpec) -> bool:
	if u.auto_air_defence or spec.is_self_defence():
		return true
	return u.roe != Unit.Roe.HOLD and w.intercept_cleared.has(u.id)


## A ship cleared to engage the raid is cleared for every round of it its picture comes to hold,
## and the clearance stands while rounds keep coming. Weapons hold takes back the clearances a
## ship was given round by round as well, so lifting it does not release missiles on an old order.
static func _carry_raid_clearances(force: Array, inbound: Array, threat_manager: ThreatManager, now: float) -> void:
	for u: Unit in force:
		if u.roe == Unit.Roe.HOLD and not u.auto_air_defence:
			for entry: Dictionary in inbound:
				(entry["weapon"] as Weapon).intercept_cleared.erase(u.id)
		if u.raid_clearance_until_s < 0.0:
			continue
		for entry: Dictionary in inbound:
			var w: Weapon = entry["weapon"]
			u.raid_clearance_until_s = now + RAID_QUIET_S
			if not w.intercept_cleared.has(u.id) and threat_rejection(u, entry["report"], threat_manager) == "":
				w.intercept_cleared.append(u.id)


## Inbound rounds an area missile is waiting on the commander for: held by a ship on manual
## defence that has a missile it may not fire at them unordered, and cleared for none. For the
## interface, which prompts for the intercept order while there are any.
static func awaiting_clearance(unit_manager: UnitManager, threat_manager: ThreatManager, faction: String) -> Array[Weapon]:
	var out: Array[Weapon] = []
	var manual: Array[Unit] = []
	for u: Unit in unit_manager.tick_roster().active:
		if u.faction == faction and u.is_engageable() and not u.auto_air_defence and intercept_rejection(u) == "":
			manual.append(u)
	if manual.is_empty():
		return out
	for entry: Dictionary in inbound_threats(unit_manager, threat_manager, faction):
		var w: Weapon = entry["weapon"]
		if (entry["target"] as Unit).is_aircraft():
			continue
		# A clearance held only by a lost, out-of-ammunition or disconnected ship
		# cannot answer this round for a consort that still has it on the plot.
		var waiting := false
		for u: Unit in manual:
			if not threat_manager.holds(u, entry["report"]) or not _waits_for_orders(u, entry["report"]):
				continue
			if w.intercept_cleared.has(u.id):
				waiting = false
				break
			waiting = true
		if waiting:
			out.append(w)
	return out


static func _waits_for_orders(u: Unit, r: ThreatReport) -> bool:
	for spec: WeaponSpec in u.defensive_weapons():
		if not spec.is_self_defence() and built_for(spec, r):
			return true
	return false


## Why this unit cannot be ordered to intercept, or "": its own state, before any round is named.
static func intercept_rejection(u: Unit) -> String:
	if u == null or not u.is_engageable():
		return "Select a deployed platform"
	if u.roe == Unit.Roe.HOLD:
		return "Weapons hold"
	var aboard := false
	for spec: WeaponSpec in u.weapons:
		if spec.is_interceptor() and (spec.target_types.has("missile") or spec.target_types.has("ballistic")):
			aboard = true
	if not aboard:
		return "No anti-missile weapons aboard"
	var loaded := false
	for spec: WeaponSpec in u.defensive_weapons():
		if spec.target_types.has("missile") or spec.target_types.has("ballistic"):
			loaded = true
	if not loaded:
		return "Interceptor magazines empty"
	if not u.can_fire():
		return "Launchers damaged"
	return ""


## Why this unit cannot be ordered to intercept this round, or "". Only rounds the unit's own
## picture holds can be named, and only ones its interceptors are built for. Nothing here says
## whether a round it has lost is still flying.
static func threat_rejection(u: Unit, r: ThreatReport, threat_manager: ThreatManager) -> String:
	if r == null or threat_manager == null or not threat_manager.holds(u, r) or not r.active():
		return NOT_HELD
	for spec: WeaponSpec in u.defensive_weapons():
		if built_for(spec, r):
			return ""
	return "No interceptor aboard can engage a %s" % ("torpedo" if r.category == "torpedo" else r.target_class() + " at that height")


## The commander's intercept order for one unit: clears it to engage `threat`, or with none named
## every inbound round its picture holds against the force and those of the same raid that come
## after (`Unit.raid_clearance_until_s`), and takes the first shot now when a layer has the round
## in reach and a channel free. Later shots come from the defence cycle, with the usual layering
## and limits. Returns {cleared, fired, reason}: how many rounds were cleared, how many
## interceptors left now, and why nothing was cleared.
static func order_intercept(u: Unit, threat: Weapon, unit_manager: UnitManager, threat_manager: ThreatManager, weapon_manager: WeaponManager, now: float) -> Dictionary:
	var why := intercept_rejection(u)
	if why != "":
		return {"cleared": 0, "fired": 0, "reason": why}
	var targets: Array[Weapon] = []
	var inbound := inbound_threats(unit_manager, threat_manager, u.faction, u)
	if threat != null:
		if threat.faction == u.faction:
			return {"cleared": 0, "fired": 0, "reason": "Not an inbound weapon"}
		why = threat_rejection(u, threat_manager.report_on(u, threat), threat_manager)
		if why != "":
			return {"cleared": 0, "fired": 0, "reason": why}
		targets.append(threat)
	else:
		for entry: Dictionary in inbound:
			if threat_rejection(u, entry["report"], threat_manager) == "":
				targets.append(entry["weapon"])
		if targets.is_empty():
			return {"cleared": 0, "fired": 0, "reason": "No inbound weapon this unit can engage is held"}
		if not u.auto_air_defence:
			u.raid_clearance_until_s = now + RAID_QUIET_S
	var fired := 0
	var airborne := interceptors_airborne(weapon_manager, threat_manager, u.faction, null if u.datalink_connected() else u)
	var victims := {}
	var ballistic_held := _ballistic_among(inbound)
	for entry: Dictionary in inbound:
		victims[entry["weapon"]] = float(entry["time_s"])
	var layers: Array[WeaponSpec] = []
	var guns: Array[WeaponSpec] = []
	for spec: WeaponSpec in u.defensive_weapons():
		if spec.type == "ciws":
			guns.append(spec)
		else:
			layers.push_front(spec)
	for w: Weapon in targets:
		if not w.intercept_cleared.has(u.id):
			w.intercept_cleared.append(u.id)
		var r := threat_manager.report_on(u, w)
		if r == null or not r.placed_now():
			continue  # cleared, and shot at as soon as it is more than a bearing
		var tti := float(victims.get(w, r.likely_arrival_s(u.position, now)))
		var up: Dictionary = airborne.get(w.id, {})
		if r.has_kinematics and r.altitude_m >= 0.0:
			var shot := _missile_shot([u], r, w, tti, int(up.get("count", 0)), float(up.get("resolve_s", 0.0)), {u: layers}, ballistic_held, weapon_manager, now)
			if not shot.is_empty():
				fired += weapon_manager.launch_interceptor(u, shot["spec"], w, 1, now)
		fired += _close_in_burst(u, r, w, guns, weapon_manager, now)
	return {"cleared": targets.size(), "fired": fired, "reason": ""}


## The most interceptors a ship's policy lets the force keep in the air at one round. Within it
## the cycle shoots, looks and shoots again while there is time to look.
static func guided_budget(u: Unit, tti_s: float) -> int:
	if u.defence_policy == "saturation":
		return 3
	if u.defence_policy == "conserve" and tti_s > 45.0:
		return 1
	return MAX_INTERCEPTORS_PER_THREAT


## Missiles a side has in the air at each round, and the time the last of them needs to reach it on
## the course held for it: round id -> {count, resolve_s}. A ship out of touch knows only her own.
static func interceptors_airborne(weapon_manager: WeaponManager, threat_manager: ThreatManager, faction: String, alone: Unit = null) -> Dictionary:
	var out: Dictionary = {}
	for w in weapon_manager.in_flight:
		if w.phase == Weapon.Phase.DEAD or w.intercept_target == null or w.spec.type != "sam" or w.faction != faction:
			continue
		if w.shooter == null or (w.shooter != alone if alone != null else not w.shooter.datalink_connected()):
			continue
		var threat := w.intercept_target
		var entry: Dictionary = out.get(threat.id, {"count": 0, "resolve_s": 0.0})
		entry["count"] = int(entry["count"]) + 1
		var r := threat_manager.report_chased(w)
		if r != null and r.has_place():
			entry["resolve_s"] = maxf(float(entry["resolve_s"]), meet_time_s(w.position, w.spec, r, threat_manager.now_s))
		out[threat.id] = entry
	return out


## Seconds an interceptor of this type needs from `from` to meet the round on the course held for
## it. INF when it cannot catch it.
static func meet_time_s(from: Vector2, spec: WeaponSpec, r: ThreatReport, now: float) -> float:
	var speed := Geo.knots_to_nm_per_s(spec.speed_kn)
	if speed <= 0.0:
		return INF
	var point := Combat.intercept_point(from, spec.speed_kn, r.position_at(now), r.course_deg, r.speed_kn, r.has_kinematics)
	return from.distance_to(point) / speed if point.is_finite() else INF


## Seconds until the round, held on its present course, comes within `range_nm` of `from`. Zero
## when it is inside already, INF when its course never brings it that close.
static func _time_to_enter_s(from: Vector2, range_nm: float, r: ThreatReport, now: float) -> float:
	var offset := r.position_at(now) - from
	var c := offset.length_squared() - range_nm * range_nm
	if c <= 0.0:
		return 0.0
	var velocity := r.velocity()
	var a := velocity.length_squared()
	var b := offset.dot(velocity)
	if a <= 1e-12 or b >= 0.0:
		return INF
	var disc := b * b - a * c
	return (-b - sqrt(disc)) / a if disc >= 0.0 else INF


## Data decides what an interceptor can shoot at. The air-defence layers list "missile" and
## "ballistic"; the one weapon that lists "torpedo" (Paket-NK) is fired by TorpedoDefence, not here.
## This is the round itself, for the launcher and for the interceptor in flight.
static func _can_intercept(spec: WeaponSpec, threat: Weapon) -> bool:
	return spec.target_types.has(threat.threat_class()) and threat.flight_altitude_m() >= spec.intercept_min_altitude_m and threat.flight_altitude_m() <= spec.intercept_max_altitude_m


## The same as far as a report goes, for deciding: a height nobody has measured rules nothing out.
static func built_for(spec: WeaponSpec, r: ThreatReport) -> bool:
	if not spec.target_types.has(r.target_class()):
		return false
	return r.altitude_m < 0.0 or (r.altitude_m >= spec.intercept_min_altitude_m and r.altitude_m <= spec.intercept_max_altitude_m)


## The force's next missile at one round, as {unit, spec, meet_s}, or {} when none should go now.
## `up` interceptors are in the air at it and the last of them meets it in `resolve_s`. With time
## to see how those do, nothing more is sent (a saturation policy keeps a pair up regardless);
## without it the round gets its second at once. Among the ships that could shoot, one that leaves
## time for another look comes first, then a point-defence layer before an area one, then the
## best placed. An area missile waits while some ship's point layer will have the round in reach
## with time to shoot twice.
static func _missile_shot(defenders: Array, r: ThreatReport, w: Weapon, tti: float, up: int, resolve_s: float, missiles: Dictionary, ballistic_held: bool, weapon_manager: WeaponManager, now: float) -> Dictionary:
	var look_pending := up > 0 and tti - resolve_s >= SECOND_LOOK_S
	var best := {}
	var best_score := -1
	var point_layer_coming := false
	for u: Unit in defenders:
		var cap := guided_budget(u, tti)
		if up >= (maxi(cap - 1, 1) if look_pending else cap):
			continue
		var plan := _ship_plan(u, r, w, tti, missiles[u], ballistic_held, weapon_manager, now)
		if plan.is_empty():
			continue
		if not bool(plan["now"]):
			point_layer_coming = true
			continue
		var score := (2 if bool(plan["look"]) else 0) + (0 if bool(plan["area"]) else 1)
		if score > best_score:
			best = plan
			best["unit"] = u
			best_score = score
	if best.is_empty() or (bool(best["area"]) and point_layer_coming):
		return {}
	return best


## What one ship would do about one round: {spec, now, look, area, meet_s}, or {} for nothing.
## Its layers are tried innermost first, so the cheapest missile that leaves time for another look
## takes the shot; `now` false says a point-defence layer will have the round in reach, with that
## time in hand, later on, which is what an area missile waits for. With no time for a look left
## the ship fires the cheapest thing that bears.
static func _ship_plan(u: Unit, r: ThreatReport, w: Weapon, tti: float, layers: Array, ballistic_held: bool, weapon_manager: WeaponManager, now: float) -> Dictionary:
	var d := u.position.distance_to(r.position_at(now))
	var shot := {}
	var last_chance := {}
	var point_later := {}
	# Layers are sorted once per raid. An earlier shot may have emptied one already.
	for spec: WeaponSpec in layers:
		if u.magazine_count(spec.id) <= 0 or not built_for(spec, r) or not engages_guided(u, w, spec):
			continue
		if d < spec.min_range_nm or _kept_for_ballistic(u, spec, r, layers, ballistic_held):
			continue
		var area := spec.defensive_layer() == "area"
		if d > spec.max_range_nm:
			if area or not point_later.is_empty() or not WeaponManager.radar_support_available(u, spec):
				continue
			# Only a round coming well inside the envelope: one that clips its edge on the way to
			# a consort gives the layer no shot worth waiting for.
			if float(closest_approach(u, r, now)["cpa_nm"]) > spec.max_range_nm * 0.5:
				continue
			var enters := _time_to_enter_s(u.position, spec.max_range_nm, r, now)
			var flight := spec.max_range_nm / maxf(Geo.knots_to_nm_per_s(spec.speed_kn + r.speed_kn), 1e-6)
			if tti - enters - flight >= SECOND_LOOK_S:
				point_later = {"spec": spec, "now": false, "look": true, "area": false, "meet_s": 0.0}
			continue
		var wait_s := weapon_manager.interceptor_wait_s(u, spec, w, now)
		var meet_s := meet_time_s(u.position, spec, r, now)
		# A round going away is met, if at all, beyond the missile's own legs.
		if is_inf(wait_s) or meet_s * Geo.knots_to_nm_per_s(spec.speed_kn) > spec.max_range_nm:
			continue
		var look := tti - wait_s - meet_s >= SECOND_LOOK_S
		if wait_s > 0.0:
			# The launcher is cycling: the layer has the round, a moment from now.
			if look and not area and point_later.is_empty():
				point_later = {"spec": spec, "now": false, "look": true, "area": false, "meet_s": 0.0}
			continue
		var plan := {"spec": spec, "now": true, "look": look, "area": area, "meet_s": meet_s}
		if look:
			shot = plan
			break
		if last_chance.is_empty():
			last_chance = plan
	if not shot.is_empty():
		return point_later if bool(shot["area"]) and not point_later.is_empty() else shot
	if not last_chance.is_empty() and not bool(last_chance["area"]):
		return last_chance
	return point_later if not point_later.is_empty() else last_chance


## A missile that can take a ballistic round is not spent on a cruise missile while the force
## holds a ballistic round or the magazine is down to its reserve, unless it is all the ship has
## that can engage the round at all: then the ship defends itself with what is aboard.
static func _kept_for_ballistic(u: Unit, spec: WeaponSpec, r: ThreatReport, layers: Array, ballistic_held: bool) -> bool:
	if r.category == "ballistic" or not spec.target_types.has("ballistic"):
		return false
	if not ballistic_held and u.magazine_count(spec.id) > BALLISTIC_RESERVE_ROUNDS:
		return false
	for other: WeaponSpec in layers:
		if other != spec and not other.target_types.has("ballistic") and u.magazine_count(other.id) > 0 and built_for(other, r):
			return true
	return false


## Close-in weapons are the last-ditch layer: self-contained, so they neither take a guidance
## channel nor count against the missiles in the air, and a mount fires every time it has cycled
## while the round is inside its envelope.
static func _close_in_burst(u: Unit, r: ThreatReport, threat: Weapon, guns: Array, weapon_manager: WeaponManager, now: float) -> int:
	var d := u.position.distance_to(r.position_at(now))
	var fired := 0
	for spec: WeaponSpec in guns:
		if threat.phase == Weapon.Phase.DEAD:
			break
		if d > spec.max_range_nm or d < spec.min_range_nm or not built_for(spec, r):
			continue
		fired += weapon_manager.launch_interceptor(u, spec, threat, mini(spec.salvo_default, u.magazine_count(spec.id)), now)
	return fired


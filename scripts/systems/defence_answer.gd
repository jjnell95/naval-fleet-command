class_name DefenceAnswer
## What a side is doing about a reported round, and when it is doing nothing, why: the same tests the
## defence cycle makes (AirDefence, TorpedoDefence), in the same order, asked of the same report.
## Only reads. The displays show this instead of working reasons out for themselves.
##
## An answer is {state, text, short, unit, wait_s}. States, from most to least done about it:
## "engaging" (interceptors up), "ready" (fires as soon as doctrine wants it), "awaiting" (waits for
## the commander's order), "queued" (will be able to, in `wait_s`), "blocked", "lost" (not held now).

const ORDER: Array[String] = ["engaging", "ready", "awaiting", "queued", "blocked", "lost"]
## Ships asked about one round, nearest first after the ship it is coming at.
const ASKED := 4


static func _say(state: String, text: String, short: String, wait_s := 0.0) -> Dictionary:
	return {"state": state, "text": text, "short": short, "wait_s": wait_s, "unit": null}


## The force's answer to a round: the best any ship that has the report can give.
static func force(unit_manager: UnitManager, threat_manager: ThreatManager, weapon_manager: WeaponManager, r: ThreatReport, target: Unit, now: float) -> Dictionary:
	var own: Array[Unit] = []
	for u: Unit in unit_manager.tick_roster().active:
		if u.faction == r.faction and u.is_engageable() and not u.is_aircraft() and threat_manager.holds(u, r):
			own.append(u)
	if own.is_empty():
		return _say("lost", "No ship in touch holds it", "NOT HELD")
	var at := r.position_at(now) if r.has_place() else r.bearing_origin
	own.sort_custom(func(a: Unit, b: Unit) -> bool:
		if (a == target) != (b == target):
			return a == target
		return a.position.distance_squared_to(at) < b.position.distance_squared_to(at))
	var best := {}
	var asked := 0
	var engaging := AirDefence.engaging_units(weapon_manager, r)
	for u: Unit in own:
		var fits := u == target or engaging.has(u) or (asked < ASKED and not u.defensive_weapons().is_empty())
		if not fits:
			continue
		asked += 1
		var answer := unit(u, threat_manager, weapon_manager, r, target, now)
		answer["unit"] = u
		if best.is_empty() or ORDER.find(answer["state"]) < ORDER.find(best["state"]) or (answer["state"] == "queued" and best["state"] == "queued" and answer["wait_s"] < best["wait_s"]):
			best = answer
	return best if not best.is_empty() else _say("blocked", "No ship in touch carries anything against it", "NO DEFENCE")


## One ship's answer. Her missiles are asked innermost first, as the cycle does, and speak for her;
## the close-in guns, which always have the round "in reach in a moment", only add to that.
static func unit(u: Unit, threat_manager: ThreatManager, weapon_manager: WeaponManager, r: ThreatReport, target: Unit, now: float) -> Dictionary:
	var up := 0
	for w: Weapon in weapon_manager.in_flight:
		if w.shooter == u and w.phase != Weapon.Phase.DEAD and r.chased_by(w):
			up += 1
	if up > 0:
		return _say("engaging", "%d interceptor%s in the air" % [up, "" if up == 1 else "s"], "%d UP" % up)
	if not r.active():
		return _say("lost", "Not held now: nothing to fire at", "NOT HELD")
	if r.category == "torpedo":
		return _torpedo(u, r, target, now)
	if r.category == "shell":
		return _say("blocked", "Nothing aboard stops a shell", "NO DEFENCE")
	if target != null and target.is_aircraft():
		return _say("blocked", "After an aircraft: she turns and drops decoys, ships do not shoot", "AIRCRAFT EVADES")
	if not u.can_fire():
		return _say("blocked", "Launchers damaged", "LAUNCHERS OUT")
	var layers: Array[WeaponSpec] = []
	for spec: WeaponSpec in u.defensive_weapons():
		if spec.type != "ciws":
			layers.push_front(spec)
	var ballistic_held := threat_manager.reports_for(u).any(func(other: ThreatReport) -> bool: return other.active() and other.category == "ballistic")
	var best := {}
	var point_later := {}
	for spec: WeaponSpec in layers:
		var answer := _missile(u, spec, layers, ballistic_held, threat_manager, weapon_manager, r, now)
		if answer.is_empty():
			continue
		var area := spec.defensive_layer() == "area"
		if answer["state"] == "queued" and not area and point_later.is_empty():
			point_later = answer
		if best.is_empty() or ORDER.find(answer["state"]) < ORDER.find(best["state"]) or (answer["state"] == best["state"] and answer["state"] == "queued" and answer["wait_s"] < best["wait_s"]):
			best = answer
			best["area"] = area
	if not best.is_empty() and best["state"] == "ready" and bool(best["area"]) and not point_later.is_empty() \
			and r.likely_arrival_s(target.position if target != null else u.position, now) - float(point_later["wait_s"]) >= AirDefence.SECOND_LOOK_S * 2.0:
		best = point_later  # the area missile waits for the cheaper one, as long as there is time to shoot twice
	if best.is_empty():
		best = _nothing(u, r)
	if best["state"] == "blocked":
		var gun := _gun(u, threat_manager, weapon_manager, r, now)
		if not gun.is_empty():
			best["text"] += ". " + str(gun["text"])
			if best["short"] in ["NO INTERCEPTOR", "MAGAZINE EMPTY"]:
				best["short"] = "GUNS ONLY"
	return best


## One missile layer, or {} when it is not built for this kind of round at all.
static func _missile(u: Unit, spec: WeaponSpec, layers: Array[WeaponSpec], ballistic_held: bool, threat_manager: ThreatManager, weapon_manager: WeaponManager, r: ThreatReport, now: float) -> Dictionary:
	if not spec.target_types.has(r.target_class()):
		return {}
	var name := spec.compact_name()
	if not AirDefence.built_for(spec, r):
		if r.altitude_m > spec.intercept_max_altitude_m and r.category == "ballistic":
			return _say("queued", "%s waits for it to come below %d m" % [name, int(spec.intercept_max_altitude_m)], "TOO HIGH YET", 600.0)
		return _say("blocked", "%s cannot reach it at that height" % name, "WRONG HEIGHT")
	if AirDefence._kept_for_ballistic(u, spec, r, layers, ballistic_held):
		return _say("blocked", "%s kept for ballistic missiles" % name, "KEPT FOR BM")
	return _layer(u, spec, threat_manager, weapon_manager, r, now)


## Why nothing aboard can take it: spent, or never fitted.
static func _nothing(u: Unit, r: ThreatReport) -> Dictionary:
	for spec: WeaponSpec in u.weapons:
		if spec.type == "sam" and spec.target_types.has(r.target_class()):
			return _say("blocked", "Interceptor magazines empty", "MAGAZINE EMPTY")
	return _say("blocked", "Nothing aboard is built for a %s" % ThreatReport.CATEGORY_WORDS[r.category], "NO INTERCEPTOR")


static func _gun(u: Unit, threat_manager: ThreatManager, weapon_manager: WeaponManager, r: ThreatReport, now: float) -> Dictionary:
	for spec: WeaponSpec in u.defensive_weapons():
		if spec.type == "ciws" and AirDefence.built_for(spec, r):
			var answer := _layer(u, spec, threat_manager, weapon_manager, r, now)
			if answer["state"] in ["ready", "queued"]:
				return answer
	return {}


static func _layer(u: Unit, spec: WeaponSpec, threat_manager: ThreatManager, weapon_manager: WeaponManager, r: ThreatReport, now: float) -> Dictionary:
	var name := spec.compact_name()
	var w := threat_manager.round_for(r)
	if w != null and not AirDefence.engages_guided(u, w, spec):
		if u.roe == Unit.Roe.HOLD:
			return _say("blocked", "Weapons hold, on manual missile defence", "WEAPONS HOLD")
		return _say("awaiting", "%s waits for your order (X)" % name, "X TO ENGAGE")
	if not r.placed_now():
		if spec.requires_radar_support() and not WeaponManager.radar_support_available(u, spec):
			return _radar_down(u)
		return _say("blocked", "Bearing only: no range to fire on", "BEARING ONLY")
	if spec.type == "sam" and not r.has_kinematics:
		return _say("queued", "One look so far: course not measured", "MEASURING", 1.0)
	if spec.type == "sam" and r.altitude_m < 0.0:
		return _say("blocked", "Its height is not measured", "NO HEIGHT")
	var at := r.position_at(now)
	var d := u.position.distance_to(at)
	if d < spec.min_range_nm:
		return _say("blocked", "Inside %s's shortest range" % name, "TOO CLOSE")
	if d > spec.max_range_nm:
		var enters := AirDefence._time_to_enter_s(u.position, spec.max_range_nm, r, now)
		if is_inf(enters):
			return _say("blocked", "Not coming inside %s's nominal %.0f nm" % [name, spec.max_range_nm], "OUT OF REACH")
		return _say("queued", "Inside %s's nominal %.0f nm in %d s" % [name, spec.max_range_nm, ceili(enters)], "REACH IN %ds" % ceili(enters), enters)
	if spec.requires_radar_support():
		var fault := _guidance_fault(u, spec, r, at)
		if not fault.is_empty() and not weapon_manager.consort_covers(u, spec, func(c: Unit) -> bool: return _guidance_fault(c, spec, r, at).is_empty()):
			return fault
	var arc := Combat.firing_arc_check(u, spec, at)
	if not bool(arc["ok"]):
		return _say("blocked", "%s masked: turn to %03d°" % [name, int(arc["heading_deg"]) % 360], "MASKED")
	if spec.requires_fire_control_channel() and w != null and not weapon_manager.channel_available(u, w):
		return _say("blocked", "All %d fire-control channels busy" % u.spec.fire_control_channels, "CHANNELS FULL")
	var wait := maxf(weapon_manager._ready_time(u, spec) - now, 0.0)
	if wait > 0.0:
		return _say("queued", "%s launcher cycling, %d s" % [name, ceili(wait)], "CYCLING %ds" % ceili(wait), wait)
	if spec.type == "sam" and AirDefence.meet_time_s(u.position, spec, r, now) * Geo.knots_to_nm_per_s(spec.speed_kn) > spec.max_range_nm:
		return _say("blocked", "%s cannot catch it" % name, "CANNOT CATCH")
	return _say("ready", "%s ready, held for the best shot" % name, "READY")


## Why this ship's own radar cannot guide a shot onto the reported place, or {}.
static func _guidance_fault(u: Unit, spec: WeaponSpec, r: ThreatReport, at: Vector2) -> Dictionary:
	if not WeaponManager.radar_support_available(u, spec):
		return _radar_down(u)
	if Detection.guidance_jammed(u, at, 1.0):
		return _say("blocked", "Fire control jammed on that bearing", "JAMMED")
	var height := maxf(r.altitude_m, 0.0)
	var mast := Detection.mast_or_altitude_m(u)
	if u.position.distance_to(at) > Detection.radar_horizon_nm(mast, height) or Terrain.masks_line_of_sight(u.position, mast, at, height):
		return _say("blocked", "Below %s's horizon" % u.callsign, "BELOW HORIZON")
	return {}


static func _radar_down(u: Unit) -> Dictionary:
	if float(u.components.get("sensors", 1.0)) <= 0.15:
		return _say("blocked", "Fire-control radar out of action", "RADAR OUT")
	if u.emcon == Unit.Emcon.SILENT:
		return _say("blocked", "Radar silent by your order: no guided shot", "RADAR SILENT")
	return _say("blocked", "Radar off: no guided shot", "RADAR OFF")


static func _torpedo(u: Unit, r: ThreatReport, target: Unit, now: float) -> Dictionary:
	if u != target:
		return _say("blocked", "Only the ship it is running at can answer it", "EVADE")
	var d := u.position.distance_to(r.position_at(now)) if r.placed_now() else INF
	var done := PackedStringArray()  # working now
	var coming := PackedStringArray()  # working once it is closer
	var short := PackedStringArray()
	var waits := false
	var hard := TorpedoDefence.hard_kill_weapon(u)
	if hard != null and u.can_fire():
		var reach := minf(hard.max_range_nm, TorpedoDefence.HARD_KILL_RANGE_NM)
		(done if d <= reach and d >= hard.min_range_nm else coming).append("%s inside %.1f nm" % [hard.compact_name(), reach])
		short.append("ATT")
	var towed := u.spec.towed_torpedo_decoy and u.speed_kn >= TorpedoDefence.TOWED_MIN_SPEED_KN
	if u.torpedo_decoys > 0 or towed:
		short.append("DECOY")
		if not u.auto_countermeasures:
			waits = true
		elif d <= DefensiveResponse.ACOUSTIC_RANGE_NM and absf(r.turn_deg_s) <= TorpedoDefence.CIRCLING_DEG_S:
			done.append("noise decoys")
		else:
			coming.append("noise decoys when it runs in inside %.1f nm" % DefensiveResponse.ACOUSTIC_RANGE_NM)
	elif u.spec.towed_torpedo_decoy:
		coming.append("the towed decoy needs %d kn" % int(TorpedoDefence.TOWED_MIN_SPEED_KN))
	if waits:
		return _say("awaiting", "Noise decoys wait for your order%s" % ("" if done.is_empty() and coming.is_empty() else ". " + ", ".join(done + coming)), "DECOY ON ORDER")
	if not done.is_empty():
		return _say("ready", "Answering with %s" % ", ".join(done), " + ".join(short))
	if not coming.is_empty():
		return _say("queued", "Outrunning it. Will answer: %s" % ", ".join(coming), " + ".join(short) if not short.is_empty() else "EVADE")
	return _say("blocked", "Nothing aboard against a torpedo: outrun it", "EVADE")


## One line for a card: who, and what.
static func line(answer: Dictionary) -> String:
	if answer.is_empty():
		return ""
	var u: Unit = answer.get("unit")
	return "%s: %s" % [u.callsign, answer["text"]] if u != null else str(answer["text"])

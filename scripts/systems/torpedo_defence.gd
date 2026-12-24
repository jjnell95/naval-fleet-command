class_name TorpedoDefence
## A ship's answer to a torpedo, which is not the answer to a missile. A missile is seen on radar and
## shot down or seduced by chaff; a torpedo is heard, and fought with noise. Two layers, both
## automatic, both only against a torpedo the ship can hear (itself or through the link):
##
##  - Hard kill. A weapon whose targets include "torpedo" (the Russian Paket-NK's anti-torpedo
##    round) is fired at a torpedo homing on the ship once it is inside the round's reach, through
##    the same interceptor path as a SAM: it runs out to the torpedo and the intercept is rolled.
##  - Soft kill. Once a torpedo homing on the ship is inside DefensiveResponse.ACOUSTIC_RANGE_NM,
##    the towed decoy (if streamed, which takes way on the ship) has one try at pulling it off;
##    while it is still running at her she then lays expendable acoustic pulses, one each time
##    the launcher has reloaded (DefensiveResponse.RELOAD_SECONDS), until she has none left. Each
##    pulse covers nearby compatible seekers and gets its own try, and uses the same reload as a
##    manual deployment. A torpedo pulled off searches on, and may find another ship; that ship
##    answers it once its course is seen to run on her (WeaponManager.seduce).
##
## A ship fitted with a torpedo-defence system has that system's own short-range warning
## (TDS_WARNING_NM), sonar or none. On automatic countermeasures a surface ship turns away and
## runs from a torpedo she holds coming at her as soon as she holds it, homing or not, and keeps
## running while it does. The AI's ships do the same through AIController. Effectiveness is a
## GAMEPLAY_ESTIMATE, divided by the torpedo's `soft_kill_resistance` as a missile's is.

## An anti-torpedo round is launched no further out than this, whatever its reach as an ASW weapon.
const HARD_KILL_RANGE_NM := 1.6
const MAX_HARD_KILL_SHOTS := 2  # per torpedo, across the force
const MAX_DECOY_CHANCE := 0.9
## A towed body streamed from a ship that is barely moving hangs down and trails nothing useful.
const TOWED_MIN_SPEED_KN := 4.0
## A torpedo-defence fit hears a running torpedo this close, whatever the ship's hull sonar can do.
## GAMEPLAY_ESTIMATE.
const TDS_WARNING_NM := 3.0
## A torpedo whose measured course is swinging faster than this is searching, not running in.
const CIRCLING_DEG_S := 1.0  # GAMEPLAY_ESTIMATE
const WARNING_ERROR_NM := 0.3  # GAMEPLAY_ESTIMATE


## One cycle for every ship. Returns the number of countermeasures used (decoys and rounds).
static func run_cycle(unit_manager: UnitManager, threat_manager: ThreatManager, weapon_manager: WeaponManager, now: float) -> int:
	var used := 0
	if not _warn(unit_manager, threat_manager, weapon_manager, now):
		return 0  # nothing in the water
	var running := {}
	for u in unit_manager.tick_roster().active:
		if not u.is_engageable() or u.in_flight():
			continue
		if not running.has(u.faction):
			running[u.faction] = _torpedoes_inbound(unit_manager, threat_manager, u.faction)
		# A torpedo held coming at her, homing or still searching its way in: she runs from it now,
		# not once it has her, and keeps running while it does.
		if u.auto_countermeasures and not u.is_submarine() and u.evasion_remaining_s <= 0.0:
			for r: ThreatReport in running[u.faction].get(u, []):
				if r.active() and threat_manager.holds(u, r):
					DefensiveResponse.start_evasion(u, unit_manager, threat_manager, "away")
					break
		for r: ThreatReport in running[u.faction].get(u, []):
			var w := threat_manager.round_for(r)
			if w == null or not threat_manager.holds(u, r):
				continue
			w.heard_by[u.id] = true
			# Her answers are fired on a range, which only her own warning set or crossed bearings give.
			if not r.placed_now():
				continue
			var range_nm := u.position.distance_to(r.position_at(threat_manager.now_s))
			used += _hard_kill(u, w, range_nm, weapon_manager, now)
			if w.phase != Weapon.Phase.DEAD:
				used += _soft_kill(u, w, r, range_nm, weapon_manager)
	return used


## Whether this unit carries a torpedo-defence system: decoys, towed or expendable, or an
## anti-torpedo weapon.
static func fitted(u: Unit) -> bool:
	if u.spec.torpedo_decoy != "" or u.spec.towed_torpedo_decoy or u.spec.torpedo_decoy_count > 0:
		return true
	for spec in u.weapons:
		if spec.target_types.has("torpedo"):
			return true
	return false


## Torpedoes this side holds that seem to be running at each of its units: unit -> [ThreatReport].
static func _torpedoes_inbound(unit_manager: UnitManager, threat_manager: ThreatManager, faction: String) -> Dictionary:
	var by_target := {}
	for entry: Dictionary in AirDefence.inbound_threats(unit_manager, threat_manager, faction):
		var r: ThreatReport = entry["report"]
		if r.category != "torpedo":
			continue
		var u: Unit = entry["target"]
		(by_target.get_or_add(u, []) as Array).append(r)
		for other: Unit in AirDefence.others_hearing_loud(unit_manager, r, u, faction):
			(by_target.get_or_add(other, []) as Array).append(r)
	return by_target


## The fit's own warning: any other side's torpedo running inside TDS_WARNING_NM of a fitted ship
## is placed by it for this cycle, to WARNING_ERROR_NM. Whether any torpedo is running.
static func _warn(unit_manager: UnitManager, threat_manager: ThreatManager, weapon_manager: WeaponManager, now: float) -> bool:
	var torpedoes: Array[Weapon] = []
	for w: Weapon in weapon_manager.in_flight:
		if w.phase != Weapon.Phase.DEAD and not w.is_interceptor() and w.spec.is_torpedo():
			torpedoes.append(w)
	if torpedoes.is_empty():
		return false
	for u: Unit in unit_manager.tick_roster().active:
		if not u.is_engageable() or u.in_flight() or not fitted(u):
			continue
		for w: Weapon in torpedoes:
			if w.faction == u.faction or u.position.distance_squared_to(w.position) > TDS_WARNING_NM * TDS_WARNING_NM:
				continue
			if not Detection.terrain_hides_weapon(u, w):
				threat_manager.mark_detected(u.faction, w, now, u, {"source": "torpedo_warning", "position": w.position, "error_nm": WARNING_ERROR_NM})
	return true


## The ship's anti-torpedo weapon, if it has one with rounds left.
static func hard_kill_weapon(u: Unit) -> WeaponSpec:
	for spec in u.weapons:
		if spec.target_types.has("torpedo") and u.magazine_count(spec.id) > 0:
			return spec
	return null


static func _hard_kill(u: Unit, w: Weapon, d: float, weapon_manager: WeaponManager, now: float) -> int:
	# Weapons hold is an order not to attack; the ship still shoots at a torpedo homing on it.
	if not u.can_fire() or w.hard_kill_shots >= MAX_HARD_KILL_SHOTS:
		return 0
	var spec := hard_kill_weapon(u)
	if spec == null:
		return 0
	if d > minf(spec.max_range_nm, HARD_KILL_RANGE_NM) or d < spec.min_range_nm:
		return 0
	if Detection.terrain_hides_weapon(u, w):
		return 0  # heard over the datalink, but the round cannot run through the land between
	var fired := weapon_manager.launch_interceptor(u, spec, w, 1, now)
	w.hard_kill_shots += fired
	return fired


static func _soft_kill(u: Unit, w: Weapon, r: ThreatReport, range_nm: float, weapon_manager: WeaponManager) -> int:
	if not u.auto_countermeasures or range_nm > DefensiveResponse.ACOUSTIC_RANGE_NM:
		return 0
	# Noise is no use against a seeker that is not listening, but nobody aboard can tell a wake-homer
	# from its sound: the decoys go out all the same, and it follows the bubbles past them.
	var fooled := w.spec.seeker_band() == "acoustic" and w.acquired == u
	# One seen to be circling has lost its way for now: the canisters are kept for when it comes on again.
	if absf(r.turn_deg_s) > CIRCLING_DEG_S:
		return 0
	var active := u.countermeasure_kind == "acoustic" and u.countermeasure_remaining_s > 0.0
	var towed := u.spec.towed_torpedo_decoy and u.speed_kn >= TOWED_MIN_SPEED_KN
	if not towed and u.torpedo_decoys <= 0 and not active:
		return 0
	# An expendable-only ship has answered. A ship with a tow still has a chance to stream
	# it when she gains speed, even if she has already fired an expendable.
	if (towed or not u.spec.towed_torpedo_decoy) and w.acquired == u and not w.acoustic_decoy_tried.has(u.id):
		w.acoustic_decoy_tried[u.id] = true
		if towed and fooled and weapon_manager.rng.randf() < decoy_chance(u.spec, w.spec):
			weapon_manager.seduce(w, u)
			return 0
	# Manual and automatic expendables share a pulse, its reload and its attempt record. While the
	# torpedo is still running at her she lays another each time the launcher has reloaded; each
	# pulse gets its own try (DefensiveResponse.try_active keys them by generation).
	var used := 0
	if not active:
		if not DefensiveResponse.deploy(u, "acoustic", weapon_manager):
			return 0
		used = 1
	DefensiveResponse.try_active(u, w, weapon_manager)
	return used


## The chance one acoustic decoy pulls this torpedo off this ship.
static func decoy_chance(ship: PlatformSpec, torpedo: WeaponSpec) -> float:
	return clampf(ship.torpedo_decoy_effectiveness / maxf(torpedo.soft_kill_resistance, 0.1), 0.0, MAX_DECOY_CHANCE)

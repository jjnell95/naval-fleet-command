class_name DefensiveResponse
## Player and AI defensive commands. All times, geometry and probabilities are game tuning.
## A pulse is a short-lived opportunity to seduce a compatible seeker, not a destroyed weapon.
## Evasion temporarily overrides steering; the original route and formation survive it.

const ACTIVE_SECONDS := 20.0
const RELOAD_SECONDS := 25.0
const MISSILE_RANGE_NM := 2.5
const ACOUSTIC_RANGE_NM := 2.0
const SURFACE_EVADE_SECONDS := 60.0
## An evasion an aircraft is ordered into lasts this long; the one it flies by itself lasts as long
## as a round is coming (run_air_cycle).
const AIR_EVADE_SECONDS := 25.0

## An aircraft's expendables. Not a ship's chaff mortar: one press of the button runs a programme
## that throws chaff and flares together for AIR_PROGRAMME_ACTIVE_S, and the dispenser is ready
## for the next AIR_PROGRAMME_READY_S after it ends. One programme is one of the unit's `decoys`.
## GAMEPLAY_ESTIMATE.
const AIR_PROGRAMME_KIND := "expendables"
const AIR_PROGRAMME_ACTIVE_S := 6.0
const AIR_PROGRAMME_READY_S := 4.0

## The break an aircraft flies against a round it is warned of. GAMEPLAY_ESTIMATE throughout.
## The share of a round's chance a completed break takes away, by kind of airframe
## (PlatformSpec.air_class): a fighter can put the round on the beam and pull; a helicopter can
## get down among the waves; a big aircraft and a drone can do little but turn. A fighter's
## share scales with its turn rate about AIR_BREAK_REFERENCE_TURN_DEG_S, within AIR_BREAK_AGILITY.
const AIR_BREAK_BENEFIT := {"fighter": 0.45, "rotary": 0.30, "small": 0.20, "large": 0.20}
const AIR_BREAK_REFERENCE_TURN_DEG_S := 7.0
const AIR_BREAK_AGILITY := Vector2(0.85, 1.15)
## A break is worth nothing the moment it starts and its whole share once it has been flown this long.
const AIR_BREAK_SETTLE_S := 4.0
## What the manoeuvre itself is worth with the round dead astern, as a share of its worth abeam: a
## straight tail chase is an easy shot for a round that still has the energy to finish it. Running
## pays through the energy the round spends catching up (Combat.air_hit_terms), not through this.
const AIR_DRAG_SHARE := 0.4
## The automatic break is renewed each defence cycle while a round is inbound and lapses this long
## after the last one is gone, when the aircraft takes up its task again.
const AIR_DEFENCE_HOLD_S := 5.0
## An aircraft runs from a round it can outrun altogether. A fighter also runs from one that
## would need this share of its whole reach, or more, to catch it: the round would arrive with
## almost nothing left to follow a break with. A big aircraft gains nothing by that (a spent round
## still flies into it) and a round with more in hand than this is put on the beam.
const AIR_RUN_FROM_SHARE := 0.8
## An airframe no faster than this cannot fly a beam that troubles a missile: it turns away and
## gets as low as it can, where the sea and the horizon are its cover.
const AIR_SLOW_MAX_KN := 250.0
## A helicopter breaking from a round comes down in a hurry: this multiple of the rate it changes
## height at on a task, which is a working rate and well inside what the airframe will do with the
## collective on the floor. Height is the only thing it can change quickly, and the sea is its
## cover (Combat.air_hit_terms' clutter, the shooter's radar horizon). A fixed-wing aircraft's
## listed rate is already what it can do.
const AIR_BREAK_DESCENT_ROTARY := 2.0


static func tick(u: Unit, dt: float) -> void:
	u.countermeasure_remaining_s = maxf(u.countermeasure_remaining_s - dt, 0.0)
	u.countermeasure_reload_s = maxf(u.countermeasure_reload_s - dt, 0.0)
	if u.evasion_remaining_s > 0.0:
		u.evasion_remaining_s = maxf(u.evasion_remaining_s - dt, 0.0)
		u.evasion_elapsed_s += dt
		if u.evasion_remaining_s <= 0.0:
			u.end_evasion()


static func can_deploy(u: Unit, kind: String) -> bool:
	if not u.is_engageable() or u.countermeasure_reload_s > 0.0:
		return false
	if kind == "acoustic":
		return u.needs_sea_room() and u.torpedo_decoys > 0
	return kind in ["radar", "infrared"] and not u.submerged() and u.decoys > 0


static func deploy(u: Unit, kind: String, wm: WeaponManager) -> bool:
	if not can_deploy(u, kind):
		return false
	if kind == "acoustic":
		u.torpedo_decoys -= 1
	else:
		u.decoys -= 1
	u.countermeasure_generation += 1
	if u.is_aircraft():
		# Whichever band was asked for, an aircraft's programme covers both.
		u.countermeasure_kind = AIR_PROGRAMME_KIND
		u.countermeasure_remaining_s = AIR_PROGRAMME_ACTIVE_S
		u.countermeasure_reload_s = AIR_PROGRAMME_ACTIVE_S + AIR_PROGRAMME_READY_S
	else:
		u.countermeasure_kind = kind
		u.countermeasure_remaining_s = ACTIVE_SECONDS
		u.countermeasure_reload_s = RELOAD_SECONDS
	wm.decoys_spent.emit(u, 1)
	return true


## Whether the pulse or programme this unit has out works on a seeker of this band.
static func covers_band(u: Unit, band: String) -> bool:
	if u.countermeasure_kind == AIR_PROGRAMME_KIND:
		return band in ["radar", "infrared"]
	return band == u.countermeasure_kind


static func try_active(u: Unit, w: Weapon, wm: WeaponManager) -> bool:
	if w.phase == Weapon.Phase.DEAD or w.acquired != u or u.countermeasure_remaining_s <= 0.0:
		return false
	var band := w.spec.seeker_band()
	if band == "none" or not covers_band(u, band):
		return false
	var reach := ACOUSTIC_RANGE_NM if band == "acoustic" else MISSILE_RANGE_NM
	if u.position.distance_to(w.position) > reach:
		return false
	var key := "%d:%d" % [u.id, u.countermeasure_generation]
	if w.countermeasure_attempts.has(key):
		return false
	w.countermeasure_attempts[key] = true
	w.decoy_attempted = true
	var effectiveness := u.spec.torpedo_decoy_effectiveness if band == "acoustic" else u.spec.decoy_effectiveness
	# Imaging seekers discriminate better than a simple heat seeker in this game abstraction.
	if w.spec.guidance.contains("imaging"):
		effectiveness *= 0.6
	# A fire-control radar keeps sorting a ship from its chaff all the way in: the ship hardly moves
	# and the cloud blows clear of it. An aircraft leaves its chaff behind at eight miles a minute
	# and turns across the beam as it does, which is what chaff was made for, so the same radar
	# gets no such allowance against one.
	if not u.is_aircraft() and w.spec.guidance in ["fire_control_directed", "semi_active_abstract", "track_via_missile"]:
		effectiveness *= 0.5
	var chance := clampf(effectiveness / maxf(w.spec.soft_kill_resistance, 0.1), 0.0, 0.9)
	if wm.rng.randf() < chance:
		wm.seduce(w, u)
		return true
	return false


static func run_cycle(um: UnitManager, tm: ThreatManager, wm: WeaponManager) -> void:
	var pictures := {}
	for u in um.units:
		if not u.is_engageable():
			continue
		if not pictures.has(u.faction):
			pictures[u.faction] = acquired_threats(tm, u.faction)
		for w: Weapon in pictures[u.faction].get(u, []):
			if w.phase == Weapon.Phase.DEAD:
				continue
			if w.acquired != u or not tm.visible_to(u, w) or w.is_interceptor():
				continue
			var band := w.spec.seeker_band()
			# The automatic acoustic layer retains towed-decoy-first behaviour in TorpedoDefence.
			if u.auto_countermeasures and band in ["radar", "infrared"] and not w.decoy_attempted \
					and u.position.distance_to(w.position) <= MISSILE_RANGE_NM:
				deploy(u, band, wm)
			try_active(u, w, wm)
			update_acquired_threat(pictures[u.faction], w, u)


## Countermeasures only answer seekers locked on this unit. Partition each faction picture
## once instead of walking every missile for every hull during a large salvo.
static func acquired_threats(tm: ThreatManager, faction: String, torpedoes_only := false) -> Dictionary:
	var by_target := {}
	for w: Weapon in tm.get_threats(faction):
		if w.phase == Weapon.Phase.DEAD or w.is_interceptor() or w.acquired == null:
			continue
		if torpedoes_only and not w.spec.is_torpedo():
			continue
		if not by_target.has(w.acquired):
			by_target[w.acquired] = []
		by_target[w.acquired].append(w)
	return by_target


## A seduced round may lock a later consort in this same cycle. Keep that consort's bucket
## current so grouping does not postpone its response until the next defence cycle.
static func update_acquired_threat(by_target: Dictionary, w: Weapon, previous: Unit) -> void:
	if w.phase == Weapon.Phase.DEAD or w.acquired == null or w.acquired == previous:
		return
	if not by_target.has(w.acquired):
		by_target[w.acquired] = []
	if not by_target[w.acquired].has(w):
		by_target[w.acquired].append(w)


static func start_evasion(u: Unit, um: UnitManager, tm: ThreatManager, mode := "auto") -> bool:
	if not u.is_engageable() or u.spec.max_speed_kn <= 0.0 or (u.is_aircraft() and not u.airborne()):
		return false
	var incoming: Weapon = null
	var least_time := INF
	if u.is_aircraft():
		for w: Weapon in tm.get_threats(u.faction):
			if air_victim(um, w, [u], {}) == u and tm.visible_to(u, w) and w.time_to_reach_s(u.position) < least_time:
				incoming = w
				least_time = w.time_to_reach_s(u.position)
	else:
		for entry: Dictionary in AirDefence.inbound_threats(um, tm, u.faction, u):
			if entry["target"] == u and float(entry["time_s"]) < least_time:
				incoming = entry["weapon"]
				least_time = float(entry["time_s"])
	if incoming == null:
		return false  # unknown weapons cannot supply a magic bearing to the player or AI
	if u.is_aircraft():
		# The commander's order: the same break the crew would fly, for a fixed time.
		u.evasion_threat_id = -1
		fly_air_break(u, incoming, mode)
		u.evasion_automatic = false
		u.evasion_remaining_s = AIR_EVADE_SECONDS
		return true
	var bearing := Geo.bearing_deg(u.position, incoming.position)
	var run_away := mode == "away" or (mode == "auto" and incoming.spec.is_torpedo())
	var candidates: Array = [bearing + 180.0] if run_away else [bearing + 90.0, bearing - 90.0]
	var best := u.heading_deg
	var best_score := -INF
	for candidate in candidates:
		var end := u.position + Geo.heading_to_vector(candidate) * maxf(u.effective_max_speed() / 60.0, 0.5)
		if u.needs_sea_room() and Terrain.blocks_path(u.position, end):
			continue
		var score := -absf(Geo.heading_delta(u.heading_deg, candidate))
		for friend in um.get_engageable_units(u.faction):
			if friend != u and friend.spec.domain == u.spec.domain and end.distance_to(friend.position) < 0.5:
				score -= 180.0
		if score > best_score:
			best_score = score
			best = candidate
	if best_score == -INF:
		return false
	# The turn is measured from where it began: an evasion renewed while it runs keeps its start.
	if u.evasion_remaining_s <= 0.0:
		u.evasion_start_heading_deg = u.heading_deg
	u.evasion_course_deg = fposmod(best, 360.0)
	u.evasion_remaining_s = SURFACE_EVADE_SECONDS
	return true


## One defence cycle for every aircraft in the air, on every side and whatever it is doing:
## transit, patrol, strike, anti-submarine work, on the way home. One that is warned of a round
## coming at it (its side holds the round and it can see that picture) breaks: away from the round,
## down and at full power when it can get outside what the round has left to fly; otherwise with
## the round on the beam, and down. The break is renewed on the nearest round each cycle and lapses
## AIR_DEFENCE_HOLD_S after the last is gone; it overrides the steering only, so the route, the
## station or the attack it interrupted is taken up again. An aircraft with `auto_evade` off presses
## on. Returns the aircraft that began a break this cycle, for the radio.
static func run_air_cycle(um: UnitManager, tm: ThreatManager) -> Array:
	var began: Array = []
	var flyers := {}  # faction -> the aircraft it has in the air
	for u in um.units:
		if u.alive and u.is_aircraft() and u.airborne():
			if not flyers.has(u.faction):
				flyers[u.faction] = []
			flyers[u.faction].append(u)
	for faction: String in flyers:
		var aircraft: Array = flyers[faction]
		var velocities := {}
		for a: Unit in aircraft:
			velocities[a] = Geo.heading_to_vector(a.heading_deg) * Geo.knots_to_nm_per_s(a.speed_kn)
		var nearest := {}  # aircraft -> [round, seconds to reach it]
		for w: Weapon in tm.get_threats(faction):
			var victim := air_victim(um, w, aircraft, velocities)
			if victim == null or not tm.visible_to(victim, w):
				continue
			var time_s := w.time_to_reach_s(victim.position)
			if not nearest.has(victim) or time_s < float(nearest[victim][1]):
				nearest[victim] = [w, time_s]
		for a: Unit in aircraft:
			if not a.auto_evade or not nearest.has(a):
				continue
			var fresh := a.evasion_remaining_s <= 0.0
			if not fresh and not a.evasion_automatic:
				continue  # an evasion the commander ordered runs its own course first
			fly_air_break(a, nearest[a][0], "auto")
			a.evasion_automatic = true
			a.evasion_remaining_s = AIR_DEFENCE_HOLD_S
			if fresh:
				began.append(a)
	return began


## Which of these aircraft (all of one side) a round is coming for, or null. The one its seeker
## has locked; before that, the one it is being steered at, which is what the crew it is aimed at
## read off their warning receiver or the round's track; failing both (a round fired at something
## else, searching on), whichever its course takes it close to, as a ship's defence judges it. A
## shell or a close-in burst is not something to fly a break against.
static func air_victim(um: UnitManager, w: Weapon, aircraft: Array, velocities: Dictionary) -> Unit:
	if w.phase == Weapon.Phase.DEAD or w.is_interceptor() or w.spec.is_gun() or w.spec.type == "ciws" or not w.spec.target_types.has("air"):
		return null
	if w.acquired != null:
		return w.acquired if aircraft.has(w.acquired) else null
	var aimed: Unit = w.target_track.truth if w.target_track != null else null
	if aimed != null and aircraft.has(aimed):
		return aimed
	if aircraft.is_empty():
		return null
	var victim := AirDefence.threatened_unit(um, (aircraft[0] as Unit).faction, w, aircraft, velocities)
	return victim if victim != null and aircraft.has(victim) else null


## Sets the break an aircraft flies against `w`: the mode ("auto" chooses, see air_break_mode), the
## course and the height. Called again each cycle for a break already running, it keeps the mode
## chosen against that round and brings the course round as the round's bearing moves.
static func fly_air_break(a: Unit, w: Weapon, mode := "auto") -> void:
	var beam_reference := a.evasion_course_deg if a.evasion_remaining_s > 0.0 and a.evasion_mode == "beam" else a.heading_deg
	if a.evasion_threat_id != w.id or a.evasion_mode == "":
		a.evasion_mode = "away" if mode == "away" else air_break_mode(a, w)
		a.evasion_threat_id = w.id
	var to_round := Geo.bearing_deg(a.position, w.position)
	if a.evasion_mode == "away":
		a.evasion_course_deg = fposmod(to_round + 180.0, 360.0)
	else:
		# The round abeam, on the side the aircraft is already turning to.
		var left := to_round - 90.0
		var right := to_round + 90.0
		var nearer := left if absf(Geo.heading_delta(beam_reference, left)) <= absf(Geo.heading_delta(beam_reference, right)) else right
		a.evasion_course_deg = fposmod(nearer, 360.0)
	a.evasion_altitude_m = a.min_altitude_m()


## How an aircraft answers a round: "away" when it can outrun it, or, for a fighter, when the round
## is at the end of its reach (AIR_RUN_FROM_SHARE); always for an airframe too slow to fly a beam
## that matters (a helicopter, a drone); otherwise "beam".
static func air_break_mode(a: Unit, w: Weapon) -> String:
	if a.spec.can_hover or a.spec.max_speed_kn <= AIR_SLOW_MAX_KN:
		return "away"
	var share := catch_share(a, w)
	if share > 1.0 or (share >= AIR_RUN_FROM_SHARE and a.spec.air_class() == "fighter"):
		return "away"
	return "beam"


## Whether an aircraft that turns away now is still ahead of this round when the round is spent.
static func can_outrun(a: Unit, w: Weapon) -> bool:
	return catch_share(a, w) > 1.0


## The share of its whole reach this round will have flown when it catches an aircraft that turns
## away from it now, at the rate the aircraft can turn and with the power it has; above 1 when the
## aircraft gets away. Stepped a second at a time: the turn, building speed, then the run.
static func catch_share(a: Unit, w: Weapon) -> float:
	var speed := w.spec.speed_kn
	var reach := w.spec.max_range_nm
	if speed <= 0.0 or reach <= 0.0:
		return INF
	var gap := a.position.distance_to(w.position)
	var off := absf(Geo.heading_delta(a.heading_deg, Geo.bearing_deg(w.position, a.position)))
	var rate := maxf(Movement.turn_rate_now(a), 0.1)
	var top := maxf(a.effective_max_speed(), a.speed_kn)
	var pace := a.speed_kn
	var opened := 0.0
	var flown := 0.0
	# Past one and a half times its reach the answer no longer matters.
	for second in int(ceilf(reach * 1.5 / speed * 3600.0)):
		off = maxf(off - rate, 0.0)
		pace = minf(pace + a.spec.accel_kn_s, top)
		opened += pace * cos(deg_to_rad(off)) / 3600.0
		flown += speed / 3600.0
		if flown >= gap + opened:
			return (w.distance_flown_nm + flown) / reach
	return INF


## The share of a round's chance a break takes away for this airframe once it is complete.
static func air_break_benefit(spec: PlatformSpec) -> float:
	var kind := spec.air_class()
	var benefit := float(AIR_BREAK_BENEFIT.get(kind, 0.2))
	if kind == "fighter":
		benefit *= clampf(spec.turn_rate_deg_s / AIR_BREAK_REFERENCE_TURN_DEG_S, AIR_BREAK_AGILITY.x, AIR_BREAK_AGILITY.y)
	return benefit


## What the manoeuvre is worth against a guided round, as a factor on its chance. Nothing at the
## moment it is ordered: a ship must turn and build speed, and an aircraft's break counts for
## nothing in its first moments and in full after AIR_BREAK_SETTLE_S.
## For an aircraft it is then a matter of geometry at the round's arrival, not of a heading
## remembered from the start: `threat_bearing_deg` is the bearing of the round from the aircraft.
## Nose on to the round the break is worth nothing, abeam it is worth the airframe's whole share
## (air_break_benefit), and with the round astern AIR_DRAG_SHARE of it. An airframe too slow for
## its aspect to matter to a missile, and any aircraft when the bearing is not given, is measured
## by how far it has come round onto its evasion course instead.
static func evasion_factor(u: Unit, spec: WeaponSpec, threat_bearing_deg := NAN) -> float:
	if u.evasion_remaining_s <= 0.0 or spec.is_gun() or spec.profile == "ballistic":
		return 1.0
	if not u.is_aircraft():
		var turn := clampf(absf(Geo.heading_delta(u.evasion_start_heading_deg, u.heading_deg)) / 60.0, 0.0, 1.0)
		var speed := clampf(u.speed_kn / maxf(u.effective_max_speed(), 1.0), 0.0, 1.0)
		return 1.0 - 0.12 * turn * speed
	var settled := clampf(u.evasion_elapsed_s / AIR_BREAK_SETTLE_S, 0.0, 1.0)
	var geometry := 1.0 - clampf(absf(Geo.heading_delta(u.heading_deg, u.evasion_course_deg)) / 90.0, 0.0, 1.0)
	var slow := u.spec.can_hover or u.spec.max_speed_kn <= AIR_SLOW_MAX_KN
	if not is_nan(threat_bearing_deg) and not slow:
		var off := absf(Geo.heading_delta(u.heading_deg, threat_bearing_deg))
		geometry = sin(deg_to_rad(off)) if off <= 90.0 else lerpf(1.0, AIR_DRAG_SHARE, (off - 90.0) / 90.0)
	elif u.evasion_mode == "away" and not slow:
		geometry *= AIR_DRAG_SHARE
	return 1.0 - air_break_benefit(u.spec) * settled * geometry


static func status(u: Unit) -> String:
	var parts := PackedStringArray()
	if u.evasion_remaining_s > 0:
		parts.append("EVADING %ds" % int(ceil(u.evasion_remaining_s)))
	if u.countermeasure_remaining_s > 0:
		parts.append("%s ACTIVE %ds" % [u.countermeasure_kind.to_upper(), int(ceil(u.countermeasure_remaining_s))])
	elif u.countermeasure_reload_s > 0:
		parts.append("CM READY IN %ds" % int(ceil(u.countermeasure_reload_s)))
	return " / ".join(parts)

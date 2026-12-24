class_name WeaponManager
extends Node
## Owns weapons in flight, resolves salvos, seeker acquisition, hits and damage.
## Reads Tracks for aim points and Units only for terminal acquisition and impact.

signal round_fired(shooter: Unit, spec: WeaponSpec, track: Track)
signal weapon_launched(shooter: Unit, spec: WeaponSpec, track: Track, rounds: int)
signal weapon_impact(faction: String, spec: WeaponSpec, target: Unit, hit: bool)
signal unit_destroyed(unit: Unit, killer_faction: String)
signal engagement_rejected(shooter: Unit, spec: WeaponSpec, reason: String)
signal interceptor_launched(shooter: Unit, spec: WeaponSpec, threat: Weapon, rounds: int)
signal weapon_defeated(threat: Weapon, reason: String, by_unit: Unit)
## Every completed flight, including ordinary impacts, losses of guidance and exhausted range.
signal weapon_resolved(weapon: Weapon)
## The same shot is now a new underwater threat. Air detections end at splashdown.
signal payload_delivered(weapon: Weapon)
## A round pulled off its target by decoys that found another ship in its seeker basket.
signal weapon_seduced(threat: Weapon, from_unit: Unit, to_unit: Unit)
## Decoys broke a torpedo's lock on `from_unit` and it is searching again. It ends as DECOYED,
## through weapon_defeated, if it finds nothing.
signal torpedo_decoyed(threat: Weapon, from_unit: Unit)
## Expendable decoys used, chaff or acoustic, whether or not they worked. A towed decoy is not one.
signal decoys_spent(unit: Unit, count: int)
## A ship whose only bar to defending against an inbound round was its own radar being off: `lit`
## true when the crew switched it on to fight, false when it holds fire because it was ordered
## radar silent (once a raid).
signal self_defence_emcon(unit: Unit, lit: bool)
## An offensive round left its launcher, with its group tag. A group attack counts what it has
## spent from this; rounds that later resolve are gone from in_flight but stay spent.
signal weapon_fired(weapon: Weapon)
## A reserved round left the launcher queue without firing: cancelled by the commander, a hold
## order, or a solution that failed while it waited. `refunded` is false when the shooter was lost
## with it aboard. A group attack returns the round to its pool.
signal queued_round_dropped(shooter: Unit, spec: WeaponSpec, track: Track, group_id: int, refunded: bool, reason: String)

const IMPACT_MIN_NM := 0.05
## Decoys do not delete a missile; they move it. A seduced seeker flies on through the cloud and
## locks whatever else it finds ahead, which is why an escort's chaff is a hazard to the ship
## behind it. GAMEPLAY_ESTIMATE.
const SEDUCED_REACQUIRE_P := 0.5
const MAX_SEDUCTIONS := 2
## A round inside its own minimum range of the launcher is still separating and is not armed
## against what lies alongside it: the section's wingman, the ship's own helicopter in the hover.
## Own units carry no held track, so the firing board's traffic advisory never warns about them.
## Capped here so a long minimum range does not clear the line of fire. GAMEPLAY_ESTIMATE.
const SAFE_SEPARATION_NM := 0.5
## Seconds of flight a seeker keeps in hand when it puts off a lock to look at the rest of its
## basket: it commits to a return it would lose from its cone within this time. GAMEPLAY_ESTIMATE.
const LOCK_LEAD_S := 2.0
## Seconds between launches from different cells of one vertical launcher. GAMEPLAY_ESTIMATE.
const VLS_SERVICE_S := 1.0
## Seconds an interceptor flies on its last solution without guidance before it is lost. A single
## missed look from the illuminator is not a lost missile. GAMEPLAY_ESTIMATE.
const INTERCEPT_COAST_S := 3.0
## How far past a lost target, in its own seeker radii, a round searches on before it is spent: far
## enough to find the rest of a group, not so far it takes a merchant down range. GAMEPLAY_ESTIMATE.
const SEARCH_ON_SEEKER_RADII := 3.0
## Anti-radiation missiles. A round whose emitter switches off flies on to where it last heard it:
## ARM_MEMORY_PK of its ordinary chance if the emitter is still within ARM_MEMORY_NM of that
## point, nothing if it has moved away. A hit wrecks antennas before it sinks anything.
## GAMEPLAY_ESTIMATE, in the shape of public accounts of radar shutdown as the defence.
const ARM_MEMORY_PK := 0.4
const ARM_MEMORY_NM := 0.25
const ARM_SENSOR_LOSS := 0.75

var unit_manager: UnitManager:
	set(value):
		# The commander can issue orders as soon as a save opens, before the first tick.
		if is_instance_valid(unit_manager) and unit_manager.order_issued.is_connected(_on_order_issued):
			unit_manager.order_issued.disconnect(_on_order_issued)
		unit_manager = value
		if unit_manager != null:
			unit_manager.order_issued.connect(_on_order_issued)

## The plot this engagement is fought on. Wiring it also makes it the plot launch discipline is
## checked against by callers that reach Combat directly.
## For telling whether the side that fired an interceptor has seen what became of its round.
var threat_manager: ThreatManager
var track_manager: TrackManager:
	set(value):
		track_manager = value
		Combat.picture_source = value
var rng := RandomNumberGenerator.new()
var in_flight: Array[Weapon] = []
var revision := 0  # invalidate AI commitments and presentation on launches, cancellations and losses

var _channel_batch := false
var _channel_cache: Dictionary = {}

var _next_id := 1
var _launcher_ready_at: Dictionary = {}  # shooter -> launcher group -> next launch time
var now_s := 0.0
var _pending: Array = []  # queued salvo rounds: {shooter, spec, track, time, group}
var _pending_dirty := false
## The sides on a roster, for roster_factions: the roster they were read from, its size and its
## last unit when they were. Rebuilt from the roster on demand, so not saved.
var _factions: PackedStringArray = []
var _factions_roster: Array[Unit] = []
var _factions_roster_size := -1
var _factions_roster_last: Unit = null


## `group_id` tags every round of the salvo, queued or fired, for a coordinated group attack.
func launch(shooter: Unit, spec: WeaponSpec, track: Track, salvo: int, now: float, group_id := -1) -> bool:
	now_s = now
	var check := engagement_check(shooter, spec, track, now)
	if not check["ok"]:
		engagement_rejected.emit(shooter, spec, check["reason"])
		return false
	var rounds := clampi(salvo, 1, shooter.magazine_count(spec.id))
	shooter.consume_magazine(spec.id, rounds)
	# Set up the entire salvo before the first firing report. Its listeners
	# can check commitments, cancel the rest or ask for another target.
	var launch_at := now + float(check.ready_in_s)
	var immediate := launch_at <= now
	for i in rounds:
		if i > 0 or not immediate:
			_pending.append({"shooter": shooter, "spec": spec, "track": track, "time": launch_at, "group": group_id})
			_pending_dirty = true
		launch_at += launch_spacing(shooter, spec)
	if _channel_batch and spec.requires_fire_control_channel() and track.domain == "air":
		var held: Dictionary = _channel_cache.get(shooter, {})
		held[track] = true
		_channel_cache[shooter] = held
	if immediate:
		_mark_launched(shooter, spec, now)
		_fire_round(shooter, spec, track, group_id)
	else:
		revision += 1
	weapon_launched.emit(shooter, spec, track, rounds)
	return true


## Authored mechanical groups share one service; VLS fits share an abstract launch service.
## Other mounts/racks are independent by weapon family. Timing is gameplay tuning, not a real launcher throughput specification.
static func launcher_key(shooter: Unit, spec: WeaponSpec) -> String:
	return str(shooter.spec.launcher_groups.get(spec.id, "VLS" if spec.vls_pack > 0 and shooter.spec.vls_cells > 0 else spec.id))


## Seconds between two rounds of the same weapon from one platform: the salvo spacing.
static func launch_spacing(shooter: Unit, spec: WeaponSpec) -> float:
	return maxf(maxf(spec.launch_interval_s, 0.25), float(shooter.spec.launcher_service_s.get(launcher_key(shooter, spec), 0.0)))


## Seconds a launch keeps the weapon's launcher group from launching anything else. A mechanical
## launcher is busy for its authored reload cycle, whatever it fired. A vertical launcher's cells
## are independent: the next round can come from another cell after a short sequencing interval,
## so a slow strike salvo or one anti-submarine rocket does not hold up the ship's own missiles.
static func service_interval(shooter: Unit, spec: WeaponSpec) -> float:
	var key := launcher_key(shooter, spec)
	if shooter.spec.launcher_service_s.has(key):
		return maxf(float(shooter.spec.launcher_service_s[key]), 0.25)
	if key == "VLS":
		return minf(VLS_SERVICE_S, launch_spacing(shooter, spec))
	return launch_spacing(shooter, spec)


## The key a weapon's own salvo spacing is kept under, beside its launcher group's.
static func _salvo_key(spec: WeaponSpec) -> String:
	return "salvo:" + spec.id


## When this weapon can next leave: its launcher group free and its own salvo spacing run out.
func _ready_time(shooter: Unit, spec: WeaponSpec) -> float:
	var ready: Dictionary = _launcher_ready_at.get(shooter, {})
	return maxf(float(ready.get(launcher_key(shooter, spec), 0.0)), float(ready.get(_salvo_key(spec), 0.0)))


func _mark_launched(shooter: Unit, spec: WeaponSpec, now: float) -> void:
	var ready: Dictionary = _launcher_ready_at.get(shooter, {})
	ready[launcher_key(shooter, spec)] = now + service_interval(shooter, spec)
	ready[_salvo_key(spec)] = now + launch_spacing(shooter, spec)
	_launcher_ready_at[shooter] = ready


## Seconds until the first round of a new salvo of this weapon could leave: behind its own queued
## rounds at the salvo spacing, and clear of the moments another weapon's queued rounds have the
## shared launcher.
func ready_in_s(shooter: Unit, spec: WeaponSpec, now: float) -> float:
	var at := maxf(now, _ready_time(shooter, spec))
	var key := launcher_key(shooter, spec)
	var service := service_interval(shooter, spec)
	_sort_pending()
	for p: Dictionary in _pending:
		if p.shooter != shooter or launcher_key(shooter, p.spec) != key:
			continue
		if p.spec == spec:
			at = maxf(at, float(p.time)) + launch_spacing(shooter, spec)
		elif absf(at - float(p.time)) < service:
			at = float(p.time) + service
	return maxf(at - now, 0.0)


func _sort_pending() -> void:
	if not _pending_dirty:
		return
	_pending.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.time) < float(b.time))
	_pending_dirty = false



func committed_rounds(shooter: Unit, spec: WeaponSpec, track: Track = null, queued_only := false) -> int:
	var count := 0
	for p: Dictionary in _pending:
		if p.shooter == shooter and p.spec == spec and (track == null or p.track == track):
			count += 1
	if not queued_only:
		for w in in_flight:
			if w.shooter == shooter and (w.spec == spec or w.delivery_spec == spec) and w.phase != Weapon.Phase.DEAD and (track == null or w.target_track == track):
				count += 1
	return count


## Rounds one side has on the way to each of its contacts, keyed by track id: those flying and those
## still queued on a launcher behind the first round of a salvo. A queued round is as committed as a
## flying one; leaving it out let a group spend four times its intended weight on one target. Keyed
## by id because a boat off the link holds its own Track object for the same contact.
func rounds_committed_by_track_id(faction: String) -> Dictionary:
	var out := {}
	for w in in_flight:
		if w.faction == faction and w.target_track != null and w.phase != Weapon.Phase.DEAD:
			out[w.target_track.id] = int(out.get(w.target_track.id, 0)) + 1
	for p: Dictionary in _pending:
		var shooter: Unit = p.shooter
		var track: Track = p.track
		if shooter.faction == faction and track != null:
			out[track.id] = int(out.get(track.id, 0)) + 1
	return out


func engagement_check(shooter: Unit, spec: WeaponSpec, track: Track, now: float, reserved_round := false) -> Dictionary:
	var check := Combat.check_engagement(shooter, spec, track, reserved_round, track_manager)
	if not check.ok:
		return check
	if not track_guidance_available(shooter, spec, track):
		check.ok = false
		check.reason = "RADAR GUIDANCE UNAVAILABLE: %s" % guidance_fault(shooter, spec, track)
	elif not reserved_round and spec.requires_fire_control_channel() and track.domain == "air" and not channel_available(shooter, track):
		check.ok = false
		check.reason = "FIRE CONTROL SATURATED: %d OF %d CHANNELS BUSY" % [channel_targets(shooter).size(), shooter.spec.fire_control_channels]
	if not reserved_round:
		check["ready_in_s"] = ready_in_s(shooter, spec, now)
	return check


## A cancellation or loss can free a channel, unless a different round still
## needs it. Refresh before notifying listeners that may order a replacement.
func _release_commitments() -> void:
	revision += 1
	if _channel_batch:
		_channel_cache = _all_channel_targets()


## Unfired rounds stay aboard. A cancel, hold order or invalid solution refunds only reservations.
func cancel_salvo(shooter: Unit, track: Track = null) -> int:
	var count := 0
	var retained: Array = []
	var dropped: Array = []
	for p: Dictionary in _pending:
		if p.shooter == shooter and (track == null or p.track == track):
			if shooter.alive:
				shooter.magazines[p.spec.id] = shooter.magazine_count(p.spec.id) + 1
			count += 1
			dropped.append(p)
		else:
			retained.append(p)
	_pending = retained
	if count > 0:
		_release_commitments()
	for p: Dictionary in dropped:
		queued_round_dropped.emit(p.shooter, p.spec, p.track, int(p.get("group", -1)), shooter.alive, "CANCELLED")
	return count


## One contact as a faction holds it. A platform off the link keeps its own copy of a track under
## the same number, so commitments are counted by owner and number, never by the Track object.
static func contact_key(t: Track) -> String:
	return "" if t == null else "%s|%s" % [t.owner_faction, t.id]


## A group attack's rounds: queued, plus (unless `queued_only`) in flight and not yet resolved.
## Narrowed to one contact (`key`, from contact_key) and to one shooter when given.
func group_rounds(group_id: int, key := "", queued_only := false, shooter: Unit = null) -> int:
	var count := 0
	for p: Dictionary in _pending:
		if int(p.get("group", -1)) == group_id and (shooter == null or p.shooter == shooter) and (key == "" or contact_key(p.track) == key):
			count += 1
	if not queued_only:
		for w in in_flight:
			if w.group_id == group_id and w.phase != Weapon.Phase.DEAD and (shooter == null or w.shooter == shooter) and (key == "" or contact_key(w.target_track) == key):
				count += 1
	return count


## Withdraws a group attack's queued rounds: all of them, one shooter's, or those at one contact.
## Refunds follow cancel_salvo: a round goes back aboard only if its shooter is still afloat.
func cancel_group(group_id: int, shooter: Unit = null, key := "", reason := "CANCELLED") -> int:
	var retained: Array = []
	var dropped: Array = []
	for p: Dictionary in _pending:
		if int(p.get("group", -1)) == group_id and (shooter == null or p.shooter == shooter) and (key == "" or contact_key(p.track) == key):
			if p.shooter.alive:
				p.shooter.magazines[p.spec.id] = p.shooter.magazine_count(p.spec.id) + 1
			dropped.append(p)
		else:
			retained.append(p)
	_pending = retained
	if not dropped.is_empty():
		_release_commitments()
	for p: Dictionary in dropped:
		queued_round_dropped.emit(p.shooter, p.spec, p.track, group_id, p.shooter.alive, reason)
	return dropped.size()


## Every offensive round a faction has queued or flying at one contact, whoever fired it and on
## whatever picture: what the side as a whole already has committed there.
func faction_commitment(faction: String, track: Track, queued_only := false) -> int:
	var key := contact_key(track)
	var count := 0
	for p: Dictionary in _pending:
		if p.shooter.faction == faction and contact_key(p.track) == key:
			count += 1
	if not queued_only:
		for w in in_flight:
			if w.faction == faction and w.phase != Weapon.Phase.DEAD and w.intercept_target == null and contact_key(w.target_track) == key:
				count += 1
	return count



## Fires interceptors at a weapon already in flight. Used by the air-defence system: by itself on
## automatic defence, or for the rounds a commander's intercept order cleared (AirDefence
## order_intercept), through the same layers and checks either way. Returns the rounds launched.
## Weapons hold does not come into it: this is never an attack, and what a holding ship may defend
## against is the air-defence system's decision.
func launch_interceptor(shooter: Unit, spec: WeaponSpec, threat: Weapon, rounds: int, now: float) -> int:
	if interceptor_wait_s(shooter, spec, threat, now) != 0.0:
		return 0
	now_s = now
	# SAMs leave one at a time at the authored launch interval. A CIWS round count is a
	# short burst abstraction, so the whole burst is expended in one firing cycle.
	var available := mini(rounds, shooter.magazine_count(spec.id))
	if spec.type != "ciws":
		available = mini(available, 1)
	if available <= 0:
		return 0
	shooter.consume_magazine(spec.id, available)
	_mark_launched(shooter, spec, now)
	_preempt_queued(shooter, spec, now)
	for i in available:
		var w := Weapon.new()
		w.id = _next_id
		_next_id += 1
		w.spec = spec
		w.faction = shooter.faction
		w.shooter = shooter
		w.intercept_target = threat
		w.position = shooter.position
		w.heading_deg = Geo.bearing_deg(w.position, threat.position)
		w.aim_point = threat.position
		w.phase = Weapon.Phase.TERMINAL
		in_flight.append(w)
	if spec.type != "ciws":
		threat.guided_interceptors_committed += available
	if _channel_batch and spec.requires_fire_control_channel():
		var held: Dictionary = _channel_cache.get(shooter, {})
		held[threat] = true
		_channel_cache[shooter] = held
	revision += 1
	interceptor_launched.emit(shooter, spec, threat, available)
	return available


## Seconds until this interceptor could leave for this round: zero when it can go now, the rest of
## the launcher's cycle when that is all it waits for, INF when it cannot engage the round from
## here at all (out of its envelope or arc, no guidance, no fire-control channel to spare).
func interceptor_wait_s(shooter: Unit, spec: WeaponSpec, threat: Weapon, now: float) -> float:
	if not shooter.alive or not shooter.can_fire() or threat.phase == Weapon.Phase.DEAD:
		return INF
	if not AirDefence._can_intercept(spec, threat):
		return INF
	var distance := shooter.position.distance_to(threat.position)
	if distance < spec.min_range_nm or distance > spec.max_range_nm:
		return INF
	if not guidance_available(shooter, spec, threat):
		return INF
	if not Combat.firing_arc_check(shooter, spec, threat.position).ok:
		return INF
	if spec.requires_fire_control_channel() and not channel_available(shooter, threat):
		return INF
	return maxf(_ready_time(shooter, spec) - now, 0.0)


## A defensive round has taken the launcher: strike rounds queued on the same launcher group wait
## their turn behind it. They are pushed back, never dropped, and keep their order.
func _preempt_queued(shooter: Unit, spec: WeaponSpec, now: float) -> void:
	var key := launcher_key(shooter, spec)
	var free_at := now + service_interval(shooter, spec)
	# Sorted first: the rounds moved are then the head of the queue, and moving them all to one
	# time leaves the queue in the order it was.
	_sort_pending()
	for p: Dictionary in _pending:
		if p.shooter == shooter and float(p.time) < free_at and launcher_key(shooter, p.spec) == key:
			p.time = free_at


## Marks an in-flight weapon as destroyed or decoyed before it reaches its target.
func defeat_weapon(threat: Weapon, reason: String, by_unit: Unit = null) -> void:
	if threat.phase == Weapon.Phase.DEAD:
		return
	threat.phase = Weapon.Phase.DEAD
	threat.dead_reason = reason
	_release_commitments()
	weapon_defeated.emit(threat, reason, by_unit)


## A salvo opens on the first tick the plot comes into reach, and the plot wanders by a few hundredths
## of a mile from one report to the next. A round still waiting its turn when that puts the contact a
## hair outside waits for it to come back in; it never leaves beyond the weapon's reach.
const EDGE_FRACTION := 0.02
const EDGE_WAIT_S := 10.0


static func _on_the_edge(p: Dictionary, check: Dictionary, now: float) -> bool:
	if now > float(p.time) + EDGE_WAIT_S:
		return false
	var reach := Combat.effective_range_nm(p.shooter, p.spec)
	match str(check.reason):
		"OUT OF RANGE":
			return float(check.range_nm) <= reach * (1.0 + EDGE_FRACTION)
		"INTERCEPT BEYOND WEAPON RANGE":
			return float(check.flight_range_nm) <= reach * (1.0 + EDGE_FRACTION)
		"TARGET CAN OUTRUN THE SHOT":
			return float(check.range_nm) <= Combat.air_no_escape_range_nm(p.spec, p.track, p.shooter.position, reach) * (1.0 + EDGE_FRACTION)
	return false


func tick(dt: float, now: float) -> void:
	now_s = now
	_sort_pending()
	var initial_revision := revision
	for p: Dictionary in _pending.duplicate():
		# A firing or cancellation listener may already have withdrawn this
		# reservation. A replacement with identical details is a new order.
		if revision != initial_revision and not _pending.any(func(q: Dictionary) -> bool: return is_same(p, q)):
			continue
		var check := engagement_check(p.shooter, p.spec, p.track, now, true)
		if not check.ok and _on_the_edge(p, check, now):
			continue
		if not check.ok:
			_pending.erase(p)
			_release_commitments()
			if p.shooter.alive:
				p.shooter.magazines[p.spec.id] = p.shooter.magazine_count(p.spec.id) + 1
				if p.shooter.attack_track == p.track and int(p.get("group", -1)) < 0:
					p.shooter.attack_rounds_fired = maxi(p.shooter.attack_rounds_fired - 1, 0)
			engagement_rejected.emit(p.shooter, p.spec, "QUEUED ROUND CANCELLED: " + str(check.reason))
			queued_round_dropped.emit(p.shooter, p.spec, p.track, int(p.get("group", -1)), p.shooter.alive, str(check.reason))
		elif now >= float(p.time) and now >= _ready_time(p.shooter, p.spec):
			_pending.erase(p)
			_mark_launched(p.shooter, p.spec, now)
			_fire_round(p.shooter, p.spec, p.track, int(p.get("group", -1)))
	for i in range(in_flight.size() - 1, -1, -1):
		_step(in_flight[i], dt)
		if in_flight[i].phase == Weapon.Phase.DEAD:
			var resolved := in_flight[i]
			in_flight.remove_at(i)
			_release_commitments()
			weapon_resolved.emit(resolved)


## A radar or emissions order from the commander settles the radar the crew lit for defence: it
## stays as ordered, not put out again when the threat has passed (AirDefence).
func _on_order_issued(u: Unit, order: Order) -> void:
	if order.origin != "crew" and order.type in [Order.Type.ACTIVATE_RADAR, Order.Type.SILENCE_RADAR, Order.Type.SET_EMCON]:
		u.radar_lit_for_defence_s = -1.0
	# Withdraw permission immediately, including for a round temporarily off the plot.
	# Otherwise a hold lifted before the next defence cycle leaves the old order live.
	if (order.type == Order.Type.SET_ROE and u.roe == Unit.Roe.HOLD) or (order.type == Order.Type.SET_AIR_DEFENCE_MODE and u.auto_air_defence):
		u.raid_clearance_until_s = -1.0
		for w in in_flight:
			w.intercept_cleared.erase(u.id)


func clear() -> void:
	end_channel_batch()
	in_flight.clear()
	_pending.clear()
	_pending_dirty = false
	_launcher_ready_at.clear()
	now_s = 0.0
	_next_id = 1
	revision += 1


func _fire_round(shooter: Unit, spec: WeaponSpec, track: Track, group_id := -1) -> void:
	var w := Weapon.new()
	w.id = _next_id
	_next_id += 1
	w.spec = spec
	w.faction = shooter.faction
	w.shooter = shooter
	w.target_track = track
	w.group_id = group_id
	w.position = shooter.position
	w.launch_altitude_m = shooter.altitude_m if shooter.in_flight() else spec.altitude_m
	w.launched_ashore = shooter.spec.domain == "land"
	w.aim_point = _aim_for(w)
	w.launch_range_nm = w.position.distance_to(w.aim_point)
	w.heading_deg = Geo.bearing_deg(w.position, w.aim_point)
	in_flight.append(w)
	revision += 1
	round_fired.emit(shooter, spec, track)
	weapon_fired.emit(w)


func _aim_for(w: Weapon) -> Vector2:
	var t := w.target_track
	if t == null:
		return w.aim_point
	var aim := Combat.intercept_point(w.position, w.spec.speed_kn, t.position, t.course_deg, t.speed_kn, t.has_kinematics)
	return aim if aim.is_finite() else t.position


func _step(w: Weapon, dt: float) -> void:
	# Interceptors are stepped before the rounds they chase, and a decoy can kill a round at the
	# end of a tick. A round already dead must not fly on and roll an impact of its own.
	if w.phase == Weapon.Phase.DEAD:
		return
	w.time_alive_s += dt
	if w.intercept_target == null:
		var guided := (radar_support_available(w.shooter, w.spec) or network_track_guide(w.shooter, w.spec, w.target_track) != null) \
				and (w.target_track == null or track_guidance_available(w.shooter, w.spec, w.target_track))
		if guided:
			w.unguided_s = 0.0
		else:
			# A missile fired at an aircraft rides out a moment's break in its guidance on the last
			# solution, as one fired at a missile does; anything else is lost at once.
			w.unguided_s += dt
			if w.spec.type != "sam" or w.unguided_s > INTERCEPT_COAST_S:
				w.phase = Weapon.Phase.DEAD
				w.dead_reason = "GUIDANCE LOST"
				return
	if w.intercept_target != null:
		_step_interceptor(w, dt)
		return
	if w.spec.delivery_payload_id != "":
		_step_delivery(w, dt)
		return
	# Authored update-capable weapons follow only an active report held by a living shooter.
	# An autonomous launch-and-leave weapon keeps its launch solution until terminal search. One
	# already searching on past its aim point has been let go.
	if w.phase == Weapon.Phase.CRUISE and not w.lost_lock and not w.searching_on and takes_updates(w):
		var aim := _aim_for(w)
		# A torpedo circling on the plot carries on while the plot stays inside its search; a plot
		# that has moved well away sends it there.
		if w.circle_search_s < 0.0 or aim.distance_to(w.aim_point) > w.spec.acquisition_radius_nm():
			w.aim_point = aim
			w.circle_search_s = -1.0

	var goal := w.aim_point
	# The seeker loses a target that leaves its medium: a helicopter that lands on its deck, a
	# boat that dives under an anti-ship missile.
	if w.phase == Weapon.Phase.TERMINAL and w.spec.is_anti_radiation() and w.acquired != null and w.acquired.alive and can_target(w.spec, w.acquired):
		# Homing on the transmission itself. Silence leaves it the last place it heard.
		w.emitter_silent = not (w.acquired.radar_emitting() or w.acquired.jamming())
		if not w.emitter_silent or not w.emitter_point.is_finite():
			w.emitter_point = w.acquired.position
		goal = w.emitter_point
	elif w.phase == Weapon.Phase.TERMINAL and w.acquired != null and w.acquired.alive and can_target(w.spec, w.acquired):
		goal = w.acquired.position
	elif w.phase == Weapon.Phase.TERMINAL:
		# The target sank, dived or landed under it. The round is still flying and its seeker is
		# still on: it carries on down its heading, not back to the wreck, and takes the next thing
		# it finds. That is what the rest of a salvo is for once the first round has done the job.
		# It searches a few seeker radii on, not to the end of its fuel.
		w.acquired = null
		w.lost_lock = true
		w.searching_on = true
		w.phase = Weapon.Phase.CRUISE
		w.search_on_end_nm = minf(w.spec.max_range_nm, w.distance_flown_nm + SEARCH_ON_SEEKER_RADII * w.spec.acquisition_radius_nm())
		w.aim_point = w.position + Geo.heading_to_vector(w.heading_deg) * maxf(w.search_on_end_nm - w.distance_flown_nm, 0.0)
		goal = w.aim_point
		revision += 1

	# A delivered torpedo swims straight out before the first scan. If it
	# finds nothing, it turns back to search around the drop point.
	var running_out := w.delivery_spec != null and w.distance_flown_nm < w.spec.run_to_enable_nm
	if w.phase == Weapon.Phase.CRUISE and w.circle_search_s >= 0.0:
		# A turn to starboard, then one to port, and so on: a figure of eight about the aim point,
		# so the search reaches as far on either side of it.
		var turn_sign := 1.0 if int(w.circle_search_s / CIRCLE_PERIOD_S) % 2 == 0 else -1.0
		w.heading_deg = fposmod(w.heading_deg + turn_sign * minf(360.0 / CIRCLE_PERIOD_S, w.spec.turn_rate_deg_s) * dt, 360.0)
	elif not running_out:
		var desired := Geo.bearing_deg(w.position, goal)
		if w.phase == Weapon.Phase.CRUISE:
			desired += _snake_offset_deg(w, goal)
		var max_turn := w.spec.turn_rate_deg_s * dt
		w.heading_deg = fposmod(w.heading_deg + clampf(Geo.heading_delta(w.heading_deg, desired), -max_turn, max_turn), 360.0)

	var previous := w.position
	var step_from := w.position
	var distance_before := w.distance_flown_nm
	var travel := minf(w.speed_nm_per_s() * dt, maxf(w.spec.max_range_nm - distance_before, 0.0))
	w.position += Geo.heading_to_vector(w.heading_deg) * travel
	w.distance_flown_nm += travel

	if _hits_terrain(w, travel):
		w.phase = Weapon.Phase.DEAD
		w.dead_reason = "TERRAIN"
		return

	if w.phase == Weapon.Phase.CRUISE:
		if w.spec.is_torpedo():
			# A torpedo runs out before its seeker comes on, then searches the whole way in.
			# That is why a shot down a rough bearing is still worth taking.
			if w.distance_flown_nm >= w.spec.run_to_enable_nm:
				# Only the part of the step after run-out is inside the seeker basket.
				var enabled_fraction := clampf((w.spec.run_to_enable_nm - distance_before) / maxf(travel, 1e-9), 0.0, 1.0)
				previous = previous.lerp(w.position, enabled_fraction)
				previous = _try_acquire(w, previous)
				if w.phase == Weapon.Phase.CRUISE and w.circle_search_s < 0.0 and not w.lost_lock and not w.searching_on and w.delivery_spec == null and _aim_astern(w):
					_start_circle(w)  # it ran past its aim point, or got there before its seeker was on
		elif w.searching_on or w.spec.is_anti_radiation():
			# A passive seeker listens from the rail: it needs no aim point to be close to.
			previous = _try_acquire(w, previous)
		else:
			var radius := w.spec.acquisition_radius_nm()
			var enabled_fraction := _first_radius_contact_fraction(previous, w.position, w.aim_point, radius)
			if is_finite(enabled_fraction):
				previous = previous.lerp(w.position, enabled_fraction)
				previous = _try_acquire(w, previous)

	# Sweep the travelled segment instead of inflating the impact radius by speed. Fast rounds
	# must not skip a target, or hit one they passed a long way abeam while unable to turn.
	if w.phase == Weapon.Phase.TERMINAL and w.acquired != null and w.emitter_silent:
		if _segment_distance_squared(previous, w.position, w.emitter_point) <= IMPACT_MIN_NM * IMPACT_MIN_NM:
			if w.acquired.position.distance_to(w.emitter_point) <= ARM_MEMORY_NM:
				_resolve_impact(w)
			else:
				w.phase = Weapon.Phase.DEAD
				w.dead_reason = "TARGET LOST"  # it went quiet and moved off the spot
		elif w.distance_flown_nm >= w.spec.max_range_nm:
			# Still short of the last place it heard the emitter, with nothing left to fly.
			w.phase = Weapon.Phase.DEAD
			w.dead_reason = "RANGE EXHAUSTED"
	elif w.phase == Weapon.Phase.TERMINAL and w.acquired != null and _segment_distance_squared(previous, w.position, w.acquired.position) <= IMPACT_MIN_NM * IMPACT_MIN_NM:
		_resolve_impact(w)
	elif w.phase == Weapon.Phase.TERMINAL and w.acquired != null and w.spec.is_gun() and w.position.distance_to(w.acquired.position) > step_from.distance_to(w.acquired.position):
		# A shell is not steered round after what it was laid on: where it passes the target is
		# where it bursts or goes by, and the gunnery (Combat.hit_probability) decides which. An
		# aircraft that has moved off the laid point would otherwise be circled until the round
		# ran out of range.
		_resolve_impact(w)
	elif w.phase == Weapon.Phase.TERMINAL and w.acquired != null and w.spec.profile == "ballistic" and w.position.distance_to(w.acquired.position) > step_from.distance_to(w.acquired.position):
		# A ballistic round comes down once. Past its closest point it has no way back: it cannot
		# pull round at that speed and it has no height left to do it in. It has missed.
		w.phase = Weapon.Phase.DEAD
		w.dead_reason = "MISS"
		weapon_impact.emit(w.faction, w.spec, w.acquired, false)
	elif w.phase != Weapon.Phase.DEAD and w.lost_lock and w.search_on_end_nm >= 0.0 and w.distance_flown_nm >= w.search_on_end_nm:
		w.phase = Weapon.Phase.DEAD
		w.dead_reason = "TARGET LOST"
	elif w.phase != Weapon.Phase.DEAD and w.distance_flown_nm >= w.spec.max_range_nm:
		w.phase = Weapon.Phase.DEAD
		w.dead_reason = "TARGET LOST" if w.lost_lock else ("NO ACQUISITION" if w.searching_on or w.circle_search_s >= 0.0 else "RANGE EXHAUSTED")
		_credit_decoy(w)
	elif w.phase == Weapon.Phase.CRUISE and w.circle_search_s >= 0.0:
		w.circle_search_s += dt
		if w.circle_search_s >= CIRCLE_SEARCH_S:
			w.phase = Weapon.Phase.DEAD
			w.dead_reason = "NO ACQUISITION"
			_credit_decoy(w)


## A torpedo that decoys pulled off and that never found a hull again was defeated by them.
func _credit_decoy(w: Weapon) -> void:
	if w.decoyed_by == null:
		return
	var by := w.decoyed_by
	w.phase = Weapon.Phase.CRUISE  # defeat_weapon ends a live round
	defeat_weapon(w, "DECOYED", by)


## A torpedo that reaches its aim point with nothing in its seeker circles there, the seeker
## sweeping right round once a turn, for a bounded time, and then shuts down: the range on a
## sonar plot is the part most often wrong, and the target is most likely close about the point.
## GAMEPLAY_ESTIMATE.
const CIRCLE_PERIOD_S := 60.0
const CIRCLE_SEARCH_S := 150.0


func _start_circle(w: Weapon) -> void:
	w.circle_search_s = 0.0
	revision += 1


## Whether the aim point is close abaft the beam: a torpedo that has run past it.
static func _aim_astern(w: Weapon) -> bool:
	var to_aim := w.aim_point - w.position
	return to_aim.length() <= w.spec.acquisition_radius_nm() and to_aim.dot(Geo.heading_to_vector(w.heading_deg)) < 0.0


## Whether this round is being steered on the contact it was fired at: an update-capable weapon,
## or a torpedo on its wire, while the unit that fired it is afloat and still holds that contact.
## A wire runs back to a tube, so a torpedo an aircraft dropped or a rocket threw takes none.
func takes_updates(w: Weapon) -> bool:
	if w.delivery_spec != null or not w.spec.supports_midcourse_updates():
		return false
	if w.shooter == null or not w.shooter.alive or (w.spec.is_torpedo() and w.shooter.is_aircraft()):
		return false
	var t := w.target_track
	return t != null and t.status == Track.Status.ACTIVE and t.visible_to(w.shooter)


## A torpedo whose seeker is on and has nothing weaves either side of its course to the aim point,
## so the cone sweeps a band several times its own width instead of one narrow lane. It runs
## straight while it is still short of its enable point, when the weave would cost it the range to
## get there, and on the last stretch into the aim point, which it would otherwise orbit.
## GAMEPLAY_ESTIMATE, in the shape of the snake search of a modern heavyweight.
const SNAKE_DEG := 40.0
const SNAKE_PERIOD_NM := 1.2
const SNAKE_FADE_NM := 0.5
## The fraction of a weaving run that is made good along the course.
const SNAKE_PROGRESS := 0.85


func _snake_offset_deg(w: Weapon, goal: Vector2) -> float:
	if not w.spec.is_torpedo() or w.delivery_spec != null or w.distance_flown_nm < w.spec.run_to_enable_nm:
		return 0.0
	var to_go := w.position.distance_to(goal)
	if (w.spec.max_range_nm - w.distance_flown_nm) * SNAKE_PROGRESS < to_go:
		return 0.0
	var weave := sin(TAU * (w.distance_flown_nm - w.spec.run_to_enable_nm) / SNAKE_PERIOD_NM)
	return SNAKE_DEG * weave * clampf(to_go / SNAKE_FADE_NM - 0.5, 0.0, 1.0)


## Rocket-delivered ASW: fly to the held launch solution, then put a fresh torpedo into the
## water. The payload has its own speed, seeker and run distance, with no hidden target cue.
func _step_delivery(w: Weapon, dt: float) -> void:
	var travel := minf(w.speed_nm_per_s() * dt, maxf(w.spec.max_range_nm - w.distance_flown_nm, 0.0))
	var remaining := w.position.distance_to(w.aim_point)
	w.heading_deg = Geo.bearing_deg(w.position, w.aim_point)
	if remaining <= travel:
		w.position = w.aim_point
		if Terrain.is_land(w.position):
			w.phase = Weapon.Phase.DEAD
			w.dead_reason = "PAYLOAD LANDED ASHORE"
			return
		var payload := DataDB.weapon(w.spec.delivery_payload_id)
		if payload == null:
			w.phase = Weapon.Phase.DEAD
			w.dead_reason = "NO PAYLOAD"
			return
		w.delivery_spec = w.spec
		w.spec = payload
		w.distance_flown_nm = 0.0
		w.time_alive_s = 0.0
		# Keep the entry point as the centre of the payload's search.
		revision += 1
		payload_delivered.emit(w)
	else:
		w.position = w.position.move_toward(w.aim_point, travel)
		w.distance_flown_nm += travel
		if w.distance_flown_nm >= w.spec.max_range_nm:
			w.phase = Weapon.Phase.DEAD
			w.dead_reason = "DELIVERY RANGE EXHAUSTED"


## A round that has to stay low ends against the first ground it meets: the sea-skimmer into the
## headland, the torpedo into the shoal. It is not a defensive success and is never credited as
## one, so it dies here rather than through defeat_weapon(). Interceptors are exempt — they are
## fired upward at something closing head-on and the engagement resolves within a mile or two.
func _hits_terrain(w: Weapon, travel: float) -> bool:
	if Terrain.is_empty() or not Combat.profile_is_surface_bound(w.spec):
		return false
	# A round going for something ashore has to cross the coast to get there: a cruise missile
	# follows the ground in, a gun round arcs over the beach. The land it is aimed at is the
	# target, not an obstacle.
	if _bound_for_land(w):
		return false
	# A battery's round starts on dry ground. It is exempt until it has cleared its own coast,
	# and an ordinary low flyer from then on.
	if w.launched_ashore:
		if Terrain.is_land(w.position):
			return false
		w.launched_ashore = false
	if Terrain.is_land(w.position):
		return true
	# A fast round covers enough ground in one tick to step over a narrow spit, so above a
	# fraction of the chart resolution the whole step is tested rather than its end point.
	if travel <= Terrain.CELL_NM * 0.25:
		return false
	return Terrain.first_land_contact(w.position - Geo.heading_to_vector(w.heading_deg) * travel, w.position) >= 0.0


## Whether this interceptor's round is gone, dead or turned into the torpedo it carried, and the side
## that fired it still has the round on its picture because nobody saw it happen.
func _fate_unknown(w: Weapon) -> bool:
	var threat := w.intercept_target
	if threat.phase != Weapon.Phase.DEAD and (threat.delivery_spec == null or w.spec.target_types.has("torpedo")):
		return false
	return threat_manager != null and threat_manager.report_chased(w) != null


func _step_interceptor(w: Weapon, dt: float) -> void:
	var threat := w.intercept_target
	if _fate_unknown(w):
		# Whoever fired it has not seen what became of the round, so nothing about this missile may say:
		# it flies out its last solution as it would after one still running somewhere out of sight.
		if not radar_support_available(w.shooter, w.spec):
			w.unguided_s += dt
		var run := minf(w.speed_nm_per_s() * dt, maxf(w.spec.max_range_nm - w.distance_flown_nm, 0.0))
		w.position += Geo.heading_to_vector(w.heading_deg) * run
		w.distance_flown_nm += run
		if w.unguided_s > INTERCEPT_COAST_S or w.distance_flown_nm >= w.spec.max_range_nm:
			w.phase = Weapon.Phase.DEAD
			w.dead_reason = "GUIDANCE LOST" if w.unguided_s > INTERCEPT_COAST_S else "RANGE EXHAUSTED"
		return
	if threat.phase == Weapon.Phase.DEAD:
		w.phase = Weapon.Phase.DEAD
		w.dead_reason = "THREAT ALREADY DEFEATED"
		return
	# A SAM may coast through a guidance gap but cannot strike a rocket's
	# payload after it has entered the water.
	if threat.delivery_spec != null and not w.spec.target_types.has("torpedo"):
		w.phase = Weapon.Phase.DEAD
		w.dead_reason = "GUIDANCE LOST"
		return
	# A round is steered while the threat is inside its envelope and something is guiding it. A
	# break in the illuminator's line of sight on the way out costs nothing: the round flies its
	# last solution and needs the beam again only to home. Without guidance in the endgame, or
	# with its fire control gone or the threat out of its envelope, it coasts a few seconds on the
	# last solution and is then lost.
	var in_envelope := AirDefence._can_intercept(w.spec, threat)
	var guided := in_envelope and guidance_available(w.shooter, w.spec, threat)
	if guided:
		w.unguided_s = 0.0
	else:
		var endgame := w.position.distance_to(threat.position) <= w.spec.acquisition_radius_nm()
		if endgame or not in_envelope or not radar_support_available(w.shooter, w.spec):
			w.unguided_s += dt
			if w.unguided_s > INTERCEPT_COAST_S:
				w.phase = Weapon.Phase.DEAD
				w.dead_reason = "GUIDANCE LOST"
				return
	if guided:
		# Lead a moving inbound. Pointing only at its current position makes crossing shots chase
		# its wake, and an accurate swept collision check exposes the miss hidden by a wide radius.
		var aim := Combat.intercept_point(w.position, w.spec.speed_kn, threat.position, threat.heading_deg, threat.spec.speed_kn, true)
		var desired := Geo.bearing_deg(w.position, aim if aim.is_finite() else threat.position)
		var max_turn := w.spec.turn_rate_deg_s * dt
		w.heading_deg = fposmod(w.heading_deg + clampf(Geo.heading_delta(w.heading_deg, desired), -max_turn, max_turn), 360.0)
	var previous := w.position
	var travel := minf(w.speed_nm_per_s() * dt, maxf(w.spec.max_range_nm - w.distance_flown_nm, 0.0))
	w.position += Geo.heading_to_vector(w.heading_deg) * travel
	w.distance_flown_nm += travel
	# Interceptors are advanced before the inbound. Test relative motion through this tick,
	# including the inbound's remaining run, instead of a speed-dependent proximity radius.
	var flight_dt := travel / w.speed_nm_per_s() if w.speed_nm_per_s() > 0.0 else 0.0
	var threat_remaining := maxf(threat.spec.max_range_nm - threat.distance_flown_nm, 0.0)
	if threat.speed_nm_per_s() > 0.0:
		flight_dt = minf(flight_dt, threat_remaining / threat.speed_nm_per_s())
	elif threat_remaining <= 0.0:
		flight_dt = 0.0
	var intercept_end := previous + Geo.heading_to_vector(w.heading_deg) * w.speed_nm_per_s() * flight_dt
	var threat_travel := threat.speed_nm_per_s() * flight_dt
	var threat_end := threat.position + Geo.heading_to_vector(threat.heading_deg) * threat_travel
	if _segment_distance_squared(previous - threat.position, intercept_end - threat_end, Vector2.ZERO) > IMPACT_MIN_NM * IMPACT_MIN_NM:
		if w.distance_flown_nm >= w.spec.max_range_nm:
			w.phase = Weapon.Phase.DEAD
			w.dead_reason = "RANGE EXHAUSTED"
		return
	w.phase = Weapon.Phase.DEAD
	if rng.randf() < Combat.intercept_probability(w.spec, threat.spec):
		w.dead_reason = "INTERCEPT"
		defeat_weapon(threat, "INTERCEPTED", w.shooter)
	else:
		w.dead_reason = "INTERCEPT MISS"


static func _segment_distance_squared(from: Vector2, to: Vector2, point: Vector2) -> float:
	var delta := to - from
	var fraction := clampf((point - from).dot(delta) / maxf(delta.length_squared(), 1e-12), 0.0, 1.0)
	return point.distance_squared_to(from + delta * fraction)


## The first point of a step inside a circle. INF means the entire step misses the basket.
static func _first_radius_contact_fraction(from: Vector2, to: Vector2, point: Vector2, radius: float) -> float:
	var offset := from - point
	var c := offset.length_squared() - radius * radius
	if c <= 0.0:
		return 0.0
	var delta := to - from
	var a := delta.length_squared()
	if a <= 1e-12:
		return INF
	var b := offset.dot(delta)
	var discriminant := b * b - a * c
	if discriminant < 0.0:
		return INF
	var fraction := (-b - sqrt(discriminant)) / a
	return fraction if fraction >= 0.0 and fraction <= 1.0 else INF


## First intersection of a swept forward search cone and its range circle. Clip the segment
## against the two cone boundary half-planes, then the circle. This catches fast passes without
## acquiring something behind the seeker or inventing an impact before the lock point.
static func first_seeker_contact_fraction(from: Vector2, to: Vector2, point: Vector2, radius: float, heading_deg: float, half_angle_deg: float) -> float:
	var delta := to - from
	var relative := point - from
	var forward := Geo.heading_to_vector(heading_deg)
	var side := Vector2(forward.y, -forward.x)
	var angle := deg_to_rad(clampf(half_angle_deg, 0.1, 89.9))
	var low := 0.0
	var high := 1.0
	for sign_value: float in [-1.0, 1.0]:
		var normal := forward * sin(angle) + side * (sign_value * cos(angle))
		var start := relative.dot(normal)
		var rate := -delta.dot(normal)
		if absf(rate) < 1e-9:
			if start < -1e-7:
				return INF
		elif rate > 0.0:
			low = maxf(low, -start / rate)
		else:
			high = minf(high, -start / rate)
	if low > high + 1e-7 or high < 0.0 or low > 1.0:
		return INF
	low = clampf(low, 0.0, 1.0)
	high = clampf(high, low, 1.0)
	var clipped_from := from.lerp(to, low)
	var fraction := _first_radius_contact_fraction(clipped_from, from.lerp(to, high), point, radius)
	return lerpf(low, high, fraction) if is_finite(fraction) else INF


## Slack on the distance within which _try_acquire asks a hull whether the seeker found it. Not a
## tuning value: far larger than any rounding in the contact tests, far smaller than a seeker.
const SEEKER_PREFILTER_MARGIN_NM := 0.05


## Return the actual lock point, so an impact cannot use travel completed before acquisition.
## Terminal search cannot read the commander's identities: neutral traffic can be acquired just
## like hostile traffic, which is why the discipline belongs at launch. It does tell its own side
## (seeker_sees), and the firing platform is excluded from its own seeker.
## Of everything in the basket the round takes what it was sent for. One still being steered by
## radar or datalink at a contact its shooter holds waits for the unit under that contact; any
## other takes whatever lies nearest its aim point, not whatever crossed the cone first, and
## looks before it commits (_lock_is_due).
## A round still separating from its launcher takes no return alongside it (SAFE_SEPARATION_NM);
## a short shot that opens its seeker at launch would otherwise lock the section's wingman.
## A rocket-delivered payload enters the water on the held datum and searches around its entry
## point, so the boat it was dropped on is never "astern" of it.
func _try_acquire(w: Weapon, previous: Vector2) -> Vector2:
	var radius := w.spec.acquisition_radius_nm()
	var around_entry := w.delivery_spec != null
	var separation := clampf(w.spec.min_range_nm, IMPACT_MIN_NM, SAFE_SEPARATION_NM)
	var separating := w.shooter != null and not around_entry and w.distance_flown_nm < separation
	var designated := designated_unit(w)
	# A round searching on down its heading, or a payload circling its entry point, has no aim
	# point worth the name: it takes what is nearest itself.
	var reference := w.position if w.searching_on or around_entry else w.aim_point
	# A seeker opened on the basket round an aim point, as against one searching its way in.
	var on_basket := not (w.searching_on or around_entry or w.spec.is_torpedo() or w.spec.is_anti_radiation())
	# Fired at a ship or a target ashore, such a seeker is gated on the range of its aim point. A
	# hull closer than that by more than the solution can be wrong (Combat.protected_spread_nm, the
	# margin the launch check keeps protected traffic out of) lies short of the target; a seeker
	# that opens on the rail, a shot inside its own seeker range, would otherwise take the first one
	# crossing its cone near the shooter. An aircraft may be overhauled from astern, so a shot at one
	# is not gated this way.
	var range_gate := -INF
	if on_basket and (w.target_track == null or w.target_track.domain != "air"):
		var spread := Combat.protected_spread_nm(w.spec, w.target_track, w.launch_range_nm) if w.target_track != null else Combat.PROTECTED_GUARD_NM
		range_gate = w.position.distance_to(reference) - spread
	var best: Unit = null
	var best_fraction := INF
	var best_d_squared := INF
	# The seeker can only find what comes within its radius of the step just flown, so a hull
	# further than that from every point of the step is passed over before the seeker's own
	# questions are asked. The bound is a circle round the step's midpoint, with a margin far
	# beyond any rounding in the contact tests, so nothing they would find is passed over.
	var middle := (previous + w.position) * 0.5
	var reach := radius + previous.distance_to(w.position) * 0.5 + SEEKER_PREFILTER_MARGIN_NM
	var reach_squared := reach * reach
	for u in unit_manager.tick_roster().active:
		if middle.distance_squared_to(u.position) > reach_squared:
			continue
		if u == w.shooter or not seeker_sees(w, u):
			continue
		if separating and u.position.distance_to(w.shooter.position) < separation:
			continue
		if u != designated and w.position.distance_to(u.position) < range_gate:
			continue
		var fraction := _first_radius_contact_fraction(previous, w.position, u.position, radius) if around_entry else first_seeker_contact_fraction(previous, w.position, u.position, radius, w.heading_deg, w.spec.seeker_half_angle_deg)
		if not is_finite(fraction):
			continue
		if u == designated:
			best = u
			best_fraction = fraction
			break
		var d_squared := reference.distance_squared_to(u.position)
		if d_squared < best_d_squared:
			best = u
			best_fraction = fraction
			best_d_squared = d_squared
	var at_aim := not w.searching_on and w.circle_search_s < 0.0 and _segment_distance_squared(previous, w.position, w.aim_point) <= IMPACT_MIN_NM * IMPACT_MIN_NM * 4.0
	if best != null and best != designated and on_basket and not at_aim:
		# Its own contact is still ahead of it: something else crossing the cone is not the target.
		if designated != null or not _lock_is_due(w, best, radius):
			best = null
	if best != null and w.spec.is_anti_radiation():
		w.emitter_point = best.position
		w.emitter_silent = false
	if best == null:
		if at_aim:
			if w.spec.is_torpedo():
				_start_circle(w)
			elif searches_on(w):
				# An aircraft that turned after the last update is somewhere ahead: the round holds
				# its heading with the seeker on rather than dying on an empty patch of sky.
				w.searching_on = true
				w.aim_point = w.position + Geo.heading_to_vector(w.heading_deg) * maxf(w.spec.max_range_nm - w.distance_flown_nm, 0.0)
			else:
				w.phase = Weapon.Phase.DEAD
				w.dead_reason = "NO ACQUISITION"
		return previous
	w.acquired = best
	w.lost_lock = false
	w.circle_search_s = -1.0
	if w.decoyed_by != null:
		# Come round onto a hull again after decoys broke its lock: that ship's countermeasures
		# get another try at it.
		w.decoyed_by = null
		w.decoy_attempted = false
	w.phase = Weapon.Phase.TERMINAL
	return previous.lerp(w.position, best_fraction)


## Whether a seeker that has found `u` should take it now or look a little longer. The first
## return to cross the cone is seldom the one nearest the aim point: the far side of the basket
## comes into range a moment later. The round commits once everything nearer the aim point than
## `u` is inside its range, or when flying on would lose `u` out of the cone, or when it is about
## to arrive.
func _lock_is_due(w: Weapon, u: Unit, radius: float) -> bool:
	var to_aim := w.position.distance_to(w.aim_point)
	if u.position.distance_to(w.aim_point) <= radius - to_aim:
		return true
	var lead := w.speed_nm_per_s() * LOCK_LEAD_S
	if to_aim <= lead:
		return true
	var ahead := w.position + Geo.heading_to_vector(w.heading_deg) * lead
	return not is_finite(first_seeker_contact_fraction(ahead, ahead, u.position, radius, w.heading_deg, w.spec.seeker_half_angle_deg))


## The unit a round is being steered at: the one under the contact it was fired at, while the
## round takes updates (command, semi-active or datalink guidance) and its living shooter still
## holds that contact. Gunfire counts: the shell is not guided, but the mount is laid by a director
## that is tracking that contact and no other. Null for a launch-and-leave round, a stale or lost
## contact, or a target the seeker can no longer see; the round then finds its own target at the
## aim point.
func designated_unit(w: Weapon) -> Unit:
	var t := w.target_track
	if t == null or w.delivery_spec != null or not (w.spec.supports_midcourse_updates() or w.spec.is_gun()):
		return null
	if w.spec.is_torpedo() and not takes_updates(w):
		return null
	if w.shooter == null or not w.shooter.alive or t.status != Track.Status.ACTIVE or not t.visible_to(w.shooter):
		return null
	var u := t.truth
	return u if u != null and u != w.shooter and seeker_sees(w, u) else null


## Whether a round that finds nothing at its aim point flies on searching: one fired at an aircraft,
## which may have turned since the solution was last updated. A round at a ship or a submarine
## ends there, as it always has; a torpedo circles there first (_start_circle).
static func searches_on(w: Weapon) -> bool:
	if w.spec.is_anti_radiation():
		return true  # a bearing gives no range: it listens the whole way down it
	return w.target_track != null and w.target_track.domain == "air" and w.delivery_spec == null and not w.spec.is_torpedo() and not w.is_interceptor()


## Decoys have beaten the lock on `from`. The seeker searches on along its heading; if another
## ship lies in its cone and basket it may take that instead. Otherwise a missile is spent, and a
## torpedo, which has battery left and is still in the water with its target, drops the lock and
## searches again (_lose_to_decoy).
func seduce(w: Weapon, from: Unit) -> Unit:
	if w.phase == Weapon.Phase.DEAD:
		return null
	w.seductions += 1
	var best: Unit = null
	if w.seductions <= MAX_SEDUCTIONS and rng.randf() < SEDUCED_REACQUIRE_P:
		var best_d := w.spec.acquisition_radius_nm()
		for u in unit_manager.tick_roster().active:
			if u == from or u == w.shooter or not seeker_sees(w, u):
				continue
			var d := w.position.distance_to(u.position)
			if d > best_d:
				continue
			if not is_finite(first_seeker_contact_fraction(w.position, w.position, u.position, best_d, w.heading_deg, w.spec.seeker_half_angle_deg)):
				continue
			best = u
			best_d = d
	if best == null:
		if w.spec.is_torpedo():
			_lose_to_decoy(w, from)
		else:
			defeat_weapon(w, "DECOYED", from)
		return null
	w.acquired = best
	w.lost_lock = false
	w.phase = Weapon.Phase.TERMINAL
	w.decoy_attempted = false  # the new target gets its own chance to decoy it; acoustic tries are per ship already
	revision += 1
	weapon_seduced.emit(w, from, best)
	return best


## The chance a torpedo pulled off by decoys can still tell its target from their noise when it
## comes round again. GAMEPLAY_ESTIMATE.
const TORPEDO_REATTACK_P := 0.3


## A torpedo whose lock the decoys have broken circles where it lost it, as it would at an empty aim
## point. Mostly it stays fooled by the decoys' noise and will not take that ship again; the rest
## of the time it can re-attack, and the ship's countermeasures get another try. If it finds
## nothing it ends as decoyed, to the credit of the ship that fooled it.
func _lose_to_decoy(w: Weapon, from: Unit) -> void:
	w.acquired = null
	w.phase = Weapon.Phase.CRUISE
	w.decoyed_by = from
	if rng.randf() >= TORPEDO_REATTACK_P:
		w.decoy_fooled[from.id] = true
	_start_circle(w)
	torpedo_decoyed.emit(w, from)


## What this round's seeker can lock. Never a unit of the side that fired it: its own force is
## the one thing a round is told about before it leaves the rail. An anti-radiation seeker hears
## only a radar that is transmitting, and is set against the other side's emitters: it does not
## take a neutral's either.
func seeker_sees(w: Weapon, u: Unit) -> bool:
	if u.faction == w.faction or not can_target(w.spec, u) or w.decoy_fooled.has(u.id):
		return false
	if not w.spec.is_anti_radiation():
		return true
	if track_manager != null and track_manager.neutral_factions.has(u.faction):
		return false
	return u.radar_emitting() or u.jamming()


## Whether this round is on its way to a target ashore, by seeker lock or by the track it was
## fired at.
static func _bound_for_land(w: Weapon) -> bool:
	if w.acquired != null:
		return w.acquired.spec.domain == "land"
	return w.target_track != null and w.target_track.domain == "land"


## A seeker only works in its own medium. An anti-ship missile cannot find a submerged boat, and
## a torpedo is no use against something that is not in the water.
static func can_target(spec: WeaponSpec, u: Unit) -> bool:
	if not u.is_engageable():
		return false
	if u.spec.domain == "land":
		return spec.target_types.has("land")
	if u.in_flight():
		return spec.target_types.has("air")
	if u.is_submarine():
		# An anti-submarine torpedo follows a boat to any depth, the surface included: coming up
		# to periscope depth is not an escape. A surface seeker needs something above the water.
		return spec.target_types.has("subsurface") or (not u.submerged() and spec.target_types.has("surface"))
	return spec.target_types.has("surface")


func _resolve_impact(w: Weapon) -> void:
	var target := w.acquired
	w.phase = Weapon.Phase.DEAD
	var pk := Combat.hit_probability(w.spec, target, w.distance_flown_nm, running_from(w, target))
	if w.emitter_silent:
		pk *= ARM_MEMORY_PK
	var hit := rng.randf() < pk
	w.dead_reason = "HIT" if hit else "MISS"
	if hit:
		# An aircraft is not a ship that can absorb a hit and fight on: a warhead that reaches it
		# brings it down, whatever the weapon's rating against a hull.
		var amount := maxf(w.spec.damage, target.health) if target.is_aircraft() else w.spec.damage
		var destroyed := Damage.apply(target, amount, w.spec.type, w.faction)
		if w.spec.is_anti_radiation() and not destroyed:
			# It flew down the beam into the antenna it was listening to.
			target.components["sensors"] = maxf(target.component("sensors") - ARM_SENSOR_LOSS, 0.0)
		weapon_impact.emit(w.faction, w.spec, target, true)
		if destroyed:
			unit_destroyed.emit(target, w.faction)
	else:
		weapon_impact.emit(w.faction, w.spec, target, false)


## A torpedo's target is running from it: its side heard the torpedo homing on it (TorpedoDefence
## records that) and it is on a course within TORPEDO_RUN_AWAY_DEG of the torpedo's own, opening.
## GAMEPLAY_ESTIMATE.
const TORPEDO_RUN_AWAY_DEG := 60.0


static func running_from(w: Weapon, target: Unit) -> bool:
	if not w.spec.is_torpedo() or not w.heard_by.has(target.id):
		return false
	return absf(Geo.heading_delta(w.heading_deg, target.heading_deg)) <= TORPEDO_RUN_AWAY_DEG


## One abstract guidance channel per distinct air target, across manual and automatic shots.
## Self-contained CIWS and air-to-air missiles do not reserve ship SAM channels.
func channel_targets(shooter: Unit) -> Dictionary:
	if _channel_batch:
		var held: Dictionary = _channel_cache.get(shooter, {})
		for target in held.keys():
			if target is Weapon and target.phase == Weapon.Phase.DEAD and not _still_chased(shooter, target):
				held.erase(target)
		return held
	var targets := {}
	for w in in_flight:
		if w.shooter != shooter or w.phase == Weapon.Phase.DEAD or not w.spec.requires_fire_control_channel():
			continue
		if w.intercept_target != null and (w.intercept_target.phase != Weapon.Phase.DEAD or _fate_unknown(w)):
			targets[w.intercept_target] = true
		elif w.target_track != null and w.target_track.domain == "air":
			targets[w.target_track] = true
	for p: Dictionary in _pending:
		if p["shooter"] == shooter and p["spec"].requires_fire_control_channel() and p["track"].domain == "air":
			targets[p["track"]] = true
	return targets


func _still_chased(shooter: Unit, target: Weapon) -> bool:
	return threat_manager != null and in_flight.any(func(w: Weapon) -> bool: return w.shooter == shooter and w.intercept_target == target and w.phase != Weapon.Phase.DEAD and _fate_unknown(w))


func channel_available(shooter: Unit, target: RefCounted) -> bool:
	var targets := channel_targets(shooter)
	return targets.has(target) or targets.size() < shooter.spec.fire_control_channels


## Every side with a unit on this roster, in the order each first appears. The defence steps ask it
## each second to learn whether any side has a round to answer before they walk thousands of
## units. A unit's side is fixed for its life and a roster is only ever added to or emptied, so the
## answer holds until the roster's size or last unit changes (an emptied roster refilled to the
## same size ends on a new unit).
func roster_factions(um: UnitManager) -> PackedStringArray:
	var units := um.units
	var last: Unit = units[-1] if not units.is_empty() else null
	if not is_same(units, _factions_roster) or units.size() != _factions_roster_size or last != _factions_roster_last:
		_factions = PackedStringArray()
		for u: Unit in units:
			if not _factions.has(u.faction):
				_factions.append(u.faction)
		_factions_roster = units
		_factions_roster_size = units.size()
		_factions_roster_last = last
	return _factions


func begin_channel_batch() -> void:
	_channel_cache = _all_channel_targets()
	_channel_batch = true


func end_channel_batch() -> void:
	_channel_batch = false
	_channel_cache.clear()


func _all_channel_targets() -> Dictionary:
	var all := {}
	for w in in_flight:
		if w.shooter == null or w.phase == Weapon.Phase.DEAD or not w.spec.requires_fire_control_channel():
			continue
		var target: RefCounted = w.intercept_target if w.intercept_target != null else w.target_track
		if target == null or (target is Weapon and target.phase == Weapon.Phase.DEAD and not _fate_unknown(w)) or (target is Track and target.domain != "air"):
			continue
		var held: Dictionary = all.get(w.shooter, {})
		held[target] = true
		all[w.shooter] = held
	for p: Dictionary in _pending:
		if p.spec.requires_fire_control_channel() and p.track.domain == "air":
			var held: Dictionary = all.get(p.shooter, {})
			held[p.track] = true
			all[p.shooter] = held
	return all


func channel_loads() -> Dictionary:
	var loads := {}
	# A dead target may not have been queried through channel_targets again yet.
	var all := _all_channel_targets()
	for shooter in all:
		loads[shooter] = all[shooter].size()
	return loads


## Command/semi-active SAMs need a working emitting fire-control system. Autonomous
## seekers and self-contained CIWS remain independent of the ship's search-radar switch.
static func radar_support_available(shooter: Unit, spec: WeaponSpec) -> bool:
	if not spec.requires_radar_support():
		return true
	return shooter != null and shooter.alive and shooter.radar_on and shooter.emcon != Unit.Emcon.SILENT and float(shooter.components.get("sensors", 1.0)) > 0.15


static func interceptor_support_available(shooter: Unit, spec: WeaponSpec, threat: Weapon) -> bool:
	if not radar_support_available(shooter, spec):
		return false
	if not spec.requires_radar_support():
		return true
	if Detection.guidance_jammed(shooter, threat.position, threat.spec.signature_factor):
		return false
	# A consort's detection is a cue, not illumination through the earth or an island.
	var horizon := Detection.radar_horizon_nm(Detection.mast_or_altitude_m(shooter), threat.flight_altitude_m())
	return shooter.position.distance_to(threat.position) <= horizon and not Detection.terrain_hides_weapon(shooter, threat)


## Unknown altitude cannot certify a low-target illuminator path: use a conservative sea-level
## estimate until a radar observation supplies height. The decision never follows Track.truth.
static func track_support_available(shooter: Unit, spec: WeaponSpec, track: Track) -> bool:
	if not radar_support_available(shooter, spec):
		return false
	if not spec.requires_radar_support() or track == null or track.domain != "air":
		return true
	# The plot does not say how big the target is; a full-sized aircraft is assumed.
	if Detection.guidance_jammed(shooter, track.position, 1.0):
		return false
	# A height measured when the contact was last plotted says nothing about one that has since
	# dropped out of sight: a coasting track is assumed to be on the deck.
	var altitude := maxf(track.altitude_m, 0.0) if track.status == Track.Status.ACTIVE else 0.0
	var horizon := Detection.radar_horizon_nm(Detection.mast_or_altitude_m(shooter), altitude)
	return shooter.position.distance_to(track.position) <= horizon and not Terrain.masks_line_of_sight(shooter.position, Detection.mast_or_altitude_m(shooter), track.position, altitude)


## Which of those tests failed, in the commander's words and in the same order. Reads the plot only.
static func guidance_fault(shooter: Unit, spec: WeaponSpec, track: Track) -> String:
	if not radar_support_available(shooter, spec):
		if float(shooter.components.get("sensors", 1.0)) <= 0.15:
			return "RADAR OUT OF ACTION"
		return "RADAR SILENT BY ORDER" if shooter.emcon == Unit.Emcon.SILENT else "RADAR OFF"
	if track != null and Detection.guidance_jammed(shooter, track.position, 1.0):
		return "JAMMED ON THAT BEARING"
	return "CONTACT BELOW THE HORIZON OR BEHIND LAND"


## Whether this interceptor can be guided onto this round: by the shooter's own fire control, or
## over the link by a consort's (`network_guide`).
func guidance_available(shooter: Unit, spec: WeaponSpec, threat: Weapon) -> bool:
	return interceptor_support_available(shooter, spec, threat) or network_guide(shooter, spec, threat) != null


## The consort carrying a networked shot at a round in flight, or null. Only between ships that are
## both fitted for integrated fire control and both on the link, and only when the consort's own
## radar is up and has the round inside its own horizon with no land in between: the network moves
## the shot, it does not see through the earth. Weapons that guide themselves never need one.
func network_guide(shooter: Unit, spec: WeaponSpec, threat: Weapon) -> Unit:
	if not _networked_shooter(shooter, spec):
		return null
	for u: Unit in unit_manager.tick_roster().active:
		if _networked_consort(shooter, u) and interceptor_support_available(u, spec, threat):
			return u
	return null


## Whether some consort fitted to carry this ship's shot passes `able`. For the displays, which judge a
## round by the report on it.
func consort_covers(shooter: Unit, spec: WeaponSpec, able: Callable) -> bool:
	return _networked_shooter(shooter, spec) and unit_manager.tick_roster().active.any(func(u: Unit) -> bool: return _networked_consort(shooter, u) and able.call(u))


## The same for a shot at an aircraft on the plot.
func track_guidance_available(shooter: Unit, spec: WeaponSpec, track: Track) -> bool:
	return track_support_available(shooter, spec, track) or network_track_guide(shooter, spec, track) != null


func network_track_guide(shooter: Unit, spec: WeaponSpec, track: Track) -> Unit:
	if track == null or not _networked_shooter(shooter, spec):
		return null
	for u: Unit in unit_manager.tick_roster().active:
		if _networked_consort(shooter, u) and track.visible_to(u) and track_support_available(u, spec, track):
			return u
	return null


func _networked_shooter(shooter: Unit, spec: WeaponSpec) -> bool:
	return unit_manager != null and shooter != null and shooter.alive and spec.requires_radar_support() and shooter.spec.cooperative_engagement and shooter.datalink_connected()


func _networked_consort(shooter: Unit, u: Unit) -> bool:
	return u != shooter and u.alive and u.faction == shooter.faction and u.spec.cooperative_engagement and u.datalink_connected() and not u.is_aircraft()

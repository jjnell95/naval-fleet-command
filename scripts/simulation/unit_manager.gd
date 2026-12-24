class_name UnitManager
extends Node
## Owns all ground-truth Units and advances them on simulation ticks.

signal unit_added(unit: Unit)
## The commander's submarine reporting rules have taken effect, even while paused.
signal submarine_comms_configured
signal order_issued(unit: Unit, order: Order)
signal investigation_ended(unit: Unit, track: Track, reason: String)
## An attack task finished on its own: "Target destroyed", "Contact lost", "Magazines empty",
## "Weapons hold", "Launchers damaged" or an availability reason. Replacing it with another order
## is silent, as it is for an investigation.
signal attack_ended(unit: Unit, track: Track, reason: String)
## The platform went back to its standing assignment by itself: after a task ("Contact classified",
## "Target destroyed") or after refuelling. A return the commander ordered is an ordinary order.
signal jamming_ended(unit: Unit, track: Track, reason: String)
signal station_resumed(unit: Unit, reason: String)
## A return to station could not be made: the guide was lost, the circuit is blocked, the airframe
## is committed to recovery. The platform keeps its present orders.
signal station_unavailable(unit: Unit, reason: String)
## A task ended and the platform took up the route it had interrupted, by itself. Not raised for a
## return to station (station_resumed), nor when there was no route to go back to.
signal route_resumed(unit: Unit, reason: String)
## A hull ran out of water: held against a coast without headway, it has stopped and given up the
## leg it was on. Raised once, and not when a task was steering it: the task then ends with the
## reason "Blocked by coast" and reports through its own signal.
signal blocked_by_coast(unit: Unit)

## How far inside a weapon's reach an attacking platform settles: on the edge of the envelope a
## target that opens a few knots is out of range again before the salvo is away. GAMEPLAY.
const ATTACK_STANDOFF_FRACTION := 0.8
## A pause between salvos at the same contact, to let the plot show what the last one did.
const ATTACK_ASSESS_S := 20.0
## An attack held this long without being able to fire or close ends with the reason, rather
## than parking the platform indefinitely. GAMEPLAY.
## A standing attack closes on a stale plot for this long before giving it back. GAMEPLAY_ESTIMATE.
const ATTACK_STALE_S := 240.0
const ATTACK_STALL_S := 180.0
## A ship that has to close for an attack does so at this much of what her plant will give now,
## unless she was already ordered faster. GAMEPLAY.
const ATTACK_CLOSING_FRACTION := 0.85
## Settled inside the standoff, a platform holds the band until the range has opened this far past
## it. The weapon reaches 1.25 standoffs, so it is still in range when it turns to close again.
const ATTACK_HOLD_RELEASE := 1.12
## A fixed-wing aircraft attacking a ship or a shore target stays outside this much of the weapon's
## reach once it is in range, rather than flying on over the defences it has just woken. GAMEPLAY.
const ATTACK_HOLD_OFF_FRACTION := 0.7
## A contact making less than this is circled at the standoff; a faster one is paralleled.
const ATTACK_PARALLEL_MIN_KN := 3.0
## A boat holds her firing range no faster than this, to keep her own sonar. GAMEPLAY_ESTIMATE.
const ATTACK_QUIET_KN := 6.0
## A hull closing on its firing point counts as making way when it gains this much of the distance
## its speed should cover; pressed against a coast it gains nothing however fast the screws turn.
const ATTACK_PROGRESS_FRACTION := 0.1
## How long a helicopter stays in the dip trying to turn its own bearing into a range before it
## raises the dome and runs down the bearing instead. GAMEPLAY_ESTIMATE.
const ATTACK_LOCALISE_S := 300.0
## A consort with a screen station closes for her shot only while the firing point lies this near
## her station; a contact further off is engaged from the screen or not at all, so an attack never
## takes an escort out of the screen to chase. GAMEPLAY_ESTIMATE.
const ATTACK_SCREEN_LEASH_NM := 3.0
## Held to her station, she leaves it again only once the firing point is this much of the leash
## from it, so a contact on the edge does not take her out and back every few seconds.
const ATTACK_SCREEN_RELEASE := 0.8
## A hull closing on a contact the plot says she gains on more slowly than this is in a chase she
## cannot win, and the stall guard counts it. GAMEPLAY_ESTIMATE.
const ATTACK_MIN_CLOSING_KN := 1.0
const NO_SEA_ROUTE_TO_CONTACT := "No sea route to the contact"
const NO_ASSESSMENT := "Salvo expended on an old plot: no damage assessment"
const EFFECT_NOT_OBSERVED := "Salvo expended: effect not observed"
const PROBABLE_LOSS := "Probable loss"
## A look this long after a salvo's time still belongs to the moment it arrived.
const ATTACK_LOOK_MARGIN_S := 2.0
## With nothing left to fire there is no pause to take, only time for the last salvo's result.
const ATTACK_LAST_LOOK_S := 3.0
const NO_SEA_ROUTE_TO_FIRE := "No sea route to a firing position"
const SCREEN_HELD := "Out of reach from her screen station"
const SCREEN_HELD_PHASE := "Holding station · contact out of reach"

## A view of the full roster in the original order. Keep the original indices too:
## sensor slices, saves and seeded draws must still refer to exactly the same units.
## Replacing the view leaves any loop already using the previous one intact.
class TickRoster:
	var active: Array[Unit] = []
	var indices := PackedInt32Array()
	var aircraft: Array[Unit] = []
	var parked: Array[Unit] = []
	var settling: Array[Unit] = []
	var size: int
	var last: Unit

	static func idle(u: Unit) -> bool:
		return u.idle_on_deck() and u.station_kind != "formation" and is_inf(u.formation_speed_cap_kn)

	func _init(list: Array[Unit]) -> void:
		size = list.size()
		last = list[-1] if size > 0 else null
		var hosts := {}
		for i in size:
			var u := list[i]
			if u.spec != null and u.is_aircraft():
				# Keep a lost deck's wing on the aviation cycle for its loss reports.
				# A plane listed before its host rides the deck before the host moves.
				if u.flight_state == Unit.FlightState.STOWED and u.alive and hosts.has(u.home):
					if idle(u):
						parked.append(u)
						continue
					settling.append(u)
				aircraft.append(u)
			elif u.alive:
				hosts[u] = true
			active.append(u)
			indices.append(i)


var units: Array[Unit] = []
var _tick_roster: TickRoster
## The attack task fires through here. Simulation sets it; a unit manager without one can still
## steer an attack but never shoots.
var weapon_manager: WeaponManager:
	set(value):
		if weapon_manager != null and weapon_manager.weapon_fired.is_connected(_on_weapon_fired):
			weapon_manager.weapon_fired.disconnect(_on_weapon_fired)
		weapon_manager = value
		if weapon_manager != null:
			weapon_manager.weapon_fired.connect(_on_weapon_fired)
## Simulation time as of the last tick, for the attack task's firing checks and salvo pacing.
var now_s := 0.0
## Sides whose platforms attack a contact their own investigation has just identified as hostile,
## within the rules of engagement (the Classic option): faction -> true. Plain data the shell
## sets; a side not listed only reports what it found. Not cleared with the units: it is how the
## commander plays, not part of the scenario.
var engage_on_hostile_id: Dictionary = {}
var _next_id := 1


func add_unit(u: Unit) -> void:
	u.id = _next_id
	_next_id += 1
	register_unit(u)
	unit_added.emit(u)


## Also called after restoring the saved fields, without assigning a new id or
## announcing a reinforcement. A change only dirties the view, never rebuilds it
## once per arriving aircraft.
func register_unit(u: Unit) -> void:
	units.append(u)
	u.deployment_changed.connect(_invalidate_roster)
	_invalidate_roster()


func _invalidate_roster() -> void:
	_tick_roster = null


func tick_roster() -> TickRoster:
	if _tick_roster == null or _tick_roster.size != units.size() \
			or (not units.is_empty() and _tick_roster.last != units[-1]):
		_tick_roster = TickRoster.new(units)
	return _tick_roster


## `now` is the simulation clock; a caller without one (the tests) lets the manager keep its own.
func tick(dt: float, now := -1.0) -> void:
	now_s = now if now >= 0.0 else now_s + dt
	var roster := tick_roster()
	Formation.update_speed_caps(roster.active)
	var axes := Formation.GuideAxes.new()
	for u in roster.active:
		if not u.alive:
			continue
		if u.spec.domain == "air" and u.idle_on_deck():
			u.ride_deck()
			continue
		var comms := u.comms_enabled and SubmarineComms.restricted(u)
		if comms:
			_deliver_submarine_orders(u, SubmarineComms.step(u, now_s))
		if u.evasion_remaining_s != 0.0 or u.countermeasure_remaining_s != 0.0 or u.countermeasure_reload_s != 0.0:
			DefensiveResponse.tick(u, dt)
		if comms:
			_handoff_submarine_tasks(u)
		if u.investigation_track != null:
			_step_investigation(u, dt)
		if u.attack_track != null:
			_step_attack(u, dt)
		# A task ended by an order rather than by its own step (fire cancelled) still hands the
		# platform back to what it was doing.
		if u.plan_kept and u.attack_track == null and u.investigation_track == null:
			_finish_task(u, u.task_generation, u.attack_result if u.attack_result != "" else u.investigation_result)
		# A consort's stationing and movement use the same current plant condition.
		var top_speed := -1.0
		if u.formation_leader != null:
			top_speed = u.effective_max_speed()
			Formation.step(u, top_speed, axes)
		if u.jam_track != null:
			_step_jamming(u)
		var was_blocked := u.coast_blocked
		Movement.step(u, dt, top_speed)
		if u.coast_blocked and not was_blocked:
			_report_blocked_by_coast(u)
		# Detach before the next sensor cycle can update the shared picture after diving.
		if comms:
			_handoff_submarine_tasks(u)
			SubmarineComms.observe_navigation(u, now_s)
	# A moving deck is the sole source of a parked plane's pose. No task, timer,
	# formation, damage, sensor or AI work is due for these airframes.
	for a in roster.parked:
		a.ride_deck()
	# The last timer or formation duty can end without a flight state change.
	for a in roster.settling:
		if TickRoster.idle(a):
			_invalidate_roster()
			break


## An aimed jammer keeps its beam on the plot. When the contact is gone it goes back to covering
## every radar in reach; silenced or landed, it has simply stopped.
func _step_jamming(u: Unit) -> void:
	var t := u.jam_track
	var reason := ""
	if not u.jamming():
		u.jam_track = null
		return
	if t.confirmed_destroyed:
		reason = "Target destroyed"
	elif t.status == Track.Status.LOST:
		reason = "Contact lost"
	elif t.identity in ["FRIENDLY", "NEUTRAL"]:
		reason = "Contact is not hostile"
	if reason != "":
		u.jam_track = null
		jamming_ended.emit(u, t, reason)


## Why this platform cannot aim a jammer at this contact, or "". Judged from the plot alone: whether
## the contact has a radar, and whether it is on, is for ESM to say.
static func jam_rejection(u: Unit, track: Track) -> String:
	if u == null or not u.alive or not u.has_jammer():
		return "No jammer aboard"
	if not u.is_engageable() or u.submerged():
		return "Must be airborne to jam" if u.is_aircraft() else "Cannot jam while submerged"
	if track == null:
		return "" if u.jam_track != null else "Already jamming every radar in reach"
	if track.status == Track.Status.LOST or track.confirmed_destroyed:
		return "Contact lost"
	if track.identity in ["FRIENDLY", "NEUTRAL"]:
		return "Contact is not hostile"
	if track.domain == "subsurface":
		return "No radar to jam on a submerged contact"
	if not track.is_bearing_only() and u.position.distance_to(track.position) > u.jam_reach_nm():
		return "Out of jamming reach, %.0f nm" % u.jam_reach_nm()
	return ""


## A task received over the link continues on the boat's own sensor picture once it dives.
## Contact keys associate held reports; neither the shared track's new position nor hidden
## target truth is copied. Without a local report, ordinary task checks report contact loss.
func _handoff_submarine_tasks(u: Unit) -> void:
	if not SubmarineComms.restricted(u) or SubmarineComms.connected(u) or weapon_manager == null or weapon_manager.track_manager == null:
		return
	var own_picture := weapon_manager.track_manager.tracks_for(u)
	for field: String in ["attack_track", "investigation_track"]:
		var old: Track = u.get(field)
		if old == null or not old.networked:
			continue
		var key := WeaponManager.contact_key(old)
		for local: Track in own_picture:
			if WeaponManager.contact_key(local) == key:
				u.set(field, local)
				break


## A hull that Movement has just stopped against a coast. A task that was steering it ends, so it
## is not sent at the same beach on the next tick, and hands back to what it interrupted; anything
## else simply stays stopped until it is given somewhere to go.
func _report_blocked_by_coast(u: Unit) -> void:
	if u.attack_track != null:
		_end_attack(u, u.attack_track, "Blocked by coast")
	elif u.investigation_track != null:
		_end_investigation(u, u.investigation_track, "Blocked by coast")
	else:
		blocked_by_coast.emit(u)


## Why a hull cannot be sent to this point, or "". Anything that flies goes where it is told. A
## boat out of touch is judged from where it last reported, which is all the commander knows.
static func move_rejection(u: Unit, order: Order) -> String:
	if u == null or order == null or not u.needs_sea_room() or Terrain.is_empty():
		return ""
	if Terrain.is_land(order.target_pos):
		return "Destination is ashore"
	var from := u.position
	if SubmarineComms.should_queue(u, order):
		if order.append:
			return ""  # added to a route the boat has yet to be given; checked when it is delivered
		from = SubmarineComms.reported_position(u)
	elif order.append and not u.waypoints.is_empty():
		from = u.waypoints.back()
	return "" if Terrain.reachable_by_sea(from, order.target_pos) else "No sea route"


## Returns false when this platform cannot carry out the order, so group-order receipts count
## actual capability rather than merely counting living selections. Dynamic subsystem checks
## (deck spots and fire-control channels) remain with their specialist managers.
func issue_order(u: Unit, order: Order) -> bool:
	if order != null and order.type == Order.Type.WITHDRAW_SUB_ORDER:
		# This is a desk operation. A stale menu cannot recall an instruction already aboard.
		return can_accept_order(u, order) and SubmarineComms.withdraw(u, order, now_s)
	if not can_accept_order(u, order):
		# A refused shot says why, so the console can tell the commander rather than just
		# counting refusals. Each pair on a firing board carries its own Order.
		if order != null and order.type == Order.Type.ENGAGE:
			order.receipt = engage_rejection(u, order)
		elif order != null and order.type == Order.Type.SET_SPEED and u != null and u.alive and u.in_formation():
			order.receipt = station_keeping_rejection(u)
		return false
	if order.type == Order.Type.MOVE:
		var why := move_rejection(u, order)
		if why != "":
			order.receipt = why
			return false
	order.execution_accepted = true
	if SubmarineComms.should_queue(u, order):
		SubmarineComms.initialize(u, now_s)
		return SubmarineComms.queue_order(u, order, now_s)
	if not SubmarineComms.on_order(u, order, now_s):
		u.apply_order(order)
	order_issued.emit(u, order)
	if SubmarineComms.restricted(u) and SubmarineComms.connected(u) and order.origin == "player" and order.comms_ticket == 0 and order.type not in SubmarineComms.NEVER_QUEUED:
		SubmarineComms.delivered(u, order, order.execution_accepted, now_s)
	return order.execution_accepted


## Apply the commander's communication rules without changing another side's behavior.
func configure_submarine_comms(faction: String, enabled: bool) -> void:
	for u in units:
		if u.faction == faction and u.is_submarine():
			_deliver_submarine_orders(u, SubmarineComms.configure(u, enabled, now_s))
	submarine_comms_configured.emit()


func _deliver_submarine_orders(u: Unit, orders: Array[Order]) -> void:
	if orders.is_empty(): return
	var accepted := 0
	for order in orders:
		var received := issue_order(u, order)
		SubmarineComms.delivered(u, order, received, now_s)
		if received:
			accepted += 1
	u.comms_note = "%d orders delivered%s" % [accepted, " · %d no longer executable" % (orders.size() - accepted) if accepted < orders.size() else ""]


## Why this platform cannot fire this ENGAGE order now, or "". The same checks the order is
## accepted on, worded for the radio line.
static func engage_rejection(u: Unit, order: Order) -> String:
	if u == null or not u.is_engageable():
		return "platform not deployed"
	var spec := u.get_weapon(order.weapon_id)
	if spec == null:
		return "%s not aboard" % order.weapon_id
	if order.track == null:
		return "no contact named"
	var check := Combat.check_engagement(u, spec, order.track)
	return "" if bool(check.get("ok", false)) else str(check.get("reason", "no firing solution")).to_lower()


static func can_accept_order(u: Unit, order: Order) -> bool:
	if u == null or order == null or not u.alive:
		return false
	# A disconnected crew cannot yet assess a newly transmitted firing or investigation
	# solution. Accept coherent instructions into the queue, then run the full checks when
	# the communication window delivers them; a lost contact is never attacked blindly.
	if SubmarineComms.should_queue(u, order) and order.type in [Order.Type.ENGAGE, Order.Type.ATTACK, Order.Type.INVESTIGATE]:
		if order.track == null or order.track.confirmed_destroyed or (order.track.owner_faction != "" and order.track.owner_faction != u.faction):
			return false
		if order.type == Order.Type.ENGAGE:
			return u.get_weapon(order.weapon_id) != null
		return u.spec.max_speed_kn > 0.0
	match order.type:
		Order.Type.WITHDRAW_SUB_ORDER:
			return SubmarineComms.restricted(u) and order.origin == "player"
		Order.Type.SET_SUB_COMMS_INTERVAL:
			return SubmarineComms.restricted(u) and order.comms_interval_s in SubmarineComms.INTERVALS
		Order.Type.REQUEST_SUB_CHECKIN:
			return SubmarineComms.restricted(u) and u.spec.max_depth_m > 0.0
		Order.Type.SET_AIR_INITIATIVE:
			return u.is_aircraft()
		Order.Type.SET_AUTO_ARRAY:
			return TowedArray.capable(u)
		Order.Type.ASW_SEARCH:
			return TowedArray.rejection(u) == ""
		Order.Type.RECOVER_TOWED_ARRAY:
			return TowedArray.capable(u) and (u.array_search_active or u.array_phase != TowedArray.Phase.STOWED)
		Order.Type.SNORKEL:
			return SubmarinePower.snorkel_rejection(u, order.automatic) == ""
		Order.Type.JAM:
			return jam_rejection(u, order.track) == ""
		Order.Type.INVESTIGATE:
			return investigation_rejection(u, order.track) == ""
		Order.Type.ATTACK:
			return attack_rejection(u, order.track, order.weapon_id) == ""
		Order.Type.PATROL:
			if order.station_label == Order.MINE_CLEARANCE:
				return MineManager.clearance_rejection(u, order.route) == ""
			return patrol_rejection(u, order.route) == ""
		Order.Type.RETURN_TO_STATION:
			return station_rejection(u) == ""
		Order.Type.SET_AUTO_RETURN:
			return u.is_engageable() and u.spec.max_speed_kn > 0.0
		Order.Type.SET_READY_ALERT:
			return AirMissionManager.ready_alert_rejection(u, order.aircraft_count) == ""
		Order.Type.DEPLOY_COUNTERMEASURES:
			return DefensiveResponse.can_deploy(u, order.countermeasure_kind)
		Order.Type.EVADE:
			return u.is_engageable() and u.spec.max_speed_kn > 0 and (not u.is_aircraft() or u.airborne())
		Order.Type.RESUME_PLAN, Order.Type.SET_AUTO_COUNTERMEASURES:
			return u.is_engageable()
		Order.Type.SET_AIR_DEFENCE_MODE:
			# Doctrine, not a task: an airframe in the hangar takes it too, so it holds once aloft.
			return u.alive
		Order.Type.INTERCEPT:
			# The round itself is checked by Simulation, which holds the threat picture.
			return AirDefence.intercept_rejection(u) == ""
		Order.Type.SET_REPAIR_PRIORITY:
			return u.needs_sea_room() and (order.repair_priority == "balanced" or order.repair_priority in u.repairable_systems())
		Order.Type.SET_DEFENCE_POLICY:
			return u.is_engageable() and order.defence_policy in ["balanced", "conserve", "saturation"]
		Order.Type.SET_SPEED:
			# Station keeping sets a consort's speed every tick; a speed of her own would be
			# overwritten at once. The group's speed is the guide's to order.
			if u.in_formation():
				return false
			# The circuit as ordered, not the points still ahead: those may include the way
			# round a coast to its first corner, which is no part of it.
			if u.patrol_active and not u.clearing_mines() and patrol_rejection(u, u.station_route if not u.station_route.is_empty() else u.waypoints, order.speed_kn, false, true) != "":
				return false
			return _steerable(u)
		Order.Type.MOVE, Order.Type.SET_COURSE, Order.Type.STOP, Order.Type.CLEAR_WAYPOINTS:
			return _steerable(u)
		Order.Type.ACTIVATE_RADAR, Order.Type.SILENCE_RADAR:
			return u.is_engageable() and u.has_radar()
		Order.Type.DEPLOY_DIPPING_SONAR:
			return DippingSonar.rejection(u) == ""
		Order.Type.RECOVER_DIPPING_SONAR:
			return DippingSonar.capable(u) and u.dip_phase not in [DippingSonar.Phase.STOWED, DippingSonar.Phase.RAISING]
		Order.Type.ACTIVE_SONAR, Order.Type.PASSIVE_SONAR:
			return u.is_engageable() and u.has_sonar()
		Order.Type.CANCEL_FIRE:
			return u.alive
		Order.Type.ENGAGE:
			return engage_rejection(u, order) == ""
		Order.Type.SET_DEPTH:
			return u.is_engageable() and u.is_submarine() and u.spec.max_depth_m > 0.0
		Order.Type.SET_ALTITUDE:
			return u.airborne() and u.spec.max_altitude_m > 0.0
		Order.Type.LAUNCH_AIRCRAFT:
			return not u.stowed_aircraft().is_empty()
		Order.Type.AIR_MISSION, Order.Type.PREPARE_AIRCRAFT, Order.Type.AIRLIFT, Order.Type.RESCUE, Order.Type.EVACUATE:
			# The deck managers check the assignment and supply the reason.
			return u.is_engageable() and u.spec.aircraft_capacity > 0
		Order.Type.CANCEL_AIR_MISSION:
			return u.alive
		Order.Type.GROUP_ATTACK:
			# Given to one member, the lead. The shooters' own checks, and the reasons, are
			# GroupAttackManager's.
			return u.is_engageable() and order.group_members.has(u) and not order.group_targets.is_empty()
		Order.Type.CANCEL_GROUP_ATTACK:
			return u.alive
		Order.Type.RETURN_TO_BASE:
			# Checked here, before the order is applied, so a landing that cannot be made leaves the
			# station and the order generation as they were.
			return u.airborne() and (order.recovery_base == null or AviationManager.recovery_rejection_reason(u, order.recovery_base) == "")
		Order.Type.DEPLOY_SONOBUOY:
			return AviationManager.sonobuoy_rejection(u) == ""
		Order.Type.SET_EMCON:
			return u.is_engageable() and (u.has_radar() or u.has_sonar() or u.has_jammer())
		Order.Type.FORM_UP:
			return Formation.can_join(u, order.leader)
		Order.Type.BREAK_FORMATION, Order.Type.SET_ROE:
			return u.is_engageable()
		Order.Type.DESIGNATE:
			# The commander's word on his own side's plot, passed through any platform he has hooked.
			return order.track != null and order.track.owner_faction == u.faction and TrackManager.DESIGNATIONS.has(order.designation)
	return false


## Why a consort in formation refuses a speed of her own.
static func station_keeping_rejection(u: Unit) -> String:
	return "Keeping station on %s: order the guide's speed" % u.formation_leader.callsign


## Steering a platform can take now. An aircraft on its way to the deck or the tanker is the aviation
## layer's: a course or speed given to it would be overwritten within the second, so it is refused.
static func _steerable(u: Unit) -> bool:
	if not u.is_engageable() or u.spec.max_speed_kn <= 0.0:
		return false
	return not u.is_aircraft() or (u.airborne() and not u.returning and u.tanking_on == null)


## Why this platform cannot go back to its standing assignment now, or "" when it can. The circuit
## is checked again from where the platform is now; a formation station needs a guide still afloat.
static func station_rejection(u: Unit) -> String:
	if u == null or not u.alive or not u.is_engageable() or u.spec.max_speed_kn <= 0.0:
		return "Select a deployed mobile platform"
	if u.is_aircraft() and (not u.airborne() or u.returning or u.tanking_on != null):
		return "Aircraft committed to fuel or recovery"
	match u.station_kind:
		"patrol":
			var reason := ""
			if u.station_label == Order.MINE_CLEARANCE:
				reason = MineManager.clearance_rejection(u, u.station_route)
			else:
				reason = patrol_rejection(u, u.station_circuit_from_here(), u.station_speed(), true, true)
			return "" if reason == "" else "Station unavailable: " + reason.to_lower()
		"formation":
			if u.station_leader == null or not u.station_leader.alive:
				return "Formation guide lost"
			if not Formation.can_join(u, u.station_leader):
				return "Formation guide not available"
			return ""
	return "No station assigned"


## Hands a platform back to its standing assignment as the crew's own order, so the receipt, the
## log and the specialist managers see it like any other. False, with the reason reported, when the
## station cannot be taken up; the platform then keeps what it was doing.
func resume_station(u: Unit, reason: String) -> bool:
	var why := station_rejection(u)
	if why != "":
		u.station_note = why
		station_unavailable.emit(u, why)
		return false
	var order := Order.return_to_station()
	order.origin = "crew"
	if not issue_order(u, order):
		return false
	station_resumed.emit(u, reason)
	return true


## After a task ends, for whatever reason: the platform goes back to what the task interrupted,
## unless a newer order arrived while it ran. `started` is the generation the task began under.
## The station first, when the platform is told to return to it by itself; otherwise the route it
## was on; with neither, a hull keeps her way on and an aircraft holds (Unit.resume_plan). A task
## that never took the steering interrupted nothing, and the platform is still on its own orders.
func _finish_task(u: Unit, started: int, reason: String) -> void:
	if not u.alive or u.order_generation != started:
		u.forget_plan()
		return
	if u.auto_return and u.has_station() and not u.on_station() and resume_station(u, reason):
		return
	if u.plan_kept:
		u.resume_plan()
		if u.has_route():
			route_resumed.emit(u, reason)
	elif Movement.must_keep_flying(u) and u.waypoints.is_empty():
		# On a bare course with nowhere to go: hold here rather than fly it to the end of the fuel.
		Movement.enter_hold(u, u.position)
	if u.is_aircraft() and u.holding():
		var spread := _clear_hold_point(u, u.hold_point)
		if spread != u.hold_point:
			Movement.enter_hold(u, spread)


## Where an aircraft whose task has ended holds: where it is, unless another of its side already
## holds about there, as a section that attacked together finishes together. It then takes the next
## point out along the diagonal, as a section's station circuits are laid, so the two are flown and
## drawn as two aircraft and not one.
func _clear_hold_point(u: Unit, at: Vector2) -> Vector2:
	var spacing := AirMissionManager.SECTION_SPACING_NM
	for k in 9:
		var step := ceilf(k / 2.0) * spacing
		var point := at + (Vector2(step, step) if k % 2 == 1 else Vector2(-step, -step))
		var free := true
		for o in units:
			if o != u and o.alive and o.faction == u.faction and o.is_aircraft() and o.holding() and o.hold_point.distance_to(point) < spacing:
				free = false
				break
		if free:
			return point
	return at


## Uses only information held by this unit's faction, including datalink visibility. An
## investigation never obtains a hidden position or an early classification from Track.truth.
## `planning` is the question asked when the order is given: it also looks for the way by sea. The
## task's own step asks without it every tick and finds the way as it steers.
static func investigation_rejection(u: Unit, track: Track, planning := true) -> String:
	if u == null or not u.alive or not u.is_engageable() or u.spec.max_speed_kn <= 0.0:
		return "Select a deployed mobile platform"
	if u.is_aircraft() and (not u.airborne() or u.returning or u.tanking_on != null):
		return "Aircraft must be airborne and available for tasking"
	if track == null or (track.owner_faction != "" and track.owner_faction != u.faction):
		return "Contact is not available to this unit"
	if track.confirmed_destroyed:
		return "Target destroyed"
	if track.status == Track.Status.LOST:
		return "Contact lost"
	if not track.visible_to(u):
		return "Contact is not available to this unit"
	if track.is_bearing_only():
		return "Contact range unresolved"
	# A probable class from an emitter or a sound is not an identity: a contact still UNKNOWN is
	# worth closing to look at whatever the library made of it. So is one that has been fired on and
	# has dropped off the plot, to find out what became of it.
	if not result_in_doubt(track) and track.classification >= Track.Classification.CLASS_KNOWN and track.identity != "UNKNOWN" and track.assumption != "assumed":
		return "Contact classified"
	if not track.position.is_finite():
		return "Contact position unavailable"
	if u.needs_sea_room() and Terrain.is_land(track.position):
		return "Land blocks investigation — choose another course"
	if planning and u.needs_sea_room() and not Terrain.reachable_by_sea(u.position, track.position):
		return NO_SEA_ROUTE_TO_CONTACT
	return ""


## Whether a contact this side has fired on, or believes hurt or lost, is out of sight with nothing
## settled about it.
static func result_in_doubt(track: Track) -> bool:
	return track.status == Track.Status.STALE and track.assessment in ["unobserved", "possible", "hit", "probable_loss"]


func _step_investigation(u: Unit, dt: float) -> void:
	var track := u.investigation_track
	if track == null:
		return
	# Aviation may take over automatically for fuel. Do not overwrite its return/tanker route.
	if u.is_aircraft() and (not u.airborne() or u.returning or u.tanking_on != null):
		u.clear_investigation()
		return
	var reason := investigation_rejection(u, track, false)
	if reason != "":
		_end_investigation(u, track, reason)
		return
	if u.evasion_remaining_s > 0.0:
		return
	# A task may wait at the last plot and then follow a later update. Keep the player's chosen
	# transit speed separately because ordinary waypoint arrival commands zero speed.
	var arrive := maxf(Movement.ARRIVAL_MIN_NM, Geo.knots_to_nm_per_s(u.speed_kn) * dt * 2.0)
	if u.position.distance_to(track.position) <= arrive:
		_hold_investigation_position(u)
		if track.domain == "subsurface" and TowedArray.rejection(u) == "":
			var search := Order.asw_search()
			search.origin = "crew"
			issue_order(u, search)
		if track.domain == "subsurface" and DippingSonar.rejection(u) == "":
			var dip := Order.deploy_dipping_sonar(180.0)
			dip.origin = "crew"
			issue_order(u, dip)
	elif u.steer_for(track.position):
		u.ordered_speed_kn = u.investigation_speed_kn
	else:
		_end_investigation(u, track, NO_SEA_ROUTE_TO_CONTACT)


func _end_investigation(u: Unit, track: Track, reason: String) -> void:
	var started := u.task_generation
	var identify_only := u.investigation_identify_only
	u.investigation_track = null
	u.investigation_result = reason
	investigation_ended.emit(u, track, reason)
	if reason == "Contact classified" and not identify_only and _engage_identified(u, track, started):
		return  # the attack inherits the interrupted plan and hands back to it when it ends
	_finish_task(u, started, reason)


func set_engage_on_hostile_id(faction: String, on: bool) -> void:
	if on:
		engage_on_hostile_id[faction] = true
	else:
		engage_on_hostile_id.erase(faction)


## Engagement after identification: when the side has chosen it, a platform whose investigation
## has just classified its contact as hostile attacks it, as the crew's own order. Only a contact
## the plot calls HOSTILE, never an unknown or a neutral; only when the rules of engagement and a
## suitable weapon allow it (attack_rejection, the same test a commander's attack order meets);
## never over an order that arrived while the investigation ran. An identify-only look (an air
## mission's) never gets here, and an airframe on a reconnaissance station never fires this way,
## even after a look the commander ordered.
func _engage_identified(u: Unit, track: Track, started: int) -> bool:
	if not bool(engage_on_hostile_id.get(u.faction, false)) or u.station_identify_only:
		return false
	if not track.confirmed_hostile() or u.order_generation != started:
		return false
	if attack_rejection(u, track) != "":
		return false
	var order := Order.attack(track)
	order.origin = "crew"
	return issue_order(u, order)


static func _hold_investigation_position(u: Unit) -> void:
	u.waypoints.clear()
	u.ordered_heading_deg = u.heading_deg
	# A fixed-wing aircraft cannot hover at a contact plot. It holds where it is: a racetrack
	# through its present position, instead of flying on along its heading until it ran out of
	# fuel; while the task remains active, later ticks bring it back toward the held plot.
	if Movement.must_keep_flying(u):
		Movement.enter_hold(u, u.position)
	else:
		u.ordered_speed_kn = 0.0


# --- The attack task ---------------------------------------------------------------------

## Why this platform cannot take an attack order on this contact, or "" when it can. Uses only
## what the unit's faction holds: the plot's position, identity and classification. A named
## weapon must be aboard, loaded and suited to the contact; otherwise the best one is chosen later.
static func attack_rejection(u: Unit, track: Track, weapon_id := "") -> String:
	if u == null or not u.alive or not u.is_engageable():
		return "Select a deployed platform"
	if u.weapons.is_empty():
		return "No weapons aboard"
	if u.is_aircraft() and (not u.airborne() or u.returning or u.tanking_on != null):
		return "Aircraft must be airborne and available for tasking"
	if track == null or (track.owner_faction != "" and track.owner_faction != u.faction):
		return "Contact is not available to this unit"
	if track.confirmed_destroyed:
		return "Target destroyed"
	if track.status == Track.Status.LOST:
		return "Contact lost"
	if not track.visible_to(u):
		return "Contact is not available to this unit"
	if track.identity in ["NEUTRAL", "FRIENDLY"]:
		return "Protected identity"
	if u.roe == Unit.Roe.HOLD:
		return "Weapons hold"
	if u.roe == Unit.Roe.TIGHT and not track.confirmed_hostile():
		return "Identify contact first (weapons tight)"
	if not track.position.is_finite():
		return "Contact position unavailable"
	if track.domain == "":
		return "Identify contact first"
	if weapon_id != "":
		var spec := u.get_weapon(weapon_id)
		if spec == null:
			return "Weapon not aboard"
		if not Combat.suits_track(spec, track):
			return "Wrong weapon for contact"
		if u.magazine_count(weapon_id) <= 0:
			return "Magazine empty"
		if track.is_bearing_only() and not spec.is_torpedo():
			return "Contact range unresolved"
		return ""
	var suitable := u.weapons_for_track(track)
	if suitable.is_empty():
		var any_fit := false
		for spec: WeaponSpec in u.weapons:
			if Combat.suits_track(spec, track):
				any_fit = true
				break
		return "Magazines empty" if any_fit else "No suitable weapon aboard"
	if track.is_bearing_only():
		for spec: WeaponSpec in suitable:
			if spec.is_torpedo():
				return ""
		return "Contact range unresolved"
	return ""


## One step of the standing attack. Rounds in flight are left to arrive; then the shot is checked
## again, the best weapon chosen and fired when the envelope allows. The platform is steered only
## when it has to be: in reach it fires from wherever its own orders have it, in its screen station
## or along its route, and the task takes the steering only to close, open, unmask or clear the
## line of fire. The contact's position is the held plot.
func _step_attack(u: Unit, dt: float) -> void:
	var track := u.attack_track
	if track == null:
		return
	# Aviation may take over automatically for fuel. Do not overwrite its return/tanker route.
	if u.is_aircraft() and (not u.airborne() or u.returning or u.tanking_on != null):
		u.clear_attack()
		return
	var away := _rounds_away(u, track)
	var reason := attack_rejection(u, track, u.attack_weapon_id)
	# Empty racks do not end support for the final salvo, nor the look at what it did. All other
	# refusals (ROE, lost contact, a reported kill) still end the task immediately.
	var spent := reason in ["Magazine empty", "Magazines empty"]
	if reason != "" and not (spent and (away > 0 or u.attack_rounds_fired > 0)):
		_end_attack(u, track, reason)
		return
	# A site ashore is still where it was plotted, so an old plot of one can be fired on.
	var stale := track.status != Track.Status.ACTIVE
	var ashore := track.domain == "land"
	u.attack_stale_s = u.attack_stale_s + dt if stale and not ashore else 0.0
	if u.attack_stale_s >= ATTACK_STALE_S:
		_end_attack(u, track, "Contact stale: no fresh plot to fire on")
		return
	if u.evasion_remaining_s > 0.0:
		return  # evasion outranks the task and hands back to it afterwards
	if _localise_from_the_dip(u, track, dt):
		return
	# Her own rounds set the pace, not a consort's: one ship's guns do not wait for another's missile.
	var due := u.salvo_due_s if u.salvo_key == WeaponManager.contact_key(track) else -1.0e9
	# Rounds she sent before this order count as on their way until they are due, whatever became of them.
	if away > 0 or (u.attack_rounds_fired == 0 and now_s < due):
		u.attack_phase = _salvo_phase(u, track, due)
		u.attack_assess_until_s = -1.0
		_keep_geometry(u, track, u.attack_standoff_nm, dt)
		return
	if u.attack_rounds_fired > 0:
		if probable_loss_since(track, u.attack_started_s):
			_end_attack(u, track, PROBABLE_LOSS)
			return
		# The salvo has arrived. Read the plot for a moment before spending more. The moment starts no
		# earlier than the salvo was due, so a round shot down on the way does not show in the pacing.
		if u.attack_assess_until_s < 0.0:
			u.attack_assess_until_s = maxf(now_s, due) + (ATTACK_LAST_LOOK_S if spent else ATTACK_ASSESS_S)
		if now_s < u.attack_assess_until_s:
			u.attack_phase = _salvo_phase(u, track, due)
			_keep_geometry(u, track, u.attack_standoff_nm, dt)
			return
		if spent:
			_end_attack(u, track, reason)
			return
		if stale and ashore:
			# Nothing is looking at the site, so nothing can say whether the salvo did its work. One
			# is a fair shot at an old plot; emptying the magazine at what may be rubble is not.
			_end_attack(u, track, NO_ASSESSMENT)
			return
		if unseen_since(track, u.attack_assess_until_s - ATTACK_ASSESS_S):
			# The same for anything else nobody has had a look at since the salvo was due. A contact
			# still being looked at has not been stopped, and the attack goes on.
			_end_attack(u, track, EFFECT_NOT_OBSERVED)
			return
	var solution := _attack_solution(u, track)
	var spec: WeaponSpec = solution["spec"]
	if spec == null:
		_end_attack(u, track, "Magazines empty")
		return
	var standoff := u.attack_reach_nm(track, spec.id)
	if stale and not ashore:
		if _held_to_screen(u, track, standoff):
			return
		# Seeking a fresh report is bounded independently of weapon range, guidance or
		# movement. A launcher refusal must not turn stale-contact pursuit into an endless task.
		u.attack_phase = "Intercept track · contact stale"
		_steer_attack(u, track, standoff, dt)
		return
	var check: Dictionary = solution["check"]
	if bool(check["ok"]):
		# A weapon the commander named fires its default salvo; one the attack chose is sized to
		# what the plot says is left of the contact.
		var salvo := mini(maxi(spec.salvo_default, 1), u.magazine_count(spec.id)) if u.attack_weapon_id != "" else u.salvo_for_track(spec, track)
		if weapon_manager != null and weapon_manager.launch(u, spec, track, salvo, now_s):
			if u.attack_rounds_fired == 0:
				u.attack_started_s = now_s
			u.attack_rounds_fired += salvo
			u.attack_assess_until_s = -1.0
			u.attack_stall_s = 0.0
			u.attack_standoff_nm = standoff
			u.attack_phase = "Engaging track"
			_keep_geometry(u, track, u.attack_standoff_nm, dt)
		else:
			u.attack_phase = "Engaging track · awaiting launcher"
		return
	var why := str(check["reason"])
	var range_nm := u.position.distance_to(track.position)
	# Where the platform is steering to get its shot, when it is steering for one.
	var goal := Vector2.INF
	match why:
		"MOUNT MASKED / ATTACK TO UNMASK":
			u.attack_phase = "Turning to engage"
			u.take_steering()
			u.waypoints.clear()
			u.ordered_heading_deg = float(check.get("unmask_heading_deg", u.heading_deg))
			u.ordered_speed_kn = minf(u.spec.cruise_speed_kn, maxf(u.attack_speed_kn, 5.0))
			u.attack_stall_s = 0.0
			u.attack_progress_pos = u.position
			return
		"OUT OF RANGE", "BEARING ONLY / NO RANGE SOLUTION", "NO INTERCEPT SOLUTION", "TARGET CAN OUTRUN THE SHOT", "NO RADAR FIX ON AIRCRAFT":
			if _held_to_screen(u, track, standoff):
				why = SCREEN_HELD
			else:
				u.attack_phase = "Intercept track"
				goal = _steer_attack(u, track, standoff, dt)
		"INTERCEPT BEYOND WEAPON RANGE":
			# In reach of the plot but not of where the contact will be: it is opening. Keep
			# closing on it rather than holding at a standoff the lead point never enters.
			var closer := maxf(range_nm * 0.5, Combat.minimum_range_nm(spec) * 1.5 + 0.5)
			if _held_to_screen(u, track, closer):
				why = SCREEN_HELD
			else:
				u.attack_phase = "Intercept track"
				goal = _steer_attack(u, track, closer, dt)
		"NO LINE OF FIRE":
			# Land between the shooter and the round's path: move to water with an open line.
			goal = _clearing_point(u, track, standoff)
			if not goal.is_finite() or u.spec.max_speed_kn <= 0.0:
				_end_attack(u, track, "No line of fire")
				return
			u.attack_phase = "Intercept track · clearing the line of fire"
			u.take_steering()
			u.attack_holding = false
			if not u.steer_for(goal):
				_end_attack(u, track, NO_SEA_ROUTE_TO_FIRE)
				return
			u.ordered_speed_kn = _closing_speed(u, track)
		"NEUTRAL IN THE LINE OF FIRE":
			# A neutral or a friend lies where the round's seeker would look. Traffic moves: hold
			# fire, keep the task and the geometry, and shoot when the line is clear. This is not
			# a stall; the commander sees why and can cancel.
			u.attack_phase = "Holding fire · neutral in the line of fire"
			u.attack_stall_s = 0.0
			u.attack_progress_pos = u.position
			_keep_geometry(u, track, standoff, dt)
			return
		"TOO CLOSE":
			u.attack_phase = "Opening to range"
			goal = _steer_attack(u, track, maxf(Combat.minimum_range_nm(spec) * 1.5, 1.0), dt, true)
		"MAGAZINE EMPTY":
			_end_attack(u, track, "Magazines empty")
			return
		"LAUNCHERS DAMAGED":
			_end_attack(u, track, "Launchers damaged")
			return
		"WEAPONS HOLD":
			_end_attack(u, track, "Weapons hold")
			return
		"TRACK LOST":
			_end_attack(u, track, "Contact lost")
			return
		_:
			# Fire control saturated, guidance unavailable: hold the geometry and try again.
			u.attack_phase = "Attack track · " + why.to_lower()
			_keep_geometry(u, track, standoff, dt)
	_count_stall(u, track, goal, why, dt)


## Whether the plot has come to reckon the contact lost since an attack on it began. An assessment
## from before does not count: the commander may order fire at a contact he is not sure of.
static func probable_loss_since(track: Track, began_s: float) -> bool:
	return track.presumed_lost() and track.assessment_time >= began_s


## Whether no sensor of the side has had any look at the contact since its rounds arrived.
static func unseen_since(track: Track, arrived_s: float) -> bool:
	return track.last_seen_time <= arrived_s + ATTACK_LOOK_MARGIN_S


## Whether a consort that keeps a screen station is held to it for this shot: the nearest point
## from which the weapon would reach lies beyond ATTACK_SCREEN_LEASH_NM of her station. She then
## goes back to the screen if the attack had taken her out of it, fires from there if the contact
## comes into reach, and the stall guard ends the task if it does not. An aircraft on a CAP or a
## patrolling ship is not held: closing on what comes past is what the station is for.
func _held_to_screen(u: Unit, track: Track, standoff_nm: float) -> bool:
	if u.is_aircraft() or not u.auto_return or u.station_kind != "formation" or standoff_nm <= 0.0:
		return false
	var station := u.station_point()
	if not station.is_finite():
		return false
	var held := u.attack_phase == SCREEN_HELD_PHASE
	var leash := ATTACK_SCREEN_LEASH_NM * (ATTACK_SCREEN_RELEASE if held else 1.0)
	if station.distance_to(track.position) - standoff_nm <= leash:
		return false
	u.attack_phase = SCREEN_HELD_PHASE
	if u.plan_kept and station_rejection(u) == "":
		u.rejoin_formation_station()
	return true


## Unable to fire and getting no nearer to being able to: after a while, say why and stop. With
## somewhere to steer for, what counts is the platform's own way toward it, measured from where it
## was a tick ago, so a hull held against a coast stalls although its engines are turning and it
## still has a route. A hull that is making way but that the plot says is not gaining on the
## contact, a stern chase of a faster ship, stalls as well: she would chase it to the end of the
## mission. A hull still coming round onto the bearing is given the time to do it.
func _count_stall(u: Unit, track: Track, goal: Vector2, why: String, dt: float) -> void:
	if u.attack_track != track:
		return  # the step that chose the goal has already ended the task
	var before := u.attack_progress_pos
	u.attack_progress_pos = u.position
	if why == SCREEN_HELD:
		# Kept in the screen, she is no nearer her shot unless the screen itself is closing the
		# contact, as a convoy steaming toward it does.
		if _screen_closing_kn(u, track) >= ATTACK_MIN_CLOSING_KN:
			u.attack_stall_s = 0.0
			return
	elif goal.is_finite():
		if not before.is_finite():
			return
		# Rounding a headland the hull may be opening from its firing point for a while: on a sea
		# route, the way it is making is measured to the point it is steering for.
		var mark: Vector2 = u.waypoints[0] if u.on_sea_route() else goal
		var gained := before.distance_to(mark) - u.position.distance_to(mark)
		var turning := u.speed_kn >= 2.0 and absf(Geo.heading_delta(u.heading_deg, Geo.bearing_deg(u.position, mark))) > 60.0
		var losing := not u.is_aircraft() and not u.on_sea_route() and _plot_closing_kn(u, track) < ATTACK_MIN_CLOSING_KN
		if losing:
			why = "contact is opening"
		elif gained >= Geo.knots_to_nm_per_s(maxf(u.speed_kn, 1.0)) * dt * ATTACK_PROGRESS_FRACTION:
			u.attack_stall_s = 0.0
			return
		elif turning:
			return
	u.attack_stall_s += dt
	if u.attack_stall_s >= ATTACK_STALL_S:
		_end_attack(u, track, "Cannot engage: " + why.to_lower())


## How fast she could close the plot on the line of sight at the speed the attack has ordered,
## against the contact's plotted course and speed: what the chase will come to once she has worked
## up to it, not the knots she happens to be making as she comes round. INF when the plot gives no
## motion to judge by.
static func _plot_closing_kn(u: Unit, track: Track) -> float:
	if not track.has_kinematics or u.position.distance_to(track.position) < 0.001:
		return INF
	var line := (track.position - u.position).normalized()
	var theirs := Geo.heading_to_vector(track.course_deg) * track.speed_kn
	return minf(u.ordered_speed_kn, u.effective_max_speed()) - theirs.dot(line)


## How fast the range to the plot is closing with the way she is actually making, a contact with
## no plotted motion taken as still.
static func _screen_closing_kn(u: Unit, track: Track) -> float:
	if u.position.distance_to(track.position) < 0.001:
		return INF
	var line := (track.position - u.position).normalized()
	var own := Geo.heading_to_vector(u.heading_deg) * u.speed_kn
	var theirs := Geo.heading_to_vector(track.course_deg) * track.speed_kn if track.has_kinematics else Vector2.ZERO
	return (own - theirs).dot(line)


## A helicopter in the dip, ordered to attack a contact its own set holds as a bearing with no
## range: it stays where it is and pings for the range (unless emissions are silenced, when it
## keeps listening), and fires from the hover once the plot is worth a torpedo. True while it does.
## The plotted position of such a contact is a guess along the line, often miles beyond a boat
## that is close aboard; leaving the dip to fly there gives up the contact for nothing.
func _localise_from_the_dip(u: Unit, track: Track, dt: float) -> bool:
	if not DippingSonar.holds_bearing(u, track):
		if u.attack_phase.begins_with("Attack track · localising"):
			u.attack_stall_s = 0.0
			u.attack_phase = "Intercept track"
		return false
	u.attack_stall_s += dt
	if u.attack_stall_s >= ATTACK_LOCALISE_S:
		# No range to be had from here: up dome, and run down the bearing as any other platform would.
		u.attack_stall_s = 0.0
		u.attack_phase = "Intercept track"
		DippingSonar.recover(u)
		return false
	if not u.active_sonar_on and u.emcon != Unit.Emcon.SILENT:
		var ping := Order.active_sonar()
		ping.origin = "crew"
		issue_order(u, ping)
	u.attack_phase = "Attack track · localising, sonar %s" % ("active" if u.active_sonar_on else "passive")
	return true


## The weapon the attack would fire now: the named one, else the first that can be fired in the
## order weapons_for_track ranks them (the gun at small craft in its reach, else the cheapest round
## meant for the target that reaches with margin). When none can, the most preferred one's refusal
## decides what the platform does about it.
func _attack_solution(u: Unit, track: Track) -> Dictionary:
	var candidates: Array[WeaponSpec] = []
	if u.attack_weapon_id != "":
		var named := u.get_weapon(u.attack_weapon_id)
		if named != null and u.magazine_count(named.id) > 0:
			candidates.append(named)
	else:
		candidates = u.weapons_for_track(track)
		if track.is_bearing_only():
			# Only a torpedo can run down a bearing; preferring a longer-reach rocket would park the
			# platform outside torpedo range waiting for a range it does not have.
			candidates = candidates.filter(func(spec: WeaponSpec) -> bool: return spec.is_torpedo())
	var first: WeaponSpec = null
	var first_check := {}
	for spec: WeaponSpec in candidates:
		var check := weapon_manager.engagement_check(u, spec, track, now_s) if weapon_manager != null else Combat.check_engagement(u, spec, track)
		if bool(check["ok"]):
			return {"spec": spec, "check": check}
		if first == null:
			first = spec
			first_check = check
	return {"spec": first, "check": first_check}


## Own rounds queued or flying at this contact.
## Keeps the time a unit's own rounds are due at a contact, from the aim they left with.
func _on_weapon_fired(w: Weapon) -> void:
	if w.shooter == null or w.target_track == null or w.is_interceptor():
		return
	var flight := TrackManager.planned_flight_s(w.spec, w.launch_range_nm)
	if not is_finite(flight):
		return
	var u := w.shooter
	var now := weapon_manager.now_s
	var key := WeaponManager.contact_key(w.target_track)
	# This round is already counted among those away: with no other, and the last lot's time past, a
	# new salvo begins.
	if u.salvo_key != key or (now >= u.salvo_due_s and _rounds_away(u, w.target_track) <= 1):
		u.salvo_key = key
		u.salvo_rounds = 0
		u.salvo_due_s = -1.0e9
	u.salvo_rounds += 1
	u.salvo_due_s = maxf(u.salvo_due_s, now + flight)


## What the orders line says of a salvo: what was fired, what has yet to leave and when the last is
## due. It never counts down the rounds still flying, which would tell each one's end as it happened.
func _salvo_phase(u: Unit, track: Track, due: float) -> String:
	var queued := 0
	for spec: WeaponSpec in u.weapons:
		queued += weapon_manager.committed_rounds(u, spec, track, true) if weapon_manager != null else 0
	var parts := PackedStringArray()
	if (now_s < due or queued > 0) and u.salvo_key == WeaponManager.contact_key(track) and u.salvo_rounds > 0:
		parts.append("%d round%s fired" % [u.salvo_rounds, "" if u.salvo_rounds == 1 else "s"])
	if queued > 0:
		parts.append("%d on the launcher" % queued)
	if now_s < due:
		parts.append("due in %s" % time_to_go(due - now_s))
	return "Engaging track · " + ("assessing" if parts.is_empty() else ", ".join(parts))


static func time_to_go(seconds: float) -> String:
	var s := ceili(seconds)
	@warning_ignore("integer_division")
	return "%ds" % s if s < 60 else "%dm %02ds" % [s / 60, s % 60]


func _rounds_away(u: Unit, track: Track) -> int:
	if weapon_manager == null:
		return 0
	var count := 0
	for spec: WeaponSpec in u.weapons:
		count += weapon_manager.committed_rounds(u, spec, track)
	return count


## Whether this platform stands off from this contact rather than closing over it: a fixed-wing
## aircraft against a ship or a shore target, whose defences reach up.
static func _stands_off(u: Unit, track: Track) -> bool:
	return u.is_aircraft() and not u.spec.can_hover and track.domain in ["surface", "land"]


## The speed of a leg flown or sailed to get a shot.
static func _closing_speed(u: Unit, track: Track) -> float:
	if u.is_aircraft() and not u.spec.can_hover:
		# An intercept is flown fast; no attack is flown below the cruise.
		return u.spec.flight_speed("dash") if track.domain == "air" else maxf(u.attack_speed_kn, u.spec.cruise_speed_kn)
	return u.attack_speed_kn


## The point the platform steers for when land masks its shot. The one it is already making for
## stands while it still serves, so the search runs when the picture changes and not every tick.
func _clearing_point(u: Unit, track: Track, standoff_nm: float) -> Vector2:
	var by_sea := u.needs_sea_room()
	if u.attack_phase.ends_with("clearing the line of fire") and (u.on_sea_route() or u.waypoints.size() == 1):
		# The point at the end of the way already laid, whether that is one leg or several.
		var current: Vector2 = u.waypoints.back()
		var in_reach := current.distance_to(track.position) <= standoff_nm / ATTACK_STANDOFF_FRACTION
		if in_reach and Terrain.first_land_contact(current, track.position) < 0.0 and (not by_sea or u.on_sea_route() or Terrain.sea_leg_clear(u.position, current)):
			return current
	return Combat.clear_standoff_point(u.position, track.position, standoff_nm, by_sea)


## With rounds away, a salvo being assessed or the fire control busy, there is nothing to close
## for. A platform the attack is already steering keeps its range; one that is not carries on with
## its own orders, except that a fixed-wing aircraft is turned away before those orders carry it in
## over the target: one that has released, and one in reach that is waiting to (a launcher, a
## neutral in the line of fire), which can shoot as well from the hold as from over the ship.
func _keep_geometry(u: Unit, track: Track, standoff_nm: float, dt: float) -> void:
	if u.plan_kept and _left_behind_by_her_screen(u):
		u.rejoin_formation_station()  # she shoots as well from the screen, while it is in reach
	elif u.plan_kept:
		_steer_attack(u, track, standoff_nm, dt)
	elif _stands_off(u, track):
		var floor_nm := _hold_off_floor_nm(standoff_nm)
		if u.position.distance_to(track.position) <= floor_nm + _turn_room_nm(u):
			u.take_steering()
			u.attack_holding = true
			_hold_off(u, track, floor_nm)


## Whether a consort that turned aside to shoot has let the ships she screens draw further off than
## the leash she was let out on. A long gunnery action used to hold her there while they steamed on.
func _left_behind_by_her_screen(u: Unit) -> bool:
	if u.is_aircraft() or not u.auto_return or u.station_kind != "formation" or station_rejection(u) != "":
		return false
	var station := u.station_point()
	return station.is_finite() and u.position.distance_to(station) > ATTACK_SCREEN_LEASH_NM


## Steer to the standoff distance along the bearing to the plot, or keep it once there. Returns
## the point being steered for, or Vector2.INF when the platform is in the band. A platform that
## is already in reach and that the attack is not steering is left to its own orders. `opening`
## steers out to the standoff from inside it, for a weapon's minimum range.
func _steer_attack(u: Unit, track: Track, standoff_nm: float, dt: float, opening := false) -> Vector2:
	if u.spec.max_speed_kn <= 0.0:
		return Vector2.INF  # an installation ashore attacks from where it stands
	var range_nm := u.position.distance_to(track.position)
	var arrive := maxf(Movement.ARRIVAL_MIN_NM, Geo.knots_to_nm_per_s(u.speed_kn) * dt * 2.0)
	if opening and range_nm < standoff_nm:
		u.take_steering()
		u.attack_holding = false
		var out := Combat.standoff_point(u.position, track.position, standoff_nm + arrive)
		if not u.steer_for(out):
			u.waypoints.assign([out])  # a short leg outward: the stall guard ends it if the coast does
		u.ordered_speed_kn = maxf(u.attack_speed_kn, u.spec.cruise_speed_kn)
		return out
	var band := standoff_nm * (ATTACK_HOLD_RELEASE if u.attack_holding else 1.0) + arrive
	if standoff_nm <= 0.0 or range_nm <= band:
		if u.plan_kept:
			u.attack_holding = true
			_hold_band(u, track, standoff_nm)
		return Vector2.INF
	u.take_steering()
	u.attack_holding = false
	var goal := Combat.standoff_point(u.position, track.position, standoff_nm)
	if not u.steer_for(goal):
		_end_attack(u, track, NO_SEA_ROUTE_TO_FIRE)
		return Vector2.INF
	u.ordered_speed_kn = _closing_speed(u, track)
	return goal


## Inside the standoff with the steering: keep the range without stopping. A helicopter hovers. A
## fixed-wing aircraft holds off a ship or a shore target and otherwise flies on and comes round
## again. A hull keeps way on: alongside a contact that is moving, round one that is not, turning
## in or out as the range drifts, so she can still answer her helm, is not a sitting target, and
## neither creeps in on the contact nor hunts back and forth across the edge of the band.
func _hold_band(u: Unit, track: Track, standoff_nm: float) -> void:
	if u.is_aircraft():
		if _stands_off(u, track):
			_hold_off(u, track, _hold_off_floor_nm(standoff_nm))
			return
		u.waypoints.clear()
		u.ordered_heading_deg = u.heading_deg
		u.ordered_speed_kn = 0.0 if u.spec.can_hover else maxf(u.attack_speed_kn, u.spec.cruise_speed_kn)
		return
	var toward := Geo.bearing_deg(u.position, track.position)
	var range_nm := u.position.distance_to(track.position)
	# How far outside the standoff, as a fraction of a tenth of it. Inside it there is nothing to
	# correct: the weapon reaches, and opening out to the edge of its range would gain nothing.
	var error := clampf((range_nm - standoff_nm) / maxf(standoff_nm * 0.1, 0.5), 0.0, 1.0) if standoff_nm > 0.0 else 0.0
	var speed := u.attack_speed_kn
	if not u.attack_speed_ordered:
		speed = minf(u.spec.cruise_speed_kn, ATTACK_QUIET_KN if u.is_submarine() else u.attack_speed_kn)
	var course := 0.0
	if track.domain == "air":
		# Nothing a hull does keeps station on an aircraft: she holds the course she is on.
		course = u.ordered_heading_deg
		error = 0.0
	elif track.has_kinematics and track.speed_kn >= ATTACK_PARALLEL_MIN_KN:
		course = track.course_deg
		if not u.attack_speed_ordered:
			var ceiling := u.spec.cruise_speed_kn if u.is_submarine() else u.attack_speed_kn
			speed = clampf(track.speed_kn + error * 5.0, minf(ATTACK_PARALLEL_MIN_KN, ceiling), ceiling)
	else:
		# Abeam of the contact, on the side that is the smaller turn from the course already ordered.
		var to_starboard := absf(Geo.heading_delta(u.ordered_heading_deg, toward + 90.0))
		var to_port := absf(Geo.heading_delta(u.ordered_heading_deg, toward - 90.0))
		course = toward + (90.0 if to_starboard <= to_port else -90.0)
	# Which way, and how far, the contact lies from that course: turn in toward it when too far out.
	var off := Geo.heading_delta(course, toward)
	course += signf(off) * minf(absf(off), 60.0 * error)
	course = Terrain.open_bearing_deg(u.position, fposmod(course, 360.0), maxf(2.0, speed * 0.1))
	u.waypoints.clear()
	u.ordered_heading_deg = course
	u.ordered_speed_kn = speed


## How close a fixed-wing aircraft lets itself come to a ship or shore target it is attacking.
static func _hold_off_floor_nm(standoff_nm: float) -> float:
	return ATTACK_HOLD_OFF_FRACTION * standoff_nm / ATTACK_STANDOFF_FRACTION


## The radius of the turn this aircraft is flying, which is the room it needs to turn away in.
static func _turn_room_nm(u: Unit) -> float:
	return Geo.knots_to_nm_per_s(u.speed_kn) / deg_to_rad(maxf(u.spec.turn_rate_deg_s, 0.1))


## A racetrack on the aircraft's own side of the contact, its long legs across the bearing and the
## pattern laid away from the contact, no nearer to it than `floor_nm`. An aircraft already inside
## that opens out to it. The pattern is laid again when the contact has moved in on it, or when
## Movement has re-laid it along whatever heading the aircraft arrived on.
func _hold_off(u: Unit, track: Track, floor_nm: float) -> void:
	if u.holding():
		var clear := true
		for p: Vector2 in u.waypoints:
			if p.distance_to(track.position) < floor_nm:
				clear = false
				break
		if clear:
			return
	var range_nm := u.position.distance_to(track.position)
	var outward := Geo.bearing_deg(track.position, u.position) if range_nm > 0.001 else fposmod(u.heading_deg + 180.0, 360.0)
	var centre := track.position + Geo.heading_to_vector(outward) * maxf(range_nm, floor_nm + _turn_room_nm(u))
	Movement.enter_hold(u, centre, fposmod(outward - 90.0, 360.0))


func _end_attack(u: Unit, track: Track, reason: String) -> void:
	var started := u.task_generation
	u.attack_track = null
	u.attack_phase = ""
	u.attack_result = reason
	u.attack_assess_until_s = -1.0
	u.attack_holding = false
	attack_ended.emit(u, track, reason)
	_finish_task(u, started, reason)


## Validate the entire circuit before changing any standing order. No partial patrol over land.
## `approach` also asks for a way by sea from where the platform is to the first corner. A circuit
## the commander lays needs three corners; one the platform already `standing` holds may be the
## scenario's line of two, sailed out and back, and going back to it or changing its speed is not
## refused for that.
static func patrol_rejection(u: Unit, points: Array[Vector2], speed_kn := -1.0, approach := true, standing := false) -> String:
	if u == null or not u.alive or not u.is_engageable() or u.spec.max_speed_kn <= 0.0:
		return "Select a deployed mobile platform"
	if u.is_aircraft() and (not u.airborne() or u.returning or u.tanking_on != null):
		return "Aircraft must be airborne and available for tasking"
	if points.size() < (2 if standing else 3) or points.size() > 16:
		return "A patrol needs 3 to 16 corners"
	for p: Vector2 in points:
		if not p.is_finite():
			return "Invalid patrol position"
	var minimum_leg := patrol_min_leg_nm(u, speed_kn)
	for i in points.size():
		var p := points[i]
		var next := points[(i + 1) % points.size()]
		if p.distance_to(next) + 0.001 < minimum_leg:
			return "Patrol legs need %.1f NM for this platform's turning room" % minimum_leg
		if u.needs_sea_room() and (Terrain.is_land(p) or Terrain.first_land_contact(p, next) >= 0.0):
			return "Patrol crosses land — choose open water"
	if approach and u.needs_sea_room() and not Terrain.reachable_by_sea(u.position, points[0]):
		return "No sea route to this patrol"
	return ""


static func patrol_min_leg_nm(u: Unit, speed_kn := -1.0) -> float:
	var speed := maxf(u.spec.cruise_speed_kn, minf(u.ordered_speed_kn if speed_kn < 0.0 else speed_kn, u.effective_max_speed()))
	var radius := Geo.knots_to_nm_per_s(speed) / deg_to_rad(maxf(u.spec.turn_rate_deg_s, 0.1))
	if u.needs_sea_room():
		radius = maxf(radius, u.spec.length_m * (1.5 if u.is_submarine() else 2.5) / 1852.0)
	# An aircraft must be able to reverse between successive sides without circling a corner
	# forever. Include the arrival tolerance on both ends and round the displayed limit up.
	return maxf(1.0, ceilf((2.0 * radius + 2.0 * Movement.ARRIVAL_MIN_NM) * 10.0) / 10.0)


func get_faction_units(faction: String) -> Array[Unit]:
	var out: Array[Unit] = []
	for u in units:
		if u.faction == faction and u.alive:
			out.append(u)
	return out


## Units a sensor could find or a weapon could reach. Aircraft in a hangar are neither.
func get_engageable_units(faction: String) -> Array[Unit]:
	var out: Array[Unit] = []
	for u in tick_roster().active:
		if u.faction == faction and u.is_engageable():
			out.append(u)
	return out


func clear() -> void:
	# Units are RefCounted. A carrier owns its air wing, and each airframe owns a
	# reference to its carrier; dropping the array alone leaks both on every restart.
	_invalidate_roster()
	for u in units:
		if u.deployment_changed.is_connected(_invalidate_roster):
			u.deployment_changed.disconnect(_invalidate_roster)
		u.clear_investigation()
		u.clear_attack()
		u.jam_track = null
		u.home = null
		u.rescue_ship = null
		u.recovery_base = null
		u.embarked.clear()
		u.inbound_aircraft.clear()
		u.formation_leader = null
		u.station_leader = null
		u.tanking_on = null
		u.comms_pending.clear()
		Detection.jammers.erase(u)
	units.clear()
	_next_id = 1
	now_s = 0.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		clear()

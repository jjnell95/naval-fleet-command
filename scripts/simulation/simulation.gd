class_name Simulation
extends Node
## Root of the simulation layer. Hosts managers and forwards SimClock ticks to them.
## Contains no UI references.

var unit_manager: UnitManager
var track_manager: TrackManager
var sensor_manager: SensorManager
var weapon_manager: WeaponManager
## Fire and flooding aboard a ship: `fire`, `fire_out`, `flooding_controlled`, `lost`.
signal casualty_event(unit: Unit, event: String)
## An operation event's message for the player's side (OperationDirector).
signal operation_message(message: String, reported_position: Vector2)
## The scenario's events: reinforcements, contact reports, tasking changes, enemy decisions.
var director: OperationDirector
## Event id -> sim time it fired. The director's record, under the name the tests and tools use.
var completed_events: Dictionary:
	get:
		return director.fired
var threat_manager: ThreatManager
var aviation_manager: AviationManager
var air_mission_manager: AirMissionManager
var group_attack_manager: GroupAttackManager
var mission_manager: MissionManager
var mine_manager: MineManager
var scenario: Dictionary = {}
var scenario_name := ""
var player_faction := "BLUE"
var map_center := Vector2.ZERO
var map_extent_nm := 200.0

const DEFENCE_DT := 1.0
const AI_DT := 2.0
var _defence_accum := 0.0
var _ai_accum := 0.0
var ai_controllers: Dictionary = {}  # faction -> AIController
var ai_enabled := true
## Dev only: let the opposing-force brain command the player's side too, so a scenario can be
## checked end to end by something that actually manoeuvres, launches aircraft and picks weapons.
var ai_plays_player := false
var scenario_path := ""
var seed_override := -1
## The seed this engagement was started with, whether pinned, forced or drawn. Saved games keep it.
var base_seed := 0
## The seed the operation's events are drawn from (OperationDirector), or -1 for the engagement's
## own. A player starting an operation gets a fresh draw each time, so a replay has to be read off
## the plot; tests, tools and a pinned --seed leave it at -1 and replay one engagement exactly.
var variation_seed := -1
var _in_tick := false


func _ready() -> void:
	unit_manager = UnitManager.new()
	unit_manager.name = "UnitManager"
	add_child(unit_manager)
	track_manager = TrackManager.new()
	track_manager.name = "TrackManager"
	add_child(track_manager)
	threat_manager = ThreatManager.new()
	threat_manager.name = "ThreatManager"
	add_child(threat_manager)
	sensor_manager = SensorManager.new()
	sensor_manager.name = "SensorManager"
	sensor_manager.unit_manager = unit_manager
	sensor_manager.track_manager = track_manager
	sensor_manager.threat_manager = threat_manager
	add_child(sensor_manager)
	weapon_manager = WeaponManager.new()
	weapon_manager.name = "WeaponManager"
	weapon_manager.unit_manager = unit_manager
	weapon_manager.track_manager = track_manager
	weapon_manager.threat_manager = threat_manager
	add_child(weapon_manager)
	unit_manager.weapon_manager = weapon_manager
	sensor_manager.weapon_manager = weapon_manager
	# A round that ends leaves the picture only where somebody was watching it.
	weapon_manager.weapon_defeated.connect(threat_manager.on_weapon_defeated)
	weapon_manager.weapon_resolved.connect(threat_manager.on_weapon_resolved)
	weapon_manager.payload_delivered.connect(threat_manager.on_payload_delivered)
	# Battle damage assessment. A hit or a loss leaves only a physical effect for somebody to notice
	# (SensorManager's effects pass); a launch sets the time its result is due.
	weapon_manager.weapon_impact.connect(track_manager.on_weapon_impact)
	weapon_manager.unit_destroyed.connect(track_manager.on_unit_destroyed)
	weapon_manager.weapon_fired.connect(track_manager.on_weapon_fired)
	aviation_manager = AviationManager.new()
	aviation_manager.name = "AviationManager"
	aviation_manager.unit_manager = unit_manager
	add_child(aviation_manager)
	sensor_manager.aviation_manager = aviation_manager
	air_mission_manager = AirMissionManager.new()
	air_mission_manager.name = "AirMissionManager"
	air_mission_manager.unit_manager = unit_manager
	air_mission_manager.aviation_manager = aviation_manager
	air_mission_manager.track_manager = track_manager
	air_mission_manager.threat_manager = threat_manager
	add_child(air_mission_manager)
	group_attack_manager = GroupAttackManager.new()
	group_attack_manager.name = "GroupAttackManager"
	group_attack_manager.unit_manager = unit_manager
	group_attack_manager.track_manager = track_manager
	group_attack_manager.weapon_manager = weapon_manager
	add_child(group_attack_manager)
	mine_manager = MineManager.new()
	mine_manager.name = "MineManager"
	mine_manager.unit_manager = unit_manager
	mine_manager.weapon_manager = weapon_manager
	add_child(mine_manager)
	mine_manager.mine_struck.connect(track_manager.on_mine_struck)
	mission_manager = MissionManager.new()
	mission_manager.name = "MissionManager"
	mission_manager.unit_manager = unit_manager
	mission_manager.track_manager = track_manager
	add_child(mission_manager)
	director = OperationDirector.new()
	director.name = "OperationDirector"
	director.unit_manager = unit_manager
	director.track_manager = track_manager
	director.mission_manager = mission_manager
	add_child(director)
	director.message.connect(operation_message.emit)
	director.reinforced.connect(_build_ai.bind(false))
	director.retasked.connect(_on_retasked)
	director.sample_requested.connect(_on_sample_requested)
	unit_manager.order_issued.connect(_on_order_issued)
	mission_manager.listen(weapon_manager)  # after _on_order_issued, which settles whether an order was carried out
	SimClock.tick.connect(_on_tick)


func load_scenario(path: String, document: Dictionary = {}) -> bool:
	var loaded := ScenarioLoader.load_file(path) if document.is_empty() else document.duplicate(true)
	if loaded.is_empty():
		return false
	# Refused before the running engagement is touched: a mission that names a platform this build
	# does not have would otherwise sail with those units missing.
	var refusal := ScenarioLoader.refusal(loaded)
	if refusal != "":
		push_error("Simulation: %s not loaded. %s" % [path, refusal])
		return false
	_install_scenario(loaded, path)
	base_seed = _resolve_seed(scenario)
	sensor_manager.rng.seed = base_seed
	weapon_manager.rng.seed = base_seed ^ 0x5EED
	Damage.rng.seed = base_seed ^ 0xDA46
	mine_manager.lay(scenario, base_seed ^ 0x313E)
	# Objectives exist before the forces do, as on a restore: a doctrine order the commander's
	# preset gives each arriving unit (Classic's manual missile defence) is a recorded order.
	mission_manager.configure(scenario)
	director.configure(scenario, variation_seed if variation_seed >= 0 else base_seed)
	ScenarioLoader.populate(unit_manager, scenario, director.expected_aircraft())
	CampaignForce.apply(path, scenario, unit_manager.units)
	_build_ai()
	SimClock.reset(ScenarioLoader.start_unix_time(scenario))
	_update_light()
	return true


## The world an engagement is fought in, from a scenario: chart, environment, the managers emptied,
## the objectives and the timed events. A new mission and a restored one both start from this; a
## new one then populates its forces, a restored one puts back the ones it saved.
func _install_scenario(sc: Dictionary, path: String) -> void:
	scenario = sc
	# Keep full-rate sensors, defence and AI on different fixed ticks instead of one burst.
	_defence_accum = 0.5
	_ai_accum = 0.25
	sensor_manager.reset()
	scenario_path = path
	scenario_name = scenario.get("name", "UNNAMED")
	player_faction = scenario.get("player_faction", "BLUE")
	var m: Dictionary = scenario.get("map", {})
	var c: Array = m.get("center_nm", [0, 0])
	map_center = Vector2(c[0], c[1])
	map_extent_nm = float(m.get("extent_nm", 200.0))
	aviation_manager.map_center = map_center
	aviation_manager.map_extent_nm = map_extent_nm
	Detection.set_environment(scenario.get("environment", {}))
	_light_key = []  # worked out once the clock is set: at the end of a load, or on the first tick of a restore
	Terrain.load_from(scenario)
	Bathymetry.load_for(scenario)
	track_manager.neutral_factions = PackedStringArray()
	track_manager.configure_recognition(scenario.get("recognition_affiliations", {}))
	for f in scenario.get("neutral_factions", []):
		track_manager.neutral_factions.append(str(f))
	unit_manager.clear()
	track_manager.clear()
	threat_manager.clear()
	weapon_manager.clear()
	aviation_manager.clear()
	air_mission_manager.clear()
	group_attack_manager.clear()
	mine_manager.clear()
	mission_manager.player_faction = player_faction
	director.install(scenario)


## The running engagement as plain data, between ticks only. See SimSnapshot.
func capture_snapshot() -> Dictionary:
	if _in_tick:
		return {}
	return SimSnapshot.capture(self)


## Replaces the running engagement with a saved one. Returns "" or the reason it was refused; a
## refused snapshot leaves the running engagement as it was.
func restore_snapshot(snap: Variant) -> String:
	if _in_tick:
		return "Cannot load while the simulation is stepping"
	var checked: SimSnapshot.Checked = snap if snap is SimSnapshot.Checked else SimSnapshot.Checked.new(snap)
	if checked.error != "":
		return checked.error
	var data: Dictionary = SimSnapshot.migrate(checked.data)
	SimClock.set_paused(true)
	_install_scenario(data["scenario"].duplicate(true), str(data.get("scenario_path", "")))
	mission_manager.configure(scenario)
	return SimSnapshot.restore(self, data)

## Scenarios stay reproducible when they pin a seed or the session forces one; otherwise every
## run of the same scenario plays out differently.
func _resolve_seed(sc: Dictionary) -> int:
	if seed_override >= 0:
		return seed_override
	if sc.has("seed"):
		return int(sc["seed"])
	return randi()


## Prefer the author's latest saved mission. When the source is gone, the
## original document inside the engagement still describes its opening state.
func restart_document() -> Dictionary:
	if scenario.has("campaign_start"):
		return scenario
	if scenario_path != "" and FileAccess.file_exists(ScenarioLoader.StagedFile.readable_path(scenario_path)):
		return {}
	return scenario


func reload() -> bool:
	return load_scenario(scenario_path, restart_document()) if not scenario.is_empty() else false


## One controller per faction the player does not command. Each sees only its own picture.
func _build_ai(reset := true) -> void:
	if reset:
		for c in ai_controllers.values():
			c.queue_free()
		ai_controllers.clear()
	var seen: Dictionary = {}
	for u in unit_manager.units:
		if ai_controllers.has(u.faction):
			continue
		if seen.has(u.faction) or track_manager.neutral_factions.has(u.faction):
			continue
		if u.faction == player_faction and not ai_plays_player:
			continue
		seen[u.faction] = true
		var c := AIController.new()
		c.name = "AI_%s" % u.faction
		c.faction = u.faction
		c.unit_manager = unit_manager
		c.track_manager = track_manager
		c.threat_manager = threat_manager
		c.weapon_manager = weapon_manager
		c.air_mission_manager = air_mission_manager
		# The scenario's mission plans for this side, if it has any (AIPlan). Units that arrive
		# later tagged for one of them join it then.
		c.configure_plans(scenario.get("ai_plans", []))
		add_child(c)
		ai_controllers[u.faction] = c


## An authored science leg never operates a player's depth controls.
func _on_sample_requested(u: Unit, metres: int) -> void:
	if ai_controllers.has(u.faction) and MissionObjective.research_craft(u.spec):
		var order := Order.set_depth(metres)
		order.origin = "crew"
		unit_manager.issue_order(u, order)


## The scenario changed one of a side's standing routes or postures; its commander, if the side has
## one, starts the new route from the beginning.
func _on_retasked(u: Unit) -> void:
	var c: AIController = ai_controllers.get(u.faction)
	if c != null:
		c.route_changed(u)


func ai_state_for(u: Unit) -> String:
	var c: AIController = ai_controllers.get(u.faction)
	return c.describe(u) if c != null else ""


## ENGAGE orders are not unit state changes; they are routed to the weapon layer here so that
## the player and (from Milestone 5) the AI use one command path.
func _on_order_issued(u: Unit, o: Order) -> void:
	match o.type:
		Order.Type.DEPLOY_COUNTERMEASURES:
			o.execution_accepted = DefensiveResponse.deploy(u, o.countermeasure_kind, weapon_manager)
		Order.Type.EVADE:
			o.execution_accepted = DefensiveResponse.start_evasion(u, unit_manager, threat_manager, o.evasion_mode)
		Order.Type.SET_ROE:
			if u.roe == Unit.Roe.HOLD:
				weapon_manager.cancel_salvo(u)
		Order.Type.DESIGNATE:
			o.execution_accepted = track_manager.designate(u.faction, o.track, o.designation)
		Order.Type.CANCEL_FIRE:
			# A member of a group attack leaves it first, so the group hears why its rounds came
			# back; the cancel then refunds whatever else the platform has queued.
			var withdrew := group_attack_manager.withdraw(u, o.track)
			o.execution_accepted = weapon_manager.cancel_salvo(u, o.track) > 0 or o.stopped_attack or withdrew
		Order.Type.ENGAGE:
			var spec := u.get_weapon(o.weapon_id)
			# Only the group manager's own crew orders spend from a group's budget; an ENGAGE from
			# the commander or the AI is always the platform's own fire.
			var group := o.group_id if o.origin == "crew" else -1
			o.execution_accepted = spec != null and weapon_manager.launch(u, spec, o.track, o.salvo, SimClock.sim_time, group)
			if not o.execution_accepted and o.receipt == "" and spec != null and o.track != null:
				# Guidance and channels are the launcher's to know, so its own answer is passed on.
				var check := weapon_manager.engagement_check(u, spec, o.track, SimClock.sim_time)
				o.receipt = "" if bool(check["ok"]) else str(check["reason"]).to_lower()
		Order.Type.RESCUE:
			o.execution_accepted = RescueFlight.dispatch(u, o, air_mission_manager)
		Order.Type.AIRLIFT, Order.Type.EVACUATE:
			o.execution_accepted = aviation_manager.dispatch_airlift(u, o, air_mission_manager)
		Order.Type.PREPARE_AIRCRAFT:
			o.execution_accepted = aviation_manager.prepare_aircraft(u, o, air_mission_manager)
		Order.Type.LAUNCH_AIRCRAFT:
			if o.aircraft_count > 1:
				# A section flies one type. The lead names it, so a mixed hangar does not put a
				# tanker off the catapult behind three fighters.
				var lead := aviation_manager.launch(u, o.aircraft_id)
				o.execution_accepted = lead != null
				if lead != null:
					aviation_manager.launch_flight(u, o.aircraft_count - 1, lead.spec.id)
			else:
				o.execution_accepted = aviation_manager.launch(u, o.aircraft_id) != null
		Order.Type.RETURN_TO_BASE:
			o.execution_accepted = aviation_manager.request_return(u, o.recovery_base)
		Order.Type.DEPLOY_SONOBUOY:
			o.execution_accepted = aviation_manager.deploy_sonobuoy(u, SimClock.sim_time) != null
		Order.Type.AIR_MISSION:
			air_mission_manager.now_s = SimClock.sim_time
			air_mission_manager.request(u, o)
		Order.Type.CANCEL_AIR_MISSION:
			o.execution_accepted = air_mission_manager.cancel(o.mission_id, u)
		Order.Type.GROUP_ATTACK:
			group_attack_manager.now_s = SimClock.sim_time
			group_attack_manager.request(u, o)
		Order.Type.CANCEL_GROUP_ATTACK:
			o.execution_accepted = group_attack_manager.cancel(o.group_id, u, o)
		Order.Type.INTERCEPT:
			var threat := o.threat
			if o.threat_number > 0:
				threat = threat_manager.round_for(threat_manager.numbered(u, o.threat_number))
				if threat == null:
					o.execution_accepted = false
					o.receipt = AirDefence.NOT_HELD
					CommandTraining.record_order(self, u, o)
					return
			var result := AirDefence.order_intercept(u, threat, unit_manager, threat_manager, weapon_manager, SimClock.sim_time)
			o.execution_accepted = int(result["cleared"]) > 0
			o.receipt = str(result["reason"])
	CommandTraining.record_order(self, u, o)


func _on_tick(dt: float) -> void:
	_in_tick = true
	_step(dt)
	_in_tick = false


## Daylight for the lookouts, from the scenario's clock and chart position. Worked out afresh each
## simulated minute as a pure function of that minute, so a reloaded engagement gets exactly the
## value the uninterrupted one had.
var _light_key: Array = []


func _update_light() -> void:
	if SimClock.start_unix_time <= 0:
		return  # an undated scenario is fought in daylight
	var minute := int(floorf(SimClock.sim_time / 60.0))
	var chart: Dictionary = scenario.get("map", {})
	var key := [SimClock.start_unix_time, minute, chart.get("anchor_lat", 60.0), chart.get("anchor_lon", 0.0)]
	if key == _light_key:
		return
	_light_key = key
	var sun := WorldPresentation.sun_angles(float(SimClock.start_unix_time) + minute * 60.0, float(key[2]), float(key[3]))
	Detection.set_sun_elevation(sun.x)


func _step(dt: float) -> void:
	var profile_at := Time.get_ticks_usec()
	_update_light()
	threat_manager.now_s = SimClock.sim_time
	track_manager.now_s = SimClock.sim_time
	_tick_operation_events(SimClock.sim_time)
	unit_manager.tick(dt, SimClock.sim_time)
	mine_manager.tick(dt, SimClock.sim_time)
	for e: Dictionary in Damage.tick(unit_manager.tick_roster().active, dt):
		var u: Unit = e["unit"]
		casualty_event.emit(u, e["event"])
		if e["event"] == "lost":
			# Lost to fire or flooding after the fact: the same destruction every other system
			# already listens for, credited to whoever started it.
			weapon_manager.unit_destroyed.emit(u, u.last_attacker)
	for e: Dictionary in SubmarinePower.take_events() + TowedArray.take_events() + DippingSonar.take_events() + SubmarineComms.take_events():
		casualty_event.emit(e["unit"], e["event"])
	Debug.time_add("sim/units", Time.get_ticks_usec() - profile_at)
	profile_at = Time.get_ticks_usec()
	sensor_manager.tick(dt)
	Debug.time_add("sim/sensors", Time.get_ticks_usec() - profile_at)
	profile_at = Time.get_ticks_usec()
	weapon_manager.tick(dt, SimClock.sim_time)
	Debug.time_add("sim/weapons", Time.get_ticks_usec() - profile_at)
	profile_at = Time.get_ticks_usec()
	aviation_manager.tick(dt, SimClock.sim_time)
	air_mission_manager.tick(dt, SimClock.sim_time)
	Debug.time_add("sim/aviation", Time.get_ticks_usec() - profile_at)
	# After the weapons have fired and resolved this tick, so a volley that has just arrived is
	# seen as arrived.
	group_attack_manager.tick(dt, SimClock.sim_time)
	profile_at = Time.get_ticks_usec()
	# The player's side works its air defence with the rest of the defence step and every other side
	# half a second later, and the AI commanders think in two turns half a second apart, so in a
	# large battle neither step lands whole in one tick. Both halves follow from the saved
	# accumulators.
	var defence_before := _defence_accum
	_defence_accum += dt
	while _defence_accum >= DEFENCE_DT - 1e-6:
		_defence_accum -= DEFENCE_DT
		DefensiveResponse.run_cycle(unit_manager, threat_manager, weapon_manager)
		AirDefence.run_cycle(unit_manager, threat_manager, weapon_manager, SimClock.sim_time, [player_faction])
		# The sides with no AI commander (the player's): their ships on Weapons Free answer hostile
		# aircraft in their envelope. An AI side does this through its own controller.
		if not ai_controllers.has(player_faction):
			_crew_choices()
			track_manager.assume_fast_aircraft(player_faction, unit_manager.tick_roster().active, SimClock.sim_time)
			AirDefence.engage_hostile_aircraft(unit_manager, track_manager, weapon_manager, SimClock.sim_time, [player_faction])
		TorpedoDefence.run_cycle(unit_manager, threat_manager, weapon_manager, SimClock.sim_time)
		SubmarineInitiative.run_cycle(unit_manager, threat_manager)
	if _crossed_half_second(defence_before, _defence_accum):
		var others := _other_sides()
		if not others.is_empty():
			AirDefence.run_cycle(unit_manager, threat_manager, weapon_manager, SimClock.sim_time, others)
	Debug.time_add("sim/defence", Time.get_ticks_usec() - profile_at)
	profile_at = Time.get_ticks_usec()
	if ai_enabled:
		var ai_before := _ai_accum
		_ai_accum += dt
		while _ai_accum >= AI_DT - 1e-6:
			_ai_accum -= AI_DT
			_tick_ai(0)
		if _crossed_half_second(ai_before, _ai_accum):
			_tick_ai(1)
	Debug.time_add("sim/ai", Time.get_ticks_usec() - profile_at)
	CommandTraining.tick(self)
	mission_manager.tick(SimClock.sim_time)


## The computer already manages its own aircraft and arrays. Player assistance
## uses the same order path and saved cadence, without taking over navigation.
func _crew_choices() -> void:
	for u: Unit in unit_manager.tick_roster().active:
		if not u.alive or u.faction != player_faction:
			continue
		if u.auto_array and not u.array_manual_hold and u.array_phase == TowedArray.Phase.STOWED:
			if maxf(u.speed_kn, u.ordered_speed_kn) <= TowedArray.QUIET_SPEED_KN and TowedArray.rejection(u) == "":
				var order := Order.asw_search()
				order.origin = "crew"
				unit_manager.issue_order(u, order)
		if u.air_initiative and not u.initiative_paused and u.airborne():
			_idle_aircraft(u)


## Only idle flights. An existing task, a return or a commander's plot always
## takes priority. A single action cannot send the aircraft on a pursuit.
func _idle_aircraft(u: Unit) -> void:
	if u.returning or u.tanking_on != null or u.evasion_remaining_s > 0.0 or u.roe == Unit.Roe.HOLD:
		return
	if u.has_route() or u.has_station() or u.in_formation() or u.station_identify_only or u.patrol_active:
		return
	if u.attack_track != null or u.investigation_track != null or u.plan_kept or u.weapons.is_empty():
		return
	if air_mission_manager.mission_for(u) != null or group_attack_manager.group_for(u) != null:
		return
	for track: Track in track_manager.tracks_for(u):
		if not track.confirmed_hostile() or track.status != Track.Status.ACTIVE or track.reported or track.is_bearing_only():
			continue
		if track.confirmed_destroyed or not track.visible_to(u) or weapon_manager.faction_commitment(u.faction, track) > 0:
			continue
		for spec: WeaponSpec in u.weapons_for_track(track):
			if not weapon_manager.engagement_check(u, spec, track, SimClock.sim_time).ok:
				continue
			var order := Order.engage(track, spec.id, 1)
			order.origin = "crew"
			if unit_manager.issue_order(u, order):
				return


## Whether an accumulator, emptied each time its step runs, has just passed half a second since.
static func _crossed_half_second(before: float, after: float) -> bool:
	return before < 0.5 - 1e-6 and after >= 0.5 - 1e-6


## Every side with ships in the engagement but the player's, in the order their units are listed.
func _other_sides() -> Array:
	var out: Array = []
	for u in unit_manager.tick_roster().active:
		if u.faction != player_faction and not out.has(u.faction) and u.is_engageable():
			out.append(u.faction)
	return out


## One turn of the AI commanders: the first, third and so on, or the second, fourth and so on.
func _tick_ai(turn: int) -> void:
	var controllers := ai_controllers.values()
	if turn >= controllers.size():
		return
	weapon_manager.begin_channel_batch()
	for i in range(turn, controllers.size(), 2):
		controllers[i].tick(SimClock.sim_time)
	weapon_manager.end_channel_batch()


## The operation's events, first in the tick (OperationDirector). Reinforcements enter through
## the same loader as the opening force with no tracks; only messages for the player's side are
## sent, so the enemy's reinforcements and decisions still have to be found by the player's sensors.
func _tick_operation_events(now: float) -> void:
	director.tick(now)

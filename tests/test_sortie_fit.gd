extends TestCase
## Air Operations quotes and executes the same transaction. Use the two-role
## flight in Carrier Qualification and derive the available roles from the game.

const PATH := "res://data/scenarios/carrier_qualification.json"
const BASE := "Charles de Gaulle (R 91)"
var sim: Simulation
var base: Unit
var lead: Unit
var wing: Unit


func _start(computer := false) -> void:
	SimClock.set_paused(true)
	sim = Simulation.new()
	sim.seed_override = 7
	sim.ai_plays_player = computer
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario(PATH))
	_find()


func _find() -> void:
	for u in sim.unit_manager.units:
		if u.callsign == BASE:
			base = u
			break
	lead = base.embarked[0]
	wing = base.embarked[1]
	assert_eq(lead.spec.id, wing.spec.id)


func _finish() -> void:
	sim.unit_manager.clear()
	sim.free()
	sim = null


func _total() -> Dictionary:
	var total := base.aviation_stores.duplicate()
	for a in base.embarked:
		for id: String in a.magazines:
			total[id] = int(total.get(id, 0)) + a.magazine_count(id)
	return total


func _order(count: int, role: String) -> Order:
	return Order.prepare_aircraft(lead.spec.id, count, role)


func test_role_change_returns_stock_reserves_the_group_and_never_launches() -> void:
	_start()
	var authored := lead.sortie_loadout.duplicate()
	var stock := base.aviation_stores.duplicate()
	var total := _total()
	var quote := SortieFit.preview(base, lead.spec.id, 2, "air", sim.air_mission_manager)
	assert_eq(quote.reason, "")
	assert_eq(quote.aircraft, [lead, wing])
	assert_true(quote.returned > 0)
	assert_eq(quote.taken, 0)
	assert_eq(stock, base.aviation_stores, "looking is free")
	assert_eq(lead.magazines, authored)
	var order := _order(2, "air")
	assert_true(sim.unit_manager.issue_order(base, order), order.receipt)
	assert_true(order.receipt.contains(quote.summary()))
	assert_eq(base.aviation_stores, quote.stock)
	assert_eq(_total(), total)
	assert_eq(base.launch_spots_busy(), 0)
	assert_eq(base.embarked[2].sortie_loadout, authored)
	for a in [lead, wing]:
		assert_eq(a.sortie_role, "air")
		assert_eq(a.sortie_original, authored)
		assert_eq(a.flight_state, Unit.FlightState.TURNAROUND)
		assert_eq(a.state_timer_s, quote.duration_s)
		assert_eq(a.weapons.size(), a.magazines.size())
		assert_true(a.magazines.size() < authored.size())
		assert_true(not a.ready_to_launch())
		assert_true(not sim.unit_manager.issue_order(base, Order.launch_aircraft(a.callsign)))
		base.fire = 0.5
		sim.aviation_manager._step_turnaround(a, 2.0)
		assert_eq(a.state_timer_s, quote.duration_s, "closed deck pauses rearming")
		base.fire = 0.0
		sim.aviation_manager._step_turnaround(a, quote.duration_s)
		assert_true(a.ready_to_launch())
		assert_eq(a.completed_sorties, 0)
	assert_eq(_total(), total)
	assert_true(sim.unit_manager.issue_order(base, _order(2, "standard")))
	assert_eq(lead.sortie_loadout, authored)
	assert_eq(base.aviation_stores, stock)
	assert_eq(_total(), total)
	_finish()


func test_short_stock_refuses_every_airframe_and_rechecks_a_valid_preview() -> void:
	_start()
	var id: String = SortieFit.for_role(lead, "air").keys()[0]
	lead.magazines[id] = 0
	wing.magazines[id] = 0
	assert_eq(SortieFit.preview(base, lead.spec.id, 2, "air", sim.air_mission_manager).reason, "")
	base.aviation_stores[id] = int(lead.sortie_loadout[id])
	var before := _total()
	var order := _order(2, "air")
	assert_true(not sim.unit_manager.issue_order(base, order))
	assert_true(order.receipt.contains("stock"))
	assert_true(lead.ready_to_launch() and wing.ready_to_launch())
	assert_eq(lead.magazine_count(id), 0)
	assert_eq(wing.magazine_count(id), 0)
	assert_eq(_total(), before)
	assert_true(sim.unit_manager.issue_order(base, _order(1, "air")))
	assert_eq(base.aviation_stores[id], 0)
	assert_eq(lead.magazine_count(id), lead.sortie_loadout[id])
	assert_eq(_total(), before)
	_finish()


func test_refusals_preserve_stock_and_the_missions_authored_limits() -> void:
	_start()
	var before := _total()
	for o in [_order(1, "standard"), _order(1, "missing"), _order(0, "air"), _order(99, "air"), _order(1, "subsurface")]:
		assert_true(not sim.unit_manager.issue_order(base, o))
		assert_true(o.receipt != "")
	base.components["flight_deck"] = 0.1
	assert_true(not sim.unit_manager.issue_order(base, _order(1, "air")))
	base.components["flight_deck"] = 1.0
	var queued := AirMission.new()
	queued.active = true
	queued.base = base
	queued.platform_id = lead.spec.id
	queued.pending_launches = 1
	sim.air_mission_manager.missions.append(queued)
	var order := _order(1, "air")
	assert_true(not sim.unit_manager.issue_order(base, order))
	assert_true(order.receipt.contains("waiting"))
	queued.pending_launches = 0
	queued.aircraft.append(lead)
	assert_true(not sim.unit_manager.issue_order(base, _order(1, "air")))
	queued.aircraft.clear()
	sim.air_mission_manager.clear()
	assert_eq(_total(), before)
	lead.sortie_loadout.clear()
	lead.weapons.clear()
	lead.magazines.clear()
	for role: String in SortieFit.ROLES:
		assert_true(not sim.unit_manager.issue_order(base, _order(1, role)))
	assert_true(lead.magazines.is_empty())
	_finish()


func test_changed_role_and_original_fit_survive_a_save_in_the_middle_of_service() -> void:
	_start()
	var authored := lead.magazines.duplicate()
	assert_true(sim.unit_manager.issue_order(base, _order(1, "surface")))
	sim.aviation_manager._step_turnaround(lead, 27.0)
	var remaining := lead.state_timer_s
	var stock := base.aviation_stores.duplicate()
	var snapshot := SimSnapshot.capture(sim)
	_finish()
	_start()
	assert_eq(sim.restore_snapshot(snapshot), "")
	_find()
	assert_eq(lead.state_timer_s, remaining)
	assert_eq(lead.sortie_role, "surface")
	assert_eq(lead.sortie_original, authored)
	assert_eq(lead.weapons.size(), lead.magazines.size())
	assert_true(not AirMissionManager.airframe_fit(lead, AirMission.Kind.CAP))
	sim.aviation_manager._step_turnaround(lead, remaining)
	assert_eq(base.aviation_stores, stock, "reserved stock is not charged again")
	assert_true(sim.unit_manager.issue_order(base, _order(1, "standard")))
	assert_eq(lead.magazines, authored)
	_finish()


func test_computer_uses_the_same_order_when_an_empty_aircraft_can_be_replenished() -> void:
	_start(true)
	for id: String in lead.magazines:
		lead.magazines[id] = 0
	var before := _total()
	var issued := []
	sim.unit_manager.order_issued.connect(func(host: Unit, order: Order) -> void:
		if host == base and order.type == Order.Type.PREPARE_AIRCRAFT:
			issued.append(order))
	var ai: AIController = sim.ai_controllers[base.faction]
	ai._update_unit(base, 60.0)
	assert_eq(issued.size(), 1)
	assert_eq(lead.flight_state, Unit.FlightState.TURNAROUND)
	assert_eq(lead.magazines, lead.sortie_loadout)
	assert_eq(_total(), before)
	_finish()


func test_every_catalogue_role_is_a_subset_of_the_aircraft_mission_fit() -> void:
	var roles_seen := {}
	for spec: PlatformSpec in DataDB.all_platforms():
		if spec.domain != "air":
			continue
		var a := Unit.new()
		a.spec = spec
		a.sortie_loadout = spec.weapon_loadout.duplicate()
		var authored := a.sortie_loadout.duplicate()
		assert_eq(SortieFit.for_role(a, "standard"), authored)
		for role: String in SortieFit.ROLES:
			var fit := SortieFit.for_role(a, role)
			for id: String in fit:
				assert_true(authored.has(id))
				assert_eq(fit[id], authored[id])
				assert_true(role == "standard" or DataDB.weapon(id).target_types.has(role))
				roles_seen[role] = true
		assert_eq(a.sortie_loadout, authored)
		a.sortie_loadout.clear()
		for role: String in SortieFit.ROLES:
			assert_true(SortieFit.for_role(a, role).is_empty(), "the mission can remove a catalogue fit")
	assert_eq(roles_seen.size(), SortieFit.ROLES.size(), "each role has a supporting type")


func test_computer_restock_rechecks_the_first_ready_aircraft_of_the_type() -> void:
	_start(true)
	var ai: AIController = sim.ai_controllers[base.faction]
	for id: String in wing.magazines:
		wing.magazines[id] = 0
	ai._restock_empty_aircraft(base)
	assert_true(lead.ready_to_launch() and wing.ready_to_launch(), "the armed lead still heads the queue")
	lead.flight_state = Unit.FlightState.TURNAROUND
	ai._restock_empty_aircraft(base)
	assert_eq(wing.flight_state, Unit.FlightState.TURNAROUND, "the empty wingman now heads the queue")
	assert_eq(wing.magazines, wing.sortie_loadout)
	_finish()

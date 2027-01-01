extends TestCase
## Mine warfare: laying, what fires a mine, finding, sweeping, neutralising and steering clear.


func _sim(fields := [], extra := []) -> Simulation:
	var sim := Simulation.new()
	Engine.get_main_loop().root.add_child(sim)
	var units: Array = [{"platform": "usn_ddg_arleigh_burke_iia", "callsign": "Escort", "faction": "BLUE", "position_nm": [40, 40]},
		{"platform": "irn_ffg_moudge", "callsign": "Raider", "faction": "RED", "position_nm": [-60, -60], "radar_on": false}]
	units.append_array(extra)
	var ok := sim.load_scenario("res://tests/mines", {"name": "Mines", "seed": 5, "units": units, "minefields": fields,
		"objectives": {"text": "Hold", "victory": [{"id": "hold", "type": "time_elapsed", "seconds": 90000, "text": "Held"}], "loss": []},
		"map": {"center_nm": [0, 0], "extent_nm": 200, "open_water": true}})
	assert_true(ok, "the mission loads")
	sim.ai_enabled = false
	return sim


func _field(more := {}) -> Dictionary:
	var f := {"id": "north", "faction": "RED", "kind": "contact", "corners_nm": [[-2, -1], [2, 1]], "rows": 4, "columns": 5}
	f.merge(more, true)
	return f


func _run(sim: Simulation, seconds: float) -> void:
	for i in int(seconds / SimClock.TICK_DT):
		SimClock.sim_time += SimClock.TICK_DT
		sim._on_tick(SimClock.TICK_DT)


func _unit(sim: Simulation, callsign: String) -> Unit:
	for u in sim.unit_manager.units:
		if u.callsign == callsign:
			return u
	return null


func _mine(sim: Simulation, kind: String, at: Vector2, depth := 4.0, side := "RED") -> NavalMine:
	var m := NavalMine.new()
	m.id = sim.mine_manager.mines.size() + 1
	m.faction = side
	m.kind = kind
	m.position = at
	m.depth_m = depth
	m.charted[side] = 0.0
	sim.mine_manager.mines.append(m)
	return m


func _send(u: Unit, from: Vector2, course: float, speed: float) -> void:
	u.position = from
	u.heading_deg = course
	u.ordered_heading_deg = course
	u.speed_kn = speed
	u.ordered_speed_kn = speed


func test_a_field_is_laid_in_its_box_and_known_only_to_the_side_that_laid_it() -> void:
	var sim := _sim([_field()])
	assert_eq(sim.mine_manager.mines.size(), 20)
	for m in sim.mine_manager.mines:
		assert_true(Rect2(-2, -1, 4, 2).has_point(m.position), str(m.position))
	assert_eq(sim.mine_manager.charted_by("RED").size(), 20)
	assert_eq(sim.mine_manager.charted_by("BLUE").size(), 0)
	sim.free()


func test_the_same_seed_lays_the_same_field_and_another_seed_a_different_one() -> void:
	var layouts := []
	for s in [7, 7, 8]:
		var m := MineManager.new()
		m.lay({"minefields": [_field()]}, s)
		layouts.append(m.mines.map(func(x: NavalMine) -> Vector2: return x.position))
		m.free()
	assert_eq(layouts[0], layouts[1])
	assert_true(layouts[0] != layouts[2], "the gaps move")


func test_bad_fields_are_refused_with_a_reason() -> void:
	for change: Dictionary in [{"rows": 0}, {"rows": 20, "columns": 20}, {"kind": "nuclear"}, {"corners_nm": [[0, 0], [0, 0]]},
			{"corners_nm": "x"}, {"id": ""}, {"depth_m": -3}, {"reported_nm": [[0, 0]]}, {"faction": 3}, {"rows": 1.5}]:
		assert_true(MineManager.problem([_field(change)]) != "", str(change))
	assert_true(MineManager.problem([_field(), _field()]) != "", "two fields with one id")
	assert_true(MineManager.problem({}) != "", "not a list")
	assert_eq(MineManager.problem([_field()]), "")
	assert_true(ScenarioLoader.refusal({"minefields": [_field({"rows": 0})]}) != "", "refused before launch")


func test_a_contact_mine_holes_a_ship_that_touches_it_and_floods_her() -> void:
	var sim := _sim()
	var ship := _unit(sim, "Escort")
	var mine := _mine(sim, "contact", Vector2(0, 0))
	var struck := []
	sim.mine_manager.mine_struck.connect(func(u: Unit, m: NavalMine) -> void: struck.append([u, m]))
	_send(ship, Vector2(0, -0.3), 0.0, 15.0)
	_run(sim, 100)
	assert_eq(struck.size(), 1, "she met it once")
	assert_eq(mine.state, NavalMine.State.SPENT)
	assert_true(ship.health < ship.spec.health, "hull lost")
	assert_true(ship.last_attacker == "RED", "credited to the side that laid it")
	assert_eq(sim.mine_manager.danger_areas.size(), 1, "the water around her is suspect now")
	sim.free()


func test_a_contact_mine_needs_a_hull_and_a_draft_that_reach_it() -> void:
	var sim := _sim()
	var ship := _unit(sim, "Escort")
	_mine(sim, "contact", Vector2(0, 0), 12.0)  # too deep for a destroyer
	_mine(sim, "contact", Vector2(0.05, 0.0), 4.0)  # ninety metres abeam
	_send(ship, Vector2(0, -0.3), 0.0, 15.0)
	_run(sim, 150)
	assert_eq(ship.health, ship.spec.health)
	sim.free()


func test_the_side_that_laid_a_field_sails_through_it() -> void:
	var sim := _sim()
	var raider := _unit(sim, "Raider")
	_mine(sim, "bottom", Vector2(0, 0), 40.0)
	_send(raider, Vector2(0, -0.3), 0.0, 20.0)
	_run(sim, 100)
	assert_eq(raider.health, raider.spec.health)
	sim.free()


func test_a_small_slow_hull_is_far_less_likely_to_fire_an_influence_mine() -> void:
	var big := Unit.new()
	big.spec = DataDB.platform("civ_tanker_vlcc")
	big.speed_kn = 14.0
	var small := Unit.new()
	small.spec = DataDB.platform("civ_fishing_trawler")
	small.speed_kn = 4.0
	assert_true(MineManager.influence(big) > 4.0 * MineManager.influence(small), "%.2f and %.2f" % [MineManager.influence(big), MineManager.influence(small)])


func test_a_ship_steers_round_a_mine_her_side_has_charted_and_holds_her_course() -> void:
	var sim := _sim()
	var ship := _unit(sim, "Escort")
	var mine := _mine(sim, "contact", Vector2(0, 0))
	mine.charted["BLUE"] = 0.0
	ship.position = Vector2(0, -2)
	ship.heading_deg = 0.0
	ship.speed_kn = 15.0
	ship.ordered_speed_kn = 15.0
	ship.apply_order(Order.move(Vector2(0, 2)))
	var closest := INF
	for i in 1100:
		_run(sim, 1)
		closest = minf(closest, ship.position.distance_to(mine.position))
	assert_eq(ship.health, ship.spec.health)
	assert_true(closest > 0.05, "passed %.3f nm off" % closest)
	assert_true(ship.position.distance_to(Vector2(0, 2)) < 0.3, "and arrived: %s" % ship.position)
	sim.free()


func test_a_warship_pinging_slowly_finds_moored_mines_and_never_a_bottom_one() -> void:
	var sim := _sim()
	var ship := _unit(sim, "Escort")
	for i in 6:
		_mine(sim, "moored", Vector2(0.15, i * 0.5), 15.0)
		_mine(sim, "bottom", Vector2(0.15, i * 0.5), 40.0)
	_send(ship, Vector2(0, -1), 0.0, 8.0)
	ship.active_sonar_on = true
	_run(sim, 1900)
	var found := sim.mine_manager.charted_by("BLUE")
	assert_true(found.size() >= 3, "%d of 6" % found.size())
	assert_true(found.all(func(m: NavalMine) -> bool: return m.kind == "moored"))
	sim.free()


func test_a_passive_or_fast_warship_finds_nothing() -> void:
	var ship := Unit.new()
	ship.spec = DataDB.platform("usn_ddg_arleigh_burke_iia")
	ship.speed_kn = 8.0
	assert_true(not MineManager.pinging_ahead(ship))
	ship.active_sonar_on = true
	assert_true(MineManager.pinging_ahead(ship))
	ship.speed_kn = 18.0
	assert_true(not MineManager.pinging_ahead(ship))


func test_clearance_lanes_cover_the_box_and_start_at_the_near_end() -> void:
	var spec := DataDB.platform("usn_lcs_independence")
	var o := Order.mine_clearance(Rect2(-3, -1, 6, 2), spec, Vector2(20, 5))
	assert_eq(o.type, Order.Type.PATROL)
	assert_eq(o.route.size() % 2, 0)
	assert_true(o.route[0].distance_to(Vector2(20, 5)) <= o.route[-1].distance_to(Vector2(20, 5)))
	var width := MineManager.lane_width_nm(spec)
	for i in range(2, o.route.size(), 2):
		assert_true(absf(o.route[i].y - o.route[i - 1].y) <= width + 0.001, "no strip is left between lanes")


func test_a_mine_hunter_opens_a_lane_a_tanker_can_use() -> void:
	var sim := _sim([_field({"rows": 5, "columns": 4, "kind": "moored"})],
		[{"platform": "usn_lcs_independence", "callsign": "Hunter", "faction": "BLUE", "position_nm": [-3, 0]}])
	var hunter := _unit(sim, "Hunter")
	var o := Order.mine_clearance(Rect2(-2.2, -1.2, 4.4, 2.4), hunter.spec, hunter.position)
	assert_true(sim.unit_manager.issue_order(hunter, o), "accepted")
	assert_true(hunter.clearing_mines())
	assert_near(hunter.ordered_speed_kn, 8.0)
	_run(sim, 9000)
	var left := sim.mine_manager.mines.filter(func(m: NavalMine) -> bool: return m.live()).size()
	assert_true(hunter.alive and hunter.health == hunter.spec.health, "she works round what she has found")
	# Over 20 seeds the ship alone leaves 9 to 16, 13 on average: her sweep covers a third of each lane
	# and has one try at a mine a pass.
	assert_true(left <= 16, "%d of 20 still live after two passes with the ship alone" % left)
	assert_true(sim.mine_manager.searched["BLUE"].size() > 50, "searched water is recorded")
	sim.free()


func test_only_mine_countermeasures_platforms_take_the_order() -> void:
	var sim := _sim()
	var ship := _unit(sim, "Escort")
	var o := Order.mine_clearance(Rect2(-2, -1, 4, 2), DataDB.platform("usn_lcs_independence"), ship.position)
	assert_true(not sim.unit_manager.issue_order(ship, o))
	assert_eq(MineManager.clearance_rejection(ship, o.route), "No mine countermeasures aboard")
	sim.free()


func test_entering_a_reported_area_is_called_once_for_each_ship() -> void:
	var sim := _sim([_field({"rows": 1, "columns": 1, "reported_to": "BLUE", "reported_nm": [[-5, -3], [5, 3]]})])
	var ship := _unit(sim, "Escort")
	var calls := []
	sim.mine_manager.danger_entered.connect(func(u: Unit, area: Dictionary) -> void: calls.append([u, area]))
	_send(ship, Vector2(4.5, -3.5), 0.0, 15.0)
	_run(sim, 400)
	assert_eq(calls.size(), 1)
	sim.free()


func test_a_saved_field_continues_exactly() -> void:
	var sim := _sim([_field({"kind": "moored", "reported_to": "BLUE"})],
		[{"platform": "usn_lcs_independence", "callsign": "Hunter", "faction": "BLUE", "position_nm": [-3, 0]}])
	var hunter := _unit(sim, "Hunter")
	sim.unit_manager.issue_order(hunter, Order.mine_clearance(Rect2(-2, -1, 4, 2), hunter.spec, hunter.position))
	_run(sim, 1500)
	var snap: Dictionary = bytes_to_var(var_to_bytes(sim.capture_snapshot()))
	_run(sim, 1200)
	var first := _picture(sim)
	assert_eq(sim.restore_snapshot(snap), "")
	sim.ai_enabled = false
	_run(sim, 1200)
	assert_eq(_picture(sim), first)
	snap["mines"][0]["position"] = "adrift"
	assert_true(sim.restore_snapshot(snap) != "", "a damaged record is refused")
	sim.free()


func _picture(sim: Simulation) -> Array:
	var out := [_unit(sim, "Hunter").position, _unit(sim, "Hunter").mine_work_s, sim.mine_manager.rng.state, sim.mine_manager.searched.duplicate(true)]
	for m in sim.mine_manager.mines:
		out.append([m.id, m.state, m.charted, m.position])
	return out


func test_the_chart_shows_only_mines_the_player_has_charted() -> void:
	SimClock.set_paused(true)
	var main: Control = load("res://scenes/main/Main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	var doc := {"id": "mines_ui", "name": "Mines", "seed": 5, "minefields": [_field({"reported_to": "BLUE"})],
		"units": [{"platform": "usn_lcs_independence", "callsign": "Hunter", "faction": "BLUE", "position_nm": [-4, 0]},
			{"platform": "usn_ddg_arleigh_burke_iia", "callsign": "Escort", "faction": "BLUE", "position_nm": [-6, 0]}],
		"objectives": {"text": "Hold", "victory": [{"id": "hold", "type": "time_elapsed", "seconds": 90000, "text": "Held"}], "loss": []},
		"map": {"center_nm": [0, 0], "extent_nm": 40, "open_water": true}}
	assert_true(main.simulation.load_scenario("res://tests/mines_ui", doc))
	var map: TacticalMap = main.map
	map.size = Vector2(1200, 600)
	map.fit_to(Vector2.ZERO, 20)
	var mine: NavalMine = main.simulation.mine_manager.mines[0]
	assert_true(map.mine_hover_lines(map.world_to_screen(mine.position)).is_empty(), "nobody has found it")
	mine.charted["BLUE"] = 1.0
	assert_true(not map.mine_hover_lines(map.world_to_screen(mine.position)).is_empty(), "charted")
	var hunter := _unit(main.simulation, "Hunter")
	map.select_units([hunter, _unit(main.simulation, "Escort")])
	var rows := map.clearance_orders(Rect2(-2, -1, 4, 2))
	assert_eq(rows.size(), 1, "only the mine hunter takes it")
	main._order_mine_clearance(Rect2(-2, -1, 4, 2))
	assert_true(hunter.clearing_mines())
	var texts := CdsMenus.orders_items([hunter], null, true, true).map(func(i: Dictionary) -> String: return str(i.get("text", "")))
	assert_true(texts.has("Clear mines in an area"), str(texts))
	main.free()


func test_searched_water_is_joined_into_strips() -> void:
	var runs := TacticalMap.searched_runs({Vector2i(0, 0): true, Vector2i(1, 0): true, Vector2i(3, 0): true, Vector2i(0, 1): true})
	assert_eq(runs.size(), 3)
	var area := 0.0
	for r in runs:
		area += r.get_area()
	assert_near(area, 4.0 * MineManager.CELL_NM * MineManager.CELL_NM, 1e-4)


func test_the_editor_lays_edits_undoes_and_exports_a_field() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	assert_true(not editor.scenario.has("minefields"), "an ordinary mission is unchanged")
	editor._set_mode(ScenarioEditor.Mode.MINES)
	editor.mine_click(Vector2(-3, -1))
	editor.mine_click(Vector2(3, 1))
	assert_eq(editor.scenario["minefields"].size(), 1)
	editor._edit_minefield("kind", "bottom")
	editor._edit_minefield("columns", 80)
	var field: Dictionary = editor.scenario["minefields"][0]
	assert_true(field["rows"] * field["columns"] <= MineManager.MAX_PER_FIELD, "held to the limit")
	editor._edit_minefield("reported", true)
	assert_eq(field["reported_to"], "BLUE")
	editor._edit_minefield("faction", "BLUE")
	assert_eq(field["reported_to"], "RED")
	var doc: Dictionary = JSON.parse_string(editor.to_json())
	assert_eq(MineManager.problem(doc["minefields"]), "")
	editor.mine_click(Vector2(0, 0))
	assert_eq(editor.field_index, 0, "a click inside picks it up")
	editor.delete_minefield()
	assert_true(not editor.scenario.has("minefields"))
	editor.undo()
	assert_eq(editor.scenario["minefields"].size(), 1)
	editor.free()


func test_a_field_leaves_no_clean_lane_between_its_rows() -> void:
	var met := 0
	for s in 40:
		var m := MineManager.new()
		m.lay({"minefields": [_field({"rows": 2, "columns": 20, "corners_nm": [[-5, -0.5], [5, 0.5]]})]}, s)
		# Straight down the line between the two rows.
		if m.mines.any(func(x: NavalMine) -> bool: return absf(x.position.y) < 0.04):
			met += 1
		m.free()
	assert_true(met >= 35, "%d of 40 fields cover the line between rows" % met)


func test_a_knighthawk_destroys_what_is_charted_until_her_neutralisers_are_gone() -> void:
	var sim := _sim([], [{"platform": "shore_air_station", "callsign": "Field", "faction": "BLUE", "position_nm": [-10, 0],
		"air_wing": [{"platform": "usn_helo_mh60s", "count": 1, "callsign": "Knight"}]}])
	var knight := _unit(sim, "Knight 1")
	assert_eq(knight.mine_neutralisers, 4)
	for i in 6:
		_mine(sim, "contact", Vector2(i * 0.6 - 1.5, 0)).charted["BLUE"] = 0.0
	var spent := []
	sim.mine_manager.neutralisers_spent.connect(func(u: Unit) -> void: spent.append(u))
	sim.unit_manager.issue_order(_unit(sim, "Field"), Order.launch_aircraft("usn_helo_mh60s"))
	_run(sim, 400)
	assert_true(sim.unit_manager.issue_order(knight, Order.mine_clearance(Rect2(-2, -0.4, 4, 0.8), knight.spec, knight.position)))
	_run(sim, 2400)
	assert_eq(knight.mine_neutralisers, 0)
	assert_eq(spent, [knight])
	var cleared := sim.mine_manager.mines.filter(func(m: NavalMine) -> bool: return not m.live()).size()
	assert_true(cleared >= 2 and cleared <= 4, "%d cleared with four charges" % cleared)
	assert_true(sim.unit_manager.issue_order(knight, Order.return_to_base()))
	_run(sim, 3000)
	assert_eq(knight.mine_neutralisers, 4, "restocked on deck")
	sim.free()


func test_an_influence_sweep_does_nothing_to_a_contact_mine() -> void:
	var sim := _sim([], [{"platform": "usn_lcs_independence", "callsign": "Hunter", "faction": "BLUE", "position_nm": [-3, 0]}])
	var hunter := _unit(sim, "Hunter")
	for i in 5:
		_mine(sim, "contact", Vector2(i * 0.4 - 0.8, 0.12))
	sim.unit_manager.issue_order(hunter, Order.mine_clearance(Rect2(-2, -0.4, 4, 0.8), hunter.spec, hunter.position))
	_run(sim, 4000)
	assert_true(sim.mine_manager.mines.all(func(m: NavalMine) -> bool: return m.live()), "found, not swept")
	assert_true(sim.mine_manager.charted_by("BLUE").size() >= 4)
	sim.free()

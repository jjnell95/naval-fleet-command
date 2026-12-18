extends TestCase
## Scale is measured on the generated document, then on the live fleet with embarked aircraft.


func _large(coast := false, region := 0) -> Dictionary:
	return {
		"blue_ships": 480, "red_ships": 480, "blue_subs": 20, "red_subs": 20,
		"blue_carriers": 6, "red_carriers": 6, "aircraft_per_carrier": 16,
		"coastlines": coast, "region": region, "seed": 83,
	}


func _outside(sc: Dictionary) -> int:
	var n := 0
	for u: Dictionary in sc.units:
		var point: Array = u.position_nm
		if maxf(absf(point[0]), absf(point[1])) > float(sc.map.extent_nm) * 0.5:
			n += 1
	return n


func test_the_previous_300_ship_recipe_fits_inside_the_opening_chart() -> void:
	var sc := ScenarioWorkshop.generate({"seed": 83, "blue_ships": 150, "red_ships": 150,
		"blue_subs": 0, "red_subs": 0, "blue_carriers": 0, "red_carriers": 0})
	assert_eq(sc.units.size(), 300)
	assert_eq(_outside(sc), 0, "every starting hull is inside the mission chart")


func test_a_thousand_hulls_have_distinct_stations_and_selectable_task_groups() -> void:
	Terrain.clear()
	var recipe := _large()
	assert_eq(ScenarioWorkshop.recipe_unit_count(recipe), 1000)
	var sc := ScenarioWorkshop.generate(recipe)
	assert_true(not sc.is_empty(), "a thousand authored ships fit")
	if sc.is_empty():
		return
	assert_eq(ScenarioWorkshop.validate(sc), "")
	assert_eq(sc.units.size(), 1000)
	assert_eq(_outside(sc), 0)
	var names := {}
	for u: Dictionary in sc.units:
		assert_true(not names.has(u.callsign), u.callsign)
		names[u.callsign] = true
		if u.has("formation_leader"):
			assert_true(names.has(u.formation_leader), "guide comes first")
	assert_eq(JSON.stringify(sc), JSON.stringify(ScenarioWorkshop.generate(recipe)))
	var um := UnitManager.new()
	ScenarioLoader.populate(um, sc)
	assert_true(um.units.size() > 1190, "the embarked aircraft are additional actors")
	var roster := um.tick_roster()
	assert_eq(roster.active.size(), 1000, "only the hulls need a full tick at the start")
	assert_eq(roster.parked.size(), um.units.size() - 1000)
	assert_eq(roster.aircraft.size(), 0)
	for side: String in ["BLUE", "RED"]:
		var groups := FleetOperations.groups_for(um, side)
		var carriers := 0
		var grouped := 0
		var boats := 0
		for group: Dictionary in groups:
			var lead: Unit = group.leader
			if lead.spec.domain == "subsurface":
				boats += 1
				continue
			grouped += 1
			assert_eq(group.members.size(), 10)
			if lead.spec.category.contains("carrier"):
				carriers += 1
				assert_eq(lead.embarked.size(), 16)
			for u: Unit in group.members:
				assert_eq(u.faction, side)
				if u != lead:
					assert_eq(u.formation_leader, lead)
					assert_near(Formation.station_for(u).distance_to(u.position), 0.0, 0.001)
		assert_eq(grouped, 48)
		assert_eq(carriers, 6)
		assert_eq(boats, 20)
	um.clear()
	um.free()
	recipe["red_ships"] += 1
	assert_true(ScenarioWorkshop.generate(recipe).is_empty(), "1001 is over budget")


func test_wide_and_close_coastal_fleets_fit_each_chart_without_overlap() -> void:
	for region in 4:
		var recipe := _large(true, region)
		recipe["opening_separation_nm"] = 12 if region % 2 == 0 else 140
		recipe["year"] = 2027 if region < 2 else 1990
		recipe["formation"] = ["column", "abreast", "wedge", "dispersed"][region]
		var sc := ScenarioWorkshop.generate(recipe)
		assert_true(not sc.is_empty())
		if sc.is_empty():
			continue
		assert_eq(ScenarioWorkshop.validate(sc), "", "every ship is in water")
		assert_eq(_outside(sc), 0)
		var points: Array[Vector2] = []
		for u: Dictionary in sc.units:
			var at := Vector2(u.position_nm[0], u.position_nm[1])
			assert_true(ScenarioWorkshop._clear_point(at, points), "%s in region %d" % [u.callsign, region])
			points.append(at)
		assert_eq(points.size(), 1000)


func test_chart_can_select_and_expand_a_distant_group_without_losing_members() -> void:
	var sc := ScenarioWorkshop.generate({"blue_ships": 100, "red_ships": 1, "blue_carriers": 0, "red_carriers": 0, "blue_subs": 0, "red_subs": 0})
	var um := UnitManager.new()
	ScenarioLoader.populate(um, sc)
	var chart := TacticalMap.new()
	chart.unit_manager = um
	chart.size = Vector2(1200, 700)
	chart.ppn = 1.0
	var own := um.get_engageable_units("BLUE")
	var point := own[0].position
	chart.center_nm = point
	var at := chart.world_to_screen(point)
	assert_true(chart._click_select(at, false))
	assert_eq(chart.selected.size(), 10, "the count badge hooks the group")
	if chart.selected.size() == 10:
		assert_eq(chart.selected, own.slice(0, 10))
	chart._check_double_click(at)
	chart._check_double_click(at)
	assert_true(chart.ppn > 4.0, "a double click makes individual ships accessible")
	chart._click_select(chart.world_to_screen(point), false)
	assert_eq(chart.selected, [own[0]], "close-up returns to a single ship")
	chart.ppn = 1.0
	chart.center_nm = point
	chart._click_select(at, false)
	chart._click_select(chart.world_to_screen(own[10].position), true)
	assert_eq(chart.selected.size(), 20, "shift-click adds a second complete group")
	chart._click_select(at, true)
	assert_eq(chart.selected.size(), 10, "shift-click removes a selected group")
	if chart.selected.size() == 10:
		assert_eq(chart.selected, own.slice(10, 20))
	var menus: Array = []
	chart.context_menu_requested.connect(func(_p: Vector2, context: Dictionary) -> void: menus.append(context))
	assert_true(not chart._click_select(at, false, true), "Ctrl-click keeps the individual chooser")
	assert_true(menus.size() == 1 and menus[0].symbols.size() >= 10)
	chart.free()
	um.clear()
	um.free()


func test_partial_group_shows_the_exact_hook_and_preserves_the_chosen_lead_when_completed() -> void:
	var sc := ScenarioWorkshop.generate({"blue_ships": 100, "red_ships": 1, "blue_carriers": 0, "red_carriers": 0, "blue_subs": 0, "red_subs": 0})
	var um := UnitManager.new()
	ScenarioLoader.populate(um, sc)
	var own := um.get_engageable_units("BLUE")
	var chart := TacticalMap.new()
	chart.unit_manager = um
	chart.size = Vector2(1200, 700)
	chart.ppn = 1.0
	chart.center_nm = own[0].position
	var group: Array = FleetOverview.own(own, 1.0)[own[0]]
	var at := chart.world_to_screen(own[0].position)
	var pane := RegionalMap.new()
	pane.map = chart
	pane.size = Vector2(360, 360)
	pane._extent = 8000
	var lines := FleetOverview.hover_lines(group, FleetOverview.unit_set([own[3]]))
	assert_true(lines[0].contains(own[0].callsign))
	assert_eq(lines[2], "Selected  ·  " + own[3].callsign)
	var before := [own[8], own[17], own[2]]
	chart.select_units(before)
	var selection := FleetOverview.unit_set(chart.selected)
	assert_eq(FleetOverview.selected_count(group, selection), 2)
	assert_true(FleetOverview.hover_lines(group, selection)[1].contains("2 of 10 selected"))
	pane._update_dots(own)
	assert_eq(pane._hooked.count(1), 3, "only individual ships light up on the regional map")
	chart._click_select(at, true)
	assert_eq(chart.selected.slice(0, 3), before)
	assert_eq(chart.selected.size(), 11)
	selection = FleetOverview.unit_set(chart.selected)
	assert_eq(selection.size(), 11, "no duplicates")
	assert_eq(FleetOverview.selected_count(group, selection), 10)
	assert_true(FleetOverview.hover_lines(group, selection)[1].contains("All selected"))
	pane._update_dots(own)
	assert_eq(pane._hooked.count(1), 11)
	chart._click_select(at, true)
	assert_eq(chart.selected, [own[17]])
	assert_eq(FleetOverview.selected_count(group, FleetOverview.unit_set(chart.selected)), 0)
	pane._update_dots(own)
	assert_eq(pane._hooked.count(1), 1)
	assert_eq(pane._hooked[17], 1, "an unrelated group stays hooked throughout")
	chart.select_units(own)
	pane._update_dots(own)
	assert_eq(pane._hooked.count(1), own.size())
	pane.free()
	chart.free()
	um.clear()
	um.free()


func test_overview_opens_up_for_an_absent_guide_or_a_straggler() -> void:
	var sc := ScenarioWorkshop.generate({"blue_ships": 51, "red_ships": 1, "blue_subs": 0, "red_subs": 0})
	var um := UnitManager.new()
	ScenarioLoader.populate(um, sc)
	var own := um.get_engageable_units("BLUE")
	var groups := FleetOverview.own(own, 1.0)
	assert_eq(groups.size(), 6)
	assert_eq(groups[own[0]].size(), 9)
	var ships := 0
	for group: Array in groups.values():
		assert_true(group.size() in [8, 9], "the last group is useful")
		ships += group.size()
	assert_eq(ships, 51)
	assert_eq(FleetOverview.own(own, 8.0), {}, "a close view uses individual symbols")
	own[1].position += Vector2(100, 0)
	assert_true(not FleetOverview.own(own, 1.0).has(own[0]), "the straggler stays visible at its position")
	own.remove_at(9)
	assert_eq(FleetOverview.own(own, 1.0).size(), 4, "no badge for an absent leader")
	um.clear()
	um.free()


func test_layout_distributes_multiple_carriers_and_bounds_every_recipe() -> void:
	for count in [1, 9, 12, 48, 49, 53, 60, 99, 350, 999]:
		var stations := FleetLayout.stations(count, mini(count, 10), "wedge")
		assert_eq(stations.size(), count)
		var carriers := 0
		var guides := 0
		var guided := 0
		for i in count:
			carriers += int(stations[i].carrier)
			if i == stations[i].guide:
				guides += 1
				guided += int(stations[i].carrier)
		assert_eq(carriers, mini(count, 10))
		assert_eq(guided, mini(guides, carriers))
		assert_eq(guides, FleetLayout.group_count(count))


func test_screen_reservations_agree_with_a_full_overlap_scan() -> void:
	var reservations := ChartLabels.Reservations.new()
	var placed: Array[Rect2] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 49
	for i in 800:
		var rect := Rect2(rng.randi_range(-1200, 1200), rng.randi_range(-300, 400), rng.randi_range(1, 150), 18)
		var hit := placed.any(func(other: Rect2) -> bool: return other.intersects(rect))
		assert_eq(reservations.overlaps(rect), hit)
		if not hit:
			reservations.add(rect)
			placed.append(rect)

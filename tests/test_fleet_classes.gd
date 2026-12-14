extends TestCase

const OHIO := "usn_sub_ohio"
const FORD := "usn_cvn_ford"
const HEALY := "uscg_wagb_healy"
const ALVIN := "us_hov_alvin"


func _row(id: String, quantity := 1) -> Dictionary:
	return {"platform": id, "count": quantity}


func test_builder_accepts_each_ship_in_its_era_and_role_and_carries_the_choice_through_json() -> void:
	for year in [1990, 2027]:
		var rows := []
		var wanted := {}
		for spec: PlatformSpec in DataDB.all_platforms():
			if not FleetClasses.matches_year(spec, year) or spec.domain not in ["surface", "subsurface"]:
				continue
			rows.append(_row(spec.id))
			wanted[spec.id] = 1
		var totals := FleetClasses.totals(rows)
		assert_true(totals.carrier > 0 and totals.surface > 0 and totals.subsurface > 0)
		var recipe := {"year": year, "blue_ships": totals.carrier + totals.surface,
			"blue_carriers": totals.carrier, "blue_subs": totals.subsurface, "blue_classes": rows,
			"us_ship_names": true, "seed": 61}
		assert_eq(FleetClasses.problem(recipe), "")
		var sc := ScenarioWorkshop.generate(recipe)
		assert_eq(ScenarioWorkshop.validate(sc), "")
		var restored: Dictionary = JSON.parse_string(JSON.stringify(sc))
		var rebuilt := ScenarioWorkshop.generate(restored.recipe)
		assert_eq(rebuilt.units, sc.units)
		var got := {}
		for unit in sc.units:
			if unit.faction != "BLUE":
				continue
			got[unit.platform] = int(got.get(unit.platform, 0)) + 1
			assert_true(unit.speed_kn <= DataDB.platform(unit.platform).max_speed_kn, unit.platform)
		assert_eq(got, wanted, "every class requested occurs exactly once")


func test_named_thousand_hull_fleet_keeps_the_seed_and_accounts_for_both_sides() -> void:
	var recipe := {"year": 2027, "seed": 83, "blue_ships": 452, "red_ships": 452,
		"blue_carriers": 10, "red_carriers": 10, "blue_subs": 48, "red_subs": 48,
		"us_ship_names": true}
	var auto := ScenarioWorkshop.generate(recipe)
	recipe.blue_classes = [_row(FORD, 4), _row(HEALY, 2), _row(OHIO, 17), _row(ALVIN)]
	recipe.red_classes = [_row(OHIO, 5)]
	var custom := ScenarioWorkshop.generate(recipe)
	assert_eq(custom.units.size(), 1000)
	assert_eq(ScenarioWorkshop.validate(custom), "")
	var names := {}
	var classes := {}
	for i in custom.units.size():
		var u: Dictionary = custom.units[i]
		assert_eq(u.position_nm, auto.units[i].position_nm)
		assert_true(not names.has(u.callsign), u.callsign)
		names[u.callsign] = true
		classes[u.platform] = int(classes.get(u.platform, 0)) + 1
		if u.has("formation_leader"):
			assert_true(names.has(u.formation_leader), "a group still refers to its own guide")
	assert_eq(classes.get(FORD), 4)
	assert_eq(classes.get(HEALY), 2)
	assert_eq(classes.get(OHIO), 22)
	assert_eq(classes.get(ALVIN), 1)
	assert_true(names.has("USS Ohio") and names.has("Ohio 04"))
	assert_eq(custom.units[0].platform, FORD)
	assert_eq(custom.objectives.loss[0].callsigns, [custom.units[0].callsign])


func test_invalid_requests_are_refused_without_silently_substituting_a_different_hull() -> void:
	for rows in [true, [null], [_row("unknown")], [_row("usaf_c17a")], [_row("cw90_sturgeon")],
			[_row(OHIO, 2)], [_row(FORD, 2)], [_row(OHIO), _row(OHIO)], [_row(HEALY, 0)],
			[{"platform": OHIO, "count": 0.5}], [{"platform": OHIO, "count": INF}],
			[{"platform": OHIO, "count": "1"}], [{"platform": OHIO}], [{"count": 1}]]:
		var recipe := {"blue_classes": rows}
		assert_true(FleetClasses.problem(recipe) != "", str(rows))
		assert_true(ScenarioWorkshop.generate(recipe).is_empty(), str(rows))


func _find(picker: FleetClassPicker, text: String) -> void:
	picker._search.text = text
	picker._search.text_changed.emit(text)


func test_picker_fill_then_apply_uses_the_new_total_and_cancel_never_edits_the_recipe() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	editor._set_fleet_size(1000)
	var picker := editor._class_picker
	editor._open_classes("blue")
	_find(picker, "Henry M. Jackson")
	assert_eq(picker._shown.size(), 1)
	assert_eq(picker._spec.id, OHIO)
	picker._quantity.value = 8
	picker._fill.pressed.emit()
	picker._apply.pressed.emit()
	assert_eq(editor._recipe.get("blue_classes", []), [_row(OHIO, 20)])
	editor._set_fleet_size(14)
	assert_true(editor._recipe_generate.disabled)
	editor._open_classes("blue")
	assert_true(picker._apply.disabled)
	picker._clear.pressed.emit()
	assert_true(not picker._apply.disabled)
	picker.hide()
	assert_eq(editor._recipe.get("blue_classes", []), [_row(OHIO, 20)])
	editor._change_recipe_era(1)
	assert_true(not editor._recipe.has("blue_classes"))
	editor._open_classes("red")
	_find(picker, "Sturgeon")
	picker._add_one(0)
	picker._apply.pressed.emit()
	assert_eq(editor._recipe.get("red_classes", []), [_row("cw90_sturgeon")])
	editor._change_recipe_era(0)
	assert_true(not editor._recipe.has("red_classes"))
	assert_eq(editor._recipe.get("blue_classes", []), [_row(OHIO, 20)])
	editor._open_classes("blue")
	picker._remove.pressed.emit()
	picker._apply.pressed.emit()
	assert_true(not editor._recipe_generate.disabled)
	assert_true(not editor._recipe.has("blue_classes"))
	editor.free()


func test_editor_reload_restores_the_saved_recipe_without_overwriting_later_chart_edits() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	editor._set_fleet_size(100)
	editor._set_classes("blue", [_row(OHIO, 3), _row(FORD)])
	var recipe := editor._recipe.duplicate(true)
	recipe.merge({"seed": 82, "region": 1, "formation": "wedge", "coastlines": true, "sea_state": 4,
		"opening_separation_nm": ScenarioWorkshop.WIDE_SEPARATION_NM, "aircraft_per_carrier": 18}, true)
	var doc := ScenarioWorkshop.generate(recipe)
	doc.units[1].callsign = "My edited ship"
	assert_true(editor.load_dict(JSON.parse_string(JSON.stringify(doc))))
	editor._set_fleet_size(14)
	editor._change_recipe_era(1)
	editor._open_recipe()
	assert_true(editor._reload_recipe.visible)
	editor._reload_recipe.pressed.emit()
	assert_eq(editor._recipe, recipe)
	assert_eq(editor.scenario.units[1].callsign, "My edited ship")
	assert_eq(editor._recipe_controls.region.selected, 1)
	assert_eq(editor._recipe_controls.formation.selected, 3)
	assert_eq(editor._recipe_controls.distance.selected, 2)
	assert_true(editor._recipe_controls.coastlines.button_pressed)
	assert_eq(editor._recipe_counts.blue_ships.value, 46.0)
	assert_eq(editor._recipe_controls.seed.value, 82.0)
	assert_eq(editor._recipe_controls.aircraft_per_carrier.value, 18.0)
	editor._recipe_popup.hide()
	for broken in [{"year": true}, {"opening_separation_nm": 19}, {"seed": -1}, {"blue_ships": 99999},
			{"region": "west"}, {"sea_state": 9}, {"red_ships": 1, "red_carriers": 2}, {"formation": null}, {"coastlines": 1}, {"red_classes": [_row(OHIO, 4000)]}]:
		editor.scenario.recipe = recipe.merged(broken, true)
		assert_true(editor._saved_recipe().is_empty(), str(broken))
		editor._restore_recipe()
		assert_eq(editor._recipe, recipe)
	editor.free()

extends "res://tests/command_case.gd"
## A named view has neither a platform reference nor an order attached to it.

const HOME := {"center": Vector2(-5.5, 22), "ppn": 14.0}
const GATE := {"center": Vector2(3, -7), "ppn": 27.0}


func _watch() -> Main:
	var main := _open("northern_passage.json")
	_window(main)
	main.map.restore_chart_view(HOME)
	main.map.grab_focus()
	return main


func test_chart_jump_works_in_both_layouts_without_disturbing_the_pencil_or_home_group() -> void:
	var main := _watch()
	var chart := main.map
	var views := main.regional.views
	var units := chart._own_units()
	var hook := [units[1], units[0]]
	chart.select_units(hook)
	views.put("C", "Gate", GATE)
	views.put("A", "Pilot", HOME)
	var orders := []
	chart.move_order_requested.connect(func(p: Vector2, _append: bool) -> void: orders.append(p))
	for classic in [false, true]:
		main.set_classic_keys(classic, false)
		chart.set_move_mode(true)
		_key(main, KEY_Z)
		assert_eq(chart.chart_view(), GATE, "skip an unused slot")
		_key(main, KEY_BRACKETLEFT)
		assert_eq(chart.chart_view(), HOME)
		_key(main, KEY_BRACKETRIGHT)
		assert_eq(chart.chart_view(), GATE)
		_key(main, KEY_Z)
		assert_eq(chart.chart_view(), HOME, "cycle around")
		assert_eq(chart.selected, hook)
		assert_eq(chart.interaction_mode, TacticalMap.InteractionMode.MOVE)
		assert_true(orders.is_empty())
		chart.cancel_interaction_mode()
	_close(main)


func test_slot_preview_and_click_use_the_regional_projection_even_while_paused() -> void:
	var main := _watch()
	var pane := main.regional
	var views := pane.views
	views.put("D", "Bridge", GATE)
	_settle(main)
	var key: Button = views._keys.D
	assert_true(key.is_visible_in_tree() and pane.get_global_rect().encloses(key.get_global_rect()))
	var motion := InputEventMouseMotion.new()
	motion.position = key.get_global_rect().get_center()
	main.get_viewport().push_input(motion)
	pane._process(0.0)
	assert_eq(views.hover, "D")
	assert_true(pane._caption.visible and pane._caption.text.contains("Bridge"))
	assert_true(pane._saved_box.get_center().distance_to(pane.world_to_regional(GATE.center)) < 0.01)
	assert_eq(main.map.chart_view(), HOME, "preview must not move the chart")
	_click(main, motion.position)
	pane._process(0.0)
	assert_eq(main.map.chart_view(), GATE)
	assert_true(key.button_pressed)
	assert_true(pane._saved_box.size.distance_to(pane.view_rect().size) < 0.01)
	assert_true(not pane.drag_pending())
	_close(main)


func test_saved_view_ends_follow_and_returns_from_observer_without_an_extra_history_step() -> void:
	var main := _watch()
	var chart := main.map
	chart.select_units([chart._own_units()[0]])
	chart.set_follow_selection(true)
	main.regional.views.put("B", "Line", GATE)
	main._toggle_world_full()
	chart.reveal_on_return = true
	_key(main, KEY_Z)
	chart.finish_reveal()
	assert_true(not (main._world_full or chart.follow_selection or chart.reveal_on_return))
	assert_eq(chart.chart_view(), GATE)
	assert_eq(chart._earlier_views, [HOME])
	main._run_cds_action({"kind": "recall_view", "slot": "B"})
	assert_eq(chart._earlier_views, [HOME], "recalling the active slot must not create history")
	_close(main)


func test_view_editor_pauses_the_running_clock_and_renaming_keeps_the_original_position() -> void:
	var main := _watch()
	SimClock.set_paused(false)
	_key(main, KEY_Z, true)
	var edit := main._view_editor
	assert_true(edit.visible and main._has_visible_modal() and SimClock.paused)
	assert_true(edit.get_ok_button().disabled)
	edit._name.text = "  North quay  "
	edit.confirmed.emit()
	edit.hide()
	var views := main.regional.views
	assert_eq(views.saved.A.label, "North quay")
	assert_true(not SimClock.paused, "restore the watch")
	SimClock.set_paused(true)
	main.map.restore_chart_view(GATE)
	main._run_cds_action({"kind": "edit_view", "slot": "A"})
	assert_eq(edit._name.text, "North quay")
	edit._name.text = "Pier"
	edit.confirmed.emit()
	edit.hide()
	assert_eq(views.saved.A, HOME.merged({"label": "Pier"}))
	assert_eq(main.map.chart_view(), GATE)
	assert_true(SimClock.paused, "keep a paused watch paused")
	main._edit_view("A")
	edit.custom_action.emit(&"remove")
	assert_true(views.saved.is_empty() and not views.visible and not edit.visible)
	_close(main)


func test_choosing_a_slot_after_typing_keeps_the_players_title() -> void:
	var main := _watch()
	var views := main.regional.views
	views.put("C", "Old berth", GATE)
	main._edit_view("")
	var edit := main._view_editor
	edit._name.text = "New berth"
	edit._name.text_changed.emit(edit._name.text)
	edit._picker.select(2)
	edit._picker.item_selected.emit(2)
	assert_eq(edit._name.text, "New berth")
	assert_eq(edit.ok_button_text, "Replace view")
	edit.hide()
	main._edit_view("C")
	assert_eq(edit._name.text, "Old berth", "a cancelled title stays discarded")
	edit.hide()
	_close(main)


func test_full_row_requires_a_deliberate_slot_choice_before_replacement() -> void:
	var main := _watch()
	var views := main.regional.views
	for letter: String in ChartViews.LETTERS:
		views.put(letter, "Original " + letter, GATE)
	main._edit_view("")
	var edit := main._view_editor
	assert_true(edit.get_ok_button().disabled)
	assert_eq(edit._picker.selected, -1)
	edit.confirmed.emit()
	assert_eq(views.saved.A.center, GATE.center)
	edit._picker.select(1)
	edit._picker.item_selected.emit(1)
	assert_eq(edit.ok_button_text, "Replace view")
	edit.confirmed.emit()
	edit.hide()
	assert_eq(views.saved.B, HOME.merged({"label": "Original B"}))
	assert_eq(views.saved.A.center, GATE.center)
	assert_eq(views.next_slot(main.map), "C")
	main._recall_view("C")
	assert_eq(views.next_slot(main.map), "B", "identical views do not trap the keyboard")
	_close(main)


func test_real_save_keeps_labels_and_scale_and_legacy_or_damaged_views_reset_cleanly() -> void:
	var main := _watch()
	var pane := main.regional
	var exact := {"center": Vector2(-126.4781234, 50.364456), "ppn": 3.879102351547}
	main.map.restore_chart_view(exact)
	pane.views.put("B", "Rørvik", exact)
	var snapshot := main._capture_presentation()
	pane.views.remove("B")
	assert_eq(snapshot.saved_views.B.label, "Rørvik")
	main._restore_presentation(snapshot)
	assert_eq(main.save_engagement("named", "manual", "Named view"), "")
	pane.views.remove("B")
	assert_eq(main.load_engagement(SaveGame.slot_path("named")), "")
	assert_eq(pane.views.saved.B, exact.merged({"label": "Rørvik"}))
	assert_eq(main.map.chart_view(), exact)
	assert_true(main.map.ppn == exact.ppn and pane.views.saved.B.ppn == exact.ppn, "save exact zoom even between steps")
	snapshot.erase("saved_views")
	main._restore_presentation(snapshot)
	assert_true(pane.views.saved.is_empty() and not pane.views.visible)
	var damaged := {"A": {"label": 3}, "B": GATE.merged({"label": "Sea\ntrial"}), "C": {"label": "Broken", "center": Vector2.INF, "ppn": 1}, "D": {"label": "X", "center": Vector2.ONE, "ppn": -1}, "E": HOME}
	pane.views.restore(damaged)
	assert_eq(pane.views.saved, {"B": GATE.merged({"label": "Sea trial"})})
	main.start_scenario(SCENARIOS + "gulf_01_hormuz.json")
	assert_true(pane.views.saved.is_empty() and not pane.views.visible)
	_close(main)

extends "res://tests/command_case.gd"
## A ship and its helicopter share a symbol at pickup. A live watch can
## finish before the commander chooses between them.


func test_chart_popups_yield_to_the_next_screen_and_release_their_commands() -> void:
	var main := _open("carrier_qualification.json")
	var menus := main._cds_menus
	var point := Vector2(160, 165)
	main.map.select_units([])
	main._on_map_context(point, {"kind": "water"})
	var first := menus._root
	assert_true(first != null and menus.is_open() and main.map.menu_open)
	main._on_map_context(point, {"kind": "water"})
	var second := menus._root
	assert_true(not first.visible and menus.is_open() and main.map.menu_open)
	assert_true(not menus._actions.is_empty())
	main._begin_modal_pause()
	assert_true(not second.visible and not menus.is_open() and not main.map.menu_open)
	assert_true(menus._actions.is_empty())
	# A queued event from the previous window cannot give an order.
	var choices := []
	menus.action_chosen.connect(func(a: Dictionary) -> void: choices.append(a))
	for i in second.item_count:
		second.id_pressed.emit(second.get_item_id(i))
	assert_true(choices.is_empty())
	_close(main)

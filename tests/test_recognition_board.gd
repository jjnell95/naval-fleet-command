extends TestCase


func _library() -> PlatformLibrary:
	var lib := PlatformLibrary.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(lib)
	return lib


func _pair(lib: PlatformLibrary, id: String, other_id: String) -> void:
	lib.inspect(id)
	lib._compare.pressed.emit()
	lib.inspect(other_id)


func _mpp(view: ModelStage, length_m: float) -> float:
	return view._camera.size * length_m / view._model_bounds.size.x / view.size.y


func test_pinning_does_not_create_a_second_model_until_a_different_class_is_shown() -> void:
	var lib := _library()
	var board := lib._board
	lib.inspect("usn_sub_ohio")
	assert_true(board.reference == null)
	lib._compare.pressed.emit()
	assert_eq(board.pinned, DataDB.platform("usn_sub_ohio"))
	assert_true(board.reference._model == null)
	lib.inspect("usn_sub_los_angeles")
	assert_eq(board.reference._id, "usn_sub_ohio")
	assert_eq(board.stage._id, "usn_sub_los_angeles")
	assert_true(board._pair.vertical and board._same.visible)
	assert_true(not lib._belt.visible and not lib._title.visible)
	lib._filter("zzz-no-class")
	assert_eq(board.reference._id, "usn_sub_ohio")
	assert_true(board.stage._model == null and not board._active.visible)
	assert_true(board._held.visible and not lib._compare.disabled)
	lib.inspect("usn_sub_ohio")
	assert_true(board.reference._model == null and board._active.visible)
	assert_true(not board._held.visible and not board._same.visible)
	lib._compare.pressed.emit()
	assert_true(board.pinned == null and not board._lead.visible)
	assert_true(lib._belt.visible and lib._title.visible and not board._active.ruler.visible)
	lib.free()


func test_class_lengths_set_both_scale_bars_at_different_sizes_and_angles() -> void:
	var lib := _library()
	_pair(lib, "usn_sub_ohio", "usn_sub_los_angeles")
	var board := lib._board
	var large := board.reference
	var small := board.stage
	for dims in [Vector2(680, 180), Vector2(352, 262), Vector2(904, 287)]:
		large.size = dims
		small.size = dims - Vector2(6, 4)
		for view in ["profile", "plan", "front", "three_quarter"]:
			small.set_view(view)
			assert_true(small._camera.global_basis.is_equal_approx(large._camera.global_basis))
			assert_near(_mpp(large, 170), _mpp(small, 110))
			assert_near(board._held.ruler.metres / board._held.ruler.pixels, _mpp(large, 170))
			assert_near(board._active.ruler.metres / board._active.ruler.pixels, _mpp(small, 110))
		small.set_view("profile")
		board._same.button_pressed = false
		assert_true(_mpp(small, 110) < _mpp(large, 170))
		board._same.button_pressed = true
		assert_near(_mpp(large, 170), _mpp(small, 110))
	lib.free()


func test_kamov_variants_use_their_spread_rotors_for_a_consistent_scale() -> void:
	var lib := _library()
	_pair(lib, "cw90_ka27", "rfn_helo_ka27")
	var board := lib._board
	board.reference.size = Vector2(460, 248)
	board.stage.size = Vector2(460, 248)
	for view in ["plan", "profile", "front"]:
		board.stage.set_view(view)
		assert_near(_mpp(board.stage, 15.8), _mpp(board.reference, 15.8), .0001, view)
		assert_near(board.stage._model_bounds.size.x / board.stage._camera.size,
				board.reference._model_bounds.size.x / board.reference._camera.size, .001, view)
	lib.inspect("rfn_aew_ka31")
	assert_near(_mpp(board.stage, 15.9), _mpp(board.reference, 15.8), .0001)
	lib.free()


func test_plate_layout_matches_the_preset_and_stays_put_during_a_turn() -> void:
	var lib := _library()
	_pair(lib, "usn_uav_mq25", "usn_uav_mq4c")
	for preset: String in ["profile", "plan", "front", "three_quarter"]:
		lib._stage.set_view(preset)
		var stacked: bool = preset in ["profile", "front"]
		assert_eq(lib._board._pair.vertical, stacked, preset)
		lib._stage._yaw += 0.7
		lib._stage._camera_pose()
		assert_eq(lib._board._pair.vertical, stacked, "drag from " + preset)
	lib.free()
	lib = _library()
	_pair(lib, "usn_sub_ohio", "usn_cvn_ford")
	lib._stage.set_view("front")
	assert_true(not lib._board._pair.vertical)
	lib._stage.set_view("profile")
	assert_true(lib._board._pair.vertical)
	lib.free()


func test_switching_between_aircraft_and_ships_keeps_a_shared_view_and_recovers_the_dossier() -> void:
	var lib := _library()
	_pair(lib, "usaf_fighter_f35a", "usn_fighter_f35c")
	var board := lib._board
	assert_true(not board._pair.vertical)
	assert_true(lib._detail.text.contains("F-35A") and lib._detail.text.contains("F-35C"))
	lib._stage.set_view("front")
	lib.inspect("usn_cvn_ford")
	assert_true(board._pair.vertical)
	assert_true(board.reference._camera.global_basis.z.is_equal_approx(Vector3.RIGHT))
	lib._compare.pressed.emit()
	assert_eq(lib._title.text, "CVN FORD")
	assert_true(lib._loadout.get_child_count() > 0 and lib._belt.visible)
	assert_true(not lib._detail.text.contains("F-35A Lightning II"))
	assert_near(lib._stage._camera.size, lib._stage._fit_span)
	lib.free()


func test_an_unknown_or_shared_report_cannot_inherit_a_pinned_identification() -> void:
	var lib := _library()
	for known in [false, true]:
		_pair(lib, "usaf_fighter_f35a", "usn_fighter_f35c")
		var track := Track.new()
		track.known_class = "F-35B"
		track.classification = Track.Classification.CLASS_KNOWN if known else Track.Classification.UNKNOWN
		lib.inspect_track(track, "usn_cvn_ford")
		assert_true(lib._board.pinned == null and lib._board.reference._model == null)
		assert_true(lib._stage._model == null and lib._compare.disabled)
		assert_true(lib._list.get_selected_items().is_empty())
		if known:
			var operators := PackedStringArray()
			for choice: PlatformSpec in lib._specs:
				operators.append(choice.id)
			operators.sort()
			assert_eq(operators, PackedStringArray(["jasdf_fighter_f35b", "rn_fighter_f35b", "usmc_fighter_f35b"]))
		else:
			assert_eq(lib._title.text, "CLASS UNREPORTED")
	lib.free()


func test_ordnance_and_closing_end_the_comparison_and_release_the_model() -> void:
	var lib := _library()
	_pair(lib, "usn_sub_ohio", "usn_sub_los_angeles")
	var board := lib._board
	lib.inspect("aim120_family", true)
	assert_true(not lib._compare.visible and board.pinned == null)
	assert_true(board.reference._model == null and board.reference._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	_pair(lib, "usn_sub_ohio", "usn_sub_los_angeles")
	lib.hide()
	assert_true(board.pinned == null and board.reference._model == null)
	assert_eq(lib._stage._viewport.render_target_update_mode, SubViewport.UPDATE_DISABLED)
	lib.free()

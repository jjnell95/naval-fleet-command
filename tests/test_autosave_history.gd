extends TestCase
## Exercise real files in an isolated directory, including interrupted and
## damaged saves left alongside normal quicksaves and named player files.

func _with_slots(check: Callable) -> void:
	var previous := SaveGame.root_override
	var scratch := "user://test-history-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	SaveGame.root_override = scratch
	for serial in range(1, SaveGame.AUTOSAVE_KEEP + 1):
		_write("autosave-%d" % serial, "auto", serial)
	check.call()
	for file in DirAccess.get_files_at(scratch):
		DirAccess.remove_absolute(scratch.path_join(file))
	DirAccess.remove_absolute(scratch)
	SaveGame.root_override = previous


func _write(slot: String, kind: String, serial: int) -> void:
	var header := {"label": slot, "kind": kind, "serial": serial}
	assert_eq(SaveGame.write(SaveGame.slot_path(slot), header, {"simulation": {"time": serial}}), "")


func test_rotation_preserves_a_failed_generation_and_counts_only_readable_autosaves() -> void:
	_with_slots(func() -> void:
		var damaged := SaveGame.slot_path("autosave-6")
		var file := FileAccess.open(damaged, FileAccess.WRITE)
		file.store_string("interrupted")
		file.close()
		assert_eq(SaveGame.next_autosave_slot(), "autosave-7")
		var job := SaveGame.begin_autosave({"serial": 7, "kind": "auto"}, {"simulation": {"time": 7}})
		assert_eq(job.finish(), "")
		assert_eq(FileAccess.get_file_as_bytes(damaged), "interrupted".to_utf8_buffer())
		assert_eq(SaveGame.list_saves().size(), SaveGame.AUTOSAVE_KEEP)
		assert_true(not FileAccess.file_exists(SaveGame.slot_path("autosave-1")))
		assert_true(FileAccess.file_exists(SaveGame.slot_path("autosave-2")))
		assert_true(FileAccess.file_exists(SaveGame.slot_path("autosave-7"))))


func test_manual_saves_and_renamed_backups_do_not_compete_with_the_five_recovery_slots() -> void:
	_with_slots(func() -> void:
		var keep := ["autosave-weekend", "autosave-007", "autosave-9", "quicksave", "save-123"]
		for name: String in keep:
			_write(name, "auto" if name == "autosave-007" else "manual", 99)
		SaveGame.prune_autosaves()
		assert_eq(SaveGame.next_autosave_slot(), "autosave-10")
		assert_eq(SaveGame.list_saves().size(), SaveGame.AUTOSAVE_KEEP + keep.size())
		for name: String in keep:
			assert_true(FileAccess.file_exists(SaveGame.slot_path(name)), "kept " + name)
		assert_true(FileAccess.file_exists(SaveGame.slot_path("autosave-1"))))


func test_an_interrupted_replacement_counts_once_in_legacy_auto_history() -> void:
	_with_slots(func() -> void:
		var latest := SaveGame.slot_path("autosave-5")
		assert_eq(DirAccess.rename_absolute(latest, latest + SaveGame.PREVIOUS), OK)
		var older := SaveGame.slot_path("autosave-4")
		assert_eq(DirAccess.copy_absolute(older, older + SaveGame.PREVIOUS), OK)
		assert_eq(SaveGame.next_autosave_slot(), "autosave-6")
		assert_eq(SaveGame.list_saves().size(), SaveGame.AUTOSAVE_KEEP)
		assert_eq(SaveGame.write(SaveGame.slot_path("autosave-6"), {"serial": 6}, {"simulation": {}}), "")
		SaveGame.prune_autosaves()
		assert_eq(SaveGame.list_saves().size(), SaveGame.AUTOSAVE_KEEP)
		assert_true(not FileAccess.file_exists(SaveGame.slot_path("autosave-1")))
		assert_eq(SaveGame.read_header(latest)["serial"], 5))


func test_rejected_encoding_never_replaces_a_quicksave_or_rotates_any_autosave() -> void:
	_with_slots(func() -> void:
		_write(SaveGame.QUICKSAVE, "quick", 12)
		var quick := SaveGame.slot_path(SaveGame.QUICKSAVE)
		var original := FileAccess.get_file_as_bytes(quick)
		for bad: Dictionary in [{}, {"simulation": null}]:
			var error := SaveGame.write(quick, {"label": "Too late"}, bad)
			assert_true(not error.is_empty(), "report an incomplete capture")
			assert_true(original == FileAccess.get_file_as_bytes(quick), "retain the previous quicksave")
		var threaded := SaveGame.use_worker
		for worker: bool in [false, true]:
			SaveGame.use_worker = worker
			var job := SaveGame.begin_autosave({"kind": "auto"}, {})
			assert_true(not job.finish().is_empty(), "report failed autosave encoding")
			assert_eq(SaveGame.next_autosave_slot(), "autosave-6")
			assert_true(FileAccess.file_exists(SaveGame.slot_path("autosave-1")))
		SaveGame.use_worker = threaded)


func test_pending_autosaves_preserve_the_header_and_presentation_as_captured() -> void:
	_with_slots(func() -> void:
		var threaded := SaveGame.use_worker
		for worker: bool in [false, true]:
			SaveGame.use_worker = worker
			var header := {"kind": "auto", "label": "Then"}
			var screen := {"journal": [{"text": "Saved report"}]}
			var payload := {"simulation": {"time": 7}, "presentation": screen}
			var job := SaveGame.begin_autosave(header, payload)
			header["label"] = "Later"
			screen.journal[0].text = "Next report"
			assert_eq(job.finish(), "")
			var saved := SaveGame.read(job.path)
			assert_eq(saved.header.label, "Then")
			assert_eq(saved.payload.presentation.journal[0].text, "Saved report")
		SaveGame.use_worker = threaded)


func test_both_directions_share_the_uncompressed_size_limit() -> void:
	assert_true(not SaveGame.EngagementFile.valid_size(0))
	assert_true(SaveGame.EngagementFile.valid_size(1))
	assert_true(SaveGame.EngagementFile.valid_size(SaveGame.EngagementFile.MAX_ENGAGEMENT_BYTES))
	assert_true(not SaveGame.EngagementFile.valid_size(SaveGame.EngagementFile.MAX_ENGAGEMENT_BYTES + 1))


func _large_slot() -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = 172
	var history := PackedByteArray()
	history.resize(SaveGame.EngagementFile.BLOCK_BYTES * 2 + 64)
	for i in range(0, history.size(), 4):
		history.encode_u32(i, rng.randi())
	var path := SaveGame.slot_path("a-first")
	var header := {"label": "Several blocks", "serial": 21, "kind": "manual"}
	assert_eq(SaveGame.write(path, header, {"simulation": {"history": history}}), "")
	assert_true(FileAccess.get_size(path) > SaveGame.EngagementFile.BLOCK_BYTES * 2)
	return path


func test_listing_checks_every_block_before_a_header_can_reach_the_player() -> void:
	_with_slots(func() -> void:
		var path := _large_slot()
		var listing := SaveGame.Listing.new()
		for chunk in 2:
			assert_true(not listing.step(0), "one block per call")
			assert_eq(listing.checked, 0)
			assert_true(listing.headers.is_empty(), "no unchecked header")
		assert_true(listing.step(-1))
		assert_eq(listing.headers[0].path, path)
		assert_eq(listing.headers, SaveGame.list_saves())
		assert_true(SaveGame.read(path).error.is_empty())
		# The last byte is past the first two blocks. Both readers must
		# refuse the file even though its header remains intact.
		var file := FileAccess.open(path, FileAccess.READ_WRITE)
		file.seek_end(-1)
		var byte := file.get_8()
		file.seek_end(-1)
		file.store_8(byte ^ 1)
		file.close()
		assert_true(SaveGame.read_header(path).is_empty())
		assert_true(not SaveGame.read(path).error.is_empty())
		assert_eq(SaveGame.list_saves().size(), SaveGame.AUTOSAVE_KEEP))


func test_closing_and_refreshing_an_unfinished_list_cannot_leave_stale_actions() -> void:
	_with_slots(func() -> void:
		var path := _large_slot()
		var dialog := SavedEngagements.new()
		(Engine.get_main_loop() as SceneTree).root.add_child(dialog)
		dialog.open(false)
		assert_true(dialog.is_processing() and dialog._save.disabled)
		assert_true(dialog._load.disabled and dialog._delete.disabled)
		assert_true(dialog._selected().is_empty())
		assert_true(dialog._detail.text.contains("Checking"))
		dialog.hide()
		assert_true(not dialog.is_processing() and dialog._listing == null)
		dialog.open(true)
		assert_true(not dialog._save.disabled)
		# A new SAVE NOW action replaces a partly read list.
		_write("save-22", "manual", 22)
		dialog.refresh()
		dialog.show_message("Saved.", true)
		for frame in 20:
			if not dialog.is_processing():
				break
			dialog._process(0.0)
		assert_true(not dialog.is_processing())
		assert_eq(dialog._list.get_root().get_child_count(), SaveGame.AUTOSAVE_KEEP + 2)
		assert_eq(dialog._selected().get("slot"), "save-22")
		assert_true(not dialog._load.disabled and not dialog._delete.disabled)
		assert_eq(dialog._detail.text, "Saved.")
		dialog._list.get_root().get_child(1).select(0)
		assert_eq(dialog._selected().get("path"), path)
		assert_true(not dialog._detail.has_theme_color_override("font_color"))
		dialog.refresh()
		assert_true(dialog._selected().is_empty() and dialog._load.disabled)
		dialog.hide()
		dialog.free())


func test_list_opened_during_an_autosave_waits_for_the_new_history() -> void:
	_with_slots(func() -> void:
		var was := SaveGame.use_worker
		SaveGame.use_worker = false
		var job := SaveGame.begin_autosave({"kind": "auto", "serial": 6}, {"simulation": {}})
		var dialog := SavedEngagements.new()
		(Engine.get_main_loop() as SceneTree).root.add_child(dialog)
		dialog.open(true)
		for i in 10:
			if dialog.is_processing():
				dialog._process(0.0)
		assert_true(dialog._load.disabled and dialog._delete.disabled)
		assert_true(not job.done, "the dialog did not block for a pending writer")
		assert_eq(job.finish(), "")
		for i in 10:
			if dialog.is_processing():
				dialog._process(0.0)
		assert_true(not dialog.is_processing())
		assert_eq(dialog._selected().get("slot"), "autosave-6")
		assert_eq(dialog._list.get_root().get_child_count(), SaveGame.AUTOSAVE_KEEP)
		dialog.free()
		SaveGame.use_worker = was)


func test_bad_header_numbers_cannot_displace_a_readable_save_or_break_the_list() -> void:
	_with_slots(func() -> void:
		var path := SaveGame.slot_path("autosave-1")
		var bytes := FileAccess.get_file_as_bytes(path)
		for bad: Dictionary in [{"serial": []}, {"created_unix": INF}, {"serial": NAN}]:
			var error := SaveGame.write(path, bad, {"simulation": {}})
			assert_true(not error.is_empty(), "reject a malformed header before writing")
			assert_true(bytes == FileAccess.get_file_as_bytes(path))
		# A foreign file can have a good checksum and still contain an
		# unusable header. Build one without going through the writer.
		var body := StreamPeerBuffer.new()
		var bad_header := var_to_bytes({"serial": []})
		body.put_u32(bad_header.size())
		body.put_data(bad_header)
		var raw := var_to_bytes({"simulation": {}})
		var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
		body.put_u32(raw.size())
		body.put_u32(packed.size())
		body.put_data(packed)
		var odd := SaveGame.slot_path("broken")
		assert_eq(SaveGame.EngagementFile.store_file(odd, body.data_array), "")
		assert_true(SaveGame.read_header(odd).is_empty())
		assert_true(not SaveGame.read(odd).error.is_empty()))


func test_delete_confirmation_follows_the_visible_generation_during_recovery() -> void:
	_with_slots(func() -> void:
		var path := SaveGame.slot_path("quicksave")
		_write("quicksave", "quick", 10)
		assert_eq(DirAccess.rename_absolute(path, path + SaveGame.PREVIOUS), OK)
		var recovery := SaveGame.list_saves()[0]
		assert_eq(recovery["path"], path)
		# A new file published while the older version is on screen
		# must not be removed by a confirmation for its predecessor.
		_write("quicksave", "quick", 11)
		assert_true(SaveGame.remove(path, recovery["generation"]).contains("changed"))
		assert_eq(SaveGame.read_header(path)["serial"], 11)
		var current := SaveGame.list_saves()[0]
		assert_eq(DirAccess.copy_absolute(path, path + SaveGame.PREVIOUS), OK)
		assert_eq(SaveGame.remove(path, current["generation"]), "")
		assert_true(not FileAccess.file_exists(path))
		assert_true(not FileAccess.file_exists(path + SaveGame.PREVIOUS)))

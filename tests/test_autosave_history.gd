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
	assert_true(not SaveGame._valid_size(0))
	assert_true(SaveGame._valid_size(1))
	assert_true(SaveGame._valid_size(SaveGame.MAX_ENGAGEMENT_BYTES))
	assert_true(not SaveGame._valid_size(SaveGame.MAX_ENGAGEMENT_BYTES + 1))

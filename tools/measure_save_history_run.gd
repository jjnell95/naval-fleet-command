extends RefCounted
## Headless save history benchmark. Use a game-like binary payload that cannot
## collapse into a few bytes and a private directory outside the player's library.
const SAMPLES := 9
const FILES := 70
const MAX_STEPS := 5000


func run() -> int:
	var before := SaveGame.root_override
	var scratch := "user://history-bench-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	SaveGame.root_override = scratch
	var rc := _measure()
	SaveGame.root_override = before
	if DirAccess.dir_exists_absolute(scratch):
		for file in DirAccess.get_files_at(scratch):
			DirAccess.remove_absolute(scratch.path_join(file))
		DirAccess.remove_absolute(scratch)
	return rc


func _measure() -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = 149
	var bytes := PackedByteArray()
	bytes.resize(512 * 1024)
	for at in range(0, bytes.size(), 4):
		bytes.encode_u32(at, rng.randi())
	var payload := {"simulation": {"history": bytes}}
	var serial := 0
	for i in FILES:
		var automatic := i < SaveGame.AUTOSAVE_KEEP
		serial += 1
		var slot := "autosave-%d" % serial if automatic else "save-%d" % serial
		var header := {"serial": serial, "kind": "auto" if automatic else "manual"}
		var error := SaveGame.write(SaveGame.slot_path(slot), header, payload)
		if error != "":
			printerr(error)
			return 1
	var dialog := SavedEngagements.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(dialog)
	var synchronous := []
	var opening := []
	var steps := []
	var rotations := []
	var costs := []
	var ok := true
	for sample in range(-2, SAMPLES):
		serial += 1
		var start := Time.get_ticks_usec()
		var job := SaveGame.begin_autosave({"serial": serial, "kind": "auto"}, payload)
		var error := job.finish()
		var rotate := Time.get_ticks_usec() - start
		start = Time.get_ticks_usec()
		var all := SaveGame.list_saves()
		var sync := Time.get_ticks_usec() - start
		start = Time.get_ticks_usec()
		dialog.open(true)
		var initial := Time.get_ticks_usec() - start
		var frames := 0
		while dialog.is_processing() and frames < MAX_STEPS:
			start = Time.get_ticks_usec()
			dialog._process(0.0)
			var spent := Time.get_ticks_usec() - start
			frames += 1
			if sample >= 0:
				costs.append(spent)
		if error != "" or all.size() != FILES or dialog.is_processing() \
				or dialog._list.get_root().get_child_count() != FILES \
				or dialog._selected() != all[0] or all[0].serial != serial:
			ok = false
			break
		dialog.hide()
		if sample >= 0:
			rotations.append(rotate)
			synchronous.append(sync)
			opening.append(initial)
			steps.append(frames)
	dialog.free()
	if not ok:
		printerr("Unexpected slot count, selection or write result")
		return 1
	print(JSON.stringify({
		"files": FILES, "bytes_per_payload": bytes.size(), "samples": SAMPLES,
		"write_and_prune_us": _summary(rotations),
		"synchronous_list_us": _summary(synchronous),
		"dialog_open_us": _summary(opening),
		"later_checks_us": _summary(costs),
		"steps_to_finish": _summary(steps),
	}))
	return 0


static func _summary(values: Array) -> Dictionary:
	values.sort()
	return {"median": values[values.size() >> 1], "p95": values[int(values.size() * 0.95)], "max": values.back()}

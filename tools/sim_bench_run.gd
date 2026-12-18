extends RefCounted
## See tools/sim_bench.gd for the flags and what the numbers mean.

const TICK := 0.25

var _args := {}


func run(tree: SceneTree) -> int:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			_args[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1) if a.contains("=") else "1"
	Debug.log_events = false
	SimClock.set_paused(true)
	var scenario := str(_args.get("scenario", "res://data/scenarios/pacific_02_taiwan_strait.json"))
	if _args.has("fleet"):
		scenario = _write_fleet(int(_args["fleet"]))
		if scenario == "":
			return 1
	var seed_value := int(_args.get("seed", "31"))
	var from := float(_args.get("from", "0"))
	var span := float(_args.get("span", "600"))
	var every := float(_args.get("every", "60"))
	var digests := not _args.has("no-digest")
	var trace := _args.has("trace-steps")
	var sim: Simulation
	if from > 0.0:
		var save := "res://work/bench/%s-s%d-t%d.nfcsave" % [scenario.get_file().get_basename(), seed_value, int(from)]
		if _args.has("fresh") or not FileAccess.file_exists(save):
			var why := _build_save(tree, scenario, seed_value, from, save)
			if why != "":
				print("[bench] FAIL " + why)
				return 1
		sim = _restore(tree, scenario, seed_value, save)
	else:
		sim = _start(tree, scenario, seed_value)
	if sim == null:
		return 1
	print("[bench] %s seed %d from %.0f s, %.0f s stepped; %d units" % [scenario.get_file(), seed_value, SimClock.sim_time, span, sim.unit_manager.units.size()])
	if digests:
		print("[bench] digest t=%.2f %s" % [SimClock.sim_time, _digest(sim)])
	var stop := SimClock.sim_time + span
	var next_digest := SimClock.sim_time + every
	var ticks := PackedFloat64Array()
	var totals := {}
	var maxes := {}
	Debug.profiling = true
	while SimClock.sim_time < stop - TICK * 0.5:
		Debug.timings.clear()
		var at := Time.get_ticks_usec()
		SimClock.advance(TICK)
		var elapsed := Time.get_ticks_usec() - at
		ticks.append(float(elapsed) / 1000.0)
		if trace:
			# A path's maximum need not coincide with the slowest step.
			# Keep each measurement together, outside the timed section.
			print("[bench] step ", JSON.stringify({"time_s": SimClock.sim_time,
				"elapsed_us": elapsed, "paths_us": Debug.timings}))
		for k: String in Debug.timings:
			totals[k] = float(totals.get(k, 0.0)) + float(Debug.timings[k]) / 1000.0
			maxes[k] = maxf(float(maxes.get(k, 0.0)), float(Debug.timings[k]) / 1000.0)
		if digests and SimClock.sim_time >= next_digest - TICK * 0.5:
			next_digest += every
			Debug.profiling = false
			print("[bench] digest t=%.2f %s" % [SimClock.sim_time, _digest(sim)])
			Debug.profiling = true
	Debug.profiling = false
	Debug.timings.clear()
	var sorted := ticks.duplicate()
	sorted.sort()
	var n := sorted.size()
	var total := 0.0
	for t in ticks:
		total += t
	print("[bench] %d ticks: mean %.3f ms  median %.3f ms  p95 %.3f ms  p99 %.3f ms  max %.3f ms  (%.1fx real time)" % [n, total / maxf(n, 1), sorted[n / 2], sorted[mini(int(n * 0.95), n - 1)], sorted[mini(int(n * 0.99), n - 1)], sorted[n - 1], span * 1000.0 / maxf(total, 0.001)])
	var keys := totals.keys()
	keys.sort()
	for k: String in keys:
		if _args.has("path-max"):
			print("[bench]   %-28s %8.3f ms per tick  max %8.3f" % [k, float(totals[k]) / maxf(n, 1), float(maxes[k])])
		else:
			print("[bench]   %-16s %8.3f ms per tick" % [k, float(totals[k]) / maxf(n, 1)])
	print("[bench] final units %d, weapons in flight %d, result %d" % [sim.unit_manager.units.size(), sim.weapon_manager.in_flight.size(), sim.mission_manager.result if sim.mission_manager != null and "result" in sim.mission_manager else -1])
	return 0


## The fleet-scale recipe the tests use (tests/test_fleet_scale.gd), at 1000 hulls by default:
## 960 ships and 40 submarines with 16 aircraft on each of 12 carriers, written once under work/bench/.
func _write_fleet(hulls: int) -> String:
	var ships := maxi((hulls - 40) / 2, 0)
	var recipe := {"blue_ships": ships, "red_ships": ships, "blue_subs": 20, "red_subs": 20,
		"blue_carriers": 6, "red_carriers": 6, "aircraft_per_carrier": 16,
		"coastlines": false, "region": 0, "seed": 83}
	var sc := ScenarioWorkshop.generate(recipe)
	if sc.is_empty():
		print("[bench] FAIL the fleet recipe for %d hulls did not generate" % hulls)
		return ""
	var path := "res://work/bench/fleet%d.json" % hulls
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(sc))
	f.close()
	return path


func _start(tree: SceneTree, scenario: String, seed_value: int) -> Simulation:
	var sim := Simulation.new()
	sim.seed_override = seed_value
	tree.root.add_child(sim)
	if not sim.load_scenario(scenario):
		print("[bench] FAIL cannot load " + scenario)
		return null
	sim.ai_plays_player = true
	sim._build_ai()
	return sim


func _build_save(tree: SceneTree, scenario: String, seed_value: int, from: float, save: String) -> String:
	var sim := _start(tree, scenario, seed_value)
	if sim == null:
		return "cannot load " + scenario
	var started := Time.get_ticks_usec()
	while SimClock.sim_time < from - TICK * 0.5:
		SimClock.advance(TICK)
	print("[bench] ran the opening %.0f s in %.1f s wall; saved for reuse" % [from, float(Time.get_ticks_usec() - started) / 1.0e6])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(save.get_base_dir()))
	var why := SaveGame.write(ProjectSettings.globalize_path(save), {"label": "bench", "serial": 1}, {"simulation": sim.capture_snapshot()})
	_free(sim)
	return why


func _restore(tree: SceneTree, scenario: String, seed_value: int, save: String) -> Simulation:
	var sim := Simulation.new()
	sim.seed_override = seed_value
	tree.root.add_child(sim)
	if not sim.load_scenario(scenario):
		print("[bench] FAIL cannot load " + scenario)
		return null
	var file := SaveGame.read(ProjectSettings.globalize_path(save))
	if str(file.get("error", "")) != "":
		print("[bench] FAIL " + str(file["error"]))
		return null
	var why := sim.restore_snapshot(file["payload"]["simulation"])
	if why != "":
		print("[bench] FAIL " + why)
		return null
	return sim


func _free(sim: Simulation) -> void:
	SimClock.set_paused(true)
	SimClock.set_speed_index(0)
	sim.get_parent().remove_child(sim)
	sim.free()


func _digest(sim: Simulation) -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(var_to_bytes(SimSnapshot.capture(sim)))
	return hashing.finish().hex_encode().substr(0, 16)

extends SceneTree
## Print what the catalogue still lacks (tools/catalogue/catalogue_check.gd has the rules).
##
##   godot --headless --path . --script tools/catalogue/check.gd                 # every gap
##   godot --headless --path . --script tools/catalogue/check.gd -- --notes      # and the notes
##   godot --headless --path . --script tools/catalogue/check.gd -- cw90_su27 cw90_r73
##
## With ids it reports on those entries alone (and the rows that belong to no entry), and says
## so when an id is not in the catalogue at all. The exit code is 1 when a gap is printed.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# Loaded here, not preloaded: this script is compiled before the autoloads are registered,
	# and the rules reach scripts that name them.
	var CatalogueCheck: GDScript = load("res://tools/catalogue/catalogue_check.gd")
	var ids: Array = []
	var notes := false
	for arg in OS.get_cmdline_user_args():
		if arg == "--notes":
			notes = true
		elif not arg.begins_with("--"):
			ids.append(arg)
	var result: Dictionary = CatalogueCheck.report()
	var unknown := 0
	for id: String in ids:
		if DataDB.platform(id) == null and DataDB.weapon(id) == null and DataDB.sensor(id) == null:
			print("GAP  %s: not in the catalogue (no platform, weapon or sensor of that id under data/; run python3 tools/scenarios/rebuild_all.py)" % id)
			unknown += 1
	var text: Array[String] = CatalogueCheck.lines(result, ids, notes or not ids.is_empty())
	for line in text:
		print(line)
	var gaps := unknown
	for line in text:
		if line.begins_with("GAP"):
			gaps += 1
	for id: String in ids:
		if not result["gaps"].has(id) and unknown == 0:
			print("ok   %s: nothing missing" % id)
	print("CATALOGUE CHECK: %d platforms, %d weapons, %d sensors, %d gaps%s" % [result["platforms"], result["weapons"], result["sensors"], gaps, "" if ids.is_empty() else " in what was asked"])
	quit(1 if gaps > 0 else 0)

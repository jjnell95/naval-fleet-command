extends SceneTree
## Native command-screen checks; use Xvfb and --resolution, optionally --capture and
## --output-dir=res://work/validation-name to preserve evidence from earlier runs.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var path := "res://tools/flight_school_playtest_run.gd" if OS.get_cmdline_user_args().has("--flight-school-only") else "res://tools/fleet_command_playtest_run.gd"
	if OS.get_cmdline_user_args().has("--storm-watch-only"):
		path = "res://tools/storm_watch_playtest_run.gd"
	if OS.get_cmdline_user_args().has("--battle-plans-only"):
		path = "res://tools/battle_plans_playtest_run.gd"
	var script: GDScript = load(path)
	if script == null or not script.can_instantiate():
		quit(1)
		return
	await script.new().run(self)

extends SceneTree
## One process of tools/air_survivability.py: a fixed duel or a scenario sample flown headless over
## a run of seeds, every guided round at an aircraft logged. See that script and
## tools/air_survivability_run.gd.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# Loaded at run time: the runner names classes that use the autoloads, which are not yet
	# registered when this script is compiled.
	var script: GDScript = load("res://tools/air_survivability_run.gd")
	if script == null or not script.can_instantiate():
		quit(1)
		return
	quit(script.new().run(self))

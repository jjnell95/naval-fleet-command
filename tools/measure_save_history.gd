extends SceneTree
## Headless timings for rotation, listing and opening the dialog. See DEVELOPING.md.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var script: GDScript = load("res://tools/measure_save_history_run.gd")
	if script == null or not script.can_instantiate():
		quit(1)
		return
	quit(script.new().run())

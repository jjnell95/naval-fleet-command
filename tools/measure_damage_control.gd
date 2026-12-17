extends SceneTree
## Time damage control across a large fleet. See DEVELOPING.md.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var script: GDScript = load("res://tools/measure_damage_control_run.gd")
	if script == null or not script.can_instantiate():
		quit(1)
		return
	quit(script.new().run())

extends SceneTree
## Reproducible observer frames for checking the actual runtime models at a given resolution.
func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var script: GDScript = load("res://tools/observer_gallery_run.gd")
	if script == null or not script.can_instantiate():
		quit(1)
		return
	await script.new().run(self)

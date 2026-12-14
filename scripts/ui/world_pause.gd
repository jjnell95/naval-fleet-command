extends RefCounted
## While paused, the HUD and chart can still move every frame. Keep the
## observer's rendered texture until something in the 3D picture changes.
## The first draw can populate a coastline mask or initialise the sky,
## so give a new picture a second draw before reusing it.

var _snapshot: Array = []
var _settling := false


func clear() -> void:
	_snapshot.clear()
	_settling = false


func update(viewport: SubViewport, scene: WorldScene) -> void:
	var active := true
	if scene.paused:
		active = _redraw(viewport, scene)
	elif not _snapshot.is_empty():
		clear()
	var mode := SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	if viewport.render_target_update_mode != mode:
		viewport.render_target_update_mode = mode


func _redraw(viewport: SubViewport, scene: WorldScene) -> bool:
	var cam := scene.camera
	var frame := [
		viewport.size, viewport.msaa_3d, cam.transform, cam.fov, cam.near, cam.far,
		scene.sim_now, scene.origin_nm, scene._focus_key, scene.dive.key,
		scene._weather_key, scene._sun_key, scene.subject_detail, scene._sun.shadow_enabled,
		scene.land.coast_window(), Terrain.generation, Bathymetry.generation,
	]
	# Use the capped list of drawn models, independent of fleet size.
	# Only their visible state enters the snapshot. Retain no Unit or Node.
	for key: String in scene._records:
		var rec: Dictionary = scene._records[key]
		if rec.dying_since >= 0.0:
			clear()
			return true
		var node := rec.root as Node3D
		frame.append_array([key, rec.model_id, node.transform, node.visible, rec.tint, rec.way, rec.lamps_on])
	var deck := scene._flight_deck
	for parked: Dictionary in deck.parked.values():
		var plane := parked.node as Node3D
		frame.append(plane.get_instance_id())
		frame.append(plane.transform)
	if _snapshot != frame:
		_snapshot = frame
		_settling = true
		return true
	if _settling:
		_settling = false
		return true
	return false

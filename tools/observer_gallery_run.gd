extends RefCounted
## No studio stage or camera-only art. The same chart, scene, lighting and orbit controls
## as gameplay, with predictable simulation times for before/after comparisons.
var tree: SceneTree
var output := "res://work/observer"
var view: WorldView
var chart: TacticalMap
var simulation: Simulation
var failures := 0


func run(scene_tree: SceneTree) -> void:
	tree = scene_tree
	# A framing check can pass with an empty viewport after a shader fails.
	var errors: Logger = load("res://tests/test_error_log.gd").new()
	OS.add_logger(errors)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			output = argument.trim_prefix("--output-dir=")
	DirAccess.make_dir_recursive_absolute(output)
	SimClock.reset(Time.get_unix_time_from_datetime_string("2027-06-19T10:00:00"))
	SimClock.set_paused(true)
	simulation = Simulation.new()
	simulation.unit_manager = UnitManager.new()
	simulation.track_manager = TrackManager.new()
	chart = TacticalMap.new()
	chart.simulation = simulation
	chart.unit_manager = simulation.unit_manager
	chart.track_manager = simulation.track_manager
	view = WorldView.new()
	view.map = chart
	view.simulation = simulation
	tree.root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Detection.environment = {"sea_state": 3, "cloud_cover": 0.46}
	Detection.sea_state = 3
	if OS.get_cmdline_user_args().has("--clip"):
		await _clip()
	elif OS.get_cmdline_user_args().has("--dive"):
		await _dive_watch()
	elif OS.get_cmdline_user_args().has("--angles"):
		await _named_angles()
	elif OS.get_cmdline_user_args().has("--submerged"):
		await _all_boats()
	elif OS.get_cmdline_user_args().has("--airframes"):
		await _all_airframes()
	elif OS.get_cmdline_user_args().has("--aboard"):
		await _aboard()
	elif OS.get_cmdline_user_args().has("--splashes"):
		await _surface_spray()
	elif OS.get_cmdline_user_args().has("--polar"):
		await _polar()
	elif OS.get_cmdline_user_args().has("--moon"):
		await _moon_watch()
	elif OS.get_cmdline_user_args().has("--horizon"):
		await _horizon()
		await _night_watch()
		await _quality_check()
		await _moon_watch()
	else:
		await _stills()
	view.free()
	chart.free()
	simulation.unit_manager.free()
	simulation.track_manager.free()
	simulation.free()
	OS.remove_logger(errors)
	var logged: Array[String] = errors.take_errors()
	if failures == 0 and not logged.is_empty():
		failures = logged.size()
		print("Observer renderer reported ", logged[0])
	print("Observer gallery completed with %d failures" % failures)
	tree.quit(0 if failures == 0 else 1)


func _board_click() -> void:
	var pos := view._board_button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	tree.root.push_input(motion, true)
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = pos
		click.pressed = down
		tree.root.push_input(click, true)
		await tree.process_frame
	motion = InputEventMouseMotion.new()
	motion.position = view.size * 0.5
	tree.root.push_input(motion, true)
	await tree.process_frame


## Use the actual pane and each ship's default wing. Give the two
## fields mixed parking so a test post also catches an empty apron.
func _aboard() -> void:
	view.set_quality(ObserverQuality.FULL, false)
	var examples := {
		"usn_cvn_nimitz": "USS George Washington (CVN 73)",
		"usn_ddg_arleigh_burke_iia": "USS Paul Ignatius (DDG 117)",
		"usn_lhd_wasp": "USS Wasp (LHD 1)",
		"usn_cvn_ford": "USS Gerald R. Ford (CVN 78)",
		"shore_air_station": "Andersen Air Force Base",
		"cw90_airfield": "Keflavik Air Base",
	}
	var aprons := {
		"shore_air_station": {"usaf_c5m": 2, "usaf_c17a": 3, "usaf_hh60w": 2},
		"cw90_airfield": {"cw90_c141b": 2, "cw90_hh3f": 3},
	}
	for id: String in examples:
		simulation.unit_manager.clear()
		var ship := _platform(id, examples[id], Vector2.ZERO)
		ship.speed_kn = 0.0 if aprons.has(id) else 21.0
		var wing: Dictionary = aprons.get(id, ship.spec.default_air_wing)
		for type: String in wing:
			for i in int(wing[type]):
				var a := _platform(type, "%s-%d" % [type, i], Vector2.ZERO)
				a.home = ship
				a.flight_state = Unit.FlightState.STOWED
				ship.embarked.append(a)
		SimClock.sim_time += 6.0
		chart.selected = [ship] as Array[Unit]
		view.set_orbit(40.0, 17.0, 0.7)
		for i in 4:
			await tree.process_frame
		_check(view._board_button.visible, "deck control on " + id)
		if aprons.has(id):
			_check(view._board_button.text == "At base", "airfield camera")
			_check(view._scene._flight_deck.parked.size() == ship.embarked.size(), "visible aircraft")
		var orbit := view.capture_camera_view()
		await _board_click()
		for index in view._posts.item_count:
			var post := view._posts.get_item_text(index).to_lower()
			view._posts.select(index)
			view._posts.item_selected.emit(index)
			await _frame(id + "-" + post, ship, 40.0, 17.0, 0.7)
			_check(view._deck.ship == ship and view._deck.post == index, id + " " + post)
			_check(view._posts.visible and not view._camera_select.visible, "camera controls")
			_check(view._posts.get_global_rect().position.x > view._board_button.get_global_rect().end.x, "no overlap")
		await _board_click()
		_check(view._deck.ship == null and view.capture_camera_view() == orbit, "back in orbit")


## A visible batch can still render nearly transparent flakes if the viewport
## projection flips its vertical axis. Compare the actual frozen pictures,
## keeping cloud cover, sunlight and the camera identical across both.
func _polar() -> void:
	view.set_quality(ObserverQuality.FULL, false)
	var ship := _platform("uscg_wagb_polar_star", "USCGC Polar Star (WAGB 10)", Vector2.ZERO)
	ship.heading_deg = 0.0
	ship.speed_kn = 11.0
	simulation.scenario["map"] = {"anchor_lat": 66.5, "anchor_lon": 0.0}
	Detection.set_environment({"sea_state": 2, "wind_from_deg": 210, "wind_kn": 12.5,
			"visibility_nm": 12.0, "cloud_cover": 0.94, "snowfall": 0.92, "drift_ice": 1.0})
	await _frame("snow", ship, 39.0, 8.0, 0.86)
	var snow := tree.root.get_texture().get_image()
	var weather := view._scene._polar
	weather.snow.multimesh.visible_instance_count = 0
	await _frame("ice", ship, 39.0, 8.0, 0.86)
	var ice := tree.root.get_texture().get_image()
	weather.brash.multimesh.visible_instance_count = 0
	weather.floes.multimesh.visible_instance_count = 0
	await _frame("water", ship, 39.0, 8.0, 0.86)
	var water := tree.root.get_texture().get_image()
	var flakes := 0
	var floes := 0
	var samples := 0
	for y in range(int(ice.get_height() * 0.35), ice.get_height(), 2):
		for x in range(0, ice.get_width(), 2):
			var green := ice.get_pixel(x, y).g
			if snow.get_pixel(x, y).g > green + 0.14:
				flakes += 1
			if green > water.get_pixel(x, y).g + 0.17:
				floes += 1
			samples += 1
	print("[Observer] %d snow and %d ice samples of %d" % [flakes, floes, samples])
	_check(flakes >= 8 and flakes < samples * 0.05, "distinct snowflakes")
	_check(floes > samples * 0.01, "floating ice")


## Compare a paused image before, during and after two splashes.
func _surface_spray() -> void:
	view.set_quality(ObserverQuality.FULL, false)
	var ship := _platform("usns_epf_spearhead", "USNS Spearhead", Vector2.ZERO)
	ship.heading_deg = 0.0
	ship.speed_kn = 14.0
	SimClock.sim_time = 138.0
	await _frame("clear", ship, 90.0, 13.0, 0.93)
	var baseline := tree.root.get_texture().get_image()
	var fx := view._scene.effects
	fx.burst("splash", Vector2(38.0, 31.0) / WorldPresentation.NM_TO_M, 0.0)
	fx.burst("splash", Vector2(-44.0, -56.0) / WorldPresentation.NM_TO_M, 0.0, 1.27)
	var previous := 0.0
	for shot in [["spray", 1.2], ["foam", 4.8], ["clear-again", 11.0]]:
		fx.rate = 1.0
		fx.tick(shot[1] - previous)
		previous = shot[1]
		await _frame(shot[0], ship, 90.0, 13.0, 0.93)
		var image := tree.root.get_texture().get_image()
		var lit := 0
		for y in range(int(image.get_height() * 0.32), image.get_height(), 3):
			for x in range(0, image.get_width(), 3):
				if image.get_pixel(x, y).g > baseline.get_pixel(x, y).g + 0.16:
					lit += 1
		print("%s bright samples: %d" % [shot[0], lit])
		_check(lit < 3 if shot[0] == "clear-again" else lit >= 15, shot[0])


## On open water the last ocean ring is several rows below eye level.
## Sample both boundaries in a clear portion of the view next to the wing.
## A blank render or an image with no sea must not pass the smoothness check.
func _horizon() -> void:
	Detection.environment = {"sea_state": 3, "cloud_cover": 0.24, "visibility_nm": 30.0}
	var tanker := _aircraft("usaf_kc46a", "KC-46A", 5500.0)
	await _frame("horizon", tanker, 202.0, 7.0, 1.0)
	var camera := view._scene.camera
	var forward := -camera.global_basis.z
	forward.y = 0.0
	var ahead := forward.normalized() * WorldMeshes.OCEAN_FAR_M
	var eye := camera.global_position
	var frame := tree.root.get_texture().get_image()
	var ratio := float(frame.get_height()) / camera.get_viewport().get_visible_rect().size.y
	var level := roundi(camera.unproject_position(eye + ahead).y * ratio)
	var edge := roundi(camera.unproject_position(eye + ahead - Vector3.UP * eye.y).y * ratio)
	var valid := level > 3 and edge > level + 6 and edge + 16 < frame.get_height()
	_check(valid, "ocean rim and eye level are both in view")
	if not valid:
		return
	var previous := -1.0
	var first := 0.0
	var peak := 0.0
	for y in range(level - 3, edge + 16):
		var tone := 0.0
		for i in 64:
			var x := roundi(frame.get_width() * (0.05 + 0.002 * i))
			tone += frame.get_pixel(x, y).get_luminance() / 64.0
		if previous >= 0.0:
			peak = maxf(peak, absf(tone - previous))
		else:
			first = tone
		previous = tone
	print("[Observer] Horizon rows %d to %d, peak step %.2f / 255" % [level, edge, peak * 255.0])
	_check(first - previous > 0.06, "daylight fades to blue water")
	_check(peak * 255.0 < 8.0, "no horizontal band at either boundary")
	# Look straight over the tail from above. A flat span estimate used
	# to lose the refuelling boom below the bottom edge at home zoom.
	Detection.environment = {"sea_state": 3, "cloud_cover": 0.56, "cloud_base_m": 1800.0}
	tanker.altitude_m = 9800.0
	SimClock.sim_time += 15.0
	await _frame("above-cloud", tanker, 180.0, 33.0, 1.0)
	_check(camera.global_position.y > 9800.0 and view._scene._clouds.is_visible_in_tree(), "a climb puts the lower clouds beneath the aircraft")
	_check_aircraft_frame(camera)


func _visible_vertices(sweep_tail := false) -> PackedVector3Array:
	var vertices := PackedVector3Array()
	var model: Node3D = view._scene._records[view._focus_key].root
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not part.is_visible_in_tree() or not part.mesh is ArrayMesh:
			continue
		for i in part.mesh.get_surface_count():
			var points: PackedVector3Array = part.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			vertices.append_array(part.global_transform * points)
	if sweep_tail:
		# A single still can miss the lower blade tip in an oblique view.
		# Rotate the imported vertices about the actual pivot without
		# changing the running model or consulting the baked outline.
		const Pose := preload("res://scripts/ui/aircraft_pose.gd")
		for hub: Node3D in model.get_meta("tail_rotors", []):
			for part: MeshInstance3D in hub.find_children("*", "MeshInstance3D", true, false):
				if not part.is_visible_in_tree() or part.mesh == null:
					continue
				var local := hub.global_transform.affine_inverse() * part.global_transform
				for i in part.mesh.get_surface_count():
					var points: PackedVector3Array = part.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
					for step in range(1, 16):
						var turn := Transform3D(Basis(Pose.tail_axis(hub), step * TAU / 16), Vector3.ZERO)
						vertices.append_array(hub.global_transform * turn * local * points)
	return vertices


func _check_aircraft_frame(camera: Camera3D) -> void:
	var shots := Rect2(Vector2(0.5, 0.5), Vector2.ZERO)
	var pixels := camera.get_viewport().get_visible_rect().size
	for v in _visible_vertices():
		shots = shots.expand(camera.unproject_position(v) / pixels)
	print("[Observer] Aircraft occupies %s" % shots)
	_check(shots.position.y > 0.02 and shots.end.y < 0.98, "the whole aircraft fits at default zoom")
	_check(shots.size.y > 0.48 and shots.size.x > 0.2, "the aircraft still fills the frame")


func _margin(camera: Camera3D, vertices: PackedVector3Array, aspect: float) -> float:
	var result := 1.0
	var width := 2.0 * tan(deg_to_rad(camera.fov * 0.5))
	for pt in camera.global_transform.affine_inverse() * vertices:
		var half_span := maxf(absf(pt.x), absf(pt.y) * aspect)
		result = minf(result, 0.5 - half_span / maxf(-width * pt.z, 0.01))
	return result


## Use the actual menu to frame each platform. Test the mesh vertices
## independently of the camera's fast bounds, including rotating blades.
func _named_angles() -> void:
	view.set_quality(ObserverQuality.FULL, false)
	var poses := 0
	var count := 0
	var worst := 1.0
	for spec: PlatformSpec in DataDB.all_platforms():
		simulation.unit_manager.clear()
		var u: Unit
		if spec.domain == "air":
			u = _aircraft(spec.id, spec.short_name, 1460.0)
		else:
			u = _platform(spec.id, spec.short_name, Vector2.ZERO)
			if spec.domain != "land":
				u.speed_kn = 14.0
			if spec.domain == "subsurface":
				u.depth_m = 28.0
		chart.selected = [u] as Array[Unit]
		SimClock.sim_time += 5.0
		for i in 2:
			await tree.process_frame
		var camera := view._scene.camera
		var vertices := _visible_vertices(spec.domain == "air")
		_check(not vertices.is_empty(), spec.id + " has visible geometry")
		_check(view._angles.is_visible_in_tree(), spec.id + " has an angle menu")
		count += 1
		for aspect: float in [16.0 / 9.0, 3.5]:
			view.size = Vector2(768.0, 768.0 / aspect)
			for id in ObserverAngles.VIEWS.size():
				view._angles.get_popup().id_pressed.emit(id)
				view._update_camera(1.0)
				var margin := _margin(camera, vertices, aspect)
				worst = minf(worst, margin)
				poses += 1
				var label := view._angles.get_popup().get_item_text(id)
				_check(margin >= 0.03, "%s %s at aspect %.2f, margin %.3f" % [spec.id, label, aspect, margin])
	print("[Observer] %d platforms at %d named angles and sizes, minimum margin %.3f" % [count, poses, worst])
	_check(count > 0, "catalogue contains platforms")


## Compare the fast outline with every visible model vertex at two aspect
## ratios. The same camera poses are used in the large and docked pane.
func _all_boats() -> void:
	var count := 0
	var poses := 0
	var worst := 1.0
	view.set_quality(ObserverQuality.FULL, false)
	for spec: PlatformSpec in DataDB.all_platforms():
		if spec.domain != "subsurface":
			continue
		simulation.unit_manager.clear()
		var boat := _platform(spec.id, spec.short_name, Vector2.ZERO)
		chart.selected = [boat] as Array[Unit]
		count += 1
		for depth: float in [6., 22., 150.]:
			boat.depth_m = depth
			SimClock.sim_time += 5.0
			for i in 2:
				await tree.process_frame
			var camera := view._scene.camera
			var vertices := _visible_vertices()
			_check(view._scene.dive.key == view._focus_key and not vertices.is_empty(), spec.id + " submerged")
			for aspect: float in [16.0 / 9.0, 3.5]:
				view.size = Vector2(768.0, 768.0 / aspect)
				for zoom: float in [1.0, 1.0 / (1.15 * 1.15)]:
					var margin := 1.0
					for az in [0, 45, 78, 90, 140, 180, 215, 257, 312]:
						for pitch in [6, 9, 26, 56, 85]:
							view.set_orbit(az, pitch, zoom)
							view._update_camera(1.0)
							margin = minf(margin, _margin(camera, vertices, aspect))
							poses += 1
					worst = minf(worst, margin)
					_check(margin >= 0.03, "%s at %d m, aspect %.2f, zoom %.2f, margin %.3f" % [spec.id, depth, aspect, zoom, margin])
	print("[Observer] %d subs at %d angles and sizes, minimum margin %.3f" % [count, poses, worst])
	_check(count > 0, "catalogue contains submarines")


func _all_airframes() -> void:
	var count := 0
	var poses := 0
	var worst := 1.0
	view.set_quality(ObserverQuality.FULL, false)
	for spec: PlatformSpec in DataDB.all_platforms():
		if spec.domain != "air":
			continue
		simulation.unit_manager.clear()
		var aircraft := _aircraft(spec.id, spec.short_name, 2500.0)
		chart.selected = [aircraft] as Array[Unit]
		SimClock.sim_time += 5.0
		for i in 2:
			await tree.process_frame
		var camera := view._scene.camera
		var vertices := _visible_vertices(true)
		_check(not vertices.is_empty(), spec.id + " has visible geometry")
		count += 1
		for aspect: float in [16.0 / 9.0, 3.5]:
			view.size = Vector2(768.0, 768.0 / aspect)
			var margin := 1.0
			for az in [0, 45, 90, 140, 180, 205, 265, 329]:
				for pitch in [6, 18, 33, 58, 85]:
					view.set_orbit(az, pitch, 1.0)
					view._update_camera(1.0)
					margin = minf(margin, _margin(camera, vertices, aspect))
					poses += 1
			worst = minf(worst, margin)
			_check(margin >= 0.03, "%s occupies its pane at %.2f, margin %.3f" % [spec.id, aspect, margin])
	print("[Observer] %d aircraft at %d angles and sizes, minimum margin %.3f" % [count, poses, worst])
	_check(count > 0, "catalogue contains aircraft")


## Compare a patch of the cargo ship's side with the unbroken water immediately
## below. Sampling the projected hull keeps this check independent of the HUD.
## Use real dates and a normal player camera. The expected locations below
## come from an independent sea-level ephemeris with refraction switched off.
func _moon_watch() -> void:
	simulation.unit_manager.clear()
	view.sun_offset_s = 0.0
	view.set_quality(ObserverQuality.FULL, false)
	simulation.scenario["map"] = {"anchor_lat": 12.0, "anchor_lon": 0.0}
	Detection.environment = {"sea_state": 3, "cloud_cover": 0.0, "visibility_nm": 30.0}
	var ship := _platform("usn_ddg_arleigh_burke_iia", "USS Paul Ignatius (DDG 117)", Vector2.ZERO)
	ship.speed_kn = 16.0
	SimClock.reset(Time.get_unix_time_from_datetime_string("2027-05-20T19:15:00"))
	await _frame("moonrise", ship, 219.0, 3.5, 0.90)
	var full := _check_disc("full", 8.2853, 118.7257)
	await _frame("moon-path", ship, 260.0, 4.4, 1.04)
	_check_disc("reflected", 8.2853, 118.7257)
	var glints := _reflected_light()
	_check(glints > 0.005, "clear sky reflects off the waves")
	Detection.environment = {"sea_state": 3, "cloud_cover": 1.0, "visibility_nm": 4.0}
	await _frame("moon-overcast", ship, 260.0, 4.4, 1.04)
	_check(_reflected_light() < glints * 0.15, "overcast dims the reflected path")
	Detection.environment = {"sea_state": 3, "cloud_cover": 0.0, "visibility_nm": 30.0}
	SimClock.reset(Time.get_unix_time_from_datetime_string("2027-05-09T20:43:00"))
	await _frame("moon-crescent", ship, 68.0, 2.5, 1.0)
	var crescent := _check_disc("crescent", 10.5618, 295.1216)
	_check(crescent > 0 and crescent < 0.35 * full, "only a crescent of the disc is illuminated")
	SimClock.reset(Time.get_unix_time_from_datetime_string("2027-05-21T19:10:00"))
	await _frame("moon-below", ship, 260.0, 4.4, 1.04)
	_check(view._scene._moon.light_energy == 0.0, "no direct lunar light before moonrise")
	_check(_reflected_light() < glints * 0.15, "no mirrored moon before it rises")
	_check_side(-0.72)


## On this heading the reflection passes to the left of the bow. Compare
## the same piece of open water in three frames with different lighting.
func _reflected_light() -> float:
	var frame := tree.root.get_texture().get_image()
	var width := frame.get_width()
	var height := frame.get_height()
	var lit := 0
	var count := 0
	for y in range(int(0.48 * height), int(0.82 * height), 2):
		for x in range(int(0.035 * width), int(0.185 * width), 2):
			if frame.get_pixel(x, y).get_luminance() > 0.25:
				lit += 1
			count += 1
	return float(lit) / maxf(count, 1)


func _check_disc(label: String, elevation: float, azimuth: float) -> int:
	var camera := view._scene.camera
	var frame := tree.root.get_texture().get_image()
	var ratio := Vector2(frame.get_size()) / Vector2(camera.get_viewport().size)
	var expected := WorldPresentation.sun_direction_from_angles(Vector2(elevation, azimuth))
	var at := camera.unproject_position(camera.global_position + expected * 2000.0) * ratio
	var half := maxi(10, ceili(0.009 * frame.get_width()))
	var patch := Rect2i(Vector2i(at) - Vector2i(half, half), Vector2i(half, half) * 2)
	var inside := Rect2i(Vector2i.ZERO, frame.get_size()).encloses(patch)
	_check(inside, "moon in frame " + label)
	if not inside:
		print("[Observer] Outside: ", label, " ", at)
		return 0
	var peak := 0.0
	var lit := 0
	for y in range(patch.position.y, patch.end.y):
		for x in range(patch.position.x, patch.end.x):
			var tone := frame.get_pixel(x, y).get_luminance()
			peak = maxf(peak, tone)
			if tone > 0.50:
				lit += 1
	print("[Observer] Moon ", label, " at ", at, " peak ", peak, " bright pixels ", lit)
	_check(peak > 0.55, "luminous disc " + label)
	return lit


func _night_watch() -> void:
	simulation.unit_manager.clear()
	simulation.scenario["map"] = {"anchor_lat": 12.0, "anchor_lon": 0.0}
	view.sun_offset_s = 14.0 * 3600.0
	var ship := _platform("usns_take_lewis_clark", "Night watch", Vector2.ZERO)
	await _frame("night-starboard", ship, 90.0, 8.0, 1.0)
	_check_side(0.72)
	await _frame("night-port", ship, 270.0, 8.0, 1.0)
	_check_side(-0.72)


## Pick the actual model in the large view at each resolution. Include a round
## trip to catch a render target or input transform left at the reduced size.
func _quality_check() -> void:
	simulation.unit_manager.clear()
	view.sun_offset_s = 0.0
	var ship := _platform("usn_esb_puller", "Lewis B. Puller", Vector2.ZERO)
	var native := view.size
	for mode: String in [ObserverQuality.PERFORMANCE, ObserverQuality.FULL]:
		view.set_quality(mode, false)
		await _frame("quality-" + mode, ship, 240.0, 15.0, 1.0)
		var rendered := view._viewport.get_visible_rect().size
		var reduced := mode == ObserverQuality.PERFORMANCE and native.x >= 640.0 and native.y >= 360.0
		var expected := native * 0.5 if reduced else native
		_check(rendered.distance_to(expected) < 1.5, mode + " render size")
		_check(view._hud.size == native, mode + " native HUD")
		var scene := view._scene
		var model: Node3D = scene._records[view._focus_key].root
		var at := scene.camera.unproject_position(model.global_position) * native / rendered
		_check(view._pick_entry(at).get("key", "") == view._focus_key, mode + " displayed ship picks correctly")
		chart.clear_selection()
		view._select_at(at)
		_check(chart.selected == [ship], mode + " click selects the ship on the chart")
		print("[Observer] %s %s in %s" % [mode, rendered, native])


func _check_side(z: float) -> void:
	var scene := view._scene
	_check(scene.daylight < 0.12, "night watch is after dark")
	var model: Node3D = scene._records[view._focus_key].root
	var frame := tree.root.get_texture().get_image()
	var size := Vector2(frame.get_size())
	var pixel := scene.camera.unproject_position(model.to_global(Vector3(0.0, -0.56, z)))
	var center := Vector2i(pixel * size / scene.camera.get_viewport().get_visible_rect().size)
	var patch := Vector2i(int(size.x * 0.06), 4)
	var hull := Rect2i(center - patch / 2, patch)
	var sea := Rect2i(hull.position + Vector2i(0, int(size.y * 0.14)), patch)
	if not Rect2i(Vector2i.ZERO, frame.get_size()).encloses(hull.merge(sea)):
		_check(false, "ship and ocean are in the frame")
		return
	var side := _brightness(frame, hull)
	var water := _brightness(frame, sea)
	print("[Observer] Night hull at %s %.1f, sea %.1f / 255" % [center, side, water])
	_check(side > water + 10.0 and side < 68.0, "moonlit hull separates from the sea and stays dark")


func _brightness(frame: Image, patch: Rect2i) -> float:
	var total := 0.0
	for y in range(patch.position.y, patch.end.y):
		for x in range(patch.position.x, patch.end.x):
			total += frame.get_pixel(x, y).get_luminance()
	return 255.0 * total / float(patch.get_area())


## Use exactly the same time and camera to compare rest with headway.
## Only pixels astern should gain a wake. Both the seabed and the distant
## water should stay put while the clock is stopped.
func _dive_watch() -> void:
	view.set_quality(ObserverQuality.FULL, false)
	var sub := _platform("usn_ssn_virginia", "Virginia", Vector2.ZERO)
	sub.depth_m = 18.0
	sub.speed_kn = 0.0
	await _frame("stopped", sub, 215.0, 9.0, 1.0)
	var still := tree.root.get_texture().get_image()
	sub.speed_kn = 15.0
	await _frame("underway", sub, 215.0, 9.0, 1.0)
	var moving := tree.root.get_texture().get_image()
	var aft := 0
	var forward := 0
	var size := still.get_size()
	for y in range(size.y / 4, size.y * 3 / 4):
		for x in range(size.x / 4):
			if absf(moving.get_pixel(x, y).g - still.get_pixel(x, y).g) > 0.035:
				forward += 1
			var right := size.x - x - 1
			if absf(moving.get_pixel(right, y).g - still.get_pixel(right, y).g) > 0.035:
				aft += 1
	print("[Observer] Wake changed %d pixels aft, %d forward" % [aft, forward])
	_check(aft > forward + 10, "headway adds wash astern")
	SimClock.sim_time += 1.0
	sub.depth_m += 1.25
	await _frame("descent", sub, 226.0, 6.5, 0.93)
	Bathymetry.load_for({"environment": {"bottom_m": 38.0}})
	SimClock.sim_time += 10.0
	sub.depth_m = 27.0
	await _frame("over-sand", sub, 197.0, 30.0, 0.96)
	Bathymetry.clear()
	SimClock.sim_time += 90.0
	sub.depth_m = 126.0
	await _frame("at-depth", sub, 212.0, 19.0, 0.97)
	view.sun_offset_s = -36000.0
	await _frame("night-dive", sub, 212.0, 19.0, 0.97)


func _stills() -> void:
	var sub := _platform("usn_ssn_virginia", "Boat 1", Vector2.ZERO)
	sub.depth_m = 18.0
	sub.speed_kn = 10.0
	await _frame("shallow", sub, 215.0, 9.0, 1.0)
	_check(view._scene.dive.key != "" and view._scene.camera.position.y < -0.4, "underwater camera")
	SimClock.sim_time += 1.0
	sub.depth_m += 1.25
	await _frame("diving", sub, 228.0, 4.0, 0.98)
	await _frame("bow", sub, 250.0, 20.0, 0.92)
	_check((view._scene._records[view._focus_key].root as Node3D).rotation.z < -0.025, "pitch follows descent")
	SimClock.sim_time += 90.0
	sub.depth_m = 126.0
	await _frame("deep", sub, 220.0, 17.0, 1.04)
	view._dive_button.pressed.emit()
	await _frame("surface-report", sub, 215.0, 9.0, 1.0)
	_check(view._scene.dive.key == "" and view._scene.camera.position.y > 0.0, "return to surface")
	view._dive_button.pressed.emit()
	var prop := _aircraft("usn_transport_c2a", "Flight 1", 1140.0)
	await _frame("prop", prop, 222, 12, 1.0)
	SimClock.set_paused(false)
	for i in 7:
		SimClock.sim_time += SimClock.TICK_DT
		prop.heading_deg += 1.65
		prop.altitude_m += 1.2
		view._process(0.05)
	SimClock.set_paused(true)
	await _frame("turn", prop, 318, 10, 1.02)
	_check(absf(view._scene._records[view._focus_key].root.rotation.x) > 0.35, "the transport banks")
	view.sun_offset_s = -21300.0
	await _frame("first-light", prop, 155.0, 13.5, 1.03)
	view.sun_offset_s = 0.0
	var jet := _aircraft("cw90_f14a", "Flight 2", 1350.0)
	await _frame("jet", jet, 319.0, 13.0, 1.0)
	var helo := _aircraft("usn_helo_mh60r", "Flight 3", 75.0)
	helo.speed_kn = 12.0
	await _frame("rotor", helo, 50.0, 7.0, 0.92)
	_check(view._scene.dive.key == "" and view._scene.camera.environment == null, "flight restores sky")


## Fixed-rate capture for inspecting the motion between the stills. The
## simulation clock advances one filmed frame per draw even on a slow CPU.
func _clip() -> void:
	const FPS := 24
	const N := 4 * FPS
	SimClock.set_process(false)
	SimClock.set_paused(false)
	view.set_process(false)
	var flight := _aircraft("usn_transport_c2a", "Flight 1", 890.0)
	var boat := _platform("usn_ssn_virginia", "Boat 1", Vector2.ZERO)
	boat.depth_m = 15.0
	boat.speed_kn = 10.0
	for i in 2 * N:
		var t := float(i % N) / float(N - 1)
		var pan := smoothstep(-0.2, 1.2, t)
		var u := flight if i < N else boat
		if i % N == 0:
			chart.selected = [u] as Array[Unit]
		if u == flight:
			view.sun_offset_s = -21300.0
			view.set_orbit(164.0 - 111.0 * pan, 10.0 + pan * 5.0, 1.10 - pan * 0.10)
			flight.heading_deg = 62.0 + 20.0 * smoothstep(0.04, 0.90, t)
			flight.altitude_m = 890.0 + 13.0 * t
		else:
			view.sun_offset_s = 0.0
			view.set_orbit(243.0 - 45.0 * pan, 15.0 - 12.5 * pan, 0.99)
			boat.depth_m = 15.0 + 6.0 * smoothstep(0.0, 1.1, t)
		u.position += Geo.heading_to_vector(u.heading_deg) * u.speed_kn / (3600.0 * FPS)
		SimClock.sim_time = float(i) / FPS
		view._process(1.0 / FPS)
		await RenderingServer.frame_post_draw
		var path := output.path_join("frame-%04d.png" % i)
		_check(tree.root.get_texture().get_image().save_png(path) == OK, "write " + path)


func _platform(id: String, label: String, pos: Vector2) -> Unit:
	var u := Unit.new()
	u.spec = DataDB.platform(id)
	u.callsign = label
	u.faction = "BLUE"
	u.health = u.spec.health
	u.position = pos
	u.heading_deg = 62.0
	simulation.unit_manager.add_unit(u)
	return u


func _aircraft(id: String, label: String, altitude: float) -> Unit:
	var u := _platform(id, label, Vector2(40.0 * simulation.unit_manager.units.size(), 20.0))
	u.flight_state = Unit.FlightState.AIRBORNE
	u.altitude_m = altitude
	u.speed_kn = 115.0
	return u


func _frame(id: String, u: Unit, az: float, pitch: float, zoom: float) -> void:
	chart.selected = [u] as Array[Unit]
	view.set_orbit(az, pitch, zoom)
	for i in 4:
		await tree.process_frame
	if view._waterline.visible:
		await tree.create_timer(0.50).timeout
	await RenderingServer.frame_post_draw
	var frame := tree.root.get_texture().get_image()
	var sky := view._scene._env.sky
	_check(sky != null and sky.sky_material == view._scene._sky_material, "weather applied to sky in " + id)
	_check(frame.save_png(output.path_join(id + ".png")) == OK, "write " + id)


func _check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		push_error("Observer gallery failed " + label)

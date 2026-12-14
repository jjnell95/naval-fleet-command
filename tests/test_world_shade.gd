extends TestCase

func _scene() -> WorldScene:
	var scene := WorldScene.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scene)
	scene.build()
	scene.paused = true
	return scene


func _ship(id: int, model: String) -> Unit:
	var vessel := Unit.new()
	vessel.id = id
	vessel.spec = DataDB.platform(model)
	vessel.health = vessel.spec.health
	vessel.faction = "BLUE"
	vessel.position = Vector2(id, 0)
	return vessel


func _finish(rec: Dictionary) -> MeshInstance3D:
	for mi: MeshInstance3D in rec.meshes:
		var dressed: Array = mi.get_meta("finish", [])
		if not dressed.is_empty() and dressed[0] != null:
			return mi
	return null


func test_shade_sheets_cover_the_catalogue_and_fit_a_web_texture() -> void:
	var expected := 0
	for spec: PlatformSpec in DataDB.all_platforms():
		if spec.domain not in ["surface", "subsurface"]:
			continue
		var path := "res://assets/observer/shade/%s_shade.png" % spec.id
		assert_true(ResourceLoader.exists(path), spec.id)
		if not ResourceLoader.exists(path):
			continue
		var settings := ConfigFile.new()
		assert_eq(settings.load(path + ".import"), OK)
		assert_eq(settings.get_value("params", "detect_3d/compress_to"), 0, path)
		assert_eq(settings.get_value("params", "mipmaps/generate"), false, "keep adjacent slices separate " + path)
		var image := load(path) as Texture2D
		var w := image.get_width()
		var h := image.get_height()
		assert_true(w > 80 and h > 120 and maxi(w, h) <= 4096, path)
		assert_true(w % 80 == 0 and h % 24 == 0, "eight by twelve slices with a centred beam " + path)
		expected += 1
	assert_true(expected >= 98)


func test_only_the_camera_ship_is_shaded_and_the_pool_holds_no_sheets() -> void:
	var scene := _scene()
	var a := _ship(1, "usn_lhd_wasp")
	var b := _ship(2, "usn_lhd_wasp")
	var first := WorldPresentation.own_entry(a)
	var second := WorldPresentation.own_entry(b)
	var pair := [first, second]
	scene.update(0.0, pair, first.key)
	var ma := _finish(scene._records[first.key])
	var mb := _finish(scene._records[second.key])
	var common: ShaderMaterial = ma.get_meta("finish")[0]
	var local := ma.get_active_material(0) as ShaderMaterial
	assert_true(local != null and common != local)
	assert_eq(mb.get_active_material(0), common)
	assert_true(local.get_shader_parameter("shade_model") == true)
	assert_true(common.get_shader_parameter("contact_field") == null)
	var tile := local.get_shader_parameter("contact_field") as Texture2D
	assert_true(tile != null and tile.resource_path.ends_with("usn_lhd_wasp_shade.png"))
	scene.update(0.12, pair, first.key)
	assert_eq(ma.get_active_material(0), local, "a steady camera reuses the finish")
	scene.update(0.12, pair, second.key)
	assert_eq(ma.get_active_material(0), common)
	assert_eq(mb.get_active_material(0).get_shader_parameter("contact_field"), tile)
	b.speed_kn = 15.0
	scene.update(0.12, pair, second.key)
	assert_true(mb.get_active_material(0).get_shader_parameter("hull_speed") > 0.0)
	assert_eq(mb.get_active_material(0).get_shader_parameter("contact_field"), tile)
	scene.subject_detail = false
	scene.update(0.12, pair, second.key)
	assert_eq(mb.get_active_material(0), mb.get_meta("finish")[0])
	scene.subject_detail = true
	scene.update(0.12, pair, second.key)
	assert_eq(mb.get_active_material(0).get_shader_parameter("contact_field"), tile)
	scene.update(0.0, [], "")
	assert_eq(mb.get_active_material(0), mb.get_meta("finish")[0], "release the field with the subject")
	scene.free()


func test_hidden_observers_and_retiring_ships_release_subject_overrides() -> void:
	var scene := _scene()
	var ship := _ship(1, "usn_ddg_burke_iii")
	var entry := WorldPresentation.own_entry(ship)
	scene.update(0.0, [entry], entry.key)
	var mi := _finish(scene._records[entry.key])
	var shared: ShaderMaterial = mi.get_meta("finish")[0]
	assert_true(mi.get_active_material(0) != shared)
	scene.set_running(false)
	assert_eq(mi.get_active_material(0), shared)
	scene.set_running(true)
	scene.update(0.0, [entry], entry.key)
	assert_true(mi.get_active_material(0) != shared)
	ship.alive = false
	scene.update(0.1, [], "")
	assert_eq(mi.get_active_material(0), shared, "release at the start of the animation")
	scene.free()


func test_speed_changes_keep_the_current_ships_texture_resident() -> void:
	var scene := _scene()
	var vessel := _ship(1, "usn_cvn_ford")
	var entry := WorldPresentation.own_entry(vessel)
	var current := 0
	for speed in [0.0, 6.0, 15.0, 21.0, 30.0, 0.0]:
		vessel.speed_kn = speed
		scene.update(0.12, [entry], entry.key)
		var mi := _finish(scene._records[entry.key])
		var image: int = mi.get_active_material(0).get_shader_parameter("contact_field").get_instance_id()
		if current == 0:
			current = image
		assert_eq(image, current, "a change of speed should not reload the same field")
	scene.free()

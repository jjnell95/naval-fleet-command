extends TestCase
## Allied escorts in the 3D view: pennant numbers, ensigns and authored hulls.

const Marks := preload("res://scripts/ui/world_hull_marks.gd")
const Art := preload("res://scripts/ui/world_light_points.gd")

const DUNCAN := "rn_ddg_type45"
const AQUITAINE := "fra_ffg_fremm"
const DORIA := "ita_ddg_horizon"
const MAYA := "jmsdf_ddg_maya"
const AKIZUKI := "jmsdf_dd_akizuki"
const MAUD := "rnon_aux_maud"
const ALLIES := [DUNCAN, AQUITAINE, MAYA, DORIA, AKIZUKI, MAUD]
## Ships modelled in tools/art/build_allied_escorts.py.
const REBUILT := [DUNCAN, AQUITAINE, MAYA, DORIA, AKIZUKI]


## Every ship the player can command in a shipped mission, with the
## callsigns it carries there. Boats and shore sites have no bow to paint.
func _player_ships() -> Dictionary:
	var out := {}
	for file in DirAccess.get_files_at("res://data/scenarios"):
		if not file.ends_with(".json"):
			continue
		var mission: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/scenarios/" + file))
		for row: Dictionary in mission.units:
			var spec := DataDB.platform(row.platform)
			if row.get("faction", "") != mission.player_faction or spec == null or spec.domain != "surface":
				continue
			if spec.id.begins_with("civ_") or spec.max_speed_kn <= 0.0:
				continue
			if not out.has(spec.id):
				out[spec.id] = PackedStringArray()
			out[spec.id].append(row.callsign)
	return out


func test_every_player_warship_in_a_shipped_mission_wears_its_number_and_ensign() -> void:
	var ships := _player_ships()
	for id: String in ALLIES:
		assert_true(ships.has(id), id + " is still in a shipped mission")
	for id: String in ships:
		if id == "cw90_merchant":
			continue  # a merchant has no pennant or naval ensign
		assert_true(Art.BOW_MARKS.has(id) or Art.FLIGHT_NUMBERS.has(id), id + " has a place for her number")
		assert_true(Art.ENSIGNS.has(id), id + " has a staff for her ensign")
		for callsign: String in ships[id]:
			# A few exercise and relief ships are named without a pennant.
			if callsign.contains("("):
				assert_true(Marks.number_from(callsign, id) != "", callsign + " can be painted")


func test_national_pennants_are_read_only_on_their_own_hulls() -> void:
	assert_eq(Marks.number_from("HMS Duncan (D 37)", DUNCAN), "D37")
	assert_eq(Marks.number_from("HMS Duncan (D37)", DUNCAN), "D37")
	assert_eq(Marks.number_from("HMS Dauntless (D-33)", DUNCAN), "D33")
	assert_eq(Marks.number_from("FS Languedoc (D 653)", AQUITAINE), "D653")
	assert_eq(Marks.number_from("FS Mistral (L 9013)", "fra_lhd_mistral"), "L9013")
	assert_eq(Marks.number_from("ITS Andrea Doria (D 553)", DORIA), "D553")
	assert_eq(Marks.number_from("HNoMS Maud (A 530)", MAUD), "A530")
	assert_eq(Marks.number_from("JS Maya (DDG 179)", MAYA), "179", "Japan paints digits alone")
	assert_eq(Marks.number_from("JS Akizuki (DD 115)", AKIZUKI), "115")
	assert_eq(Marks.number_from("HMS Queen Elizabeth (R 08)", "rn_cvf_queen_elizabeth"), "R08", "the leading nought is painted")
	for label: String in ["HMS Duncan (D 37)", "FS Languedoc (D 653)", "HNoMS Maud (A 530)"]:
		assert_eq(Marks.number_from(label, "usn_ddg_burke_iii"), "", label)
		assert_eq(Marks.number_from(label, MAYA), "", label)
		assert_eq(Marks.number_from(label), "", label)
	for label: String in ["D 37", "Custom (37)", "Custom (X 37)", "Custom (D -37)", "Custom (D 3+7)",
			"Custom (D 1.5)", "Custom (D 0)", "Custom (D 12345)", "Custom (D)", "Custom (DDG 125)", "Custom (D  37)"]:
		assert_eq(Marks.number_from(label, DUNCAN), "", label)


## Measure each number against the mesh it is painted on. An anchor off the
## plating leaves the figures hanging in the air or buried in the shell.
func test_allied_bow_numbers_sit_on_the_plating() -> void:
	for id: String in ALLIES:
		assert_true(Art.BOW_MARKS.has(id) and Art.WATERLINES.has(id) and Art.ENSIGNS.has(id), id)
		if not Art.BOW_MARKS.has(id) or not Art.ENSIGNS.has(id) or not Art.WATERLINES.has(id):
			continue
		var faces := _triangles(id)
		var point: Vector3 = Art.BOW_MARKS[id][0]
		var normal: Vector3 = Art.BOW_MARKS[id][1]
		assert_near(normal.length(), 1.0, 0.001, id)
		assert_true(point.x > 2.0 and point.z < 0.0 and normal.z < -0.7, id + " port bow, facing out")
		assert_true(point.y > Art.WATERLINES[id] + 0.1, id + " is clear of the water")
		var right := Vector3.UP.cross(normal).normalized()
		var up := normal.cross(right)
		# The corners of the painted figures as well as their centre.
		for at: Vector2 in [Vector2.ZERO, Vector2(-0.17, 0), Vector2(0.17, 0), Vector2(0, -0.07), Vector2(0, 0.07)]:
			var from := point + right * at.x + up * at.y + normal * 0.5
			var gap := _reach(faces, from, -normal) - 0.5
			assert_true(gap > -0.013 and gap < 0.06, "%s number at %s stands %.3f off the plating" % [id, at, gap])
		var staff: Vector3 = Art.ENSIGNS[id]
		assert_true(staff.y > point.y + 0.5, id + " ensign flies above the hull")
		assert_true(_nearest(faces, staff) < 0.06, id + " ensign is bent on to a staff")


## A detailed hull has a raked stem and a working flight deck, and carries the
## cameras that offer On deck, each standing in the open.
func test_rebuilt_ships_have_a_shaped_hull_a_landing_spot_and_deck_cameras() -> void:
	for id: String in REBUILT:
		var faces := _triangles(id)
		assert_true(faces.size() / 3 > 12000, "%s has %d triangles" % [id, faces.size() / 3])
		var wet: Vector3 = Art.WATER_CONTACT[id]
		var bow := -INF
		for v in faces:
			bow = maxf(bow, v.x)
		assert_near(bow, 5.0, 0.01, id)
		assert_true(bow - wet.y > 0.2, "%s stem rakes %.2f past the waterline" % [id, bow - wet.y])
		assert_true(wet.y - wet.x > 9.0, id + " floats along her length")
		assert_true(Art.HELIPADS.has(id) and Art.POSTS.has(id), id)
		if not Art.HELIPADS.has(id) or not Art.POSTS.has(id):
			continue
		var pad: Vector4 = Art.HELIPADS[id]
		assert_near(pad.w * DataDB.platform(id).length_m, 10.0, 0.03, id + " is drawn to scale")
		assert_true(pad.x < -2.5, id + " lands aircraft aft")
		assert_near(_reach(faces, Vector3(pad.x + 0.02, pad.y + 0.3, pad.z + 0.02), Vector3.DOWN), 0.3, 0.02, id + " spot is on the deck")
		assert_eq(Art.POSTS[id].size(), 3, id)
		for post: Array in Art.POSTS[id]:
			var eye: Vector3 = post[0]
			var bearing := Vector3.RIGHT.rotated(Vector3.UP, -deg_to_rad(post[1]))
			var aim := (bearing * cos(deg_to_rad(post[2])) + Vector3.UP * sin(deg_to_rad(post[2]))).normalized()
			assert_true(_reach(faces, eye, aim) > 0.35, "%s camera at %s has a clear view" % [id, eye])
			var drop := _reach(faces, eye, Vector3.DOWN) / pad.w
			assert_true(drop > 0.8 and drop < 20.0, "%s watchkeeper is %.1f m above a deck" % [id, drop])


func test_allied_ensigns_have_their_own_design() -> void:
	var expected := {DUNCAN: Marks.Flag.UNITED_KINGDOM, AQUITAINE: Marks.Flag.FRANCE, MAUD: Marks.Flag.NORWAY,
		DORIA: Marks.Flag.ITALY, MAYA: Marks.Flag.JAPAN, AKIZUKI: Marks.Flag.JAPAN}
	var code := FileAccess.get_file_as_string("res://scripts/ui/world_ensign.gdshader")
	for id: String in expected:
		var root := Node3D.new()
		Marks.ensign(root, id, true, Vector3.LEFT, 15.0)
		var cloth := root.get_node_or_null("Ensign") as MeshInstance3D
		assert_true(cloth != null, id)
		if cloth != null:
			assert_eq(cloth.material_override.get_shader_parameter("country"), expected[id], id)
		root.free()
	for country: int in Marks.Flag.values():
		if country != Marks.Flag.UNITED_STATES:
			assert_true(code.contains("country == %d" % country), "the cloth has a design for flag %d" % country)


func _triangles(id: String) -> PackedVector3Array:
	var node := (load("res://assets/models/%s.glb" % id) as PackedScene).instantiate() as Node3D
	var out := PackedVector3Array()
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var pose := mi.transform
		var parent := mi.get_parent()
		while parent is Node3D:
			pose = (parent as Node3D).transform * pose
			parent = parent.get_parent()
		out.append_array(pose * mi.mesh.get_faces())
	node.free()
	return out


func _reach(faces: PackedVector3Array, from: Vector3, along: Vector3) -> float:
	var best := INF
	for i in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, along, faces[i], faces[i + 1], faces[i + 2])
		if hit != null:
			best = minf(best, from.distance_to(hit))
	return best


func _nearest(faces: PackedVector3Array, p: Vector3) -> float:
	var best := INF
	for v in faces:
		best = minf(best, p.distance_squared_to(v))
	return sqrt(best)

extends TestCase
## The catalogue checker (tools/catalogue) on the shipped catalogue, and proof that its rules
## bite: a platform or weapon cannot ship without its model, pictures and the hand-kept rows.

const CatalogueCheck := preload("res://tools/catalogue/catalogue_check.gd")


func _fresh() -> Dictionary:
	return {"gaps": {}, "notes": {}}


func _gaps(out: Dictionary, id: String) -> String:
	return "\n".join(out["gaps"].get(id, []))


func test_the_shipped_catalogue_has_no_gaps() -> void:
	var result := CatalogueCheck.report()
	assert_true(result["platforms"] >= 100 and result["weapons"] >= 100 and result["sensors"] >= 100, "the catalogue was read")
	for line: String in CatalogueCheck.lines(result):
		assert_true(false, line)
	assert_eq(CatalogueCheck.gap_count(result), 0, "godot --headless --path . --script tools/catalogue/check.gd lists them")


func test_a_hull_cannot_be_rendered_without_its_waterline() -> void:
	var burke := DataDB.platform("usn_ddg_burke_iii")
	var hornet := DataDB.platform("usn_fighter_fa18e")
	var rows := {burke.id: {"id": burke.id, "kind": "platform"}, hornet.id: {"id": hornet.id, "kind": "platform"}}
	var out := _fresh()
	CatalogueCheck._check_art(out, {burke.id: burke, hornet.id: hornet}, {}, {
		burke.id: {"kind": "platform", "domain": "surface"}, hornet.id: {"kind": "platform", "domain": "air"}}, rows)
	assert_true(_gaps(out, burke.id).contains("waterline_y"), "a hull's row needs the waterline: %s" % _gaps(out, burke.id))
	assert_eq(_gaps(out, hornet.id), "", "an aircraft's does not")
	out = _fresh()
	CatalogueCheck._check_art(out, {burke.id: burke}, {}, {}, {})
	assert_true(_gaps(out, burke.id).contains("render_manifest.json") and _gaps(out, burke.id).contains("assets/models/manifest.json"), "missing rows are named with their files")
	assert_true(_gaps(out, burke.id).contains("build_models.py usn_ddg_burke_iii"), "and with the command that writes them")


func test_an_entry_without_art_is_reported_with_what_to_run() -> void:
	var ghost := PlatformSpec.new()
	ghost.id = "zz_ghost_frigate"
	ghost.domain = "surface"
	var round := WeaponSpec.new()
	round.id = "zz_ghost_round"
	var out := _fresh()
	CatalogueCheck._check_art(out, {ghost.id: ghost}, {round.id: round}, {}, {})
	assert_true(_gaps(out, ghost.id).contains("no model assets/models/zz_ghost_frigate.glb"), _gaps(out, ghost.id))
	assert_true(_gaps(out, ghost.id).contains("no beauty, thumb, profile, plan picture"), "a platform needs four pictures")
	assert_true(_gaps(out, round.id).contains("no beauty, thumb picture in assets/weapons"), "a weapon two")
	assert_true(_gaps(out, CatalogueCheck.GENERAL).contains("usn_ddg_burke_iii.glb belongs to no catalogue entry"), "and a model nobody owns is found")


func test_an_unscored_category_and_an_unpainted_or_unbriefed_nation_are_gaps() -> void:
	var ghost := PlatformSpec.new()
	ghost.id = "zz_ghost_cutter"
	ghost.domain = "surface"
	ghost.category = "ghost cutter"
	ghost.nation = "Atlantis"
	var out := _fresh()
	CatalogueCheck._check_scoring_and_paint(out, {ghost.id: ghost})
	CatalogueCheck._check_brief(out, {ghost.id: ghost})
	var text := _gaps(out, ghost.id)
	assert_true(text.contains("CATEGORY_POINTS"), "the score: %s" % text)
	assert_true(text.contains("WorldMaterials.NAVIES"), "the paint")
	assert_true(text.contains("recognition_nations.json"), "the brief")
	assert_true(_gaps(out, CatalogueCheck.GENERAL).contains("rebuild_all.py"), "and the operations' briefs no longer match the catalogue handed in")
	for spec: PlatformSpec in DataDB.all_platforms():
		assert_true(MissionManager.CATEGORY_POINTS.has(spec.category), "%s: category '%s' is scored" % [spec.id, spec.category])


func test_a_dangling_reference_is_a_gap() -> void:
	var ghost := PlatformSpec.new()
	ghost.id = "zz_ghost_frigate"
	ghost.sensor_ids = PackedStringArray(["zz_no_such_radar"])
	ghost.weapon_loadout = {"zz_no_such_missile": 8}
	ghost.default_air_wing = {"usn_ddg_burke_iii": 1}
	var out := _fresh()
	CatalogueCheck._check_references(out, {ghost.id: ghost, "usn_ddg_burke_iii": DataDB.platform("usn_ddg_burke_iii")}, {}, {})
	var text := _gaps(out, ghost.id)
	assert_true(text.contains("zz_no_such_radar") and text.contains("zz_no_such_missile"), text)
	assert_true(text.contains("usn_ddg_burke_iii, which is not an aircraft"), "an air wing holds aircraft")


func test_generated_fleets_draw_each_side_from_its_own_navy() -> void:
	for row: Dictionary in ScenarioWorkshop.FLEETS:
		for id: String in [row["capital"], row["submarine"]] + row["escorts"]:
			var spec := DataDB.platform(id)
			assert_true(spec != null, "%s is a platform" % id)
			if spec != null and not (row.get("borrowed", []) as Array).has(id):
				assert_true((row["nations"] as Array).has(spec.nation), "%d %s: %s is of %s" % [int(row["year"]), row["side"], id, spec.nation])
	# The 1990 Soviet side used to be led by a second Nimitz.
	var sc := ScenarioWorkshop.generate({"year": 1990, "seed": 7, "blue_ships": 6, "red_ships": 6, "blue_carriers": 1, "red_carriers": 2})
	assert_eq(ScenarioWorkshop.validate(sc), "")
	var nations := {"BLUE": "USA", "RED": "USSR"}
	for unit: Dictionary in sc["units"]:
		assert_eq(DataDB.platform(unit["platform"]).nation, nations[unit["faction"]], "%s sails for her own navy" % unit["callsign"])
	var red: Array = sc["units"].filter(func(u: Dictionary) -> bool: return u["faction"] == "RED")
	assert_eq(red[0]["platform"], ScenarioWorkshop.fleet_for(1990, "RED", 0)["capital"], "the Soviet flagship is the fleet's capital ship")
	assert_true(red[0]["air_wing"].all(func(f: Dictionary) -> bool: return DataDB.platform(f["platform"]).nation == "USSR"), "with her own helicopter")

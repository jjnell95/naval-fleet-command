extends TestCase
## The contact readout of the data display: where a plot came from (platform and set), the battle
## damage assessment from a side's own hits, plain course and speed, the hover read with nothing
## hooked, and F7 finding a contact's reference entry from its reported class.


func _spec(short_name: String, health := 110.0) -> PlatformSpec:
	var p := PlatformSpec.new()
	p.short_name = short_name
	p.domain = "surface"
	p.max_speed_kn = 30.0
	p.cruise_speed_kn = 16.0
	p.acoustic_signature = 1.0
	p.health = health
	p.signature_factor = 1.0
	p.mast_height_m = 30.0
	return p


func _unit(spec: PlatformSpec, faction: String, pos: Vector2, speed := 0.0) -> Unit:
	var u := Unit.new()
	u.spec = spec
	u.faction = faction
	u.callsign = "%s-%s" % [faction, spec.short_name]
	u.position = pos
	u.speed_kn = speed
	u.ordered_speed_kn = speed
	u.health = spec.health
	return u


func _radar() -> SensorSpec:
	var s := SensorSpec.new()
	s.id = "test_radar"
	s.display_name = "AN/SPS-99 surface search radar (test fit)"
	s.kind = "radar"
	s.range_surface_nm = 40.0
	s.range_air_nm = 200.0
	s.antenna_height_m = 20.0
	return s


func _sonar() -> SensorSpec:
	var s := SensorSpec.new()
	s.id = "test_sonar"
	s.display_name = "Test hull sonar"
	s.kind = "sonar"
	s.passive_sensitivity_nm = 40.0
	s.active_range_nm = 0.0
	s.self_noise_tolerance = 0.6
	s.bearing_accuracy_deg = 1.0
	s.classify_rate = 1.0
	return s


func _harness(observer: Unit, target: Unit) -> Array:
	var um := UnitManager.new()
	um.add_unit(observer)
	um.add_unit(target)
	var tm := TrackManager.new()
	var sm := SensorManager.new()
	sm.unit_manager = um
	sm.track_manager = tm
	sm.rng.seed = 5
	return [um, tm, sm]


func _cleanup(h: Array) -> void:
	h[2].free()
	h[1].free()
	h[0].free()


static func _text(rows: Array) -> String:
	var lines := PackedStringArray()
	for row: Array in rows:
		var line := ""
		for span: Array in row:
			if str(span[0]) != "FLOW" and str(span[0]) != DataDisplay.CELL:
				line += str(span[0])
		lines.append(line)
	return "\n".join(lines)


func _held(faction: String, target: Unit, tm: TrackManager, observer: Unit = null) -> Track:
	var c := SensorContact.make(target, target.position, 0.5, 0.8, 1.0, 10.0, "radar", observer, _radar())
	tm.observe_contact(faction, c, 1.0, 1.0)
	return tm.find_track(faction, target)


# --- Source ---------------------------------------------------------------------------------

func test_radar_plot_names_the_platform_and_the_set() -> void:
	var observer := _unit(_spec("MH-60R"), "BLUE", Vector2.ZERO)
	observer.sensors.append(_radar())
	var target := _unit(_spec("FFG Test"), "RED", Vector2(0.0, 10.0), 12.0)
	var h := _harness(observer, target)
	h[2].run_cycle(1.0)
	var t: Track = h[1].find_track("BLUE", target)
	assert_true(t != null, "the radar holds the contact")
	if t != null:
		assert_eq(t.source, "radar")
		assert_eq(t.source_platform, "MH-60R", "the observing platform's class, which is no secret to its own side")
		assert_eq(t.source_sensor_id, "test_radar")
		assert_eq(t.source_sensor, "AN/SPS-99 surface search radar (test fit)")
		assert_eq(DataDisplay.source_readout(t), "MH-60R SPS-99 surface search radar", "no AN/ prefix and no fit note")
		assert_true(_text(DataDisplay.track_rows(t, observer, 1.0)).contains("SOURCE: MH-60R SPS-99 surface search radar"))
	_cleanup(h)


func test_passive_sonar_bearing_names_the_listener_and_its_array() -> void:
	var listener := _unit(_spec("DDG Listener"), "BLUE", Vector2.ZERO, 4.0)
	listener.radar_on = false
	listener.sensors.append(_sonar())
	var target := _unit(_spec("FFG Noisy"), "RED", Vector2(0.0, 12.0), 16.0)
	var h := _harness(listener, target)
	for i in 3:
		h[2].run_cycle(float(i + 1))
	var t: Track = h[1].find_track("BLUE", target)
	assert_true(t != null, "the array hears the contact")
	if t != null:
		assert_eq(t.source, "sonar_passive")
		assert_eq(t.source_platform, "DDG Listener")
		assert_eq(t.source_sensor_id, "test_sonar")
		assert_eq(DataDisplay.source_readout(t), "DDG Listener Test hull sonar, passive")
	_cleanup(h)


func test_buoys_and_relayed_plots_say_so() -> void:
	var t := Track.new()
	t.source = "sonobuoy"
	t.source_sensor = "Sonobuoy field"
	t.source_sensor_id = "sonobuoy"
	assert_eq(DataDisplay.source_readout(t), "Sonobuoy field")
	var relayed := Track.new()
	relayed.source = "radar"
	assert_eq(DataDisplay.source_readout(relayed), "Link", "a plot no unit of ours made came in over the link")
	relayed.contributors[Unit.new()] = 0.0
	assert_eq(DataDisplay.source_readout(relayed), "Radar", "an older plot without a named set keeps its category")
	assert_eq(DataDisplay.sensor_label("AN/SPY-6(V)1 multifunction radar"), "SPY-6(V)1 multifunction radar", "a variant in brackets is part of the name")


# --- Battle damage assessment ---------------------------------------------------------------

## A hit one of the side's own lookouts reports, the way the effects pass files it.
func _seen_hit(tm: TrackManager, faction: String, weapon: WeaponSpec, target: Unit) -> void:
	tm.pending_effects.clear()
	tm.on_weapon_impact(faction, weapon, target, true)
	var watch := _unit(_spec("Watch"), faction, Vector2(0, 8))
	tm.observe_effect(faction, watch, tm.pending_effects[0], Detection.effect_evidence(watch, tm.pending_effects[0], true, false, tm.now_s), tm.now_s)


func test_own_hit_raises_only_the_shooters_estimate_over_the_class_health() -> void:
	var tm := TrackManager.new()
	var target := _unit(DataDB.platform("rfn_cg_slava"), "RED", Vector2(0, 10))
	var blue := _held("BLUE", target, tm)
	var green := _held("GREEN", target, tm)
	blue.classification = Track.Classification.CLASS_KNOWN
	blue.known_class = "CG Slava"
	var weapon := DataDB.weapon("rgm_84_harpoon")
	tm.on_weapon_impact("BLUE", weapon, target, true)
	# Spec change (observed information): the estimate used to rise with the hit itself, seen or not.
	assert_near(blue.damage_estimate, 0.0, 1e-6, "a hit nobody saw assesses nothing")
	# Spec change (observed information): whose hit it was came from the weapon itself; it is now worked out
	# from a round of our own being due there.
	round_due(blue, weapon.id, tm.now_s)
	_seen_hit(tm, "BLUE", weapon, target)
	var health := DataDB.platform("rfn_cg_slava").health
	assert_near(blue.damage_estimate, 100.0 * weapon.damage / health, 0.01, "damage over the reported class's catalogue health")
	assert_near(green.damage_estimate, 0.0, 1e-6, "a side that did not shoot learns nothing from the hit")
	tm.on_weapon_impact("BLUE", weapon, target, false)
	assert_near(blue.damage_estimate, 100.0 * weapon.damage / health, 0.01, "a miss assesses nothing")
	for i in 10:
		_seen_hit(tm, "BLUE", weapon, target)
	assert_near(blue.damage_estimate, 99.0, 1e-6, "estimated hits cannot confirm a kill")
	assert_true(target.health == DataDB.platform("rfn_cg_slava").health, "assessment never touches or reads the target's health")
	tm.free()


func test_unclassified_contact_is_assessed_against_a_generic_pool() -> void:
	var tm := TrackManager.new()
	var target := _unit(_spec("Secret", 400.0), "RED", Vector2(0, 10))
	var t := _held("BLUE", target, tm)
	assert_true(t.classification < Track.Classification.CLASS_KNOWN)
	var weapon := DataDB.weapon("rgm_84_harpoon")
	# Spec change (observed information): the plot now has to have a round due for the hit to be ours.
	round_due(t, weapon.id, tm.now_s)
	_seen_hit(tm, "BLUE", weapon, target)
	assert_near(t.damage_estimate, 100.0 * weapon.damage / TrackManager.GENERIC_HEALTH, 1e-4, "not the true 400-point pool")
	# Spec change (observed information): this read "25 (est)". An enemy's damage is given in words,
	# with who saw it and how long ago.
	assert_true(_text(DataDisplay.track_rows(t, null, 1.0)).contains("%%DAMAGE: hit, %s (lookout, 1s)" % DataDisplay.damage_band(t.damage_estimate)), _text(DataDisplay.track_rows(t, null, 1.0)))
	tm.free()


func test_a_kill_the_plot_sees_reads_one_hundred() -> void:
	var tm := TrackManager.new()
	var target := _unit(_spec("FFG Test"), "RED", Vector2(0, 10))
	var t := _held("BLUE", target, tm)
	tm.on_unit_destroyed(target, "BLUE")
	# Spec change (observed information): a held plot used to be marked by the loss itself.
	assert_near(t.damage_estimate, 0.0, 1e-6, "the loss alone tells the plot nothing")
	var watch := _unit(_spec("Watch"), "BLUE", Vector2(0, 8))
	tm.observe_effect("BLUE", watch, tm.pending_effects[0], Detection.effect_evidence(watch, tm.pending_effects[0], true, false, 0.0), 0.0)
	assert_near(t.damage_estimate, 100.0, 1e-6)
	_seen_hit(tm, "BLUE", DataDB.weapon("rgm_84_harpoon"), target)
	assert_eq(t.damage_estimate, 100.0, "a later impact report cannot undo a confirmed kill")
	tm.free()


func test_estimated_damage_does_not_stop_an_attack_on_a_surviving_contact() -> void:
	var tm := TrackManager.new()
	var target := _unit(_spec("Unknown carrier", 1000.0), "RED", Vector2(0, 10))
	var t := _held("BLUE", target, tm)
	t.identity = "HOSTILE"
	t.domain = "surface"
	var weapon := WeaponSpec.new()
	weapon.id = "test_asm"
	weapon.damage = 200.0  # exceeds the unclassified contact's assumed 100-point pool
	weapon.max_range_nm = 60.0
	var shooter := _unit(_spec("DDG Test"), "BLUE", Vector2.ZERO)
	shooter.weapons.append(weapon)
	shooter.magazines[weapon.id] = 4
	_seen_hit(tm, "BLUE", weapon, target)
	assert_true(Combat.check_engagement(shooter, weapon, t).ok, "the estimate alone does not end engagement")
	assert_eq(UnitManager.attack_rejection(shooter, t), "")
	see_destroyed(t)
	assert_eq(Combat.check_engagement(shooter, weapon, t).reason, "TARGET DESTROYED")
	assert_eq(UnitManager.attack_rejection(shooter, t), "Target destroyed")
	tm.free()


func test_simulation_wires_impacts_into_the_plot() -> void:
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	var target := _unit(_spec("FFG Test"), "RED", Vector2(0, 10))
	var t := _held("BLUE", target, sim.track_manager)
	var weapon := WeaponSpec.new()
	weapon.damage = 50.0
	sim.weapon_manager.weapon_impact.emit("BLUE", weapon, target, true)
	# Spec change (observed information): both signals used to move the estimate. They now leave an
	# effect for somebody to notice.
	assert_eq(sim.track_manager.pending_effects.size(), 1, "Simulation connects WeaponManager.weapon_impact")
	assert_eq(sim.track_manager.pending_effects[0]["kind"], "hit")
	sim.weapon_manager.unit_destroyed.emit(target, "BLUE")
	assert_eq(sim.track_manager.pending_effects.map(func(e: Dictionary) -> String: return e["kind"]), ["sunk"], "and unit_destroyed")
	assert_eq(t.damage_estimate, 0.0)
	sim.free()


# --- Course and speed -----------------------------------------------------------------------

func test_held_kinematics_read_plainly() -> void:
	var t := Track.new()
	t.id = "T1201"
	t.identity = "HOSTILE"
	t.has_kinematics = true
	t.course_deg = 162.0
	t.speed_kn = 17.0
	t.position_error_nm = 0.4
	var text := _text(DataDisplay.track_rows(t, null, 0.0))
	assert_true(text.contains("COURSE: 162   SPEED: 17 KTS"), text)
	assert_true(text.contains("%DAMAGE: not assessed"), "no reported hit is not proof of an undamaged hull")
	assert_true(not text.contains("162 (est)") and not text.contains("KTS (est)"))
	assert_true(text.contains("POSITION: +/-0.4 nm"), "the position row states the uncertainty")


# --- Hover ----------------------------------------------------------------------------------

func test_hovered_contact_reads_out_only_with_nothing_hooked() -> void:
	var tm := TrackManager.new()
	var target := _unit(_spec("FFG Test"), "RED", Vector2(4, 4))
	var t := _held("BLUE", target, tm)
	var other_target := _unit(_spec("FFG Other"), "RED", Vector2(-30, -30))
	var other := _held("BLUE", other_target, tm)
	var map := TacticalMap.new()
	map.track_manager = tm
	map.player_faction = "BLUE"
	var simulation := Simulation.new()
	var display := DataDisplay.new()
	display.map = map
	display.simulation = simulation
	assert_eq(map.hovered_track(), null, "no cursor on the chart, no hover")
	var mission := _text(display.build_rows())
	map._mouse_inside = true
	map._mouse = map.world_to_screen(t.position)
	assert_eq(map.hovered_track(), t)
	var hover := _text(display.build_rows())
	assert_true(hover.contains("TRACK #: %s" % DataDisplay.track_number_for_track(t)), "the hovered contact fills the display")
	map._mouse = map.world_to_screen(t.position) + Vector2(200, 200)
	assert_eq(map.hovered_track(), null)
	assert_eq(_text(display.build_rows()), mission, "moving off restores the mission page")
	map._mouse = map.world_to_screen(t.position)
	map.menu_open = true
	assert_eq(map.hovered_track(), null, "an open menu owns the cursor")
	map.menu_open = false
	map.select_track(other)
	assert_eq(map.inspection_track(), other)
	assert_true(_text(display.build_rows()).contains("TRACK #: %s" % DataDisplay.track_number_for_track(other)), "an inspected contact outranks the hover")
	map.select_track(null)
	var shooter := _unit(DataDB.platform("usn_ddg_burke_iii"), "BLUE", Vector2(50, 50))
	for sensor_id in shooter.spec.sensor_ids:
		shooter.sensors.append(DataDB.sensor(sensor_id))
	map.select_units([shooter])
	assert_true(not _text(display.build_rows()).contains("TRACK #: %s" % DataDisplay.track_number_for_track(t)), "a hooked platform outranks the hover")
	display.free()
	map.free()
	simulation.free()
	tm.free()


# --- F7 -------------------------------------------------------------------------------------

func test_reference_entry_comes_from_the_reported_class() -> void:
	var t := Track.new()
	t.truth = _unit(DataDB.platform("usn_ddg_burke_iii"), "RED", Vector2.ZERO)
	assert_eq(PlatformLibrary.entry_for_track(t), null, "an unclassified contact has no entry")
	t.classification = Track.Classification.SURFACE
	t.domain = "surface"
	assert_eq(PlatformLibrary.entry_for_track(t), null, "a domain is not a class")
	t.classification = Track.Classification.CLASS_KNOWN
	t.known_class = "CG Slava"
	var modern := PlatformLibrary.entry_for_track(t, "usn_ddg_burke_iii")
	var period := PlatformLibrary.entry_for_track(t, "cw90_ticonderoga")
	assert_true(modern != null and modern.id == "rfn_cg_slava", "the reported class, never the unit under the track")
	assert_true(period != null and period.id == "cw90_slava", "a shared class name resolves in the mission's own catalogue")
	assert_eq(DataDB.platform_by_short_name("No Such Class"), null)
	var burke := DataDB.platform("usn_ddg_burke_iii")
	assert_eq(DataDB.platform_by_short_name(burke.short_name), burke, "an unshared short name finds its class")
	assert_eq(PlatformLibrary.entry_for_track(null), null)


func test_old_contact_kinematics_and_freshness_are_explicit() -> void:
	var t := Track.new()
	t.classification = Track.Classification.CLASS_KNOWN
	t.known_class = "FFG Test"
	t.last_seen_time = 10.0
	t.has_kinematics = true
	t.course_deg = 90.0
	t.speed_kn = 12.0
	t.status = Track.Status.STALE
	var text := _text(DataDisplay.track_rows(t, null, 130.0))
	assert_true(text.contains("PLOT: STALE - last report 2m ago"), text)
	assert_true(text.contains("LAST COURSE: 090"), "old kinematics must not imply a fresh observation")
	t.status = Track.Status.LOST
	assert_eq(DataDisplay.plot_text(t, 130.0), "LOST - last report 2m ago")
	t.status = Track.Status.ACTIVE
	t.reported = true
	assert_eq(DataDisplay.plot_text(t, 15.0), "CONTACT REPORT - 5s ago", "an external report is not a live sensor plot")
	t.reported = false
	assert_eq(DataDisplay.plot_text(t, 15.0), "LIVE - updated 5s ago")


func test_bearing_only_and_unassessed_damage_do_not_imply_measured_facts() -> void:
	var t := Track.new()
	t.bearing_only = true
	t.has_kinematics = true
	t.speed_kn = 99.0
	var text := _text(DataDisplay.track_rows(t, _unit(_spec("Own"), "BLUE", Vector2.ZERO), 0.0))
	assert_true(text.contains("range unresolved"))
	assert_true(not text.contains("99 KTS") and not text.contains("RANGE:"), "a bearing-only datum supplies neither speed nor measured range")
	assert_eq(DataDisplay.damage_text(t), "not assessed")
	t.damage_estimate = 35.0
	# Spec change (observed information): this read "35 (est)", a percentage with no source.
	assert_eq(DataDisplay.damage_text(t), "moderate damage (earlier report)", "an estimate with no source says as much")


func test_scaled_readout_wraps_coloured_long_text_without_losing_words() -> void:
	var text := "A very long aircraft class with an unusually lengthy sensor description"
	var spans := [["CLASS: ", DataDisplay.LABEL], [text, DataDisplay.VALUE]]
	var font := UITheme.data_font()
	var wrapped := DataDisplay.wrap_spans(spans, font, 14, 220.0)
	assert_true(wrapped.size() >= 3, "the 125% narrow pane must reflow its long class")
	var recovered := PackedStringArray()
	for line: Array in wrapped:
		var width := 0.0
		var line_text := ""
		for span: Array in line:
			width += font.get_string_size(str(span[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			line_text += str(span[0])
			assert_true(span[1] in [DataDisplay.LABEL, DataDisplay.VALUE], "colours are retained across line breaks")
		assert_true(width <= 220.01, "a wrapped line stays inside its available width")
		recovered.append(line_text.strip_edges())
	assert_eq(" ".join(recovered), "CLASS: " + text)
	var identifier := "UNCORROBORATEDCONTACTIDENTIFIERWITHOUTSPACES"
	var narrow := DataDisplay.wrap_spans([[identifier, DataDisplay.VALUE]], font, 14, 80.0)
	assert_eq(DataDisplay.rows_text(narrow).replace("\n", ""), identifier, "even unbroken identifiers are preserved")


func test_readout_summary_prioritizes_orders_and_uncertainty_without_mutating_details() -> void:
	var rows := [[["Own ship", DataDisplay.TITLE]], DataDisplay._kv("CLASS", "Long class name"), DataDisplay._kv("ORDERS", "Evading"), DataDisplay._kv("DEFENCE", "Missile inbound"), DataDisplay._kv("SENSORS", "Listening")]
	var original := rows.duplicate(true)
	var summary := DataDisplay.summary_rows(rows)
	assert_eq(summary[1], rows[3], "defensive action survives when the summary is short")
	assert_eq(summary[2], rows[2], "current orders precede long equipment names")
	assert_eq(rows, original, "the full details retain their familiar ordering")
	assert_eq(summary.size(), rows.size(), "prioritization never deletes information")


func test_readout_plain_text_excludes_layout_markers_and_keeps_every_weapon() -> void:
	var rows := [[["WEAPONS:", DataDisplay.LABEL]], [["Harpoon", DataDisplay.VALUE], [" 8", DataDisplay.WHITE], [DataDisplay.CELL, ""]], [["Protect the convoy", DataDisplay.VALUE], ["FLOW", ""]]]
	assert_eq(DataDisplay.rows_text(rows), "WEAPONS:\nHarpoon 8\nProtect the convoy")


func test_contact_readout_separates_class_confidence_from_identity_evidence() -> void:
	var t := Track.new()
	t.identity = "UNKNOWN"
	t.class_evidence = "Passive acoustic signature"
	t.identity_evidence = "Awaiting identification"
	var text := DataDisplay.rows_text(DataDisplay.track_rows(t, null, 0.0))
	assert_true(text.contains("IDENTITY: UNKNOWN"))
	assert_true(text.contains("CLASSIFICATION: " + t.class_confidence_text()))
	assert_true(text.contains("CLASS EVIDENCE: Passive acoustic signature"))
	assert_true(text.contains("IDENTITY EVIDENCE: Awaiting identification"))


func test_disconnected_submarine_displays_last_report_not_live_state() -> void:
	var u := _unit(DataDB.platform("fra_ssn_suffren"), "BLUE", Vector2.ZERO)
	u.comms_enabled = true
	u.depth_m = 100.0
	u.heading_deg = 90.0
	u.speed_kn = 5.0
	SubmarineComms.initialize(u, 0.0)
	u.heading_deg = 180.0
	u.speed_kn = 22.0
	u.depth_m = 220.0
	u.health = u.spec.health * 0.5
	var text := DataDisplay.rows_text(DataDisplay.unit_rows(u))
	assert_true(text.contains("LAST COURSE: 090   SPEED: 5 KTS"))
	assert_true(text.contains("LAST DEPTH: 328 FT"))
	assert_true(text.contains("LAST %DAMAGE: 0"))
	assert_true(not text.contains("SENSORS:") and not text.contains("WEAPONS:"), "onboard changes wait for a report")
	assert_true(text.contains("queued for next check-in"))
	var ship := _unit(DataDB.platform("usn_ddg_burke_iii"), "BLUE", Vector2.ONE, 16)
	ship.heading_deg = 245
	text = DataDisplay.rows_text(DataDisplay.group_rows([ship, u]))
	assert_true(text.contains("245  16 KTS"))
	assert_true(text.contains("LAST REPORT  090  5 KTS"))
	assert_true(not text.contains("180  22 KTS"), "adding an escort cannot reveal the boat's unreported movement")
	u.depth_m = 0.0
	text = DataDisplay.rows_text(DataDisplay.group_rows([ship, u]))
	assert_true(text.contains("180  22 KTS") and not text.contains("LAST REPORT"), "after check-in the group reads live course and speed")


func test_reference_basing_matches_the_flight_deck() -> void:
	assert_eq(PlatformLibrary.basing_options(DataDB.platform("rfn_mpa_tu142")), PackedStringArray(["Airfield"]))
	assert_eq(PlatformLibrary.basing_options(DataDB.platform("cw90_f14a")), PackedStringArray(["Airfield", "Catapult carrier"]))
	var helicopter := PlatformLibrary.basing_options(DataDB.platform("usn_helo_mh60r"))
	assert_true(helicopter.has("Airfield") and helicopter.has("Helicopter deck") and helicopter.has("Catapult carrier"))


func test_large_selection_shows_totals_and_retains_all_names_in_details() -> void:
	var map := TacticalMap.new()
	var sim := Simulation.new()
	var display := DataDisplay.new()
	display.map = map
	display.simulation = sim
	var units: Array[Unit] = []
	for i in FleetOverview.DETAIL_LIMIT:
		units.append(_unit(_spec("Ferry " + str(i)), "BLUE", Vector2.ZERO))
	map.select_units(units)
	display.refresh()
	assert_true(not display._fleet_summary and display._rows.size() == 1 + units.size())
	var boat := _unit(_spec("Boat"), "BLUE", Vector2.ZERO)
	boat.spec.domain = "subsurface"
	var flight := _unit(_spec("Flight"), "BLUE", Vector2.ZERO)
	flight.spec.domain = "air"
	flight.flight_state = Unit.FlightState.STOWED
	units.append(boat)
	units.append(flight)
	map.select_units(units)
	display.refresh()
	assert_true(display._fleet_summary and display._rows.size() < 10)
	assert_true(display.accessibility_description.contains("SUBMARINES  1"))
	assert_true(display.accessibility_description.contains("ON DECK / BASE  1"))
	flight.flight_state = Unit.FlightState.AIRBORNE
	display.refresh()
	assert_true(display.accessibility_description.contains("IN FLIGHT: 1"))
	var full := display.build_rows()
	assert_eq(full.size(), units.size() + 1)
	var details := DataDisplay.rows_text(full)
	for u: Unit in units:
		assert_true(details.contains(u.callsign))
	display.free()
	sim.free()
	map.free()

extends TestCase
## The command screen's text: the data display's rows, the radio net's lines, the status boards'
## comms history and the right-click menus. All of it is built from data, so it is checked here
## without a renderer.


func _unit(platform_id := "usn_ddg_burke_iii", faction := "BLUE", position := Vector2.ZERO) -> Unit:
	var u := Unit.new()
	u.spec = DataDB.platform(platform_id)
	u.faction = faction
	u.position = position
	u.health = u.spec.health
	u.callsign = "USS Test"
	for sensor_id in u.spec.sensor_ids:
		u.sensors.append(DataDB.sensor(sensor_id))
	for wid in u.spec.weapon_loadout:
		var spec := DataDB.weapon(str(wid))
		if spec != null:
			u.weapons.append(spec)
			u.magazines[spec.id] = int(u.spec.weapon_loadout[wid])
	return u


func _track(id: String, identity: String, position: Vector2) -> Track:
	var t := Track.new()
	t.id = id
	t.owner_faction = "BLUE"
	t.identity = identity
	t.position = position
	return t


static func _text(rows: Array) -> String:
	var lines := PackedStringArray()
	for row: Array in rows:
		var line := ""
		for span: Array in row:
			if str(span[0]) != "FLOW" and str(span[0]) != DataDisplay.CELL:
				line += str(span[0])
		lines.append(line)
	return "\n".join(lines)


func test_track_numbers_are_four_digits_for_contacts_and_own_units() -> void:
	var t := _track("T1007", "HOSTILE", Vector2.ZERO)
	assert_eq(DataDisplay.track_number_for_track(t), "1007", "the data display quotes the chart's number")
	assert_eq(DataDisplay.track_number_for_track(t), MapSymbols.track_number(t.id))


func test_own_unit_rows_read_like_the_data_display() -> void:
	var u := _unit()
	u.id = 0
	u.heading_deg = 325.4
	u.speed_kn = 17.6
	var text := _text(DataDisplay.unit_rows(u, null, "0001"))
	assert_true(text.begins_with("USS Test\n"), "the name is the title line")
	assert_true(text.contains("CLASS: %s" % u.spec.display_name.to_upper()), "class in capitals")
	assert_true(text.contains("TRACK #: 0001"))
	assert_true(text.contains("COURSE: 325"), "course is three digits")
	assert_true(text.contains("SPEED: 18 KTS"))
	assert_true(text.contains("%DAMAGE: 0"))
	assert_true(text.contains("ORDERS: "))
	if not u.weapons.is_empty():
		assert_true(text.contains("WEAPONS:"), "an armed ship lists its weapons")
		assert_true(text.contains("%s %d" % [u.weapons[0].compact_name(), u.magazine_count(u.weapons[0].id)]), "weapons read short name and count")


func test_every_weapon_has_a_short_name_that_fits_a_cell() -> void:
	for w: WeaponSpec in DataDB.all_weapons():
		assert_true(w.short_name != "", "%s has a short name for the data display" % w.id)
		assert_true(w.short_name.length() <= 11, "%s's short name '%s' fits a cell" % [w.id, w.short_name])
		assert_eq(w.compact_name(), w.short_name)


func test_weapons_are_listed_by_job_farthest_first() -> void:
	var names: Array = []
	for w: WeaponSpec in DataDisplay.weapons_by_job(_unit("usn_ddg_burke_iii")):
		names.append(w.short_name)
	assert_eq(names, ["Tomahawk", "SM-6", "SM-2", "ESSM", "Phalanx", "Mk 45", "ASROC"], "strike, air defence by reach, close-in, gun, anti-submarine")
	var rows := DataDisplay.unit_rows(_unit("pla_ddg_type055"))
	var cells := 0
	for row: Array in rows:
		if str(row[row.size() - 1][0]) == DataDisplay.CELL:
			cells += 1
	assert_eq(cells, 9, "every one of the Type 055's nine systems gets a cell; the display decides what fits")


func test_the_weapons_grid_never_drops_a_system_silently() -> void:
	assert_eq(DataDisplay.grid_fit(9, 2, 5), {"shown": 9, "more": 0, "lines": 5}, "nine in two columns take five lines")
	assert_eq(DataDisplay.grid_fit(9, 3, 5), {"shown": 9, "more": 0, "lines": 3})
	assert_eq(DataDisplay.grid_fit(9, 2, 4), {"shown": 7, "more": 2, "lines": 4}, "short of room, the last cell says how many more")
	assert_eq(DataDisplay.grid_fit(4, 2, 0), {"shown": 0, "more": 4, "lines": 0})
	assert_eq(DataDisplay.grid_columns(300.0), 2, "a narrow pane takes two columns")
	assert_eq(DataDisplay.grid_columns(584.0), 3, "the pane at 1600 x 900 takes three")
	assert_eq(DataDisplay.grid_columns(120.0), 1)
	assert_eq(DataDisplay.grid_columns(1000.0), DataDisplay.MAX_COLUMNS)


func test_course_and_speed_share_a_line() -> void:
	var u := _unit()
	u.heading_deg = 90.0
	u.speed_kn = 16.0
	var lines := _text(DataDisplay.unit_rows(u)).split("\n")
	assert_true(lines.has("COURSE: 090   SPEED: 16 KTS"), "one line, so the weapons have one more")


func test_the_weapons_line_states_reach_one_figure_per_job() -> void:
	var text := _text(DataDisplay.unit_rows(_unit("usn_ddg_burke_iii")))
	var head := ""
	for line in text.split("\n"):
		if line.begins_with("WEAPONS:"):
			head = line
	assert_true(head != "", "an armed ship has a weapons head")
	# SM-6 is the farthest air-defence round, Tomahawk the farthest strike, Phalanx the close-in mount.
	assert_true(head.contains("STRIKE 250"), head)
	assert_true(head.contains("AAW 100"), head)
	assert_true(head.contains("CIWS 1.2"), head)
	assert_true(head.contains("GUN 13"), head)
	assert_true(head.contains("ASW 12"), head)
	assert_true(head.ends_with(" NM"), "the unit is stated once, at the end")


func test_a_hull_with_asw_rockets_and_tubes_states_one_anti_submarine_reach() -> void:
	# The Type 055 carries rocket-thrown Yu-8 and tube-launched Yu-7: one ASW figure, the farther,
	# and no separate TORP, or the reach line wraps and pushes weapon cells behind +MORE.
	var head := ""
	for line in _text(DataDisplay.unit_rows(_unit("pla_ddg_type055"))).split("\n"):
		if line.begins_with("WEAPONS:"):
			head = line
	assert_true(head.contains("ASW 16"), head)
	assert_true(not head.contains("TORP"), head)


func test_a_hull_with_one_close_in_gun_reads_as_exactly_that() -> void:
	var head := ""
	for line in _text(DataDisplay.unit_rows(_unit("rn_cvf_queen_elizabeth"))).split("\n"):
		if line.begins_with("WEAPONS:"):
			head = line
	assert_eq(head.strip_edges(), "WEAPONS:  CIWS 1.2 NM", "no strike, no missile defence, and the display says so")


func test_reach_leaves_out_jobs_the_hull_cannot_do_and_the_head_stays_one_row() -> void:
	var rows := DataDisplay.unit_rows(_unit("usn_ddg_burke_iii"))
	var heads := 0
	for row: Array in rows:
		if str(row[0][0]) == "WEAPONS:":
			heads += 1
	assert_eq(heads, 1, "reach shares the WEAPONS: row, so a long weapon list is no shorter of room than before")
	assert_eq(DataDisplay.reach_spans(_unit("cw90_merchant")), [], "an unarmed hull states no reach")
	# A close-in mount's reach is a mile and a bit; rounding it to a whole number would read as 1 nm.
	var spans := DataDisplay.reach_spans(_unit("rn_cvf_queen_elizabeth"))
	assert_eq(str(spans[1][0]), "1.2", "a tenth is kept where the reach is not a whole number of miles")
	assert_eq(str(DataDisplay.reach_spans(_unit("usn_cg_ticonderoga"))[1][0]), "250", "a whole number of miles prints as one")


func test_damage_and_casualties_are_flagged_in_red() -> void:
	var u := _unit()
	u.health = u.spec.health * 0.6
	u.fire = 0.3
	var rows := DataDisplay.unit_rows(u)
	var found := false
	for row: Array in rows:
		if str(row[0][0]).begins_with("%DAMAGE"):
			found = true
			assert_eq(str(row[1][1]), DataDisplay.ALERT, "damage above zero is red")
			assert_eq(str(row[1][0]), "40")
			assert_true(_text([row]).contains("FIRE"), "a fire is shown on the damage line")
	assert_true(found)


func test_orders_text_describes_what_the_unit_is_doing() -> void:
	var u := _unit()
	u.ordered_speed_kn = 0.0
	assert_eq(DataDisplay.orders_text(u), "Hold position")
	var manager := UnitManager.new()
	manager.add_unit(u)
	u.speed_kn = 15.0
	u.ordered_speed_kn = 15.0
	u.heading_deg = 85.0
	assert_true(manager.issue_order(u, Order.set_course(90)))
	manager.tick(0.25)
	assert_true(u.heading_deg > 85.0 and u.heading_deg < 89.5)
	assert_eq(DataDisplay.orders_text(u), "Turning to 090")
	for tick in 80:
		manager.tick(0.25)
	assert_eq(DataDisplay.orders_text(u), "Steady on 090")
	assert_true(manager.issue_order(u, Order.stop()))
	manager.tick(0.25)
	assert_true(u.speed_kn > 0.1)
	assert_eq(DataDisplay.orders_text(u), "Stopping")
	for tick in 1200:
		manager.tick(0.25)
		if u.speed_kn == 0.0:
			break
	assert_eq(u.speed_kn, 0.0)
	assert_eq(DataDisplay.orders_text(u), "Hold position")
	manager.free()
	u.waypoints.append(Vector2(10, 10))
	assert_eq(DataDisplay.orders_text(u), "Transit (1 wpt)")


func test_orders_text_drops_completed_weapon_engagements() -> void:
	var u := _unit()
	u.ordered_speed_kn = 0.0
	var manager := WeaponManager.new()
	var w := Weapon.new()
	w.shooter = u
	w.target_track = _track("T1001", "HOSTILE", Vector2(10, 0))
	manager.in_flight.append(w)
	assert_eq(DataDisplay.orders_text(u, manager), "Engage track 1001")
	w.phase = Weapon.Phase.DEAD
	assert_eq(DataDisplay.orders_text(u, manager), "Hold position", "a completed round no longer masks the ship's orders")
	manager.free()


func test_contact_rows_never_read_truth() -> void:
	var truth := _unit("usn_ddg_burke_iii", "RED")
	truth.callsign = "SECRET NAME"
	var t := _track("T1001", "UNKNOWN", Vector2(12, 0))
	t.truth = truth
	var ref := _unit()
	var text := _text(DataDisplay.track_rows(t, ref, 0.0))
	assert_true(not text.contains("SECRET NAME"), "an unidentified contact is described only as held")
	assert_true(text.contains("TRACK #: 1001"))
	assert_true(text.contains("IDENTITY: UNKNOWN"))
	assert_true(text.contains("RANGE: ~12.0 nm"), "estimated range from the hooked own unit")


func test_bearing_only_contacts_claim_no_range() -> void:
	var t := _track("T1002", "HOSTILE", Vector2(0, 30))
	t.bearing_only = true
	t.tma_quality = 0.1
	var text := _text(DataDisplay.track_rows(t, _unit(), 0.0))
	assert_true(text.contains("bearing only"))
	assert_true(not text.contains("RANGE:"), "a passive bearing is not a measured range")
	assert_true(text.contains("BEARING: "))


func test_radio_lines_name_the_speaker() -> void:
	var u := _unit()
	assert_eq(RadioNet.format_line("Missile away", u), "USS Test: Missile away")
	assert_eq(RadioNet.format_line("USS Test recovered", u), "USS Test recovered", "no doubled callsign")
	assert_eq(RadioNet.format_line("Objective complete", null), "Objective complete")
	var t := _track("T1003", "HOSTILE", Vector2.ZERO)
	assert_eq(RadioNet.format_line("new contact", t), "T1003 UNK: new contact", "a contact goes by what the plot holds")


func test_radio_net_keeps_history_and_lights_the_lamp_for_warnings() -> void:
	var net := RadioNet.new()
	var display := DataDisplay.new()
	net.display = display
	var heard: Array = []
	net.logged.connect(func(text: String, severity: String) -> void: heard.append([text, severity]))
	net.flash("Contact lost")
	net.flash("Vampire, vampire", "alert")
	assert_eq(net.history.size(), 2)
	assert_true(net.history[0].ends_with("Vampire, vampire"), "newest first")
	assert_eq(display.unread_alerts, 1, "only warnings and alerts light the lamp")
	assert_eq(heard.size(), 2, "every line reaches the event log")
	net.set_alert("MISSILE INBOUND - 2 - 34 s")
	assert_eq(display.threat_text, "MISSILE INBOUND - 2 - 34 s")
	net.clear()
	assert_eq(display.unread_alerts, 0)
	assert_eq(display.threat_text, "")
	display.free()


func test_status_boards_keep_escaped_comms_history() -> void:
	var boards := StatusBoards.new()
	boards.add_message("Plain line")
	boards.add_message("Line with [brackets]", "alert")
	assert_eq(boards.message_count(), 2)
	boards.clear_messages()
	assert_eq(boards.message_count(), 0)
	boards.free()


static func _flatten(items: Array) -> Array:
	var out: Array = []
	for it: Dictionary in items:
		if it.get("separator", false):
			continue
		out.append(it)
		if it.has("children"):
			out.append_array(_flatten(it["children"]))
	return out


static func _find(items: Array, text: String) -> Dictionary:
	for it: Dictionary in _flatten(items):
		if str(it.get("text", "")) == text:
			return it
	return {}


func test_orders_menu_offers_what_the_selection_can_do() -> void:
	var u := _unit()
	var items := CdsMenus.orders_items([u], null, true, true)
	assert_true(not _find(items, "Speed").is_empty(), "a ship has speed orders")
	assert_true(not _find(items, "Flank").is_empty())
	assert_true(_find(items, "Depth").is_empty(), "a surface ship has no depth menu")
	assert_true(_find(items, "Engage with").is_empty(), "no engage menu without a hooked contact")
	var radar := _find(items, "Radar off")
	assert_eq(radar["action"]["kind"], "order")
	assert_eq((radar["action"]["order"] as Order).type, Order.Type.SILENCE_RADAR)
	var free := _find(items, "Free")
	assert_eq(int(free["checked"]), 1, "the current weapons state is ticked")


func test_repair_menu_routes_a_ship_order_and_the_readout_tracks_progress() -> void:
	var u := _unit()
	u.components["propulsion"] = 0.25
	u.components["sensors"] = 0.3
	var menu := _find(CdsMenus.orders_items([u], null, true, true), "Repair priority")
	var order: Order = _find(menu.children, "Propulsion").action.order
	var units := UnitManager.new()
	assert_true(units.issue_order(u, order))
	assert_eq(u.repair_priority, "propulsion")
	assert_true(order.describe().contains("PROPULSION"))
	menu = _find(CdsMenus.orders_items([u], null, true, true), "Repair priority")
	assert_eq(_find(menu.children, "Propulsion").checked, 1)
	assert_true(_text(DataDisplay.unit_rows(u)).contains("REPAIRS: Propulsion 25% first · Sensors 30%"))
	u.fire = 0.5
	assert_true(_text(DataDisplay.unit_rows(u)).contains("REPAIRS: On hold"))
	assert_true(not units.issue_order(u, Order.set_repair_priority("invalid")))
	var aircraft := _unit()
	aircraft.spec = PlatformSpec.new()
	aircraft.spec.domain = "air"
	assert_true(_find(CdsMenus.orders_items([aircraft], null, true, true), "Repair priority").is_empty())
	assert_true(not units.issue_order(aircraft, order))
	units.free()


func test_orders_menu_is_disabled_for_platforms_not_under_command() -> void:
	var u := _unit()
	var items := CdsMenus.orders_items([u], null, false, false)
	assert_true(_find(items, "Speed").is_empty(), "no movement orders for a platform you cannot move")
	assert_true(bool(_find(items, "EMCON")["disabled"]), "state orders are greyed rather than hidden")


func test_engage_menu_lists_suitable_weapons_with_salvo_sizes() -> void:
	var shooter := _unit()
	var target := _track("T1004", "HOSTILE", Vector2(20, 0))
	target.domain = "surface"
	target.classification = Track.Classification.SURFACE
	var items := CdsMenus.engage_items([shooter], target, true)
	assert_true(str(items[0]["text"]).begins_with("Track 1004"), "the menu is titled with the track number")
	var engage := _find(items, "Engage with")
	assert_true(not engage.is_empty())
	var weapons: Array = engage["children"]
	assert_eq(weapons.size(), shooter.weapons_for_track(target).size(), "one entry per suitable weapon")
	if not weapons.is_empty():
		var salvos: Array = weapons[0]["children"]
		assert_true(salvos.size() >= 1)
		assert_eq(salvos[0]["action"]["kind"], "engage")
		assert_eq(salvos[0]["action"]["track"], target)


func test_contact_inspection_shows_contact_and_retains_commanded_shooter() -> void:
	var shooter := _unit()
	var target := _track("T1094", "UNKNOWN", Vector2(20, 0))
	var map := TacticalMap.new()
	var simulation := Simulation.new()
	var display := DataDisplay.new()
	display.map = map
	display.simulation = simulation
	map.select_units([shooter])
	map.select_track(target)
	assert_eq(map.selected, [shooter], "inspection must not drop the shooter needed for engagement")
	assert_eq(map.inspection_track(), target)
	var text := _text(display.build_rows())
	assert_true(text.contains("TRACK #: 1094"), "the clicked contact drives the visible pane")
	assert_true(text.contains("COMMAND: USS Test"), "the retained command selection is explicit")
	assert_true(text.contains("IDENTITY: UNKNOWN"), "a held contact is described at its known quality")
	map.select_units(map.selected)
	assert_eq(map.selected, [shooter], "reselecting the retained shooter preserves its command group")
	assert_eq(map.inspection_track(), null)
	assert_true(_text(display.build_rows()).begins_with("USS Test\n"), "clicking back restores the own-platform data")
	assert_eq(map.selected_track, target, "inspecting the shooter keeps its target ready")
	map.select_track(target)
	assert_eq(map.inspection_track(), target, "reclicking the same target after viewing a shooter inspects it again")
	target.status = Track.Status.LOST
	map._prune_selection()
	assert_eq(map.inspection_track(), null, "a lost track cannot retain inspection focus")
	assert_true(_text(display.build_rows()).begins_with("USS Test\n"), "losing the target returns to the shooter")
	display.free()
	map.free()
	simulation.free()


func test_quick_engagement_exposes_finite_shooter_orders_without_nested_menu() -> void:
	var shooter := _unit()
	var target := _track("T1095", "HOSTILE", Vector2(20, 0))
	target.domain = "surface"
	target.classification = Track.Classification.SURFACE
	var before := shooter.magazines.duplicate()
	var items := CdsMenus.engage_items([shooter], target, true)
	var attack: Dictionary = items[1]
	assert_true(str(attack["text"]).begins_with("Attack track 1095"), "the first command is the standing attack")
	assert_eq(attack["action"]["kind"], "attack")
	assert_eq(attack["action"]["track"], target)
	var with_weapons := _find(items, "Attack with")
	assert_eq((with_weapons["children"] as Array).size(), shooter.weapons_for_track(target).size(), "a chosen-weapon attack per suitable weapon")
	assert_eq(with_weapons["children"][0]["action"]["kind"], "attack")
	assert_true(str(with_weapons["children"][0]["action"]["weapon"]) != "")
	var direct: Dictionary = items[3]
	assert_true(str(direct["text"]).begins_with("Fire "), "then the direct, visibly quantified finite salvo")
	assert_eq(direct["action"]["kind"], "unit_orders")
	var pair: Array = direct["action"]["pairs"][0]
	var order: Order = pair[1]
	assert_eq(pair[0], shooter)
	assert_eq(order.type, Order.Type.ENGAGE)
	assert_eq(order.track, target)
	assert_true(order.salvo > 0 and order.salvo <= shooter.magazine_count(order.weapon_id))
	assert_eq(shooter.magazines, before, "opening the menu cannot spend or reserve a round")
	assert_true(not _find(items, "Engage with").is_empty(), "explicit weapon and salvo choices remain available")


func test_quick_engagement_omits_blocked_shooters_and_caps_each_magazine() -> void:
	var ready := _unit()
	var held := _unit()
	held.roe = Unit.Roe.HOLD
	for id: String in ready.magazines:
		ready.magazines[id] = 1
	var target := _track("T1096", "HOSTILE", Vector2(20, 0))
	target.domain = "surface"
	var direct := CdsMenus.quick_engage_item([held, ready], target)
	assert_true(not bool(direct["disabled"]))
	var pairs: Array = direct["action"]["pairs"]
	assert_eq(pairs.size(), 1, "weapons-hold platforms never get a hidden group-fire order")
	assert_eq(pairs[0][0], ready)
	assert_eq((pairs[0][1] as Order).salvo, 1, "a partial magazine gets only its available round")
	assert_true(str(direct["text"]).contains("Fire 1 ×"))
	assert_true(str(direct["text"]).ends_with("from 1 platform"))


func test_attack_item_is_greyed_with_the_reason_and_counts_able_shooters() -> void:
	var shooter := _unit()
	var neutral := _track("T1090", "NEUTRAL", Vector2(20, 0))
	neutral.domain = "surface"
	var blocked := CdsMenus.attack_item([shooter], neutral)
	assert_true(bool(blocked["disabled"]))
	assert_eq(blocked["tooltip"], "Protected identity")
	assert_eq(blocked["action"], {})
	var hostile := _track("T1091", "HOSTILE", Vector2(20, 0))
	hostile.domain = "surface"
	var held := _unit()
	held.roe = Unit.Roe.HOLD
	var pair := CdsMenus.attack_item([shooter, held], hostile)
	assert_eq(pair["text"], "Attack track 1091 with 1 of 2 platforms", "a group order says how many can carry it out")
	assert_true(not bool(pair["disabled"]))
	var unknown := _track("T1092", "UNKNOWN", Vector2(20, 0))
	var identify := CdsMenus.attack_item([shooter], unknown)
	assert_true(bool(identify["disabled"]))
	assert_eq(identify["tooltip"], "Identify contact first")


func test_orders_text_narrates_the_standing_attack() -> void:
	var u := _unit()
	var t := _track("T1077", "HOSTILE", Vector2(40, 0))
	u.attack_track = t
	u.attack_track_id = t.id
	u.attack_phase = "Intercept track"
	assert_eq(DataDisplay.orders_text(u), "Intercept track 1077")
	u.attack_phase = "Engaging track · 2 rounds away"
	assert_eq(DataDisplay.orders_text(u), "Engage track 1077 · 2 rounds away")
	u.attack_phase = "Attack track · fire control saturated"
	assert_eq(DataDisplay.orders_text(u), "Attack track 1077 · fire control saturated")
	u.attack_phase = "Opening to range"
	assert_eq(DataDisplay.orders_text(u), "Attack track 1077 · opening to range")
	u.attack_track = null
	u.attack_phase = ""
	u.attack_result = "Target destroyed"
	u.ordered_speed_kn = 0.0
	assert_eq(DataDisplay.orders_text(u), "Track 1077: Target destroyed", "the result stays readable until the next order")
	u.clear_attack()
	assert_eq(DataDisplay.orders_text(u), "Hold position")


func test_quick_engagement_gives_visible_reasons_and_preserves_protected_identities() -> void:
	var shooter := _unit()
	var target := _track("T1097", "NEUTRAL", Vector2(20, 0))
	target.domain = "surface"
	var direct := CdsMenus.quick_engage_item([shooter], target)
	assert_true(bool(direct["disabled"]))
	assert_true(str(direct["text"]).to_lower().contains("protected identity"))
	assert_eq(direct["action"], {}, "a blocked entry carries no firing action")
	target.identity = "UNKNOWN"
	shooter.roe = Unit.Roe.TIGHT
	direct = CdsMenus.quick_engage_item([shooter], target)
	assert_true(bool(direct["disabled"]))
	assert_true(str(direct["text"]).to_lower().contains("identify contact"))
	target.identity = "HOSTILE"
	for id: String in shooter.magazines:
		shooter.magazines[id] = 0
	direct = CdsMenus.quick_engage_item([shooter], target)
	assert_true(bool(direct["disabled"]))
	assert_true(str(direct["text"]).to_lower().contains("magazine empty"))


func test_quick_engagement_uses_only_unreserved_rounds_and_firing_supersedes_old_result() -> void:
	var shooter := _unit()
	var target := _track("T1098", "HOSTILE", Vector2(20, 0))
	target.domain = "surface"
	var spec: WeaponSpec = shooter.weapons_for_track(target)[0]
	shooter.weapons = [spec]
	shooter.magazines = {spec.id: 3}
	shooter.investigation_track_id = target.id
	shooter.investigation_result = "Contact identified"
	var weapons := WeaponManager.new()
	assert_true(weapons.launch(shooter, spec, target, 2, 0.0))
	assert_eq(shooter.magazine_count(spec.id), 1, "queued rounds are already reserved out of the free magazine")
	assert_eq(weapons.committed_rounds(shooter, spec, target), 2)
	var direct := CdsMenus.quick_engage_item([shooter], target, weapons)
	var order: Order = direct["action"]["pairs"][0][1]
	assert_eq(order.salvo, 1, "the shortcut cannot recommit a queued round")
	assert_eq(DataDisplay.orders_text(shooter, weapons), "Engage track 1098", "current firing outranks an old investigation report")
	weapons.in_flight.clear()
	assert_true(DataDisplay.orders_text(shooter, weapons).begins_with("Engage ("), "a waiting salvo is still current engagement")
	weapons.free()


func test_cds_menu_reflects_layer_state() -> void:
	var items := CdsMenus.cds_items({"leaders": true, "tags": false, "symbol_mode": 2})
	assert_eq(int(_find(items, "Velocity leaders  [Shift+V]")["checked"]), 1)
	assert_eq(int(_find(items, "Tags  [Shift+I]")["checked"]), 0)
	assert_eq(int(_find(items, "Medium graphic")["checked"]), 1)
	assert_eq(int(_find(items, "NTDS")["checked"]), 0)
	assert_eq(_find(items, "Missions  [M]")["action"]["id"], "missions")


func test_key_commands_board_lists_the_cds_bindings() -> void:
	var keys := " | ".join(KeyCommands.all_keys())
	for binding in ["Space", "G", "F10", "T", "F9 / F11 / F12 / F8", "A", "Tab", "H", "W", "Ctrl+K", "Ctrl+F10", "Right-click", "Shift+right-click"]:
		assert_true(keys.contains(binding), "the key board lists %s" % binding)
	var rows := " | ".join(KeyCommands.all_rows())
	assert_true(rows.contains("Hostile: attack") and rows.contains("Unknown: investigate"), "the board states the right-click defaults the chart delivers")


func test_under_the_layer_is_greyed_with_the_reason_where_there_is_no_layer() -> void:
	var saved: Dictionary = Detection.environment.duplicate()
	Detection.environment["layer_depth_m"] = 0.0
	var boat := _unit("fra_ssn_suffren")
	var items := CdsMenus.orders_items([boat], null, true, true)
	var under := _find(items, "Under the layer")
	assert_true(not under.is_empty(), "a submarine has the preset")
	assert_true(bool(under["disabled"]), "with no layer the preset is greyed rather than silently doing nothing")
	assert_true(str(under["tooltip"]).contains("No layer"), "and says why")
	assert_true(not bool(_find(items, "Patrol")["disabled"]), "the other depths stay available")
	Detection.environment = saved


func test_the_scale_footer_answers_left_and_right_clicks_only() -> void:
	var display := DataDisplay.new()
	display._scale_rect = Rect2(100, 100, 60, 18)
	var steps: Array = []
	display.scale_step_requested.connect(func(step: int) -> void: steps.append(step))
	for button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = true
		e.position = Vector2(120, 108)
		display._gui_input(e)
	assert_eq(steps, [1, -1], "the wheel and middle button do not touch the clock")
	display.free()


func test_reading_the_comms_board_by_any_route_announces_it() -> void:
	var boards := StatusBoards.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(boards)
	for board in 3:
		boards.host(Control.new(), board)
	boards.finish_boards()
	var shown := [0]
	boards.comms_shown.connect(func() -> void: shown[0] += 1)
	boards.open_board(StatusBoards.BOARD_ORDERS)
	assert_eq(shown[0], 0, "the orders board is not the comms board")
	boards._tabs.current_tab = StatusBoards.BOARD_COMMS
	assert_eq(shown[0], 1, "a click on the COMMS tab counts as reading it")
	boards.close_boards()
	boards.open_board(StatusBoards.BOARD_COMMS)
	assert_true(shown[0] >= 2, "so does opening the boards straight onto it")
	boards.queue_free()


func test_chart_replay_holds_only_what_was_plotted_at_the_time() -> void:
	var chart := TacticalMap.new()
	chart.unit_manager = UnitManager.new()
	chart.track_manager = TrackManager.new()
	var boat := _unit("usn_ssn_virginia", "BLUE", Vector2(4, 2))
	boat.depth_m = 120
	chart.unit_manager.add_unit(boat)
	chart.unit_manager.configure_submarine_comms("BLUE", true)
	boat.position = Vector2(8, 8)
	var contact := _track("T1001", "UNKNOWN", Vector2(10, 0))
	contact.truth = _unit("usn_ddg_burke_iii", "RED", Vector2(90, 90))
	var bearing := _track("T1002", "UNKNOWN", Vector2(12, 0))
	bearing.bearing_only = true
	chart.track_manager._tracks["BLUE"] = [contact, bearing]
	var record := AfterAction.PlotRecord.new()
	var radio := RadioNet.new()
	radio.journal.append("First plot")
	record.capture(chart, 120.0, radio)
	var first := record.frames[0]
	assert_eq(first.own, 1)
	assert_eq(first.plots["u:%d" % boat.id].position, Vector2(4, 2), "a silent boat stays at its last report")
	assert_eq(first.bearings, 1)
	assert_eq(first.plots.size(), 2, "a bearing has no position to replay")
	contact.identity = "NEUTRAL"
	contact.position = Vector2(15, 0)
	radio.journal.append("Second plot")
	record.capture(chart, 125.0, radio)
	assert_eq(first.plots["t:T1001"].position, Vector2(10, 0), "later updates and hidden positions cannot change a snapshot")
	assert_eq(first.plots["t:T1001"].frame, MapSymbols.Frame.UNKNOWN)
	assert_eq(first.message, "First plot")
	assert_eq(record.frames.back().plots["t:T1001"].frame, MapSymbols.Frame.NEUTRAL)
	contact.status = Track.Status.LOST
	record.capture(chart, 126.5, radio, true)
	assert_eq(record.frames.back().plots.size(), 1, "a lost track disappears, even on a partial final step")
	var restored := AfterAction.PlotRecord.new()
	assert_true(restored.restore(bytes_to_var(var_to_bytes(record.snapshot())), 126.5))
	var earlier := restored.frames[0]
	assert_eq(earlier.message, "First plot")
	assert_eq(earlier.bearings, 1)
	assert_eq(earlier.own, 1)
	assert_eq(earlier.plots["u:%d" % boat.id].position, Vector2(4, 2))
	assert_eq(earlier.plots["t:T1001"].position, Vector2(10, 0))
	assert_eq(earlier.plots["t:T1001"].frame, MapSymbols.Frame.UNKNOWN)
	assert_eq(restored.frames[1].plots["t:T1001"].frame, MapSymbols.Frame.NEUTRAL)
	assert_true(not restored.frames.back().plots.has("t:T1001"))
	chart.unit_manager.free()
	chart.track_manager.free()
	chart.free()


func test_chart_replay_limits_samples_and_preserves_the_ends_of_long_watches() -> void:
	var chart := TacticalMap.new()
	var record := AfterAction.PlotRecord.new()
	for i in 3600:
		record.capture(chart, 60.0 + i * 5.0)
	record.capture(chart, 18057.25, null, true)
	assert_true(record.frames.size() <= record.MAX_FRAMES)
	assert_eq(record.frames.front().time_s, 60.0)
	assert_eq(record.frames.back().time_s, 18057.25)
	for i in range(1, record.frames.size() - 1):
		assert_eq(record.frames[i].time_s - record.frames[i - 1].time_s, record.interval_s)
	# Busy custom missions also thin by plot count, independently of length.
	chart.track_manager = TrackManager.new()
	chart.track_manager._tracks["BLUE"] = []
	for i in 64:
		chart.track_manager._tracks["BLUE"].append(_track("T%d" % (1000 + i), "UNKNOWN", Vector2(i, 0)))
	var busy := AfterAction.PlotRecord.new()
	for i in 600:
		busy.capture(chart, i * 5.0)
	var restored := AfterAction.PlotRecord.new()
	assert_true(restored.restore(bytes_to_var(var_to_bytes(busy.snapshot())), 2995.0))
	assert_eq(restored.interval_s, busy.interval_s)
	assert_eq(restored._mark_count, busy._mark_count)
	busy.capture(chart, 3000.25, null, true)
	restored.capture(chart, 3000.25, null, true)
	assert_eq(restored.snapshot(), busy.snapshot(), "the same last frame survives loading an already thinned watch")
	assert_true(busy.frames.size() * 64 <= busy.MAX_MARKS)
	assert_eq(busy.frames.front().time_s, 0.0)
	assert_eq(busy.frames.back().time_s, 3000.25)
	assert_eq(busy.frames.back().plots.size(), 64, "all units still appear in a thinned history")
	chart.track_manager.free()
	chart.free()


func test_debrief_replay_controls_leave_the_engagement_frozen_and_reset_on_load() -> void:
	var chart := TacticalMap.new()
	chart.simulation = Simulation.new()
	var report := AfterAction.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(report)
	var now := SimClock.sim_time
	var paused := SimClock.paused
	report.begin_recording(chart)
	report._record.capture(chart, now + 5.0)
	report.show_report("VICTORY", "Done", {}, [], [], [], now + 7.25)
	assert_eq(report._record.frames.size(), 3)
	assert_true(not SimClock.tick.is_connected(report._record_tick), "a finished watch no longer samples")
	report._replay.pressed.emit()
	var playback := report._playback
	assert_true(playback._playing)
	playback._play.pressed.emit()
	assert_true(not playback._playing)
	playback._slider.value = 2
	assert_eq(playback.chart.index, 2)
	playback._play.pressed.emit()
	assert_eq(playback.chart.index, 0, "play at the end rewinds to the first report")
	assert_true(playback._playing)
	playback._slider.value = 1
	assert_true(not playback._playing, "scrubbing pauses playback")
	assert_eq(SimClock.sim_time, now)
	assert_eq(SimClock.paused, paused)
	assert_true(report.back_to_report())
	assert_true(not report.back_to_report(), "a second Escape can leave the results page")
	report.hide()
	report.show_report("VICTORY", "Done", {}, [], [], [], now + 7.25)
	assert_eq(report._record.frames.size(), 3, "reopening the report leaves the frozen plot history intact")
	assert_eq(report.default_focus(), report._body, "the results retain initial focus")
	report.hide()
	report.begin_recording(chart)
	assert_eq(report._record.frames.size(), 1, "restoring or restarting discards the previous watch")
	report.free()
	chart.simulation.free()
	chart.free()


func test_submarine_communications_menu_withdraws_only_the_chosen_boats_request() -> void:
	var a := _unit("usn_ssn_virginia")
	var b := _unit("usn_ssn_virginia")
	var um := UnitManager.new()
	for boat: Unit in [a, b]:
		boat.depth_m = 120.0
		um.add_unit(boat)
		SubmarineComms.configure(boat, true, 0.0)
		assert_true(um.issue_order(boat, Order.set_speed(12.0)))
	var menu := _find(CdsMenus.orders_items([a, b], null, true, true), "Withdraw pending order")
	assert_eq(menu.children.size(), 2)
	var pair: Array = menu.children[1].action.pairs[0]
	assert_eq(pair[0], b)
	assert_true(um.issue_order(pair[0], pair[1]))
	assert_eq(a.comms_pending.size(), 1)
	assert_eq(b.comms_pending.size(), 0)
	um.free()


func test_repair_forecast_matches_simulated_work_and_hides_an_offline_boats_damage() -> void:
	var u := _unit()
	u.components["propulsion"] = 0.25
	u.components["sensors"] = 0.45
	var items := CdsMenus.orders_items([u], null, true, true)
	var menu := _find(items, "Repair priority")
	var focused := _find(menu.children, "Propulsion")
	assert_true(focused.tooltip.contains("Propulsion ~8 min (balanced ~15 min). All repairs ~18 min."), focused.tooltip)
	assert_true(_find(menu.children, "Balanced").tooltip.contains("All repairs ~15 min."))
	u.repair_priority = "propulsion"
	Damage.tick([u], 450.0)
	assert_near(u.component("propulsion"), Damage.REPAIR_CAP)
	Damage.tick([u], 600.0)
	assert_near(u.component("sensors"), Damage.REPAIR_CAP)
	u.fire = 0.1
	assert_true(Damage.repair_forecast(u, "propulsion").contains("paused"))
	var boat := _unit("usn_ssn_virginia")
	boat.depth_m = 120.0
	SubmarineComms.configure(boat, true, 0.0)
	boat.components["sensors"] = 0.45
	var waiting := _find(CdsMenus.orders_items([boat], null, true, true), "Repair priority")
	assert_true(_find(waiting.children, "Sensors").tooltip.contains("Awaiting the next damage report"))

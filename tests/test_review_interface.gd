extends "res://tests/command_case.gd"
## Defects a review of the command screen found by looking at it: text printed through text, rows
## cut in half, controls drawn in the colour of their background, and boards that left out the job
## in hand.

const CHART_SIZES := [Vector2(1600, 590), Vector2(1280, 466), Vector2(710, 268)]


func _luminance(c: Color) -> float:
	var l := c.srgb_to_linear()
	return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b


func _contrast(a: Color, b: Color) -> float:
	var x := _luminance(a)
	var y := _luminance(b)
	return (maxf(x, y) + 0.05) / (minf(x, y) + 0.05)


# --- The battle assessment -----------------------------------------------------------------------

func test_the_assessment_shows_the_task_in_hand() -> void:
	var main := _open("cold_war_01_convoy.json")
	var text := StatusBoards._task_summary(main._battle_assessment())
	assert_true(text.contains("OPEN") and text.contains("North Star reached the handover box"), "the task in hand is on the board: %s" % text)
	assert_true(text.contains("nm to go"), "with its progress: %s" % text)
	assert_true(text.contains("PENDING") and not text.contains("LATER"), "a later task goes by the briefing's word")
	assert_true(text.contains("0 OF 1 DONE"), "a step toward a task is not counted as one: %s" % text)
	_close(main)


func test_a_reinforcement_gate_stays_off_the_assessment() -> void:
	var gate := MissionObjective.new()
	gate.kind = MissionObjective.Kind.TIME_ELAPSED
	gate.phase_only = true
	gate.unlocked = true
	gate.text = "All RED reinforcement waves have arrived"
	assert_true(not StatusBoards._task_summary({"objectives": [gate]}).contains("reinforcement"))


# --- The radio line -------------------------------------------------------------------------------

func _busy_chart(extent: Vector2) -> TacticalMap:
	var map := TacticalMap.new()
	map.size = extent
	map.tasking_notice.refresh([{"text": "TASKING UPDATE: The corvette has been reported north of the convoy route. Find it, keep the merchant clear of its missiles and report when the way ahead is safe for the convoy to resume its passage.", "time_s": 60.0, "position": Vector2(4, 4)}], 0)
	map._place_instruments()
	map.tasking_notice.layout(map)
	return map


func test_the_radio_line_keeps_off_the_orders_card_at_every_chart_size() -> void:
	for extent: Vector2 in CHART_SIZES:
		var map := _busy_chart(extent)
		for text in ["Fire on the hangar deck is spreading; damage control parties are closing up aft", "Flooding in the forward machinery room, pumps are holding and she is still answering the helm", "Track 1001 lost: no sensor has held it for four minutes, last fix was north of the convoy"]:
			map.post_message(text, "alert", null, Vector2(3, 3), "stamp")
		var layout := map.radio_layout()
		var card := map.tasking_notice.box
		assert_true(card.has_area(), "%s has an orders card" % extent)
		assert_true(not (layout.plate as Rect2).intersects(card), "%s: radio %s, card %s" % [extent, layout.plate, card])
		assert_true(Rect2(Vector2.ZERO, extent).encloses(layout.plate), "%s: the radio stays on the chart: %s" % [extent, layout.plate])
		assert_true(not (layout.plate as Rect2).intersects(map._instrument_box), "%s: and off the position block" % extent)
		assert_true(str(layout.rows.back().text + layout.rows[0].text) != "", "something is up")
		var said := " ".join(layout.rows.map(func(r: Dictionary) -> String: return r.text))
		assert_true(said.contains("Track 1001 lost"), "%s: the newest message is always up: %s" % [extent, said])
		for report: Dictionary in layout.reports:
			assert_true((layout.plate as Rect2).encloses(report.box), "%s: LOCATE stays on the plate" % extent)
		map.free()


func test_the_radio_line_stays_under_the_weapon_legend_on_a_small_chart() -> void:
	var map := _busy_chart(Vector2(710, 268))
	map.tasking_notice.acknowledge()
	map._weapon_legend = map.weapon_legend_rect(10, 324.0)
	for i in 3:
		map.post_message("Damage control party %d reports the fire in the forward machinery space is out and the pumps are holding" % i, "alert", null, Vector2(3, 3), "stamp")
	assert_true(not (map.radio_layout().plate as Rect2).intersects(map._weapon_legend), "%s over %s" % [map.radio_layout().plate, map._weapon_legend])
	map.free()


func test_a_cut_message_says_it_was_cut() -> void:
	var map := _busy_chart(Vector2(710, 268))
	map.post_message("word ".repeat(200), "alert")
	var rows: Array = map.radio_layout().rows
	assert_true(rows.size() <= TacticalMap.RADIO_COMPACT_ROWS and str(rows[0].text).ends_with("…"), "%d rows, %s" % [rows.size(), rows[0].text])
	map.free()


## A round coming straight at `ship` from `d` nm east of it, reported by the ship.
func _inbound(main: Main, spec: WeaponSpec, ship: Unit, d: float, id: int) -> void:
	var w := Weapon.new()
	w.id = id
	w.spec = spec
	w.position = ship.position + Vector2(d, 0)
	w.heading_deg = 270.0
	w.faction = "RED"
	main.simulation.threat_manager.mark_detected("BLUE", w, SimClock.sim_time, ship)


## Spec change (observed information): the call named the exact missile and timed it to the
## nearest ship at its catalogue speed. It names the kind and gives the time the report supports.
func test_a_salvo_is_one_call_that_counts_up() -> void:
	var main := _open("cold_war_03_carrier.json")
	main.radio.clear()
	main.map._radio.clear()
	main.radio.flash("Fire is out", "good")
	var spec := DataDB.weapon("cw90_p500")
	var ship: Unit = null
	for u: Unit in main.simulation.unit_manager.get_engageable_units("BLUE"):
		if u.spec.domain == "surface" and (ship == null or u.position.x > ship.position.x):
			ship = u
	var before := int(main._stats["hostile_rounds"])
	var alerts := main.data_display.unread_alerts
	var next := 970
	for d: float in [40.0, 38.0, 41.0]:
		_inbound(main, spec, ship, d, next)
		next += 1
	var lines: Array = main.map._radio.entries.map(func(e: Dictionary) -> String: return e.text)
	assert_eq(lines.size(), 2, "the salvo takes one line: %s" % [lines])
	assert_true(lines[0] == "Fire is out", "and leaves the line before it up")
	assert_true(str(lines.back()).contains("3 × missile") and not str(lines.back()).contains(spec.display_name), str(lines.back()))
	assert_eq(int(main._stats["hostile_rounds"]) - before, 3, "each round is still counted")
	assert_eq(main.data_display.unread_alerts - alerts, 1)
	assert_true(main.radio.journal.back().contains("3 ×") and main.radio.journal.size() == 2, "the debrief keeps the full count once")
	assert_true(str(main.status_boards._messages.front().line).contains("3 ×") and main.status_boards._messages.size() == 2, "and so does COMMS")
	assert_true(str(lines.back()).contains("~%d s" % int(38.0 / Geo.knots_to_nm_per_s(spec.speed_kn))), "the time is the first round's: %s" % lines.back())
	SimClock.sim_time += 30.0
	_inbound(main, spec, ship, 40.0, next)
	assert_eq(main.map._radio.entries.size(), 3, "a later raid is a new call")
	_close(main)


# --- Chart furniture -----------------------------------------------------------------------------

func test_the_weapon_envelope_legend_has_its_own_place() -> void:
	for extent: Vector2 in CHART_SIZES:
		for key: bool in [false, true]:
			var map := _busy_chart(extent)
			map.show_key = key
			map.simulation = Simulation.new()
			map.tasking_notice.layout(map)
			var box: Rect2 = map.weapon_legend_rect(10, 260.0)
			assert_true(Rect2(Vector2.ZERO, extent).encloses(box), "%s: %s on the chart" % [extent, box])
			assert_true(not map._show_stamp() or not box.intersects(ChartInstruments.STAMP), "%s: clear of the theatre stamp" % extent)
			assert_true(not box.intersects(map.tasking_notice.box), "%s: clear of the orders" % extent)
			assert_true(not box.intersects(map._instrument_box), "%s: clear of the position block" % extent)
			assert_true(not key or not box.intersects(map._symbol_key_rect()), "%s: clear of the symbol key" % extent)
			map.simulation.free()
			map.simulation = null
			map.free()


func test_the_symbol_key_teaches_the_keys_in_use() -> void:
	var default := "\n".join(TacticalMap.key_notes(false, "NTDS"))
	assert_true(default.contains("Tab: graphic symbols") and default.contains("B: range circle") and default.contains("right-click a contact: engage"))
	var classic := "\n".join(TacticalMap.key_notes(true, "NTDS"))
	for wrong in ["B: range circle", "Tab: graphic", "Ctrl/Cmd+right-click a contact: engage"]:
		assert_true(not classic.contains(wrong), "Classic keys do not do '%s'" % wrong)
	assert_true(classic.contains("Tab: next own platform") and classic.contains("B: hooked aircraft return"), classic)
	var map := TacticalMap.new()
	for line in default.split("\n") + classic.split("\n"):
		assert_true(map._text_width(line, 11) <= map._symbol_key_rect().size.x, "'%s' runs off the key" % line)
	map.free()


func test_place_names_stay_out_of_the_symbol_key() -> void:
	var map := TacticalMap.new()
	map.size = Vector2(1280, 600)
	map.show_key = true
	map._queue_caption(map._symbol_key_rect().get_center(), "TAIWAN STRAIT", 12, Color.WHITE, true)
	map._place_labels()
	var slot := map._labels.slot(map._chart_captions[0].key)
	assert_true(slot == ChartLabels.HIDDEN or not ChartLabels.caption_rect(map._chart_captions[0], slot).intersects(map._symbol_key_rect()))
	map.free()


func test_every_graphic_symbol_reads_over_the_sea() -> void:
	var seas := [Color8(5, 20, 44), Color8(14, 56, 102)]
	var faint := PackedStringArray()
	for spec: PlatformSpec in DataDB.all_platforms():
		var tex := MapSymbols.graphic_texture(spec.id, 40.0)
		if tex == null:
			continue
		var image := tex.get_image()
		image.clear_mipmaps()
		for ink: Color in [TacticalMap.COL_FRIENDLY, TacticalMap.COL_NEUTRAL, TacticalMap.COL_UNKNOWN, TacticalMap.COL_HOSTILE]:
			var tint := Color.WHITE.lerp(ink, MapSymbols.GRAPHIC_TINT)
			var sum := Color(0, 0, 0)
			var count := 0
			for y in image.get_height():
				for x in image.get_width():
					var c := image.get_pixel(x, y)
					if c.a > 0.5:
						sum += c * tint
						count += 1
			var mean := sum / maxf(count, 1)
			# The plain frame in the same colour is the yardstick: red reads less over blue water.
			for sea: Color in seas:
				if _contrast(mean, sea) < minf(3.0, 0.72 * _contrast(ink, sea)):
					faint.append("%s %.2f" % [spec.id, _contrast(mean, sea)])
	assert_true(faint.is_empty(), "%d symbols are lost in the sea: %s" % [faint.size(), faint.slice(0, 12)])


# --- Boards ---------------------------------------------------------------------------------------

func test_the_track_file_shows_whole_rows() -> void:
	for extent: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720)]:
		var main := _open("cold_war_03_carrier.json")
		main.get_window().size = extent
		InterfaceScale.apply(main.get_window(), 100, false)
		var held := []
		for i in 8:
			var t := Track.new()
			t.id = "T20%02d" % i
			t.identity = "UNKNOWN"
			t.domain = "surface"
			t.position = Vector2(i, i)
			held.append(t)
		main.simulation.track_manager._tracks["BLUE"] = held
		main.status_boards.open_board(StatusBoards.BOARD_TRACKS)
		var panel := main.contact_panel
		panel.refresh()
		_settle(main)
		main.status_boards._fit()
		_settle(main)
		var list := panel._list
		assert_eq(list.item_count, 8)
		list.force_update_list_size()
		panel._fit_rows()
		var step := list.get_item_rect(1).position.y - list.get_item_rect(0).position.y
		var frame := list.get_theme_stylebox("panel").get_minimum_size().y
		var rows := (list.size.y - frame) / step
		assert_true(rows >= 4.0, "%s: %.2f rows show" % [extent, rows])
		assert_true(absf(rows - roundf(rows)) < 0.1, "%s: no row is cut: %.2f" % [extent, rows])
		var page := panel.get_parent() as ScrollContainer
		assert_true(not page.get_v_scroll_bar().visible, "%s: the page itself does not scroll" % extent)
		_close(main)


func test_a_tables_own_arrows_can_be_seen() -> void:
	for case: Array in [[UITheme.build(), UITheme.JFC_FIELD], [UITheme.data_theme(), UITheme.COL_PANEL_DEEP]]:
		var theme: Theme = case[0]
		for icon in ["updown", "arrow", "arrow_collapsed", "arrow_collapsed_mirrored"]:
			assert_true(theme.has_icon(icon, "Tree"), icon)
			if not theme.has_icon(icon, "Tree"):
				continue
			var image := theme.get_icon(icon, "Tree").get_image()
			var strongest := 0.0
			for y in image.get_height():
				for x in image.get_width():
					var c := image.get_pixel(x, y)
					if c.a > 0.9:
						strongest = maxf(strongest, _contrast(c, case[1]))
			assert_true(strongest >= 3.0, "%s has contrast %.1f" % [icon, strongest])


func test_fleet_operations_counts_ships_as_ships() -> void:
	var main := _open("gulf_01_hormuz.json")
	main._fleet_operations.refresh()
	var afloat := 0
	for u: Unit in main.simulation.unit_manager.get_faction_units("BLUE"):
		afloat += int(not u.is_aircraft() and u.spec.domain != "land")
	var text: String = main._fleet_operations._summary.text
	assert_true(text.contains("%d ships and boats" % afloat) and text.contains("1 shore base"), text)
	for i in main._fleet_operations._list.item_count:
		var row: String = main._fleet_operations._list.get_item_metadata(i)
		assert_true(not row.contains("1 platforms"), row)
		if row.begins_with("Al Dhafra"):
			assert_true(not row.contains("station"), row)
	_close(main)

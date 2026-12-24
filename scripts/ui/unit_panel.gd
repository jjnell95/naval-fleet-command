class_name UnitPanel
extends PanelContainer
## The task group board. Keep the finder and unit details side by side, with
## independent scrolling, even when the chart only has a few rows to spare.

signal inspect_requested(platform_id: String)

const MAX_EVENTS := 60
const DETAILS_PER_PAGE := FleetOverview.DETAIL_LIMIT

var _header: Label
var _subtitle: Label
var _bars: ReadinessBars
var _body: RichTextLabel
var _log: RichTextLabel
var _units: Array = []
var _events: PackedStringArray = []
var _accum := 0.0
var roster: FleetRoster
var _roster_search: LineEdit
var _scope: OptionButton
var _profile: VBoxContainer
var _portrait: PlatformPortrait
var _tabs: TabContainer
var _page := 0
var _pages: HBoxContainer
var _range_label: Label
var _previous: Button
var _next: Button


func _ready() -> void:
	# A data panel: navy, with the data display's text colours; buttons stay grey chrome.
	UITheme.use_data_surface(self)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	roster = FleetRoster.new()
	v.add_child(_finder())
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 10)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(columns)
	roster.custom_minimum_size.y = 134
	roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster.size_flags_stretch_ratio = 0.59
	columns.add_child(roster)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(info)
	info.add_child(_detail_header())
	_subtitle = Label.new()
	_subtitle.theme_type_variation = "DimLabel"
	_subtitle.clip_text = true
	info.add_child(_subtitle)
	var reports := HBoxContainer.new()
	reports.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.add_child(reports)
	_profile = _recognition()
	_profile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_profile.size_flags_stretch_ratio = 0.65
	reports.add_child(_profile)
	_tabs = _reports()
	_tabs.tab_changed.connect(func(index: int) -> void:
		_pages.visible = index == 0 and _units.size() > DETAILS_PER_PAGE)
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reports.add_child(_tabs)
	_bars.set_process(false)  # Refreshed with the selection after all controls have entered the tree.
	visibility_changed.connect(_sync_visibility)
	_sync_visibility()


func _finder() -> HBoxContainer:
	var heading := HBoxContainer.new()
	var hl := Label.new()
	hl.text = "FIND  Shift+F"
	hl.tooltip_text = "Select a friendly platform to command it."
	hl.mouse_filter = Control.MOUSE_FILTER_PASS
	hl.theme_type_variation = "HeaderLabel"
	heading.add_child(hl)
	_roster_search = LineEdit.new()
	_roster_search.name = "FleetSearch"
	_roster_search.placeholder_text = "Callsign, class or #0001"
	_roster_search.tooltip_text = "Type a callsign, class or # plus a chart number. Enter selects an exact callsign or single match. Press Enter again to center."
	_roster_search.clear_button_enabled = true
	_roster_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_search.text_changed.connect(roster.filter_by)
	_roster_search.text_submitted.connect(roster.focus_results)
	heading.add_child(_roster_search)
	_scope = OptionButton.new()
	_scope.name = "FleetScope"
	for title: String in FleetRoster.SCOPES:
		_scope.add_item(title)
	_scope.tooltip_text = "Narrow the list. Rescue includes waiting people on ships and at airfields, and their flights."
	_scope.item_selected.connect(roster.set_scope)
	heading.add_child(_scope)
	var count := Label.new()
	count.name = "FleetCount"
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.tooltip_text = "Matches / friendly platforms"
	count.mouse_filter = Control.MOUSE_FILTER_PASS
	count.custom_minimum_size.x = 108
	heading.add_child(count)
	var select := Button.new()
	select.name = "SelectListed"
	select.text = "Select listed"
	select.tooltip_text = "Replace your selection with these matches. Ctrl+1 to Ctrl+9 saves the selection."
	select.pressed.connect(roster.select_listed)
	heading.add_child(select)
	roster.count_changed.connect(func(shown: int, total: int) -> void:
		count.text = "%d / %d" % [shown, total]
		select.disabled = shown == 0)
	select.disabled = true
	return heading


func _detail_header() -> HBoxContainer:
	var detail := HBoxContainer.new()
	_header = Label.new()
	_header.text = "—"
	_header.theme_type_variation = "TitleLabel"
	_header.clip_text = true
	_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_child(_header)
	_pages = HBoxContainer.new()
	detail.add_child(_pages)
	_previous = Button.new()
	_previous.text = "Previous"
	_previous.pressed.connect(_page_by.bind(-1))
	_pages.add_child(_previous)
	_range_label = Label.new()
	_range_label.custom_minimum_size.x = 140
	_range_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pages.add_child(_range_label)
	_next = Button.new()
	_next.text = "Next"
	_next.pressed.connect(_page_by.bind(1))
	_pages.add_child(_next)
	_pages.hide()
	return detail


func _recognition() -> VBoxContainer:
	var profile := VBoxContainer.new()
	_portrait = PlatformPortrait.new()
	_portrait.custom_minimum_size.y = 76
	_portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
	profile.add_child(_portrait)
	var inspect := Button.new()
	inspect.text = "INSPECT IN 3D"
	inspect.tooltip_text = "Open this class in the fleet recognition library"
	inspect.theme_type_variation = "QuietButton"
	inspect.alignment = HORIZONTAL_ALIGNMENT_LEFT
	UIIcons.apply(inspect, "eye", 16)
	inspect.add_theme_font_size_override("font_size", 11)
	inspect.pressed.connect(func() -> void:
		if not _units.is_empty():
			inspect_requested.emit(_units[0].spec.id))
	profile.add_child(inspect)
	return profile


func _reports() -> TabContainer:
	var tabs := TabContainer.new()
	_body = RichTextLabel.new()
	_body.name = "PLATFORM"
	_body.bbcode_enabled = true
	_body.fit_content = false
	_body.scroll_active = true
	_body.selection_enabled = false
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.size_flags_stretch_ratio = 1.6
	tabs.add_child(_body)
	_log = RichTextLabel.new()
	_log.name = "EVENT LOG"
	_log.bbcode_enabled = true
	_log.fit_content = false
	_log.scroll_active = true
	_log.scroll_following = true
	_log.selection_enabled = false
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.custom_minimum_size.y = 68
	_log.add_theme_font_size_override("normal_font_size", 11)
	tabs.add_child(_log)
	_log.visibility_changed.connect(_refresh_log)
	var readiness := ScrollContainer.new()
	readiness.name = "READINESS"
	readiness.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(readiness)
	_bars = ReadinessBars.new()
	_bars.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	readiness.add_child(_bars)
	return tabs


func _sync_visibility() -> void:
	set_process(is_visible_in_tree())
	if is_processing():
		_accum = 0.0
		_refresh()


## The ships that could lend a hand alongside, for the fire state. Read from the roster's map, which
## already holds the unit manager; empty before a scenario is loaded.
func _units_near(u: Unit) -> Array:
	if roster == null or roster.map == null or roster.map.unit_manager == null:
		return [u]
	return roster.map.unit_manager.get_faction_units(u.faction)


func set_units(units: Array) -> void:
	if _units != units:
		_page = 0
	_units = units.duplicate()
	if _portrait != null:
		_portrait.spec_override = null if _units.is_empty() or _units[0] == null else _units[0].spec
	if is_visible_in_tree():
		roster.sync_selection(units)
		_refresh()


func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_process_frame(delta)
	Debug.time_add("ui/unit_panel", Time.get_ticks_usec() - t0)


func _process_frame(delta: float) -> void:
	_accum += delta
	if _accum >= 0.25:
		_accum = 0.0
		_refresh()


## Severity: "info", "warn", "alert", "good".
func add_event(text: String, severity := "info") -> void:
	var col := UITheme.HEX_DIM
	match severity:
		"warn":
			col = UITheme.HEX_AMBER
		"alert":
			col = UITheme.HEX_RED
		"good":
			col = UITheme.HEX_GREEN
		"info":
			col = UITheme.HEX_TEXT
	_events.append("[color=%s]%s[/color]  [color=%s]%s[/color]" % [UITheme.HEX_MUTED, SimClock.datetime_string().substr(11), col, text])
	if _events.size() > MAX_EVENTS:
		_events.remove_at(0)
	_refresh_log()


func _refresh_log() -> void:
	if _log.is_visible_in_tree():
		_log.text = "\n".join(_events)


func clear_events() -> void:
	_events = PackedStringArray()
	_log.text = ""


func find_unit() -> void:
	_roster_search.grab_focus()
	_roster_search.select_all()


func clear_roster_search() -> void:
	_roster_search.text = ""
	_scope.select(FleetRoster.Scope.ALL)
	roster.reset_filter()


func _page_by(delta: int) -> void:
	_page = clampi(_page + delta, 0, maxi(0, (_units.size() - 1) / DETAILS_PER_PAGE))
	_refresh()
	_body.scroll_to_line(0)


func _flight_state_text(a: Unit) -> String:
	if not a.alive:
		return "[color=%s]LOST[/color]" % UITheme.HEX_RED
	match a.flight_state:
		Unit.FlightState.STOWED:
			return "[color=%s]ready[/color]" % UITheme.HEX_GREEN
		Unit.FlightState.LAUNCHING:
			return "launching, %.0f s" % a.state_timer_s
		Unit.FlightState.RECOVERING:
			return "landing approach"
		Unit.FlightState.TURNAROUND:
			return "[color=%s]turnaround, %s[/color]" % [UITheme.HEX_DIM, _mmss(a.state_timer_s)]
		Unit.FlightState.RESERVE:
			return "reserve preparation, %s" % _mmss(a.state_timer_s)
	if a.tanking_on != null:
		return "[color=%s]airborne, tanking on %s[/color]" % [UITheme.HEX_AMBER, a.tanking_on.callsign]
	return "[color=%s]airborne, RTB[/color]" % UITheme.HEX_AMBER if a.returning else "[color=%s]airborne[/color]" % UITheme.HEX_BLUE


func _mmss(seconds: float) -> String:
	var s := maxi(int(roundf(seconds)), 0)
	return "%d:%02d" % [s / 60, s % 60]


## A status chip. Non-breaking spaces keep a chip on one line when the row wraps.
func _chip(text: String, hex: String) -> String:
	return "[bgcolor=%s][color=%s]\u00a0%s\u00a0[/color][/bgcolor]" % [UITheme.HEX_CHIP, hex, text.replace(" ", "\u00a0")]


func _h(text: String) -> String:
	return "\n" + UITheme.section_bb(text)


func _kv(k: String, v: String) -> String:
	return "[color=%s]%-6s[/color] %s" % [UITheme.HEX_MUTED, k, v]


func _refresh() -> void:
	_bars.queue_redraw()
	_pages.visible = _tabs.current_tab == 0 and _units.size() > DETAILS_PER_PAGE
	_profile.visible = _units.size() == 1
	_portrait.visible = _profile.visible
	if not _profile.visible and _tabs.current_tab == 2:
		_tabs.current_tab = 0
	var hide_readiness := not _profile.visible
	if _tabs.is_tab_hidden(2) != hide_readiness:
		_tabs.set_tab_hidden(2, hide_readiness)
	if _units.is_empty():
		_header.text = "No selection"
		_subtitle.text = "Click a symbol on the tactical picture"
		_bars.unit = null
		_bars.custom_minimum_size.y = 0
		_body.text = "\n".join([
			_h("CONTROLS"),
			_kv("Click", "select   ·   Shift+click add"),
			_kv("Right-click", "water: transit   ·   platform: orders   ·   hostile: attack   ·   unknown: investigate"),
			_kv("W / Route", "arm route   ·   left-click water   ·   Shift chains"),
			_kv("Pan", "middle/right/Option-drag"),
			_kv("Wheel", "zoom   ·   arrow keys pan"),
			_kv(KeyCommands.pause_key(), "pause   ·   %s time scale" % KeyCommands.scale_keys()),
			_kv("R / Shift+C", "radar · emissions control") if KeyCommands.classic else _kv("R / P / E", "radar · ping · emissions control"),
			_kv("F1", "briefing   ·   F2 key   ·   F4 rings"),
			_kv("F3", "air operations   ·   F5 trails   ·   F6 relief"),
			_kv("G / F10", "swap chart and 3D   ·   3D full screen"),
			_kv("A / H", "status boards   ·   key commands"),
			_h("HOW TO FIGHT"),
			"Build the picture first: get your airborne early warning up, keep the fighters on the threat axis, and let contacts classify before you shoot. Ships defend themselves; you decide emissions, posture, station and magazines.",
		])
		return
	if _units.size() == 1:
		var u: Unit = _units[0]
		_header.text = u.callsign
		_subtitle.text = "%s  ·  %s" % [u.spec.display_name, u.spec.nation]
		if SubmarineComms.restricted(u) and not SubmarineComms.connected(u):
			_bars.unit = null
			_bars.custom_minimum_size.y = 0
			var reported := DataDisplay.unit_rows(u).filter(func(row: Array) -> bool:
				return row[0][0] in ["LAST COURSE: ", "LAST DEPTH: ", "LAST %DAMAGE: ", "LAST REPORT: "])
			_body.text = DataDisplay.rows_text(reported).replace("[", "[lb]") + "\n\n" + SubmarineComms.detail(u, SimClock.sim_time).replace("[", "[lb]")
			return
		_bars.unit = u
		_bars.custom_minimum_size.y = _bars.preferred_height(u)
		var lines := PackedStringArray()
		var chips := PackedStringArray()
		if SubmarineComms.restricted(u):
			lines.append(_h("COMMUNICATIONS"))
			lines.append(SubmarineComms.detail(u, SimClock.sim_time).replace("[", "[lb]"))
		var cond := Damage.condition_text(u)
		chips.append(_chip(cond, UITheme.HEX_GREEN if cond == "OPERATIONAL" else (UITheme.HEX_AMBER if cond == "LIGHT DAMAGE" else UITheme.HEX_RED)))
		var emitting := u.radar_emitting() or u.active_sonar_emitting(true)
		chips.append(_chip("RADIATING" if emitting else ("EMCON SILENT" if u.emcon == Unit.Emcon.SILENT else "NOT RADIATING"), UITheme.HEX_ACCENT if emitting else UITheme.HEX_DIM))
		var roe_text: String = ["WPNS HOLD", "WPNS TIGHT", "WPNS FREE"][u.roe]
		chips.append(_chip(roe_text, [UITheme.HEX_RED, UITheme.HEX_AMBER, UITheme.HEX_GREEN][u.roe]))
		if not u.datalink_connected():
			chips.append(_chip("OFF LINK", UITheme.HEX_AMBER))
		elif u.spec.cooperative_engagement:
			chips.append(_chip("NETWORKED FIRE CONTROL", UITheme.HEX_ACCENT))
		if u.ready_alert > 0:
			chips.append(_chip("READY ALERT %d" % u.ready_alert, UITheme.HEX_ACCENT))
		if u.jamming():
			chips.append(_chip("JAMMING" if u.jam_track == null else "JAMMING %s" % DataDisplay.track_number_for_track(u.jam_track), UITheme.HEX_EW))
		if u.fire > 0.0:
			chips.append(_chip("FIRE %d%%%s" % [int(round(u.fire * 100.0)), " SPREADING" if Damage.fire_out_of_control(u, _units_near(u)) else ""], UITheme.HEX_RED))
		if u.flooding > 0.0:
			chips.append(_chip("FLOODING %d%%" % int(round(u.flooding * 100.0)), UITheme.HEX_FLOOD))
		if Damage.repairing(u):
			chips.append(_chip("DAMAGE CONTROL", UITheme.HEX_AMBER))
		lines.append(" ".join(chips))
		lines.append("[color=%s]%s[/color]" % [UITheme.HEX_DIM, u.spec.role])
		if u.spec.vls_cells > 0:
			lines.append(_kv("VLS", "%d / %d cells allocated" % [u.spec.occupied_vls_cells(), u.spec.vls_cells]))
		if u.spec.aircraft_capacity > 0:
			lines.append(_kv("DECK", u.spec.flight_facility().to_upper()))
		lines.append(_h("NAVIGATION"))
		lines.append(_kv("POS", "%s  %s" % [Geo.format_axis(u.position.x, "E", "W"), Geo.format_axis(u.position.y, "N", "S")]))
		var final := FlightSchedule.landing_readout(u)
		if final != "":
			lines.append(_kv("FINAL", final))
		else:
			lines.append(_kv("HDG", "%s   ordered %s" % [Geo.format_bearing(u.heading_deg), Geo.format_bearing(u.ordered_heading_deg)]))
			lines.append(_kv("SPD", "%.1f kn   ordered %.0f · max %.0f" % [u.speed_kn, u.ordered_speed_kn, u.effective_max_speed()]))
		if u.spec.max_depth_m > 0.0:
			var limit := Acoustics.max_operating_depth_m(u, true)
			var limit_text := "max %.0f" % u.spec.max_depth_m if limit >= u.spec.max_depth_m - 0.5 else "[color=%s]floor-limited %.0f[/color]" % [UITheme.HEX_AMBER, limit]
			var side := ""
			if Acoustics.layer_present_at(Acoustics.bottom_m(u, true)):
				side = "   [color=%s]%s LAYER[/color]" % [UITheme.HEX_GREEN if not Acoustics.is_above_layer(u.depth_m) else UITheme.HEX_DIM, "UNDER" if not Acoustics.is_above_layer(u.depth_m) else "ABOVE"]
			lines.append(_kv("DEPTH", "%.0f m   ordered %.0f · %s%s" % [u.depth_m, u.ordered_depth_m, limit_text, side]))
		if (u.has_sonar() or u.spec.max_depth_m > 0.0) and u.needs_sea_room():
			var water := Acoustics.column_summary(u)
			if water != "":
				lines.append(_kv("WATER", water))
		if u.awaiting_evacuation > 0 or u.people_evacuated > 0:
			lines.append(_kv("EVACUATION", "%d waiting  ·  %d safe" % [u.awaiting_evacuation, u.people_evacuated]))
		if u.evacuation_party > 0:
			var booked := "BOOKED" if u.people_aboard == 0 else "ABOARD"
			lines.append(_kv(booked, RescueFlight.passengers(u.evacuation_party)))
		if u.awaiting_rescue > 0 or u.people_rescued > 0:
			lines.append(_kv("RESCUE", "%d waiting  ·  %d landed safely" % [u.awaiting_rescue, u.people_rescued]))
		if u.rescue_ship != null:
			var source := u.rescue_ship.callsign.replace("[", "[lb]")
			if u.people_aboard > 0:
				lines.append(_kv("ABOARD", "%s from %s" % [RescueFlight.passengers(u.people_aboard), source]))
			else:
				lines.append(_kv("PICKUP", "%s from %s" % [RescueFlight.passengers(u.rescue_party), source]))
		if u.is_aircraft():
			if final == "":
				lines.append(_kv("ALT", "%.0f m   ordered %.0f · ceiling %.0f" % [u.altitude_m, u.ordered_altitude_m, u.spec.max_altitude_m]))
			lines.append(_kv("FLIGHT", _flight_state_text(u)))
			if u.recovery_base != null:
				lines.append(_kv("LAND AT", u.recovery_base.callsign))
			if u.spec.sonobuoy_count > 0:
				lines.append(_kv("BUOYS", "%d" % u.sonobuoys))
		if MineManager.capable(u):
			lines.append(_kv("MINES", "%d neutralisers" % u.mine_neutralisers if u.spec.mine_neutralisers > 0 else "hunts and sweeps"))
		if u.in_formation():
			lines.append(_kv("STATN", "on %s, %.1f nm off station" % [u.formation_leader.callsign, u.position.distance_to(Formation.station_for(u))]))
		if not u.waypoints.is_empty():
			var wp: Vector2 = u.waypoints[0]
			lines.append(_kv("NEXT", "BRG %s  RNG %.1f nm  (%d wpts)" % [Geo.format_bearing(Geo.bearing_deg(u.position, wp)), Geo.distance_nm(u.position, wp), u.waypoints.size()]))
		if u.has_sonar() and u.needs_sea_room():
			lines.append(_kv("NOISE", "%.2f%s" % [Detection.acoustic_noise(u), "  [color=%s]CAVITATING[/color]" % UITheme.HEX_RED if Detection.is_cavitating(u) else ""]))
		if u.spec.aircraft_capacity > 0 and not u.embarked.is_empty():
			var turning := u.turnaround_aircraft().size()
			var header := "AIR WING  %d of %d ready" % [u.stowed_aircraft().size(), u.embarked.size()]
			if turning > 0:
				header += "  ·  %d on the deck" % turning
			lines.append(_h(header))
			# A deck's throughput is what makes a carrier a carrier, so say what it is rather than
			# leaving the player to work it out from how slowly aircraft appear.
			lines.append("  [color=%s]%d launch %s · %d recovery %s · %s turnaround[/color]" % [
				UITheme.HEX_DIM, u.spec.launch_capacity(),
				"spots" if u.spec.launch_capacity() != 1 else "spot",
				u.spec.recovery_capacity(),
				"spots" if u.spec.recovery_capacity() != 1 else "spot",
				_mmss(u.spec.turnaround_time_s())])
			for a in u.embarked:
				var squadron := "" if a.squadron == "" else " [color=%s]%s[/color]" % [UITheme.HEX_DIM, a.squadron]
				var fuel := "" if not a.in_flight() else "  [color=%s]%d%% fuel[/color]" % [UITheme.HEX_DIM, a.fuel_percent()]
				lines.append("  %s%s [color=%s]%s[/color] · %s%s" % [a.callsign, squadron, UITheme.HEX_DIM, a.spec.short_name, _flight_state_text(a), fuel])
		lines.append(_h("SENSORS"))
		if u.has_radar():
			for s in u.sensors:
				if s.kind == "radar":
					lines.append("  %s  [color=%s]%s[/color]" % [s.display_name, UITheme.HEX_ACCENT if u.radar_emitting() else UITheme.HEX_DIM, "ACTIVE" if u.radar_emitting() else "SILENT"])
			lines.append("  [color=%s]~%.0f nm vs surface (horizon) · %.0f nm vs air[/color]" % [UITheme.HEX_DIM, Detection.nominal_radar_ring_nm(u), _best_air_range(u)])
		for s in u.sensors:
			if s.kind == "jammer":
				lines.append("  %s  [color=%s]%s[/color]" % [s.display_name, UITheme.HEX_EW if u.jamming() else UITheme.HEX_DIM, "RADIATING %.0f nm" % s.jam_range_nm if u.jamming() else "OFF"])
		if u.has_esm():
			lines.append("  ESM passive, ~%.0f nm against a radiating ship" % Detection.nominal_esm_ring_nm(u))
		if u.has_sonar():
			for s in u.sensors:
				if s.kind == "sonar":
					var ready := u.is_engageable() and Detection.sonar_sensor_ready(u, s, true)
					var pinging := ready and u.active_sonar_on and s.active_range_nm > 0.0
					var status := "PINGING" if pinging else "PASSIVE"
					if s.requires_hover:
						status = DippingSonar.status(u)
					elif TowedArray.requires_deployment(u, s) and not ready:
						status = TowedArray.status(u)
					var where := ""
					if ready and not u.is_submarine() and s.array_depth_m > 0.0:
						var d := Acoustics.sensor_depth_m(u, s, true)
						var under := Acoustics.layer_present_at(Acoustics.bottom_m(u, true)) and not Acoustics.is_above_layer(d)
						where = "  [color=%s]%s %d m%s[/color]" % [UITheme.HEX_DIM, "DIPPED" if s.requires_hover else "STREAMED", int(d), " · under layer" if under else ""]
					lines.append("  %s  [color=%s]%s[/color]%s" % [s.display_name, UITheme.HEX_GREEN if pinging else UITheme.HEX_DIM, status, where])
			var rings := SensorCoverage.SonarRanges.new(u)
			if rings.passive_nm > 0.0 or rings.active_nm > 0.0:
				lines.append("  [color=%s]~%.1f nm passive vs loud ship · %.1f nm active%s · sea state %d[/color]" % [UITheme.HEX_DIM, rings.passive_nm, rings.active_nm, "" if u.active_sonar_on else " (off)", Detection.sea_state])
			else:
				lines.append("  [color=%s]%s[/color]" % [UITheme.HEX_DIM, DataDisplay.sonar_order_status(u)])
		if u.weapons.is_empty():
			lines.append(_h("MAGAZINES"))
			lines.append("  none")
		else:
			var offensive: Array[WeaponSpec] = []
			var defensive: Array[WeaponSpec] = []
			for w in u.weapons:
				if w.is_interceptor():
					defensive.append(w)
				else:
					offensive.append(w)
			if not offensive.is_empty():
				lines.append(_h("STRIKE"))
				for w in offensive:
					lines.append(_mag_line(u, w))
			if not defensive.is_empty():
				lines.append(_h("DEFENCE"))
				for w in defensive:
					lines.append(_mag_line(u, w))
		var torpedo := torpedo_defence_text(u)
		if torpedo != "":
			lines.append(_h("TORPEDO DEFENCE"))
			lines.append("  " + torpedo)
		lines.append("\n[color=%s]%.0f m · %.0f t · %s[/color]" % [UITheme.HEX_MUTED, u.spec.length_m, u.spec.displacement_t, u.spec.category])
		_body.text = "\n".join(lines)
		return
	_header.text = "%d units selected" % _units.size()
	_subtitle.text = "Orders apply to all selected units"
	_bars.unit = null
	_bars.custom_minimum_size.y = 0
	# Bound the live details refresh, even for a selection of hundreds of platforms.
	var first := _page * DETAILS_PER_PAGE
	var end := mini(first + DETAILS_PER_PAGE, _units.size())
	if _pages.visible:
		_previous.disabled = first == 0
		_next.disabled = end >= _units.size()
		_range_label.text = "%d–%d of %d" % [first + 1, end, _units.size()]
	var lines := PackedStringArray()
	for i in range(first, end):
		var u: Unit = _units[i]
		if SubmarineComms.restricted(u) and not SubmarineComms.connected(u):
			lines.append("%s · %s" % [u.callsign, SubmarineComms.status(u, SimClock.sim_time)])
			continue
		var cond := Damage.condition_text(u)
		lines.append("[b]%s[/b]  [color=%s]%s[/color]" % [u.callsign, UITheme.HEX_DIM, u.spec.short_name])
		lines.append("   %s   [color=%s]%s[/color]" % [DataDisplay.navigation_text(u), UITheme.HEX_GREEN if cond == "OPERATIONAL" else UITheme.HEX_AMBER, cond])
	_body.text = "\n".join(lines)


## What the ship has against a torpedo, in a line: "AN/SLQ-25 Nixie towed", "Sonar 2170 SSTD towed
## + 14 decoys", "Paket-NK 8 anti-torpedo". Empty for a hull with nothing, which is most of them.
static func torpedo_defence_text(u: Unit) -> String:
	var parts := PackedStringArray()
	if u.spec.torpedo_decoy != "":
		var what := u.spec.torpedo_decoy
		if u.spec.towed_torpedo_decoy:
			what += " towed"
			if u.spec.torpedo_decoy_count > 0:
				what += " + %d decoys" % u.torpedo_decoys
		else:
			what += " %d decoys" % u.torpedo_decoys
		parts.append(what)
	var hard := TorpedoDefence.hard_kill_weapon(u)
	if hard != null:
		parts.append("%s %d anti-torpedo" % [hard.compact_name(), u.magazine_count(hard.id)])
	return "  ·  ".join(parts)


func _mag_line(u: Unit, w: WeaponSpec) -> String:
	var n := u.magazine_count(w.id)
	var col := UITheme.HEX_TEXT
	if n == 0:
		col = UITheme.HEX_RED
	elif n <= 4:
		col = UITheme.HEX_AMBER
	var tag := ""
	if w.target_types.has("ballistic") and w.type == "sam":
		tag = "  [color=%s]BMD[/color]" % UITheme.HEX_ACCENT
	return "  [color=%s]%3d[/color]  %s  [color=%s]%s nm[/color]%s" % [col, n, w.display_name, UITheme.HEX_DIM, Geo.format_nm(w.max_range_nm), tag]


func _best_air_range(u: Unit) -> float:
	var best := 0.0
	for s in u.sensors:
		if s.kind == "radar":
			best = maxf(best, s.range_air_nm)
	return best

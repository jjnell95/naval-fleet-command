extends RefCounted
## The M36 command loop through viewport mouse and keyboard input on the real scene: a carrier
## hooked on the chart, Air Operations opened with F3, a combat air patrol chosen and its station
## clicked on the chart, the mission assigned and flown, the Missions tab read back; then an escort
## sent to investigate a real contact with a right-click and brought back to its screen station
## with S. Real sensors and the real deck cycle throughout: no invented contacts, fuel or rounds.

const CARRIER_WATCH := "res://data/scenarios/cold_war_03_carrier.json"
const PASSAGE := "res://data/scenarios/northern_passage.json"

var tree: SceneTree
var main: Main
var checks := {}
var facts := {}
var shots: Array[String] = []
var errors: Logger
var capture := false
var output_dir := "res://work/m36-air"


func run(scene_tree: SceneTree) -> void:
	tree = scene_tree
	capture = OS.get_cmdline_user_args().has("--capture")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			output_dir = argument.trim_prefix("--output-dir=").trim_suffix("/")
	DirAccess.make_dir_recursive_absolute(output_dir)
	CommanderLog.path_override = output_dir.path_join("commander_log.json")  # never the developer's own record
	SaveGame.root_override = output_dir.path_join("saves")  # nor their saved engagements
	for leftover in SaveGame.list_saves():
		DirAccess.remove_absolute(str(leftover["path"]))
	errors = load("res://tests/test_error_log.gd").new()
	OS.add_logger(errors)
	main = load("res://scenes/main/Main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames()
	checks["fresh desk focuses the mission list"] = main._menu.visible and main._menu._list.has_focus()
	await _key(KEY_ENTER)
	checks["Enter from the list opens the selected briefing"] = main._briefing.visible and main._briefing._start.has_focus()
	await _key(KEY_ENTER)
	checks["Enter from the briefing takes command"] = main._command_taken and not main._briefing.visible and not main._menu.visible
	if OS.get_cmdline_user_args().has("--evacuation-only"):
		await _evacuation()
		_finish()
		return
	if not OS.get_cmdline_user_args().has("--rescue-only"):
		await _combat_air_patrol()
		await _escort_returns_to_station()
		await _pacific_lift()
		await _evacuation()
	await _rescue()
	_finish()


func _combat_air_patrol() -> void:
	main.start_scenario(CARRIER_WATCH)
	await _take_command()
	Debug.log_events = false
	var carrier := _find("USS Dwight D. Eisenhower (CVN 69)")
	if carrier == null:
		checks["1990 carrier operation loads"] = false
		return
	main.map.select_units([carrier])
	main.map.center_on_selection()
	main.map.clear_selection()
	await _frames()
	await _chart_click(carrier.position)
	checks["carrier hooked by a chart click"] = main.map.selected == [carrier]
	main._toggle_air_operations()
	main._begin_air_pick(false)
	main._begin_quick_air_pick(carrier, AirMission.Kind.RECON)
	checks["a quick pick replaces the board pick without reopening it"] = not main._air_operations.visible and not main._air_picking and main._quick_air.get("base") == carrier and not main._modal_pause_captured
	await _key(KEY_ESCAPE)
	main._toggle_air_operations()
	main._begin_air_pick(false)
	main._run_palette_action("chart_mark")
	checks["a chart mark replaces the board pick without reopening it"] = not main._air_operations.visible and not main._air_picking and not main._modal_pause_captured and main._mark_picking and main.map.interaction_mode == TacticalMap.InteractionMode.PICK
	main._begin_quick_air_pick(carrier, AirMission.Kind.RECON)
	checks["a quick pick replaces a pending mark"] = main._quick_air.get("base") == carrier and main.map.interaction_mode == TacticalMap.InteractionMode.PICK
	await _key(KEY_ESCAPE)
	checks["Escape cancels only the replacement pick"] = main._quick_air.is_empty() and main.map.interaction_mode == TacticalMap.InteractionMode.SELECT and not main._mark_picking and main.map.chart_marks.is_empty()
	main._run_palette_action("chart_mark")
	await _key(KEY_F3)
	var panel := main._air_operations
	checks["F3 opens Air Operations on the hooked carrier"] = panel.visible and panel._base == carrier and SimClock.paused
	var tab_bar := panel._plan_tabs.get_tab_bar()
	await _click(tab_bar.global_position + tab_bar.get_tab_rect(1).get_center())
	await _click_control(panel._mission_picker)
	await _popup_click(panel._mission_picker.get_popup(), AirMission.Kind.CAP)
	checks["mission picker sets a combat air patrol"] = panel.mission_kind() == AirMission.Kind.CAP
	var tomcat := panel._type_ids.find("cw90_f14a")
	if tomcat >= 0 and panel._type_picker.selected != tomcat:
		await _click_control(panel._type_picker)
		await _popup_click(panel._type_picker.get_popup(), tomcat)
	checks["Tomcats chosen"] = panel._type_id == "cw90_f14a"
	panel._count.value = 2
	checks["quantity selects a section of two"] = int(panel._count.value) == 2
	checks["assignment waits for a station"] = panel._launch.disabled and panel._launch_hint.text.contains("station")
	await _click_control(panel._station_button)
	checks["PICK ON CHART hands the chart over"] = not panel.visible and main.map.interaction_mode == TacticalMap.InteractionMode.PICK and main._air_picking
	await _key(KEY_ESCAPE)
	checks["cancelling a station pick returns to the board without placing a mark"] = panel.visible and not main._air_picking and main.map.interaction_mode == TacticalMap.InteractionMode.SELECT and not main._mark_picking and main.map.chart_marks.is_empty()
	await _click_control(panel._station_button)
	# On the far side of the carrier from the Backfire raid: a CAP between the carrier and the raid
	# would rightly go for it, and this check is about a section settling on its station.
	var station := carrier.position + Vector2(8.0, -30.0)
	await _chart_motion(station)
	await _shot("cap-pick")
	await _chart_click(station)
	var picked: Vector2 = panel._station
	checks["the clicked point becomes the station"] = panel.visible and picked.is_finite() and picked.distance_to(station) < 1.5 and main.map.interaction_mode == TacticalMap.InteractionMode.SELECT
	checks["the dialog states range, bearing and time on station"] = panel._station_label.text.contains("nm") and panel._station_label.text.contains("min on station")
	checks["the station reads in latitude and longitude"] = panel._station_label.text.contains(" N / ") and panel._station_label.text.contains(" E")
	checks["the hint says what launches now"] = not panel._launch.disabled and panel._launch_hint.text.contains("launch now")
	await _click_control(panel._launch)
	var missions := main.simulation.air_mission_manager.active_missions("BLUE")
	var m: AirMission = missions[0] if not missions.is_empty() else null
	checks["ASSIGN MISSION creates the CAP"] = m != null and m.kind == AirMission.Kind.CAP and m.requested == 2
	if m == null:
		return
	checks["two Tomcats on the catapults"] = m.count_in(AirMission.LAUNCHING) == 2
	checks["the Missions tab shows the new mission"] = panel._lower_tabs.current_tab == 1 and panel._missions.get_root() != null and panel._missions.get_root().get_child_count() == 1
	checks["the receipt names what launched"] = panel._receipt.text.contains("Combat air patrol") and panel._receipt.text.contains("launching")
	await _shot("cap-assigned")
	await _click_control(panel._back)
	checks["Close preserves the paused clock"] = not panel.visible and SimClock.paused
	checks["Close after ASSIGN does not assign the mission twice"] = main.simulation.air_mission_manager.active_missions("BLUE").size() == 1 and m.launched_total == 2
	SimClock.set_paused(true)
	SimClock.advance(420.0)
	var on_station := m.count_in(AirMission.ON_STATION)
	facts["cap_summary_after_7_min"] = m.summary()
	checks["the section reaches its CAP station"] = on_station == 2
	for a in m.aircraft:
		checks["%s orders line names the CAP station" % a.callsign] = DataDisplay.orders_text(a, main.simulation.weapon_manager).begins_with("CAP station")
	main.map.select_units([m.aircraft[0]])
	main.map.center_on_selection()
	await _frames()
	await _shot("cap-on-station")
	await _key(KEY_F3)
	panel._lower_tabs.current_tab = 1
	await _frames()
	var rows := panel._missions.get_root().get_child(0).get_children() if panel._missions.get_root().get_child_count() > 0 else []
	var board_states := PackedStringArray()
	for row: TreeItem in rows:
		board_states.append(row.get_text(1))
	facts["board_states"] = board_states
	checks["the board reads ON STATION for each airframe"] = board_states.size() == 2 and Array(board_states).all(func(s: String) -> bool: return s == AirMission.ON_STATION)
	await _shot("cap-board")
	await _key(KEY_ESCAPE)
	checks["Escape closes Air Operations"] = not panel.visible
	await _save_and_reload(m)
	await _classic_save_restores_under_classic()


## Ctrl+Shift+S, carry on, Ctrl+Shift+L: the battle, the air mission, the journal and the chart's
## own track numbers come back as they were at the save, and the saved engagements list shows it.
func _save_and_reload(m: AirMission) -> void:
	var saved_at := SimClock.sim_time
	var journal := main.radio.journal.size()
	var summary := m.summary()
	var tomcat: Unit = m.aircraft[0]
	var tomcat_at := tomcat.position
	var number := main.map.track_number_text(tomcat)
	main.map.center_on(tomcat_at)
	main.map.zoom_at_center(1.5)
	var saved_center := main.map.center_nm
	var saved_zoom := main.map.ppn
	await _key(KEY_S, true, true)
	checks["Ctrl+Shift+S writes the quicksave"] = FileAccess.file_exists(SaveGame.slot_path(SaveGame.QUICKSAVE))
	SimClock.advance(180.0)
	checks["the battle moved on after the save"] = SimClock.sim_time > saved_at and tomcat.position != tomcat_at
	await _key(KEY_L, true, true)
	var missions := main.simulation.air_mission_manager.active_missions("BLUE")
	var restored: AirMission = missions[0] if not missions.is_empty() else null
	checks["Ctrl+Shift+L returns to the saved tick"] = SimClock.sim_time == saved_at and SimClock.paused
	checks["the saved chart survives the next layout pass"] = main.map.center_nm.is_equal_approx(saved_center) and is_equal_approx(main.map.ppn, saved_zoom)
	checks["the CAP comes back with its airframes"] = restored != null and restored.summary() == summary
	var tomcat_back: Unit = null
	for u in main.simulation.unit_manager.units:
		if u.id == tomcat.id:
			tomcat_back = u
	checks["an airframe is where it was at the save"] = tomcat_back != null and tomcat_back.position == tomcat_at and restored != null and restored.aircraft.has(tomcat_back)
	checks["the observed journal is the one at the save"] = main.radio.journal.size() == journal
	checks["own track numbers are kept"] = tomcat_back != null and main.map.track_number_text(tomcat_back) == number
	await _shot("after-quickload")
	await _key(KEY_O, true, true)
	checks["Ctrl+Shift+O lists the saved engagements"] = main._saves.visible and main._saves._list.get_root().get_child_count() >= 1
	await _shot("saved-engagements")
	await _key(KEY_ESCAPE)
	checks["Escape closes the list"] = not main._saves.visible
	await _key(KEY_M)
	await _key(KEY_F7)
	checks["F7 opens the reference from the desk"] = main._library.visible and not main._menu.visible
	await _key(KEY_ESCAPE)
	await _click_control(main._menu._saves)
	checks["desk button opens the save list"] = main._saves.visible and main._saves._list.has_focus()
	await _key(KEY_ESCAPE)
	checks["closing saves restores the desk keyboard focus"] = main._menu._list.has_focus()
	await _click_control(main._menu._saves)
	await _key(KEY_ENTER)
	checks["loading from the desk restores the paused chart"] = not main._menu.visible and not main._saves.visible and main._command_taken and SimClock.paused and SimClock.sim_time == saved_at
	# A save that passes every check but still cannot be restored (it names an AI side this build
	# would not create) must leave the running engagement as it was.
	var kept_time := SimClock.sim_time
	var kept_units := main.simulation.unit_manager.units.size()
	var unrestorable := main.simulation.capture_snapshot()
	(unrestorable["ai"] as Array).append(["GREEN", {}])
	var bad_path := SaveGame.slot_path("unrestorable")
	SaveGame.write(bad_path, {"serial": SaveGame.next_serial(), "label": "unrestorable"}, {"simulation": unrestorable})
	var why := main.load_engagement(bad_path)
	checks["a save that cannot be restored keeps the running engagement"] = why.contains("kept") and SimClock.sim_time == kept_time and main.simulation.unit_manager.units.size() == kept_units and main._command_taken and main.simulation.air_mission_manager.active_missions("BLUE").size() == 1
	DirAccess.remove_absolute(bad_path)


## The preset chip's menu chooses Classic for this watch and Ctrl+Shift+S saves it; the commander
## then goes back to Normal, and Ctrl+Shift+L brings the engagement back under Classic: its time
## ladder, the chip, manual missile defence on the side's ships and attacks only on orders,
## while the player's own choice stays Normal. (A driven run never writes the
## choice to the player's settings.) The next operation is played under Normal again.
func _classic_save_restores_under_classic() -> void:
	var um := main.simulation.unit_manager
	await _click_control(main.command_bar.buttons["options_menu"])
	await _choose_action({"kind": "palette", "id": "preset_classic"})
	checks["the chip's menu chooses Classic"] = main.options.preset() == GameOptions.CLASSIC and main.command_bar.buttons["options_menu"].text == "CLASSIC 8×"
	checks["Classic puts the side's ships on manual missile defence and attacks on orders"] = _side_defence("BLUE", false) and _side_defence("RED", true) and not um.engage_on_hostile_id.get("BLUE", false)
	await _key(KEY_S, true, true)
	var header := SaveGame.read_header(SaveGame.slot_path(SaveGame.QUICKSAVE))
	checks["the quicksave names the gameplay it was played under"] = str(header.get("gameplay", "")) == "CLASSIC 8×"
	await _click_control(main.command_bar.buttons["options_menu"])
	await _choose_action({"kind": "palette", "id": "preset_normal"})
	checks["back on Normal the ships defend themselves"] = main._preferred.preset() == GameOptions.NORMAL and SimClock.speeds().size() == SimClock.SPEEDS.size() and _side_defence("BLUE", true) and um.engage_on_hostile_id.is_empty()
	await _key(KEY_L, true, true)
	um = main.simulation.unit_manager
	checks["the Classic save restores under Classic"] = main.options.preset() == GameOptions.CLASSIC and Array(SimClock.speeds()) == Array(GameOptions.CLASSIC_SCALES) and main.command_bar.buttons["options_menu"].text == "CLASSIC 8×"
	checks["its ships are back on manual defence and attack on orders"] = _side_defence("BLUE", false) and _side_defence("RED", true) and um.engage_on_hostile_id.is_empty()
	checks["the player's own choice is still Normal, and the desk shows it"] = main._preferred.preset() == GameOptions.NORMAL and main._menu._options.preset() == GameOptions.NORMAL and main._menu._style_buttons[GameOptions.NORMAL].button_pressed
	checks["the radio says the engagement brought its own options"] = main.radio.last_advice.contains("own gameplay options")
	SimClock.set_speed_index(3)
	await _key(KEY_4)
	checks["the fourth original time step runs at eight times real time"] = SimClock.speed_index == 3 and SimClock.speeds()[3] == 8.0
	await _key(KEY_5)
	checks["the number keys stop at the saved ceiling"] = SimClock.speed_index == 3 and main.radio.last_advice.contains("ceiling")
	SimClock.set_speed_index(0)


## Combat drops an accelerated watch to real time only for what the player's side could know of:
## a salvo fired, or a ship lost, by another side nobody of ours holds or can see leaves the clock
## alone (it would otherwise announce the enemy); our own launch brings it down at once.
func _clock_answers_only_what_the_side_could_see() -> void:
	var unseen: Unit = null
	for u: Unit in main.simulation.unit_manager.units:
		if u.faction != "BLUE" and u.alive and not u.weapons.is_empty() and not main._combat_observed(u, false):
			unseen = u
			break
	var own: Unit = null
	for u: Unit in main.simulation.unit_manager.get_faction_units("BLUE"):
		if not u.weapons.is_empty():
			own = u
			break
	if unseen == null or own == null:
		checks["an unseen armed enemy and an armed ship of ours to test the clock with"] = false
		return
	facts["unseen_shooter"] = unseen.callsign
	SimClock.set_speed_index(3)
	main._on_weapon_launched(unseen, unseen.weapons[0], Track.new(), 1)
	main._on_unit_destroyed(unseen, unseen.faction)
	var kept := SimClock.speed_index == 3
	main._on_weapon_launched(own, own.weapons[0], Track.new(), 1)
	checks["the clock ignores combat nobody of ours could see, and answers our own"] = kept and SimClock.speed_index == 0


## Every live ship and aircraft of a side on automatic (or manual) missile defence.
func _side_defence(faction: String, automatic: bool) -> bool:
	var units := main.simulation.unit_manager.get_faction_units(faction)
	return not units.is_empty() and units.all(func(u: Unit) -> bool: return not u.alive or u.auto_air_defence == automatic)


## Clicks the row of the open CDS menu whose action carries these values.
func _choose_action(wanted: Dictionary) -> void:
	var menu := main._cds_menus._root
	if menu == null:
		checks["menu available for " + str(wanted)] = false
		return
	var table: Dictionary = main._cds_menus._actions.get(menu.get_instance_id(), {})
	for id: int in table:
		var action: Dictionary = table[id]
		var matches := true
		for key: String in wanted:
			if action.get(key) != wanted[key]:
				matches = false
		if matches:
			await _popup_click(menu, menu.get_item_index(id))
			return
	checks["action available: " + str(wanted)] = false
	main._cds_menus.close()
	await _frames()


func _escort_returns_to_station() -> void:
	main.start_scenario(PASSAGE)
	checks["a new operation is played under the player's own options again"] = main.options.preset() == GameOptions.NORMAL and SimClock.speeds().size() == SimClock.SPEEDS.size() and _side_defence("BLUE", true)
	_clock_answers_only_what_the_side_could_see()
	await _take_command()
	var frigate: Unit
	for u: Unit in main.simulation.unit_manager.get_faction_units("BLUE"):
		if u.spec.id == "rnon_ffg_fridtjof_nansen":
			frigate = u
	if frigate == null:
		checks["Northern Passage escort found"] = false
		return
	var guide := frigate.formation_leader
	checks["the escort starts on its screen station"] = frigate.station_kind == "formation" and frigate.on_station()
	var unknown: Track
	for second in 240:
		SimClock.advance(1.0)
		for t: Track in main.simulation.track_manager.tracks_for(frigate):
			if t.identity == "UNKNOWN" and t.classification < Track.Classification.CLASS_KNOWN and UnitManager.investigation_rejection(frigate, t) == "":
				unknown = t
				break
		if unknown != null:
			break
	checks["real sensors produce a contact to investigate"] = unknown != null
	if unknown == null:
		return
	main.map.select_units([frigate])
	await _frames()
	await _chart_click(unknown.position, MOUSE_BUTTON_RIGHT)
	checks["right-click on the unknown sends the escort to look"] = frigate.investigation_track == unknown
	checks["the screen station is kept while it looks"] = frigate.station_kind == "formation" and frigate.station_leader == guide and not frigate.on_station()
	var ended := false
	for second in 900:
		SimClock.advance(1.0)
		if frigate.investigation_track == null:
			ended = true
			break
	facts["investigation_result"] = frigate.investigation_result
	checks["the investigation ends on its own"] = ended
	checks["the orders line offers the way back"] = DataDisplay.orders_text(frigate).contains("S returns to") or frigate.on_station()
	await _shot("escort-off-station")
	main.map.select_units([frigate])
	await _key(KEY_S)
	checks["S re-forms the escort on its guide"] = frigate.formation_leader == guide and frigate.on_station()
	SimClock.advance(120.0)
	checks["the escort steers back toward its station"] = frigate.position.distance_to(Formation.station_for(frigate)) < 12.0


## Fly a transport through F3 using the shipped exercise and the real board.
func _pacific_lift() -> void:
	main.start_scenario("res://data/scenarios/lifeline_01_marianas.json")
	await _take_command()
	var base := _find("Andersen Air Force Base")
	var field := _find("Saipan International Airport")
	if base == null or field == null:
		checks["both relay airfields are present"] = false
		return
	main.map.select_units([base])
	await _frames()
	await _key(KEY_F3)
	var panel := main._air_operations
	var tabs := panel._plan_tabs.get_tab_bar()
	await _click(tabs.global_position + tabs.get_tab_rect(3).get_center())
	var index := panel._type_ids.find("usaf_c17a")
	if index >= 0 and panel._type_picker.selected != index:
		await _click_control(panel._type_picker)
		await _popup_click(panel._type_picker.get_popup(), index)
	checks["lift shows four crates and Saipan before booking"] = panel._airlifting and not panel._launch.disabled and panel._airlift_destination == field and panel._launch_hint.text.contains("4 service crates")
	await _shot("airlift-departure")
	await _click_control(panel._launch)
	var plane := _find("C-17A 1")
	checks["dispatch books a single spot at Saipan"] = plane != null and field.inbound_aircraft == [plane] and panel._receipt.text.contains("Saipan")
	await _key(KEY_ESCAPE)
	SimClock.set_paused(true)
	SimClock.advance(1450)
	main.map.select_units([field])
	await _key(KEY_F3)
	checks["four service crates available on touchdown"] = plane != null and plane.home == field and field.service_crates == 4 and field.inbound_aircraft.is_empty()
	checks["flight history records an outbound airlift and delivery"] = panel.flight_history.any(func(r: Dictionary) -> bool: return r.event == "Airlift") and panel.flight_history.any(func(r: Dictionary) -> bool: return r.event == "Delivered" and r.detail.contains("4 service crates"))
	checks["radio reports the airfield landing"] = main.radio.history.any(func(line: String) -> bool: return line.contains("C-17A 1: Landed at Saipan International Airport"))
	await _shot("airlift-arrival")
	await _key(KEY_ESCAPE)


## Select a real cutter and send the helicopter through the same F3 board.
## An order, a pickup and a safe return each have a different count.
## A derived, unsaved exercise. Leave the published cargo trial alone.
func _evacuation() -> void:
	var doc := ScenarioLoader.load_file("res://data/scenarios/lifeline_01_marianas.json")
	doc["name"] = "Island evacuation"
	doc["id"] = "custom_evacuation_trial"
	const FROM := "Andersen Air Force Base"
	const TO := "Saipan International Airport"
	for unit: Dictionary in doc.units:
		if unit.callsign == FROM:
			unit["awaiting_evacuation"] = 29
			unit["evacuate_to"] = TO
	var loaded := main.start_scenario("res://work/evacuation_trial.json", doc)
	checks["custom evacuation exercise opens"] = loaded
	if not loaded:
		return
	await _take_command()
	var base := _find(FROM)
	var dest := _find(TO)
	var plane := _find("C-5M 1")
	main.map.select_units([base])
	await _frames()
	await _key(KEY_F3)
	var panel := main._air_operations
	var tabs := panel._plan_tabs.get_tab_bar()
	await _click(tabs.global_position + tabs.get_tab_rect(3).get_center())
	checks["Airlift starts with cargo selected"] = panel._airlifting and not panel._evacuating()
	await _click_control(panel._payload)
	await _popup_click(panel._payload.get_popup(), 1)
	var index := panel._type_ids.find("usaf_c5m")
	if index >= 0 and panel._type_picker.selected != index:
		await _click_control(panel._type_picker)
		await _popup_click(panel._type_picker.get_popup(), index)
	checks["evacuation names its field and the exact boarding group"] = panel._evacuating() and not panel._launch.disabled and panel._airlift_destination == dest and panel._launch_hint.text.contains("29 people")
	checks["departure field and dispatch controls fit"] = panel._payload.get_global_rect().end.x <= panel._airlift_picker.get_global_rect().position.x and main.get_viewport_rect().encloses(panel._launch.get_global_rect())
	await _shot("evacuation")
	await _click_control(panel._launch)
	checks["one departure reserves all 29 seats"] = plane != null and plane.evacuation_party == 29 and Airlift.waiting(base) == 0 and panel._airlift_help.text.contains("29 booked") and panel._launch.disabled
	await _key(KEY_ESCAPE)
	SimClock.set_paused(true)
	SimClock.advance(1500)
	checks["arrival counts people separately from cargo"] = plane != null and plane.home == dest and base.people_evacuated == 29 and dest.cargo_received == 0
	checks["receipt and log include the evacuation"] = panel.flight_history.any(func(row: Dictionary) -> bool: return row.get("event") == "Evacuated") and main.radio.history.any(func(line: String) -> bool: return line.contains("29 people evacuated"))
	await _shot("evacuation-landed")


func _rescue() -> void:
	main.start_scenario("res://data/scenarios/lifeline_03_squall.json")
	await _take_command()
	var cutter := _find("USCGC Bertholf")
	var ship := _find("USNS Pecos")
	var a := _find("Jayhawk 1")
	if cutter == null or ship == null or a == null:
		checks["the cutter, rescue crew and ship are on the watch"] = false
		return
	main.map.select_units([cutter])
	await _frames()
	await _key(KEY_F3)
	var panel := main._air_operations
	var tabs := panel._plan_tabs.get_tab_bar()
	await _click(tabs.global_position + tabs.get_tab_rect(4).get_center())
	var index := panel._type_ids.find("uscg_mh60t")
	if index >= 0 and panel._type_picker.selected != index:
		await _click_control(panel._type_picker)
		await _popup_click(panel._type_picker.get_popup(), index)
	checks["F3 offers the cutter's Jayhawk for four from Pecos"] = panel._rescuing and panel._airlift_destination == ship and panel._launch_hint.text.contains("4 people") and not panel._launch.disabled
	await _shot("rescue-plan")
	await _click_control(panel._launch)
	checks["dispatch reserves people without claiming a pickup"] = a.rescue_ship == ship and ship.awaiting_rescue == 6 and panel._receipt.text.contains("Pecos") and panel._rescue_help.text.contains("4 assigned")
	await _key(KEY_ESCAPE)
	SimClock.set_paused(true)
	for i in 240:
		SimClock.advance(5)
		if a.rescue_elapsed_s > 0:
			break
	var trip := RescueFlight.transfer_time(maxi(a.rescue_party, 1)) / maxf(a.rescue_party, 1)
	if a.rescue_elapsed_s > 0.0:
		SimClock.advance(maxf(0.0, trip * 0.51 - a.rescue_elapsed_s))
	main.map.select_units([a])
	await _frames()
	checks["the pickup takes time over a moving ship"] = AirOperations.status_text(a) == "PICKUP" and ship.people_rescued == 0 and a.people_aboard == 0
	await _shot("rescue-hover")
	var view := main._world_view
	checks["a working lift offers a close view in the normal pane"] = view._lift_button.visible and view._lift_button.text == "Hoist" and view._scene.rescue.visible
	if view._lift_button.visible:
		await _click_control(view._lift_button)
		checks["follow the basket without changing the chart hook"] = view._lift.flight == a and main.map.selected == [a] and view._lift_button.text == "Orbit"
		await _shot("rescue-hoist")
		await _click_control(view._full_button)
		checks["the full view keeps the hoist and its counter"] = main._world_full and view._lift.flight == a and view._motion_label.text.contains("Lift 1 of 4")
		await _shot("rescue-deck")
		var pose := view._scene.rescue.basket.transform
		var when := SimClock.sim_time
		await _key(KEY_S, true, true)
		SimClock.advance(0.188 * trip)
		await _frames()
		checks["passenger crosses from deck to cabin"] = view._scene.rescue.basket.position.y > view._scene.rescue.handler.position.y + 3.0 and a.people_aboard == 0
		await _shot("rescue-basket")
		await _key(KEY_L, true, true)
		cutter = _find("USCGC Bertholf")
		ship = _find("USNS Pecos")
		a = _find("Jayhawk 1")
		checks["the hoist reloads on the new aircraft object at the saved instant"] = SimClock.sim_time == when and view._lift.flight == a and main._world_full
		checks["the basket resumes on the same spot"] = view._scene.rescue.visible and view._scene.rescue.basket.transform.is_equal_approx(pose)
		await _shot("rescue-restored")
		if cutter == null or a == null or ship == null:
			checks["all three units remain after the reload"] = false
			return
		await _click_control(view._full_button)
		checks["back to the chart with the same crew"] = not main._world_full and view._lift.flight == a
	SimClock.advance(82)
	await _frames()
	checks["the last pickup returns to the aircraft"] = not view._lift_button.visible and view._lift.flight == null and main.map.selected == [a]
	checks["boarding gives no credit until touchdown"] = a.people_aboard == 4 and ship.awaiting_rescue == 2 and ship.people_rescued == 0
	SimClock.advance(1100)
	main.map.select_units([cutter])
	await _key(KEY_F3)
	panel._lower_tabs.current_tab = 2
	checks["only the four who landed were credited"] = ship.people_rescued == 4 and a.people_aboard == 0 and not main.simulation.mission_manager.objective("oiler").complete
	checks["flight history includes both ends of the rescue"] = panel.flight_history.any(func(r: Dictionary) -> bool: return r.event == "Pickup" and r.detail.contains("Pecos")) and panel.flight_history.any(func(r: Dictionary) -> bool: return r.event == "Rescued" and r.detail.contains("Bertholf"))
	await _shot("rescue-landed")
	await _key(KEY_ESCAPE)


## Take Command on the operation's briefing with the mouse, as a player does, and hold the clock
## on the same press so frame time cannot move the opening picture.
func _take_command() -> void:
	main._show_briefing()
	await _frames()
	main._briefing._start.pressed.connect(func() -> void: SimClock.set_paused(true), CONNECT_ONE_SHOT)
	await _click_control(main._briefing._start)
	SimClock.set_paused(true)
	checks["Take Command through the briefing (%s)" % main.simulation.scenario_name] = main._command_taken and not main._briefing.visible


func _find(callsign: String) -> Unit:
	for u in main.simulation.unit_manager.units:
		if u.callsign == callsign:
			return u
	return null


func _frames() -> void:
	await tree.process_frame
	await tree.process_frame


func _key(code: Key, shift := false, ctrl := false) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.shift_pressed = shift
		event.ctrl_pressed = ctrl
		event.pressed = pressed
		main.get_viewport().push_input(event, true)
		await tree.process_frame
	await _frames()


func _click_control(control: Control) -> void:
	await _click(control.get_global_rect().get_center())


func _chart_click(world: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	await _click(main.map.get_global_transform_with_canvas() * main.map.world_to_screen(world), button)


func _chart_motion(world: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = main.map.get_global_transform_with_canvas() * main.map.world_to_screen(world)
	main.get_viewport().push_input(event, true)
	await _frames()


func _click(point: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	main.get_viewport().push_input(motion, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = point
		event.pressed = pressed
		main.get_viewport().push_input(event, true)
		await tree.process_frame
	await _frames()


## Embedded popup hit testing reads the actual pointer: warp to the row, then press and release.
func _popup_click(menu: PopupMenu, index: int) -> void:
	await tree.create_timer(0.2).timeout
	var point := Vector2(-1, -1)
	for y in range(6, menu.size.y, 5):
		var candidate := Vector2(menu.size.x * 0.5, y)
		menu.warp_mouse(candidate)
		await _frames()
		if menu.get_focused_item() == index:
			point = candidate
			break
	if point.x < 0:
		checks["popup row hittable: %d" % index] = false
		menu.hide()
		await _frames()
		return
	var window_id := menu.get_window_id()
	var input_point := Vector2(DisplayServer.mouse_get_position() - DisplayServer.window_get_position(window_id))
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.window_id = window_id
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = input_point
		event.global_position = input_point
		event.pressed = pressed
		Input.parse_input_event(event)
		await tree.process_frame
	await _frames()


func _shot(label: String) -> void:
	if not capture:
		return
	await _frames()
	await RenderingServer.frame_post_draw
	var frame := main.get_viewport().get_texture().get_image()
	var path := output_dir.path_join("%s-%d.png" % [label, frame.get_width()])
	checks["screenshot: " + label] = frame.save_png(path) == OK
	shots.append(path)


func _finish() -> void:
	var logged: Array[String] = errors.take_errors()
	checks["no unexpected engine errors"] = logged.is_empty()
	var failures := 0
	for check: String in checks:
		if not checks[check]:
			print("FAIL: " + check)
			failures += 1
	var result := {"window": [tree.root.size.x, tree.root.size.y], "checks": checks, "facts": facts, "errors": logged, "screenshots": shots}
	var file := FileAccess.open(output_dir.path_join("air-missions-%d.json" % tree.root.size.x), FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t") + "\n")
	file.close()
	print("[Air missions] %d checks, %d failed" % [checks.size(), failures])
	OS.remove_logger(errors)
	tree.quit(1 if failures else 0)

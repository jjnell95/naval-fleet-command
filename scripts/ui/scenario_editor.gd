class_name ScenarioEditor
extends PanelContainer
## In-game scenario editor. Place platforms on a chart, set headings, patrol routes, objectives
## and the environment, then save under user://scenarios, share as JSON, or play straight away.
## Produces the same JSON the built-in missions use, so anything the loader accepts can be built.

signal play_requested(path: String)
signal battle_plans_requested()
signal closed()

enum Mode { PLACE, MOVE, PATROL, AREA, COAST, MINES }

const FACTIONS := ["BLUE", "RED", "NEUTRAL"]
const Desk := preload("res://scripts/ui/operations_style.gd")
const Protection := preload("res://scripts/ui/editor_protection.gd")
const Search := preload("res://scripts/ui/equipment_search.gd")
const AirWingEditor := preload("res://scripts/ui/air_wing_editor.gd")
const RadioEditor := preload("res://scripts/ui/scenario_radio.gd")
const EMPTY_PALETTE_HINT := "No platforms match. Change the search or equipment era to place a unit."
const OBJECTIVE_KINDS := ["Survive for a time", "Destroy the opposing force", "Reach an area", "Hold an area continuously", "Recover aircraft", "Deliver supplies by air", "Rescue people at sea", "Evacuate by air"]
const OBJECTIVE_TYPES := ["time_elapsed", "force_destroyed", "reach_area", "hold_area", "aircraft_recovered", "supplies_delivered", "people_rescued", "people_evacuated"]
## Coastline vertices are snapped much finer than units: half a mile either way is nothing to a
## ship's start position and everything to the shape of a headland.
const COAST_SNAP_NM := 0.1

var scenario: Dictionary = {}
var selected_index := -1
var mode: Mode = Mode.PLACE
var palette_platform := ""
## The coastline being drawn or edited, and a live model of every coastline in the scenario. The
## editor keeps its own Landmass list rather than pushing into the static Terrain, which belongs
## to whatever mission is loaded behind this screen.
var coast_index := -1
## The minefield being edited, and the first corner of one being laid (INF when none is).
var field_index := -1
var field_corner := Vector2.INF
var _land: Array[Landmass] = []

var _chart: Chart
var _palette: ItemList
var _preview: PlatformPortrait
var _palette_specs: Array = []
var _status: Label
var _name: LineEdit
var _description: TextEdit
var _extent: SpinBox
var _sea: SpinBox
var _weather_button: Button
var _weather: VBoxContainer
var _start_hour: SpinBox
var _start_minute: SpinBox
var _sunlight: Label
var _wind_speed: SpinBox
var _wind_from: SpinBox
var _visibility: SpinBox
var _cloud_cover: SpinBox
var _rain: SpinBox
var _snowfall: SpinBox
var _drift_ice: SpinBox
var _layer: SpinBox
var _cz: SpinBox
var _minutes: SpinBox
var _hold_seconds: SpinBox
var _sample_depth: OptionButton
var _contest: CheckBox
var _advantage: SpinBox
var _task_properties: VBoxContainer
var _objective_kind: OptionButton
var _objective_text: LineEdit
var _unit_box: VBoxContainer
var _properties_scroll: ScrollContainer
var _unit_title: Label
var _callsign: LineEdit
var _ship_names: MenuButton
var _faction: OptionButton
var _heading: SpinBox
var _speed: SpinBox
var _rescue_count: SpinBox
var _evacuation_count: SpinBox
var _depth: SpinBox
var _radar: CheckBox
var _protect: CheckBox
var _posture: OptionButton
var _home: OptionButton
var _mode_buttons: Array[Button] = []
var _json_popup: PopupPanel
var _json_text: TextEdit
var _json_error: Label
var _load_menu: OptionButton
var _sentence_tasks := {}  # victory sentence -> the tasks it was written for
var _filed := {}  # the mission as last opened, saved or started: what has_unsaved_work compares with
var _syncing := false
var _mine_box: MinefieldEditor
var _coast_name: LineEdit
var _coast_elevation: SpinBox
var _coast_title: Label
var _palette_search: LineEdit
var _palette_era: OptionButton
var _place_count: SpinBox
var _roster_popup: PopupPanel
var _radio_popup: RadioEditor
var _roster_search: LineEdit
var _roster_units: ItemList
var _roster_count: Label
var _roster_inspect: Button
var _tasks: ItemList
var _task_index := 0
var _sequence: CheckBox
var _scope: OptionButton
var _objective_radius: SpinBox
var _area_label: LineEdit
var _objective_count: SpinBox
var _max_opponents: SpinBox
var _victory_mode: OptionButton
var _arrival: SpinBox
var _unit_policy: OptionButton
var _loadout_box: VBoxContainer
var _wing_box: AirWingEditor
var _recipe_popup: PopupPanel
var _recipe_total: Label
var _recipe_counts: Dictionary = {}
var _class_picker: FleetClassPicker
var _class_buttons := {}
var _class_previews := {}
var _class_captions := {}
var _era_classes := {}
var _recipe_controls := {}
var _reload_recipe: Button
const RECIPE_PATTERNS := ["screen", "column", "abreast", "wedge", "dispersed"]
const FLEET_PRESETS := {
	14: [6, 1, 1], 100: [46, 2, 4], 300: [140, 3, 10], 1000: [480, 6, 20],
}
var _recipe_generate: Button
var _recipe := {"seed": 29, "year": 2027, "region": 0, "blue_ships": 6, "red_ships": 6, "blue_carriers": 1, "red_carriers": 0, "blue_subs": 1, "red_subs": 1, "aircraft_per_carrier": 24, "formation": "screen", "sea_state": 2, "coastlines": false, "us_ship_names": true}
var _history: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
## One undo step for a typing session, even on a large fleet.
var _typing: Control
var _opened_path := ""


func _ready() -> void:
	theme_type_variation = "OverlayPanel"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = Desk.workshop()
	add_child(UITheme.backdrop())
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_%s" % side, 20)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)
	var sheet := PanelContainer.new()
	sheet.theme_type_variation = "JfcDialog"
	margin.add_child(sheet)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	sheet.add_child(v)

	var head := UITheme.dialog_header("Mission editor", func() -> void: closed.emit(), "Esc", true)
	v.add_child(head)
	# The drop-down of missions sits beside CLOSE at the height of the editor's other controls.
	_load_menu = OptionButton.new()
	_load_menu.focus_mode = Control.FOCUS_ALL
	_load_menu.custom_minimum_size = Vector2(230, 30)
	_load_menu.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_load_menu.item_selected.connect(_on_load_selected)
	head.add_child(_load_menu)
	head.move_child(_load_menu, 1)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 6)
	v.add_child(tools)
	_button(tools, "FLEET BUILDER", _open_recipe)
	_button(tools, "BATTLE PLANS", battle_plans_requested.emit).name = "BattlePlans"
	_button(tools, "UNIT ROSTER", _open_roster)
	_button(tools, "RADIO", func() -> void: _radio_popup.open_for(scenario)).tooltip_text = "Add radio messages by time or completed task."
	_button(tools, "NEW", _ask_new)
	_button(tools, "UNDO", undo)
	_button(tools, "REDO", redo)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(gap)
	_button(tools, "SAVE", save)
	_button(tools, "EXPORT JSON", _export_json)
	_button(tools, "IMPORT JSON", _import_json)
	var play := _button(tools, "SAVE AND PLAY", _play)
	play.theme_type_variation = "PrimaryButton"
	Desk.primary(play)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)

	# Left: platform palette.
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 250
	left.add_theme_constant_override("separation", 6)
	body.add_child(left)
	var ph := Label.new()
	ph.text = "PLATFORMS  ·  click the chart to place"
	ph.theme_type_variation = "HeaderLabel"
	left.add_child(ph)
	_palette_search = LineEdit.new()
	_palette_search.placeholder_text = "Search class, nation or platform"
	_palette_search.text_changed.connect(func(_text: String) -> void: _fill_palette())
	left.add_child(_palette_search)
	_palette_era = OptionButton.new()
	for text: String in ["All equipment", "Modern equipment", "1990 equipment"]:
		_palette_era.add_item(text)
	_palette_era.item_selected.connect(func(_i: int) -> void: _fill_palette())
	left.add_child(_palette_era)
	_place_count = _spin(left, "Place / clone quantity", 1, ScenarioWorkshop.MAX_AUTHORED_UNITS, 1, func(_v: float) -> void: pass)
	_palette = ItemList.new()
	_palette.theme_type_variation = "MenuList"
	_palette.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_palette.focus_mode = Control.FOCUS_ALL
	_palette.add_theme_font_size_override("font_size", 11)
	_palette.add_theme_constant_override("v_separation", 5)
	_palette.item_selected.connect(func(i: int) -> void:
		palette_platform = _palette_specs[i].id
		_preview.spec_override = _palette_specs[i]
		_set_mode(Mode.PLACE))
	left.add_child(_palette)
	# Recognition preview of the platform about to be placed.
	_preview = PlatformPortrait.new()
	_preview.add_theme_color_override("title_color", Desk.CYAN)
	_preview.custom_minimum_size.y = 96
	left.add_child(_preview)
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 4)
	left.add_child(modes)
	for entry in [["PLACE", Mode.PLACE], ["MOVE", Mode.MOVE], ["PATROL", Mode.PATROL], ["AREA", Mode.AREA], ["COAST", Mode.COAST], ["MINES", Mode.MINES]]:
		var b := Button.new()
		b.text = entry[0]
		b.theme_type_variation = "SegmentButton"
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_ALL
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: _set_mode(entry[1]))
		modes.add_child(b)
		_mode_buttons.append(b)
	var hint := Label.new()
	hint.text = "Wheel to zoom, right drag to pan. Delete removes the selection or the last point in COAST. (P) marks a protected unit."
	hint.theme_type_variation = "DimLabel"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 10)
	left.add_child(hint)

	# Centre: chart.
	var centre := VBoxContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(centre)
	_chart = Chart.new()
	_chart.ruler = Chart.Ruler.new()
	_chart.editor = self
	_chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	centre.add_child(_chart)
	centre.add_child(_chart.ruler)

	# Right: properties.
	var right := ScrollContainer.new()
	_properties_scroll = right
	right.custom_minimum_size.x = 330
	right.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(right)
	var props := VBoxContainer.new()
	props.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	props.add_theme_constant_override("separation", 5)
	right.add_child(props)
	_section(props, "SCENARIO")
	_name = _line(props, "Name", func(t: String) -> void:
		if scenario.get("name", "") == t:
			return
		_checkpoint_text(_name)
		scenario["name"] = t
		_chart.queue_redraw()
		if _opened_path.is_empty():
			scenario["id"] = _slug(t))
	_name.focus_exited.connect(_end_typing)
	_description = TextEdit.new()
	_description.custom_minimum_size.y = 110
	_description.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_description.placeholder_text = "Situation and intent, shown in the briefing"
	_description.text_changed.connect(func() -> void:
		if _syncing or scenario.get("description", "") == _description.text:
			return
		_checkpoint_text(_description)
		scenario["description"] = _description.text)
	_description.focus_exited.connect(_end_typing)
	props.add_child(_description)
	_extent = _spin(props, "Chart width (nm)", 1, 1200, 1, func(v: float) -> void:
		if scenario["map"].get("extent_nm", 160) == v:
			return
		_checkpoint()
		scenario["map"]["extent_nm"] = v
		if _chart._auto_fit:
			_chart.fit()
		else:
			_chart.queue_redraw())
	_sea = _spin(props, "Sea state (0 calm – 6 high)", 0, 6, 1, func(v: float) -> void: _edit_weather("sea_state", int(v)))
	_build_weather(props)
	_section(props, "OBJECTIVE")
	_tasks = ItemList.new()
	_tasks.theme_type_variation = "MenuList"
	_tasks.custom_minimum_size.y = 90
	_tasks.item_selected.connect(func(i: int) -> void:
		_task_index = i
		_sync_task()
		_chart.queue_redraw())
	props.add_child(_tasks)
	var tasks_row := HBoxContainer.new()
	props.add_child(tasks_row)
	_button(tasks_row, "ADD TASK", _add_task)
	_button(tasks_row, "REMOVE TASK", _remove_task)
	_victory_mode = OptionButton.new()
	_victory_mode.add_item("Complete every victory task")
	_victory_mode.add_item("Complete any victory task")
	_victory_mode.item_selected.connect(func(i: int) -> void:
		var mode := "all" if i == 0 else "any"
		if not _syncing and scenario.get("victory_mode", "all") != mode:
			_checkpoint()
			scenario["victory_mode"] = mode)
	props.add_child(_victory_mode)
	_task_properties = VBoxContainer.new()
	_task_properties.add_theme_constant_override("separation", 5)
	props.add_child(_task_properties)
	_build_task_properties(_task_properties)
	_objective_text = _line(props, "Mission statement", func(t: String) -> void:
		if scenario["objectives"].get("text", "") != t:
			_checkpoint_text(_objective_text)
			scenario["objectives"]["text"] = t)
	_objective_text.focus_exited.connect(_end_typing)
	var area_hint := Label.new()
	area_hint.text = "Choose AREA and click the chart to position a reach or hold task. Tick PROTECT on a unit to make its loss end the mission."
	area_hint.theme_type_variation = "DimLabel"
	area_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	area_hint.add_theme_font_size_override("font_size", 10)
	props.add_child(area_hint)

	_unit_box = VBoxContainer.new()
	_unit_box.add_theme_constant_override("separation", 5)
	props.add_child(_unit_box)
	_section(_unit_box, "SELECTED UNIT")
	_unit_title = Label.new()
	_unit_title.theme_type_variation = "DimLabel"
	_unit_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_unit_box.add_child(_unit_title)
	var unit_actions := HBoxContainer.new()
	_unit_box.add_child(unit_actions)
	_button(unit_actions, "CLONE", duplicate_selected).tooltip_text = "Clone the selected unit using the place / clone quantity."
	_button(unit_actions, "CLEAR PATROL", func() -> void:
		if selected_index >= 0 and scenario["units"][selected_index].has("patrol_nm"):
			_checkpoint()
			scenario["units"][selected_index].erase("patrol_nm")
			_chart.queue_redraw())
	_button(unit_actions, "DELETE UNIT", delete_selected)
	_callsign = LineEdit.new()
	_callsign.placeholder_text = "Callsign"
	_callsign.text_submitted.connect(_commit_callsign)
	_callsign.focus_exited.connect(func() -> void: _commit_callsign(_callsign.text))
	var names := HBoxContainer.new()
	_unit_box.add_child(names)
	_callsign.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(_callsign)
	_ship_names = MenuButton.new()
	_ship_names.name = "ShipNames"
	_ship_names.text = "NAMES ▾"
	_ship_names.tooltip_text = "Choose a U.S. ship name from this class’s history. Some vessels have retired."
	_ship_names.get_popup().about_to_popup.connect(_build_ship_names)
	_ship_names.get_popup().index_pressed.connect(_choose_ship_name)
	names.add_child(_ship_names)
	_faction = OptionButton.new()
	_faction.focus_mode = Control.FOCUS_ALL
	for f in FACTIONS:
		_faction.add_item(f)
	_faction.item_selected.connect(func(i: int) -> void: _unit_set("faction", FACTIONS[i]))
	_unit_box.add_child(_faction)
	_heading = _spin(_unit_box, "Heading (°)", 0, 359, 1, func(v: float) -> void: _unit_set("heading_deg", v))
	_rescue_count = _spin(_unit_box, "Awaiting rescue", 0, RescueFlight.MAX_WAITING, 1, func(v: float) -> void: _unit_set("awaiting_rescue", int(v)))
	_evacuation_count = _spin(_unit_box, "Awaiting evacuation", 0, RescueFlight.MAX_WAITING, 1, func(v: float) -> void: _unit_set("awaiting_evacuation", int(v)))
	_evacuation_count.tooltip_text = "People leaving this airfield. In F3 choose Airlift → Evacuate to and another friendly airfield."
	_rescue_count.tooltip_text = "People to pick up from this ship. Use Rescue in Air Operations to bring them back."
	_speed = _spin(_unit_box, "Speed (kn)", 0, 1500, 1, func(v: float) -> void: _unit_set("speed_kn", v))
	_depth = _spin(_unit_box, "Depth (m, submarines)", 0, 600, 5, func(v: float) -> void: _unit_set("depth_m", v))
	_radar = CheckBox.new()
	_radar.text = "Radar on at start"
	_radar.focus_mode = Control.FOCUS_ALL
	_radar.toggled.connect(func(on: bool) -> void: _unit_set("radar_on", on))
	_unit_box.add_child(_radar)
	_protect = CheckBox.new()
	_protect.text = "PROTECT: mission fails if lost"
	_protect.tooltip_text = "Applies immediately, regardless of cause. Conditional loss rules stay separate."
	_protect.focus_mode = Control.FOCUS_ALL
	_protect.toggled.connect(func(on: bool) -> void: _set_protected(on))
	_unit_box.add_child(_protect)
	_posture = OptionButton.new()
	_posture.focus_mode = Control.FOCUS_ALL
	_posture.add_item("AI posture: standard")
	_posture.add_item("AI posture: breakout (presses on)")
	_posture.item_selected.connect(func(i: int) -> void: _unit_set("ai_posture", "breakout" if i == 1 else "standard"))
	_unit_box.add_child(_posture)
	_home = OptionButton.new()
	_home.focus_mode = Control.FOCUS_ALL
	_home.fit_to_longest_item = false
	_home.clip_text = true
	_home.tooltip_text = "Friendly bases with a compatible deck and room when this aircraft arrives."
	_home.item_selected.connect(func(i: int) -> void:
		if not _home.is_item_disabled(i):
			_unit_set("home", _home.get_item_metadata(i)))
	_unit_box.add_child(_home)
	_arrival = _spin(_unit_box, "Arrival (min, 0 = opening force)", 0, 480, 1, func(v: float) -> void: _unit_set("editor_arrival_s", v * 60))
	_unit_policy = OptionButton.new()
	for policy: String in ["balanced", "conserve", "saturation"]:
		_unit_policy.add_item("Defence: " + policy)
	_unit_policy.item_selected.connect(func(i: int) -> void: _unit_set("defence_policy", ["balanced", "conserve", "saturation"][i]))
	_unit_box.add_child(_unit_policy)
	_loadout_box = VBoxContainer.new()
	_unit_box.add_child(_loadout_box)
	_wing_box = AirWingEditor.new()
	_wing_box.edited.connect(_apply_wing)
	_unit_box.add_child(_wing_box)

	_section(props, "MINEFIELDS")
	_mine_box = MinefieldEditor.new()
	_mine_box.changed.connect(_edit_minefield)
	_mine_box.delete_requested.connect(delete_minefield)
	props.add_child(_mine_box)

	_section(props, "COASTLINE")
	_coast_title = Label.new()
	_coast_title.theme_type_variation = "DimLabel"
	_coast_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props.add_child(_coast_title)
	_coast_name = _line(props, "Landmass name", func(t: String) -> void: _coast_set_name(t))
	_coast_name.focus_exited.connect(_end_typing)
	_coast_elevation = _spin(props, "Elevation (m)", 0, 3000, 0.01, func(v: float) -> void: _coast_set_elevation(v))
	_coast_elevation.custom_arrow_step = 20
	var coast_row := HBoxContainer.new()
	props.add_child(coast_row)
	_button(coast_row, "FINISH", func() -> void: finish_coast())
	_button(coast_row, "UNDO POINT", func() -> void: undo_coast_point())
	_button(coast_row, "DELETE", func() -> void: delete_coast())

	_status = Label.new()
	_status.theme_type_variation = "DimLabel"
	_status.clip_text = true
	v.add_child(_status)

	_json_popup = PopupPanel.new()
	_json_popup.theme = Desk.workshop()
	var pv := VBoxContainer.new()
	pv.custom_minimum_size = Vector2(760, 460)
	_json_popup.add_child(pv)
	var pl := Label.new()
	pl.text = "Scenario JSON. Copy it to share, or paste one here and press LOAD FROM TEXT."
	pv.add_child(pl)
	_json_text = TextEdit.new()
	_json_text.add_theme_font_override("font", UITheme.mono_font())
	_json_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pv.add_child(_json_text)
	_json_error = Label.new()
	_json_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_json_error.add_theme_color_override("font_color", Desk.WARNING)
	_json_error.hide()
	pv.add_child(_json_error)
	var pb := HBoxContainer.new()
	pv.add_child(pb)
	_button(pb, "LOAD FROM TEXT", _import_text)
	_button(pb, "COPY TO CLIPBOARD", func() -> void:
		DisplayServer.clipboard_set(_json_text.text)
		_say("Copied", false))
	_button(pb, "CLOSE", func() -> void: _json_popup.hide())
	add_child(_json_popup)
	_build_recipe_popup()
	_build_roster_popup()
	_radio_popup = RadioEditor.new()
	_radio_popup.theme = Desk.workshop()
	_radio_popup.changing.connect(_checkpoint)
	add_child(_radio_popup)

	_fill_palette()
	new_scenario()
	_set_mode(Mode.PLACE)


func focus_default() -> void:
	if visible and _load_menu != null:
		_load_menu.grab_focus()


# --- Construction helpers ----------------------------------------------------------------

func _button(parent: Node, text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(on_pressed)
	parent.add_child(b)
	return b


func _build_weather(props: VBoxContainer) -> void:
	_weather_button = _button(props, "WEATHER & TIME", func() -> void:
		_weather.visible = _weather_button.button_pressed)
	_weather_button.toggle_mode = true
	_weather_button.tooltip_text = "Set the start time, wind, visibility, clouds, precipitation and water conditions."
	_weather = VBoxContainer.new()
	_weather.hide()
	props.add_child(_weather)
	var clock := HBoxContainer.new()
	_weather.add_child(clock)
	_start_hour = _spin(clock, "UTC hour", 0, 23, 1, func(_v: float) -> void: _edit_time())
	_start_minute = _spin(clock, "Minute", 0, 59, 1, func(_v: float) -> void: _edit_time())
	for spin in [_start_hour, _start_minute]:
		spin.custom_minimum_size.x = 70
		spin.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sunlight = Label.new()
	_sunlight.theme_type_variation = "DimLabel"
	_weather.add_child(_sunlight)
	_wind_speed = _spin(_weather, "Wind (kt)", 0, 120, 1, func(v: float) -> void: _edit_weather("wind_kn", v))
	_wind_from = _spin(_weather, "Wind from (° true)", 0, 359, 1, func(v: float) -> void: _edit_weather("wind_from_deg", v))
	_visibility = _spin(_weather, "Visibility (nm)", 0.1, 100, 0.1, func(v: float) -> void: _edit_weather("visibility_nm", v))
	_visibility.custom_arrow_step = 1.0
	_cloud_cover = _spin(_weather, "Cloud cover (%)", 0, 100, 1, func(v: float) -> void: _edit_weather("cloud_cover", v / 100.0))
	_rain = _spin(_weather, "Rain intensity (%)", 0, 100, 1, func(v: float) -> void: _edit_weather("rain_intensity", v / 100.0))
	_cloud_cover.custom_arrow_step = 5
	_rain.custom_arrow_step = 5
	_snowfall = _spin(_weather, "Snowfall (%)", 0, 100, 1, func(v: float) -> void: _edit_weather("snowfall", v / 100.0))
	_drift_ice = _spin(_weather, "Drift ice (%)", 0, 100, 1, func(v: float) -> void: _edit_weather("drift_ice", v / 100.0))
	_snowfall.custom_arrow_step = 5
	_drift_ice.custom_arrow_step = 5
	_snowfall.tooltip_text = "Snow below the cloud base in the 3D view. Set visibility separately."
	_drift_ice.tooltip_text = "Amount of loose ice in the 3D view. Ships retain their normal speed."
	_layer = _spin(_weather, "Thermal layer depth (m, 0 none)", 0, 600, 1, func(v: float) -> void: _edit_weather("layer_depth_m", int(v)))
	_layer.custom_arrow_step = 10
	_cz = _spin(_weather, "Convergence zone (nm, 0 none)", 0, 40, 1, func(v: float) -> void: _edit_weather("cz_range_nm", int(v)))


func _edit_weather(field: String, value: Variant) -> void:
	var env: Dictionary = scenario.environment
	if env.get(field) == value:
		return
	_checkpoint()
	env[field] = value
	if field == "layer_depth_m" and value > 0 and float(env.get("layer_strength", 0.0)) <= 0.0:
		env["layer_strength"] = 0.7
	if field == "sea_state" and not env.has("wind_kn"):
		_wind_speed.set_value_no_signal(8 + 4 * value)
	_chart.queue_redraw()


func _edit_time() -> void:
	# Preserve the authored date, seconds and UTC suffix when editing hours or minutes.
	var stamp := str(scenario.get("start_time_utc", ""))
	if stamp.length() < 16:
		stamp = "%04d-06-01T06:00:00" % int(scenario.get("year", 2027))
	_checkpoint()
	scenario["start_time_utc"] = stamp.left(11) + "%02d:%02d" % [int(_start_hour.value), int(_start_minute.value)] + stamp.substr(16)
	_sync_sunlight()


func _sync_sunlight() -> void:
	var stamp := str(scenario.get("start_time_utc", ""))
	var known := stamp.length() >= 16 and stamp[4] == "-" and stamp[7] == "-" and stamp[13] == ":"
	_start_hour.set_value_no_signal(int(stamp.substr(11, 2)) if known else 6)
	_start_minute.set_value_no_signal(int(stamp.substr(14, 2)) if known else 0)
	_weather_button.text = "WEATHER & TIME  ·  %s UTC" % stamp.substr(11, 5) if known else "WEATHER & TIME"
	if not known:
		_sunlight.text = "Choose a start time to preview daylight"
		return
	var chart: Dictionary = scenario.map
	var ll := WorldPresentation.latlon_of(_pair(chart.get("center_nm", [0, 0])), chart)
	var sun := WorldPresentation.sun_angles(ScenarioLoader.start_unix_time(scenario), ll.x, ll.y)
	var light := "Daylight" if sun.x >= 0 else ("Twilight" if sun.x >= -6 else "Night")
	_sunlight.text = "%s  ·  %s  ·  Sun %+.1f°" % [stamp.left(10), light, sun.x]


func _build_task_properties(props: VBoxContainer) -> void:
	_objective_kind = OptionButton.new()
	_objective_kind.focus_mode = Control.FOCUS_ALL
	for k in OBJECTIVE_KINDS:
		_objective_kind.add_item(k)
	_objective_kind.item_selected.connect(func(_i: int) -> void: _apply_objective())
	props.add_child(_objective_kind)
	_minutes = _spin(props, "Minutes to survive", 1, 240, 1, func(v: float) -> void: _edit_task_field("seconds", int(v) * 60))
	_minutes.custom_arrow_step = 5
	# A short hold is set in seconds.
	_hold_seconds = _spin(props, "Hold for (seconds)", 1, 14400, 1, func(v: float) -> void: _edit_task_field("seconds", int(v)))
	_hold_seconds.custom_arrow_step = 15
	_hold_seconds.allow_greater = true
	_contest = CheckBox.new()
	_contest.tooltip_text = "Ships and airborne aircraft count. A short lead or tie pauses the timer. Falling behind resets it."
	_contest.toggled.connect(_toggle_contest)
	props.add_child(_contest)
	_advantage = _spin(props, "Minimum lead (units)", 1, ScenarioWorkshop.MAX_AUTHORED_UNITS, 1, func(v: float) -> void:
		_edit_task_field("advantage", int(v)))
	_scope = OptionButton.new()
	_scope.item_selected.connect(_scope_changed)
	props.add_child(_scope)
	_sample_depth = OptionButton.new()
	_sample_depth.add_item("Hold at any depth", 0)
	for depth: int in MissionObjective.SAMPLE_DEPTHS:
		_sample_depth.add_item("Sample at %d m" % depth, depth)
	_sample_depth.tooltip_text = "A research craft must stay within 3 m of the sampling depth. Leaving the depth or circle resets the timer."
	_sample_depth.item_selected.connect(func(i: int) -> void:
		var depth := _sample_depth.get_item_id(i)
		_edit_task_field("sample_depth_m", depth if depth > 0 else null)
		if depth > 0:
			scenario.objectives.victory[_task_index]["count"] = 1
		_sync_task())
	props.add_child(_sample_depth)
	_objective_radius = _spin(props, "Area radius (nm)", 0.1, 100, 0.01, func(v: float) -> void: _edit_task_field("radius_nm", v))
	# Fine steps keep authored sub-mile areas such as 0.65 nm; the arrows move half a mile.
	_objective_radius.custom_arrow_step = 0.5
	_area_label = LineEdit.new()
	_area_label.placeholder_text = "Area name on chart"
	_area_label.tooltip_text = "Name this area on the editor and command charts."
	_area_label.max_length = 48
	_area_label.text_submitted.connect(func(_text: String) -> void: _area_label.release_focus())
	_area_label.focus_exited.connect(func() -> void:
		if _area_label.visible:
			_edit_task_field("chart_label", _area_label.text.strip_edges()))
	props.add_child(_area_label)
	_objective_count = _spin(props, "Number required", 1, 96, 1, func(v: float) -> void: _edit_task_field("count", int(v)))
	_max_opponents = _spin(props, "Opponents allowed to remain", 0, ScenarioWorkshop.MAX_AUTHORED_UNITS, 1, func(v: float) -> void: _edit_task_field("max_alive", int(v)))
	_max_opponents.allow_greater = true
	_sequence = CheckBox.new()
	_sequence.text = "After the preceding task"
	_sequence.toggled.connect(func(on: bool) -> void:
		if not _syncing and _task_index > 0:
			var previous: Dictionary = scenario["objectives"]["victory"][_task_index - 1]
			_edit_task_field("after", [previous["id"]] if on else [])
			_sync_task())
	props.add_child(_sequence)


func _can_sample(task: Dictionary) -> bool:
	var names: Array = task.get("callsigns", [])
	if task.get("type") != "hold_area" or task.has("opposed_by") or names.size() != 1:
		return false
	for u: Dictionary in scenario.get("units", []):
		if u.get("callsign", "") == names[0]:
			return MissionObjective.research_craft(DataDB.platform(str(u.get("platform", ""))))
	return false


func _scope_changed(index: int) -> void:
	if _syncing:
		return
	_edit_task_field("callsigns", [_scope.get_item_text(index)] if index > 0 else [])
	var task: Dictionary = scenario.objectives.victory[_task_index]
	if task.has("sample_depth_m") and not _can_sample(task):
		task.erase("sample_depth_m")
	_sync_task()


func _toggle_contest(enabled: bool) -> void:
	if _syncing:
		return
	_checkpoint()
	var task: Dictionary = scenario.objectives.victory[_task_index]
	if enabled:
		task["opposed_by"] = _opponent(task)
	else:
		task.erase("opposed_by")
		task.erase("advantage")
	_sync_task()
	_chart.queue_redraw()


func _opponent(task: Dictionary) -> String:
	var owner := str(task.get("faction", ""))
	if owner.is_empty():
		owner = str(scenario.get("player_faction", "BLUE"))
	return "BLUE" if owner == "RED" else "RED"


func _section(parent: Node, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "HeaderLabel"
	parent.add_child(l)


func _line(parent: Node, placeholder: String, on_change: Callable) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.text_changed.connect(func(t: String) -> void:
		if not _syncing:
			on_change.call(t))
	parent.add_child(e)
	return e


func _spin(parent: Node, label: String, lo: float, hi: float, step: float, on_change: Callable) -> SpinBox:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.theme_type_variation = "DimLabel"
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size.x = 92
	s.value_changed.connect(func(v: float) -> void:
		if not _syncing:
			on_change.call(v))
	row.add_child(s)
	return s


func _fill_palette() -> void:
	_palette.clear()
	_palette_specs = []
	var query := _palette_search.text.strip_edges().to_lower() if _palette_search != null else ""
	var terms := Search.words(query)
	var first := 0
	var best := -1
	var names := {}
	var era := _palette_era.selected if _palette_era != null else 0
	var catalogue := DataDB.all_platforms()
	# A pasted catalogue title names a particular fit. Resolve it before
	# filtering so a shared hull name cannot select the other era's version.
	if era != 0 and not query.is_empty():
		var title := Search.key(query)
		var exact := catalogue.filter(func(p: PlatformSpec) -> bool: return Search.key(p.display_name) == title)
		if not exact.is_empty():
			catalogue = exact
	for spec: PlatformSpec in catalogue:
		if era == 1 and spec.id.begins_with("cw90_"):
			continue
		if era == 2 and not spec.id.begins_with("cw90_"):
			continue
		var rank := Search.platform_rank(terms, spec, names)
		if rank < 0 and spec.id.contains(query):
			rank = 0
		if rank < 0:
			continue
		# Prefer a ship on a tie. Aircraft need a compatible host.
		var score := rank * 2 + int(spec.domain == "surface")
		if score > best:
			first = _palette_specs.size()
			best = score
		_palette_specs.append(spec)
	for spec: PlatformSpec in _palette_specs:
		var glyph := MapSymbols.category_glyph(spec.category, spec.domain)
		_palette.add_item("%-3s %s · %s" % [glyph, spec.nation if spec.nation != "" else "—", spec.display_name])
		if names.has(spec.id):
			_palette.set_item_tooltip(_palette.item_count - 1, "%s  ·  %s" % [names[spec.id], spec.display_name])
	_preview.visible = not _palette_specs.is_empty()
	if _palette_specs.is_empty():
		palette_platform = ""
		_preview.spec_override = null
	else:
		_palette.select(first)
		_palette.ensure_current_is_visible()
		_palette.ensure_current_is_visible.call_deferred()
		palette_platform = _palette_specs[first].id
		_preview.spec_override = _palette_specs[first]
	if mode == Mode.PLACE:
		_set_mode(Mode.PLACE)


func _set_mode(m: Mode) -> void:
	mode = m
	field_corner = Vector2.INF
	for i in _mode_buttons.size():
		_mode_buttons[i].button_pressed = i == int(m)
	match m:
		Mode.PLACE:
			if palette_platform.is_empty():
				_say(EMPTY_PALETTE_HINT, false)
			else:
				_say("PLACE: click the chart to add a %s" % _spec_name(palette_platform), false)
		Mode.MOVE:
			_say("MOVE: click a unit to select it, drag to move it", false)
		Mode.PATROL:
			_say("PATROL: click the chart to add legs to the selected unit's route", false)
		Mode.AREA:
			_say("AREA: click the chart to set the objective area", false)
		Mode.MINES:
			_say("MINES: click two corners to lay a field, or inside a field to edit it", false)
		Mode.COAST:
			_properties_scroll.scroll_vertical = int(_properties_scroll.get_v_scroll_bar().max_value)
			_say("Click to add points. FINISH closes the coast. Click inside a finished coast to edit it.", false)


func _spec_name(id: String) -> String:
	var spec := DataDB.platform(id)
	return spec.short_name if spec != null else id


func _say(text: String, warn: bool) -> void:
	_status.text = text
	_status.tooltip_text = text
	_status.add_theme_color_override("font_color", Desk.WARNING if warn else Desk.LABEL)


# --- Model -------------------------------------------------------------------------------

## NEW asks before it puts a mission aside; an empty one goes without a question.
func _ask_new() -> void:
	if scenario.get("units", []).is_empty() and _history.is_empty():
		new_scenario()
		return
	ConfirmDiscard.ask(self, "New mission", "Put \"%s\" aside and start an empty mission? UNDO brings it back." % str(scenario.get("name", "this mission")), "New mission", new_scenario, "Keep editing")


## Work that no file holds, on the board or put aside by NEW or Generate for UNDO to bring back:
## opening, importing and closing the game ask about it first.
func has_unsaved_work() -> bool:
	return _board_unsaved() or not _set_aside().is_empty()


func _board_unsaved() -> bool:
	return not scenario.is_empty() and not (scenario.get("units", []).is_empty() and _history.is_empty()) and scenario != _filed


func _set_aside() -> Dictionary:
	for edit: Dictionary in _history + _redo:
		if bool(edit.get("unsaved", false)):
			return edit.document
	return {}


## The mission the question is about.
func unsaved_name() -> String:
	return str((scenario if _board_unsaved() else _set_aside()).get("name", "This mission"))


## Puts another document on the board, asking first when that would lose work. Unlike NEW, opening
## starts a history of its own, so UNDO could not bring the old mission back.
func _replace_document(open: Callable) -> void:
	if not has_unsaved_work():
		open.call()
		return
	ConfirmDiscard.ask(self, "Open a mission", "\"%s\" has changes that are not saved. Opening another mission loses them." % unsaved_name(), "Open anyway", open, "Keep editing")


## Starts an empty mission. The one it replaces is an undo step, not thrown away.
func new_scenario() -> void:
	if not scenario.is_empty():
		_push_history(scenario.duplicate(true), _opened_path)
		_say("New mission. UNDO brings back %s." % str(scenario.get("name", "the last one")), false)
	_opened_path = ""
	_task_index = 0
	scenario = {
		"id": "custom_mission_%d" % Time.get_unix_time_from_system(),
		"order": 100,
		"name": "Custom mission",
		"forces": "",
		"description": "",
		"start_time_utc": "2027-06-01T06:00:00",
		"player_faction": "BLUE",
		"neutral_factions": ["NEUTRAL"],
		"environment": {"sea_state": 2},
		"map": {"center_nm": [0, 0], "extent_nm": 160},
		"terrain": {"land": []},
		"objectives": {"text": "Hold the task group for 30 minutes.", "victory": [{"id": "hold", "type": "time_elapsed", "seconds": 1800, "text": "Hold for 30 minutes"}], "loss": []},
		"units": [],
	}
	_filed = scenario.duplicate(true)
	selected_index = -1
	coast_index = -1
	_show_document()
	_refresh_load_menu()


## What a mission's victory sentence was written about. Once those tasks are edited it is no longer
## true, and the report names the tasks instead.
static func _task_shape(d: Dictionary) -> Array:
	return [str(d.get("victory_mode", "")), (d["objectives"].get("victory", []) as Array).duplicate(true)]


## Opening or importing starts a distinct document. Generating a fleet is an undoable replacement.
func load_dict(d: Dictionary, keep_undo := false) -> bool:
	var problem := ScenarioWorkshop.structural_problem(d)
	if problem != "":
		_say(problem, true)
		return false
	if keep_undo and not scenario.is_empty():
		_push_history(scenario.duplicate(true), _opened_path)
	else:
		_history.clear()
		_redo.clear()
	scenario = d.duplicate(true)
	_opened_path = ""
	if not scenario.has("map"):
		scenario["map"] = {"center_nm": [0, 0], "extent_nm": 160}
	if not scenario.has("environment"):
		scenario["environment"] = {"sea_state": 0}
	if not scenario.has("objectives"):
		scenario["objectives"] = {"text": "", "victory": [], "loss": []}
	if not scenario["objectives"].has("loss"):
		scenario["objectives"]["loss"] = []
	if not scenario["objectives"].has("victory"):
		scenario["objectives"]["victory"] = []
	if not scenario.has("units"):
		scenario["units"] = []
	var kept_events: Array = []
	for event: Dictionary in scenario.get("events", []):
		if bool(event.get("editor_wave", false)):
			for u: Dictionary in event.get("reinforcements", []):
				u["editor_arrival_s"] = float(event.get("at_s", 0))
				scenario["units"].append(u)
		else:
			kept_events.append(event)
	scenario["events"] = kept_events
	var tasks: Array = []
	for objective: Dictionary in scenario["objectives"]["victory"]:
		if str(objective.get("id", "")).begins_with("waves_arrived_"):
			continue
		var after: Array = []
		for id in objective.get("after", []):
			if not str(id).begins_with("waves_arrived_"):
				after.append(id)
		if not after.is_empty():
			objective["after"] = after
		else:
			objective.erase("after")
		tasks.append(objective)
	scenario["objectives"]["victory"] = tasks
	if typeof(scenario.get("terrain")) != TYPE_DICTIONARY:
		scenario["terrain"] = {"land": []}
	if typeof(scenario["terrain"].get("land")) != TYPE_ARRAY:
		scenario["terrain"]["land"] = []
	if scenario["objectives"].has("victory_text"):
		_sentence_tasks[scenario["objectives"]["victory_text"]] = _task_shape(scenario)
	if not keep_undo:
		_filed = scenario.duplicate(true)
	_show_document()
	return true


func _show_document(edit: Dictionary = {}) -> void:
	_typing = null
	var switching := edit.is_empty() or edit.path != null
	if switching:
		_properties_scroll.scroll_vertical = 0
	_chart._panning = false
	_chart._dragging = false
	_chart._hover = -1
	_task_index = edit.get("task", 0)
	selected_index = edit.get("unit", -1)
	coast_index = edit.get("coast", -1)
	field_index = edit.get("field", -1)
	field_corner = Vector2.INF
	_rebuild_land()
	_sync_from_model()
	if switching or _chart._auto_fit:
		_chart.fit()


func _sync_from_model() -> void:
	_sync_coast()
	_sync_minefields()
	_syncing = true
	_name.text = str(scenario.get("name", ""))
	_description.text = str(scenario.get("description", ""))
	_extent.value = float(scenario["map"].get("extent_nm", 160))
	_sea.value = int(scenario["environment"].get("sea_state", 0))
	var env: Dictionary = scenario.environment
	_wind_speed.value = float(env.get("wind_kn", 8 + 4 * _sea.value))
	_wind_from.value = fposmod(float(env.get("wind_from_deg", TacticalMap.DEFAULT_WIND_FROM_DEG)), 360.0)
	_visibility.value = WorldPresentation.visibility_nm(env)
	_cloud_cover.value = float(env.get("cloud_cover", 0.28)) * 100
	_rain.value = float(env.get("rain_intensity", 0)) * 100
	_snowfall.value = float(env.get("snowfall", 0)) * 100
	_drift_ice.value = float(env.get("drift_ice", 0)) * 100
	_sync_sunlight()
	_layer.value = int(scenario["environment"].get("layer_depth_m", 0))
	_cz.value = int(scenario["environment"].get("cz_range_nm", 0))
	_objective_text.text = str(scenario["objectives"].get("text", ""))
	_victory_mode.select(1 if scenario.get("victory_mode", "all") == "any" else 0)
	_syncing = false
	_sync_tasks()
	_sync_task()
	_sync_unit()
	_refresh_roster()
	_chart.queue_redraw()


## Edit only the chosen field. Imported tasks can name several units and carry recovery
## facilities, prerequisites and other conditions beyond the controls in this inspector.
func _edit_task_field(field: String, value: Variant) -> void:
	if _syncing or scenario.get("objectives", {}).get("victory", []).is_empty():
		return
	var task: Dictionary = scenario["objectives"]["victory"][_task_index]
	if task.get(field, "" if field == "chart_label" else null) == value:
		return
	_checkpoint()
	if field == "count" and task.get("type") == "aircraft_recovered":
		if task.get("text") == "Complete %d aircraft recoveries" % int(task.get("count", 1)):
			task["text"] = "Complete %d aircraft recoveries" % int(value)
	elif field == "count" and task.get("type") == "people_evacuated":
		if task.get("text") == "Evacuate %s by air" % RescueFlight.passengers(int(task.get("count", 1))):
			task["text"] = "Evacuate %s by air" % RescueFlight.passengers(int(value))
	elif field == "count" and task.get("type") == "people_rescued":
		if task.get("text") == "Rescue %s" % RescueFlight.passengers(int(task.get("count", 1))):
			task["text"] = "Rescue %s" % RescueFlight.passengers(int(value))
	elif field == "count" and task.get("type") == "supplies_delivered":
		if task.get("text") == "Deliver %s" % Airlift.manifest(int(task.get("count", 1))):
			task["text"] = "Deliver %s" % Airlift.manifest(int(value))
	elif field == "seconds" and task.get("type") == "time_elapsed":
		var template := "Survive for %d minutes after contact" if task.get("from_contact", false) else "Survive for %d minutes"
		if task.get("text") == template % int(float(task.get("seconds", 0)) / 60):
			task["text"] = template % int(float(value) / 60)
	if value == null or (field in ["after", "chart_label"] and value.is_empty()):
		task.erase(field)
	else:
		task[field] = value
	# Not _sync_tasks(): this edit can be committed by focus leaving a field for a click on the
	# task list, and rebuilding the list while that click is handled drops the click. The rows
	# are renamed after it has been handled.
	_rename_task_rows.call_deferred()
	_chart.queue_redraw()


func _apply_objective(record_undo := true) -> void:
	if _syncing or scenario.is_empty():
		return
	var kind := _objective_kind.selected
	var victory: Array = scenario["objectives"]["victory"]
	if kind < 0 or kind >= OBJECTIVE_TYPES.size():
		return
	if not victory.is_empty():
		_task_index = clampi(_task_index, 0, victory.size() - 1)
		if victory[_task_index].get("type") == OBJECTIVE_TYPES[kind]:
			return
	if record_undo:
		_checkpoint()
	if victory.is_empty():
		_task_index = 0
		victory.append({"id": "task_1"})
	var original: Dictionary = victory[_task_index]
	var existing_area: Dictionary = {}
	if original.get("type", "") in ["reach_area", "hold_area"]:
		existing_area = original.duplicate(true)
	var objective: Dictionary = {}
	match kind:
		0:
			objective = {"type": "time_elapsed", "seconds": int(_minutes.value) * 60, "text": "Survive for %d minutes" % int(_minutes.value)}
		1:
			var opponent := "BLUE" if scenario.get("player_faction", "BLUE") == "RED" else "RED"
			objective = {"type": "force_destroyed", "faction": opponent, "text": "Defeat the opposing force"}
			objective["max_alive"] = int(_max_opponents.value)
		2, 3:
			if existing_area.is_empty():
				var c: Array = scenario["map"].get("center_nm", [0, 0])
				existing_area = {"faction": str(scenario.get("player_faction", "BLUE")), "center_nm": [float(c[0]), float(c[1]) + 20.0]}
			objective = existing_area
			objective["type"] = "reach_area" if kind == 2 else "hold_area"
			objective["radius_nm"] = _objective_radius.value
			objective["count"] = int(_objective_count.value)
			if kind == 3:
				objective["seconds"] = int(_hold_seconds.value)
			else:
				objective.erase("sample_depth_m")
				objective.erase("opposed_by")
				objective.erase("advantage")
				objective.erase("seconds")
			objective["text"] = "Reach the objective area" if kind == 2 else "Hold the objective area continuously"
		4:
			objective = {"type": "aircraft_recovered", "faction": str(scenario.get("player_faction", "BLUE")), "count": int(_objective_count.value), "text": "Complete %d aircraft recoveries" % int(_objective_count.value)}
		5:
			objective = {"type": "supplies_delivered", "faction": str(scenario.get("player_faction", "BLUE")),
					"count": int(_objective_count.value), "text": "Deliver %s" % Airlift.manifest(int(_objective_count.value))}
		6:
			objective = {"type": "people_rescued", "faction": str(scenario.get("player_faction", "BLUE")),
					"count": int(_objective_count.value), "text": "Rescue %s" % RescueFlight.passengers(int(_objective_count.value))}
		7:
			objective = {"type": "people_evacuated", "faction": str(scenario.get("player_faction", "BLUE")),
					"count": int(_objective_count.value), "text": "Evacuate %s by air" % RescueFlight.passengers(int(_objective_count.value))}
	objective["id"] = original.get("id", "task_%d" % (_task_index + 1))
	if original.get("phase_only", false):
		objective["phase_only"] = true
	objective["callsigns"] = original.get("callsigns", []).duplicate() if kind in [2, 3, 4] else []
	if original.has("optional"):
		objective["optional"] = original["optional"]
	if original.has("after"):
		objective["after"] = original["after"].duplicate()
	victory[_task_index] = objective
	_sync_tasks()
	_sync_task()
	_chart.queue_redraw()


func _fields() -> Array:
	return scenario.get("minefields", [])


## The first click sets a corner and the second lays the field; a click inside a field already laid
## picks it up instead.
func mine_click(world: Vector2) -> void:
	var fields := _fields()
	if not field_corner.is_finite():
		for i in fields.size():
			if MineManager.field_rect(fields[i]).has_point(world):
				field_index = i
				_sync_minefields()
				return
		field_corner = world.snapped(Vector2(0.1, 0.1))
		_say("MINES: click the opposite corner", false)
		_chart.queue_redraw()
		return
	var corner := world.snapped(Vector2(0.1, 0.1))
	if not Rect2(field_corner, corner - field_corner).abs().has_area():
		_say("A minefield needs two different corners", true)
		return
	_checkpoint()
	if not scenario.has("minefields"):
		scenario["minefields"] = []
	fields = scenario["minefields"]
	var ids := fields.map(func(f: Dictionary) -> String: return str(f.get("id", "")))
	var number := fields.size() + 1
	while ids.has("Field %d" % number):
		number += 1
	fields.append({"id": "Field %d" % number, "faction": "RED", "kind": "contact", "depth_m": 4, "rows": 3, "columns": 8,
		"corners_nm": [[field_corner.x, field_corner.y], [corner.x, corner.y]]})
	field_index = fields.size() - 1
	field_corner = Vector2.INF
	_say("Laid Field %d. Set its mines in the inspector." % number, false)
	_sync_minefields()


func _edit_minefield(key: String, value: Variant) -> void:
	if _syncing or field_index < 0 or field_index >= _fields().size():
		return
	var field: Dictionary = _fields()[field_index]
	if key in ["rows", "columns"]:
		var other := int(field["columns" if key == "rows" else "rows"])
		if int(value) * other > MineManager.MAX_PER_FIELD:
			value = maxi(floori(float(MineManager.MAX_PER_FIELD) / other), 1)
			_say("A field holds up to %d mines" % MineManager.MAX_PER_FIELD, true)
	if key != "reported" and field.get(key) == value:
		_sync_minefields()
		return
	_checkpoint()
	if key == "reported":
		if value:
			field["reported_to"] = "BLUE" if field["faction"] == "RED" else "RED"
		else:
			field.erase("reported_to")
	else:
		field[key] = value
		if key == "faction" and field.has("reported_to"):
			field["reported_to"] = "BLUE" if value == "RED" else "RED"
	_sync_minefields()


func delete_minefield() -> void:
	if field_index < 0 or field_index >= _fields().size():
		return
	_checkpoint()
	_fields().remove_at(field_index)
	if _fields().is_empty():
		scenario.erase("minefields")
	field_index = -1
	_sync_minefields()


func _sync_minefields() -> void:
	var fields := _fields()
	if field_index >= fields.size():
		field_index = -1
	_mine_box.show_field(fields[field_index] if field_index >= 0 else {}, fields.size())
	_chart.queue_redraw()


func set_area(world: Vector2) -> void:
	var point := world.snapped(Vector2(0.5, 0.5))
	if on_land(point):
		_say("An objective area on land cannot be reached by a ship", true)
		return
	var center_nm := [point.x, point.y]
	var tasks: Array = scenario["objectives"]["victory"]
	var has_area: bool = _task_index < tasks.size() and tasks[_task_index].get("type", "") in ["reach_area", "hold_area"]
	if has_area and tasks[_task_index].get("center_nm", []) == center_nm:
		return
	_checkpoint()
	if not has_area:
		_objective_kind.select(2)
		_apply_objective(false)
	var o: Dictionary = scenario["objectives"]["victory"][_task_index]
	o["center_nm"] = center_nm
	_say("Objective area set at %s %s" % [Geo.format_axis(point.x, "E", "W"), Geo.format_axis(point.y, "N", "S")], false)
	_chart.queue_redraw()


func place(world: Vector2) -> void:
	var spec := DataDB.platform(palette_platform)
	if spec == null:
		_say(EMPTY_PALETTE_HINT if palette_platform.is_empty() else "Choose a platform class before placing units.", true)
		return
	var faction := "BLUE"
	if spec.nation in ["Russia", "China", "Iran"]:
		faction = "RED"
	elif spec.category.contains("merchant"):
		faction = "NEUTRAL"
	var prototype := {"platform": spec.id, "faction": faction}
	if spec.domain != "air":
		prototype["heading_deg"] = 0
		prototype["speed_kn"] = spec.cruise_speed_kn
		if spec.domain == "subsurface":
			prototype["depth_m"] = spec.patrol_depth_m
			prototype["radar_on"] = false
	_add_batch(spec, prototype, world, false)


## Plan a complete edit before touching the document, undo history or inspector. Reinforcement
## rows participate in the mission's name and capacity limits even when authored directly as events.
func _add_batch(spec: PlatformSpec, prototype: Dictionary, origin: Vector2, cloning: bool) -> void:
	var count := int(_place_count.value)
	var roster := ScenarioWorkshop.authored_roster(scenario)
	var room := maxi(0, ScenarioWorkshop.MAX_AUTHORED_UNITS - int(roster.count))
	if count > room:
		_say("Added 0 of %d. %d authored slots remain (limit %d including arrivals)." % [count, room, ScenarioWorkshop.MAX_AUTHORED_UNITS], true)
		return
	var names: Dictionary = roster.names
	var needs_deck := spec.domain == "air" and (not cloning or str(prototype.get("home", "")) != "")
	var decks: Array[Dictionary] = []
	if needs_deck:
		decks = _available_decks(spec, prototype)
	var pending: Array[Dictionary] = []
	var next_number := 1
	var columns := 4 if count <= 24 else ceili(sqrt(float(count)))
	for i in count:
		var point := origin + 2.0 * Vector2(i % columns, floori(float(i) / columns))
		if not cloning:
			point = point.snapped(Vector2(0.5, 0.5))
		while names.has("%s %d" % [spec.short_name, next_number]):
			next_number += 1
		var row := prototype.duplicate(true)
		row["callsign"] = "%s %d" % [spec.short_name, next_number]
		next_number += 1
		if needs_deck:
			var home := _reserve_deck(decks, point)
			if home == "":
				_say("Added 0 of %d. There is room for %d aboard eligible decks at this arrival time." % [count, i], true)
				return
			row["home"] = home
		if spec.domain != "air" or prototype.has("position_nm"):
			if spec.domain in ["surface", "subsurface"] and on_land(point):
				_say("Added 0 of %d. Position %d is on land. Choose open water or reduce the quantity." % [count, i + 1], true)
				return
			row["position_nm"] = [point.x, point.y]
		if cloning:
			_name_cloned_wing(row)
		pending.append(row)
	_checkpoint()
	scenario["units"].append_array(pending)
	select_unit(scenario["units"].size() - 1)
	_sync_task()
	_refresh_roster()
	_say("%s %d × %s. %d of %d authored slots used." % ["Cloned" if cloning else "Placed", count, spec.short_name, int(roster.count) + count, ScenarioWorkshop.MAX_AUTHORED_UNITS], false)


## Explicit wing entries and individually authored aircraft reserve deck slots. Automatic
## default detachments use the remaining slots when the mission loads.
func _available_decks(aircraft: PlatformSpec, prototype: Dictionary, changing_home := false) -> Array[Dictionary]:
	var all_units: Array = scenario["units"].duplicate()
	for event: Dictionary in scenario.get("events", []):
		for arrival: Dictionary in event.get("reinforcements", []):
			var row := arrival.duplicate()
			row["editor_arrival_s"] = event.get("at_s", 0)
			all_units.append(row)
	var booked: Dictionary = ScenarioWorkshop.authored_roster(scenario).based
	if changing_home:
		# An assigned airframe already owns one berth on its present base.
		var home := str(prototype.get("home", ""))
		if booked.has(home):
			booked[home] -= 1
	var decks: Array[Dictionary] = []
	for host: Dictionary in all_units:
		var name := str(host.get("callsign", ""))
		if host.get("faction", "BLUE") != prototype.get("faction", "BLUE") or not host.has("position_nm"):
			continue
		if name.is_empty() or float(host.get("editor_arrival_s", 0)) > float(prototype.get("editor_arrival_s", 0)):
			continue
		if not changing_home and prototype.get("home", name) != name:
			continue
		var spec := DataDB.platform(host.get("platform", ""))
		if spec == null or not spec.can_operate(aircraft):
			continue
		var available := spec.aircraft_capacity - int(booked.get(name, 0))
		for wing: Dictionary in host.get("air_wing", []):
			available -= int(wing.get("count", 1))
		if available > 0:
			decks.append({"name": name, "position": unit_position(host), "free": available})
	return decks


func _reserve_deck(decks: Array[Dictionary], point: Vector2) -> String:
	var closest := {}
	var distance := INF
	for deck: Dictionary in decks:
		var d := point.distance_squared_to(deck.position)
		if deck.free > 0 and d < distance:
			closest = deck
			distance = d
	if closest.is_empty():
		return ""
	closest.free -= 1
	return closest.name


func _name_cloned_wing(row: Dictionary) -> void:
	var stems := {}
	for wing: Dictionary in row.get("air_wing", []):
		var aircraft := DataDB.platform(str(wing.get("platform", "")))
		if aircraft == null:
			continue
		var base := "%s %s" % [row.callsign, aircraft.short_name]
		var serial := int(stems.get(base, 0)) + 1
		stems[base] = serial
		wing["callsign"] = base if serial == 1 else "%s %d" % [base, serial]


## Where a unit sits on the chart: its own position, or its home's for an aircraft.
func unit_position(u: Dictionary) -> Vector2:
	if u.has("position_nm"):
		var p: Array = u["position_nm"]
		return Vector2(float(p[0]), float(p[1]))
	for h in scenario["units"]:
		if h.get("callsign", "") == u.get("home", "") and h.has("position_nm"):
			var p: Array = h["position_nm"]
			return Vector2(float(p[0]), float(p[1]))
	return Vector2.ZERO


func select_unit(i: int) -> void:
	selected_index = i
	_sync_unit()
	_chart.queue_redraw()
	# Chart clicks and batch placement should expose the same inspector as
	# Unit Roster. Let container layout finish before taking the scroll offset.
	if is_visible_in_tree() and _unit_box.visible and not get_tree().process_frame.is_connected(_scroll_to_unit):
		get_tree().process_frame.connect(_scroll_to_unit, CONNECT_DEFERRED | CONNECT_ONE_SHOT)


func move_selected(world: Vector2, record_undo := true) -> bool:
	if selected_index < 0:
		return false
	var u: Dictionary = scenario["units"][selected_index]
	if not u.has("position_nm"):
		return false
	var point := world.snapped(Vector2(0.5, 0.5))
	if unit_position(u) == point:
		return false
	var spec := DataDB.platform(u.get("platform", ""))
	if spec != null and spec.domain in ["surface", "subsurface"] and on_land(point):
		return false
	if record_undo:
		_checkpoint()
	u["position_nm"] = [point.x, point.y]
	_chart.queue_redraw()
	return true


func add_patrol_leg(world: Vector2) -> void:
	if selected_index < 0 or selected_index >= scenario["units"].size():
		_say("Select a unit first", true)
		return
	var u: Dictionary = scenario["units"][selected_index]
	var spec := DataDB.platform(u.get("platform", ""))
	if spec != null and (spec.domain == "surface" or spec.domain == "subsurface") and on_land(world):
		_say("A ship cannot be routed onto land", true)
		return
	_checkpoint()
	if not u.has("patrol_nm"):
		u["patrol_nm"] = []
	u["patrol_nm"].append([snappedf(world.x, 0.5), snappedf(world.y, 0.5)])
	_chart.queue_redraw()


# --- Coastlines --------------------------------------------------------------------------

## Keep imported numbers and metadata in the original dictionaries. Landmass uses
## single-precision vectors for drawing and hit tests. Never round-trip the chart
## through that representation when the author changes a point or a label.
func _rebuild_land() -> void:
	_land.clear()
	for entry: Dictionary in scenario.terrain.land:
		_land.append(Landmass.from_dict(entry))
	_chart.set_chart_data(scenario, _land)


func _coast_changed() -> void:
	_sync_coast()
	_chart.set_chart_data(scenario, _land)


func _new_coast() -> void:
	var ids := {}
	for island in _land:
		ids[island.id] = true
	var number := _land.size() + 1
	var fresh := Landmass.new()
	fresh.name = "Landmass %d" % number
	while ids.has(_slug(fresh.name)):
		number += 1
		fresh.name = "Landmass %d" % number
	fresh.id = _slug(fresh.name)
	coast_index = _land.size()
	scenario.terrain.land.append(fresh.to_dict())
	_land.append(fresh)


func add_coast_point(world: Vector2) -> void:
	_checkpoint()
	if coast_index < 0 or coast_index >= _land.size():
		_new_coast()
	var entry: Dictionary = scenario.terrain.land[coast_index]
	if not entry.has("points_nm"):
		entry.points_nm = []
	entry.points_nm.append([snappedf(world.x, COAST_SNAP_NM), snappedf(world.y, COAST_SNAP_NM)])
	var island := Landmass.from_dict(entry)
	_land[coast_index] = island
	_say("%s: %d points — FINISH closes it" % [island.name, island.points.size()], false)
	_coast_changed()


func select_coast(i: int) -> void:
	if i < 0 or i >= _land.size():
		return
	_typing = null
	coast_index = i
	_say("Editing %s" % _land[i].name, false)
	_sync_coast()
	_chart.queue_redraw()


## A valid polygon is already closed. FINISH releases the selection.
func finish_coast() -> void:
	if coast_index < 0 or coast_index >= _land.size():
		return
	var island := _land[coast_index]
	if not island.valid():
		delete_coast()
		_say("A coastline needs at least three points. UNDO brings it back.", true)
		return
	_say("%s closed with %d points" % [island.name, island.points.size()], false)
	_typing = null
	coast_index = -1
	_sync_coast()
	_chart.queue_redraw()


func undo_coast_point() -> void:
	if coast_index < 0 or coast_index >= _land.size() or _land[coast_index].points.is_empty():
		return
	_checkpoint()
	var entry: Dictionary = scenario.terrain.land[coast_index]
	entry.points_nm.pop_back()
	_land[coast_index] = Landmass.from_dict(entry)
	_coast_changed()


func delete_coast() -> void:
	if coast_index < 0 or coast_index >= _land.size():
		_say("Click a coastline to select it first", true)
		return
	_checkpoint()
	_say("Removed %s" % _land[coast_index].name, false)
	scenario.terrain.land.remove_at(coast_index)
	_land.remove_at(coast_index)
	coast_index = -1
	_coast_changed()


func coast_at(world: Vector2) -> int:
	for i in _land.size():
		if _land[i].valid() and _land[i].contains(world):
			return i
	return -1


func on_land(world: Vector2) -> bool:
	return coast_at(world) >= 0


func _coast_set_name(t: String) -> void:
	if coast_index < 0 or coast_index >= _land.size() or _land[coast_index].name == t:
		return
	_checkpoint_text(_coast_name)
	scenario.terrain.land[coast_index].name = t
	_land[coast_index].name = t
	_sync_coast()
	_chart.queue_redraw()


func _coast_set_elevation(v: float) -> void:
	if coast_index < 0 or coast_index >= _land.size() or _land[coast_index].elevation_m == v:
		return
	_checkpoint()
	scenario.terrain.land[coast_index].elevation_m = v
	_land[coast_index].elevation_m = v
	_sync_coast()


func _sync_coast() -> void:
	_syncing = true
	if coast_index >= 0 and coast_index < _land.size():
		var l := _land[coast_index]
		_coast_title.text = "%s · %d points · %.0f m" % [l.name, l.points.size(), l.elevation_m]
		if _coast_name.text != l.name:
			_coast_name.text = l.name
		_coast_elevation.value = l.elevation_m
	else:
		_coast_title.text = "%d coastline%s. Choose COAST and click the chart to trace one; ships cannot enter land and it masks radar, ESM and sonar." % [_land.size(), "" if _land.size() == 1 else "s"]
		_coast_name.text = ""
		_coast_elevation.value = Landmass.DEFAULT_ELEVATION_M
	_syncing = false


func delete_selected() -> void:
	if selected_index < 0 or selected_index >= scenario["units"].size():
		return
	_checkpoint()
	var gone: String = scenario["units"][selected_index].get("callsign", "")
	scenario["units"].remove_at(selected_index)
	for u in scenario["units"]:
		if u.get("home", "") == gone:
			u.erase("home")
		if u.get("formation_leader", "") == gone:
			u.erase("formation_leader")
			u.erase("formation_offset_nm")
	Protection.remove(scenario.objectives.loss, gone, true)
	selected_index = -1
	_sync_unit()
	_sync_task()
	_refresh_roster()
	_chart.queue_redraw()


func _unit_set(key: String, value) -> void:
	if selected_index < 0 or _syncing:
		return
	if key == "callsign":
		_commit_callsign(value)
		return
	if scenario["units"][selected_index].get(key) == value:
		return
	_checkpoint()
	scenario["units"][selected_index][key] = value
	if _home.visible and key in ["faction", "editor_arrival_s", "home"]:
		_refresh_home_options()
	_chart.queue_redraw()


func _build_ship_names() -> void:
	var menu := _ship_names.get_popup()
	menu.clear()
	if selected_index < 0 or selected_index >= scenario.units.size():
		return
	var unit: Dictionary = scenario.units[selected_index]
	var taken: Dictionary = ScenarioWorkshop.authored_roster(scenario).names
	for label in ScenarioWorkshop.ShipNames.choices(unit.platform):
		var index := menu.item_count
		menu.add_check_item(label)
		menu.set_item_checked(index, label == unit.callsign)
		menu.set_item_disabled(index, taken.has(label))
		menu.set_item_metadata(index, [unit.platform, unit.callsign])


func _choose_ship_name(index: int) -> void:
	var menu := _ship_names.get_popup()
	if index < 0 or index >= menu.item_count or menu.is_item_disabled(index):
		return
	if selected_index < 0 or selected_index >= scenario.units.size():
		return
	var unit: Dictionary = scenario.units[selected_index]
	if menu.get_item_metadata(index) == [unit.platform, unit.callsign]:
		_commit_callsign(menu.get_item_text(index))


func _commit_callsign(text: String) -> void:
	if _syncing or selected_index < 0 or selected_index >= scenario["units"].size():
		return
	var unit: Dictionary = scenario["units"][selected_index]
	var old: String = unit.get("callsign", "")
	if text == old:
		return
	var new_name := text.strip_edges()
	_callsign.text = old
	if new_name == old:
		return
	var before := scenario.duplicate(true)
	var problem := ScenarioWorkshop.rename_unit(scenario, unit, new_name)
	if problem != "":
		_say(problem, true)
		return
	_push_history(before, null)
	_callsign.text = new_name
	_callsign.tooltip_text = new_name
	_sync_task()
	_refresh_roster()
	_chart.queue_redraw()


func _protected_names() -> Dictionary:
	return Protection.names(scenario.objectives.loss)


func _set_protected(on: bool) -> void:
	if _syncing or selected_index < 0 or selected_index >= scenario.units.size():
		return
	var cs: String = scenario.units[selected_index].get("callsign", "")
	if cs.is_empty() or on == _protected_names().has(cs):
		return
	_checkpoint()
	if on:
		Protection.add(scenario.objectives, cs)
	else:
		Protection.remove(scenario.objectives.loss, cs)
	_chart.queue_redraw()


func _sync_unit() -> void:
	_syncing = true
	var has: bool = selected_index >= 0 and selected_index < scenario["units"].size()
	_unit_box.visible = has
	if has:
		var u: Dictionary = scenario["units"][selected_index]
		var spec := DataDB.platform(u.get("platform", ""))
		_unit_title.text = spec.display_name if spec != null else str(u.get("platform", ""))
		_callsign.text = str(u.get("callsign", ""))
		_callsign.tooltip_text = _callsign.text
		_ship_names.visible = spec != null and ScenarioWorkshop.ShipNames.POOL.has(spec.id)
		_faction.select(maxi(FACTIONS.find(u.get("faction", "BLUE")), 0))
		_heading.value = float(u.get("heading_deg", 0))
		_speed.value = float(u.get("speed_kn", 0))
		_rescue_count.get_parent().visible = spec != null and spec.domain == "surface"
		_rescue_count.value = int(u.get("awaiting_rescue", 0))
		_evacuation_count.get_parent().visible = spec != null and spec.flight_facility() == "airfield"
		_evacuation_count.value = int(u.get("awaiting_evacuation", 0))
		_depth.value = float(u.get("depth_m", 0))
		_radar.button_pressed = bool(u.get("radar_on", true))
		_protect.button_pressed = _protected_names().has(u.get("callsign", ""))
		_posture.select(1 if u.get("ai_posture", "standard") == "breakout" else 0)
		_arrival.value = float(u.get("editor_arrival_s", 0)) / 60
		_unit_policy.select(maxi(["balanced", "conserve", "saturation"].find(u.get("defence_policy", "balanced")), 0))
		var is_air := spec != null and spec.domain == "air"
		_heading.get_parent().visible = not is_air
		_speed.get_parent().visible = not is_air
		_depth.get_parent().visible = spec != null and spec.domain == "subsurface"
		_radar.visible = not is_air
		_home.visible = is_air
		_posture.visible = not is_air
		if is_air:
			_refresh_home_options()
	_syncing = false
	_rebuild_fit_controls()


func _checkpoint() -> void:
	if _syncing or scenario.is_empty():
		return
	_push_history(scenario.duplicate(true), null)


func _end_typing() -> void:
	_typing = null


func _checkpoint_text(field: Control) -> void:
	if _typing != field:
		_checkpoint()
		_typing = field


## Path is null for an edit within a document. A path (including "" for
## an unsaved draft) restores the mission replaced by NEW or Generate.
## Keep the selection with its document so even a two-point coast can
## be resumed. These UI indices never go into scenario files.
func _edit(state: Dictionary, path: Variant) -> Dictionary:
	return {"document": state, "path": path, "coast": coast_index, "field": field_index, "task": _task_index, "unit": selected_index,
		"unsaved": path != null and not (state.get("units", []) as Array).is_empty() and scenario != _filed}


func _push_history(state: Dictionary, path: Variant) -> void:
	_typing = null
	_history.append(_edit(state, path))
	if _history.size() > 60:
		_history.pop_front()
	_redo.clear()


func undo() -> void:
	if _history.is_empty():
		return
	_restore_edit(_history.pop_back(), _redo)
	_say("Undid the last edit", false)


func redo() -> void:
	if _redo.is_empty():
		return
	_restore_edit(_redo.pop_back(), _history)
	_say("Redid the last edit", false)


func _restore_edit(edit: Dictionary, reverse: Array[Dictionary]) -> void:
	reverse.append(_edit(scenario.duplicate(true), null if edit.path == null else _opened_path))
	if edit.path != null:
		_opened_path = str(edit.path)
	elif not _opened_path.is_empty():
		# A first save may have assigned a free ID after this ordinary edit was recorded.
		edit.document["id"] = scenario["id"]
	scenario = edit.document
	_show_document(edit)


func duplicate_selected() -> void:
	if selected_index < 0 or selected_index >= scenario["units"].size():
		_say("Select a unit to clone.", true)
		return
	var source: Dictionary = scenario["units"][selected_index]
	var spec := DataDB.platform(str(source.get("platform", "")))
	if spec == null:
		_say("Cannot clone an unknown platform class.", true)
		return
	_add_batch(spec, source, unit_position(source) + Vector2(2, 2), true)


func _sync_tasks() -> void:
	if _tasks == null:
		return
	_tasks.clear()
	var victory: Array = scenario.get("objectives", {}).get("victory", [])
	for i in victory.size():
		var o: Dictionary = victory[i]
		_tasks.add_item(_task_row_text(i, o))
	if not victory.is_empty():
		_task_index = clampi(_task_index, 0, victory.size() - 1)
		_tasks.select(_task_index)


func _task_row_text(i: int, o: Dictionary) -> String:
	return "%d. %s" % [i + 1, o.get("text", o.get("type", "Task"))]


func _rename_task_rows() -> void:
	var victory: Array = scenario.get("objectives", {}).get("victory", [])
	for i in mini(_tasks.item_count, victory.size()):
		var text := _task_row_text(i, victory[i])
		if _tasks.get_item_text(i) != text:
			_tasks.set_item_text(i, text)


func _sync_task() -> void:
	var victory: Array = scenario.get("objectives", {}).get("victory", [])
	_task_properties.visible = not victory.is_empty()
	if victory.is_empty():
		return
	_syncing = true
	_task_index = clampi(_task_index, 0, victory.size() - 1)
	var o: Dictionary = victory[_task_index]
	var kind := maxi(OBJECTIVE_TYPES.find(o.get("type", "time_elapsed")), 0)
	_objective_kind.select(kind)
	_minutes.value = float(o.get("seconds", 1800)) / 60
	_minutes.get_parent().visible = kind == 0
	_hold_seconds.value = float(o.get("seconds", 60)) if kind == 3 else 60
	_hold_seconds.get_parent().visible = kind == 3
	_sample_depth.visible = _can_sample(o)
	_sample_depth.select(maxi(0, _sample_depth.get_item_index(int(o.get("sample_depth_m", 0)))))
	_contest.visible = kind == 3 and not o.has("sample_depth_m")
	_contest.text = "Contest against %s" % o.get("opposed_by", _opponent(o))
	_contest.set_pressed_no_signal(not str(o.get("opposed_by", "")).is_empty())
	_advantage.get_parent().visible = kind == 3 and _contest.button_pressed
	_advantage.value = int(o.get("advantage", 1))
	_objective_radius.value = float(o.get("radius_nm", MissionObjective.DEFAULT_AREA_RADIUS_NM))
	_objective_radius.get_parent().visible = kind in [2, 3]
	_area_label.text = str(o.get("chart_label", ""))
	_area_label.visible = kind in [2, 3]
	_objective_count.max_value = RescueFlight.MAX_WAITING * ScenarioWorkshop.MAX_AUTHORED_UNITS if kind in [6, 7] else maxi(96, int(o.get("count", 1)))
	if o.has("sample_depth_m"):
		_objective_count.max_value = 1
	_objective_count.value = int(o.get("count", 1))
	_objective_count.get_parent().visible = kind in [2, 3, 4, 5, 6, 7]
	var quantity := _objective_count.get_parent().get_child(0) as Label
	quantity.text = {4: "Sorties required", 5: "Crates required", 6: "People to rescue", 7: "People to evacuate"}.get(kind, "Units required")
	_max_opponents.value = int(o.get("max_alive", 0))
	_max_opponents.get_parent().visible = kind == 1
	_scope.clear()
	_scope.add_item({5: "Any friendly air base or deck", 6: "Any friendly ship", 7: "Any departure field"}.get(kind, "Any player platform"))
	var names: Array = o.get("callsigns", [])
	for u: Dictionary in scenario.get("units", []):
		var callsign := str(u.get("callsign", ""))
		if callsign != "" and u.get("faction", "BLUE") == scenario.get("player_faction", "BLUE"):
			if kind in [5, 6, 7]:
				var host := DataDB.platform(str(u.get("platform", "")))
				if host == null or (kind == 5 and host.aircraft_capacity <= 0) or (kind == 6 and host.domain != "surface") or (kind == 7 and host.flight_facility() != "airfield"):
					continue
			_scope.add_item(callsign)
			if names.has(callsign):
				_scope.select(_scope.item_count - 1)
	if names.size() > 1:
		_scope.add_item("%d named platforms" % names.size())
		var group_index := _scope.item_count - 1
		_scope.set_item_tooltip(group_index, ", ".join(names))
		_scope.set_item_disabled(group_index, true)
		_scope.select(group_index)
	_scope.visible = kind in [2, 3, 4, 5, 6, 7]
	var after: Array = o.get("after", [])
	_sequence.disabled = _task_index == 0
	_sequence.text = "After the preceding task"
	if not after.is_empty() and (_task_index == 0 or after != [victory[_task_index - 1].get("id")]):
		_sequence.text = "After %d named tasks" % after.size() if after.size() > 1 else "After a named task"
	_sequence.tooltip_text = ", ".join(after)
	_sequence.set_pressed_no_signal(not after.is_empty())
	_syncing = false


func _add_task() -> void:
	_checkpoint()
	var tasks: Array = scenario["objectives"]["victory"]
	var id := "task_%d" % (tasks.size() + 1)
	var ids: Array = []
	for task in tasks:
		ids.append(task.get("id", ""))
	while ids.has(id):
		id += "_new"
	var task := {"id": id, "type": "time_elapsed", "seconds": 1800, "text": "Survive for 30 minutes"}
	if not tasks.is_empty():
		task["after"] = [tasks.back()["id"]]
	tasks.append(task)
	_task_index = tasks.size() - 1
	_sync_tasks()
	_sync_task()


func _remove_task() -> void:
	var tasks: Array = scenario["objectives"]["victory"]
	if tasks.is_empty():
		return
	var id: String = tasks[_task_index].get("id", "")
	if RadioEditor.depends_on(scenario, id):
		_say("A radio message or event waits for this task. Change its trigger first.", true)
		return
	_checkpoint()
	tasks.remove_at(_task_index)
	for task in tasks:
		var after: Array = task.get("after", [])
		after.erase(id)
	_task_index = maxi(_task_index - 1, 0)
	_sync_tasks()
	_sync_task()
	_chart.queue_redraw()


func _rebuild_fit_controls() -> void:
	if _loadout_box == null:
		return
	_wing_box.clear()
	for child in _loadout_box.get_children():
		_loadout_box.remove_child(child)
		child.queue_free()
	if selected_index < 0 or selected_index >= scenario["units"].size():
		return
	var u: Dictionary = scenario["units"][selected_index]
	var spec := DataDB.platform(str(u["platform"]))
	if spec == null:
		return
	if not spec.weapon_loadout.is_empty():
		_section(_loadout_box, "WEAPON FIT / ROUNDS")
		var fit_status := Label.new()
		_loadout_box.add_child(fit_status)
		var presets := HBoxContainer.new()
		_loadout_box.add_child(presets)
		var empty := _button(presets, "Empty magazines", func() -> void: _set_magazine_preset(true))
		var standard := _button(presets, "Standard fit", func() -> void: _set_magazine_preset(false))
		var show_fit := func() -> void:
			var fit: Dictionary = u.get("loadout", spec.weapon_loadout)
			var rounds := 0
			for quantity in fit.values():
				rounds += int(quantity)
			fit_status.text = "%d rounds aboard" % rounds
			empty.disabled = rounds == 0
			standard.disabled = not u.has("loadout")
		show_fit.call()
		for wid: String in spec.weapon_loadout:
			var weapon := DataDB.weapon(wid)
			if weapon == null:
				continue
			var maximum := spec.vls_cells * weapon.vls_pack if weapon.vls_pack > 0 and spec.vls_cells > 0 else int(spec.weapon_loadout[wid])
			var spin := _spin(_loadout_box, weapon.display_name, 0, maximum, 1, func(value: float) -> void:
				if _syncing or selected_index < 0:
					return
				_checkpoint()
				var unit: Dictionary = scenario["units"][selected_index]
				if not unit.has("loadout"):
					unit["loadout"] = spec.weapon_loadout.duplicate()
				unit["loadout"][wid] = int(value)
				show_fit.call())
			spin.set_value_no_signal(int(u.get("loadout", spec.weapon_loadout).get(wid, 0)))
	if spec.aircraft_capacity > 0:
		_wing_box.inspect(u, spec, ScenarioWorkshop.authored_roster(scenario))


func _apply_wing(host: Dictionary, entries: Array) -> void:
	if _syncing or selected_index < 0 or selected_index >= scenario["units"].size():
		return
	if not is_same(host, scenario["units"][selected_index]):
		return
	_checkpoint()
	host["air_wing"] = entries


func _set_magazine_preset(empty: bool) -> void:
	if selected_index < 0 or selected_index >= scenario["units"].size():
		return
	_checkpoint()
	var unit: Dictionary = scenario["units"][selected_index]
	if empty:
		unit["loadout"] = {}
	else:
		unit.erase("loadout")
	_rebuild_fit_controls()


func _set_wing_count(pid: String, count: int) -> void:
	if not _syncing and selected_index >= 0:
		_wing_box.set_count(pid, count)


func _build_recipe_popup() -> void:
	_recipe_popup = PopupPanel.new()
	_recipe_popup.theme = Desk.sheet()
	_recipe_popup.add_theme_stylebox_override("panel", _recipe_popup.theme.get_stylebox("panel", "JfcDialog"))
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 820
	box.add_theme_constant_override("separation", 8)
	_recipe_popup.add_child(box)
	var heading := HBoxContainer.new()
	box.add_child(heading)
	var title := Label.new()
	title.add_theme_font_override("font", UITheme.caption_font())
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Desk.TEXT)
	title.text = "FLEET BUILDER"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	_reload_recipe = _button(heading, "RELOAD SETTINGS", _restore_recipe)
	_reload_recipe.tooltip_text = "Restore this mission’s original builder settings. Later chart edits are separate."
	var hint := Label.new()
	hint.text = "Choose classes for either side or let the seed pick. Each preview shows the lead ship."
	hint.custom_minimum_size.x = 700
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	var options := HBoxContainer.new()
	box.add_child(options)
	var era := OptionButton.new()
	era.add_item("Modern 2027")
	era.add_item("Cold War 1990")
	era.item_selected.connect(_change_recipe_era)
	options.add_child(era)
	var region := OptionButton.new()
	for text in ["North Atlantic", "Western Pacific", "Arabian Sea", "Mediterranean"]:
		region.add_item(text)
	region.item_selected.connect(func(i: int) -> void:
		_recipe["region"] = i
		_refresh_recipe_total())
	options.add_child(region)
	var formation := OptionButton.new()
	for pattern: String in RECIPE_PATTERNS:
		formation.add_item(pattern.capitalize())
	formation.item_selected.connect(func(i: int) -> void: _recipe["formation"] = RECIPE_PATTERNS[i])
	options.add_child(formation)
	var separation_row := options
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	separation_row.add_child(space)
	var separation_label := Label.new()
	separation_label.text = "Starting distance"
	separation_row.add_child(separation_label)
	var separation := OptionButton.new()
	separation.name = "StartingFleetDistance"
	separation.add_item("Standard (about 77 nm)")
	separation.add_item("Close (%d nm)" % ScenarioWorkshop.CLOSE_SEPARATION_NM, ScenarioWorkshop.CLOSE_SEPARATION_NM)
	separation.add_item("Wide (%d nm)" % ScenarioWorkshop.WIDE_SEPARATION_NM, ScenarioWorkshop.WIDE_SEPARATION_NM)
	separation.tooltip_text = "Distance between the two flagships in open water. Coastlines and nearby ships can shift their starting positions."
	separation.item_selected.connect(func(i: int) -> void:
		if i == 0:
			_recipe.erase("opening_separation_nm")
		else:
			_recipe["opening_separation_nm"] = separation.get_item_id(i))
	separation_row.add_child(separation)
	var preset := MenuButton.new()
	preset.name = "FleetSize"
	preset.flat = false
	preset.text = "Set fleet size ▾"
	preset.tooltip_text = "Set equal forces. Adjust either column afterwards. Large fleets need more processing time."
	for strength: int in FLEET_PRESETS:
		preset.get_popup().add_item("%s hulls  ·  %d per side" % ["1,000" if strength == 1000 else str(strength), strength / 2], strength)
	preset.get_popup().id_pressed.connect(_set_fleet_size)
	heading.add_child(preset)
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 14)
	box.add_child(sides)
	for side: String in ["blue", "red"]:
		var card := PanelContainer.new()
		card.theme_type_variation = "CardPanel"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sides.add_child(card)
		var column := VBoxContainer.new()
		card.add_child(column)
		var header := HBoxContainer.new()
		column.add_child(header)
		_section(header, side.to_upper() + " FORCE")
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(spacer)
		var classes := _button(header, "CHOOSE CLASSES", _open_classes.bind(side))
		classes.name = side.capitalize() + "Classes"
		classes.tooltip_text = "Reserve places by ship class. The seed fills the rest."
		_class_buttons[side] = classes
		var art := PlatformPortrait.new()
		art.show_captions = false
		art.custom_minimum_size.y = 145
		art.framed = true
		column.add_child(art)
		_class_previews[side] = art
		var caption := Label.new()
		caption.clip_text = true
		caption.add_theme_color_override("font_color", Desk.CYAN)
		caption.add_theme_font_override("font", UITheme.data_font())
		caption.add_theme_font_size_override("font_size", 14)
		column.add_child(caption)
		_class_captions[side] = caption
		for entry in [["ships", "Surface ships", 1, ScenarioWorkshop.MAX_AUTHORED_UNITS - 1], ["carriers", "Carriers (included above)", 0, FleetLayout.MAX_CARRIERS], ["subs", "Submarines", 0, FleetLayout.MAX_BOATS]]:
			var key := side + "_" + str(entry[0])
			var spin := _spin(column, entry[1], entry[2], entry[3], 1, func(value: float) -> void:
				_recipe[key] = int(value)
				_refresh_recipe_total())
			_recipe_counts[key] = spin
			spin.name = side.capitalize() + str(entry[0]).capitalize()
			spin.set_value_no_signal(_recipe[key])
	var settings := HBoxContainer.new()
	settings.add_theme_constant_override("separation", 18)
	box.add_child(settings)
	var seed_spin := _spin(settings, "Seed", 0, 999999, 1, func(value: float) -> void:
		_recipe["seed"] = int(value)
		_refresh_recipe_total())
	seed_spin.set_value_no_signal(29)
	var aircraft_spin := _spin(settings, "Aircraft per carrier", 0, 72, 2, func(value: float) -> void: _recipe["aircraft_per_carrier"] = int(value))
	aircraft_spin.set_value_no_signal(24)
	var coast := CheckBox.new()
	coast.text = "Use charted coastlines"
	coast.tooltip_text = "Leave unchecked for an open-water battle."
	coast.toggled.connect(func(on: bool) -> void: _recipe["coastlines"] = on)
	settings.add_child(coast)
	var use_names := CheckBox.new()
	use_names.name = "UseShipNames"
	use_names.text = "Use U.S. ship names"
	use_names.tooltip_text = "Use historical names, including retired ships, then number the remaining ships by class. Clear for BLUE 01, BLUE 02 and so on."
	use_names.button_pressed = _recipe.us_ship_names
	use_names.toggled.connect(func(on: bool) -> void: _recipe.us_ship_names = on)
	settings.add_child(use_names)
	_recipe_controls = {"year": era, "region": region, "formation": formation, "distance": separation,
		"seed": seed_spin, "aircraft_per_carrier": aircraft_spin, "coastlines": coast, "us_ship_names": use_names}
	_recipe_total = Label.new()
	_recipe_total.name = "RecipeUnitCount"
	_recipe_total.add_theme_color_override("font_color", Desk.AMBER)
	box.add_child(_recipe_total)
	var actions := HBoxContainer.new()
	box.add_child(actions)
	_recipe_generate = _button(actions, "GENERATE FLEETS", func() -> void:
		if not load_dict(ScenarioWorkshop.generate(_recipe), true):
			return
		_recipe_popup.hide()
		_palette_era.select(2 if int(_recipe["year"]) == 1990 else 1)
		_fill_palette()
		_say("Generated %d authored units. Select a ship to edit weapons, air wing or arrival time." % scenario["units"].size(), false))
	_button(actions, "CANCEL", func() -> void: _recipe_popup.hide())
	_recipe_generate.name = "GenerateFleets"
	Desk.primary(_recipe_generate)
	_refresh_recipe_total()
	add_child(_recipe_popup)
	_class_picker = FleetClassPicker.new()
	_class_picker.name = "FleetClassPicker"
	add_child(_class_picker)
	_class_picker.applied.connect(_set_classes)
	_class_picker.popup_hide.connect(_return_to_recipe)


func _open_classes(side: String) -> void:
	_recipe_popup.hide()
	_class_picker.open_for(_recipe, side)


func _return_to_recipe() -> void:
	if is_visible_in_tree():
		_open_recipe()


func _set_classes(side: String, rows: Array) -> void:
	if rows.is_empty():
		_recipe.erase(side + "_classes")
	else:
		_recipe[side + "_classes"] = rows
	_refresh_recipe_total()


func _change_recipe_era(index: int) -> void:
	var year := 2027 if index == 0 else 1990
	if year == _recipe.year:
		return
	# Keep independent drafts. A switch back restores both sides.
	_era_classes[_recipe.year] = {}
	for key: String in ["blue_classes", "red_classes"]:
		if _recipe.has(key):
			_era_classes[_recipe.year][key] = _recipe[key]
			_recipe.erase(key)
	_recipe.year = year
	_recipe.merge(_era_classes.get(year, {}))
	_refresh_recipe_total()


func _build_roster_popup() -> void:
	_roster_popup = PopupPanel.new()
	_roster_popup.theme = Desk.workshop()
	_roster_popup.name = "AuthoredUnitRoster"
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	_roster_popup.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	_section(box, "UNIT ROSTER")
	_roster_search = LineEdit.new()
	_roster_search.placeholder_text = "Find callsign, class, side or arrival"
	_roster_search.clear_button_enabled = true
	_roster_search.text_changed.connect(func(_text: String) -> void: _refresh_roster())
	_roster_search.text_submitted.connect(func(_text: String) -> void:
		if _roster_units.item_count == 1:
			_inspect_roster_unit(0)
		else:
			_roster_units.grab_focus())
	box.add_child(_roster_search)
	_roster_units = ItemList.new()
	_roster_units.theme_type_variation = "MenuList"
	_roster_units.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_roster_units.item_selected.connect(func(_i: int) -> void: _roster_inspect.disabled = false)
	_roster_units.item_activated.connect(_inspect_roster_unit)
	box.add_child(_roster_units)
	var actions := HBoxContainer.new()
	box.add_child(actions)
	_roster_count = Label.new()
	_roster_count.theme_type_variation = "DimLabel"
	_roster_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(_roster_count)
	_roster_inspect = _button(actions, "INSPECT UNIT", func() -> void:
		var rows := _roster_units.get_selected_items()
		if not rows.is_empty():
			_inspect_roster_unit(rows[0]))
	_button(actions, "CLOSE", _roster_popup.hide)
	add_child(_roster_popup)


func _open_roster() -> void:
	_roster_popup.popup_centered_clamped(Vector2i(600, 430))
	_refresh_roster()
	_roster_search.grab_focus()


func _refresh_roster() -> void:
	if _roster_popup == null or not _roster_popup.visible:
		return
	_roster_units.clear()
	var terms := Array(_roster_search.text.to_lower().split(" ", false))
	var rows: Array = scenario["units"]
	for i in rows.size():
		var u: Dictionary = rows[i]
		var arrival := float(u.get("editor_arrival_s", 0))
		var phase := "Opening" if arrival <= 0 else "Arrival +%s" % Track._fmt_age(arrival)
		var platform := str(u.get("platform", ""))
		var spec := DataDB.platform(platform)
		var title := spec.short_name if spec != null else platform
		var line := "%s  ·  %s  ·  %s  ·  %s" % [u.get("callsign", ""), u.get("faction", "BLUE"), title, phase]
		var search := (line + " " + platform + " " + (spec.display_name if spec != null else "")).to_lower()
		if not terms.all(func(term: String) -> bool: return search.contains(term)):
			continue
		var row := _roster_units.add_item(line)
		_roster_units.set_item_metadata(row, i)
		_roster_units.set_item_tooltip(row, line)
		if selected_index == i:
			_roster_units.select(row)
	if _roster_units.item_count == 1:
		_roster_units.select(0)
	_roster_units.ensure_current_is_visible()
	_roster_inspect.disabled = _roster_units.get_selected_items().is_empty()
	_roster_count.text = "%d of %d units" % [_roster_units.item_count, rows.size()]


func _inspect_roster_unit(row: int) -> void:
	if row < 0 or row >= _roster_units.item_count:
		return
	var index := int(_roster_units.get_item_metadata(row))
	_roster_popup.hide()
	select_unit(index)
	_chart._auto_fit = false
	_chart.center = unit_position(scenario["units"][index])
	_chart._align_chart()
	_set_mode(Mode.MOVE)


func _scroll_to_unit() -> void:
	if _unit_box.is_visible_in_tree() and mode != Mode.COAST:
		_properties_scroll.scroll_vertical = roundi(_unit_box.position.y)


func _set_fleet_size(total: int) -> void:
	if not FLEET_PRESETS.has(total):
		return
	var counts: Array = FLEET_PRESETS[total]
	for side: String in ["blue", "red"]:
		var i := 0
		for kind: String in ["ships", "carriers", "subs"]:
			var key := side + "_" + kind
			_recipe[key] = counts[i]
			_recipe_counts[key].set_value_no_signal(counts[i])
			i += 1
	_refresh_recipe_total()


func _refresh_recipe_total() -> void:
	var count := ScenarioWorkshop.recipe_unit_count(_recipe)
	var limit := ScenarioWorkshop.MAX_AUTHORED_UNITS
	for side: String in _class_buttons:
		var assigned := 0
		for row in _recipe.get(side + "_classes", []):
			assigned += int(row.count)
		_class_buttons[side].text = "CHOOSE CLASSES" if assigned == 0 else "CLASSES  ·  %d SET" % assigned
	var issue := FleetClasses.problem(_recipe)
	if issue == "":
		for side: String in ["blue", "red"]:
			if _recipe[side + "_carriers"] > _recipe[side + "_ships"]:
				issue = "%s · Carriers are included in the surface total. Increase Surface ships or reduce Carriers." % side.to_upper()
				break
	var preview := FleetClasses.draw(_recipe) if issue == "" and count <= limit else {}
	for side: String in _class_previews:
		var lead := DataDB.platform(preview[side].stations[0].platform) if preview.has(side) else null
		_class_previews[side].spec_override = lead
		_class_captions[side].text = lead.display_name if lead != null else "Check fleet totals"
	_recipe_total.text = "%d / %d authored units" % [count, limit]
	_recipe_generate.disabled = count > limit or issue != ""
	if issue != "":
		_recipe_total.text = issue
	elif count > limit:
		_recipe_total.text += "   ·   Reduce the fleet by %d to generate." % (count - limit)
	elif maxi(_recipe.blue_ships, _recipe.red_ships) > FleetLayout.SINGLE_GROUP_LIMIT:
		_recipe_total.text += "   ·   Surface groups    BLUE %d    RED %d" % [
			FleetLayout.group_count(_recipe.blue_ships), FleetLayout.group_count(_recipe.red_ships)]
		if count > 300:
			_recipe_total.text += "   ·   High CPU load"


## A builder recipe is optional metadata in a custom JSON file. Ignore
## partial or malformed metadata without blocking the underlying mission.
func _saved_recipe() -> Dictionary:
	var saved: Variant = scenario.get("recipe")
	if not saved is Dictionary or not saved.get("formation") is String or not saved.formation in RECIPE_PATTERNS:
		return {}
	var parsed := {"formation": saved.formation}
	var spinners := _recipe_counts.duplicate()
	for key in ["seed", "aircraft_per_carrier"]:
		spinners[key] = _recipe_controls[key]
	for key in spinners:
		var value: Variant = saved.get(key)
		var control: SpinBox = spinners[key]
		if not (value is int or value is float) or not is_finite(value) or floorf(value) != value \
				or value < control.min_value or value > control.max_value or fmod(value, control.step) != 0:
			return {}
		parsed[key] = int(value)
	for key in ["coastlines", "us_ship_names"]:
		if not saved.get(key, false) is bool:
			return {}
		parsed[key] = saved.get(key, false)
	for key in ["year", "region", "opening_separation_nm", "sea_state"]:
		var value: Variant = saved.get(key, 2 if key == "sea_state" else 0)
		if not (value is int or value is float) or not is_finite(value) or absf(value) > 9999 or floorf(value) != value:
			return {}
		parsed[key] = int(value)
	if parsed.year not in [1990, 2027] or parsed.region < 0 or parsed.region >= ScenarioWorkshop.REGIONS.size():
		return {}
	if parsed.sea_state < 0 or parsed.sea_state > 6:
		return {}
	if parsed.opening_separation_nm == 0:
		parsed.erase("opening_separation_nm")
	elif parsed.opening_separation_nm not in [ScenarioWorkshop.CLOSE_SEPARATION_NM, ScenarioWorkshop.WIDE_SEPARATION_NM]:
		return {}
	for key in ["blue_classes", "red_classes"]:
		if saved.has(key):
			parsed[key] = saved[key]
	if FleetClasses.problem(parsed) != "" or ScenarioWorkshop.recipe_unit_count(parsed) > ScenarioWorkshop.MAX_AUTHORED_UNITS:
		return {}
	for side: String in ["blue", "red"]:
		if parsed[side + "_carriers"] > parsed[side + "_ships"]:
			return {}
		var key := side + "_classes"
		if parsed.has(key):
			var clean := []
			for row: Dictionary in parsed[key]:
				clean.append({"platform": row.platform, "count": int(row.count)})
			parsed[key] = clean
	return parsed


func _restore_recipe() -> void:
	var original := _saved_recipe()
	if original.is_empty():
		return
	_change_recipe_era(1 if original.year == 1990 else 0)
	_recipe = original
	for key in _recipe_counts:
		_recipe_counts[key].set_value_no_signal(_recipe[key])
	for key in ["seed", "aircraft_per_carrier"]:
		_recipe_controls[key].set_value_no_signal(_recipe[key])
	for key in ["coastlines", "us_ship_names"]:
		_recipe_controls[key].set_pressed_no_signal(_recipe[key])
	_recipe_controls.year.select(1 if _recipe.year == 1990 else 0)
	_recipe_controls.region.select(_recipe.region)
	_recipe_controls.formation.select(RECIPE_PATTERNS.find(_recipe.formation))
	var distance: OptionButton = _recipe_controls.distance
	distance.select(distance.get_item_index(_recipe.get("opening_separation_nm", 0)))
	_refresh_recipe_total()


func _open_recipe() -> void:
	_reload_recipe.visible = not _saved_recipe().is_empty()
	_refresh_recipe_total()
	_recipe_popup.popup_centered_clamped(Vector2i(940, 540), 0.96)


func _refresh_home_options() -> void:
	_home.clear()
	if selected_index < 0:
		return
	var u: Dictionary = scenario["units"][selected_index]
	var existing := str(u.get("home", ""))
	var decks := _available_decks(DataDB.platform(u.get("platform", "")), u, true)
	var chosen := -1
	for deck in decks:
		var current: bool = deck.name == existing
		var index := _home.item_count
		var free := int(deck.free) - int(current)
		_home.add_item("%s · %d free" % [deck.name, free])
		_home.set_item_metadata(index, deck.name)
		if current:
			chosen = index
	_home.disabled = decks.is_empty()
	if chosen >= 0:
		_home.select(chosen)
	else:
		# Inspecting an imported aircraft must not silently assign it to the first ship.
		var prompt := "No compatible base with space at arrival" if decks.is_empty() else "Choose a home base"
		_home.add_item(prompt if existing == "" else "Unavailable home: " + existing)
		_home.set_item_disabled(_home.item_count - 1, true)
		_home.select(_home.item_count - 1)


# --- Persistence -------------------------------------------------------------------------

func validate(exported: Dictionary = {}) -> String:
	var problem := ScenarioWorkshop.validate(ScenarioWorkshop.export_scenario(scenario) if exported.is_empty() else exported)
	return problem if problem != "" else _validate_terrain()


## Terrain is checked against the editor's own coastlines, never against the static Terrain, which
## holds whatever mission is loaded behind this screen.
func _validate_terrain() -> String:
	for l in _land:
		if not l.valid():
			return "%s needs at least three points" % (l.name if l.name != "" else "A coastline")
	if _land.is_empty():
		return ""
	for u in scenario["units"]:
		var spec := DataDB.platform(u.get("platform", ""))
		if spec == null or (spec.domain != "surface" and spec.domain != "subsurface"):
			continue
		var cs: String = u.get("callsign", "")
		if u.has("position_nm") and on_land(_pair(u["position_nm"])):
			return "%s starts on land" % cs
		for leg in u.get("patrol_nm", []):
			if on_land(_pair(leg)):
				return "%s has a patrol leg on land" % cs
	for o in scenario["objectives"]["victory"]:
		if o.get("type", "") in ["reach_area", "hold_area"] and on_land(_pair(o.get("center_nm", [0, 0]))):
			return "The objective area is on land"
	return ""


func _pair(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1])) if a.size() >= 2 else Vector2.ZERO


func to_json() -> String:
	return JSON.stringify(_export_document(), "  ")


func _export_document() -> Dictionary:
	var document := ScenarioWorkshop.export_scenario(scenario)
	document["forces"] = _forces_summary()
	var sentence := str(scenario["objectives"].get("victory_text", ""))
	if _sentence_tasks.has(sentence) and _sentence_tasks[sentence] != _task_shape(scenario):
		document["objectives"].erase("victory_text")
	return document


func _forces_summary() -> String:
	var counts: Dictionary = {}
	for u in scenario["units"]:
		var f: String = u.get("faction", "?")
		var spec := DataDB.platform(u.get("platform", ""))
		var short := spec.short_name if spec != null else str(u.get("platform", ""))
		if not counts.has(f):
			counts[f] = {}
		counts[f][short] = int(counts[f].get(short, 0)) + 1
	var parts := PackedStringArray()
	for f in ["BLUE", "RED", "NEUTRAL"]:
		if not counts.has(f):
			continue
		var items := PackedStringArray()
		for k in counts[f]:
			items.append("%d× %s" % [counts[f][k], k] if counts[f][k] > 1 else k)
		parts.append("%s: %s" % [f, ", ".join(items)])
	return " / ".join(parts)


## The custom mission file this editor last opened or saved, or "".
func opened_path() -> String:
	return _opened_path


func save() -> bool:
	var document := _export_document()
	var problem := validate(document)
	if problem != "":
		_say(problem, true)
		return false
	var id := str(document.get("id", "")).strip_edges()
	if id.is_empty():
		id = _slug(str(document["name"]))
	var path := _opened_path
	if path.is_empty():
		var base_id := id
		path = ScenarioIndex.custom_path(id)
		var suffix := 2
		while FileAccess.file_exists(ScenarioIndex.StagedFile.readable_path(path)) or path.get_file().ends_with(CommanderLog.FILE_NAME):
			id = "%s_%d" % [base_id, suffix]
			path = ScenarioIndex.custom_path(id)
			suffix += 1
	document["id"] = id
	var bytes := JSON.stringify(document, "  ").to_utf8_buffer()
	var err := ScenarioIndex.StagedFile.write(path, bytes)
	if err != OK:
		_say("Could not save %s (%s)" % [path, error_string(err)], true)
		return false
	scenario["id"] = id
	scenario["forces"] = document["forces"]
	ScenarioIndex.forget(path)
	_opened_path = path
	_filed = scenario.duplicate(true)
	_say("Saved %s" % path, false)
	_refresh_load_menu()
	return true


func _play() -> void:
	if save():
		play_requested.emit(_opened_path)


func _export_json() -> void:
	_json_error.hide()
	_json_text.text = to_json()
	_json_popup.popup_centered()


func _import_json() -> void:
	_json_error.hide()
	_json_text.text = ""
	_json_popup.popup_centered()


func _refresh_load_menu() -> void:
	_load_menu.clear()
	_load_menu.add_item("Open a scenario…")
	for e in ScenarioIndex.menu_entries():
		_load_menu.add_item("%s%s" % [e["name"], "  (custom)" if e["custom"] else ""])
		_load_menu.set_item_metadata(_load_menu.item_count - 1, e["path"])
	_load_menu.select(0)


## The mission in this text, or {} with the reason on the status line. Read before anything is asked:
## there is no point in giving up a mission for one that will not load.
func _read_document(text: String) -> Dictionary:
	var json := JSON.new()
	var problem := ""
	if json.parse(text) != OK:
		problem = "Line %d: %s" % [json.get_error_line() + 1, json.get_error_message()]
	elif not json.data is Dictionary or (json.data as Dictionary).is_empty():
		problem = "The file needs a scenario JSON object"
	else:
		problem = ScenarioWorkshop.structural_problem(json.data)
	if problem == "":
		return json.data
	_say(problem, true)
	return {}


## Pasted text that will not load leaves the window up, with the reason and the text to correct.
func _import_text() -> void:
	var document := _read_document(_json_text.text)
	if document.is_empty():
		_json_error.text = _status.text
		_json_error.show()
		return
	_json_popup.hide()  # a question would stand on the editor, under this window
	_replace_document(func() -> void:
		if load_dict(document):
			_say("Scenario imported: %s" % scenario.get("name", "?"), false))


func _on_load_selected(i: int) -> void:
	if i <= 0:
		return
	var path := str(_load_menu.get_item_metadata(i))
	_load_menu.select(0)
	var file := FileAccess.open(ScenarioIndex.StagedFile.readable_path(path), FileAccess.READ)
	if file == null:
		_say("Could not open %s (%s)" % [path, error_string(FileAccess.get_open_error())], true)
		return
	var document := _read_document(file.get_as_text())
	if not document.is_empty():
		_replace_document(_open_document.bind(document, path))


func _open_document(document: Dictionary, path: String) -> void:
	if not load_dict(document):
		return
	if path.get_base_dir() == ScenarioIndex.user_root().trim_suffix("/"):
		_opened_path = path
		_say("Opened %s" % scenario.get("name", ""), false)
		return
	scenario["id"] = "custom_" + str(scenario.get("id", "mission"))
	scenario["name"] = str(scenario.get("name", "")) + " (copy)"
	_filed = scenario.duplicate(true)
	_sync_from_model()
	_say("Opened %s. Saving writes a custom copy." % scenario.get("name", ""), false)


func _slug(text: String) -> String:
	var out := ""
	for ch in text.to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
		elif ch == " " or ch == "-" or ch == "_":
			out += "_"
	if out == "":
		out = "custom_mission"
	return "custom_" + out.trim_prefix("custom_")


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	var k := event as InputEventKey
	if k == null or not k.pressed:
		return
	if k.ctrl_pressed or k.meta_pressed:
		if k.keycode == KEY_Z:
			if k.shift_pressed:
				redo()
			else:
				undo()
			get_viewport().set_input_as_handled()
			return
		if k.keycode == KEY_Y:
			redo()
			get_viewport().set_input_as_handled()
			return
	if k.keycode != KEY_DELETE or _callsign.has_focus() or _coast_name.has_focus():
		return
	if mode == Mode.COAST and coast_index >= 0:
		undo_coast_point()
		get_viewport().set_input_as_handled()
	elif mode == Mode.MINES:
		delete_minefield()
		get_viewport().set_input_as_handled()
	elif selected_index >= 0:
		delete_selected()
		get_viewport().set_input_as_handled()


## The chart: a scrollable, zoomable plan view of the scenario being built.
class Chart extends ScenarioChart:
	const FAN_STEP := 18.0
	const FAN_OFFSET := Vector2(22.0, 18.0)
	const FAN_MARGIN := Vector2(12.0, 24.0)

	const Ruler := preload("res://scripts/ui/scenario_ruler.gd")
	var ruler: Ruler
	var editor: ScenarioEditor
	var center := Vector2.ZERO
	var ppn := 3.0
	var _font: Font
	var _dragging := false
	var _drag_moved := false
	var _panning := false
	var _hover := -1
	var _hover_point := Vector2.INF
	var _drawn_markers := PackedVector2Array()
	var _auto_fit := true  # until the user zooms or pans, the chart frames the scenario itself

	func _ready() -> void:
		super._ready()
		mouse_filter = Control.MOUSE_FILTER_STOP
		_font = UITheme.data_font()
		if ruler != null:
			ruler.fit.connect(fit)
			ruler.zoom.connect(func(factor: float) -> void: _zoom(size * 0.5, factor))
		mouse_exited.connect(func() -> void:
			_hover_point = Vector2.INF
			_read_position()
			if _hover >= 0:
				_hover = -1
				queue_redraw())
		resized.connect(func() -> void:
			if _auto_fit:
				fit())

	func fit() -> void:
		_auto_fit = true
		if editor == null or editor.scenario.is_empty() or size.x <= 0.0:
			return
		center = editor._pair(editor.scenario["map"].get("center_nm", [0, 0]))
		var extent := float(editor.scenario["map"].get("extent_nm", 160.0))
		ppn = maxf(minf(size.x, size.y), 200.0) / maxf(extent, 1.0) * 0.9
		_align_chart()

	func _align_chart() -> void:
		super._align_chart()
		if ruler != null:
			ruler.set_scale_nm(ppn)
			_read_position()

	func _read_position() -> void:
		if ruler == null:
			return
		var over := _hover_point.is_finite() and Rect2(Vector2.ZERO, size).has_point(_hover_point)
		ruler.show_position(s2w(_hover_point) if over else center, scenario.get("map", {}), over)

	func _projection() -> Transform2D:
		return Transform2D(Vector2(ppn, 0.0), Vector2(0.0, -ppn), w2s(Vector2.ZERO))

	func w2s(w: Vector2) -> Vector2:
		return Vector2(size.x * 0.5 + (w.x - center.x) * ppn, size.y * 0.5 - (w.y - center.y) * ppn)

	func s2w(s: Vector2) -> Vector2:
		return Vector2(center.x + (s.x - size.x * 0.5) / ppn, center.y - (s.y - size.y * 0.5) / ppn)

	## Explicit positions take precedence over a home. Only deck rows without an authored
	## coordinate are arranged around a host. Index the whole roster once so the host may
	## also come after its aircraft in an imported scenario.
	func _marker_positions(host_for: Dictionary = {}) -> PackedVector2Array:
		var units: Array = editor.scenario["units"]
		var markers := PackedVector2Array()
		markers.resize(units.size())
		var hosts := {}
		var wings := {}
		for i in units.size():
			var row: Dictionary = units[i]
			if row.has("position_nm"):
				markers[i] = w2s(editor.unit_position(row))
				hosts[row.get("callsign", "")] = i
				continue
			markers[i] = w2s(Vector2.ZERO)
			var home := str(row.get("home", ""))
			if home.is_empty():
				continue
			var spec := DataDB.platform(row.get("platform", ""))
			if spec != null and spec.domain == "air":
				if not wings.has(home):
					wings[home] = []
				wings[home].append(i)
		for home: String in wings:
			if not hosts.has(home):
				continue
			var wing: Array = wings[home]
			var host: int = hosts[home]
			_layout_wing(markers, wing, markers[host])
			for i: int in wing:
				host_for[i] = host
		return markers

	func _layout_wing(markers: PackedVector2Array, wing: Array, anchor: Vector2) -> void:
		var columns := ceili(sqrt(float(wing.size())))
		var left := anchor.x - FAN_MARGIN.x
		var right := size.x - FAN_MARGIN.x - anchor.x
		var width := FAN_OFFSET.x + (columns - 1) * FAN_STEP
		var dx := -1.0 if right < width and left > right else 1.0
		var available := left if dx < 0.0 else right
		columns = clampi(floori((available - FAN_OFFSET.x) / FAN_STEP) + 1, 1, columns)
		var rows := ceili(float(wing.size()) / columns)
		var above := anchor.y - FAN_MARGIN.y
		var below := size.y - FAN_MARGIN.y - anchor.y
		var height := FAN_OFFSET.y + (rows - 1) * FAN_STEP
		var dy := 1.0 if above < height and below > above else -1.0
		var row_step := FAN_STEP
		var first_y := anchor.y + dy * FAN_OFFSET.y
		if Rect2(Vector2.ZERO, size).has_point(anchor) and size.y > 2.0 * FAN_MARGIN.y:
			row_step = minf(row_step, (size.y - 2.0 * FAN_MARGIN.y) / maxi(rows - 1, 1))
			var span := (rows - 1) * row_step
			first_y = clampf(first_y, FAN_MARGIN.y + (span if dy < 0.0 else 0.0),
					size.y - FAN_MARGIN.y - (span if dy > 0.0 else 0.0))
		for slot in wing.size():
			var x := anchor.x + dx * (FAN_OFFSET.x + (slot % columns) * FAN_STEP)
			var y := first_y + dy * floorf(float(slot) / columns) * row_step
			markers[wing[slot]] = Vector2(x, y)

	func _unit_at(p: Vector2) -> int:
		var markers := _marker_positions()
		var groups := FleetOverview.draft(editor.scenario["units"], markers, ppn)
		for guide: int in groups:
			if FleetOverview.badge_rect(markers[guide]).has_point(p):
				return guide
		return _nearest_marker(markers, p)

	func _nearest_marker(markers: PackedVector2Array, p: Vector2) -> int:
		var best := -1
		var best_d := 14.0 * 14.0
		for i in markers.size():
			var d := markers[i].distance_squared_to(p)
			if d < best_d:
				best_d = d
				best = i
		return best

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var e := event as InputEventMouseButton
			if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
				_zoom(e.position, 1.25)
			elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
				_zoom(e.position, 0.8)
			elif e.button_index == MOUSE_BUTTON_RIGHT or e.button_index == MOUSE_BUTTON_MIDDLE:
				_panning = e.pressed
			elif e.button_index == MOUSE_BUTTON_LEFT:
				if e.pressed:
					_left_down(e.position)
				else:
					_dragging = false
			accept_event()
		elif event is InputEventMouseMotion:
			var m := event as InputEventMouseMotion
			_hover_point = m.position
			if not _panning:
				_read_position()
			if _panning:
				_auto_fit = false
				center -= Vector2(m.relative.x, -m.relative.y) / ppn
				_align_chart()
			elif _dragging:
				if editor.move_selected(s2w(m.position), not _drag_moved):
					_drag_moved = true
			else:
				var h := _nearest_marker(_drawn_markers, m.position)
				if h != _hover:
					_hover = h
					queue_redraw()

	func _zoom(at: Vector2, f: float) -> void:
		_auto_fit = false
		var anchor := s2w(at)
		ppn = clampf(ppn * f, 0.3, 60.0)
		center = Vector2(anchor.x - (at.x - size.x * 0.5) / ppn, anchor.y + (at.y - size.y * 0.5) / ppn)
		_align_chart()

	func _left_down(p: Vector2) -> void:
		_dragging = false
		_drag_moved = false
		if editor._callsign.has_focus():
			editor._callsign.release_focus()
		var hit := _unit_at(p)
		match editor.mode:
			ScenarioEditor.Mode.PLACE:
				if hit >= 0:
					editor.select_unit(hit)
				else:
					editor.place(s2w(p))
			ScenarioEditor.Mode.MOVE:
				if hit >= 0:
					editor.select_unit(hit)
					_dragging = editor.scenario["units"][hit].has("position_nm")
			ScenarioEditor.Mode.PATROL:
				if hit >= 0:
					editor.select_unit(hit)
				else:
					editor.add_patrol_leg(s2w(p))
			ScenarioEditor.Mode.AREA:
				editor.set_area(s2w(p))
			ScenarioEditor.Mode.MINES:
				editor.mine_click(s2w(p))
			ScenarioEditor.Mode.COAST:
				var world := s2w(p)
				var existing := editor.coast_at(world)
				# Clicking inside a finished coast picks it up; anything else extends the one
				# being drawn, or starts a new one.
				if editor.coast_index < 0 and existing >= 0:
					editor.select_coast(existing)
				else:
					editor.add_coast_point(world)

	## Reach and hold areas as drawn: screen centre, radius in pixels and label. A task that
	## names no centre or radius gets MissionObjective.from_dict's, so the chart shows the area
	## the game plays.
	func _objective_areas() -> Array[Dictionary]:
		var areas: Array[Dictionary] = []
		var tasks: Array = editor.scenario["objectives"]["victory"]
		for index in tasks.size():
			var o: Dictionary = tasks[index]
			if not o.get("type", "") in ["reach_area", "hold_area"]:
				continue
			var label := "HOLD AREA" if o["type"] == "hold_area" else "REACH AREA"
			if not str(o.get("chart_label", "")).is_empty():
				label = str(o["chart_label"])
			if index == editor._task_index and o["type"] == "hold_area" and o.has("opposed_by"):
				label += " · +%d vs %s" % [int(o.get("advantage", 1)), o["opposed_by"]]
			areas.append({
				"selected": index == editor._task_index,
				"at": w2s(editor._pair(o.get("center_nm", [0, 0]))),
				"radius_px": float(o.get("radius_nm", MissionObjective.DEFAULT_AREA_RADIUS_NM)) * ppn,
				"label": label,
			})
		return areas

	func _draw() -> void:
		# A draft can be loaded from the desk before containers finish sizing.
		if size.x <= 6.0 or size.y <= 46.0:
			return
		if editor == null or editor.scenario.is_empty():
			draw_rect(Rect2(Vector2.ZERO, size), Desk.FIELD)
			return
		var step := ChartReadout.scale_step_nm(ppn)
		var tl := s2w(Vector2.ZERO)
		var br := s2w(size)
		var x := floorf(tl.x / step) * step
		while x <= br.x:
			var sx := w2s(Vector2(x, 0)).x
			draw_line(Vector2(sx, 0), Vector2(sx, size.y), Color(Desk.LABEL, 0.24), 1.0)
			if sx >= 0.0 and sx < size.x - 40.0:
				_write(Vector2(sx + 3, size.y - 6), Geo.format_axis(x, "E", "W"), 9, Desk.LABEL)
			x += step
		var y := floorf(br.y / step) * step
		while y <= tl.y:
			var sy := w2s(Vector2(0, y)).y
			draw_line(Vector2(0, sy), Vector2(size.x, sy), Color(Desk.LABEL, 0.24), 1.0)
			if sy > 37.0 and sy < size.y - 14.0:
				_write(Vector2(4, sy - 3), Geo.format_axis(y, "N", "S"), 9, Desk.LABEL)
			y += step
		_draw_land()
		# Chart extent as the mission will frame it.
		var c: Array = editor.scenario["map"].get("center_nm", [0, 0])
		var half := float(editor.scenario["map"].get("extent_nm", 160.0)) * 0.5
		var mc := Vector2(float(c[0]), float(c[1]))
		var tlp := w2s(mc + Vector2(-half, half))
		var brp := w2s(mc + Vector2(half, -half))
		draw_rect(Rect2(tlp, brp - tlp), Color(Desk.CYAN, 0.48), false, 1.0)
		_draw_minefields()
		var label_jobs: Array[Dictionary] = []
		var station_labels := {}
		for area: Dictionary in _objective_areas():
			var op: Vector2 = area["at"]
			draw_circle(op, area["radius_px"], Color(TacticalMap.COL_WAYPOINT, 0.08))
			draw_arc(op, area["radius_px"], 0.0, TAU, 48, TacticalMap.COL_WAYPOINT, 1.5, true)
			# Consecutive tasks can share an anchorage. Give the selected task first choice
			# of label space and keep ship names out of the station instructions.
			if area["selected"] or not station_labels.has(op):
				station_labels[op] = {"label": area["label"], "at": op, "color": TacticalMap.COL_WAYPOINT,
						"priority": 3 if area["selected"] else 1, "gap": clampf(area["radius_px"] + 3, 14, 48)}
		label_jobs.append_array(station_labels.values())
		var protected := editor._protected_names()
		var units: Array = editor.scenario["units"]
		var host_for := {}
		_drawn_markers = _marker_positions(host_for)
		_hover = _nearest_marker(_drawn_markers, _hover_point) if _hover_point.is_finite() else -1
		var label_blockers := ChartLabels.Reservations.new()
		var groups := FleetOverview.draft(units, _drawn_markers, ppn)
		var members := FleetOverview.members(groups)
		var viewport := Rect2(Vector2.ZERO, size).grow(70.0)
		var linked_hosts := {}
		for i in units.size():
			var u: Dictionary = units[i]
			var spec := DataDB.platform(u.get("platform", ""))
			var draw_at := _drawn_markers[i]
			var sp := _drawn_markers[int(host_for.get(i, i))]
			var col := TacticalMap.COL_FRIENDLY
			var frame := MapSymbols.Frame.FRIENDLY
			match u.get("faction", "BLUE"):
				"RED":
					col = TacticalMap.COL_HOSTILE
					frame = MapSymbols.Frame.HOSTILE
				"NEUTRAL":
					col = TacticalMap.COL_NEUTRAL
					frame = MapSymbols.Frame.NEUTRAL
			if u.has("patrol_nm"):
				var prev := sp
				for leg in u["patrol_nm"]:
					var lp := w2s(Vector2(float(leg[0]), float(leg[1])))
					draw_dashed_line(prev, lp, Color(col, 0.5), 1.0, 5.0)
					draw_rect(Rect2(lp - Vector2(3, 3), Vector2(6, 6)), Color(col, 0.8), false, 1.0)
					prev = lp
			var domain := spec.domain if spec != null else "surface"
			var is_air := domain == "air"
			if host_for.has(i):
				# Connect the grid to its host once. Highlight an individual aircraft's
				# connection when inspecting it without drawing dozens of crossing lines.
				var host: int = host_for[i]
				if not linked_hosts.has(host) or i == editor.selected_index or i == _hover:
					draw_line(sp, draw_at, Color(col, 0.35), 1.0)
					linked_hosts[host] = true
			if not viewport.has_point(draw_at):
				continue
			if members.has(i) and not groups.has(i) and i != editor.selected_index and i != _hover:
				continue
			if groups.has(i) and i != _hover and i != editor.selected_index:
				FleetOverview.draw_badge(self, draw_at, groups[i].size(), col, _font)
				label_blockers.add(FleetOverview.badge_rect(draw_at).grow(2.0))
				if not protected.has(u.get("callsign", "")):
					continue
			var glyph := MapSymbols.category_glyph(spec.category, spec.domain) if spec != null else ""
			if not groups.has(i) or i == _hover or i == editor.selected_index:
				MapSymbols.draw_symbol(self, draw_at, col, frame, domain, float(u.get("heading_deg", 0.0)), not is_air, glyph, _font, 0.9)
			if i == editor.selected_index:
				MapSymbols.draw_brackets(self, draw_at, Color.WHITE)
			elif i == _hover:
				draw_arc(draw_at, 15.0, 0.0, TAU, 24, Color(col, 0.5), 1.0, true)
			var label: String = u.get("callsign", "")
			if protected.has(label):
				label += "  (P)"
			if i == editor.selected_index or i == _hover or not is_air:
				label_jobs.append({"label": label, "at": draw_at, "color": col, "priority": 2 if i == editor.selected_index else (1 if i == _hover else 0)})
			label_blockers.add(Rect2(draw_at - Vector2(8, 8), Vector2(16, 16)))
		label_jobs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["priority"] > b["priority"])
		for job in label_jobs:
			var label_size := Vector2(_font.get_string_size(job["label"], HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 4, 14)
			var gap := float(job.get("gap", 14))
			var offsets := [Vector2(gap, -10), Vector2(gap, -26), Vector2(gap, 8), Vector2(-label_size.x - gap, -10), Vector2(-label_size.x - gap, 8)]
			if job.has("gap"):
				# A long station rule may fit only above or below the area at 720p.
				var left := clampf(-label_size.x * 0.5, 4 - job["at"].x, size.x - job["at"].x - label_size.x - 4)
				offsets.append(Vector2(left, -gap - label_size.y))
				offsets.append(Vector2(left, gap))
			for offset: Vector2 in offsets:
				var rect := Rect2(job["at"] + offset, label_size)
				if not Rect2(Vector2(3, 22), size - Vector2(6, 46)).encloses(rect):
					continue
				if label_blockers.overlaps(rect):
					continue
				var ink: Color = job["color"]
				if ink == TacticalMap.COL_HOSTILE:
					ink = Desk.WARNING
				elif ink == TacticalMap.COL_FRIENDLY:
					ink = Desk.CYAN
				_write(rect.position + Vector2(2, 11), job["label"], 10, ink)
				label_blockers.add(rect.grow(2))
				break
		_caption(units.size())
		draw_rect(Rect2(Vector2.ZERO, size), Desk.BORDER, false, 2.0)


	## Each field as its box with a mark for every row and column. Where the mines finish up inside
	## it is drawn from the seed when the mission starts.
	func _draw_minefields() -> void:
		var fields := editor._fields()
		for index in fields.size():
			var field: Dictionary = fields[index]
			var rect := MineManager.field_rect(field)
			var a := w2s(rect.position)
			var box := Rect2(a, w2s(rect.end) - a).abs()
			var picked := index == editor.field_index
			draw_rect(box, Color(TacticalMap.COL_MINE, 0.14 if picked else 0.06))
			draw_rect(box, Color(TacticalMap.COL_MINE, 1.0 if picked else 0.6), false, 1.5 if picked else 1.0)
			var rows := int(field.get("rows", 1))
			var columns := int(field.get("columns", 1))
			if box.size.x / columns >= 4.0 and box.size.y / rows >= 4.0:
				for row in rows:
					for column in columns:
						draw_circle(box.position + box.size * Vector2((column + 0.5) / columns, (row + 0.5) / rows), 1.5, TacticalMap.COL_MINE)
			_write(box.position + Vector2(2, -3), str(field.get("id", "")), 9, TacticalMap.COL_MINE)
		if editor.field_corner.is_finite():
			draw_circle(w2s(editor.field_corner), 3.0, TacticalMap.COL_MINE)


	func _write(at: Vector2, text: String, pixels: int, ink: Color) -> void:
		draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, 3, Color(Desk.INK, 0.91))
		draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, ink)


	func _caption(count: int) -> void:
		var status := "%d %s   /   SEA STATE %d" % [count, "UNIT" if count == 1 else "UNITS", int(scenario["environment"].get("sea_state", 0))]
		var room := _font.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		draw_rect(Rect2(0.0, 0.0, size.x, 21.0), Color(Desk.INK, 0.87))
		var title := str(scenario.get("name", "")).to_upper()
		draw_string(_font, Vector2(8, 15), title, HORIZONTAL_ALIGNMENT_LEFT, maxf(0.0, size.x - room - 26.0), 11, Desk.TEXT)
		draw_string(_font, Vector2(size.x - room - 8.0, 15), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Desk.CYAN)


	## Coastlines as they will appear in the mission, plus the vertices while one is being traced.
	func _draw_land() -> void:
		for i in editor._land.size():
			var l: Landmass = editor._land[i]
			var pts := PackedVector2Array()
			for p in l.points:
				pts.append(w2s(p))
			var editing := i == editor.coast_index
			if pts.size() >= 2:
				var ring := pts.duplicate()
				ring.append(pts[0])
				draw_polyline(ring, Color(TacticalMap.COL_COAST, 1.0 if editing else 0.75), 1.5, true)
			if editing or editor.mode == ScenarioEditor.Mode.COAST:
				for sp in pts:
					draw_rect(Rect2(sp - Vector2(2.5, 2.5), Vector2(5, 5)), Color(TacticalMap.COL_COAST, 0.9 if editing else 0.5), not editing)
			if l.name != "" and pts.size() >= 3:
				_write(w2s(l.centroid) + Vector2(-l.name.length() * 3.0, 0.0), l.name.to_upper(), 9, Color("e3d8b5"))

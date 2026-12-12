class_name ScenarioMenu
extends PanelContainer
## Operations desk. Scenario files supply the briefing and period, including custom missions.
## Drawn as a late-1990s front end: the dusk backdrop, one translucent grey-metal panel, the
## wordmark, big bevelled shelf buttons, a starred mission list beside its map, the orders in a
## text box below, and ACCEPT / CANCEL as big buttons, with the reason beside ACCEPT when it is out.

signal scenario_chosen(path: String)
signal dismissed()
signal editor_requested()
signal edit_copy_requested(path: String)
signal battle_plans_requested()
signal library_requested()
signal saves_requested()
## The commander chose a preset or changed one option in the GAMEPLAY row; Main applies and saves
## it, then shows the result back with set_options.
signal options_requested(options: GameOptions)

const RowList = preload("res://scripts/ui/tactical_row_list.gd")
## Difficulty as green stars, the way mission lists showed it.
const STARS := {"Introductory": "★", "Intermediate": "★★", "Advanced": "★★★"}
const INTRO_PATH := "res://data/scenarios/northern_passage.json"
## The period campaign's own front door. 1990 is a setting (an alternate-history Cold War pack),
## not the Classic option, which is a way of playing any operation.
const CAMPAIGN_1990_ID := "northern_flank_1990"
const CAMPAIGN_1990_TEXT := "NORTHERN FLANK 1990"

var _list: RowList
var _detail: RichTextLabel
var _preview: ScenarioPreview
var _play: Button
var _close: Button
var _saves: Button
var _new_battle: Button
var _edit_copy: Button
var _search: LineEdit
var _year: OptionButton
var _difficulty: OptionButton
var _reset: Button
## Beside ACCEPT, why it cannot be pressed; empty while it can.
var _play_reason: Label
## The GAMEPLAY summary's width on a wide and a compact desk, and the lines it may take.
const SUMMARY_WIDTH := 380.0
const SUMMARY_WIDTH_COMPACT := 330.0
const SUMMARY_LINES := 2
## The map beside the list is never drawn smaller than this, however short the list.
const MAP_MIN_SIDE := 180.0
const MAP_MIN_SIDE_COMPACT := 160.0

var _entries: Array = []
## Filters narrow these indexed summaries without rescanning the library or rebuilding
## the campaign sequence on each keystroke.
var _shelf_entries: Array = []
var _log: Dictionary = {}
var _campaign_progress := ""
var _all_entries: Array = []
## The shelf on view. The authored operations are the front door, as the mission list was in
## the late-1990s fleet-command games; the player's own missions have their own shelf.
var _era := "operations"
## A path survives a re-sort or a newly saved mission. Keep this local to this desk session.
var _shelf_selection: Dictionary = {}
var _filters: Dictionary = {}
var _list_caption: Label
var _mission_title: Label
var _mission_meta: Label
var _intent: Label
var _count: Label
var _portrait: PlatformPortrait
var _ship_caption: Label
var _margin: MarginContainer
var _left: VBoxContainer
var _rail: VBoxContainer
var _title: TitleMark
var _initial_refresh := true
var _layout: VBoxContainer
var _subtitle: Label
var _mast_note: Label
var _panel: PanelContainer
var _top: HBoxContainer
## The map's side for the screen size, and its least; the list's row count sets it in between.
var _map_side := 262.0
var _map_min_side := MAP_MIN_SIDE
var _intro: Button
var _campaign_1990: Button
## The options the desk shows: Main's, set by set_options. The desk never saves them itself.
var _options := GameOptions.normal()
var _style_buttons: Dictionary = {}  # preset name -> Button
var _options_menu: MenuButton
var _options_summary: Label
var _options_box: VBoxContainer


func _ready() -> void:
	theme_type_variation = "OverlayPanel"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(UITheme.backdrop())
	_margin = MarginContainer.new()
	add_child(_margin)
	_panel = PanelContainer.new()
	_panel.theme_type_variation = "MenuPanel"
	_margin.add_child(_panel)
	var v := VBoxContainer.new()
	_layout = v
	v.add_theme_constant_override("separation", 12)
	_panel.add_child(v)

	var masthead := HBoxContainer.new()
	masthead.add_theme_constant_override("separation", 18)
	v.add_child(masthead)
	var brand := VBoxContainer.new()
	brand.add_theme_constant_override("separation", -4)
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	masthead.add_child(brand)
	_title = TitleMark.new("NAVAL FLEET COMMAND", 54)
	brand.add_child(_title)
	_subtitle = _label("Build the picture. Protect the force. Control the sea.", 14, UITheme.MENU_INK)
	brand.add_child(_subtitle)
	# GAMEPLAY: the preset and its options, chosen here once and kept between sessions.
	_options_box = VBoxContainer.new()
	_options_box.add_theme_constant_override("separation", 2)
	_options_box.size_flags_vertical = Control.SIZE_SHRINK_END
	masthead.add_child(_options_box)
	_mast_note = _label("Choose an operation. The briefing opens paused.", 13, UITheme.MENU_INK)
	_mast_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_options_box.add_child(_mast_note)
	var style_row := HBoxContainer.new()
	style_row.add_theme_constant_override("separation", 6)
	style_row.alignment = BoxContainer.ALIGNMENT_END
	_options_box.add_child(style_row)
	var style_caption := UITheme.caption("Gameplay")
	style_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	style_row.add_child(style_caption)
	for entry in [[GameOptions.NORMAL, "NORMAL", GameOptions.preset_description(GameOptions.NORMAL)], [GameOptions.CLASSIC, "CLASSIC", "The late-1990s way of playing: " + GameOptions.preset_description(GameOptions.CLASSIC)]]:
		var preset: String = entry[0]
		var b := _button(entry[1])
		b.theme_type_variation = "MenuBigButton"
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(96, 32)
		b.add_theme_font_size_override("font_size", 15)
		b.tooltip_text = entry[2]
		b.pressed.connect(func() -> void: _choose_preset(preset))
		style_row.add_child(b)
		_style_buttons[preset] = b
	_options_menu = MenuButton.new()
	_options_menu.text = "OPTIONS ▾"
	_options_menu.flat = false
	_options_menu.focus_mode = Control.FOCUS_ALL
	_options_menu.custom_minimum_size = Vector2(0, 32)
	_options_menu.add_theme_font_size_override("font_size", 15)
	_options_menu.tooltip_text = "Choose the options one at a time; any change from a preset is CUSTOM"
	var popup := _options_menu.get_popup()
	for i in GameOptions.OPTION_KEYS.size():
		var key: String = GameOptions.OPTION_KEYS[i]
		if key == "":
			popup.add_separator()
		else:
			popup.add_check_item(GameOptions.option_text(key), i)
			popup.set_item_tooltip(popup.get_item_index(i), GameOptions.option_tooltip(key))
	popup.add_separator("INTERFACE SIZE")
	for percent: int in InterfaceScale.PERCENTAGES:
		popup.add_radio_check_item("%d%%" % percent, 1000 + percent)
	popup.about_to_popup.connect(func() -> void:
		for percent: int in InterfaceScale.PERCENTAGES:
			popup.set_item_checked(popup.get_item_index(1000 + percent), InterfaceScale.percent == percent))
	popup.id_pressed.connect(_toggle_option)
	style_row.add_child(_options_menu)
	# Wraps rather than clips: a right-aligned clipped line loses its head, the ceiling, first.
	_options_summary = _label("", 12, UITheme.INK_BLUE)
	_options_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_options_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_options_summary.max_lines_visible = SUMMARY_LINES
	_options_summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_options_summary.custom_minimum_size.x = SUMMARY_WIDTH
	_options_summary.mouse_filter = Control.MOUSE_FILTER_STOP
	_options_box.add_child(_options_summary)

	# Two front doors: the training operation that teaches the screen, and the period campaign.
	var start_row := HBoxContainer.new()
	start_row.add_theme_constant_override("separation", 10)
	v.add_child(start_row)
	_intro = _button("START NORTHERN PASSAGE")
	_intro.theme_type_variation = "MenuBigButton"
	_intro.custom_minimum_size = Vector2(0, 44)
	_intro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_intro.add_theme_font_size_override("font_size", 19)
	_intro.tooltip_text = "Start here: protect a freighter, launch reconnaissance and identify contacts. Opens the briefing with time paused."
	_intro.pressed.connect(func() -> void: _open_briefing("training", INTRO_PATH))
	start_row.add_child(_intro)
	_campaign_1990 = _button(CAMPAIGN_1990_TEXT)
	_campaign_1990.theme_type_variation = "MenuBigButton"
	_campaign_1990.custom_minimum_size = Vector2(0, 44)
	_campaign_1990.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_campaign_1990.add_theme_font_size_override("font_size", 19)
	_campaign_1990.pressed.connect(_start_campaign_1990)
	start_row.add_child(_campaign_1990)
	# The shelves, as the big bevelled menu buttons; the open shelf is pressed in.
	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 10)
	v.add_child(filter_row)
	for entry in [
		["operations", "OPERATIONS", "Individual operations from the 2027 and 1990 campaigns"],
		["battles", "BATTLES", "Set up a new battle, or replay one you saved from Battle Plans"],
		["campaigns", "CAMPAIGNS", "Win each operation at 60% or better to open the next one"],
		["training", "TRAINING", "Northern Passage, Carrier Qualification and two guided command exercises"],
		["custom", "MY MISSIONS", "Missions you built, copied or imported"],
	]:
		var key: String = entry[0]
		var button := _button(entry[1])
		button.theme_type_variation = "MenuBigButton"
		button.custom_minimum_size = Vector2(0, 44)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 19)
		button.toggle_mode = true
		button.tooltip_text = entry[2]
		button.pressed.connect(func() -> void: _set_era(key))
		filter_row.add_child(button)
		_filters[key] = button

	# The list and its map, side by side, as on a mission-selection screen.
	_top = HBoxContainer.new()
	_top.add_theme_constant_override("separation", 16)
	v.add_child(_top)
	_left = VBoxContainer.new()
	_left.add_theme_constant_override("separation", 4)
	_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top.add_child(_left)
	var list_head := HBoxContainer.new()
	list_head.add_theme_constant_override("separation", 6)
	_left.add_child(list_head)
	_list_caption = UITheme.caption("Operations")
	_list_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	list_head.add_child(_list_caption)
	_search = LineEdit.new()
	_search.placeholder_text = "Name or theatre"
	_search.accessibility_name = "Find missions on this shelf"
	_search.tooltip_text = "Search this shelf by mission name, theatre or campaign. Enter moves to the results."
	_search.clear_button_enabled = true
	_search.add_theme_font_size_override("font_size", 12)
	_search.custom_minimum_size.x = 140
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(_value: String) -> void: _filter_shelf())
	_search.text_submitted.connect(func(_value: String) -> void:
		if not _entries.is_empty():
			_list.grab_focus())
	list_head.add_child(_search)
	_year = _filter_picker("Mission year", 106)
	_difficulty = _filter_picker("Difficulty", 146)
	list_head.add_child(_year)
	list_head.add_child(_difficulty)
	_reset = _button("RESET")
	_reset.custom_minimum_size = Vector2(62, 26)
	_reset.add_theme_font_size_override("font_size", 12)
	_reset.tooltip_text = "Clear this shelf's search, year and difficulty"
	_reset.pressed.connect(func() -> void:
		_clear_filters()
		_filter_shelf()
		_search.grab_focus())
	list_head.add_child(_reset)
	_count = _label("", 11, UITheme.MENU_INK)
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	list_head.add_child(_count)
	_list = RowList.new()
	_list.theme_type_variation = "MenuList"
	_list.single_line = true
	_list.badge_width = 46.0
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.focus_mode = Control.FOCUS_ALL
	_list.accessibility_name = "Available operations"
	_list.accessibility_description = "Choose a mission to read its task and first orders. Enter opens the briefing."
	_list.max_columns = 1
	_list.configure_rows(14, 12, 20)
	_list.add_theme_constant_override("v_separation", 3)
	_list.item_selected.connect(_on_selected)
	_list.item_activated.connect(func(_i: int) -> void: _on_play())
	_left.add_child(_list)
	_preview = ScenarioPreview.new()
	_top.add_child(_preview)
	_rail = VBoxContainer.new()
	_rail.add_theme_constant_override("separation", 6)
	_top.add_child(_rail)
	_portrait = PlatformPortrait.new()
	_portrait.show_captions = false
	_portrait.framed = true
	_portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rail.add_child(_portrait)
	_ship_caption = _label("", 12, UITheme.MENU_INK)
	_ship_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rail.add_child(_ship_caption)

	# The orders, in a text box below the list and the map.
	var detail_card := _card()
	detail_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(detail_card)
	var operation := VBoxContainer.new()
	operation.add_theme_constant_override("separation", 4)
	detail_card.add_child(operation)
	_mission_title = _label("", 26, UITheme.MENU_INK)
	_mission_title.add_theme_font_override("font", UITheme.caption_font())
	_mission_title.clip_text = true
	operation.add_child(_mission_title)
	_mission_meta = _label("", 11, UITheme.INK_BLUE)
	_mission_meta.add_theme_font_override("font", UITheme.eyebrow_font())
	_mission_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	operation.add_child(_mission_meta)
	_intent = _label("", 15, UITheme.MENU_INK)
	_intent.add_theme_font_override("font", UITheme.data_font())
	_intent.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_intent.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	operation.add_child(_intent)
	_detail = RichTextLabel.new()
	_detail.bbcode_enabled = true
	_detail.fit_content = false
	_detail.scroll_active = true
	_detail.focus_mode = Control.FOCUS_ALL
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.accessibility_name = "Selected operation plan"
	_detail.add_theme_color_override("default_color", UITheme.MENU_INK)
	_detail.add_theme_constant_override("line_separation", 4)
	operation.add_child(_detail)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	v.add_child(buttons)
	_new_battle = _button("NEW BATTLE")
	_new_battle.theme_type_variation = "MenuBigButton"
	_new_battle.add_theme_font_size_override("font_size", 18)
	_new_battle.tooltip_text = "Set up a new battle to play or edit"
	_new_battle.pressed.connect(func() -> void: battle_plans_requested.emit())
	buttons.add_child(_new_battle)
	var edit := _button("BUILD A FLEET / EDIT MISSION")
	edit.theme_type_variation = "MenuBigButton"
	edit.add_theme_font_size_override("font_size", 18)
	edit.tooltip_text = "Build or modify a mission  [Ctrl+E]"
	edit.pressed.connect(func() -> void: editor_requested.emit())
	buttons.add_child(edit)
	_edit_copy = _button("EDIT COPY")
	_edit_copy.theme_type_variation = "MenuBigButton"
	_edit_copy.add_theme_font_size_override("font_size", 18)
	_edit_copy.pressed.connect(_on_edit_copy)
	buttons.add_child(_edit_copy)
	var library := _button("REFERENCE")
	library.theme_type_variation = "MenuBigButton"
	library.add_theme_font_size_override("font_size", 18)
	library.tooltip_text = "Reference library of every platform and weapon  [F7]"
	library.pressed.connect(func() -> void: library_requested.emit())
	buttons.add_child(library)
	_saves = _button("SAVED GAMES")
	_saves.theme_type_variation = "MenuBigButton"
	_saves.add_theme_font_size_override("font_size", 18)
	_saves.tooltip_text = "Open saved engagements and autosaves  [Ctrl+Shift+O]"
	_saves.pressed.connect(func() -> void: saves_requested.emit())
	buttons.add_child(_saves)
	# Why ACCEPT is out, beside it, so a locked campaign step says which win opens it.
	_play_reason = _label("", 14, UITheme.MENU_INK)
	_play_reason.add_theme_font_override("font", UITheme.caption_font())
	_play_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_play_reason.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_play_reason.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_play_reason.clip_text = true
	_play_reason.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	buttons.add_child(_play_reason)
	_play = _button("ACCEPT")
	_play.theme_type_variation = "MenuBigButton"
	_play.add_theme_font_size_override("font_size", 18)
	_play.custom_minimum_size.x = 120
	_play.tooltip_text = "Read the briefing for the selected operation  [Enter]"
	_play.pressed.connect(_on_play)
	buttons.add_child(_play)
	_close = _button("CANCEL")
	_close.theme_type_variation = "MenuBigButton"
	_close.add_theme_font_size_override("font_size", 18)
	_close.custom_minimum_size.x = 120
	_close.tooltip_text = "Close this desk and return to the operation already loaded  [Esc]"
	_close.pressed.connect(func() -> void: dismissed.emit())
	buttons.add_child(_close)
	allow_back(false)
	var note := _label("Historical equipment, fictional operations. Performance and detection values are simulation estimates.", 11, Color(UITheme.MENU_INK, 0.75))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(note)
	resized.connect(_apply_layout)
	_apply_layout()
	refresh()


func _apply_layout() -> void:
	if _margin == null:
		return
	var viewport_size := get_viewport_rect().size
	var compact := viewport_size.x < 1400.0 or viewport_size.y < 850.0
	var side := 24 if compact else maxi(int((viewport_size.x - 1320.0) * 0.5), 40)
	var edge := 16 if compact else 26
	for key in ["left", "right"]:
		_margin.add_theme_constant_override("margin_" + key, side)
	for key in ["top", "bottom"]:
		_margin.add_theme_constant_override("margin_" + key, edge)
	# At 125% the gameplay summary can wrap. Keep the orders readable below the list.
	_intro.custom_minimum_size.y = 36 if compact else 44
	_campaign_1990.custom_minimum_size.y = _intro.custom_minimum_size.y
	for button: Button in _filters.values():
		button.custom_minimum_size.y = _intro.custom_minimum_size.y
	_map_side = 200.0 if compact else 262.0
	_map_min_side = MAP_MIN_SIDE_COMPACT if compact else MAP_MIN_SIDE
	_fit_list()
	_rail.custom_minimum_size.x = 0.0 if compact else 250.0
	_rail.visible = not compact and _portrait.spec_override != null
	_subtitle.visible = not compact
	_mast_note.visible = not compact
	_options_summary.custom_minimum_size.x = SUMMARY_WIDTH_COMPACT if compact else SUMMARY_WIDTH
	_layout.add_theme_constant_override("separation", 8 if compact else 12)
	_intent.max_lines_visible = 2
	_mission_title.add_theme_font_size_override("font_size", 22 if compact else 26)
	_title.set_font_size(38 if compact else 54)


## The list stands as tall as its rows and no taller, up to the map's full side (beyond that it
## scrolls), and the map beside it follows: the height a short shelf does not need goes to the
## orders below, which are the longest text on the desk.
func _fit_list() -> void:
	if _list == null or _preview == null:
		return
	var head := (_left.get_child(0) as Control).get_combined_minimum_size().y + float(_left.get_theme_constant("separation"))
	var panel := _list.get_theme_stylebox("panel")
	# Row rectangles start below the panel's top margin and include their separation.
	var rows := panel.get_minimum_size().y
	if _list.item_count > 0:
		_list.force_update_list_size()
		rows = _list.get_item_rect(_list.item_count - 1).end.y + panel.get_margin(SIDE_BOTTOM)
	var list_height := minf(ceilf(rows), _map_side - head)
	_list.custom_minimum_size.y = maxf(list_height, 0.0)
	var side := clampf(head + list_height, _map_min_side, _map_side)
	_preview.custom_minimum_size = Vector2(side, side)


## `played` says the current operation was actually commanded, not merely loaded at start-up:
## coming back from it, the desk opens on the shelf that holds it. Otherwise the front door
## stays the authored operations.
func refresh(current_path := "", played := false) -> void:
	_all_entries = ScenarioIndex.menu_entries()
	if current_path != "" and not _initial_refresh:
		for entry: Dictionary in _all_entries:
			if entry["path"] == current_path:
				# A custom mission is always shown on My Missions, played or only saved; a shipped
				# one moves the desk only once it was actually commanded. A saved battle opened
				# from the Battles shelf comes back to it.
				var in_campaign: bool = not entry["custom"] and not CampaignBook.find(str(entry["id"])).is_empty()
				var keep_campaigns: bool = _era == "campaigns" and in_campaign
				var keep_battles: bool = _era == "battles" and is_saved_battle(entry)
				if _filters.has(_era) and (played or entry["custom"]) and not keep_campaigns and not keep_battles:
					_era = shelf_for(entry)
				break
	_initial_refresh = false
	_populate(current_path)


## The 1990 campaign's start: the operation it is waiting on, briefed at once, with the desk left
## on the Campaigns shelf at that operation for the way back.
func _start_campaign_1990() -> void:
	var id := campaign_start_id(CAMPAIGN_1990_ID, CommanderLog.load_all())
	for entry: Dictionary in _all_entries:
		if not entry["custom"] and str(entry["id"]) == id:
			_open_briefing("campaigns", str(entry["path"]))
			return


## Both shortcuts return to the matching mission if the player backs out of the briefing.
func _open_briefing(shelf: String, path: String) -> void:
	SoundFx.play("click")
	# If the player declines to replace an active engagement, this desk remains visible.
	# Keep its selected mission, shelf and preview in sync while the question is open.
	_era = shelf
	_populate(path)
	scenario_chosen.emit(path)


## The scenario id a campaign's start button opens: the operation the campaign is waiting on (the
## first not yet won at the gate), or its first operation once it is complete. "" for no such
## campaign.
static func campaign_start_id(campaign_id: String, log: Dictionary) -> String:
	for c: Dictionary in CampaignBook.load_all():
		if str(c.get("id", "")) != campaign_id:
			continue
		var all := CampaignBook.steps(c, log)
		if all.is_empty():
			return ""
		var frontier := str(all[0]["frontier_id"])
		return frontier if frontier != "" else str(all[0]["id"])
	return ""


## The campaign button names where it will start, and how far the campaign has come.
func _refresh_campaign_button(log: Dictionary) -> void:
	var id := campaign_start_id(CAMPAIGN_1990_ID, log)
	var mission := ""
	for entry: Dictionary in _all_entries:
		if not entry["custom"] and str(entry["id"]) == id:
			mission = str(entry["name"]).replace(" — ", " / ")
			break
	_campaign_1990.visible = mission != ""
	if not _campaign_1990.visible:
		return
	for c: Dictionary in CampaignBook.load_all():
		if str(c.get("id", "")) != CAMPAIGN_1990_ID:
			continue
		var done := CampaignBook.progress(c, log)
		var won := int(done["won"])
		var total := int(done["total"])
		var verb := "REPLAY" if won == total else ("CONTINUE" if won > 0 else "START")
		var step := 1 if won == total else won + 1
		_campaign_1990.text = "%s CAMPAIGN   ·   %s   ·   MISSION %d OF %d" % [verb, CAMPAIGN_1990_TEXT, step, total]
		_campaign_1990.tooltip_text = "%s\n%d of %d won. Opens the briefing for %s." % [c.get("name", CAMPAIGN_1990_TEXT), won, total, mission]
		return


# --- Gameplay options --------------------------------------------------------------------

## Shows the options Main is playing under: the preset pressed in (none for CUSTOM), each
## option ticked, and the rule summary.
func set_options(o: GameOptions) -> void:
	_options = o.duplicate_options()
	if _options_menu == null:
		return
	var preset := _options.preset()
	for key: String in _style_buttons:
		(_style_buttons[key] as Button).set_pressed_no_signal(key == preset)
	var popup := _options_menu.get_popup()
	for i in GameOptions.OPTION_KEYS.size():
		var key: String = GameOptions.OPTION_KEYS[i]
		if key != "":
			popup.set_item_checked(popup.get_item_index(i), _options.option_on(key))
	# The pressed preset button says which preset it is; with neither pressed, the menu says CUSTOM.
	_options_menu.text = "OPTIONS ▾" if preset != GameOptions.CUSTOM else "CUSTOM ▾"
	_options_summary.text = _options.summary()
	_options_summary.tooltip_text = "\n".join(_options.summary_lines())


func _choose_preset(preset: String) -> void:
	SoundFx.play("click")
	options_requested.emit(GameOptions.preset_named(preset, _options.voice, _options.ambient))


func _toggle_option(index: int) -> void:
	if index >= 1000:
		InterfaceScale.apply(get_window(), index - 1000)
		return
	SoundFx.play("click")
	options_requested.emit(_options.toggled(str(GameOptions.OPTION_KEYS[index])))


## Opens My Missions on a mission just saved in the editor.
func show_saved(path: String) -> void:
	_era = "custom"
	_populate(path)


## Editing a copy never promotes a user file into a shipped collection.
static func shelf_for(entry: Dictionary) -> String:
	if entry["custom"]:
		return "custom"
	if str(entry.get("collection", "operations")) == "exercises":
		return "training"
	return "operations"


## A battle the player saved from Battle Plans: one of their own missions that still carries the
## planner's recipe. The Battles shelf lists these beside NEW BATTLE; My Missions lists them too,
## with everything else the player built.
static func is_saved_battle(entry: Dictionary) -> bool:
	return bool(entry["custom"]) and bool(entry.get("battle_plan", false))


func _set_era(era: String) -> void:
	_era = era
	_populate()


func _populate(current_path := "") -> void:
	_shelf_entries.clear()
	_new_battle.visible = _era in ["battles", "custom"]
	for key: String in _filters:
		var button: Button = _filters[key]
		button.set_pressed_no_signal(key == _era)
	_list_caption.text = _filters[_era].text if _filters.has(_era) else "OPERATIONS"
	_log = CommanderLog.load_all()
	_refresh_campaign_button(_log)
	if _era == "campaigns":
		_shelf_entries = _campaign_entries(_log)
		var parts := PackedStringArray()
		for c: Dictionary in CampaignBook.load_all():
			var done := CampaignBook.progress(c, _log)
			parts.append("%s  %d OF %d WON" % [str(c.get("short_name", c.get("name", ""))), int(done["won"]), int(done["total"])])
		_campaign_progress = " · ".join(parts)
	for entry: Dictionary in ([] if _era == "campaigns" else _all_entries):
		if _era == "battles":
			if not is_saved_battle(entry):
				continue
		elif _filters.has(_era):
			if shelf_for(entry) != _era:
				continue
		elif _era == "templates":
			if entry["custom"]:
				continue
		elif _era == "modern":
			if _is_cold_war(entry) or entry["custom"]:
				continue
		elif _era != "all" and (entry["custom"] or _shelf_of(entry) != _era):
			continue
		_shelf_entries.append(entry)
	if _era in ["custom", "battles"]:
		# A copied mission can inherit a source's order. Keep the player's own titles
		# together, including numbered versions such as Exercise 2 and Exercise 10.
		_shelf_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return str(a["name"]).naturalnocasecmp_to(str(b["name"])) < 0)
	elif _era == "operations":
		# The contemporary operations first, as the headlines of the day; the 1990 pack after.
		_shelf_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["year"]) != int(b["year"]):
				return int(a["year"]) > int(b["year"])
			return int(a["order"]) < int(b["order"]))
	_fill_picker(_year, "year", "Any year")
	_fill_picker(_difficulty, "difficulty", "Any difficulty")
	_clear_filters()
	_filter_shelf(current_path, true)


func _filter_picker(title: String, width: int) -> OptionButton:
	var picker := OptionButton.new()
	picker.accessibility_name = title
	picker.tooltip_text = title
	picker.focus_mode = Control.FOCUS_ALL
	picker.custom_minimum_size.x = width
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.add_theme_font_size_override("font_size", 12)
	picker.item_selected.connect(func(_index: int) -> void: _filter_shelf())
	return picker


func _fill_picker(picker: OptionButton, key: String, title: String) -> void:
	var values := []
	for entry: Dictionary in _shelf_entries:
		var value: Variant = entry[key]
		if not values.has(value):
			values.append(value)
	if key == "year":
		values.sort()
		values.reverse()
	else:
		values.sort_custom(func(a: String, b: String) -> bool: return stars(a).length() < stars(b).length())
	picker.clear()
	if values.size() != 1:
		picker.add_item(title)
	for value in values:
		picker.add_item("Undated" if key == "year" and value == 0 else str(value))
		picker.set_item_metadata(picker.item_count - 1, value)
	picker.disabled = values.size() <= 1


func _clear_filters() -> void:
	_search.text = ""
	_year.select(0)
	_difficulty.select(0)


func _filter_shelf(current_path := "", fresh := false) -> void:
	var previous := _selected_path() if not fresh else ""
	var terms := _search.text.to_lower().split(" ", false)
	var filtered := not terms.is_empty() or _year.selected > 0 or _difficulty.selected > 0
	_reset.disabled = not filtered
	_entries.clear()
	_list.clear_rows()
	for entry: Dictionary in _shelf_entries:
		if _year.selected > 0 and entry["year"] != _year.get_selected_metadata():
			continue
		if _difficulty.selected > 0 and entry["difficulty"] != _difficulty.get_selected_metadata():
			continue
		if not terms.is_empty() and not _matches_search(entry, terms):
			continue
		_entries.append(entry)
	var selected := -1
	var remembered := -1
	var first_open := -1
	for i in _entries.size():
		var e: Dictionary = _entries[i]
		var period := str(e["year"]) if int(e["year"]) > 0 else "UNDATED"
		var mission_name := str(e["name"]).replace(" — ", " / ")
		if str(e.get("theatre", "")) != "" and not mission_name.to_upper().contains(str(e["theatre"]).to_upper()):
			mission_name += "  ·  " + str(e["theatre"])
		var record = _log.get(str(e["id"]), {})
		if typeof(record) == TYPE_DICTIONARY and not record.is_empty():
			period = "%d%%" % int(record.get("best_percent", 0))
		if e.has("campaign_state"):
			mission_name = "%s  %d/%d   %s" % [e["campaign_short"], int(e["campaign_step"]), int(e["campaign_total"]), mission_name]
			if e["campaign_state"] == CampaignBook.LOCKED:
				period = "LOCKED"
			elif e["campaign_state"] == CampaignBook.OPEN and record is Dictionary and record.is_empty():
				period = "OPEN"
		_list.add_row(mission_name, period, Color.TRANSPARENT, stars(str(e.get("difficulty", ""))))
		_list.set_item_tooltip(i, "%s\n%s  ·  %s\n%s" % [e["name"], e.get("role", "Task force command"), e.get("difficulty", "Open command"), e["description"]])
		if e["path"] == current_path:
			selected = i
		if e["path"] == _shelf_selection.get(_era, ""):
			remembered = i
		if first_open < 0 and e.get("campaign_state") == CampaignBook.OPEN:
			first_open = i
	_count.text = "%d OF %d" % [_entries.size(), _shelf_entries.size()] if filtered else "%d MISSION%s" % [_entries.size(), "" if _entries.size() == 1 else "S"]
	if _era == "campaigns" and not filtered:
		_count.text = _campaign_progress
	_fit_list()
	if not _entries.is_empty():
		if selected < 0:
			selected = remembered if remembered >= 0 else maxi(first_open, 0)
		_list.select(selected)
		_list.ensure_current_is_visible()
		# Don't re-read the scenario JSON and triangulate the coast on each keystroke.
		if previous != str(_entries[selected]["path"]):
			_on_selected(selected)
	else:
		var empty_shelf := "NO SAVED BATTLE YET" if _era == "battles" else "NO MISSION ON THIS SHELF"
		_set_play(false, "NO MATCHES" if filtered else empty_shelf)
		if filtered:
			_mission_title.text = "NO MATCHING MISSIONS"
			_mission_meta.text = "Change the search or choose RESET to see this shelf again."
			_detail.text = ""
		elif _era == "battles":
			_mission_title.text = "SET UP A BATTLE"
			_mission_meta.text = "Choose NEW BATTLE to pick the goal, both forces, the region and the weather."
			_detail.text = "A battle you save from Battle Plans is listed here and on My Missions."
		elif _era == "custom":
			_mission_title.text = "CREATE YOUR FIRST MISSION"
			_mission_meta.text = "Choose NEW BATTLE for a quick setup or BUILD A FLEET / EDIT MISSION for the full editor."
			_detail.text = "To start from an existing mission, select it on another shelf and choose EDIT COPY. Save your draft in the editor to list it here."
		else:
			_mission_title.text = "NO MISSIONS ON THIS SHELF"
			_mission_meta.text = "Choose another shelf."
			_detail.text = ""
		_intent.text = ""
		_preview.set_scenario({})
		_portrait.spec_override = null
		_rail.visible = false
		_ship_caption.text = ""


static func _matches_search(entry: Dictionary, terms: PackedStringArray) -> bool:
	# A chart's fallback region is not necessarily the mission's actual theatre.
	var words := ("%s %s %s" % [entry["name"], entry["theatre"], entry.get("campaign_name", "")]).to_lower()
	for term in terms:
		if not words.contains(term):
			return false
	return true


## The campaign shelf: every campaign's operations in order, each a copy of its desk entry with
## the campaign's name, the step and whether the commander's log has opened it.
func _campaign_entries(log: Dictionary) -> Array:
	var by_id := {}
	for entry: Dictionary in _all_entries:
		if not entry["custom"]:
			by_id[str(entry["id"])] = entry
	var out: Array = []
	for c: Dictionary in CampaignBook.load_all():
		for step: Dictionary in CampaignBook.steps(c, log):
			if not by_id.has(step["id"]):
				continue
			var e: Dictionary = by_id[step["id"]].duplicate()
			e["campaign_name"] = str(c.get("name", ""))
			e["campaign_short"] = str(c.get("short_name", c.get("name", "")))
			e["campaign_summary"] = str(c.get("summary", ""))
			e["campaign_step"] = step["step"]
			e["campaign_total"] = step["total"]
			e["campaign_state"] = step["state"]
			e["campaign_gate"] = step["gate_percent"]
			e["campaign_previous"] = _entry_name(by_id, step["previous_id"])
			e["campaign_next"] = _entry_name(by_id, step["next_id"])
			e["campaign_average"] = int(CampaignBook.progress(c, log)["average"])
			out.append(e)
	return out


static func _entry_name(by_id: Dictionary, id: String) -> String:
	return str(by_id[id]["name"]).replace(" — ", " / ") if by_id.has(id) else ""


## The campaign paragraph at the head of a campaign step's orders, and whether it may be played.
static func campaign_note(e: Dictionary) -> String:
	if not e.has("campaign_state"):
		return ""
	var gate := int(e["campaign_gate"])
	var best: Dictionary = CommanderLog.best(str(e["id"]))
	var text := ""
	match str(e["campaign_state"]):
		CampaignBook.LOCKED:
			text = "[b]LOCKED.[/b] Win %s at %d%% or better to open this operation." % [_safe(str(e["campaign_previous"])), gate]
			if CampaignBook.cleared(best, gate):
				text += " Your %d%% win here already counts once the campaign reaches it." % int(best.get("best_percent", 0))
		CampaignBook.WON:
			if str(e["campaign_next"]) != "":
				text = "Cleared at %d%%. %s is open." % [int(best.get("best_percent", 0)), _safe(str(e["campaign_next"]))]
			else:
				text = "Cleared at %d%%. Campaign complete, averaging %d%% across its operations." % [int(best.get("best_percent", 0)), int(e["campaign_average"])]
		_:
			var then := ("to open %s" % _safe(str(e["campaign_next"]))) if str(e["campaign_next"]) != "" else "to complete the campaign"
			text = "Win at %d%% or better %s." % [gate, then]
			if not best.is_empty():
				text = "Best so far %d%%, %s. " % [int(best.get("best_percent", 0)), str(best.get("result", "")).to_lower()] + text
	return "%s\n[color=%s]%s Nothing carries between operations: each is a different force in a different sea.[/color]\n" % [text, UITheme.HEX_INK_DIM, _safe(str(e["campaign_summary"]))]


## Green stars for a mission's difficulty: one for an introduction, three for the hardest.
static func stars(difficulty: String) -> String:
	return STARS.get(difficulty, "★★")


static func _is_cold_war(entry: Dictionary) -> bool:
	return int(entry.get("year", 0)) == 1990


## Which shelf a built-in operation sits on: the 1990 pack, or a modern theatre by chart region.
static func _shelf_of(entry: Dictionary) -> String:
	if entry.get("collection", "operations") == "exercises":
		return "exercises"
	if _is_cold_war(entry):
		return "cold_war"
	match str(entry.get("region", "north_atlantic")):
		"west_pacific":
			return "pacific"
		"arabian_sea", "mediterranean":
			return "gulf_med"
	return "atlantic"


func allow_back(can_go_back: bool) -> void:
	_close.visible = can_go_back


func focus_default() -> void:
	if visible and _list != null:
		_list.grab_focus()


func _on_selected(i: int) -> void:
	if i < 0 or i >= _entries.size():
		return
	var e: Dictionary = _entries[i]
	_shelf_selection[_era] = str(e["path"])
	var sc := ScenarioLoader.load_file(e["path"])
	_preview.set_scenario(sc)
	_mission_title.text = str(e["name"]).replace(" — ", " / ").to_upper()
	var details := PackedStringArray()
	var date := str(sc.get("start_time_utc", ""))
	if date.length() >= 10:
		details.append(date.substr(0, 10))
	if str(e.get("theatre", "")) != "":
		details.append(str(e["theatre"]))
	details.append(str(e.get("role", "Task force command")))
	details.append(str(e.get("difficulty", "Open command")))
	var duration := int(e.get("duration_minutes", 0))
	if duration > 0:
		details.append("about %d min" % duration)
	var best := CommanderLog.best(str(e["id"]))
	if not best.is_empty():
		details.append("best %d%% %s on %s" % [int(best.get("best_percent", 0)), str(best.get("result", "")).to_lower(), str(best.get("date", "")).substr(0, 10)])
	if e.has("campaign_state"):
		details.insert(0, "%s, operation %d of %d" % [str(e["campaign_name"]), int(e["campaign_step"]), int(e["campaign_total"])])
	_mission_meta.text = "  ·  ".join(details).to_upper()
	var locked := str(e.get("campaign_state", "")) == CampaignBook.LOCKED
	_set_play(not locked, locked_reason(e) if locked else "")
	var objective: Dictionary = sc.get("objectives", {})
	_intent.text = sc.get("commander_intent", objective.get("text", "Read the situation and establish your command priorities."))
	var lines := PackedStringArray()
	if e.has("campaign_state"):
		lines.append(_section("CAMPAIGN"))
		lines.append(campaign_note(e))
	var first_orders: Array = sc.get("first_orders", [])
	if not first_orders.is_empty():
		lines.append(_section("YOUR FIRST ORDERS"))
		for n in first_orders.size():
			lines.append("[color=%s][b]%02d[/b][/color]   %s" % [UITheme.HEX_INK_BLUE, n + 1, _safe(str(first_orders[n]))])
		lines.append("")
	lines.append(_section("FORCE UNDER YOUR COMMAND"))
	lines.append(_safe(str(e["forces"])) + "\n")
	var own_surface := 0
	var air := 0
	var subs := 0
	var representative: PlatformSpec = null
	var ship_name := ""
	var player: String = sc.get("player_faction", "BLUE")
	for ud: Dictionary in sc.get("units", []):
		if ud.get("faction", "BLUE") != player:
			continue
		var spec := DataDB.platform(ud.get("platform", ""))
		if spec == null:
			continue
		if spec.domain == "air":
			air += 1
		elif spec.domain == "subsurface":
			subs += 1
		elif spec.domain == "surface":
			own_surface += 1
			if representative == null:
				representative = spec
				ship_name = ud.get("callsign", spec.short_name)
		if spec.aircraft_capacity > 0:
			var capacity := spec.aircraft_capacity
			for placed: Dictionary in sc.get("units", []):
				if placed.get("home", "") == ud.get("callsign", spec.short_name):
					capacity -= 1
			var wing: Array = ud.get("air_wing", ScenarioLoader._default_wing(spec))
			for entry: Dictionary in wing:
				var aircraft := DataDB.platform(str(entry.get("platform", "")))
				if aircraft != null and spec.can_operate(aircraft):
					var added := mini(maxi(int(entry.get("count", 1)), 0), maxi(capacity, 0))
					air += added
					capacity -= added
	_portrait.spec_override = representative
	_ship_caption.text = "%s\n%s" % [ship_name, representative.short_name] if representative != null else ""
	lines.append("[color=%s]%d surface  ·  %d submarine%s  ·  %d aircraft[/color]\n" % [UITheme.HEX_INK_FAINT, own_surface, subs, "" if subs == 1 else "s", air])
	lines.append(_section("SITUATION"))
	lines.append(_safe(str(e["description"])) + "\n")
	if not sc.get("operation_plan", []).is_empty():
		lines.append(_section("OPERATION SEQUENCE"))
		for phase: Dictionary in sc["operation_plan"]:
			lines.append("[b]%s[/b]  %s\n" % [_safe(str(phase["title"])), _safe(str(phase["task"]))])
	if sc.has("learning"):
		lines.append(_section("COMMAND CHALLENGE"))
		lines.append(_safe(str(sc["learning"])) + "\n")
	if sc.has("historical_note"):
		lines.append(_section("HISTORICAL CONTEXT"))
		lines.append("[color=%s]%s[/color]" % [UITheme.HEX_INK_DIM, _safe(str(sc["historical_note"]))])
	elif sc.has("setting_note"):
		lines.append(_section("SETTING"))
		lines.append("[color=%s]%s[/color]" % [UITheme.HEX_INK_DIM, _safe(str(sc["setting_note"]))])
	elif sc.has("force_note"):
		lines.append("[color=%s]%s[/color]" % [UITheme.HEX_INK_DIM, _safe(str(sc["force_note"]))])
	_detail.text = "\n".join(lines)
	_detail.scroll_to_line(0)
	_apply_layout()


## ACCEPT on or off, and when off, the reason shown beside it and in its tooltip.
func _set_play(enabled: bool, reason: String) -> void:
	_play.disabled = not enabled
	_edit_copy.disabled = not enabled
	_edit_copy.tooltip_text = "Open a separate draft in the mission editor. The original stays unchanged." if enabled else reason
	_play_reason.text = reason
	_play.tooltip_text = "Read the briefing for the selected operation  [Enter]" if enabled else reason


## What must be won to open a locked campaign step, in the words beside ACCEPT.
static func locked_reason(e: Dictionary) -> String:
	var previous := str(e.get("campaign_previous", ""))
	if previous == "":
		return "LOCKED"
	return "LOCKED: WIN %s AT %d%% FIRST" % [previous.to_upper(), int(e.get("campaign_gate", 60))]


func _selected_path(require_unlocked := false) -> String:
	var selected := _list.get_selected_items()
	if selected.is_empty() or selected[0] >= _entries.size():
		return ""
	if require_unlocked and _entries[selected[0]].get("campaign_state") == CampaignBook.LOCKED:
		return ""
	return str(_entries[selected[0]]["path"])


func _on_edit_copy() -> void:
	var path := _selected_path(true)
	if path != "" and not _edit_copy.disabled:
		SoundFx.play("click")
		edit_copy_requested.emit(path)


func _on_play() -> void:
	var path := _selected_path(true)
	if path == "" or _play.disabled:
		return
	SoundFx.play("click")
	scenario_chosen.emit(path)


static func _safe(value: String) -> String:
	return value.replace("[", "[lb]")


static func _section(value: String) -> String:
	return UITheme.section_bb(value, true)


static func _label(value: String, font_size: int, color: Color) -> Label:
	var result := Label.new()
	result.text = value
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	return result


static func _button(value: String, primary := false) -> Button:
	var result := Button.new()
	result.text = value
	result.focus_mode = Control.FOCUS_ALL
	result.custom_minimum_size.y = 40
	if primary:
		result.theme_type_variation = "PrimaryButton"
	return result


static func _card() -> PanelContainer:
	var result := PanelContainer.new()
	result.theme_type_variation = "CardPanel"
	return result

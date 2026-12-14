extends PanelContainer
## Authoring only. Generates a fresh workshop draft with no reference to the
## current battle or the player's running simulation.

signal chosen(document: Dictionary, play: bool)
signal cancelled

const Desk := preload("res://scripts/ui/operations_style.gd")
const Plans := preload("res://scripts/simulation/battle_plans.gd")
const REGIONS := ["North Atlantic", "Western Pacific", "Arabian Sea", "Mediterranean"]
var _controls := {}
var _roll: SpinBox
var _title: LineEdit
var _window: SpinBox
var _passage_minutes := Plans.PASSAGE_DEFAULT
var _survival_minutes := 45
var _coasts: CheckBox
var _preview: ScenarioPreview
var _name: Label
var _description: Label
var _problem: Label
var _edit: Button
var _play: Button
var _forces := {}
var _portraits := {}
var _draft := {}
var _dirty := false


func _ready() -> void:
	theme = Desk.workshop()
	theme_type_variation = "OverlayPanel"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(UITheme.backdrop())
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var face := PanelContainer.new()
	face.theme_type_variation = "JfcDialog"
	margin.add_child(face)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 9)
	face.add_child(page)
	page.add_child(UITheme.dialog_header("Battle plans", cancelled.emit, "Esc", true))
	var panels := HBoxContainer.new()
	panels.add_theme_constant_override("separation", 18)
	panels.size_flags_vertical = SIZE_EXPAND_FILL
	page.add_child(panels)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.93
	panels.add_child(left)
	left.add_child(UITheme.eyebrow("Scenario setup"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 7)
	left.add_child(grid)
	grid.add_child(_label("Mission name"))
	_title = LineEdit.new()
	_title.accessibility_name = "Mission name"
	_title.tooltip_text = "Leave blank to use the objective, year and seed."
	_title.clear_button_enabled = true
	_title.max_length = 96
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	grid.add_child(_title)
	_choice(grid, "Objective", "goal", Plans.GOALS)
	_choice(grid, "Your fleet", "blue", Plans.GROUPS)
	_choice(grid, "Opponent", "red", Plans.GROUPS)
	_choice(grid, "Period", "year", ["2027", "1990"])
	_choice(grid, "Region", "region", REGIONS)
	_choice(grid, "Weather", "weather", Plans.WEATHER)
	_choice(grid, "Start time", "hour", Plans.HOURS)
	_window = _number(grid, "Time limit", 15, 120, 45)
	_window.suffix = "min"
	_window.tooltip_text = "Applies to Breakthrough and Hold out"
	grid.add_child(_label("Seed"))
	var dice := HBoxContainer.new()
	grid.add_child(dice)
	_roll = _number(dice, "", 1, 999999, 31)
	_button(dice, "REROLL", func() -> void: _roll.value = RandomNumberGenerator.new().randi_range(1, 999999))
	_coasts = CheckBox.new()
	_coasts.text = "Use the region’s coastline"
	_coasts.toggled.connect(_schedule)
	left.add_child(_coasts)
	_problem = _label("")
	_problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_problem.add_theme_color_override("font_color", Desk.WARNING)
	left.add_child(_problem)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	panels.add_child(right)
	_name = UITheme.eyebrow("", true)
	right.add_child(_name)
	_preview = ScenarioPreview.new()
	_preview.author_view = true
	_preview.size_flags_vertical = SIZE_EXPAND_FILL
	_preview.custom_minimum_size.y = 98
	right.add_child(_preview)
	var roster := HBoxContainer.new()
	right.add_child(roster)
	for side: String in ["BLUE", "RED"]:
		var box := VBoxContainer.new()
		box.size_flags_horizontal = SIZE_EXPAND_FILL
		roster.add_child(box)
		var portrait := PlatformPortrait.new()
		portrait.show_captions = false
		portrait.framed = true
		portrait.custom_minimum_size.y = 81
		box.add_child(portrait)
		_portraits[side] = portrait
		var caption := UITheme.eyebrow("", true)
		caption.add_theme_color_override("font_color", Desk.CYAN if side == "BLUE" else Desk.WARNING)
		box.add_child(caption)
		_forces[side] = caption
	_description = _label("")
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.custom_minimum_size.y = 65
	right.add_child(_description)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	page.add_child(actions)
	var hint := _label("Each save creates a new entry in My Missions.")
	hint.clip_text = true
	hint.size_flags_horizontal = SIZE_EXPAND_FILL
	actions.add_child(hint)
	_edit = _button(actions, "EDIT DRAFT", _choose.bind(false))
	_play = _button(actions, "SAVE & PLAY", _choose.bind(true))
	_play.theme_type_variation = "PrimaryButton"
	Desk.primary(_play)


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label


func _button(row: Control, text: String, action: Callable) -> Button:
	var key := Button.new()
	key.text = text
	key.pressed.connect(action)
	row.add_child(key)
	return key


func _choice(parent: Control, label: String, key: String, options: Array) -> void:
	parent.add_child(_label(label))
	var pick := OptionButton.new()
	pick.accessibility_name = label
	pick.size_flags_horizontal = SIZE_EXPAND_FILL
	for text: String in options:
		pick.add_item(text)
	pick.item_selected.connect(_schedule)
	parent.add_child(pick)
	_controls[key] = pick


func _number(parent: Control, label: String, minimum: int, maximum: int, start: int) -> SpinBox:
	if not label.is_empty():
		parent.add_child(_label(label))
	var field := SpinBox.new()
	field.accessibility_name = label if label != "" else "Seed"
	field.size_flags_horizontal = SIZE_EXPAND_FILL
	field.min_value = minimum
	field.max_value = maximum
	field.value = start
	field.value_changed.connect(_schedule)
	parent.add_child(field)
	return field


func open() -> void:
	_title.clear()
	show()
	_generate()
	_controls.goal.call_deferred("grab_focus")


func _schedule(_value: Variant) -> void:
	if not _dirty:
		_dirty = true
		_generate.call_deferred()


func _generate() -> void:
	_dirty = false
	var settings := {"seed": int(_roll.value), "minutes": int(_window.value), "coasts": _coasts.button_pressed}
	for key in _controls:
		settings[key] = _controls[key].selected
	settings.year = 1990 if settings.year == 1 else 2027
	_window.editable = settings.goal in [Plans.Goal.PASSAGE, Plans.Goal.ENDURANCE]
	var passage: bool = settings.goal == Plans.Goal.PASSAGE
	if passage != (_window.min_value == Plans.PASSAGE_MIN):
		_window.set_block_signals(true)
		if passage:
			_survival_minutes = settings.minutes
			_window.max_value = Plans.PASSAGE_MAX
			_window.min_value = Plans.PASSAGE_MIN
			_window.value = _passage_minutes
		else:
			_passage_minutes = settings.minutes
			_window.min_value = 15
			_window.max_value = 120
			_window.value = _survival_minutes
		_window.set_block_signals(false)
		settings.minutes = int(_window.value)
	_window.tooltip_text = "Minutes to reach Passage, 80 nm away" if passage else "Hold out starts on the first hostile surface fix"
	_draft = Plans.build(settings)
	var issue := "No clear passage here. Change the region or use open water." if _draft.is_empty() else ScenarioWorkshop.validate(_draft)
	_problem.text = issue
	_edit.disabled = issue != ""
	_play.disabled = _edit.disabled
	var preview := _draft.duplicate()
	if not _draft.is_empty():
		var bounds := Rect2()
		for unit: Dictionary in _draft.units:
			bounds = bounds.expand(Vector2(unit.position_nm[0], unit.position_nm[1]))
		for task: Dictionary in _draft.objectives.victory:
			if task.has("center_nm"):
				bounds = bounds.expand(Vector2(task.center_nm[0], task.center_nm[1]))
		var framing: Dictionary = _draft.map.duplicate()
		framing["extent_nm"] = maxf(20.0, maxf(bounds.size.x * 0.82, bounds.size.y * 1.25))
		framing["center_nm"] = [bounds.get_center().x, bounds.get_center().y]
		preview["map"] = framing
	_preview.set_scenario(preview)
	_title.placeholder_text = _draft.get("name", "")
	_name.text = "Chart preview" if not _draft.is_empty() else "No passage"
	_description.text = _draft.get("commander_intent", "")
	for side: String in ["BLUE", "RED"]:
		var ships := 0
		var subs := 0
		var air := 0
		var leader: PlatformSpec
		for u: Dictionary in _draft.get("units", []):
			if u.faction != side:
				continue
			var spec := DataDB.platform(u.platform)
			if leader == null:
				leader = spec
			ships += int(spec.domain == "surface")
			subs += int(spec.domain == "subsurface")
			for squadron: Dictionary in u.get("air_wing", []):
				air += int(squadron.count)
		_portraits[side].spec_override = leader
		_forces[side].text = "%s   %d SURF   %d SUB   %d AIR" % [side, ships, subs, air]
		_forces[side].tooltip_text = _forces[side].text


func _choose(play: bool) -> void:
	_roll.apply()
	_window.apply()
	if _dirty:
		_generate()
	if not _edit.disabled and not _draft.is_empty():
		var document := _draft.duplicate(true)
		var title := _title.text.strip_edges()
		if not title.is_empty():
			document["name"] = title
		chosen.emit(document, play)

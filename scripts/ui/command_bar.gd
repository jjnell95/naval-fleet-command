class_name CommandBar
extends PanelContainer
## Small, persistent command keys between the chart and the three lower panes. Every key routes
## through Main's existing actions; this control owns no simulation or hidden contact state.

signal action_requested(id: String)

var map: TacticalMap
var display: DataDisplay
var pause_timer: PauseTimer
var restore_panes: Button
var watch_clock: Button
var buttons: Dictionary = {}
var groups: SelectionGroups
## The gameplay preset on the chip ("NORMAL", "CLASSIC 4×", "CUSTOM 10×") and its options, one per
## line, for the tooltip. Main sets both whenever the options change.
var options_label := "NORMAL"
var options_tooltip := ""
var _hint: Label
var _refresh := 0.0
var _group_pointer := Vector2.INF
var _group_target := TacticalMap.CourseTarget.NONE
var _selection_dirty := false
var _group_append := false
var _icons := false
var _pause_state := -1
var _last_unread := -1
const ICON_THRESHOLD := 1200.0
# Keep a complete distance, true bearing and Esc key beside the quick keys.
const PROMPT_WIDTH := 207

const KEYS := [
	["missions", "Mission", "Operations desk [M]"],
	["chart_menu", "Chart ▾", "Alt-click to pick from a group or overlapping symbols. See H for zoom controls."],
	["orders_menu", "Orders ▾", "Route, patrol, return to station and platform settings. Status boards [A]"],
	["sailing", "Sail", "Sailing Orders [O] · Ship routes, arrival times and mission stations"],
	["weapon_control", "Attack", "Weapon, salvo and target-quality control [Shift+E]"],
	["open_defence", "Defence", "Countermeasures, evasion, interceptor policy and inbound weapon tracking"],
	["air_operations", "Air  F3", "Launch, task and recover aircraft. Shift+F3 opens the flight schedule."],
	["groups_menu", "Groups ▾", "Save, recall or clear selection groups. The first platform leads."],
]


func _ready() -> void:
	custom_minimum_size.y = 30.0
	var face := UITheme.bevel(Color("84909f"), false, 0.0)
	face.face_top = Color("d6dfeb")
	face.content_margin_left = 4.0
	face.content_margin_right = 4.0
	face.content_margin_top = 2.0
	face.content_margin_bottom = 2.0
	add_theme_stylebox_override("panel", face)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	add_child(row)
	for key: Array in KEYS:
		var button := Button.new()
		button.text = key[1]
		button.tooltip_text = key[2]
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 14)
		var id: String = key[0]
		button.pressed.connect(func() -> void: action_requested.emit(id))
		row.add_child(button)
		buttons[id] = button
	# Keep optional keys out of the strip's minimum width. When the canvas
	# shrinks, the previous row of nine must not hold the whole layout open.
	var centre := Control.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.clip_contents = true
	row.add_child(centre)
	var inner := HBoxContainer.new()
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.add_theme_constant_override("separation", 3)
	centre.add_child(inner)
	groups = SelectionGroups.new()
	inner.add_child(groups)
	centre.resized.connect(func() -> void: groups.fit(floori(centre.size.x) - PROMPT_WIDTH))
	_hint = Label.new()
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.clip_text = true
	_hint.mouse_filter = Control.MOUSE_FILTER_STOP
	_hint.add_theme_font_size_override("font_size", 13)
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var well := UITheme.bevel(Color("132439"), true, 0.0, Color("55657b"))
	well.face_top = Color("0a1729")
	well.content_margin_left = 8.0
	well.content_margin_right = 6.0
	_hint.add_theme_stylebox_override("normal", well)
	_hint.add_theme_color_override("font_color", Color("d3ecff"))
	_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	inner.add_child(_hint)
	_hint.resized.connect(_update_hint)
	if map != null:
		map.interaction_mode_changed.connect(func(_moving: bool) -> void: _update_hint())
		map.tool_step_changed.connect(_update_hint)
		map.selection_changed.connect(_selection_changed)
		map.track_selected.connect(_selection_changed)
	# The expanded chart covers the data display. Keep a clock and its message lamp
	# by the speed controls, and a single click back to the player's split.
	restore_panes = _extra_key(row, "Panes", "Restore the lower panes [Shift+G]", "chart_full")
	watch_clock = _extra_key(row, "", "Watch time. Click for messages.", "message_lamp")
	watch_clock.custom_minimum_size.x = 104
	# The active preset, always in view: the rules this watch is being played under.
	var chip := Button.new()
	# Sized to its words (at most "CUSTOM 60×"), never clipped: the hint beside it gives way instead.
	chip.custom_minimum_size.x = 96.0
	chip.focus_mode = Control.FOCUS_NONE
	chip.add_theme_font_size_override("font_size", 13)
	chip.pressed.connect(func() -> void: action_requested.emit("options_menu"))
	row.add_child(chip)
	buttons["options_menu"] = chip
	var speed := Button.new()
	speed.custom_minimum_size.x = 62.0
	speed.focus_mode = Control.FOCUS_NONE
	speed.add_theme_font_size_override("font_size", 14)
	speed.tooltip_text = "Choose time acceleration or set a pause timer. Combat returns the watch to 1×."
	speed.pressed.connect(func() -> void: action_requested.emit("time_menu"))
	row.add_child(speed)
	buttons["time_menu"] = speed
	var pause := Button.new()
	pause.custom_minimum_size.x = 130.0
	# Most key glyphs inherit the navy ink. The watch lamp supplies its
	# own amber and green, including when the pointer is over it.
	for state: String in ["normal", "hover", "focus", "pressed", "hover_pressed"]:
		pause.add_theme_color_override("icon_" + state + "_color", Color.WHITE)
	pause.focus_mode = Control.FOCUS_NONE
	pause.add_theme_font_size_override("font_size", 14)
	pause.pressed.connect(func() -> void: action_requested.emit("toggle_pause"))
	row.add_child(pause)
	buttons["toggle_pause"] = pause
	var metal := UITheme.bevel(Color("abb9c8"), false, 0.0, Color("536379"))
	metal.face_top = Color("e2e8ee")
	metal.content_margin_left = 7
	metal.content_margin_right = 7
	metal.content_margin_top = 3
	metal.content_margin_bottom = 3
	for button: Button in buttons.values() + [restore_panes, watch_clock]:
		button.add_theme_stylebox_override("normal", metal)
	resized.connect(_fit_icons)
	_fit_icons()
	refresh()


func _extra_key(row: HBoxContainer, label: String, tip: String, id: String) -> Button:
	var key := Button.new()
	key.text = label
	key.tooltip_text = tip
	key.focus_mode = Control.FOCUS_NONE
	key.add_theme_font_size_override("font_size", 13)
	key.pressed.connect(func() -> void: action_requested.emit(id))
	key.hide()
	row.add_child(key)
	return key


func set_expanded(expanded: bool) -> void:
	restore_panes.visible = expanded
	watch_clock.visible = expanded
	_fit_icons()
	refresh()


## Keep every command in place on small displays and at higher UI scales.
## The width threshold is independent of the hint and the current selection.
func _fit_icons() -> void:
	var wide := size.x >= ICON_THRESHOLD + (172.0 if restore_panes.visible else 0.0)
	if _icons == wide:
		return
	_icons = wide
	for key: Array in KEYS:
		buttons[key[0]].icon = UITheme.command_icon(key[0]) if _icons else null


func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_process_frame(delta)
	Debug.time_add("ui/command_bar", Time.get_ticks_usec() - t0)


func _process_frame(delta: float) -> void:
	_refresh += delta
	if _selection_dirty or _refresh >= 0.15:
		_refresh = 0.0
		refresh()
	elif map != null and map.selected.size() > 1 and map.interaction_mode == TacticalMap.InteractionMode.SELECT:
		_group_hint(true)


## Coalesce chart selection and contact signals from one click.
func _selection_changed(_value: Variant) -> void:
	_selection_dirty = true


func refresh() -> void:
	if map == null or buttons.is_empty():
		return
	_selection_dirty = false
	if watch_clock.visible:
		var unread := display.unread_alerts if display != null else 0
		watch_clock.text = ("● " if unread else "") + DataDisplay.clock_text()
		if unread != _last_unread:
			_last_unread = unread
			watch_clock.tooltip_text = "%d unread alerts. Click for messages." % unread if unread else "Watch time. Click for messages."
			watch_clock.add_theme_color_override("font_color", UITheme.FACE_INK_ALERT if unread else UITheme.INK)
	buttons["weapon_control"].disabled = map.selected.is_empty()
	# The asked rate, with what is delivered beside it while the battle cannot keep up.
	buttons["time_menu"].text = "%s ▾" % SimClock.rate_text("×")
	var speed_tip := "Choose time acceleration or set a pause timer. Combat returns the watch to 1×."
	if SimClock.rate_short():
		speed_tip += "\nRequested %s. Running at %s under the current load." % [SimClock.speed_text(SimClock.multiplier()), SimClock.achieved_text()]
	buttons["time_menu"].tooltip_text = speed_tip + "  [%s]" % KeyCommands.scale_keys()
	buttons["toggle_pause"].tooltip_text = "Pause / resume [%s]. Orders can be issued while paused." % KeyCommands.pause_key()
	buttons["options_menu"].text = options_label
	buttons["options_menu"].tooltip_text = "Gameplay options: choose Normal, Classic or single options.\n" + options_tooltip
	buttons["open_defence"].disabled = map.selected.is_empty()
	if int(SimClock.paused) != _pause_state:
		_pause_state = int(SimClock.paused)
		buttons["toggle_pause"].icon = UITheme.watch_light(SimClock.paused)
	var caption := "RESUME  ▷" if SimClock.paused else "PAUSE  %s" % SimClock.rate_text("×")
	buttons["toggle_pause"].text = pause_timer.pause_caption(caption) if pause_timer != null else caption
	_update_hint()


## A prompt shares space with saved groups and, on the expanded chart, the
## clock. Measure the actual text well after the containers have laid it out.
func _update_hint() -> void:
	if map == null:
		return
	match map.interaction_mode:
		TacticalMap.InteractionMode.RULER:
			var ruler := map.ruler
			_prompt(ruler.hint(false, true), [ruler.hint(), ruler.hint(true)],
				"Drag or click twice. Long ticks match the scale bar. Backspace removes a point. Click to start over. Right-click or Esc exits.")
		TacticalMap.InteractionMode.PICK:
			var prompt := map._pick_prompt
			var label := map._pick_label
			if not prompt.contains("Esc"):
				prompt += "   •   Right-click or Esc cancels"
			_prompt(prompt, [map._pick_prompt + " [Esc]", label + " [Esc]"])
		TacticalMap.InteractionMode.PATROL:
			var next := "Opposite corner" if map._patrol_started else "First corner"
			if map._patrol_clearing:
				_prompt("Clear mines   •   %s   •   Esc cancels" % next, ["Clear mines   •   " + next + " [Esc]", next + " [Esc]"])
				return
			_prompt("Patrol   •   %s   •   Allow turning room   •   Esc cancels" % next,
				["Patrol   •   " + next + " [Esc]", next + " [Esc]", "Corner 2 [Esc]" if map._patrol_started else "Corner 1 [Esc]"])
		TacticalMap.InteractionMode.MOVE:
			_prompt("Route   •   Shift-click adds a leg   •   Click to finish   •   Esc exits",
				["Route   •   Shift adds a leg   •   Click to finish [Esc]", "Shift-click adds a leg [Esc]", "Route [Esc]"])
		_:
			_selection_hint()


func _selection_hint() -> void:
	var count := map.selected.size()
	if count == 0:
		_prompt("Click a platform to select it   •   Right-click for options   •   H for keys",
			["Click a platform   •   H for keys", "Click to select  •  H for keys", "H for keys"])
	elif count > 1:
		_group_hint(false)
	else:
		var u: Unit = map.selected[0]
		var number := map.track_number_text(u)
		var report := map.inspection_track()
		if report != null:
			var target := map.track_number_text(report)
			_prompt("%s → TRACK %s" % [u.callsign, target], ["%s → TRACK %s" % [number, target], "%s → %s" % [number, target]])
		else:
			var order := DataDisplay.orders_text(u)
			_prompt("%s  |  %s" % [u.callsign, order], ["%s  |  %s" % [number, order], order, "%s  |  %s…" % [number, order.get_slice(" ", 0)], number])


## Respond to motion by the next frame. Moving between two points on open
## water need not recheck every selected platform. A regular refresh always
## rebuilds the tally so a change in flight state or orders is picked up.
func _group_hint(motion_only: bool) -> void:
	var point := map._mouse if map._mouse_inside else Vector2.INF
	var append := Input.is_key_pressed(KEY_SHIFT)
	var count := map.selected.size()
	var same_action := motion_only and append == _group_append
	if same_action and point == _group_pointer:
		return
	_group_pointer = point
	var target := map.course_target_at_pointer()
	if same_action and target == _group_target:
		return
	_group_target = target
	_group_append = append
	var course := map.group_course_at_pointer(target)
	if course != null:
		_course_hint(course, append)
		return
	_prompt("%d selected   •   Right-click a selected platform for orders" % count,
		["%d selected   •   Right-click for orders" % count, "%d   •   Right-click for orders" % count, "%d  •  Right-click orders" % count, "%d selected  •  Orders" % count])


func _course_hint(course: CoursePreview, append: bool) -> void:
	var notes := course.notes()
	if notes.is_empty() and course.accepted == course.total:
		var action := "order another leg" if append else "order a course"
		var count := course.total
		_prompt("%d selected   •   Right-click to %s   •   Shift adds a leg" % [count, action],
			["%d selected   •   Right-click to %s" % [count, action], "%d   •   Right-click orders" % count])
		return
	var summary := course.title(append)
	var brief := summary
	if course.accepted > 0:
		summary = "Right-click  ·  " + summary
		brief = "%s %d/%d" % ["Add leg" if append else "Course", course.accepted, course.total]
	if not notes.is_empty():
		summary += "  ·  " + "  ·  ".join(notes)
		_prompt(summary, [brief + "  ·  " + notes[0], brief], "Sea routes are checked when you give the order.")
	else:
		_prompt(summary, ["No course here"])


func _prompt(full: String, shorter: Array, detail := "") -> void:
	var hint := full
	var font := _hint.get_theme_font("font")
	var font_size := _hint.get_theme_font_size("font_size")
	var space := _hint.size.x - _hint.get_theme_stylebox("normal").get_minimum_size().x
	for candidate: String in shorter:
		if font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= space:
			break
		hint = candidate
	_hint.text = hint
	_hint.tooltip_text = full if detail.is_empty() else full + "\n" + detail
	_hint.accessibility_name = full


## The basic chart tools are available even with a shooter selected, without knowing a key.
static func chart_items(chart: TacticalMap, expanded := false, views: ChartViews = null) -> Array:
	var items := [
		CdsMenus.item("Restore panes  [Shift+G]" if expanded else "Expand chart  [Shift+G]", {"kind": "palette", "id": "chart_full"}, false, "Keep the command strip visible while the chart fills the desk."),
		CdsMenus.sep(),
		CdsMenus.item("Graphic ship & aircraft symbols", {"kind": "symbols", "mode": TacticalMap.SymbolMode.MEDIUM}, false, "Recognized platforms use their plan-view silhouettes; uncertain contacts retain their reported symbols.", 1 if chart.symbol_mode != TacticalMap.SymbolMode.NTDS else 0),
		CdsMenus.item("Classic tactical symbols", {"kind": "symbols", "mode": TacticalMap.SymbolMode.NTDS}, false, "", 1 if chart.symbol_mode == TacticalMap.SymbolMode.NTDS else 0),
		CdsMenus.item("Platform names & contact labels", {"kind": "layer", "name": "tags"}, false, "Contact names show only what your sensors have established.", 1 if chart.show_tags else 0),
		CdsMenus.item("Explain symbols", {"kind": "layer", "name": "key"}, false, "", 1 if chart.show_key else 0),
		CdsMenus.sep(),
		CdsMenus.item("Sensor coverage shading", {"kind": "layer", "name": "coverage"}, false, "Light the chart where your radars and sonars reach; dark beyond them.", 1 if chart.show_coverage else 0),
		CdsMenus.item("Sensor ranges", {"kind": "layer", "name": "sensors"}, false, "", 1 if chart.show_rings else 0),
		CdsMenus.item("Weapon ranges", {"kind": "layer", "name": "weapon_ranges"}, false, "", 1 if chart.show_weapon_ranges else 0),
		CdsMenus.item("Movement trails", {"kind": "layer", "name": "trails"}, false, "", 1 if chart.show_trails else 0),
		CdsMenus.submenu("Filters", CdsMenus.filter_items(filter_state(chart)), false, "Which contacts and chart aids are drawn."),
		CdsMenus.sep(),
		CdsMenus.item("Zoom in", {"kind": "palette", "id": "chart_zoom_in"}),
		CdsMenus.item("Zoom out", {"kind": "palette", "id": "chart_zoom_out"}),
		CdsMenus.item("Previous chart view", {"kind": "palette", "id": "previous_chart_view"}, not chart.can_revisit_chart_view(), "Return to the previous chart position and scale with the left bracket key."),
		CdsMenus.item("Next chart view", {"kind": "palette", "id": "next_chart_view"}, not chart.can_revisit_chart_view(true), "Return to the next chart position and scale with the right bracket key."),
		CdsMenus.item("Frame selected platforms & target", {"kind": "palette", "id": "focus_selection"}),
		CdsMenus.item("Find my fleet", {"kind": "palette", "id": "fit_fleet"}),
		CdsMenus.item("Whole theatre", {"kind": "palette", "id": "fit_theatre"}),
		CdsMenus.item("Measure distance and bearing  [Shift+B]", {"kind": "palette", "id": "chart_ruler"}, false, "Drag or click two points. Shift-click to extend. Backspace removes a point. Esc exits.", 1 if chart.interaction_mode == TacticalMap.InteractionMode.RULER else 0),
		CdsMenus.item("Place or edit chart mark  [Insert]", {"kind": "palette", "id": "chart_mark"}),
		CdsMenus.sep(),
		CdsMenus.item("Next priority contact  [N]", {"kind": "palette", "id": "next_contact"}),
	]
	if views != null:
		items.insert(1, CdsMenus.submenu("Saved views", views.menu_items(chart), false, "Name and revisit fixed chart areas in this engagement."))
	return items


## Which of the chart's filters are showing, for their check marks.
static func filter_state(chart: TacticalMap) -> Dictionary:
	var state := {}
	for row: Array in CdsMenus.FILTERS:
		if not row.is_empty():
			state[row[0]] = chart.has_layer(row[0])
	return state


## The time ladder in use, so a 4× ceiling offers 1×, 2× and 4× and nothing faster.
static func time_items() -> Array:
	var items: Array = []
	var ladder := SimClock.speeds()
	for i in ladder.size():
		var note := "  Real time" if i == 0 else ("  Ceiling" if i == ladder.size() - 1 and ladder.size() < SimClock.SPEEDS.size() else "")
		var shortcut := "" if KeyCommands.classic else "  [%d]" % (i + 1)
		items.append(CdsMenus.item("%s%s%s" % [SimClock.speed_text(ladder[i]), note, shortcut],
			{"kind": "palette", "id": "speed_%d" % i}, false, "Choosing a speed leaves a paused watch paused.", 1 if SimClock.speed_index == i else 0))
	return items

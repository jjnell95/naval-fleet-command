class_name KeyCommands
extends Control
## H: every keyboard command on one grey board over the chart, the way the old games listed them.
## The game pauses while it is up. Esc or a click puts it away. The table is also the one place
## the command screen's bindings are written down, so the board cannot drift from the code in
## Main that it describes without a test noticing (tests/test_cds.gd).

signal closed

## [section, [[keys, what it does], ...]]. The number-key row of TIME is written from the time
## ladder in use when the board opens (commands()), so a 4x ceiling is what the board says.
const COMMANDS := [
	["TIME", [
		["Space", "Pause or resume"],
		["1 - 6", "Time scale 1x, 2x, 5x, 10x, 30x, 60x"],
		["Shift+T", "Set or clear a pause timer in game time"],
	]],
	["CHART", [
		["Shift+F", "Find friendly unit by name, class or #number"],
		["Left-click", "Hook or drag a box · Shift adds · Ctrl-click lists overlaps"],
		["Right-click", "Water: transit there. Own platform: orders. Hostile: attack. Unknown: investigate. Inbound weapon: intercept"],
		["Shift+right-click", "Contact menu: weapons, salvos, investigate, cancel fire"],
		["Alt-click", "Choose a ship from a group or pick an overlapping symbol"],
		["Right-drag, arrows", "Pan"],
		["Wheel, + / -", "Zoom · Ctrl-drag to zoom into a box"],
		["Home / C / F", "Fit force / centre / follow"],
		["[ / ]", "Previous / next chart view"],
		["Shift+Z / Z", "Save a named chart view / recall the next one"],
		["Insert", "Click to label a chart position or edit a mark"],
		["W", "Plot a route · Shift adds legs · Drag a waypoint to move it"],
		["Shift+W", "Patrol area: click two opposite corners"],
		["S", "Return to station after a task or refuelling"],
		["N / Shift+N", "Next / previous priority contact"],
		[". / ,", "Next / previous own platform"],
		["B", "Range circle from the hooked platform"],
		["Shift+B", "Ruler · Shift-click adds a leg · Backspace undoes"],
		["Tab", "NTDS or graphic symbols"],
		["Shift+V / K / I", "Velocity leaders / track numbers / tags"],
		["F2 / F4 / F5 / F6", "Symbol key / sensor rings / trails / relief"],
		["Shift+F4", "Sensor coverage shading (dark beyond your sensors)"],
		["L", "Hooked aircraft return to deck"],
		["Ctrl+L / S / W", "Lat-long readout / scale / radar coverage"],
	]],
	["3D VIEW", [
		["G / Shift+G", "Swap views / expand chart or restore panes"],
		["F10", "3D view full screen"],
		["Shift+H", "Hide or show the controls in full-screen 3D"],
		["T", "Cycle cameras"],
		["F9 / F11 / F12 / F8", "Tether / fly-by / action / detached"],
	]],
	["COMMAND", [
		["J", "Fleet Operations: task groups and fleet orders"],
		["O", "Sailing Orders, ship routes and mission stations"],
		["D / V", "Radar countermeasures / evasive maneuver"],
		["X", "Engage inbound weapons with interceptors (manual missile defence)"],
		["Ctrl+1..9 / Alt+1..9", "Save / recall a fleet selection group"],
		["Shift+E / Shift+R", "Weapon control / weapon ranges by role"],
		["R / P / E", "Radar / active sonar / emission control"],
		["A", "Status boards: orders, task group, track file, comms"],
		["F3 / Shift+F3", "Air operations / flight schedule"],
		["F1", "Briefing or final report and chart replay"],
		["F7", "Reference for the selected platform or inspected contact"],
		["Ctrl+K", "Actions"],
		["M / Ctrl+E", "Missions / scenario editor"],
		["Ctrl+F10", "Restart the mission (asks first)"],
		["Ctrl+Shift+S / L", "Quicksave / quickload"],
		["Ctrl+Shift+O", "Saved engagements and autosaves"],
		["Ctrl+M", "Sound on or off"],
		["H", "This board"],
	]],
]

## The board keeps this far in from the window's edges, and a description never runs wider than
## this, so on a wide screen the rows stay short enough to read across.
const SCREEN_MARGIN := 48.0
const HEADER_GAP := 8
const COLUMN_GAP := 28.0
const KEY_GAP := 16.0
const MAX_DESCRIPTION := 560.0

var _panel: PanelContainer
var _header: HBoxContainer
var _paging: Label
var _scroll: ScrollContainer
var _columns: HBoxContainer
var _left: VBoxContainer
var _right: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.15)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	_panel.theme_type_variation = "JfcDialog"
	_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	center.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", HEADER_GAP)
	_panel.add_child(box)
	_header = UITheme.dialog_header("Key commands", close, "Esc or click")
	box.add_child(_header)
	_paging = Label.new()
	_paging.text = "Page Up / Page Down"
	_header.add_child(_paging)
	_header.move_child(_paging, 1)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(_scroll)
	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override("separation", int(COLUMN_GAP))
	_scroll.add_child(_columns)
	_columns.minimum_size_changed.connect(_fit_height)
	_left = VBoxContainer.new()
	_right = VBoxContainer.new()
	_columns.add_child(_left)
	_columns.add_child(_right)
	_fill()
	get_viewport().size_changed.connect(func() -> void:
		if visible:
			_fill())


func _fill() -> void:
	for column: VBoxContainer in [_left, _right]:
		for child in column.get_children():
			column.remove_child(child)
			child.queue_free()
	var sections := commands()
	for i in sections.size():
		# Put time above chart. The Classic command list needs the extra room.
		_add_section(_left if i < 2 else _right, sections[i])
	_fit_height()


## Keep the header and close button in place even when the descriptions wrap
## across several lines. Recompute once the labels know their final widths.
func _fit_height() -> void:
	var frame := _panel.get_theme_stylebox("panel").get_minimum_size().y
	var header := _header.get_combined_minimum_size().y + HEADER_GAP
	var room := maxf(1.0, get_viewport_rect().size.y - frame - header - 24.0)
	var needed := _columns.get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = minf(room, needed)
	_paging.visible = needed > room


## The Classic key layout's rows: [keys, what it does, the default row it takes the place of, or
## "" to add it]. A default row whose key the layout takes for something else and gives no other
## key is listed in CLASSIC_DROPPED; the number row's time scales give way to the groups.
const CLASSIC_ROWS := [
	["Left-click", "Hook or drag a box · Shift adds · Click a stack to choose", "Left-click"],
	["P", "Pause or resume", "Space"],
	["T", "Next time scale", ""],
	["Space", "Hook the platform heard last on the radio", ""],
	["Tab", "Hook the next own platform", "Tab"],
	["Ctrl+click / Ctrl+right-click", "Zoom the chart in / out on the point", "B"],
	["B / L", "Hooked aircraft return to base", "L"],
	["E", "Engage cursor: click a contact for the hooked platforms to attack", ""],
	["R / Shift+C", "Radar / emission control", "R / P / E"],
	["1..9", "Recall a fleet selection group (Ctrl+1..9 saves one)", "Ctrl+1..9 / Alt+1..9"],
	["Shift+1 / 2 / 3", "Speed: a third, two thirds or all of each platform's top speed", ""],
	["Shift+7 / 8 / 9", "Aircraft low / cruise / high; boats periscope / patrol / deep", ""],
]
const CLASSIC_DROPPED := ["T"]

## Set by Main: the board lists the Classic key layout while it is in use.
static var classic := false


static func pause_key() -> String:
	return "P" if classic else "Space"


static func scale_keys() -> String:
	if classic:
		return "T"
	var steps := SimClock.speeds().size()
	return "1-%d" % steps if steps > 1 else "1"


## The board's rows with the number keys written for the time ladder in use, in the key layout
## in use.
static func commands() -> Array:
	var out: Array = COMMANDS.duplicate(true)
	var time_rows: Array = out[0][1]
	time_rows[1] = time_row(SimClock.speeds())
	if classic:
		out = _classic_layout(out)
	return out


static func _classic_layout(sections: Array) -> Array:
	var added: Array = []
	(sections[0][1] as Array).remove_at(1)
	for section: Array in sections:
		var rows: Array = section[1]
		for i in range(rows.size() - 1, -1, -1):
			if str(rows[i][0]) in CLASSIC_DROPPED and str(section[0]) == "3D VIEW":
				rows.remove_at(i)
	for entry: Array in CLASSIC_ROWS:
		var replaced := false
		for section: Array in sections:
			var rows: Array = section[1]
			for i in rows.size():
				if str(entry[2]) != "" and str(rows[i][0]) == str(entry[2]):
					rows[i] = [entry[0], entry[1]]
					replaced = true
					break
			if replaced:
				break
		if not replaced:
			added.append([entry[0], entry[1]])
	# The time step joins the TIME section; the rest head the commands, in the table's order.
	var commands_rows: Array = sections[sections.size() - 1][1]
	var at := 0
	for row: Array in added:
		if str(row[0]) == "T":
			(sections[0][1] as Array).append(row)
		else:
			commands_rows.insert(at, row)
			at += 1
	sections[0][0] = "TIME  (CLASSIC KEYS)"
	return sections


## "1 - 3", "Time scale 1x, 2x, 4x (the ceiling)" for a short ladder; the Normal ladder as before.
static func time_row(ladder: Array) -> Array:
	var scales := PackedStringArray()
	for v in ladder:
		scales.append("%dx" % int(v))
	var text := "Time scale " + ", ".join(scales)
	if ladder.size() < SimClock.SPEEDS.size():
		text += " (the ceiling)"
	return ["1 - %d" % ladder.size() if ladder.size() > 1 else "1", text]


func _add_section(parent: VBoxContainer, section: Array) -> void:
	var head := Label.new()
	head.text = str(section[0])
	head.theme_type_variation = "HeaderLabel"
	parent.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 2)
	parent.add_child(grid)
	var described: Array[Label] = []
	var key_width := 0.0
	for row: Array in section[1]:
		var keys := Label.new()
		keys.text = str(row[0])
		keys.theme_type_variation = "ValueLabel"
		keys.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		grid.add_child(keys)
		key_width = maxf(key_width, keys.get_theme_font("font").get_string_size(keys.text, HORIZONTAL_ALIGNMENT_LEFT, -1, keys.get_theme_font_size("font_size")).x)
		var what := Label.new()
		what.text = str(row[1])
		what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		grid.add_child(what)
		described.append(what)
	# Two columns side by side must fit the window: the descriptions wrap in what is left beside
	# their keys, so the board never runs off a small or scaled screen.
	var width := minf(MAX_DESCRIPTION, _column_width() - key_width - KEY_GAP)
	for what in described:
		what.custom_minimum_size.x = maxf(120.0, width)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	parent.add_child(gap)


## The width one of the two columns may take in the window as it is now.
func _column_width() -> float:
	var frame := 0.0
	if _panel != null:
		frame = _panel.get_theme_stylebox("panel").get_minimum_size().x
	return (get_viewport_rect().size.x - SCREEN_MARGIN - frame - COLUMN_GAP) / 2.0


func open() -> void:
	if _left != null:
		_fill()
		_scroll.scroll_vertical = 0
	show()
	grab_focus()


func close() -> void:
	if not visible:
		return
	hide()
	closed.emit()


func _gui_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and _scroll.get_v_scroll_bar().visible:
		var step := maxi(1, int(_scroll.size.y) - 44)
		match key.keycode:
			KEY_PAGEDOWN: _scroll.scroll_vertical += step
			KEY_PAGEUP: _scroll.scroll_vertical -= step
			KEY_HOME: _scroll.scroll_vertical = 0
			KEY_END: _scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)
			_: return
		accept_event()
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		close()
		accept_event()


## Every key (and only once) is listed somewhere on the board.
static func all_keys() -> PackedStringArray:
	var out := PackedStringArray()
	for section: Array in commands():
		for row: Array in section[1]:
			out.append(str(row[0]))
	return out


## Every row as "keys: what it does", for tests of the board's wording.
static func all_rows() -> PackedStringArray:
	var out := PackedStringArray()
	for section: Array in commands():
		for row: Array in section[1]:
			out.append("%s: %s" % [row[0], row[1]])
	return out

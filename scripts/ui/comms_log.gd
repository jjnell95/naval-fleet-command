class_name CommsLog
extends VBoxContainer
## The operator may hold a page of reports without stopping the simulation.
## The live log remains bounded, even when held for a whole mission.

signal caught_up
signal height_changed

var view := RichTextLabel.new()
var reports: Array[Dictionary] = []
var replay_available: Callable
var _snapshot: Array[Dictionary] = []
var _find := LineEdit.new()
var _alerts: Button
var _located: Button
var _hold: Button
var _expand: Button
var _latest: Button
var _count := Label.new()
var _queued := false
var _drawing := false
var _incoming := 0
var _missed := 0


func _ready() -> void:
	var bar := HBoxContainer.new()
	add_child(bar)
	_find.placeholder_text = "Find callsign or report"
	_find.accessibility_name = "Search recorded radio traffic"
	_find.size_flags_horizontal = SIZE_EXPAND_FILL
	_find.clear_button_enabled = true
	_find.text_changed.connect(func(_text: String) -> void: _draw_log())
	_find.text_submitted.connect(func(_text: String) -> void: _find.release_focus())
	bar.add_child(_find)
	_alerts = _switch(bar, "ALERTS", "Warnings and alerts only")
	_located = _switch(bar, "LOCATED", "Reports with a recorded position only")
	_alerts.toggled.connect(func(_on: bool) -> void: _draw_log())
	_located.toggled.connect(func(_on: bool) -> void: _draw_log())
	_count.custom_minimum_size.x = 79
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.add_theme_font_size_override("font_size", 12)
	bar.add_child(_count)
	_hold = _switch(bar, "HOLD LOG", "Hold these reports still while the clock and incoming traffic continue")
	_hold.custom_minimum_size.x = 191
	_hold.toggled.connect(func(on: bool) -> void:
		if on:
			_captions()
		else:
			_draw_log())
	_latest = _switch(bar, "LATEST", "Clear filters and return to the newest reports")
	_latest.toggle_mode = false
	_latest.custom_minimum_size.x = 126
	_latest.pressed.connect(catch_up)
	_expand = _switch(bar, "EXPAND", "Show more rows or leave more chart visible")
	_expand.toggled.connect(func(expanded: bool) -> void:
		_expand.text = "COMPACT" if expanded else "EXPAND"
		height_changed.emit())
	for button: Button in [_alerts, _located, _hold, _latest, _expand]:
		button.pressed.connect(_find.release_focus)
	view.name = "Comms"
	view.size_flags_vertical = SIZE_EXPAND_FILL
	view.bbcode_enabled = true
	view.scroll_following = false
	view.accessibility_name = "Radio reports, newest first"
	add_child(view)
	view.get_v_scroll_bar().value_changed.connect(_scrolled)


static func _switch(bar: HBoxContainer, title: String, hint: String) -> Button:
	var button := Button.new()
	button.focus_mode = FOCUS_NONE
	button.toggle_mode = true
	button.text = title
	button.tooltip_text = hint
	button.custom_minimum_size = Vector2(94, 28)
	bar.add_child(button)
	return button


## Old saves stored the formatted line alone. Only the known board ink
## denotes severity. Brackets in received text were already escaped.
static func restore(entry: Variant) -> Dictionary:
	var row: Dictionary
	if entry is String:
		row = {"line": entry}
	elif entry is Dictionary and entry.get("line") is String:
		row = entry.duplicate()
	else:
		return {}
	if not row.has("severity"):
		row.severity = "info"
		for code: String in StatusBoards.SEVERITY_COLORS:
			if row.line.contains("[color=%s]" % StatusBoards.SEVERITY_COLORS[code]):
				row.severity = code
				break
	return row


static func _plain(line: String) -> String:
	var text := line.replace("[b]", "").replace("[/b]", "").replace("[/color]", "")
	for ink: String in StatusBoards.SEVERITY_COLORS.values():
		text = text.replace("[color=%s]" % ink, "")
	return text.replace("[lb]", "[")


static func _located_report(row: Dictionary) -> bool:
	var position: Variant = row.get("position")
	return position is Vector2 and position.is_finite()


## A time of day alone is ambiguous on a long watch. Only a stamped
## report with a plot from the same engagement can open playback.
func can_replay(row: Dictionary) -> bool:
	var at: Variant = row.get("time_s")
	return at is float and replay_available.is_valid() and replay_available.call(at)


func _append_report(row: Dictionary) -> void:
	var line: String = row.line
	var end := line.find("[/b]")
	if line.begins_with("[b]") and end > 3 and can_replay(row):
		view.push_meta(row, RichTextLabel.META_UNDERLINE_ALWAYS, "Pause and review the chart as of this report")
		view.push_bold()
		view.add_text(line.substr(3, end - 3))
		view.pop()
		view.pop()
		line = line.substr(end + 4)
	view.append_text(line)


func _passes(row: Dictionary) -> bool:
	if _alerts.button_pressed and row.severity not in ["alert", "warn"]:
		return false
	if _located.button_pressed and not _located_report(row):
		return false
	var query := _find.text.strip_edges()
	return query.is_empty() or _plain(row.line).findn(query) >= 0


## Collapse a whole simulation frame's traffic into one redraw. A held
## page still knows how many reports arrived and whether it hid a warning.
func received(row: Dictionary) -> bool:
	var seen := not _hold.button_pressed and _passes(row)
	_incoming += 1
	if not seen and row.severity in ["alert", "warn"]:
		_missed += 1
	if not _queued:
		_queued = true
		_flush.call_deferred()
	return seen


## A report already on the page was rewritten: redraw it without counting another.
func amended() -> void:
	if not _queued:
		_queued = true
		_flush.call_deferred()


func _flush() -> void:
	if not _queued:
		return
	_queued = false
	if not is_visible_in_tree():
		return
	if _hold.button_pressed:
		_captions()
	else:
		_draw_log()


func _scrolled(value: float) -> void:
	if not _drawing and value > 0.5 and not _hold.button_pressed and is_visible_in_tree():
		_hold.button_pressed = true


static func _number(n: int) -> String:
	return str(n) if n < 1000 else "999+"


func _captions() -> void:
	if _hold.button_pressed:
		_hold.text = "RESUME LOG" + (" · %s NEW" % _number(_incoming) if _incoming > 0 else "")
		_hold.tooltip_text = "Return to live traffic with the current filters"
	else:
		_hold.text = "HOLD LOG"
		_hold.tooltip_text = "Hold these reports still while the clock and incoming traffic continue"
	_latest.text = "%s UNREAD" % _number(_missed) if _missed > 0 else "LATEST"
	if _missed > 0:
		_latest.add_theme_color_override("font_color", UITheme.INK_RED)
	else:
		_latest.remove_theme_color_override("font_color")


func expanded() -> bool:
	return _expand != null and _expand.button_pressed


func reset() -> void:
	_queued = false
	_snapshot.clear()
	_incoming = 0
	_missed = 0
	_find.text = ""
	_alerts.set_pressed_no_signal(false)
	_located.set_pressed_no_signal(false)
	_hold.set_pressed_no_signal(false)
	view.clear()
	_count.text = ""
	_captions()


func catch_up() -> void:
	reset()
	_draw_log(true)


func _draw_log(opened := false) -> void:
	_queued = false
	_drawing = true
	if not _hold.button_pressed:
		_snapshot.assign(reports)
		_incoming = 0
	view.clear()
	var shown := 0
	for row: Dictionary in _snapshot:
		if not _passes(row):
			continue
		if shown > 0:
			view.newline()
		if _located_report(row):
			view.push_meta(row.position, RichTextLabel.META_UNDERLINE_ALWAYS, "Center the chart on this report's recorded position")
			view.add_text("Locate")
			view.pop()
			view.add_text("   ")
		_append_report(row)
		shown += 1
	if shown == 0:
		view.add_text("No reports yet." if _snapshot.is_empty() else "No matching reports. Choose LATEST to clear filters.")
	_count.text = "%d / %d" % [shown, _snapshot.size()]
	view.get_v_scroll_bar().value = 0.0
	_drawing = false
	if (opened or _missed > 0) and not _hold.button_pressed and not _located.button_pressed and _find.text.strip_edges().is_empty():
		_missed = 0
		caught_up.emit()
	_captions()

class_name StatusBoards
extends PanelContainer
## The ASTABs: automated status boards over the chart, opened with A. They hold everything the
## command screen does not keep on display: the full orders board, the task group with its roster
## and event log, the track file with the air-defence board, and the comms history. The game keeps
## running while they are open; they are a window onto the watch, not a pause screen.
##
## The Track File renders when its tab is visible. Chart shortcuts and palette counts read its
## filtered reports directly while the boards are closed.

signal closed
## The comms history came on screen, by any route: the lamp, A, or a click on the COMMS tab.
signal comms_shown
signal report_located(position: Vector2)
signal report_review_requested(time_s: float, line: String, position: Vector2)

const BOARD_ORDERS := 0
const BOARD_TASK_GROUP := 1
const BOARD_TRACKS := 2
const BOARD_COMMS := 3
const BOARD_ASSESSMENT := 4
const TITLES := ["ORDERS", "TASK GROUP", "TRACK FILE", "COMMS", "ASSESSMENT"]
## How often the battle assessment is read again while it is on screen.
const ASSESSMENT_REFRESH_S := 1.0
const MAX_MESSAGES := 120
## Inks for grey chrome, each at least 4.5:1 on the lightest button face.
const SEVERITY_COLORS := {"alert": UITheme.HEX_FACE_INK_ALERT, "warn": UITheme.HEX_FACE_INK_WARN, "good": UITheme.HEX_FACE_INK_GOOD}
## The boards dock at the foot of the chart and stand only as tall as their content, so the plot
## above stays in view while orders are given. They never reach higher than this below the top.
const TOP_CLEARANCE := 18.0
const BOTTOM_CLEARANCE := 12.0
## The comms history has no natural height; it gets this much, or all there is.
const COMMS_HEIGHT := 320.0
const COMPACT_COMMS_HEIGHT := 134.0
## The track file asks for enough to list seven contacts, where the chart has it to give.
const TRACK_FILE_HEIGHT := 360.0

var _tabs: TabContainer
var _comms: RichTextLabel
var comms: CommsLog
var _messages: Array[Dictionary] = []
var _fit_queued := false
var _assessment: RichTextLabel
var _assessment_accum := 0.0
## Returns the running battle assessment: {"assessment": MissionManager.command_estimate(),
## "objectives": [MissionObjective], "kills": [String], "probable": [String], "losses": [String]}. Main supplies it.
var assessment_source: Callable


func _ready() -> void:
	theme_type_variation = "JfcDialog"
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var header := UITheme.dialog_header("Status boards", close_boards, "A / Esc")
	# The boards stand over a running chart: the button must not take the keys from it.
	(header.get_node("Close") as Button).focus_mode = Control.FOCUS_NONE
	box.add_child(header)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_tabs)
	_tabs.tab_changed.connect(func(_tab: int) -> void:
		_announce_comms()
		_queue_fit())
	visibility_changed.connect(_announce_comms)
	visibility_changed.connect(_queue_fit)
	comms = CommsLog.new()
	comms.name = "CommsPage"
	comms.reports = _messages
	comms.caught_up.connect(comms_shown.emit)
	comms.height_changed.connect(_queue_fit)
	_comms = comms.view
	_comms.meta_clicked.connect(func(link: Variant) -> void:
		if link is Vector2 and link.is_finite():
			report_located.emit(link)
		elif link is Dictionary and comms.can_replay(link):
			var point: Vector2 = link.position if CommsLog._located_report(link) else Vector2.INF
			report_review_requested.emit(link.time_s, CommsLog._plain(link.line), point))
	_assessment = RichTextLabel.new()
	_assessment.name = "Assessment"
	_assessment.bbcode_enabled = true
	_assessment.fit_content = true
	_assessment.scroll_active = false
	_assessment.selection_enabled = false
	_assessment.add_theme_constant_override("table_h_separation", 36)
	_assessment.minimum_size_changed.connect(_queue_fit)


## Moves a panel onto a board. Panels arrive from the scene in board order. Every page scrolls, so
## no board ever needs more height than the chart has; `fill` false keeps a panel at its own height
## at the top of the page (the orders panel was laid out as a one-row dock, and stretched it falls
## apart).
func host(panel: Control, board: int, fill := true) -> void:
	if panel.get_parent() != null:
		panel.get_parent().remove_child(panel)
	while _tabs.get_tab_count() < board:
		var spacer := Control.new()
		_tabs.add_child(spacer)
	var page := ScrollContainer.new()
	page.name = "%sPage" % panel.name
	page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.follow_focus = true
	page.add_child(panel)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL if fill else Control.SIZE_SHRINK_BEGIN
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.minimum_size_changed.connect(_queue_fit)
	_tabs.add_child(page)
	_tabs.set_tab_title(_tabs.get_tab_count() - 1, TITLES[board])


func _notification(what: int) -> void:
	if what == NOTIFICATION_PARENTED:
		var parent := get_parent() as Control
		if parent != null and not parent.resized.is_connected(_queue_fit):
			parent.resized.connect(_queue_fit)


func _queue_fit() -> void:
	if not _fit_queued:
		_fit_queued = true
		_fit.call_deferred()


## Stands the boards on the foot of the chart at the height the open board's content asks for,
## and no taller than the chart; a board with more than that scrolls.
func _fit() -> void:
	_fit_queued = false
	var parent := get_parent() as Control
	if parent == null or not visible:
		return
	anchor_top = 1.0
	anchor_bottom = 1.0
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_bottom = -BOTTOM_CLEARANCE
	var room := maxf(0.0, parent.size.y - TOP_CLEARANCE - BOTTOM_CLEARANCE)
	var wanted := get_combined_minimum_size().y + content_height()
	offset_top = offset_bottom - minf(wanted, room)


## The height the open board's content would take with nothing scrolled.
func content_height() -> float:
	var page := _tabs.get_current_tab_control()
	if page == comms:
		return COMMS_HEIGHT if comms.expanded() else COMPACT_COMMS_HEIGHT
	if page != null and page.name == "AssessmentPage":
		return _assessment.get_content_height() + 8.0
	if page is ScrollContainer and page.get_child_count() > 0:
		var panel := page.get_child(0) as Control
		# Let the roster and reports scroll independently inside the board.
		# Extra space shows more rows without moving the filter controls.
		if panel is UnitPanel:
			return maxf(400.0, panel.get_combined_minimum_size().y)
		if panel is ContactPanel:
			return maxf(TRACK_FILE_HEIGHT, panel.get_combined_minimum_size().y)
		return panel.get_combined_minimum_size().y
	return 0.0


## Adds the comms board and the battle assessment last, after the panels.
func finish_boards() -> void:
	if comms.get_parent() == null:
		_tabs.add_child(comms)
		_tabs.set_tab_title(_tabs.get_tab_count() - 1, TITLES[BOARD_COMMS])
	if _assessment.get_parent() == null:
		var page := ScrollContainer.new()
		page.name = "AssessmentPage"
		page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		page.add_child(_assessment)
		_assessment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tabs.add_child(page)
		_tabs.set_tab_title(_tabs.get_tab_count() - 1, TITLES[BOARD_ASSESSMENT])


func open_board(board: int) -> void:
	_tabs.current_tab = clampi(board, 0, _tabs.get_tab_count() - 1)
	show()
	_fit()


func toggle(board := -1) -> void:
	if visible and (board < 0 or _tabs.current_tab == board):
		close_boards()
	else:
		open_board(_tabs.current_tab if board < 0 else board)


func close_boards() -> void:
	if not visible:
		return
	hide()
	closed.emit()


func _announce_comms() -> void:
	if showing_comms():
		comms.catch_up()
	if showing_assessment():
		render_assessment()


func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_process_frame(delta)
	Debug.time_add("ui/boards", Time.get_ticks_usec() - t0)


func _process_frame(delta: float) -> void:
	if not showing_assessment():
		return
	_assessment_accum += delta
	if _assessment_accum >= ASSESSMENT_REFRESH_S:
		render_assessment()


func showing_assessment() -> bool:
	return visible and current_board() == BOARD_ASSESSMENT


## Show the running estimate alongside the work still to do. The progress
## lines use exactly the same reported facts as the current briefing.
func render_assessment() -> void:
	_assessment_accum = 0.0
	if not assessment_source.is_valid():
		return
	var d: Dictionary = assessment_source.call()
	var a: Dictionary = d.get("assessment", {})
	if a.is_empty():
		_assessment.text = "No operation is running."
		return
	var score := UITheme.section_bb("MISSION EFFECTIVENESS  %d%%" % int(a.percent), true)
	if a.has("pending"):
		score += "   [color=%s][b]PROVISIONAL[/b][/color]" % SEVERITY_COLORS.warn
	var summary := MissionManager.assessment_text(a).replace("[", "[lb]")
	var left := PackedStringArray(["[font_size=16]%s[/font_size]" % score, summary])
	if a.has("pending"):
		left.append("Reported losses only. Final adjustments at debrief.")
	var kills: Array = d.get("kills", [])
	var losses: Array = d.get("losses", [])
	left.append("\n" + UITheme.section_bb("ENEMY LOSSES  %d" % kills.size(), true))
	left.append(_listing(kills, "None confirmed"))
	# Running boards only: at the debrief the referee has settled every one of them.
	if d.has("probable"):
		var probable: Array = d["probable"]
		left.append("\n" + UITheme.section_bb("PROBABLE LOSSES  %d" % probable.size(), true))
		left.append(_listing(probable, "None"))
	left.append("\n" + UITheme.section_bb("OWN LOSSES  %d" % losses.size(), true))
	left.append(_listing(losses, "None reported"))
	var right := _task_summary(d)
	var text := "\n".join(left) + "\n\n" + right
	if size.x >= 840.0:
		text = "[table=2][cell=5]%s\n\n[/cell][cell=6]%s[/cell][/table]" % ["\n".join(left), right]
	text = "[font_size=14]" + text + "[/font_size]"
	if _assessment.text != text:
		_assessment.text = text


static func _task_summary(d: Dictionary) -> String:
	var done := 0
	var total := 0
	var progress: Dictionary = d.get("progress", {})
	var lines := PackedStringArray()
	for o: MissionObjective in d.get("objectives", []):
		if o.phase_only:
			# A step toward a task cannot win the mission, so it is not counted, but it is the job in
			# hand while it is open. A generated battle's reinforcement clock is nobody's job.
			if o.unlocked and not o.complete and o.kind != MissionObjective.Kind.TIME_ELAPSED:
				lines.append(_task_line(o, "OPEN", progress))
			continue
		total += 1
		done += int(o.complete)
		var state := "[color=%s]DONE[/color]" % SEVERITY_COLORS.good if o.complete else ("OPEN" if o.unlocked else "PENDING")
		lines.append(_task_line(o, state, progress))
	var heading := "TASKS  %d OF %d DONE" % [done, total]
	if lines.is_empty():
		lines.append("No set tasks")
	elif d.get("any_task", false):
		heading += "   ·   COMPLETE ANY"
	lines.insert(0, "[font_size=16]%s[/font_size]" % UITheme.section_bb(heading, true))
	var conditions: Array = d.get("loss_conditions", [])
	if not conditions.is_empty():
		lines.append("\n" + UITheme.section_bb("Protect against", true))
		for o: MissionObjective in conditions:
			var state := "[color=%s]MET[/color]" % SEVERITY_COLORS.alert if o.complete else ("AVOID" if o.unlocked else "PENDING")
			lines.append(_task_line(o, state, progress))
	return "\n".join(lines)


static func _task_line(o: MissionObjective, state: String, progress: Dictionary) -> String:
	var line := "[b]%s[/b]   %s%s" % [state, o.text.replace("[", "[lb]"), "  (bonus)" if o.optional else ""]
	var note := str(progress.get(o, ""))
	if not note.is_empty():
		line += "\n       [font_size=13][color=%s]%s[/color][/font_size]" % [UITheme.HEX_INK_BLUE, note.replace("[", "[lb]")]
	return line


func _listing(names: Array, none: String) -> String:
	if names.is_empty():
		return none
	var out := PackedStringArray()
	for n in names:
		out.append(str(n).replace("[", "[lb]"))
	return ", ".join(out)


func current_board() -> int:
	return _tabs.current_tab if _tabs != null else -1


func showing_comms() -> bool:
	return visible and current_board() == BOARD_COMMS


## Whether this report reached the reader on the live COMMS page.
func add_message(text: String, severity := "info", reported_position := Vector2.INF) -> bool:
	var stamp := DataDisplay.clock_text()
	var colour: String = SEVERITY_COLORS.get(severity, "")
	var body := text.replace("[", "[lb]")
	var report := {"time_s": SimClock.sim_time, "severity": severity, "line": "[b]%s[/b]   %s" % [stamp, body if colour == "" else "[color=%s]%s[/color]" % [colour, body]]}
	if reported_position.is_finite():
		report["position"] = reported_position
	_messages.push_front(report)
	if _messages.size() > MAX_MESSAGES:
		_messages.resize(MAX_MESSAGES)
	return showing_comms() and comms.received(report)


## Rewrites the newest report that reads `old` in place.
func amend_message(old: String, text: String) -> void:
	var was := old.replace("[", "[lb]")
	for report in _messages:
		if str(report.line).contains(was):
			report.line = str(report.line).replace(was, text.replace("[", "[lb]"))
			if showing_comms():
				comms.amended()
			return


func restore_messages(saved: Array) -> void:
	_messages.clear()
	for entry: Variant in saved.slice(0, MAX_MESSAGES):
		var row := CommsLog.restore(entry)
		if not row.is_empty():
			_messages.append(row)
	if showing_comms():
		comms.catch_up()


func clear_messages() -> void:
	_messages.clear()
	if comms != null and comms.is_node_ready():
		comms.reset()


func message_count() -> int:
	return _messages.size()

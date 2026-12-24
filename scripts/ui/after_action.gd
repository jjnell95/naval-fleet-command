class_name AfterAction
extends Control
## End-of-mission report: the result, the objectives, and what the magazines and the defences
## actually did. Reads a statistics dictionary that Main accumulates from simulation signals.
## A grey in-mission dialog over the final chart.

signal review_pressed()
signal restart_pressed()
signal menu_pressed()
signal returned_to_log()

const PlotRecord := preload("res://scripts/ui/plot_record.gd")
const PlotReplay := preload("res://scripts/ui/plot_replay.gd")

var _chart: TacticalMap
var _radio: RadioNet
var _record := PlotRecord.new()
var _playback: PlotReplay
var _from_log := false
var _replay: Button
var _report_page: CenterContainer
var _title: Label
var _subtitle: Label
var _time: Label
var _body: RichTextLabel
## The observed events, beside the results rather than under them, so the results read whole
## and only the log, which can be long, scrolls.
var _timeline: RichTextLabel
var _review: Button
var _card: PanelContainer
var _stack: VBoxContainer
var _tiles: Dictionary = {}  # key -> {value: Label, note: Label}

const TILE_NOTE_WIDTH := 96.0
## A half-line of space before a section heading, where a whole blank line cost a line of results.
const GAP := "[font_size=6] [/font_size]\n"
## The neutrals the debrief names one by one, and the strikes it lists for each, before it counts the rest.
const MAX_NAMED_NEUTRALS := 5
const MAX_HITS_NAMED := 3


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 180
	accessibility_name = "After-action report"
	var shade := ColorRect.new()
	shade.color = UITheme.DIALOG_SHADE
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	_report_page = CenterContainer.new()
	_report_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_report_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_report_page)
	var card := PanelContainer.new()
	_card = card
	card.theme_type_variation = "JfcDialog"
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	_report_page.add_child(card)
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	card.add_child(margin)
	var v := VBoxContainer.new()
	_stack = v
	v.add_theme_constant_override("separation", 10)
	margin.add_child(v)

	# CLOSE in the header is the way back to the final chart, as every dialog closes.
	var head := UITheme.dialog_header("After-action report", func() -> void: review_pressed.emit(), "Esc / F1")
	v.add_child(head)
	_review = head.get_node("Close") as Button
	_review.tooltip_text = "Close the report and look over the final chart  [Esc]  ·  F1 brings it back"
	_time = Label.new()
	_time.add_theme_font_override("font", UITheme.data_font())
	_time.add_theme_font_size_override("font_size", 12)
	_time.add_theme_color_override("font_color", UITheme.INK_DIM)
	_time.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_time)
	head.move_child(_time, 1)
	_title = Label.new()
	_title.add_theme_font_override("font", UITheme.title_font())
	_title.add_theme_font_size_override("font_size", 52)
	v.add_child(_title)
	_subtitle = Label.new()
	_subtitle.add_theme_font_override("font", UITheme.data_font())
	_subtitle.add_theme_font_size_override("font_size", 14)
	_subtitle.add_theme_color_override("font_color", UITheme.INK)
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_subtitle)

	# The grade first, then four numbers that say how the fight went, before any of the detail.
	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation", 10)
	v.add_child(tiles)
	for entry in [["effectiveness", "Mission effectiveness"], ["defended", "Rounds stopped"], ["hits_taken", "Hits taken"], ["hits_scored", "Hits scored (adjudicated)"], ["losses", "Units lost"]]:
		var tile := PanelContainer.new()
		tile.theme_type_variation = "CardPanel"
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tiles.add_child(tile)
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 0)
		tile.add_child(tv)
		var tile_title := UITheme.eyebrow(entry[1])
		tile_title.add_theme_color_override("font_color", UITheme.INK_BLUE)
		tv.add_child(tile_title)
		var value := Label.new()
		value.add_theme_font_override("font", UITheme.data_font())
		value.add_theme_font_size_override("font_size", 30)
		tv.add_child(value)
		var note := Label.new()
		note.add_theme_font_size_override("font_size", 11)
		note.add_theme_color_override("font_color", UITheme.INK_FAINT)
		# Wraps within the tile: a clipped note lost its last word ("of 6 inbound detecte").
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size.x = TILE_NOTE_WIDTH
		tv.add_child(note)
		_tiles[entry[0]] = {"value": value, "note": note}

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(columns)
	_body = _report_text("After-action report details", "Mission results. Use arrow keys, Page Up, or Page Down while focused.")
	_body.size_flags_stretch_ratio = 1.25
	columns.add_child(_body)
	columns.add_child(UITheme.hairline(true))
	_timeline = _report_text("Observed event timeline", "What your force saw and did, latest last. Use arrow keys, Page Up, or Page Down while focused.")
	columns.add_child(_timeline)
	_timeline.meta_clicked.connect(func(meta: Variant) -> void:
		var key := str(meta)
		if key.begins_with("replay_") and key.trim_prefix("replay_").is_valid_int():
			_open_replay(key.trim_prefix("replay_").to_int()))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	v.add_child(buttons)
	_replay = Button.new()
	_replay.text = "CHART REPLAY"
	_replay.theme_type_variation = "PrimaryButton"
	_replay.tooltip_text = "Replay the plotted positions and reports on your chart"
	_replay.focus_mode = Control.FOCUS_ALL
	_replay.pressed.connect(_open_replay)
	buttons.add_child(_replay)
	var focus_buttons: Array[Button] = [_review, _replay]
	for entry in [
		["RESTART", restart_pressed, "Run this operation again  [Ctrl+F10]"],
		["ALL OPERATIONS", menu_pressed, "Choose another operation  [M]"],
	]:
		var b := Button.new()
		b.text = entry[0]
		b.tooltip_text = entry[2]
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size.y = 36
		var sig: Signal = entry[1]
		b.pressed.connect(func() -> void: sig.emit())
		buttons.add_child(b)
		focus_buttons.append(b)
	var focus_controls: Array[Control] = [_body, _timeline]
	focus_controls.append_array(focus_buttons)
	for i in focus_controls.size():
		focus_controls[i].focus_next = focus_controls[i].get_path_to(focus_controls[(i + 1) % focus_controls.size()])
		focus_controls[i].focus_previous = focus_controls[i].get_path_to(focus_controls[posmod(i - 1, focus_controls.size())])
	resized.connect(_fit_to_screen)
	_fit_to_screen()
	hide()
	visibility_changed.connect(func() -> void:
		if not visible:
			back_to_report())


func saved_recording() -> Dictionary:
	return _record.snapshot()


## Tick-driven sampling also covers compressed time. Start a new recording
## for a new battle or a save that did not include the earlier plots.
func begin_recording(chart: TacticalMap, radio: RadioNet = null, saved: Variant = null) -> void:
	_chart = chart
	_radio = radio
	_record = PlotRecord.new()
	if not _record.restore(saved, SimClock.sim_time):
		_record.capture(_chart, SimClock.sim_time, _radio)
	if not SimClock.tick.is_connected(_record_tick):
		SimClock.tick.connect(_record_tick)


func _record_tick(_dt: float) -> void:
	_record.capture(_chart, SimClock.sim_time, _radio)


func mark_replay_event(label: String, position := Vector2.INF, flight := false) -> void:
	if _chart != null and SimClock.tick.is_connected(_record_tick):
		_record.add_event(SimClock.sim_time, label, position, flight)


func _open_replay(event_index := -1) -> void:
	if _replay.disabled or _playback != null:
		return
	_start_playback(false)
	if event_index >= 0:
		_playback.show_event(event_index)


func can_review(time_s: float) -> bool:
	return not _record.frames.is_empty() and time_s >= _record.frames[0].time_s and time_s <= SimClock.sim_time


## Reviewing a call pauses the live chart without ending the recording
## or showing the referee's after-action report.
func review_radio_report(time_s: float, line: String, position: Vector2) -> void:
	_start_playback(true)
	_playback.show_report_at(time_s, line, position)
	show()


func _start_playback(from_log: bool) -> void:
	_from_log = from_log
	_report_page.hide()
	_playback = PlotReplay.new()
	add_child(_playback)
	_playback.closed.connect(back_to_report)
	_playback.open(_record, _chart.simulation, from_log)


func replay_key(k: InputEventKey) -> bool:
	return _playback != null and _playback.handle_key(k)


func back_to_report() -> bool:
	if _playback == null:
		return false
	_playback.hide()
	_playback.queue_free()
	_playback = null
	_report_page.show()
	if _from_log:
		_from_log = false
		if visible:
			hide()
			returned_to_log.emit()
	elif visible:
		_replay.grab_focus()
	return true


## The card takes most of the screen rather than a fixed 800 x 580, so the results read whole.
func _fit_to_screen() -> void:
	if _card == null:
		return
	var screen := get_viewport_rect().size
	_card.custom_minimum_size = card_size(screen)
	# A short screen takes a smaller title and figures, so the results keep their room.
	var compact := screen.y < 850.0
	_title.add_theme_font_size_override("font_size", 40 if compact else 52)
	for key: String in _tiles:
		(_tiles[key]["value"] as Label).add_theme_font_size_override("font_size", 24 if compact else 30)
	# Tighter spacing there too, so a results column whose grade and incidents wrap to a second
	# line still reads whole at 1280 x 720.
	_stack.add_theme_constant_override("separation", 6 if compact else 10)
	for column: RichTextLabel in [_body, _timeline]:
		column.add_theme_constant_override("line_separation", 1 if compact else 3)


static func card_size(screen: Vector2) -> Vector2:
	var w := clampf(screen.x * 0.72, minf(760.0, screen.x - 24.0), 1280.0)
	var h := clampf(screen.y * 0.86, minf(540.0, screen.y - 24.0), 980.0)
	return Vector2(w, h)


static func _report_text(title: String, description: String) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = false
	r.scroll_active = true
	r.focus_mode = Control.FOCUS_ALL
	r.accessibility_name = title
	r.accessibility_description = description
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_theme_constant_override("line_separation", 3)
	return r


func _set_tile(key: String, value: int, note: String, good_when_high: bool) -> void:
	var tile: Dictionary = _tiles[key]
	(tile["value"] as Label).text = str(value)
	var col := UITheme.INK
	if value > 0:
		col = UITheme.INK_GREEN if good_when_high else UITheme.INK_RED
	(tile["value"] as Label).add_theme_color_override("font_color", col)
	(tile["note"] as Label).text = note


## Where a logged result leaves the operation's campaign, or "" when it is in none.
static func campaign_line(scenario_id: String, log: Dictionary) -> String:
	var found := CampaignBook.find(scenario_id, log)
	if found.is_empty():
		return ""
	var c: Dictionary = found["campaign"]
	var step: Dictionary = found["step"]
	var names := {}
	for e: Dictionary in ScenarioIndex.list_all():
		names[str(e["id"])] = str(e["name"]).replace(" — ", " / ")
	var next := str(names.get(step["next_id"], ""))
	var gate := int(step["gate_percent"])
	var head := "%s, operation %d of %d" % [str(c.get("name", "")), int(step["step"]), int(step["total"])]
	if step["state"] == CampaignBook.WON:
		var tail := ("%s is open on the Campaigns shelf." % next) if next != "" else "The campaign is complete, averaging %d%%." % int(CampaignBook.progress(c, log)["average"])
		return "[color=%s]%s: cleared. %s[/color]" % [UITheme.HEX_INK_GREEN, _safe(head), _safe(tail)]
	if step["state"] == CampaignBook.LOCKED:
		# Flown from the Operations shelf ahead of the campaign: say what the campaign waits on.
		var waiting := "Win %s at %d%% or better first" % [str(names.get(step["frontier_id"], "the operation before it")), gate]
		if CampaignBook.cleared(step["record"], gate):
			waiting += "; this %d%% win counts once the campaign reaches it" % int(step["record"].get("best_percent", 0))
		return "[color=%s]%s is not open yet. %s.[/color]" % [UITheme.HEX_INK_AMBER, _safe(head), _safe(waiting)]
	var then := ("to open %s" % next) if next != "" else "to complete the campaign"
	return "[color=%s]%s: win at %d%% or better %s.[/color]" % [UITheme.HEX_INK_AMBER, _safe(head), gate, _safe(then)]


## The newest of the evidence is listed here; the whole of it is in the timeline below.
const MAX_OBSERVED_LINES := 8


## What the force knew of its own fire while it was fighting, from its damage assessments. `observed`
## is {kills, probable, effects}; a report from before it was kept has none.
static func _observed_text(observed: Dictionary) -> PackedStringArray:
	var out := PackedStringArray([GAP + UITheme.section_bb("Observed during the action", true)])
	var kills: Array = observed.get("kills", [])
	var probable: Array = observed.get("probable", [])
	var effects: Array = observed.get("effects", [])
	out.append("Seen destroyed  %s" % ("none" if kills.is_empty() else _safe(", ".join(PackedStringArray(kills)))))
	out.append("Probable losses  %s" % ("none" if probable.is_empty() else _safe(", ".join(PackedStringArray(probable)))))
	var from := maxi(effects.size() - MAX_OBSERVED_LINES, 0)
	if from > 0:
		out.append("[color=%s]%d earlier reports, in the timeline below[/color]" % [UITheme.HEX_INK_DIM, from])
	for e: Dictionary in effects.slice(from):
		out.append("%s   %s" % [Geo.format_duration(float(e["time_s"])), _safe(str(e["line"]))])
	return out


## `assessment` is MissionManager.assessment() at the end; `log_entry` what CommanderLog.record
## returned for it. Both optional, so the harness's direct calls keep working.
func show_report(result: String, summary: String, stats: Dictionary, objectives: Array, losses: Array, kills: Array, elapsed_s: float, timeline: Array[String] = [], civilian_incidents: PackedStringArray = [], loss_objectives: Array = [], omitted_events := 0, assessment: Dictionary = {}, log_entry: Dictionary = {}, scenario_id := "", observed: Dictionary = {}) -> void:
	if SimClock.tick.is_connected(_record_tick):
		SimClock.tick.disconnect(_record_tick)
		_record.capture(_chart, elapsed_s, _radio, true)
	_replay.disabled = _record.frames.size() < 2
	var victory := result == "VICTORY"
	_title.text = result
	_title.add_theme_color_override("font_color", UITheme.INK_GREEN if victory else UITheme.INK_RED)
	_subtitle.text = summary
	_time.text = "MISSION TIME  %s" % Geo.format_duration(elapsed_s)
	var percent := int(assessment.get("percent", -1))
	var grade: Dictionary = _tiles["effectiveness"]
	if percent >= 0:
		(grade["value"] as Label).text = "%d%%" % percent
		(grade["value"] as Label).add_theme_color_override("font_color", UITheme.INK_GREEN if percent >= 50 else (UITheme.INK_AMBER if percent >= 25 else UITheme.INK_RED))
		var note := "best %d%%" % int(log_entry.get("best_percent", percent)) if not log_entry.is_empty() and not bool(log_entry.get("improved", true)) else ("a new best" if not log_entry.is_empty() and int(log_entry.get("attempts", 1)) > 1 else "graded result")
		(grade["note"] as Label).text = note
	else:
		(grade["value"] as Label).text = "—"
		(grade["note"] as Label).text = "not graded"
	var reported_inbound := int(stats.get("hostile_rounds", 0))
	var intercepted := int(stats.get("intercepted", 0))
	var decoyed := int(stats.get("decoyed", 0))
	var offensive := int(stats.get("own_rounds", 0))
	var defensive := int(stats.get("launched", 0))
	_set_tile("defended", intercepted + decoyed, "by your force", true)
	_set_tile("hits_taken", int(stats.get("hits_taken", 0)), "on your force", false)
	_set_tile("hits_scored", int(stats.get("hits_scored", 0)), "offensive rounds fired  %d" % offensive, true)
	_set_tile("losses", losses.size(), "%d enemy destroyed" % kills.size(), false)

	var lines := PackedStringArray()
	if percent >= 0:
		lines.append(UITheme.section_bb("Mission effectiveness", true))
		lines.append(_safe(MissionManager.assessment_text(assessment)))
		var attempts := int(log_entry.get("attempts", 0))
		if attempts > 1:
			lines.append("[color=%s]Attempt %d · best %d%% (%s), set %s[/color]" % [UITheme.HEX_INK_DIM, attempts, int(log_entry.get("best_percent", percent)), str(log_entry.get("result", result)).to_lower(), _safe(str(log_entry.get("date", "")))])
		elif attempts == 1:
			lines.append("[color=%s]First attempt, entered in the commander's log[/color]" % UITheme.HEX_INK_DIM)
		if not log_entry.is_empty():
			var line := campaign_line(scenario_id, CommanderLog.load_all())
			if line != "":
				lines.append(line)
			if log_entry.has("carry_note"):
				lines.append("Campaign roster · " + _safe(str(log_entry.carry_note)))
	lines.append((GAP if not lines.is_empty() else "") + UITheme.section_bb("Objectives", true))
	for o in objectives:
		var mo: MissionObjective = o
		lines.append("%s   %s%s" % ["[color=%s][font_size=12]DONE[/font_size][/color]" % UITheme.HEX_INK_GREEN if mo.complete else "[color=%s][font_size=12]OPEN[/font_size][/color]" % UITheme.HEX_INK_AMBER, _safe(mo.text), "  (bonus)" if mo.optional else ""])
	for mo: MissionObjective in loss_objectives:
		lines.append("[color=%s]%s[/color]   %s" % [UITheme.HEX_INK_RED if mo.complete else UITheme.HEX_INK_DIM, "FAILED" if mo.complete else "AVOIDED", _safe(mo.text)])
	lines.append(GAP + UITheme.section_bb("Civilian incidents", true) + "   " + civilian_text(civilian_incidents, assessment.get("civilian_incidents", [])))
	lines.append(UITheme.section_bb("Losses", true) + "   " + ("None" if losses.is_empty() else "[color=%s]%s[/color]" % [UITheme.HEX_INK_RED, _safe(", ".join(losses))]))
	_body.text = "\n".join(lines)
	# The exchange and the log share the second column: the exchange heads it, and the log under
	# it is the part that may run long and scroll.
	var record := PackedStringArray()
	record.append(UITheme.section_bb("Ammunition expenditure", true))
	record.append("Rounds fired  %d total · %d offensive · %d defensive" % [offensive + defensive, offensive, defensive])
	record.append("Decoys expended  %d" % int(stats.get("decoys_used", 0)))
	record.append_array(_observed_text(observed))
	record.append(GAP + UITheme.section_bb("Post-mission adjudication", true))
	record.append("[color=%s]What the rounds did, whether or not anyone saw it.[/color]" % UITheme.HEX_INK_DIM)
	record.append("Inbound rounds reported to command  %d" % reported_inbound)
	record.append("Intercepted  %d · Decoyed  %d" % [intercepted, decoyed])
	record.append("Hits taken  %d · Hits scored  %d" % [stats.get("hits_taken", 0), stats.get("hits_scored", 0)])
	record.append("[color=%s]%s[/color]" % [UITheme.HEX_INK_DIM, "No enemy units destroyed" if kills.is_empty() else "Destroyed: " + _safe(", ".join(kills))])
	record.append("[color=%s]Contacts held %d  ·  classified hostile %d  ·  aircraft sorties %d[/color]" % [UITheme.HEX_INK_FAINT, stats.get("contacts", 0), stats.get("classified", 0), stats.get("sorties", 0)])
	if not _record.events.is_empty():
		record.append(GAP + UITheme.section_bb("Replay events", true))
		for i in _record.events.size():
			var e := _record.events[i]
			record.append("[url=replay_%d]%s   %s[/url]" % [i, Geo.format_duration(e.time_s), _safe(e.label)])
	record.append(GAP + UITheme.section_bb("Observed event timeline", true))
	if omitted_events > 0:
		record.append("[color=%s]%d earlier messages omitted; showing the latest %d.[/color]" % [UITheme.HEX_INK_DIM, omitted_events, timeline.size()])
	if timeline.is_empty():
		record.append("No observed events recorded")
	for event: String in timeline:
		record.append("[font_size=12]%s[/font_size]" % _safe(event))
	_timeline.text = "\n".join(record)
	_body.scroll_to_line(0)
	_timeline.scroll_to_line(0)
	_fit_to_screen()
	show()
	# The results take the focus, not a button: a stray Space or Enter must not close the debrief
	# before it is read. The arrow keys scroll them; Tab reaches the buttons.
	default_focus().call_deferred("grab_focus")


func default_focus() -> Control:
	return _body


## The civilian incidents the grade charges for: every hit the force landed on a neutral, by
## vessel in the order first struck, with the weapon and the mission minute of each (a salvo's
## rounds that struck together counted as one entry), and the neutrals sunk. `hits` is the
## assessment's record ({time_s, callsign, weapon}); a report from an older build has none and
## names only the sinkings.
static func civilian_text(sunk: PackedStringArray, hits: Array) -> String:
	if sunk.is_empty() and hits.is_empty():
		return "No hits on neutral vessels by your force"
	var parts := PackedStringArray()
	if not hits.is_empty():
		var order := PackedStringArray()
		var by_vessel := {}  # callsign -> [[weapon, minute, count], ...]
		for h: Dictionary in hits:
			# What the plot called her when she was struck; a record from before that was kept
			# carries only her callsign.
			var name := str(h.get("name", h.get("callsign", "")))
			if name == "":
				name = "unidentified neutral"
			if not by_vessel.has(name):
				order.append(name)
				by_vessel[name] = []
			var entries: Array = by_vessel[name]
			var weapon := str(h.get("weapon", ""))
			var minute := int(float(h.get("time_s", 0.0)) / 60.0)
			if not entries.is_empty() and entries[-1][0] == weapon and entries[-1][1] == minute:
				entries[-1][2] += 1
			else:
				entries.append([weapon, minute, 1])
		var named := PackedStringArray()
		for i in mini(order.size(), MAX_NAMED_NEUTRALS):
			var entries: Array = by_vessel[order[i]]
			var shown := PackedStringArray()
			for e: Array in entries.slice(0, MAX_HITS_NAMED):
				var what := ("%s ×%d" % [e[0], e[2]] if e[2] > 1 else str(e[0])) if e[0] != "" else ("%d hits" % e[2] if e[2] > 1 else "hit")
				shown.append("%s at %d min" % [what, e[1]])
			if entries.size() > MAX_HITS_NAMED:
				shown.append("%d more" % (entries.size() - MAX_HITS_NAMED))
			named.append("%s (%s)" % [order[i], ", ".join(shown)])
		if order.size() > MAX_NAMED_NEUTRALS:
			named.append("%d other vessels" % (order.size() - MAX_NAMED_NEUTRALS))
		parts.append("%d %s on a neutral: %s" % [hits.size(), "hit" if hits.size() == 1 else "hits", ", ".join(named)])
	if not sunk.is_empty():
		parts.append("%d neutral %s sunk: %s" % [sunk.size(), "vessel" if sunk.size() == 1 else "vessels", ", ".join(sunk)])
	return "[color=%s]%s[/color]" % [UITheme.HEX_INK_RED, _safe(" · ".join(parts))]


static func _safe(value: String) -> String:
	return value.replace("[", "[lb]")

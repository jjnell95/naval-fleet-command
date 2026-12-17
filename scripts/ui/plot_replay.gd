extends PanelContainer
## Read-only playback. Scrubbing changes a sample index, never the simulation clock.
## Only the terrain layers share data with the live view.

signal closed

const Record := preload("res://scripts/ui/plot_record.gd")
var record: Record
var chart: ReplayChart
var _play: Button
var _slider: HSlider
var _clock: Label
var _counts: Label
var _events: OptionButton
var _radio: Label
var _playing := false
var _cursor := 0.0


func open(history: Record, simulation: Simulation, from_log := false) -> void:
	record = history
	theme_type_variation = "JfcDialog"
	anchor_left = 0.055
	anchor_top = 0.06
	anchor_right = 0.945
	anchor_bottom = 0.94
	accessibility_name = "Chart replay"
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var title := "Radio replay" if from_log else "Chart replay"
	var head := UITheme.dialog_header("%s · %s" % [title, simulation.scenario_name], closed.emit)
	column.add_child(head)
	var back := head.get_node("Close") as Button
	back.tooltip_text = "Return to the radio log  [Esc]" if from_log else "Return to the after-action report  [Esc]"
	var fit := _button(head, "FIT", "Frame all reported positions")
	head.move_child(fit, 1)

	var frame := BevelFrame.new()
	frame.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(frame)
	chart = ReplayChart.new()
	chart.record = record
	chart.extent = record.bounds()
	chart.floor_layer.simulation = simulation
	frame.add_child(chart)
	fit.pressed.connect(chart.fit)

	var status := HBoxContainer.new()
	status.add_theme_constant_override("separation", 12)
	column.add_child(status)
	_counts = UITheme.eyebrow("", true)
	_counts.clip_text = true
	_counts.size_flags_horizontal = SIZE_EXPAND_FILL
	status.add_child(_counts)
	_events = OptionButton.new()
	_events.text = "Jump to event"
	_events.accessibility_name = "Jump to recorded event"
	_events.fit_to_longest_item = false
	_events.custom_minimum_size.x = 200
	_events.clip_text = true
	_events.add_item("Jump to event")
	_events.set_item_disabled(0, true)
	for e in record.events:
		_events.add_item("%s   %s" % [Geo.format_duration(e.time_s), e.label])
	_events.visible = not record.events.is_empty()
	_events.item_selected.connect(func(i: int) -> void: show_event(i - 1))
	status.add_child(_events)
	var hint := UITheme.eyebrow("Wheel to zoom   ·   Drag to pan")
	hint.add_theme_color_override("font_color", UITheme.INK_DIM)
	hint.visible = get_viewport_rect().size.x >= 1360
	status.add_child(hint)
	_radio = Label.new()
	_radio.clip_text = true
	_radio.add_theme_font_override("font", UITheme.data_font())
	_radio.add_theme_color_override("font_color", UITheme.DATA_LABEL)
	var strip := StyleBoxFlat.new()
	strip.bg_color = UITheme.DATA_PANEL
	strip.set_content_margin_all(8.0)
	_radio.add_theme_stylebox_override("normal", strip)
	column.add_child(_radio)

	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 14)
	column.add_child(controls)
	_play = _button(controls, "PLAY", "Play or pause the recorded plots  [Space]")
	_play.theme_type_variation = "PrimaryButton"
	_play.custom_minimum_size.x = 110
	_play.disabled = record.frames.size() < 2
	_play.pressed.connect(_toggle)
	var previous := _button(controls, "◀", "Previous plot  [Left]")
	previous.accessibility_name = "Previous plot"
	previous.pressed.connect(_step.bind(-1))
	_slider = HSlider.new()
	_slider.size_flags_horizontal = SIZE_EXPAND_FILL
	_slider.size_flags_vertical = SIZE_SHRINK_CENTER
	_slider.custom_minimum_size.y = 26
	var track := UITheme.bevel(UITheme.JFC_FIELD, true, 0)
	track.set_content_margin_all(5)
	_slider.add_theme_stylebox_override("slider", track)
	var played := UITheme.bevel(UITheme.INK_BLUE, true, 0)
	played.set_content_margin_all(5)
	_slider.add_theme_stylebox_override("grabber_area", played)
	_slider.add_theme_stylebox_override("grabber_area_highlight", played)
	_slider.add_theme_icon_override("grabber", UITheme.led_icon(false, false, 18))
	_slider.add_theme_icon_override("grabber_highlight", UITheme.led_icon(false, false, 20))
	_slider.accessibility_name = "Mission time"
	_slider.tooltip_text = "Scrub through observed plots · Use arrow keys to step through reports"
	_slider.max_value = record.frames.size() - 1
	_slider.step = 1.0
	_slider.drag_started.connect(_set_playing.bind(false))
	_slider.value_changed.connect(func(value: float) -> void:
		_seek(int(value))
		_set_playing(false))
	controls.add_child(_slider)
	var next := _button(controls, "▶", "Next plot  [Right]")
	next.accessibility_name = "Next plot"
	next.pressed.connect(_step.bind(1))
	_clock = UITheme.eyebrow("")
	_clock.add_theme_font_override("font", UITheme.data_font())
	controls.add_child(_clock)
	_seek(0)
	_set_playing(not from_log and not _play.disabled)
	if _play.disabled:
		back.call_deferred("grab_focus")
	else:
		_play.call_deferred("grab_focus")


func _button(row: Control, text: String, tip: String) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tip
	button.custom_minimum_size.y = 34
	button.focus_mode = FOCUS_ALL
	row.add_child(button)
	return button


func handle_key(k: InputEventKey) -> bool:
	if k.ctrl_pressed or k.alt_pressed or k.meta_pressed or _events.get_popup().visible:
		return false
	match k.keycode:
		KEY_SPACE: _toggle()
		KEY_LEFT: _step(-1)
		KEY_RIGHT: _step(1)
		KEY_HOME: _step(-record.frames.size())
		KEY_END: _step(record.frames.size())
		_: return false
	return true


func _toggle() -> void:
	if _play.disabled:
		return
	if chart.index == record.frames.size() - 1:
		_seek(0)
	_set_playing(not _playing)


func _step(offset: int) -> void:
	_seek(clampi(chart.index + offset, 0, record.frames.size() - 1))
	_set_playing(false)


func _set_playing(active: bool) -> void:
	_playing = active
	_play.text = "PAUSE" if active else ("REPLAY" if chart.index == record.frames.size() - 1 else "PLAY")
	set_process(active)


func show_event(index: int) -> void:
	if index < 0 or index >= record.events.size():
		return
	var event := record.events[index]
	show_report_at(event.time_s, "%s   %s" % [Geo.format_duration(event.time_s), event.label], event.position)
	_events.select(index + 1)


func show_report_at(time_s: float, label: String, point: Vector2) -> void:
	_seek(record.frame_for_event(time_s))
	_set_playing(false)
	_radio.text = label
	_radio.tooltip_text = label
	if point.is_finite():
		chart.event_fix = point
		chart._view(point, chart.floor_layer.px_per_nm)


func _seek(index: int) -> void:
	_events.select(0)
	chart.event_fix = Vector2.INF
	chart.index = index
	_cursor = float(index)
	_slider.set_value_no_signal(index)
	var sample := record.frames[index]
	var since := "SINCE LOAD" if record.frames.front().time_s > 0 else "SINCE START"
	var stamp := Time.get_time_string_from_unix_time(SimClock.start_unix_time + int(sample.time_s)) + "Z" if SimClock.start_unix_time > 0 else Geo.format_duration(sample.time_s)
	_counts.text = "PLOT %s   ·   %s   ·   %d OWN   ·   %d CONTACTS" % [stamp, since, sample.own, sample.plots.size() - sample.own]
	if sample.bearings:
		_counts.text += "   ·   %d BEARING ONLY (OFF CHART)" % sample.bearings
	_counts.tooltip_text = _counts.text
	_radio.text = "LAST REPORT    %s" % (sample.message if sample.message != "" else "No traffic yet")
	_radio.tooltip_text = sample.message
	_clock.text = "%s  /  %s" % [Geo.format_duration(sample.time_s).trim_prefix("D+0 "), Geo.format_duration(record.frames.back().time_s).trim_prefix("D+0 ")]
	chart.queue_redraw()


func _process(delta: float) -> void:
	# A typical engagement plays in about half a minute. Leave time to read
	# very short histories, and keep fractional steps across slow frames.
	var last := record.frames.size() - 1
	var next := minf(last, _cursor + delta * clampf(last / 30.0, 1.0, 18.0))
	if int(next) != chart.index:
		_seek(int(next))
	_cursor = next
	if chart.index == last:
		_set_playing(false)


class ReplayChart extends Control:
	var record: Record
	var index := 0
	var extent: Rect2
	var event_fix := Vector2.INF
	var floor_layer := ChartFloor.new()
	var land_layer := ChartLand.new()

	func _ready() -> void:
		clip_contents = true
		accessibility_name = "Recorded positions"
		for layer: ChartLayer in [floor_layer, land_layer]:
			layer.brightness = 0.83
			add_child(layer)
		resized.connect(_fit_on_resize)
		fit()

	func _fit_on_resize() -> void:
		# A jump from the log or debrief can precede the first layout.
		fit()
		if event_fix.is_finite():
			_view(event_fix, floor_layer.px_per_nm)

	func fit() -> void:
		var available := size - Vector2(140, 86)
		_view(extent.get_center(), maxf(0.01, minf(available.x / extent.size.x, available.y / extent.size.y)))

	func _view(centre: Vector2, scale_nm: float) -> void:
		for layer: ChartLayer in [floor_layer, land_layer]:
			layer.view_center_nm = centre
			layer.px_per_nm = scale_nm
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_view(floor_layer.view_center_nm - event.relative * Vector2(1, -1) / floor_layer.px_per_nm, floor_layer.px_per_nm)
			accept_event()
		if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var factor := 1.25 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8
			var at := floor_layer.local_to_world(event.position)
			var zoom := clampf(floor_layer.px_per_nm * factor, 0.01, TacticalMap.MAX_PPN)
			_view(at + (floor_layer.view_center_nm - at) * floor_layer.px_per_nm / zoom, zoom)
			accept_event()

	func _get_tooltip(at: Vector2) -> String:
		var text := PackedStringArray()
		var omitted := 0
		for mark: Record.Mark in record.frames[index].plots.values():
			if floor_layer.world_to_local(mark.position).distance_to(at) < 16.0:
				if text.size() < 12:
					text.append("%s   %s" % [mark.number, mark.description])
				else:
					omitted += 1
		if omitted:
			text.append("%d more · Zoom in for detail" % omitted)
		return "\n".join(text)

	# Use the same nautical-mile interval as the scale bar. Grid intersections
	# stay fixed in world space during scrubbing, panning and zooming.
	func _grid(step_nm: float) -> void:
		var px := step_nm * floor_layer.px_per_nm
		var origin := floor_layer.world_to_local(Vector2.ZERO)
		var geo: Dictionary = floor_layer.simulation.scenario.get("map", {})
		for axis in 2:
			var start := fposmod(origin[axis], px)
			for i in ceili(size[axis] / px):
				var at := Vector2.ZERO
				at[axis] = roundf(start + i * px)
				var end := at
				end[1 - axis] = size[1 - axis]
				draw_line(at, end, Color(Color.WHITE, 0.12), 1.0)
				if at[axis] < 24 or at[axis] > size[axis] - (80 if axis == 0 else 45):
					continue
				if geo.has("anchor_lat") and geo.has("anchor_lon"):
					var ll := Geo.world_to_latlon(floor_layer.local_to_world(at), geo["anchor_lat"], geo["anchor_lon"])
					var coord := Geo.format_latlon(ll[1 - axis], axis == 1)
					var offset := Vector2(5, 15) if axis == 0 else Vector2(7, -4)
					draw_string(UITheme.data_font(), at + offset, coord, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(Color.WHITE, 0.58))

	func _draw() -> void:
		var nm := ChartReadout.scale_step_nm(floor_layer.px_per_nm)
		_grid(nm * 2.0 if nm * floor_layer.px_per_nm < 120 else nm)
		var sample := record.frames[index]
		var font := UITheme.data_font()
		var labels := []
		for key: String in sample.plots:
			var mark := sample.plots[key]
			var point := floor_layer.world_to_local(mark.position).round()
			# Draw only previous observations, breaking trails at any reporting gap.
			var previous := point
			for step in range(1, mini(index, 72) + 1):
				var old := record.frames[index - step]
				if not old.plots.has(key):
					break
				var dot := floor_layer.world_to_local(old.plots[key].position)
				if dot.distance_to(previous) >= 4.0:
					draw_circle(dot, 1.4, Color(old.plots[key].color, 0.9 - step / 90.0))
					previous = dot
			if not Rect2(Vector2.ZERO, size).grow(10).has_point(point):
				continue
			MapSymbols.draw_ntds(self, point, mark.color, mark.frame, mark.domain, mark.rotary)
			var text := mark.number
			if sample.plots.size() <= 14:
				var tag := mark.description.get_slice(" · ", 0 if key.begins_with("u:") else 1).get_slice(" (", 0)
				if tag != "":
					text += "  " + tag
			labels.append({"key": key, "text": text, "at": point, "extent": MapSymbols.RADIUS,
				"size": font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13), "ascent": font.get_ascent(13)})
		var slots := ChartLabels.place(labels, Rect2(Vector2.ZERO, size))
		for label: Dictionary in labels:
			var slot: int = slots[label.key]
			if slot != ChartLabels.HIDDEN:
				var box := ChartLabels.slot_box(label, slot)
				var plot := sample.plots[label.key]
				_text(ChartLabels.baseline(box, label.ascent).round(), label.text, plot.color.a)
		if event_fix.is_finite():
			var point := floor_layer.world_to_local(event_fix)
			draw_arc(point, 14.0, 0.0, TAU, 32, Color.WHITE, 1.0, true)
		var start := Vector2(14, size.y - 12)
		draw_line(start, start + Vector2(nm * floor_layer.px_per_nm, 0), Color.WHITE, 2.0)
		_text(start - Vector2(0, 7), ChartReadout.format_nmi(nm))

	func _text(at: Vector2, text: String, alpha := 1.0) -> void:
		draw_string(UITheme.data_font(), at + Vector2.ONE, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Color.BLACK, alpha))
		draw_string(UITheme.data_font(), at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Color.WHITE, alpha))

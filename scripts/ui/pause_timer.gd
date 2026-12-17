class_name PauseTimer
extends ConfirmationDialog
## One reminder per engagement. The deadline is in simulation seconds, so
## time compression, a modal pause and slow frames all use the same clock.

signal changed(message: String)

const MAX_SECONDS := 99 * 60 + 59
const PRESETS := [30, 60, 300, 900, 1800, 3600]

var deadline := -1.0
@onready var _duration := LineEdit.new()
@onready var _estimate := Label.new()
var _clear: Button
@onready var _choices := HBoxContainer.new()


func _ready() -> void:
	title = "Pause timer"
	exclusive = true
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 380
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	var row := HBoxContainer.new()
	box.add_child(row)
	var prompt := Label.new()
	prompt.text = "Pause after"
	row.add_child(prompt)
	_duration.custom_minimum_size.x = 96
	_duration.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_duration.keep_editing_on_text_submit = true
	_duration.accessibility_name = "Minutes or minutes and seconds"
	_duration.placeholder_text = "05:00"
	_duration.max_length = 12
	_duration.text_changed.connect(func(_text: String) -> void: _update_estimate())
	_duration.text_submitted.connect(func(_text: String) -> void:
		if not get_ok_button().disabled:
			hide()
			_commit())
	_duration.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed("ui_cancel"):
			_duration.accept_event()
			hide())
	row.add_child(_duration)
	var units := Label.new()
	units.text = "of game time (min:sec)"
	row.add_child(units)
	box.add_child(_choices)
	for seconds: int in PRESETS:
		var b := Button.new()
		b.text = "30 sec" if seconds < 60 else "%d min" % (seconds / 60)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: _fill(seconds))
		_choices.add_child(b)
	box.add_child(_estimate)
	_clear = add_button("Clear timer", true, "clear")
	custom_action.connect(func(action: StringName) -> void:
		if action == &"clear":
			clear_timer()
			hide())
	confirmed.connect(_commit)
	SimClock.paused_changed.connect(func(paused: bool) -> void:
		if not paused and deadline == 0.0:
			reset())


static func format_time(seconds: int) -> String:
	return "%02d:%02d" % [seconds / 60, seconds % 60]


## A bare number means minutes. Refuse partial or out-of-range entries so
## a player entering 1:60 can't accidentally arm a one-minute timer.
static func parse_time(input: String) -> int:
	var parts := input.strip_edges().split(":")
	if parts.size() > 2:
		return 0
	for part: String in parts:
		if part.length() > 2 or not part.is_valid_int() or part.begins_with("+") or part.begins_with("-"):
			return 0
	var seconds := 0
	if parts.size() == 2:
		if parts[1].length() != 2 or int(parts[1]) >= 60:
			return 0
		seconds = int(parts[1])
	return int(parts[0]) * 60 + seconds


func _fill(seconds: int) -> void:
	_duration.text = format_time(seconds)
	_update_estimate()
	_duration.grab_focus()
	_duration.select_all()


func open_timer() -> void:
	_clear.visible = armed()
	ok_button_text = "Replace timer" if armed() else "Set timer"
	reset_size()
	popup_centered()
	_fill(ceili(remaining()) if armed() else 300)


func _update_estimate() -> void:
	var seconds := parse_time(_duration.text)
	get_ok_button().disabled = seconds == 0
	_estimate.text = "Enter 0:01 to 99:59, or whole minutes."
	if seconds > 0:
		var due := int(SimClock.sim_time) + seconds
		var stamp := Geo.format_duration(due)
		if SimClock.start_unix_time > 0:
			stamp = Time.get_datetime_string_from_unix_time(SimClock.start_unix_time + due, true) + "Z"
		_estimate.text = "Pause at %s" % stamp


func _commit() -> void:
	var seconds := parse_time(_duration.text)
	if seconds > 0:
		deadline = SimClock.sim_time + seconds
		changed.emit("Timer set to pause in %s of game time" % format_time(seconds))


func clear_timer() -> void:
	reset()
	changed.emit("Pause timer cleared")


func reset() -> void:
	deadline = -1.0


func armed() -> bool:
	return deadline > 0.0


func remaining() -> float:
	return maxf(0.0, deadline - SimClock.sim_time)


func restore(seconds: Variant) -> void:
	reset()
	if (seconds is float or seconds is int) and is_finite(seconds) and seconds > 0.0 and seconds <= MAX_SECONDS:
		# Preserve even a single tick remaining at save time.
		deadline = SimClock.sim_time + ceilf(seconds / SimClock.TICK_DT) * SimClock.TICK_DT


## Called after each fixed step, before the next step of a compressed frame.
func check_deadline() -> void:
	if armed() and SimClock.sim_time >= deadline:
		deadline = 0.0  # keep 00:00 on the key until the player resumes
		SimClock.set_paused(true)
		changed.emit("Timer paused the watch at " + DataDisplay.clock_text())


func pause_caption(normal: String) -> String:
	if deadline < 0.0:
		return normal
	return ("RESUME " if SimClock.paused else "PAUSE ") + format_time(ceili(remaining()))


func menu_items(ended: bool) -> Array:
	var items := [CdsMenus.sep(), CdsMenus.item(("Change pause timer…" if armed() else "Set pause timer…") + "  [Shift+T]", {"kind": "palette", "id": "pause_timer"}, ended)]
	if armed():
		items.append(CdsMenus.item("Clear pause timer", {"kind": "palette", "id": "clear_pause_timer"}))
	return items

class_name ObserverWatch
extends HBoxContainer
## Small, mouse-accessible watch controls for full-screen 3D. All actions
## go back to Main so pause rules, speed limits and selection stay in sync.

signal action_requested(action: String)

var display: DataDisplay
var pause_timer: PauseTimer
var buttons := {}
var _elapsed := 0.0
var _paused := -1
var _unread := -1
var _keys := ""


func _ready() -> void:
	name = "ObserverWatch"
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_right = -8.0
	offset_left = -128.0
	offset_top = -38.0
	offset_bottom = -8.0
	add_theme_constant_override("separation", 3)
	_key("observer_controls", "Hide", 50, "Hide controls [Shift+H]. Press Esc or move to the top edge to show them.")
	_key("previous_platform", "‹ Prev", 65, "Previous friendly platform [,]")
	_key("next_platform", "Next ›", 65)
	_key("find_friendly", "Find", 54, "Find a friendly platform [Shift+F]")
	_key("message_lamp", "", 110)
	_key("time_menu", "", 66)
	var pause := _key("toggle_pause", "", 112)
	for state: String in ["normal", "hover", "focus", "pressed", "hover_pressed"]:
		pause.add_theme_color_override("icon_" + state + "_color", Color.WHITE)
	visibility_changed.connect(_sync)
	hide()
	_sync()


func _key(id: String, title: String, width: float, tip := "") -> Button:
	var b := Button.new()
	b.name = id
	b.text = title
	b.custom_minimum_size.x = width
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(func() -> void: action_requested.emit(id))
	buttons[id] = b
	add_child(b)
	return b


func _sync() -> void:
	set_process(is_visible_in_tree())
	if is_visible_in_tree():
		refresh()


func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_process_frame(delta)
	Debug.time_add("ui/observer", Time.get_ticks_usec() - t0)


func _process_frame(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= 0.15:
		_elapsed = 0.0
		refresh()


func refresh() -> void:
	var clock: Button = buttons.message_lamp
	var pause: Button = buttons.toggle_pause
	var unread := display.unread_alerts if display != null else 0
	clock.text = ("● " if unread else "") + DataDisplay.clock_text()
	if unread != _unread:
		_unread = unread
		clock.tooltip_text = "%d unread alerts. Click for messages." % unread if unread else "Watch time. Click for messages."
		clock.add_theme_color_override("font_color", Color("ffe095") if unread else Color("c2edff"))
	if _paused != int(SimClock.paused):
		_paused = int(SimClock.paused)
		pause.icon = UITheme.watch_light(SimClock.paused)
	var caption := "RESUME" if SimClock.paused else "PAUSE"
	pause.text = pause_timer.pause_caption(caption) if pause_timer != null else caption
	buttons.time_menu.text = SimClock.rate_text("×") + " ▾"
	var keys := KeyCommands.pause_key() + KeyCommands.scale_keys()
	if _keys != keys:
		_keys = keys
		pause.tooltip_text = "Pause / resume [%s]" % KeyCommands.pause_key()
		buttons.next_platform.tooltip_text = "Next friendly platform [%s]" % ("Tab" if KeyCommands.classic else ".")
		buttons.time_menu.tooltip_text = "Choose time acceleration [%s] or set a pause timer" % KeyCommands.scale_keys()

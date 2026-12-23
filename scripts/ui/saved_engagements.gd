class_name SavedEngagements
extends PanelContainer
## The saved engagements, as a grey dialog over the chart: the quicksave, the autosave history and
## any saves made by hand, newest first, with what each one is and when in the battle it was taken.
## Load and save go through Main, which owns the files and the screen; this only lists and asks.

signal load_requested(path: String)
signal save_requested
signal delete_requested(path: String, generation: PackedByteArray)
signal closed

const CHECK_BUDGET_US := 4000
const DIALOG_SIZE := Vector2(760.0, 470.0)

var _list: Tree
var _detail: Label
var _load: Button
var _delete: Button
var _save: Button
var _listing: SaveGame.Listing
var _notice := ""
var _good := false


func _ready() -> void:
	set_process(false)
	hidden.connect(_stop_checking)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := StyleBoxFlat.new()
	shade.bg_color = UITheme.DIALOG_SHADE
	add_theme_stylebox_override("panel", shade)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var dialog := PanelContainer.new()
	dialog.theme_type_variation = "JfcDialog"
	dialog.custom_minimum_size = DIALOG_SIZE
	center.add_child(dialog)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	dialog.add_child(page)
	page.add_child(UITheme.dialog_header("Saved engagements", func() -> void: closed.emit(), "Ctrl+Shift+O / Esc"))
	var hint := Label.new()
	hint.text = "Quicksave Ctrl+Shift+S, quickload Ctrl+Shift+L. The battle is autosaved every %d minutes of simulated time; the newest %d autosaves are kept." % [int(SaveGame.AUTOSAVE_INTERVAL_S / 60.0), SaveGame.AUTOSAVE_KEEP]
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", UITheme.INK_DIM)
	page.add_child(hint)
	_list = Tree.new()
	_list.hide_root = true
	_list.columns = 4
	_list.column_titles_visible = true
	_list.select_mode = Tree.SELECT_ROW
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.accessibility_name = "Saved engagements"
	var titles := ["SAVE", "OPERATION", "BATTLE TIME", "SAVED"]
	for i in titles.size():
		_list.set_column_title(i, titles[i])
		_list.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT)
	_list.set_column_expand_ratio(0, 2)
	_list.set_column_expand_ratio(1, 4)
	_list.set_column_expand_ratio(2, 2)
	_list.set_column_expand_ratio(3, 2)
	_list.item_selected.connect(_refresh_detail)
	_list.item_activated.connect(func() -> void: _load_selected())
	page.add_child(_list)
	_detail = Label.new()
	_detail.custom_minimum_size.y = 36
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_detail)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	page.add_child(buttons)
	_load = _button("LOAD", _load_selected)
	_load.theme_type_variation = "PrimaryButton"
	buttons.add_child(_load)
	_save = _button("SAVE NOW", func() -> void: save_requested.emit())
	_save.tooltip_text = "Save the running engagement as a new entry"
	buttons.add_child(_save)
	_delete = _button("DELETE", _ask_delete)
	buttons.add_child(_delete)


## A deleted save cannot be brought back, so DELETE names it and asks first.
func _ask_delete() -> void:
	var h := _selected()
	if h.is_empty():
		return
	var path := str(h["path"])
	var generation: PackedByteArray = h["generation"]
	var name := "%s, %s at %s" % [str(h.get("label", h.get("slot", "this save"))), str(h.get("scenario_name", "")), str(h.get("clock_text", ""))]
	ConfirmDiscard.ask(self, "Delete saved engagement", "Delete %s? It cannot be brought back." % name, "Delete", func() -> void: delete_requested.emit(path, generation), "Keep it")


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(110, 28)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(action)
	return b


## `can_save` is false when no engagement is running (the desk, an ended battle).
func open(can_save: bool) -> void:
	_save.disabled = not can_save
	show()
	refresh()
	_list.call_deferred("grab_focus")


func refresh() -> void:
	_list.clear()
	_list.create_item()
	_load.disabled = true
	_delete.disabled = true
	_notice = ""
	_listing = null
	# A single small save is ready immediately. Defer longer checks to
	# process frames so the player can see and dismiss the dialog.
	_check_saves(0)


func _process(_delta: float) -> void:
	_check_saves(CHECK_BUDGET_US)


func _stop_checking() -> void:
	set_process(false)
	_listing = null


func _check_saves(budget_us: int) -> void:
	_detail.remove_theme_color_override("font_color")
	# The worker may still be writing the newest entry or pruning the
	# oldest one. Do not block the UI or offer a file about to disappear.
	if SaveGame.writing() != null:
		_detail.text = "Finishing autosave…"
		_listing = null
		set_process(true)
		return
	if _listing == null:
		_listing = SaveGame.Listing.new()
	if not _listing.step(budget_us):
		_detail.text = "Checking saved engagements…  %d of %d" % [_listing.checked, _listing.slots.size()]
		set_process(true)
		return
	var headers := _listing.headers
	_stop_checking()
	var root := _list.get_root()
	for h in headers:
		var item := _list.create_item(root)
		item.set_metadata(0, h)
		item.set_text(0, str(h.get("label", h.get("slot", ""))))
		item.set_text(1, str(h.get("scenario_name", "")))
		item.set_text(2, str(h.get("clock_text", "")))
		item.set_text(3, local_time_text(int(h.get("created_unix", 0)), int(Time.get_time_zone_from_system().bias)))
		for column in 4:
			item.set_tooltip_text(column, "%s\n%s" % [h.get("scenario_name", ""), h.get("note", "")])
	if root.get_child_count() > 0:
		root.get_child(0).select(0)
	_refresh_detail()
	if _notice != "":
		show_message(_notice, _good)


## When a save was made, on the player's own clock: `bias` is its offset from UTC in minutes.
static func local_time_text(unix: int, bias: int) -> String:
	return Time.get_datetime_string_from_unix_time(unix + bias * 60, true).left(16)


func _selected() -> Dictionary:
	var item := _list.get_selected()
	return item.get_metadata(0) if item != null else {}


func _refresh_detail() -> void:
	_detail.remove_theme_color_override("font_color")
	var h := _selected()
	_load.disabled = h.is_empty()
	_delete.disabled = h.is_empty()
	if h.is_empty():
		_detail.text = "No saved engagements yet." if _list.get_root().get_child_count() == 0 else "Select a save."
		return
	_detail.text = "%s, %s into the battle (%s). %s" % [h.get("scenario_name", ""), h.get("elapsed_text", ""), h.get("clock_text", ""), h.get("note", "")]
	# The rules it was fought under come back with it, whatever the player's own choice is now.
	if str(h.get("gameplay", "")) != "":
		_detail.text += "\nGameplay %s: it continues under these options." % h["gameplay"]


func _load_selected() -> void:
	var h := _selected()
	if not h.is_empty():
		load_requested.emit(str(h["path"]))


func show_message(text: String, good: bool) -> void:
	if is_processing():
		_notice = text
		_good = good
		return
	_detail.text = text
	_detail.add_theme_color_override("font_color", UITheme.INK_GREEN if good else UITheme.INK_RED)

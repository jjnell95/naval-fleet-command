class_name ObserverAngles
extends MenuButton
## Fixed views relative to the current subject. The return slot holds only
## angles and magnification. It never changes the chart hook or follows a unit.

signal requested(azimuth: float, pitch: float, zoom: float, inspection: bool)

const PREVIOUS := 10
const RESET := 11
const ABOVE := 4
const VIEWS := [
	["Port side", 270.0, 7.0],
	["Starboard side", 90.0, 7.0],
	["From ahead", 0.0, 9.0],
	["From astern", 180.0, 9.0],
	["Overhead", 180.0, WorldCamera.MAX_PITCH],
]

var rig: WorldCamera
var _previous := []
var _submerged := false
var _ashore := false


func _ready() -> void:
	name = "CameraAngles"
	text = "Angle ▾"
	tooltip_text = "Jump to a side, end or overhead view. Previous angle restores the last view and zoom."
	flat = false
	focus_mode = Control.FOCUS_NONE
	add_theme_font_override("font", UITheme.ui_font())
	custom_minimum_size = Vector2(65, 25)
	add_theme_font_size_override("font_size", 12)
	var menu := get_popup()
	for index in VIEWS.size():
		menu.add_icon_item(_icon(index), VIEWS[index][0], index)
	menu.add_separator()
	menu.add_item("Previous angle", PREVIOUS)
	menu.add_item("Reset camera", RESET)
	menu.id_pressed.connect(_choose)
	visibility_changed.connect(_close_if_hidden)
	clear_history()
	hide()


func _close_if_hidden() -> void:
	if not is_visible_in_tree():
		get_popup().hide()


func set_subject(submerged: bool, ashore: bool) -> void:
	if _submerged != submerged:
		_submerged = submerged
		get_popup().set_item_text(ABOVE, "High view" if submerged else VIEWS[ABOVE][0])
	if _ashore != ashore:
		_ashore = ashore
		var sides := ["Left side", "Right side", "From front", "From rear"]
		for i in sides.size():
			get_popup().set_item_text(i, sides[i] if ashore else VIEWS[i][0])


func clear_history() -> void:
	_previous = []
	var menu := get_popup()
	menu.set_item_disabled(menu.get_item_index(PREVIOUS), true)


func _choose(id: int) -> void:
	if not is_visible_in_tree() or rig == null or rig.mode != WorldCamera.TETHER:
		return
	var pose := []
	if id == PREVIOUS:
		pose = _previous
	elif id == RESET:
		pose = [WorldCamera.DEFAULT_AZ, WorldCamera.DEFAULT_PITCH, 1.0, false]
	elif id >= 0 and id < VIEWS.size():
		pose = [VIEWS[id][1], VIEWS[id][2], 1.0, true]
	var current := [rig.orbit_az, rig.orbit_pitch, rig.zoom, rig.inspection_view]
	if pose.is_empty() or pose == current:
		return
	_previous = current
	var menu := get_popup()
	menu.set_item_disabled(menu.get_item_index(PREVIOUS), false)
	requested.emit(pose[0], pose[1], pose[2], pose[3])


## The bow points up. The blue index sits on the viewer's side of the hull.
static func _icon(index: int) -> Texture2D:
	var hull := "<circle cx='10' cy='10' r='9' fill='#e3ebf2' stroke='#5e7486'/><path d='M10 4L12 8V15H8V8Z' fill='#182c44'/>"
	var eye := "<path d='M7 1H13L10 5Z' fill='#0379bd' transform='rotate(%d 10 10)'/>" % int(VIEWS[index][1])
	if index == ABOVE:
		eye = "<circle cx='10' cy='10' r='6.5' fill='none' stroke='#0379bd' stroke-width='1.5'/>"
	return UITheme._svg("observer-angle-%d" % index, 20, 20, hull + eye)

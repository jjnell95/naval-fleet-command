class_name SelectionGroups
extends HBoxContainer
## Mouse counterparts of the watch's nine keyboard groups. Keep IDs in the
## engagement, not unit references that would outlive a load or a landing.

signal recall_requested(number: int)

const SLOTS := 9
const KEY_WIDTH := 28
const GAP := 2

var keys: Array[Button] = []
var _occupied := 0
var _space := 0


func _ready() -> void:
	add_theme_constant_override("separation", GAP)
	var face := UITheme.bevel(Color("132a42"), true, 0.0, Color("5e7689"))
	face.face_top = Color("081b30")
	var active := UITheme.bevel(Color("226387"), true, 0.0, Color("90dafa"))
	active.face_top = Color("134564")
	var hover := UITheme.bevel(Color("327294"), false, 0.0, Color("93d4f7"))
	hover.face_top = Color("255374")
	for style in [face, active, hover]:
		style.content_margin_left = 2
		style.content_margin_right = 2
		style.content_margin_top = 1
		style.content_margin_bottom = 1
	for number in range(1, SLOTS + 1):
		var key := Button.new()
		key.text = str(number)
		key.name = "Group%d" % number
		key.focus_mode = Control.FOCUS_NONE
		key.toggle_mode = true
		key.custom_minimum_size.x = KEY_WIDTH
		key.add_theme_font_size_override("font_size", 14)
		key.add_theme_stylebox_override("normal", face)
		key.add_theme_stylebox_override("pressed", active)
		key.add_theme_stylebox_override("hover_pressed", active)
		key.add_theme_stylebox_override("hover", hover)
		key.add_theme_stylebox_override("disabled", face)
		key.add_theme_color_override("font_disabled_color", Color("8498ae"))
		key.add_theme_color_override("font_hover_color", Color.WHITE)
		key.add_theme_color_override("font_hover_pressed_color", Color("ffed9d"))
		key.add_theme_color_override("font_color", Color("d3ecff"))
		key.add_theme_color_override("font_pressed_color", Color("ffdf77"))
		key.pressed.connect(func() -> void: recall_requested.emit(number))
		add_child(key)
		keys.append(key)
		key.hide()
	hide()


static func by_id(chart: TacticalMap) -> Dictionary:
	var units := {}
	for u: Unit in chart._own_units():
		units[u.id] = u
	return units


## The player chooses the lead by selecting it first. Roster order can be
## quite different. Unavailable members keep their original place in the save.
static func resolve(ids: Array, available: Dictionary) -> Array[Unit]:
	var added := {}
	var result: Array[Unit] = []
	for id in ids:
		if available.has(id) and not added.has(id):
			result.append(available[id])
			added[id] = true
	return result


static func _caption(units: Array[Unit], total: int) -> String:
	if units.is_empty():
		return "Unavailable  ·  0/%d" % total
	var lead := units[0].callsign
	if lead.length() > 36:
		lead = lead.left(35) + "…"
	if units.size() < total:
		return "%s  ·  %d/%d available" % [lead, units.size(), total]
	return lead if total == 1 else "%s  ·  %d platforms" % [lead, total]


static func menu_items(groups: Dictionary, chart: TacticalMap) -> Array:
	var rows := []
	var replace := []
	var clear := []
	var available := by_id(chart)
	var can_store := chart.selected.any(func(u: Unit) -> bool: return u.alive and u.faction == chart.player_faction)
	for number in range(1, SLOTS + 1):
		var store := {"kind": "store_group", "number": number}
		var ids: Array = groups.get(number, [])
		var shortcut := "  [Ctrl+%d]" % number
		if ids.is_empty():
			rows.append(CdsMenus.item("%d    Save selection here%s" % [number, shortcut], store, not can_store,
				"Select friendly platforms in lead order, then save the group."))
			continue
		var units := resolve(ids, available)
		var caption := "%d    %s" % [number, _caption(units, ids.size())]
		var recall := "  [%s%d]" % ["" if KeyCommands.classic else "Alt+", number]
		rows.append(CdsMenus.item(caption + recall, {"kind": "recall_group", "number": number}, units.is_empty(),
			"Select and frame the available members in saved order.", int(not units.is_empty() and units == chart.selected)))
		replace.append(CdsMenus.item(caption + shortcut, store))
		clear.append(CdsMenus.item(caption, {"kind": "clear_group", "number": number}))
	if not clear.is_empty():
		rows.append(CdsMenus.sep())
		rows.append(CdsMenus.submenu("Replace with selection", replace, not can_store))
		rows.append(CdsMenus.submenu("Clear saved group", clear))
	rows.append(CdsMenus.sep())
	rows.append(CdsMenus.item("Fleet operations  [J]", {"kind": "palette", "id": "fleet_operations"}))
	return rows


func refresh(groups: Dictionary, chart: TacticalMap) -> void:
	if groups.is_empty() and _occupied == 0:
		return
	var available := by_id(chart) if not groups.is_empty() else {}
	_occupied = 0
	for i in keys.size():
		var ids: Array = groups.get(i + 1, [])
		if ids.is_empty():
			continue
		_occupied |= 1 << i
		var units := resolve(ids, available)
		var key := keys[i]
		key.disabled = units.is_empty()
		key.set_pressed_no_signal(not units.is_empty() and units == chart.selected)
		key.tooltip_text = "Group %d  ·  %s\nSelect and centre. Open Groups to replace or clear." % [i + 1, _caption(units, ids.size())]
	fit(_space)


## Only the quick keys give way. Every slot is always available in Groups.
func fit(pixels: int) -> void:
	_space = pixels
	var remaining := pixels
	var shown := 0
	for i in keys.size():
		var key := keys[i]
		var width := ceili(key.get_combined_minimum_size().x)
		key.visible = (_occupied & (1 << i)) != 0 and width <= remaining
		if key.visible:
			shown += 1
			remaining -= width + GAP
	visible = shown > 0

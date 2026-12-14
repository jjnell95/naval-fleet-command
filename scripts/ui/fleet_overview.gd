class_name FleetOverview
extends RefCounted
## A compact badge represents a whole, close group of surface ships. A ship
## apart from the group stays individually visible. Never aggregate contacts.

## Larger selections use paged reports and a fleet summary. Avoid painting a
## separate automatic preview for each item over the same patch of chart.
const DETAIL_LIMIT := 20
const MIN_FLEET := 49
const MAX_PPN := 2.5
const MAX_SPREAD_PX := 26.0
const BADGE := Vector2(26.0, 18.0)


static func active(count: int, ppn: float) -> bool:
	return count >= MIN_FLEET and ppn <= MAX_PPN


static func own(units: Array[Unit], ppn: float) -> Dictionary:
	var groups := {}
	if not active(units.size(), ppn):
		return groups
	var visible := {}
	for u in units:
		visible[u] = true
	var apart := {}
	for u in units:
		if u.spec.domain != "surface" or not u.in_formation() or u.awaiting_rescue > 0:
			continue
		var guide := u.formation_leader
		if not visible.has(guide) or guide.awaiting_rescue > 0 or guide.in_formation() or guide.faction != u.faction or guide.spec.domain != "surface":
			continue
		if SubmarineComms.reported_position(u).distance_to(SubmarineComms.reported_position(guide)) * ppn > MAX_SPREAD_PX:
			apart[guide] = true
		if not groups.has(guide):
			groups[guide] = [guide]
		groups[guide].append(u)
	for guide: Unit in groups.keys():
		if apart.has(guide) or groups[guide].size() < 3:
			groups.erase(guide)
	return groups


## The editor draws both draft fleets. Keys are document indexes, not live units.
static func draft(units: Array, markers: PackedVector2Array, ppn: float) -> Dictionary:
	var groups := {}
	if not active(units.size(), ppn):
		return groups
	var indexes := {}
	for i in units.size():
		indexes[units[i].get("callsign", "")] = i
	var apart := {}
	for i in units.size():
		var row: Dictionary = units[i]
		var leader := str(row.get("formation_leader", ""))
		if leader.is_empty() or not indexes.has(leader):
			continue
		var guide: int = indexes[leader]
		if units[guide].has("formation_leader") or units[guide].get("faction") != row.get("faction"):
			continue
		var spec := DataDB.platform(row.get("platform", ""))
		if spec == null or spec.domain != "surface":
			continue
		if markers[i].distance_to(markers[guide]) > MAX_SPREAD_PX:
			apart[guide] = true
		if not groups.has(guide):
			groups[guide] = [guide]
		groups[guide].append(i)
	for guide: int in groups.keys():
		if apart.has(guide) or groups[guide].size() < 3:
			groups.erase(guide)
	return groups


static func members(groups: Dictionary) -> Dictionary:
	var by_member := {}
	for guide in groups:
		for member in groups[guide]:
			by_member[member] = guide
	return by_member


static func badge_rect(at: Vector2) -> Rect2:
	return Rect2(at.round() - BADGE * 0.5, BADGE)


static func draw_badge(canvas: CanvasItem, at: Vector2, count: int, color: Color, font: Font, hooked: bool) -> void:
	var rect := badge_rect(at)
	var ink := Color("061a2e")
	canvas.draw_rect(rect.grow(1.0), ink)
	canvas.draw_rect(rect, ink.lerp(color, 0.12))
	canvas.draw_rect(rect, color, false, 1.0)
	canvas.draw_rect(Rect2(rect.position + Vector2(3, -3), Vector2(rect.size.x - 6, 1)), color)
	canvas.draw_string(font, rect.position + Vector2(0, 13), "×%d" % count, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 11 if count < 100 else 9, color.lightened(0.3))
	if hooked:
		MapSymbols.draw_brackets(canvas, at.round(), Color.WHITE, 34)

class_name FleetLayout
extends RefCounted
## The Fleet Builder divides a large force into independently selectable groups.
## Lay out each group in its own patch of chart, starting with the flagship at
## the requested opening position. The first row expands alternately to either
## side. Further rows extend back, away from the other fleet.

const SINGLE_GROUP_LIMIT := 48
const GROUP_SIZE := 10
const GROUP_SPACING := 40.0
const MAX_CARRIERS := 10
const MAX_BOATS := 48


static func group_count(count: int) -> int:
	return 1 if count <= SINGLE_GROUP_LIMIT else ceili(float(count) / GROUP_SIZE)


## Number the hulls by group. Distribute spare slots among the first groups
## so even 51 ships have a useful final group. Assign carriers to the lead
## positions first, then to the second slot of each group as needed.
static func stations(count: int, carriers: int, pattern: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var groups := group_count(count)
	var width := ceili(sqrt(float(groups))) | 1
	var base := floori(float(count) / groups)
	for group in groups:
		var number := base + int(group < count % groups)
		var column := group % width
		var side := ceili(column * 0.5) * (1 if column % 2 else -1)
		var center := Vector2(side, -floori(float(group) / width)) * GROUP_SPACING
		var first := out.size()
		for slot in number:
			var offset := Vector2.ZERO if slot == 0 else Formation.offset_for(slot - 1, pattern)
			out.append({"guide": first, "center": center, "offset": offset, "carrier": slot * groups + group < carriers})
	return out


## For a long list of independent boats, use the spaces between the groups.
## Small recipes keep their original opening positions and seed sequence.
static func boat_offset(index: int, count: int, boats: int, draw: float) -> Vector2:
	var groups := group_count(count)
	if groups == 1 and boats <= 12:
		return Vector2(draw, 22 + index * 7)
	var width := maxi(2, (ceili(sqrt(maxi(groups, boats))) | 1) - 1)
	var depth := floori(float(index) / width) + 0.5
	var lane := float(index % width) - (width - 1) * 0.5
	return Vector2(-depth * GROUP_SPACING + draw * 0.25, lane * GROUP_SPACING)


## Preserve the requested width when it fits. The editor and bridge both
## frame the smaller dimension, so include the outermost unit on either axis.
static func fit_chart(chart: Dictionary, units: Array) -> void:
	var radius := 0.0
	for unit: Dictionary in units:
		var p: Array = unit.position_nm
		radius = maxf(radius, maxf(absf(p[0]), absf(p[1])))
	chart["extent_nm"] = maxf(chart["extent_nm"], ceilf(radius * 2.16))

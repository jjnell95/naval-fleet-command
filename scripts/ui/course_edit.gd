class_name CourseEdit
extends RefCounted
## A chart edit refers to a particular copy of a displayed route. The simulation
## may advance or replace it while the menu is open or a turn is being dragged.

const MAX_CORNERS := 16
const HANDLE_RADIUS := 10.0
const MIN_HANDLE_SPAN := 64.0


static func editable(u: Unit) -> bool:
	return u != null and u.has_route() and SubmarineComms.connected(u) \
		and u.attack_track == null and u.investigation_track == null \
		and not u.in_formation() and u.station_mission_id < 0 \
		and UnitManager.can_accept_order(u, Order.clear_waypoints())


## A coastal approach to the first corner is sailed once, outside the circuit.
static func approach_size(u: Unit) -> int:
	if not u.patrol_active or u.station_route.is_empty():
		return 0
	return maxi(0, u.waypoints.size() - u.station_route.size())


static func capture(u: Unit, index: int, insert := false) -> Dictionary:
	return {"unit": u, "index": index, "insert": insert, "route": u.waypoints.duplicate(),
		"generation": u.order_generation, "patrol": u.patrol_active, "approach": approach_size(u)}


static func current(edit: Dictionary) -> bool:
	var u: Unit = edit["unit"]
	return u.alive and SubmarineComms.connected(u) and u.order_generation == edit["generation"] \
		and u.waypoints == edit["route"] and u.patrol_active == edit.get("patrol", u.patrol_active) \
		and approach_size(u) == int(edit.get("approach", 0))


## Transit legs end at W1, W2, ... . A patrol adds a corner after each
## waypoint, including on the closing leg from the last corner back to W1.
static func can_insert(u: Unit, index: int) -> bool:
	if not editable(u):
		return false
	if not u.patrol_active:
		return index >= 0 and index < u.waypoints.size()
	var start := approach_size(u)
	return index > start and index <= u.waypoints.size() and u.waypoints.size() - start < MAX_CORNERS


static func candidate(u: Unit, index: int, at: Vector2, insert: bool) -> Array[Vector2]:
	var start := approach_size(u)
	var route := u.waypoints.slice(start)
	if insert:
		route.insert(index - start, at)
	else:
		route[index - start] = at
	return route


static func neighbors(edit: Dictionary) -> Array[Vector2]:
	var u: Unit = edit["unit"]
	var index: int = edit["index"]
	var route: Array[Vector2] = edit["route"]
	var approach := int(edit.get("approach", 0))
	var patrol := bool(edit.get("patrol", u.patrol_active))
	var result: Array[Vector2] = [route[index - 1] if index > approach else SubmarineComms.reported_position(u)]
	var next := index if edit.get("insert", false) else index + 1
	if next < route.size():
		result.append(route[next])
	elif patrol:
		result.append(route[approach])
	if index == approach and patrol:
		result.append(route[-1])
	return result


## Position the edit card in the first free quadrant. At an edge of the chart
## it may have to cross a line. Prefer a crossing to hiding a waypoint.
static func card_rect(cursor: Vector2, extent: Vector2, available: Vector2, ends: PackedVector2Array) -> Rect2:
	var best := Rect2()
	var penalty := 1000
	var limit := (available - extent - Vector2(2, 2)).max(Vector2(2, 2))
	for side: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		var pos := cursor + Vector2(13, 13) * side
		if side.x < 0:
			pos.x -= extent.x
		if side.y < 0:
			pos.y -= extent.y
		var box := Rect2(pos.clamp(Vector2(2, 2), limit).round(), extent)
		var score := 100 if box.grow(8).has_point(cursor) else 0
		for point in ends:
			if box.grow(14).has_point(point):
				score += 10
			elif _crosses(box, cursor, point):
				score += 1
		if score < penalty:
			penalty = score
			best = box
			if score == 0:
				break
	return best


static func _crosses(box: Rect2, a: Vector2, b: Vector2) -> bool:
	var ne := Vector2(box.end.x, box.position.y)
	var sw := Vector2(box.position.x, box.end.y)
	for corner: Vector2 in [ne, sw]:
		if Geometry2D.segment_intersects_segment(a, b, corner, box.position) != null or Geometry2D.segment_intersects_segment(a, b, corner, box.end) != null:
			return true
	return false

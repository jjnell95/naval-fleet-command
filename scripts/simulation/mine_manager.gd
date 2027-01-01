class_name MineManager
extends Node
## Mine warfare: the fields a scenario lays, what sets a mine off, who has found which, and the
## hunting, sweeping and neutralising that opens a lane through them.
##
## * A mine is a place, a depth and a firing mechanism. A contact mine has to be touched by a hull
##   deep enough to reach it. An influence mine, moored or on the bottom, listens for a ship, so a
##   big fast one is far likelier to fire it than a small slow one.
## * Nobody sees a mine. A side knows of one when a hunter's sonar, or an ordinary warship pinging
##   her way ahead dead slow, has found it. The rest of the field stays unknown, and searched water
##   is recorded so the commander can judge the gap. No count of what is left is ever reported.
## * A ship steers round the mines her side has charted by herself.
## * Clearance is a standing patrol (Order.mine_clearance): lanes laid across a box at hunting
##   speed. On it a hunter neutralises what she finds and a sweep sets off what it passes over.
##
## Ranges, chances, damage and rates are GAMEPLAY_ESTIMATE. Kinds follow public descriptions only.

signal mine_struck(unit: Unit, mine: NavalMine)
signal mine_found(mine: NavalMine, by: Unit)
signal mine_cleared(mine: NavalMine, by: Unit, how: String)  # "neutralised" | "swept"
signal neutralisers_spent(unit: Unit)
signal danger_entered(unit: Unit, area: Dictionary)

const KINDS := {
	"contact": {"name": "Moored contact mine", "damage": 55.0, "reach_m": 3.0, "clarity": 1.0},
	"moored": {"name": "Moored influence mine", "damage": 70.0, "reach_m": 40.0, "clarity": 0.9},
	"bottom": {"name": "Bottom influence mine", "damage": 80.0, "reach_m": 50.0, "clarity": 0.45},
}
const MAX_PER_FIELD := 100
const MAX_MINES := 300
## A bottom mine is no use to anyone in deeper water than this: the loader moors it instead.
const BOTTOM_LIMIT_M := 70.0
const STEP_S := 1.0
const HULL_BEAM_RATIO := 0.125
const HULL_DRAFT_RATIO := 0.045
const SUB_REACH_M := 10.0  # a boat meets a mine within this of its depth
const FIRE_CHANCE := 0.75  # a large hull at fifteen knots passing inside an influence mine's reach

## Finding one a second, at the best of the set's range and clarity.
const HUNT_RATE := 0.05
const SONAR_RATE := 0.012
const SONAR_REACH_NM := 0.35  # a hull sonar pinging ahead for moored mines
const SONAR_SPEED_KN := 10.0
const HUNT_ALTITUDE_M := 100.0
const SWEEP_CHANCE := 0.6  # a pass; an influence mine can be set to let several ships go by
const NEUTRALISE_REACH_NM := 0.8
const NEUTRALISE_S := 75.0
const NEUTRALISE_CHANCE := 0.9
## How far ahead a hull looks for charted mines and how wide a berth she gives them.
const LOOKAHEAD_NM := 0.6
const BERTH_NM := 0.06
const SWERVES: Array[float] = [0.0, 10.0, -10.0, 20.0, -20.0, 30.0, -30.0, 45.0, -45.0, 60.0, -60.0]
const CELL_NM := 0.2  # the grid searched water is recorded on
const STRIKE_AREA_NM := 1.0

var unit_manager: UnitManager
var weapon_manager: WeaponManager
var mines: Array[NavalMine] = []
## What each side has been told: {faction, rect, label}. A reported field, or the water round a ship
## that has just been mined. `warned` holds the ids of units already called on entering it.
var danger_areas: Array[Dictionary] = []
var searched: Dictionary = {}  # faction -> {Vector2i cell: true}
var rng := RandomNumberGenerator.new()
var revision := 0  # the charted picture changed; the chart redraws from it
var _accum := 0.0


func clear() -> void:
	mines.clear()
	danger_areas.clear()
	searched.clear()
	_accum = 0.0
	revision += 1


# --- Laying ----------------------------------------------------------------------------------

## Lays the scenario's fields. Each is a box of `rows` by `columns`; `scatter` (0 to 1) moves every
## mine about its own cell by that share of the spacing (1, the default, is anywhere in it; less
## leaves a clean lane between every two rows, which a ship on a straight course can find), drawn from the engagement's seed, so a replay of the
## same mission does not hand the player the same gaps.
func lay(scenario: Dictionary, seed_value: int) -> void:
	clear()
	rng.seed = seed_value
	var next := 1
	for field: Dictionary in scenario.get("minefields", []):
		var rect := field_rect(field)
		var rows := int(field.get("rows", 1))
		var columns := int(field.get("columns", 1))
		var spacing := rect.size / Vector2(columns, rows)
		var scatter := clampf(float(field.get("scatter", 1.0)), 0.0, 1.0)
		var side := str(field.get("faction", "RED"))
		for row in rows:
			for column in columns:
				var jitter := Vector2(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5)) * scatter
				var at := rect.position + (Vector2(column, row) + Vector2(0.5, 0.5) + jitter) * spacing
				if Terrain.is_land(at):
					continue
				var mine := NavalMine.new()
				mine.id = next
				next += 1
				mine.field_id = str(field.get("id", "field"))
				mine.faction = side
				mine.position = at
				mine.kind = str(field.get("kind", "contact"))
				var floor_m := Bathymetry.depth_at(at)
				if mine.kind == "bottom" and floor_m > BOTTOM_LIMIT_M:
					mine.kind = "moored"
				mine.depth_m = float(field.get("depth_m", 4.0 if mine.kind == "contact" else 15.0))
				if mine.kind == "bottom":
					mine.depth_m = floor_m if floor_m > 0.0 else float(field.get("depth_m", 40.0))
				elif floor_m > 0.0:
					mine.depth_m = minf(mine.depth_m, floor_m)
				mine.charted[side] = 0.0
				mines.append(mine)
		if field.has("reported_to"):
			var told: Array = field.get("reported_nm", [])
			danger_areas.append({"faction": str(field["reported_to"]), "label": str(field.get("label", "REPORTED MINES")),
				"rect": pair_rect(told) if told.size() == 2 else rect, "warned": []})


static func pair_rect(corners: Array) -> Rect2:
	var a := Vector2(corners[0][0], corners[0][1])
	return Rect2(a, Vector2(corners[1][0], corners[1][1]) - a).abs()


static func field_rect(field: Dictionary) -> Rect2:
	return pair_rect(field.get("corners_nm", [[0, 0], [0, 0]]))


## Why the scenario's fields cannot be laid, or "". Asked by the editor and before any launch.
static func problem(fields: Variant) -> String:
	if not fields is Array:
		return "minefields must be an array"
	var total := 0
	var ids := {}
	for field: Variant in fields:
		if not field is Dictionary:
			return "Each minefield must be an object"
		var id: Variant = field.get("id")
		if not id is String or (id as String).strip_edges().is_empty() or ids.has(id):
			return "Every minefield needs a unique id"
		ids[id] = true
		if not field.get("faction", "RED") is String or not field.get("reported_to", "") is String or not field.get("label", "") is String:
			return "Minefield %s needs text for its side and label" % id
		if not KINDS.has(field.get("kind", "contact")):
			return "Minefield %s needs contact, moored or bottom mines" % id
		for key: String in ["corners_nm", "reported_nm"]:
			if key == "reported_nm" and not field.has(key):
				continue
			if not _corners(field.get(key)):
				return "Minefield %s needs two different corners" % id
		for key: String in ["rows", "columns"]:
			var n: Variant = field.get(key)
			if not _number(n) or float(n) != floorf(float(n)) or float(n) < 1 or float(n) > MAX_PER_FIELD:
				return "Minefield %s needs whole numbers of rows and columns" % id
		for key: String in ["depth_m", "scatter"]:
			if field.has(key) and (not _number(field[key]) or float(field[key]) < 0.0):
				return "Minefield %s needs a valid %s" % [id, key.trim_suffix("_m")]
		var count := int(field["rows"]) * int(field["columns"])
		if count > MAX_PER_FIELD:
			return "Minefield %s can hold up to %d mines" % [id, MAX_PER_FIELD]
		total += count
	return "A mission can lay up to %d mines" % MAX_MINES if total > MAX_MINES else ""


static func _number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))


static func _corners(value: Variant) -> bool:
	if not value is Array or value.size() != 2:
		return false
	for corner: Variant in value:
		if not corner is Array or corner.size() != 2 or not _number(corner[0]) or not _number(corner[1]):
			return false
	return pair_rect(value).has_area()


# --- What a platform can do ------------------------------------------------------------------

static func capable(u: Unit) -> bool:
	return u != null and (u.spec.mine_hunt_nm > 0.0 or u.spec.mine_sweep_nm > 0.0)


## The width one pass covers, a little under the set's full reach so neighbouring lanes overlap.
static func lane_width_nm(spec: PlatformSpec) -> float:
	return maxf(2.0 * maxf(spec.mine_hunt_nm, spec.mine_sweep_nm) * 0.85, 0.1)


## Whether her sensors are working: fast or high, a sonar body or a sled is no use.
static func working(u: Unit) -> bool:
	if not capable(u) or not u.is_engageable() or u.speed_kn > u.spec.mine_speed_kn + 2.0:
		return false
	return not u.is_aircraft() or (u.airborne() and u.altitude_m <= HUNT_ALTITUDE_M)


## An ordinary warship feeling her way: active sonar, dead slow.
static func pinging_ahead(u: Unit) -> bool:
	return u.active_sonar_on and not u.is_aircraft() and u.speed_kn <= SONAR_SPEED_KN and not u.submerged() and u.component("sensors") > 0.3


static func clearance_rejection(u: Unit, route: Array[Vector2]) -> String:
	if not capable(u):
		return "No mine countermeasures aboard"
	if not u.alive or not u.is_engageable() or (u.is_aircraft() and (not u.airborne() or u.returning or u.tanking_on != null)):
		return "Must be deployed and available for tasking"
	if route.size() < 2 or route.size() > Order.MAX_MINE_LANES * 2:
		return "Choose a larger area to clear"
	for i in route.size():
		var p := route[i]
		if not p.is_finite():
			return "Invalid clearance area"
		if u.needs_sea_room() and (Terrain.is_land(p) or Terrain.first_land_contact(p, route[(i + 1) % route.size()]) >= 0.0):
			return "The lanes cross land"
	if u.needs_sea_room() and not Terrain.reachable_by_sea(u.position, route[0]):
		return "No sea route to this area"
	return ""


# --- The second-by-second work ---------------------------------------------------------------

func tick(dt: float, now: float) -> void:
	if mines.is_empty() and danger_areas.is_empty():
		return
	_accum += dt
	while _accum >= STEP_S - 1e-6:
		_accum -= STEP_S
		_step(now)


func _step(now: float) -> void:
	var box := Rect2()
	var live: Array[NavalMine] = []
	for mine in mines:
		if mine.live():
			box = Rect2(mine.position, Vector2.ZERO) if live.is_empty() else box.expand(mine.position)
			live.append(mine)
	box = box.grow(1.5)
	# The list is copied: a strike can sink a ship and change the roster under the loop.
	for u: Unit in unit_manager.tick_roster().active.duplicate():
		if not u.alive or u.spec.max_speed_kn <= 0.0:
			continue
		var afloat := u.needs_sea_room()
		if afloat:
			_warn(u)
		elif not capable(u) or not u.airborne():
			continue
		if u.clearing_mines() and u.is_aircraft() and u.patrol_legs_completed == 0 and not u.waypoints.is_empty():
			# Out to the first lane at transit speed, and the gear in the water once she is there.
			u.ordered_speed_kn = u.station_speed_kn if u.position.distance_to(u.waypoints[0]) < 1.0 else u.spec.cruise_speed_kn
		var hunting := working(u)
		if hunting:
			_mark_searched(u)
		if live.is_empty() or not box.has_point(u.position):
			u.mine_swerve_deg = 0.0
			continue
		_search(u, live, hunting, now)
		if afloat:
			_meet(u, live)
			if u.alive:
				u.mine_swerve_deg = swerve(u, live)
		if u.alive and u.clearing_mines():
			_clear(u, live, hunting)


## The step a hull has just taken, against every live mine it could have reached on it.
func _meet(u: Unit, live: Array[NavalMine]) -> void:
	var to := u.position
	var from := to - Geo.heading_to_vector(u.heading_deg) * Geo.knots_to_nm_per_s(u.speed_kn) * STEP_S
	var draft := u.spec.length_m * HULL_DRAFT_RATIO
	for mine in live:
		if not mine.live() or mine.faction == u.faction:
			continue
		var kind: Dictionary = KINDS[mine.kind]
		var reach_m := u.spec.length_m * HULL_BEAM_RATIO * 0.5 + float(kind["reach_m"])
		var off_m := Geometry2D.get_closest_point_to_segment(mine.position, from, to).distance_to(mine.position) * 1852.0
		if off_m > reach_m:
			if off_m > reach_m * 4.0:
				mine.passed.erase(u.id)
			continue
		if mine.passed.has(u.id):
			continue
		mine.passed[u.id] = true
		var chance := 1.0
		if mine.kind == "contact":
			chance = 1.0 if (absf(u.depth_m - mine.depth_m) <= SUB_REACH_M if u.submerged() else draft >= mine.depth_m) else 0.0
		else:
			chance = FIRE_CHANCE * influence(u)
		if rng.randf() < chance:
			_strike(u, mine)
			if not u.alive:
				return


## How loudly a hull speaks to an influence mine: size, and the speed she is making.
static func influence(u: Unit) -> float:
	var size := clampf(u.spec.length_m / 150.0, 0.1, 1.3)
	return minf(size * clampf(0.35 + 0.65 * u.speed_kn / 15.0, 0.35, 1.3), 1.3)


func _strike(u: Unit, mine: NavalMine) -> void:
	mine.state = NavalMine.State.SPENT
	revision += 1
	danger_areas.append({"faction": u.faction, "label": "MINE STRIKE",
		"rect": Rect2(mine.position, Vector2.ZERO).grow(STRIKE_AREA_NM), "warned": [u.id]})
	var sunk := Damage.apply(u, float(KINDS[mine.kind]["damage"]) * rng.randf_range(0.8, 1.2), "mine", mine.faction)
	mine_struck.emit(u, mine)
	if sunk:
		weapon_manager.unit_destroyed.emit(u, mine.faction)


func _search(u: Unit, live: Array[NavalMine], hunting: bool, now: float) -> void:
	var reach := u.spec.mine_hunt_nm if hunting else 0.0
	var rate := HUNT_RATE
	var sonar := reach <= 0.0 and pinging_ahead(u)
	if sonar:
		reach = SONAR_REACH_NM
		rate = SONAR_RATE
	if reach <= 0.0:
		return
	for mine in live:
		if mine.known_to(u.faction) or (sonar and mine.kind == "bottom") or mine.position.distance_to(u.position) > reach:
			continue
		if rng.randf() < rate * float(KINDS[mine.kind]["clarity"]):
			mine.charted[u.faction] = now
			revision += 1
			mine_found.emit(mine, u)


## A sweep sets off, harmlessly astern, what it is towed over. A hunter sends a neutraliser to the
## nearest charted mine in reach, one at a time.
func _clear(u: Unit, live: Array[NavalMine], hunting: bool) -> void:
	if not hunting:
		return
	if u.spec.mine_sweep_nm > 0.0:
		for mine in live:
			if not mine.live() or mine.faction == u.faction or not u.spec.mine_sweep_kinds.has(mine.kind):
				continue
			var off := mine.position.distance_to(u.position)
			if off > u.spec.mine_sweep_nm:
				if off > u.spec.mine_sweep_nm * 3.0:
					mine.swept_by.erase(u.id)
				continue
			if mine.swept_by.has(u.id):
				continue
			mine.swept_by[u.id] = true
			if rng.randf() < SWEEP_CHANCE:
				mine.state = NavalMine.State.SPENT
				mine.charted[u.faction] = mine.charted.get(u.faction, 0.0)
				revision += 1
				mine_cleared.emit(mine, u, "swept")
	if u.mine_neutralisers <= 0:
		return
	var nearest: NavalMine
	var best := NEUTRALISE_REACH_NM
	for mine in live:
		if mine.live() and mine.faction != u.faction and mine.known_to(u.faction):
			var d := mine.position.distance_to(u.position)
			if d < best:
				best = d
				nearest = mine
	if nearest == null:
		u.mine_work_s = 0.0
		return
	u.mine_work_s += STEP_S
	if u.mine_work_s < NEUTRALISE_S:
		return
	u.mine_work_s = 0.0
	u.mine_neutralisers -= 1
	if rng.randf() < NEUTRALISE_CHANCE:
		nearest.state = NavalMine.State.NEUTRALISED
		revision += 1
		mine_cleared.emit(nearest, u, "neutralised")
	if u.mine_neutralisers <= 0:
		neutralisers_spent.emit(u)


## Degrees off her course that take her clear of the mines her side has charted, trying the
## smallest turn first. Boxed in, she takes the course that gives the widest berth.
static func swerve(u: Unit, live: Array[NavalMine]) -> float:
	if u.speed_kn < 0.5:
		return 0.0
	var near: Array[Vector2] = []
	var berth := BERTH_NM + u.spec.length_m * HULL_BEAM_RATIO * 0.5 / 1852.0
	for mine in live:
		if mine.live() and mine.known_to(u.faction) and mine.position.distance_to(u.position) <= LOOKAHEAD_NM:
			near.append(mine.position)
	if near.is_empty():
		return 0.0
	var course := u.evasion_course_deg if u.evasion_remaining_s > 0.0 else u.ordered_heading_deg
	var widest := 0.0
	var answer := 0.0
	for turn in SWERVES:
		var ahead := u.position + Geo.heading_to_vector(course + turn) * LOOKAHEAD_NM
		var room := INF
		for at in near:
			# A mine already abeam or astern is being left, whatever course she steers.
			if (at - u.position).dot(ahead - u.position) <= 0.0:
				continue
			room = minf(room, Geometry2D.get_closest_point_to_segment(at, u.position, ahead).distance_to(at))
		if room >= berth:
			return turn
		if room > widest:
			widest = room
			answer = turn
	return answer


func _warn(u: Unit) -> void:
	for area in danger_areas:
		if area["faction"] != u.faction or area["warned"].has(u.id) or not (area["rect"] as Rect2).has_point(u.position):
			continue
		area["warned"].append(u.id)
		danger_entered.emit(u, area)


func _mark_searched(u: Unit) -> void:
	if not searched.has(u.faction):
		searched[u.faction] = {}
	var cells: Dictionary = searched[u.faction]
	var reach := maxf(u.spec.mine_hunt_nm, u.spec.mine_sweep_nm)
	var span := ceili(reach / CELL_NM)
	var home := Vector2i((u.position / CELL_NM).floor())
	for y in range(home.y - span, home.y + span + 1):
		for x in range(home.x - span, home.x + span + 1):
			var cell := Vector2i(x, y)
			if cells.has(cell) or ((Vector2(cell) + Vector2(0.5, 0.5)) * CELL_NM).distance_to(u.position) > reach:
				continue
			# Only water someone has reason to search is worth remembering.
			if _suspect((Vector2(cell) + Vector2(0.5, 0.5)) * CELL_NM, u):
				cells[cell] = true
				revision += 1


func _suspect(at: Vector2, u: Unit) -> bool:
	if u.clearing_mines():
		var box := Rect2(u.station_route[0], Vector2.ZERO)
		for corner in u.station_route:
			box = box.expand(corner)
		if box.grow(lane_width_nm(u.spec) * 0.5).has_point(at):
			return true
	for area in danger_areas:
		if area["faction"] == u.faction and (area["rect"] as Rect2).has_point(at):
			return true
	return false


## The live mines a side has charted, for its chart and its captains.
func charted_by(side: String) -> Array[NavalMine]:
	var out: Array[NavalMine] = []
	for mine in mines:
		if mine.known_to(side):
			out.append(mine)
	return out

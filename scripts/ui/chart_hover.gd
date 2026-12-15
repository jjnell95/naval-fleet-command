class_name ChartHover
extends RefCounted
## Screen positions and displayed reports from one plot, for pointer feedback
## only. Clicks, edits and orders always query the live picture. No lookup in
## this index can reveal a contact outside the commander's plotted reports.

var groups := {}
var units: Array[Unit] = []
var routes: Array[Unit] = []
var reports: Array[Track] = []
var positions := PackedVector2Array()
var stations: Dictionary[Unit, Vector2] = {}
var _center := Vector2.ZERO
var _ppn := 0.0
var _time := -1.0
var _size := Vector2.ZERO
var _manager := 0
var _tracks := 0
var _count := 0
var _side := ""


func clear() -> void:
	groups = {}
	units.clear()
	routes.clear()
	reports.clear()
	positions.clear()
	stations.clear()
	_manager = 0


func begin(chart: TacticalMap) -> void:
	clear()
	_size = chart.size
	_center = chart.center_nm
	_ppn = chart.ppn
	_time = SimClock.sim_time
	_manager = chart.unit_manager.get_instance_id()
	_tracks = chart.track_manager.get_instance_id() if chart.track_manager != null else 0
	_count = chart.unit_manager.units.size()
	_side = chart.player_faction


func matches(chart: TacticalMap) -> bool:
	return _manager != 0 and chart.unit_manager != null and chart.unit_manager.get_instance_id() == _manager \
			and (chart.track_manager.get_instance_id() if chart.track_manager != null else 0) == _tracks \
			and chart.player_faction == _side and chart.unit_manager.units.size() == _count and chart.size == _size \
			and chart.ppn == _ppn and chart.center_nm == _center and SimClock.sim_time == _time


func add(unit: Unit, at: Vector2) -> void:
	units.append(unit)
	positions.append(at)


## Preserve roster order so a tie under the pointer resolves the same way as a click.
func near(at: Vector2) -> Array[Unit]:
	var candidates: Array[Unit] = []
	for i in positions.size():
		if positions[i].distance_squared_to(at) <= TacticalMap.CLICK_RADIUS_PX * TacticalMap.CLICK_RADIUS_PX and units[i].alive:
			candidates.append(units[i])
	return candidates


func escort_at(at: Vector2) -> Dictionary:
	for u: Unit in stations:
		if u.alive and u.station_leader != null and u.station_leader.alive and stations[u].distance_squared_to(at) <= 81.0:
			return {"mode": TacticalMap.DragMode.ESCORT, "unit": u}
	return {}

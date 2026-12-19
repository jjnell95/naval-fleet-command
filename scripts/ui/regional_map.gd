class_name RegionalMap
extends Control
## The regional display: the whole battle space in one square pane, drawn from the same rasters and
## coastline as the tactical chart but darker and less saturated, so the eye reads it as context.
## Own units and held contacts are 4 px dots, the tactical chart's view is a magenta rectangle, and
## each own radiating radar's horizon is a translucent disc.
##
## Click a dot to centre the tactical chart on its report, drag the rectangle to pan, or click
## open water outside the rectangle to jump there. Wheel to zoom the tactical chart.
## Right-click sends the hooked platforms there. Hold Shift to append a leg.

## A line for the radio net's advice, when a right-click could not send the hook anywhere.
signal advice(text: String)

const COL_VIEW := Color("dc59d4")
const COL_VIEW_EDGE := Color("170b26")
const COL_HOOK := Color.WHITE
const COL_MARK := Color("ffe09b")
const DOT_RADIUS := 2.0
const DOT_SEGMENTS := 64  # match Godot's filled draw_circle
const DOT_BATCH := 64
const PICK_RADIUS := 6.0
const BRIGHTNESS := 0.55
const SATURATION := 0.85  # the reference pane keeps most of its colour; 0.7 read grey
const MAX_COVERAGE := 16  # regional_coverage.gdshader
const Background := preload("res://scripts/ui/chart_background.gd")
## The pane shows the theatre with this much margin, and never less than the chart's whole view,
## so the magenta rectangle always sits inside it: the regional display is the wider picture.
const THEATRE_MARGIN := 1.8
const VIEW_MARGIN := 1.15
## How far a dot at the edge of the pane's shorter side may still have to ease when the pane stops
## easing its scale (one at the end of the longer side, proportionally further: still well under a pixel).
const SETTLE_PX := 0.05
const MIN_EXTENT_NM := 1.0  # harbour exercises can occupy only a few nautical miles
const MAX_EXTENT_NM := 2400.0

var map: TacticalMap
## Radar-coverage discs (on by default).
var show_radar_coverage := true

var _coverage: Array[Vector3] = []
var _tint := ShaderMaterial.new()
var _floor: ChartFloor
var _land: ChartLand
var _press_position := Vector2.INF
var _dragging := false
var _pan_view := {}
var _pan_follow := false
var _grab_scale := 0.0
var _grab_inside := false
var _extent := 0.0  # eased toward wanted_extent_nm(), so zooming the chart does not jolt the pane
var _terrain_generation := -1
var _layer_view: Array = []
# Friendly reports and horizon discs change on a step or an order. The
# projection, hook, contacts, filters and view rectangle can change sooner.
var _manager: UnitManager
var _fleet: Array[Unit] = []
var _fleet_stamp: Array = []
var _refresh_in := 0.0
## A step, an order or a new unit changed the fleet since the last refresh (`_invalidate_fleet`);
## an idle resample with none of these keeps the horizon discs it has.
var _fleet_changed := true
## This frame's refresh waits for the frame after a step (see `_refresh_fleet`).
var _step_waits := false
var _projection := Transform2D.IDENTITY
var _pane_size := Vector2.ZERO
var _selection: Array[Unit] = []
var _own_points := PackedVector2Array()
var _own_colors := PackedColorArray()
var _own_hooked := PackedByteArray()
var _own_held := PackedByteArray()
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _hooked := PackedByteArray()
var _held := PackedByteArray()  # solid dots have a current observation
var _view_box := Rect2()
var _origin_box := Rect2()
var _pointer := Vector2.INF
var _marked := Vector2.INF
var _caption: Label
var views: ChartViews
var _saved_box := Rect2()
## The dots and the hover mark, on their own canvas item above this pane's frame and wash: moving
## the frame (every pan of the chart) then redraws four rectangles, not every dot of a big fleet.
var _dots: _DotLayer
## A filled dot at the origin, and enough triangle indices for one batch.
static var _dot_fan := PackedVector2Array()
static var _dot_indices := PackedInt32Array()


class _DotLayer extends Control:
	var pane: RegionalMap

	func _draw() -> void:
		pane._draw_dots(self)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	tooltip_text = "Click a dot to centre its report. Drag the frame to pan. Esc or right-click cancels the drag. Click outside to jump. Scroll to zoom. Right-click to move the selection."
	accessibility_name = "Regional display"
	# Keep the coast and depth bands at display resolution. The radar
	# tint rides on the resulting texture, below the frame and dots.
	var background := Background.new()
	background.name = "RegionalBackground"
	_tint.shader = preload("res://scripts/ui/regional_coverage.gdshader")
	background.material = _tint
	add_child(background)
	_floor = ChartFloor.new()
	_floor.name = "RegionalFloor"
	_land = ChartLand.new()
	_land.name = "RegionalLand"
	for layer: ChartLayer in [_floor, _land]:
		layer.brightness = BRIGHTNESS
		layer.saturation = SATURATION
		background.add_layer(layer)
		layer.set_process(false)  # the overview updates both rasters when their inputs change
	_dots = _DotLayer.new()
	_dots.name = "RegionalDots"
	_dots.pane = self
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dots.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_dots)
	_caption = Label.new()
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.clip_text = true
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.max_lines_visible = 2
	_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_font_size_override("font_size", 13)
	_caption.add_theme_color_override("font_color", COL_MARK)
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color("06162df5")
	plate.set_border_width_all(1)
	plate.border_color = Color("7998ac")
	plate.content_margin_left = 5
	plate.content_margin_right = 5
	_caption.add_theme_stylebox_override("normal", plate)
	_caption.hide()
	add_child(_caption)
	views = ChartViews.new()
	add_child(views)
	mouse_exited.connect(_leave)
	resized.connect(cancel_drag)
	visibility_changed.connect(_sync_visibility)
	_sync_visibility()


func _sync_visibility() -> void:
	set_process(is_visible_in_tree())
	if is_processing():
		_process(0.0)
	else:
		cancel_drag()
		_leave()
		_saved_box = Rect2()


func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	# A new chart can exchange a whole ocean for one harbour. Start at its own
	# scale immediately, then keep easing as the player zooms within the mission.
	if _terrain_generation != Terrain.generation:
		_end_drag()
		_leave()
		_terrain_generation = Terrain.generation
		_extent = 0.0
	# Keep the grabbed point under the pointer until release, even at the edge of the theatre.
	if _press_position == Vector2.INF or _extent <= 0.0:
		var wanted := wanted_extent_nm()
		_extent = wanted if _extent <= 0.0 or wanted > _extent else lerpf(_extent, wanted, clampf(delta * 3.0, 0.0, 1.0))
		# The easing only approaches its end: once the rest of it would move a dot at the edge of the
		# pane's shorter side by less than SETTLE_PX, it is over. Otherwise every zoom of the chart re-plots and redraws
		# every dot each frame for several seconds after the last visible change.
		if _extent != wanted and absf(_extent - wanted) * minf(size.x, size.y) < 2.0 * SETTLE_PX * wanted:
			_extent = wanted
	var refresh := _refresh_fleet(delta)
	if _step_waits:
		_update_frame()  # the chart's frame still follows navigation at once
	else:
		# Horizon discs change on a step or an order, not on the idle resample.
		var rescan := refresh and _fleet_changed
		_fleet_changed = _fleet_changed and not refresh
		_update_layers(_fleet, rescan)
		_update_dots(_fleet, refresh)
	Debug.time_add("regional", Time.get_ticks_usec() - t0)


func _invalidate_fleet(_unit: Unit = null, _order: Order = null) -> void:
	_refresh_in = 0.0
	_fleet_changed = true


## No repeated fleet scans between ticks. Also resample on the chart's
## idle cadence for edits in a paused exercise; the horizon discs, which only
## a step or an order changes, are kept then. A refresh for a step alone waits
## for the frame after it, like the chart's plot (TacticalMap.step_redraw_waits).
## A newly shown pane or a briefing refresh (delta zero) always reads a fresh
## picture.
func _refresh_fleet(delta: float) -> bool:
	var manager := map.unit_manager if map != null else null
	if _manager != manager:
		if is_instance_valid(_manager):
			_manager.unit_added.disconnect(_invalidate_fleet)
			_manager.order_issued.disconnect(_invalidate_fleet)
			_manager.submarine_comms_configured.disconnect(_invalidate_fleet)
		_manager = manager
		if _manager != null:
			_manager.unit_added.connect(_invalidate_fleet)
			_manager.order_issued.connect(_invalidate_fleet)
			_manager.submarine_comms_configured.connect(_invalidate_fleet)
		_invalidate_fleet()
	var faction := map.player_faction if map != null else ""
	var count := _manager.units.size() if _manager != null else 0
	var stamp := [SimClock.sim_time, faction, count, show_radar_coverage, Terrain.generation]
	_refresh_in -= delta
	_step_waits = false
	if delta > 0.0 and _refresh_in > 0.0 and _fleet_stamp == stamp:
		return false
	# A step alone (the pane's scale, the hook and the orders unchanged) waits for the frame after
	# it, as the chart's plot does; dots and contacts then move together on that frame.
	if delta > 0.0 and map != null and not _fleet_changed and _fleet_stamp.size() == stamp.size() \
			and _fleet_stamp.slice(1) == stamp.slice(1) and _world_to_pane() == _projection and size == _pane_size \
			and map.selected == _selection and map.step_redraw_waits():
		_step_waits = true
		return false
	# For a step alone the chart's per-step roster is the same list. The idle resample, which
	# picks up an edit made while paused, and a forced refresh ask the roster again.
	var step_only: bool = delta > 0.0 and not _fleet_changed and _fleet_stamp.size() == stamp.size() \
			and _fleet_stamp[0] != stamp[0] and _fleet_stamp.slice(1) == stamp.slice(1)
	_refresh_in = TacticalMap.IDLE_REFRESH_S
	_fleet_changed = _fleet_changed or _fleet_stamp != stamp or delta <= 0.0
	_fleet_stamp = stamp
	if map != null:
		_fleet = map._plot_fleet() if step_only else map._own_units()
	else:
		_fleet = []
	return true


func _update_layers(own: Array[Unit], refresh := true) -> void:
	if _floor == null:
		return
	var center := _chart_center()
	var scale_px := _scale()
	var relief := map.show_terrain if map != null else true
	var sim := map.simulation if map != null else null
	var view := [size, center, scale_px, relief, sim, Terrain.generation, Bathymetry.generation]
	var discs: Array[Vector3] = []
	if show_radar_coverage:
		discs = _radar_coverage_for(own) if refresh else _coverage
	if _coverage != discs or _layer_view != view:
		_coverage = discs
		var projection := _world_to_pane()
		var pixels := PackedVector3Array()
		pixels.resize(MAX_COVERAGE)
		for i in discs.size():
			var c := discs[i]
			var at := projection * Vector2(c.x, c.y)
			pixels[i] = Vector3(at.x, at.y, c.z * scale_px)
		_tint.set_shader_parameter("coverage", pixels)
		_tint.set_shader_parameter("coverage_count", discs.size())
	if _layer_view == view:
		return
	_layer_view = view
	for layer: ChartLayer in [_floor, _land]:
		layer.view_center_nm = center
		layer.px_per_nm = scale_px
		layer.relief_on = relief
	_floor.simulation = sim
	_floor._process(0.0)  # refresh the charted box before drawing a newly loaded coast
	_land.queue_redraw()


func drag_pending() -> bool:
	return _press_position.is_finite()


func capture_navigation() -> Dictionary:
	if _dragging and not _pan_view.is_empty():
		return {"view": _pan_view.duplicate(), "follow": _pan_follow}
	return map.capture_navigation()


## Roll back the camera only if this gesture actually moved it.
func cancel_drag() -> void:
	if _dragging and not _pan_view.is_empty():
		map.restore_chart_view(_pan_view)
		map.set_follow_selection(_pan_follow)
	_end_drag()


func _end_drag() -> void:
	_press_position = Vector2.INF
	_pan_view = {}
	_grab_scale = 0.0
	_dragging = false
	_origin_box = Rect2()
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel_drag()
		_leave()


func toggle_radar_coverage() -> bool:
	show_radar_coverage = not show_radar_coverage
	return show_radar_coverage


# --- Transform --------------------------------------------------------------------------

## The theatre: the scenario's map centre and extent, the same frame the old overview used.
func _chart_center() -> Vector2:
	return map.simulation.map_center if map != null and map.simulation != null else Vector2.ZERO


func _extent_nm() -> float:
	return _extent if _extent > 0.0 else wanted_extent_nm()


## Side of the square the pane covers, in nm: the theatre with a margin, grown to hold the whole
## tactical chart view around the theatre centre, within sane limits.
func wanted_extent_nm() -> float:
	var theatre: float = map.simulation.map_extent_nm if map != null and map.simulation != null else 200.0
	var extent := theatre * THEATRE_MARGIN
	if map != null and map.size.x > 0.0:
		var centre := _chart_center()
		for corner in [Vector2.ZERO, Vector2(map.size.x, 0.0), map.size, Vector2(0.0, map.size.y)]:
			var d: Vector2 = (map.screen_to_world(corner) - centre).abs()
			extent = maxf(extent, 2.0 * maxf(d.x, d.y) * VIEW_MARGIN)
	return clampf(extent, MIN_EXTENT_NM, MAX_EXTENT_NM)


func _scale() -> float:
	return _grab_scale if _grab_scale > 0.0 else minf(size.x, size.y) / _extent_nm()


func _world_to_pane() -> Transform2D:
	var scale_px := _scale()
	var origin := size * 0.5 - _chart_center() * Vector2(scale_px, -scale_px)
	return Transform2D(Vector2(scale_px, 0.0), Vector2(0.0, -scale_px), origin)


func world_to_regional(world: Vector2) -> Vector2:
	return _world_to_pane() * world


func regional_to_world(point: Vector2) -> Vector2:
	var d := (point - size * 0.5) / maxf(_scale(), 0.0001)
	return _chart_center() + Vector2(d.x, -d.y)


## The tactical chart's view, in pane pixels.
func view_rect() -> Rect2:
	if map == null:
		return Rect2()
	var a := world_to_regional(map.screen_to_world(Vector2.ZERO))
	var b := world_to_regional(map.screen_to_world(map.size))
	return Rect2(a, b - a).abs()


## Discs for the player's radiating radars: centre and horizon range in world nm, largest first.
## Only connected friendly units can contribute current coverage.
func radar_coverage() -> Array[Vector3]:
	if map == null:
		return []
	return _radar_coverage_for(map._own_units())


func _radar_coverage_for(own: Array[Unit]) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for u: Unit in own:
		# Whether the radar is on is the cheapest test, so it comes before the calls.
		if not u.alive or not u.radar_on or not SubmarineComms.connected(u) or not u.radar_emitting():
			continue
		var r := Detection.nominal_radar_ring_nm(u)
		if r > 0.0:
			out.append(Vector3(u.position.x, u.position.y, r))
	out.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z > b.z)
	if out.size() > MAX_COVERAGE:
		out.resize(MAX_COVERAGE)
	return out


# --- Input ------------------------------------------------------------------------------

## The regional pane uses dots for position fixes. An unresolved bearing has no dot to centre.
func _positioned_tracks() -> Array:
	return map._plotted_tracks().filter(func(t: Track) -> bool: return t.status != Track.Status.LOST and not t.is_bearing_only())


func _dot_position(item: Variant) -> Vector2:
	return SubmarineComms.reported_position(item) if item is Unit else item.position


## Use the same draw order and positions for hover and click. A click
## resolves the current reports again, even while the clock is paused.
func _nearest(point: Vector2, tracks: Array, own: Array[Unit]) -> Variant:
	var best := PICK_RADIUS * PICK_RADIUS
	var pane := Rect2(Vector2.ZERO, size)
	var projection := _world_to_pane()
	var result: Variant = null
	for items: Array in [tracks, own]:
		for item: Variant in items:
			var dot := projection * _dot_position(item)
			var distance := point.distance_squared_to(dot)
			if distance <= best and pane.has_point(dot):
				best = distance
				result = item
	return result


func _nearest_dot(point: Vector2) -> Vector2:
	var item: Variant = _nearest(point, _positioned_tracks(), map._own_units())
	return _dot_position(item) if item != null else Vector2.INF


func _leave() -> void:
	_pointer = Vector2.INF
	_mark(Vector2.INF, "")


func _mark(dot: Vector2, text: String) -> void:
	if dot != _marked:
		_marked = dot
		_redraw_dots()
	if _caption == null:
		return
	_caption.visible = dot.is_finite() and size.x >= 92 and size.y >= 55
	if _caption.visible:
		_caption.text = text
		_caption.size.x = size.x - 8.0
		_caption.max_lines_visible = 2 if size.y >= 108.0 else 1
		_caption.size.y = 42.0 if _caption.max_lines_visible == 2 and _caption.get_line_count() > 1 else 22.0
		var bottom := size.y - _caption.size.y - 4.0
		if views.visible:
			bottom -= views.size.y + ChartViews.MARGIN
		_caption.position = Vector2(4, bottom if dot.y < size.y * 0.5 and bottom >= 4.0 else 4.0)
	if not _dragging:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if dot.is_finite() else Control.CURSOR_ARROW


func _preview(tracks: Array, own: Array[Unit]) -> void:
	var box := Rect2()
	if views != null and map != null:
		views.sync(map)
		if not _dragging and views.saved.has(views.hover):
			var area: Dictionary = views.saved[views.hover]
			var span := map.size * (_scale() / float(area.ppn))
			box = Rect2(world_to_regional(area.center) - span * 0.5, span)
			var caption := "%s  ·  %s" % [views.hover, area.label]
			if size.y >= 150.0:
				caption += "\nRight-click to edit"
			_mark(box.get_center(), caption)
	if _saved_box != box:
		_saved_box = box
		queue_redraw()
	if box.has_area():
		return
	if _dragging:
		_mark(view_rect().get_center(), map._position_text(map.center_nm))
	elif _pointer.is_finite() and Rect2(Vector2.ZERO, size).has_point(_pointer):
		var item: Variant = _nearest(_pointer, tracks, own)
		if item == null:
			_mark(Vector2.INF, "")
			return
		var number := map.track_number_text(item)
		var caption: String = number + "  •  " + item.callsign if item is Unit else "TRACK  " + number
		_mark(world_to_regional(_dot_position(item)), caption)
	elif _marked.is_finite():
		_mark(Vector2.INF, "")


func _click(point: Vector2) -> void:
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return
	var report := _nearest_dot(point)
	if report != Vector2.INF:
		map.center_on(report)
	elif not view_rect().has_point(point):
		map.center_on(regional_to_world(point))


func _begin_drag(point: Vector2) -> void:
	_press_position = point
	_pan_view = map.chart_view()
	_pan_follow = map.follow_selection
	_origin_box = view_rect()
	_grab_inside = _origin_box.has_point(point)
	_grab_scale = _scale()


## Keep the original grab under the pointer. The OS can combine mouse events
## and the last position may arrive with the release alone.
func _pan_to(point: Vector2) -> void:
	if not _dragging and point.distance_to(_press_position) <= TacticalMap.DRAG_THRESHOLD_PX:
		return
	_dragging = true
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	var end := point.clamp(Vector2.ZERO, size)
	if _grab_inside:
		var delta := (end - _press_position) / maxf(_scale(), 0.0001)
		map.preview_chart_pan(_pan_view.center + Vector2(delta.x, -delta.y))
	else:
		map.preview_chart_pan(regional_to_world(end), true)


func _release(point: Vector2) -> void:
	_pan_to(point)
	if _dragging:
		map.remember_chart_jump(_pan_view)
	else:
		_click(point)
	_end_drag()


func _get_tooltip(_at: Vector2) -> String:
	return "" if drag_pending() or _marked.is_finite() else tooltip_text


func _gui_input(event: InputEvent) -> void:
	if map == null:
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		_pointer = mouse.position
		match mouse.button_index:
			MOUSE_BUTTON_LEFT:
				if mouse.canceled:
					cancel_drag()
				elif mouse.pressed:
					if not drag_pending():
						_begin_drag(mouse.position)
				elif drag_pending():
					_release(mouse.position)
				accept_event()
			MOUSE_BUTTON_RIGHT:
				if mouse.pressed:
					if drag_pending():
						cancel_drag()
					else:
						right_click(mouse.position, mouse.shift_pressed)
				accept_event()
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if mouse.pressed and not drag_pending():
					var up := mouse.button_index == MOUSE_BUTTON_WHEEL_UP
					map.zoom_at_center(TacticalMap.ZOOM_STEP if up else 1.0 / TacticalMap.ZOOM_STEP)
				accept_event()
	elif event is InputEventMouseMotion:
		_pointer = event.position
		if drag_pending():
			if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
				_pan_to(event.position)
			else:
				cancel_drag()
			accept_event()


## A right-click at a pane point: a transit there for the hooked platforms, through the chart's
## own move request, or a word of advice saying why the hook cannot go there.
func right_click(point: Vector2, append: bool) -> void:
	if map == null:
		return
	var target := regional_to_world(point)
	if map.request_move(target, append):
		return
	if map._has_controllable_selection():
		advice.emit(map._move_acceptance(target).title(append))
	else:
		advice.emit("Hook a platform before you send it from the regional display" if map.selected.is_empty() else "No hooked platform can be sent there")


# --- Drawing ----------------------------------------------------------------------------

func _project_fleet(own: Array[Unit], pane: Rect2, projection: Transform2D) -> void:
	_projection = projection
	_pane_size = pane.size
	_selection.clear()
	if map != null:
		_selection.assign(map.selected)
	var selected := FleetOverview.unit_set(_selection)
	_own_points.clear()
	_own_colors.clear()
	_own_held.clear()
	_own_hooked.clear()
	for u: Unit in own:
		var p := projection * SubmarineComms.reported_position(u)
		if pane.has_point(p):
			_own_points.append(p)
			_own_colors.append(TacticalMap.COL_FRIENDLY)
			_own_held.append(int(SubmarineComms.connected(u)))
			_own_hooked.append(int(selected.has(u)))


## Always re-read contacts. A report, a filter or the chosen track can
## change between ticks without affecting the positions of the fleet.
func _update_dots(own: Array[Unit], refresh := true) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var hooked := PackedByteArray()
	var held := PackedByteArray()
	var pane := Rect2(Vector2.ZERO, size)
	var projection := _world_to_pane()
	var tracks: Array = _positioned_tracks() if map != null else []
	for t: Track in tracks:
		var p := projection * t.position
		if pane.has_point(p):
			points.append(p)
			colors.append(map.track_color(t))
			held.append(int(t.status == Track.Status.ACTIVE and not t.reported))
			hooked.append(int(t == map.selected_track))
	if refresh or projection != _projection or size != _pane_size or (map != null and map.selected != _selection):
		_project_fleet(own, pane, projection)
	points.append_array(_own_points)
	colors.append_array(_own_colors)
	held.append_array(_own_held)
	hooked.append_array(_own_hooked)
	_preview(tracks, own)
	_update_frame()
	if points == _points and colors == _colors and hooked == _hooked and held == _held:
		return
	_points = points
	_colors = colors
	_hooked = hooked
	_held = held
	_redraw_dots()


## The chart's frame on whole pixels. It is this pane's own drawing, under the dots.
func _update_frame() -> void:
	var view := view_rect()
	if view.has_area():
		view = Rect2(view.position.round(), view.end.round() - view.position.round())
	else:
		view = Rect2()
	if view != _view_box:
		_view_box = view
		queue_redraw()


func _redraw_dots() -> void:
	if _dots != null:
		_dots.queue_redraw()


func _draw() -> void:
	var t0 := Time.get_ticks_usec()
	# Keep the footprint brighter than its surroundings. The dot layer draws the dots over this
	# at full strength, including ships outside the current detailed view.
	if _view_box.has_area():
		var pane := Rect2(Vector2.ZERO, size)
		var inner := pane.intersection(_view_box)
		if inner.has_area():
			var wash := Color(0.008, 0.02, 0.06, 0.23)
			draw_rect(Rect2(0, 0, size.x, inner.position.y), wash)
			draw_rect(Rect2(0, inner.end.y, size.x, size.y - inner.end.y), wash)
			draw_rect(Rect2(0, inner.position.y, inner.position.x, inner.size.y), wash)
			draw_rect(Rect2(inner.end.x, inner.position.y, size.x - inner.end.x, inner.size.y), wash)
	if _view_box != Rect2():
		if _view_box.size.x >= 4.0 and _view_box.size.y >= 4.0:
			draw_rect(_view_box, COL_VIEW_EDGE, false, 4.0)
			draw_rect(_view_box, COL_VIEW, false, 2.0)
			if minf(_view_box.size.x, _view_box.size.y) >= 24.0:
				for dx: int in [-1, 1]:
					for dy: int in [-1, 1]:
						var corner := _view_box.get_center() + _view_box.size * Vector2(dx, dy) * 0.5
						var tips := PackedVector2Array([corner - Vector2(dx * 7, 0), corner, corner - Vector2(0, dy * 7)])
						draw_polyline(tips, Color("ffd5fa"), 2.0)
		else:
			draw_circle(_view_box.get_center(), 3.0, COL_VIEW_EDGE)
			draw_circle(_view_box.get_center(), 2.0, COL_VIEW)
	if _saved_box.has_area():
		# The gold outline is a preview. The violet one remains the actual chart.
		draw_rect(_saved_box, Color(COL_MARK, 0.12))
		draw_rect(_saved_box, COL_VIEW_EDGE, false, 3.0)
		draw_rect(_saved_box, COL_MARK, false, 1.0)
	if _dragging and _origin_box.has_area():
		var a := _origin_box.position.round()
		var b := _origin_box.end.round()
		var corners := [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]
		for i in 4:
			draw_dashed_line(corners[i], corners[(i + 1) % 4], Color("eff7ffbc"), 1.0, 4.0)
	Debug.time_add("regional", Time.get_ticks_usec() - t0)


## Solid dots of one colour share one draw. Only the shape is cached: centres come
## from this draw's reports, including their subpixel positions.
func _draw_solid_dots(on: CanvasItem, first: int, last: int) -> void:
	if first == last:
		on.draw_circle(_points[first], DOT_RADIUS, _colors[first])
		return
	if _dot_fan.is_empty():
		for k in DOT_SEGMENTS + 1:
			_dot_fan.append(Vector2.from_angle(TAU * k / DOT_SEGMENTS) * DOT_RADIUS)
		_dot_fan.append(Vector2.ZERO)
		for n in DOT_BATCH:
			var base := n * _dot_fan.size()
			for k in DOT_SEGMENTS:
				_dot_indices.append(base + DOT_SEGMENTS + 1)
				_dot_indices.append(base + k)
				_dot_indices.append(base + k + 1)
	var vertices := PackedVector2Array()
	for i in range(first, last + 1):
		vertices.append_array(Transform2D(0.0, _points[i]) * _dot_fan)
	var count := last - first + 1
	var indices := _dot_indices if count == DOT_BATCH else _dot_indices.slice(0, count * DOT_SEGMENTS * 3)
	RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), indices, vertices, PackedColorArray([_colors[first]]))


## The dots, at full strength over the frame and its wash, and the hover mark over them.
func _draw_dots(on: CanvasItem) -> void:
	var t0 := Time.get_ticks_usec()
	var i := 0
	while i < _points.size():
		if _held[i]:
			# Stop at a hook so even overlapping dots and rings keep their draw order.
			var first := i
			var limit := mini(first + DOT_BATCH, _points.size())
			while i + 1 < limit and not _hooked[i] and _held[i + 1] and _colors[i + 1] == _colors[first]:
				i += 1
			_draw_solid_dots(on, first, i)
		else:
			on.draw_circle(_points[i], DOT_RADIUS + 0.5, Color(_colors[i], 0.75), false, 1.0, true)
		if _hooked[i]:
			on.draw_arc(_points[i], DOT_RADIUS + 2.5, 0.0, TAU, 16, COL_HOOK, 1.0, true)
		i += 1
	if _marked.is_finite():
		var point := _marked.round()
		for direction: Vector2 in [Vector2.LEFT, Vector2.UP, Vector2.RIGHT, Vector2.DOWN]:
			on.draw_line(point + direction * 6.0, point + direction * 11.0, COL_VIEW_EDGE, 3.0)
			on.draw_line(point + direction * 6.0, point + direction * 11.0, COL_MARK, 1.0)
	Debug.time_add("regional", Time.get_ticks_usec() - t0)

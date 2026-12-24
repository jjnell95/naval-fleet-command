class_name TacticalMap
extends Control
## Tactical map display. Renders the nautical-mile world into pixels and turns mouse input into
## selection changes and order requests. Frame-based; contains no simulation logic.
## Own units are drawn from ground truth; other factions are drawn ONLY as Tracks
## (except under Debug.enabled, which overlays true positions).
##
## The chart runs edge to edge with no chrome of its own: relief and depth bands underneath
## (ChartFloor, ChartLand), then marks and symbols, then the bottom-left position / depth / scale
## readout and the bottom-centre radio line (post_message), all in white bold with a 1 px shadow.
## Platforms are NTDS symbols (MapSymbols) in the identity colours with 6-minute velocity leaders
## and white four-digit track numbers; the graphic symbol modes draw the platforms' plan views.
##
## Controls: wheel/pinch or +/- = zoom, middle/right/Option drag = pan, left click = hook,
## shift+click = add/remove unit, left drag = box select, double-click = recentre, Plot Move arms
## the explicit left-click move tool (Shift chains waypoints), arrow keys = pan (the letters are CDS hotkeys), Home = fit the
## fleet, C = focus the current command problem, F = follow it.
## Right-click without a drag: with a controllable own unit hooked, open water (or land, for an
## aircraft) orders it there at once (Shift appends a leg); on anything else it asks the shell for
## a menu (context_menu_requested), hooking the track or own unit under the cursor first. Ctrl/Cmd
## + right-click on a track engages it under the default layout. Classic Ctrl+click zooms
## on a point. Alt-click chooses individual symbols on both layouts. In Plot Move, right-click
## cancels the move.

signal selection_changed(units: Array)
signal track_selected(track: Track)
signal move_order_requested(world_pos: Vector2, append: bool)
signal patrol_order_requested(order: Order)
signal engage_requested(track: Track)
signal mine_clearance_requested(area: Rect2)
## The classic display's default verbs: a bare right-click on a hostile contact attacks it with
## the hooked platforms, on an unidentified one investigates it. Main issues the orders.
signal attack_requested(track: Track)
## A bare right-click on a detected inbound weapon with own ships hooked: intercept it.
signal intercept_requested(report: ThreatReport)
signal investigate_requested(track: Track)
## Emitted by the shell's "Delete leg" menu item via request_waypoint_delete(); the chart no longer
## deletes a leg on a bare right-click.
signal waypoint_delete_requested(unit: Unit, index: int)
signal waypoint_move_requested(unit: Unit, index: int, destination: Vector2)
signal waypoint_insert_requested(unit: Unit, index: int, destination: Vector2)
## A right-click the chart does not act on by itself. `screen_pos` is in the chart's own pixels
## (as world_to_screen); `context` is context_at(screen_pos) plus "viewport_pos" for placing a popup.
signal context_menu_requested(screen_pos: Vector2, context: Dictionary)
signal air_operations_requested
signal flight_schedule_requested(aircraft: Unit)
signal briefing_requested
signal interaction_mode_changed(active: bool)
signal tool_step_changed()
## Air Operations asked for a point (a CAP station, a search area) or a held contact (a strike
## target) on the chart. Exactly one of these three follows each pick.
signal point_picked(world_pos: Vector2)
signal contact_picked(track: Track)
signal pick_cancelled
signal mission_station_move_requested(mission: AirMission, world_pos: Vector2)
signal mission_radius_change_requested(mission: AirMission, radius_nm: float)
signal escort_station_move_requested(unit: Unit, world_pos: Vector2)

enum DragMode { NONE, PAN, BOX, STATION, RADIUS, ESCORT, WAYPOINT, ZOOM, RULER }
const DRAG_MASK := {
	MOUSE_BUTTON_LEFT: MOUSE_BUTTON_MASK_LEFT,
	MOUSE_BUTTON_MIDDLE: MOUSE_BUTTON_MASK_MIDDLE,
	MOUSE_BUTTON_RIGHT: MOUSE_BUTTON_MASK_RIGHT,
}
enum InteractionMode { SELECT, MOVE, PATROL, PICK, RULER }
enum CourseTarget { NONE, WATER, LAND }
## NTDS frames, or the platforms' plan views at three sizes (JFC's graphic symbols).
enum SymbolMode { NTDS, SMALL, MEDIUM, LARGE }
## The quick range circle: off, following the cursor, fixed.
enum RangeCircle { OFF, ARMED, FIXED }

const Voyage := preload("res://scripts/ui/voyage_plan.gd")
const MIN_PPN := 0.2
const MAX_PPN := 6000.0
const CHART_HISTORY_LIMIT := 16
const IDLE_REFRESH_S := 0.1
const ZOOM_STEP := 1.25
const KEYBOARD_ZOOM_RATE := 4.0
const CLICK_RADIUS_PX := 18.0
## A difference larger than this makes the nearer symbol a deliberate, direct click.
const SYMBOL_PICK_MARGIN_PX := 4.0
const WAYPOINT_HIT_PX := 14.0
const DRAG_THRESHOLD_PX := 5.0
const DOUBLE_CLICK_MS := 350
## Velocity leaders show this much travel (MapSymbols clamps them to 6-48 px).
const LEADER_MINUTES := MapSymbols.LEADER_MINUTES
const KEY_PAN_PX_PER_S := 700.0
## Graphic symbol length, bow to stern, per SymbolMode (NTDS draws frames instead).
const GRAPHIC_SYMBOL_PX: Array[float] = [0.0, 28.0, 40.0, 56.0]
const SYMBOL_MODE_NAMES: Array[String] = ["NTDS", "Small", "Medium", "Large"]
## Track number: white bold, placed by ChartLabels (its left edge and baseline 7 and 17 px from
## the symbol centre where nothing is in the way).
const TRACK_NUMBER_FONT_SIZE := 14
const TAG_FONT_SIZE := 11
const STALE_ALPHA := 0.55
const UNCERTAINTY_ALPHA := 0.35
const BEARING_LINE_ALPHA := 0.6
## Symbols closer than this share one label (see `_merge_coincident_labels`).
const COINCIDENT_PX := 3.0
const COINCIDENT_CELLS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
	Vector2i(-1, 0), Vector2i.ZERO, Vector2i(1, 0),
	Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
]
const BEARING_END_PX := 5.0  # half the bar that closes a bearing line, where its number sits
const SENSOR_RING_ALPHA := 0.45
## A sunk or shot-down own platform stays on the plot in grey this long (sim seconds).
const WRECK_S := 600.0
## Bottom-left readout and bottom-centre radio line.
const READOUT_MARGIN := 10.0
const READOUT_FONT_SIZE := 13
const READOUT_LINE_H := 16.0
const RADIO_BOTTOM_PX := 8.0
const SPEAKER_RING_PX := 14.0
const TRAIL_INTERVAL_S := 60.0
const TRAIL_LENGTH := 24
const EFFECT_LIFE_S := 2.2
const NICE_STEPS_NM: Array[float] = [0.005, 0.01, 0.02, 0.05, 0.1, 0.2, 0.5, 1.0, 2.0, 5.0, 10.0, 20.0, 50.0, 100.0, 200.0, 500.0, 1000.0]

## Deep water where no floor layer is drawing (a map outside the tree): the chart's 2000 m band.
const COL_OCEAN := Color8(8, 30, 67)
# Flat land for the views without the chart's land shader (the scenario editor and the mission
# preview): the chart's lowland green, and a darker green coastline.
const COL_LAND := Color8(46, 78, 57)
const COL_COAST := Color8(90, 170, 80)
## The chart's own coastline stroke over the shaded land: thin and dark, a hard land/sea edge.
const COL_COASTLINE := Color8(14, 40, 39, 235)
const COL_LAND_LABEL := Color(0.86, 0.92, 0.84, 0.85)
const COAST_MIN_STEP_PX := 1.2  # coastline detail finer than this is dropped as it is invisible
const COAST_STROKE_MIN_PX := 3.0  # a landmass smaller than this on screen is filled, not stroked
const LAND_LABEL_MIN_PX := 90.0
## Graticule and range rings (both off by default): thin white over the relief.
const COL_GRID := Color(1.0, 1.0, 1.0, 0.20)
const COL_GRID_MINOR := Color(1.0, 1.0, 1.0, 0.08)
const COL_GRID_TEXT := Color(1.0, 1.0, 1.0, 0.75)
const COL_RINGS := Color(1.0, 1.0, 1.0, 0.22)
## Hook brackets, routes (PIM legs), waypoints, objective areas and the range circle: white.
const COL_SELECT := Color.WHITE
const COL_ROUTE := Color.WHITE
const COL_BOX := Color(1.0, 1.0, 1.0, 0.8)
## The scenario editor's and the mission preview's route and objective colour.
const COL_WAYPOINT := Color(0.55, 0.95, 0.75, 0.85)
## Identity colours, the classic display's: colour means identity and nothing else.
const COL_FRIENDLY := MapSymbols.OWN_INK
const COL_ALLIED := Color8(255, 150, 40)
const COL_HOSTILE := Color8(235, 30, 30)
const COL_UNKNOWN := Color8(245, 235, 30)
const COL_NEUTRAL := Color8(40, 220, 60)
## Destroyed: a lost own platform's grey, and the darker grey for anything else the player saw
## destroyed (the chart itself only ever marks its own losses; a kill report is the shell's).
const COL_DESTROYED_OWN := Color8(200, 200, 200)
const COL_DESTROYED := Color8(110, 110, 110)
## Sensor rings (F4) are thin own-identity circles; these keep their older names for callers.
const COL_RING := Color(COL_FRIENDLY, SENSOR_RING_ALPHA)
const COL_RING_SILENT := Color(COL_FRIENDLY, 0.2)
const COL_SONAR_RING := Color(COL_FRIENDLY, SENSOR_RING_ALPHA)
const COL_SONAR_ACTIVE := Color(COL_FRIENDLY, SENSOR_RING_ALPHA)
const COL_BUOY := COL_FRIENDLY
const COL_ESM_RING := Color(COL_FRIENDLY, SENSOR_RING_ALPHA)
const COL_JAM := Color(COL_FRIENDLY, SENSOR_RING_ALPHA)
const COL_TRUTH := Color(1.0, 0.5, 0.5, 0.45)
## The selected weapon's reach: a thin red circle.
const COL_WEAPON_RING := Color(COL_HOSTILE, 0.9)
## Rounds as the world view colours them (the chart draws rounds in their identity colours).
const COL_MISSILE := Color(1.0, 0.85, 0.35)
const COL_MISSILE_HOSTILE := Color(1.0, 0.45, 0.35)
const COL_INTERCEPTOR := Color(0.55, 0.95, 1.0)
const COL_ACCENT := UITheme.COL_ACCENT
const COL_READOUT := Color.WHITE
const COL_READOUT_SHADOW := Color(0.0, 0.0, 0.0, 0.9)
const COL_RADIO_ALERT := Color("ff5050")
## Interface advice on the radio line (RadioNet.advise): the same face, dimmed, so it reads as the
## console talking rather than the crew.
const COL_RADIO_ADVICE := Color(0.78, 0.8, 0.84, 0.72)
## The commander's own marks, circles and corridors: a colour no contact or own symbol uses.
const COL_ANNOTATION := Color(0.96, 0.62, 0.96, 0.9)
const COL_MINE := Color(0.96, 0.42, 0.86, 0.95)  # the magenta a printed chart keeps for danger areas
const COL_FIRE := Color(1.0, 0.55, 0.22)
const DEFAULT_WIND_FROM_DEG := 250.0  # prevailing winter westerlies, when a scenario names none

var unit_manager: UnitManager
var track_manager: TrackManager
var weapon_manager: WeaponManager
var threat_manager: ThreatManager
var aviation_manager: AviationManager
var simulation: Simulation  # scenario geography, local weather and debug overlay
var weapon_ring: WeaponSpec
var show_weapon_ranges := false
var weapon_range_role := "all"
var player_faction := "BLUE"
var center_nm := Vector2.ZERO
var ppn := 4.0  # pixels per nautical mile
var selected: Array[Unit] = []
var selected_track: Track = null
## Player-written labels keyed by a fixed chart coordinate, in nautical miles.
var chart_marks: Dictionary[Vector2, String] = {}
const MARK_LABEL_LIMIT := 48
const MARK_COLOR := Color("eee3c4")
## The last object inspected is separate from the platforms receiving commands. A contact can
## drive the data display and camera while the selected shooter remains ready to engage it.
var _inspecting_track := false
var show_key := false
var show_rings := false
## Sensor coverage: the chart is lit where the commander's own radars and sonars reach and dark
## beyond them (SensorCoverage). Off until asked for, because a force's worth of overlapping reach
## buries the formation it is drawn round; the layer is "coverage".
var show_coverage := false
## This frame's coverage discs, refreshed by _process and read by the chart layers.
var coverage_discs: Array[Vector4] = []
## The top-right display tracks missions, deck cycles and standby alerts.
var show_air_board := true
var air_watch := AirWatch.new()
var tasking_notice := TaskingNotice.new()
var show_trails := true
## Relief shading on land and sea floor (F6). Land and water are always drawn.
var show_terrain := true
## Lat/long graticule (off, as on the classic display) and the bottom-left readouts.
var show_graticule := false
var show_latlon := true
var show_scale := true
## Symbol controls: velocity leaders (Shift+V), track numbers (Shift+K), tags (Shift+I), PIM legs.
var show_leaders := true
var show_track_numbers := true
var show_tags := false
var show_routes := true
## Identity filters (the CDS menu's Filters): a filtered contact is neither drawn nor hit.
var show_hostiles := true
var show_allied := true
var show_neutrals := true
var show_unknowns := true
var symbol_mode := SymbolMode.NTDS
var range_circle := RangeCircle.OFF
## The commander's own plotting aids: marks, fixed range circles and corridors.
var annotations := ChartAnnotations.new()

## Classic point zoom belongs to the chart, after the GUI has given boards and
## buttons first refusal. The release distinguishes a click from a drag.
var classic_zoom := false
var _classic_click := false
var _pan_view: Dictionary = {}
var _pan_follow := false
var _pan_anchor := Vector2.ZERO
var _drag_mode := DragMode.NONE
var _drag_button := MOUSE_BUTTON_NONE
var _drag_start := Vector2.ZERO
var _drag_moved := false
var _shift_at_press := false
var _drag_additive := false
var _box_preview := ChartBox.new()
var ruler := ChartRuler.new()
var _drag_mission: AirMission
var _drag_escort: Unit
var _drag_leg: Dictionary = {}
var _insert_pick: Dictionary = {}
var _chaining_route := false
# Defer the sea router until the cursor rests. A moving hull can reuse its
# approach for the next few frames if there is still water to the first turn.
const ROUTE_DELAY_S := 0.18
var _preview_target := Vector2.INF
var _preview_since := 0.0
var _preview_course := PackedVector2Array()
var _preview_from := Vector2.INF
var _preview_generation := -1
var _preview_lines := PackedStringArray()
var _preview_turn: Dictionary = {}
var _turn_ends := PackedVector2Array()
var _preview_color := COL_FRIENDLY
var _mouse := Vector2.ZERO
var _mouse_inside := false
var _last_click_ms: int = -1000000
var _last_click_pos := Vector2.ZERO
var follow_selection := false
var reveal_on_return := false
var interaction_mode := InteractionMode.SELECT
var _pick_contact := false
var _pick_prompt := ""
var _pick_label := ""
var _pick_origin := Vector2.INF
var _pick_radius_nm := 0.0
var _patrol_corner := Vector2.ZERO
var _patrol_started := false
var _patrol_clearing := false  # the two corners are a box to clear of mines, not a circuit
var _searched_runs: Array[Rect2] = []
var _searched_revision := -1
var keyboard_navigation_enabled := true
## A right-click menu is up. Its window takes the keys, but the chart polls the keyboard itself, so
## without this the arrows that walk the menu would scroll the chart underneath it.
var menu_open := false
var _trail_reference: Unit
var _pending_fit := false
var _fit_records_history := true
var _fit_center := Vector2.ZERO
var _fit_extent := 0.0
var _earlier_views: Array[Dictionary] = []
var _later_views: Array[Dictionary] = []
var _font: Font
var _trails: Dictionary = {}  # Unit -> PackedVector2Array (presentation memory only)
var _own_numbers: Dictionary = {}  # Unit -> own track number, stable for the mission
var _wrecks: Dictionary = {}  # own Unit lost -> {pos, domain, rotary, t} (presentation memory only)
var _wreck_sample_time := -INF
var _wreck_sample_at := -INF
var _own_alive: Dictionary = {}  # own Unit -> true while it was alive at the last check
var _range_unit: Unit
var _range_track: Track
var _range_radius_nm := 0.0
var _trail_last_s := -1.0e9
var _effects: Array = []  # {pos, t0, kind, color}
var _anim := 0.0
var _last_draw_at := -INF
var _drawn_sim_time := -INF
var _awaiting_symbol_art := false
var _drawn_center := Vector2.INF
var _drawn_ppn := -1.0
var _threats: Array = []
var _threat_candidates: Array = []
var _threat_cache_time := -1.0
var _threat_cache_revision := -1
var _weapon_trails: Dictionary = {}  # own weapon id, or "#n" for a report -> PackedVector2Array of recent positions
var _weapon_trail_time := -1.0
var _weapon_trail_revision := -1
var _weapon_trail_threat_revision := -1
var _hit_flash := 0.0
## The moving marks, drawn every frame above the plot (see ChartMarks), and where this plot draw
## put the pulsing ring of each round inbound on an own ship.
var _marks: ChartMarks
var _grid: Control
var _ring_origin := Vector2.INF
var _ring_radii := PackedFloat32Array()
var _coordinates: Control
var _cursor: Control
var _threat_ring_points := PackedVector2Array()
var _marks_shown := false
var _own_cache: Array[Unit] = []
## The own units on the plot and what the plot draws of each, as of one simulation step (see
## `_plot_fleet`): parallel to `_fleet_units`, the reported position, heading and speed, whether
## the unit is in touch, its symbol's domain and whether it is over its deck.
var _fleet_key: Array = []
var _fleet_read_at := -INF
var _fleet_builds := 0
var _fleet_epoch := 0
var _fleet_units: Array[Unit] = []
var _fleet_at := PackedVector2Array()
var _fleet_heading := PackedFloat64Array()
var _fleet_speed := PackedFloat64Array()
var _fleet_connected := PackedByteArray()
var _fleet_on_deck := PackedByteArray()
var _fleet_domain := PackedStringArray()
## The fleet's badges for one fleet and scale (see `_plot_groups`).
var _groups_key: Array = []
var _groups: Dictionary = {}
var _group_members: Dictionary = {}
## The orders given through the shown roster, counted for the caches above (see `_watch_orders`).
var _order_source: UnitManager
var _order_count := 0
## Per own unit, its key in the label grid; and each own track number's printed text.
var _unit_label_keys: Dictionary = {}  # Unit -> "u:<id>"
var _number_texts: Dictionary = {}  # own track number -> "0042"
## Trail dot inks by trail length, one per dot, so a trail does not build a colour per dot.
var _trail_inks: Array = []
## The label font's line metrics at the two label sizes, read once per font.
var _label_metrics_font: Font
var _number_ascent := 0.0
var _number_descent := 0.0
var _tag_ascent := 0.0
var _tag_descent := 0.0
## The air board's lines as the plot last read them (see `_plot_air_board_lines`).
var _air_board_lines: Array[Dictionary] = []
var _air_board_key: Array = []
var _air_board_read_at := -INF
## The last two engine frames the clock stepped the simulation on (see `step_redraw_waits`).
var _step_frame := -1
var _step_frame_before := -1
var _hover := ChartHover.new()
var _own_in_draw := false
var show_range_grid := false
var _floor: ChartFloor
var _land: ChartLand
var _radio := RadioLine.new()
## Track numbers and tags are queued as the symbols are drawn and printed together afterwards,
## each placed clear of the others (ChartLabels).
var _labels := ChartLabels.new()
var _label_queue: Array = []
## Immutable rows from the previous draw, before and after grouping numbers at one spot.
var _label_rows: Array = []
var _merged_rows: Array = []
var _chart_captions: Array = []
## The radio line laid out for this frame (see `radio_layout`), placed before the labels so they
## can keep out of its band.
var _radio_layout: Dictionary = {}
var _text_widths: Dictionary = {}  # font size -> {text -> px}
var _text_width_count := 0
## A status board covers the chart: its readouts and radio line are not drawn under it.
var overlay_covered := false
var _coast_runs: Dictionary = {}  # Landmass -> Array[PackedVector2Array], clip edges removed
var _coast_key := ""
## The coast projected to the screen at one scale (Landmass -> Array[PackedVector2Array]), about
## `_coast_origin`: a pan only shifts it, and only a zoom or a resize re-projects every vertex of
## Norway. The strokes are drawn by `_coast_layer` when the view moves, not with every plot draw.
var _coast_screen: Dictionary = {}
var _coast_view := PackedFloat32Array()
var _coast_origin := Vector2.ZERO
var _coast_layer: ChartCoast
var _named_land: Array[Landmass] = []
var _named_land_generation := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK
	clip_contents = true
	# Graphic symbols draw 500-800 px plan views at 28-56 px: sample their mipmaps, not a shimmer.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_font = UITheme.body_font()
	mouse_entered.connect(func() -> void:
		_mouse_inside = true
		_refresh_pointer())
	mouse_exited.connect(func() -> void:
		_mouse_inside = false
		_refresh_pointer())
	resized.connect(_apply_pending_fit)
	resized.connect(_labels.clear)
	selection_changed.connect(func(_units: Array) -> void:
		reveal_on_return = false
		_labels.clear()
		queue_redraw())
	track_selected.connect(func(_track: Track) -> void:
		_labels.clear()
		queue_redraw())
	interaction_mode_changed.connect(func(_moving: bool) -> void: queue_redraw())
	# Keep the shaded chart behind the live plot, below the grid and marks.
	var background := preload("res://scripts/ui/chart_background.gd").new()
	background.name = "ChartBackground"
	add_child(background)
	move_child(background, 0)
	_floor = ChartFloor.new()
	_floor.map = self
	background.add_layer(_floor)
	_land = ChartLand.new()
	_land.map = self
	background.add_layer(_land)
	_coast_layer = ChartCoast.new()
	_coast_layer.map = self
	background.add_layer(_coast_layer)
	# The grid stays below the coordinate plate. Symbols sit above both
	# layers, below the cursor card. Only the map handles pointer input.
	_grid = _add_chart_layer("ChartGrid", true, _draw_grid_layer)
	_coordinates = _add_chart_layer("Coordinates", true, _draw_coordinates)
	_cursor = _add_chart_layer("ChartCursor", false, _draw_cursor)
	_marks = ChartMarks.new()
	_marks.name = "ChartMarks"
	_marks.map = self
	add_child(_marks)


func _add_chart_layer(title: String, behind: bool, paint: Callable) -> Control:
	var layer := Control.new()
	layer.name = title
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.show_behind_parent = behind
	add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.draw.connect(paint)
	return layer


func zoom_at_center(factor: float) -> void:
	_zoom_at(size * 0.5, factor)


## Zooms by `factor` keeping the chart point under `screen_pos` where it is.
func zoom_at(screen_pos: Vector2, factor: float) -> void:
	_zoom_at(screen_pos, factor)


## Every switchable chart layer and the member that holds it. One state path serves the
## shortcuts, the palette and the menus. "terrain" (F6) and "relief" are the same switch, relief
## shading (land and water are always drawn); "vectors" is the old name of "leaders"; "threats"
## is the CDS menu's name for the hostile filter.
const LAYERS := {
	"key": "show_key",
	"sensors": "show_rings",
	"coverage": "show_coverage",
	"air_board": "show_air_board",
	"weapon_ranges": "show_weapon_ranges",
	"trails": "show_trails",
	"terrain": "show_terrain",
	"relief": "show_terrain",
	"leaders": "show_leaders",
	"vectors": "show_leaders",
	"track_numbers": "show_track_numbers",
	"tags": "show_tags",
	"routes": "show_routes",
	"range_grid": "show_range_grid",
	"graticule": "show_graticule",
	"latlon": "show_latlon",
	"scale": "show_scale",
	"hostiles": "show_hostiles",
	"threats": "show_hostiles",
	"allied": "show_allied",
	"neutrals": "show_neutrals",
	"unknowns": "show_unknowns",
}


## Flips a layer and returns its new state (false for a name the chart does not know).
func toggle_layer(layer: String) -> bool:
	if not LAYERS.has(layer):
		return false
	var member: String = LAYERS[layer]
	set(member, not bool(get(member)))
	queue_redraw()
	return bool(get(member))


## Whether a layer is showing, for menus that draw check marks.
func has_layer(layer: String) -> bool:
	return bool(get(LAYERS[layer])) if LAYERS.has(layer) else false


## Tab: NTDS -> small -> medium -> large graphic symbols -> NTDS. Returns the new mode.
func cycle_symbol_mode() -> SymbolMode:
	set_symbol_mode((symbol_mode + 1) % SymbolMode.size())
	return symbol_mode


func set_symbol_mode(mode: int) -> void:
	symbol_mode = clampi(mode, 0, SymbolMode.size() - 1) as SymbolMode
	queue_redraw()


func symbol_mode_name() -> String:
	return SYMBOL_MODE_NAMES[symbol_mode]


## B: the quick range circle. The first call arms a white circle centred on the hooked unit (the
## hooked contact when no own unit is hooked) through the cursor; the second fixes its radius; the
## third clears it. Returns the new state; with nothing hooked it stays off.
func toggle_range_circle() -> RangeCircle:
	queue_redraw()
	match range_circle:
		RangeCircle.OFF:
			_range_unit = selected[0] if not selected.is_empty() else null
			_range_track = selected_track if _range_unit == null and selected_track != null and not selected_track.is_bearing_only() else null
			if _range_unit != null or _range_track != null:
				range_circle = RangeCircle.ARMED
				_range_radius_nm = _range_centre().distance_to(screen_to_world(_mouse))
		RangeCircle.ARMED:
			_range_radius_nm = _range_centre().distance_to(screen_to_world(_mouse))
			range_circle = RangeCircle.FIXED
		_:
			_clear_range_circle()
	return range_circle


## The quick range circle's radius in nautical miles (0 when off).
func range_circle_nm() -> float:
	if range_circle == RangeCircle.OFF:
		return 0.0
	if range_circle == RangeCircle.ARMED:
		return _range_centre().distance_to(screen_to_world(_mouse))
	return _range_radius_nm


func _range_centre() -> Vector2:
	if _range_unit != null:
		return SubmarineComms.reported_position(_range_unit)
	return _range_track.position if _range_track != null else Vector2.ZERO


func _clear_range_circle() -> void:
	range_circle = RangeCircle.OFF
	_range_unit = null
	_range_track = null
	_range_radius_nm = 0.0


## What the chart menu needs to offer the plotting aids for a menu opened on `world_pos` (a world
## point, or anything else when the menu was not opened on the chart).
func chart_marks_state(world_pos: Variant = null) -> Dictionary:
	var state := {"marks": annotations.items.size(), "corridor_from": annotations.corridor_from.is_finite()}
	if world_pos is Vector2 and (world_pos as Vector2).is_finite():
		state["mark_at"] = world_pos
		var near := annotations.nearest(world_pos, ChartAnnotations.PICK_PX / maxf(ppn, 0.001))
		if near >= 0:
			state["mark_near"] = annotations.items[near].label
	return state


## Carries out a chart menu's plotting-aid action and returns the line that confirms it.
func chart_mark_action(action: Dictionary) -> String:
	var at: Variant = action.get("at", Vector2.INF)
	var here: bool = at is Vector2 and (at as Vector2).is_finite()
	var op := str(action.get("op", ""))
	var said := ""
	match op:
		"mark":
			var label := annotations.add_mark(at) if here else ""
			said = "Mark %s laid at %s" % [label, _position_text(at)] if label != "" else "No mark laid"
		"circle":
			var label := annotations.add_circle(at, float(action.get("radius_nm", 0.0))) if here else ""
			said = "Range circle %s: %s nm about %s" % [label, Geo.format_nm(float(action.get("radius_nm", 0.0))), _position_text(at)] if label != "" else "No range circle laid"
		"corridor_start":
			if here:
				annotations.start_corridor(at)
			said = "Corridor started: right-click its far end and choose End corridor here" if here else "No corridor started"
		"corridor_end":
			var label := annotations.end_corridor(at, float(action.get("width_nm", 0.0))) if here else ""
			said = "Corridor %s laid, %s nm wide" % [label, Geo.format_nm(float(action.get("width_nm", 0.0)))] if label != "" else "No corridor laid: start it first, then pick a different far end"
		"corridor_cancel":
			annotations.corridor_from = Vector2.INF
			said = "Corridor cancelled"
		"remove":
			var label := annotations.remove_near(at, ChartAnnotations.PICK_PX / maxf(ppn, 0.001)) if here else ""
			said = "%s removed" % label if label != "" else "No mark there"
		"clear":
			var n := annotations.items.size()
			annotations.clear()
			said = "Chart marks cleared (%d)" % n
	queue_redraw()
	return said


func set_follow_selection(enabled: bool) -> void:
	reveal_on_return = false
	follow_selection = enabled and can_follow_selection()


func can_follow_selection() -> bool:
	return selected.size() == 1 or inspection_track() != null


func set_move_mode(enabled: bool) -> void:
	# Patrol and point picking enter through SELECT even when already selecting.
	# They consume the next mouse release, so retire any interrupted gesture now.
	cancel_drag()
	var next := InteractionMode.MOVE if enabled and _has_controllable_selection() else InteractionMode.SELECT
	if interaction_mode == next:
		return
	if interaction_mode == InteractionMode.RULER:
		ruler.clear()
		queue_redraw()
	var was_picking := interaction_mode == InteractionMode.PICK
	interaction_mode = next
	_chaining_route = false
	if was_picking:
		_insert_pick = {}
		pick_cancelled.emit()
	_patrol_started = false
	mouse_default_cursor_shape = Control.CURSOR_CROSS if interaction_mode != InteractionMode.SELECT else Control.CURSOR_ARROW
	interaction_mode_changed.emit(interaction_mode == InteractionMode.MOVE)


## Consume Backspace during a drag without also undoing a fixed point.
func undo_ruler_point() -> void:
	if interaction_mode != InteractionMode.RULER:
		return
	if drag_pending():
		cancel_drag()
	else:
		ruler.undo()
		tool_step_changed.emit()
	queue_redraw()


func toggle_ruler() -> void:
	var enable := interaction_mode != InteractionMode.RULER
	set_move_mode(false)
	if enable:
		interaction_mode = InteractionMode.RULER
		mouse_default_cursor_shape = Control.CURSOR_CROSS
		interaction_mode_changed.emit(false)
		queue_redraw()


func set_patrol_mode(enabled: bool, clearing := false) -> void:
	set_move_mode(false)
	_patrol_clearing = clearing
	if enabled and _has_controllable_selection():
		interaction_mode = InteractionMode.PATROL
		_patrol_started = false
		mouse_default_cursor_shape = Control.CURSOR_CROSS
		interaction_mode_changed.emit(false)


## Pick a point, or a held contact, for Air Operations. `origin` and `radius_nm` draw the range
## from the deck and the size of the station under the cursor.
func set_pick_mode(contact: bool, prompt: String, origin := Vector2.INF, radius_nm := 0.0, label := "") -> void:
	set_move_mode(false)
	interaction_mode = InteractionMode.PICK
	_pick_contact = contact
	_pick_prompt = prompt
	_pick_label = label
	if _pick_label.is_empty():
		_pick_label = "Pick contact" if contact else ("Pick station" if origin.is_finite() else "Pick point")
	_pick_origin = origin
	_pick_radius_nm = radius_nm
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	interaction_mode_changed.emit(false)


func _finish_pick() -> void:
	_insert_pick = {}
	interaction_mode = InteractionMode.SELECT
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	interaction_mode_changed.emit(false)


func cancel_interaction_mode() -> bool:
	if _drag_mode in [DragMode.PAN, DragMode.BOX, DragMode.WAYPOINT, DragMode.ZOOM]:
		cancel_drag()
		return true
	if _drag_mode in [DragMode.STATION, DragMode.RADIUS, DragMode.ESCORT]:
		cancel_drag()
		post_message("Station edit cancelled; existing orders retained.")
		return true
	if interaction_mode == InteractionMode.SELECT:
		return false
	set_move_mode(false)
	return true


func _has_controllable_selection() -> bool:
	if selected.is_empty():
		return false
	for u: Unit in selected:
		if u.faction != player_faction or not u.alive or not u.is_engageable() or u.spec.max_speed_kn <= 0.0 or (u.is_aircraft() and not u.airborne()):
			return false
	return true


func _normalize_interaction_state() -> void:
	if not _insert_pick.is_empty() and (selected.size() != 1 or selected[0] != _insert_pick["unit"]):
		cancel_interaction_mode()
	if interaction_mode in [InteractionMode.MOVE, InteractionMode.PATROL] and not _has_controllable_selection():
		interaction_mode = InteractionMode.SELECT
		_patrol_started = false
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		interaction_mode_changed.emit(false)
	if follow_selection and not can_follow_selection():
		follow_selection = false


## A line on the radio line, bottom-centre: held HOLD_S, then faded; the newest few stack with the
## latest at the bottom. "alert" severity reads red. With a speaker (an own Unit, or a Track as the
## plot holds it) the line reads "<callsign>: <text>" and the speaker's symbol is ringed in white
## while the line is up.
func post_message(text: String, severity := "info", speaker = null, fix := Vector2.INF, stamp := "") -> void:
	_radio.post(text, severity, speaker, _anim, fix, stamp)
	queue_redraw()


## Rewrites a line still on the radio; false once it has gone.
func amend_message(old: String, text: String) -> bool:
	queue_redraw()
	return _radio.amend(old, text, _anim)


func _process(delta: float) -> void:
	_anim += delta
	_own_in_draw = false  # in case a draw was cut short
	_note_steps()
	if is_visible_in_tree():
		if show_coverage and unit_manager != null:
			coverage_discs = SensorCoverage.discs(_plot_fleet())
		elif not coverage_discs.is_empty():
			coverage_discs = []
	if selected_track != null and not _visible_tracks().has(selected_track):
		select_track(null)
	_hit_flash = maxf(_hit_flash - delta, 0.0)
	_keyboard_pan(delta)
	_keyboard_zoom(delta)
	_prune_selection()
	if follow_selection and _drag_mode == DragMode.NONE:
		if inspection_track() != null:
			_center_world_in_chart(symbol_position(inspection_track()))
		elif selected.size() == 1:
			_center_world_in_chart(SubmarineComms.reported_position(selected[0] as Unit))
	_record_trails()
	_record_weapon_trails()
	# A ship can go down on a tick. Between ticks keep the same idle
	# refresh as the chart instead of polling every airframe each frame.
	if SimClock.sim_time != _wreck_sample_time or _anim - _wreck_sample_at >= IDLE_REFRESH_S:
		_record_wrecks()
	if (_range_unit != null and not _range_unit.alive) or (_range_track != null and (_range_track.status == Track.Status.LOST or _range_track.is_bearing_only())):
		_clear_range_circle()
	_expire_effects()
	var plot_due := plot_redraw_due()
	if plot_due and step_redraw_waits() and center_nm == _drawn_center and ppn == _drawn_ppn:
		# The plot moved with this frame's step: draw it on the next frame, so the step's cost and
		# the redraw's do not land on one frame. Navigation still redraws at once.
		plot_due = false
	if plot_due:
		queue_redraw()
	if _marks != null and (plot_due or marks_redraw_due()):
		_marks.queue_redraw()


## True on a frame in which the clock stepped the simulation when it had not stepped on the frame
## before: a display that follows the steps redraws on the next frame instead (where no step is
## due), so the step and the redraw do not stack. When the clock steps on consecutive frames there
## is no quiet frame to move to and the display keeps up at once, so it is never more than one
## frame behind the simulation.
func step_redraw_waits() -> bool:
	_note_steps()
	return SimClock.ticked_this_frame() and _step_frame_before != Engine.get_process_frames() - 1


## Notes which engine frames the clock stepped on, for `step_redraw_waits`.
func _note_steps() -> void:
	if SimClock.last_tick_frame != _step_frame:
		_step_frame_before = _step_frame
		_step_frame = SimClock.last_tick_frame


## Plotted positions change on simulation ticks. Between ticks Godot retains the last draw; keep
## navigation and symbol preparation at display speed, and everything else at the idle rate.
func plot_redraw_due() -> bool:
	return SimClock.sim_time != _drawn_sim_time or center_nm != _drawn_center or ppn != _drawn_ppn \
			or _anim - _last_draw_at >= IDLE_REFRESH_S or _awaiting_symbol_art


## The moving marks redraw every frame while one is on the chart, and once more to clear the last.
## A new chart animation belongs here and in `draw_marks`, not in the plot's `_draw`.
func marks_animating() -> bool:
	return _hit_flash > 0.0 or not _effects.is_empty() or not _threat_ring_points.is_empty() or _radio.is_fading(_anim)


func marks_redraw_due() -> bool:
	return _marks_shown or marks_animating()


## What `plot_redraw_due` compares against: this draw's clock, view and moment.
func _begin_plot_draw() -> void:
	_last_draw_at = _anim
	_drawn_sim_time = SimClock.sim_time
	_drawn_center = center_nm
	_drawn_ppn = ppn
	_threat_ring_points.clear()


func _expire_effects() -> void:
	for i in range(_effects.size() - 1, -1, -1):
		if _anim - float(_effects[i]["t0"]) > EFFECT_LIFE_S:
			_effects.remove_at(i)


## Own platforms lost this mission, remembered where they went down so the plot shows them in
## grey for a while. Own units only: an opposing loss is never shown unless the plot saw it.
func _record_wrecks() -> void:
	if unit_manager == null:
		return
	var now := SimClock.sim_time
	_wreck_sample_time = now
	_wreck_sample_at = _anim
	for u: Unit in unit_manager.units:
		if u.faction != player_faction:
			continue
		if u.alive:
			if not u.is_aircraft() or u.in_flight():
				_own_alive[u] = true
			else:
				_own_alive.erase(u)  # back aboard: a deck loss is its ship's, not its own mark
		elif _own_alive.has(u):
			_own_alive.erase(u)
			var domain := "air" if u.is_aircraft() else u.spec.domain
			_wrecks[u] = {"pos": SubmarineComms.reported_position(u), "domain": domain, "rotary": u.spec.can_hover, "t": now}
	for u in _wrecks.keys():
		var t: float = _wrecks[u]["t"]
		if now - t > WRECK_S or now < t:
			_wrecks.erase(u)


## Recent positions of every round in flight, so a missile draws a real curved trail rather
## than a straight stub. Presentation memory only; dropped when the round is gone.
func _record_weapon_trails() -> void:
	if weapon_manager == null:
		return
	var ref := reference_unit()
	var threat_revision := threat_manager.revision if threat_manager != null else -1
	if _trail_reference == ref and _weapon_trail_time == SimClock.sim_time and _weapon_trail_revision == weapon_manager.revision and _weapon_trail_threat_revision == threat_revision:
		return
	_weapon_trail_time = SimClock.sim_time
	_weapon_trail_revision = weapon_manager.revision
	_weapon_trail_threat_revision = threat_revision
	if _trail_reference != ref:
		_weapon_trails.clear()
		_trail_reference = ref
	var live: Dictionary = {}
	for w: Weapon in weapon_manager.in_flight:
		if w.phase == Weapon.Phase.DEAD:
			continue
		if not Debug.enabled and not WorldPresentation.own_round_shown(w, player_faction, ref, threat_manager):
			continue
		live[w.id] = true
		var arr: PackedVector2Array = _weapon_trails.get(w.id, PackedVector2Array())
		if arr.is_empty() or arr[arr.size() - 1].distance_to(w.position) > 0.02:
			arr.append(w.position)
			if arr.size() > 36:
				arr.remove_at(0)
			_weapon_trails[w.id] = arr
	# A reported round leaves a mark at each place it was measured, none while it is only carried on.
	for r: ThreatReport in WorldPresentation.reports_shown(threat_manager, ref):
		if not r.has_place():
			continue
		var key := "#%d" % r.number
		live[key] = true
		var arr: PackedVector2Array = _weapon_trails.get(key, PackedVector2Array())
		if arr.is_empty() or arr[-1].distance_to(r.position) > 0.02:
			arr.append(r.position)
			if arr.size() > 36:
				arr.remove_at(0)
			_weapon_trails[key] = arr
	for id in _weapon_trails.keys():
		if not live.has(id):
			_weapon_trails.erase(id)


## Presentation-only memory of where own units have been, sampled on simulation time so a
## trail reads the same at any acceleration.
func _record_trails() -> void:
	if unit_manager == null:
		return
	var now := SimClock.sim_time
	if now < _trail_last_s:
		_trails.clear()  # scenario restarted
		_trail_last_s = -1.0e9
	if now - _trail_last_s < TRAIL_INTERVAL_S:
		return
	_trail_last_s = now
	for u in _own_units():
		if not _trails.has(u):
			_trails[u] = PackedVector2Array()
		var arr: PackedVector2Array = _trails[u]
		arr.append(SubmarineComms.reported_position(u))
		if arr.size() > TRAIL_LENGTH:
			arr.remove_at(0)
		_trails[u] = arr


## Called by Main when the simulation reports something worth a flash on the map.
## kind: "hit", "miss", "intercept", "decoy", "destroyed", "launch", "splash", "refused".
## `own` marks our own events: our launches and defences, hits on and losses of our units. Any
## other event flashes only where the player could know of it, by the 3D view's witness rule: at
## the truth if a lookout could see it, at the plotted position if the plot holds `target`, and
## not at all otherwise. A refused order is the player's own mark and always shows.
func add_effect(pos: Vector2, kind: String, own := false, target: Unit = null) -> void:
	if not own and kind != "refused":
		pos = _witness(pos, target)
		if pos == Vector2.INF:
			return
	if own and (kind == "hit" or kind == "destroyed"):
		_hit_flash = 1.2
	# Flashes are white: on this chart a colour means an identity. A refused order reads in the
	# radio line's alert red.
	var col := COL_READOUT
	match kind:
		"miss", "splash", "decoy":
			col = Color(COL_READOUT, 0.7)
		"refused":
			col = COL_RADIO_ALERT
	_effects.append({"pos": pos, "t0": _anim, "kind": kind, "color": col})
	if _effects.size() > 40:
		_effects.remove_at(0)


## Where the player could place an event at `pos` (see `add_effect`), or Vector2.INF.
func _witness(pos: Vector2, target: Unit) -> Vector2:
	if unit_manager == null:
		return pos  # a chart with no picture behind it has nothing to keep back
	var tracks: Array = track_manager.get_tracks(player_faction) if track_manager != null else []
	return WorldPresentation.witness_point(pos, unit_manager.get_faction_units(player_faction), tracks, Detection.environment, target)


func reset_presentation() -> void:
	_pending_fit = false
	_earlier_views.clear()
	_later_views.clear()
	set_follow_selection(false)
	chart_marks.clear()
	set_move_mode(false)
	_last_click_ms = -1000000
	air_watch.reset()
	tasking_notice.reset()
	_hover.clear()
	_threats.clear()
	_threat_candidates.clear()
	_threat_cache_time = -1.0
	_threat_cache_revision = -1
	_radio.clear()
	_radio_layout.clear()
	_labels.clear()
	_label_queue.clear()
	_label_rows.clear()
	_merged_rows.clear()
	_trails.clear()
	_own_numbers.clear()
	_unit_label_keys.clear()
	# Let go of the last mission's units at once rather than at the next draw.
	_fleet_epoch += 1
	_fleet_key = []
	_fleet_read_at = -INF
	_fleet_units = []
	_groups_key = []
	_groups = {}
	_group_members = {}
	_air_board_key = []
	_air_board_lines = []
	_wrecks.clear()
	_own_alive.clear()
	_wreck_sample_time = -INF
	_clear_range_circle()
	annotations.clear()
	_weapon_trails.clear()
	_trail_reference = null
	_weapon_trail_time = -1.0
	_weapon_trail_revision = -1
	_weapon_trail_threat_revision = -1
	_effects.clear()
	_hit_flash = 0.0
	_threat_ring_points.clear()
	_trail_last_s = -1.0e9


# --- View transform ---------------------------------------------------------------------

func world_to_screen(w: Vector2) -> Vector2:
	var d := w - center_nm
	return Vector2(size.x * 0.5 + d.x * ppn, size.y * 0.5 - d.y * ppn)


func screen_to_world(s: Vector2) -> Vector2:
	return Vector2(center_nm.x + (s.x - size.x * 0.5) / ppn, center_nm.y - (s.y - size.y * 0.5) / ppn)


## Bounds left clear for fitted units and targets. The chart carries no chrome, so this is the whole
## control, less the symbol key's strip on the left while the key is showing.
func unobstructed_chart_rect() -> Rect2:
	var left := 0.0
	if show_key:
		var key := _symbol_key_rect()
		left = minf(key.position.x + key.size.x + 8.0, maxf(size.x - 1.0, 0.0))
	return Rect2(Vector2(left, 0.0), Vector2(maxf(size.x - left, 1.0), maxf(size.y, 1.0)))


## The opening fit gets a second chance after the window lays out its panes. A loaded view
## cancels this pending fit, even when the load and the first layout happen in the same frame.
func fit_initial_view(center: Vector2, extent_nm: float) -> void:
	fit_to(center, extent_nm, false)
	_pending_fit = true
	call_deferred("_apply_pending_fit")


func fit_to(center: Vector2, extent_nm: float, remember := true) -> void:
	set_follow_selection(false)
	_fit_records_history = remember
	_fit_center = center
	_fit_extent = extent_nm
	_pending_fit = true
	_apply_pending_fit()


func _apply_pending_fit() -> void:
	if not _pending_fit or size.x <= 0.0 or size.y <= 0.0:
		return
	_pending_fit = false
	var before := chart_view()
	var chart := unobstructed_chart_rect()
	ppn = clampf(minf(chart.size.x, chart.size.y) / maxf(_fit_extent, 1.0), MIN_PPN, MAX_PPN)
	_center_world_in_chart(_fit_center)
	if _fit_records_history:
		remember_chart_jump(before)


func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	reveal_on_return = false
	_pending_fit = false
	var anchor := screen_to_world(screen_pos)
	ppn = clampf(ppn * factor, MIN_PPN, MAX_PPN)
	_place_chart_anchor(anchor, screen_pos)


## Solve from the original grab point. Applying a correction to the current
## centre would round again on release, even if the pointer hasn't moved.
func _place_chart_anchor(anchor: Vector2, screen_pos: Vector2) -> void:
	center_nm = Vector2(anchor.x - (screen_pos.x - size.x * 0.5) / ppn, anchor.y + (screen_pos.y - size.y * 0.5) / ppn)


## Recentres the view on a point without touching zoom. Used to snap back to a unit or track
## the player has lost track of on a spread-out picture, without re-fitting the whole scale.
func center_on(world_pos: Vector2) -> void:
	var before := chart_view()
	preview_chart_pan(world_pos, true)
	remember_chart_jump(before)


## While dragging the regional frame, preserve the grab offset. A jump
## from outside it instead centres a position clear of the symbol key.
func preview_chart_pan(world_pos: Vector2, clear_key := false) -> void:
	_pending_fit = false
	set_follow_selection(false)
	if clear_key:
		_center_world_in_chart(world_pos)
	else:
		center_nm = world_pos


func chart_view() -> Dictionary:
	return {"center": center_nm, "ppn": ppn}


## A save can occur between mouse down and release. Keep the last accepted
## picture and the follow switch together, without interrupting the drag.
func capture_navigation() -> Dictionary:
	if _drag_mode == DragMode.PAN and _drag_moved:
		return {"view": _pan_view.duplicate(), "follow": _pan_follow}
	return {"view": chart_view(), "follow": follow_selection}


func restore_chart_view(view: Dictionary) -> void:
	var center: Variant = view.get("center")
	var zoom: Variant = view.get("ppn", ppn)
	if not (zoom is float or zoom is int):
		return
	var scale_px := float(zoom)
	if not center is Vector2 or not center.is_finite() or not is_finite(scale_px) or scale_px <= 0.0:
		return
	_pending_fit = false
	set_follow_selection(false)
	center_nm = center
	ppn = clampf(scale_px, MIN_PPN, MAX_PPN)
	queue_redraw()


## Jumps, fits and completed pans add history. Following a moving ship and rolling the wheel
## leave the original view one step away. History contains positions and scale, never units.
func remember_chart_jump(before: Dictionary) -> void:
	if before == chart_view():
		return
	_later_views.clear()
	if _earlier_views.is_empty() or _earlier_views.back() != before:
		_earlier_views.append(before)
		if _earlier_views.size() > CHART_HISTORY_LIMIT:
			_earlier_views.pop_front()


func can_revisit_chart_view(forward := false) -> bool:
	return not (_later_views if forward else _earlier_views).is_empty()


func revisit_chart_view(forward := false) -> void:
	var source := _later_views if forward else _earlier_views
	var destination := _earlier_views if forward else _later_views
	var current := chart_view()
	while not source.is_empty():
		var view: Dictionary = source.pop_back()
		if view != current:
			destination.append(current)
			restore_chart_view(view)
			return


func _center_world_in_chart(world_pos: Vector2) -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		center_nm = world_pos
		return
	var target := unobstructed_chart_rect().get_center()
	var delta := target - size * 0.5
	center_nm = world_pos - Vector2(delta.x / maxf(ppn, MIN_PPN), -delta.y / maxf(ppn, MIN_PPN))


## Focuses the current command problem. A single platform keeps the current zoom; a group or a
## shooter/target pair is fitted together so "focus" cannot leave every selected symbol offscreen.
func center_on_selection() -> void:
	if selected.is_empty():
		if selected_track != null:
			center_on(symbol_position(selected_track))
		else:
			fit_to_fleet()
		return
	if selected.size() == 1 and selected_track == null:
		center_on(SubmarineComms.reported_position(selected[0] as Unit))
		return
	var points := PackedVector2Array()
	for u: Unit in selected:
		points.append(SubmarineComms.reported_position(u))
	if selected_track != null:
		points.append(symbol_position(selected_track))
	_fit_points(points)


func _fit_points(points: PackedVector2Array) -> void:
	if points.is_empty():
		return
	var lo := points[0]
	var hi := points[0]
	for point in points:
		lo.x = minf(lo.x, point.x)
		lo.y = minf(lo.y, point.y)
		hi.x = maxf(hi.x, point.x)
		hi.y = maxf(hi.y, point.y)
	fit_to((lo + hi) * 0.5, maxf(hi.x - lo.x, hi.y - lo.y) * 1.35 + 6.0)


## Fits the whole own-force to the view, the way the scenario's initial picture does. Recovers
## the display after the fleet has spread out or the view has been panned away from it.
func fit_to_fleet() -> void:
	var own := _own_units()
	if own.is_empty():
		return
	var points := PackedVector2Array()
	for u in own:
		points.append(SubmarineComms.reported_position(u))
	_fit_points(points)


func _keyboard_pan(delta: float) -> void:
	if not keyboard_navigation_enabled or menu_open or not is_visible_in_tree():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and focus != self:
		return
	var dir := Vector2.ZERO
	# Arrow keys only: A, W and S are command-screen hotkeys (status boards, route, scale), and a
	# tap on one of them must not also nudge the chart.
	if Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_UP):
		dir.y += 1.0
	if Input.is_key_pressed(KEY_DOWN):
		dir.y -= 1.0
	if dir != Vector2.ZERO:
		set_follow_selection(false)
		center_nm += dir.normalized() * KEY_PAN_PX_PER_S * delta / ppn


## +/- (and the numpad equivalents) zoom on the screen centre, for a wheel-free way to work the
## scale — smooth and continuous while held, matching the feel of the wheel step.
func _keyboard_zoom(delta: float) -> void:
	if not keyboard_navigation_enabled or menu_open or not is_visible_in_tree():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and focus != self:
		return
	var dir := 0.0
	if Input.is_key_pressed(KEY_EQUAL) or Input.is_key_pressed(KEY_KP_ADD):
		dir += 1.0
	if Input.is_key_pressed(KEY_MINUS) or Input.is_key_pressed(KEY_KP_SUBTRACT):
		dir -= 1.0
	if dir != 0.0:
		_zoom_at(size * 0.5, pow(ZOOM_STEP, dir * delta * KEYBOARD_ZOOM_RATE))


# --- Input ------------------------------------------------------------------------------

## Position, depth, hover cards, highlights and drag overlays move at pointer
## speed. A pan, an active range circle or a plotted preview changes the chart.
func _pointer_only() -> bool:
	if range_circle == RangeCircle.ARMED:
		return false
	if _drag_mode in [DragMode.BOX, DragMode.ZOOM, DragMode.RULER]:
		return true
	return _drag_mode == DragMode.NONE and interaction_mode in [InteractionMode.SELECT, InteractionMode.RULER]


func _refresh_pointer() -> void:
	if _cursor == null or not _pointer_only():
		queue_redraw()
		return
	_coordinates.queue_redraw()
	_cursor.queue_redraw()
	if _drag_mode != DragMode.NONE or interaction_mode == InteractionMode.RULER:
		_marks.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_refresh_pointer()
	else:
		queue_redraw()
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		# A drag owns its matching release even when the pointer leaves the chart. Otherwise the
		# rejected release leaves the pan/box latch active indefinitely.
		var finishes_drag := not mouse.pressed and _drag_mode != DragMode.NONE and mouse.button_index == _drag_button
		if not finishes_drag and not _chart_accepts_point(mouse.position):
			accept_event()
			return
		_handle_mouse_button(event)
		accept_event()
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event)
	elif event is InputEventPanGesture:
		var pan := event as InputEventPanGesture
		set_follow_selection(false)
		center_nm += Vector2(pan.delta.x, -pan.delta.y) * 28.0 / maxf(ppn, MIN_PPN)
		accept_event()
	elif event is InputEventMagnifyGesture:
		var magnify := event as InputEventMagnifyGesture
		_zoom_at(magnify.position, clampf(magnify.factor, 0.5, 2.0))
		accept_event()


## The whole chart takes commands: there is no header, footer or card to click through to.
func _chart_accepts_point(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(point)


## Inspect a plotted round without changing the shooter or contact selection. Enemy rounds
## use the hooked observer's picture and never expose a launcher or an enemy target at truth.
func _get_tooltip(at: Vector2) -> String:
	if _tasking_at(at):
		return tasking_notice.tooltip(at)
	if _air_board_at(at):
		return air_watch.tooltip(at)
	var report := _radio_at(at)
	if not report.is_empty():
		return "Locate the position reported at %s. Keep selection. Press [ to go back." % report.stamp
	if interaction_mode == InteractionMode.RULER:
		return ""
	var handle := station_handle_at(at, _hover_sample())
	if not handle.is_empty():
		return "Drag to resize the area; Escape or right-click cancels." if handle["mode"] == DragMode.RADIUS else "Drag to move this station, keeping assigned units. Escape or right-click cancels."
	var hit := _weapon_at(at)
	if hit is ThreatReport:
		var r := hit as ThreatReport
		var entry := CommanderPicture.entry_for(_threats, r)
		var answer := DefenceAnswer.force(unit_manager, threat_manager, weapon_manager, r, entry["target"], SimClock.sim_time) if not entry.is_empty() else {}
		return "\n".join(ThreatText.card(r, entry, SimClock.sim_time, DefenceAnswer.line(answer)))
	if hit == null:
		return ""
	var w := hit as Weapon
	var lines := PackedStringArray(["OWN WEAPON #%d — %s" % [w.id, w.spec.display_name]])
	lines.append("Course %03d° · Speed %d kn" % [int(roundf(w.heading_deg)) % 360, int(w.spec.speed_kn)])
	if w.shooter != null:
		lines.append("Fired by %s" % w.shooter.callsign)
	if w.is_interceptor():
		var against := threat_manager.report_chased(w) if threat_manager != null else null
		if against != null and against.has_place():
			lines.append("Intercepting weapon %s · estimated %s" % [against.tag(), Track._fmt_age(w.time_to_reach_s(against.position_at(SimClock.sim_time)))])
		else:
			lines.append("Intercepting a weapon no longer held")
	elif w.target_track != null:
		lines.append("Target %s · estimated %s to aim point" % [w.target_track.label(), Track._fmt_age(w.time_to_reach_s(w.aim_point))])
	lines.append("%s · %.1f nm range remaining" % ["Terminal" if w.phase == Weapon.Phase.TERMINAL else "Cruise", maxf(w.spec.max_range_nm - w.distance_flown_nm, 0.0)])
	return "\n".join(lines)


## The plotted round nearest the cursor: one of our own (a Weapon), or a reported one (a
## ThreatReport), where the report puts it. `inbound_only` skips our own, so an own SAM closing on a
## round never stands in front of it for a right-click.
func _weapon_at(screen_pos: Vector2, inbound_only := false) -> RefCounted:
	if weapon_manager == null or not _chart_accepts_point(screen_pos):
		return null
	var observer := reference_unit()
	var best: RefCounted = null
	var distance_sq := 12.0 * 12.0
	if not inbound_only:
		for w: Weapon in weapon_manager.in_flight:
			if not WorldPresentation.own_round_shown(w, player_faction, observer, threat_manager):
				continue
			var d := world_to_screen(w.position).distance_squared_to(screen_pos)
			if d < distance_sq:
				best = w
				distance_sq = d
	for r: ThreatReport in WorldPresentation.reports_shown(threat_manager, observer):
		if inbound_only and r.category == "air_missile" and CommanderPicture.entry_for(_threats, r).is_empty():
			continue
		var d := _report_mark(r).distance_squared_to(screen_pos)
		if d < distance_sq:
			best = r
			distance_sq = d
	return best


## Where a report's mark is on the chart: its place, or the end of its bearing line.
func _report_mark(r: ThreatReport) -> Vector2:
	if r.has_place():
		return world_to_screen(r.position_at(SimClock.sim_time))
	return world_to_screen(r.bearing_origin + Geo.heading_to_vector(r.bearing_deg) * REPORT_LINE_NM)


## How far a bearing on a round is drawn. It says nothing of the range.
const REPORT_LINE_NM := 12.0


func _handle_mouse_button(e: InputEventMouseButton) -> void:
	_mouse = e.position
	# A cancelled release belongs to the window system. It must never
	# place a waypoint, finish a selection or issue a right-click order.
	if e.canceled:
		if _drag_button == e.button_index:
			cancel_drag()
		return
	# A location jump must not send an order to the water below.
	if _drag_mode == DragMode.NONE and _tasking_at(e.position) and not (e.alt_pressed and e.button_index == MOUSE_BUTTON_LEFT):
		tasking_notice.handle(self, e)
		return
	# A live air row or header owns its pointer, including right-clicks.
	# A drag that started on the chart still owns its matching release.
	if _drag_mode == DragMode.NONE and _air_board_at(e.position) and not (e.alt_pressed and e.button_index == MOUSE_BUTTON_LEFT):
		air_watch.handle(self, e)
		return
	# The labelled button owns either click. The rest of the message
	# leaves the chart available for orders, zooming and drags.
	if _drag_mode == DragMode.NONE and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and not (e.alt_pressed and e.button_index == MOUSE_BUTTON_LEFT):
		var report := _radio_at(e.position)
		if not report.is_empty():
			if e.pressed:
				center_on(report.fix)
			return
	if not e.pressed and _drag_button == e.button_index and e.position.distance_to(_drag_start) > DRAG_THRESHOLD_PX:
		# The OS can coalesce away the last motion event. Never turn a drag into an order.
		_drag_moved = true
	if e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
		# Only the button that began a gesture can finish it. Right-click cancels
		# an edit or selection without turning the second release into an order.
		if _drag_mode != DragMode.NONE:
			if e.pressed and e.button_index == MOUSE_BUTTON_RIGHT and _drag_button != MOUSE_BUTTON_RIGHT:
				cancel_interaction_mode()
				return
			if e.pressed or e.button_index != _drag_button:
				return
			if _drag_mode == DragMode.PAN:
				_finish_pan(e)
				return
			if _drag_mode == DragMode.ZOOM:
				_finish_zoom_or_pick(e)
				return
		elif e.pressed and classic_zoom and (e.ctrl_pressed or e.meta_pressed) and e.button_index != MOUSE_BUTTON_MIDDLE:
			grab_focus()
			_begin_drag(DragMode.ZOOM if e.button_index == MOUSE_BUTTON_LEFT else DragMode.PAN, e)
			_classic_click = true
			return
	match e.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if e.pressed:
				_zoom_at(e.position, pow(ZOOM_STEP, maxf(e.factor, 0.25)))
		MOUSE_BUTTON_WHEEL_DOWN:
			if e.pressed:
				_zoom_at(e.position, 1.0 / pow(ZOOM_STEP, maxf(e.factor, 0.25)))
		MOUSE_BUTTON_LEFT:
			# Option-drag is always a camera gesture, including while Plot Move is armed.
			if e.pressed and e.alt_pressed:
				grab_focus()
				_begin_drag(DragMode.PAN, e)
				return
			if interaction_mode == InteractionMode.RULER:
				if e.pressed:
					grab_focus()
					_begin_drag(DragMode.RULER, e)
					ruler.press_nm = screen_to_world(e.position)
				elif _drag_mode == DragMode.RULER:
					if _chart_accepts_point(e.position):
						ruler.place(screen_to_world(e.position), _drag_moved, _shift_at_press or e.shift_pressed)
						tool_step_changed.emit()
					_end_drag()
				return
			if interaction_mode == InteractionMode.PICK:
				if e.pressed:
					grab_focus()
					if not _insert_pick.is_empty():
						_place_turn(screen_to_world(e.position))
					elif _pick_contact:
						var picked := _track_at(e.position)
						if picked == null:
							add_effect(screen_to_world(e.position), "refused")
						else:
							_finish_pick()
							contact_picked.emit(picked)
					else:
						_finish_pick()
						point_picked.emit(screen_to_world(e.position))
				return
			if interaction_mode == InteractionMode.PATROL:
				if e.pressed:
					grab_focus()
					if not _patrol_started:
						_patrol_corner = screen_to_world(e.position)
						_patrol_started = true
						tool_step_changed.emit()
					elif _patrol_clearing:
						var area := Rect2(_patrol_corner, screen_to_world(e.position) - _patrol_corner).abs()
						if clearance_accepted(area) > 0:
							mine_clearance_requested.emit(area)
							set_move_mode(false)
						else:
							add_effect(screen_to_world(e.position), "refused")
					else:
						var patrol := Order.patrol_box(_patrol_corner, screen_to_world(e.position))
						var valid := false
						for u: Unit in selected:
							valid = valid or UnitManager.patrol_rejection(u, patrol.route) == ""
						if valid:
							patrol_order_requested.emit(patrol)
							set_move_mode(false)
						else:
							add_effect(screen_to_world(e.position), "refused")
				return
			if interaction_mode == InteractionMode.MOVE:
				if e.pressed:
					grab_focus()
					if _unit_at(e.position) != null or _track_at(e.position) != null:
						_click_select(e.position, e.shift_pressed)
					else:
						var target := screen_to_world(e.position)
						var acceptance := _move_acceptance(target)
						var why := ""
						if acceptance.accepted == 0:
							why = acceptance.title(e.shift_pressed or _chaining_route)
						elif selected.size() == 1:
							why = UnitManager.move_rejection(selected[0], Order.move(target, e.shift_pressed or _chaining_route))
						if not why.is_empty():
							add_effect(target, "refused")
							post_message(why, "alert")
						else:
							move_order_requested.emit(target, e.shift_pressed or _chaining_route)
							_chaining_route = e.shift_pressed
							if not e.shift_pressed:
								set_move_mode(false)
				return
			if e.pressed:
				grab_focus()
				if e.ctrl_pressed or e.meta_pressed:
					_begin_drag(DragMode.ZOOM, e)
					return
				var handle := station_handle_at(e.position)
				if not handle.is_empty() and not e.shift_pressed:
					_drag_mission = handle.get("mission") as AirMission
					_drag_escort = handle.get("unit") as Unit
					_begin_drag(handle["mode"] as DragMode, e)
					post_message("Drag station handle; release to apply. Escape or right-click cancels.")
				elif not e.shift_pressed and _begin_leg_drag(e):
					return
				else:
					_begin_drag(DragMode.BOX, e)
			elif _drag_button == MOUSE_BUTTON_LEFT:
				if _drag_mode == DragMode.WAYPOINT:
					_finish_leg_drag(e.position)
					return
				if _drag_mode in [DragMode.STATION, DragMode.RADIUS, DragMode.ESCORT]:
					if _drag_moved and _chart_accepts_point(e.position):
						var destination := screen_to_world(e.position)
						if _drag_mode == DragMode.STATION:
							mission_station_move_requested.emit(_drag_mission, destination)
						elif _drag_mode == DragMode.RADIUS:
							mission_radius_change_requested.emit(_drag_mission, clampf(_drag_mission.station.distance_to(destination), AirMissionManager.MIN_RADIUS_NM, AirMissionManager.MAX_RADIUS_NM))
						else:
							escort_station_move_requested.emit(_drag_escort, destination)
					elif _drag_moved:
						post_message("Station edit cancelled; release inside the chart to apply.")
					_end_drag()
					return
				if _drag_moved and _drag_mode == DragMode.BOX:
					_box_select(Rect2(_drag_start, e.position - _drag_start), _shift_at_press or e.shift_pressed)
				elif not _drag_moved and _chart_accepts_point(e.position):
					if _click_select(e.position, e.shift_pressed):
						_check_double_click(e.position)
					else:
						_last_click_ms = -1000000
				_end_drag()
		MOUSE_BUTTON_MIDDLE:
			if e.pressed:
				_begin_drag(DragMode.PAN, e)
		MOUSE_BUTTON_RIGHT:
			if interaction_mode != InteractionMode.SELECT:
				if e.pressed:
					set_move_mode(false)
				return
			if e.pressed:
				_begin_drag(DragMode.PAN, e)


## A right-click without a drag, the classic display's way: transit at once on open water with a
## controllable unit hooked; attack a hostile or investigate an unknown at once with one hooked;
## otherwise hook what is under the cursor and ask the shell for a menu. Shift always asks for
## the menu on a contact, for the weapon and salvo choices.
func _right_click(e: InputEventMouseButton) -> void:
	if e.ctrl_pressed or e.meta_pressed:
		var contact := _track_at(e.position)
		if contact != null:
			engage_requested.emit(contact)
			return
	var ctx := context_at(e.position)
	match String(ctx["kind"]):
		"weapon":
			if not e.shift_pressed and _has_controllable_selection():
				intercept_requested.emit(ctx["report"])
				return
		"track":
			var t: Track = ctx["track"]
			select_track(t)
			if not e.shift_pressed and _has_controllable_selection():
				match default_contact_verb(t):
					"attack":
						attack_requested.emit(t)
						return
					"investigate":
						investigate_requested.emit(t)
						return
		"own_unit":
			var u: Unit = ctx["unit"]
			if not selected.has(u):
				select_units([u])
			elif _inspecting_track:
				_inspecting_track = false
				selection_changed.emit(selected)
		"turn_handle":
			begin_turn_insert(ctx["waypoint_unit"], ctx["waypoint_index"])
			return
		"water", "empty":
			if request_move(ctx["world_pos"], e.shift_pressed):
				return
	ctx["viewport_pos"] = get_global_transform_with_canvas() * e.position if is_inside_tree() else e.position
	context_menu_requested.emit(e.position, ctx)


## What a bare right-click does to a contact, from the plot alone: "attack" a contact the plot
## calls hostile, "investigate" one whose allegiance is still unknown (a class from an emitter or a
## sound is not an identity, so it is still worth closing to look at), "" (the menu) for a neutral
## or friendly one or a contact already lost.
static func default_contact_verb(t: Track) -> String:
	if t == null or t.confirmed_destroyed or t.status == Track.Status.LOST or t.is_bearing_only():
		return ""
	if t.identity == "HOSTILE":
		return "attack"
	if t.identity == "UNKNOWN":
		return "investigate"
	return ""


## The cursor over the chart says what a right-click would do: a cross over a contact the hooked
## platforms would attack, a query over one they would investigate, the arrow otherwise.
func hover_cursor_shape(screen_pos: Vector2) -> Control.CursorShape:
	if _tasking_at(screen_pos) or not _radio_at(screen_pos).is_empty():
		return Control.CURSOR_POINTING_HAND
	if _air_board_at(screen_pos):
		return Control.CURSOR_POINTING_HAND if air_watch.target_at(screen_pos).has_area() else Control.CURSOR_ARROW
	if interaction_mode != InteractionMode.SELECT:
		return Control.CURSOR_CROSS
	var sample := _hover_sample()
	var hit := _symbol_at(screen_pos, true, sample)
	if hit == null and (not station_handle_at(screen_pos, sample).is_empty() or not _editable_leg(screen_pos, sample).is_empty()):
		return Control.CURSOR_DRAG
	if not _has_controllable_selection():
		return Control.CURSOR_ARROW
	if hit is ThreatReport:
		return Control.CURSOR_CROSS
	match default_contact_verb(hit as Track):
		"attack":
			return Control.CURSOR_CROSS
		"investigate":
			return Control.CURSOR_HELP
	return Control.CURSOR_ARROW


## What a right-click at this chart pixel is on, for the shell's menus: kind is "own_unit",
## "weapon" (a detected inbound round), "track", "waypoint", "turn_handle", "water" (open water) or "empty" (land
## the chart shows). The nearest plotted symbol wins over a waypoint.
func context_at(screen_pos: Vector2) -> Dictionary:
	var world := screen_to_world(screen_pos)
	var ctx := {"kind": "water", "unit": null, "report": null, "track": null, "waypoint_unit": null, "waypoint_index": -1, "world_pos": world}
	var hit := _symbol_at(screen_pos, true)
	if hit is Unit:
		ctx["kind"] = "own_unit"
		ctx["unit"] = hit
		return ctx
	if hit is ThreatReport:
		ctx["kind"] = "weapon"
		ctx["report"] = hit
		return ctx
	if hit is Track:
		ctx["kind"] = "track"
		ctx["track"] = hit
		return ctx
	var wp := _waypoint_at(screen_pos)
	if not wp.is_empty():
		ctx["kind"] = "waypoint"
		ctx["waypoint_unit"] = wp["unit"]
		ctx["waypoint_index"] = wp["index"]
		return ctx
	var handle := _insert_at(screen_pos)
	if not handle.is_empty():
		ctx["kind"] = "turn_handle"
		ctx["waypoint_unit"] = handle["unit"]
		ctx["waypoint_index"] = handle["index"]
		return ctx
	if _chart_land_at(world):
		ctx["kind"] = "empty"
	return ctx


## The shell's "Delete leg" for a waypoint the chart reported in a context menu.
func request_waypoint_delete(unit: Unit, index: int) -> void:
	if unit != null and index >= 0 and index < unit.waypoints.size():
		waypoint_delete_requested.emit(unit, index)


func _handle_mouse_motion(e: InputEventMouseMotion) -> void:
	_mouse = e.position
	# Some platforms omit the release altogether outside the window.
	# Recover when the pointer returns, even with a different button held.
	if _drag_mode != DragMode.NONE and (e.button_mask & DRAG_MASK[_drag_button]) == 0:
		cancel_drag()
	if _drag_mode == DragMode.NONE:
		mouse_default_cursor_shape = hover_cursor_shape(e.position)
		return
	_drag_additive = _shift_at_press or e.shift_pressed
	if not _drag_moved and e.position.distance_to(_drag_start) > DRAG_THRESHOLD_PX:
		_drag_moved = true
	if _drag_mode == DragMode.PAN and _drag_moved:
		_pan_to(e.position)


## The last motion can be missing or several can arrive as one. Anchor to
## the point under the original press instead of accumulating mouse deltas.
func _pan_to(at: Vector2) -> void:
	set_follow_selection(false)
	_place_chart_anchor(_pan_anchor, at)


func _finish_pan(e: InputEventMouseButton) -> void:
	var clicked := not _drag_moved and _chart_accepts_point(e.position)
	var zoom_out := _classic_click
	var additive := _shift_at_press or e.shift_pressed
	if _drag_moved:
		_pan_to(e.position)
		remember_chart_jump(_pan_view)
	_end_drag()
	if not clicked:
		return
	# An undecided left pan began with Alt/Option. Leave every plotting tool
	# alone, even when its first point is on a symbol.
	if e.button_index == MOUSE_BUTTON_LEFT and interaction_mode == InteractionMode.SELECT:
		_click_select(e.position, additive, true)
	elif e.button_index == MOUSE_BUTTON_RIGHT:
		if zoom_out:
			_zoom_at(e.position, 0.5)
		else:
			_right_click(e)


func _begin_drag(mode: DragMode, e: InputEventMouseButton) -> void:
	if _drag_mode != DragMode.NONE:
		return
	_drag_mode = mode
	_drag_button = e.button_index
	_drag_start = e.position
	_shift_at_press = e.shift_pressed
	_drag_additive = _shift_at_press
	_drag_moved = false
	if mode == DragMode.PAN:
		_pan_view = chart_view()
		_pan_follow = follow_selection
		_pan_anchor = screen_to_world(e.position)
		mouse_default_cursor_shape = Control.CURSOR_DRAG


func drag_pending() -> bool:
	return _drag_mode != DragMode.NONE


## Drops any drag in progress. The chart moves between the top area and the 3D pane (G, F10), and
## a control that leaves the tree mid-drag never hears the release that would have ended it.
func cancel_drag() -> void:
	if _drag_mode == DragMode.PAN and _drag_moved:
		restore_chart_view(_pan_view)
		set_follow_selection(_pan_follow)
	if _drag_mode != DragMode.NONE:
		_end_drag()


## A release made while another window has focus never arrives either. Without this, a station
## drag left latched by Alt-Tab is applied by the next ordinary click wherever it lands.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel_drag()


func _end_drag() -> void:
	queue_redraw()
	_classic_click = false
	_pan_view = {}
	_drag_mode = DragMode.NONE
	_drag_button = MOUSE_BUTTON_NONE
	_drag_moved = false
	_drag_mission = null
	_drag_escort = null
	_drag_leg = {}
	mouse_default_cursor_shape = Control.CURSOR_CROSS if interaction_mode != InteractionMode.SELECT else Control.CURSOR_ARROW


## Explicit handles avoid stealing platform or contact selection. A station's label remains
## reachable when an aircraft or a contact is sitting directly over its centre. East-edge handles
## resize the area.
func station_handle_at(at: Vector2, sample: ChartHover = null) -> Dictionary:
	if interaction_mode != InteractionMode.SELECT or _unit_at(at, sample) != null or _track_at(at, sample) != null:
		return {}
	if simulation != null and simulation.air_mission_manager != null:
		for m: AirMission in simulation.air_mission_manager.active_missions(player_faction):
			if mission_on_contact(m) or m.cancelled:
				continue
			var centre := world_to_screen(m.station)
			var radius := m.radius_nm * ppn
			if (centre + Vector2(radius, 0)).distance_to(at) <= 9.0:
				return {"mode": DragMode.RADIUS, "mission": m}
			if centre.distance_to(at) <= 9.0 or Rect2(centre + Vector2(-48, -maxf(radius, 8.0) - 23.0), Vector2(96, 24)).has_point(at):
				return {"mode": DragMode.STATION, "mission": m}
	if sample != null:
		return sample.escort_at(at)
	var units := _own_units()
	var packed := FleetOverview.members(FleetOverview.own(units, ppn))
	for u in units:
		if u.station_kind == "formation" and u.station_leader != null and u.station_leader.alive and not packed.has(u):
			if world_to_screen(escort_station_point(u)).distance_to(at) <= 9.0:
				return {"mode": DragMode.ESCORT, "unit": u}
	return {}


static func escort_station_point(u: Unit) -> Vector2:
	var leader := u.station_leader
	if leader == null:
		return Vector2.INF
	var axis := u.station_axis_deg if u.station_axis_deg >= 0.0 else SubmarineComms.reported_heading(leader)
	return SubmarineComms.reported_position(leader) + Geo.heading_to_vector(axis) * u.station_offset.y + Geo.heading_to_vector(axis + 90.0) * u.station_offset.x


static func own_hover_lines(u: Unit, now: float) -> PackedStringArray:
	var lines := PackedStringArray([u.callsign, u.spec.display_name])
	if not SubmarineComms.connected(u):
		var health := float(u.comms_report.get("health", u.spec.health))
		var damage := clampi(int(roundf(100.0 * (1.0 - health / maxf(u.spec.health, 1.0)))), 0, 100)
		lines.append("LAST REPORT · CSE %03d° · %.0f kn · %.0f m · %d%% damage" % [int(SubmarineComms.reported_heading(u)) % 360, SubmarineComms.reported_speed(u), SubmarineComms.reported_depth(u), damage])
		lines.append(SubmarineComms.status(u, now))
		lines.append("Orders queue until the next check-in")
	else:
		lines.append("%s  ·  %s" % [Damage.condition_text(u), Damage.damage_report(u)])
		lines.append(DataDisplay.navigation_text(u))
	lines.append("Click to command · Right-click for orders")
	return lines


# --- Selection --------------------------------------------------------------------------

## Own units that are actually on the board. An aircraft in a hangar is not drawn, not clickable
## and not box-selectable; it is reached through the ship that carries it.
func _own_units() -> Array[Unit]:
	if unit_manager == null:
		return []
	# The plot asks for this a dozen times a draw (units, rings, readouts, reference unit), and
	# nothing changes during one draw, so it builds the list once.
	if _own_in_draw:
		return _own_cache
	return unit_manager.get_engageable_units(player_faction)


## `_own_units` for the plot and the regional display: the same list, built once per simulation
## step instead of once per draw. Who is on the board, and where each unit last reported from,
## change when the clock steps the simulation, an order is given (a launch while paused) or a
## mission is loaded (which resets the presentation, see `reset_presentation`); a pan or a zoom
## redraws a big fleet from this. A unit added between steps changes the roster's size and is
## picked up at once; any other edit made while paused is picked up at the idle rate, as the
## plot's idle redraw always did, because the list is read again once it is that old. Nothing
## here is written back to a unit. Never mutate the returned array.
func _plot_fleet() -> Array[Unit]:
	if unit_manager == null:
		if not _fleet_key.is_empty():
			_fleet_key = []
			_fleet_units = []
		return _fleet_units
	_watch_orders()
	var key := [unit_manager.get_instance_id(), player_faction, SimClock.sim_time, unit_manager.units.size(), _fleet_epoch, _order_count]
	if key == _fleet_key and _anim - _fleet_read_at < IDLE_REFRESH_S and _anim >= _fleet_read_at:
		return _fleet_units
	_fleet_key = key
	_fleet_read_at = _anim
	_fleet_builds += 1
	_fleet_units = unit_manager.get_engageable_units(player_faction)
	var n := _fleet_units.size()
	_fleet_at.resize(n)
	_fleet_heading.resize(n)
	_fleet_speed.resize(n)
	_fleet_connected.resize(n)
	_fleet_on_deck.resize(n)
	_fleet_domain.resize(n)
	for i in n:
		var u := _fleet_units[i]
		# What SubmarineComms.reported_* return, asking whether the unit is in touch once, not four
		# times: in touch, the report is the unit itself.
		var linked := SubmarineComms.connected(u)
		if linked:
			_fleet_at[i] = u.position
			_fleet_heading[i] = u.heading_deg
			_fleet_speed[i] = u.speed_kn
		else:
			_fleet_at[i] = SubmarineComms.reported_position(u)
			_fleet_heading[i] = SubmarineComms.reported_heading(u)
			_fleet_speed[i] = SubmarineComms.reported_speed(u)
		_fleet_connected[i] = int(linked)
		_fleet_on_deck[i] = int(u.flight_state == Unit.FlightState.RECOVERING and FlightSchedule.over_landing_site(u))
		_fleet_domain[i] = _unit_domain(u)
	return _fleet_units


## The fleet's badges (FleetOverview.own) and their members for the plot. Kept while the fleet
## (`_plot_fleet`, which counts the orders given: an order can form or break a group between
## steps) and the scale are unchanged.
func _plot_groups() -> Dictionary:
	var key := [_fleet_builds, ppn]
	if key != _groups_key:
		_groups_key = key
		_groups = FleetOverview.own(_fleet_units, ppn)
		_group_members = FleetOverview.members(_groups)
	return _groups


## Counts the orders given through the roster the chart shows, for the plot's caches. Listening
## changes nothing in the simulation: the count is the chart's own.
func _watch_orders() -> void:
	if _order_source == unit_manager:
		return
	if is_instance_valid(_order_source) and _order_source.order_issued.is_connected(_count_order):
		_order_source.order_issued.disconnect(_count_order)
	_order_source = unit_manager
	if unit_manager != null:
		unit_manager.order_issued.connect(_count_order)
	_order_count += 1


func _count_order(_unit: Unit, _order: Order) -> void:
	_order_count += 1


func _visible_tracks() -> Array:
	# The force plot, whatever is hooked: a commander with a merchant or a deep boat under the
	# cursor still has every contact his ships report.
	return CommanderPicture.tracks(track_manager, unit_manager, player_faction)


## Priority navigation keeps a busy watch actionable: confirmed hostiles first, then unknowns,
## fresh plots before stale ones, and the nearest problem before a remote one.
func priority_tracks() -> Array:
	var tracks: Array = _visible_tracks().duplicate()
	var ref := reference_unit()
	tracks.sort_custom(func(a: Track, b: Track) -> bool: return _track_precedes(a, b, ref))
	return tracks


static func _track_precedes(a: Track, b: Track, ref: Unit) -> bool:
	var a_identity := 0 if a.identity == "HOSTILE" else (1 if a.identity == "UNKNOWN" else 2)
	var b_identity := 0 if b.identity == "HOSTILE" else (1 if b.identity == "UNKNOWN" else 2)
	if a_identity != b_identity:
		return a_identity < b_identity
	var a_stale := 1 if a.status == Track.Status.STALE else 0
	var b_stale := 1 if b.status == Track.Status.STALE else 0
	if a_stale != b_stale:
		return a_stale < b_stale
	if ref != null:
		var ad := SubmarineComms.reported_position(ref).distance_squared_to(a.position)
		var bd := SubmarineComms.reported_position(ref).distance_squared_to(b.position)
		if not is_equal_approx(ad, bd):
			return ad < bd
	return a.id < b.id


func cycle_priority_track(step := 1) -> Track:
	var tracks := priority_tracks()
	if tracks.is_empty():
		return null
	var index := tracks.find(selected_track)
	index = posmod(index + step, tracks.size()) if index >= 0 else (tracks.size() - 1 if step < 0 else 0)
	var next := tracks[index] as Track
	select_track(next)
	set_follow_selection(false)
	center_on(symbol_position(next))
	return next


## Only passive pointer feedback can reuse the friendly positions on the
## retained plot. Clicks and releases always query the fleet again.
func _hover_sample() -> ChartHover:
	return _hover if _hover.matches(self) else null


func _unit_at(screen_pos: Vector2, sample: ChartHover = null) -> Unit:
	var best: Unit = null
	var best_d := CLICK_RADIUS_PX
	var chosen: Unit = selected[0] if selected.size() == 1 else null
	var chosen_d := INF
	for u: Unit in (sample.near(screen_pos) if sample != null else _own_units()):
		var d := world_to_screen(SubmarineComms.reported_position(u)).distance_to(screen_pos)
		if d <= best_d:
			best = u
			best_d = d
		if u == chosen:
			chosen_d = d
	if chosen_d <= minf(CLICK_RADIUS_PX, best_d + SYMBOL_PICK_MARGIN_PX):
		return chosen
	return best


## The contacts the chart draws: those this reference holds, less any identity the Filters hide.
func _plotted_tracks() -> Array:
	var all := _visible_tracks()
	if show_hostiles and show_allied and show_neutrals and show_unknowns:
		return all
	return all.filter(func(t: Track) -> bool: return identity_shown(t.identity))


func identity_shown(identity: String) -> bool:
	match identity:
		"HOSTILE":
			return show_hostiles
		"NEUTRAL":
			return show_neutrals
		"ALLIED":
			return show_allied
		"FRIENDLY":
			return true
	return show_unknowns


func _track_at(screen_pos: Vector2, sample: ChartHover = null) -> Track:
	var best: Track = null
	var best_d := CLICK_RADIUS_PX
	var selected_d := INF
	for t: Track in (sample.reports if sample != null else _plotted_tracks()):
		if t.confirmed_destroyed or t.status == Track.Status.LOST or not identity_shown(t.identity):
			continue
		var d := world_to_screen(symbol_position(t)).distance_to(screen_pos)
		if d <= best_d:
			best = t
			best_d = d
		if t == selected_track:
			selected_d = d
	if selected_d <= minf(CLICK_RADIUS_PX, best_d + SYMBOL_PICK_MARGIN_PX):
		return selected_track
	return best


## Plain clicks offer comparably close symbols. Alt-click offers everything under
## the pointer, using the same reported positions and chart filters in either case.
func _symbols_at_click(screen_pos: Vector2, full_radius := false, sample: ChartHover = null) -> Array:
	var distances := {}
	var nearest := CLICK_RADIUS_PX
	for u: Unit in (sample.near(screen_pos) if sample != null else _own_units()):
		var d := world_to_screen(SubmarineComms.reported_position(u)).distance_to(screen_pos)
		if d <= CLICK_RADIUS_PX:
			distances[u] = d
			nearest = minf(nearest, d)
	for t: Track in (sample.reports if sample != null else _plotted_tracks()):
		if t.confirmed_destroyed or t.status == Track.Status.LOST or not identity_shown(t.identity):
			continue
		var d := world_to_screen(symbol_position(t)).distance_to(screen_pos)
		if d <= CLICK_RADIUS_PX:
			distances[t] = d
			nearest = minf(nearest, d)
	var nearby := distances.keys().filter(func(symbol: RefCounted) -> bool:
		return full_radius or distances[symbol] <= nearest + SYMBOL_PICK_MARGIN_PX)
	if nearby.size() > 1:
		nearby.sort_custom(func(a: RefCounted, b: RefCounted) -> bool:
			if a is Unit and b is Unit: return (a as Unit).id < (b as Unit).id
			if a is Track and b is Track: return (a as Track).id.naturalnocasecmp_to((b as Track).id) < 0
			return a is Unit)
	return nearby


func choose_plotted_symbol(symbol: RefCounted, additive: bool) -> void:
	# A unit can land or leave the chart, or its observer can lose a report, while the menu is open.
	if symbol is Unit and _own_units().has(symbol):
		_select_symbol(symbol, additive)
	elif symbol is Track and not symbol.confirmed_destroyed and symbol.status != Track.Status.LOST and _plotted_tracks().has(symbol):
		select_track(symbol)
	else:
		post_message("Selection is no longer on this chart")


## Choose by screen distance so clicking the centre of a contact still works in a tight
## formation. Keep an inspected contact in a tied stack. Otherwise an own unit wins ties.
func _symbol_at(screen_pos: Vector2, include_inbound := false, sample: ChartHover = null) -> RefCounted:
	var closest: RefCounted = _track_at(screen_pos, sample)
	var distance := INF
	if closest is Track:
		distance = world_to_screen(symbol_position(closest as Track)).distance_squared_to(screen_pos)
	if include_inbound:
		var inbound := _weapon_at(screen_pos, true) as ThreatReport
		if inbound != null:
			var d := _report_mark(inbound).distance_squared_to(screen_pos)
			if d <= distance:
				closest = inbound
				distance = d
	var unit := _unit_at(screen_pos, sample)
	if unit != null:
		var unit_distance := world_to_screen(SubmarineComms.reported_position(unit)).distance_squared_to(screen_pos)
		if unit_distance <= distance:
			if closest is Track and closest == inspection_track() and sqrt(distance) <= sqrt(unit_distance) + SYMBOL_PICK_MARGIN_PX:
				return closest
			return unit
	return closest


## A patrol's waypoints end in a rotating copy of its circuit. Any earlier
## points take the hull around land just once and are never editable corners.
static func patrol_approach_size(u: Unit) -> int:
	return CourseEdit.approach_size(u)


## The nearest own waypoint marker to the cursor, if any is close enough to act on. Shared by the
## right-click handler (delete that leg) and the hover card (hint that it is clickable).
func _waypoint_at(screen_pos: Vector2, sample: ChartHover = null) -> Dictionary:
	var best := {}
	if not show_routes:
		return best
	var best_d := WAYPOINT_HIT_PX
	for u: Unit in (sample.routes if sample != null else _own_units()):
		if not SubmarineComms.connected(u) or not u.has_route():
			continue
		for i in range(patrol_approach_size(u), u.waypoints.size()):
			var d := world_to_screen(u.waypoints[i]).distance_to(screen_pos)
			if d < best_d or (d == best_d and (best.is_empty() or selected.has(u))):
				best = {"unit": u, "index": i}
				best_d = d
	return best


## A second click on the same unit or track within the window recentres the view on it, without
## touching zoom or selection — the "find the ship again" gesture on a spread-out picture.
func _check_double_click(screen_pos: Vector2) -> void:
	var now := Time.get_ticks_msec()
	var is_double := now - _last_click_ms <= DOUBLE_CLICK_MS and screen_pos.distance_to(_last_click_pos) <= DRAG_THRESHOLD_PX
	if is_double:
		var group := _group_at(screen_pos)
		var hit := _symbol_at(screen_pos)
		if not group.is_empty():
			var points := PackedVector2Array()
			for member: Unit in group:
				points.append(SubmarineComms.reported_position(member))
			_fit_points(points)
		elif hit is Unit:
			center_on(SubmarineComms.reported_position(hit))
		elif hit is Track:
			center_on(symbol_position(hit as Track))
		_last_click_ms = -1000000
	else:
		_last_click_ms = now
		_last_click_pos = screen_pos


func _finish_zoom_or_pick(e: InputEventMouseButton) -> void:
	var box := ChartBox.visible_box(self, Rect2(_drag_start, e.position - _drag_start))
	var moved := _drag_moved
	var zoom_in := _classic_click
	var additive := _shift_at_press or e.shift_pressed
	_end_drag()
	if moved:
		if minf(box.size.x, box.size.y) <= DRAG_THRESHOLD_PX:
			return
		var before := chart_view()
		var focus := screen_to_world(box.get_center())
		var room := unobstructed_chart_rect().size
		_pending_fit = false
		set_follow_selection(false)
		ppn = clampf(ppn * minf(room.x / box.size.x, room.y / box.size.y), MIN_PPN, MAX_PPN)
		_center_world_in_chart(focus)
		remember_chart_jump(before)
	elif _chart_accepts_point(e.position):
		if zoom_in:
			_zoom_at(e.position, 2.0)
		else:
			_click_select(e.position, additive, true)


## Mid-leg handles appear on a single selected route. Patrol handles belong
## to the circuit itself, never the temporary route around a coast.
func _insertion_handles(u: Unit) -> Dictionary:
	var handles := {}
	if not show_routes or overlay_covered or interaction_mode != InteractionMode.SELECT or selected.size() != 1 or selected[0] != u or u.faction != player_faction:
		return handles
	var first := patrol_approach_size(u) + int(u.patrol_active)
	if not CourseEdit.can_insert(u, first):
		return handles
	var bounds := Rect2(Vector2.ZERO, size).grow(-CourseEdit.HANDLE_RADIUS)
	for index in range(first, u.waypoints.size() + int(u.patrol_active)):
		var from := u.waypoints[index - 1] if index > 0 else SubmarineComms.reported_position(u)
		var to := u.waypoints[index] if index < u.waypoints.size() else u.waypoints[first - 1]
		if from.distance_to(to) * ppn < CourseEdit.MIN_HANDLE_SPAN:
			continue
		var at := world_to_screen((from + to) * 0.5)
		if bounds.has_point(at):
			handles[index] = at
	return handles


func _insert_at(at: Vector2) -> Dictionary:
	var best := {}
	if selected.size() != 1:
		return best
	var distance := CourseEdit.HANDLE_RADIUS
	var handles := _insertion_handles(selected[0])
	for index: int in handles:
		var gap := at.distance_to(handles[index])
		if gap <= distance:
			distance = gap
			best = {"unit": selected[0], "index": index, "insert": true, "center": handles[index]}
	return best


func _editable_leg(at: Vector2, sample: ChartHover = null) -> Dictionary:
	var leg := _waypoint_at(at, sample)
	if leg.is_empty():
		leg = _insert_at(at)
	if leg.is_empty() or _symbol_at(at, true, sample) != null:
		return {}
	return leg if CourseEdit.editable(leg["unit"]) else {}


func begin_turn_insert(u: Unit, index: int) -> void:
	if not show_routes or not CourseEdit.can_insert(u, index) or u.faction != player_faction:
		post_message("Cannot insert a turn on this course.", "alert")
		return
	select_units([u])
	set_pick_mode(false, "Click to add a turn for " + u.callsign, Vector2.INF, 0.0, "Add turn")
	_insert_pick = CourseEdit.capture(u, index, true)


func _place_turn(target: Vector2) -> void:
	var edit := _insert_pick
	var why := _leg_rejection(target, true, edit)
	if not why.is_empty():
		post_message(why, "alert")
		if not CourseEdit.current(edit) or not show_routes or not CourseEdit.editable(edit["unit"]):
			cancel_interaction_mode()
		return
	_finish_pick()
	waypoint_insert_requested.emit(edit["unit"], edit["index"], target)


func _begin_leg_drag(e: InputEventMouseButton) -> bool:
	if _drag_mode != DragMode.NONE:
		return false
	var leg := _editable_leg(e.position)
	if leg.is_empty():
		return false
	var u: Unit = leg["unit"]
	_drag_leg = CourseEdit.capture(u, int(leg["index"]), bool(leg.get("insert", false)))
	_begin_drag(DragMode.WAYPOINT, e)
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	return true


func _leg_rejection(target: Vector2, committing := false, pick := {}) -> String:
	var edit := _drag_leg if pick.is_empty() else pick
	var u: Unit = edit["unit"]
	if not show_routes or not CourseEdit.current(edit):
		return "Route changed. Select the waypoint again."
	if not CourseEdit.editable(u):
		return "Platform unavailable"
	if u.needs_sea_room() and _chart_land_at(target):
		return "Choose open water"
	var insert := bool(edit.get("insert", false))
	var index := int(edit["index"])
	if u.patrol_active:
		return UnitManager.patrol_rejection(u, CourseEdit.candidate(u, index, target, insert))
	var neighbors := CourseEdit.neighbors(edit)
	if insert and neighbors.any(func(point: Vector2) -> bool: return point.is_equal_approx(target)):
		return "Choose a different position for the new turn"
	if committing and u.needs_sea_room() and not Terrain.is_empty():
		if not Terrain.reachable_by_sea(neighbors[0], target) or (neighbors.size() > 1 and not Terrain.reachable_by_sea(target, neighbors[1])):
			return "No sea route · Route unchanged"
	return ""


func _finish_leg_drag(at: Vector2) -> void:
	var target := screen_to_world(at)
	var u: Unit = _drag_leg["unit"]
	var index := int(_drag_leg["index"])
	var insert := bool(_drag_leg.get("insert", false))
	var why := _leg_rejection(target, true) if _chart_accepts_point(at) else "Waypoint edit cancelled"
	var moved := _drag_moved
	_end_drag()
	if not why.is_empty():
		post_message(why, "alert")
	elif moved and insert:
		waypoint_insert_requested.emit(u, index, target)
	elif moved:
		waypoint_move_requested.emit(u, index, target)
	elif insert:
		begin_turn_insert(u, index)
	else:
		select_units([u])


## A badge is a shortcut for selecting one compact group. A contact in
## the same patch of chart must stay accessible through the symbol chooser.
func _group_at(screen_pos: Vector2, sample: ChartHover = null) -> Array:
	if unit_manager == null or not FleetOverview.active(unit_manager.units.size(), ppn):
		return []
	var groups := sample.groups if sample != null else FleetOverview.own(_own_units(), ppn)
	var found: Array = []
	for guide: Unit in groups:
		var point := world_to_screen(SubmarineComms.reported_position(guide))
		if FleetOverview.badge_rect(point).has_point(screen_pos):
			if not found.is_empty() or _track_at(screen_pos, sample) != null:
				return []
			found = groups[guide]
	return found


func _select_group(group: Array, additive: bool) -> void:
	if not additive:
		select_units(group)
		return
	var kept := FleetOverview.unit_set(selected)
	if FleetOverview.selected_count(group, kept) == group.size():
		var removed := FleetOverview.unit_set(group)
		select_units(selected.filter(func(u: Unit) -> bool: return not removed.has(u)))
		return
	var next := selected.duplicate()
	for member: Unit in group:
		if not kept.has(member):
			next.append(member)
			kept[member] = true
	select_units(next)


## Returns false when the click opened a chooser and should not also count as a double-click.
func _click_select(screen_pos: Vector2, additive: bool, full_radius := false) -> bool:
	var symbol: RefCounted
	if interaction_mode == InteractionMode.SELECT:
		var group := _group_at(screen_pos)
		if not group.is_empty() and not full_radius:
			_select_group(group, additive)
			return true
		var nearby := _symbols_at_click(screen_pos, full_radius)
		for member in group:
			if not nearby.has(member):
				nearby.append(member)
		if full_radius and nearby.is_empty():
			return true  # Asking for a list in empty water keeps the hook.
		if nearby.size() > 1:
			context_menu_requested.emit(screen_pos, {"kind": "symbol_stack", "symbols": nearby, "additive": additive})
			return false
		symbol = nearby.front() if not nearby.is_empty() else null
	else:
		symbol = _symbol_at(screen_pos)
	_select_symbol(symbol, additive)
	return true


func _select_symbol(symbol: RefCounted, additive: bool) -> void:
	if symbol is Track:
		select_track(symbol)
		return
	var hit := symbol as Unit
	_inspecting_track = false
	if additive:
		if hit != null:
			if selected.has(hit):
				selected.erase(hit)
			else:
				selected.append(hit)
	else:
		selected.clear()
		if hit != null:
			selected.append(hit)
		else:
			select_track(null)
	_normalize_interaction_state()
	selection_changed.emit(selected)


func _box_select(rect: Rect2, additive: bool) -> void:
	select_units(ChartBox.selection(self, rect, additive))


func select_units(units: Array) -> void:
	_inspecting_track = false
	# Some callers reselect the current formation to inspect it after viewing a contact.
	var next := units.duplicate()
	selected.clear()
	for u in next:
		selected.append(u)
	_normalize_interaction_state()
	selection_changed.emit(selected)


## Hooking from the camera or by keyboard also brings an off-screen platform into view.
func reveal_platform(u: Unit) -> void:
	select_units([u])
	# Full-screen 3D parks the chart in the hidden lower pane. Its dimensions
	# have no bearing on whether this ship fits when the player comes back.
	if not visible:
		reveal_on_return = true
		return
	_reveal_if_outside(u)


func finish_reveal() -> void:
	if not reveal_on_return or not is_visible_in_tree():
		return
	reveal_on_return = false
	if selected.size() == 1 and selected[0].is_engageable() and not follow_selection and inspection_track() == null:
		_reveal_if_outside(selected[0])


func _reveal_if_outside(u: Unit) -> void:
	var reported := SubmarineComms.reported_position(u)
	if not unobstructed_chart_rect().has_point(world_to_screen(reported)):
		center_on(reported)


func select_track(t: Track, inspect := true) -> void:
	var inspecting := t != null and inspect
	if t == selected_track and _inspecting_track == inspecting:
		return
	selected_track = t
	_inspecting_track = inspecting
	_normalize_interaction_state()
	track_selected.emit(t)


## The contact under the cursor, by the same rules the hover card uses: the chart in plain select
## mode, no drag or menu open, and the same nearest symbol as a left click. The data display
## reads it when nothing is hooked.
func hovered_track() -> Track:
	if not _mouse_inside or _drag_mode != DragMode.NONE or menu_open or interaction_mode != InteractionMode.SELECT or _tasking_at(_mouse) or _air_board_at(_mouse) or not _radio_at(_mouse).is_empty():
		return null
	return _symbol_at(_mouse, false, _hover_sample()) as Track


## Which contact the player is inspecting, independently of the retained command selection.
func inspection_track() -> Track:
	if (_inspecting_track or selected.is_empty()) and selected_track != null and selected_track.status != Track.Status.LOST:
		return selected_track
	return null


func clear_selection() -> void:
	select_track(null)
	if selected.is_empty():
		_normalize_interaction_state()
		return
	selected.clear()
	_normalize_interaction_state()
	selection_changed.emit(selected)


func _prune_selection() -> void:
	if selected_track != null and selected_track.status == Track.Status.LOST:
		select_track(null)
	for unit: Unit in selected:
		if not unit.alive:
			selected = selected.filter(func(u: Unit) -> bool: return u.alive)
			_normalize_interaction_state()
			selection_changed.emit(selected)
			return
	_normalize_interaction_state()


## An own platform's stable track number (1, 2, ...): roster order, assigned on first sight and
## kept for the mission, so a loss, a launch or a landing never renumbers the rest.
func own_track_number(u: Unit) -> int:
	if not _own_numbers.has(u):
		if unit_manager != null:
			for other: Unit in unit_manager.units:
				if other.faction == player_faction and not _own_numbers.has(other):
					_own_numbers[other] = _own_numbers.size() + 1
		if not _own_numbers.has(u):
			_own_numbers[u] = _own_numbers.size() + 1
	return int(_own_numbers[u])


## The four-digit track number the chart prints beside an own Unit or a contact Track, for the
## data display and menus to quote the same number.
func track_number_text(item: Variant) -> String:
	if item is Unit:
		return MapSymbols.own_track_number(own_track_number(item))
	if item is Track:
		return MapSymbols.track_number((item as Track).id)
	return ""


## The unit the display measures bearings and range rings from: the selection, otherwise the
## first warship on the link. It decides nothing about which contacts or weapons are shown.
func reference_unit() -> Unit:
	for u: Unit in selected:
		if not u.is_aircraft() or u.in_flight():
			return u
	# An airframe on deck is measured from the ship it stands on.
	for u: Unit in selected:
		if u.home != null and u.home.alive:
			return u.home
	var flag := CommanderPicture.first_linked_combatant(unit_manager, player_faction)
	if flag != null:
		return flag
	var own := _own_units()
	for u in own:
		if not u.is_aircraft():
			return u
	return own[0] if not own.is_empty() else null


# --- Drawing ----------------------------------------------------------------------------

## Geometry changes on simulation ticks or new detections. This is the commander's picture, whatever
## is hooked: a silent boat's own detections stay aboard, everything else reported is shown.
func _refresh_threats() -> void:
	_threats.clear()
	if unit_manager == null or threat_manager == null:
		return
	if _threat_cache_time != SimClock.sim_time or _threat_cache_revision != threat_manager.revision:
		_threat_candidates = CommanderPicture.inbound(unit_manager, threat_manager, player_faction)
		_threat_cache_time = SimClock.sim_time
		_threat_cache_revision = threat_manager.revision
	for entry: Dictionary in _threat_candidates:
		if (entry["target"] as Unit).alive:
			_threats.append(entry)


func _draw() -> void:
	var t0 := Time.get_ticks_usec()
	_begin_plot_draw()
	_own_cache = _plot_fleet()
	_own_in_draw = true
	_refresh_threats()
	var t1 := Time.get_ticks_usec()
	_draw_ocean()
	_draw_land()
	_ring_origin = Vector2.INF
	_ring_radii.clear()
	if show_range_grid:
		_prepare_range_rings()
	if _grid != null:
		_grid.visible = show_graticule or _ring_origin.is_finite()
		if _grid.visible:
			_grid.queue_redraw()
	var t2 := Time.get_ticks_usec()
	_draw_instruments()
	_draw_annotations()
	_draw_objectives()
	_draw_chart_marks()
	_draw_air_missions()
	_preview_lines.clear()
	if not _preview_turn.is_empty():
		_preview_turn = {}
	_turn_ends.clear()
	_draw_move_preview()
	var t3 := Time.get_ticks_usec()
	if unit_manager != null:
		if show_rings:
			_draw_sensor_rings()
		_draw_weapon_ring()
		if Debug.enabled:
			_draw_truth()
		_draw_mines()
		_draw_sonobuoys()
		_draw_relative_motion()
		var plot_start := Time.get_ticks_usec()
		_hover.begin(self)
		_draw_tracks()
		_draw_jamming()
		var tracks_end := Time.get_ticks_usec()
		_draw_units()
		var units_end := Time.get_ticks_usec()
		_draw_weapons()
		var weapons_end := Time.get_ticks_usec()
		Debug.time_add("plot/tracks", tracks_end - plot_start)
		Debug.time_add("plot/units", units_end - tracks_end)
		Debug.time_add("plot/weapons", weapons_end - units_end)
		_draw_speaker_rings()
	_draw_range_circle()
	var label_start := Time.get_ticks_usec()
	if show_air_board and not overlay_covered and interaction_mode == InteractionMode.SELECT:
		air_watch.layout(_plot_air_board_lines(), size)
	else:
		air_watch.clear()
	tasking_notice.layout(self)
	_draw_chart_labels()
	_draw_labels()
	Debug.time_add("plot/labels", Time.get_ticks_usec() - label_start)
	var t4 := Time.get_ticks_usec()
	if not overlay_covered:
		_draw_key()
		air_watch.draw(self)
		tasking_notice.draw(self)
	if _cursor != null:
		_coordinates.queue_redraw()
		_cursor.queue_redraw()
	_awaiting_symbol_art = MapSymbols.deferred_graphics_frame == Engine.get_process_frames()
	if _marks != null:
		_marks.queue_redraw()  # its rings and flashes sit on what this draw placed
	_own_in_draw = false
	var t5 := Time.get_ticks_usec()
	# The whole chart, and where it went (the parts add up to the whole).
	Debug.time_add("chart", t5 - t0)
	Debug.time_add("chart/threats", t1 - t0)
	Debug.time_add("chart/coast", t2 - t1)
	Debug.time_add("chart/names", t3 - t2)
	Debug.time_add("chart/plot", t4 - t3)
	Debug.time_add("chart/readout", t5 - t4)


## Plot Move: dashed white legs from each hooked unit to the cursor (red past a coast in the way),
## a crosshair at the cursor, and what a click there would do.
func _draw_move_preview() -> void:
	if _drag_mode == DragMode.WAYPOINT and _drag_moved:
		_draw_leg_preview(_drag_leg)
		return
	if not _insert_pick.is_empty():
		if _mouse_inside and _chart_accepts_point(_mouse):
			_draw_leg_preview(_insert_pick, true)
		return
	if interaction_mode == InteractionMode.PATROL:
		_draw_patrol_preview()
		return
	if interaction_mode == InteractionMode.PICK:
		_draw_pick_preview()
		return
	if interaction_mode != InteractionMode.MOVE or not _mouse_inside or not _chart_accepts_point(_mouse):
		return
	if _unit_at(_mouse) != null or _track_at(_mouse) != null:
		return
	var target := screen_to_world(_mouse)
	var append := Input.is_key_pressed(KEY_SHIFT) or _chaining_route
	var acceptance := _move_acceptance(target)
	var accepted := acceptance.accepted
	var crosses_land := false
	var course := PackedVector2Array()
	for u: Unit in acceptance.candidates:
		var start := u.waypoints[-1] if append and u.has_route() and SubmarineComms.connected(u) else SubmarineComms.reported_position(u)
		var a := world_to_screen(start)
		var hit := Terrain.first_land_contact(start, target) if u.needs_sea_room() and not Terrain.is_empty() else -1.0
		if hit >= 0.0:
			if selected.size() == 1 and accepted > 0 and SubmarineComms.connected(u):
				course = _preview_detour(start, target)
				if not course.is_empty():
					_draw_detour(start, course)
					continue
			crosses_land = true
			var beach := world_to_screen(start.lerp(target, hit))
			_draw_chart_dashes(a, beach, COL_ROUTE, 1.0, 6.0)
			_draw_chart_dashes(beach, _mouse, Color(COL_HOSTILE, 0.9), 1.0, 6.0)
		else:
			_draw_chart_dashes(a, _mouse, COL_ROUTE, 1.0, 6.0)
	var col := COL_HOSTILE if accepted == 0 else COL_ROUTE
	var m := _mouse.round() + Vector2(0.5, 0.5)
	draw_arc(m, 7.0, 0.0, TAU, 24, col, 1.0, true)
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(m + d * 10.0, m + d * 15.0, col, 1.0)
	_preview_lines.append(acceptance.title(append))
	_preview_lines.append_array(acceptance.notes())
	if selected.size() == 1 and accepted > 0:
		var u := selected[0]
		var index := u.waypoints.size() if append and SubmarineComms.connected(u) and u.has_route() else 0
		if not crosses_land or not SubmarineComms.connected(u):
			_preview_lines.append_array(_passage_lines(u, index, target, course, false))
		elif _detour_pending():
			_preview_lines.append("Coast ahead · Hold the pointer to plot a detour")
		else:
			_preview_lines[0] = "No sea route · Choose another point"
	elif crosses_land and accepted > 0:
		_preview_lines.append("Coast on direct path  ·  Routes checked on order")
	_preview_color = COL_FRIENDLY
	if accepted == 0 or crosses_land:
		_preview_color = COL_RADIO_ALERT
	elif accepted < acceptance.total or acceptance.waiting > 0:
		_preview_color = UITheme.COL_AMBER


func _detour_pending() -> bool:
	return _anim - _preview_since < ROUTE_DELAY_S


func _preview_detour(start: Vector2, target: Vector2) -> PackedVector2Array:
	if target != _preview_target or Terrain.generation != _preview_generation:
		_preview_generation = Terrain.generation
		_preview_target = target
		_preview_from = Vector2.INF
		_preview_since = _anim
	if _detour_pending():
		return PackedVector2Array()
	if start == _preview_from:
		return _preview_course
	if start.distance_to(_preview_from) <= 0.05 and (_preview_course.is_empty() or Terrain.sea_leg_clear(start, _preview_course[0])):
		return _preview_course
	_preview_course = Terrain.sea_route(start, target)
	_preview_from = start
	return _preview_course


func _draw_detour(start: Vector2, course: PackedVector2Array) -> void:
	var a := world_to_screen(start)
	for point in course:
		var b := world_to_screen(point)
		_draw_chart_dashes(a, b, COL_FRIENDLY, 1.5, 6.0)
		if point != course[-1]:
			_draw_plus(b, 3.5, COL_FRIENDLY)
		a = b


## Route preview and hover share the same measurement. A turn behind the
## coast counts toward the ETA even if it is not a named patrol corner.
static func leg_readout(u: Unit, index: int, target: Vector2, course := PackedVector2Array(), approach := 0, stopped := false) -> String:
	if not SubmarineComms.connected(u):
		return "Orders queue until the next check-in"
	var start := u.waypoints[index - 1] if index > approach else SubmarineComms.reported_position(u)
	var distance := start.distance_to(target) if course.is_empty() else Terrain.route_length_nm(start, course)
	var speed := Voyage.passage_speed(u)
	var heading := Geo.bearing_deg(start, target if course.is_empty() else course[0])
	var line := "LEG %d   %s°   %.1f NM" % [index - approach + 1, Geo.format_bearing(heading), distance]
	if stopped:
		return line + "   STOPPED"
	if speed > 0.0:
		var minutes := ceili(distance / speed * 60.0)
		var duration := "%dh %02dm" % [floori(minutes / 60.0), minutes % 60] if minutes >= 60 else "%d min" % minutes
		line += "   ~%s at %s kn" % [duration, Geo.format_nm(speed)]
	return line


func _passage_lines(u: Unit, index: int, target: Vector2, course: PackedVector2Array, patrol: bool, existing := false) -> PackedStringArray:
	if not SubmarineComms.connected(u):
		return PackedStringArray(["Orders queue until the next check-in"])
	var approach := patrol_approach_size(u) if patrol else 0
	var stopped := existing and u.ordered_speed_kn <= 0.0
	var lines := PackedStringArray([leg_readout(u, index, target, course, approach, stopped)])
	var at := SubmarineComms.reported_position(u)
	var total := 0.0
	# A dragged first patrol corner replaces the old approach entirely.
	if index > approach:
		for i in index:
			total += at.distance_to(u.waypoints[i])
			at = u.waypoints[i]
	total += at.distance_to(target) if course.is_empty() else Terrain.route_length_nm(at, course)
	var speed := Voyage.passage_speed(u)
	if speed > 0 and not stopped:
		var eta := Voyage.eta(simulation, 3600.0 * total / speed)
		var destination := "VIA COAST" if course.size() > 1 else "TO W%d" % (index + 1 - approach)
		lines.append("%s   %.1f NM   ETA ~%s" % [destination, total, eta])
	return lines


func _draw_leg_preview(edit: Dictionary, picking := false) -> void:
	var target := screen_to_world(_mouse)
	var why := _leg_rejection(target, false, edit)
	var color := COL_FRIENDLY if why.is_empty() else COL_RADIO_ALERT
	var u: Unit = edit["unit"]
	if not why.is_empty() and (not show_routes or not CourseEdit.current(edit) or not CourseEdit.editable(u)):
		_preview_lines.append(why)
		_preview_color = color
		return
	var index: int = edit["index"]
	var approach: int = edit["approach"]
	var neighbors := CourseEdit.neighbors(edit)
	var blocked := false
	var course := PackedVector2Array()
	for i in neighbors.size():
		var point := neighbors[i]
		_turn_ends.append(world_to_screen(point))
		var hit := u.needs_sea_room() and Terrain.first_land_contact(point, target) >= 0.0
		if i == 0 and hit and why.is_empty():
			course = _preview_detour(point, target)
			if not course.is_empty():
				_draw_detour(point, course)
				continue
			if not _detour_pending():
				why = "No sea route · Choose another point"
		blocked = blocked or hit
		_draw_chart_dashes(world_to_screen(point), _mouse, COL_RADIO_ALERT if hit else color, 2.0, 6.0)
	draw_arc(_mouse, 8, 0.0, TAU, 24, color, 1.5, true)
	_draw_plus(_mouse, 5.0, color, 2.0)
	var task := "Insert" if edit.get("insert", false) else "Move"
	_preview_lines.append(why if not why.is_empty() else "%s W%d  ·  %s" % [task, index + 1 - approach, u.callsign])
	if why.is_empty():
		_preview_turn = edit
		if blocked:
			_preview_lines.append("Land blocks the direct route")
		else:
			_preview_lines.append_array(_passage_lines(u, index, target, course, true, true))
			if neighbors.size() > 1:
				_preview_lines.append("NEXT   %s°   %.1f NM" % [Geo.format_bearing(Geo.bearing_deg(target, neighbors[1])), target.distance_to(neighbors[1])])
	if picking:
		_preview_lines.append("Click to apply  ·  Esc cancels" if why.is_empty() else "Choose another point or press Esc")
	else:
		_preview_lines.append("Release to apply  ·  Esc cancels" if why.is_empty() else "Release to cancel")
	_preview_color = COL_RADIO_ALERT if blocked else color


## Air Operations' pick: the station's size under the cursor, its range and bearing from the deck,
## and what a click will do. A strike pick names the contact under the cursor.
func _draw_pick_preview() -> void:
	if not _mouse_inside or not _chart_accepts_point(_mouse):
		return
	var at := screen_to_world(_mouse)
	var col := COL_ROUTE
	var label := _pick_prompt
	if _pick_contact:
		var t := _track_at(_mouse)
		col = COL_HOSTILE if t == null else COL_ROUTE
		label = "%s — %s" % [_pick_prompt, "track %s" % t.id if t != null else "point at a held contact"]
	elif _pick_radius_nm > 0.0:
		var r := world_to_screen(at + Vector2(_pick_radius_nm, 0)).x - _mouse.x
		draw_arc(_mouse, absf(r), 0.0, TAU, 48, Color(col, 0.8), 1.0, true)
	if _pick_origin.is_finite():
		_draw_chart_dashes(world_to_screen(_pick_origin), _mouse, Color(col, 0.7), 1.0, 6.0)
		label += "  ·  %.0f nm %s from the deck" % [_pick_origin.distance_to(at), Geo.format_bearing(Geo.bearing_deg(_pick_origin, at))]
	var m := _mouse.round() + Vector2(0.5, 0.5)
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(m + d * 6.0, m + d * 13.0, col, 1.0)
	_shadow_text(_mouse + Vector2(17, -10), label + "  (right-click cancels)", 12, col)


func _draw_patrol_preview() -> void:
	if not _mouse_inside or not _chart_accepts_point(_mouse):
		return
	if _patrol_clearing:
		_draw_clearance_preview()
		return
	var label := "PATROL: click first corner"
	var col := COL_ROUTE
	if _patrol_started:
		var patrol := Order.patrol_box(_patrol_corner, screen_to_world(_mouse))
		var reason := ""
		var accepted := 0
		for u: Unit in selected:
			reason = UnitManager.patrol_rejection(u, patrol.route)
			if reason == "":
				accepted += 1
		col = COL_ROUTE if accepted > 0 else COL_HOSTILE
		var rect := Rect2(world_to_screen(_patrol_corner), _mouse - world_to_screen(_patrol_corner)).abs()
		draw_rect(rect, Color(col, 0.06))
		for i in patrol.route.size():
			var a := world_to_screen(patrol.route[i])
			var b := world_to_screen(patrol.route[(i + 1) % patrol.route.size()])
			_draw_chart_dashes(a, b, col, 1.0, 6.0)
			_draw_plus(a, 4.0, col)
		var span := (screen_to_world(_mouse) - _patrol_corner).abs()
		label = "PATROL %.1f × %.1f NM — click to assign (%d/%d)" % [span.x, span.y, accepted, selected.size()] if accepted > 0 else reason
	_preview_lines.append(label)
	_preview_color = col


## The box shared out among the hooked mine countermeasures platforms, one strip each, side by side
## across the lanes: [unit, order] rows. A strip a platform cannot work is left out.
func clearance_orders(area: Rect2) -> Array:
	var able := selected.filter(func(u: Unit) -> bool: return MineManager.capable(u))
	var rows: Array = []
	if not area.has_area():
		return rows
	var across := area.size.y <= area.size.x
	for i in able.size():
		var share := area
		if across:
			share = Rect2(area.position + Vector2(0.0, area.size.y * i / able.size()), Vector2(area.size.x, area.size.y / able.size()))
		else:
			share = Rect2(area.position + Vector2(area.size.x * i / able.size(), 0.0), Vector2(area.size.x / able.size(), area.size.y))
		var order := Order.mine_clearance(share, able[i].spec, able[i].position)
		if MineManager.clearance_rejection(able[i], order.route) == "":
			rows.append([able[i], order])
	return rows


func clearance_accepted(area: Rect2) -> int:
	return clearance_orders(area).size()


func _draw_clearance_preview() -> void:
	var label := "CLEAR MINES: click first corner"
	var col := COL_MINE
	if _patrol_started:
		var area := Rect2(_patrol_corner, screen_to_world(_mouse) - _patrol_corner).abs()
		var rows := clearance_orders(area)
		var hours := 0.0
		for row: Array in rows:
			var route: Array[Vector2] = row[1].route
			var length := 0.0
			for i in range(1, route.size()):
				length += route[i].distance_to(route[i - 1])
				_draw_chart_dashes(world_to_screen(route[i - 1]), world_to_screen(route[i]), Color(col, 0.7), 1.0, 5.0)
			hours = maxf(hours, length / maxf(row[1].speed_kn, 1.0))
		col = COL_MINE if not rows.is_empty() else COL_HOSTILE
		draw_rect(Rect2(world_to_screen(_patrol_corner), _mouse - world_to_screen(_patrol_corner)).abs(), col, false, 1.0)
		label = "CLEAR %.1f × %.1f NM — one pass %d min, %d platform%s" % [area.size.x, area.size.y, ceili(hours * 60.0), rows.size(), "" if rows.size() == 1 else "s"] if not rows.is_empty() else "No hooked platform can clear this area"
	_preview_lines.append(label)
	_preview_color = col


## A transit for the hooked platforms to a world point (`append` adds a leg), on the same signal
## the chart's right-click sends: false, and nothing sent, when the hook cannot be moved or no
## hooked hull could reach the point. The regional display uses it for its right-click too.
func request_move(world_pos: Vector2, append: bool) -> bool:
	if not _has_controllable_selection() or _move_acceptance(world_pos).accepted == 0:
		return false
	move_order_requested.emit(world_pos, append)
	return true


func _move_acceptance(target: Vector2) -> CoursePreview:
	return CoursePreview.new(selected, player_faction, target, _chart_land_at(target))


## The group line in the command strip follows a possible right-click.
## Only offer a course over empty chart, never over a contact or leg.
func course_target_at_pointer() -> CourseTarget:
	if selected.size() < 2 or not _mouse_inside or not _chart_accepts_point(_mouse) or not is_visible_in_tree():
		return CourseTarget.NONE
	if interaction_mode != InteractionMode.SELECT or _drag_mode != DragMode.NONE or overlay_covered or menu_open:
		return CourseTarget.NONE
	if _tasking_at(_mouse) or _air_board_at(_mouse) or not _radio_at(_mouse).is_empty():
		return CourseTarget.NONE
	var sample := _hover_sample()
	if _symbol_at(_mouse, true, sample) != null or not _waypoint_at(_mouse, sample).is_empty():
		return CourseTarget.NONE
	return CourseTarget.LAND if _chart_land_at(screen_to_world(_mouse)) else CourseTarget.WATER


func group_course_at_pointer(target: CourseTarget = course_target_at_pointer()) -> CoursePreview:
	if target == CourseTarget.NONE or not _has_controllable_selection():
		return null
	return CoursePreview.new(selected, player_faction, screen_to_world(_mouse), target == CourseTarget.LAND)


## Land as the chart draws it: the scenario's coastline polygons inside the charted box, and beyond
## it the raster's own coast (with a floor in the tree to say where the box is). A hull is never
## sent onto land the player can see, even where the simulation's polygons stop.
func _chart_land_at(w: Vector2) -> bool:
	if not Terrain.is_empty() and Terrain.is_land(w):
		return true
	# The same box the floor draws with, so land in the clip margin counts as the land it shows.
	if _floor == null or not Bathymetry.active or _floor.owned_rect().has_point(w):
		return false
	var depth := Bathymetry.depth_at(w)
	return depth >= 0.0 and depth < 0.5


func _nice_step(min_px: float) -> float:
	for s in NICE_STEPS_NM:
		if s * ppn >= min_px:
			return s
	return NICE_STEPS_NM[-1]


## The sea is ChartFloor's, painted behind this item. A map outside the tree (a test, a tool) has no
## floor, and gets plain deep water instead.
func _draw_ocean() -> void:
	if _floor == null or not _floor.is_inside_tree():
		draw_rect(Rect2(Vector2.ZERO, size), COL_OCEAN)


## The scenario's coastline, the land the simulation uses. ChartLand has already filled it with
## the shaded land tint; this strokes a crisp, thin, anti-aliased edge over the fill's hard pixel
## edge. With no ChartLand (a map outside the tree) the land is filled flat.
func _draw_land() -> void:
	if Terrain.is_empty():
		return
	var view := Rect2(screen_to_world(Vector2.ZERO), Vector2.ZERO).expand(screen_to_world(size))
	if (_land == null or not _land.is_inside_tree()) and Terrain.bounds.intersects(view):
		var mesh := ChartLand.land_mesh()
		if mesh != null:
			draw_mesh(mesh, null, Transform2D(Vector2(ppn, 0), Vector2(0, ppn), world_to_screen(Vector2.ZERO)), COL_LAND)
	if _coast_layer == null or not _coast_layer.is_inside_tree():
		draw_coast(self)
	if _named_land_generation != Terrain.generation:
		_named_land_generation = Terrain.generation
		_named_land.clear()
		for l: Landmass in Terrain.landmasses:
			if l.name != "":
				_named_land.append(l)
	for l: Landmass in _named_land:
		if l.bounds.intersects(view):
			_draw_land_name(l, view)


## What the coast's strokes depend on: the view, the land and the scenario whose charted box
## trims them. ChartCoast redraws when it changes.
func coast_view_key() -> PackedFloat64Array:
	return PackedFloat64Array([center_nm.x, center_nm.y, ppn, size.x, size.y, Terrain.generation, float(show_terrain), simulation.get_instance_id() if simulation != null else 0])


## The coast is projected about `_coast_origin`; a pan since is a shift of the whole of it.
func coast_shift() -> Vector2:
	return Vector2((_coast_origin.x - center_nm.x) * ppn, (center_nm.y - _coast_origin.y) * ppn)


## Strokes the coastline on `ci` (the coast layer, or this map outside the tree).
func draw_coast(ci: CanvasItem) -> void:
	if Terrain.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var view := Rect2(screen_to_world(Vector2.ZERO), Vector2.ZERO).expand(screen_to_world(size))
	var box := ChartFloor.stated_charted_box(simulation)
	var key := "%d:%s" % [Terrain.generation, box]
	if key != _coast_key:
		_coast_key = key
		_coast_runs.clear()
		_coast_screen.clear()
		for l: Landmass in Terrain.landmasses:
			_coast_runs[l] = coast_runs(l.points, box)
	var view_key := PackedFloat32Array([ppn, size.x, size.y])
	if view_key != _coast_view:
		_coast_view = view_key
		_coast_screen.clear()
		_coast_origin = center_nm
	ci.draw_set_transform(coast_shift())
	for l: Landmass in Terrain.landmasses:
		if not l.bounds.intersects(view):
			continue
		# A skerry smaller than a pixel or two has its fill and no stroke: the hundreds of them
		# along a coast like Norway's are most of the vertices and none of the picture.
		if maxf(l.bounds.size.x, l.bounds.size.y) * ppn < COAST_STROKE_MIN_PX:
			continue
		var lines: Array = _coast_screen.get(l, [])
		if lines.is_empty():
			for run: PackedVector2Array in _coast_runs.get(l, []):
				lines.append(_project_coast(run, _coast_origin))
			_coast_screen[l] = lines
		for line: PackedVector2Array in lines:
			if line.size() >= 2:
				if ppn >= 2.0 and show_terrain:
					ci.draw_polyline(line, Color(0.65, 0.83, 0.73, 0.29), 2.5, true)
				ci.draw_polyline(line, COL_COASTLINE, 1.0, true)
	ci.draw_set_transform(Vector2.ZERO)
	Debug.time_add("chart/strokes", Time.get_ticks_usec() - t0)


## A coastline as the runs to stroke. Where a polygon runs along the charted box's edge the scenario
## clipped it there: that straight edge is not a coast (the land carries on past it on the raster),
## so the ring is split and those segments are left out. A ring with no clip edge comes back whole
## and closed.
static func coast_runs(points: PackedVector2Array, box: Rect2) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var n := points.size()
	if n < 2:
		return out
	var start := -1
	if box.size.x > 0.0:
		for i in n:
			if _on_box_edge(points[i], points[(i + 1) % n], box):
				start = i
				break
	if start < 0:
		var ring := points.duplicate()
		ring.append(points[0])
		out.append(ring)
		return out
	var run := PackedVector2Array()
	for k in n:
		var i := (start + 1 + k) % n
		var a := points[i]
		var b := points[(i + 1) % n]
		if _on_box_edge(a, b, box):
			if run.size() >= 2:
				out.append(run)
			run = PackedVector2Array()
			continue
		if run.is_empty():
			run.append(a)
		run.append(b)
	if run.size() >= 2:
		out.append(run)
	return out


## Both ends within the clip margin of the same side of the box. Scenario polygons are clipped at
## or a little inside their stated box (and simplified afterwards), so this is a margin, not an
## exact match; ChartFloor lets the raster own the coast inside the same margin.
static func _on_box_edge(a: Vector2, b: Vector2, box: Rect2) -> bool:
	const EPS := ChartFloor.CLIP_MARGIN_NM
	for x in [box.position.x, box.end.x]:
		if absf(a.x - x) < EPS and absf(b.x - x) < EPS:
			return true
	for y in [box.position.y, box.end.y]:
		if absf(a.y - y) < EPS and absf(b.y - y) < EPS:
			return true
	return false


## Names the coast in the middle of the part of it that is actually on screen, so a mainland
## running off the chart is still named instead of labelling itself somewhere out of sight.
func _draw_land_name(l: Landmass, view: Rect2) -> void:
	var shown := l.bounds.intersection(view)
	if shown.size.x * ppn < LAND_LABEL_MIN_PX:
		return
	var anchor := shown.get_center()
	if not l.contains(anchor):
		if not view.has_point(l.centroid) or not l.contains(l.centroid):
			return
		anchor = l.centroid
	_queue_caption(world_to_screen(anchor), l.name.to_upper(), 11, COL_LAND_LABEL, true)


## Projects a coastline and throws away detail finer than a pixel or so. A scenario chart is
## viewed from a whole ocean down to a single bay, and at the far end most of the vertices in a
## coastline land on top of each other.
func _project_coast(world: PackedVector2Array, origin: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	if world.is_empty():
		return out
	var half := size * 0.5
	var last := Vector2(half.x + (world[0].x - origin.x) * ppn, half.y - (world[0].y - origin.y) * ppn)
	out.append(last)
	for i in range(1, world.size()):
		var p := Vector2(half.x + (world[i].x - origin.x) * ppn, half.y - (world[i].y - origin.y) * ppn)
		if p.distance_squared_to(last) < COAST_MIN_STEP_PX * COAST_MIN_STEP_PX and i < world.size() - 1:
			continue
		out.append(p)
		last = p
	return out


func _geo_map() -> Dictionary:
	return simulation.scenario.get("map", {}) if simulation != null else {}


## The scenario's place names in the chart's white bold with a shadow and no plate: a land name
## beside a small white + at its position, a sea name centred on it.
func _draw_chart_labels() -> void:
	# A swap briefly reparents this control through a zero-size slot before layout settles.
	if size.x <= 16.0 or size.y <= 16.0:
		return
	var m := _geo_map()
	for entry in m.get("labels", []):
		var p: Array = entry["position_nm"]
		var at := world_to_screen(Vector2(p[0], p[1])).round()
		var text := str(entry["text"])
		if entry.get("kind", "land") == "water":
			_queue_caption(at, text, 11, Color(COL_READOUT, 0.72), true)
		else:
			_queue_caption(at + Vector2(6, 4), text, 11, Color(COL_READOUT, 0.9), false, at)


func _chart_axis(value: float, positive: String, negative: String) -> String:
	if ppn < 1000.0:
		return Geo.format_axis(value, positive, negative)
	return "%s %.3f" % [positive if value >= 0 else negative, absf(value)]


func _draw_grid() -> void:
	if _geo_map().has("anchor_lat"):
		_draw_graticule()
		return
	var step := _nice_step(110.0)
	var minor := step / 5.0
	var tl := screen_to_world(Vector2.ZERO)
	var br := screen_to_world(size)
	if minor * ppn >= 18.0:
		var x := floorf(tl.x / minor) * minor
		while x <= br.x:
			var sx := world_to_screen(Vector2(x, 0.0)).x
			_grid.draw_line(Vector2(sx, 0.0), Vector2(sx, size.y), COL_GRID_MINOR, 1.0)
			x += minor
		var y := floorf(br.y / minor) * minor
		while y <= tl.y:
			var sy := world_to_screen(Vector2(0.0, y)).y
			if sy > 0.0:
				_grid.draw_line(Vector2(0.0, sy), Vector2(size.x, sy), COL_GRID_MINOR, 1.0)
			y += minor
	var x := floorf(tl.x / step) * step
	while x <= br.x:
		var sx := world_to_screen(Vector2(x, 0.0)).x
		_grid.draw_line(Vector2(sx, 0.0), Vector2(sx, size.y), COL_GRID, 1.0)
		var label := _chart_axis(x, "E", "W")
		_grid.draw_string(_font, Vector2(sx + 4.0, 14.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COL_GRID_TEXT)
		x += step
	var y := floorf(br.y / step) * step
	while y <= tl.y:
		var sy := world_to_screen(Vector2(0.0, y)).y
		if sy > 20.0:
			_grid.draw_line(Vector2(0.0, sy), Vector2(size.x, sy), COL_GRID, 1.0)
			_grid.draw_string(_font, Vector2(5.0, sy - 4.0), _chart_axis(y, "N", "S"), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COL_GRID_TEXT)
		y += step


## Own-ship-centred range rings and bearing spokes, the way a console keeps the picture
## relative to the ship it is aboard.
func _prepare_range_rings() -> void:
	var ref := reference_unit()
	if ref == null:
		return
	var c := world_to_screen(SubmarineComms.reported_position(ref))
	_ring_origin = c
	var step := _nice_step(140.0)
	var max_r := maxf(size.x, size.y) * 1.2
	var i := 1
	while step * i * ppn < max_r and i <= 12:
		var r := step * i * ppn
		_ring_radii.append(r)
		var lp := c + Vector2(sin(deg_to_rad(45.0)), -cos(deg_to_rad(45.0))) * r
		if Rect2(Vector2.ZERO, size).has_point(lp):
			_queue_caption(lp + Vector2(3, -3), "%d m" % int(roundf(step * i * 1852.0)) if step < 0.5 else Geo.format_nm(step * i), 9, Color(COL_GRID_TEXT, 0.7))
		i += 1


## Ring captions join the other chart labels during the plot. The grid and
## rings themselves only redraw with the plot, never on pointer motion.
func _draw_grid_layer() -> void:
	var t0 := Time.get_ticks_usec()
	if show_graticule:
		_draw_grid()
	if _ring_origin.is_finite():
		for radius in _ring_radii:
			_grid.draw_arc(_ring_origin, radius, 0.0, TAU, 160, COL_RINGS, 1.0, true)
		var limit := maxf(size.x, size.y) * 1.2
		for axis: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
			_grid.draw_line(_ring_origin + axis * 24.0, _ring_origin + axis * limit, Color(COL_RINGS, 0.055), 1.0, true)
	var elapsed := Time.get_ticks_usec() - t0
	Debug.time_add("chart", elapsed)
	Debug.time_add("chart/coast", elapsed)


func _draw_graticule() -> void:
	var m := _geo_map()
	var lat0 := float(m["anchor_lat"])
	var lon0 := float(m["anchor_lon"])
	var tl := Geo.world_to_latlon(screen_to_world(Vector2.ZERO), lat0, lon0)
	var br := Geo.world_to_latlon(screen_to_world(size), lat0, lon0)
	var coslat := cos(deg_to_rad(lat0))
	var steps := [0.0001, 0.0002, 0.0005, 0.001, 0.002, 0.005, 0.01, 0.02, 0.05, 0.1, 0.2, 0.5, 1.0, 2.0, 5.0, 10.0, 30.0]
	var lat_step := 30.0
	var lon_step := 30.0
	for step: float in steps:
		if step * 60 * ppn >= 100:
			lat_step = step
			break
	for step: float in steps:
		if step * 60 * coslat * ppn >= 130:
			lon_step = step
			break
	var lat := ceilf(br.x / lat_step) * lat_step
	while lat <= tl.x:
		var y := world_to_screen(Vector2(0, (lat - lat0)*60)).y
		if y > 22 and y < size.y - 85:
			_grid.draw_line(Vector2(0, y), Vector2(size.x, y), COL_GRID, 1)
			_grid.draw_string(_font, Vector2(7, y-5), Geo.format_latlon(lat), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COL_GRID_TEXT)
		lat += lat_step
	var lon := ceilf(tl.y / lon_step) * lon_step
	while lon <= br.y:
		var x := world_to_screen(Vector2((lon-lon0)*60*coslat, 0)).x
		_grid.draw_line(Vector2(x, 0.0), Vector2(x, size.y), COL_GRID, 1)
		if x > 90 and x < size.x-100:
			_grid.draw_string(_font, Vector2(x+4, 15), Geo.format_latlon(lon, false), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COL_GRID_TEXT)
		lon += lon_step


## Mission objective areas: a thin white circle with its name over it, no plate.
## Own air missions: a station or search area as a ring with its name, or a line from the deck to
## a strike's held target. Only the player's own missions are drawn.
## A strike, and a CAP laid on one hostile air contact (an intercept), go for that contact: no
## station to hold, so the chart draws a line from the deck to it rather than a ring.
static func mission_on_contact(m: AirMission) -> bool:
	return m.kind == AirMission.Kind.STRIKE or m.intercept


static func contact_mission_caption(m: AirMission) -> String:
	return "%s %d" % ["INTERCEPT" if m.intercept else m.kind_name(), m.id]


func _draw_air_missions() -> void:
	if simulation == null or simulation.air_mission_manager == null:
		return
	var col := Color(COL_FRIENDLY, 0.7)
	for m: AirMission in simulation.air_mission_manager.active_missions(player_faction):
		if mission_on_contact(m):
			if m.target == null or m.base == null or not m.base.alive:
				continue
			var tp := world_to_screen(symbol_position(m.target))
			_draw_chart_dashes(world_to_screen(m.base.position), tp, col, 1.0, 8.0)
			_queue_caption(tp + Vector2(0.0, -18.0), contact_mission_caption(m), 11, COL_READOUT, true)
			continue
		var preview := m == _drag_mission and _drag_moved
		var station := screen_to_world(_mouse) if preview and _drag_mode == DragMode.STATION else m.station
		var radius_nm := clampf(m.station.distance_to(screen_to_world(_mouse)), AirMissionManager.MIN_RADIUS_NM, AirMissionManager.MAX_RADIUS_NM) if preview and _drag_mode == DragMode.RADIUS else m.radius_nm
		var sp := world_to_screen(station)
		var r := radius_nm * ppn
		var ink := COL_SELECT if preview else col
		draw_arc(sp, r, 0.0, TAU, _arc_segments(r), ink, 1.0, true)
		_draw_plus(sp, 5.0, ink)
		draw_rect(Rect2(sp + Vector2(r - 3.0, -3.0), Vector2(6, 6)), ink, false, 1.0)
		var title := "%s %d · %.0f nm" % [m.kind_name(), m.id, radius_nm]
		if m.kind == AirMission.Kind.CAP:
			title += " · " + m.intent_label()
		_queue_ring_title(sp, r, title)
		if preview:
			_centred_text(sp + Vector2(0, maxf(r, 8.0) + 18.0), "RELEASE TO APPLY · ESC CANCELS", 11)
		if m.kind == AirMission.Kind.CAP and (preview or selected.any(func(u: Unit) -> bool: return m.aircraft.has(u))):
			var boundary := (radius_nm + m.pursuit_nm) * ppn
			draw_arc(sp, boundary, 0, TAU, _arc_segments(boundary), Color(ink, 0.3), 1.0, true)


## Drawing and hit testing share this box, including when the label flips at the chart edge.
func _mark_label_rect(anchor: Vector2, label: String) -> Rect2:
	var text_size := Vector2(_text_width(label, 14), _readout_font().get_height(14))
	var box := Rect2(anchor + Vector2(9, -22), text_size.ceil() + Vector2(10, 4))
	box.size.x = minf(box.size.x, size.x)
	if box.end.x > size.x:
		box.position.x = maxf(0.0, anchor.x - box.size.x - 6)
	box.position.y = clampf(box.position.y, 0.0, maxf(0.0, size.y - box.size.y))
	return box


func chart_mark_at(screen: Vector2) -> Vector2:
	var nearest := Vector2.INF
	var nearest_distance := INF
	for world: Vector2 in chart_marks:
		var anchor := world_to_screen(world)
		if not _chart_accepts_point(anchor):
			continue
		var distance := anchor.distance_squared_to(screen)
		if distance < nearest_distance and (distance <= 14.0 * 14.0 or _mark_label_rect(anchor, chart_marks[world]).has_point(screen)):
			nearest = world
			nearest_distance = distance
	return nearest


func restore_chart_marks(saved: Variant) -> void:
	chart_marks.clear()
	if saved is Dictionary:
		for key: Variant in saved:
			if key is Vector2 and key.is_finite() and saved[key] is String:
				var label: String = saved[key].strip_edges().left(MARK_LABEL_LIMIT)
				if not label.is_empty():
					chart_marks[key] = label


func _draw_chart_marks() -> void:
	var font := _readout_font()
	for world: Vector2 in chart_marks:
		var anchor := world_to_screen(world).round()
		if not _chart_accepts_point(anchor):
			continue
		var box := _mark_label_rect(anchor, chart_marks[world])
		var top := anchor - Vector2(0, 13)
		draw_line(anchor, top, MARK_COLOR, 1.5)
		draw_colored_polygon(PackedVector2Array([top, top + Vector2(8, 2), top + Vector2(0, 6)]), MARK_COLOR)
		draw_rect(box, Color("0c1427ee"))
		draw_rect(box, Color(MARK_COLOR, 0.55), false, 1.0)
		var baseline := box.position + Vector2(5, 2 + font.get_ascent(14))
		draw_string(font, baseline, chart_marks[world], HORIZONTAL_ALIGNMENT_LEFT, maxf(1.0, box.size.x - 10), 14, MARK_COLOR)


func _draw_objectives() -> void:
	if simulation == null:
		return
	var mission := simulation.mission_manager
	for mark: Dictionary in objective_marks(mission.victory_objectives, mission.loss_objectives, unit_manager, player_faction):
		var sp := world_to_screen(mark["center"])
		var r := float(mark["radius_nm"]) * ppn
		draw_arc(sp, r, 0.0, TAU, _arc_segments(r), COL_ROUTE, 1.0, true)
		_queue_ring_title(sp, r, mark["text"])


## The areas the chart marks, one circle and one name each: {center, radius_nm, text}. Several
## tasks can share an area (reach the box, then hold it), so where they do the name is the one
## that matters now, in this order: a box to deny, a station to hold, an objective area, a station
## to hold later. A task still to come never prints over the one in hand.
static func objective_marks(victory: Array, loss: Array, units: UnitManager = null, side := "") -> Array:
	var marks: Dictionary = {}
	for o: MissionObjective in victory + loss:
		if o.kind not in [MissionObjective.Kind.REACH_AREA, MissionObjective.Kind.HOLD_AREA] or o.complete:
			continue
		var text := "OBJECTIVE AREA"
		var rank := 2
		if loss.has(o):
			text = "DENY EXIT"
			rank = 0
		elif o.kind == MissionObjective.Kind.HOLD_AREA:
			text = "HOLD STATION" if o.unlocked else "LATER HOLD AREA"
			rank = 1 if o.unlocked else 3
		if not o.chart_label.is_empty():
			text = o.chart_label if rank == 2 else "%s · %s" % [text, o.chart_label]
		var show_time := o.unlocked and not loss.has(o) and (o.sample_depth_m > 0 or not o.opposed_by.is_empty())
		if show_time and not side.is_empty():
			show_time = MissionReports.can_time(o, units, side)
		if o.sample_depth_m > 0 and show_time:
			var remaining := ceili(maxf(0.0, o.seconds - o.held_seconds))
			text = "%s · %d m · %d:%02d" % [o.chart_label if not o.chart_label.is_empty() else "SAMPLE",
					o.sample_depth_m, floori(remaining / 60.0), remaining % 60]
		if o.kind == MissionObjective.Kind.HOLD_AREA and not o.opposed_by.is_empty():
			# Rival timers can share a gate. Show the player's clock while
			# the gate is open and never print an opposing force count.
			if loss.has(o):
				rank = 4
				text = "DEFEND · " + o.chart_label
			elif show_time:
				var remaining := ceili(maxf(0.0, o.seconds - o.held_seconds))
				text = "%s · %s%d:%02d" % [o.chart_label if not o.chart_label.is_empty() else "CONTROL", "CONTESTED · " if o.contested else "", floori(remaining / 60.0), remaining % 60]
		var key := "%.3f,%.3f,%.3f" % [o.center.x, o.center.y, o.radius_nm]
		if not marks.has(key) or rank < int(marks[key]["rank"]):
			marks[key] = {"center": o.center, "radius_nm": o.radius_nm, "text": text, "rank": rank}
	return marks.values()


## F4: each hooked own unit's sensor reach (every own unit's under Debug) as thin own-identity
## circles at 45% alpha: radar and sonar solid, ESM, air search, jammer and a silent radar dashed.
func _draw_sensor_rings() -> void:
	for u in _own_units():
		if not (Debug.enabled or selected.has(u)):
			continue
		var sp := world_to_screen(SubmarineComms.reported_position(u))
		if not SubmarineComms.connected(u):
			var waiting := "SENSOR STATUS · AWAITING CHECK-IN"
			_queue_caption(sp + Vector2(12, -18), waiting, 11, COL_READOUT, false, Vector2.INF, _corner_alts(waiting, 11, 12.0))
			continue
		var esm := Detection.nominal_esm_ring_nm(u)
		if esm > 0.0:
			_draw_dashed_circle(sp, esm * ppn, COL_ESM_RING, 160)
		if u.has_sonar():
			var rings := SensorCoverage.SonarRanges.new(u)
			var astern := deg_to_rad(SubmarineComms.reported_heading(u) + 180.0 - 90.0)
			_draw_sonar_ring(sp, astern, rings.passive_nm, rings.passive_astern_nm, false)
			if u.active_sonar_on:
				_draw_sonar_ring(sp, astern, rings.active_nm, rings.active_astern_nm, true)
			if Acoustics.cz_available(u):
				_draw_convergence_zones(sp)
		if u.has_jammer():
			for s in u.sensors:
				if s.kind == "jammer":
					_draw_dashed_circle(sp, s.jam_range_nm * ppn, COL_JAM if u.jamming() else COL_RING_SILENT, 64)
					_ring_label(sp, s.jam_range_nm * ppn, "EA reach" if u.jamming() else "EA off")
		var r := Detection.nominal_radar_ring_nm(u)
		if r <= 0.0:
			continue
		var air := 0.0
		for s in u.sensors:
			if s.kind == "radar":
				air = maxf(air, s.range_air_nm)
		if air > r + 1.0 and u.radar_emitting():
			_draw_dashed_circle(sp, air * ppn, COL_RING, 96)
			_ring_label(sp, air * ppn, "Air search %s nm" % Geo.format_nm(air))
		if u.radar_emitting():
			draw_arc(sp, r * ppn, 0.0, TAU, _arc_segments(r * ppn), COL_RING, 1.0, true)
		else:
			_draw_dashed_circle(sp, r * ppn, COL_RING_SILENT, 128)
			_ring_label(sp, r * ppn, "Radar silent")


## A passive tow can hear a contact behind the hull without being able to ping it.
## Each mode gets only the stern coverage of the deployed sets supporting that mode.
func _draw_sonar_ring(sp: Vector2, astern: float, reach: float, aft_reach: float, active: bool) -> void:
	if reach <= 0.0:
		return
	var col := COL_SONAR_ACTIVE if active else COL_SONAR_RING
	var radius := reach * ppn
	var aft_radius := aft_reach * ppn
	var caption := "Active sonar" if active else "Passive · loud ship"
	if aft_radius < radius:
		var half := deg_to_rad(Detection.BAFFLE_HALF_ANGLE_DEG)
		draw_arc(sp, radius, astern + half, astern + TAU - half, _arc_segments(radius), col, 1.0, true)
		if aft_radius > 0.0:
			draw_arc(sp, aft_radius, astern - half, astern + half, _arc_segments(aft_radius), col, 1.0, true)
		for edge: float in [astern - half, astern + half]:
			var direction := Vector2(cos(edge), sin(edge))
			draw_line(sp + direction * aft_radius, sp + direction * radius, Color(col, col.a * 0.6), 1.0, true)
		caption += " · baffles astern"
	else:
		draw_arc(sp, radius, 0.0, TAU, _arc_segments(radius), col, 1.0, true)
	_ring_label(sp, radius, caption)


## Convergence-zone annuli: where sound from a loud source comes back to the surface in deep
## water. Each zone is a pair of dashed rings with its number, because a contact out there is heard
## in the ring, not between the rings.
func _draw_convergence_zones(sp: Vector2) -> void:
	for z: Dictionary in Acoustics.zones():
		var r: float = float(z["range_nm"]) * ppn
		var hw: float = float(z["half_width_nm"]) * ppn
		if r + hw < 8.0:
			continue
		var col := Color(COL_SONAR_RING, COL_SONAR_RING.a * (1.0 if int(z["index"]) == 1 else 0.7))
		_draw_dashed_circle(sp, r - hw, col, 96)
		_draw_dashed_circle(sp, r + hw, col, 96)
		_queue_caption(sp + Vector2(r * 0.7071 + 4.0, -r * 0.7071), "CZ%d" % int(z["index"]), 10, Color(COL_READOUT, 0.7))


## An area's name over its ring; when something already prints there, under it, then beside it.
func _queue_ring_title(c: Vector2, r: float, text: String) -> void:
	var lift := maxf(r, 8.0) + 5.0
	var ascent := _readout_font().get_ascent(11)
	var aside := lift + _text_width(text, 11) * 0.5
	var level := lift + ascent * 0.5
	_queue_caption(c + Vector2(0.0, -lift), text, 11, COL_READOUT, true, Vector2.INF, [Vector2(0.0, 2.0 * lift + ascent), Vector2(aside, level), Vector2(-aside, level)])


## A caption set up and to the right of a point, `gap` px off, with the other three corners round
## the same point as its alternative places, nearest first.
func _corner_alts(text: String, font_size: int, gap: float) -> Array:
	var across := -(_text_width(text, font_size) + 2.0 * gap)
	var down := 2.0 * gap + _readout_font().get_ascent(font_size)
	return [Vector2(0.0, down), Vector2(across, 0.0), Vector2(across, down)]


## Let a range caption move below a crowded ring. The selected ring keeps its
## caption on the top edge of the chart when the circle runs beyond it.
func _ring_label(c: Vector2, r: float, text: String, primary := false) -> void:
	var font_size := 11 if primary else 10
	var top := maxf(c.y - r - 5.0, 16.0) if primary else c.y - r - 4.0
	var below := c.y + r + 16.0
	var color := COL_READOUT if primary else Color(COL_READOUT, 0.8)
	_queue_caption(Vector2(c.x, top), text, font_size, color, true, Vector2.INF, [Vector2(0.0, below - top)])


## A long leg can span hundreds of thousands of pixels at close zoom. Godot builds
## one pair of vertices per dash, including those outside the clipped Control.
func _draw_chart_dashes(start: Vector2, end: Vector2, color: Color, width: float, dash: float) -> void:
	var bounds := Rect2(Vector2.ZERO, size).grow(width + dash)
	if bounds.has_point(start) and bounds.has_point(end):
		draw_dashed_line(start, end, color, width, dash)
		return
	var segment := visible_dash_segment(start, end, bounds, dash)
	if not segment.is_empty():
		draw_dashed_line(segment[0], segment[1], color, width, dash)


## Intersect the line with the two axis intervals. Keep whole dash-and-gap periods
## at the clipped ends so panning the chart does not shift the visible pattern.
static func visible_dash_segment(start: Vector2, end: Vector2, bounds: Rect2, dash: float) -> PackedVector2Array:
	var length := start.distance_to(end)
	var direction := start.direction_to(end)
	var enter := 0.0
	var leave := length
	for axis in 2:
		if direction[axis] == 0.0:
			if start[axis] < bounds.position[axis] or start[axis] > bounds.end[axis]:
				return PackedVector2Array()
			continue
		var a := (bounds.position[axis] - start[axis]) / direction[axis]
		var b := (bounds.end[axis] - start[axis]) / direction[axis]
		enter = maxf(enter, minf(a, b))
		leave = minf(leave, maxf(a, b))
		if enter > leave:
			return PackedVector2Array()
	# A solid instrument line has no dash phase to preserve.
	if dash <= 0.0:
		return PackedVector2Array([start + direction * enter, end - direction * (length - leave)])
	var period := 2.0 * dash
	var trim_start := floorf(enter / period) * period
	var trim_end := floorf((length - leave) / period) * period
	return PackedVector2Array([start + direction * trim_start, end - direction * trim_end])


func _draw_dashed_circle(c: Vector2, r: float, col: Color, segs: int) -> void:
	for i in segs:
		if i % 2 == 1:
			continue
		var a0 := TAU * float(i) / segs
		var a1 := TAU * float(i + 1) / segs
		draw_arc(c, r, a0, a1, 4, col, 1.0, true)


## Enough segments that a circle stays round at any radius the chart can show.
static func _arc_segments(r: float) -> int:
	return clampi(int(r * 0.35), 32, 360)


## A weapon envelope's line in the legend: its role, name and the band it can be fired in, the
## inner edge where the engagement check refuses as too close (a torpedo's enable run included).
static func envelope_legend(shooter: Unit, spec: WeaponSpec) -> String:
	return "%s  %s  %.1f-%s nm" % [WeaponPresentation.role_name(spec), spec.compact_name(), Combat.minimum_range_nm(spec), Geo.format_nm(Combat.effective_range_nm(shooter, spec))]


const WEAPON_LEGEND_ROW := 17.0
const WEAPON_LEGEND_ROWS := 10
var _weapon_legend := Rect2()


## Where the legend goes: under the theatre stamp or the orders card, beside the symbol key, above
## the position block. As many of its rows as that leaves room for, or no area at all.
func weapon_legend_rect(rows: int, width: float) -> Rect2:
	var left := _symbol_key_rect().end.x + 8.0 if show_key else 14.0
	var top := 14.0
	if tasking_notice.box.has_area():
		top = tasking_notice.box.end.y + 7.0
	elif _show_stamp():
		top = ChartInstruments.STAMP.end.y + 7.0
	var bottom := _instrument_box.position.y - 7.0 if _instrument_box.has_area() else size.y - 46.0
	var fit := mini(rows + 1, floori((bottom - top - 8.0) / WEAPON_LEGEND_ROW))
	var room := size.x - 14.0 - left
	if fit < 1 or room < 120.0:
		return Rect2()
	return Rect2(left, top, minf(width, room), fit * WEAPON_LEGEND_ROW + 8.0)


func _draw_weapon_legend(ref: Unit, specs: Array) -> void:
	var lines := PackedStringArray(["WEAPON ENVELOPES  " + ref.callsign])
	var colours: Array[Color] = [COL_READOUT]
	for spec: WeaponSpec in specs.slice(0, WEAPON_LEGEND_ROWS):
		lines.append(envelope_legend(ref, spec))
		colours.append(WeaponPresentation.color(spec))
	var width := 0.0
	for line in lines:
		width = maxf(width, _text_width(line, 11))
	_weapon_legend = weapon_legend_rect(lines.size() - 1, ceilf(width) + 20.0)
	if not _weapon_legend.has_area():
		return
	ChartInstruments.plate(self, _weapon_legend)
	var shown := mini(lines.size(), floori(_weapon_legend.size.y / WEAPON_LEGEND_ROW))
	var left_out := specs.size() + 1 - shown
	if left_out > 0 and shown > 1:
		lines[shown - 1] = "+%d more" % (left_out + 1)
		colours[shown - 1] = COL_READOUT
	for i in shown:
		_shadow_text(_weapon_legend.position + Vector2(10.0, 16.0 + i * WEAPON_LEGEND_ROW), lines[i], 11, colours[i], HORIZONTAL_ALIGNMENT_LEFT, _weapon_legend.size.x - 14.0)


## The selected weapon's reach from each hooked shooter that carries it: a role-coloured circle, its
## minimum range dashed, and the firing solution when the hooked contact can be engaged.
func _draw_weapon_ring() -> void:
	_weapon_legend = Rect2()
	if show_weapon_ranges:
		var ref := reference_unit()
		if ref != null and ref.faction == player_faction:
			var specs: Array = ref.weapons.filter(func(spec: WeaponSpec) -> bool: return ref.magazine_count(spec.id) > 0 and WeaponPresentation.matches(spec, weapon_range_role))
			for spec: WeaponSpec in specs:
				var col := WeaponPresentation.color(spec)
				var radius := Combat.effective_range_nm(ref, spec) * ppn
				var center := world_to_screen(SubmarineComms.reported_position(ref))
				if spec.type in ["torpedo", "asw_rocket", "bomb"]:
					_draw_dashed_circle(center, radius, Color(col, 0.65), _arc_segments(radius))
				else:
					draw_arc(center, radius, 0.0, TAU, _arc_segments(radius), Color(col, 0.65), 1.0, true)
				var inner := Combat.minimum_range_nm(spec)
				if inner > 0.0:
					_draw_dashed_circle(center, inner * ppn, Color(col, 0.3), 32)
			_draw_weapon_legend(ref, specs)
	# Leave explicit chart layers above intact. Hundreds of automatically
	# selected previews otherwise hide the very ships the user just selected.
	if weapon_ring == null or selected.size() > FleetOverview.DETAIL_LIMIT:
		return
	var col := WeaponPresentation.color(weapon_ring)
	for u in _own_units():
		if not selected.has(u) or u.magazine_count(weapon_ring.id) <= 0:
			continue
		var sp := world_to_screen(SubmarineComms.reported_position(u))
		var reach := Combat.effective_range_nm(u, weapon_ring)
		var outer := reach * ppn
		draw_arc(sp, outer, 0.0, TAU, _arc_segments(outer), col, 1.5, true)
		var inner := Combat.minimum_range_nm(weapon_ring)
		if inner > 0.0:
			_draw_dashed_circle(sp, inner * ppn, Color(col, 0.5), 48)
		if u == reference_unit():
			_ring_label(sp, outer, "%s  %s nm" % [weapon_ring.compact_name(), Geo.format_nm(reach)], true)
		if selected_track == null or selected_track.status != Track.Status.ACTIVE or not identity_shown(selected_track.identity):
			continue
		var check := Combat.check_engagement(u, weapon_ring, selected_track)
		if not check.ok:
			continue
		var aim: Vector2 = check.aim_point
		var ap := world_to_screen(aim)
		_draw_chart_dashes(sp, ap, Color(col, 0.6), 1.0, 6.0)
		draw_arc(ap, 6.0, 0.0, TAU, 16, col, 1.0, true)
		draw_line(ap + Vector2(-9, 0), ap + Vector2(9, 0), col, 1.0)
		draw_line(ap + Vector2(0, -9), ap + Vector2(0, 9), col, 1.0)
		# The seeker basket makes contact uncertainty a visible targeting decision.
		_draw_dashed_circle(ap, weapon_ring.acquisition_radius_nm() * ppn, Color(col, 0.35), 48)
		var warning := " / UNCERTAIN" if selected_track.position_error_nm > weapon_ring.acquisition_radius_nm() else ""
		var traffic := WeaponPresentation.protected_contacts_at_risk(u, weapon_ring, selected_track, _visible_tracks())
		if not traffic.is_empty():
			warning += " / TRAFFIC RISK"
			for contact: Track in traffic:
				draw_arc(world_to_screen(symbol_position(contact)), 14.0, 0.0, TAU, 24, Color("ffb45b"), 2.0, true)
		# The run down a bearing ends wherever the contact is, so it has no time to give.
		var solution_label := "SEARCH, " + BearingText.UNRESOLVED if selected_track.is_bearing_only() else "INTERCEPT %ds" % int(check.flight_time_s)
		if u == reference_unit():
			_queue_caption(ap + Vector2(10, -8), solution_label + warning, 11, col)


## A drop can expire between deck cycles, before AviationManager removes it.
## What the player's side knows about mines: the areas it has been told to fear, the water its
## hunters have been over, and each mine it has charted. Never a mine nobody has found.
func _draw_mines() -> void:
	if simulation == null or simulation.mine_manager == null:
		return
	var mines := simulation.mine_manager
	var view := Rect2(Vector2.ZERO, size)
	if _searched_revision != mines.revision:
		_searched_revision = mines.revision
		_searched_runs = searched_runs(mines.searched.get(player_faction, {}))
	for run in _searched_runs:
		var box := Rect2(world_to_screen(run.position), Vector2.ZERO).expand(world_to_screen(run.end))
		if view.intersects(box):
			draw_rect(box, Color(COL_WAYPOINT, 0.13))
	for area in mines.danger_areas:
		if area["faction"] != player_faction:
			continue
		var rect: Rect2 = area["rect"]
		var box := Rect2(world_to_screen(rect.position), Vector2.ZERO).expand(world_to_screen(rect.end))
		if not view.intersects(box):
			continue
		draw_rect(box, Color(COL_MINE, 0.05))
		var corners := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
		for i in 4:
			_draw_chart_dashes(corners[i], corners[(i + 1) % 4], COL_MINE, 1.0, 7.0)
		if box.size.x > 24.0:
			_queue_caption(box.position + Vector2(4, -4), area["label"], 11, COL_MINE, false, Vector2.INF, _corner_alts(area["label"], 11, 4.0))
	for mine in mines.charted_by(player_faction):
		var at := world_to_screen(mine.position)
		if view.has_point(at):
			MapSymbols.draw_mine(self, at, COL_MINE if mine.live() else Color(COL_DESTROYED_OWN, 0.6), mine.live(), clampf(ppn * 0.05, 2.5, 6.0))


## Searched cells joined into one strip per run along a row, so a wide area is a few hundred
## rectangles that never overlap and so never darken.
static func searched_runs(cells: Dictionary) -> Array[Rect2]:
	var rows := {}
	for cell: Vector2i in cells:
		if not rows.has(cell.y):
			rows[cell.y] = []
		rows[cell.y].append(cell.x)
	var out: Array[Rect2] = []
	var step := MineManager.CELL_NM
	for y: int in rows:
		var row: Array = rows[y]
		row.sort()
		var first: int = row[0]
		for i in row.size():
			if i + 1 == row.size() or row[i + 1] != row[i] + 1:
				out.append(Rect2(first * step, y * step, (row[i] - first + 1) * step, step))
				if i + 1 < row.size():
					first = row[i + 1]
	return out


func mine_hover_lines(at: Vector2) -> PackedStringArray:
	if simulation == null or simulation.mine_manager == null:
		return PackedStringArray()
	for mine in simulation.mine_manager.charted_by(player_faction):
		if world_to_screen(mine.position).distance_to(at) > 6.0 + SYMBOL_PICK_MARGIN_PX:
			continue
		if not mine.live():
			return PackedStringArray(["Mine cleared"])
		var lines := PackedStringArray([str(MineManager.KINDS[mine.kind]["name"]), "%d m deep" % roundi(mine.depth_m)])
		lines.append("Your own field" if mine.faction == player_faction else "Ships steer round it. Clear it with a mine countermeasures platform.")
		return lines
	return PackedStringArray()


func _draw_sonobuoys() -> void:
	if aviation_manager == null:
		return
	for b: Sonobuoy in aviation_manager.sonobuoys:
		if b.faction == player_faction and b.alive_at(SimClock.sim_time):
			MapSymbols.draw_buoy(self, world_to_screen(b.position), COL_BUOY)


## No target queries on hover. A listener knows its own settings, not what is in reach.
func buoy_hover_lines(at: Vector2) -> PackedStringArray:
	var closest: Sonobuoy
	var distance := 4.0 + SYMBOL_PICK_MARGIN_PX
	if aviation_manager != null:
		for b in aviation_manager.sonobuoys:
			if b.faction != player_faction or not b.alive_at(SimClock.sim_time):
				continue
			var d := world_to_screen(b.position).distance_to(at)
			if d <= distance:
				closest = b
				distance = d
	if closest == null:
		return PackedStringArray()
	return PackedStringArray([
		"Sonobuoy · Listening at %d m" % roundi(closest.hydrophone_depth_m),
		"%s remaining" % FlightSchedule.duration(closest.expires_at - SimClock.sim_time),
		"Cross bearings to estimate a position",
	])


func _draw_truth() -> void:
	for u in unit_manager.units:
		if not u.is_engageable() or u.faction == player_faction:
			continue
		var sp := world_to_screen(SubmarineComms.reported_position(u))
		MapSymbols.draw_ntds(self, sp, COL_TRUTH, MapSymbols.Frame.HOSTILE, _unit_domain(u), u.spec.can_hover)
		MapSymbols.draw_leader(self, sp, u.heading_deg, MapSymbols.leader_px(u.speed_kn, ppn), COL_TRUTH)
		var r := Detection.nominal_radar_ring_nm(u)
		if r > 0.0 and u.radar_on:
			draw_arc(sp, r * ppn, 0.0, TAU, 96, Color(COL_TRUTH, 0.25), 1.0, true)
		draw_string(_font, sp + Vector2(12.0, 14.0), "TRUE %s %s" % [u.callsign, u.status_line()], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COL_TRUTH)
		if simulation != null:
			var ai := simulation.ai_state_for(u)
			if ai != "":
				draw_string(_font, sp + Vector2(12.0, 26.0), "AI %s  hp %.0f%%" % [ai, Damage.health_fraction(u) * 100.0], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COL_TRUTH)


func track_color(t: Track) -> Color:
	match t.identity:
		"HOSTILE":
			return COL_HOSTILE
		"NEUTRAL":
			return COL_NEUTRAL
		"FRIENDLY":
			return COL_FRIENDLY
		"ALLIED":
			return COL_ALLIED
	return COL_UNKNOWN


## The symbol's domain as drawn: an airframe is always an air symbol and a boat deep enough to be
## hidden a subsurface one; a boat on the surface is a surface ship.
static func _unit_domain(u: Unit) -> String:
	if u.is_aircraft():
		return "air"
	return "subsurface" if u.is_submarine() and SubmarineComms.reported_depth(u) > 0.5 else u.spec.domain


## A stale contact fades further the longer nobody has seen it, so a picture the force has stopped
## refreshing (radars switched off, a contact gone beyond reach) visibly decays instead of looking
## as solid as a live one. Presentation only: the plot's own ageing is unchanged.
const STALE_FADE_S := 600.0
const STALE_FLOOR_ALPHA := 0.22


static func stale_alpha(t: Track, now: float) -> float:
	var age := maxf(t.age_s(now) - Track.STALE_AFTER_S, 0.0)
	return lerpf(STALE_ALPHA, STALE_FLOOR_ALPHA, clampf(age / STALE_FADE_S, 0.0, 1.0))


## Where a bearing-only contact's line starts: the place the bearing was taken from, which stays put
## when the unit that took it steams on. Not finite, and no line, without a record of one.
static func bearing_line_start(t: Track) -> Vector2:
	return t.bearing_observation()["origin"]


## Where the chart draws a contact, and so where it is clicked and centred on: its plot, or for a
## bearing the far end of the line, as far along it as the plot is carried. The plot itself closes
## on each new bearing gradually, and can stand well off the line when another unit takes it over.
static func symbol_position(t: Track) -> Vector2:
	if not t.is_bearing_only():
		return t.position
	var seen := t.bearing_observation()
	if not seen["valid"]:
		return t.position
	var origin: Vector2 = seen["origin"]
	var along := Geo.heading_to_vector(seen["bearing_deg"])
	return origin + along * maxf((t.position - origin).dot(along), TrackManager.MIN_BEARING_RANGE_NM)


## Where the line for a jammer aimed at one contact runs, from and to.
static func jam_line(u: Unit) -> Array[Vector2]:
	return [SubmarineComms.reported_position(u), symbol_position(u.jam_track)]


## Which contact each own jammer is aimed at: a dashed line to it and a dot under its symbol.
func _draw_jamming() -> void:
	for u in _own_units():
		if u.jam_track == null or not u.jamming():
			continue
		var ends := jam_line(u)
		var target := world_to_screen(ends[1])
		_draw_chart_dashes(world_to_screen(ends[0]), target, UITheme.COL_EW, 2.0, 8.0)
		if Rect2(Vector2.ZERO, size).has_point(target):
			draw_circle(target + Vector2(0.0, 15.0), 3.0, UITheme.COL_EW)


func _draw_tracks() -> void:
	var view := Rect2(Vector2.ZERO, size).grow(64.0)
	for t: Track in _plotted_tracks():
		_hover.reports.append(t)
		var sp := world_to_screen(symbol_position(t))
		var col := track_color(t)
		if t.status == Track.Status.STALE:
			col.a = stale_alpha(t, SimClock.sim_time)
		if t.is_bearing_only():
			# A bearing is all this is: a line from the unit that took it, with the contact's number
			# at its far end. No symbol and no ellipse, because there is no place to put either.
			var from := bearing_line_start(t)
			var end_bar := Vector2.ZERO
			if from.is_finite():
				var start := world_to_screen(from)
				draw_line(start, sp, Color(col, col.a * BEARING_LINE_ALPHA), 1.0, true)
				end_bar = (sp - start).normalized().orthogonal() * BEARING_END_PX
			if not view.has_point(sp):
				continue
			sp = sp.round()
			if end_bar != Vector2.ZERO:
				draw_line(sp - end_bar, sp + end_bar, col, 1.5, true)
			if selected_track == t:
				MapSymbols.draw_brackets(self, sp, COL_SELECT if inspection_track() == t else track_color(t), _bracket_box(BEARING_END_PX))
			_queue_track_label(t, sp, BEARING_END_PX, col.a)
			continue
		_draw_uncertainty(sp, t, col)
		if show_trails:
			_draw_track_history(t, col)
		if not view.has_point(sp):
			continue
		sp = sp.round()
		var rotary := t.classification >= Track.Classification.CLASS_KNOWN and MapSymbols.is_rotary(t.known_category)
		var extent := _draw_platform(sp, col, MapSymbols.frame_for_identity(t.identity), t.domain, rotary, _track_platform(t), t.course_deg if t.has_kinematics else 0.0)
		if show_leaders and t.status == Track.Status.ACTIVE and t.has_kinematics:
			MapSymbols.draw_leader(self, sp, t.course_deg, MapSymbols.leader_px(t.speed_kn, ppn), col, extent)
		if selected_track == t:
			if t.status == Track.Status.STALE and t.has_kinematics:
				_draw_last_fix(t, sp, extent)
			MapSymbols.draw_brackets(self, sp, COL_SELECT if inspection_track() == t else track_color(t), _bracket_box(extent))
		_queue_track_label(t, sp, extent, col.a)


## When a hooked symbol has moved away from the last measured plot, join its estimated
## position to that observation. Clip the dashed tail at high zoom before tessellating it.
func _draw_last_fix(t: Track, sp: Vector2, extent: float) -> void:
	var fix := t.last_measured_position()
	if not fix.is_finite():
		return
	var at := world_to_screen(fix).round()
	var offset := at - sp
	if offset.length() <= extent + 9.0:
		return
	var ink := Color(COL_READOUT, 0.85)
	draw_dashed_line(sp + offset.normalized() * (extent + 3.0), sp + offset.limit_length(size.length() + 128.0), ink, 1.0, 4.0)
	if Rect2(Vector2.ZERO, size).has_point(at):
		draw_circle(at, 3.0, ink, false, 1.5, true)


func _queue_track_label(t: Track, sp: Vector2, extent: float, alpha: float) -> void:
	var number := MapSymbols.track_number(t.id)
	var tag := t.description()
	var state := ""
	if t.status == Track.Status.STALE:
		state = t.status_text(SimClock.sim_time)
	elif t.reported:
		state = "REPORT"
	if state != "":
		if show_track_numbers:
			number = (number + "  " + state).strip_edges()
		else:
			tag += "  " + state
	# A dim frame still has a legible report age, even late in its life.
	_queue_label("t:" + t.id, sp, extent, number, tag, maxf(alpha, 0.75), selected_track == t)


## One platform: its plan view in a graphic symbol mode when there is art for it, the NTDS frame
## otherwise. Returns the symbol's half-size, where leaders start and the number sits.
func _draw_platform(sp: Vector2, col: Color, frame: MapSymbols.Frame, domain: String, rotary: bool, platform_id: String, course_deg: float) -> float:
	if symbol_mode != SymbolMode.NTDS and platform_id != "":
		var length := GRAPHIC_SYMBOL_PX[symbol_mode]
		if MapSymbols.draw_graphic(self, sp, platform_id, course_deg, length, col):
			return length * 0.5
	MapSymbols.draw_ntds(self, sp, col, frame, domain, rotary)
	return MapSymbols.RADIUS


## The platform whose art stands for a contact: only once its class is known, and only from what
## the plot holds.
func _track_platform(t: Track) -> String:
	if symbol_mode == SymbolMode.NTDS or t.classification < Track.Classification.CLASS_KNOWN:
		return ""
	return MapSymbols.platform_for_class(t.known_class, t.known_category)


static func _bracket_box(extent: float) -> float:
	return maxf(MapSymbols.BRACKET_BOX, extent * 2.0 + 8.0)


## Queues a symbol's white track number and, with tags on, the name or classification under it,
## for `_draw_labels`. `alpha` fades them with a stale track; a `priority` label (the hook) is
## placed first and never left off.
func _queue_label(key: String, sp: Vector2, extent: float, number: String, tag: String, alpha: float, priority: bool) -> void:
	var number_text := number if show_track_numbers else ""
	var tag_text := tag if show_tags else ""
	_read_label_metrics()
	# Positions snap to pixels. A symbol can move for many ticks before its label changes.
	var index := _label_queue.size()
	if index < _label_rows.size():
		var row: Dictionary = _label_rows[index]
		if (row.at == sp and row.key == key and row.extent == extent and row.priority == priority
				and row.number == number_text and row.tag == tag_text and row.alpha == alpha):
			_label_queue.append(row)
			return
	var width := 0.0
	var ascent := 0.0
	var height := 0.0
	if number_text != "":
		width = _text_width(number_text, TRACK_NUMBER_FONT_SIZE)
		ascent = _number_ascent
		height = ascent + _number_descent
	if tag_text != "":
		width = maxf(width, _text_width(tag_text, TAG_FONT_SIZE))
		if number_text == "":
			ascent = _tag_ascent
			height = ascent + _tag_descent
		else:
			height += TRACK_NUMBER_FONT_SIZE + 1.0
	var hook := roundf(_bracket_box(extent) * 0.5) + MapSymbols.STROKE * 0.5 if priority else 0.0
	var fresh := {"key": key, "at": sp, "extent": extent, "size": Vector2(width, height), "ascent": ascent, "priority": priority, "number": number_text, "tag": tag_text, "alpha": alpha, "hook": hook}
	fresh.make_read_only()
	_label_queue.append(fresh)


## The label face's ascent and descent at the number and tag sizes, read once per font: a busy
## plot queues a label for every symbol on it.
func _read_label_metrics() -> void:
	var font := _readout_font()
	if font == _label_metrics_font:
		return
	_label_metrics_font = font
	_label_rows.clear()
	_merged_rows.clear()
	_number_ascent = font.get_ascent(TRACK_NUMBER_FONT_SIZE)
	_number_descent = font.get_descent(TRACK_NUMBER_FONT_SIZE)
	_tag_ascent = font.get_ascent(TAG_FONT_SIZE)
	_tag_descent = font.get_descent(TAG_FONT_SIZE)


## Collect captions before drawing so geographic names and range labels cannot obscure
## numbered contacts. A town's cross stays with its name whenever the label is displayed.
## `alts` are other places for the caption (offsets from its own), tried in order when it is taken.
func _queue_caption(at: Vector2, text: String, font_size: int, color: Color, centered := false, marker := Vector2.INF, alts: Array = []) -> void:
	var width := _text_width(text, font_size)
	var font := _readout_font()
	if centered:
		at.x -= width * 0.5
	at = at.round()
	var rect := Rect2(at - Vector2(0, font.get_ascent(font_size)), Vector2(width, font.get_height(font_size)))
	if marker.is_finite():
		rect = rect.merge(Rect2(marker - Vector2(4, 4), Vector2(8, 8)))
	var chart := Rect2(Vector2.ZERO, size)
	var places: Array = []
	for offset: Vector2 in alts:
		places.append(offset.round())
	if not chart.encloses(rect):
		# Off the chart in its own place, the caption may still fit in one of the others.
		var inside := places.filter(func(offset: Vector2) -> bool: return chart.encloses(Rect2(rect.position + offset, rect.size)))
		if inside.is_empty():
			return
		var first: Vector2 = inside[0]
		at += first
		rect.position += first
		if marker.is_finite():
			marker += first
		places = inside.slice(1).map(func(offset: Vector2) -> Vector2: return offset - first)
	_chart_captions.append({"key": _chart_captions.size(), "rect": rect, "at": at, "text": text, "font_size": font_size, "color": color, "marker": marker, "alts": places})


## Places the queued track numbers and captions clear of each other and of the radio line's band.
func _place_labels() -> void:
	_radio_layout = radio_layout() if not overlay_covered else {}
	var obstacles: Array = []
	if _radio_layout.has("plate"):
		obstacles.append(_radio_layout["plate"])
	if not overlay_covered:
		if _show_stamp():
			obstacles.append(ChartInstruments.STAMP)
		if _instrument_box.has_area():
			obstacles.append(_instrument_box)
		if tasking_notice.box.has_area():
			obstacles.append(tasking_notice.box)
		if air_watch.box.has_area():
			obstacles.append(air_watch.box)
		if show_key:
			obstacles.append(_symbol_key_rect())
		if _weapon_legend.has_area():
			obstacles.append(_weapon_legend)
	_group_labels()
	var count := _label_queue.size() + _chart_captions.size()
	if _labels.due(_anim, count, obstacles, _chart_captions):
		_labels.assign(_label_queue, _anim, Rect2(Vector2.ZERO, size), _chart_captions, obstacles)


## A stationary plot needs no new search for coincident numbers. Hold the unmerged
## queue for the next draw, and let _draw_labels clear just its own copy.
func _group_labels() -> void:
	if _label_queue != _label_rows:
		_label_rows = _label_queue.duplicate()
		_merged_rows = _merge_coincident_labels(_label_rows)
	_label_queue = _merged_rows.duplicate()


## Symbols on one spot (two emitters heard on one bearing, a ship and the helicopter on its deck)
## leave no corner for either number: each blocks the other and both went unlabelled. They share
## one label instead, the hooked one's first: "1003/1004", or "1003 +2" for a bigger pile.
func _merge_coincident_labels(queue: Array) -> Array:
	var heads: Dictionary = {}  # cell -> indices in out of the labels heading a spot
	var members: Dictionary = {}  # index in out -> numbers
	var out: Array = []
	for l: Dictionary in queue:
		if l.number == "":
			out.append(l)
			continue
		var at: Vector2 = l.at
		var cell := Vector2i((at / COINCIDENT_PX).floor())
		var head := -1
		# The first label heading a spot within reach, in cell order. Most cells are empty.
		for offset in COINCIDENT_CELLS:
			var bucket: Variant = heads.get(cell + offset)
			if bucket == null:
				continue
			for i: int in bucket:
				if (out[i].at as Vector2).distance_to(at) <= COINCIDENT_PX:
					head = i
					break
			if head >= 0:
				break
		if head < 0:
			var bucket: Variant = heads.get(cell)
			if bucket == null:
				heads[cell] = [out.size()]
			else:
				(bucket as Array).append(out.size())
			out.append(l)
			continue
		# Only build a list of numbers for a spot when it actually has company.
		var numbers: PackedStringArray = members[head] if members.has(head) else PackedStringArray([out[head].number])
		if l.priority and not out[head].priority:
			numbers.insert(0, l.number)
			out[head] = l
		else:
			numbers.append(l.number)
		members[head] = numbers
	for head: int in members:
		var numbers: PackedStringArray = members[head]
		var l: Dictionary = (out[head] as Dictionary).duplicate()
		l.tag = ""
		if numbers.size() == 2 and (numbers[0].contains(" · ") or numbers[1].contains(" · ")):
			# A pickup puts the helicopter and ship on the same spot. Keep each
			# report beside its number and reserve room for both lines together.
			l.number = numbers[0]
			l.tag = numbers[1]
		else:
			l.number = "/".join(numbers) if numbers.size() == 2 else "%s +%d" % [numbers[0], numbers.size() - 1]
		var font := _readout_font()
		l.ascent = font.get_ascent(TRACK_NUMBER_FONT_SIZE)
		l.size = Vector2(_text_width(l.number, TRACK_NUMBER_FONT_SIZE), l.ascent + font.get_descent(TRACK_NUMBER_FONT_SIZE))
		if l.tag != "":
			l.size.x = maxf(l.size.x, _text_width(l.tag, TAG_FONT_SIZE))
			l.size.y += TRACK_NUMBER_FONT_SIZE + 1.0
		l.make_read_only()
		out[head] = l
	return out


func _draw_labels() -> void:
	_place_labels()
	for caption: Dictionary in _chart_captions:
		var k := _labels.slot(caption.key)
		if k == ChartLabels.HIDDEN:
			continue
		var shift := ChartLabels.caption_rect(caption, k).position - (caption.rect as Rect2).position
		if (caption.marker as Vector2).is_finite():
			_draw_plus(caption.marker + shift, 3.0, COL_READOUT, 1.0, true)
		_shadow_text(caption.at + shift, caption.text, caption.font_size, caption.color)
	_chart_captions.clear()
	for l: Dictionary in _label_queue:
		var k := _labels.slot(l["key"])
		if k == ChartLabels.HIDDEN:
			continue
		var rect := ChartLabels.slot_box(l, k)
		if k >= ChartLabels.OFFSETS.size():
			var nearest := (l.at as Vector2).clamp(rect.position, rect.end)
			draw_line(l.at, nearest, Color(COL_READOUT, 0.55), 1.0, true)
		# A route can run directly beneath its selected ship's number.
		# Keep it readable without blanking the bracket or the symbol.
		if l.priority:
			draw_rect(rect.grow(1.0), Color(0.01, 0.04, 0.10, 0.82 * float(l.alpha)))
		var at := ChartLabels.baseline(rect, l["ascent"]).round()
		var col := Color(COL_READOUT, l["alpha"])
		if l["number"] != "":
			_shadow_text(at, l["number"], TRACK_NUMBER_FONT_SIZE, col)
			at.y += TRACK_NUMBER_FONT_SIZE + 1.0
		if l["tag"] != "":
			_shadow_text(at, l["tag"], TAG_FONT_SIZE, col)
	_label_queue.clear()


## The width of a label's text, measured once per string and size. Called for every number and
## caption on every plot draw, so the lookup builds no key string.
func _text_width(text: String, font_size: int) -> float:
	var widths: Dictionary = _text_widths.get(font_size, {})
	if widths.is_empty():
		_text_widths[font_size] = widths
	var width: Variant = widths.get(text)
	if width == null:
		if _text_width_count >= 2048:
			_text_widths.clear()
			_text_width_count = 0
			widths = {}
			_text_widths[font_size] = widths
		width = _readout_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		widths[text] = width
		_text_width_count += 1
	return float(width)


## F5: the last few plots that built the track, as fading 2 px dots. Reports only, never a line
## through a gap in coverage.
func _draw_track_history(t: Track, col: Color) -> void:
	var n := t.history_positions.size()
	if n < 2:
		return
	for i in n:
		var age := maxf(SimClock.sim_time - t.history_times[i], 0.0)
		var alpha := col.a * 0.5 * clampf(1.0 - age / 1440.0, 0.0, 1.0)
		if alpha >= 0.03:
			_draw_dot(world_to_screen(t.history_positions[i]), Color(col, alpha))


## Uncertainty is an ellipse, 1 px at 35% alpha. For a passive sonar contact it is a long thin
## sliver lying along the bearing, which is the whole difference between hearing something and
## knowing where it is.
func _draw_uncertainty(sp: Vector2, t: Track, col: Color) -> void:
	var major := t.error_major_nm * ppn
	var minor := t.error_minor_nm * ppn
	if maxf(major, minor) <= MapSymbols.RADIUS + 3.0:
		return
	var ang := deg_to_rad(t.error_axis_deg)
	var axis := Vector2(sin(ang), -cos(ang))
	var perp := axis.orthogonal()
	var pts := PackedVector2Array()
	for i in 49:
		var th := TAU * float(i) / 48.0
		pts.append(sp + axis * (cos(th) * major) + perp * (sin(th) * minor))
	draw_polyline(pts, Color(col, col.a * UNCERTAINTY_ALPHA), 1.0, true)


## Put short rescue reports beside the number on a classic chart. A
## names-only chart gets them beside the callsign. Both switches still work.
static func rescue_annotation(u: Unit) -> String:
	if u.awaiting_evacuation > 0:
		return " · %d TO EVACUATE" % u.awaiting_evacuation
	if u.awaiting_rescue > 0:
		return " · %d WAITING" % u.awaiting_rescue
	if u.people_aboard > 0:
		return " · %d ABOARD" % u.people_aboard
	if u.rescue_ship != null:
		if u.rescue_slot > 0:
			return " · QUEUED"
		return " · PICKUP" if u.rescue_elapsed_s > 0.0 else " · RESCUE"
	return ""


func _draw_units() -> void:
	for u: Unit in _wrecks:
		var wreck: Dictionary = _wrecks[u]
		MapSymbols.draw_ntds(self, world_to_screen(wreck["pos"]).round(), COL_DESTROYED_OWN, MapSymbols.Frame.FRIENDLY, wreck["domain"], wreck["rotary"])
	var view := Rect2(Vector2.ZERO, size).grow(64.0)
	# A 2 px trail dot this far outside the chart has no pixel on it (the chart clips its drawing).
	var dot_bounds := Rect2(Vector2.ZERO, size).grow(4.0)
	var units := _own_units()  # this draw's `_plot_fleet`, which the arrays below follow
	var selection := FleetOverview.unit_set(selected)
	var groups := _plot_groups()
	_hover.groups = groups
	var members := _group_members
	if _drag_mode == DragMode.BOX:
		_box_preview.capture(self, units, groups, members)
	# The rounds inbound on each own unit, in the order the threat picture lists them.
	var inbound := {}
	for entry: Dictionary in _threats:
		var on: Variant = inbound.get(entry["target"])
		if on == null:
			inbound[entry["target"]] = [entry]
		else:
			(on as Array).append(entry)
	for i in units.size():
		var u := units[i]
		var sp := world_to_screen(_fleet_at[i])
		_hover.add(u, sp)
		if show_trails and (not members.has(u) or groups.has(u)):
			var arr: PackedVector2Array = _trails.get(u, PackedVector2Array())
			var inks := _trail_ink(arr.size())
			for k in arr.size():
				var dot := world_to_screen(arr[k])
				if dot.distance_to(sp) > MapSymbols.RADIUS + 2.0 and dot_bounds.has_point(dot):
					_draw_dot(dot, inks[k])
		var picked := selection.has(u)
		var connected := _fleet_connected[i] == 1
		if show_routes and connected and not u.waypoints.is_empty():
			_draw_route(u, sp, picked)
		if u.station_kind == "formation" and u.station_leader != null and u.station_leader.alive and not members.has(u):
			var preview := u == _drag_escort and _drag_moved
			var station := _mouse if preview else world_to_screen(escort_station_point(u))
			_hover.stations[u] = station
			_draw_chart_dashes(sp, station, Color(COL_ROUTE, 0.3), 1.0, 3.0)
			draw_rect(Rect2(station - Vector2(4, 4), Vector2(8, 8)), COL_SELECT if preview else Color(COL_ROUTE, 0.7), false, 1.0)
			if preview:
				_centred_text(station + Vector2(0, -12), "RELEASE TO MOVE STATION · ESC CANCELS", 11)
		if not view.has_point(sp):
			continue
		sp = sp.round()
		var burning := connected and (u.fire > 0.0 or u.flooding > 0.0)
		if members.has(u):
			if groups.has(u):
				var group: Array = groups[u]
				var count := FleetOverview.selected_count(group, selection)
				var hooked := count > 0
				FleetOverview.draw_badge(self, sp, group.size(), COL_FRIENDLY, _font, count)
				# Reserve the whole badge in the label grid even when no name is shown.
				_queue_label(_unit_label_key(u), sp, 15.0, _unit_number(u) if hooked else "", u.callsign if hooked else "", 1.0, hooked)
			if burning:
				_draw_casualty_ticks(u, sp, MapSymbols.RADIUS)
			if inbound.has(u):
				_draw_threat_marks(sp, inbound[u])
			continue
		var heading := _fleet_heading[i]
		var extent := _draw_platform(sp, COL_FRIENDLY, MapSymbols.Frame.FRIENDLY, _fleet_domain[i], u.spec.can_hover, u.spec.id, heading)
		if show_leaders and _fleet_on_deck[i] == 0:
			MapSymbols.draw_leader(self, sp, heading, MapSymbols.leader_px(_fleet_speed[i], ppn), COL_FRIENDLY, extent)
		if picked:
			MapSymbols.draw_brackets(self, sp, COL_SELECT, _bracket_box(extent))
		if burning:
			_draw_casualty_ticks(u, sp, extent)
		if inbound.has(u):
			_draw_threat_marks(sp, inbound[u])
		var label := u.callsign
		var number := _unit_number(u)
		if u.comms_enabled and not connected:
			label += " · LAST REPORT"
		elif u.awaiting_rescue > 0 or u.rescue_ship != null:
			if show_track_numbers:
				number += rescue_annotation(u)
			else:
				label += rescue_annotation(u)
		_queue_label(_unit_label_key(u), sp, extent, number, label, 1.0, picked)


## The inks of a trail of `count` dots, oldest first: fading from 10% to 50%.
func _trail_ink(count: int) -> PackedColorArray:
	while _trail_inks.size() <= count:
		var n := _trail_inks.size()
		var inks := PackedColorArray()
		for i in n:
			inks.append(Color(COL_FRIENDLY, 0.1 + 0.4 * float(i + 1) / float(n)))
		_trail_inks.append(inks)
	return _trail_inks[count]


## An own unit's key in the label grid ("u:<id>").
func _unit_label_key(u: Unit) -> String:
	var key: Variant = _unit_label_keys.get(u)
	if key == null:
		key = "u:%d" % u.id
		_unit_label_keys[u] = key
	return key


## `track_number_text` for an own unit, with each number's text formatted once.
func _unit_number(u: Unit) -> String:
	var n := own_track_number(u)
	var text: Variant = _number_texts.get(n)
	if text == null:
		text = MapSymbols.own_track_number(n)
		_number_texts[n] = text
	return text


## A route as PIM legs: thin white lines from the symbol's edge through small white + waypoints.
## Where the coast is in the way of a hooked hull's leg, the leg turns red past the beach, with an
## X where it hits.
func _draw_route(u: Unit, sp: Vector2, picked: bool) -> void:
	if not SubmarineComms.connected(u) or u.waypoints.is_empty():
		return
	_hover.routes.append(u)
	var prev := sp
	var first := world_to_screen(u.waypoints[0])
	if first.distance_to(sp) > MapSymbols.RADIUS:
		prev = sp + (first - sp).normalized() * MapSymbols.RADIUS
	var prev_world := SubmarineComms.reported_position(u)
	var check_land := picked and u.needs_sea_room() and not Terrain.is_empty()
	var approach := patrol_approach_size(u)
	# Show the resulting numbers while editing. Dim only the legs being
	# replaced so the cyan proposal remains distinct from the old course.
	var editing: bool = _preview_turn.get("unit") == u
	var edited := int(_preview_turn["index"]) if editing else -1
	var inserting := editing and bool(_preview_turn.get("insert", false))
	var original := Color(COL_ROUTE, 0.28)
	var leg := 0
	for wp in u.waypoints:
		leg += 1
		var wsp := world_to_screen(wp)
		var hit := Terrain.first_land_contact(prev_world, wp) if check_land else -1.0
		if editing and (leg - 1 == edited or (not inserting and leg - 2 == edited)):
			draw_line(prev, wsp, original, 1.0, true)
		elif hit >= 0.0:
			# The leg is legal to order but the coast is in the way; show where.
			var beach := world_to_screen(prev_world.lerp(wp, hit))
			draw_line(prev, beach, COL_ROUTE, 1.0, true)
			_draw_chart_dashes(beach, wsp, Color(COL_HOSTILE, 0.8), 1.0, 5.0)
			draw_line(beach - Vector2(4, 4), beach + Vector2(4, 4), COL_HOSTILE, 1.5, true)
			draw_line(beach - Vector2(4, -4), beach + Vector2(4, -4), COL_HOSTILE, 1.5, true)
		else:
			draw_line(prev, wsp, COL_ROUTE, 1.0, true)
		var moving := editing and not inserting and leg - 1 == edited
		if leg > approach and not moving:
			_draw_plus(wsp, 3.5, COL_ROUTE)
		if leg > approach and not moving and selected.size() == 1 and selected[0] == u and u.has_route() and (inserting or u.waypoints.size() > 1) and wsp.distance_to(prev) > 38.0:
			var waypoint_name := "W%d" % (leg - approach + int(inserting and leg - 1 >= edited))
			_queue_caption(wsp + Vector2(7.0, -7.0), waypoint_name, 11, COL_ROUTE, false, Vector2.INF, _corner_alts(waypoint_name, 11, 7.0))
		prev = wsp
		prev_world = wp
	if u.patrol_active and u.waypoints.size() - approach >= 3:
		var corner := world_to_screen(u.waypoints[approach])
		var closing := editing and (edited == u.waypoints.size() or (not inserting and edited in [approach, u.waypoints.size() - 1]))
		_draw_chart_dashes(prev, corner, original if closing else COL_ROUTE, 1.0, 5.0)
		_queue_patrol_caption(u, corner)
	if selected.size() == 1 and selected[0] == u and _drag_mode == DragMode.NONE and not overlay_covered:
		for at: Vector2 in _insertion_handles(u).values():
			_draw_insert_handle(self, at, false)


func _draw_insert_handle(on: CanvasItem, at: Vector2, hover: bool) -> void:
	var box := Rect2(at.round() - Vector2(6, 6), Vector2(13, 13))
	var ink := COL_SELECT if hover else COL_FRIENDLY
	on.draw_rect(box, Color("102338"))
	on.draw_rect(box, ink, false, 1.0)
	_draw_plus(at, 3.5, ink, 2.0 if hover else 1.0, false, on)


## The name a patrol circuit carries on the chart, or "" for an airframe flying its own side's air
## mission station: the mission's ring is titled already, and one name per airframe stacked on
## the circuit's corner only covered it.
func patrol_caption(u: Unit) -> String:
	if u.station_kind == "patrol" and u.station_mission_id >= 0 and simulation != null and simulation.air_mission_manager != null:
		var m := simulation.air_mission_manager.mission_by_id(u.station_mission_id)
		if m != null and m.active and m.faction == player_faction and m.kind != AirMission.Kind.STRIKE:
			return ""
	return u.station_label if u.station_kind == "patrol" and u.station_label != "" else "PATROL"


## The circuit's name beside its first corner, placed with the other captions.
func _queue_patrol_caption(u: Unit, first: Vector2) -> void:
	var text := patrol_caption(u)
	if text != "":
		_queue_caption(first + Vector2(8, -8), text, 11, COL_ROUTE, false, Vector2.INF, _corner_alts(text, 11, 8.0))


## A 2 px dot for trails and plot history: a filled square, which costs a fraction of an
## antialiased circle and reads the same at that size. A busy plot draws a thousand of them.
func _draw_dot(at: Vector2, col: Color) -> void:
	draw_rect(Rect2(at.round() - Vector2.ONE, Vector2(2.0, 2.0)), col)


## A small + mark: waypoints and place names.
func _draw_plus(c: Vector2, arm: float, col: Color, width := 1.0, shadow := false, canvas: CanvasItem = null) -> void:
	var on: CanvasItem = canvas if canvas != null else self
	var p := c.round() + Vector2(0.5, 0.5)
	if shadow:
		var s := Color(COL_READOUT_SHADOW, COL_READOUT_SHADOW.a * col.a)
		on.draw_line(p + Vector2(1.0 - arm, 1.0), p + Vector2(1.0 + arm, 1.0), s, width)
		on.draw_line(p + Vector2(1.0, 1.0 - arm), p + Vector2(1.0, 1.0 + arm), s, width)
	on.draw_line(p + Vector2(-arm, 0.0), p + Vector2(arm, 0.0), col, width)
	on.draw_line(p + Vector2(0.0, -arm), p + Vector2(0.0, arm), col, width)


## Fire and flooding aboard: a short orange and a short red tick left of the symbol. The rest of
## the damage picture is the data display's.
func _draw_casualty_ticks(u: Unit, sp: Vector2, extent: float) -> void:
	if not SubmarineComms.connected(u):
		return
	var x := sp.x - extent - 4.0
	if u.fire > 0.0:
		draw_line(Vector2(x, sp.y - 7.0), Vector2(x, sp.y - 1.0), COL_FIRE, 2.0)
		x -= 4.0
	if u.flooding > 0.0:
		draw_line(Vector2(x, sp.y - 7.0), Vector2(x, sp.y - 1.0), COL_HOSTILE, 2.0)


## Rounds reported inbound on one ship (its `entries` in the threat picture): a pulsing ring, a
## line back to the round and its time to go. The line is dashed, and the time marked "?", while who
## it is meant for is a guess or nobody sees the round any more. A bearing has its own line already.
func _draw_threat_marks(sp: Vector2, entries: Array) -> void:
	for entry: Dictionary in entries:
		var r: ThreatReport = entry["report"]
		if r.status == ThreatReport.Status.STALE:
			continue
		_threat_ring_points.append(sp)
		if not r.has_place():
			continue
		var wp := _report_mark(r)
		var sure: bool = entry["confidence"] == "probable" and r.active()
		if sure:
			draw_line(wp, sp, Color(COL_HOSTILE, 0.35), 1.0, true)
		else:
			_draw_chart_dashes(wp, sp, Color(COL_HOSTILE, 0.35), 1.0, 5.0)
		var time_to_go := ThreatText.short_arrival(r, entry["target"], SimClock.sim_time) + ("" if sure else "?")
		_queue_caption((wp + sp) * 0.5 + Vector2(4.0, -4.0), time_to_go, 11, COL_READOUT, false, Vector2.INF, _corner_alts(time_to_go, 11, 4.0))


## The hooked pair's relative motion (the hooked own unit and its target): where each will be at
## the closest point of approach, in thin white.
func _draw_relative_motion() -> void:
	if selected_track == null or selected.is_empty() or not identity_shown(selected_track.identity):
		return
	var ref := reference_unit()
	var solution := RelativeMotion.solution(ref, selected_track, SimClock.sim_time)
	if not solution.valid:
		return
	var own_end := world_to_screen(solution.own_position)
	var contact_end := world_to_screen(solution.contact_position)
	_draw_chart_dashes(world_to_screen(SubmarineComms.reported_position(ref)), own_end, Color(COL_ROUTE, 0.6), 1.0, 6.0)
	_draw_chart_dashes(world_to_screen(selected_track.position), contact_end, Color(COL_ROUTE, 0.6), 1.0, 6.0)
	draw_line(own_end, contact_end, Color(COL_ROUTE, 0.85), 1.0, true)
	for endpoint: Vector2 in [own_end, contact_end]:
		draw_arc(endpoint, 4.0, 0.0, TAU, 16, Color(COL_ROUTE, 0.85), 1.0, true)
	var middle := own_end.lerp(contact_end, 0.5)
	var cpa := "%sCPA %.1f nm / %s" % ["LAST REPORT · " if not SubmarineComms.connected(ref) else "", solution.distance_nm, Track._fmt_age(solution.time_s)]
	_queue_caption(middle + Vector2(4, -4), cpa, 11, COL_READOUT, false, Vector2.INF, _corner_alts(cpa, 11, 4.0))


## Rounds in flight: own ones always, an opposing one as it is reported (_draw_reported_rounds). Each
## is a small arrowhead (a dot for a torpedo) in its identity colour with a thin fading trail.
func _draw_weapons() -> void:
	if weapon_manager == null:
		return
	var ref := reference_unit()
	var labelled: Dictionary = {}
	var label_slots: Dictionary = {}
	var friendly_glyphs := PackedVector2Array()
	var trail_points := PackedVector2Array()
	var trail_colors := PackedColorArray()
	var visible_chart := Rect2(Vector2(-20, -20), size + Vector2(40, 40))
	var dense := weapon_manager.in_flight.size() > 200
	for w: Weapon in weapon_manager.in_flight:
		if w.phase == Weapon.Phase.DEAD:
			continue
		var own := w.faction == player_faction
		if not Debug.enabled and not WorldPresentation.own_round_shown(w, player_faction, ref, threat_manager):
			continue  # an undetected round is invisible, which is the whole problem
		var sp := world_to_screen(w.position)
		if not visible_chart.has_point(sp):
			continue
		var col := COL_FRIENDLY if own else COL_HOSTILE
		# Detailed guidance lines belong to the hooked engagement. Drawing one long dashed
		# solution for every round in a massed salvo obscures the fleet and dominates redraws.
		var hooked := selected.has(w.shooter)
		if own and w.is_interceptor():
			var against := threat_manager.report_chased(w) if threat_manager != null else null
			if against != null and against.has_place() and (hooked or selected.has(CommanderPicture.entry_for(_threats, against).get("target"))):
				draw_line(sp, _report_mark(against), Color(col, 0.3), 1.0, true)
		elif own and hooked and w.target_track != null and w.phase == Weapon.Phase.CRUISE:
			_draw_chart_dashes(sp, world_to_screen(w.aim_point), Color(col, 0.3), 1.0, 5.0)
		_append_trail(w.id, col, 64.0 if dense and not hooked else 4.0, trail_points, trail_colors)
		if own:
			friendly_glyphs.append_array(MapSymbols.ordnance_segments(sp, w.heading_deg, w.spec))
		else:
			draw_multiline(MapSymbols.ordnance_segments(sp, w.heading_deg, w.spec), COL_HOSTILE, 1.0, true)  # debug only
		if own and hooked and labelled.size() < 10:
			var label_key := "%d:%s" % [w.shooter.id if w.shooter != null else -1, w.spec.id]
			if not labelled.has(label_key):
				labelled[label_key] = true
				var cell := Vector2i(sp / 24.0)
				var slot := int(label_slots.get(cell, 0))
				label_slots[cell] = slot + 1
				_queue_caption(sp + Vector2(20, 25 + 13 * slot), w.spec.compact_name(), 10, WeaponPresentation.color(w.spec))
		if Debug.enabled:
			_draw_chart_dashes(sp, world_to_screen(w.aim_point), Color(col, 0.4), 1.0, 5.0)

	_draw_reported_rounds(ref, visible_chart, trail_points, trail_colors)
	if not trail_points.is_empty():
		draw_multiline_colors(trail_points, trail_colors, 1.0, true)
	if not friendly_glyphs.is_empty():
		draw_multiline(friendly_glyphs, COL_FRIENDLY, 1.0, true)


func _append_trail(key: Variant, col: Color, least_px_sq: float, points: PackedVector2Array, colors: PackedColorArray) -> void:
	if not _weapon_trails.has(key):
		return
	var arr: PackedVector2Array = _weapon_trails[key]
	var from := Vector2.INF
	for i in arr.size():
		var point := world_to_screen(arr[i])
		if from != Vector2.INF:
			if point.distance_squared_to(from) < least_px_sq and i < arr.size() - 1:
				continue
			points.append(from)
			points.append(point)
			colors.append(Color(col, 0.05 + 0.35 * float(i + 1) / float(arr.size())))
		from = point


## The other side's rounds, as reported: solid while held, faded and circled by the growing error
## while carried on unseen, dashed once stale. One held only on a bearing is a line from where the
## bearing was taken, with who took it.
func _draw_reported_rounds(ref: Unit, visible_chart: Rect2, trail_points: PackedVector2Array, trail_colors: PackedColorArray) -> void:
	var now := SimClock.sim_time
	var held := PackedVector2Array()
	for r: ThreatReport in WorldPresentation.reports_shown(threat_manager, ref):
		var sp := _report_mark(r)
		if not r.has_place():
			var from := world_to_screen(r.bearing_origin)
			_draw_chart_dashes(from, sp, Color(COL_HOSTILE, 0.6 if r.active() else 0.25), 1.0, 7.0)
			if visible_chart.has_point(sp):
				_queue_caption(sp + Vector2(6.0, 4.0), "%s BRG %s %s%s" % [ThreatText.short_label(r), Geo.format_bearing(r.bearing_deg), r.bearing_by, "" if r.active() else " %s AGO" % Track._fmt_age(r.age_s(now)).to_upper()], 10, COL_HOSTILE)
			continue
		if not visible_chart.has_point(sp):
			continue
		_append_trail("#%d" % r.number, COL_HOSTILE, 4.0, trail_points, trail_colors)
		var glyph := MapSymbols.threat_segments(sp, r)
		if r.active():
			held.append_array(glyph)
		else:
			draw_multiline(glyph, Color(COL_HOSTILE, 0.5 if r.status == ThreatReport.Status.COASTING else 0.25), 1.0, true)
			_queue_caption(sp + Vector2(9.0, 12.0), "%s %s" % [ThreatText.status_word(r).to_upper(), Track._fmt_age(r.age_s(now))], 10, COL_HOSTILE)
		var error_px := r.error_at(now) * ppn
		if error_px > 9.0:
			draw_arc(sp, error_px, 0.0, TAU, 32, Color(COL_HOSTILE, 0.35), 1.0, true)
	if not held.is_empty():
		draw_multiline(held, COL_HOSTILE, 1.0, true)


## The commander's plotting aids, under the plot so no symbol is hidden by one. Their labels are
## placed with every other caption.
func _draw_annotations() -> void:
	var col := COL_ANNOTATION
	var view := Rect2(Vector2.ZERO, size)
	for aid: Dictionary in annotations.items:
		var c := world_to_screen(aid.at)
		match str(aid.kind):
			ChartAnnotations.MARK:
				if not view.grow(8.0).has_point(c):
					continue
				var arm := 5.0
				draw_polyline(PackedVector2Array([c + Vector2(0, -arm), c + Vector2(arm, 0), c + Vector2(0, arm), c + Vector2(-arm, 0), c + Vector2(0, -arm)]), col, 1.5, true)
				draw_circle(c, 1.5, col)
			ChartAnnotations.CIRCLE:
				var r := float(aid.radius_nm) * ppn
				if r < 2.0 or not view.grow(r).has_point(c):
					continue
				_draw_dashed_circle(c, r, col, clampi(int(r * 0.3), 24, 180))
				_draw_plus(c, 4.0, col)
			ChartAnnotations.CORRIDOR:
				var e := world_to_screen(aid.to)
				if c.distance_to(e) < 1.0:
					continue
				var side := (e - c).normalized().orthogonal() * float(aid.width_nm) * 0.5 * ppn
				draw_polyline(PackedVector2Array([c + side, e + side, e - side, c - side, c + side]), col, 1.0, true)
				_draw_chart_dashes(c, e, Color(col, col.a * 0.6), 1.0, 6.0)
	if annotations.corridor_from.is_finite():
		var s := world_to_screen(annotations.corridor_from)
		if view.grow(8.0).has_point(s):
			_draw_plus(s, 6.0, col, 1.5)
	_queue_annotation_captions()


## Each aid's label, beside its mark, over its circle or at the middle of its corridor.
func _queue_annotation_captions() -> void:
	var col := COL_ANNOTATION
	var view := Rect2(Vector2.ZERO, size)
	for aid: Dictionary in annotations.items:
		var c := world_to_screen(aid.at)
		match str(aid.kind):
			ChartAnnotations.MARK:
				if view.has_point(c):
					_queue_caption(c + Vector2(8, -6), aid.label, 11, col, false, Vector2.INF, _corner_alts(aid.label, 11, 8.0))
			ChartAnnotations.CIRCLE:
				var r := float(aid.radius_nm) * ppn
				if r >= 2.0 and view.grow(r).has_point(c):
					var text := "%s  %s nm" % [aid.label, Geo.format_nm(float(aid.radius_nm))]
					# Over the circle; else under it, else beside its upper shoulders.
					var shoulder := r * 0.7071
					var half := _text_width(text, 11) * 0.5
					var alts := [Vector2(0.0, 2.0 * r + 10.0 + _readout_font().get_ascent(11)), Vector2(shoulder + half + 6.0, r - shoulder), Vector2(-shoulder - half - 6.0, r - shoulder)]
					_queue_caption(c + Vector2(0.0, -r - 5.0), text, 11, col, true, Vector2.INF, alts)
			ChartAnnotations.CORRIDOR:
				var middle := (c + world_to_screen(aid.to)) * 0.5
				if view.has_point(middle):
					var text := "%s  %s nm" % [aid.label, Geo.format_nm(float(aid.width_nm))]
					_queue_caption(middle + Vector2(6, -6), text, 11, col, false, Vector2.INF, _corner_alts(text, 11, 6.0))
	if annotations.corridor_from.is_finite():
		var s := world_to_screen(annotations.corridor_from)
		if view.has_point(s):
			_queue_caption(s + Vector2(8, -6), "CORRIDOR START", 10, col, false, Vector2.INF, _corner_alts("CORRIDOR START", 10, 8.0))


## B: the quick range circle, white, with its radius in nmi over its top.
func _draw_range_circle() -> void:
	if range_circle == RangeCircle.OFF:
		return
	if _range_track != null and (_range_track.is_bearing_only() or not identity_shown(_range_track.identity) or not _visible_tracks().has(_range_track)):
		return
	var c := world_to_screen(_range_centre())
	var nm := range_circle_nm()
	var r := nm * ppn
	if r < 2.0:
		return
	draw_arc(c, r, 0.0, TAU, _arc_segments(r), COL_ROUTE, 1.0, true)
	_queue_caption(c + Vector2(0.0, maxf(-r - 5.0, 16.0 - c.y)), ChartReadout.format_range_nmi(nm), READOUT_FONT_SIZE, COL_READOUT, true)


## Everything on the chart that moves between plot draws, on the marks layer (ChartMarks): the
## pulsing threat rings, the flashes, the red edge of a hit on one of ours and the radio line.
func draw_marks(ci: CanvasItem) -> void:
	var t0 := Time.get_ticks_usec()
	for sp in _threat_ring_points:
		MapSymbols.draw_threat_ring(ci, sp, COL_HOSTILE, _anim)
	_draw_effects(ci)
	if _hit_flash > 0.0:
		var a := 0.35 * (_hit_flash / 1.2)
		var clear := Color(1.0, 0.3, 0.25, 0.0)
		var edge := Color(1.0, 0.3, 0.25, a)
		var w := 90.0
		ci.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, w), Vector2(w, size.y - w), Vector2(0, size.y)]), PackedColorArray([edge, clear, clear, edge]))
		ci.draw_polygon(PackedVector2Array([Vector2(size.x, 0), Vector2(size.x, size.y), Vector2(size.x - w, size.y - w), Vector2(size.x - w, w)]), PackedColorArray([edge, edge, clear, clear]))
		ci.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x - w, w), Vector2(w, w)]), PackedColorArray([edge, edge, clear, clear]))
		ci.draw_polygon(PackedVector2Array([Vector2(0, size.y), Vector2(w, size.y - w), Vector2(size.x - w, size.y - w), Vector2(size.x, size.y)]), PackedColorArray([edge, clear, clear, edge]))
	if _drag_mode in [DragMode.BOX, DragMode.ZOOM] and _drag_moved:
		_box_preview.draw(ci, self, _drag_start, _mouse, _drag_mode == DragMode.ZOOM, _drag_additive)
	if not overlay_covered:
		if interaction_mode == InteractionMode.RULER:
			ruler.draw(ci, self)
		_draw_radio_line(ci)
	_marks_shown = marks_animating()
	Debug.time_add("chart/marks", Time.get_ticks_usec() - t0)


func _draw_effects(ci: CanvasItem) -> void:
	for i in range(_effects.size() - 1, -1, -1):
		var e: Dictionary = _effects[i]
		var age: float = _anim - float(e["t0"])
		if age > EFFECT_LIFE_S:
			continue
		var f := age / EFFECT_LIFE_S
		var sp := world_to_screen(e["pos"])
		var col: Color = e["color"]
		var kind: String = e["kind"]
		match kind:
			"hit", "destroyed":
				ci.draw_circle(sp, 4.0 + 26.0 * f, Color(col, 0.35 * (1.0 - f)))
				ci.draw_arc(sp, 6.0 + 40.0 * f, 0.0, TAU, 32, Color(col, 0.8 * (1.0 - f)), 2.0, true)
				if kind == "destroyed":
					ci.draw_arc(sp, 10.0 + 60.0 * f, 0.0, TAU, 32, Color(col, 0.5 * (1.0 - f)), 1.0, true)
			"intercept", "decoy":
				ci.draw_arc(sp, 3.0 + 22.0 * f, 0.0, TAU, 24, Color(col, 0.9 * (1.0 - f)), 1.5, true)
				for k in 6:
					var a := TAU * k / 6.0 + f
					ci.draw_line(sp + Vector2(cos(a), sin(a)) * (4.0 + 10.0 * f), sp + Vector2(cos(a), sin(a)) * (8.0 + 18.0 * f), Color(col, 0.7 * (1.0 - f)), 1.0)
			"launch":
				ci.draw_arc(sp, 4.0 + 14.0 * f, 0.0, TAU, 20, Color(col, 0.6 * (1.0 - f)), 1.0, true)
			"refused":
				var r := 16.0 - 8.0 * f
				var a := Color(col, 0.9 * (1.0 - f))
				ci.draw_arc(sp, r, 0.0, TAU, 24, a, 1.5, true)
				ci.draw_line(sp + Vector2(-r, -r) * 0.6, sp + Vector2(r, r) * 0.6, a, 1.5)
				ci.draw_line(sp + Vector2(-r, r) * 0.6, sp + Vector2(r, -r) * 0.6, a, 1.5)
			_:
				ci.draw_arc(sp, 3.0 + 14.0 * f, 0.0, TAU, 20, Color(col, 0.5 * (1.0 - f)), 1.0, true)


# --- Readouts and radio line --------------------------------------------------------------

static var _bold_font: Font

## The chart's text face: a bold cut of the theme's data sans, for the track numbers and readouts.
func _readout_font() -> Font:
	if _bold_font == null:
		_bold_font = UITheme.data_font()
	return _bold_font


## White bold text with a 1 px black drop shadow and no plate, the chart's only text style.
func _shadow_text(at: Vector2, text: String, font_size: int, col := COL_READOUT, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, ci: CanvasItem = null) -> void:
	var font := _readout_font()
	var on: CanvasItem = ci if ci != null else self
	on.draw_string(font, at + Vector2(1.0, 1.0), text, align, width, font_size, Color(COL_READOUT_SHADOW, COL_READOUT_SHADOW.a * col.a))
	on.draw_string(font, at, text, align, width, font_size, col)


func _draw_text_block(first_baseline: Vector2, lines: PackedStringArray, col := COL_READOUT) -> void:
	for i in lines.size():
		_shadow_text(first_baseline + Vector2(0.0, i * READOUT_LINE_H), lines[i], READOUT_FONT_SIZE, col)


## Readout text centred on a point of its baseline, whole-pixel aligned.
func _centred_text(baseline_centre: Vector2, text: String, font_size: int, col := COL_READOUT) -> void:
	var w := _readout_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	_shadow_text(Vector2(roundf(baseline_centre.x - w * 0.5), roundf(baseline_centre.y)), text, font_size, col)


## The world point the readout describes: the cursor over the chart, otherwise the chart's centre.
func _readout_point() -> Vector2:
	if _mouse_inside and Rect2(Vector2.ZERO, size).has_point(_mouse):
		return screen_to_world(_mouse)
	return screen_to_world(size * 0.5)


var _instrument_box := Rect2()


func _show_stamp() -> bool:
	return show_scale and not show_key and simulation != null and ChartInstruments.has_room(size)


func _draw_instruments() -> void:
	_place_instruments()
	if overlay_covered or size.x < 16.0 or size.y < 16.0:
		return
	var full := ChartInstruments.has_room(size)
	var nm := ChartReadout.scale_step_nm(ppn)
	if show_scale and full:
		ChartInstruments.rails(self, size, world_to_screen(Vector2.ZERO), nm * ppn)
	if _show_stamp():
		ChartInstruments.stamp(self, _readout_font(), simulation.scenario)


## Where the position and scale block will be drawn, for everything else that keeps clear of it.
func _place_instruments() -> void:
	_instrument_box = Rect2()
	if overlay_covered or not ChartInstruments.has_room(size) or (not show_scale and not show_latlon):
		return
	var nm := ChartReadout.scale_step_nm(ppn)
	# Reserve a stable label obstacle, including the depth line over land.
	var width := 172.0 if show_latlon else 80.0
	if show_scale:
		width = maxf(width, roundf(nm * ppn))
	if show_latlon and not _geo_map().has("anchor_lat"):
		var extent := center_nm.abs() + size * 0.5 / ppn
		width = maxf(width, _text_width(ChartReadout.format_offset(Vector2(-extent.x, extent.y)), READOUT_FONT_SIZE))
	var height := (32.0 if show_latlon else 0.0) + (28.0 if show_scale else 0.0)
	_instrument_box = Rect2(14.0, size.y - 24.0 - height, ceilf(width) + 20.0, height + 10.0)


func _draw_coordinates() -> void:
	if overlay_covered or size.x < 16.0 or size.y < 16.0 or (not show_scale and not show_latlon):
		return
	var t0 := Time.get_ticks_usec()
	var full := _instrument_box.has_area()
	var x := 24.0 if full else READOUT_MARGIN
	var baseline := size.y - (24.0 if full else READOUT_MARGIN + 2.0)
	if full:
		ChartInstruments.plate(_coordinates, _instrument_box)
	if show_scale:
		var nm := ChartReadout.scale_step_nm(ppn)
		_shadow_text(Vector2(x, baseline), ChartReadout.format_nmi(nm), READOUT_FONT_SIZE, ChartInstruments.INK, HORIZONTAL_ALIGNMENT_LEFT, -1, _coordinates)
		ChartInstruments.scale_bar(_coordinates, Vector2(x, baseline - 20), roundf(nm * ppn))
		baseline -= 28.0
	if show_latlon:
		var w := _readout_point()
		var depth := _depth_readout(w)
		if depth != "":
			_shadow_text(Vector2(x, baseline), depth, READOUT_FONT_SIZE, ChartInstruments.STEP_INK, HORIZONTAL_ALIGNMENT_LEFT, -1, _coordinates)
			baseline -= READOUT_LINE_H
		_shadow_text(Vector2(x, baseline), _position_text(w), READOUT_FONT_SIZE, COL_READOUT, HORIZONTAL_ALIGNMENT_LEFT, -1, _coordinates)
	Debug.time_add("chart/cursor", Time.get_ticks_usec() - t0)


## A world point as the readout gives it: latitude and longitude where the chart has an anchor.
func _position_text(w: Vector2) -> String:
	var m := _geo_map()
	if m.has("anchor_lat"):
		var ll := Geo.world_to_latlon(w, float(m["anchor_lat"]), float(m["anchor_lon"]))
		return ChartReadout.format_position(ll.x, ll.y)
	return ChartReadout.format_offset(w)


## Depth over water, height over land, from the chart's rasters. Inside the charted box the
## scenario's coastline says which is which; beyond it the raster's own coast does.
func _depth_readout(w: Vector2) -> String:
	var land := _chart_land_at(w)
	var depth := Bathymetry.depth_at(w)
	var height := ChartRelief.height_at(w) if land else -1.0
	if land and height < 0.0 and not Bathymetry.active:
		return ""
	return ChartReadout.depth_line(land, maxf(height, 0.0), depth)


## Bottom-centre: the newest radio lines, the latest at the bottom, each fading after its hold.
## Width kept clear at each side of the radio line, for the corner readouts.
const RADIO_SIDE_CLEAR_PX := 230.0
## The plate behind the radio rows: this much margin round the text, a deep sea blue wash.
const RADIO_PLATE_PAD := Vector2(10.0, 3.0)
const RADIO_LOCATE_W := 56.0
const RADIO_LOCATE_H := 20.0
## A chart in the lower pane has no room to clear both corners: the line takes what is left beside
## the position block, and each message this many rows. COMMS keeps the whole text.
const RADIO_COMPACT_W := 1000.0
const RADIO_COMPACT_ROWS := 2
const RADIO_COMPACT_LEFT := 190.0  # the bare position readout of a chart too small for its plate
const RADIO_ROWS := 4
## Light enough that a symbol under the band keeps more than half its contrast with the sea, dark
## enough that the shadowed rows still read over a busy plot.
const COL_RADIO_PLATE := Color(0.02, 0.05, 0.12, 0.45)


## Splits a signal into rows no wider than `width`, breaking between words.
static func wrap_radio_text(font: Font, text: String, font_size: int, width: float) -> PackedStringArray:
	var rows := PackedStringArray()
	var row := ""
	for word: String in text.split(" ", false):
		var trial := word if row == "" else row + " " + word
		if row != "" and font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
			rows.append(row)
			row = word
		else:
			row = trial
	if row != "":
		rows.append(row)
	return rows


## The first `limit` rows, the last ending in an ellipsis when there were more.
func _cut_radio_rows(rows: PackedStringArray, limit: int, width: float) -> PackedStringArray:
	if rows.size() <= limit:
		return rows
	var out := rows.slice(0, limit)
	var last := out[limit - 1]
	while last.length() > 0 and _text_width(last + "…", READOUT_FONT_SIZE) > width:
		last = last.left(-1)
	out[limit - 1] = last.strip_edges() + "…"
	return out


## The radio line as it will be drawn: {rows: [{text, baseline, color}], plate: Rect2}, the rows
## bottom-up, or {} with nothing on the air. The plate is the band the rows reserve: chart names
## and track numbers are placed clear of it and it is shaded behind the rows, so a message never
## reads through a place name, a symbol or a range ring.
func radio_layout() -> Dictionary:
	var lines := _radio.visible(_anim)
	if lines.is_empty():
		return {}
	var font := _readout_font()
	var column := 0.0
	if interaction_mode == InteractionMode.SELECT:
		for line: Dictionary in lines:
			if line.fix.is_finite():
				column = RADIO_LOCATE_W
				break
	var left := 0.0
	var right := size.x
	var usable := maxf(240.0, size.x - 2.0 * RADIO_SIDE_CLEAR_PX) - column
	var most := RADIO_ROWS
	if size.x < RADIO_COMPACT_W:
		left = _instrument_box.end.x + 8.0 if _instrument_box.has_area() else (RADIO_COMPACT_LEFT if show_scale or show_latlon else 8.0)
		right = size.x - 8.0
		usable = maxf(120.0, right - left - 2.0 * RADIO_PLATE_PAD.x - column)
		most = RADIO_COMPACT_ROWS
	# The orders card is read and clicked where it stands. Older messages give way to it.
	var ceiling := 4.0
	if tasking_notice.box.has_area():
		ceiling = tasking_notice.box.end.y + 6.0
	elif _show_stamp():
		ceiling = ChartInstruments.STAMP.end.y + 6.0
	if size.x < RADIO_COMPACT_W and _weapon_legend.has_area() and _weapon_legend.end.x > left:
		ceiling = maxf(ceiling, _weapon_legend.end.y + 6.0)
	var step := RADIO_LOCATE_H if column > 0.0 else READOUT_LINE_H
	var reports: Array[Dictionary] = []
	var baseline := size.y - RADIO_BOTTOM_PX - 3.0
	var bottom := baseline + font.get_descent(READOUT_FONT_SIZE)
	var widest := 0.0
	var strongest := 0.0
	var out: Array[Dictionary] = []
	for i in range(lines.size() - 1, -1, -1):
		var e: Dictionary = lines[i]
		var alpha := RadioLine.alpha_at(_anim - float(e["t0"]))
		strongest = maxf(strongest, alpha)
		var col := COL_RADIO_ALERT if e["severity"] == "alert" else (COL_RADIO_ADVICE if e["severity"] == RadioNet.ADVICE else COL_READOUT)
		# A long signal wraps inside the middle of the chart: it used to run off both edges and
		# over the position and scale readout in the corner.
		var rows := _cut_radio_rows(wrap_radio_text(font, e["text"], READOUT_FONT_SIZE, usable), most, usable)
		var head := baseline - step * (rows.size() - 1) - font.get_ascent(READOUT_FONT_SIZE) - RADIO_PLATE_PAD.y - 4.0
		if head < ceiling and not out.is_empty():
			break
		if column > 0.0 and e.fix.is_finite() and not rows.is_empty():
			# All wrapped rows belong to one report. Buttons share a
			# left edge, so a short call has the same target as a long one.
			var h := step * rows.size()
			var top_y := baseline + 5.0 - h
			reports.append({"box": Rect2(0.0, top_y, column, h), "fix": e.fix, "t0": e.t0, "stamp": e.stamp})
		for r in range(rows.size() - 1, -1, -1):
			widest = maxf(widest, _text_width(rows[r], READOUT_FONT_SIZE))
			out.append({"text": rows[r], "baseline": baseline, "color": Color(col, alpha * col.a), "tone": col, "t0": float(e["t0"])})
			baseline -= step
	var top := baseline + step - font.get_ascent(READOUT_FONT_SIZE)
	widest += column
	var plate := Rect2(roundf((left + right - widest) * 0.5 - RADIO_PLATE_PAD.x), roundf(top - RADIO_PLATE_PAD.y), roundf(widest + 2.0 * RADIO_PLATE_PAD.x), 0.0)
	plate.end.y = roundf(bottom + RADIO_PLATE_PAD.y)
	for report: Dictionary in reports:
		report.box.position.x = plate.position.x + 3.0
	return {"rows": out, "plate": plate, "alpha": strongest, "reports": reports, "column": column, "left": left, "right": right}


## Hit the last drawn report. Never let a new arrival change the click
## target before it is painted, or let a fully faded line keep the hit.
func _radio_at(at: Vector2) -> Dictionary:
	if overlay_covered or menu_open or interaction_mode != InteractionMode.SELECT or _radio_layout.is_empty():
		return {}
	if not _radio_layout.plate.has_point(at):
		return {}
	for report: Dictionary in _radio_layout.reports:
		if report.box.has_point(at) and RadioLine.alpha_at(_anim - report.t0) > 0.0:
			return report
	return {}


## Laid out with the plot (the band it keeps clear), drawn with the marks: a line fades by the
## frame, its rows only reflow when the plot next draws.
func _draw_radio_line(ci: CanvasItem) -> void:
	if _radio_layout.is_empty():
		return
	var strongest := 0.0
	var colours: Array[Color] = []
	for row: Dictionary in _radio_layout["rows"]:
		var tone: Color = row["tone"]
		var alpha := RadioLine.alpha_at(_anim - float(row["t0"]))
		strongest = maxf(strongest, alpha)
		colours.append(Color(tone, alpha * tone.a))
	if strongest <= 0.0:
		return
	ci.draw_rect(_radio_layout["plate"], Color(COL_RADIO_PLATE, COL_RADIO_PLATE.a * strongest))
	var rows: Array = _radio_layout["rows"]
	# When there are buttons, keep even the shortest reply beside
	# its button. Centre plain traffic across the chart as usual.
	var linked: bool = _radio_layout.column > 0.0
	var align := HORIZONTAL_ALIGNMENT_LEFT if linked else HORIZONTAL_ALIGNMENT_CENTER
	var x: float = _radio_layout.plate.position.x + RADIO_PLATE_PAD.x + RADIO_LOCATE_W if linked else _radio_layout.left
	for i in rows.size():
		_shadow_text(Vector2(x, rows[i]["baseline"]), rows[i]["text"], READOUT_FONT_SIZE, colours[i], align, _radio_layout.right - x, ci)
	for report: Dictionary in _radio_layout.reports:
		var alpha := RadioLine.alpha_at(_anim - report.t0)
		if alpha <= 0.0:
			continue
		var box: Rect2 = report.box
		var tab := box.grow(-1.0)
		ci.draw_rect(tab, Color(0.01, 0.12, 0.20, 0.90 * alpha))
		ci.draw_rect(tab, Color(COL_FRIENDLY, 0.54 * alpha), false)
		_shadow_text(Vector2(box.position.x, box.get_center().y + 4.0), "LOCATE", 11, Color(COL_FRIENDLY, alpha), HORIZONTAL_ALIGNMENT_CENTER, box.size.x, ci)


## A white circle round each platform whose message is on the radio line: it is transmitting.
## Only symbols the chart draws anyway: an own unit on the board, or a contact the plot holds.
func _draw_speaker_rings() -> void:
	var speakers := _radio.speakers(_anim)
	if speakers.is_empty():
		return
	var own := _own_units()
	var tracks := _plotted_tracks()
	for s in speakers:
		var at := Vector2.INF
		if s is Unit and (s as Unit).alive and own.has(s):
			at = world_to_screen(SubmarineComms.reported_position(s as Unit))
		elif s is Track and tracks.has(s):
			at = world_to_screen(symbol_position(s as Track))
		if at != Vector2.INF:
			draw_arc(at, SPEAKER_RING_PX, 0.0, TAU, 40, COL_READOUT, 1.5, true)


## The live air display uses only the player's mission and deck activity.
func air_board_lines(defer_cycles := false) -> Array[Dictionary]:
	return AirWatch.lines(unit_manager, simulation.air_mission_manager if simulation != null else null, player_faction, air_watch.flight_pause, defer_cycles)


## `air_board_lines` for a plot draw. Reading the board means a pass over every active unit in the
## battle, so a run of navigation redraws (a pan or a zoom, a redraw every frame) reuses it while
## the step, the roster and the orders are unchanged and it is younger than the idle refresh. An
## idle or step redraw reads it afresh, as before.
func _plot_air_board_lines() -> Array[Dictionary]:
	var pause := air_watch.flight_pause
	var key := [_fleet_builds, simulation, pause.armed() if pause != null else false, pause.aircraft if pause != null else null, pause.event if pause != null else ""]
	if key != _air_board_key or _anim - _air_board_read_at >= IDLE_REFRESH_S or _anim < _air_board_read_at:
		_air_board_key = key
		_air_board_read_at = _anim
		_air_board_lines = air_board_lines(true)
	return _air_board_lines


func _tasking_at(point: Vector2) -> bool:
	return not overlay_covered and not show_key and interaction_mode == InteractionMode.SELECT and tasking_notice.box.has_point(point)


func _air_board_at(point: Vector2) -> bool:
	return show_air_board and not overlay_covered and interaction_mode == InteractionMode.SELECT and air_watch.box.has_point(point)


func _draw_key() -> void:
	if not show_key:
		return
	var rect := _symbol_key_rect()
	var x := rect.position.x
	var y := rect.position.y
	var font := _readout_font()
	ChartInstruments.plate(self, rect.grow(4.0))
	_shadow_text(Vector2(x, y + 12), "SYMBOL KEY  (F2 hides)", 11)
	# Identity down, domain across: the frame is the whole symbol.
	var col_x: Array[float] = [x + 96.0, x + 150.0, x + 204.0]
	var cy := y + 34.0
	for i in 3:
		_centred_text(Vector2(col_x[i], cy), ["Air", "Surface", "Sub"][i], 11, Color(COL_READOUT, 0.8))
	var rows := [
		[COL_FRIENDLY, MapSymbols.Frame.FRIENDLY, "Own"],
		[COL_ALLIED, MapSymbols.Frame.ALLIED, "Allied"],
		[COL_HOSTILE, MapSymbols.Frame.HOSTILE, "Hostile"],
		[COL_UNKNOWN, MapSymbols.Frame.UNKNOWN, "Unknown"],
		[COL_NEUTRAL, MapSymbols.Frame.NEUTRAL, "Neutral"],
	]
	for row: Array in rows:
		cy += 22.0
		_shadow_text(Vector2(x, cy + 4.0), row[2], 11)
		for i in 3:
			MapSymbols.draw_ntds(self, Vector2(col_x[i], cy), row[0], row[1], ["air", "surface", "subsurface"][i])
	cy += 28.0
	var cx := x + 8.0
	MapSymbols.draw_key_entry(self, Vector2(cx, cy), COL_FRIENDLY, MapSymbols.Frame.FRIENDLY, "land", false, "Shore", font, COL_READOUT)
	MapSymbols.draw_key_entry(self, Vector2(cx + 74.0, cy), COL_FRIENDLY, MapSymbols.Frame.FRIENDLY, "air", true, "Helo", font, COL_READOUT)
	MapSymbols.draw_weapon(self, Vector2(cx + 142.0, cy), 45.0, COL_HOSTILE, false)
	_shadow_text(Vector2(cx + 156.0, cy + 4.0), "Missile", 11)
	MapSymbols.draw_weapon(self, Vector2(cx + 222.0, cy), 0.0, COL_HOSTILE, true)
	_shadow_text(Vector2(cx + 232.0, cy + 4.0), "Torpedo", 11)
	MapSymbols.draw_buoy(self, Vector2(cx + 300.0, cy), COL_FRIENDLY)
	_shadow_text(Vector2(cx + 308.0, cy + 4.0), "Buoy", 11)
	var lines := key_notes(KeyCommands.classic, symbol_mode_name())
	cy += 26.0
	for line in lines:
		_shadow_text(Vector2(x, cy), line, 11, Color(COL_READOUT, 0.9))
		cy += 15.0


## The notes under the symbol key, for the key layout in use.
static func key_notes(classic: bool, mode: String) -> PackedStringArray:
	return PackedStringArray([
		"Leader: 6 minutes of travel. Grey: destroyed",
		"Hook a stale track: dotted line leads back to its last fix",
		"Ellipse: position uncertainty. Dots: history (F5)",
		"Shift+V leaders, Shift+K track numbers, Shift+I tags",
		"Tab: next own platform. B: hooked aircraft return" if classic else "Tab: graphic symbols (now %s). B: range circle" % mode,
		"Right-click water: transit there. On a platform: menu",
		"E, then click a contact: engage. Ctrl-click: zoom in" if classic else "Ctrl/Cmd+right-click a contact: engage",
		"Double-click: recentre. Home: fit fleet. +/-: zoom",
	])


func _symbol_key_rect() -> Rect2:
	# Top-left, clear of the bottom-left readout. Fitted content keeps out of it while it shows.
	return Rect2(12.0, 12.0, 390.0, 322.0)


## Show the plotted symbol or editable leg under the pointer without changing the hook.
func _draw_cursor() -> void:
	if overlay_covered:
		return
	var t0 := Time.get_ticks_usec()
	if not _preview_lines.is_empty():
		_draw_card(_preview_lines, _preview_color)
	elif _mouse_inside and _drag_mode == DragMode.NONE and not menu_open and interaction_mode == InteractionMode.SELECT:
		_draw_hover_card()
	Debug.time_add("chart/cursor", Time.get_ticks_usec() - t0)


## A fresh drop may be hidden by its helicopter for the entire hover. The aircraft
## still owns the click and its card also describes the listener underneath.
func _friendly_hover_lines(u: Unit, at: Vector2) -> PackedStringArray:
	var lines := own_hover_lines(u, SimClock.sim_time)
	if u.is_aircraft() and aviation_manager != null and not aviation_manager.sonobuoys.is_empty():
		var buoy := buoy_hover_lines(at)
		if buoy.is_empty():
			buoy = buoy_hover_lines(world_to_screen(u.position))
		lines.append_array(buoy)
	return lines


func _draw_hover_card() -> void:
	if _tasking_at(_mouse):
		var notice := tasking_notice
		var rect := notice.dismiss if notice.dismiss.has_point(_mouse) else notice.locate if notice.locate.has_point(_mouse) else notice.box
		_cursor.draw_rect(rect, Color(ChartInstruments.AMBER, 0.15))
		return
	if _air_board_at(_mouse):
		_cursor.draw_rect(air_watch.target_at(_mouse), Color(COL_FRIENDLY, 0.15))
		return
	var report := _radio_at(_mouse)
	if not report.is_empty():
		_cursor.draw_rect(report.box, Color(COL_FRIENDLY, 0.18))
		return
	var sample := _hover_sample()
	var group := _group_at(_mouse, sample)
	if not group.is_empty():
		_draw_card(FleetOverview.hover_lines(group, FleetOverview.unit_set(selected)), COL_FRIENDLY)
		return
	var symbol := _symbol_at(_mouse, false, sample)
	if symbol is Unit:
		var own := _friendly_hover_lines(symbol, _mouse)
		_append_stack_hint(own)
		_draw_card(own)
		return
	var t := symbol as Track
	var wp := _waypoint_at(_mouse, sample)
	# A turn handle under a ship must not cover the ship or invite a
	# drag which would actually select it. Highlight only the winning hit.
	if t == null and wp.is_empty():
		var insert := _insert_at(_mouse)
		if not insert.is_empty() and station_handle_at(_mouse, sample).is_empty() and not _editable_leg(_mouse, sample).is_empty():
			_draw_insert_handle(_cursor, insert["center"], true)
			_draw_card(PackedStringArray([selected[0].callsign, "Drag + or click to insert a turn  ·  Esc cancels"]), COL_FRIENDLY)
			return
	if t == null and not wp.is_empty() and station_handle_at(_mouse, sample).is_empty():
		var wu: Unit = wp["unit"]
		var index := int(wp["index"])
		_draw_plus(world_to_screen(wu.waypoints[index]), 5.0, COL_ROUTE, 2.0, false, _cursor)
		var details := PackedStringArray([wu.callsign])
		var course := PackedVector2Array()
		if index > 0 and index == patrol_approach_size(wu):
			course = PackedVector2Array(wu.waypoints.slice(0, index + 1))
		details.append_array(_passage_lines(wu, index, wu.waypoints[index], course, true, true))
		details.append("Right-click for leg options" if _editable_leg(_mouse, sample).is_empty() else "Drag to move  ·  Right-click for leg options")
		_draw_card(details, COL_FRIENDLY)
		return
	var lines := PackedStringArray()
	if t == null:
		lines = buoy_hover_lines(_mouse)
		if lines.is_empty():
			lines = mine_hover_lines(_mouse)
		if not lines.is_empty():
			_draw_card(lines, COL_BUOY)
			return
		var lw := screen_to_world(_mouse)
		var l := Terrain.land_at(lw) if not Terrain.is_empty() else null
		if l == null:
			return
		lines.append(l.name if l.name != "" else "Land")
		lines.append("Masks radar, ESM and sonar")
		lines.append("Masking height %d m (game estimate)" % int(l.elevation_m))
		_draw_card(lines)
		return
	lines = track_hover_lines(t)
	_append_stack_hint(lines)
	_draw_card(lines)


## The hover card for a contact the plot holds.
func track_hover_lines(t: Track) -> PackedStringArray:
	var lines := PackedStringArray()
	lines.append("%s  %s" % [MapSymbols.track_number(t.id), t.description()])
	lines.append("%s · %s" % [t.identity, DataDisplay.plot_text(t, SimClock.sim_time)])
	lines.append("Source %s" % DataDisplay.source_readout(t))
	if t.has_kinematics and not t.is_bearing_only():
		lines.append("%sCSE %s  SPD %.0f kts  ·  damage %s" % ["LAST " if t.status != Track.Status.ACTIVE else "", Geo.format_bearing(t.course_deg), t.speed_kn, DataDisplay.damage_text(t)])
	elif t.mover() == "land":
		# A site ashore has no course or speed to estimate; "estimating" read as if it might move.
		lines.append("Fixed site  ·  damage %s" % DataDisplay.damage_text(t))
	else:
		lines.append("Kinematics estimating  ·  damage %s" % DataDisplay.damage_text(t))
	lines.append(BearingText.line(t, SimClock.sim_time) if t.is_bearing_only() else "+/-%.1f nm (sensor estimate)" % t.position_error_nm)
	var ref := reference_unit()
	if ref != null and not t.is_bearing_only() and SubmarineComms.connected(ref) and ref.radar_emitting() and Detection.is_jammed_toward(ref, t.position):
		lines.append("Radar jammed on this bearing")
	lines.append(contact_hint(default_contact_verb(t) if _has_controllable_selection() else ""))
	return lines


func _append_stack_hint(lines: PackedStringArray) -> void:
	var count := _symbols_at_click(_mouse, true, _hover_sample()).size()
	if count > 1:
		lines.append("%d symbols here  ·  Alt-click to choose" % count)


## The hover card's last line says what a right-click on this contact will do now.
static func contact_hint(verb: String) -> String:
	match verb:
		"attack":
			return "Click to inspect · Right-click to attack · Shift for menu"
		"investigate":
			return "Click to inspect · Right-click to investigate · Shift for menu"
	return "Click to inspect · Right-click for the contact menu"


## Hover text beside the cursor, flipped to stay on the chart.
func _draw_card(lines: PackedStringArray, accent := COL_READOUT) -> void:
	var font := _readout_font()
	var width := 0.0
	for l in lines:
		width = maxf(width, font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x)
	width = minf(ceilf(width), maxf(1.0, size.x - 16.0))
	var height := lines.size() * 15.0
	var pos := _mouse + Vector2(18.0, 16.0)
	if pos.x + width > size.x - 4.0:
		pos.x = _mouse.x - width - 12.0
	var bottom := size.y
	if _radio_layout.has("plate"):
		bottom = maxf(height + 16.0, (_radio_layout.plate as Rect2).position.y)
	if pos.y + height > bottom - 8.0:
		pos.y = _mouse.y - height - 10.0
	pos.x = clampf(pos.x, 8.0, maxf(8.0, size.x - width - 8.0))
	pos.y = clampf(pos.y, 8.0, maxf(8.0, bottom - height - 8.0))
	var card := Rect2(pos - Vector2(6.0, 4.0), Vector2(width + 12.0, height + 8.0))
	if not _turn_ends.is_empty():
		card = CourseEdit.card_rect(_mouse, card.size, Vector2(size.x, bottom), _turn_ends)
		pos = card.position + Vector2(6, 4)
	_cursor.draw_rect(card, Color(0.04, 0.07, 0.16, 0.96))
	_cursor.draw_rect(card, UITheme.COL_BORDER_LIGHT, false, 1.0)
	for i in lines.size():
		_shadow_text(pos + Vector2(0.0, 12.0 + i * 15.0), lines[i], 12, accent if i == 0 else COL_READOUT, HORIZONTAL_ALIGNMENT_LEFT, width, _cursor)

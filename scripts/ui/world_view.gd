class_name WorldView
extends Control
## The command screen's 3D pane: a battle camera rendered from the simulation's state into a
## SubViewport. It shows exactly what WorldPresentation allows, which is what a lookout could see
## and what the plot holds, and nothing else.
##
## The pane fills whatever rect its parent gives it (the bottom-centre slot, the big top slot when
## the screen is swapped, or the whole window). The camera mode stays in red at the top left;
## compact mouse controls and a subject caption keep every camera discoverable. It renders only while it is
## visible in the tree and not suspended behind a modal screen. Mouse input inside it never
## reaches anything underneath; the keyboard stays with Main.

signal camera_mode_changed(mode: int)
signal swap_requested
signal fullscreen_requested
## A right-click on the pane with a platform hooked: that platform's menu, at this viewport position.
signal platform_menu_requested(viewport_pos: Vector2)
## A right-click on a contact the plot holds: that contact's menu, as the chart gives it.
signal contact_menu_requested(track: Track, viewport_pos: Vector2)

const Rescue := preload("res://scripts/ui/world_rescue.gd")
const DeckCamera := preload("res://scripts/ui/world_deck_camera.gd")
const CAM_TETHER := WorldCamera.TETHER
const CAM_FLYBY := WorldCamera.FLYBY
const CAM_ACTION := WorldCamera.ACTION
const CAM_DETACHED := WorldCamera.DETACHED
const LABEL_COLOR := UITheme.CDS_CAMERA
const LABEL_SIZE := 14
const LABEL_PAD := Vector2(7.0, 5.0)
const MIN_CAMERA_HEIGHT_M := 2.5
## Sun shadows cost a second pass over every model. The always-on pane under the chart is too small
## for them to show; full screen, or swapped with the chart, they are worth it.
const SHADOW_MIN_WIDTH_PX := 900.0
const DEFAULT_START_TIME := "1990-03-21T11:00:00"
## The tether's pointer to the Action camera: how long the caption names an event out of frame,
## how far off an event in the frame still counts as out of it, and which events are worth it.
const HINT_S := 3.0
## An intercept this close to a ship of ours is filmed with the ship behind it.
const INTERCEPT_SHIP_NM := 1.1
const HINT_FRAME_M := 12000.0
const HINT_KINDS: Array[String] = ["hit", "destroyed", "intercept", "inbound", "launch"]
const HINT_SUFFIX := " · F12 to watch"
## A jump of the floating origin longer than this is the view moving, not its subject.
const SETTLE_JUMP_NM := 5.0
## Inbound rounds already offered are remembered by key; past this many, the ones not seen for
## INBOUND_FORGET_S of simulation time are forgotten.
const INBOUND_MEMORY := 64
const INBOUND_FORGET_S := 120.0
## What the caption calls each kind of event Action shows or the tether points to.
const EVENT_CAPTIONS := {
	"launch": "Weapon launch", "air_launch": "Aircraft launch", "recovery": "Aircraft recovery",
	"hit": "Weapon impact", "destroyed": "Target destroyed", "intercept": "Intercept",
	"inbound": "Inbound weapon", "miss": "Weapon missed", "lost": "Round lost",
}

var map: TacticalMap
var simulation: Simulation
## The camera: modes, orbit and zoom, remembered for the session.
var rig := WorldCamera.new()
## The font for the camera label; the screen shell may hand in its own data face.
var label_font: Font
## True while a modal screen covers the pane: nothing renders, nothing is processed (but for the
## one frame `prewarm` draws behind the pre-mission briefing).
var suspended := false
## True for the one frame `prewarm` draws while the pane is still hidden.
var _prewarming := false
var _large_observer := false
## Dev only: seconds added to the clock for the sun, to look at dusk or night on demand.
var sun_offset_s := 0.0

var quality := ObserverQuality.new()
var _container: SubViewportContainer
var _pause_frames := preload("res://scripts/ui/world_pause.gd").new()
var _viewport: SubViewport
var _scene: WorldScene
var _hud: Control
var _camera_controls: HBoxContainer
var _show_controls: Button
var _full_screen := false
var controls_hidden := false
var _camera_select: OptionButton
var _angles: ObserverAngles
var _dive_button: Button
var _board_button: Button
var _lift_button: Button
var _lift := Rescue.CloseUp.new()
var _posts: OptionButton
var _deck := DeckCamera.new()
var _dive_enabled := true
var _waterline: ColorRect
var _crossing: Tween
var watch: ObserverWatch
var _motion_label: Label
var _last_motion := ""
var _swap_button: Button
var _full_button: Button
var _subject_label: Label
var _rain: ColorRect
var _rain_material: ShaderMaterial
var _origin_nm := Vector2.ZERO
var _followed_aircraft: Unit
var _focus: Dictionary = {}
var _focus_key := ""
## What the hook held on the last frame, to tell a new hook from one that only lost something.
var _hook_units: Array[Unit] = []
var _hook_track: Track = null
var _hook_inspection: Track = null
var _dragging := false
var _last_drag := Vector2.ZERO
var _start_pan := 0.0
var _start_pitch := 0.0
var _entries: Array = []
## The simulation only moves on its ticks, so the entries (what may be drawn, and where) are rebuilt
## when it has ticked or the hook has changed, not every frame; in between the scene carries things
## on along their courses itself.
var _entries_time := -1.0
var _entries_reference: Unit = null
var _entries_weapon_revision := -1
var _entries_threat_revision := -1
var _entries_datalink := false
var _sun_unix := -INF
var _sun_origin := Vector2(INF, INF)
var _sun_anchor := Vector2(INF, INF)
var _default_unix := 0
var _frame_lookup: Callable
var _chart_generation := -1
## While Action follows an entity, the floating origin is where the entries last put it (its
## simulation position, as the hook's is), so it moves on ticks and not every frame.
var _action_anchor := Vector2.ZERO
var _action_anchor_key := ""
var _entries_action_serial := -1
## Where the entries were last culled around, to tell a jump of the view from its subject moving.
var _cull_centre := Vector2.INF
## Rounds of another side already offered as inbound: key -> simulation time last seen.
var _inbound_seen: Dictionary = {}
## The tether's caption for an event out of frame ({kind, at, key, extra, priority, text}), how
## long it has left, and a count of them for the caption's change check.
var _hint: Dictionary = {}
var _hint_left := 0.0
var _hint_serial := 0
## What the caption was last built from; it is rebuilt only when one of these changes.
var _caption_mode := -1
var _caption_serial := -1
var _caption_hint_serial := -1
var _caption_hinting := false
var _caption_focus_key := ""
var _caption_name := ""
var _caption_detail := ""


func _ready() -> void:
	name = "WorldView"
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	clip_contents = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_default_unix = Time.get_unix_time_from_datetime_string(DEFAULT_START_TIME)
	_rain = ColorRect.new()
	_rain.name = "Rain"
	_rain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rain_material = ShaderMaterial.new()
	_rain_material.shader = load("res://scripts/ui/world_rain.gdshader")
	_rain.material = _rain_material
	_rain.hide()
	add_child(_rain)
	_waterline = ColorRect.new()
	_waterline.name = "Waterline"
	_waterline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waterline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_waterline.hide()
	add_child(_waterline)
	_hud = Control.new()
	_hud.name = "Hud"
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.draw.connect(_draw_hud)
	add_child(_hud)
	_build_camera_controls()
	visibility_changed.connect(_sync_visibility)
	tree_exiting.connect(SoundFx.clear_observer)
	resized.connect(cancel_drag)
	resized.connect(_sync_visibility)
	_sync_visibility()


# --- Public API ----------------------------------------------------------------------------

## Tether, Fly-by, Action or Detached (CAM_* constants).
func set_camera_mode(next: int) -> void:
	var before := rig.mode
	rig.set_mode(next)
	if rig.mode != before:
		cancel_drag()
		if _angles != null:
			_angles.hide()
		_lift.choose(null)
		_leave_deck()
		# "F12 to watch": the event the tether was pointing to is the first thing Action shows.
		if rig.mode == CAM_ACTION and _hint_left > 0.0 and not _hint.is_empty():
			rig.notify(_hint["kind"], _hint["at"], _hint["key"], _hint["extra"])
		_hint_left = 0.0
		if _camera_select != null:
			_camera_select.select(rig.mode)
		camera_mode_changed.emit(rig.mode)
		if _hud != null:
			_hud.queue_redraw()


## Tether, Fly-by, Action, Detached, and round again.
func cycle_camera_mode() -> void:
	set_camera_mode((rig.mode + 1) % WorldCamera.MODE_NAMES.size())


func camera_mode() -> int:
	return rig.mode


func camera_mode_name() -> String:
	return rig.mode_name()


## Stops rendering while a modal screen covers the pane, and starts it again after.
func set_suspended(on: bool) -> void:
	suspended = on
	_sync_visibility()


## Turns the tether round the subject: `az_deg` from the bow, clockwise; pitch above the water;
## zoom as a multiple of the default range.
func set_orbit(az_deg: float, pitch_deg := NAN, zoom_factor := NAN, inspection := false) -> void:
	cancel_drag()
	rig.inspection_view = inspection
	rig.orbit_az = wrapf(az_deg, 0.0, 360.0)
	if not is_nan(pitch_deg):
		rig.orbit_pitch = clampf(pitch_deg, WorldCamera.MIN_PITCH, WorldCamera.MAX_PITCH)
	if not is_nan(zoom_factor):
		rig.zoom = clampf(zoom_factor, WorldCamera.MIN_ZOOM, WorldCamera.MAX_ZOOM)
	rig.cut()


## Watch an airframe through launch and recovery without giving it the chart hook.
func follow_aircraft(a: Unit) -> void:
	if a == null or simulation == null or a.faction != simulation.player_faction or not a.alive or not a.is_aircraft():
		return
	if not a.in_flight() and a.flight_state != Unit.FlightState.LAUNCHING:
		return
	cancel_drag()
	_leave_deck()
	_lift.choose(null)
	_followed_aircraft = a
	set_camera_mode(CAM_TETHER)
	rig.cut()


func capture_camera_view() -> Dictionary:
	var saved := rig.capture_view(_focus.get("key", ""))
	if not _dive_enabled:
		saved["surface_only"] = true
	if _deck.ship != null:
		saved["aboard"] = _deck.save()
	elif _lift.flight != null:
		saved["lift"] = _lift.save()
	if _dragging:
		# Snapshot what Escape would restore. Wheel zoom is independent.
		if saved.has("aboard"):
			saved.aboard.x = _start_pan
			saved.aboard.y = _start_pitch
		elif saved.has("lift"):
			saved.lift.pan = _start_pan
			saved.lift.pitch = _start_pitch
		else:
			saved.azimuth = _start_pan
			saved.pitch = _start_pitch
	if _followed_aircraft != null:
		saved["followed_aircraft"] = _followed_aircraft.id
	return saved


## Rebuild the focus from the restored player's picture. A lost subject gets the normal
## fallback framing; a saved eye is usable only for the subject the observer can still show.
func restore_camera_view(saved: Dictionary) -> void:
	cancel_drag()
	var mode: Variant = saved.get("mode")
	var azimuth: Variant = saved.get("azimuth")
	var pitch: Variant = saved.get("pitch")
	var zoom: Variant = saved.get("zoom")
	if not mode is int or mode < 0 or mode >= WorldCamera.MODE_NAMES.size():
		return
	if not azimuth is float or not pitch is float or not zoom is float:
		return
	if not is_finite(azimuth) or not is_finite(pitch) or not is_finite(zoom):
		return
	if _angles != null:
		_angles.clear_history()
	_followed_aircraft = null
	_dive_enabled = not is_same(saved.get("surface_only"), true)
	var follow_id: Variant = saved.get("followed_aircraft")
	if follow_id is int:
		for a: Unit in simulation.unit_manager.get_faction_units(simulation.player_faction):
			if a.id == follow_id:
				follow_aircraft(a)
				break
	set_camera_mode(mode)
	set_orbit(azimuth, pitch, zoom, is_same(saved.get("inspection_view"), true))
	rig.restore_lenses(saved)
	_focus = _pick_focus(true)
	rig.restore_station(saved, _focus.get("key", ""))
	_lift.choose(null)
	_leave_deck()
	if rig.mode == CAM_TETHER and saved.has("aboard"):
		_deck.restore(_focus.get("unit"), saved.aboard)
	elif rig.mode == CAM_TETHER and saved.has("lift"):
		_lift.restore(_focus.get("unit"), saved.lift)


## The hook changed: if that changes the subject, the next frame cuts to it instead of sweeping.
## When the subject is the one already shown (a contact hooked beside the ship, the same ship
## hooked again, a lost ship still being watched as it goes down) nothing happens, so a detached
## eye stays where it is and a fly-by keeps its station. The tether orbit and zoom are the
## player's and are always kept. Main calls it whenever the selection changes.
func refocus() -> void:
	_followed_aircraft = null
	if map == null or simulation == null:
		rig.cut()
		return
	if String(_pick_focus(_hooked_anew()).get("key", "")) != String(_focus.get("key", "")):
		cancel_drag()
		rig.cut()


## A simulation event at a chart position, beside the chart's own `add_effect`. `height_m`
## places an airburst; leave it negative for something at the surface. `target` is the unit a
## hit, miss or kill happened to; left out, it is taken to be the unit standing at `pos`, which is
## where Main reports those events. Only events the player could witness are drawn, and one known
## only from the plot is drawn where the plot has it; launches are drawn from the rounds
## themselves as they appear. Action may cut to a witnessed hit, kill or intercept anywhere on
## the plot: the view moves its origin there and draws what WorldPresentation allows around it.
## In the tether, one out of frame is named in the caption instead.
func add_effect(pos: Vector2, kind: String, own := false, height_m := -1.0, target: Unit = null) -> void:
	if _scene == null or not _live() or simulation == null:
		return
	if kind == "launch" or kind == "refused":
		return
	var um := simulation.unit_manager
	var tm := simulation.track_manager
	var own_units: Array = um.get_faction_units(simulation.player_faction) if um != null else []
	var tracks: Array = tm.get_tracks(simulation.player_faction) if tm != null else []
	var at := pos
	if not own:
		if target == null and kind in ["hit", "miss", "destroyed"]:
			target = _unit_at(pos)
		at = WorldPresentation.witness_point(pos, own_units, tracks, Detection.environment, target)
	if at == Vector2.INF:
		return
	var struck := {}
	if kind in ["hit", "miss", "destroyed"] and target != null:
		struck = WorldPresentation.struck_entry(target, at, simulation.player_faction, own_units, tracks, Detection.environment, tm != null and tm.neutral_factions.has(target.faction))
		if kind == "destroyed" and WorldScene.aloft(struck) and (rig.mode == CAM_ACTION or at.distance_to(_origin_nm) <= WorldPresentation.MAX_RANGE_NM):
			_scene.stage_loss(struck)
	var h := _scene.add_effect(at, kind, own, height_m, struck)
	if kind in WorldCamera.RESOLUTIONS:
		# `own` is Main's "it happened to one of ours" for a hit, miss or kill; for an intercept
		# it means our defence did it, which is no loss.
		var ours := own and kind != "intercept"
		# Drawn at a held plot, the event carries that plot's own uncertainty, never truth.
		var radius := 0.0
		if at != pos:
			for t: Track in tracks:
				if t.position == at:
					radius = maxf(WorldPresentation.WITNESS_PLOT_NM, t.position_error_nm * 1.5)
					break
		_witnessed(kind, Vector3(at.x, at.y, h), "", {"own": ours, "label": _event_label(ours, target), "radius": radius, "ride": _ride_key(kind, struck), "behind": _saved_ship(at, own_units) if kind == "intercept" and own else Vector2.INF})


## What the camera should stay with when an event happened to something flying, "" for an event that
## stays where it is.
static func _ride_key(kind: String, struck: Dictionary) -> String:
	if not WorldScene.aloft(struck):
		return ""
	return WorldScene.fall_key(struck) if kind == "destroyed" else String(struck["key"])


## The ship of ours close enough to an intercept to share a shot of it, or Vector2.INF.
static func _saved_ship(at: Vector2, own_units: Array) -> Vector2:
	var best := Vector2.INF
	for u: Unit in own_units:
		if u.is_engageable() and u.spec.domain == "surface" and u.position.distance_to(at) <= minf(INTERCEPT_SHIP_NM, best.distance_to(at)):
			best = u.position
	return best


## A witnessed event the cameras may want: Action queues it; the tether names it in the caption
## when it is out of frame. Other cameras ignore it.
func _witnessed(kind: String, at: Vector3, key: String, extra: Dictionary) -> void:
	if rig.mode == CAM_ACTION:
		rig.notify(kind, at, key, extra)
	elif rig.mode == CAM_TETHER:
		_offer_hint(kind, at, key, extra)


## What the caption may call what an event happened to: one of ours by its callsign, anything
## else only by the track the plot holds on it (associated, as the chart does, by its unit).
func _event_label(own: bool, target: Unit) -> String:
	if target == null:
		return ""
	if own or target.faction == simulation.player_faction:
		return target.callsign
	var tm := simulation.track_manager
	var t: Track = tm.find_track(simulation.player_faction, target) if tm != null else null
	if t == null or t.status == Track.Status.LOST:
		return ""
	var number := MapSymbols.track_number(t.id)
	return "Track " + (number if number != "" else t.id)


## The tether's pointer to the Action camera: an event worth a cut that the frame does not show
## is named for HINT_S seconds. A lesser event does not replace a greater one still showing.
func _offer_hint(kind: String, at: Vector3, key: String, extra: Dictionary) -> void:
	if not HINT_KINDS.has(kind) or (kind == "launch" and not bool(extra.get("pursue", false))):
		return
	var own := bool(extra.get("own", false))
	var priority := WorldCamera.event_priority(kind, own)
	if _hint_left > 0.0 and priority < int(_hint.get("priority", -1)):
		return
	if _in_frame(at):
		return
	_hint = {"kind": kind, "at": at, "key": key, "extra": extra, "priority": priority, "text": event_caption(kind, own, String(extra.get("label", ""))) + HINT_SUFFIX}
	_hint_left = HINT_S
	_hint_serial += 1


## True when a chart point (nm, nm, metres up) is inside the camera's frame and near enough to
## be made out there.
func _in_frame(at: Vector3) -> bool:
	var cam := _scene.camera
	if cam == null or not cam.is_inside_tree():
		return false
	var p := WorldPresentation.to_world(Vector2(at.x, at.y), _origin_nm, at.z)
	if p.distance_to(cam.global_position) > HINT_FRAME_M:
		return false
	return cam.is_position_in_frustum(p)


## The caption for an event: what happened, and to what.
static func event_caption(kind: String, own: bool, label: String) -> String:
	var text: String = "Unit lost" if kind == "destroyed" and own else String(EVENT_CAPTIONS.get(kind, "Action"))
	return text + " · " + label if label != "" else text


## The unit an event at `pos` happened to, when the caller gave only the place: a unit standing
## exactly there, dead or alive, but not an airframe parked on a deck.
func _unit_at(pos: Vector2) -> Unit:
	var um := simulation.unit_manager
	if um == null:
		return null
	for u: Unit in um.units:
		if u.alive and not u.is_engageable():
			continue
		if u.position.is_equal_approx(pos):
			return u
	return null


## A new scenario: forget wakes, smoke, sinking hulls and the camera's memory of the last one.
func reset_presentation() -> void:
	cancel_drag()
	set_controls_hidden(false)
	if _angles != null:
		_angles.clear_history()
	_pause_frames.clear()
	SoundFx.clear_observer()
	_followed_aircraft = null
	if _scene != null:
		_scene.reset()
	_focus = {}
	_focus_key = ""
	_entries = []
	_lift.choose(null)
	_leave_deck()
	_dive_enabled = true
	if _waterline != null:
		_waterline.hide()
	_entries_time = -1.0
	_entries_reference = null
	_entries_weapon_revision = -1
	_entries_threat_revision = -1
	_sun_unix = -INF
	_hook_units.clear()
	_hook_track = null
	_hook_inspection = null
	_chart_generation = -1
	_action_anchor_key = ""
	_entries_action_serial = -1
	_cull_centre = Vector2.INF
	_inbound_seen.clear()
	_hint = {}
	_hint_left = 0.0
	_caption_serial = -1
	rig.reset()


# --- Visibility ----------------------------------------------------------------------------

func _live() -> bool:
	return is_visible_in_tree() and not suspended and size.x >= 2.0 and size.y >= 2.0


## Draws the opening picture once while the pane is still behind the pre-mission briefing, so
## its models are instanced and the renderer has compiled their finishes and the sea's and sky's
## shaders before command is taken. Left to the first frame of play, all of that lands at once
## (over half a second on a software renderer). The pane goes back to sleep once it is drawn.
func prewarm() -> void:
	# A headless run draws nothing, so it has nothing to compile.
	if DisplayServer.get_name() == "headless":
		return
	if _live() or _prewarming or map == null or simulation == null or not is_visible_in_tree() or size.x < 2.0 or size.y < 2.0:
		return
	if _viewport == null:
		_build_observer()
	_prewarming = true
	_scene.set_running(true)
	_apply_quality(true)
	_process(0.0)
	RenderingServer.frame_post_draw.connect(_end_prewarm, CONNECT_ONE_SHOT)


func _end_prewarm() -> void:
	_prewarming = false
	_sync_visibility()


## Allocate the terrain, sky and render targets when the pane is first shown. The operations
## desk keeps the camera controls available without constructing the 3D world; the pre-mission
## briefing has it built once behind the orders (see `prewarm`).
func _build_observer() -> void:
	_container = SubViewportContainer.new()
	_container.name = "ViewportContainer"
	_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_container.stretch = true
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_container)
	move_child(_container, 0)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.gui_disable_input = true
	_container.add_child(_viewport)
	_scene = WorldScene.new()
	_viewport.add_child(_scene)
	_scene.build()
	_frame_lookup = _scene.shot_frame


func set_quality(mode: String, persist := true) -> void:
	quality.choose(mode)
	if persist:
		UserSettings.set_value("display", "observer_quality", quality.mode)
	if _viewport != null:
		_apply_quality(_live())


func _apply_quality(live: bool) -> void:
	# The standard wide lower pane can shrink too. Keep at least 320 by 120
	# pixels for aircraft. HUD, rain and menus remain at canvas resolution.
	_container.stretch_shrink = 2 if quality.reduced and size.x >= 640.0 and size.y >= 240.0 else 1
	_scene.land.set_reduced(quality.reduced)
	_viewport.msaa_3d = Viewport.MSAA_4X if quality.level == ObserverQuality.Level.FULL else Viewport.MSAA_DISABLED
	_scene.subject_detail = live and not quality.reduced
	_scene.set_shadows(live and not quality.reduced and size.x >= SHADOW_MIN_WIDTH_PX)


func _sync_visibility() -> void:
	_pause_frames.clear()
	var live := _live()
	if live and _viewport == null:
		_build_observer()
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_DISABLED
	set_process(live)
	if _scene != null:
		_scene.set_running(live)
		quality.clear_sample()
		_apply_quality(live)
	if not live:
		if _angles != null:
			_angles.hide()
		cancel_drag()
		SoundFx.clear_observer()
	if _hud != null:
		_hud.queue_redraw()
	if _swap_button != null:
		_swap_button.visible = size.x >= 350.0


# --- Per frame -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	if map == null or simulation == null or not (_live() or _prewarming):
		SoundFx.clear_observer()
		return
	var t0 := Time.get_ticks_usec()
	if not _prewarming and quality.sample(delta, SimClock.paused):
		_apply_quality(true)
	var player := simulation.player_faction
	var um := simulation.unit_manager
	var hooked_anew := _hooked_anew()
	var focus := _pick_focus(hooked_anew)
	if _hook_units != map.selected:
		_hook_units = map.selected.duplicate()
	_hook_track = map.selected_track
	_hook_inspection = map.inspection_track()
	# The subject keeps its key when a live boat becomes a last report, even
	# if the player changed the reporting rules while time was paused.
	var focus_changed: bool = String(focus.get("key", "")) != String(_focus.get("key", "")) or focus.get("unit") != _focus.get("unit")
	if focus_changed:
		cancel_drag()
		rig.cut()
	_focus = focus
	# Action decides what it shows before the origin is placed: the origin goes with the shot,
	# so a round 90 nm off, or a hit 120 nm off, has its own sea, land and neighbours round it.
	# A stopped clock holds the shot, as it holds the smoke and fire in it.
	rig.advance(0.0 if SimClock.paused else delta)
	var subject_key := rig.action_subject_key()
	var action_serial := rig.action_serial()
	_origin_nm = _view_origin(subject_key)
	if _hint_left > 0.0:
		_hint_left -= delta
	_scene.sim_now = SimClock.sim_time
	_scene.paused = SimClock.paused
	_scene.time_rate = SimClock.multiplier()
	if _chart_generation != Terrain.generation:
		_chart_generation = Terrain.generation
		_scene.set_chart(_charted_rect())
	_scene.lead_s = 0.0 if SimClock.paused else clampf(SimClock._accum, 0.0, SimClock.TICK_DT)
	var aviation := simulation.aviation_manager
	_scene.flight_cycle_s = aviation._accum if aviation != null else 0.0
	var env := Detection.environment
	_scene.set_weather(Detection.sea_state, WorldPresentation.visibility_nm(env), env)
	var reference := map.reference_unit()
	var weapon_revision := simulation.weapon_manager.revision if simulation.weapon_manager != null else -1
	var threat_revision := simulation.threat_manager.revision if simulation.threat_manager != null else -1
	var datalink := reference != null and reference.datalink_connected()
	if SimClock.sim_time != _entries_time or reference != _entries_reference or weapon_revision != _entries_weapon_revision or threat_revision != _entries_threat_revision or datalink != _entries_datalink or focus_changed or hooked_anew or action_serial != _entries_action_serial or Debug.enabled:
		var t_entries := Time.get_ticks_usec()
		_pause_frames.clear()
		_entries_time = SimClock.sim_time
		_entries_reference = reference
		_entries_weapon_revision = weapon_revision
		_entries_threat_revision = threat_revision
		_entries_datalink = datalink
		_entries_action_serial = action_serial
		var tm := simulation.track_manager
		var neutrals := tm.neutral_factions if tm != null else PackedStringArray()
		var rounds := WorldPresentation.weapon_entries(simulation.weapon_manager, simulation.threat_manager, player, reference)
		_offer_inbound(rounds)
		var others: Array = rounds
		others.append_array(WorldPresentation.buoy_entries(simulation.aviation_manager, player, SimClock.sim_time))
		# The origin goes with what Action follows, so that is found first and everything else
		# is then built only round where the view will actually be.
		if subject_key != "":
			var subject: Array = others
			if subject_key.begins_with("u:") or subject_key.begins_with("t:"):
				subject = WorldPresentation.unit_entries(um, tm, player, env, neutrals, _origin_nm, -1.0, 0, PackedStringArray([subject_key]))
			_anchor_on(subject, subject_key)
		var keep := PackedStringArray([String(_focus.get("key", "")), _focus_key, subject_key])
		var entries: Array = WorldPresentation.unit_entries(um, tm, player, env, neutrals, _origin_nm, WorldPresentation.MAX_RANGE_NM, WorldPresentation.MAX_ENTITIES, keep)
		entries.append_array(others)
		# A subject going down keeps the camera until it has gone, or until something new is hooked.
		if hooked_anew or not _scene.is_dying(_focus_key):
			_focus_key = WorldPresentation.resolve_focus_key(entries, _focus)
		if _cull_centre != Vector2.INF and _cull_centre.distance_to(_origin_nm) > SETTLE_JUMP_NM:
			_scene.settle()
		_cull_centre = _origin_nm
		_entries = WorldPresentation.cull(entries, _origin_nm, _focus_key, WorldPresentation.MAX_RANGE_NM, WorldPresentation.MAX_ENTITIES, subject_key)
		Debug.time_add("world/entries", Time.get_ticks_usec() - t_entries)
	_scene.origin_nm = _origin_nm
	var chart: Dictionary = simulation.scenario.get("map", {})
	var unix := float(SimClock.start_unix_time if SimClock.start_unix_time > 0 else _default_unix) + SimClock.sim_time + sun_offset_s
	_update_sun(unix, chart)
	var under := _scene.dive.key != ""
	_scene.allow_dive = _dive_enabled and rig.mode == CAM_TETHER
	var t_scene := Time.get_ticks_usec()
	_scene.update(delta, _entries, subject_key if subject_key != "" else _focus_key)
	Debug.time_add("world/scene", Time.get_ticks_usec() - t_scene)
	# The surface and underwater orbits have different home ranges.
	if under != (_scene.dive.key != ""):
		rig.cut()
	# Ease across the waterline on the same boat. A different subject or a
	# lost report must immediately show the new picture, including on pause.
	if focus_changed or rig.mode != CAM_TETHER:
		_waterline.hide()
	elif under != (_scene.dive.key != "") and _focus.get("unit") != null:
		if _crossing != null:
			_crossing.kill()
		_waterline.color = Color(0.08, 0.32, 0.39, 0.68)
		_waterline.show()
		_crossing = create_tween()
		_crossing.tween_property(_waterline, "color:a", 0.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_crossing.tween_callback(_waterline.hide)
	for e: Dictionary in _scene.take_events():
		_witnessed(e["kind"], e["at"], e.get("key", ""), e)
	var t_camera := Time.get_ticks_usec()
	_update_camera(delta)
	_update_subject_label()
	Debug.time_add("world/camera", Time.get_ticks_usec() - t_camera)
	_rain.visible = _scene.dive.key == "" and _scene.rain_intensity > 0.0 and _scene.camera.position.y < _scene.cloud_base_m
	if _rain.visible:
		_rain_material.set_shader_parameter("weather_time", _scene.weather_time)
		_rain_material.set_shader_parameter("intensity", _scene.rain_intensity)
		_rain_material.set_shader_parameter("crosswind", _scene.effects.wind.dot(_scene.camera.global_basis.x))
		_rain_material.set_shader_parameter("daylight", _scene.daylight)
		_rain_material.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))
	_pause_frames.update(_viewport, _scene)
	Debug.time_add("world", Time.get_ticks_usec() - t0)


## The floating origin for this frame: what Action shows when it shows something (the entity it
## follows, at its simulation position, or the place it watches), else the hooked subject.
func _view_origin(subject_key: String) -> Vector2:
	if rig.mode == CAM_ACTION:
		var a := rig.action()
		if not a.is_empty():
			if subject_key != "" and subject_key == _action_anchor_key:
				return _action_anchor
			var at: Vector3 = a["at"]
			return Vector2(at.x, at.y)
	return _focus.get("position", _origin_nm)


## Puts the origin on the entity Action follows, as these entries have it. A round that has gone
## leaves the origin where Action last saw it.
func _anchor_on(entries: Array, key: String) -> void:
	for e: Dictionary in entries:
		if e["key"] == key:
			_action_anchor = e["position"]
			_action_anchor_key = key
			_origin_nm = _action_anchor
			return
	_action_anchor_key = ""


## Rounds of another side the reference unit's picture holds (the only ones in `rounds`) are
## offered once each, as they first appear, as low-priority events. Interceptors and gunfire are
## not; nor is anything this picture does not hold.
func _offer_inbound(rounds: Array) -> void:
	for e: Dictionary in rounds:
		if e["own"] or e["gun"] or e["interceptor"]:
			continue
		var key: String = e["key"]
		var seen := _inbound_seen.has(key)
		_inbound_seen[key] = SimClock.sim_time
		if seen:
			continue
		var p: Vector2 = e["position"]
		_witnessed("inbound", Vector3(p.x, p.y, float(e["height_m"])), key, {})
	if _inbound_seen.size() > INBOUND_MEMORY:
		for key: String in _inbound_seen.keys():
			if SimClock.sim_time - float(_inbound_seen[key]) > INBOUND_FORGET_S:
				_inbound_seen.erase(key)


## The sun and observer position move on simulation ticks. A paused pane only needs another
## solar calculation when its focus, chart anchor, or the developer's time offset changes.
func _update_sun(unix: float, chart: Dictionary) -> void:
	var anchor := Vector2(float(chart.get("anchor_lat", 60.0)), float(chart.get("anchor_lon", 0.0)))
	if unix == _sun_unix and _origin_nm == _sun_origin and anchor == _sun_anchor and not _scene.sunlight_needs_update():
		return
	_sun_unix = unix
	_sun_origin = _origin_nm
	_sun_anchor = anchor
	var latlon := WorldPresentation.latlon_of(_origin_nm, chart)
	var sun := WorldPresentation.sun_angles(unix, latlon.x, latlon.y)
	var frame := LunarSky.equator(unix, latlon.x, latlon.y)
	_scene.set_time_of_day(WorldPresentation.sun_direction_from_angles(sun), sun.x,
		LunarSky.direction(unix, frame), frame)


## Keep a sinking ship in view until it goes under or the player
## chooses another subject. Most shots only need one ship or report.
func _pick_focus(hooked_anew: bool) -> Dictionary:
	if _followed_aircraft != null:
		var a := _followed_aircraft
		if a.alive and not a.departed and a.faction == simulation.player_faction and (a.in_flight() or a.flight_state == Unit.FlightState.LAUNCHING):
			return WorldPresentation.choose_focus([_followed_aircraft], null, [])
		_followed_aircraft = null
	var inspected := map.inspection_track()
	var focus := WorldPresentation.choose_focus([] if inspected != null else map.selected, inspected if inspected != null else map.selected_track, [])
	var lost: Unit = _focus.get("unit")
	if not hooked_anew and lost != null and not lost.alive and not lost.departed and String(focus.get("key", "")) != String(_focus.get("key", "")) and _scene.has_record(_focus_key):
		return _focus
	# Only a wide shot of the force needs the whole fleet and air wing.
	if focus.is_empty() and simulation.unit_manager != null:
		return WorldPresentation.force_focus(simulation.unit_manager.get_faction_units(simulation.player_faction))
	return focus


## True when the hook holds a unit or a contact it did not hold on the last frame: the player has
## hooked something. A hook that only lost something (a ship sunk and pruned from it, a contact
## dropped) is not a new one.
func _hooked_anew() -> bool:
	if map.inspection_track() != _hook_inspection:
		return true
	if map.selected_track != null and map.selected_track != _hook_track:
		return true
	if map.selected == _hook_units:
		return false
	# Reordering, or losing a member, is different from adding a new one.
	var previous := FleetOverview.unit_set(_hook_units)
	for u: Unit in map.selected:
		if not previous.has(u):
			return true
	return false


func _leave_deck() -> void:
	if _deck.ship != null:
		cancel_drag()
		_deck.choose(null)
		rig.cut()
		if _hud != null:
			_hud.queue_redraw()


func _toggle_deck() -> void:
	cancel_drag()
	if _deck.ship != null:
		_leave_deck()
	elif rig.mode == CAM_TETHER:
		var record: Dictionary = _scene._records.get(_focus_key, {})
		_deck.choose(DeckCamera.available(record, _focus))
		_posts.select(0)
	_hud.queue_redraw()


func _set_post(index: int) -> void:
	cancel_drag()
	_deck.choose(_deck.ship, index)
	_hud.queue_redraw()


func _deck_controls(tether: bool, shot: Dictionary) -> void:
	var record: Dictionary = _scene._records.get(_focus_key, {})
	var ship := DeckCamera.available(record, _focus) if tether else null
	if _deck.ship != ship or shot.is_empty():
		_leave_deck()
	var aboard := _deck.ship != null
	_board_button.visible = ship != null and (size.x >= 390.0 or aboard)
	var shore := ship != null and ship.spec.domain == "land"
	var title := "Orbit" if aboard else ("At base" if shore else "On deck")
	if _board_button.text != title or _posts.visible != aboard or (aboard and _posts.get_item_text(0) != _deck.names()[0]):
		_board_button.text = title
		_board_button.tooltip_text = "Watch the flight line from the airfield" if shore else "Watch from the bridge, deck or stern"
		if aboard:
			_board_button.tooltip_text = "Return to the previous orbit"
			var names := _deck.names()
			_posts.clear()
			for station: String in names:
				_posts.add_item(station)
		_posts.visible = aboard
		_camera_select.visible = not aboard
	if aboard:
		var deck := _scene._flight_deck
		if _deck.post == DeckCamera.AIRCRAFT and deck.ship != ship:
			_deck.choose(ship)
		if _posts.selected != _deck.post:
			_posts.select(_deck.post)
		if _deck.post == DeckCamera.AIRCRAFT:
			var flight := DeckCamera.Flight.subject(deck, _scene._records)
			_deck.bearing = DeckCamera.Flight.place(shot, deck, flight, _deck.pan, _deck.lens, rig.viewport_aspect)
			var empty := "Apron clear" if shore else "Deck clear"
			_motion_label.text = empty if flight.is_empty() else "%s  ·  %s" % [flight.phase, flight.unit.callsign]
			_motion_label.visible = true
		else:
			_deck.place(shot, record.root, record.bounds)
		_hud.queue_redraw()


func _toggle_lift() -> void:
	cancel_drag()
	if _lift.flight == null and rig.mode == CAM_TETHER:
		_lift.choose(_scene.rescue.aircraft)
	else:
		_lift.choose(null)
		rig.cut()
	_hud.queue_redraw()


func _lift_controls(subject: Dictionary, shot: Dictionary, tether: bool) -> void:
	var crew := _scene.rescue
	var available: bool = tether and crew.aircraft != null and crew.aircraft == _focus.get("unit") and subject.has("pickup") and not shot.is_empty()
	if _lift.flight != null and (not available or crew.aircraft != _lift.flight):
		_toggle_lift()
	var close := _lift.flight != null
	_lift_button.visible = available and (size.x >= 390.0 or close)
	if not available:
		return
	_lift_button.text = "Orbit" if close else "Hoist"
	_lift_button.tooltip_text = "Return to the aircraft" if close else "Follow the rescue basket"
	var counter := "Lift %d of %d" % [crew.index, crew.aircraft.rescue_party]
	if close:
		_lift.place(shot, crew.basket.position, subject.pickup.spot, rig.viewport_aspect)
		_motion_label.text = "%s  ·  %s" % [counter, crew.aircraft.rescue_ship.callsign]
	else:
		_motion_label.text += "  ·  " + counter


func _update_camera(delta: float) -> void:
	rig.viewport_aspect = size.x / maxf(size.y, 1.0)
	var subject := _scene.focus_frame(_focus_key, rig.inspection_view and rig.mode == CAM_TETHER)
	if subject.is_empty() and not _focus.is_empty():
		subject = _point_frame(_focus)
	var tether := rig.mode == CAM_TETHER
	if tether and _followed_aircraft != null:
		subject = _scene.follow_frame(_focus_key, _followed_aircraft, subject)
	var boat: bool = tether and subject.get("domain") == "subsurface" and subject.get("live", false) == true
	_dive_button.visible = boat and size.x >= 380.0
	if boat:
		_dive_button.text = "Surface" if _dive_enabled else "Dive"
		_dive_button.disabled = _scene.dive.key == "" and _dive_enabled
		_dive_button.tooltip_text = "Submerge the camera with this boat" if not _dive_enabled else "Watch from above the surface"
	_motion_label.text = str(subject.get("detail", "")) if tether else ""
	_motion_label.visible = not _motion_label.text.is_empty()
	var shot := rig.frame_shot(delta, _origin_nm, subject, _frame_lookup)
	_deck_controls(tether, shot)
	_lift_controls(subject, shot, tether)
	_angles.set_subject(subject.has("hull_outline"), subject.get("domain") == "land")
	_angles.visible = tether and not shot.is_empty() and _deck.ship == null and _lift.flight == null and size.x >= 510.0
	if _last_motion != _motion_label.text:
		_last_motion = _motion_label.text
		_fit_readouts()
	# The normal two-metre cut removes nearby stanchions and the
	# bottom of a trawler's gantry when the eye is on the deck.
	if _scene.dive.key.is_empty():
		var near := 0.35 if _deck.ship != null else WorldScene.CAMERA_NEAR_M
		if not is_equal_approx(_scene.camera.near, near):
			_scene.camera.near = near
	if shot.is_empty():
		SoundFx.clear_observer()
		return
	var cam := _scene.camera
	cam.fov = shot["fov"]
	if _scene.dive.key != "":
		WorldScene.DiveObserver.frame(shot, subject, _origin_nm, rig.viewport_aspect, rig.inspection_view)
		_scene.dive.place(shot, _scene.weather_time, _scene._origin_offset(), subject)
	var look: Vector3 = shot["look"]
	var eye: Vector3 = shot["eye"]
	if _scene.dive.key == "":
		var floor_y := _camera_floor(eye)
		if subject.has("model_corners") and _deck.ship == null and eye.y < floor_y:
			# Lifting the eye alone can crop the near end of a runway.
			# Refit along the raised ray and keep any new terrain clearance.
			for i in 3:
				eye.y = floor_y
				var direction := (eye - look).normalized()
				var fit := rig.model_fit(subject, direction)
				var distance := maxf(eye.distance_to(look), fit.w)
				look = subject.position + Vector3(fit.x, fit.y, fit.z)
				eye = look + direction * distance
				floor_y = maxf(floor_y, _camera_floor(eye))
				if eye.y >= floor_y - 0.01:
					break
		eye.y = maxf(eye.y, floor_y)
	if eye.distance_squared_to(look) < 1.0:
		look = eye + Vector3(0.0, 0.0, -1.0)
	# The tether reaches 85 degrees. Only a nearly vertical sight line needs another up
	# vector, otherwise changing the axis abruptly rolls the picture at the top of the orbit.
	var up := Vector3.UP if absf((look - eye).normalized().y) < 0.999999 else Vector3.FORWARD
	cam.look_at_from_position(eye, look, up)
	_scene.camera_moved()
	if _large_observer and subject.get("live", false) and (tether or rig.mode == CAM_FLYBY):
		SoundFx.observe(_focus.get("unit"), eye - subject["position"], float(subject["length"]), _scene.dive.key != "", not tether)
	else:
		SoundFx.clear_observer()


## Over open water a human eye on a small ship can be below the normal
## ten metre terrain buffer.
func _camera_floor(eye: Vector3) -> float:
	var floor_y := MIN_CAMERA_HEIGHT_M + _scene.swell_at(eye)
	var terrain := _scene.ground_at(eye)
	if _deck.ship == null or terrain > 0.0:
		floor_y = maxf(floor_y, terrain + MIN_CAMERA_HEIGHT_M * 4.0)
	return floor_y


## The chart box the scenario's coastline polygons cover, as the chart floor reads it; empty
## when they cover everything.
func _charted_rect() -> Rect2:
	var box = simulation.scenario.get("map", {}).get("charted_nm", [])
	if typeof(box) != TYPE_ARRAY or box.size() != 4:
		return Rect2()
	return Rect2(float(box[0]), float(box[1]), float(box[2]) - float(box[0]), float(box[3]) - float(box[1]))


## A focus with no entity on the view (the force centre, or a contact the camera has not built
## yet): a point at the water with a nominal size and course.
func _point_frame(focus: Dictionary) -> Dictionary:
	var unit: Unit = focus.get("unit")
	var height := 0.0
	var length := float(focus.get("length_m", 150.0))
	var heading := float(focus.get("heading_deg", 0.0))
	var domain := "surface"
	if unit != null:
		height = WorldPresentation.height_of(unit)
		length = WorldPresentation.length_of(unit.spec)
		heading = unit.heading_deg
		domain = WorldPresentation.domain_of(unit)
	return {"position": WorldPresentation.to_world(focus.get("position", _origin_nm), _origin_nm, height), "length": length, "heading": heading, "domain": domain, "height": 0.0, "speed_mps": 0.0}


# --- Input ---------------------------------------------------------------------------------

func _zoom_by(factor: float) -> void:
	if _lift.flight != null:
		_lift.zoom_by(factor)
	elif _deck.ship != null:
		_deck.zoom_by(factor)
	else:
		rig.zoom_by(factor)


## Keep a drag local to the view that took the press. The last piece of
## travel can arrive on the release, including the entire move on a busy frame.
func _begin_drag(point: Vector2) -> void:
	if rig.mode != CAM_TETHER or _dragging:
		return
	_dragging = true
	_last_drag = point
	if _lift.flight != null:
		_start_pan = _lift.pan
		_start_pitch = _lift.pitch
	elif _deck.ship != null:
		_start_pan = _deck.pan.x
		_start_pitch = _deck.pan.y
	else:
		_start_pan = rig.orbit_az
		_start_pitch = rig.orbit_pitch
	mouse_default_cursor_shape = Control.CURSOR_DRAG


func _turn_to(point: Vector2) -> void:
	var delta := point - _last_drag
	_last_drag = point
	if _lift.flight != null:
		_lift.drag(delta.x, delta.y)
	elif _deck.ship != null:
		_deck.drag(delta.x, delta.y)
	else:
		rig.orbit(delta.x, delta.y)


func _end_drag() -> void:
	_dragging = false
	mouse_default_cursor_shape = Control.CURSOR_ARROW


func drag_pending() -> bool:
	return _dragging


func cancel_drag() -> void:
	if not _dragging:
		return
	if _lift.flight != null:
		_lift.pan = _start_pan
		_lift.pitch = _start_pitch
	elif _deck.ship != null:
		_deck.pan = Vector2(_start_pan, _start_pitch)
	else:
		rig.orbit_az = _start_pan
		rig.orbit_pitch = _start_pitch
	_end_drag()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel_drag()


## Drag orbits the tether. Wheel and middle click zoom and reset the current camera.
## Double-click a platform or held contact to inspect it. Right-click opens the context menu.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var e := event as InputEventMouseButton
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				if e.canceled:
					cancel_drag()
				elif e.pressed:
					if e.double_click:
						cancel_drag()
						_select_at(e.position)
					else:
						_begin_drag(e.position)
				elif _dragging:
					_turn_to(e.position)
					_end_drag()
			MOUSE_BUTTON_RIGHT:
				if e.pressed:
					if _dragging:
						cancel_drag()
					else:
						_menu_at(e.position)
			MOUSE_BUTTON_MIDDLE:
				if e.pressed:
					cancel_drag()
					if _lift.flight != null:
						_lift.choose(_lift.flight)
					elif _deck.ship != null:
						_set_post(_deck.post)
					else:
						rig.reset_framing()
			MOUSE_BUTTON_WHEEL_UP:
				if e.pressed:
					_zoom_by(1.0 / 1.15)
			MOUSE_BUTTON_WHEEL_DOWN:
				if e.pressed:
					_zoom_by(1.15)
		accept_event()
	elif event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		if controls_hidden:
			_show_controls.visible = not _dragging and m.position.y < 42.0
		if _dragging:
			if (m.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
				_turn_to(m.position)
			else:
				cancel_drag()
		accept_event()
	elif event is InputEventMagnifyGesture:
		_zoom_by(1.0 / maxf((event as InputEventMagnifyGesture).factor, 0.01))
		accept_event()
	elif event is InputEventPanGesture:
		_zoom_by(1.0 + (event as InputEventPanGesture).delta.y * 0.02)
		accept_event()


## The observer may render fewer pixels than the control displays. Use the actual
## viewport on both axes because odd-sized panes round each dimension separately.
func _pick_entry(screen: Vector2) -> Dictionary:
	if _scene == null or not Rect2(Vector2.ZERO, size).has_point(screen):
		return {}
	var pixel_scale := size / _viewport.get_visible_rect().size
	return _scene.pick_entry(screen / pixel_scale, pixel_scale, _focus_key if _deck.ship != null else "")


## As on the chart, a right-click on one of our own platforms hooks it first; anywhere else it
## opens the menu of whatever is hooked. With nothing hooked there is no menu to open.
func _menu_at(screen: Vector2) -> void:
	if map == null or not _live():
		return
	var entry := _pick_entry(screen)
	var held: Track = entry.get("track") if entry.get("kind") in ["visual", "plotted"] else null
	if held != null:
		contact_menu_requested.emit(held, get_global_transform_with_canvas() * screen)
		return
	if entry.get("kind") == "own":
		var unit := _picked_platform(entry)
		if unit != null and not map.selected.has(unit):
			map.reveal_platform(unit)
	if map.selected.is_empty() and map.inspection_track() == null:
		return
	platform_menu_requested.emit(get_global_transform_with_canvas() * screen)


func _select_at(screen: Vector2) -> void:
	if map == null or not _live():
		return
	var entry := _pick_entry(screen)
	if entry.get("kind") == "own":
		var unit := _picked_platform(entry)
		if unit != null:
			map.reveal_platform(unit)
	elif entry.get("kind") in ["visual", "plotted"]:
		var track: Track = entry.get("track")
		if WorldPresentation.plottable(track) and not track.confirmed_destroyed and map._plotted_tracks().has(track):
			map.select_track(track)


## A silent boat's render entry holds only the last report. Match its stable key to a live
## chart platform so the player can hook the displayed model without reading its true position.
func _picked_platform(entry: Dictionary) -> Unit:
	for platform: Unit in map._own_units():
		if entry["key"] == "u:%d" % platform.id:
			return platform
	return null


# --- HUD -----------------------------------------------------------------------------------

## The four camera modes and pane controls are available by mouse where the view is displayed.
## The shell owns layout; these signals keep it out of the rendering/presentation boundary.
func _build_camera_controls() -> void:
	var row := HBoxContainer.new()
	_camera_controls = row
	row.name = "CameraControls"
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.offset_left = -244.0
	row.offset_top = 5.0
	row.offset_right = -6.0
	row.offset_bottom = 30.0
	row.add_theme_constant_override("separation", 3)
	add_child(row)
	_camera_select = OptionButton.new()
	_camera_select.custom_minimum_size = Vector2(96, 25)
	_camera_select.add_theme_font_size_override("font_size", 12)
	_camera_select.focus_mode = Control.FOCUS_NONE
	_camera_select.tooltip_text = "Drag in Tether to orbit · Esc cancels · Wheel to zoom · Middle-click to reset\nDouble-click a platform or contact to inspect · Right-click for orders"
	for mode in WorldCamera.MODE_NAMES:
		_camera_select.add_item(mode)
	_camera_select.item_selected.connect(set_camera_mode)
	_angles = ObserverAngles.new()
	_angles.rig = rig
	_angles.requested.connect(set_orbit)
	row.add_child(_angles)
	_dive_button = _view_button("Surface", "Switch between the waterline and the boat", func() -> void:
		_dive_enabled = not _dive_enabled
		rig.cut())
	_dive_button.hide()
	row.add_child(_dive_button)
	_board_button = _view_button("On deck", "Watch from aboard your ship", _toggle_deck)
	_board_button.hide()
	row.add_child(_board_button)
	_lift_button = _view_button("Hoist", "Follow the rescue basket", _toggle_lift)
	_lift_button.hide()
	row.add_child(_lift_button)
	_posts = OptionButton.new()
	_posts.name = "Viewpoint"
	_posts.custom_minimum_size = _camera_select.custom_minimum_size
	_posts.add_theme_font_size_override("font_size", 12)
	_posts.focus_mode = Control.FOCUS_NONE
	_posts.tooltip_text = "Drag to look around · Esc cancels · Wheel to zoom · Middle-click to reset"
	for station in DeckCamera.NAMES:
		_posts.add_item(station)
	_posts.item_selected.connect(_set_post)
	_posts.hide()
	row.add_child(_posts)
	row.add_child(_camera_select)
	_swap_button = _view_button("Swap", "Swap the chart and 3D view", func() -> void: swap_requested.emit())
	row.add_child(_swap_button)
	_full_button = _view_button("Full", "Expand the 3D view to the whole screen", func() -> void: fullscreen_requested.emit())
	row.add_child(_full_button)
	_subject_label = Label.new()
	_subject_label.name = "CameraSubject"
	_subject_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_subject_label.offset_left = 7.0
	_subject_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_subject_label.add_theme_stylebox_override("normal", _observer_style(Color("071b28db")))
	_subject_label.offset_top = 33.0
	_subject_label.offset_bottom = 51.0
	_subject_label.clip_text = true
	_subject_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subject_label.add_theme_font_override("font", _default_label_font())
	_subject_label.add_theme_font_size_override("font_size", 12)
	_subject_label.add_theme_color_override("font_color", Color("f0f3f7"))
	_subject_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_subject_label.add_theme_constant_override("shadow_offset_x", 1)
	_subject_label.add_theme_constant_override("shadow_offset_y", 1)
	_hud.add_child(_subject_label)
	_motion_label = Label.new()
	_motion_label.name = "ObservedMotion"
	_motion_label.clip_text = true
	_motion_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_motion_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_motion_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_motion_label.offset_left = 8
	_motion_label.offset_bottom = -8
	_motion_label.offset_top = -30
	_motion_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_motion_label.add_theme_font_override("font", _default_label_font())
	_motion_label.add_theme_font_size_override("font_size", 12)
	_motion_label.add_theme_color_override("font_color", Color("d5f5f4"))
	_motion_label.add_theme_stylebox_override("normal", _observer_style(Color("071b28cc")))
	_hud.add_child(_motion_label)
	watch = ObserverWatch.new()
	add_child(watch)
	_show_controls = _view_button("Show controls", "Show observer controls [Shift+H or Esc]", func() -> void: set_controls_hidden(false))
	_show_controls.name = "ShowControls"
	add_child(_show_controls)
	_show_controls.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_show_controls.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_show_controls.offset_top = 6.0
	_show_controls.offset_bottom = 32.0
	_show_controls.offset_left = -133.0
	_show_controls.offset_right = -7.0
	_show_controls.hide()
	watch.resized.connect(_fit_readouts)
	resized.connect(_fit_readouts)
	for button in [_angles, _camera_select, _swap_button, _full_button, _dive_button, _board_button, _lift_button, _posts] + watch.buttons.values():
		button.add_theme_stylebox_override("normal", _observer_style(Color("091d2ade")))
		button.add_theme_stylebox_override("disabled", _observer_style(Color("091d2a90")))
		button.add_theme_stylebox_override("hover", _observer_style(Color("154a5cf5")))
		button.add_theme_stylebox_override("pressed", _observer_style(Color("1a5668")))
		button.add_theme_stylebox_override("hover_pressed", _observer_style(Color("1a5668")))
		for item: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			button.add_theme_color_override(item, Color("f3f9fc"))
		button.add_theme_color_override("font_disabled_color", Color("b7c7cf"))


static func _observer_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(3)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	return style


## The caption under the camera controls: the subject, what Action is showing, or in the tether
## an event out of frame worth switching to Action for. Rebuilt only when what it reads changes.
func _update_subject_label() -> void:
	var hinting := rig.mode == CAM_TETHER and _hint_left > 0.0
	var serial := rig.action_serial()
	var subject_name: String = _focus.get("name", "")
	var detail: String = _focus.get("detail", "")
	var track: Track = map.inspection_track() if map != null else null
	if track == null:
		track = _focus.get("track")
	if track != null:
		detail = WorldPresentation.contact_caption(track, _focus_key.begins_with("u:"))
	if rig.mode == _caption_mode and serial == _caption_serial and hinting == _caption_hinting and _hint_serial == _caption_hint_serial and _focus_key == _caption_focus_key and subject_name == _caption_name and detail == _caption_detail:
		return
	_caption_mode = rig.mode
	_caption_serial = serial
	_caption_hinting = hinting
	_caption_hint_serial = _hint_serial
	_caption_focus_key = _focus_key
	_caption_name = subject_name
	_caption_detail = detail
	var caption := subject_name
	var action := rig.action()
	if hinting:
		caption = _hint["text"]
	elif rig.mode == CAM_ACTION and not action.is_empty():
		var label := String(action.get("label", ""))
		var key := String(action.get("key", ""))
		if label == "" and key != "":
			for e: Dictionary in _entries:
				if e["key"] == key:
					label = e.get("label", "")
					var r: ThreatReport = e.get("report")
					if r != null:
						label = "%s, %s" % [r.label(), ThreatText.status_word(r)]
					break
		caption = event_caption(String(action.get("kind", "")), bool(action.get("own", false)), label)
	elif track != null:
		caption = detail
	_subject_label.text = caption
	_subject_label.tooltip_text = caption
	_subject_label.visible = not caption.is_empty()
	_fit_readouts()


## Fit the backing to its text and bound long names inside the pane. Leave
## the clock and pause keys a clear lane below a full-screen observer.
func _fit_readouts() -> void:
	if watch == null:
		return
	var width := maxf(1.0, size.x - 16.0)
	var room := maxf(1.0, width - watch.size.x - 6.0) if watch.visible else width
	# Resizing the node during reparenting would also recalculate the vertical
	# offsets from the old pane height. Keep the bottom anchor untouched.
	var font := _default_label_font()
	_subject_label.offset_right = _subject_label.offset_left + minf(width, ceilf(font.get_string_size(_subject_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x) + 18.0)
	_motion_label.offset_right = _motion_label.offset_left + minf(room, ceilf(font.get_string_size(_motion_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x) + 18.0)


func _view_button(text: String, hint: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = hint
	b.custom_minimum_size = Vector2(54, 25)
	b.add_theme_font_size_override("font_size", 12)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	return b


## Only the observer's controls disappear. Rain, the waterline, the
## viewport and its camera input stay live. Return to a usable watch on
## every new visit, including after loading a full-screen save.
func set_controls_hidden(hidden: bool) -> void:
	controls_hidden = _full_screen and hidden
	if _hud == null:
		return
	_show_controls.hide()
	_hud.visible = not controls_hidden
	_camera_controls.visible = not controls_hidden
	watch.visible = _full_screen and not controls_hidden
	_fit_readouts()


func set_layout_state(swapped: bool, full: bool) -> void:
	_full_screen = full
	_large_observer = swapped or full
	if not _large_observer:
		SoundFx.clear_observer()
	if _swap_button == null:
		return
	set_controls_hidden(controls_hidden)
	_swap_button.disabled = full
	_swap_button.text = "Chart" if swapped else "Swap"
	_full_button.text = "Back" if full else "Full"
	_full_button.tooltip_text = "Return to the command screen" if full else "Expand the 3D view to the whole screen"

## Mode at top left, with a compass on the larger on-deck views.
func _draw_hud() -> void:
	var font := label_font if label_font != null else _default_label_font()
	var ascent := font.get_ascent(LABEL_SIZE)
	var label := rig.mode_name().to_upper()
	if _lift.flight != null:
		label = "HOIST"
	elif _deck.ship != null:
		label = str(_deck.names()[_deck.post]).to_upper()
		_deck.draw_compass(_hud, font)
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE).x
	_hud.draw_rect(Rect2(LABEL_PAD, Vector2(width + 19, 23)), Color("071b28d9"))
	_hud.draw_rect(Rect2(LABEL_PAD, Vector2(3, 23)), LABEL_COLOR)
	_hud.draw_string(font, LABEL_PAD + Vector2(10.0, ascent + 2.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, Color.WHITE)


## The camera label's face when the shell hands in none: the theme's bold data sans.
static func _default_label_font() -> Font:
	return UITheme.data_font()

class_name Main
extends Control
## Main entry point. Wires the simulation layer to the presentation layer and handles
## global hotkeys. Dev flags (after `--`) are handled by DevHarness.

const GAME_TITLE := "NAVAL FLEET COMMAND"
const VERSION := "1.0"
const DEFAULT_SCENARIO := "res://data/scenarios/northern_passage.json"
const EMPTY_STATS := {
	"own_rounds": 0, "launched": 0, "decoys_used": 0,
	"hostile_rounds": 0, "intercepted": 0, "decoyed": 0,
	"hits": 0, "hits_taken": 0, "hits_scored": 0, "leaked": 0,
	"contacts": 0, "classified": 0, "sorties": 0,
}
## Flags that mean the session is being driven programmatically, so the menu and briefing are
## skipped and the simulation is left ready to be advanced.
const SCRIPTED_FLAGS := ["--start-paused", "--weapon-control-smoke", "--fleet-workshop-smoke", "--cold-war-smoke", "--aviation-smoke", "--open-air-ops", "--combat", "--defence", "--defence-once", "--engage-once", "--smoke", "--dump", "--autoplay", "--reload-check", "--ping", "--autopilot", "--select", "--move-mode", "--open-palette"]

@onready var simulation: Simulation = %Simulation
@onready var map: TacticalMap = %TacticalMap
@onready var unit_panel: UnitPanel = %UnitPanel
@onready var orders_panel: OrdersPanel = %OrdersPanel
@onready var contact_panel: ContactPanel = %ContactPanel
@onready var data_display: DataDisplay = %DataDisplay
@onready var status_boards: StatusBoards = %StatusBoards
@onready var _divider: PaneDivider = $Layout/MapEdge
@onready var _upper: Control = %Upper
@onready var _bottom_strip: HBoxContainer = %BottomStrip
@onready var _regional_frame: BevelFrame = %RegionalFrame
@onready var _view_frame: BevelFrame = %ViewFrame

## The message traffic: the radio line on the chart, the data display's lamp and the comms board.
var radio := RadioNet.new()
## The crew you can hear: spoken phrases for command-screen events, never the radio text itself.
var voice: CrewVoice
var _control_groups: Dictionary = {}
var regional: RegionalMap
var _view_editor: ChartViewEditor
@onready var _pause_timer := PauseTimer.new()
var _flight_pause := FlightPause.new()

var _library: PlatformLibrary
var _report: AfterAction
var _editor: ScenarioEditor
const BattlePlanner := preload("res://scripts/ui/battle_planner.gd")
var _planner: BattlePlanner
var _planner_from_editor := false
var _menu: ScenarioMenu
var _briefing: BriefingPanel
var _command_guide: CommandGuide
var _command_palette: CommandPalette
var _air_operations: AirOperations
## The Air Operations dialog has handed the chart over to pick a station or a strike target.
var _air_picking := false
## A quick air mission waiting for its point on the chart: {base, mission}. Empty when none.
var _quick_air: Dictionary = {}
## The Classic E key's engage cursor is up: the next contact clicked is attacked by the hook.
var _engage_picking := false
var _saves: SavedEngagements
var _mark_picking := false
var _mark_dialog: ConfirmationDialog
var _mark_label: LineEdit
var _mark_remove: Button
var _mark_position := Vector2.ZERO
## Simulated time of the last autosave attempt in this engagement.
var _autosaved_at := 0.0
var _saved_through_s := 0.0  # how much of the running engagement a save already holds
var _holds_the_door := false  # a player's window: closing it is asked for, not simply done
var _quit := func() -> void: get_tree().quit()
var _quit_asked := false  # the question now showing is whether to close the game
var _page_told := false
## Enabled for a player session after the launch arguments are checked.
var _autosave_enabled := false
var _fleet_operations: FleetOperations
const SailingOrders := preload("res://scripts/ui/sailing_orders.gd")
const SavedPresentation := preload("res://scripts/ui/saved_presentation.gd")
var _sailing: SailingOrders
var _weapon_control: WeaponControl
var _modal_pause_captured := false
var _modal_was_paused := true
var _background_focus_modes: Dictionary = {}
var _library_previous_focus: Control
var _library_returns_to_menu := false
var _objective_accum := 0.0
var _pending_sonar_cues: Dictionary[Unit, bool] = {}
## G swaps the chart and the 3D view between the top area and the bottom-centre pane; F10 gives
## the 3D view the whole window.
var _views_swapped := false
## F10 can temporarily cover either the ordinary split or the expanded chart.
var _chart_full := false
var _world_full := false
var _web_canvas: JavaScriptObject
var _web_key_listener: JavaScriptObject
var _cds_menus: CdsMenus
var _key_help: KeyCommands
var _command_taken := false  # the player has taken command of the loaded operation
var _scripted_session := false  # a dev-harness run: graded on the debrief, never logged
## A player's session (no command-line arguments): each start of an operation draws its events
## afresh. A driven run or a pinned --seed keeps the scenario's own draw, so it repeats exactly.
var _fresh_draws := false
var _world_view: WorldView
var command_bar: CommandBar
var _dev: DevHarness
var _stats := EMPTY_STATS.duplicate()
var _losses: PackedStringArray = []
var _kills: PackedStringArray = []
# The live board can repeat only confirmed reports. Keep the complete
# after-action lists above separate, including across a save and reload.
var _reported_losses := PackedStringArray()
var _reported_kills := PackedStringArray()
var _reported_probable: Dictionary = {}  # track id -> label, contacts reckoned lost and not yet seen to be
## What the side came to know of its fire and when, for the debrief: {time_s, line}, oldest first.
const MAX_OBSERVED := 400
var _observed_effects: Array = []
## Track id -> {"launch", "count"}: own rounds of the attack begun at that time whose end somebody saw.
var _rounds_told: Dictionary = {}
var _civilian_incidents: PackedStringArray = []
## What the debrief was shown with when the mission ended, so it can be opened again; empty while
## the mission runs.
var _last_report: Array = []
## An engagement is fire at one contact that keeps coming: its first launch hands the watch back at
## real time, and the salvos and hits that follow inside this interval of each other do not.
const ENGAGEMENT_QUIET_S := 300.0
var _engagements: Dictionary = {}  # engagement key -> simulation time of its last launch or hit
## Rounds end one at a time and are reported a salvo at a time: an entry waits until no round of
## that weapon from its shooters is still queued or flying at that contact and nothing has been
## added for the quiet interval, or it has waited the longest a report may. A salvo leaves the
## launcher seconds apart and is shot down over minutes, so the longest wait is long.
const ROUND_REPORT_QUIET_S := 3.0
## Hits on one contact closer together than this (simulation seconds) are one salvo to the crew.
const HIT_CALL_GAP_S := 10.0
const ROUND_REPORT_MAX_S := 300.0
## Rounds of one kind first held within this long of each other are one salvo on the radio.
const THREAT_SALVO_S := 3.0
## A stream of rounds is called again after this long, so it never holds one line up for good.
const THREAT_CALL_MAX_S := 12.0
var _hits_called: Dictionary = {}  # track id -> simulation time of the latest hit on it, for the crew's call
var _threat_call: Dictionary = {}  # the inbound salvo being called: {call, line, count, first, last, impact}
var _round_reports: Dictionary = {}  # "weapon|target" -> {name, at, outcomes {words -> rounds}, first, last, sources [[shooter, spec, track]]}
var _cancelled_rounds: Dictionary = {}  # "shooter|weapon|reason" -> {shooter, spec, reason, count, last}
## Inbound rounds the side has detected but the commander's picture does not hold yet (seen only by
## a consort off the link). Each is announced once, when it reaches the picture.
var _unannounced: Array[int] = []
## Whom each reported round was last coming at, by number, and those whose course had made it plain.
var _coming_at: Dictionary = {}
var _coming_at_sure: Dictionary = {}
## When gunfire on the force was last called; a shoot is called once, not round by round.
const GUNFIRE_CALL_INTERVAL_S := 60.0
var _gunfire_called_at := -INF
## How often a ship on fire or flooding reports her damage-control state (simulation seconds).
const DC_REPORT_INTERVAL_S := 180.0
## Own ships with a casualty, and when each last reported it.
var _dc_reported: Dictionary = {}
## Contacts called on the radio line, by track number, with the classification last called for each.
## A contact has one number in every picture, so one a deep boat reported by voice is not called
## again when the networked plot gains it.
var _contacts_called: Dictionary = {}
var _foundered: Dictionary = {}  # Unit -> true, lost to fire or flooding rather than outright
## The gameplay options in effect (time ladder, missile defence, engagement after identification,
## voice and ambient). Usually the player's stored preference; a restored engagement plays under
## its own until the next operation starts (apply_engagement_options).
var options := GameOptions.normal()
## The player's preference: what the desk, a new operation and a restart use. A driven run (any
## command-line argument) plays Normal, or the --preset= it names, and never reads or saves it.
var _preferred := GameOptions.normal()
var _options_from_engagement := false
## A smoke, a probe, a sweep or a screenshot: the sound devices and the stored settings are left alone.
var _driven_run := false
## The Classic key layout (off by default): a translation in front of the default key handler for
## the keys a commander raised on the late-1990s fleet games reaches for. A user setting.
var classic_keys := false


## The browser loader needs one flag for its split packs. Additional
## arguments, scripts and headless runs must still leave the profile alone.
static func player_session(args: PackedStringArray, web: bool, automated: bool) -> bool:
	return not automated and (args.is_empty() or (web and args.size() == 1 and args[0] == WebArt.PACK_ARGUMENT))


func _ready() -> void:
	theme = UITheme.build()
	# Behind the command screen's panes; it shows only while a pane is loading.
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color.BLACK
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	move_child(backdrop, 0)
	unit_panel.roster.map = map
	unit_panel.inspect_requested.connect(_inspect_asset)
	orders_panel.inspect_requested.connect(func(id: String) -> void: _inspect_asset(id, true))
	# The old command dock lives on the status boards now; the chart has the top of the screen.
	status_boards.host(orders_panel, StatusBoards.BOARD_ORDERS, false)
	status_boards.host(unit_panel, StatusBoards.BOARD_TASK_GROUP)
	status_boards.host(contact_panel, StatusBoards.BOARD_TRACKS)
	status_boards.finish_boards()
	status_boards.assessment_source = _battle_assessment
	status_boards.hide()
	status_boards.closed.connect(_focus_map_if_clear)
	status_boards.report_located.connect(_show_chart_location)
	contact_panel.track_located.connect(_show_chart_location)
	unit_panel.roster.unit_located.connect(_show_chart_location)
	status_boards.visibility_changed.connect(_sync_overlay)
	radio.map = map
	radio.display = data_display
	radio.boards = status_boards
	radio.logged.connect(unit_panel.add_event)
	voice = CrewVoice.new()
	voice.name = "CrewVoice"
	voice.muted = func() -> bool: return not SoundFx.enabled
	voice.speaking_changed.connect(SoundFx.set_crew_speaking)
	add_child(voice)
	data_display.map = map
	data_display.simulation = simulation
	data_display.pause_requested.connect(_toggle_pause)
	data_display.scale_step_requested.connect(func(step: int) -> void: _set_time_scale(SimClock.speed_index + step))
	data_display.messages_requested.connect(_on_message_lamp)
	status_boards.comms_shown.connect(func() -> void: data_display.unread_alerts = 0)
	data_display.threat_requested.connect(_focus_urgent_threat)
	data_display.platform_menu_requested.connect(_on_display_menu)
	regional = RegionalMap.new()
	regional.name = "RegionalMap"
	regional.map = map
	_regional_frame.add_child(regional)
	regional.views.recall_requested.connect(_recall_view)
	regional.views.edit_requested.connect(_edit_view)
	_bottom_strip.resized.connect(_fit_bottom_strip)
	_cds_menus = CdsMenus.new()
	_cds_menus.name = "CdsMenus"
	_cds_menus.theme_source = theme
	_cds_menus.action_chosen.connect(_run_cds_action)
	_cds_menus.menu_closed.connect(func() -> void: map.menu_open = false)
	add_child(_cds_menus)
	orders_panel.weapon_manager = simulation.weapon_manager
	orders_panel.threat_manager = simulation.threat_manager
	map.unit_manager = simulation.unit_manager
	map.track_manager = simulation.track_manager
	map.weapon_manager = simulation.weapon_manager
	map.threat_manager = simulation.threat_manager
	map.aviation_manager = simulation.aviation_manager
	map.simulation = simulation
	map.player_faction = simulation.player_faction
	_world_view = WorldView.new()
	_world_view.set_suspended(true)  # The operations desk and briefing open before the observer.
	_world_view.name = "WorldView"
	_world_view.map = map
	_world_view.simulation = simulation
	_world_view.swap_requested.connect(_swap_views)
	_world_view.fullscreen_requested.connect(_toggle_world_full)
	# The 3D pane's right-click asks for the same menu as the data display's.
	_world_view.platform_menu_requested.connect(_on_display_menu)
	_world_view.contact_menu_requested.connect(_on_world_contact_menu)
	_view_frame.add_child(_world_view)
	_world_view.watch.display = data_display
	_world_view.watch.pause_timer = _pause_timer
	_world_view.watch.action_requested.connect(_run_palette_action)
	map.context_menu_requested.connect(_on_map_context)
	contact_panel.track_manager = simulation.track_manager
	contact_panel.player_faction = simulation.player_faction
	contact_panel.map = map

	map.selection_changed.connect(_on_selection_changed)
	map.move_order_requested.connect(_on_move_order_requested)
	map.air_watch.flight_pause = _flight_pause
	map.air_operations_requested.connect(_open_flight_schedule)
	map.flight_schedule_requested.connect(_open_flight_schedule)
	map.briefing_requested.connect(_show_briefing)
	regional.advice.connect(radio.advise)
	map.patrol_order_requested.connect(_apply_order_to_selection)
	map.mine_clearance_requested.connect(_order_mine_clearance)
	map.mission_station_move_requested.connect(func(m: AirMission, at: Vector2) -> void: _revise_chart_mission(m, at, m.radius_nm))
	map.mission_radius_change_requested.connect(func(m: AirMission, radius: float) -> void: _revise_chart_mission(m, m.station, radius))
	map.escort_station_move_requested.connect(_move_escort_station)
	map.engage_requested.connect(_on_engage_requested)
	map.attack_requested.connect(func(t: Track) -> void: _apply_order_to_selection(Order.attack(t)))
	map.intercept_requested.connect(func(r: ThreatReport) -> void: _apply_order_to_selection(Order.intercept_report(r)))
	map.investigate_requested.connect(func(t: Track) -> void: _apply_order_to_selection(Order.investigate(t)))
	map.waypoint_delete_requested.connect(_on_waypoint_delete_requested)
	map.waypoint_move_requested.connect(_on_waypoint_move_requested)
	map.waypoint_insert_requested.connect(_on_waypoint_insert_requested)
	map.interaction_mode_changed.connect(orders_panel.set_move_mode)
	map.interaction_mode_changed.connect(_on_chart_tool_changed)
	orders_panel.order_requested.connect(_apply_order_to_selection)
	command_bar = CommandBar.new()
	command_bar.name = "CommandBar"
	command_bar.map = map
	command_bar.display = data_display
	command_bar.pause_timer = _pause_timer
	command_bar.action_requested.connect(_run_palette_action)
	$Layout.add_child(command_bar)
	$Layout.move_child(command_bar, 1)
	command_bar.groups.recall_requested.connect(_recall_control_group)
	orders_panel.unit_orders_requested.connect(_apply_unit_orders)
	orders_panel.formation_requested.connect(_apply_formation)
	orders_panel.move_mode_requested.connect(map.set_move_mode)
	orders_panel.emcon_toggle_requested.connect(_toggle_emcon_on_selection)
	orders_panel.air_operations_requested.connect(_toggle_air_operations)
	contact_panel.track_chosen.connect(map.select_track)
	map.track_selected.connect(_on_track_selected)
	orders_panel.weapon_selection_changed.connect(func(spec: WeaponSpec) -> void: map.weapon_ring = spec)
	simulation.weapon_manager.weapon_launched.connect(_on_weapon_launched)
	simulation.weapon_manager.round_fired.connect(_on_round_fired)
	simulation.weapon_manager.weapon_impact.connect(_on_weapon_impact)
	simulation.weapon_manager.weapon_resolved.connect(_on_own_round_resolved)
	simulation.weapon_manager.unit_destroyed.connect(_on_unit_destroyed)
	simulation.weapon_manager.engagement_rejected.connect(_on_engagement_rejected)
	simulation.weapon_manager.interceptor_launched.connect(_on_interceptor_launched)
	simulation.weapon_manager.weapon_defeated.connect(_on_weapon_defeated)
	simulation.weapon_manager.weapon_seduced.connect(_on_weapon_seduced)
	simulation.weapon_manager.decoys_spent.connect(_on_decoys_spent)
	simulation.casualty_event.connect(_on_casualty_event)
	_connect_mine_reports(simulation.mine_manager)
	simulation.operation_message.connect(func(message: String, position: Vector2) -> void:
		radio.flash(message, "info", null, position)
		Debug.event("[Operation] %s" % message))
	# Only a dispatch heard by this command interrupts the watch.
	simulation.mission_manager.objectives_changed.connect(func() -> void:
		var updates := simulation.mission_manager.tasking_updates
		if updates.size() > map.tasking_notice.total:
			SimClock.drop_to_realtime()
			map.tasking_notice.refresh(updates, map.tasking_notice.seen)
			if _command_taken:
				voice.say("new_orders")
			map.queue_redraw()
		radio.set_objective_text(_objective_summary())
		if _briefing != null and _briefing.visible:
			_briefing.refresh())
	simulation.threat_manager.threat_detected.connect(_on_threat_detected)
	simulation.threat_manager.threat_closed.connect(_on_threat_closed)
	simulation.threat_manager.threat_lost.connect(_on_threat_lost)
	simulation.aviation_manager.aircraft_launched.connect(func(a: Unit, parent: Unit) -> void:
		if a.faction == simulation.player_faction:
			_stats["sorties"] = int(_stats.get("sorties", 0)) + 1
			_air_operations.record_flight(a, "Departure", parent.callsign if parent != null else "Off-map base")
			radio.flash("Airborne from %s" % (parent.callsign if parent != null else "base"), "good", a)
			voice.say("airborne", a)
			SoundFx.play("click")
			_flight_pause.reported(a, FlightPause.DEPARTURE, simulation.player_faction)
		Debug.event("[Air] %s launched" % a.callsign))
	simulation.aviation_manager.aircraft_recovered.connect(func(a: Unit, base: Unit) -> void:
		if a.faction == simulation.player_faction:
			_air_operations.record_flight(a, "Landing", base.callsign)
			var report := "Landed at %s" if base.spec.flight_facility() == "airfield" else "Recovered aboard %s"
			radio.flash(report % base.callsign, "info", a)
			voice.say("aircraft_landed" if base.spec.flight_facility() == "airfield" else "aircraft_aboard", a)
			_flight_pause.reported(a, FlightPause.LANDING, simulation.player_faction))
	simulation.aviation_manager.aircraft_ready.connect(func(a: Unit, _base: Unit) -> void:
		_flight_pause.reported(a, FlightPause.READY, simulation.player_faction))
	simulation.aviation_manager.people_picked_up.connect(func(a: Unit, ship: Unit, count: int) -> void:
		if a.faction == simulation.player_faction:
			var text := "%s aboard from %s" % [RescueFlight.passengers(count), ship.callsign]
			_air_operations.record_flight(a, "Pickup", text)
			radio.flash(text, "good", a)
			voice.say("rescue_pickup", a))
	simulation.aviation_manager.people_landed.connect(func(a: Unit, base: Unit, count: int) -> void:
		if a.faction == simulation.player_faction:
			var text := "%s landed safely at %s" % [RescueFlight.passengers(count), base.callsign]
			_air_operations.record_flight(a, "Rescued", text)
			radio.flash(text, "good", base))
	simulation.aviation_manager.evacuation_landed.connect(func(a: Unit, origin: Unit, base: Unit, count: int) -> void:
		if a.faction == simulation.player_faction:
			var text := "%s evacuated from %s to %s" % [RescueFlight.passengers(count), origin.callsign, base.callsign]
			if base == origin:
				text = "%s back at %s awaiting another flight" % [RescueFlight.passengers(count), origin.callsign]
			_air_operations.record_flight(a, "Evacuated" if base != origin else "Returned", text)
			radio.flash(text, "good" if base != origin else "info", base))
	simulation.aviation_manager.cargo_delivered.connect(func(a: Unit, base: Unit, crates: int) -> void:
		if a.faction == simulation.player_faction:
			var text := "%s received %s" % [base.callsign, Airlift.manifest(crates)]
			_air_operations.record_flight(a, "Delivered", text)
			radio.flash(text, "good", base)
			voice.say("cargo_delivered", base))
	simulation.aviation_manager.recovery_requested.connect(func(a: Unit, base: Unit) -> void:
		var event := "Return"
		if a.airlift_target_id >= 0:
			var leg := "Evacuation" if a.evacuation_party > 0 else "Airlift"
			event = leg if base != null and base.id == a.airlift_target_id else "Diversion"
		_air_operations.record_flight(a, event, base.callsign if base != null else "Off-map base")
		_flight_pause.reported(a, FlightPause.RETURNING, simulation.player_faction))
	simulation.aviation_manager.aircraft_departed.connect(func(a: Unit) -> void:
		if a.faction == simulation.player_faction:
			_air_operations.record_flight(a, "Left chart", "Off-map base")
			_flight_pause.reported(a, FlightPause.EXIT, simulation.player_faction))
	simulation.air_mission_manager.relief_requested.connect(func(m: AirMission, a: Unit) -> void:
		_air_operations.record_flight(a, "Relief requested", m.label()))
	simulation.aviation_manager.aircraft_bingo.connect(func(a: Unit) -> void:
		if a.faction == simulation.player_faction:
			# A mission's airframe going home at bingo is the routine of a standing air task, and
			# its relief is the mission's business: say it, but do not stop the clock for it.
			if simulation.air_mission_manager.mission_for(a) == null:
				SimClock.drop_to_realtime()
			radio.flash("Bingo fuel, returning", "warn", a)
			voice.say(_return_call(a), a))
	simulation.air_mission_manager.mission_report.connect(func(m: AirMission, message: String, good: bool) -> void:
		if m.faction == simulation.player_faction and not simulation.ai_plays_player:
			radio.flash(message, "info" if good else "warn", m.base))
	simulation.air_mission_manager.mission_ended.connect(func(m: AirMission, reason: String) -> void:
		if m.faction == simulation.player_faction and not simulation.ai_plays_player:
			radio.flash("%s %d ended: %s" % [m.label(), m.id, reason.to_lower()], "info", m.base))
	simulation.group_attack_manager.group_report.connect(func(g: GroupAttack, message: String, good: bool) -> void:
		if g.faction == simulation.player_faction and not simulation.ai_plays_player and g.members.all(func(u: Unit) -> bool: return _receives_report(u)):
			radio.flash(message, "info" if good else "warn", g.lead if g.lead != null and g.lead.alive else null))
	simulation.group_attack_manager.group_ended.connect(func(g: GroupAttack, reason: String) -> void:
		if g.faction == simulation.player_faction and not simulation.ai_plays_player and g.members.all(func(u: Unit) -> bool: return _receives_report(u)):
			radio.flash(g.note, "good" if reason in ["Target destroyed", "Targets destroyed", UnitManager.PROBABLE_LOSS] else "info", g.lead if g.lead != null and g.lead.alive else null)
		Debug.event("[Combat] group attack %d on %s ended: %s, %d of %d rounds fired" % [g.id, g.target_label(), reason, g.fired_total, g.budget]))
	simulation.aviation_manager.aircraft_tanking.connect(func(a: Unit, tanker: Unit) -> void:
		if a.faction == simulation.player_faction and not simulation.ai_plays_player:
			radio.flash("Low fuel, joining %s to refuel" % tanker.callsign, "info", a)
			voice.say("joining_tanker", a))
	simulation.aviation_manager.aircraft_lost.connect(func(a: Unit, reason: String) -> void:
		if a.faction == simulation.player_faction:
			SimClock.drop_to_realtime()
			_losses.append(a.callsign)
			_reported_losses.append(a.callsign)
			radio.flash("%s LOST — %s" % [a.callsign, reason], "alert", a)
			voice.say("unit_lost", null, {"name": a.callsign})
		Debug.event("[Air] %s lost: %s" % [a.callsign, reason]))
	simulation.aviation_manager.launch_rejected.connect(func(parent: Unit, reason: String) -> void:
		if parent.faction == simulation.player_faction:
			radio.flash("Cannot launch: %s" % reason, "warn", parent)
			voice.say("order_refused", parent))
	simulation.mission_manager.mission_ended.connect(_on_mission_ended)
	simulation.mission_manager.objective_completed.connect(func(o: MissionObjective, is_loss: bool) -> void:
		_report.mark_replay_event(("Objective failed · " if is_loss else "Objective complete · ") + o.text)
		if not is_loss:
			radio.flash("OBJECTIVE COMPLETE — %s" % o.text, "good")
			if _sailing != null and _sailing.requests_pause(o):
				SimClock.set_paused(true)
		Debug.event("[Mission] objective %s: %s" % ["failed" if is_loss else "complete", o.text]))
	_command_guide = CommandGuide.new()
	_command_guide.name = "CommandGuide"
	_command_guide.action_requested.connect(_run_palette_action)
	_command_guide.dismissed.connect(func() -> void: _briefing._guide.set_pressed_no_signal(false))
	add_child(_command_guide)
	_build_screens()
	# Reinforcements and every airframe take the side's missile-defence doctrine as they arrive.
	# Doctrine is set before communication windows apply, so a boat that starts deep does not
	# queue its arrival doctrine as an order awaiting the next check-in.
	simulation.unit_manager.unit_added.connect(func(u: Unit) -> void:
		if u.faction == simulation.player_faction:
			_set_arrival_doctrine(u)
			if u.is_submarine():
				SubmarineComms.configure(u, options.submarine_comms and not simulation.ai_plays_player, simulation.unit_manager.now_s))
	simulation.track_manager.track_added.connect(_on_track_added)
	simulation.track_manager.track_classified.connect(_on_track_classified)
	simulation.track_manager.track_assumed_hostile.connect(func(faction: String, t: Track) -> void:
		if faction == simulation.player_faction:
			SimClock.drop_to_realtime()
			_report_contact(t, "Track %s assumed hostile, %d knots and closing" % [DataDisplay.track_number_for_track(t), roundi(t.speed_kn / 10.0) * 10], "alert"))
	_connect_private_contact_reports(simulation.track_manager)
	simulation.track_manager.track_lost.connect(_on_track_lost)
	simulation.track_manager.assessment_changed.connect(_on_assessment_changed)
	# After the simulation's own step, which was connected first.
	SimClock.tick.connect(_on_clock_tick)
	simulation.unit_manager.order_issued.connect(func(u: Unit, o: Order) -> void:
		if u.faction == simulation.player_faction and not simulation.ai_plays_player:
			_command_guide.record_order(u, o)
			Debug.event("[Order] %s: %s" % [u.callsign, o.describe()]))
	simulation.unit_manager.investigation_ended.connect(func(u: Unit, t: Track, reason: String) -> void:
		if u.faction != simulation.player_faction or not _receives_report(u):
			return
		_command_guide.record_classification(u, t, reason)
		var report := "Track %s: %s" % [DataDisplay.track_number_for_track(t), reason.to_lower()]
		if reason == "Contact classified":
			report += " — " + t.description()
		radio.flash(report, "good" if reason == "Contact classified" else "warn", u))
	simulation.unit_manager.station_resumed.connect(func(u: Unit, reason: String) -> void:
		if u.faction != simulation.player_faction or simulation.ai_plays_player or not _receives_report(u):
			return
		radio.flash("%s: %s — resuming %s" % [u.callsign, reason, DataDisplay.station_name(u.station_label, false) if u.station_label != "" else "station"], "good", u))
	simulation.unit_manager.station_unavailable.connect(func(u: Unit, reason: String) -> void:
		if u.faction != simulation.player_faction or simulation.ai_plays_player or not _receives_report(u):
			return
		radio.flash("%s cannot return to station: %s" % [u.callsign, reason.to_lower()], "warn", u))
	simulation.unit_manager.blocked_by_coast.connect(func(u: Unit) -> void:
		if u.faction != simulation.player_faction or simulation.ai_plays_player or not _receives_report(u):
			return
		radio.flash("%s: blocked by coast — stopped" % u.callsign, "warn", u))
	# A ship on manual missile defence lights her radar to fight inbound rounds, or holds fire silent.
	simulation.weapon_manager.self_defence_emcon.connect(func(u: Unit, lit: bool) -> void:
		if u.faction != simulation.player_faction or simulation.ai_plays_player or not _receives_report(u):
			return
		if lit:
			radio.flash("%s: radar on to engage inbound missiles" % u.callsign, "warn", u)
		else:
			radio.flash("%s holds fire: radar silent" % u.callsign, "warn", u))
	# Decoys broke a torpedo's lock: the ship hears it go off searching long before it runs out.
	simulation.weapon_manager.torpedo_decoyed.connect(func(_threat: Weapon, from_unit: Unit) -> void:
		if from_unit == null or from_unit.faction != simulation.player_faction or simulation.ai_plays_player or not _receives_report(from_unit):
			return
		radio.flash("Torpedo decoyed, searching", "good", from_unit))
	simulation.unit_manager.jamming_ended.connect(func(u: Unit, t: Track, reason: String) -> void:
		if u.faction == simulation.player_faction and not simulation.ai_plays_player and _receives_report(u):
			radio.flash("Jamming on track %s ended: %s. Covering every radar in reach" % [DataDisplay.track_number_for_track(t), reason.to_lower()], "warn", u))
	simulation.unit_manager.attack_ended.connect(func(u: Unit, t: Track, reason: String) -> void:
		if u.faction != simulation.player_faction or simulation.ai_plays_player or not _receives_report(u):
			return
		var number := DataDisplay.track_number_for_track(t)
		if reason == "Target destroyed":
			radio.flash("Attack on track %s complete — target destroyed, %d rounds fired" % [number, u.attack_rounds_fired], "good", u)
		elif reason == UnitManager.PROBABLE_LOSS:
			radio.flash("Attack on track %s ended: probable loss, %d rounds fired. Look for wreckage to confirm" % [number, u.attack_rounds_fired], "good", u)
		else:
			# The kill itself is already spoken when the unit is destroyed; only a broken-off attack is said here.
			radio.flash("Attack on track %s ended: %s" % [number, reason.to_lower()], "warn", u)
			voice.say("attack_broken_off", u, {"track": t}))

	move_child(_library, get_child_count() - 1)
	var args := OS.get_cmdline_user_args()
	var scripted := false
	for f in SCRIPTED_FLAGS:
		if args.has(f):
			scripted = true
	var start_path := DEFAULT_SCENARIO
	for a in args:
		if a.begins_with("--scenario="):
			start_path = a.get_slice("=", 1)
		elif a.begins_with("--fastforward=") or a.begins_with("--perf=") or a.begins_with("--screenshot="):
			scripted = true
	_scripted_session = scripted
	if args.has("--autopilot"):
		simulation.ai_plays_player = true
	# Must be set before the scenario loads, since that is when the generators are seeded.
	var seed_value := int(DevHarness.arg(args, "--seed=", -1.0))
	if seed_value >= 0:
		simulation.seed_override = seed_value
		print("[Dev] seed pinned to %d" % seed_value)
	if scripted:
		SoundFx.enabled = false
	_driven_run = not player_session(args, OS.has_feature("web"), CrewVoice.automated_run())
	_autosave_enabled = not _driven_run
	InterfaceScale.initialize(get_window(), _driven_run, args)
	_world_view.set_quality(ObserverQuality.preference(_driven_run, args), false)
	set_classic_keys(args.has("--classic-keys") or (not _driven_run and bool(UserSettings.get_value("controls", "classic_keys", false))), false)
	if _driven_run:
		UserSettings.writable = false
		# Smokes and sweeps play Normal whatever the player chose, so their outcomes never depend on
		# someone's preference; --preset=classic asks for the Classic rules (sound is left alone).
		_preferred = GameOptions.classic() if args.has("--preset=classic") else GameOptions.normal(voice.enabled, SoundFx.ambient_enabled)
	else:
		_fresh_draws = true
		var silent := voice.configure_from_settings()
		if silent != "" and voice.enabled:
			Debug.event("[Voice] %s" % silent)
		_preferred = GameOptions.load_preferred()
	_apply_options(_preferred, false, not _driven_run)
	start_scenario(start_path)
	if args.has("--brief"):
		_show_briefing()
	elif args.has("--start-paused"):
		_on_briefing_start(true)
	elif scripted:
		_hide_screens()
	else:
		_show_menu()
	print("[Main] %s booted (version %s) — %d units, Godot %s" % [GAME_TITLE, VERSION, simulation.unit_manager.units.size(), Engine.get_version_info()["string"]])
	_dev = DevHarness.new(self)
	_dev.handle_flags()
	_holds_the_door = not scripted
	get_tree().auto_accept_quit = scripted
	if OS.has_feature("web"):
		var document := JavaScriptBridge.get_interface("document")
		if document != null:
			_web_canvas = document.getElementById("canvas")
		if _web_canvas != null:
			_web_key_listener = JavaScriptBridge.create_callback(_web_drag_key)
			_web_canvas.addEventListener("keydown", _web_key_listener, true)


## The window's close button. The engagement is saved as it is on the way to the desk; a mission
## still being built, or a save that failed, is asked about. Closing again while the question is up
## is an answer.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _holds_the_door:
		_request_quit()


func _request_quit() -> void:
	var question := ConfirmDiscard.asking(self)
	if question != null and _quit_asked:
		question._answer(true)
		return
	if _editor != null and _editor.has_unsaved_work():
		_confirm_departure("Close the game", "\"%s\" in the mission editor has changes that are not saved. Closing the game loses them." % _editor.unsaved_name(), "Close anyway", _save_and_quit, "Stay here")
		_quit_asked = true
		return
	_save_and_quit()


func _save_and_quit() -> void:
	_leave_engagement(_quit)
	_quit_asked = ConfirmDiscard.asking(self) != null  # the save failed, and the player is asked


## The page asks before its tab closes while there is something here to lose. A browser gives a
## closing page no time to write a save.
func _tell_page_of_unsaved_work() -> void:
	if not OS.has_feature("web"):
		return
	var unsaved := has_unsaved_work()
	if unsaved != _page_told:
		_page_told = unsaved
		JavaScriptBridge.eval("window.nfcUnsaved = %s;" % ("true" if unsaved else "false"), true)


func has_unsaved_work() -> bool:
	if _editor != null and _editor.has_unsaved_work():
		return true
	return not _scripted_session and save_refusal() == "" and SimClock.sim_time > _saved_through_s


func _exit_tree() -> void:
	# A staged browser save needs frames that will no longer arrive. Join a
	# desktop job as well before the command screen and storage go away.
	var job := SaveGame.writing()
	if job != null and job.finished.is_connected(_autosave_finished):
		job.finished.disconnect(_autosave_finished)
		job.finish()
	if _web_canvas != null:
		_web_canvas.removeEventListener("keydown", _web_key_listener, true)
		_web_key_listener = null
		_web_canvas = null


func _process(delta: float) -> void:
	if not _pending_sonar_cues.is_empty() and _consume_sonar_cue() and _command_taken and not _menu.visible:
		SoundFx.play("ping", 0.5)
	_objective_accum += delta
	if _objective_accum < 0.5:
		return
	_objective_accum = 0.0
	if not _control_groups.is_empty() and not SimClock.paused and command_bar.is_visible_in_tree():
		command_bar.groups.refresh(_control_groups, map)
	var t0 := Time.get_ticks_usec()
	var hooked: Unit = map.selected[0] if not map.selected.is_empty() else null
	SoundFx.set_ambient(_command_taken and not _menu.visible and not _editor.visible and not _report.visible, Detection.sea_state, SoundFx.hum_for(hooked))
	radio.set_objective_text(_objective_summary())
	_autosave_if_due()
	_tell_page_of_unsaved_work()
	_announce_unannounced_threats()
	_call_private_contacts()
	if SimClock.paused:
		_flush_round_reports(false, true)
	var threats := _commander_inbound()
	_call_turned_rounds(threats)
	var gunfire := not threats.is_empty() and threats.all(func(e: Dictionary) -> bool: return (e["report"] as ThreatReport).category == "shell")
	_command_guide.refresh(simulation.unit_manager, options, not threats.is_empty(), map.selected_track, not threats.is_empty() and (threats[0]["report"] as ThreatReport).category == "torpedo", simulation.mission_manager, gunfire)
	_sync_command_guide()
	if threats.is_empty():
		radio.set_alert("")
	else:
		# The banner, countdown, and click-to-focus all describe the same highest-priority threat.
		var primary: Dictionary = threats[0]
		var report: ThreatReport = primary["report"]
		var label := _inbound_label(report, "MISSILE INBOUND")
		# On manual missile defence the SAMs wait for the commander: say which key sends them, and
		# for how many rounds, for as long as any round he holds is still waiting on the order.
		var waiting := _uncleared_inbound(threats) if options.manual_missile_defence() else 0
		var cue := " - X ENGAGES %d UNCLEARED" % waiting if waiting > 0 else ""
		var time := ThreatText.arrival(report, primary["target"], SimClock.sim_time)
		if not report.active():
			time = "%s %s" % [ThreatText.status_word(report).to_upper(), Track._fmt_age(report.age_s(SimClock.sim_time))]
		var held := threats.filter(func(e: Dictionary) -> bool: return (e["report"] as ThreatReport).active()).size()
		var unseen := " - %d UNSEEN" % (threats.size() - held) if cue == "" and held > 0 and held < threats.size() else ""
		# The line is cut at the pane's edge, so what he has to do comes first, and the count of those
		# no longer seen gives way to it: half of that would read as another number.
		radio.set_alert("%s - %d%s - %s%s" % [label, held if held > 0 else threats.size(), cue, time, unseen])
	Debug.time_add("shell", Time.get_ticks_usec() - t0)


## How many inbound missiles on the commander's picture still wait for his order to engage: the
## simulation's own list of rounds a ship on manual defence could take but has not been cleared to,
## less every round while a ship that could fight it holds a standing clearance for the raid.
## Nothing when no ship could take the order: the cue must not promise a key that would be refused.
func _uncleared_inbound(threats: Array) -> int:
	var waiting := AirDefence.awaiting_clearance(simulation.unit_manager, simulation.threat_manager, simulation.player_faction)
	if waiting.is_empty():
		return 0
	var now := SimClock.sim_time
	for u: Unit in simulation.unit_manager.get_faction_units(simulation.player_faction):
		if u.alive and u.cleared_for_raid(now) and AirDefence.intercept_rejection(u) == "":
			return 0
	var count := 0
	for entry: Dictionary in threats:
		if waiting.has(simulation.threat_manager.round_for(entry["report"])):
			count += 1
	return count


func _objective_summary() -> String:
	return MissionReports.summary(simulation.mission_manager, simulation.unit_manager, SimClock.sim_time)


# --- Scenario lifecycle -------------------------------------------------------------------

## Starts the mission at `path` behind its briefing, replacing the running engagement. False, with
## the engagement left exactly as it was, for a mission this build cannot play (see _refused).
func start_scenario(path: String, document: Dictionary = {}) -> bool:
	if _refused(path, document):
		return false
	_close_engagement_dialogs()
	# A new operation (from the desk, a restart, the editor) is played under the player's own
	# options, even after a restored engagement brought its own.
	if _options_from_engagement:
		_options_from_engagement = false
		_apply_options(_preferred, false, not _driven_run)
	# A player's start draws the operation's events afresh. A driven run or a pinned --seed plays the
	# scenario's own draw, even after a restored engagement brought its own variation with it.
	simulation.variation_seed = randi() % 1000000 if _fresh_draws and simulation.seed_override < 0 else -1
	if not simulation.load_scenario(path, document):
		push_error("Main: failed to load scenario %s" % path)
		return false
	_reset_command_screen()
	_briefing.configure(simulation.scenario_name, simulation.scenario.get("forces", ""), simulation.scenario.get("description", ""), simulation.scenario.get("environment", {}), simulation.scenario)
	_briefing.set_mode(true)
	var coast := "" if Terrain.is_empty() else ", %d landmass%s charted" % [Terrain.landmasses.size(), "" if Terrain.landmasses.size() == 1 else "es"]
	var dark := "" if Detection.light >= 0.999 else ", %s: lookouts identify at %d%% of their daylight range" % [Detection.light_name(), int(round(Detection.visual_light_factor() * 100.0))]
	radio.flash("%s loaded — sea state %d, %s%s%s" % [simulation.scenario_name, Detection.sea_state, Detection.sea_state_name(), dark, coast])
	return true


## Whether the mission at `path` cannot be played in this build: one of the player's own that
## places a platform since removed from the catalogue. The reason goes on the radio line and, when
## the desk is up, beside ACCEPT. Asked before anything is autosaved, closed or replaced, so a
## refusal leaves the running engagement and the screen in front of it as they were.
func _refused(path: String, document: Dictionary = {}) -> bool:
	var why := ScenarioLoader.file_refusal(path) if document.is_empty() else ScenarioLoader.refusal(document)
	if why == "":
		return false
	why += ". Check the mission file before starting it."
	radio.advise(why)
	if _menu != null and _menu.visible:
		_menu.show_refusal(why)
	return true


func _close_engagement_dialogs() -> void:
	_control_groups.clear()
	_view_editor.hide()
	_pause_timer.hide()
	_pause_timer.reset()
	_flight_pause.reset()
	regional.views.restore({})
	command_bar.groups.refresh(_control_groups, map)
	if _mark_dialog != null:
		_mark_dialog.hide()
	# Clear pending picks before cancellation can reopen the previous dialog.
	_quick_air.clear()
	_air_picking = false
	_engage_picking = false
	_mark_picking = false
	regional.cancel_drag()
	map.cancel_drag()
	map.cancel_interaction_mode()
	if data_display != null:
		data_display.close_details()
	if _weapon_control != null:
		_weapon_control.hide()
	if _fleet_operations != null:
		_fleet_operations.hide()
	if _sailing != null:
		_sailing.dismiss(true)
	if _air_operations != null:
		_air_operations.hide()
		_air_operations.clear_selection()


## The command screen as a fresh engagement finds it: panels closed and empty, the chart fitted, the
## radio and the after-action counters cleared. A new mission and a loaded one both start here.
func _reset_command_screen(restoring := false) -> void:
	SimClock.set_paused(true)
	SimClock.set_speed_index(0)
	_apply_doctrine()
	_command_taken = false
	_command_guide.reset(str(simulation.scenario.get("id", "")), simulation.player_faction)
	# A replacement scenario starts behind its own briefing. Rebase any older modal snapshot so
	# dismissing that briefing can never inherit a running state from the previous mission.
	_modal_pause_captured = true
	_modal_was_paused = true
	_set_background_input_enabled(false)
	map.cancel_interaction_mode()
	map.clear_selection()
	map.weapon_ring = null
	map.reset_presentation()
	if _world_view != null:
		_world_view.reset_presentation()
	# A new operation opens on the command screen's own layout, and its chart is fitted once the
	# top area has been laid out again (bringing the bottom strip back only queues that).
	_divider.set_split()
	if _views_swapped or _world_full or _chart_full:
		_views_swapped = false
		_chart_full = false
		_world_full = false
		_arrange_views()
	var opening := _opening_view()
	map.fit_initial_view(Vector2(opening.x, opening.y), opening.z)
	radio.clear()
	voice.stop()
	radio.set_scenario_name(simulation.scenario_name)
	status_boards.close_boards()
	unit_panel.set_units([])
	unit_panel.clear_events()
	unit_panel.clear_roster_search()
	orders_panel.set_units([], false, false)
	orders_panel.set_target_track(null)
	# The watch opens aboard a warship on the link, never a merchant or an airframe on deck: the
	# read-outs are measured from the hook, and a tanker's bridge is no place to fight a force from.
	var flag := CommanderPicture.default_hook(simulation.unit_manager, simulation.player_faction)
	if flag != null:
		map.select_units([flag])
	contact_panel.refresh()
	_stats = EMPTY_STATS.duplicate()
	_losses = PackedStringArray()
	_kills = PackedStringArray()
	_reported_losses = PackedStringArray()
	_reported_kills = PackedStringArray()
	_reported_probable.clear()
	_observed_effects.clear()
	_rounds_told.clear()
	_civilian_incidents = PackedStringArray()
	_foundered.clear()
	_unannounced.clear()
	_coming_at.clear()
	_coming_at_sure.clear()
	_pending_sonar_cues.clear()
	_gunfire_called_at = -INF
	_dc_reported.clear()
	_contacts_called.clear()
	_report.hide()
	_last_report = []
	_engagements.clear()
	_round_reports.clear()
	_threat_call.clear()
	_hits_called.clear()
	_cancelled_rounds.clear()
	if not restoring:
		_report.begin_recording(map, radio)
	_autosaved_at = SimClock.sim_time
	_saved_through_s = SimClock.sim_time


## Where the chart opens: Vector3(centre x, centre y, extent in nautical miles). The focus the
## scenario authors, if it authors one; otherwise the player's ships and boats with sea room round
## them, which is a picture a commander can read, rather than the whole theatre with the force as
## one pile of symbols in the middle of it.
func _opening_view() -> Vector3:
	var chart: Dictionary = simulation.scenario.get("map", {})
	var force := CommanderPicture.force_view(simulation.unit_manager, simulation.player_faction)
	if chart.has("focus_center_nm") or chart.has("focus_extent_nm") or force.z <= 0.0:
		var focus: Array = chart.get("focus_center_nm", [simulation.map_center.x, simulation.map_center.y])
		return Vector3(float(focus[0]), float(focus[1]), float(chart.get("focus_extent_nm", simulation.map_extent_nm)))
	return force


## "Fit force": the same frame the watch opens on, wherever the ships have got to since. A side
## with no hull afloat is framed by whatever it has in the air.
func _fit_force() -> void:
	var force := CommanderPicture.force_view(simulation.unit_manager, simulation.player_faction)
	if force.z <= 0.0:
		map.fit_to_fleet()
	else:
		map.fit_to(Vector2(force.x, force.y), force.z)


# --- Saved engagements -----------------------------------------------------------------------

## Whether the running engagement can be saved now, or the reason it cannot.
func save_refusal() -> String:
	if not _command_taken:
		return "Take command of an operation first"
	if simulation.mission_manager.result != MissionManager.Result.RUNNING:
		return "The engagement has ended"
	if simulation._in_tick:
		return "Wait for the simulation step to finish"
	return ""


## Writes the running engagement to a slot. `kind` is quick, auto or manual. Returns "" or why not.
## An autosave (slot "") is only captured here; SaveGame writes it to the next autosave slot over
## the frames that follow, so the autosave never stops the game for the whole job.
func save_engagement(slot: String, kind: String, label: String) -> String:
	var why := save_refusal()
	if why != "":
		return why
	return _write_engagement(slot, kind, label, simulation.capture_snapshot())


func _write_engagement(slot: String, kind: String, label: String, snapshot: Dictionary, screen := {}) -> String:
	if snapshot.is_empty() or not (snapshot.get("errors", []) as Array).is_empty():
		return "The engagement could not be captured: %s" % ", ".join(snapshot.get("errors", ["mid-step"]))
	var header := {
		"serial": SaveGame.next_serial(),
		"label": label,
		"kind": kind,
		"scenario_name": simulation.scenario_name,
		"scenario_id": str(simulation.scenario.get("id", "")),
		"sim_time": SimClock.sim_time,
		"clock_text": SimClock.datetime_string(),
		"elapsed_text": Geo.format_duration(SimClock.sim_time),
		"created_unix": int(Time.get_unix_time_from_system()),
		"version": SimSnapshot.VERSION,
		"build": VERSION,
		"note": _objective_summary(),
		"gameplay": options.label(),
	}
	var payload := {"simulation": snapshot, "presentation": _capture_presentation() if screen.is_empty() else screen}
	if slot == "":
		SaveGame.begin_autosave(header, payload)
		_saved_through_s = SimClock.sim_time
		return ""
	var why := SaveGame.write(SaveGame.slot_path(slot), header, payload)
	if why == "":
		_saved_through_s = SimClock.sim_time
	return why


func quicksave() -> void:
	var why := save_engagement(SaveGame.QUICKSAVE, "quick", "Quicksave")
	if why == "":
		radio.advise("Quicksaved at %s. Ctrl+Shift+L returns here." % SimClock.datetime_string())
	else:
		radio.advise("Cannot save: " + why)


func quickload() -> void:
	var path := SaveGame.slot_path(SaveGame.QUICKSAVE)
	if not FileAccess.file_exists(path):
		radio.advise("No quicksave yet. Ctrl+Shift+S saves the engagement.")
		return
	_request_load(path)


func _request_load(path: String, leave_unsaved := false) -> void:
	var why := load_engagement(path, leave_unsaved)
	if why == "":
		_saves.hide()
	elif _saves.visible:
		_saves.show_message("Cannot load: " + why, false)
	else:
		radio.advise("Cannot load: " + why)


## Replaces the running engagement with a saved one. The simulation refuses a damaged, foreign or
## newer save before anything changes; the screen then takes up the saved record: the journal,
## the after-action counters, the track numbers, the hooked platforms and the view.
func load_engagement(path: String, leave_unsaved := false) -> String:
	var file := SaveGame.read(path)
	if str(file.get("error", "")) != "":
		return str(file["error"])
	var payload: Dictionary = file["payload"]
	var screen_error := SavedPresentation.validate(payload.get("presentation", {}))
	if screen_error != "":
		return screen_error
	var checked := SimSnapshot.Checked.new(payload.get("simulation"))
	if checked.error != "":
		return checked.error
	payload["simulation"] = checked
	# Validation checks the save's shape and every reference before anything changes, but the
	# restore still replaces the running engagement before it finishes. Keep a copy to put back,
	# and autosave it, as every other way of leaving an engagement does.
	var kept := {}
	if save_refusal() == "":
		kept = {"simulation": simulation.capture_snapshot(), "presentation": _capture_presentation()}
		if not leave_unsaved:
			var error := _autosave_if_due(true, kept)
			if error != "":
				# Reopen and check the chosen save on confirmation. A waiting dialog
				# must not hold two full engagements or an out-of-date fallback.
				_ask_to_leave_unsaved(error, _request_load.bind(path, true))
				return "Autosave failed. " + error
	var why := _install_engagement(payload)
	if why == "":
		var own_rules := " under its own gameplay options, %s," % options.label() if _options_from_engagement else ""
		radio.advise("Engagement restored at %s,%s paused. %s resumes." % [SimClock.datetime_string(), own_rules, "P" if classic_keys else "Space"])
		return ""
	if not kept.is_empty() and _install_engagement(kept) == "":
		return why + ". The running engagement was kept"
	# Nothing to go back to: start the operation over rather than leave a half-built one.
	start_scenario(simulation.scenario_path, simulation.restart_document())
	return why


func _install_engagement(payload: Dictionary) -> String:
	_close_engagement_dialogs()
	_hide_screens()
	var why := simulation.restore_snapshot(payload["simulation"])
	if why != "":
		return why
	# The engagement goes on under the gameplay options it was saved with, put in place before the
	# screen is reset: the doctrine the simulation restored already agrees with them, so the reset
	# issues no order, and the clock, chip and menus show the saved ladder from the first frame.
	var presentation: Dictionary = payload["presentation"] if payload.get("presentation") is Dictionary else {}
	var saved_options: Variant = presentation.get("options", {})
	apply_engagement_options(saved_options if typeof(saved_options) == TYPE_DICTIONARY else {}, false)
	_reset_command_screen(true)
	_briefing.configure(simulation.scenario_name, simulation.scenario.get("forces", ""), simulation.scenario.get("description", ""), simulation.scenario.get("environment", {}), simulation.scenario)
	_briefing.set_mode(false)
	_restore_presentation(presentation)
	_report.begin_recording(map, radio, presentation.get("plot_record"))
	_command_taken = true
	_modal_pause_captured = false
	_set_background_input_enabled(true)
	SimClock.set_paused(true)
	_focus_map_if_clear.call_deferred()
	return ""


## Periodic writes report failure when the job finishes. Every path replacing
## a running engagement needs the result synchronously, even while paused.
func _autosave_if_due(leaving := false, kept := {}) -> String:
	var forced := SaveGame.force_next_autosave
	if not forced and (not _autosave_enabled or _scripted_session):
		return ""
	if not forced and not leaving and (SimClock.paused or SimClock.sim_time - _autosaved_at < SaveGame.AUTOSAVE_INTERVAL_S):
		return ""
	if save_refusal() != "":
		return ""
	SaveGame.force_next_autosave = false
	# Count attempts so a full disk cannot block every subsequent frame.
	_autosaved_at = SimClock.sim_time
	var label := "Autosave %s" % Geo.format_duration(SimClock.sim_time)
	var why := save_engagement("", "auto", label) if kept.is_empty() else _write_engagement("", "auto", label, kept.simulation, kept.presentation)
	if leaving:
		if why == "":
			why = SaveGame.finish_writing()
		if why != "":
			_saved_through_s = -1.0
		return why
	if why == "":
		SaveGame.writing().finished.connect(_autosave_finished, CONNECT_ONE_SHOT)
	else:
		_autosave_finished(why)
	return why


func _autosave_finished(error: String) -> void:
	if error != "":
		_saved_through_s = -1.0
		radio.advise("Autosave failed. " + error + ". Try Ctrl+Shift+S to save again.")


## A restart or failed quickload can open this question over a live chart.
## The editor and desk already own a pause, which stays theirs on cancel.
func _confirm_departure(title: String, question: String, accept: String, action: Callable, cancel: String) -> void:
	_quit_asked = false  # whatever was asked before, this question is not about closing the game
	var dialog := ConfirmDiscard.ask(self, title, question, accept, action, cancel)
	if not _modal_pause_captured:
		_begin_modal_pause(true)
		dialog.hidden.connect(_restore_modal_pause_if_clear, CONNECT_ONE_SHOT)


func _ask_to_leave_unsaved(error: String, action: Callable) -> void:
	_confirm_departure("Autosave failed", "%s. Leave this engagement without saving? Progress since the last successful save will be lost." % error, "Leave unsaved", action, "Stay here")


func _leave_engagement(action: Callable) -> void:
	var error := _autosave_if_due(true)
	if error == "":
		action.call()
	else:
		_ask_to_leave_unsaved(error, action)


## What the screen itself has recorded that the simulation does not hold: the observed journal and
## comms, the after-action counters, the commander's groups, own track numbers and the view.
func _capture_presentation() -> Dictionary:
	var navigation := regional.capture_navigation()
	var numbers := []
	for u: Unit in map._own_numbers:
		numbers.append([u.id, map._own_numbers[u]])
	var foundered := []
	for u: Unit in _foundered:
		foundered.append(u.id)
	var selected := []
	for u: Unit in map.selected:
		selected.append(u.id)
	return {
		"journal": radio.journal.duplicate(),
		"journal_omitted": radio.journal_omitted,
		"flight_history": _air_operations.flight_history.duplicate(true),
		"plot_record": _report.saved_recording(),
		"chart_labels": map.chart_marks.duplicate(),
		"history": radio.history.duplicate(),
		"board_messages": status_boards._messages.duplicate(),
		"unread_alerts": data_display.unread_alerts,
		"orders_seen": map.tasking_notice.seen,
		"stats": _stats.duplicate(),
		"pending_reports": _unannounced.duplicate(),
		"losses": _losses,
		"kills": _kills,
		"reported_kills": _reported_kills,
		"reported_probable": _reported_probable.duplicate(),
		"observed_effects": _observed_effects.duplicate(true),
		"rounds_told": _rounds_told.duplicate(true),
		"reported_losses": _reported_losses,
		"civilian_incidents": _civilian_incidents,
		"foundered": foundered,
		"control_groups": _control_groups.duplicate(true),
		"own_numbers": numbers,
		"selected": selected,
		"view": navigation.view,
		"saved_views": regional.views.saved.duplicate(true),
		"camera": _world_view.capture_camera_view(),
		"views_swapped": _views_swapped,
		"chart_full": _chart_full,
		"upper_share": _divider.share,
		"world_full": _world_full,
		"selected_track": map.selected_track.id if map.selected_track != null else "",
		"inspecting_track": map.inspection_track() != null,
		"follow_selection": navigation.follow,
		"reveal_on_return": map.reveal_on_return,
		"time_rate": SimClock.multiplier(),
		"pause_at_station": _sailing.pause_at_station,
		"pause_after": _pause_timer.remaining(),
		"flight_pause": _flight_pause.capture(),
		"autosaved_at": _autosaved_at,
		# The rules the engagement is fought under; a load continues under them (_install_engagement).
		"options": engagement_options(),
		"command_guide": _command_guide.to_dict(),
		"chart_marks": map.annotations.to_dict(),
	}


func _restore_presentation(d: Dictionary) -> void:
	var by_id := {}
	for u in simulation.unit_manager.units:
		by_id[u.id] = u
	_air_operations.restore_flight_history(d.get("flight_history", []))
	radio.journal.assign(d.get("journal", []))
	radio.journal_omitted = int(d.get("journal_omitted", 0))
	radio.history.assign(d.get("history", []))
	status_boards.restore_messages(d.get("board_messages", []))
	# Existing saves predate the notice. Keep their orders in F1 without
	# making an old message look like a change that just happened.
	var updates := simulation.mission_manager.tasking_updates
	var seen: Variant = d.get("orders_seen")
	map.tasking_notice.refresh(updates, int(seen) if seen is int or seen is float else updates.size())
	var unread: Variant = d.get("unread_alerts", 0)
	data_display.unread_alerts = maxi(0, int(unread)) if unread is int or unread is float else 0
	_stats = EMPTY_STATS.merged(d.get("stats", {}), true)
	# A quiet boat may be the only listener so far. Detection fires only
	# once, so keep the call pending across a save until the link returns.
	_unannounced.assign(d.get("pending_reports", []))
	# A save from before reports had numbers of their own named the rounds.
	for id: int in d.get("pending_threats", []):
		for r: ThreatReport in simulation.threat_manager.reports(simulation.player_faction):
			if r.weapon_id == id and not _unannounced.has(r.number):
				_unannounced.append(r.number)
	_losses = PackedStringArray(d.get("losses", []))
	_kills = PackedStringArray(d.get("kills", []))
	# Older saves have no record of which events were witnessed.
	_reported_kills = PackedStringArray(d.get("reported_kills", []))
	_reported_probable = (d.get("reported_probable", {}) as Dictionary).duplicate()
	_observed_effects = (d.get("observed_effects", []) as Array).duplicate(true)
	_rounds_told = (d.get("rounds_told", {}) as Dictionary).duplicate(true)
	_reported_losses = PackedStringArray(d.get("reported_losses", []))
	_civilian_incidents = PackedStringArray(d.get("civilian_incidents", []))
	_foundered.clear()
	for id in d.get("foundered", []):
		if by_id.has(int(id)):
			_foundered[by_id[int(id)]] = true
	_control_groups = d.get("control_groups", {}).duplicate(true)
	map._own_numbers.clear()
	for pair: Array in d.get("own_numbers", []):
		if by_id.has(int(pair[0])):
			map._own_numbers[by_id[int(pair[0])]] = int(pair[1])
	var selected: Array = []
	for id in d.get("selected", []):
		var u: Unit = by_id.get(int(id))
		if u != null and u.alive and u.faction == simulation.player_faction:
			selected.append(u)
	map.select_units(selected)
	var track_id := str(d.get("selected_track", ""))
	var view: Dictionary = d.get("view", {})
	var inspecting := bool(d.get("inspecting_track", d.get("inspect_track", true)))
	if track_id != "":
		for t: Track in map._visible_tracks():
			if t.id == track_id and t.status != Track.Status.LOST and not t.confirmed_destroyed:
				map.select_track(t, inspecting)
				break
	var camera: Variant = d.get("camera")
	# The earlier chart-navigation build kept its camera controls inside the chart view.
	if not camera is Dictionary and view.has("camera_mode"):
		camera = {"mode": view.get("camera_mode"), "azimuth": view.get("orbit_az"), "pitch": view.get("orbit_pitch"), "zoom": view.get("zoom")}
	if camera is Dictionary:
		_divider.set_split(d.get("upper_share"))
		_chart_full = d.get("chart_full") == true
		_views_swapped = bool(d.get("views_swapped", view.get("swapped", false)))
		_world_full = bool(d.get("world_full", view.get("full", false)))
		_arrange_views()
		_world_view.restore_camera_view(camera)
	map.restore_chart_view(view)
	regional.views.restore(d.get("saved_views"))
	var marks: Variant = d.get("chart_marks", {})
	map.annotations.restore(marks)
	# Old label-only saves used Vector2 keys inside chart_marks. The label reader ignores
	# the string fields in a structured navigation-aid record.
	map.restore_chart_marks(d.get("chart_labels", marks))
	if d.get("follow_selection", view.get("follow", false)) and (not inspecting or map.inspection_track() != null):
		map.set_follow_selection(true)
	map.reveal_on_return = _world_full and d.get("reveal_on_return") == true
	var index := int(d.get("speed_index", 0))
	if d.has("time_rate"):
		index = 0
		var ladder := SimClock.speeds()
		for i in ladder.size():
			if ladder[i] <= float(d["time_rate"]):
				index = i
	SimClock.set_speed_index(index)
	_sailing.pause_at_station = bool(d.get("pause_at_station", false))
	_pause_timer.restore(d.get("pause_after"))
	_flight_pause.restore(d.get("flight_pause"), by_id, simulation.player_faction)
	# A future timestamp must not postpone the next periodic save.
	_autosaved_at = minf(SimClock.sim_time, float(d.get("autosaved_at", SimClock.sim_time)))
	_command_guide.restore(d.get("command_guide", {}))
	# Everything the restored picture holds was called before the save.
	for t: Track in map._visible_tracks():
		_contacts_called[_contact_key(t)] = _classification_call(t)


func _toggle_saved_engagements() -> void:
	if _saves.visible:
		_close_saved_engagements()
		return
	if _has_visible_modal() and not _menu.visible:
		return
	_begin_modal_pause()
	_saves.open(save_refusal() == "")


func _close_saved_engagements() -> void:
	_saves.hide()
	_restore_modal_pause_if_clear()
	if _menu.visible:
		_menu.call_deferred("focus_default")
	else:
		call_deferred("_focus_map_if_clear")


## Restarting throws away the whole engagement, so while one runs every way of asking for it (the
## orders board's RESTART, Ctrl+F10, the actions list, the debrief) puts the shared question first
## and autosaves the engagement it ends. Once it has ended there is nothing to lose.
func _request_restart() -> void:
	if save_refusal() != "":
		restart_scenario()
		return
	_confirm_departure("Restart the operation", "Start %s again from the beginning? The engagement at %s is autosaved first, so Saved Engagements can bring it back." % [simulation.scenario_name, Geo.format_duration(SimClock.sim_time)], "Restart", _leave_engagement.bind(restart_scenario), "Keep commanding")


## The desk and editor share the same check before replacing a live watch.
func _request_operation(path: String, editing: bool) -> void:
	if _refused(path):
		return
	var document := {} if editing else _menu.campaign_document(path)
	var play := func() -> void:
		if start_scenario(path, document):
			_show_briefing()
	if save_refusal() != "":
		play.call()
		return
	var chosen := str(ScenarioLoader.load_file(path).get("name", "the chosen operation"))
	var question := "%s is running at %s. Leave it and play %s? It is autosaved first, so Saved Engagements can bring it back." % [simulation.scenario_name, Geo.format_duration(SimClock.sim_time), chosen]
	_confirm_departure("Abandon the engagement", question, "Abandon it", _leave_engagement.bind(play), "Keep editing" if editing else "Keep commanding")


func restart_scenario() -> void:
	if start_scenario(simulation.scenario_path, simulation.restart_document()):
		_show_briefing()


## The bottom strip holds a square regional map; the 3D view and the data display share the rest.
func _fit_bottom_strip() -> void:
	var side := _bottom_strip.size.y
	if side > 0.0 and not is_equal_approx(_regional_frame.custom_minimum_size.x, side):
		_regional_frame.custom_minimum_size.x = side


## Keep the split underneath either expanded view so the player can return to it.
## The observer's own visibility callback stops its render target when the chart covers it.
func _arrange_views() -> void:
	# A control that leaves the tree mid-drag never hears the release that would end the drag.
	map.cancel_drag()
	regional.cancel_drag()
	_divider.cancel_drag()
	_world_view.cancel_drag()
	var top: Control = _world_view if _world_full or (_views_swapped and not _chart_full) else map
	var pane: Control = map if top == _world_view else _world_view
	for pair: Array in [[top, _upper], [pane, _view_frame]]:
		var node: Control = pair[0]
		var slot: Control = pair[1]
		if node.get_parent() != slot:
			node.reparent(slot, false)
		node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_upper.move_child(status_boards, _upper.get_child_count() - 1)
	_bottom_strip.visible = not _world_full and not _chart_full
	_divider.visible = _bottom_strip.visible
	command_bar.visible = not _world_full
	command_bar.set_expanded(_chart_full)
	map.visible = not _world_full
	_world_view.set_layout_state(_views_swapped and not _chart_full, _world_full)
	_world_view.rig.cut()
	_sync_overlay()
	if map.visible and map.reveal_on_return:
		# The containers assign the returning chart its actual bounds after this layout pass.
		map.finish_reveal.call_deferred()
	call_deferred("_focus_map_if_clear")


## The battle as the commander's staff would put it: the mission's running score and its tasks,
## the kills the plot has confirmed and the force's own losses.
func _battle_assessment() -> Dictionary:
	var mm := simulation.mission_manager
	if mm == null or simulation.unit_manager == null:
		return {}
	if mm.result == MissionManager.Result.RUNNING:
		var progress := {}
		for o: MissionObjective in mm.victory_objectives + mm.loss_objectives:
			if o.unlocked and not o.complete:
				progress[o] = MissionReports.progress(o, simulation.unit_manager, mm.player_faction, SimClock.sim_time)
		return {"assessment": mm.command_estimate(_reported_losses), "objectives": mm.victory_objectives,
			"loss_conditions": mm.loss_objectives, "progress": progress, "any_task": mm.victory_mode == "any",
			"kills": _reported_kills, "probable": _reported_probable.values(), "losses": _reported_losses}
	return {"assessment": mm.assessment(), "objectives": mm.victory_objectives, "kills": _kills, "losses": _losses}


## The status boards sit over the top area; while they are up the chart there draws no readouts
## under them. A chart in the bottom pane (G) is not covered.
func _sync_overlay() -> void:
	map.overlay_covered = status_boards.visible and map.get_parent() == _upper
	_sync_command_guide()


## A pane change may happen between two half-second objective updates.
func _sync_command_guide() -> void:
	if _command_guide == null:
		return
	_command_guide.visible = _command_taken and _command_guide.enabled and not _has_visible_modal() and not status_boards.visible and map.get_parent() == _upper and not _world_full
	_command_guide.position = map.global_position - global_position + Vector2(14, 14)


func _swap_views() -> void:
	_world_full = false
	_views_swapped = _chart_full or not _views_swapped
	_chart_full = false
	_arrange_views()


func _toggle_chart_full() -> void:
	_chart_full = _world_full or not _chart_full
	_world_full = false
	_arrange_views()


func _toggle_world_full() -> void:
	_world_full = not _world_full
	_arrange_views()


## The status boards (ASTABs). A board number opens that board, or closes it if it is already up.
## Opening the comms board by any route clears the message lamp (StatusBoards.comms_shown).
func _toggle_boards(board := -1) -> void:
	status_boards.toggle(board)
	if not status_boards.visible:
		_focus_map_if_clear()


## The lamp on the data display: it opens the comms board, and closes it only when it is already
## what is on screen, so a click on a lit lamp always shows the messages it is lit for.
func _on_message_lamp() -> void:
	if status_boards.showing_comms():
		if data_display.unread_alerts > 0:
			status_boards.comms.catch_up()
		else:
			_toggle_boards(StatusBoards.BOARD_COMMS)
	else:
		status_boards.open_board(StatusBoards.BOARD_COMMS)


func _build_screens() -> void:
	_library = PlatformLibrary.new()
	_library.simulation = simulation
	_library.closed.connect(_close_library)
	add_child(_library)
	_library.hide()
	_menu = ScenarioMenu.new()
	_menu.name = "ScenarioMenu"
	# Leaving a running engagement for another operation asks first, and autosaves it on the way
	# out so Saved Engagements can still bring it back.
	_menu.scenario_chosen.connect(_request_operation.bind(false))
	_menu.dismissed.connect(_hide_screens)
	_menu.editor_requested.connect(_show_editor)
	_menu.edit_copy_requested.connect(_edit_copy)
	_menu.battle_plans_requested.connect(_open_planner)
	_menu.library_requested.connect(_toggle_library)
	_menu.saves_requested.connect(_toggle_saved_engagements)
	_menu.options_requested.connect(_choose_options)
	add_child(_menu)
	_menu.hide()

	_editor = ScenarioEditor.new()
	_editor.name = "ScenarioEditor"
	_editor.battle_plans_requested.connect(_open_planner)
	# SAVE AND PLAY while an engagement runs asks as the desk does, and autosaves it first.
	_editor.play_requested.connect(_request_operation.bind(true))
	_editor.closed.connect(func() -> void:
		_show_menu()
		var saved := _editor.opened_path()
		if saved != "" and saved.begins_with(ScenarioIndex.user_root()):
			_menu.show_saved(saved))
	add_child(_editor)
	_editor.hide()
	_planner = BattlePlanner.new()
	_planner.cancelled.connect(_close_planner)
	_planner.chosen.connect(_open_draft)
	add_child(_planner)
	_planner.hide()

	_briefing = BriefingPanel.new()
	_briefing.name = "BriefingPanel"
	_briefing.mission_manager = simulation.mission_manager
	_briefing.unit_manager = simulation.unit_manager
	_briefing.start_pressed.connect(_on_briefing_start)
	_briefing.plan_pressed.connect(_on_briefing_start.bind(true))
	_briefing.report_located.connect(func(point: Vector2) -> void:
		_hide_screens()
		_show_chart_location(point))
	# RESTART on the orders board, mid-mission, asks first and autosaves the engagement it ends.
	_briefing.restart_pressed.connect(_request_restart)
	_briefing.menu_pressed.connect(_show_menu)
	_briefing.guide_toggled.connect(func(on: bool) -> void:
		_command_guide.enabled = on and _command_guide.available)
	add_child(_briefing)
	_briefing.hide()

	_report = AfterAction.new()
	_report.name = "AfterAction"
	_report.review_pressed.connect(_close_report)
	_report.restart_pressed.connect(_request_restart)
	_report.menu_pressed.connect(_show_menu)
	add_child(_report)
	status_boards.comms.replay_available = _report.can_review
	status_boards.report_review_requested.connect(_review_radio_report)
	_report.returned_to_log.connect(_restore_modal_pause_if_clear)

	_command_palette = CommandPalette.new()
	_command_palette.action_requested.connect(_run_palette_action)
	_command_palette.closed.connect(_restore_modal_pause_if_clear)
	add_child(_command_palette)
	_command_palette.hide()
	_air_operations = AirOperations.new()
	_air_operations.name = "AirOperations"
	_air_operations.simulation = simulation
	_air_operations.flight_pause = _flight_pause
	_air_operations.closed.connect(_close_air_operations)
	_air_operations.order_requested.connect(_issue_air_order)
	_air_operations.chart_pick_requested.connect(_begin_air_pick)
	map.point_picked.connect(func(pos: Vector2) -> void:
		if _mark_picking:
			_mark_picking = false
			_edit_chart_mark(pos)
			return
		if not _quick_air.is_empty():
			_finish_quick_air_pick(pos)
			return
		if _air_picking:
			_air_operations.apply_station(pos)
			_end_air_pick())
	map.contact_picked.connect(func(t: Track) -> void:
		if _engage_picking:
			_engage_picking = false
			_apply_order_to_selection(Order.attack(t))
			return
		if _air_picking:
			_air_operations.apply_target(t)
			_end_air_pick())
	map.pick_cancelled.connect(func() -> void:
		if _engage_picking:
			_engage_picking = false
			radio.advise("Engage cancelled")
			return
		if _mark_picking:
			_mark_picking = false
			return
		if not _quick_air.is_empty():
			_quick_air = {}
			radio.advise("Air tasking cancelled")
			return
		if _air_picking:
			_end_air_pick())
	_air_operations.aircraft_selected.connect(func(a: Unit) -> void:
		_close_air_operations()
		map.select_units([a])
		_show_chart_location(SubmarineComms.reported_position(a)))
	_air_operations.flight_reported.connect(func(report: Dictionary) -> void:
		_report.mark_replay_event("%s · %s · %s" % [report.callsign, report.event, report.detail], report.position, true))
	_air_operations.flight_follow_requested.connect(func(a: Unit) -> void:
		_close_air_operations()
		_world_view.follow_aircraft(a))
	_air_operations.flight_report_located.connect(func(pos: Vector2) -> void:
		_close_air_operations()
		_show_chart_location(pos))
	add_child(_air_operations)
	_air_operations.hide()
	_key_help = KeyCommands.new()
	_fleet_operations = FleetOperations.new()
	_fleet_operations.simulation = simulation
	_fleet_operations.closed.connect(_close_fleet_operations)
	_fleet_operations.selection_requested.connect(func(units: Array) -> void: map.select_units(units))
	_fleet_operations.order_requested.connect(func(order: Order) -> void:
		_apply_order_to_selection(order)
		_fleet_operations.refresh(radio.latest_text))
	_fleet_operations.formation_requested.connect(func(pattern: String) -> void:
		_apply_formation(pattern)
		_fleet_operations.refresh(radio.latest_text))
	add_child(_fleet_operations)
	_fleet_operations.hide()
	_sailing = SailingOrders.new()
	_sailing.simulation = simulation
	_sailing.closed.connect(_close_sailing)
	_sailing.order_requested.connect(_issue_sailing_order)
	_sailing.focus_requested.connect(func(ship: Unit) -> void:
		_close_sailing()
		map.reveal_platform(ship))
	add_child(_sailing)
	_sailing.hide()
	_weapon_control = WeaponControl.new()
	_weapon_control.simulation = simulation
	_weapon_control.closed.connect(_close_weapon_control)
	_weapon_control.unit_orders_requested.connect(_apply_unit_orders)
	_weapon_control.group_order_requested.connect(_issue_group_order)
	_weapon_control.target_selected.connect(func(t: Track) -> void: map.select_track(t))
	_weapon_control.weapon_selected.connect(func(spec: WeaponSpec) -> void: orders_panel.select_weapon(spec))
	_weapon_control.range_role_selected.connect(func(role: String) -> void: map.weapon_range_role = role; map.show_weapon_ranges = true)
	add_child(_weapon_control)
	_weapon_control.hide()
	orders_panel.weapon_control_requested.connect(_toggle_weapon_control)
	_key_help.name = "KeyCommands"
	_key_help.closed.connect(_restore_modal_pause_if_clear)
	add_child(_key_help)
	_key_help.hide()
	_saves = SavedEngagements.new()
	_saves.name = "SavedEngagements"
	_saves.closed.connect(_close_saved_engagements)
	_saves.save_requested.connect(func() -> void:
		var why := save_engagement(SaveGame.next_manual_slot(), "manual", "Saved %s" % SimClock.datetime_string())
		_saves.refresh()
		_saves.show_message("Saved." if why == "" else "Cannot save: " + why, why == ""))
	_saves.delete_requested.connect(func(path: String, generation: PackedByteArray) -> void:
		var why := SaveGame.remove(path, generation)
		_saves.refresh()
		if why != "":
			_saves.show_message("Cannot delete: " + why, false))
	_saves.load_requested.connect(_request_load)
	add_child(_saves)
	_saves.hide()
	_build_mark_dialog()
	_view_editor = ChartViewEditor.new()
	_view_editor.notice.connect(radio.advise)
	_pause_timer.changed.connect(radio.advise)
	_flight_pause.changed.connect(radio.advise)
	_flight_pause.triggered.connect(func() -> void:
		# A return order from a paused dialog can satisfy the watch immediately.
		if _modal_pause_captured:
			_modal_was_paused = true
			_air_operations.set_clock_context(true))
	for window: Window in [_view_editor, _pause_timer]:
		window.theme = theme
		window.visibility_changed.connect(func() -> void:
			if not window.visible:
				_restore_modal_pause_if_clear()
				call_deferred("_focus_map_if_clear"))
		add_child(window)


func _build_mark_dialog() -> void:
	_mark_dialog = ConfirmationDialog.new()
	_mark_dialog.title = "Chart mark"
	_mark_dialog.ok_button_text = "Save mark"
	_mark_dialog.exclusive = true
	_mark_dialog.theme = theme
	_mark_label = LineEdit.new()
	_mark_label.placeholder_text = "Mark label"
	_mark_label.accessibility_name = "Chart mark label"
	_mark_label.max_length = TacticalMap.MARK_LABEL_LIMIT
	_mark_label.custom_minimum_size.x = 280
	_mark_dialog.add_child(_mark_label)
	_mark_dialog.register_text_enter(_mark_label)
	_mark_remove = _mark_dialog.add_button("Remove", true, "remove")
	_mark_label.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventKey and event.is_action_pressed("ui_cancel"):
			_mark_label.accept_event()
			_mark_dialog.hide())
	_mark_label.text_changed.connect(func(label: String) -> void:
		_mark_dialog.get_ok_button().disabled = label.strip_edges().is_empty())
	_mark_dialog.confirmed.connect(func() -> void:
		var label := _mark_label.text.strip_edges()
		if not label.is_empty():
			map.chart_marks[_mark_position] = label
			map.queue_redraw())
	_mark_dialog.custom_action.connect(func(action: StringName) -> void:
		if action == &"remove":
			map.chart_marks.erase(_mark_position)
			map.queue_redraw()
			_mark_dialog.hide())
	_mark_dialog.visibility_changed.connect(func() -> void:
		if not _mark_dialog.visible:
			_restore_modal_pause_if_clear()
			call_deferred("_focus_map_if_clear"))
	add_child(_mark_dialog)


func _edit_chart_mark(world: Vector2) -> void:
	var existing := map.chart_mark_at(map.world_to_screen(world))
	_mark_position = existing if existing.is_finite() else world
	_mark_label.text = map.chart_marks.get(_mark_position, "")
	_mark_remove.visible = existing.is_finite()
	_mark_dialog.get_ok_button().disabled = _mark_label.text.is_empty()
	_begin_modal_pause(true)
	_mark_dialog.popup_centered()
	_mark_label.grab_focus()
	_mark_label.select_all()


func _open_planner() -> void:
	_planner_from_editor = _editor.visible
	_editor.hide()
	_menu.hide()
	_planner.open()


func _close_planner() -> void:
	_planner.hide()
	var previous := _editor as Control if _planner_from_editor else _menu as Control
	previous.show()
	previous.call_deferred("focus_default")


func _edit_copy(path: String) -> void:
	var draft := ScenarioLoader.load_file(path).duplicate(true)
	if draft.is_empty():
		return
	# A copy needs an independent log and a fresh file even when its source
	# is a custom mission. Keep event, unit and task identifiers untouched.
	draft["id"] = "custom_copy_" + path.get_file().get_basename().left(72)
	draft["name"] = "%s (copy)" % str(draft.get("name", "Mission"))
	draft["collection"] = "custom"
	draft.erase("order")
	_open_draft(draft, false)


func _open_draft(draft: Dictionary, play: bool) -> void:
	_planner.hide()
	var loaded := _editor.load_dict(draft, true)
	_show_editor()
	if loaded:
		_editor._set_mode(ScenarioEditor.Mode.MOVE)
	if loaded and play:
		_editor._play()


func _show_editor() -> void:
	_begin_modal_pause()
	_menu.hide()
	_briefing.hide()
	_report.hide()
	_editor.show()
	_editor.call_deferred("focus_default")


func _show_menu() -> void:
	_begin_modal_pause()
	_briefing.hide()
	_report.hide()
	_editor.hide()
	# Returning to the chart only makes sense once the player has taken command; before that it
	# would skip the briefing.
	_menu.allow_back(_command_taken)
	_menu.refresh(simulation.scenario_path, _command_taken)
	_menu.show()
	_menu.call_deferred("focus_default")


func _show_briefing() -> void:
	if not _last_report.is_empty():
		_show_debrief()
		return
	_begin_modal_pause()
	_menu.hide()
	_report.hide()
	_editor.hide()
	map.tasking_notice.acknowledge()
	map.queue_redraw()
	_briefing.set_mode(not _command_taken)
	_briefing._select_section("orders")
	_briefing.refresh()
	_briefing._guide.set_pressed_no_signal(_command_guide.enabled)
	_briefing.show()
	_briefing.call_deferred("focus_default")
	# While the commander reads the orders, the 3D pane behind them draws the opening picture
	# once, so taking command does not stall on loading its models and compiling its shaders.
	if not _command_taken and _world_view != null:
		_world_view.call_deferred("prewarm")


func _hide_screens(restore_pause := true) -> void:
	_menu.hide()
	_briefing.hide()
	_editor.hide()
	if restore_pause:
		_restore_modal_pause_if_clear()
	if not _has_visible_modal():
		call_deferred("_focus_map_if_clear")


func _on_briefing_start(paused := false) -> void:
	# The commander explicitly chose the clock state. Discard the modal snapshot.
	_hide_screens(false)
	_command_taken = true
	_modal_pause_captured = false
	_set_background_input_enabled(true)
	SimClock.set_paused(paused)
	call_deferred("_focus_map_if_clear")


func _begin_modal_pause(keep_world_visible := false) -> void:
	if not _modal_pause_captured:
		_modal_was_paused = SimClock.paused
		_modal_pause_captured = true
	SimClock.set_paused(true)
	_set_background_input_enabled(false, keep_world_visible)


func _set_background_input_enabled(enabled: bool, keep_world_visible := false) -> void:
	map.keyboard_navigation_enabled = enabled
	if not enabled:
		# The watch can finish while a chart popup is still taking input.
		if _cds_menus != null:
			_cds_menus.close()
		map.cancel_drag()
		regional.cancel_drag()
		_divider.cancel_drag()
		if _world_view != null:
			_world_view.cancel_drag()
	# The 3D pane stops rendering behind a full-screen surface; nobody can see it there.
	if _world_view != null:
		_world_view.set_suspended(not enabled and not keep_world_visible)
	var layout := $Layout as Control
	if enabled:
		for node in _background_focus_modes:
			if is_instance_valid(node):
				(node as Control).focus_mode = int(_background_focus_modes[node]) as Control.FocusMode
		_background_focus_modes.clear()
		return
	if _background_focus_modes.is_empty():
		var controls: Array[Node] = [layout]
		controls.append_array(layout.find_children("*", "Control", true, false))
		for node: Node in controls:
			var control := node as Control
			if control == null:
				continue
			_background_focus_modes[control] = control.focus_mode
			control.focus_mode = Control.FOCUS_NONE
	var owner := get_viewport().gui_get_focus_owner()
	if owner != null and (owner == layout or layout.is_ancestor_of(owner)):
		owner.release_focus()


func _has_visible_modal() -> bool:
	return _air_picking \
		or ConfirmDiscard.asking(self) != null \
		or (_mark_dialog != null and _mark_dialog.visible) \
		or (_view_editor != null and _view_editor.visible) \
		or (_pause_timer != null and _pause_timer.visible) \
		or (_menu != null and _menu.visible) \
		or (_briefing != null and _briefing.visible) \
		or (_editor != null and _editor.visible) \
		or (_planner != null and _planner.visible) \
		or (_library != null and _library.visible) \
		or (_command_palette != null and _command_palette.visible) \
		or (_air_operations != null and _air_operations.visible) \
		or (_weapon_control != null and _weapon_control.visible) \
		or (_fleet_operations != null and _fleet_operations.visible) \
		or (_sailing != null and _sailing.visible) \
		or (_key_help != null and _key_help.visible) \
		or (_saves != null and _saves.visible) \
		or (_report != null and _report.visible)


func _restore_modal_pause_if_clear() -> void:
	if not _modal_pause_captured or _has_visible_modal():
		return
	var restore := _modal_was_paused or _mission_over()
	_modal_pause_captured = false
	SimClock.set_paused(restore)
	_set_background_input_enabled(true)


func _open_flight_schedule(requested: Unit = null) -> void:
	if requested != null and not _current_flight(requested):
		radio.advise("That flight is no longer on the schedule.")
		return
	_toggle_air_operations()
	if _air_operations.visible and _air_operations.schedule.count() > 0:
		_air_operations.show_schedule(true, requested)


func _current_flight(a: Unit) -> bool:
	return FlightSchedule.event_for(a, simulation.player_faction) != null and simulation.unit_manager.units.has(a)


func _selected_flight() -> Unit:
	return map.selected[0] if map.selected.size() == 1 and _current_flight(map.selected[0]) else null


func _toggle_air_operations() -> void:
	if _air_picking:
		map.cancel_interaction_mode()  # back to the dialog the pick came from
		return
	if _air_operations.visible:
		_close_air_operations()
		return
	if _has_visible_modal():
		return
	if not _quick_air.is_empty():
		map.cancel_interaction_mode()
	_begin_modal_pause()
	_air_operations.open_for(map.selected)
	_air_operations.set_clock_context(_modal_was_paused)


func _toggle_weapon_control() -> void:
	if _weapon_control.visible:
		_close_weapon_control()
		return
	if _has_visible_modal():
		return
	_begin_modal_pause()
	_weapon_control.open_for(map.selected, map.selected_track)


func _close_weapon_control() -> void:
	_weapon_control.hide()
	_restore_modal_pause_if_clear()


## "Group attack (N rounds)..." from a contact's menu: the firing board on that contact, with the
## group budget set, so the allocation can be read before it is committed.
func _open_group_attack(t: Track, budget: int) -> void:
	if _weapon_control.visible or _has_visible_modal():
		return
	if map.selected_track != t:
		map.select_track(t)
	_begin_modal_pause()
	_weapon_control.open_for(map.selected, t, budget)


## A group attack, or its cancellation, goes to one member: one order makes one group, where the
## same order given to each hooked platform would make one group apiece. The receipt is the
## group manager's, which says who fires what and who cannot.
func _issue_group_order(lead: Unit, order: Order) -> void:
	if lead == null or not lead.alive or lead.faction != simulation.player_faction or not simulation.unit_manager.units.has(lead):
		order.receipt = "Hook your own platforms first."
		radio.advise(order.receipt)
		return
	var accepted := simulation.unit_manager.issue_order(lead, order)
	if order.receipt == "":
		order.receipt = "Group attack refused" if order.type == Order.Type.GROUP_ATTACK else "That group attack has already ended."
	elif not accepted and order.type == Order.Type.GROUP_ATTACK:
		order.receipt = "Group attack refused: " + order.receipt
	radio.flash(order.receipt, "good" if accepted else "warn", lead)
	if accepted:
		SoundFx.play("click", 0.05)
	voice.say(("attack_ack" if order.type == Order.Type.GROUP_ATTACK else "order_ack") if accepted else "order_refused", lead, {"track": order.track})
	call_deferred("_focus_map_if_clear")


func _toggle_fleet_operations() -> void:
	if _fleet_operations.visible:
		_close_fleet_operations()
		return
	if _has_visible_modal():
		return
	_begin_modal_pause()
	_fleet_operations.open_for(map.selected)


func _close_fleet_operations() -> void:
	_fleet_operations.hide()
	_restore_modal_pause_if_clear()


func _open_sailing() -> void:
	if _has_visible_modal() or _mission_over():
		return
	_begin_modal_pause()
	# Locate and Dispatch can select a different ship. A pending patrol corner
	# or Shift-click route must never carry over to that ship's next chart click.
	map.cancel_interaction_mode()
	_sailing.open_for(map.selected)


func _close_sailing() -> void:
	_sailing.dismiss()
	_restore_modal_pause_if_clear()
	call_deferred("_focus_map_if_clear")


func _issue_sailing_order(ship: Unit, order: Order) -> void:
	if not _sailing.visible or _mission_over() or ship.faction != simulation.player_faction or not simulation.unit_manager.units.has(ship):
		return
	if order.type == Order.Type.SET_DEPTH:
		if not _sailing.sample_order_allowed(ship, order.depth_m):
			return
	elif order.type not in [Order.Type.SET_SPEED, Order.Type.STOP, Order.Type.MOVE]:
		return
	var accepted := simulation.unit_manager.issue_order(ship, order)
	if not accepted:
		var reason := order.receipt if order.receipt != "" else _refusal_reason(ship, order)
		_sailing.refresh("%s declined the order. %s" % [ship.callsign, reason])
		return
	map.select_units([ship])
	var report := "%s ordered to %.1f kn" % [ship.callsign, ship.ordered_speed_kn]
	if order.type == Order.Type.SET_DEPTH:
		report = "%s sampling depth ordered at %d m." % [ship.callsign, int(order.depth_m)]
	elif order.type == Order.Type.MOVE:
		report = "%s underway to station at %.1f kn" % [ship.callsign, ship.ordered_speed_kn]
	elif order.type == Order.Type.STOP:
		report = "%s ordered to stop. Route cancelled." % ship.callsign
	radio.flash(report, "good", ship)
	SoundFx.play("click", 0.05)
	_sailing.refresh(report)


## The dialog steps aside while the commander picks on the chart; the clock stays where the dialog
## left it, and the dialog comes back with the pick (or without, on a right-click or Escape).
func _begin_air_pick(contact: bool) -> void:
	var context := _air_operations.pick_context()
	_air_operations.hide()
	_set_background_input_enabled(true)
	# set_pick_mode cancels the previous pick synchronously. Claim the new pick afterwards.
	map.set_pick_mode(contact, str(context["prompt"]), context["origin"], float(context["radius_nm"]))
	_air_picking = true
	radio.advise(str(context["prompt"]) + ". Right-click or Escape returns to Air Operations.")


func _end_air_pick() -> void:
	_air_picking = false
	if not _modal_pause_captured:
		# Nothing should have released Air Operations' pause while the chart was picking, but if
		# it was, closing the dialog must still hand back the keyboard and a paused clock.
		_modal_pause_captured = true
		_modal_was_paused = true
	SimClock.set_paused(true)
	_set_background_input_enabled(false)
	_air_operations.show()
	_air_operations.refresh()


## One gesture, one mission: the deck's best type for the job, a sensible count, radius and relief
## (AirMissionManager.quick_order). The clock is not stopped and no dialog opens.
func _issue_quick_air(base: Unit, order: Order) -> void:
	if base == null or not base.alive or order == null:
		return
	order.execution_accepted = false
	var accepted := simulation.unit_manager.issue_order(base, order)
	var spec := DataDB.platform(order.aircraft_id)
	var what := "%s %d × %s" % [AirMission.KIND_NAMES[clampi(order.mission_kind, 0, 3)], order.aircraft_count, spec.short_name if spec != null else order.aircraft_id]
	if accepted:
		radio.flash("%s: %s — %s" % [base.callsign, what, order.receipt if order.receipt != "" else "launching"], "good", base)
		voice.say("order_ack", base)
	else:
		radio.advise("%s refused: %s" % [what, order.receipt if order.receipt != "" else "the deck cannot fly it now"])


## L: every hooked aircraft in the air goes home, in one key.
func _return_selected_aircraft() -> void:
	var flying := map.selected.filter(func(u: Unit) -> bool: return u.faction == simulation.player_faction and u.airborne() and not u.returning)
	if flying.is_empty():
		radio.advise("Hook aircraft in the air to send them home")
		return
	var sent := 0
	var first: Unit
	for a: Unit in flying:
		if simulation.unit_manager.issue_order(a, Order.return_to_base()):
			if first == null:
				first = a
			sent += 1
	if first == null:
		radio.advise("No aircraft accepted the return order.")
		return
	var destination := first.recovery_base.callsign if first.recovery_base != null else "an off-map base"
	var text := "Returning to " + destination if sent == 1 else "%d aircraft returning to base" % sent
	radio.flash(text, "info", first if sent == 1 else null)
	voice.say(_return_call(first), first)


## Switching tools releases the board's pause. Cancelling a pick still returns to the board.
func _leave_air_pick_for_tool() -> void:
	if _air_picking:
		_air_picking = false
		_close_air_operations()


func _begin_quick_air_pick(base: Unit, kind: int) -> void:
	if base == null or not base.alive:
		return
	_leave_air_pick_for_tool()
	var prompt := "Click the %s station" % AirMission.KIND_LABELS[kind].to_lower()
	map.set_pick_mode(false, prompt, base.position, float(AirMissionManager.QUICK_RADIUS_NM[kind]))
	_quick_air = {"base": base, "mission": kind}
	radio.advise(prompt + ". Right-click or Escape cancels.")


func _finish_quick_air_pick(pos: Vector2) -> void:
	var base: Unit = _quick_air.get("base")
	var kind := int(_quick_air.get("mission", 0))
	_quick_air = {}
	var why: Array = []
	var order := simulation.air_mission_manager.quick_order(base, kind, pos, null, why)
	if order == null:
		radio.advise("Cannot fly it: " + (str(why[0]) if not why.is_empty() else "no aircraft ready"))
		return
	_issue_quick_air(base, order)


## "Air strike..." from a contact's menu: Air Operations, set to strike that contact.
func _open_air_strike(t: Track) -> void:
	if _air_operations.visible or _has_visible_modal():
		return
	_begin_modal_pause()
	_air_operations.open_strike(map.selected, t)
	_air_operations.set_clock_context(_modal_was_paused)


func _close_air_operations() -> void:
	_air_operations.hide()
	_restore_modal_pause_if_clear()
	call_deferred("_focus_map_if_clear")


func _issue_air_order(u: Unit, order: Order) -> void:
	if u == null or not u.alive or u.faction != simulation.player_faction or not simulation.unit_manager.units.has(u):
		_air_operations.show_receipt("That airframe or host is no longer under your command.", false)
		return
	var before := u.launch_spots_busy()
	var accepted := simulation.unit_manager.issue_order(u, order)
	var message := ""
	if order.type == Order.Type.AIR_MISSION:
		message = order.receipt if order.receipt != "" else ("Mission assigned" if accepted else "Mission refused")
		if not accepted:
			message = "Mission refused: " + message
	elif order.type == Order.Type.CANCEL_AIR_MISSION:
		message = "Mission %d cancelled: queued launches struck off, its aircraft returning." % order.mission_id if accepted else "That mission has already ended."
	elif order.type == Order.Type.RESCUE:
		message = order.receipt if order.receipt != "" else "This host cannot dispatch a rescue."
	elif order.type == Order.Type.EVACUATE:
		message = order.receipt if order.receipt != "" else "This field cannot dispatch an evacuation."
	elif order.type == Order.Type.AIRLIFT:
		message = order.receipt if order.receipt != "" else "This host cannot dispatch an airlift."
	elif order.type == Order.Type.PREPARE_AIRCRAFT:
		message = order.receipt if order.receipt != "" else "This host cannot rearm aircraft."
	elif order.type == Order.Type.LAUNCH_AIRCRAFT:
		var launched := u.launch_spots_busy() - before
		var spec := DataDB.platform(order.aircraft_id)
		message = "%s: launching %d of %d × %s. Resume time to fly the sortie." % [u.callsign, launched, order.aircraft_count, spec.short_name if spec != null else order.aircraft_id] if accepted else simulation.aviation_manager.launch_rejection_reason(u, order.aircraft_id)
	elif not accepted:
		message = "Return order rejected: " + simulation.aviation_manager.recovery_rejection_reason(u, order.recovery_base)
	elif u.recovery_base == null:
		message = "%s returning to an off-map base. Unavailable after leaving the chart." % u.callsign
	elif AviationManager.deck_closure(u.recovery_base) != "":
		message = "%s will wait at %s for a landing spot." % [u.callsign, u.recovery_base.callsign]
	else:
		message = "%s: return and land at %s. Recovery includes approach, landing, refuelling and rearming." % [u.callsign, u.recovery_base.callsign]
	if _air_operations.visible:
		_air_operations.show_receipt(message, accepted)
	radio.flash(message, "good" if accepted else "warn")
	voice.say(_ack_event(order, u) if accepted else "order_refused", u)


func _revise_chart_mission(m: AirMission, at: Vector2, radius: float) -> void:
	if m == null or not m.active or m.base == null: return
	_issue_air_order(m.base, Order.revise_air_mission(m, at, radius, m.requested, m.relief, m.auto_return, m.cap_intent, m.protected_unit, m.pursuit_nm))


func _move_escort_station(u: Unit, at: Vector2) -> void:
	if u == null or u.faction != simulation.player_faction or u.station_leader == null: return
	var leader := u.station_leader
	var axis := u.station_axis_deg if u.station_axis_deg >= 0.0 else SubmarineComms.reported_heading(leader)
	var delta := at - SubmarineComms.reported_position(leader)
	var order := Order.form_up(leader, Vector2(delta.dot(Geo.heading_to_vector(axis + 90.0)), delta.dot(Geo.heading_to_vector(axis))), u.station_axis_deg)
	order.station_label = u.station_label
	var accepted := simulation.unit_manager.issue_order(u, order)
	var receipt := order.receipt if order.receipt != "" else ("escort station revised" if accepted else "station order refused")
	radio.flash("%s: %s" % [u.callsign, receipt], "good" if accepted else "warn")
	if _receives_report(u): voice.say("order_ack" if accepted else "order_refused", u)


func _toggle_library() -> void:
	if _library.visible:
		_close_library()
	else:
		_library_previous_focus = get_viewport().gui_get_focus_owner()
		_library_returns_to_menu = _menu.visible
		_begin_modal_pause()
		if _library_returns_to_menu:
			# The gallery is a full-screen surface, so the mission menu must not remain in
			# the keyboard focus chain behind it.
			_menu.hide()
		_library.show()
		_library.call_deferred("focus_default")


func _close_library() -> void:
	_library.hide()
	if _library_returns_to_menu:
		_library_returns_to_menu = false
		_library_previous_focus = null
		_menu.show()
		_menu.call_deferred("focus_default")
		return
	_restore_modal_pause_if_clear()
	if is_instance_valid(_library_previous_focus) and _library_previous_focus.is_visible_in_tree():
		_library_previous_focus.call_deferred("grab_focus")
	_library_previous_focus = null


func _review_radio_report(time_s: float, line: String, position: Vector2) -> void:
	if _has_visible_modal() or not _report.can_review(time_s):
		return
	_begin_modal_pause()
	_report.review_radio_report(time_s, line, position)


func _close_report() -> void:
	_report.hide()
	_set_background_input_enabled(true)
	call_deferred("_focus_map_if_clear")


## The debrief again, as it stood when the mission ended (F1, the CDS menu, Actions).
func _show_debrief() -> void:
	if _last_report.is_empty():
		radio.advise("No debrief yet: the mission is still running")
		return
	if _has_visible_modal():
		return
	SimClock.set_paused(true)
	_set_background_input_enabled(false)
	_report.callv("show_report", _last_report)


func _focus_map_if_clear() -> void:
	if not _has_visible_modal() and map.focus_mode != Control.FOCUS_NONE and map.is_visible_in_tree():
		map.grab_focus()


## F7 follows the subject in the data display. A contact is looked up by its held class.
func _open_reference() -> void:
	if _library.visible:
		_close_library()
		return
	_toggle_library()
	var t := map.inspection_track()
	if t != null:
		_library.inspect_track(t, _catalogue_hint())
	elif map.selected.size() == 1:
		var u: Unit = map.selected[0]
		if u.faction == map.player_faction and u.spec != null:
			_library.inspect(u.spec.id)


## An own platform id, so a class name shared by both catalogues resolves in this mission's era.
func _catalogue_hint() -> String:
	var ref := map.reference_unit()
	return ref.spec.id if ref != null and ref.spec != null else ""


func _inspect_asset(id: String, weapon := false) -> void:
	if not _library.visible:
		_toggle_library()
	_library.inspect(id, weapon)


func _toggle_command_palette() -> void:
	if _command_palette.visible:
		_command_palette.close_palette()
		return
	# Avoid stacking a second modal over the mission selector, briefing, editor, gallery, or report.
	if _has_visible_modal():
		return
	# Snapshot action state while the mission is still in its real running/paused state. The
	# palette's modal pause is presentation-only and must not make its Pause row lie.
	var actions := _palette_actions()
	_command_palette.set_actions(actions)
	_command_palette.open_palette()
	# Open first so the palette can remember the invoking control before modal isolation releases it.
	_begin_modal_pause()


func _palette_actions() -> Array[Dictionary]:
	var controllable := _all_controllable(map.selected)
	var movable := _all_movable(map.selected)
	var has_target := map.selected_track != null
	var contacts := contact_panel.plotted_track_count()
	var radar_state := orders_panel._selection_state("radar")
	var sonar_state := orders_panel._selection_state("sonar")
	var emcon_state := orders_panel._selection_state("emcon")
	var layers := _cds_state()
	var actions: Array[Dictionary] = [
		{"id": "fleet_operations", "label": "Fleet Operations", "description": "Task-group readiness, stations and fleet orders.", "shortcut": "J", "enabled": true},
		{"id": "sailing", "label": "Sailing Orders", "description": "Review ship routes, compare arrival times and dispatch ships to mission stations.", "shortcut": "O", "enabled": not _mission_over()},
		{"id": "deploy_radar_decoys", "label": "Deploy chaff / radar countermeasures", "description": "Use one RF pack on each capable selected platform. Timing, stores and seeker type matter.", "shortcut": "D", "enabled": controllable},
		{"id": "evade", "label": "Evade detected inbound weapons", "description": "Temporary emergency maneuver, then resume the route or formation station.", "shortcut": "V", "enabled": movable},
		{"id": "resume_plan", "label": "Resume route / station", "description": "End the emergency maneuver without erasing the standing plan.", "shortcut": "", "enabled": movable},
		{"id": "chart_ruler", "label": "Chart ruler", "description": "Drag or click twice to measure. Shift-click adds a leg. Backspace removes the last point. Esc exits.", "shortcut": "Shift+B", "enabled": true, "state": "on" if map.interaction_mode == TacticalMap.InteractionMode.RULER else "off"},
		{"id": "chart_mark", "label": "Place or edit chart mark", "description": "Click the chart to label a location, or click an existing flag to edit it.", "shortcut": "Insert", "enabled": true},
		{"id": "swap_views", "label": "Swap chart and 3D view", "description": "Put the 3D view in the top area and the chart in the bottom-centre pane, or back.", "shortcut": "G", "enabled": true, "state": "3D on top" if _views_swapped else "chart on top"},
		{"id": "chart_full", "label": "Expand chart or restore panes", "description": "Give the chart the whole desk with the command keys below. Press again to return to the previous split.", "shortcut": "Shift+G", "enabled": true, "state": "on" if _chart_full and not _world_full else "off"},
		{"id": "reset_split", "label": "Reset pane heights", "description": "Restore the original pane heights. Double-clicking the divider also works.", "enabled": true},
		{"id": "observer_controls", "label": "Hide or show 3D controls", "description": "Keep watching and moving the camera. Esc restores the controls.", "shortcut": "Shift+H", "enabled": _world_full, "reason": "Open full-screen 3D with F10.", "state": "hidden" if _world_view.controls_hidden else "visible"},
		{"id": "world_full", "label": "3D view full screen", "description": "Give the 3D view the whole window; press again or Escape to return.", "shortcut": "F10", "enabled": true, "state": "on" if _world_full else "off"},
		{"id": "camera_cycle", "label": "Cycle 3D camera", "description": "Tether, fly-by, action and detached cameras in turn.", "shortcut": "" if classic_keys else "T", "enabled": true, "state": _world_view.camera_mode_name()},
		{"id": "camera_tether", "label": "Tether camera", "description": "Follow the hooked platform. Drag to orbit or choose a view from Angle.", "shortcut": "F9", "enabled": true},
		{"id": "camera_flyby", "label": "Fly-by camera", "description": "Hold a point ahead of the hooked platform and let it pass.", "shortcut": "F11", "enabled": true},
		{"id": "camera_action", "label": "Action camera", "description": "Cut to launches, hits and deck events you can see, then back.", "shortcut": "F12", "enabled": true},
		{"id": "camera_detached", "label": "Detached camera", "description": "Stop the camera where it is and watch the platform move away.", "shortcut": "F8", "enabled": true},
		{"id": "find_friendly", "label": "Find friendly unit", "description": "Search the task group by callsign, class or chart number.", "shortcut": "Shift+F", "enabled": true},
		{"id": "status_boards", "label": "Status boards", "description": "Orders, task group, track file, comms and assessment boards over the chart.", "shortcut": "A", "enabled": true, "state": "open" if status_boards.visible else "closed"},
		{"id": "battle_assessment", "label": "Battle assessment", "description": "Provisional score, reported losses and each task's state.", "shortcut": "", "enabled": true},
		{"id": "plot_move", "label": "Plot route", "description": "Arm a left-click route; Shift chains waypoints. Right-click water moves the hooked platform at once.", "shortcut": "W", "enabled": movable, "state": "armed" if map.interaction_mode == TacticalMap.InteractionMode.MOVE else "off", "reason": "Hook a deployed mobile platform first."},
		{"id": "return_to_station", "label": "Return to station", "description": "Resume the patrol, screen or air station that an investigation, attack or refuelling interrupted.", "shortcut": "S", "enabled": movable and map.selected.any(func(u: Unit) -> bool: return u.has_station()), "reason": "The hooked platforms hold no station."},
		{"id": "auto_return", "label": "Auto-return to station", "description": "Go back to station by itself once an identification, interception or attack ends. A newer order always stands.", "shortcut": "", "enabled": movable, "state": _auto_return_state(), "reason": "Hook a deployed mobile platform first."},
		{"id": "jam_contact", "label": "Jam this radar", "description": "Aim the hooked jammers at the selected contact. Other radars are left clear.", "shortcut": "", "enabled": map.selected_track != null and map.selected.any(func(u: Unit) -> bool: return UnitManager.jam_rejection(u, map.selected_track) == ""), "reason": "Hook an airborne jamming aircraft and a contact within its reach first."},
		{"id": "plot_clearance", "label": "Clear mines in an area", "description": "Click two opposite corners. Hooked mine countermeasures platforms share the box and work it in lanes.", "shortcut": "", "enabled": movable and map.selected.any(func(u: Unit) -> bool: return MineManager.capable(u)), "reason": "Hook a deployed mine countermeasures platform first."},
		{"id": "plot_patrol", "label": "Assign patrol area", "description": "Click two opposite corners of a repeating patrol circuit. Fuel and recovery still apply.", "shortcut": "Shift+W", "enabled": movable, "reason": "Hook a deployed mobile platform first."},
		{"id": "weapon_control", "label": "Weapon control", "description": "Commit mixed weapons, inspect target quality and cancel queued rounds.", "shortcut": "Shift+E", "enabled": controllable},
		{"id": "open_defence", "label": "Defence commands", "description": "Countermeasures, evasion and interceptor policy for the hooked platforms.", "shortcut": "", "enabled": controllable},
		{"id": "open_engagement", "label": "Engagement board", "description": "Weapon, salvo, range and time of flight for the hooked contact.", "shortcut": "", "enabled": controllable and has_target, "state": map.selected_track.id if has_target else "no target", "reason": "Hook a shooter and a contact first."},
		{"id": "next_contact", "label": "Next priority contact", "description": "Cycle forward through plotted contacts in the Track File’s domain filter.", "shortcut": "N", "enabled": contacts > 0, "state": "%d plotted" % contacts, "reason": "No plotted contacts match the current filters."},
		{"id": "previous_contact", "label": "Previous priority contact", "description": "Cycle backward through plotted contacts in the Track File’s domain filter.", "shortcut": "Shift+N", "enabled": contacts > 0, "state": "%d plotted" % contacts, "reason": "No plotted contacts match the current filters."},
		{"id": "previous_platform", "label": "Previous own platform", "description": "Hook the previous friendly platform on the chart.", "shortcut": ",", "enabled": true},
		{"id": "next_platform", "label": "Next own platform", "description": "Hook the next friendly platform on the chart.", "shortcut": "Tab" if classic_keys else ".", "enabled": true},
		{"id": "focus_selection", "label": "Centre on selection and target", "description": "Center one item or fit the complete shooter-target problem.", "shortcut": "C", "enabled": not map.selected.is_empty() or has_target, "reason": "Hook a platform or contact first."},
		{"id": "follow_selection", "label": "Follow selection or target", "description": "Keep the hooked contact or single hooked platform centered.", "shortcut": "F", "enabled": map.can_follow_selection(), "state": "on" if map.follow_selection else "off", "reason": "Hook one platform or a contact first."},
		{"id": "fit_fleet", "label": "Fit friendly force", "description": "Frame the force's ships and boats with sea room round them.", "shortcut": "Home", "enabled": true},
		{"id": "save_chart_view", "label": "Save chart view", "description": "Name this area and zoom level for quick recall in this engagement.", "shortcut": "Shift+Z", "enabled": true},
		{"id": "cycle_chart_view", "label": "Next saved chart view", "description": "Visit the next named view. Keep the current selection.", "shortcut": "Z", "enabled": not regional.views.saved.is_empty()},
		{"id": "previous_chart_view", "label": "Previous chart view", "description": "Return to the position and scale before a chart jump.", "shortcut": "[", "enabled": map.can_revisit_chart_view()},
		{"id": "next_chart_view", "label": "Next chart view", "description": "Go forward through the chart views you revisited.", "shortcut": "]", "enabled": map.can_revisit_chart_view(true)},
		{"id": "fit_theatre", "label": "Fit operation area", "description": "Return to the scenario's full chart extent.", "shortcut": "", "enabled": true},
		{"id": "toggle_radar", "label": "Toggle radar", "description": "Mixed or silent selections converge active; all-active selections go silent.", "shortcut": "R", "enabled": controllable and radar_state >= 0, "state": _state_name(radar_state, "off", "on"), "reason": "The selection has no controllable radar."},
		{"id": "toggle_sonar", "label": "Toggle active sonar", "description": "Mixed or passive selections converge active; all-active selections go passive.", "shortcut": "" if classic_keys else "P", "enabled": controllable and sonar_state >= 0, "state": _state_name(sonar_state, "passive", "active"), "reason": "The selection has no controllable sonar."},
		{"id": "toggle_emcon", "label": "Toggle emission control", "description": "Switch the selection between silent and free emissions.", "shortcut": "Shift+C" if classic_keys else "E", "enabled": controllable, "state": _state_name(emcon_state, "free", "silent"), "reason": "Hook a controllable platform first."},
		{"id": "symbols", "label": "NTDS or graphic symbols", "description": "Cycle NTDS symbols and small, medium and large graphic symbols.", "shortcut": "" if classic_keys else "Tab", "enabled": true, "state": ["NTDS", "small", "medium", "large"][clampi(int(layers.get("symbol_mode", 0)), 0, 3)]},
		{"id": "toggle_leaders", "label": "Velocity leaders", "description": "Speed-scaled course lines on every symbol.", "shortcut": "Shift+V", "enabled": true, "state": _on_off(layers, "leaders")},
		{"id": "toggle_track_numbers", "label": "Track numbers", "description": "Four-digit track numbers beside the symbols.", "shortcut": "Shift+K", "enabled": true, "state": _on_off(layers, "track_numbers")},
		{"id": "toggle_tags", "label": "Tags", "description": "Names and classifications under the track numbers.", "shortcut": "Shift+I", "enabled": true, "state": _on_off(layers, "tags")},
		{"id": "toggle_coverage", "label": "Sensor coverage shading", "description": "Light the chart where your radars and sonars reach, dark beyond them.", "shortcut": "Shift+F4", "enabled": true, "state": _on_off(layers, "coverage")},
		{"id": "toggle_sensors", "label": "Sensor rings", "description": "Detection ranges for the current selection.", "shortcut": "F4", "enabled": true, "state": _on_off(layers, "sensors")},
		{"id": "toggle_trails", "label": "Track trails", "description": "Recent movement history.", "shortcut": "F5", "enabled": true, "state": _on_off(layers, "trails")},
		{"id": "toggle_relief", "label": "Relief shading", "description": "Hill-shading on land and sea floor.", "shortcut": "F6", "enabled": true, "state": _on_off(layers, "relief")},
		{"id": "toggle_latlon", "label": "Lat/long readout", "description": "Cursor position at the bottom left of the chart.", "shortcut": "Ctrl+L", "enabled": true, "state": _on_off(layers, "latlon")},
		{"id": "toggle_scale", "label": "Scale bar", "description": "Nautical-mile scale at the bottom left of the chart.", "shortcut": "Ctrl+S", "enabled": true, "state": _on_off(layers, "scale")},
		{"id": "radar_coverage", "label": "Radar coverage on the regional map", "description": "Shade what your radiating radars cover.", "shortcut": "Shift+L", "enabled": true, "state": _on_off(layers, "radar_coverage")},
		{"id": "toggle_graticule", "label": "Graticule", "description": "Latitude and longitude lines on the chart.", "shortcut": "", "enabled": true, "state": _on_off(layers, "graticule")},
		{"id": "toggle_key", "label": "Symbol key", "description": "The NTDS symbol key.", "shortcut": "F2", "enabled": true, "state": _on_off(layers, "key")},
		{"id": "range_circle", "label": "Range circle", "description": "Draw a circle from the selected platform to the cursor. Choose again to fix it, then clear it.", "shortcut": "" if classic_keys else "B", "enabled": true},
		{"id": "pause_timer", "label": "Set pause timer", "description": "Pause automatically after an interval of game time.", "shortcut": "Shift+T", "enabled": not _mission_over(), "state": PauseTimer.format_time(ceili(_pause_timer.remaining())) if _pause_timer.armed() else "off"},
		{"id": "clear_flight_pause", "label": "Clear flight pause", "description": "Cancel the flight pause set in the F3 schedule.", "enabled": _flight_pause.armed(), "state": _flight_pause.caption()},
		{"id": "clear_pause_timer", "label": "Clear pause timer", "description": "Cancel the scheduled pause.", "enabled": _pause_timer.armed()},
		{"id": "toggle_pause", "label": "Pause or resume time", "description": "Stop or resume simulation time without changing acceleration.", "shortcut": "P" if classic_keys else "Space", "enabled": true, "state": "paused" if SimClock.paused else "running"},
		{"id": "debrief", "label": "Debrief", "description": "Review the after-action report and replay the chart once the mission ends.", "shortcut": "F1", "enabled": not _last_report.is_empty(), "reason": "The mission is still running."},
		{"id": "briefing", "label": "Orders and briefing", "description": "Objectives, failure conditions, environment and controls.", "shortcut": "F1", "enabled": true},
		{"id": "library", "label": "Reference", "description": "Platforms and weapons, with models; opens on a hooked contact's class once it is classified.", "shortcut": "F7", "enabled": true},
		{"id": "flight_schedule", "label": "Flight schedule", "description": "Find a flight, check fuel and set a pause on the next report.", "shortcut": "Shift+F3", "enabled": true},
		{"id": "air_operations", "label": "Air operations: launch and recover", "description": "Select aircraft types, manage sorties, and choose a carrier or airfield for landing.", "shortcut": "F3", "enabled": true},
		{"id": "quicksave", "label": "Quicksave", "description": "Save the engagement to the quicksave slot.", "shortcut": "Ctrl+Shift+S", "enabled": save_refusal() == "", "reason": save_refusal()},
		{"id": "quickload", "label": "Quickload", "description": "Return to the quicksave.", "shortcut": "Ctrl+Shift+L", "enabled": FileAccess.file_exists(SaveGame.slot_path(SaveGame.QUICKSAVE)), "reason": "No quicksave yet."},
		{"id": "saved_engagements", "label": "Saved engagements", "description": "Save, load or delete engagements, including the autosave history.", "shortcut": "Ctrl+Shift+O", "enabled": true},
		{"id": "key_commands", "label": "Key commands", "description": "Every keyboard command on one board.", "shortcut": "H", "enabled": true},
		{"id": "missions", "label": "Missions", "description": "The operations desk.", "shortcut": "M", "enabled": true},
		{"id": "editor", "label": "Scenario editor", "description": "Build or change an operation.", "shortcut": "Ctrl+E", "enabled": true},
		{"id": "restart", "label": "Restart mission", "description": "Start this operation again (asks first and autosaves the engagement).", "shortcut": "Ctrl+F10", "enabled": true},
		{"id": "sound", "label": "Sound on or off", "description": "Mute or restore the game's sounds.", "shortcut": "Ctrl+M", "enabled": true, "state": "on" if SoundFx.enabled else "off"},
		{"id": "voice", "label": "Crew voice", "description": "Short crew reports over the radio.", "shortcut": "", "enabled": true, "state": "on" if voice.enabled else "off"},
		{"id": "ambient", "label": "Ambient sea and machinery", "description": "Sea wash by sea state and the hooked platform's engine or rotor.", "shortcut": "", "enabled": true, "state": "on" if SoundFx.ambient_enabled else "off"},
		{"id": "intercept_inbound", "label": "Engage inbound weapons", "description": "Fire interceptors from the hooked ships at the inbound rounds they hold, or from every ship of the force when no missile-defence ship is hooked. With manual missile defence the area SAMs fire only on this order; close-in guns and point-defence missiles answer by themselves.", "shortcut": "X", "enabled": true},
		{"id": "preset_normal", "label": "Gameplay: Normal", "description": GameOptions.preset_description(GameOptions.NORMAL) + ".", "shortcut": "", "enabled": true, "state": "selected" if options.preset() == GameOptions.NORMAL else ""},
		{"id": "preset_classic", "label": "Gameplay: Classic", "description": GameOptions.preset_description(GameOptions.CLASSIC) + ".", "shortcut": "", "enabled": true, "state": "selected" if options.preset() == GameOptions.CLASSIC else ""},
	]
	for key: String in ["ceiling", "manual_defence", "engage_on_id", "submarine_comms", "air_initiative", "auto_array", "assume_fast_air"]:
		actions.append({"id": "option_" + key, "label": GameOptions.option_text(key), "description": GameOptions.option_tooltip(key), "shortcut": "", "enabled": true, "state": "on" if options.option_on(key) else "off"})
	for mode: String in ObserverQuality.LABELS:
		actions.append({"id": ObserverQuality.ACTION_PREFIX + mode, "label": "3D quality · " + ObserverQuality.LABELS[mode], "description": ObserverQuality.HINTS[mode], "shortcut": "", "enabled": true, "state": "selected" if _world_view.quality.mode == mode else ""})
	for percent: int in InterfaceScale.PERCENTAGES:
		actions.append({"id": "ui_scale_%d" % percent, "label": "Interface size: %d%%" % percent, "description": "Scale text, chart labels and controls together.", "shortcut": "", "enabled": true, "state": "selected" if InterfaceScale.percent == percent else ""})
	var ladder := SimClock.speeds()
	for i in ladder.size():
		actions.append({"id": "speed_%d" % i, "label": "Set time to %s" % SimClock.speed_text(ladder[i]), "description": "Set simulation acceleration; time remains paused until resumed." + (" The ceiling." if i == ladder.size() - 1 and ladder.size() < SimClock.SPEEDS.size() else ""), "shortcut": "" if classic_keys else str(i + 1), "enabled": true, "state": "selected" if SimClock.speed_index == i else ""})
	return actions


## "on", "off" or "mixed" across the hooked own platforms.
func _auto_return_state() -> String:
	var on := 0
	var total := 0
	for u: Unit in map.selected:
		if u.faction == simulation.player_faction and u.alive:
			total += 1
			if u.auto_return:
				on += 1
	return "off" if on == 0 else "on" if on == total else "mixed"


static func _on_off(state: Dictionary, key: String) -> String:
	return "on" if bool(state.get(key, false)) else "off"


## What the chart and the regional map are currently showing, for the menus' check marks.
func _cds_state() -> Dictionary:
	var state := {"symbol_mode": map.symbol_mode, "radar_coverage": regional.show_radar_coverage, "sound": SoundFx.enabled, "voice": voice.enabled, "ambient": SoundFx.ambient_enabled,
		"options": options, "debrief": not _last_report.is_empty(), "classic_keys": classic_keys,
		"observer_quality": _world_view.quality.mode, "chart_full": _chart_full}
	for layer in ["leaders", "track_numbers", "tags", "trails", "relief", "latlon", "scale", "sensors", "coverage", "graticule", "key", "weapon_ranges"]:
		state[layer] = map.has_layer(layer)
	state.merge(CommandBar.filter_state(map))
	return state


func _state_name(state: int, off_name: String, on_name: String) -> String:
	if state < 0:
		return "unavailable"
	if state == 2:
		return "mixed"
	return on_name if state == 1 else off_name


func _run_palette_action(id: String) -> void:
	if id.begins_with(ObserverQuality.ACTION_PREFIX):
		var mode := id.trim_prefix(ObserverQuality.ACTION_PREFIX)
		if ObserverQuality.LABELS.has(mode):
			_world_view.set_quality(mode)
		return
	if id.begins_with("ui_scale_"):
		InterfaceScale.apply(get_window(), int(id.trim_prefix("ui_scale_")))
		return
	if id == "classic_keys":
		set_classic_keys(not classic_keys)
		radio.advise("Classic keys %s: H lists them" % ("on" if classic_keys else "off"))
		return
	if id.begins_with("camera_") and _chart_full and not _world_full:
		_toggle_chart_full()
	match id:
		"guide_aircraft":
			var aircraft := _command_guide.aircraft(simulation.unit_manager)
			if aircraft != null:
				map.select_units([aircraft])
				map.center_on_selection()
		"groups_menu", "orders_menu", "chart_menu", "time_menu", "options_menu":
			var button: Button = command_bar.buttons[id]
			var items: Array
			match id:
				"groups_menu":
					items = SelectionGroups.menu_items(_control_groups, map)
				"orders_menu":
					items = _orders_items(_selected_flight())
				"chart_menu":
					items = CommandBar.chart_items(map, _chart_full, regional.views)
				"time_menu":
					if _world_full:
						button = _world_view.watch.buttons.time_menu
					items = CommandBar.time_items()
					items.append_array(_pause_timer.menu_items(_mission_over()))
					if _flight_pause.armed():
						items.append(CdsMenus.item("Clear flight pause · " + _flight_pause.caption(), {"kind": "palette", "id": "clear_flight_pause"}))
				"options_menu":
					items = CdsMenus.options_items(_cds_state())
			_cds_menus.open(items, button.get_global_rect().position + Vector2(0, button.size.y))
			map.menu_open = true
		"preset_normal", "preset_classic":
			_choose_options(GameOptions.preset_named(id.trim_prefix("preset_"), options.voice, options.ambient))
		"option_ceiling", "option_manual_defence", "option_engage_on_id", "option_submarine_comms", "option_air_initiative", "option_auto_array", "option_assume_fast_air":
			_choose_options(options.toggled(id.trim_prefix("option_")))
		"intercept_inbound":
			_apply_order_to_selection(Order.intercept())
		"chart_ruler":
			_toggle_chart_tool(TacticalMap.InteractionMode.RULER)
		"save_chart_view":
			_edit_view("")
		"cycle_chart_view":
			_recall_view(regional.views.next_slot(map))
		"chart_mark":
			_leave_air_pick_for_tool()
			if _has_visible_modal():
				return
			map.set_pick_mode(false, "Place or edit chart mark", Vector2.INF, 0.0, "Chart mark")
			_mark_picking = true
		"fleet_operations":
			_toggle_fleet_operations()
		"sailing":
			_open_sailing()
		"deploy_radar_decoys":
			_apply_order_to_selection(Order.deploy_countermeasures("radar"))
		"evade":
			_apply_order_to_selection(Order.evade())
		"resume_plan":
			_apply_order_to_selection(Order.resume_plan())
		"swap_views":
			_swap_views()
		"chart_full":
			_toggle_chart_full()
		"reset_split":
			_divider.set_split()
		"message_lamp":
			_on_message_lamp()
		"observer_controls":
			if _world_full:
				_world_view.set_controls_hidden(not _world_view.controls_hidden)
			else:
				radio.advise("Open full-screen 3D with F10 to hide the controls.")
		"world_full":
			_toggle_world_full()
		"camera_cycle":
			_world_view.cycle_camera_mode()
		"camera_tether":
			_world_view.set_camera_mode(WorldView.CAM_TETHER)
		"camera_flyby":
			_world_view.set_camera_mode(WorldView.CAM_FLYBY)
		"camera_action":
			_world_view.set_camera_mode(WorldView.CAM_ACTION)
		"camera_detached":
			_world_view.set_camera_mode(WorldView.CAM_DETACHED)
		"find_friendly":
			if _world_full:
				_toggle_world_full()
			status_boards.open_board(StatusBoards.BOARD_TASK_GROUP)
			unit_panel.find_unit()
		"status_boards":
			_toggle_boards()
		"battle_assessment":
			_toggle_boards(StatusBoards.BOARD_ASSESSMENT)
		"plot_move":
			_toggle_chart_tool(TacticalMap.InteractionMode.MOVE)
		"plot_patrol":
			_toggle_chart_tool(TacticalMap.InteractionMode.PATROL)
		"jam_contact":
			var target := map.selected_track
			_apply_unit_orders(map.selected.filter(func(u: Unit) -> bool: return UnitManager.jam_rejection(u, target) == "").map(func(u: Unit) -> Array: return [u, Order.jam(target)]))
		"plot_clearance":
			if map.interaction_mode == TacticalMap.InteractionMode.PATROL:
				map.cancel_interaction_mode()
			else:
				_toggle_chart_tool(TacticalMap.InteractionMode.PATROL)
				if map.interaction_mode == TacticalMap.InteractionMode.PATROL:
					map.set_patrol_mode(true, true)
		"return_to_station":
			_apply_order_to_selection(Order.return_to_station())
		"quicksave":
			quicksave()
		"quickload":
			quickload()
		"saved_engagements":
			_toggle_saved_engagements()
		"auto_return":
			_apply_order_to_selection(Order.set_auto_return(_auto_return_state() != "on"))
		"weapon_control":
			_toggle_weapon_control()
		"open_engagement":
			status_boards.open_board(StatusBoards.BOARD_ORDERS)
			orders_panel.open_engagement(true)
		"open_defence":
			status_boards.open_board(StatusBoards.BOARD_ORDERS)
			orders_panel._tabs.current_tab = 4
		"next_contact":
			_cycle_priority_track(1)
		"previous_contact":
			_cycle_priority_track(-1)
		"previous_platform", "next_platform":
			_cycle_platform(-1 if id == "previous_platform" else 1)
		"follow_selection":
			map.set_follow_selection(not map.follow_selection)
		"focus_selection", "fit_fleet", "fit_theatre", "chart_zoom_in", "chart_zoom_out", "previous_chart_view", "next_chart_view":
			if _world_full:
				map.reveal_on_return = false
				_reveal_chart()
				# The containers have not laid out the restored panes yet.
				_navigate_chart.call_deferred(id)
			else:
				_navigate_chart(id)
		"toggle_radar":
			_toggle_radar_on_selection()
		"toggle_sonar":
			_toggle_sonar_on_selection()
		"toggle_emcon":
			_toggle_emcon_on_selection()
		"symbols":
			map.cycle_symbol_mode()
		"toggle_leaders":
			map.toggle_layer("leaders")
		"toggle_track_numbers":
			map.toggle_layer("track_numbers")
		"toggle_tags":
			map.toggle_layer("tags")
		"toggle_sensors":
			map.toggle_layer("sensors")
		"toggle_coverage":
			radio.advise("Sensor coverage shading %s" % ("on" if map.toggle_layer("coverage") else "off"))
		"toggle_trails":
			map.toggle_layer("trails")
		"toggle_relief":
			map.toggle_layer("relief")
		"toggle_latlon":
			map.toggle_layer("latlon")
		"toggle_scale":
			map.toggle_layer("scale")
		"toggle_graticule":
			map.toggle_layer("graticule")
		"toggle_key":
			map.toggle_layer("key")
		"radar_coverage":
			regional.toggle_radar_coverage()
		"range_circle":
			map.toggle_range_circle()
		"pause_timer":
			if not _mission_over():
				_begin_modal_pause(true)
				_pause_timer.open_timer()
		"clear_pause_timer":
			_pause_timer.clear_timer()
		"clear_flight_pause":
			_flight_pause.cancel()
		"toggle_pause":
			_toggle_pause()
		"briefing":
			_show_briefing()
		"debrief":
			_show_debrief()
		"library":
			_open_reference()
		"air_operations":
			_toggle_air_operations()
		"flight_schedule":
			_open_flight_schedule(_selected_flight())
		"key_commands":
			_show_key_commands()
		"missions":
			_show_menu()
		"editor":
			_show_editor()
		"restart":
			_request_restart()
		"sound":
			var sound_on: bool = SoundFx.toggle()
			if not sound_on:
				voice.stop()
			radio.advise("Sound %s" % ("on" if sound_on else "off"))
		"voice", "ambient":
			# Both are gameplay options too: a change goes through the options, so the preset chip
			# says CUSTOM when Classic's crew and sea are turned off. The voice flips from what the
			# menus show, the crew as heard: a system that cannot speak says why when asked again.
			var o := options.duplicate_options()
			if id == "voice":
				o.voice = not voice.enabled
			else:
				o.ambient = not options.ambient
			_choose_options(o)
		"actions":
			_toggle_command_palette()
		_:
			if id.begins_with("speed_"):
				_set_time_scale(int(id.trim_prefix("speed_")))


## Godot Web queues keys for the next frame but dispatches mouse releases
## immediately. An Escape pressed first has to cancel the drag before that
## release. Leave all other keys and ordinary Escape to the engine.
func _web_drag_key(args: Array) -> void:
	var event: JavaScriptObject = args[0]
	if event.key == "Escape" and not event.repeat and _cancel_pointer_drag():
		event.preventDefault()
		event.stopImmediatePropagation()


func _cancel_pointer_drag() -> bool:
	if _has_visible_modal() or _cds_menus.is_open():
		return false
	if _divider.drag_pending():
		_divider.cancel_drag()
	elif _world_view.drag_pending():
		_world_view.cancel_drag()
	elif regional.drag_pending():
		regional.cancel_drag()
	elif map.drag_pending():
		map.cancel_interaction_mode()
	else:
		return false
	return true


## Space is the pause key on the command deck (under the Classic keys it hooks the platform on the
## radio). It is taken here, before the GUI sees it, because a focused button also answers Space:
## pausing just after clicking ENGAGE would fire again. Tab is taken here too (NTDS or graphic
## symbols), before the GUI spends it on focus navigation. Text fields and the full-screen
## surfaces keep both keys.
func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	# A modifier can still be down from starting a box selection or zoom.
	if k.keycode == KEY_ESCAPE and _cancel_pointer_drag():
		get_viewport().set_input_as_handled()
		return
	# Actions opens from anywhere, including from inside a search field.
	if k.keycode == KEY_K and (k.meta_pressed or k.ctrl_pressed) and not _editor.visible:
		_toggle_command_palette()
		get_viewport().set_input_as_handled()
		return
	# The library focuses its search field on opening, and a focused field swallows Escape.
	if k.keycode == KEY_ESCAPE and _library.visible and not _command_palette.visible:
		_close_library()
		get_viewport().set_input_as_handled()
		return
	var focus := get_viewport().gui_get_focus_owner()
	if _report.visible and _report.replay_key(k):
		get_viewport().set_input_as_handled()
		return
	# The debrief opens with its first button focused, and Space is the key a commander has under
	# his hand as the mission ends: it must not dismiss the report unread. Enter still presses.
	if k.keycode == KEY_SPACE and _report.visible and not (focus is LineEdit or focus is TextEdit):
		get_viewport().set_input_as_handled()
		return
	if (k.keycode != KEY_SPACE and k.keycode != KEY_TAB) or _has_visible_modal():
		return
	if focus is LineEdit or focus is TextEdit:
		return
	if k.keycode == KEY_SPACE:
		if classic_keys:
			_hook_speaker()
		else:
			_toggle_pause()
	elif not map.menu_open and not status_boards.visible and (focus == null or focus == map) and not (k.ctrl_pressed or k.meta_pressed or k.alt_pressed or k.shift_pressed):
		# Classic Tab follows the observer too. A status board still owns its focus order.
		if classic_keys and (_world_full or map.is_visible_in_tree()):
			_cycle_platform(1)
		elif not classic_keys and map.is_visible_in_tree():
			map.cycle_symbol_mode()
		else:
			return
	else:
		return
	get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode == KEY_K and (k.meta_pressed or k.ctrl_pressed):
		_toggle_command_palette()
		get_viewport().set_input_as_handled()
		return
	# Full-screen surfaces own the keyboard. Their close shortcuts are handled here, but map and
	# time hotkeys cannot leak through and change a mission behind a modal.
	if _command_palette.visible:
		return
	if _mark_dialog.visible or _view_editor.visible or _pause_timer.visible:
		return
	if _key_help.visible:
		_key_help.close()
		get_viewport().set_input_as_handled()
		return
	if _saves.visible:
		if k.keycode == KEY_ESCAPE or (k.keycode == KEY_O and k.shift_pressed and (k.ctrl_pressed or k.meta_pressed)):
			_close_saved_engagements()
			get_viewport().set_input_as_handled()
		return
	if _weapon_control.visible:
		if k.keycode == KEY_ESCAPE or (k.keycode == KEY_E and k.shift_pressed):
			_close_weapon_control()
			get_viewport().set_input_as_handled()
		return
	if _sailing.visible:
		if k.keycode in [KEY_O, KEY_ESCAPE]:
			_close_sailing()
			get_viewport().set_input_as_handled()
		return
	if _fleet_operations.visible:
		if k.keycode in [KEY_J, KEY_ESCAPE]:
			_close_fleet_operations()
			get_viewport().set_input_as_handled()
		return
	if _air_operations.visible:
		if k.keycode == KEY_F3 and k.shift_pressed:
			_air_operations.show_schedule(not _air_operations.schedule.visible, _selected_flight())
			get_viewport().set_input_as_handled()
		elif k.keycode in [KEY_F3, KEY_ESCAPE]:
			_close_air_operations()
			get_viewport().set_input_as_handled()
		return
	if _library.visible:
		if k.keycode in [KEY_F7, KEY_ESCAPE]:
			_close_library()
			get_viewport().set_input_as_handled()
		return
	if _planner.visible:
		if k.keycode == KEY_ESCAPE:
			_close_planner()
			get_viewport().set_input_as_handled()
		return
	if _editor.visible:
		if k.keycode == KEY_ESCAPE or (k.keycode == KEY_E and (k.ctrl_pressed or k.meta_pressed)):
			_show_menu()
			get_viewport().set_input_as_handled()
		return
	if _menu.visible:
		if k.keycode == KEY_F7:
			_toggle_library()
			get_viewport().set_input_as_handled()
		elif k.keycode in [KEY_M, KEY_ESCAPE] and _command_taken:
			_hide_screens()
			get_viewport().set_input_as_handled()
		elif k.keycode == KEY_E and (k.ctrl_pressed or k.meta_pressed):
			_show_editor()
			get_viewport().set_input_as_handled()
		elif (k.ctrl_pressed or k.meta_pressed) and k.shift_pressed and k.keycode in [KEY_L, KEY_O]:
			# The desk is where a reloaded browser tab or a fresh start lands, so the saves open
			# from here too. The radio is hidden behind the desk: with no quicksave to load, show
			# the list, which says so.
			if k.keycode == KEY_L and FileAccess.file_exists(SaveGame.slot_path(SaveGame.QUICKSAVE)):
				quickload()
			else:
				_toggle_saved_engagements()
			get_viewport().set_input_as_handled()
		return
	if _briefing.visible:
		if k.keycode in [KEY_F1, KEY_ESCAPE]:
			if _command_taken:
				_hide_screens()
			else:
				_show_menu()
		elif k.keycode == KEY_M and not (k.ctrl_pressed or k.meta_pressed):
			_show_menu()
		elif k.keycode == KEY_F10 and (k.ctrl_pressed or k.meta_pressed):
			_request_restart()
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if _report.visible:
		if k.keycode in [KEY_ESCAPE, KEY_F1]:
			if not _report.back_to_report():
				_close_report()
		elif k.keycode == KEY_F10 and (k.ctrl_pressed or k.meta_pressed):
			_request_restart()
		elif k.keycode == KEY_M:
			_show_menu()
		else:
			return
		get_viewport().set_input_as_handled()
		return
	# A focused text field owns the keyboard: its editing chords (Ctrl+A, Ctrl+arrow) must not
	# double as chart commands. Escape and the function keys are not text and still answer.
	var focus := get_viewport().gui_get_focus_owner()
	if (focus is LineEdit or focus is TextEdit) and k.keycode != KEY_ESCAPE and not (k.keycode >= KEY_F1 and k.keycode <= KEY_F12):
		return
	if classic_keys and _classic_key(k):
		get_viewport().set_input_as_handled()
		return
	if (k.ctrl_pressed or k.meta_pressed) and k.shift_pressed and k.keycode in [KEY_S, KEY_L, KEY_O]:
		# Checked before the Ctrl table: Ctrl+S alone is the scale bar, Ctrl+L the lat-long readout.
		if not (_menu.visible or _editor.visible or _briefing.visible or _report.visible):
			match k.keycode:
				KEY_S: quicksave()
				KEY_L: quickload()
				KEY_O: _toggle_saved_engagements()
			get_viewport().set_input_as_handled()
			return
	if k.ctrl_pressed or k.meta_pressed:
		if k.keycode >= KEY_1 and k.keycode <= KEY_9:
			_store_control_group(k.keycode - KEY_0)
			get_viewport().set_input_as_handled()
			return
		match k.keycode:
			KEY_L:
				_run_palette_action("toggle_latlon")
			KEY_S:
				_run_palette_action("toggle_scale")
			KEY_M:
				_run_palette_action("sound")
			KEY_E:
				_show_editor()
			KEY_F10:
				_request_restart()
			_:
				return
		get_viewport().set_input_as_handled()
		return
	if k.alt_pressed and k.keycode >= KEY_1 and k.keycode <= KEY_9:
		_recall_control_group(k.keycode - KEY_0)
		get_viewport().set_input_as_handled()
		return
	if k.shift_pressed:
		match k.keycode:
			KEY_F3:
				_run_palette_action("flight_schedule")
			KEY_H:
				_run_palette_action("observer_controls")
			KEY_T:
				_run_palette_action("pause_timer")
			KEY_Z:
				_run_palette_action("save_chart_view")
			KEY_B:
				_run_palette_action("chart_ruler")
			KEY_G:
				_toggle_chart_full()
			KEY_W:
				_run_palette_action("plot_patrol")
			KEY_E:
				_toggle_weapon_control()
			KEY_R:
				map.toggle_layer("weapon_ranges")
			KEY_V:
				map.toggle_layer("leaders")
			KEY_K:
				map.toggle_layer("track_numbers")
			KEY_I:
				map.toggle_layer("tags")
			KEY_N:
				_cycle_priority_track(-1)
			KEY_F:
				_run_palette_action("find_friendly")
			KEY_F4:
				_run_palette_action("toggle_coverage")
			KEY_L:
				_run_palette_action("radar_coverage")
			_:
				return
		get_viewport().set_input_as_handled()
		return
	match k.keycode:
		KEY_O:
			_open_sailing()
		KEY_J:
			_toggle_fleet_operations()
		KEY_D:
			_run_palette_action("deploy_radar_decoys")
		KEY_V:
			_run_palette_action("evade")
		KEY_G:
			_swap_views()
		KEY_W:
			_run_palette_action("plot_move")
		KEY_T:
			_run_palette_action("camera_cycle")
		KEY_F8:
			_run_palette_action("camera_detached")
		KEY_F9:
			_run_palette_action("camera_tether")
		KEY_F11:
			_run_palette_action("camera_flyby")
		KEY_F12:
			_run_palette_action("camera_action")
		KEY_F10:
			_toggle_world_full()
		KEY_A:
			_toggle_boards()
		KEY_H:
			_show_key_commands()
		KEY_M:
			_show_menu()
		KEY_B:
			map.toggle_range_circle()
		KEY_COMMA, KEY_PERIOD:
			_cycle_platform(-1 if k.keycode == KEY_COMMA else 1)
		KEY_Z:
			_run_palette_action("cycle_chart_view")
		KEY_INSERT:
			_run_palette_action("chart_mark")
		KEY_F3:
			_toggle_air_operations()
		KEY_F7:
			_open_reference()
		KEY_SPACE:
			_toggle_pause()
		KEY_BACKSPACE:
			if not map.is_visible_in_tree() or map.interaction_mode != TacticalMap.InteractionMode.RULER or status_boards.visible:
				return
			map.undo_ruler_point()
		KEY_ESCAPE:
			if status_boards.visible:
				status_boards.close_boards()
			elif _world_view.controls_hidden:
				_world_view.set_controls_hidden(false)
			elif _world_full:
				_toggle_world_full()
			elif not map.cancel_interaction_mode():
				if _chart_full:
					_toggle_chart_full()
				else:
					map.clear_selection()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
			_set_time_scale(k.keycode - KEY_1)
		KEY_F2:
			map.toggle_layer("key")
		KEY_F4:
			map.toggle_layer("sensors")
		KEY_F5:
			map.toggle_layer("trails")
		KEY_F6:
			map.toggle_layer("relief")
		KEY_R:
			_toggle_radar_on_selection()
		KEY_P:
			_toggle_sonar_on_selection()
		KEY_E:
			_toggle_emcon_on_selection()
		KEY_F:
			map.set_follow_selection(not map.follow_selection)
		KEY_N:
			_cycle_priority_track(1)
		KEY_S:
			_run_palette_action("return_to_station")
		KEY_X:
			_run_palette_action("intercept_inbound")
		KEY_F1:
			# Once the mission has ended its board is the debrief.
			if _last_report.is_empty():
				_show_briefing()
			else:
				_show_debrief()
		KEY_HOME:
			_run_palette_action("fit_fleet")
		KEY_BRACKETLEFT, KEY_BRACKETRIGHT:
			_run_palette_action("next_chart_view" if k.keycode == KEY_BRACKETRIGHT else "previous_chart_view")
		KEY_C:
			_run_palette_action("focus_selection")
		KEY_L:
			_return_selected_aircraft()
		_:
			return
	get_viewport().set_input_as_handled()


## The Classic key layout's own keys, read before the default ones. True when the key was one of
## them; every other key falls through to the default layout unchanged.
func _classic_key(k: InputEventKey) -> bool:
	if k.ctrl_pressed or k.meta_pressed or k.alt_pressed:
		return false
	if k.shift_pressed:
		match k.keycode:
			KEY_C:
				_toggle_emcon_on_selection()
			KEY_1, KEY_2, KEY_3:
				_speed_step(k.keycode - KEY_0)
			KEY_7, KEY_8, KEY_9:
				_height_step(k.keycode - KEY_7)
			_:
				return false
		return true
	# The number row picks groups, as it did in the old games; T is the time key.
	if k.keycode >= KEY_1 and k.keycode <= KEY_9:
		_recall_control_group(k.keycode - KEY_0)
		return true
	match k.keycode:
		KEY_P:
			_toggle_pause()
		KEY_T:
			_set_time_scale((SimClock.speed_index + 1) % SimClock.speeds().size())
		KEY_B:
			_return_selected_aircraft()
		KEY_E:
			_toggle_engage_cursor()
		_:
			return false
	return true


## Classic E: the engage cursor. The next contact clicked is attacked by every hooked own
## platform, as a right-click on a hostile is; E again or Escape puts the cursor away.
func _toggle_engage_cursor() -> void:
	if _engage_picking:
		map.cancel_interaction_mode()
		return
	if _air_picking or not _quick_air.is_empty():
		return
	if not map.selected.any(func(u: Unit) -> bool: return u.faction == simulation.player_faction and u.alive):
		radio.advise("Hook a platform to engage with, then press E")
		return
	map.set_pick_mode(true, "Engage: click a contact (E or Esc cancels)")
	_engage_picking = true


## Classic Space: hooks the platform heard last on the radio, or the contact it reported.
func _hook_speaker() -> void:
	var speaker := radio.last_speaker
	var u := speaker as Unit
	if u != null and u.alive and u.faction == simulation.player_faction and u.is_aircraft() and not u.in_flight():
		# Recovery reports are spoken by the aircraft after it has gone
		# below decks. Hook its receiving ship or field if still available.
		u = u.home
	if u != null and u.is_engageable() and u.faction == simulation.player_faction and simulation.unit_manager.units.has(u):
		map.select_units([u])
		if not Rect2(Vector2.ZERO, map.size).has_point(map.world_to_screen(SubmarineComms.reported_position(u))):
			map.center_on_selection()
		return
	var t := speaker as Track
	if t != null and _commander_sees_track(t):
		map.select_track(t)
		return
	radio.advise("No platform on the radio to hook")


## Shift+1, 2, 3: a third, two thirds or all of each hooked platform's own top speed.
func _speed_step(step: int) -> void:
	var pairs: Array = []
	for u: Unit in map.selected:
		if u.faction == simulation.player_faction and u.spec.max_speed_kn > 0.0:
			pairs.append([u, Order.set_speed(u.effective_max_speed() * float(step) / 3.0)])
	if pairs.is_empty():
		radio.advise("Hook a platform that can move")
		return
	_apply_unit_orders(pairs)


## Shift+7, 8, 9: low, cruise or high for hooked aircraft; periscope, patrol or deep for boats.
func _height_step(step: int) -> void:
	var pairs := _altitude_orders([150.0, -1.0, -2.0][step])
	pairs.append_array(_depth_orders([18.0, -1.0, 200.0][step]))
	if pairs.is_empty():
		radio.advise("Hook an aircraft or a submarine")
		return
	_apply_unit_orders(pairs)


## Pauses or resumes the watch. A mission that has ended stays stopped: its debrief is the last
## word on it, and the clock running on would play past the result.
func _toggle_pause() -> void:
	if SimClock.paused and _mission_over():
		radio.advise("The mission has ended: F1 shows the debrief, M the missions")
		return
	SimClock.toggle_pause()


func _mission_over() -> bool:
	return not _last_report.is_empty()


## Turns the Classic key layout on or off; the H board follows it. `persist` keeps the choice.
func set_classic_keys(on: bool, persist := true) -> void:
	classic_keys = on
	map.classic_zoom = on
	KeyCommands.classic = on
	if command_bar != null:
		command_bar.refresh()
	if orders_panel != null:
		orders_panel.update_key_hints()
	if persist:
		UserSettings.set_value("controls", "classic_keys", on)


## A time scale by its step on the ladder in use (the number keys, SCALE, the time menu). A step
## past the ceiling is refused with advice rather than quietly taken as the ceiling, so the keys
## never seem to do something they did not.
func _set_time_scale(index: int) -> void:
	var ladder := SimClock.speeds()
	if index >= ladder.size():
		var hint := "Time runs at real time only."
		if ladder.size() > 1:
			hint = "T steps the time scale." if classic_keys else "Keys 1 to %d set the time scale." % ladder.size()
		radio.advise("%s is the ceiling. %s" % [SimClock.speed_text(SimClock.ceiling()), hint])
		return
	SimClock.set_speed_index(maxi(index, 0))


# --- Gameplay options ----------------------------------------------------------------------

## The commander chose options (the desk, the chip, the palette, the CDS menu): they become the
## preference, saved, and take effect at once, also mid-mission.
func _choose_options(o: GameOptions) -> void:
	var was := options.preset()
	_preferred = o.duplicate_options()
	_options_from_engagement = false
	var stored := _apply_options(_preferred, true, true)
	if not stored and not _driven_run:
		radio.advise("Settings applied for this session. Could not save your preferences.")
	elif options.preset() != was:
		radio.advise("Gameplay %s: %s" % [options.label(), options.summary()])


## Puts a set of gameplay options into effect: the clock's ladder, the player's ships' missile
## defence (as orders), engagement after identification (plain data on the unit manager), the crew
## voice and ambient sound, and every place the preset is shown. `persist` saves them as the
## player's preference; a restored engagement's options are applied without it. `sound` switches
## the voice and ambient bed to match: always for the commander's own choice, never on its own in a
## driven run, which must not reach the system's speech unasked.
func _apply_options(o: GameOptions, persist: bool, sound: bool) -> bool:
	options = o.duplicate_options()
	SimClock.set_speeds(options.time_scales)
	# Under the Classic ceiling the watch is slow enough to listen to, so routine reports are spoken.
	voice.routine_ceiling = options.ceiling() if options.ceiling() <= GameOptions.CLASSIC_CEILING else 1.0
	_apply_doctrine()
	if sound:
		_apply_sound(options)
	_show_options()
	return not persist or GameOptions.save_preferred(options)


## The simulation's share of the options, for the side the player commands: engagement after
## identification as plain data, and each unit's missile-defence mode by order. The AI's sides keep
## automatic defence, and so does the player's when the AI flies it (a dev sweep).
func _apply_doctrine() -> void:
	var um := simulation.unit_manager
	um.configure_submarine_comms(simulation.player_faction, options.submarine_comms and not simulation.ai_plays_player)
	um.engage_on_hostile_id.clear()
	um.set_engage_on_hostile_id(simulation.player_faction, options.engage_on_hostile_id and not simulation.ai_plays_player)
	simulation.track_manager.set_assume_fast_air(simulation.player_faction, options.assume_fast_air and not simulation.ai_plays_player)
	for u in um.units:
		if u.faction == simulation.player_faction and u.alive:
			_set_arrival_doctrine(u)


func _set_arrival_doctrine(u: Unit) -> void:
	var um := simulation.unit_manager
	var initiative := options.air_initiative and not simulation.ai_plays_player
	var arrays := options.auto_array and not simulation.ai_plays_player
	if u.is_aircraft() and u.air_initiative != initiative:
		um.issue_order(u, Order.set_air_initiative(initiative))
	if u.auto_array != arrays and TowedArray.capable(u):
		um.issue_order(u, Order.set_auto_array(arrays))
	var automatic := not options.manual_missile_defence() or simulation.ai_plays_player
	var pending_value := u.auto_air_defence
	for pending: Dictionary in u.comms_pending:
		if int(pending.get("type", -1)) == Order.Type.SET_AIR_DEFENCE_MODE:
			pending_value = bool(pending.get("automatic", pending_value))
	if pending_value != automatic:
		simulation.unit_manager.issue_order(u, Order.set_air_defence_mode(automatic))


func _apply_sound(o: GameOptions) -> void:
	if o.voice != voice.enabled:
		var note := voice.toggle(false)
		if _command_taken or voice.enabled != o.voice:
			radio.advise(note)
	if o.ambient != SoundFx.ambient_enabled:
		SoundFx.set_ambient_enabled(o.ambient, false)


func _show_options() -> void:
	if command_bar != null:
		command_bar.options_label = options.label()
		command_bar.options_tooltip = "\n".join(options.summary_lines())
		command_bar.refresh()
	# The desk chooses what a new operation is played under, so it shows the player's own choice,
	# even while a restored engagement goes on under the options it was saved with.
	if _menu != null:
		_menu.set_options(_preferred)
	if _briefing != null:
		_briefing.options_label = options.label()
		_briefing.options_lines = options.summary_lines()
		if _briefing.visible:
			_briefing.refresh()


## The options this engagement is being played under, for a save file.
func engagement_options() -> Dictionary:
	return options.to_dict()


## A restored engagement continues under the options it was saved with (its time ladder, missile
## defence and engagement rules, its sound) without overwriting the player's preference; the next
## operation started goes back to the preference. A save from before there were options was played
## under Normal's rules, and leaves the sound as the player has it. Returns whether the engagement
## brought options of its own, different from the preference.
func apply_engagement_options(d: Dictionary, announce := true) -> bool:
	var saved := d.duplicate()
	if not saved.has("voice"):
		saved["voice"] = voice.enabled
	if not saved.has("ambient"):
		saved["ambient"] = SoundFx.ambient_enabled
	var o := GameOptions.from_dict(saved)
	_options_from_engagement = not o.equals(_preferred)
	_apply_options(o, false, not _driven_run)
	if _options_from_engagement and announce:
		radio.advise("This engagement continues under its own gameplay options: %s" % options.label())
	return _options_from_engagement


## Step through the task group in roster order, wrapping at either end.
func _cycle_platform(step: int) -> void:
	var own: Array = map._own_units()
	if own.is_empty():
		return
	var at := own.find(map.selected[0]) if map.selected.size() == 1 else -1
	if at < 0:
		at = 0 if step < 0 else -1
	map.reveal_platform(own[posmod(at + step, own.size())])


func _show_key_commands() -> void:
	if _has_visible_modal():
		return
	_begin_modal_pause()
	_key_help.open()


func _on_selection_changed(units: Array) -> void:
	command_bar.groups.refresh(_control_groups, map)
	if map.selected_track != null and not _commander_sees_track(map.selected_track):
		map.select_track(null)
	unit_panel.set_units(units)
	# The dock retains ownership/capability permission, then recalculates whether the
	# selection is actively commandable as aircraft launch, recover, or are stowed.
	orders_panel.set_units(units, _all_command_authorized(units), _all_mobile_command_authorized(units))
	orders_panel.set_target_track(map.selected_track)
	if _world_view != null:
		_world_view.refocus()


func _on_track_selected(t: Track) -> void:
	# Restoring a saved selection refreshes the displays before the player takes command.
	if _command_taken:
		CommandTraining.record_inspection(simulation, t)
		if _command_guide != null:
			_command_guide.record_inspection(t)
	contact_panel.refresh()
	orders_panel.set_target_track(t)
	if _world_view != null:
		_world_view.refocus()
	if t != null:
		orders_panel.open_engagement()


func _toggle_chart_tool(tool: TacticalMap.InteractionMode) -> void:
	_leave_air_pick_for_tool()
	if _has_visible_modal():
		return
	var active := map.interaction_mode == tool
	# Recall a hidden tool without erasing a first corner or a route in progress.
	if active and (_world_full or status_boards.visible):
		_reveal_chart()
		return
	match tool:
		TacticalMap.InteractionMode.MOVE:
			map.set_move_mode(not active)
		TacticalMap.InteractionMode.PATROL:
			map.set_patrol_mode(not active)
		TacticalMap.InteractionMode.RULER:
			map.toggle_ruler()


## A tool can be armed from a board, a keyboard command or a menu in the full 3D view.
## Do this once on entering the mode, not when finishing a pick or cancelling one.
func _on_chart_tool_changed(_moving: bool) -> void:
	if map.interaction_mode != TacticalMap.InteractionMode.SELECT:
		_reveal_chart()


func _reveal_chart() -> void:
	if _world_full:
		_toggle_world_full()
	status_boards.close_boards()
	if map.focus_mode != Control.FOCUS_NONE:
		map.grab_focus()


func _edit_view(slot: String) -> void:
	if not slot.is_empty() and not regional.views.saved.has(slot):
		return
	_reveal_chart()
	_begin_modal_pause(true)
	_view_editor.open_for(regional.views, map, slot)


func _recall_view(slot: String) -> void:
	if not regional.views.saved.has(slot):
		radio.advise("No saved views. Shift+Z saves the current chart.")
		return
	# Stop an unfinished pointer gesture before the jump. A delayed button
	# release must not restore the old camera or complete a chart order.
	map.cancel_drag()
	regional.cancel_drag()
	map.reveal_on_return = false
	_reveal_chart()
	var before := map.chart_view()
	var view: Dictionary = regional.views.saved[slot]
	map.restore_chart_view(view)
	map.remember_chart_jump(before)
	regional.views.sync(map)
	radio.advise("View %s  ·  %s" % [slot, view.label])


func _navigate_chart(id: String) -> void:
	map.cancel_drag()
	regional.cancel_drag()
	match id:
		"focus_selection":
			map.center_on_selection()
		"fit_fleet":
			_fit_force()
		"fit_theatre":
			map.fit_to(simulation.map_center, simulation.map_extent_nm)
		"chart_zoom_in", "chart_zoom_out":
			map.zoom_at(map.size * 0.5, TacticalMap.ZOOM_STEP if id == "chart_zoom_in" else 1.0 / TacticalMap.ZOOM_STEP)
		"previous_chart_view", "next_chart_view":
			map.revisit_chart_view(id == "next_chart_view")


func _show_chart_location(position: Vector2) -> void:
	_reveal_chart()
	map.center_on(position)


func _cycle_priority_track(step: int) -> void:
	var next := contact_panel.cycle_visible_track(step)
	if next == null:
		radio.advise("No plotted contacts match the current filters")
		return
	radio.flash("TARGET %s · %s %s" % [next.id, next.identity, next.domain.to_upper()], "alert" if next.identity == "HOSTILE" else "info")


func _focus_urgent_threat() -> void:
	var threats := _commander_inbound()
	if threats.is_empty():
		radio.advise("No inbound weapon is held on this picture")
		return
	var entry: Dictionary = threats[0]
	var r: ThreatReport = entry["report"]
	var target: Unit = entry["target"]
	map.set_follow_selection(false)
	var now := SimClock.sim_time
	var target_plot := SubmarineComms.reported_position(target)
	# A bearing has no far end: frame the listener's line.
	var from := r.position_at(now) if r.has_place() else r.bearing_origin + Geo.heading_to_vector(r.bearing_deg) * TacticalMap.REPORT_LINE_NM
	map.fit_to((from + target_plot) * 0.5, maxf(from.distance_to(target_plot) * 1.55 + 4.0, 12.0))
	radio.flash("FOCUS · %s %s · %s · %s" % [r.label(), r.tag(), ThreatText.target(entry), ThreatText.arrival(r, target, now) if r.active() else ThreatText.seen(r, now)], "alert")


func _on_round_fired(shooter: Unit, spec: WeaponSpec, _track: Track) -> void:
	if shooter.faction != simulation.player_faction:
		return
	_stats["own_rounds"] += 1
	if not _receives_report(shooter): return
	map.add_effect(shooter.position, "launch", true)
	_world_view.add_effect(shooter.position, "launch", true)
	SoundFx.play(SoundFx.launch_cue(spec))
	# Deferred a frame: a ready launcher fires inside issue_order, before the order's own
	# acknowledgement is said, and the acknowledgement should come first.
	if spec.is_torpedo():
		voice.say.call_deferred("torpedo_away", shooter)
	elif not spec.is_gun() and spec.type not in ["bomb", "ciws"]:
		voice.say.call_deferred("missile_away", shooter)


func _on_weapon_launched(shooter: Unit, spec: WeaponSpec, t: Track, rounds: int) -> void:
	var own := shooter.faction == simulation.player_faction
	if _combat_observed(shooter, own) and _opens_engagement(_engagement_key(shooter, t)):
		SimClock.drop_to_realtime()
	if own and _receives_report(shooter):
		radio.flash(salvo_receipt(rounds, mini(simulation.weapon_manager.committed_rounds(shooter, spec, t, true), rounds), spec, DataDisplay.track_number_for_track(t)), "good", shooter)
	Debug.event("[Combat] %s commits %d x %s at %s (%.1f nm)" % [shooter.callsign, rounds, spec.display_name, t.id, shooter.position.distance_to(t.position)])


## The salvo as the launcher has it: every round of it counted once, away or still to go.
static func salvo_receipt(rounds: int, waiting: int, spec: WeaponSpec, track_number: String) -> String:
	if waiting <= 0:
		return "%d × %s away at track %s" % [rounds, spec.compact_name(), track_number]
	return "%d × %s at track %s: %d away, %d on the launcher" % [rounds, spec.compact_name(), track_number, rounds - waiting, waiting]


## The commander's fire at one contact is one engagement, whichever of his platforms shoots;
## another side's is one per shooter and target.
func _engagement_key(shooter: Unit, t: Track) -> String:
	var at := t.id if t != null else "?"
	return at if shooter.faction == simulation.player_faction else "%d>%s" % [shooter.id, at]


## Notes fire in an engagement and says whether it is the engagement's first.
func _opens_engagement(key: String) -> bool:
	var last := float(_engagements.get(key, -INF))
	_engagements[key] = SimClock.sim_time
	return SimClock.sim_time - last > ENGAGEMENT_QUIET_S


## A round the commander had no report of before, or one given up and seen again. The clock drops for
## it at once and it is counted; the call may wait a second for a course, so that it can give a time.
func _on_threat_detected(faction: String, r: ThreatReport) -> void:
	if faction != simulation.player_faction:
		return
	if r.linked_number > 0:
		_unannounced.erase(r.linked_number)  # a pending call for the rocket is superseded by the torpedo
	if not r.category in ["air_missile", "shell"]:
		SimClock.drop_to_realtime()
	# A rocket sighting and a later torpedo warning are two calls for one round.
	if r.category != "air_missile" and r.linked_number <= 0 and not r.found_again:
		_stats["hostile_rounds"] += 1
	if not _unannounced.has(r.number):
		_unannounced.append(r.number)
	_announce_unannounced_threats()


## Calls the rounds not yet called. The other side's anti-air missiles are called only when they seem
## to be after an aircraft of ours: the rest are answering our own missiles.
func _announce_unannounced_threats() -> void:
	if _unannounced.is_empty():
		return
	var held := {}
	for r: ThreatReport in CommanderPicture.threats(simulation.threat_manager, simulation.player_faction):
		held[r.number] = r
	var inbound: Array = []
	for number: int in _unannounced.duplicate():
		if not held.has(number):
			_unannounced.erase(number)
			continue
		var r: ThreatReport = held[number]
		if r.active() and r.placed_now() and not r.has_kinematics:
			continue
		if inbound.is_empty():
			inbound = _commander_inbound()
		var entry := CommanderPicture.entry_for(inbound, r)
		if r.category == "air_missile":
			if entry.is_empty():
				continue
			_stats["hostile_rounds"] += 1
		_unannounced.erase(number)
		_announce_threat(r, entry)


## Says when a round that was plainly coming at one ship turns and comes at another, whatever turned
## it. Only the course it has been seen to take can say so.
func _call_turned_rounds(inbound: Array) -> void:
	var now_at := {}
	for entry: Dictionary in inbound:
		var r: ThreatReport = entry["report"]
		var target: Unit = entry["target"]
		var before: Variant = _coming_at.get(r.number)
		if entry["confidence"] != "probable":
			now_at[r.number] = before if before != null else target
			continue
		now_at[r.number] = target
		if before is Unit and before != target and _coming_at_sure.has(r.number):
			radio.flash("%s %s has turned: now coming at %s" % [r.label(), r.tag(), target.callsign], "alert")
		_coming_at_sure[r.number] = true
	_coming_at = now_at
	for number: int in _coming_at_sure.keys():
		if not now_at.has(number):
			_coming_at_sure.erase(number)


## The banner's and the alarm's word for an inbound round of this kind; `missile` for a missile.
static func _inbound_label(r: ThreatReport, missile: String) -> String:
	match r.category:
		"torpedo":
			return "TORPEDO IN THE WATER"
		"ballistic":
			return "BALLISTIC INBOUND"
		"shell":
			return "UNDER GUNFIRE"
		"air_missile":
			return "MISSILE ON AIRCRAFT"
	return missile


func _announce_threat(r: ThreatReport, entry: Dictionary) -> void:
	var now := SimClock.sim_time
	if r.category == "shell":
		# A gun fires many rounds a minute: the first of a shoot is called, without the missile
		# alarm, and the rest of it is not.
		if now - _gunfire_called_at < GUNFIRE_CALL_INTERVAL_S:
			return
		_gunfire_called_at = now
		SimClock.drop_to_realtime()
		radio.flash("UNDER GUNFIRE%s" % (" — %s" % (entry["target"] as Unit).callsign if not entry.is_empty() else ""), "alert")
		return
	SimClock.drop_to_realtime()
	if r.found_again:
		radio.flash("%s %s seen again (%s)" % [r.label(), r.tag(), r.source_text()], "alert")
		return
	var label := _inbound_label(r, "INCOMING")
	var what: String = ThreatReport.CATEGORY_WORDS[r.category]
	var by := r.source_text()
	# A salvo is one call that counts up, not a line for each round: three lines of it used to push
	# everything else the crew had said off the radio.
	var call := "%s — %s" % [label, what]
	var seconds := float(entry.get("time_s", INF))
	if _threat_call.get("call", "") == call and now >= float(_threat_call["last"]) and now - float(_threat_call["last"]) <= THREAT_SALVO_S and now - float(_threat_call["first"]) <= THREAT_CALL_MAX_S:
		_threat_call["count"] += 1
		_threat_call["last"] = now
		_threat_call["impact"] = minf(_threat_call["impact"], now + seconds)
		var first := float(_threat_call["impact"]) - now
		var line := "%s — %d × %s, %s" % [label, _threat_call["count"], what, "first impact in ~%d s" % int(maxf(first, 0.0)) if is_finite(first) else "time not known"]
		if radio.amend(_threat_call["line"], line):
			_threat_call["line"] = line
			return
	var time := "impact in ~%d s" % int(seconds) if is_finite(seconds) else "time not known"
	if not r.active():
		time = "last seen %s ago" % Track._fmt_age(r.age_s(now))
	var line := "%s, %s (%s)" % [call, time, by]
	_threat_call = {"call": call, "line": line, "count": 1, "first": now, "last": now, "impact": now + seconds}
	radio.flash(line, "alert")
	if r.may_be_anti_radiation():
		radio.advise("High, fast and no seeker heard: it may be homing on a radar. A silent ship that keeps moving is not where it remembers; a ship with SAMs can shoot it down instead.")
	SoundFx.play("torpedo" if r.category == "torpedo" else "alarm", 1.0)
	voice.say("torpedo_inbound" if r.category == "torpedo" else "inbound_missile", r.observer if r.observer != null and _receives_report(r.observer) else _nearest_own_unit(r))
	Debug.event("[Defence] inbound %s reported by %s" % [what, by])


func _nearest_own_distance(pos: Vector2) -> float:
	var best := INF
	for u in simulation.unit_manager.get_faction_units(simulation.player_faction):
		best = minf(best, pos.distance_to(SubmarineComms.reported_position(u)))
	return 0.0 if best == INF else best


## The own unit nearest a reported round: the one whose watch calls it when nobody else is named.
func _nearest_own_unit(r: ThreatReport) -> Unit:
	var at := r.position_at(SimClock.sim_time) if r.has_place() else r.bearing_origin
	var best: Unit = null
	var best_d := INF
	for u in simulation.unit_manager.get_faction_units(simulation.player_faction):
		if not _receives_report(u): continue
		var d := at.distance_to(SubmarineComms.reported_position(u))
		if d < best_d:
			best_d = d
			best = u
	return best


func _on_interceptor_launched(shooter: Unit, spec: WeaponSpec, threat: Weapon, rounds: int) -> void:
	if shooter.faction == simulation.player_faction:
		_stats["launched"] += rounds
		if not _receives_report(shooter): return
		map.add_effect(shooter.position, "launch", true)
		_world_view.add_effect(shooter.position, "launch", true)
		SoundFx.play(SoundFx.launch_cue(spec), 0.4)
	Debug.event("[Defence] %s fires %d x %s at inbound %s (%.1f nm)" % [shooter.callsign, rounds, spec.display_name, threat.spec.display_name, shooter.position.distance_to(threat.position)])


## What the after-action report counts. What the commander hears comes with the report (_on_threat_closed).
func _on_weapon_defeated(threat: Weapon, reason: String, by_unit: Unit) -> void:
	if by_unit != null and by_unit.faction == simulation.player_faction:
		if reason == "INTERCEPTED":
			_stats["intercepted"] += 1
		elif reason == "DECOYED":
			_stats["decoyed"] += 1
	Debug.event("[Defence] %s %s by %s" % [threat.spec.display_name, reason, by_unit.callsign if by_unit != null else "?"])


## Somebody watching a round saw it end. A round that ends unseen says nothing: its report goes stale.
func _on_threat_closed(faction: String, r: ThreatReport, outcome: String, by_unit: Unit) -> void:
	if faction != simulation.player_faction:
		return
	if _unannounced.has(r.number):
		# Over before the call could be made: say what there was to see.
		_unannounced.erase(r.number)
		if not r.category in ["shell", "air_missile"]:
			radio.flash("%s — %s, first seen as it %s (%s)" % [_inbound_label(r, "INCOMING"), ThreatReport.CATEGORY_WORDS[r.category],
				{"intercepted": "was shot down", "decoyed": "went wide", "impact": "struck"}.get(outcome, "ended its run"), r.source_text()], "alert")
	if not outcome in ["intercepted", "decoyed"] or by_unit == null or by_unit.faction != faction or not _receives_report(by_unit):
		return
	var kind := "intercept" if outcome == "intercepted" else "decoy"
	var at := r.position_at(SimClock.sim_time)
	map.add_effect(at, kind, true)
	_world_view.add_effect(at, kind, true, maxf(WorldPresentation.report_height_m(r), 0.0))
	SoundFx.play(SoundFx.defeat_cue("INTERCEPTED" if outcome == "intercepted" else "DECOYED"), 0.3)
	radio.flash("%s %s %s" % [str(ThreatReport.CATEGORY_WORDS[r.category]).capitalize(), r.tag(), outcome], "good", by_unit)
	if outcome == "intercepted":
		voice.say("interceptor_kill", by_unit)


## A round nobody has seen for so long that its report is dropped. That is not a kill, and says so.
func _on_threat_lost(faction: String, r: ThreatReport) -> void:
	_unannounced.erase(r.number)
	if faction != simulation.player_faction or r.category in ["shell", "air_missile"]:
		return
	radio.flash("%s %s dropped from the plot: not seen for %s, outcome not known" % [str(ThreatReport.CATEGORY_WORDS[r.category]).capitalize(), r.tag(), Track._fmt_age(r.age_s(SimClock.sim_time))], "info")


func _on_decoys_spent(u: Unit, count: int) -> void:
	if u.faction == simulation.player_faction:
		_stats["decoys_used"] += count
		if not _receives_report(u): return
		map.add_effect(u.position, "decoy", true)
		_world_view.add_effect(u.position, "decoy", true, u.altitude_m if u.is_aircraft() else 10.0)


## Decoys pulled a round off one ship and its seeker found another. Nobody aboard either can know that
## yet: the call is made when the round is seen to turn (_call_turned_rounds).
func _on_weapon_seduced(threat: Weapon, from_unit: Unit, to_unit: Unit) -> void:
	Debug.event("[Defence] %s decoyed off %s, re-acquired %s" % [threat.spec.display_name, from_unit.callsign, to_unit.callsign])


## Fire and flooding aboard. Only our own ships report; an enemy's fight for its ship is not ours
## to see, and its loss already arrives as a destruction.
func _connect_mine_reports(mines: MineManager) -> void:
	mines.mine_struck.connect(_on_mine_struck)
	mines.mine_found.connect(func(m: NavalMine, by: Unit) -> void:
		if by.faction != simulation.player_faction or not _receives_report(by):
			return
		var known := mines.charted_by(by.faction).filter(func(x: NavalMine) -> bool: return x.faction != by.faction).size()
		# The first one changes the plan and stops the clock. After that a clearance platform reports
		# what she has cleared, and only a ship with no business finding mines calls each one.
		if known == 1:
			SimClock.drop_to_realtime()
		elif by.clearing_mines():
			return
		radio.flash("%s charted, %d so far" % [MineManager.KINDS[m.kind]["name"], known], "warn" if known == 1 else "info", by, m.position))
	mines.mine_cleared.connect(func(m: NavalMine, by: Unit, how: String) -> void:
		if by.faction != simulation.player_faction or not _receives_report(by):
			return
		map.add_effect(m.position, "splash", true)
		_world_view.add_effect(m.position, "miss", true)
		var enemy := mines.charted_by(by.faction).filter(func(x: NavalMine) -> bool: return x.faction != by.faction)
		var left := enemy.filter(func(x: NavalMine) -> bool: return x.live()).size()
		radio.flash("Mine %s. %d cleared, %d charted and still live" % [how, enemy.size() - left, left], "good", by, m.position))
	mines.neutralisers_spent.connect(func(u: Unit) -> void:
		if u.faction == simulation.player_faction and _receives_report(u):
			radio.flash("No neutralisers left. We can still find mines%s" % (". Return to deck to reload" if u.is_aircraft() else ""), "warn", u))
	mines.danger_entered.connect(func(u: Unit, area: Dictionary) -> void:
		if u.faction == simulation.player_faction and _receives_report(u):
			SimClock.drop_to_realtime()
			radio.flash("Entering a mine danger area: %s" % str(area["label"]).to_lower(), "alert", u))


func _on_mine_struck(u: Unit, _mine: NavalMine) -> void:
	var own := u.faction == simulation.player_faction
	_stats["hits"] += 1
	# Another side's ship: whoever hears or sees it reports it (_on_assessment_changed).
	if not own:
		return
	_stats["hits_taken"] += 1
	if not _combat_observed(u, true):
		return
	SimClock.drop_to_realtime()
	SoundFx.play("impact", 0.0)
	map.add_effect(u.position, "hit", true, u)
	_world_view.add_effect(u.position, "hit", true, -1.0, u)
	if _receives_report(u):
		radio.flash("MINE STRIKE — %s%s%s" % [Damage.condition_text(u).to_lower(), " · FIRE" if u.fire > 0.0 else "", " · FLOODING" if u.flooding > 0.0 else ""], "alert", u)
		voice.say("own_ship_hit", u)


func _order_mine_clearance(area: Rect2) -> void:
	var rows := map.clearance_orders(area)
	var taken := 0
	for row: Array in rows:
		if row[0].faction == simulation.player_faction and simulation.unit_manager.issue_order(row[0], row[1]):
			taken += 1
	if taken == 0:
		radio.advise("No hooked platform can clear this area")
		return
	radio.flash("Clearing the area, %d platform%s, aye" % [taken, "" if taken == 1 else "s"], "good", rows[0][0])
	voice.say("patrol_ack", rows[0][0])


func _on_casualty_event(u: Unit, event: String) -> void:
	if event == "lost":
		_foundered[u] = true
	Debug.event("[Damage] %s %s" % [u.callsign, event])
	if u.faction != simulation.player_faction or not _receives_report(u):
		return
	match event:
		"fire_out":
			radio.flash("Fire out", "good", u)
			voice.say("fire_out", u)
		"flooding_controlled":
			radio.flash("Flooding under control", "good", u)
		"battery_low":
			radio.flash("Battery %d%%. Request permission to snorkel" % int(round(u.battery * 100.0)), "warn", u)
		"battery_critical":
			radio.flash("Battery critical, %d%%. We must charge" % int(round(u.battery * 100.0)), "alert", u)
		"battery_flat":
			radio.flash("Battery flat. Steerage way only until we snorkel", "alert", u)
		"battery_charged":
			radio.flash("Charge complete. Snorkel secured, returning to depth", "good", u)
		"array_recovering":
			radio.flash("Recovering the towed array", "warn", u)
		"dip_raising":
			radio.flash("Raising the dipping sonar", "warn", u)
		"initiative_report":
			radio.flash(u.comms_initiative_report, "warn", u)


## How one of the commander's own rounds ended without a hit, in plain words, when somebody could
## tell (_round_end_known). Of a round nobody watched there is nothing to say but that it was due,
## and _on_assessment_changed says that once a salvo. Interceptors are the defence board's business
## and are left out, and so is gunfire, which is judged by its hits.
const ROUND_LOSS_WORDS := {
	"RANGE EXHAUSTED": "ran out of fuel short of the target",
	"NO ACQUISITION": "searched and found nothing",
	"TARGET LOST": "lost the target",
	"GUIDANCE LOST": "lost guidance",
	"TERRAIN": "hit the ground",
	"DECOYED": "decoyed",
	"INTERCEPTED": "shot down",
	"MISS": "missed",
}


func _on_own_round_resolved(w: Weapon) -> void:
	if w == null or w.faction != simulation.player_faction or w.is_interceptor():
		return
	if not ROUND_LOSS_WORDS.has(w.dead_reason) or w.spec.is_gun():
		return
	if w.shooter != null and not _receives_report(w.shooter):
		return
	if not _round_end_known(w):
		return
	var fired_at := w.target_track
	if fired_at != null:
		var told: Dictionary = _rounds_told.get(fired_at.id, {})
		if told.is_empty() or float(told["launch"]) != fired_at.attack_launch_s:
			told = {"launch": fired_at.attack_launch_s, "count": 0}
		told["count"] = int(told["count"]) + 1
		_rounds_told[fired_at.id] = told
	if w.dead_reason != "MISS":
		map.add_effect(w.position, "refused")
	var at := "track %s" % DataDisplay.track_number_for_track(w.target_track) if w.target_track != null else "its target"
	var key := "%s|%s" % [w.spec.id, at]
	var now := SimClock.sim_time
	if not _round_reports.has(key):
		_round_reports[key] = {"name": w.spec.compact_name(), "at": at, "outcomes": {}, "first": now, "last": now, "sources": []}
	var entry: Dictionary = _round_reports[key]
	var words: String = ROUND_LOSS_WORDS[w.dead_reason]
	entry["outcomes"][words] = int(entry["outcomes"].get(words, 0)) + 1
	entry["last"] = now
	if w.shooter != null and w.target_track != null:
		for spec: WeaponSpec in [w.spec, w.delivery_spec]:
			var source := [w.shooter, spec, w.target_track]
			if spec != null and not (entry["sources"] as Array).has(source):
				(entry["sources"] as Array).append(source)


## Whether the side can tell how this round of its own ended: the ship guiding it lost her hold on it,
## or a lookout was near enough to watch. Anything else went on out of sight.
func _round_end_known(w: Weapon) -> bool:
	if w.dead_reason == "GUIDANCE LOST":
		return w.shooter != null and w.shooter.alive
	if w.dead_reason == "MISS":
		return w.acquired != null and _combat_observed(w.acquired, false)
	if w.spec.is_torpedo():
		return false
	for u: Unit in simulation.unit_manager.get_faction_units(simulation.player_faction):
		if u.is_engageable() and not u.submerged() and _receives_report(u) and Detection.sight_line(u, w.position, w.flight_altitude_m(), SensorManager.WEAPON_SIGHTING_NM):
			return true
	return false


## A round report's salvo is still open while any of its shooters has a round of that weapon
## queued or flying at that contact.
func _round_salvo_open(entry: Dictionary) -> bool:
	for source: Array in entry.get("sources", []):
		if simulation.weapon_manager.committed_rounds(source[0], source[1], source[2]) > 0:
			return true
	return false


## One line for a salvo's rounds at one contact: "3 × Harpoon at track 1002 shot down", or with
## more than one ending, "4 × Harpoon at track 1002: 3 shot down, 1 missed".
static func round_report_line(entry: Dictionary) -> String:
	var outcomes: Dictionary = entry["outcomes"]
	var total := 0
	var parts := PackedStringArray()
	for words: String in outcomes:
		total += int(outcomes[words])
		parts.append("%d %s" % [int(outcomes[words]), words])
	var what := "%s at %s" % [entry["name"], entry["at"]]
	if total > 1:
		what = "%d × %s" % [total, what]
	return "%s %s" % [what, outcomes.keys()[0]] if outcomes.size() == 1 else "%s: %s" % [what, ", ".join(parts)]


## Says the round reports that have gathered all they will. `all` says every one now: the mission
## is over or another begins. `stopped` says the clock has stopped, so a finished salvo need not
## wait out the quiet interval; one with rounds still on the way waits for them.
func _flush_round_reports(all := false, stopped := false) -> void:
	if _round_reports.is_empty() and _cancelled_rounds.is_empty():
		return
	var now := SimClock.sim_time
	for key: String in _cancelled_rounds.keys():
		var c: Dictionary = _cancelled_rounds[key]
		if not (all or stopped) and now - float(c["last"]) < 1.0:
			continue
		_cancelled_rounds.erase(key)
		var n := int(c["count"])
		var reason: String = c["reason"]
		if n > 1:
			reason = reason.replace("QUEUED ROUND CANCELLED", "%d QUEUED ROUNDS CANCELLED" % n)
		radio.flash("Cannot fire %s: %s" % [(c["spec"] as WeaponSpec).display_name, reason], "warn", c["shooter"])
	for key: String in _round_reports.keys():
		var entry: Dictionary = _round_reports[key]
		if not all and now - float(entry["first"]) < ROUND_REPORT_MAX_S and (_round_salvo_open(entry) or (not stopped and now - float(entry["last"]) < ROUND_REPORT_QUIET_S)):
			continue
		_round_reports.erase(key)
		radio.flash(round_report_line(entry), "warn")


## The referee's word that a round has struck or missed. It feeds the after-action totals and what
## our own ships report of themselves; a hit on anyone else is news only when a unit of ours has
## evidence of it (_on_assessment_changed).
func _on_weapon_impact(faction: String, spec: WeaponSpec, target: Unit, hit: bool) -> void:
	var own_target := target.faction == simulation.player_faction
	if hit:
		_stats["hits"] += 1
		if own_target:
			_stats["hits_taken"] += 1
		elif faction == simulation.player_faction and not simulation.track_manager.neutral_factions.has(target.faction):
			# A hit on a neutral is a civilian incident in the debrief, never a hit scored.
			_stats["hits_scored"] += 1
	_stats["leaked"] += 1
	Debug.event("[Combat] %s %s %s (%s, %.0f%%)" % [spec.display_name, "hit" if hit else "missed", target.callsign, Damage.condition_text(target), Damage.health_fraction(target) * 100.0])
	if hit and not own_target:
		return
	if not _combat_observed(target, own_target):
		return
	if not hit:
		map.add_effect(target.position, "miss", false, target)
		_world_view.add_effect(target.position, "miss", false, -1.0, target)
		return
	SimClock.drop_to_realtime()
	SoundFx.play("impact", 0.2)
	map.add_effect(target.position, "hit", true, target)
	_world_view.add_effect(target.position, "hit", true, -1.0, target)
	var casualties := ""
	if target.fire > 0.0:
		casualties += " · FIRE"
	if target.flooding > 0.0:
		casualties += " · FLOODING"
	radio.flash("Hit — %s%s" % [Damage.condition_text(target).to_lower(), casualties], "alert", target)
	voice.say("own_ship_hit", target)


# --- What the side has seen, heard or measured of its fire --------------------------------

## One line of evidence about a contact, however it came in. The contact is named only as the plot
## names it, and what is said is only what was observed.
static func assessment_line(t: Track, event: Dictionary, now: float) -> String:
	var number := DataDisplay.track_number_for_track(t)
	var source := str(event["source"])
	var by := str(event["by"])
	var who := " (%s)" % (", ".join([source, by]) if by != "" else source)
	var attacked := t.attack_launch_s > -1.0e8
	var line := ""
	match str(event["state"]):
		"unobserved":
			line = "Salvo on track %s due, %s" % [number, "no effect seen" if str(event["note"]).ends_with("no effect seen") else "result not observed"]
		"possible":
			if source == "track behaviour":
				line = "Possible hit on track %s: slowed after the attack" % number
			elif event["note"] == "contact held again":
				line = "Track %s held again, not lost%s" % [number, who]
			elif attacked or bool(event.get("by_us", false)):
				line = "Possible hit on track %s%s" % [number, who]
			else:
				line = "Underwater explosion at track %s%s" % [number, who]
		"hit":
			line = "Hit seen on track %s%s" % [number, who]
		"damaged":
			line = "Track %s: %s%s" % [number, event["note"], who]
		"probable_loss":
			line = "Track %s: probable loss, %s%s" % [number, event["note"], who]
		"destroyed":
			line = "Track %s destroyed, %s%s" % [number, event["note"], who]
	if bool(event.get("delayed", false)):
		line += ", %s ago" % Track._fmt_age(maxf(now - float(event["time"]), 0.0))
	return line


func _on_assessment_changed(faction: String, t: Track, event: Dictionary) -> void:
	if faction != simulation.player_faction or bool(event.get("local", false)):
		return
	var state := str(event["state"])
	var by_us := bool(event.get("by_us", false))
	var spec := DataDB.weapon(t.attack_weapon) if t.attack_weapon != "" else null
	if state == "unobserved":
		var told: Dictionary = _rounds_told.get(t.id, {})
		if (spec != null and spec.is_gun()) or (not told.is_empty() and float(told["launch"]) == t.attack_launch_s and int(told["count"]) >= t.attack_rounds):
			return  # gunfire is judged by its hits, and a salvo every round of which was seen to fail has been told
	var line := assessment_line(t, event, SimClock.sim_time)
	var at := t.position if not t.is_bearing_only() else Vector2.INF
	_observed_effects.append({"time_s": SimClock.sim_time, "line": line})
	if _observed_effects.size() > MAX_OBSERVED:
		_observed_effects.pop_front()
	_report.mark_replay_event(line, at)
	Debug.event("[Assessment] %s" % line)
	if state == "probable_loss":
		_reported_probable[t.id] = t.label()
	elif t.assessment != "probable_loss":
		_reported_probable.erase(t.id)  # by what the plot now holds: a weaker report heard late changes nothing
	if state == "destroyed":
		_report_destroyed(t, event, line, at)
		return
	var protected := t.identity in ["NEUTRAL", "FRIENDLY"]
	var struck: bool = state == "hit" or (state == "possible" and event["source"] == "sonar" and event["note"] != "contact held again")
	# A round of ours that found a ship it was never fired at. An unidentified one is as bad as a neutral.
	var stray := struck and bool(event.get("stray", false)) and t.identity != "HOSTILE"
	if struck:
		# A hit on a ship that was not the enemy's stops the clock. The commander's own hits in an
		# engagement already running are its routine.
		if protected or stray or not by_us or _opens_engagement(t.id):
			SimClock.drop_to_realtime()
		if not bool(event.get("delayed", false)):
			SoundFx.play("impact", 0.2)
			if state == "hit":
				_draw_effect(t, "hit")
	elif state == "probable_loss":
		SimClock.drop_to_realtime()
	if struck and (protected or stray):
		var what := t.label() if t.identity == "UNKNOWN" else "%s %s" % [t.identity.to_lower(), t.label()]
		var whose := ""
		if by_us:
			# An explosion only heard is not known to be ours, though it came when ours was due.
			whose = "%s — %s" % [" by our weapon" if event["source"] == "lookout" else "", "not the contact fired at" if stray else "check fire"]
		radio.flash("%s on %s%s (%s, %s)" % ["Hit" if state == "hit" else "Possible hit", what, whose, event["source"], event["by"]], "alert", null, at)
		return
	radio.flash(line, {"hit": "good", "probable_loss": "good", "possible": "warn"}.get(state, "info"), null, at)
	if state == "hit" and t.identity == "HOSTILE" and by_us:
		_call_target_hit(t)


## A contact somebody has seen go down, or found the wreck of.
func _report_destroyed(t: Track, event: Dictionary, line: String, at: Vector2) -> void:
	var protected := t.identity in ["NEUTRAL", "FRIENDLY"]
	var by_us := bool(event.get("by_us", false))
	var attacked := by_us or t.attack_launch_s > -1.0e8
	if not protected and (t.identity == "HOSTILE" or attacked):
		_reported_kills.append(t.label())
	SimClock.drop_to_realtime()
	if event["note"] != "wreckage found" and not bool(event.get("delayed", false)):
		SoundFx.play("impact", 0.0)
		_draw_effect(t, "destroyed")
	if protected:
		if by_us and t.identity == "NEUTRAL":
			# The debrief says for certain whose weapon it was.
			radio.flash("CIVILIAN LOSS — a neutral vessel has gone down as our weapons were due on her", "alert", null, at)
		radio.flash("%s vessel lost. %s" % [t.identity.capitalize(), line], "alert", null, at)
		return
	radio.flash(line, "good", null, at)
	if attacked:
		voice.say("target_destroyed", null, {"track": t})


## A flash on both pictures, where the plot has the contact.
func _draw_effect(t: Track, kind: String) -> void:
	map.add_effect(t.position, kind, false, t.truth)
	_world_view.add_effect(t.position, kind, false, -1.0, t.truth)


## The crew's word for a hit that did not finish the target; a kill is called as one instead. A salvo
## arriving together is one call.
func _call_target_hit(t: Track) -> void:
	var last := float(_hits_called.get(t.id, -INF))
	_hits_called[t.id] = SimClock.sim_time
	if SimClock.sim_time - last >= HIT_CALL_GAP_S:
		voice.say("target_hit", null, {"track": t})


## The referee's word that a unit is gone, for the after-action lists and our own losses. Somebody
## else's loss is reported when one of ours has evidence of it (_on_assessment_changed).
func _on_unit_destroyed(u: Unit, killer_faction: String) -> void:
	var own := u.faction == simulation.player_faction
	Debug.event("[Combat] %s destroyed by %s" % [u.callsign, killer_faction])
	if not own:
		if killer_faction == simulation.player_faction:
			if simulation.track_manager.neutral_factions.has(u.faction): _civilian_incidents.append(_radio_name(u))
			else: _kills.append(_radio_name(u))
		return
	_losses.append(u.callsign)
	if not _combat_observed(u, true): return
	_reported_losses.append(u.callsign)
	SimClock.drop_to_realtime()
	SoundFx.play("impact", 0.0)
	map.add_effect(u.position, "destroyed", _receives_report(u), u)
	_world_view.add_effect(u.position, "destroyed", _receives_report(u), -1.0, u)
	radio.flash("%s %s" % [u.callsign, "LOST TO FIRE AND FLOODING" if _foundered.has(u) else "DESTROYED"], "alert")
	voice.say("unit_lost", null, {"name": u.callsign})


## Combat hands the watch back at real time, and sounds, only for what the player's side could
## know: its own shot, hit or loss, or one a lookout could see. A contact held only on the plot has
## been seen to do nothing. An enemy salvo nobody has detected must not announce itself by slowing the clock;
## when its rounds are detected, _on_threat_detected drops it then.
func _combat_observed(subject: Unit, own_involved: bool) -> bool:
	var own := simulation.unit_manager.get_faction_units(simulation.player_faction)
	own = own.filter(func(u: Unit) -> bool: return _receives_report(u))
	if subject != null and subject.faction == simulation.player_faction and not _receives_report(subject): own_involved = false
	return WorldPresentation.combat_observed(subject, own_involved, own, Detection.environment)


static func _receives_report(u: Unit) -> bool:
	return CommanderPicture.receives_report(u)


## The commander's picture is the force's, never the hooked unit's: see CommanderPicture.
func _commander_sees_track(t: Track) -> bool:
	return CommanderPicture.holds(simulation.track_manager, simulation.unit_manager, simulation.player_faction, t)


func _commander_inbound() -> Array:
	return CommanderPicture.inbound(simulation.unit_manager, simulation.threat_manager, simulation.player_faction)


## The player's own track on another side's unit, if the plot holds it (association is the one
## sanctioned use of a track's truth link).
func _held_track(u: Unit) -> Track:
	var t := simulation.track_manager.find_track(simulation.player_faction, u)
	return t if t != null and t.status != Track.Status.LOST else null


## How the radio names a unit: an own unit by its callsign, anything else by the track the plot
## holds on it, or not at all.
func _radio_name(u: Unit) -> String:
	if u.faction == simulation.player_faction:
		return u.callsign if _receives_report(u) else "an unreported contact"
	var t := _held_track(u)
	return t.label() if t != null else "another contact"


func _on_engagement_rejected(shooter: Unit, spec: WeaponSpec, reason: String) -> void:
	if shooter.faction == simulation.player_faction and _receives_report(shooter):
		# A queued round the weapon system cancels was never an order the crew refused, and a
		# launcher's whole queue goes at once: those are counted and said as one line.
		if reason.begins_with("QUEUED ROUND CANCELLED"):
			var key := "%d|%s|%s" % [shooter.id, spec.id, reason]
			if not _cancelled_rounds.has(key):
				_cancelled_rounds[key] = {"shooter": shooter, "spec": spec, "reason": reason, "count": 0, "last": 0.0}
			_cancelled_rounds[key]["count"] += 1
			_cancelled_rounds[key]["last"] = SimClock.sim_time
			return
		radio.flash("Cannot fire %s: %s" % [spec.display_name, reason], "warn", shooter)
		voice.say("order_refused", shooter)


func _on_mission_ended(result: String, summary: String) -> void:
	map.tasking_notice.acknowledge()
	_pause_timer.reset()
	_flight_pause.reset()
	_flush_round_reports(true)
	if data_display != null:
		data_display.close_details()
	SimClock.set_paused(true)
	_set_background_input_enabled(false)
	var mm := simulation.mission_manager
	var objectives: Array = []
	objectives.append_array(mm.victory_objectives)
	if result != "VICTORY":
		for objective: MissionObjective in mm.victory_objectives:
			if not objective.complete and not objective.optional:
				_report.mark_replay_event("Open at mission end · " + objective.text)
	radio.flash(result, "good" if result == "VICTORY" else "alert")
	voice.say("mission_won" if result == "VICTORY" else "mission_lost")
	var assessment := mm.assessment()
	# The log is the commander's record: a mission the AI fought for the player, or one ended
	# before anyone took command (a harness), is graded on the debrief but not entered.
	# The log records when the commander set the score, as the 1999 log did, not the operation's date.
	var logged := {}
	if _command_taken and not simulation.ai_plays_player and not _scripted_session:
		var percent := int(assessment["percent"])
		var fleet: Variant = CampaignForce.outgoing(simulation.scenario_path, simulation.scenario, simulation.unit_manager.units, result, percent)
		logged = CommanderLog.record(str(simulation.scenario.get("id", "")), result, percent, Time.get_datetime_string_from_system(false, true), fleet)
	radio.flash("Mission effectiveness %d%%%s" % [int(assessment["percent"]), " — a new best" if bool(logged.get("improved", false)) and int(logged.get("attempts", 1)) > 1 else ""], "good" if int(assessment["percent"]) >= 50 else "warn")
	_last_report = [result, summary, _stats.duplicate(), objectives, _losses.duplicate(), _kills.duplicate(), SimClock.sim_time, radio.journal.duplicate(), _civilian_incidents.duplicate(), mm.loss_objectives, radio.journal_omitted, assessment, logged, str(simulation.scenario.get("id", "")),
		{"kills": _reported_kills.duplicate(), "probable": _reported_probable.values(), "effects": _observed_effects.duplicate(true)}]
	_report.callv("show_report", _last_report)
	SoundFx.play("victory" if result == "VICTORY" else "defeat")
	Debug.event("[Mission] %s — %s" % [result, summary])
	_briefing.set_mode(false)


func _on_move_order_requested(world_pos: Vector2, append: bool) -> void:
	_apply_order_to_selection(Order.move(world_pos, append))


## Ctrl/cmd + right-click on a contact: select it as the target and, if a shooter and a legal
## weapon are already lined up in the orders panel, fire immediately. Tells the player why nothing
## happened when it can't, rather than firing silently into nothing.
func _on_engage_requested(t: Track) -> void:
	map.select_track(t)
	if orders_panel.try_engage():
		return
	if map.selected.is_empty():
		radio.advise("Select a shooter before you engage")
	else:
		radio.advise("Engagement refused for %s — check weapon solution and weapons posture" % t.id)


func _on_waypoint_move_requested(u: Unit, index: int, at: Vector2) -> void:
	var approach := TacticalMap.patrol_approach_size(u)
	if index < approach or index >= u.waypoints.size() or not at.is_finite():
		return
	_replot(u, CourseEdit.candidate(u, index, at, false))


func _on_waypoint_insert_requested(u: Unit, index: int, at: Vector2) -> void:
	if at.is_finite() and CourseEdit.can_insert(u, index):
		_replot(u, CourseEdit.candidate(u, index, at, true))


func _on_waypoint_delete_requested(u: Unit, index: int) -> void:
	var approach := TacticalMap.patrol_approach_size(u)
	if index < approach or index >= u.waypoints.size():
		return
	var remaining := u.waypoints.slice(approach)
	remaining.remove_at(index - approach)
	_replot(u, remaining)


## Reuse ordinary patrol and move orders, checking every leg before replacing any.
func _replot(u: Unit, points: Array[Vector2]) -> void:
	var manager := simulation.unit_manager
	if u.faction != simulation.player_faction or not manager.units.has(u) or not SubmarineComms.connected(u):
		radio.advise("Route unavailable. Wait for a current report.")
		return
	if not CourseEdit.editable(u):
		radio.advise("This route is no longer available for editing.")
		return
	var orders: Array[Order] = []
	if points.is_empty():
		orders.append(Order.clear_waypoints())
	elif u.patrol_active:
		if points.size() < 3:
			radio.advise("Keep at least three corners or clear the patrol.")
			return
		var patrol := Order.patrol(points)
		patrol.station_label = u.station_label
		patrol.identify_only = u.station_identify_only
		orders.append(patrol)
	else:
		var from := u.position
		for i in points.size():
			# The move order checks reachability against the live route. Check
			# the proposed legs here before the first order replaces that route.
			if u.needs_sea_room() and (Terrain.is_land(points[i]) or not Terrain.reachable_by_sea(from, points[i])):
				radio.advise("No sea route to waypoint %d. Route unchanged." % (i + 1))
				return
			orders.append(Order.move(points[i], i > 0))
			from = points[i]
	# MOVE and PATROL start a stopped platform. Restore a deliberate zero
	# speed in this same order batch, before the next simulation tick.
	if not points.is_empty() and u.ordered_speed_kn <= 0.0:
		orders.append(Order.set_speed(0.0))
	for o in orders:
		if not UnitManager.can_accept_order(u, o):
			radio.advise(UnitManager.patrol_rejection(u, points) if o.type == Order.Type.PATROL else "Platform unavailable. Route unchanged.")
			return
	for o in orders:
		if not manager.issue_order(u, o):
			radio.advise("Unable to complete route change")
			return
	radio.flash("Route cleared" if points.is_empty() else "%s revised · %d waypoints" % ["Patrol" if u.patrol_active else "Route", points.size()], "good", u)
	SoundFx.play("click", 0.05)


func _orders_items(subject: Unit) -> Array:
	var single := CdsMenus.flight_items(subject, simulation.player_faction, _flight_pause, _mission_over())
	return single + CdsMenus.orders_items(map.selected, map.selected_track, _all_controllable(map.selected), _all_movable(map.selected), simulation.weapon_manager)


## Right-click on the chart, when it is not a direct transit order: the Orders menu on your own
## platform, Engage With on a contact, the route menu on a waypoint, the CDS menu otherwise.
func _on_map_context(screen_pos: Vector2, context: Dictionary) -> void:
	var items: Array = []
	match str(context.get("kind", "")):
		"symbol_stack":
			items = CdsMenus.symbol_stack_items(context["symbols"], map, context["additive"])
		"own_unit":
			var u: Unit = context.get("unit")
			if u != null and not map.selected.has(u):
				map.select_units([u])
			items = _orders_items(u)
			if _all_controllable(map.selected):
				var decks := map.selected.filter(func(d: Unit) -> bool: return not d.is_aircraft() and d.spec.aircraft_capacity > 0 and d.alive)
				var air := CdsMenus.air_deck_items(simulation.air_mission_manager, decks)
				if not air.is_empty():
					items = air + items
			if _command_taken and simulation.mission_manager.result == MissionManager.Result.RUNNING:
				items = CdsMenus.rescue_items(u, simulation.player_faction, simulation.air_mission_manager) + items
		"weapon":
			var r: ThreatReport = context.get("report")
			if r == null:
				return
			items = CdsMenus.weapon_items(r, map.selected, _all_controllable(map.selected), _all_movable(map.selected))
		"track":
			var t: Track = context.get("track")
			if t == null:
				return
			var shooters: Array = map.selected if _all_controllable(map.selected) else []
			items = CdsMenus.engage_items(shooters, t, not shooters.is_empty(), simulation.weapon_manager)
			# Air tasking does not need a shooter hooked: the nearest deck that can fly it is named.
			var air := CdsMenus.air_contact_items(simulation.air_mission_manager, simulation.player_faction, t)
			if not air.is_empty():
				# After the hooked platforms' own verbs, before the view and follow items.
				var at := items.size()
				for i in items.size():
					if bool((items[i] as Dictionary).get("separator", false)):
						at = i
						break
				items = items.slice(0, at) + air + items.slice(at)
		"waypoint":
			var owner: Unit = context.get("waypoint_unit")
			if owner == null or owner.faction != simulation.player_faction:
				return
			items = CdsMenus.waypoint_items(owner, int(context.get("waypoint_index", 0)))
		_:
			items = CdsMenus.cds_items(_cds_state().merged(map.chart_marks_state(context.get("world_pos"))))
	_cds_menus.open(items, context.get("viewport_pos", map.get_global_transform_with_canvas() * screen_pos))
	map.menu_open = true


## Right-click on the data display: the menu of what it is reading out. The contact being
## inspected, else the hooked platforms, else the CDS menu.
## A right-click on a contact in the 3D view: the contact's menu, as a right-click on it on the
## chart gives, with the hooked platforms as its shooters.
func _on_world_contact_menu(t: Track, viewport_pos: Vector2) -> void:
	if _has_visible_modal() or not _commander_sees_track(t):
		return
	_on_map_context(Vector2.ZERO, {"kind": "track", "track": t, "viewport_pos": viewport_pos})


func _on_display_menu(viewport_pos := Vector2.INF) -> void:
	if _has_visible_modal():
		return
	if not viewport_pos.is_finite():
		viewport_pos = get_viewport().get_mouse_position()
	var t := map.inspection_track()
	if t != null:
		_on_map_context(Vector2.ZERO, {"kind": "track", "track": t, "viewport_pos": viewport_pos})
	elif not map.selected.is_empty():
		_on_map_context(Vector2.ZERO, {"kind": "own_unit", "unit": map.selected[0], "viewport_pos": viewport_pos})
	else:
		_on_map_context(Vector2.ZERO, {"viewport_pos": viewport_pos})


func _rescue_choice(action: Dictionary) -> void:
	var base: Unit = action.get("base")
	var ship: Unit = action.get("ship")
	var a: Unit = action.get("flight")
	if not _command_taken or simulation.mission_manager.result != MissionManager.Result.RUNNING or _has_visible_modal():
		return
	var side := simulation.player_faction
	if base == null or base.faction != side or base.departed or ship == null or a == null or a.faction != side or a.departed:
		radio.advise("Rescue crew or pickup no longer available.")
		return
	var quote := RescueFlight.plan(base, a.spec.id, ship, simulation.air_mission_manager)
	if quote.reason != "":
		radio.advise(quote.reason)
		return
	if quote.aircraft != a or quote.party != action.get("party"):
		radio.advise("The crew or pickup changed. Right-click the ship for a new flight.")
		return
	if action.kind == "plan_rescue":
		if not _quick_air.is_empty():
			map.cancel_interaction_mode()
		_begin_modal_pause()
		_air_operations.open_rescue(base, a, ship)
		_air_operations.set_clock_context(_modal_was_paused)
	else:
		_issue_air_order(base, Order.rescue(a.spec.id, ship))


func _apply_flight_pause(action: Dictionary) -> void:
	var a: Unit = action.get("flight")
	var side := simulation.player_faction
	if _mission_over() or not _current_flight(a) or FlightPause.action_for(a, side) != action.get("event"):
		radio.advise("Flight status changed. Check the schedule with Shift+F3.")
		return
	if _flight_pause.aircraft != action.get("previous") or _flight_pause.event != action.get("previous_event"):
		radio.advise("Flight pause changed. Check the schedule with Shift+F3.")
		return
	if _flight_pause.aircraft == a:
		_flight_pause.cancel()
	else:
		_flight_pause.arm(a, side)


func _run_cds_action(action: Dictionary) -> void:
	match str(action.get("kind", "")):
		"show_flight":
			_open_flight_schedule(action["flight"])
		"flight_pause":
			_apply_flight_pause(action)
		"rescue_now", "plan_rescue":
			_rescue_choice(action)
		"recall_view":
			_recall_view(action.slot)
		"edit_view":
			_edit_view(action.slot)
		"store_group":
			_store_control_group(int(action["number"]))
		"recall_group":
			_recall_control_group(int(action["number"]))
		"clear_group":
			_control_groups.erase(int(action["number"]))
			command_bar.groups.refresh(_control_groups, map)
			radio.advise("Group %d cleared. Selection unchanged." % action["number"])
		"choose_symbol":
			map.choose_plotted_symbol(action["symbol"], action["additive"])
		"order":
			_apply_order_to_selection(action["order"])
		"unit_orders":
			_apply_unit_orders(action["pairs"])
		"altitude":
			_apply_unit_orders(_altitude_orders(float(action["metres"])))
		"depth":
			var pairs := _depth_orders(float(action["metres"]))
			if pairs.is_empty():
				radio.advise("No boat can get under the layer here" if float(action["metres"]) == -2.0 else "No hooked platform can dive")
			else:
				_apply_unit_orders(pairs)
		"formation":
			_apply_formation(str(action["pattern"]))
		"engage":
			var t: Track = action["track"]
			if map.selected_track != t:
				map.select_track(t)
			_apply_order_to_selection(Order.engage(t, str(action["weapon"]), int(action["rounds"])))
		"attack":
			var t: Track = action["track"]
			if map.selected_track != t:
				map.select_track(t)
			_apply_order_to_selection(Order.attack(t, str(action.get("weapon", ""))))
		"investigate":
			_apply_order_to_selection(Order.investigate(action["track"]))
		"air_strike":
			_open_air_strike(action["track"])
		"quick_air_now":
			_issue_quick_air(action["base"], action["order"])
		"quick_air_pick":
			_begin_quick_air_pick(action["base"], int(action["mission"]))
		"recall_air":
			var base: Unit = action["base"]
			var n := simulation.air_mission_manager.recall_all(base)
			radio.flash("%s: recalling %d aircraft, missions cancelled" % [base.callsign, n], "info", base)
		"group_attack":
			_open_group_attack(action["track"], int(action.get("budget", 0)))
		"waypoint_insert", "waypoint_delete", "waypoint_clear":
			var u: Unit = action["unit"]
			if not CourseEdit.current(action) or not map.show_routes or not simulation.unit_manager.units.has(u):
				radio.advise("Route changed. Select the waypoint again.")
			elif action["kind"] == "waypoint_insert":
				map.begin_turn_insert(u, int(action["index"]) + int(u.patrol_active))
			elif action["kind"] == "waypoint_clear":
				_replot(u, [])
			else:
				_on_waypoint_delete_requested(u, int(action["index"]))
		"layer":
			var shown := map.toggle_layer(str(action["name"]))
			# A filter takes symbols off the chart: say so, since nothing else on the chart does.
			var filter := CdsMenus.filter_name(str(action["name"]))
			if filter != "":
				radio.advise("Chart filter: %s %s" % [filter.to_lower(), "shown" if shown else "hidden — still held in the track file"])
		"symbols":
			map.set_symbol_mode(int(action["mode"]))
		"board":
			status_boards.open_board(int(action["board"]))
			if action.has("tab"):
				orders_panel._tabs.current_tab = int(action["tab"])
		"inspect":
			_inspect_asset(str(action["id"]))
		"palette":
			_run_palette_action(str(action["id"]))
		"chart_mark":
			radio.advise(map.chart_mark_action(action))


## Altitude presets: a negative value means each airframe's own cruise altitude, or its ceiling.
func _altitude_orders(metres: float) -> Array:
	var pairs: Array = []
	for u: Unit in map.selected:
		if not u.is_aircraft():
			continue
		var wanted := metres
		if metres == -1.0:
			wanted = u.spec.cruise_altitude_m
		elif metres == -2.0:
			wanted = u.spec.max_altitude_m
		pairs.append([u, Order.set_altitude(clampf(wanted, 0.0, u.spec.max_altitude_m))])
	return pairs


## Depth presets: -1 is each boat's patrol depth, -2 under the layer where there is one.
func _depth_orders(metres: float) -> Array:
	var pairs: Array = []
	for u: Unit in map.selected:
		if u.spec.max_depth_m <= 0.0:
			continue
		var wanted := u.spec.patrol_depth_m if metres < 0.0 else metres
		if metres == -2.0:
			wanted = Acoustics.below_layer_depth_m(u, true)
			if wanted < 0.0:
				continue
		pairs.append([u, Order.set_depth(clampf(wanted, 0.0, u.spec.max_depth_m))])
	return pairs


## One order goes to every selected unit. The acknowledgement makes group commands legible: a
## mixed force may accept an order only on the platforms that support it, and that is never silent.
func _apply_order_to_selection(order: Order) -> void:
	# The intercept order is the one given with seconds to spare. With no missile-defence ship on
	# the hook (nothing, a contact, a helicopter) it goes to the force rather than being refused.
	if order.type == Order.Type.INTERCEPT and not map.selected.any(func(u: Unit) -> bool: return u.faction == simulation.player_faction and CdsMenus.carries_interceptors(u)):
		_order_force_intercept(order.threat_number)
		return
	var accepted := 0
	var refused := 0
	var queued := 0
	var rounds_committed := 0
	var interceptors_before := int(_stats.get("launched", 0))
	var refusal := ""
	var refused_by := ""
	var deployed: Array[Unit] = []
	var accepted_receipt := ""
	var acknowledged_by: Unit
	var pinging := 0
	var detour: Unit
	# At a raster coastline beyond the simulation's polygon box an aircraft
	# can take the leg, but that mustn't send its accompanying ships inland.
	var land_endpoint := order.type == Order.Type.MOVE and map._chart_land_at(order.target_pos)
	for u in map.selected:
		if u.faction == simulation.player_faction:
			var before := _committed_for_order(u, order)
			order.receipt = "Destination is ashore" if land_endpoint and u.needs_sea_room() else ""
			if order.receipt == "" and simulation.unit_manager.issue_order(u, order):
				accepted += 1
				accepted_receipt = order.receipt
				if order.receipt.begins_with("Queued for submarine"):
					queued += 1
				elif _receives_report(u):
					if acknowledged_by == null:
						acknowledged_by = u
					if order.type in [Order.Type.ACTIVE_SONAR, Order.Type.PASSIVE_SONAR, Order.Type.DEPLOY_DIPPING_SONAR, Order.Type.ASW_SEARCH]:
						_pending_sonar_cues.erase(u)
						if u.active_sonar_on and not u.active_sonar_emitting(true):
							_pending_sonar_cues[u] = true
						elif order.type == Order.Type.ACTIVE_SONAR:
							pinging += 1
					if order.type == Order.Type.MOVE and not order.append and detour == null and u.needs_sea_room() and u.waypoints.size() > 1:
						detour = u
				if order.type == Order.Type.DEPLOY_COUNTERMEASURES:
					deployed.append(u)
				if order.type == Order.Type.ENGAGE:
					rounds_committed += maxi(_committed_for_order(u, order) - before, 0)
			else:
				refused += 1
				if refusal == "":
					refusal = _refusal_reason(u, order)
					refused_by = u.callsign
	# The last platform may have refused. Its reason belongs after the
	# refusal count, never in the acknowledgement from a different crew.
	if accepted > 0:
		order.receipt = accepted_receipt
	var receipt := _order_acknowledgement(Order.engage(order.track, order.weapon_id, rounds_committed)) if order.type == Order.Type.ENGAGE and accepted > 0 else ""
	if receipt != "":
		receipt += " · %d rounds committed" % rounds_committed
	if order.type == Order.Type.INTERCEPT:
		order.receipt = refusal if accepted == 0 else ""
		if accepted > 0:
			var away := int(_stats.get("launched", 0)) - interceptors_before
			receipt = _order_acknowledgement(order) + (" · %d interceptor%s away" % [away, "" if away == 1 else "s"] if away > 0 else " · cleared to fire as it closes")
	# The hotkey, button and menu all report the same wet sets. A queued order is silent.
	if order.type in [Order.Type.ACTIVE_SONAR, Order.Type.PASSIVE_SONAR] and acknowledged_by != null:
		if pinging > 0:
			SoundFx.play("ping", 0.5)
		if accepted == 1:
			receipt = DataDisplay.sonar_order_status(acknowledged_by)
		elif order.type == Order.Type.ACTIVE_SONAR:
			receipt = "Active sonar selected · %d pinging" % pinging
	if queued > 0:
		receipt = "Queued for submarine check-in · %d orders" % queued if queued == accepted else "%d orders sent · %d queued for submarine check-in" % [accepted - queued, queued]
	_report_orders(order, accepted, refused, receipt, "%s: %s" % [refused_by, refusal.to_lower()] if refusal != "" else "", acknowledged_by)
	if detour != null:
		radio.flash("Routing round the coast", "info", detour)
	_report_idle_countermeasures(deployed, order.countermeasure_kind)


## A pack fired with nothing for it to work on is still fired, and the commander is told: decoys
## act only on a seeker of their own kind that is close, and the cloud does not last.
func _report_idle_countermeasures(units: Array[Unit], kind: String) -> void:
	if units.is_empty():
		return
	var reach := DefensiveResponse.ACOUSTIC_RANGE_NM if kind == "acoustic" else DefensiveResponse.MISSILE_RANGE_NM
	var nearest := INF
	for entry: Dictionary in _commander_inbound():
		var r: ThreatReport = entry["report"]
		var torpedo := r.category == "torpedo"
		if torpedo != (kind == "acoustic") or r.seeker_cue == ("quiet" if kind == "radar" else "radar") or r.category == "shell":
			continue
		if r.close:
			nearest = 0.0  # heard loud enough to be on top of them, with no range to it
		if not r.has_place():
			continue
		for u: Unit in units:
			nearest = minf(nearest, u.position.distance_to(r.position_at(SimClock.sim_time)))
	if nearest <= reach:
		return
	var what: String = {"radar": "Chaff", "infrared": "Flares", "acoustic": "Decoy"}.get(kind, "Countermeasures")
	var seeker: String = {"radar": "radar seeker", "infrared": "heat seeker", "acoustic": "homing torpedo"}.get(kind, "seeker")
	var where := "the nearest is at %.1f nm" % nearest if nearest < INF else "none is held inbound"
	radio.flash("%s away with no %s inside %.1f nm: %s. It lasts %d s" % [what, seeker, reach, where, int(DefensiveResponse.ACTIVE_SECONDS)], "warn", units[0] if units.size() == 1 and _receives_report(units[0]) else null)


## Why one platform refused an order, in the words of the rule that refused it. Empty when the
## order type has no reason of its own to give.
static func _refusal_reason(u: Unit, order: Order) -> String:
	if order.receipt != "":
		return order.receipt
	if not u.is_engageable():
		return "Not deployed"
	match order.type:
		Order.Type.INTERCEPT:
			return AirDefence.intercept_rejection(u)
		Order.Type.ATTACK:
			return UnitManager.attack_rejection(u, order.track, order.weapon_id)
		Order.Type.JAM:
			return UnitManager.jam_rejection(u, order.track)
		Order.Type.INVESTIGATE:
			return UnitManager.investigation_rejection(u, order.track)
		Order.Type.ENGAGE:
			return UnitManager.engage_rejection(u, order)
		Order.Type.PATROL:
			return UnitManager.patrol_rejection(u, order.route)
		Order.Type.RETURN_TO_STATION:
			return UnitManager.station_rejection(u)
		Order.Type.SET_READY_ALERT:
			return AirMissionManager.ready_alert_rejection(u, order.aircraft_count)
		Order.Type.SNORKEL:
			return SubmarinePower.snorkel_rejection(u, order.automatic)
		Order.Type.ASW_SEARCH:
			return TowedArray.rejection(u, true)
		Order.Type.DEPLOY_DIPPING_SONAR:
			return DippingSonar.rejection(u)
		Order.Type.DEPLOY_COUNTERMEASURES:
			if u.countermeasure_reload_s > 0.0:
				return "Countermeasures reloading, %d s" % int(ceil(u.countermeasure_reload_s))
			return "No %s countermeasures aboard" % ("acoustic" if order.countermeasure_kind == "acoustic" else "chaff or flare")
		Order.Type.MOVE, Order.Type.SET_COURSE, Order.Type.SET_SPEED, Order.Type.STOP, Order.Type.CLEAR_WAYPOINTS, Order.Type.EVADE:
			if u.spec.max_speed_kn <= 0.0:
				return "A fixed site"
			if u.is_aircraft() and not u.airborne():
				return "Not airborne"
			if u.is_aircraft() and (u.returning or u.tanking_on != null):
				return "Returning to the deck" if u.returning else "Refuelling"
			if order.type == Order.Type.MOVE and u.needs_sea_room() and Terrain.is_land(order.target_pos):
				return "That point is on land"
			if order.type == Order.Type.SET_SPEED and u.patrol_active:
				return "No turning room in the patrol area at that speed"
		Order.Type.ACTIVATE_RADAR, Order.Type.SILENCE_RADAR:
			return "No radar fitted"
		Order.Type.ACTIVE_SONAR, Order.Type.PASSIVE_SONAR:
			return "No sonar fitted"
		Order.Type.SET_DEPTH:
			return "Not a submarine"
		Order.Type.SET_ALTITUDE:
			return "Not airborne"
		Order.Type.DEPLOY_SONOBUOY:
			return AviationManager.sonobuoy_rejection(u)
		Order.Type.SET_EMCON:
			return "Nothing aboard radiates"
		Order.Type.FORM_UP:
			return "Cannot join that formation"
	return ""


## The intercept order to every ship of the force that can take it: each clears the rounds its own
## picture holds (or the one named) and fires what is in reach now.
func _order_force_intercept(number := 0) -> void:
	var accepted := 0
	var refusal := ""
	var first: Unit = null
	var away_before := int(_stats.get("launched", 0))
	for u: Unit in simulation.unit_manager.get_faction_units(simulation.player_faction):
		if not u.alive or not _receives_report(u) or not CdsMenus.carries_interceptors(u):
			continue
		var order := Order.intercept()
		order.threat_number = number
		if simulation.unit_manager.issue_order(u, order):
			accepted += 1
			if first == null:
				first = u
		elif refusal == "":
			refusal = "%s: %s" % [u.callsign, (order.receipt if order.receipt != "" else AirDefence.intercept_rejection(u)).to_lower()]
	if accepted == 0:
		radio.advise("Cannot intercept: " + (refusal if refusal != "" else "no ship of the force carries anti-missile weapons"))
		return
	SoundFx.play("click", 0.05)
	var away := int(_stats.get("launched", 0)) - away_before
	var what := "inbound #%d" % number if number > 0 else "inbound weapons"
	radio.flash("Force engaging %s · %d ship%s cleared%s" % [what, accepted, "" if accepted == 1 else "s", " · %d interceptor%s away" % [away, "" if away == 1 else "s"] if away > 0 else " · firing as they close"], "good")
	voice.say("order_ack", first)


## Orders that carry a different value for each platform, such as each airframe's cruise altitude.
func _apply_unit_orders(pairs: Array) -> void:
	var accepted := 0
	var refused := 0
	var queued := 0
	var sample: Order = null
	var acknowledged: Order
	var acknowledged_by: Unit
	var volleys := {}
	var rounds_committed := 0
	var first_refusal := ""
	for pair: Array in pairs:
		var u: Unit = pair[0]
		if u.faction != simulation.player_faction or not map.selected.has(u):
			continue
		sample = pair[1]
		var before := _committed_for_order(u, sample)
		pair[1].execution_accepted = simulation.unit_manager.issue_order(u, pair[1])
		if pair[1].execution_accepted:
			accepted += 1
			if sample.receipt.begins_with("Queued for submarine"):
				queued += 1
			elif acknowledged_by == null and _receives_report(u):
				acknowledged_by = u
				acknowledged = sample
			if sample.type == Order.Type.ENGAGE:
				var key := "%s|%s" % [sample.track.id, sample.weapon_id]
				if not volleys.has(key):
					volleys[key] = {"track": sample.track, "weapon": sample.weapon_id, "rounds": 0}
				var committed := maxi(_committed_for_order(u, sample) - before, 0)
				volleys[key]["rounds"] += committed
				rounds_committed += committed
		else:
			refused += 1
			if first_refusal == "":
				var reason := _refusal_reason(u, pair[1])
				if reason != "":
					first_refusal = "%s: %s" % [u.callsign, reason.to_lower()]
	if sample != null:
		if accepted == 0 and first_refusal != "" and sample.type == Order.Type.ENGAGE:
			sample.receipt = first_refusal
		var receipts := PackedStringArray()
		for volley: Dictionary in volleys.values():
			receipts.append(_order_acknowledgement(Order.engage(volley["track"], volley["weapon"], volley["rounds"])))
		var receipt := "; ".join(receipts)
		if not receipts.is_empty():
			receipt += " · %d rounds committed" % rounds_committed
		if queued > 0:
			receipt = "Queued for submarine check-in · %d orders" % queued if queued == accepted else "%d orders sent · %d queued for submarine check-in" % [accepted - queued, queued]
		_report_orders(acknowledged if acknowledged != null else sample, accepted, refused, receipt, first_refusal, acknowledged_by)


func _committed_for_order(u: Unit, order: Order) -> int:
	if order.type != Order.Type.ENGAGE:
		return 0
	var spec := u.get_weapon(order.weapon_id)
	return simulation.weapon_manager.committed_rounds(u, spec, order.track) if spec != null else 0


## `refusal` is the first platform to refuse and its reason, "<callsign>: <reason>": a group order
## that only some platforms took says who did not and why.
func _report_orders(order: Order, accepted: int, refused: int, receipt_override: String, refusal: String, acknowledged_by: Unit) -> void:
	var attempted := accepted + refused
	if accepted > 0:
		SoundFx.play("click", 0.05)
		var receipt := receipt_override if receipt_override != "" else _order_acknowledgement(order)
		var speaker := acknowledged_by if map.selected.size() == 1 else null
		if speaker == null or accepted > 1:
			receipt += " · %d order%s accepted" % [accepted, "" if accepted == 1 else "s"]
		if refused > 0:
			receipt += " / %d refused" % refused
			if refusal != "":
				receipt += " · %s" % refusal
		radio.flash(receipt, "warn" if refused > 0 else "good", speaker)
		if acknowledged_by != null:
			voice.say(_ack_event(order, acknowledged_by), acknowledged_by, {"track": order.track})
		if order.type == Order.Type.SET_ROE and order.roe == Unit.Roe.FREE:
			radio.flash("Weapons free permits firing on unidentified contacts. Neutral sinkings can fail the mission.", "warn")
	elif attempted > 0:
		# The platform says it cannot; the console says why.
		var reporter := _first_own(map.selected)
		if reporter != null: voice.say("order_refused", reporter)
		if order.type == Order.Type.INVESTIGATE and not map.selected.is_empty():
			radio.advise(UnitManager.investigation_rejection(map.selected[0], order.track))
			return
		if order.type == Order.Type.ATTACK and not map.selected.is_empty():
			radio.advise("Cannot attack track %s: %s" % [DataDisplay.track_number_for_track(order.track), UnitManager.attack_rejection(map.selected[0], order.track, order.weapon_id).to_lower()])
			return
		if order.type == Order.Type.SET_SPEED and map.selected.any(func(u: Unit) -> bool: return u.patrol_active):
			radio.advise("Speed refused: allow more turning room in the patrol area, or assign a transit route")
			return
		if order.type == Order.Type.PATROL and not map.selected.is_empty():
			radio.advise(UnitManager.patrol_rejection(map.selected[0], order.route))
			return
		if order.type == Order.Type.RETURN_TO_STATION and not map.selected.is_empty():
			radio.advise("Cannot return to station: " + UnitManager.station_rejection(map.selected[0]).to_lower())
			return
		if order.type == Order.Type.INTERCEPT:
			radio.advise("Cannot intercept: " + (order.receipt if order.receipt != "" else "no hooked ship can engage").to_lower())
			return
		if order.type == Order.Type.ENGAGE:
			var reason := order.receipt
			if reason == "" and not map.selected.is_empty():
				reason = UnitManager.engage_rejection(map.selected[0], order)
			radio.advise("Cannot fire at track %s · %s" % [DataDisplay.track_number_for_track(order.track), reason if reason != "" else "no firing solution"])
			return
		var why := ""
		if order.type == Order.Type.MOVE:
			why = " — %s" % order.receipt.to_lower() if order.receipt != "" else " — pick a point in the water"
		elif refusal != "":
			why = " · %s" % refusal
		radio.advise("Order refused by %d selected platform%s%s" % [refused, "" if refused == 1 else "s", why])
		if order.type == Order.Type.MOVE:
			map.add_effect(order.target_pos, "refused")
			_world_view.add_effect(order.target_pos, "refused")
	else:
		radio.advise("Select a controllable platform first")


## "Mother" is a ship. Follow the actual destination, including a
## diversion away from the carrier and a return outside the chart.
static func _return_call(a: Unit) -> String:
	var base := a.recovery_base if a != null else null
	return "aircraft_rtb" if base != null and base.spec.flight_facility() != "airfield" else "field_rtb"


static func _ack_event(order: Order, speaker: Unit = null) -> String:
	match order.type:
		Order.Type.ENGAGE, Order.Type.ATTACK:
			return "attack_ack"
		Order.Type.INVESTIGATE:
			return "investigate_ack"
		Order.Type.MOVE, Order.Type.SET_COURSE:
			return "course_ack"
		Order.Type.SET_SPEED:
			return "speed_ack"
		Order.Type.PATROL:
			return "patrol_ack"
		Order.Type.LAUNCH_AIRCRAFT:
			return "launch_ack"
		Order.Type.RETURN_TO_BASE:
			return _return_call(speaker)
	return "order_ack"


## The first communicating own unit: a disconnected crew cannot acknowledge a group order.
func _first_own(units: Array) -> Unit:
	for u: Unit in units:
		if u.faction == simulation.player_faction and u.alive and _receives_report(u):
			return u
	return null


## A short crew response ties the command to the platform and the plotted target.
static func _order_acknowledgement(order: Order) -> String:
	if order.receipt != "": return order.receipt
	match order.type:
		Order.Type.MOVE:
			return "Waypoint added, aye" if order.append else "Making for the ordered position, aye"
		Order.Type.PATROL:
			return "Establishing patrol, aye"
		Order.Type.RETURN_TO_STATION:
			return "Returning to station, aye"
		Order.Type.SET_AUTO_RETURN:
			return "Auto-return to station %s, aye" % ("on" if order.automatic else "off")
		Order.Type.SET_READY_ALERT:
			return "Ready alert stood down, aye" if order.aircraft_count <= 0 else "%d fighters on ready alert, aye" % order.aircraft_count
		Order.Type.JAM:
			return "Jamming track %s, aye" % DataDisplay.track_number_for_track(order.track) if order.track != null else "Jamming every radar in reach, aye"
		Order.Type.INVESTIGATE:
			return "Investigating track %s" % DataDisplay.track_number_for_track(order.track)
		Order.Type.ATTACK:
			var chosen := DataDB.weapon(order.weapon_id) if order.weapon_id != "" else null
			return "Attacking track %s%s" % [DataDisplay.track_number_for_track(order.track), " with %s" % chosen.compact_name() if chosen != null else ""]
		Order.Type.ENGAGE:
			var weapon := DataDB.weapon(order.weapon_id)
			return "Engaging track %s, %d × %s" % [DataDisplay.track_number_for_track(order.track), order.salvo, weapon.compact_name() if weapon != null else order.weapon_id]
		Order.Type.STOP:
			return "All stop, aye"
		Order.Type.RETURN_TO_BASE:
			return "Returning to %s" % (order.recovery_base.callsign if order.recovery_base != null else "base")
		Order.Type.DEPLOY_SONOBUOY:
			return "Sonobuoy listening · Hover over the ring for depth and time remaining"
		Order.Type.INTERCEPT:
			return "Engaging inbound #%d" % order.threat_number if order.threat_number > 0 else "Engaging inbound weapons"
	return order.describe().capitalize() + ", aye"


func _toggle_radar_on_selection() -> void:
	var capable := 0
	var active := 0
	for u in map.selected:
		if u.has_radar():
			capable += 1
			if u.radar_on:
				active += 1
	if capable == 0:
		radio.advise("The selection has no radar")
		return
	var silencing := active == capable
	_apply_order_to_selection(Order.silence_radar() if silencing else Order.activate_radar())
	_report_radar_change(silencing)


## Says what a sensor switch did to the picture, in words the chart's shading also shows: what
## coverage the hooked platforms gave up or added, and what still covers the force. Reads only the
## commander's own units.
func _report_radar_change(switched_off: bool) -> void:
	var own: Array = map.selected.filter(func(u: Unit) -> bool: return u.faction == simulation.player_faction)
	if own.is_empty():
		return
	var still := SensorCoverage.discs(map._own_units())
	var radars := still.filter(func(d: Vector4) -> bool: return d.w == SensorCoverage.RADAR_SURFACE).size()
	if switched_off:
		radio.advise("Radar silent on %d platform%s · %d radar%s still lighting the chart · contacts only they held go stale in a minute; ESM still hears emitters" % [own.size(), "" if own.size() == 1 else "s", radars, "" if radars == 1 else "s"])
	else:
		radio.advise("Radar radiating on %d platform%s · %d radar%s lighting the chart · your emissions can now be heard by enemy ESM" % [own.size(), "" if own.size() == 1 else "s", radars, "" if radars == 1 else "s"])


## Formation orders are per-unit, so they cannot go through the broadcast path.
func _apply_formation(pattern: String) -> void:
	var own: Array = []
	for u in map.selected:
		if u.faction == simulation.player_faction and not u.is_aircraft():
			own.append(u)
	if own.size() < 2:
		radio.advise("Select a leader and at least one consort to form up")
		return
	if own[0].in_formation():
		simulation.unit_manager.issue_order(own[0], Order.break_formation())
	var accepted := 0
	var queued := 0
	var axis := -1.0
	if pattern in ["aaw_screen", "asw_screen"]:
		var nearest := INF
		for t: Track in simulation.track_manager.get_tracks(simulation.player_faction):
			if t.status != Track.Status.ACTIVE or t.identity != "HOSTILE" or t.is_bearing_only(): continue
			if pattern == "aaw_screen" and t.domain != "air": continue
			if pattern == "asw_screen" and t.domain != "subsurface": continue
			var distance: float = SubmarineComms.reported_position(own[0]).distance_squared_to(t.position)
			if distance < nearest:
				nearest = distance
				axis = Geo.bearing_deg(SubmarineComms.reported_position(own[0]), t.position)
	for entry: Dictionary in Formation.assign(own, pattern, 1.0, axis):
		var consort: Unit = entry["unit"]
		if simulation.unit_manager.issue_order(consort, entry["order"]):
			accepted += 1
			if entry["order"].receipt.begins_with("Queued for submarine"): queued += 1
			if pattern == "asw_screen" and TowedArray.rejection(consort, true) == "":
				simulation.unit_manager.issue_order(consort, Order.asw_search())
	radio.flash("%s: %d consorts assigned on %s%s" % [pattern.to_upper(), accepted - queued, own[0].callsign, " · %d queued for submarine check-in" % queued if queued > 0 else ""], "good")
	var reporter := _first_own(own)
	if reporter != null and accepted > queued: voice.say("order_ack", reporter)


func _store_control_group(number: int) -> void:
	var members := {}
	for u: Unit in map.selected:
		if u.alive and u.faction == simulation.player_faction:
			members[u.id] = true
	var ids := members.keys()
	if ids.is_empty():
		radio.advise("Select friendly platforms before saving a group")
		return
	_control_groups[number] = ids
	command_bar.groups.refresh(_control_groups, map)
	radio.advise("Group %d saved. Recall with Groups or %s%d." % [number, "" if classic_keys else "Alt+", number])


func _recall_control_group(number: int) -> void:
	var ids: Array = _control_groups.get(number, [])
	var own := SelectionGroups.resolve(ids, SelectionGroups.by_id(map))
	if own.is_empty():
		command_bar.groups.refresh(_control_groups, map)
		radio.advise("Group %d has no available platforms" % number)
		return
	map.select_units(own)
	map.center_on_selection()
	if own.size() < ids.size():
		radio.advise("Group %d recalled. %d of %d available." % [number, own.size(), ids.size()])


func _toggle_emcon_on_selection() -> void:
	var state := orders_panel._selection_state("emcon")
	if state < 0:
		radio.advise("Select a controllable platform first")
		return
	# OFF/FREE and MIXED both converge to SILENT; only an all-silent selection returns FREE.
	_apply_order_to_selection(Order.set_emcon(state != 1))


## Active can be ordered before the dome is wet. Sound its first transmission only
## while the commander is still following that platform. Group starts share a cue.
func _consume_sonar_cue() -> bool:
	var heard := false
	for u: Unit in _pending_sonar_cues.keys():
		if u.faction != simulation.player_faction or not _receives_report(u) or not u.is_engageable() or not u.active_sonar_on or not map.selected.has(u):
			_pending_sonar_cues.erase(u)
		elif u.active_sonar_emitting(true):
			_pending_sonar_cues.erase(u)
			heard = true
	return heard


func _toggle_sonar_on_selection() -> void:
	var capable := 0
	var active := 0
	for u in map.selected:
		if u.has_sonar():
			capable += 1
			if u.active_sonar_on:
				active += 1
	if capable == 0:
		radio.advise("The selection has no sonar")
		return
	var quieting := active == capable
	_apply_order_to_selection(Order.passive_sonar() if quieting else Order.active_sonar())


## These callbacks receive the commander's known contact, including its last plot after loss.
func _report_contact(t: Track, message: String, severity: String) -> void:
	radio.flash(message, severity, null, Vector2.INF if t.is_bearing_only() else t.position)


func _on_track_added(faction: String, t: Track) -> void:
	if faction != simulation.player_faction or not _commander_sees_track(t):
		return
	_keep_contact_hooked()
	_call_new_contact(t)


func _on_track_classified(faction: String, t: Track) -> void:
	if faction != simulation.player_faction or not _commander_sees_track(t):
		return
	_call_classification(t)


## The hook is on a contact, not on one picture's copy of it. When the plot takes over a contact a
## boat was reporting, or drops one a boat still holds, the hook moves to the track now shown.
func _keep_contact_hooked() -> void:
	var hooked := map.selected_track
	if hooked == null:
		return
	var shown := CommanderPicture.track_on(simulation.track_manager, simulation.unit_manager, simulation.player_faction, hooked)
	if shown == null or shown == hooked:
		return
	var inspecting := map.inspection_track() == hooked
	map.select_track(shown)
	if not inspecting:
		map.select_units(map.selected.duplicate())


func _on_clock_tick(_dt: float) -> void:
	_pause_timer.check_deadline()
	_flight_pause.validate(simulation.player_faction)
	_keep_contact_hooked()
	_flush_round_reports()
	_report_damage_control()


## A ship fighting a fire or flooding reports her damage-control state every few minutes, so a
## casualty that ends in her loss is never a surprise a quarter of an hour after the hit.
func _report_damage_control() -> void:
	var now := SimClock.sim_time
	for u: Unit in simulation.unit_manager.get_faction_units(simulation.player_faction):
		if not u.alive or u.is_aircraft() or (u.fire <= 0.0 and u.flooding <= 0.0):
			_dc_reported.erase(u)
			continue
		if not _dc_reported.has(u):
			# The hit itself was reported; the first state report follows a round of the parties.
			_dc_reported[u] = now
			continue
		if now - float(_dc_reported[u]) < DC_REPORT_INTERVAL_S or not _receives_report(u):
			continue
		_dc_reported[u] = now
		radio.flash(damage_control_report(u), "alert" if Damage.health_fraction(u) < 0.35 else "warn", u)


## "Damage control: fire spreading, flooding held · hull 46%".
static func damage_control_report(u: Unit) -> String:
	var parts := PackedStringArray()
	if u.fire > 0.0:
		parts.append("fire %s" % _casualty_word(u.fire))
	if u.flooding > 0.0:
		parts.append("flooding %s" % _casualty_word(u.flooding))
	return "Damage control: %s · hull %d%%" % [", ".join(parts), roundi(Damage.health_fraction(u) * 100.0)]


static func _casualty_word(level: float) -> String:
	if level >= 0.6:
		return "out of control"
	if level >= 0.3:
		return "serious"
	return "being fought"


## A unit off the link reports its own picture by voice. TrackManager says so, as it happens, with
## two signals of its own; without them the same reports are made by _call_private_contacts.
func _connect_private_contact_reports(source: Object) -> void:
	if source.has_signal("local_track_added"):
		source.connect("local_track_added", _on_local_track_added)
	if source.has_signal("local_track_classified"):
		source.connect("local_track_classified", _on_local_track_classified)


## Whether a contact aboard an off-link unit is the commander's news: that unit reports to him and
## the networked plot does not hold the contact already.
func _private_report_due(observer: Unit, t: Track) -> bool:
	return t != null and CommanderPicture.reports_privately(observer) and CommanderPicture.plotted(simulation.track_manager, simulation.player_faction, t.truth) == null


func _on_local_track_added(observer: Unit, t: Track) -> void:
	if observer == null or t == null or observer.faction != simulation.player_faction:
		return
	if _private_report_due(observer, t):
		_call_new_contact(t)


func _on_local_track_classified(observer: Unit, t: Track) -> void:
	if observer == null or t == null or observer.faction != simulation.player_faction:
		return
	if _private_report_due(observer, t):
		# A contact he was never told of (the plot held it when the boat gained it, and has since
		# dropped it) is called first, so the classification has something to refer to.
		_call_new_contact(t)
		_call_classification(t)


## Everything on the commander's picture from a unit's own report gets called. This catches what
## no signal announces: a contact a boat gained while out of touch and still holds now that it has
## come up to report.
func _call_private_contacts() -> void:
	for t: Track in map._visible_tracks():
		if not t.networked:
			_call_new_contact(t)
			_call_classification(t)


## A contact is known by its track number, which every picture shares. A track without one (built
## by hand rather than by the track manager) stands for itself.
static func _contact_key(t: Track) -> Variant:
	return t.id if t.id != "" else t


func _call_new_contact(t: Track) -> void:
	if _contacts_called.has(_contact_key(t)):
		return
	_contacts_called[_contact_key(t)] = ""
	if _contact_stops_clock(t):
		SimClock.drop_to_realtime()
	_stats["contacts"] += 1
	_report_contact(t, "New contact, track %s (%s)" % [DataDisplay.track_number_for_track(t), DataDisplay.source_text(t.source)], "warn")
	SoundFx.play("contact", 0.5)
	voice.say("new_contact", null, {"track": t})
	contact_panel.refresh()
	Debug.event("[Contact] %s gained on %s at %.1f nm from the nearest of ours" % [t.id, t.source, _nearest_own_distance(t.position)])


## Time compression is given up for what may need an order now: a weapon inbound, a hit, a new
## contact by radar, sonar or sight, or anything held hostile. A line of electronic support alone,
## a radar heard far off and not held hostile, is called and plotted but leaves the clock running;
## a busy sea is full of them.
static func _contact_stops_clock(t: Track) -> bool:
	return t.identity == "HOSTILE" or t.source != "esm"


## What a classification call says about a track, so the same news from a second picture is not
## called twice. Empty while there is nothing to call.
static func _classification_call(t: Track) -> String:
	if t.classification == Track.Classification.CLASS_KNOWN:
		return "class:%s:%s%s" % [t.known_class, t.assumption, t.identity]
	if t.classification == Track.Classification.IDENTIFIED:
		return "id:%s" % t.known_callsign
	return ""


func _call_classification(t: Track) -> void:
	var call := _classification_call(t)
	if call == "" or str(_contacts_called.get(_contact_key(t), "")) == call:
		return
	_contacts_called[_contact_key(t)] = call
	if t.classification == Track.Classification.CLASS_KNOWN:
		if _contact_stops_clock(t):
			SimClock.drop_to_realtime()
		if t.confirmed_hostile():
			_stats["classified"] += 1
		_report_contact(t, "Track %s classified %s, %s" % [DataDisplay.track_number_for_track(t), t.known_class, ("assumed " if t.assumption == "assumed" else "") + t.identity.to_lower()], "alert" if t.identity == "HOSTILE" else "info")
		SoundFx.play("classified", 0.5)
		if t.confirmed_hostile():
			voice.say("contact_hostile", null, {"track": t})
		Debug.event("[Contact] %s classified as %s (%s)" % [t.id, t.known_class, t.identity])
	elif t.classification == Track.Classification.IDENTIFIED:
		_report_contact(t, "Track %s identified as %s" % [DataDisplay.track_number_for_track(t), t.known_callsign], "info")


## A picture has dropped a track. It is the commander's loss when he held the contact through that
## picture and no other picture he hears from still holds it.
func _on_track_lost(picture: String, t: Track) -> void:
	if t.owner_faction != simulation.player_faction:
		return
	var was_held := t.networked
	if picture != simulation.player_faction:
		# One unit's own picture: his only if that unit was reporting it to him by voice.
		was_held = _contacts_called.has(_contact_key(t)) and t.contributors.keys().any(func(u: Unit) -> bool: return CommanderPicture.reports_privately(u))
	if not was_held:
		return
	var still := CommanderPicture.track_on(simulation.track_manager, simulation.unit_manager, simulation.player_faction, t)
	if still != null and still != t:
		_keep_contact_hooked()
		return
	_contacts_called.erase(_contact_key(t))
	_report_contact(t, "Track %s lost" % DataDisplay.track_number_for_track(t), "warn")


func _all_controllable(units: Array) -> bool:
	if not _all_command_authorized(units):
		return false
	for u: Unit in units:
		# Hangar/deck aircraft remain inspectable in the roster, but they are not an active
		# command element until launch. Keeping this gate aligned with UnitManager avoids a
		# dock full of actions that will all be refused.
		if not u.is_engageable():
			return false
	return true


func _all_command_authorized(units: Array) -> bool:
	if units.is_empty():
		return false
	for u: Unit in units:
		if u.faction != simulation.player_faction or not u.alive:
			return false
	return true


func _all_mobile_command_authorized(units: Array) -> bool:
	if not _all_command_authorized(units):
		return false
	for u: Unit in units:
		if u.spec.max_speed_kn <= 0.0:
			return false
	return true


func _all_movable(units: Array) -> bool:
	if not _all_controllable(units):
		return false
	for u: Unit in units:
		if not u.is_engageable() or u.spec.max_speed_kn <= 0.0 or (u.is_aircraft() and not u.airborne()):
			return false
	return true

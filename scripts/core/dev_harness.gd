class_name DevHarness
extends RefCounted
## Command-line scaffolding for driving the game without a person at the keyboard: scripted
## engagements, scenario sweeps, state dumps and screenshots. None of this is gameplay. It lives
## apart from Main so the wiring file stays readable, and it is the only place that should ever
## read OS.get_cmdline_user_args().
##
## Flags, all passed after a bare `--`:
##   --scenario=res://path       load this scenario instead of the default
##   --seed=N                    pin every generator, so runs repeat exactly
##   --autopilot                 let the opposing-force AI command the player's side as well
##   --classic-keys              use the Classic key layout (P pause, T time step, Tab next platform…)
##   --preset=classic            play under the Classic gameplay options (8× actual ceiling, manual
##                               missile defence, attack on orders); any driven run is Normal
##                               otherwise, and never reads or saves the player's own options
##   --start-paused             take command paused, including before a scripted advance
##   --fastforward=S             advance S seconds of simulation immediately
##   --stop-at-result            end a fast-forward at the exact mission result tick
##   --load=PATH                 restore a saved engagement after the scenario starts (for example
##                               the late Taiwan Strait save tools/sim_bench.gd leaves in work/bench)
##   --autoplay=S                crude stand-in player: engage, advance, repeat, for S seconds
##   --combat / --defence        scripted engagement sequences from Milestones 3 and 4
##   --defence-once / --engage-once   fire one salvo and stop with rounds still in the air
##   --ping                      player surface ships go active on sonar at the start
##   --select / --form           select the player's ships, optionally in a screen formation
##   --silence=CALLSIGN[,..]     switch those own platforms' radars off, or `all`, for coverage shots
##   --quick-cap                 the player's first carrier flies a quick CAP 30 nm ahead, before any fast-forward
##   --move-mode                 leave Plot Move armed, for UI screenshots and interaction smoke
##   --open-palette              open the searchable Actions palette
##   --open-air-ops              open aircraft type selection and landing controls
##   --aviation-smoke            verify launch, landing, turnaround and Air Operations UI
##   --fleet-workshop-smoke      verify custom authoring, waves, formations and defensive controls
##   --scenario-storage=PATH     use an isolated custom-mission directory for development
##   --pick=CALLSIGN             select one own unit and hook the first track, for screenshots
##   --pick-own=CALLSIGN         select one own unit and hook no track, so the data panel shows the
##                               unit and not a contact (the first track is often a stale one)
##   --run[=N]                   unpause at time-compression step N (0 is 1x) before the hold, so
##                               a screenshot shows things moving
##   --sink-after=S              S seconds into the hold, the selected unit is lost, to show it sink
##   --log-launches              print the simulation time of every launch and impact, to find a moment to shoot
##   --engage-after=S            S seconds into the hold, the selection fires on the hooked or
##                               nearest hostile track, so a screenshot catches the launch
##   --open-editor               open the scenario editor on the loaded scenario, for screenshots
##   --open-menu[=SHELF]         open the operations desk, on one shelf (operations, training, custom, cold_war, atlantic, pacific, gulf_med, all)
##   --brief                     open the briefing board
##   --no-ai                     disable every AI controller
##   --reload-check              fight a while, restart, and report that state was cleared
##   --debug                     turn on the truth overlay
##   --rings                     show the sensor coverage layer (F4), for screenshots
##   --world-view=full|swap      give the 3D view the whole window, or swap it with the chart
##   --world-quality=MODE        3D quality for this run only (auto, full, performance)
##   --world-camera=NAME         3D camera: tether, flyby, action or detached
##   --boards[=N]                open the status boards (0 orders, 1 task group, 2 track file, 3 comms)
##   --cds-menu                  open the right-click CDS menu over the chart, for screenshots
##   --graticule                 turn the chart's lat/long graticule on, for screenshots
##   --weapon-ranges             show the weapon envelopes and their legend (Shift+R)
##   --key                       show the chart's symbol key (F2), for screenshots
##   --no-relief                 turn the chart's relief shading off (F6), for screenshots
##   --symbols=N                 chart symbol mode: 0 NTDS, 1 small, 2 medium, 3 large graphic symbols
##   --tags                      show the chart's tags (second line under each track number)
##   --range-circle=NM           fix a quick range circle of NM round the hooked unit, for screenshots
##   --route=DX,DY[;DX,DY...]    order the hooked units along legs offset in nm from the first, for screenshots
##   --chart-view=X,Y[,PPN]      centre the chart on this world point (nm), optionally at this scale
##   --radio=TEXT                post a line on the chart's radio line (spoken by the selection)
##   --world-focus=track         drop the selection and hook the first plotted contact, for screenshots
##   --world-azimuth=DEG         turn the tether this far round its subject from the default
##   --tab=N                     open the orders board on tab N (0 navigation … 4 defence), for screenshots
##   --world-hours=H             move the 3D sky H hours on to inspect dusk, night or moonrise
##   --world-look=DEG            turn the tether so the camera looks along this true bearing
##   --world-pitch=DEG / --world-zoom=F   the tether's height angle and range multiple
##   --run[=N]                   resume the clock at speed index N after the other flags, for screenshots
##   --ignite=CALLSIGN           start a fire and some flooding aboard one own ship, for screenshots
##   --show-report               end the mission as a victory and open the after-action report
##   --status                    open the briefing as the in-mission status board (a grey dialog)
##   --dump                      print a full state report and quit, without touching the renderer
##   --hold=S --screenshot=PATH  wait S seconds, save a PNG, dump state and quit (windowed only)
##   --perf=S                    after a second to settle, sample S seconds of frames and print the
##                               frame budget: frame times, script time by path (chart, regional map,
##                               data display, 3D view, simulation ticks, shell), draw calls and
##                               memory. Add --run to measure with the clock going. Quits after,
##                               unless --screenshot follows (its hold then starts after the sample).
##   --perf-autosave=S           force an autosave S seconds into the --perf sample, so its frames are
##                               in the budget; it is written under user://dev-perf-saves, not with
##                               the player's saves
##   --perf-hold-rate            keep the clock at the rate --run set through the --perf sample: an
##                               engagement event drops it to real time, and the sample would then
##                               measure 1x; each drop is undone at the next frame and counted
##   --perf-no-draw              draw no viewport through the --perf sample, so a frame costs only
##                               its scripts and engine processing: under a software renderer this
##                               is the nearest stand-in for a machine whose GPU keeps up, and the
##                               only way to see how ticks space the frames
##   --perf-fps=N                cap the frame rate at N through the --perf sample (Engine.max_fps),
##                               a stand-in for a display's refresh when no viewport is drawn
##   --clock-budget=MS           the clock's per-frame stepping budget for this run (0 turns it off)
##   --clock-target=MS           the frame interval the clock's adaptive budget aims at (0 turns
##                               the adaptive budget off, leaving the flat --clock-budget). A
##                               recording (--write-movie) steps without a budget whatever these say

## How far past a refresh interval a frame must run to count as having missed it (ms).
const LATE_MS := 1.0

var main: Main


func _init(owner: Main) -> void:
	main = owner


## Reads a numeric flag such as --seed=7. Static so Main can use it during startup.
static func arg(args: PackedStringArray, prefix: String, fallback: float) -> float:
	for a in args:
		if a.begins_with(prefix):
			return float(a.get_slice("=", 1))
	return fallback


## --pick and --pick-own: selects the player's unit with this callsign and says whether there was
## one. With `hook_track` the first track is hooked as well, which hands the data panel to that
## contact; without it the panel stays on the unit.
func pick(callsign: String, hook_track := true) -> bool:
	var found := false
	for u in main.simulation.unit_manager.get_faction_units(main.simulation.player_faction):
		if u.callsign == callsign:
			found = true
			main.map.select_units([u])
			var tracks: Array = main.simulation.track_manager.get_tracks(main.simulation.player_faction)
			if hook_track and not tracks.is_empty():
				main.map.select_track(tracks[0])
			print("[Dev] picked %s" % callsign)
	return found


func handle_flags() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--weapon-control-smoke"):
		load("res://scripts/core/weapon_control_smoke.gd").run(main)
		return
	if args.has("--fleet-workshop-smoke"):
		load("res://scripts/core/fleet_workshop_smoke.gd").run(main)
		return
	if args.has("--cold-war-smoke"):
		load("res://scripts/core/cold_war_smoke.gd").run(main)
		return
	if args.has("--aviation-smoke"):
		load("res://scripts/core/aviation_smoke.gd").run(main)
		return
	var shot := ""
	var fast_forward := 0.0
	for a in args:
		if a.begins_with("--screenshot="):
			shot = a.get_slice("=", 1)
		elif a.begins_with("--fastforward="):
			fast_forward = float(a.get_slice("=", 1))
	# A scripted run wants the event log whatever the build; a player's console does not.
	Debug.log_events = true
	if args.has("--debug"):
		Debug.enabled = true
	if args.has("--rings"):
		main.map.show_rings = true
	if args.has("--weapon-ranges"):
		main.map.show_weapon_ranges = true
	if args.has("--key"):
		main.map.show_key = true
	if args.has("--graticule"):
		main.map.show_graticule = true
	if args.has("--no-relief"):
		main.map.show_terrain = false
	if args.has("--tags"):
		main.map.show_tags = true
	main.map.set_symbol_mode(int(arg(args, "--symbols=", 0.0)))
	if args.has("--autopilot"):
		print("[Dev] the AI is commanding both sides")
	if args.has("--no-ai"):
		main.simulation.ai_enabled = false
		print("[Dev] AI disabled")
	if args.has("--ping"):
		for u in main.simulation.unit_manager.get_faction_units(main.simulation.player_faction):
			if u.has_sonar() and not u.is_submarine():
				main.simulation.unit_manager.issue_order(u, Order.active_sonar())
		print("[Dev] player surface units are pinging")
	if args.has("--log-launches"):
		main.simulation.weapon_manager.weapon_launched.connect(func(shooter: Unit, spec: WeaponSpec, t: Track, rounds: int) -> void:
			print("[Dev] t=%.0f %s fires %d x %s at %s" % [SimClock.sim_time, shooter.callsign, rounds, spec.display_name, t.id]))
		main.simulation.weapon_manager.interceptor_launched.connect(func(shooter: Unit, spec: WeaponSpec, _threat: Weapon, rounds: int) -> void:
			print("[Dev] t=%.0f %s defends with %d x %s" % [SimClock.sim_time, shooter.callsign, rounds, spec.display_name]))
		main.simulation.weapon_manager.weapon_impact.connect(func(_faction: String, spec: WeaponSpec, target: Unit, hit: bool) -> void:
			print("[Dev] t=%.0f %s %s %s" % [SimClock.sim_time, spec.display_name, "hits" if hit else "misses", target.callsign]))
	if args.has("--quick-cap"):
		for u in main.simulation.unit_manager.get_faction_units(main.simulation.player_faction):
			if not u.is_aircraft() and u.spec.flight_facility() == "catobar":
				var o := main.simulation.air_mission_manager.quick_order(u, AirMission.Kind.CAP, u.position + Geo.heading_to_vector(u.heading_deg) * 30.0)
				if o != null:
					main.simulation.unit_manager.issue_order(u, o)
				break
	if fast_forward > 0.0:
		var started := SimClock.sim_time
		if args.has("--stop-at-result"):
			for tick in int(fast_forward / SimClock.TICK_DT):
				if main.simulation.mission_manager.result != MissionManager.Result.RUNNING:
					break
				SimClock.advance(SimClock.TICK_DT)
		else:
			SimClock.advance(fast_forward)
		print("[Dev] fast-forwarded %.2f s" % (SimClock.sim_time - started))
	for a in args:
		if a.begins_with("--load="):
			var path := a.get_slice("=", 1)
			var why := main.load_engagement(ProjectSettings.globalize_path(path) if path.begins_with("res://") or path.begins_with("user://") else path, true)
			print("[Dev] loaded %s at %s" % [path, SimClock.datetime_string()] if why == "" else "[Dev] cannot load %s: %s" % [path, why])
	for a in args:
		if a.begins_with("--silence="):
			var names := a.get_slice("=", 1).split(",")
			for u in main.simulation.unit_manager.get_faction_units(main.simulation.player_faction):
				if names.has("all") or names.has(u.callsign):
					main.simulation.unit_manager.issue_order(u, Order.silence_radar())
	if args.has("--select"):
		var own: Array = []
		for u in main.simulation.unit_manager.get_faction_units(main.simulation.player_faction):
			if not u.is_aircraft() and u.spec.max_speed_kn > 0.0:
				own.append(u)
		main.map.select_units(own)
		if args.has("--form"):
			main._apply_formation("screen")
			main.map.select_units([own[0]] if not own.is_empty() else [])
	for a in args:
		if a.begins_with("--pick="):
			pick(a.get_slice("=", 1))
		elif a.begins_with("--pick-own="):
			pick(a.get_slice("=", 1), false)
	if args.has("--open-editor"):
		main._editor.load_dict(main.simulation.scenario)
		main._show_editor()
		print("[Dev] editor opened")
	if args.has("--reload-check"):
		_run_reload_check()
	if args.has("--combat"):
		_run_scripted_engagement()
	var autoplay := arg(args, "--autoplay=", 0.0)
	if autoplay > 0.0:
		_run_autoplay(autoplay)
	if args.has("--defence"):
		_run_scripted_defence()
	if args.has("--defence-once"):
		var closing := 0.0
		while main.simulation.track_manager.get_tracks("RED").is_empty() and closing < 20000.0:
			SimClock.advance(60.0)
			closing += 60.0
		_auto_engage_faction("RED")
		SimClock.advance(float(arg(args, "--advance=", 75.0)))  # rounds and interceptors both airborne
		main.map.select_units(main.simulation.unit_manager.get_faction_units(main.simulation.player_faction))
	if args.has("--engage-once"):
		var closing := 0.0
		while main.simulation.track_manager.get_tracks(main.simulation.player_faction).is_empty() and closing < 20000.0:
			SimClock.advance(60.0)
			closing += 60.0
		var blue := main.simulation.unit_manager.get_faction_units(main.simulation.player_faction)
		main.map.select_units(blue)
		var tracks := main.simulation.track_manager.get_tracks(main.simulation.player_faction)
		if not tracks.is_empty():
			main.map.select_track(tracks[0])
		_auto_engage()
		SimClock.advance(90.0)  # leave rounds in flight for the screenshot
	if args.has("--smoke"):
		var blue := main.simulation.unit_manager.get_faction_units(main.simulation.player_faction)
		main.map.select_units(blue)
		main._apply_order_to_selection(Order.move(Vector2(0.0, 20.0)))
		SimClock.set_speed_index(5)
		SimClock.set_paused(false)
	if args.has("--move-mode"):
		main.map.set_move_mode(true)
	if args.has("--open-palette"):
		main._toggle_command_palette()
	if args.has("--open-air-ops"):
		main._hide_screens()
		main._toggle_air_operations()
	if args.has("--open-library"):
		main._toggle_library()
		main._library._search.text = "F-35"
		main._library._filter("F-35")
	for a in args:
		if a == "--open-menu" or a.begins_with("--open-menu="):
			main._show_menu()
			if a.begins_with("--open-menu="):
				main._menu._set_era(a.get_slice("=", 1))
			print("[Dev] operations desk opened")
	for a in args:
		if a.begins_with("--inspect="):
			main._inspect_asset(a.get_slice("=", 1), args.has("--weapon"))
		elif a.begins_with("--view="):
			main._library._stage.set_view(a.get_slice("=", 1))
		elif a.begins_with("--zoom="):
			_zoom_after_layout(float(a.get_slice("=", 1)))
		elif a.begins_with("--chart-view="):
			_chart_view_after_layout(a.get_slice("=", 1))
		elif a.begins_with("--route=") and not main.map.selected.is_empty():
			var origin: Vector2 = main.map.selected[0].position
			var legs := a.get_slice("=", 1).split(";")
			for u: Unit in main.map.selected:
				for i in legs.size():
					var d := legs[i].split(",")
					main.simulation.unit_manager.issue_order(u, Order.move(origin + Vector2(float(d[0]), float(d[1])), i > 0))
		elif a.begins_with("--range-circle="):
			_range_circle_after_layout(float(a.get_slice("=", 1)))
		elif a.begins_with("--radio="):
			var speaker: Unit = main.map.selected[0] if not main.map.selected.is_empty() else null
			main.map.post_message(a.get_slice("=", 1), "info", speaker)
		elif a.begins_with("--tab="):
			main.status_boards.open_board(StatusBoards.BOARD_ORDERS)
			main.orders_panel._tabs.current_tab = int(a.get_slice("=", 1))
		elif a.begins_with("--boards"):
			main.status_boards.open_board(int(a.get_slice("=", 1)) if a.contains("=") else StatusBoards.BOARD_ORDERS)
		elif a.begins_with("--ignite="):
			for u in main.simulation.unit_manager.units:
				if u.callsign == a.get_slice("=", 1):
					Damage.apply(u, u.spec.health * 0.45)
					u.fire = 0.65
					u.flooding = 0.3
					u.dc_fortune = 0.7
	if args.has("--show-report"):
		main._stats = {"hostile_rounds": 6, "intercepted": 4, "decoyed": 1, "hits_taken": 1, "launched": 9, "decoys_used": 3, "own_rounds": 4, "hits_scored": 2, "contacts": 5, "classified": 2, "sorties": 1}
		main._kills = PackedStringArray(["Rassvet"])
		main._on_mission_ended("VICTORY", "The convoy reached the handover box with its cargo intact.")
	if args.has("--status"):
		main._show_briefing()
		print("[Dev] mission status board opened")
	for a in args:
		if a.begins_with("--world-view="):
			if a.get_slice("=", 1) == "full":
				main._toggle_world_full()
			elif a.get_slice("=", 1) == "swap":
				main._swap_views()
			print("[Dev] world view %s" % a.get_slice("=", 1))
		elif a.begins_with("--world-camera="):
			var modes := {"tether": WorldView.CAM_TETHER, "flyby": WorldView.CAM_FLYBY, "action": WorldView.CAM_ACTION, "detached": WorldView.CAM_DETACHED}
			main._world_view.set_camera_mode(int(modes.get(a.get_slice("=", 1), WorldView.CAM_TETHER)))
		elif a.begins_with("--world-azimuth="):
			main._world_view.set_orbit(WorldCamera.DEFAULT_AZ + float(a.get_slice("=", 1)))
		elif a.begins_with("--world-look="):
			var heading: float = main.map.selected[0].heading_deg if not main.map.selected.is_empty() else 0.0
			main._world_view.set_orbit(float(a.get_slice("=", 1)) + 180.0 - heading)
		elif a.begins_with("--world-hours="):
			main._world_view.sun_offset_s = float(a.get_slice("=", 1)) * 3600.0
		elif a.begins_with("--world-pitch="):
			main._world_view.set_orbit(main._world_view.rig.orbit_az, float(a.get_slice("=", 1)))
		elif a.begins_with("--world-zoom="):
			main._world_view.set_orbit(main._world_view.rig.orbit_az, NAN, float(a.get_slice("=", 1)))
		elif a == "--world-focus=track":
			main.map.select_units([])
			for t: Track in main.simulation.track_manager.get_tracks(main.simulation.player_faction):
				if WorldPresentation.plottable(t):
					main.map.select_track(t)
					break
	if args.has("--cds-menu"):
		_cds_menu_after_layout()
	for a in args:
		if a.begins_with("--clock-budget="):
			SimClock.frame_budget_usec = int(float(a.get_slice("=", 1)) * 1000.0)
		elif a.begins_with("--clock-target="):
			SimClock.frame_target_usec = int(float(a.get_slice("=", 1)) * 1000.0)
	for a in args:
		if a == "--run" or a.begins_with("--run="):
			SimClock.set_speed_index(int(a.get_slice("=", 1)) if a.contains("=") else 0)
			SimClock.set_paused(false)
			print("[Dev] running at %s" % SimClock.speed_text(SimClock.multiplier(), "x"))
	if args.has("--visual-smoke"):
		_visual_smoke()
		return
	if args.has("--dump"):
		_dump_state()
		main.get_tree().quit()
		return
	var sink_after := arg(args, "--sink-after=", -1.0)
	if sink_after >= 0.0:
		_sink_after(sink_after)
	var engage_after := arg(args, "--engage-after=", -1.0)
	if engage_after >= 0.0:
		_engage_after(engage_after)
	var perf := arg(args, "--perf=", 0.0)
	if perf > 0.0:
		await _perf(perf, arg(args, "--perf-autosave=", -1.0), args.has("--perf-hold-rate"), args.has("--perf-no-draw"), int(arg(args, "--perf-fps=", 0.0)))
		if shot == "":
			main.get_tree().quit()
			return
	if shot != "":
		_screenshot_after(shot, arg(args, "--hold=", 3.0))


## Readies the screen for an autosave forced by a measuring run, written under `root`. A run started
## at a scenario never passes the briefing, and an engagement nobody has taken command of is never
## saved, so the harness takes command as the briefing would, leaving the clock as the other flags
## set it.
func prepare_forced_autosave(root: String) -> void:
	SaveGame.root_override = root
	if not main._command_taken:
		main._command_taken = true


## Finishes the forced autosave: "" once it is on disk, else why it is not.
func forced_autosave_result() -> String:
	var error := SaveGame.finish_writing()
	if SaveGame.force_next_autosave:
		# Never taken: say why the screen would not save.
		SaveGame.force_next_autosave = false
		error = main.save_refusal()
		if error == "":
			error = "the screen took no autosave in the sample"
	return error


## The frame budget: after a second for the screen to settle, every frame for `seconds` is timed,
## with the script time the profiled paths report (Debug.time_add) and the renderer's counts.
## Frame times under a software renderer say little; the script times and draw calls carry over.
## `no_draw` draws no viewport through the sample, so the frame times are the processing alone, and
## `fps_cap` holds them to a display's rate: together they show how the clock's ticks space the frames.
func _perf(seconds: float, autosave_at := -1.0, hold_rate := false, no_draw := false, fps_cap := 0) -> void:
	await main.get_tree().create_timer(1.0).timeout
	var held_index := SimClock.speed_index
	var drops := 0
	var autosave_forced := false
	if autosave_at >= 0.0:
		prepare_forced_autosave("user://dev-perf-saves")
	var max_fps_before := Engine.max_fps
	if fps_cap > 0:
		Engine.max_fps = fps_cap
	# The renderer keeps its frame loop, so the frame's pre-draw and post-draw still come, but no
	# viewport is drawn: the root's and every SubViewport's are switched off for the sample.
	var stopped: Array[RID] = []
	if no_draw:
		stopped.append(main.get_tree().root.get_viewport_rid())
		for v in main.get_tree().root.find_children("*", "SubViewport", true, false):
			stopped.append((v as SubViewport).get_viewport_rid())
		for rid in stopped:
			RenderingServer.viewport_set_active(rid, false)
	# The processing part of each frame: from the tree's process_frame to the renderer's pre-draw.
	var pre_draw := [0]
	var on_pre_draw := func() -> void: pre_draw[0] = Time.get_ticks_usec()
	RenderingServer.frame_pre_draw.connect(on_pre_draw)
	Debug.timings.clear()
	Debug.profiling = true
	var frames := 0
	var process_ms := 0.0
	var intervals := PackedFloat32Array()
	var updates := PackedFloat32Array()
	var frame_ticks := PackedInt32Array()
	var path_ms: Dictionary = {}
	var path_worst: Dictionary = {}
	var t_start := Time.get_ticks_usec()
	var previous_frame := t_start
	var update_start := 0
	var seen_tick_frame := SimClock.last_tick_frame
	var sim_start := SimClock.sim_time
	while Time.get_ticks_usec() - t_start < seconds * 1.0e6:
		if autosave_at >= 0.0 and not autosave_forced and Time.get_ticks_usec() - t_start >= autosave_at * 1.0e6:
			SaveGame.force_next_autosave = true
			autosave_forced = true
		await main.get_tree().process_frame
		# process_frame comes before any node processes, so everything since the last one, the
		# clock's ticks included, belongs to the frame that just ended.
		var frame_time := Time.get_ticks_usec()
		if hold_rate and SimClock.speed_index != held_index:
			SimClock.set_speed_index(held_index)
			drops += 1
		intervals.append(float(frame_time - previous_frame) / 1000.0)
		if update_start > 0 and pre_draw[0] > update_start:
			updates.append(float(pre_draw[0] - update_start) / 1000.0)
		update_start = frame_time
		previous_frame = frame_time
		var ticked := SimClock.last_tick_frame != seen_tick_frame
		seen_tick_frame = SimClock.last_tick_frame
		frame_ticks.append(SimClock.last_frame_ticks if ticked else 0)
		frames += 1
		process_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		for path in Debug.timings:
			var ms := float(Debug.timings[path]) / 1000.0
			path_ms[path] = float(path_ms.get(path, 0.0)) + ms
			path_worst[path] = maxf(float(path_worst.get(path, 0.0)), ms)
		Debug.timings.clear()
	Debug.profiling = false
	RenderingServer.frame_pre_draw.disconnect(on_pre_draw)
	for rid in stopped:
		RenderingServer.viewport_set_active(rid, true)
	Engine.max_fps = max_fps_before
	var elapsed := float(Time.get_ticks_usec() - t_start) / 1.0e6
	var pacing := frame_pacing(intervals, frame_ticks)
	print("[Perf] %s at %s, %d units, clock %s" % [main.simulation.scenario_name, main.get_viewport_rect().size, main.simulation.unit_manager.units.size(), "paused" if SimClock.paused else SimClock.speed_text(SimClock.multiplier(), "x")])
	if no_draw or fps_cap > 0:
		print("[Perf] %s%s" % ["viewports not drawn in the sample (frames are processing only)" if no_draw else "renderer running", ", frame rate capped at %d" % fps_cap if fps_cap > 0 else ""])
	print("[Perf] %d frames in %.1f s: %.1f fps, frame avg %.1f ms, p95 %.1f ms, worst %.1f ms; main-loop process step avg %.2f ms (scripts and engine together, not script time alone; the paths below are script time)" % [frames, elapsed, frames / maxf(elapsed, 0.001), pacing.mean, pacing.p95, pacing.worst, process_ms / maxf(frames, 1)])
	print("[Perf] " + pacing_text("frames", pacing))
	if updates.size() > 0:
		print("[Perf] " + pacing_text("processing before draw", frame_pacing(updates, PackedInt32Array())))
	print("[Perf] simulated %.3f s per wall second; the clock reads %s; clock budget %s" % [(SimClock.sim_time - sim_start) / maxf(elapsed, 0.001), SimClock.rate_text(), _budget_text()])
	if hold_rate:
		print("[Perf] the clock was held at %s; it dropped to real time %d times in the sample and was put back the next frame" % [SimClock.speed_text(SimClock.speeds()[held_index], "x"), drops])
	if autosave_forced:
		var error := forced_autosave_result()
		print("[Perf] an autosave was forced %.1f s into the sample: %s" % [autosave_at, "written" if error == "" else "NOT written: %s" % error])
	var paths := path_ms.keys()
	paths.sort()
	for path in paths:
		print("[Perf]   %-9s avg %6.2f ms  worst %6.2f ms" % [path, float(path_ms[path]) / maxf(frames, 1), float(path_worst[path])])
	print("[Perf] physics step at most %.2f ms in the last second (the game has no physics bodies; the engine still steps once per 1/60 s)" % (Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0))
	print("[Perf] draw calls %d, objects %d, primitives %d; texture memory %.1f MB, buffers %.1f MB, static %.1f MB; nodes %d, orphans %d" % [
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))])



## The clock's stepping budget as the --perf report states it.
static func _budget_text() -> String:
	if SimClock.follows_frame_delta or SimClock.frame_budget_usec <= 0:
		return "off"
	var cap := "%.0f ms" % (SimClock.frame_budget_usec / 1000.0)
	if SimClock.frame_target_usec <= 0:
		return cap
	return "adaptive to a %.1f ms frame, at most %s" % [SimClock.frame_target_usec / 1000.0, cap]


## Statistics that show judder rather than average speed, from frame times (ms) in the order they
## ran. `ticks` (the clock's ticks in each frame, or empty) splits the frames that stepped the
## simulation from the ones that only drew. The input latency is an estimate for input arriving at
## a random moment: it waits out the rest of the frame it lands in, then the next frame shows it.
static func frame_pacing(times: PackedFloat32Array, ticks: PackedInt32Array) -> Dictionary:
	var out := {"count": times.size(), "mean": 0.0, "p50": 0.0, "p90": 0.0, "p95": 0.0, "p99": 0.0, "worst": 0.0,
		"over_16": 0, "over_33": 0, "over_50": 0, "jitter": 0.0, "latency_mean": 0.0, "latency_worst": 0.0,
		"tick_frames": 0, "tick_frame_mean": 0.0, "plain_frame_mean": 0.0, "ticks_per_tick_frame": 0.0, "tick_gap_sd": 0.0}
	var n := times.size()
	if n == 0:
		return out
	var sorted := times.duplicate()
	sorted.sort()
	var total := 0.0
	# A frame counts as over a refresh interval only by more than LATE_MS, so the cap's own
	# overshoot (a 60 fps cap lands frames at 16.8 ms) does not read as a missed refresh.
	for t in times:
		total += t
		if t > 1000.0 / 60.0 + LATE_MS:
			out.over_16 += 1
		if t > 1000.0 / 30.0 + LATE_MS:
			out.over_33 += 1
		if t > 50.0 + LATE_MS:
			out.over_50 += 1
	out.mean = total / n
	for q: String in ["p50", "p90", "p95", "p99"]:
		out[q] = sorted[mini(int(floor(n * float(q.substr(1)) / 100.0)), n - 1)]
	out.worst = sorted[n - 1]
	# The spread of the change from one frame to the next: steady frames score 0 at any rate.
	if n > 2:
		var diffs := PackedFloat32Array()
		var dsum := 0.0
		for i in range(1, n):
			diffs.append(times[i] - times[i - 1])
			dsum += times[i] - times[i - 1]
		var dmean := dsum / diffs.size()
		var var_sum := 0.0
		for d in diffs:
			var_sum += (d - dmean) * (d - dmean)
		out.jitter = sqrt(var_sum / diffs.size())
	var weighted := 0.0
	for i in range(n - 1):
		weighted += times[i] * times[i] * 0.5 + times[i] * times[i + 1]
		out.latency_worst = maxf(out.latency_worst, times[i] + times[i + 1])
	if n > 1:
		out.latency_mean = weighted / maxf(total - times[n - 1], 0.001)
	if ticks.size() == n:
		var tick_sum := 0.0
		var plain_sum := 0.0
		var tick_count := 0
		var gaps := PackedFloat32Array()
		var since := -1.0
		for i in n:
			if since >= 0.0:
				since += times[i]
			if ticks[i] > 0:
				out.tick_frames += 1
				tick_sum += times[i]
				tick_count += ticks[i]
				if since >= 0.0:
					gaps.append(since)
				since = 0.0
			else:
				plain_sum += times[i]
		if out.tick_frames > 0:
			out.tick_frame_mean = tick_sum / out.tick_frames
			out.ticks_per_tick_frame = float(tick_count) / out.tick_frames
		if n > out.tick_frames:
			out.plain_frame_mean = plain_sum / (n - out.tick_frames)
		if gaps.size() > 1:
			var gsum := 0.0
			for g in gaps:
				gsum += g
			var gmean := gsum / gaps.size()
			var gvar := 0.0
			for g in gaps:
				gvar += (g - gmean) * (g - gmean)
			out.tick_gap_sd = sqrt(gvar / gaps.size())
	return out


## One report line from frame_pacing().
static func pacing_text(label: String, p: Dictionary) -> String:
	var text := "%s: p50 %.1f, p90 %.1f, p99 %.1f, worst %.1f ms; over 16.7 ms %d, over 33.3 ms %d, over 50 ms %d of %d; frame-to-frame change sd %.1f ms" % [
		label, p.p50, p.p90, p.p99, p.worst, p.over_16, p.over_33, p.over_50, p.count, p.jitter]
	if p.latency_mean > 0.0:
		text += "; input to next frame est. avg %.1f, worst %.1f ms" % [p.latency_mean, p.latency_worst]
	if p.tick_frames > 0:
		text += "; %d frames stepped (%.1f ticks each, avg %.1f ms) vs %.1f ms for the rest; tick-to-tick gap sd %.1f ms" % [
			p.tick_frames, p.ticks_per_tick_frame, p.tick_frame_mean, p.plain_frame_mean, p.tick_gap_sd]
	return text


## Opens the right-click CDS menu at the chart's centre once the chart has its size.
func _cds_menu_after_layout() -> void:
	for i in 3:
		await main.get_tree().process_frame
	main._on_map_context(main.map.size * 0.5, main.map.context_at(main.map.size * 0.5).merged({"kind": "empty"}, true))


## After the layout (and any --zoom), so nothing refits the view afterwards.
func _chart_view_after_layout(text: String) -> void:
	for i in 3:
		await main.get_tree().process_frame
	var parts := text.split(",")
	if parts.size() >= 3:
		main.map.ppn = clampf(float(parts[2]), TacticalMap.MIN_PPN, TacticalMap.MAX_PPN)
	main.map.center_on(Vector2(float(parts[0]), float(parts[1]) if parts.size() > 1 else 0.0))


## Arms the quick range circle with the cursor NM east of the hooked unit, then fixes it, after
## any --zoom or --chart-view has settled.
func _range_circle_after_layout(nm: float) -> void:
	for i in 5:
		await main.get_tree().process_frame
	var map := main.map
	var centre: Vector2 = map.selected[0].position if not map.selected.is_empty() else (map.selected_track.position if map.selected_track != null else map.center_nm)
	map._mouse = map.world_to_screen(centre + Vector2(nm, 0.0))
	map.toggle_range_circle()
	map.toggle_range_circle()
	print("[Dev] range circle %s" % ChartReadout.format_range_nmi(map.range_circle_nm()))


func _zoom_after_layout(value: float) -> void:
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	main.map.ppn = clampf(value, TacticalMap.MIN_PPN, TacticalMap.MAX_PPN)
	main.map.center_on_selection()


## Dev helper: drives the whole Milestone 3 loop headlessly and deterministically — close until
## radar contact, engage every track in envelope, let the rounds fly, repeat until the mission
## resolves. Used to verify search -> detect -> classify -> engage -> damage -> victory.
func _run_scripted_engagement() -> void:
	var elapsed := 0.0
	while main.simulation.track_manager.get_tracks(main.simulation.player_faction).is_empty() and elapsed < 20000.0:
		SimClock.advance(60.0)
		elapsed += 60.0
	print("[Dev] first contact after %.0f s of closing" % elapsed)
	for round_i in 8:
		if main.simulation.mission_manager.result != MissionManager.Result.RUNNING:
			break
		_auto_engage()
		SimClock.advance(300.0)


## Dev helper: lets the opposing force shoot so that automatic air defence can be observed.
## This is test scaffolding on the shared order path, not the Milestone 5 AI.
func _run_scripted_defence() -> void:
	var elapsed := 0.0
	while main.simulation.track_manager.get_tracks("RED").is_empty() and elapsed < 20000.0:
		SimClock.advance(60.0)
		elapsed += 60.0
	print("[Dev] RED holds contact after %.0f s" % elapsed)
	for wave in 3:
		_auto_engage_faction("RED")
		SimClock.advance(400.0)
	print("[Dev] defence tally: %d interceptors fired, %d intercepted, %d decoyed, %d rounds reached a ship (%d hits)" % [main._stats["launched"], main._stats["intercepted"], main._stats["decoyed"], main._stats["leaked"], main._stats["hits"]])


## Dev helper: proves restart clears every manager. Fights a while, restarts, and reports the
## state that must be back to its opening values.
func _run_reload_check() -> void:
	_run_autoplay(6000.0)
	print("[Dev] before restart: units=%d tracks=%d in_flight=%d sim_time=%.0f mission=%d" % [
		main.simulation.unit_manager.units.size(),
		main.simulation.track_manager.get_tracks(main.simulation.player_faction).size(),
		main.simulation.weapon_manager.in_flight.size(), SimClock.sim_time, main.simulation.mission_manager.result])
	main.restart_scenario()
	var hp := 0.0
	var mags := 0
	for u in main.simulation.unit_manager.units:
		hp += u.health
		for wid in u.magazines:
			mags += u.magazine_count(wid)
	print("[Dev] after restart: units=%d tracks=%d in_flight=%d sim_time=%.0f mission=%d hp_total=%.0f rounds=%d objectives_open=%d" % [
		main.simulation.unit_manager.units.size(),
		main.simulation.track_manager.get_tracks(main.simulation.player_faction).size(),
		main.simulation.weapon_manager.in_flight.size(), SimClock.sim_time, main.simulation.mission_manager.result,
		hp, mags, main.simulation.mission_manager.victory_objectives.filter(func(o: MissionObjective) -> bool: return not o.complete).size()])
	main.get_tree().quit()


## Dev helper: a crude stand-in for a player. Engages whatever is in envelope every 5 minutes and
## keeps the clock running, so a scenario can be checked for winnability end to end.
func _run_autoplay(budget_s: float) -> void:
	var spent := 0.0
	while spent < budget_s and main.simulation.mission_manager.result == MissionManager.Result.RUNNING:
		_auto_engage()
		SimClock.advance(60.0)
		spent += 60.0
	print("[Dev] autoplay ran %.0f s, mission=%s" % [spent, main.simulation.mission_manager.result])


func _auto_engage() -> void:
	_auto_engage_faction(main.simulation.player_faction)


func _auto_engage_faction(faction: String) -> void:
	for u in main.simulation.unit_manager.get_faction_units(faction):
		var best_track: Track = null
		var best_d := INF
		for t: Track in main.simulation.track_manager.get_tracks(faction):
			# Minimum discipline a real commander would apply: confirmed hostiles only.
			if t.identity != "HOSTILE" or t.status != Track.Status.ACTIVE:
				continue
			var d := u.position.distance_to(t.position)
			if d < best_d:
				best_d = d
				best_track = t
		if best_track == null:
			continue
		for spec in u.offensive_weapons():
			if Combat.check_engagement(u, spec, best_track)["ok"]:
				main.simulation.unit_manager.issue_order(u, Order.engage(best_track, spec.id, 4))
				break


## Dev helper: a few seconds into the hold, the selected units (or all of ours) fire on the hooked
## hostile track, or the nearest one, so a screenshot can catch a launch as it happens.
func _engage_after(seconds: float) -> void:
	await main.get_tree().create_timer(seconds).timeout
	var faction := main.simulation.player_faction
	var shooters: Array = main.map.selected if not main.map.selected.is_empty() else main.simulation.unit_manager.get_faction_units(faction)
	var fired := 0
	for u: Unit in shooters:
		var target: Track = main.map.selected_track
		if target == null or target.identity != "HOSTILE" or target.status != Track.Status.ACTIVE:
			target = null
			var best_d := INF
			for t: Track in main.simulation.track_manager.get_tracks(faction):
				if t.identity == "HOSTILE" and t.status == Track.Status.ACTIVE and u.position.distance_to(t.position) < best_d:
					best_d = u.position.distance_to(t.position)
					target = t
		if target == null:
			continue
		for spec in u.offensive_weapons():
			if Combat.check_engagement(u, spec, target)["ok"]:
				main.simulation.unit_manager.issue_order(u, Order.engage(target, spec.id, 2))
				fired += 1
				break
	print("[Dev] engage-after: %d units fired" % fired)


## Dev helper: a few seconds into the hold, the first selected unit is lost, so a screenshot can
## show a ship going down.
func _sink_after(seconds: float) -> void:
	await main.get_tree().create_timer(seconds).timeout
	if main.map.selected.is_empty():
		return
	var u: Unit = main.map.selected[0]
	Damage.apply(u, u.health + 1.0)
	print("[Dev] sink-after: %s alive=%s" % [u.callsign, u.alive])


func _dump_state() -> void:
	for u in main.simulation.unit_manager.units:
		var casualties := ""
		if u.fire > 0.0 or u.flooding > 0.0:
			casualties = " fire=%.2f flooding=%.2f" % [u.fire, u.flooding]
		print("[Dev] %s hp=%.0f/%.0f %s%s decoys=%d mags=%s" % [u.callsign, u.health, u.spec.health, Damage.condition_text(u), casualties, u.decoys, u.magazines])
	for t: Track in main.simulation.track_manager.get_tracks(main.simulation.player_faction):
		print("[Dev] track %s cls=%s id=%s pos=%s err=%.2f cse=%.0f spd=%.1f %s" % [t.id, t.classification, t.identity, t.position, t.position_error_nm, t.course_deg, t.speed_kn, t.status_text(SimClock.sim_time)])
	for w: Weapon in main.simulation.weapon_manager.in_flight:
		print("[Dev] round %d %s %s phase=%d pos=%s seen_by_player=%s interceptor=%s" % [w.id, w.faction, w.spec.display_name, w.phase, w.position, main.simulation.threat_manager.is_detected(main.simulation.player_faction, w), w.intercept_target != null])
	for u in main.simulation.unit_manager.units:
		if u.faction != main.simulation.player_faction and u.alive:
			print("[Dev] ai %s: %s" % [u.callsign, main.simulation.ai_state_for(u)])
	var mm := main.simulation.mission_manager
	for o in mm.victory_objectives:
		print("[Dev] victory '%s': %s (%s)" % [o.text, "DONE" if o.complete else "open", o.progress(main.simulation.unit_manager, SimClock.sim_time)])
	for o in mm.loss_objectives:
		print("[Dev] loss '%s': %s" % [o.text, "TRIGGERED" if o.complete else "clear"])
	for u in main.simulation.unit_manager.units:
		if u.is_aircraft() and u.faction == main.simulation.player_faction:
			print("[Dev] air %s state=%d alt=%.0f fuel=%.0f%% buoys=%d alive=%s" % [u.callsign, u.flight_state, u.altitude_m, u.fuel_fraction() * 100.0, u.sonobuoys, u.alive])
	print("[Dev] sonobuoys in the water=%d" % main.simulation.aviation_manager.sonobuoys.size())
	var aground := PackedStringArray()
	if not Terrain.is_empty():
		for u in main.simulation.unit_manager.units:
			if u.alive and u.needs_sea_room() and Terrain.is_land(u.position):
				aground.append(u.callsign)
		print("[Dev] terrain: %d landmasses, %d aground%s" % [Terrain.landmasses.size(), aground.size(), " (%s)" % ", ".join(aground) if not aground.is_empty() else ""])
	# Keep the exact tick time and report the engagement that actually ran.
	# The readable summary below rounds away quarter-second boundaries.
	var sim := main.simulation
	print("[Dev] scenario result ", JSON.stringify({
		"scenario": sim.scenario.get("id", ""),
		"seed": sim.base_seed,
		"autopilot": sim.ai_enabled and sim.ai_plays_player,
		"seconds": SimClock.sim_time,
		"result": mm.result,
		"landmasses": Terrain.landmasses.size(),
		"aground": aground.size(),
	}))
	print("[Dev] defence stats=%s" % main._stats)
	print("[Dev] weapons in flight=%d  mission=%s  sim_time=%.1f s" % [main.simulation.weapon_manager.in_flight.size(), main.simulation.mission_manager.result, SimClock.sim_time])


## Screenshots need a rendered frame, so this path is for windowed runs only. Headless
## diagnostics use --dump, which never waits on the renderer.
func _screenshot_after(path: String, seconds: float) -> void:
	await main.get_tree().create_timer(seconds).timeout
	await RenderingServer.frame_post_draw
	var img := main.get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("[Dev] screenshot %s -> %s" % [path, error_string(err)])
	_dump_state()
	main.get_tree().quit()


## UI integration smoke in the actual application tree, including the live 3D stage.
func _visual_smoke() -> void:
	var checks: Dictionary = {}
	main._hide_screens()
	if main._library.visible:
		main._close_library()
	SimClock.set_paused(false)
	main._toggle_library()
	await main.get_tree().process_frame
	checks["gallery pauses a running mission"] = SimClock.paused
	var library := main._library
	library._filter("")
	checks["empty query restores complete catalogue"] = library._specs.size() == DataDB.all_platforms().size()
	library._search.text = "F-35"
	library._filter("F-35")
	var matched_ids: Array = library._specs.map(func(p: PlatformSpec) -> String: return p.id)
	checks["search finds all three Lightning variants"] = matched_ids.has("usaf_fighter_f35a") \
		and matched_ids.has("rn_fighter_f35b") and matched_ids.has("usn_fighter_f35c") \
		and matched_ids.has("jasdf_fighter_f35b") and matched_ids.has("usmc_fighter_f35b") \
		and library._specs.size() < DataDB.all_platforms().size()
	library._filter("no-such-platform")
	checks["empty results clear the model"] = library._specs.is_empty() and library._stage._model == null
	library.inspect("usn_ddg_burke_iii")
	await main.get_tree().process_frame
	checks["ship model and fitted weapons appear"] = library._stage._model != null and library._loadout.get_child_count() > 0
	checks["visible stage renders"] = library._stage._viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS
	var button := library._loadout.get_child(0) as Button
	button.pressed.emit()
	await main.get_tree().process_frame
	checks["loadout card opens weapon inspection"] = library._weapons and library._stage._model != null
	checks["weapon has linked platforms"] = library._loadout.get_child_count() > 0
	(library._loadout.get_child(0) as Button).pressed.emit()
	checks["carrier card returns to platform inspection"] = not library._weapons
	var stage := library._stage
	# Measure the actual view axes. A square-on profile and a top-down
	# plan are exact views, including the up direction at the pole.
	stage.set_view("profile")
	checks["profile preset"] = stage._camera.global_basis.is_equal_approx(Basis.IDENTITY)
	stage.set_view("plan")
	checks["plan preset"] = stage._camera.global_basis.z.is_equal_approx(Vector3.UP) \
		and stage._camera.global_basis.y.is_equal_approx(Vector3.FORWARD)
	stage.set_view("front")
	checks["front preset"] = stage._camera.global_basis.z.is_equal_approx(Vector3.RIGHT) \
		and stage._camera.global_basis.y.is_equal_approx(Vector3.UP)
	stage.reset_view()
	var framing := stage._camera.global_transform
	var scale := stage._camera.size
	var yaw := stage._yaw
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	stage._gui_input(down)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(60, 20)
	stage._gui_input(motion)
	checks["drag orbits the model"] = stage._yaw != yaw
	down.pressed = false
	stage._gui_input(down)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	for i in 80:
		stage._gui_input(wheel)
	checks["zoom clamps safely"] = stage._zoom == 7.5 and stage._camera.size < scale
	stage.reset_view()
	checks["reset restores framing"] = stage._zoom == 13.5 and stage._yaw == 0.5 and stage._pitch == 0.38 \
		and stage._camera.global_transform.is_equal_approx(framing) and is_equal_approx(stage._camera.size, scale)
	library.inspect("phalanx_ciws", true)
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	var fits := true
	var screen := Rect2(Vector2.ZERO, Vector2(stage._viewport.size))
	for i in 8:
		fits = fits and screen.has_point(stage._camera.unproject_position(stage._model_bounds.get_endpoint(i)))
	checks["tall gun mount fits inside the viewport"] = fits
	main._close_library()
	checks["closing restores a running mission"] = not SimClock.paused
	checks["hidden gallery stops rendering"] = stage._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED
	SimClock.set_paused(true)
	main._toggle_library()
	main._close_library()
	checks["closing preserves an existing pause"] = SimClock.paused
	SimClock.set_paused(false)
	main._toggle_command_palette()
	await main.get_tree().process_frame
	checks["command palette pauses a running mission"] = main._command_palette.visible and SimClock.paused
	checks["command palette exposes searchable actions"] = main._command_palette._actions.size() >= 20 and main._command_palette._search.has_focus()
	main._command_palette.close_palette()
	checks["closing command palette restores a running mission"] = not SimClock.paused
	main._show_briefing()
	checks["briefing pauses a running mission"] = main._briefing.visible and SimClock.paused
	main._hide_screens()
	checks["dismissing briefing restores a running mission"] = not SimClock.paused
	main._show_menu()
	await main.get_tree().process_frame
	main._toggle_library()
	await main.get_tree().process_frame
	var menu_was_isolated := main._library.visible and not main._menu.visible
	main._close_library()
	await main.get_tree().process_frame
	checks["gallery isolates and restores the mission menu"] = menu_was_isolated \
		and main._menu.visible and not main._library.visible and SimClock.paused \
		and main.get_viewport().gui_get_focus_owner() == main._menu._list
	main._hide_screens()
	var failed := 0
	for label in checks:
		print("[Visual smoke] %s %s" % ["PASS" if checks[label] else "FAIL", label])
		if not checks[label]:
			failed += 1
	print("[Visual smoke] %d checks, %d failed" % [checks.size(), failed])
	main.get_tree().quit(1 if failed else 0)

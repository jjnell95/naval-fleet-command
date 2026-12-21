extends TestCase

const ClockScript := preload("res://scripts/simulation/sim_clock.gd")


func test_pause_during_acceleration_stops_at_the_current_tick() -> void:
	var clock := ClockScript.new()
	clock.set_speed_index(5)
	clock.set_paused(false)
	clock.tick.connect(func(_dt: float) -> void: clock.set_paused(true))
	clock._process(1.0)
	assert_near(clock.sim_time, 0.25, 0.001, "a pause must stop the rest of the accelerated frame")
	clock.free()


func test_combat_slowdown_discards_the_accelerated_backlog() -> void:
	var clock := ClockScript.new()
	clock.set_speed_index(5)
	clock.set_paused(false)
	clock.tick.connect(func(_dt: float) -> void: clock.drop_to_realtime())
	clock._process(1.0)
	assert_near(clock.sim_time, 0.25, 0.001, "combat must not run another minute after dropping to real time")
	clock._process(0.25)
	assert_near(clock.sim_time, 0.5, 0.001, "subsequent frames run at the new speed")
	clock.free()


func test_pause_resume_does_not_replay_fractional_time() -> void:
	var clock := ClockScript.new()
	clock.set_paused(false)
	clock._process(0.2)
	clock.set_paused(true)
	clock.set_paused(false)
	clock._process(0.1)
	assert_near(clock.sim_time, 0.0, 0.001)
	clock._process(0.15)
	assert_near(clock.sim_time, 0.25, 0.001)
	clock.free()


func test_fixed_ticks_are_independent_of_render_frame_size() -> void:
	var a := ClockScript.new()
	var b := ClockScript.new()
	a.set_speed_index(3)
	b.set_speed_index(3)
	a.set_paused(false)
	b.set_paused(false)
	a._process(2.0)
	for i in 100:
		b._process(0.02)
	assert_near(a.sim_time, b.sim_time, 0.001)
	assert_near(a.sim_time, 20.0, 0.001)
	a.free()
	b.free()


func test_wall_clock_preserves_time_during_engine_delta_clamping() -> void:
	var clock := ClockScript.new()
	clock.set_paused(false)
	clock._process_wall_frame(0, 1000000)
	clock._process_wall_frame(0.15, 1500000)
	assert_near(clock.sim_time, 0.5, 0.001, "500 ms stall is not shortened to the engine's 150 ms delta")
	clock.free()


func test_wall_clock_pause_and_os_suspension_do_not_replay_old_time() -> void:
	var clock := ClockScript.new()
	clock.set_paused(false)
	clock._process_wall_frame(0, 1000000)
	clock.set_paused(true)
	clock._process_wall_frame(0.15, 10000000)
	clock.set_paused(false)
	clock._process_wall_frame(0, 20000000)
	assert_near(clock.sim_time, 0)
	clock._process_wall_frame(0.15, 80000000)
	assert_near(clock.sim_time, 1, 0.001, "OS suspension catch-up is capped to one second")
	clock.free()


## Movie Maker mode gives every frame the same share of a second of video however long the frame
## took to render and write, so a recording's clock must count frames, not the wall.
func test_a_movie_recording_follows_the_frame_delta_however_long_a_frame_takes_to_write() -> void:
	var clock := ClockScript.new()
	assert_eq(clock.follows_frame_delta, OS.has_feature("movie"), "only Movie Maker mode turns it on")
	assert_true(not clock.follows_frame_delta, "the suite is not a recording, so this clock follows the wall")
	clock.follows_frame_delta = true
	clock.set_speed_index(1)  # 2x
	clock.set_paused(false)
	# Two seconds of a 20 fps movie whose frames each took half a second to write.
	for i in 40:
		clock._process_wall_frame(0.05, 1000000 + i * 500000)
	assert_near(clock.sim_time, 4.0, 0.001, "2x for two seconds of video is four seconds of simulation, not the 39 the wall would give")
	clock.free()


## The stepping budget keeps a player's frames coming when the battle is too heavy for the speed.
## A recording has no frame rate to protect: every frame must hold all the simulation its slice
## of the video owes, or the clip runs slower than the speed it shows.
func test_a_movie_recording_runs_every_tick_a_frame_owes_however_slow_they_are() -> void:
	var clock := ClockScript.new()
	clock.follows_frame_delta = true
	clock.set_speed_index(5)  # 60x
	clock.set_paused(false)
	assert_eq(clock.frame_budget(), 0, "a recording steps without a budget")
	var ticks := [0]
	# Twelve ticks of 10 ms: 120 ms of stepping against a budget of 50 ms at most.
	clock.tick.connect(func(_dt: float) -> void:
		ticks[0] += 1
		OS.delay_usec(10000))
	clock._process_wall_frame(0.05, 1000000)
	assert_eq(ticks[0], 12, "a twentieth of a second at 60x is three seconds of simulation, twelve ticks")
	assert_near(clock.sim_time, 3.0, 0.001, "none of them is dropped")
	assert_true(not clock.rate_short(), "and the readout shows no shortfall")
	clock.follows_frame_delta = false
	assert_true(clock.frame_budget() > 0, "play keeps its budget")
	clock.free()


func test_the_clock_switches_ladders_and_a_lower_ceiling_only_slows_the_watch() -> void:
	var clock := ClockScript.new()
	assert_eq(Array(clock.speeds()), Array(ClockScript.SPEEDS), "the Normal ladder by default")
	clock.set_speed_index(4)  # 30x
	var changes: Array = []
	clock.speed_changed.connect(func(i: int, m: float) -> void: changes.append([i, m]))
	clock.set_ceiling(4.0)
	assert_eq(Array(clock.speeds()), [1.0, 2.0, 4.0])
	assert_eq(clock.multiplier(), 4.0, "a 30x watch comes down to the ceiling")
	assert_eq(clock.speed_index, 2)
	assert_eq(changes.size(), 1, "the change is announced once")
	clock.set_speed_index(5)
	assert_eq(clock.multiplier(), 4.0, "nothing past the ceiling")
	clock.set_speed_index(1)
	clock.set_speeds(ClockScript.SPEEDS)
	assert_eq(clock.multiplier(), 2.0, "raising the ceiling never speeds a watch up")
	clock.set_speeds([3.0, 9.0])
	assert_eq(Array(clock.speeds()), Array(ClockScript.SPEEDS), "an unusable ladder is the Normal one")
	assert_eq(ClockScript.SPEEDS.size(), 6, "SPEEDS stays the Normal ladder")
	clock.free()


func test_time_scale_never_changes_what_the_ticks_compute() -> void:
	var a := ClockScript.new()
	var b := ClockScript.new()
	a.set_ceiling(4.0)
	a.set_speed_index(2)  # 4x on the Classic ladder
	b.set_speed_index(2)  # 5x on the Normal one
	var ticks := [[], []]
	a.tick.connect(func(dt: float) -> void: ticks[0].append(dt))
	b.tick.connect(func(dt: float) -> void: ticks[1].append(dt))
	a.set_paused(false)
	b.set_paused(false)
	for i in 50:
		a._process(0.1)
		b._process(0.1)
	assert_near(a.sim_time, 20.0, 0.001, "4x for five seconds")
	assert_near(b.sim_time, 25.0, 0.001)
	for dt in ticks[0] + ticks[1]:
		assert_eq(dt, ClockScript.TICK_DT, "every tick is the same fixed step")
	a.free()
	b.free()


func test_a_slow_frame_stops_at_the_wall_time_budget_and_drops_its_backlog() -> void:
	var clock := ClockScript.new()
	clock.set_speed_index(5)
	clock.set_paused(false)
	var ticks := [0]
	# A late-battle tick at its slowest: 60x owes 240 of them a second, 2.4 s of stepping.
	clock.tick.connect(func(_dt: float) -> void:
		ticks[0] += 1
		OS.delay_usec(10000))
	clock._process(1.0)
	assert_true(ticks[0] >= 1, "a frame always steps at least once")
	assert_true(ticks[0] <= clock.frame_budget_usec / 10000 + 1, "%d ticks of 10 ms in a %d ms budget" % [ticks[0], clock.frame_budget_usec / 1000])
	assert_near(clock.sim_time, ticks[0] * ClockScript.TICK_DT, 0.001, "time moved only by the ticks that ran")
	var stepped: int = ticks[0]
	clock._process(0.0)
	assert_eq(ticks[0], stepped, "the dropped backlog is not replayed by the next frame")
	# A tick slower than the whole budget still runs: the clock slows down, it never stops.
	clock.set_speed_index(0)
	clock.frame_budget_usec = 1
	clock._process(0.6)
	assert_eq(ticks[0], stepped + 1, "one tick a frame however slow")
	clock.free()


func test_a_fast_simulation_still_reaches_the_full_multiplier() -> void:
	var clock := ClockScript.new()
	clock.set_speed_index(5)
	clock.set_paused(false)
	var ticks := [0]
	clock.tick.connect(func(_dt: float) -> void: ticks[0] += 1)
	clock._process(1.0)
	assert_eq(ticks[0], 240, "a light battle steps everything 60x asks for in one frame")
	assert_near(clock.sim_time, 60.0, 0.001)
	clock.free()


func test_an_invalid_saved_ladder_cannot_stall_an_active_clock() -> void:
	var clock := ClockScript.new()
	for steps in [[1.0, NAN], [1, 4, INF], [1, NAN, 8], [1, "2"], [1, null], [1, true]]:
		clock.set_speeds(steps)
		assert_eq(clock.speeds(), ClockScript.SPEEDS)
		clock.set_speed_index(1)
		clock.set_paused(false)
		var before := clock.sim_time
		clock._process(0.25)
		assert_near(clock.sim_time - before, 0.5, 0.0001, "2× remains usable")
	clock.free()


func test_below_real_time_the_rate_text_shows_the_shortfall() -> void:
	var clock := ClockScript.new()
	clock.set_paused(false)
	# One quarter-second tick per half second of wall time.
	for frame in 40:
		clock._note_rate(0.5, 0.25)
	assert_true(clock.rate_short())
	assert_near(clock.achieved_rate(), 0.5, 0.001)
	assert_eq(clock.rate_text(), "1x > 0.5x")
	clock.set_paused(true)
	assert_eq(clock.rate_text(), "1x")
	clock.free()


func test_fractional_time_steps_keep_their_saved_labels() -> void:
	var clock := ClockScript.new()
	var ladder := [1.0, 1.5, 2.25]
	clock.set_speeds(ladder)
	clock.set_speed_index(1)
	clock.set_paused(false)
	clock._process(1.0)
	assert_eq(clock.sim_time, 1.5)
	assert_eq(clock.rate_text(), "1.5x")
	assert_eq(GameOptions.ladder_text(ladder), "1×, 1.5×, 2.25×")
	clock.free()


func test_a_frame_does_not_start_a_tick_it_has_no_time_to_finish() -> void:
	var clock := ClockScript.new()
	clock.frame_target_usec = 0
	clock.frame_budget_usec = 35000
	clock.set_speed_index(5)
	clock.set_paused(false)
	var ticks := [0]
	clock.tick.connect(func(_dt: float) -> void:
		ticks[0] += 1
		OS.delay_usec(10000))
	clock._process(1.0)
	# Checking only after the budget is spent would start a fourth 10 ms tick at 30 ms and end at 40.
	assert_true(ticks[0] >= 1 and ticks[0] <= 3, "%d ticks of 10 ms in a 35 ms budget" % ticks[0])
	assert_near(clock.sim_time, ticks[0] * ClockScript.TICK_DT, 0.001, "time moved only by the ticks that ran")
	clock.free()


func test_the_budget_adapts_to_what_the_rest_of_the_frame_costs() -> void:
	var clock := ClockScript.new()
	assert_eq(clock.frame_target_usec, ClockScript.FRAME_TARGET_USEC, "adaptive by default")
	clock._present_usec = 0.0
	assert_eq(clock.frame_budget(), mini(ClockScript.FRAME_TARGET_USEC, ClockScript.FRAME_BUDGET_USEC), "a quiet screen leaves the clock the whole target")
	clock._present_usec = 20000.0
	assert_eq(clock.frame_budget(), ClockScript.FRAME_TARGET_USEC - 20000, "a busy screen leaves it the rest")
	clock._present_usec = 60000.0
	assert_eq(clock.frame_budget(), ClockScript.FRAME_BUDGET_FLOOR_USEC, "never below the floor")
	clock.frame_target_usec = 200000
	clock._present_usec = 0.0
	assert_eq(clock.frame_budget(), ClockScript.FRAME_BUDGET_USEC, "never above the ceiling")
	clock.frame_budget_usec = 1
	assert_eq(clock.frame_budget(), 1, "a ceiling below the floor wins")
	clock.frame_target_usec = 0
	clock.frame_budget_usec = 40000
	assert_eq(clock.frame_budget(), 40000, "no target is the flat ceiling")
	clock.frame_budget_usec = 0
	clock.frame_target_usec = ClockScript.FRAME_TARGET_USEC
	assert_eq(clock.frame_budget(), 0, "the budget off is off whatever the target")
	clock.free()


func test_an_adaptive_budget_steps_the_same_ticks_as_an_unbudgeted_clock() -> void:
	# Pacing decides only how many ticks a frame runs and what backlog it drops, never what a tick
	# computes: every tick is the fixed step, in order, and the clock time is their sum.
	var clock := ClockScript.new()
	clock.set_speed_index(5)
	clock.set_paused(false)
	clock._present_usec = 25000.0
	var times: Array[float] = []
	clock.tick.connect(func(dt: float) -> void:
		assert_eq(dt, ClockScript.TICK_DT)
		times.append(clock.sim_time)
		OS.delay_usec(3000))
	for frame in 5:
		clock._process(0.1)
	assert_true(times.size() >= 5, "at least a tick a frame")
	assert_true(times.size() < 120, "the budget held the frames to part of what 60x asks")
	for i in times.size():
		assert_near(times[i], (i + 1) * ClockScript.TICK_DT, 0.0001)
	assert_true(clock.rate_short(), "and the readout says the clock is short")
	clock.free()


func test_the_frame_pacing_report_counts_late_frames_and_tick_frames() -> void:
	var times := PackedFloat32Array([16.7, 16.7, 40.0, 16.7, 16.7, 60.0, 16.7])
	var ticks := PackedInt32Array([0, 0, 1, 0, 0, 2, 0])
	var p := DevHarness.frame_pacing(times, ticks)
	assert_eq(p.count, 7)
	assert_eq(p.over_16, 2, "16.7 ms frames are on time")
	assert_eq(p.over_33, 2)
	assert_eq(p.over_50, 1)
	assert_near(p.p50, 16.7, 0.01)
	assert_near(p.worst, 60.0, 0.01)
	assert_eq(p.tick_frames, 2)
	assert_near(p.ticks_per_tick_frame, 1.5, 0.001)
	assert_near(p.tick_frame_mean, 50.0, 0.01)
	assert_near(p.plain_frame_mean, 16.7, 0.01)
	assert_true(p.jitter > 10.0, "long frames among short ones are judder")
	var steady := DevHarness.frame_pacing(PackedFloat32Array([16.7, 16.7, 16.7, 16.7]), PackedInt32Array())
	assert_near(steady.jitter, 0.0, 0.001, "even frames have no judder")
	assert_near(steady.latency_mean, 16.7 * 1.5, 0.01, "input waits half a frame, then one more")

extends Node
## Autoload `SimClock`. Owns simulation time and time acceleration and emits fixed-step ticks.
## All simulation systems run on `tick`; rendering stays frame-based.

signal tick(dt: float)
signal speed_changed(index: int, multiplier: float)
signal paused_changed(paused: bool)

## The Normal time ladder. The ladder in use can be shorter (a 4× ceiling); read speeds() rather
## than this constant anywhere a player picks a speed.
const SPEEDS: Array[float] = [1.0, 2.0, 5.0, 10.0, 30.0, 60.0]
const TICK_DT := 0.25
const MAX_TICKS_PER_FRAME := 480
## GAMEPLAY_ESTIMATE: the most wall time one frame may spend stepping the simulation before it lets
## the chart draw. When the battle is too heavy for the chosen speed, a frame stops short of it and
## drops all but one tick of its backlog, so the clock runs slower than asked instead of the screen
## freezing: late in the Taiwan Strait a 60x frame otherwise steps up to 240 ticks of about 15 ms
## each and holds the screen, and every order, for three seconds and more. At least one tick always
## runs, however slow. Within this ceiling the budget adapts to the frame (`frame_target_usec`).
const FRAME_BUDGET_USEC := 50000
## GAMEPLAY_ESTIMATE: the frame interval the adaptive budget aims at while the simulation cannot keep
## up: 33 ms, thirty frames a second, about the slowest a moving chart still reads as smooth, and an
## order on screen well within the tenth of a second a response needs to feel immediate. The budget
## is this less what the rest of the frame took to process, so a busy screen leaves the clock less
## time and a quiet one more, and the frames stay even instead of swinging with the stepping. Late
## in the Taiwan Strait at 60x (frames timed without drawing, the harness's --perf-no-draw) a flat
## 50 ms gave 14 frames a second at 13x; this gives 36 at 10x, with the slowest tenth of frames at
## 41 ms instead of 85. At 1,000 hulls one tick already overruns any budget, so it changes little
## there; a light battle never reaches it. 0 for `frame_target_usec` restores the flat ceiling.
const FRAME_TARGET_USEC := 33333
## The least the adaptive budget leaves the clock, however long the rest of the frame takes, so
## cheap ticks still go several to a frame under a heavy screen.
const FRAME_BUDGET_FLOOR_USEC := 10000
## How quickly the estimates of a tick's cost and of the rest of the frame's follow a change, per
## sample: enough smoothing to ride over one odd frame, quick enough to follow a battle as it grows.
const COST_SMOOTHING := 0.2
## How far short of a whole tick a cut-short frame leaves its backlog (seconds of simulation): the
## next frame then always starts the owed tick, but a frame of no time at all does not.
const CARRY_SHORT_S := 1e-6
## How long the achieved rate takes to follow a change (seconds of wall time): long enough to read
## steadily through the tick quantisation at 1x, short enough to show a heavy moment as it comes.
const RATE_SMOOTHING_S := 1.5
## The achieved rate is shown beside the asked one once it falls below this share of it.
const RATE_SHORTFALL := 0.9

var sim_time := 0.0  # seconds since scenario start
var start_unix_time := 0
var speed_index := 0  # into speeds(), not SPEEDS
var paused := true
## The budget's ceiling in force; 0 turns the budget off (tests and tools/measure_sensor_cycle.gd
## compare the two).
var frame_budget_usec := FRAME_BUDGET_USEC
## The frame interval the budget adapts to; 0 leaves the flat ceiling (the harness's --clock-target).
var frame_target_usec := FRAME_TARGET_USEC
## Whether a frame is worth the engine's frame delta instead of the wall time since the last one.
## Only Movie Maker mode (--write-movie) sets it: there every frame is the same slice of the video
## (1 / --fixed-fps) however long it took to render and write, half a second for a 1600x1000 PNG,
## so a clock on the wall would run the battle many times faster than the speed the recording
## shows. A recording has no frame rate to protect either, so it steps without the budget and
## every frame holds all the ticks its slice owes. Play leaves this off: a stalled frame still
## owes the time it really took, and a heavy one is still cut short.
var follows_frame_delta := OS.has_feature("movie")
var _accum := 0.0
var _last_wall_usec := 0
## Presentation only, never read by a tick: the engine frame (Engine.get_process_frames()) in which
## the clock last emitted ticks, and how many it emitted then. A heavy display refresh that follows
## the plot can wait for the frame after a tick (`ticked_this_frame()`), so a tick's cost and the
## redraw it causes do not land on the same frame.
var last_tick_frame := -1
var last_frame_ticks := 0
## Simulation seconds actually stepped per wall second, smoothed. It is the asked rate until a frame
## has to drop backlog it had no time for. Presentation only: no tick reads it.
var _achieved := 1.0
## Presentation only, never read by a tick, and never saved: the wall time one tick has been taking
## (microseconds, smoothed), so a frame does not start a tick it has no time left to finish, and the
## time the rest of the frame took to process after the clock stepped, before the renderer drew.
var _tick_usec := 0.0
var _present_usec := 0.0
var _step_end_usec := 0
## The time scales the player may choose from, slowest first; always starts at real time. Only
## how fast the fixed ticks are emitted depends on it, never what they compute.
var _speeds: Array[float] = SPEEDS.duplicate()


func _ready() -> void:
	# The renderer's pre-draw closes the frame's processing: the screen's _process and _draw are done.
	RenderingServer.frame_pre_draw.connect(_on_frame_pre_draw)


func _process(delta: float) -> void:
	if is_inside_tree():
		_process_wall_frame(delta, Time.get_ticks_usec())
	else:
		# Standalone clock tests provide explicit elapsed time.
		_advance_frame(delta)


func _process_wall_frame(engine_delta: float, now_usec: int) -> void:
	var elapsed := engine_delta
	if not follows_frame_delta and _last_wall_usec != 0:
		elapsed = maxf(float(now_usec - _last_wall_usec) / 1000000.0, 0.0)
	_last_wall_usec = now_usec
	# OS suspension must not enqueue minutes of catch-up. Ordinary frame stalls remain real time.
	_advance_frame(minf(elapsed, 1.0))
	_step_end_usec = Time.get_ticks_usec()


## The rest of this frame's processing, and the renderer's own CPU setup of the last one: what the
## screen costs a frame whatever the clock does. A wait for the display's refresh is not in it, so a
## frame that idled is not read as a busy one.
func _on_frame_pre_draw() -> void:
	if _step_end_usec <= 0:
		return
	var cost := float(Time.get_ticks_usec() - _step_end_usec) + RenderingServer.get_frame_setup_time_cpu() * 1000.0
	_step_end_usec = 0
	_present_usec += (cost - _present_usec) * COST_SMOOTHING


## The wall time this frame may spend stepping: the target interval less the rest of the frame,
## between the floor and the ceiling; the flat ceiling with no target; 0 with the budget off, as
## it always is in a recording.
func frame_budget() -> int:
	if follows_frame_delta:
		return 0
	if frame_budget_usec <= 0 or frame_target_usec <= 0:
		return frame_budget_usec
	var floor_usec := mini(FRAME_BUDGET_FLOOR_USEC, frame_budget_usec)
	return clampi(frame_target_usec - int(_present_usec), floor_usec, frame_budget_usec)


func _advance_frame(delta: float) -> void:
	if paused:
		return
	var t0 := Time.get_ticks_usec()
	_accum += delta * multiplier()
	var n := 0
	var over_budget := false
	var budget := frame_budget()
	while not paused and _accum >= TICK_DT - 1e-9 and n < MAX_TICKS_PER_FRAME:
		# Stop before a tick that would run past the budget, not after it: a frame that overshoots
		# by most of a tick is as long as one that took a tick more, and it is the long ones that judder.
		var started := Time.get_ticks_usec()
		if n > 0 and budget > 0 and float(started - t0) + _tick_usec > budget:
			over_budget = true
			break
		_accum -= TICK_DT
		sim_time += TICK_DT
		n += 1
		tick.emit(TICK_DT)
		_note_tick_cost(Time.get_ticks_usec() - started)
	if n > 0:
		last_tick_frame = Engine.get_process_frames()
		last_frame_ticks = n
	var dropped := 0.0
	if n >= MAX_TICKS_PER_FRAME or over_budget:
		# Drop the backlog instead of spiralling, all but the one tick the next frame will start
		# with: a frame the budget cut short of a tick it owed hands that tick on rather than losing
		# it, so a battle that only just outruns the budget loses whole ticks, not every remainder.
		# What each tick computes and their order are unchanged; only which frame runs them moves.
		var kept := minf(_accum, TICK_DT - CARRY_SHORT_S)
		dropped = _accum - kept
		_accum = kept
	_note_rate(delta, delta * multiplier() - dropped)
	Debug.time_add("sim", Time.get_ticks_usec() - t0)


## Folds one tick's wall time into the estimate the budget plans with. The first one is taken
## whole, so the first busy frame does not plan with nothing.
func _note_tick_cost(usec: int) -> void:
	if _tick_usec <= 0.0:
		_tick_usec = float(usec)
	else:
		_tick_usec += (float(usec) - _tick_usec) * COST_SMOOTHING


## Folds one frame into the achieved rate: the simulation time the frame was owed, less what it
## dropped for want of time, over the wall time it took.
func _note_rate(wall_s: float, sim_s: float) -> void:
	if wall_s <= 0.0:
		return
	var sample := maxf(sim_s, 0.0) / wall_s
	_achieved += (sample - _achieved) * (1.0 - exp(-wall_s / RATE_SMOOTHING_S))


## True during the engine frame in which the clock stepped the simulation. The clock is an autoload,
## so it processes before the screen: a display's _process sees this frame's ticks already run.
func ticked_this_frame() -> bool:
	return last_tick_frame == Engine.get_process_frames()


## The time rate the simulation is actually running at, smoothed over the last second or two.
func achieved_rate() -> float:
	return _achieved


## True when the simulation is running well short of the asked rate: the battle costs more per
## tick than the frame budget allows at this speed.
func rate_short() -> bool:
	return not paused and _achieved < multiplier() * RATE_SHORTFALL


## Presets use whole numbers. A saved time ladder can also contain
## fractions. Keep the same step labels on the clock and its controls.
static func speed_text(speed: float, mark := "×") -> String:
	return String.num(speed, 6).trim_suffix(".0") + mark


## Use tenths below real time and when rounding would hide a shortfall.
## Keep the familiar whole-number readout at higher speeds.
func achieved_text(mark := "×") -> String:
	var whole := roundi(_achieved)
	if _achieved < 1.0 or whole >= multiplier():
		return String.num(_achieved, 1).trim_suffix(".0") + mark
	return str(whole) + mark


## The rate for the screen: "60x", or "60x > 18x" while the simulation delivers less than asked.
func rate_text(mark := "x") -> String:
	var asked := speed_text(multiplier(), mark)
	if not rate_short():
		return asked
	return "%s > %s" % [asked, achieved_text(mark)]


## Synchronously advance the simulation (dev/test use). Emits ticks immediately.
func advance(seconds: float) -> void:
	var n := int(seconds / TICK_DT)
	for i in n:
		sim_time += TICK_DT
		tick.emit(TICK_DT)


func multiplier() -> float:
	return _speeds[clampi(speed_index, 0, _speeds.size() - 1)]


## The ladder in use, slowest first. A copy: change it with set_speeds or set_ceiling.
func speeds() -> Array[float]:
	return _speeds.duplicate()


## The fastest time scale the ladder allows.
func ceiling() -> float:
	return _speeds[_speeds.size() - 1]


## Replaces the ladder. A list that is not usable (empty, not starting at real time, not rising)
## falls back to the Normal ladder. The watch keeps the fastest new speed that is no faster than
## the one it was running at, so a lower ceiling slows it down and never speeds it up.
func set_speeds(list: Array) -> void:
	var clean: Array[float] = []
	if valid_ladder(list):
		for v in list:
			clean.append(float(v))
	else:
		clean = SPEEDS.duplicate()
	var current := multiplier()
	var index := 0
	for i in clean.size():
		if clean[i] <= current + 1e-6:
			index = i
	var changed := clean != _speeds or index != speed_index
	_speeds = clean
	speed_index = index
	if changed:
		_accum = 0.0
		_achieved = multiplier()
		speed_changed.emit(speed_index, multiplier())


## The Normal ladder up to `max_multiplier`, with the ceiling itself as the last step: a 4× ceiling
## gives 1×, 2×, 4×.
func set_ceiling(max_multiplier: float) -> void:
	set_speeds(ladder_to(max_multiplier))


static func ladder_to(max_multiplier: float) -> Array[float]:
	var out: Array[float] = []
	for v in SPEEDS:
		if v < max_multiplier - 1e-6:
			out.append(v)
	out.append(maxf(max_multiplier, 1.0))
	return out


## Starts at real time, rises, and has at most one step per number key (1 to 6).
static func valid_ladder(list: Array) -> bool:
	if list.is_empty() or list.size() > SPEEDS.size():
		return false
	var previous := 0.0
	for value in list:
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
			return false
		var step := float(value)
		if not is_finite(step) or step <= previous or step > SPEEDS[-1]:
			return false
		previous = step
	return is_equal_approx(float(list[0]), 1.0)


func set_speed_index(i: int) -> void:
	i = clampi(i, 0, _speeds.size() - 1)
	if i == speed_index:
		return
	# A tick may trigger combat slowdown. Its old accelerated backlog must not keep
	# advancing the battle after the player has been handed control at real time.
	_accum = 0.0
	speed_index = i
	# A new speed is taken at its word until frames show otherwise.
	_achieved = multiplier()
	speed_changed.emit(speed_index, multiplier())


func set_paused(p: bool) -> void:
	if p == paused:
		return
	_accum = 0.0
	_last_wall_usec = 0
	_achieved = multiplier()
	paused = p
	paused_changed.emit(paused)


func toggle_pause() -> void:
	set_paused(not paused)


## For combat events (missile launch, torpedo detected, unit lost): fall back to real time.
func drop_to_realtime() -> void:
	set_speed_index(0)


func reset(start_unix := 0) -> void:
	sim_time = 0.0
	_accum = 0.0
	_last_wall_usec = 0
	_achieved = multiplier()
	start_unix_time = start_unix


func datetime_string() -> String:
	if start_unix_time > 0:
		return Time.get_datetime_string_from_unix_time(start_unix_time + int(sim_time), true) + "Z"
	return Geo.format_duration(sim_time)

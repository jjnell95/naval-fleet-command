class_name ObserverQuality
extends RefCounted
## Adapt only the observer. The chart, text, camera and simulation always use their normal scales.
## A pause lets the player inspect the scene in detail without forgetting the running profile.

const AUTO := "auto"
const FULL := "full"
const PERFORMANCE := "performance"
const LABELS := {AUTO: "Automatic", FULL: "Full detail", PERFORMANCE: "Performance"}
const HINTS := {
	AUTO: "Ease the 3D workload in steps during slow play and restore detail on pause.",
	FULL: "Keep the 3D view at full resolution with smooth edges and shadows in large views.",
	PERFORMANCE: "Turn off shadows and edge smoothing. Render large 3D views at half size.",
}
const ACTION_PREFIX := "observer_quality_"
const WINDOW_S := 0.75
const SLOW_FPS := 28.0
const FAST_FPS := 52.0
## Slower than this and smoothing alone will not save it: go straight to the lightest picture.
const CRAWL_FPS := 14.0

var mode := AUTO
## How much is given up: edge smoothing first, which costs the most and shows the least, and only then
## shadows and resolution.
enum Level { FULL, UNSMOOTHED, REDUCED }
var level := Level.FULL
var reduced: bool:
	get:
		return level == Level.REDUCED
var _running := Level.FULL
var _pause_s := 0.0
var _elapsed := 0.0
var _frames := 0
var _windows := 0
var _retries := 0


static func preference(driven: bool, args: PackedStringArray) -> String:
	for arg in args:
		if arg.begins_with("--world-quality="):
			var requested := arg.trim_prefix("--world-quality=")
			return requested if LABELS.has(requested) else AUTO
	var saved = AUTO if driven else UserSettings.get_value("display", "observer_quality", AUTO)
	return saved if saved is String and LABELS.has(saved) else AUTO


func choose(requested: String) -> void:
	mode = requested if LABELS.has(requested) else AUTO
	level = Level.REDUCED if mode == PERFORMANCE else Level.FULL
	_running = level
	_retries = 0
	clear_sample()


func clear_sample() -> void:
	_pause_s = 0.0
	_elapsed = 0.0
	_frames = 0
	_windows = 0


## A single expensive load or a brief pause cannot change the render target. Demand several
## seconds of spare time before trying full resolution again. Back off if it proves too slow.
func sample(delta: float, paused: bool) -> bool:
	if mode != AUTO or delta <= 0.0 or not is_finite(delta):
		return false
	var before := level
	var dt := minf(delta, 0.125)
	if paused:
		if _pause_s == 0.0:
			clear_sample()
		_pause_s += dt
		if _pause_s >= 1.0:
			level = Level.FULL
	else:
		_pause_s = 0.0
		_elapsed += dt
		_frames += 1
		if _elapsed >= WINDOW_S:
			var fps := _frames / _elapsed
			# The same slow or fast spell has to last. Crossing from one to the other starts the count again.
			var step := 0
			if fps < SLOW_FPS and _running < Level.REDUCED:
				step = 1
			elif fps > FAST_FPS and _running > Level.FULL:
				step = -1
			_windows = 0 if step == 0 else (_windows + step if signi(_windows) != -step else step)
			if _windows >= 2:
				_running = Level.REDUCED if fps < CRAWL_FPS else (_running + 1) as Level
				_windows = 0
			elif _windows <= -(12 if _retries == 0 else 60):
				_running = (_running - 1) as Level
				_retries += 1
				_windows = 0
			_elapsed = 0.0
			_frames = 0
		level = _running
	return before != level

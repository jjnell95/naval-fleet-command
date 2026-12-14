class_name ObserverQuality
extends RefCounted
## Adapt only the observer. The chart, text, camera and simulation always use their normal scales.
## A pause lets the player inspect the scene in detail without forgetting the running profile.

const AUTO := "auto"
const FULL := "full"
const PERFORMANCE := "performance"
const LABELS := {AUTO: "Automatic", FULL: "Full detail", PERFORMANCE: "Performance"}
const HINTS := {
	AUTO: "Ease the 3D workload during slow play and restore detail on pause.",
	FULL: "Keep the 3D view at full resolution with smooth edges and shadows in large views.",
	PERFORMANCE: "Turn off shadows and edge smoothing. Render large 3D views at half size.",
}
const ACTION_PREFIX := "observer_quality_"
const WINDOW_S := 0.75
const SLOW_FPS := 28.0
const FAST_FPS := 52.0

var mode := AUTO
var reduced := false
var _running_reduced := false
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
	reduced = mode == PERFORMANCE
	_running_reduced = reduced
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
	var before := reduced
	var dt := minf(delta, 0.125)
	if paused:
		if _pause_s == 0.0:
			clear_sample()
		_pause_s += dt
		if _pause_s >= 1.0:
			reduced = false
	else:
		_pause_s = 0.0
		_elapsed += dt
		_frames += 1
		if _elapsed >= WINDOW_S:
			var fps := _frames / _elapsed
			var change := fps > FAST_FPS if _running_reduced else fps < SLOW_FPS
			_windows = _windows + 1 if change else 0
			var needed := (12 if _retries == 0 else 60) if _running_reduced else 2
			if _windows >= needed:
				if _running_reduced:
					_retries += 1
				_running_reduced = not _running_reduced
				_windows = 0
			_elapsed = 0.0
			_frames = 0
		reduced = _running_reduced
	return before != reduced

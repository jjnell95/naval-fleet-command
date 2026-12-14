extends TestCase
## Deliberately broken, run only by the runner's isolated self-check.
func test_exception_before_assertion() -> void:
	# Even an early failure must release cues queued in the same frame.
	SoundFx.play("click")
	SoundFx.play("impact")
	var missing: Object = null
	missing.call("example")
	assert_true(true)


func test_deferred_engine_error() -> void:
	call_deferred("_fail_after_return")


func _fail_after_return() -> void:
	push_error("Deferred runner probe")

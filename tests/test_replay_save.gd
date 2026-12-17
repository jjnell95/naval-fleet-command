extends "res://tests/command_case.gd"
## A saved replay contains the reports seen then. The live model, its
## future orders and a later load cannot change the recorded positions.

const Record := preload("res://scripts/ui/plot_record.gd")


func test_a_real_save_resumes_the_watch_between_samples_and_reopens_early_reports() -> void:
	var main := _open("northern_passage.json")
	var report := main._report
	SimClock.advance(6.25)
	var fix := Vector2(7.5, 1.25)
	report.mark_replay_event("Flight leaving the deck", fix, true)
	report.mark_replay_event("Station reached")
	var before := report.saved_recording()
	assert_eq(before.frames.size(), 2)
	assert_eq(main.save_engagement("watch", "manual", "Watch"), "")
	SimClock.advance(10.0)
	report.mark_replay_event("From the future", Vector2(88, 88))
	assert_eq(before.events.size(), 2, "a queued save owns the reports it received")
	assert_eq(main.load_engagement(SaveGame.slot_path("watch")), "")
	assert_true(SimClock.paused)
	assert_eq(report.saved_recording(), before)
	SimClock.advance(3.5)
	assert_eq(report._record.frames.size(), 2)
	SimClock.advance(0.25)
	assert_eq(report._record.frames.size(), 3, "next sample follows the original cadence")
	assert_eq(report._record.frames.back().time_s, 10.0)
	report.show_report("VICTORY", "Done", {}, [], [], [], SimClock.sim_time)
	report._timeline.meta_clicked.emit("replay_0")
	var playback := report._playback
	assert_true(playback != null)
	if playback != null:
		assert_eq(playback.chart.event_fix, fix)
		assert_true(playback._radio.text.contains("Flight leaving the deck"))
		assert_true(playback._counts.text.contains("SINCE START"))
		assert_true(not playback._playing)
		assert_true(report.back_to_report())
	report.hide()
	main.start_scenario(SCENARIOS + "gulf_01_hormuz.json")
	assert_eq(report._record.frames.size(), 1)
	assert_true(report._record.events.is_empty())
	_close(main)


func test_a_legacy_or_damaged_recording_starts_at_load_without_borrowing_another_watch() -> void:
	var main := _open("northern_passage.json")
	SimClock.advance(12.25)
	main._report.mark_replay_event("Old report", Vector2.ONE)
	assert_eq(main.save_engagement("original", "manual", "Original"), "")
	var original := SaveGame.read(SaveGame.slot_path("original"))
	var payload: Dictionary = original.payload
	for broken in [false, true]:
		if broken:
			payload.presentation["plot_record"] = {"interval": 5.0, "frames": ["invalid"], "events": []}
		else:
			payload.presentation.erase("plot_record")
		var slot := SaveGame.slot_path("old")
		assert_eq(SaveGame.write(slot, original.header, payload), "")
		main._report.mark_replay_event("Other engagement")
		assert_eq(main.load_engagement(slot), "")
		var rec := main._report._record
		assert_eq(rec.frames.size(), 1)
		assert_eq(rec.frames[0].time_s, 12.25)
		assert_true(rec.events.is_empty())
		SimClock.advance(5.0)
		assert_eq(rec.frames.size(), 2)
		assert_eq(rec.frames.back().time_s, 17.25)
	_close(main)


func test_a_bad_report_or_a_partial_plot_cannot_install_half_a_recording() -> void:
	var main := _open("northern_passage.json")
	SimClock.advance(5.0)
	main._report.mark_replay_event("Turn", Vector2(4, 8))
	var source := main._report.saved_recording()
	var restored := Record.new()
	assert_true(restored.restore(source, 5.0))
	var pending := main._report.saved_recording()
	pending.frames[0].points[0] = Vector2(NAN, 1)
	assert_true(not restored.restore(pending, 5.0))
	assert_eq(main._report.saved_recording(), source, "a save cannot edit the watch behind it")
	for change: Dictionary in [{"time": 0.0}, {"time": 6.0}, {"time": NAN}, {"bearings": -1}, {"message": []},
			{"points": []}, {"symbols": PackedByteArray()}, {"ink": PackedColorArray()}, {"text": PackedStringArray()}]:
		var bad := source.duplicate(true)
		bad.frames[1].merge(change, true)
		assert_true(not restored.restore(bad, 5.0))
	for change: Dictionary in [{"position": Vector2(INF, 3)}, {"time_s": 8.0}, {"label": false}, {"flight": "yes"}]:
		var bad := source.duplicate(true)
		bad.events[0].merge(change, true)
		assert_true(not restored.restore(bad, 5.0))
	assert_eq(restored.snapshot(), source, "a failed read leaves previously validated plots alone")
	_close(main)

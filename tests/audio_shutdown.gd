extends RefCounted
## Stop queued and playing effects before a test scene exits. A headless
## frame may finish before the audio worker has retired its references.
## Wait for the stop and playback retirement, bounded for a silent driver.


static func drain(tree: SceneTree) -> void:
	var sound := tree.root.get_node_or_null("SoundFx")
	if sound == null or not sound.enabled:
		return
	sound.toggle()
	var previous := Time.get_ticks_usec()
	var deadline := previous + 1000000
	var remaining := 3
	while remaining > 0 and Time.get_ticks_usec() < deadline:
		await tree.process_frame
		var mixed := Time.get_ticks_usec() - roundi(AudioServer.get_time_since_last_mix() * 1e6)
		if mixed > previous + 1000:
			remaining -= 1
			previous = mixed

extends "res://tools/observer_gallery_run.gd"

# Model, time offset in hours, aspect, elevation, zoom. The UI adds
# the name separately so one class portrait can serve custom missions.
const PLATES := {
	"usn_ddg_burke_iii": [0.0, 321, 8.0, 0.73],
	"usn_cvn_nimitz": [4.7, 45, 15.0, 0.73],
	"civ_tanker_vlcc": [7.8, 324, 6.5, 0.68],
	"fra_lhd_mistral": [6.1, 312, 13.0, 0.71],
	"usn_sub_ohio": [2.0, 47, 6.0, 0.92],
	"usn_esb_puller": [7.1, 323, 12.0, 0.72],
	"uscg_wmsl_legend": [7.8, 326, 11.0, 0.74],
	"cw90_perry": [9.3, 51, 4.2, 0.72],
	"cw90_los_angeles": [0.0, 42, 9.0, 0.94],
	"cw90_nimitz": [8.9, 316, 11.0, 0.76],
	"usn_ddg_arleigh_burke_iia": [8.4, 41, 5.5, 0.72],
	"usn_helo_mh60r": [4.9, 47, 6.5, 0.99],
	"fra_cvn_charles_de_gaulle": [10.0, 308, 11.5, 0.72],
	"uscg_wagb_healy": [0.0, 40, 9.5, 0.75],
	"us_hov_alvin": [0.0, 45, 12.5, 0.90],
	"usn_lha_america": [10.90, 48, 9.5, 0.73],
}


func _stills() -> void:
	view.set_quality(ObserverQuality.FULL, false)
	view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(960, 480)
	view._hud.hide()
	view.get_node("CameraControls").hide()
	view._subject_label.hide()
	var weather := Detection.environment.duplicate()
	var chart_anchor: Dictionary = simulation.scenario.get("map", {})
	for id: String in PLATES:
		# The last portrait may have been on a polar chart.
		Detection.set_environment(weather)
		simulation.scenario["map"] = chart_anchor
		simulation.unit_manager.clear()
		var hull := _platform(id, "", Vector2.ZERO)
		hull.speed_kn = 23.0
		hull.heading_deg = 62.0
		if hull.spec.domain == "subsurface":
			hull.depth_m = 67.0
		if hull.spec.domain == "air":
			hull.flight_state = Unit.FlightState.AIRBORNE
			hull.speed_kn = 105.0
			hull.altitude_m = 112.0
		if id == "uscg_wagb_healy":
			hull.speed_kn = 11.0
			simulation.scenario["map"] = {"anchor_lat": 71.0, "anchor_lon": -8.35}
			Detection.set_environment({"sea_state": 2, "wind_from_deg": 210, "wind_kn": 13.0,
					"visibility_nm": 10.0, "cloud_cover": 0.81, "snowfall": 0.56, "drift_ice": 0.83})
		if id == "us_hov_alvin":
			hull.depth_m = 60.0
			hull.speed_kn = 2.0
			simulation.scenario["map"] = {"anchor_lat": 78.18, "anchor_lon": 12.6}
			Detection.set_environment({"sea_state": 1, "wind_from_deg": 265, "wind_kn": 7.0,
					"visibility_nm": 18.0, "cloud_cover": 0.32, "drift_ice": 0.20})
		var wing := hull.spec.default_air_wing
		if id == "usn_lha_america":
			simulation.scenario["map"] = {"anchor_lat": 14.3, "anchor_lon": 145.3}
			wing = {"usn_mh53e": 1}
		for type in wing:
			for i in int(wing[type]):
				var a := _platform(type, "%s-%d" % [type, i], Vector2.ZERO)
				a.home = hull
				a.flight_state = Unit.FlightState.STOWED
				hull.embarked.append(a)
		var settings: Array = PLATES[id]
		SimClock.sim_time += 9.0
		view.sun_offset_s = settings[0] * 3600.0
		chart.selected = [hull] as Array[Unit]
		view.set_orbit(settings[1], settings[2], settings[3])
		for i in 4:
			await tree.process_frame
		await RenderingServer.frame_post_draw
		var frame := view._viewport.get_texture().get_image()
		_check(frame.get_size() == Vector2i(960, 480), id + " portrait size")
		_check(frame.save_webp(output.path_join(id + ".webp"), false) == OK, "write " + id)

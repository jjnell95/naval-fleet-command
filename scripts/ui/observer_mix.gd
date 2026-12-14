extends RefCounted
## Remix the game's original seamless beds on the existing two ambient voices.
## Only the camera supplies a subject. No retained unit, simulation RNG, audio
## thread callback or pitch based on the player's time compression.
const PROPS := [
	"usn_transport_c2a", "uscg_hc130j", "usaf_c130j30", "usmc_kc130j", "usaf_hc130j",
	"uscg_hc144b", "uscg_c27j", "usaf_lc130h", "cw90_c130h",
	"usn_aew_e2d", "fra_aew_e2c", "cw90_e2c", "cw90_p3c", "fra_mpa_atlantic2",
	"rfn_mpa_il38n", "rfn_mpa_tu142", "pla_aew_kj500", "pla_mpa_y8q",
	"rfn_uav_orion", "rfn_uav_orlan10", "irn_uav_mohajer6", "usn_uas_scaneagle",
]

var wash := ""
var motor := ""
var pitch := Vector2.ONE
var levels := Vector2.ZERO


static func aircraft_motor(u: Unit) -> String:
	if u.spec.can_hover:
		return "rotor"
	return "engine" if u.spec.id in PROPS else "jet"


func follow(u: Unit, offset: Vector3, span: float, submerged: bool, flyby: bool) -> bool:
	if u == null or not u.alive or u.departed or u.spec == null or not SubmarineComms.connected(u):
		return false
	var motion := clampf(u.speed_kn / maxf(u.spec.max_speed_kn, 1.0), 0.0, 1.0)
	var distance := offset.length() / maxf(span, 1.0)
	var falloff := clampf(linear_to_db(2.0 / maxf(distance, 2.0)), -25.0, 0.0)
	if submerged and u.is_submarine():
		# Damped flow under the surface, with a quieter shaft at low speed.
		wash = "sea"
		motor = "boat"
		pitch = Vector2(0.45 + 0.17 * motion, 0.78 + 0.46 * motion)
		levels = Vector2(-39.0 + 10.0 * motion, -29.0 + 7.0 * motion)
	elif u.in_flight() and not submerged:
		motor = aircraft_motor(u)
		wash = "sea"
		match motor:
			"engine":
				# Faster blade pulses over the propeller aircraft's rising motor.
				wash = "rotor"
				pitch = Vector2(1.47 + 0.44 * motion, 1.20 + 0.55 * motion)
				levels = Vector2(-32.0 + 7.0 * motion, -26.0 + 6.0 * motion)
			"rotor":
				pitch = Vector2(0.8 + 0.4 * motion, 0.97 + 0.06 * motion)
				levels = Vector2(-29.0 - 6.0 * motion, -22.0 + 2.0 * motion)
			"jet":
				pitch = Vector2(1.08 + 0.42 * motion, 0.80 + 0.40 * motion)
				levels = Vector2(-35.0 + 9.0 * motion, -26.0 + 7.0 * motion)
		if flyby:
			# Only a fixed eye hears a pass. Orbiting a tether never revs the engine.
			var closing := WorldPresentation.heading_vector(u.heading_deg).dot(offset.normalized())
			pitch *= 1.0 + closing * motion * 0.12
	else:
		return false
	levels += Vector2.ONE * falloff
	return true

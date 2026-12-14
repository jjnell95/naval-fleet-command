extends Node3D
## One observer crew, shared across the fleet. Only a friendly flight and
## its already drawn ship can supply a pickup. The timeline is derived from
## the saved booking, so pausing or loading never advances the lift.

const Crew := preload("res://scripts/ui/world_rescue_crew.gd")
const Art := preload("res://scripts/ui/world_light_points.gd")
const PROPS := "res://assets/observer/rescue.glb"
# Positions on our original models, after centring and normalisation.
const HAWK := Vector3(1.075773, -0.376509, 0.763311)
const STALLION := Vector3(1.911458, -0.540763, 0.819599)
const OSPREY := Vector3(1.433959, -0.557707, 1.162578)
const DOLPHIN := Vector3(0.754660, -0.000667, 0.911803)
const HOOKS := {
	"cw90_ch46d": Vector3(0.882759, -0.027126, 0.939117),
	"cw90_hh3f": Vector3(1.819989, -0.451161, 0.729689),
	"usaf_hh60w": HAWK, "uscg_mh60t": HAWK,
	"uscg_mh65e": DOLPHIN,
	"cw90_hh65a": DOLPHIN,
	"usmc_ch53k": STALLION, "usn_mh53e": STALLION,
	"usn_cmv22b": OSPREY, "usmc_mv22b": OSPREY, "usaf_cv22b": OSPREY,
}
const BRIDLE_M := 1.64
const MAX_OFFSET_M := 180.0

var basket: Node3D
var rider: Crew
var handler: Crew
var doorway: Node3D
var winch: Node3D
var cable: MeshInstance3D
var lamp: SpotLight3D
var door_light: OmniLight3D
var beam: MeshInstance3D
var bounce: OmniLight3D
var contact: MeshInstance3D
var shade: ShaderMaterial
var aircraft: Unit
var index := 0


# The deployed arm places the line outside each model's door sill and side fairings.
static func arm_length(id: String) -> float:
	match id:
		"usn_mh53e", "usaf_cv22b": return 1.01
		"usmc_mv22b", "usn_cmv22b": return 0.92
		"usmc_ch53k": return 0.65
		"uscg_mh65e", "cw90_hh65a": return 0.61
	return 0.78


## An occupied circle counts as a landing for the parked models on deck.
static func destination(a: Unit) -> Unit:
	if a == null or a.rescue_ship == null or a.rescue_slot != 0 or a.people_aboard != 0:
		return null
	var ship := a.rescue_ship
	if ship.faction != a.faction or not ship.alive or ship.departed:
		return null
	return ship if a.position.distance_squared_to(ship.position) < 0.04 else null


static func deck_point(hull: Dictionary, slot: int) -> Vector3:
	var id: String = hull.model_id
	var ship: Node3D = hull.root
	if Art.HELIPADS.has(id):
		var pad: Vector4 = Art.HELIPADS[id]
		var offset := Vector3.ZERO
		if Art.LANDING_OFFSETS.has(id):
			offset = Art.LANDING_OFFSETS[id][slot]
		return ship.transform * Vector3(pad.x + offset.x * pad.w, pad.y, pad.z + offset.y * pad.w)
	if Art.FLIGHT_DECKS.has(id):
		var deck: Vector4 = Art.FLIGHT_DECKS[id]
		return ship.transform * Vector3(deck.x - 0.295 * hull.entry.length_m * deck.w, deck.y, deck.z)
	return Vector3.INF


## Ease the difference between the scenario's stern position and the painted
## circle out over the last stretch. The cable hangs down from the door.
static func align(a: Unit, root: Node3D, records: Dictionary, landings: Dictionary) -> Dictionary:
	var ship := a.rescue_ship
	if ship == null or not a.in_flight() or not HOOKS.has(a.spec.id):
		return {}
	if a.rescue_slot != 0 and a.people_aboard == 0:
		return {}
	var record: Dictionary = records.get("u:%d" % ship.id, {})
	var entry: Dictionary = record.get("entry", {})
	if entry.get("kind") != "own" or entry.get("unit") != ship or entry.get("domain") != "surface":
		return {}
	if ship.faction != a.faction or not ship.alive or ship.departed or record.get("root") == null:
		return {}
	var gap := a.position.distance_to(RescueFlight.pickup_point(ship)) * 1852.0
	if gap >= MAX_OFFSET_M or a.altitude_m > 145.0:
		return {}
	var spot := deck_point(record, landings.get(ship, {}).get(a, 0))
	if not spot.is_finite():
		return {}
	var hull := record.root as Node3D
	var axes := hull.basis.orthonormalized()
	var socket: Vector3 = HOOKS[a.spec.id]
	var extent := root.basis * socket + root.basis.z.normalized() * arm_length(a.spec.id)
	var height := 1.0 - smoothstep(72.0, 145.0, a.altitude_m)
	var close := height * (1.0 - smoothstep(15.0, MAX_OFFSET_M, gap))
	var stern := hull.position - axes.x * (ship.spec.length_m * 0.32)
	var diff := (spot - extent - stern) * close
	# Take up the remaining simulation tolerance as the ship and pilot match speed.
	diff = diff.lerp(spot - extent - root.position, height * (1.0 - smoothstep(2.0, 32.0, gap)))
	diff.y = 0.0
	root.position += diff
	var hook := root.position + extent
	var active := a.people_aboard == 0 and a.rescue_elapsed_s > 0.0 and a.rescue_party > 0
	var in_reach := active and gap < 16.0 and absf(a.altitude_m - RescueFlight.HOVER_M) < 2.0
	return {"aircraft": a, "ship": ship, "spot": spot, "axes": axes, "hook": hook,
		"mount": root.basis.orthonormalized(),
		"weight": height * (1.0 - smoothstep(20.0, MAX_OFFSET_M, gap)),
		"working": in_reach and hook.y - spot.y > 6.0}


func _build() -> void:
	var model := (load(PROPS) as PackedScene).instantiate() as Node3D
	add_child(model)
	basket = model.get_node("basket1")
	rider = Crew.new()
	rider.attach(model, "rider")
	handler = Crew.new()
	handler.attach(model, "guide")
	winch = model.find_child("winch*", false, false)
	doorway = model.find_child("door*", false, false)
	WorldMaterials.dress(model, "")
	var line := CylinderMesh.new()
	line.height = 1.0
	line.bottom_radius = 0.016
	line.top_radius = line.bottom_radius
	line.radial_segments = 6
	line.rings = 0
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("c2b692")
	metal.roughness = 0.58
	metal.metallic = 0.43
	metal.emission_enabled = true
	metal.emission = Color("342f22")
	line.material = metal
	cable = MeshInstance3D.new()
	cable.mesh = line
	cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cable)
	lamp = SpotLight3D.new()
	lamp.light_color = Color(1.0, 0.935, 0.8)
	lamp.spot_angle = 13.0
	lamp.spot_angle_attenuation = 1.6
	lamp.spot_range = 68.0
	lamp.spot_attenuation = 0.53
	add_child(lamp)
	door_light = OmniLight3D.new()
	door_light.light_color = Color(1.0, 0.77, 0.5)
	door_light.omni_range = 7.0
	door_light.omni_attenuation = 1.05
	add_child(door_light)
	var glow := ShaderMaterial.new()
	glow.shader = load("res://scripts/ui/world_work_light.gdshader")
	beam = MeshInstance3D.new()
	beam.mesh = QuadMesh.new()
	beam.material_override = glow
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	bounce = OmniLight3D.new()
	bounce.light_color = Color(1.0, 0.89, 0.73)
	bounce.omni_range = 6.0
	bounce.omni_attenuation = 0.94
	add_child(bounce)
	shade = ShaderMaterial.new()
	shade.shader = load("res://scripts/ui/world_rescue_shadow.gdshader")
	var patch := PlaneMesh.new()
	patch.size = Vector2(4.0, 3.0)
	contact = MeshInstance3D.new()
	contact.mesh = patch
	contact.material_override = shade
	contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(contact)


func clear() -> void:
	aircraft = null
	visible = false
	index = 0


## A complete trip per booked passenger, including the empty descent,
## the handover on deck and the ride up to the cabin. The helper rests on
## the inclined deck while the load swings free as the line takes the weight.
func update(work: Dictionary, lead: float, daylight: float) -> void:
	if not work.get("working", false):
		clear()
		return
	if basket == null:
		_build()
	visible = true
	aircraft = work.aircraft
	var count := aircraft.rescue_party
	var elapsed := aircraft.rescue_elapsed_s + lead
	var trips := clampf(elapsed * count / RescueFlight.transfer_time(count), 0.0, count - 0.000001)
	index = floori(trips) + 1
	var phase := trips - floorf(trips)
	var spot: Vector3 = work.spot
	var hook: Vector3 = work.hook
	var axes: Basis = work.axes
	var up := 1.0 - smoothstep(0.0, 0.29, phase) + smoothstep(0.55, 0.86, phase)
	var weight := smoothstep(0.0, 0.12, up)
	var pendant := hook - Vector3.UP * (BRIDLE_M + 0.52)
	var end := spot.lerp(pendant, up)
	var sway := sin(up * PI) * 0.36
	end += (axes.z * sin(elapsed * 1.7) + axes.x * 0.49 * sin(elapsed * 1.02)) * sway
	var level := Basis(Vector3.UP, atan2(-axes.x.z, axes.x.x))
	var attitude := axes.slerp(level, weight).rotated(Vector3.UP, sway * sin(elapsed * 0.8))
	basket.transform = Transform3D(attitude, end)
	handler.guide(axes, spot, phase)
	contact.transform = Transform3D(axes, spot + axes.y * 0.019)
	for i in 2:
		var at := axes.transposed() * (handler.transform * (handler.feet[i].position + Vector3.RIGHT * 0.062) - spot)
		shade.set_shader_parameter("near_foot" if i == 0 else "far_foot", Vector2(at.x, at.z))
	shade.set_shader_parameter("resting", 1.0 - smoothstep(0.0, 0.96, end.y - spot.y))
	rider.board(Transform3D(axes, spot) if phase < 0.29 else basket.transform, phase)
	# The model origin is just outside the cabin. Keep the sill and
	# the doorway rigidly attached to the airframe, even when banking.
	doorway.transform = Transform3D(work.mount, hook)
	winch.transform = Transform3D(work.mount.scaled_local(Vector3(1, 1, arm_length(aircraft.spec.id) / 0.76)), hook)
	var bridle := end + attitude.y * BRIDLE_M
	var line := hook - bridle
	cable.transform = Transform3D(Basis(Quaternion(Vector3.UP, line.normalized())).scaled_local(Vector3(1.0, line.length(), 1.0)), (hook + bridle) * 0.5)
	var power := 1.0 - smoothstep(0.36, 0.88, daylight)
	lamp.visible = power > 0.0
	door_light.visible = lamp.visible
	bounce.visible = lamp.visible
	beam.visible = power > 0.16
	if lamp.visible:
		bounce.position = spot + axes * Vector3(-0.2, 1.93, 2.95)
		bounce.light_energy = power * 1.38
		lamp.light_energy = power * 18.0
		door_light.light_energy = 2.1 * power
		var source := doorway.transform * Vector3(0.29, -0.14, -0.19)
		lamp.look_at_from_position(source, spot, axes.x)
		door_light.position = doorway.transform * Vector3(-0.4, -0.27, 0.31)
		beam.position = (source + spot) * 0.5


## Keep a single fine strand in the small pane. A close observer sees the
## actual line diameter. Use the rendered width, including quality scaling.
func camera_moved(camera: Camera3D) -> void:
	if not visible or cable == null or not camera.is_inside_tree():
		return
	var depth := -camera.global_basis.z.dot(cable.position - camera.position)
	var width := maxf(camera.get_viewport().get_visible_rect().size.x, 1.0)
	var metres := depth * 2.0 * tan(deg_to_rad(camera.fov) * 0.5) / width
	var ratio := clampf(1.18 * metres / 0.032, 1.0, 16.0)
	cable.scale = Vector3(ratio, cable.scale.y, ratio)
	if beam.visible:
		var axis := lamp.position - beam.position
		var view := camera.position - beam.position
		var cross := axis.normalized().cross(view)
		if cross.length_squared() <= 1.0:
			beam.visible = false
			return
		var right := cross.normalized()
		var normal := right.cross(axis).normalized()
		var span := axis.length() * 2.0
		beam.basis = Basis(right * (span * 0.425), axis * 2.0, normal)


## Follow the load without changing the aircraft's orbit or chart hook.
class CloseUp:
	var flight: Unit
	var pan := 0.0
	var pitch := 0.0
	var zoom := 1.0

	func choose(a: Unit) -> void:
		flight = a
		pan = 0.0
		pitch = 0.0
		zoom = 1.0

	func drag(dx: float, dy: float) -> void:
		pan = wrapf(pan + dx * 0.29, -180.0, 180.0)
		pitch = clampf(pitch + dy * 0.25, -40.0, 56.0)

	func zoom_by(factor: float) -> void:
		zoom = clampf(zoom * factor, 0.43, 3.0)

	func save() -> Dictionary:
		return {"id": flight.id, "pan": pan, "pitch": pitch, "zoom": zoom}

	func restore(a: Unit, data: Variant) -> void:
		choose(null)
		if a == null or not a.in_flight() or a.rescue_ship == null or a.rescue_elapsed_s <= 0 or a.people_aboard > 0:
			return
		if not data is Dictionary or not data.get("id") is int or a.id != data.id:
			return
		for key: String in ["pan", "pitch", "zoom"]:
			if not data.get(key) is float or not is_finite(data[key]):
				return
		choose(a)
		pan = clampf(data.pan, -180.0, 180.0)
		pitch = clampf(data.pitch, -40.0, 56.0)
		zoom_by(data.zoom)

	func place(shot: Dictionary, bottom: Vector3, deck: Vector3, aspect: float) -> void:
		var target := bottom + Vector3.UP * 0.78
		var distance := maxf(5.1, 2.28 * aspect) * zoom
		var direction := WorldCamera.orbit_offset(flight.heading_deg + 119.0 + pan, 12.0 + pitch, 1.0)
		var eye := target + direction * distance
		# Keep clear of the moving deck and of the aircraft overhead.
		eye.y = clampf(eye.y, deck.y + 1.04, flight.altitude_m - 2.95)
		shot["eye"] = eye
		shot["look"] = target

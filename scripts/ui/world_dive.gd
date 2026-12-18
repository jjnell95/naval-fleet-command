extends RefCounted
## A separate camera layer isolates the connected boat. It reuses the live model and
## its finish. No duplicate scene, camera render, or copy of the game state is needed.
const Art := preload("res://scripts/ui/world_light_points.gd")
const LAYER := 1 << 18
const MIN_DEPTH := 3.0
const MIN_CLEARANCE := 1.6
const LOW_ANGLE := -0.25
const HIGH_ANGLE := 1.24

var key := ""
var _hull: Node3D
var _water: MeshInstance3D
var _water_material: ShaderMaterial
var _snow: MultiMeshInstance3D
var _snow_material: ShaderMaterial
var _environment: Environment
var _lamp_offsets: Array = []
var _lenses: Array[MeshInstance3D] = []
var _surface_mask := 0
var _surface_near := 2.0
var _surface_env: Environment


static func eligible(entry: Dictionary) -> bool:
	return entry.get("kind") == "own" and entry.get("domain") == "subsurface" and entry.get("unit") != null and float(entry["height_m"]) <= -MIN_DEPTH


## Track actual depth changes. A steady run levels off, the surface swell dies
## out below the waterline, and a new report never interpolates across a gap.
static func attitude(rec: Dictionary, depth: float, now: float, speed_kn: float, swell: Vector3) -> Vector3:
	var prev: Vector3 = rec.get("dive", Vector3(depth, now, 0.0))
	var elapsed := now - prev.y
	if elapsed < 0.0 or elapsed > 3.0:
		prev = Vector3(depth, now, 0.0)
	elif elapsed > 0.0:
		var rate := (depth - prev.x) / elapsed
		var target := clampf(-atan2(rate, maxf(4.0, speed_kn * 0.5144)), -0.115, 0.115)
		prev = Vector3(depth, now, lerpf(prev.z, target, 1.0 - exp(-elapsed * 1.4)))
	rec["dive"] = prev
	var pose := swell * (1.0 - smoothstep(0.0, 12.0, depth))
	pose.y += prev.z * smoothstep(2.0, 14.0, depth)
	return pose


## Offset the regular orbit to show the sail, profile and bow. At the default
## pitch the bow sits in the foreground, with the control surfaces visible aft.
static func frame(shot: Dictionary, subject: Dictionary, origin_nm: Vector2, aspect := 4.0 / 3.0, aligned := false) -> void:
	var target: Vector3 = subject["position"]
	var ray: Vector3 = shot["eye"] - target
	var length_m := float(subject["length"])
	var pitch := asin(clampf(ray.normalized().y, -1.0, 1.0))
	var along := Vector3(ray.x, 0.0, ray.z).normalized()
	if not aligned:
		pitch -= 0.050
		along = along.rotated(Vector3.UP, deg_to_rad(-99.0))
	pitch = clampf(pitch, LOW_ANGLE, HIGH_ANGLE)
	var zoom := ray.length() / maxf(1.0, length_m)
	# Recenter perspective as the player zooms in. Beyond the first two
	# wheel steps a deliberate close-up may crop the ends of a boat.
	var framing := clampf(zoom, 0.76, 1.0)
	var bottom := 0.0
	var eye := target
	var aim := target
	# Normally one fit. If the eye reaches the surface or seabed, solve
	# for the pitch that just touches it. Range changes with the angle,
	# so a single adjustment can reverse the drag as the view tilts up.
	var low := LOW_ANGLE
	var high := HIGH_ANGLE
	var surface := false
	var floor_y := -INF
	for i in 14:
		var direction := along * cos(pitch) + Vector3.UP * sin(pitch)
		var fit := WorldCamera.outline_fit(subject.hull_outline, subject.attitude, direction,
				aspect, 0.696 / framing, length_m * 1.02 * framing)
		aim = target + Vector3(fit.x, fit.y, fit.z)
		var reach := maxf(length_m * 0.61, fit.w * zoom / framing)
		eye = aim + direction * reach
		var point := WorldCamera.to_chart(eye, origin_nm)
		bottom = Bathymetry.depth_at(Vector2(point.x, point.y))
		floor_y = MIN_CLEARANCE - bottom if bottom > MIN_CLEARANCE * 2.0 else -INF
		if i == 0:
			if eye.y >= floor_y and eye.y <= -MIN_CLEARANCE:
				break
			surface = eye.y > -MIN_CLEARANCE
		var boundary := -MIN_CLEARANCE if surface else floor_y
		if absf(eye.y - boundary) < reach * 0.0001:
			break
		if eye.y > boundary:
			high = pitch
		else:
			low = pitch
		pitch = (low + high) * 0.5
	eye.y = clampf(eye.y, floor_y, -MIN_CLEARANCE)
	shot["eye"] = eye
	shot["look"] = aim
	shot["bottom"] = bottom


func _build(cam: Camera3D) -> void:
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_COLOR
	_environment.background_color = Color("0a3241")
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = Color("308699")
	_environment.ambient_light_energy = 0.45
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_environment.fog_enabled = true
	_environment.fog_sky_affect = 0.0
	_environment.fog_light_color = Color("125169")
	_environment.fog_density = 0.00105
	_water = MeshInstance3D.new()
	_water.name = "WaterColumn"
	_water.layers = LAYER
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_water.mesh = QuadMesh.new()
	_water.mesh.size = Vector2(2.0, 2.0)
	_water_material = ShaderMaterial.new()
	_water_material.shader = preload("res://scripts/ui/world_water_column.gdshader")
	_water.material_override = _water_material
	cam.add_child(_water)
	_water.position.z = -5.0
	# World-space suspended particles in one draw. A local random source keeps
	# the simulation's deterministic stream untouched, even on a paused frame.
	_snow = MultiMeshInstance3D.new()
	_snow.name = "MarineSnow"
	_snow.layers = LAYER
	_snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var field := MultiMesh.new()
	field.transform_format = MultiMesh.TRANSFORM_3D
	field.use_custom_data = true
	field.mesh = QuadMesh.new()
	field.mesh.size = Vector2.ONE
	# First 320 shed air in a dive, the next 640 trace the propulsor wash.
	field.instance_count = 3000
	field.custom_aabb = AABB(Vector3.ONE * -180.0, Vector3.ONE * 360.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1735
	for i in field.instance_count:
		field.set_instance_transform(i, Transform3D.IDENTITY)
		field.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	_snow.multimesh = field
	_snow_material = ShaderMaterial.new()
	_snow_material.shader = preload("res://scripts/ui/world_marine_snow.gdshader")
	_snow.material_override = _snow_material
	cam.add_child(_snow)


## Only the occupied science craft have work lights. Keep the two small
## lens sprites on the isolated underwater layer. The water shader supplies
## the shafts and the patch on the seabed without any extra light passes.
func _mount_lamps(cam: Camera3D, id: String) -> void:
	_lamp_offsets = Art.DIVE_LAMPS.get(id, [])
	if _lamp_offsets.is_empty():
		return
	if _lenses.is_empty():
		var mesh := QuadMesh.new()
		mesh.size = Vector2(1.28, 1.28)
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://scripts/ui/world_dive_lens.gdshader")
		for i in 2:
			var lens := MeshInstance3D.new()
			lens.top_level = true
			lens.layers = LAYER
			lens.mesh = mesh
			lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lens.material_override = mat
			cam.add_child(lens)
			_lenses.append(lens)
	for lens in _lenses:
		lens.show()


func _layer(root: Node3D, enable: bool) -> void:
	for child: Node in root.find_children("*", "VisualInstance3D", true, false):
		(child as VisualInstance3D).set_layer_mask_value(19, enable)


func enter(cam: Camera3D, rec: Dictionary) -> void:
	if key == rec["key"] and rec["root"] == _hull:
		return
	leave(cam)
	if _water == null:
		_build(cam)
	_surface_env = cam.environment
	_surface_near = cam.near
	_surface_mask = cam.cull_mask
	key = rec["key"]
	_hull = rec["root"]
	_layer(_hull, true)
	cam.cull_mask = LAYER
	cam.environment = _environment
	cam.near = 0.4
	_mount_lamps(cam, rec.get("model_id", ""))
	_water.show()
	_snow.show()


func place(shot: Dictionary, clock: float, origin: Vector2, subject: Dictionary) -> void:
	var length_m := float(subject["length"])
	if not _lamp_offsets.is_empty():
		var basis := _hull.basis.orthonormalized()
		var axis := (basis.x - basis.y * 0.18).normalized()
		for i in _lenses.size():
			_lenses[i].transform = Transform3D(basis, _hull.transform * (_lamp_offsets[i] as Vector3))
		_water_material.set_shader_parameter("lamp_left", _lenses[0].position)
		_water_material.set_shader_parameter("lamp_right", _lenses[1].position)
		_water_material.set_shader_parameter("lamp_axis", axis)
	var bubbles := smoothstep(0.006, 0.08, -_hull.rotation.z) * smoothstep(-72.0, -12.0, _hull.position.y)
	_snow_material.set_shader_parameter("bubbles", bubbles)
	var axis_m := _hull.basis.x.normalized() * length_m
	for mat: ShaderMaterial in [_snow_material, _water_material]:
		mat.set_shader_parameter("hull_origin", _hull.position)
		mat.set_shader_parameter("hull_axis", axis_m)
	_snow_material.set_shader_parameter("speed_mps", float(subject["speed_mps"]))
	_water_material.set_shader_parameter("bottom_m", maxf(0.0, float(shot["bottom"])))
	_water_material.set_shader_parameter("chart_offset", origin)
	_snow_material.set_shader_parameter("chart_offset", origin.posmod(145.0))
	_snow_material.set_shader_parameter("clock_s", fmod(clock, 36000.0))


func leave(cam: Camera3D) -> void:
	if key == "":
		return
	if is_instance_valid(_hull):
		_layer(_hull, false)
	key = ""
	_hull = null
	cam.environment = _surface_env
	cam.near = _surface_near
	cam.cull_mask = _surface_mask
	if not _lamp_offsets.is_empty():
		for lens in _lenses:
			lens.hide()
		_lamp_offsets = []
		_water_material.set_shader_parameter("lamp_axis", Vector3.ZERO)
	_water.hide()
	_snow.hide()

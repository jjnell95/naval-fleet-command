class_name WorldScene
extends Node3D
## The 3D world behind the World View: sky and sun, the sea, land within sight, and a pool of
## entity nodes fed from the entries WorldPresentation produces. Nothing here decides what may be
## shown; it only draws what it is handed, at 1 unit per metre about a floating origin.
##
## The mood is the late-1990s fleet-command games' (a violet-blue sky over a dark, glinting sea,
## long white missile trails, black smoke over a burning ship) drawn with what a modern renderer
## can afford in the browser: shader sky, hand-lit sea, height-field land and pooled particles.

const PolarWeather := preload("res://scripts/ui/world_polar.gd")
const Rescue := preload("res://scripts/ui/world_rescue.gd")
const AircraftPose := preload("res://scripts/ui/aircraft_pose.gd")
const Field := preload("res://scripts/ui/world_airfield.gd")
const FlightDeck := preload("res://scripts/ui/world_carrier_deck.gd")
const HullMarks := preload("res://scripts/ui/world_hull_marks.gd")
const LightPoints := preload("res://scripts/ui/world_light_points.gd")
const ORIGIN_WRAP_M := 65536.0
const CAMERA_NEAR_M := 2.0
const WAKE_SAMPLES := 26
const WAKE_LIFE_S := 150.0
const KELVIN_SPREAD := 0.18  # half-width growth per metre astern at cruise
## A round first seen younger than this (in simulation seconds, per unit of time compression)
## was seen leaving its launcher, so it gets a launch cloud and a trail from the launcher.
const FRESH_LAUNCH_S := 2.0
## One launch cloud per launcher this often, however big the salvo.
const LAUNCH_COOLDOWN_S := 0.7
const GUN_COOLDOWN_S := 0.09
const GUN_BURST_S := 1.5  # a gun round this fresh still flashes at its mount
## An aircraft of ours this close to its deck when it first appears has just launched.
const AIR_LAUNCH_NM := 1.5
const RECOVERY_WATCH_NM := 2.5
## Below this a strike round coming down is kept clear of the ground under it.
const PLUNGE_CLEAR_M := 2500.0
## How long an aircraft that is hit and flies on burns, in effect time.
const BURN_S := 9.0
## An aircraft falling to the sea from high up carries this far on along its course.
const FALL_CARRY_M := 900.0
## Longest stretch of wake laid flat between two vertices near the eye; the vertex shader lifts each
## vertex onto the swell, so a longer one would cut through the crests between them.
const WAKE_SEGMENT_M := 12.0
const WAKE_DETAIL_M := 3000.0  # beyond this from the eye the swell is faded out and a wake needs no detail
## Navigation lights: the angle a lamp's glow spans, and below how much daylight they are lit.
const LAMP_SIZE := 0.016
const LAMPS_BELOW_DAYLIGHT := 0.6
## A lamp's arc: its centre in the model (+X the bow, +Z starboard) and the cosine of half its width.
const LAMP_MASTHEAD := Vector4(1.0, 0.0, 0.0, -0.3827)  # 225 degrees
const LAMP_PORT := Vector4(0.5556, 0.0, -0.8315, 0.5556)  # 112.5 degrees, centred 56.25 to port
const LAMP_STARBOARD := Vector4(0.5556, 0.0, 0.8315, 0.5556)
const LAMP_STERN := Vector4(-1.0, 0.0, 0.0, 0.3827)  # 135 degrees
const LAMP_ALL_ROUND := Vector4(1.0, 0.0, 0.0, -2.0)
## Colour and flash period (seconds, 0 steady) of each kind of lamp.
const LAMP_KINDS := {
	"white": [Color(1.0, 0.96, 0.86), 0.0],
	"red": [Color(1.0, 0.16, 0.1), 0.0],
	"green": [Color(0.2, 1.0, 0.45), 0.0],
	"beacon": [Color(1.0, 0.12, 0.08), 1.1],
}
const BEACON_PHASES := 4
## A visual rate that keeps separate blades readable at the pane's frame rate. It is turned in
## real seconds, at most at this rate: at the mission clock's pace a frame under time compression
## turns an eight-blade propeller most of a blade gap or more, and it strobes or turns backwards.
const PROPELLER_RAD_S := 7.0
# Cosmetic motion only. A rotating dome gives no information about radar use.
const DOME_RAD_S := TAU / 10.0
## An installation stands on a graded platform of earth this deep, so that it meets the hillside
## round it wherever the ground under its footprint is uneven.
const PLINTH_DEPTH_M := 8.0
## Sun shadows: the reach around the subject, as a multiple of its length.
const SHADOW_REACH := 4.0
## Sky, sea and light for day, twilight and night: [sky top, horizon, zenith, haze, fog].
const DAY := [Color("396c9f"), Color("afcadf"), Color("285184"), Color("cedbe6"), Color("a2b7c7")]
const TWILIGHT := [Color("34496c"), Color("c08e7d"), Color("202b52"), Color("edb189"), Color("705f73")]
const NIGHT := [Color("091227"), Color("24314a"), Color("040918"), Color("2b384e"), Color("172333")]

const SEA_HORIZON := Color("193449")

var origin_nm := Vector2.ZERO
const DiveObserver := preload("res://scripts/ui/world_dive.gd")
var dive := DiveObserver.new()
var allow_dive := false
var camera: Camera3D
var effects: WorldEffects
var land: WorldLand
var daylight := 1.0
var sea_state := -1
var anim := 0.0
## Mission seconds at the displayed frame, shared by the sky, water and floating hulls.
var weather_time := 0.0
var cloud_cover := 0.28
var rain_intensity := 0.0
var cloud_base_m := 1800.0
var _weather_key: Array = []
var sim_now := 0.0
## Simulation seconds since the last tick, for drawing moving things where they are between ticks.
var lead_s := 0.0
## Whole clock ticks since the last aviation cycle. Use only for shapes
## driven by that cycle. Ordinary navigation already steps each tick.
var flight_cycle_s := 0.0
var paused := false
## The simulation's time compression, for the pace of smoke and fire.
var time_rate := 1.0
## The pane turns shadows on only when it is big enough for them to show (full screen or swapped
## with the chart); the small always-on pane keeps its frame budget.
var shadows_allowed := false
## Baked local light loss remains visible in the small pane at full detail.
var subject_detail := true
## The propellers' angle: presentation only. It starts from the mission time when the scene opens,
## so a restored operation shows the same blades, then advances in real seconds while the clock runs.
var prop_phase := 0.0
var _dome_phase := 0.0
var _prop_seeded := false

var _env: Environment
const CloudLayer := preload("res://scripts/ui/world_cloud_layer.gd")
var _clouds: CloudLayer
var _sky_material: ShaderMaterial
var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _polar: PolarWeather
var _ocean: MeshInstance3D
var _ocean_material: ShaderMaterial
var _wake_material: ShaderMaterial
var _entities: Node3D
var _records: Dictionary = {}
var _trails: Dictionary = {}  # key -> Array[Vector3] (nm x, nm y, sim time), oldest first
var _models := WorldModels.new()
var _flight_deck: FlightDeck
var rescue: Rescue
## Asset availability is fixed during play. Missing missile models use a marker, and checking
## the resource filesystem again for every missile on every frame costs more than the lookup.
var _model_exists: Dictionary = {}
var _strip_pool: Array[MeshInstance3D] = []
var _swell := Vector4.ZERO
var _sea_ship := false  # the sea is drawing a ship's shadow
var _wind := Vector2.RIGHT
var _wind2 := Vector2(0.8, 0.6)
var _visibility_nm := WorldPresentation.DEFAULT_VISIBILITY_NM
var _ring_mesh: ArrayMesh
var _disc_mesh: PlaneMesh
var _disc_material: StandardMaterial3D
var _materials: Dictionary = {}
var _events: Array[Dictionary] = []
var _launch_clock: Dictionary = {}  # launcher key -> anim time of its last launch cloud or flash
var _fall_now := 0.0
var _falls: Dictionary = {}  # effect rider key -> an aircraft going down: {at, end, heading, born, ground}
var _flagged: Dictionary = {}  # aircraft key -> the last deck event reported for it: "launch" or "recovery"
var _ground: Dictionary = {}  # installation key -> [chart position, ground height there]
var _warm := false
var _sun_key := Vector2(INF, INF)
var _moon_key := Vector3.INF
var _star_key := Vector3.INF
var _sun_up := 0.0
var _bow_mesh: PlaneMesh
var _bow_material: ShaderMaterial
var _waterplanes := {}  # one small section texture per ship design, shared across hulls
var _rotor_mesh: PlaneMesh
var _rotor_material: ShaderMaterial
var _rotor_profiles: Dictionary[int, ShaderMaterial] = {}
var _three_blade_material: ShaderMaterial
var _lamp_mesh: QuadMesh
var _lamp_materials: Dictionary = {}
var _lamps_lit := false
var _focus_key := ""
## Set for one update after the floating origin has jumped (a new hook, or the Action camera
## going to an event far off): records that appear then appear because the view moved, so an
## aircraft near its deck is not taken for one that has just launched.
var _settling := false


# --- Construction --------------------------------------------------------------------------

func _attach_sky() -> void:
	var sky := Sky.new()
	sky.sky_material = _sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_AUTOMATIC
	_env.sky = sky


func build() -> void:
	name = "WorldScene"
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = load("res://scripts/ui/world_sky.gdshader")
	_clouds = CloudLayer.new(_sky_material)
	add_child(_clouds)
	# Godot 4.7's compatibility renderer can leak two sky textures
	# if this view closes before its first draw. A discarded scene
	# never receives the signal. Keep the material ready for weather.
	RenderingServer.frame_pre_draw.connect(_attach_sky, CONNECT_ONE_SHOT)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# Linear, so the sky and sea land on their palette exactly; nothing here is bright enough to
	# need a curve.
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	_env.fog_sky_affect = 0.0
	_env.fog_sun_scatter = 0.08
	var env_node := WorldEnvironment.new()
	env_node.environment = _env
	add_child(env_node)
	_sun = DirectionalLight3D.new()
	_sun.name = "Sun"
	_sun.shadow_enabled = false
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 900.0
	_sun.shadow_bias = 0.1
	_sun.shadow_normal_bias = 2.5
	_sun.light_angular_distance = 0.5
	add_child(_sun)
	_moon = DirectionalLight3D.new()
	_moon.name = "Moon"
	_moon.light_color = Color(0.62, 0.68, 0.95)
	_moon.light_energy = 0.0
	_moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_moon)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.fov = WorldCamera.FOV_DEG
	camera.near = CAMERA_NEAR_M
	camera.far = 420000.0
	add_child(camera)
	camera.current = true
	_ocean_material = ShaderMaterial.new()
	_ocean_material.shader = load("res://scripts/ui/world_ocean.gdshader")
	_ocean = MeshInstance3D.new()
	_ocean.name = "Ocean"
	_ocean.mesh = WorldMeshes.ocean()
	_ocean.material_override = _ocean_material
	_ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ocean)
	get_viewport().size_changed.connect(_fit_ocean)
	_polar = PolarWeather.new()
	add_child(_polar)
	_wake_material = ShaderMaterial.new()
	_wake_material.shader = load("res://scripts/ui/world_wake.gdshader")
	_wake_material.render_priority = 1
	land = WorldLand.new()
	add_child(land)
	land.build()
	_ocean_material.set_shader_parameter("coast_mask", land.coast_texture())
	_entities = Node3D.new()
	_entities.name = "Entities"
	add_child(_entities)
	_flight_deck = FlightDeck.new()
	_flight_deck.name = "FlightDeck"
	_flight_deck.visible = false
	add_child(_flight_deck)
	rescue = Rescue.new()
	rescue.name = "Rescue"
	rescue.visible = false
	add_child(rescue)
	effects = WorldEffects.new()
	add_child(effects)
	_ring_mesh = WorldMeshes.ring()
	_bow_mesh = PlaneMesh.new()
	_bow_mesh.size = Vector2.ONE
	_bow_mesh.subdivide_width = 23
	_bow_mesh.subdivide_depth = 11
	_bow_material = ShaderMaterial.new()
	_bow_material.shader = load("res://scripts/ui/world_bow.gdshader")
	_bow_material.render_priority = 1
	_rotor_mesh = PlaneMesh.new()
	_rotor_mesh.size = Vector2(2.0, 2.0)
	_rotor_material = ShaderMaterial.new()
	_rotor_material.shader = load("res://scripts/ui/world_rotor.gdshader")
	_rotor_material.render_priority = 2
	_rotor_material.set_shader_parameter("blades", 4.0)
	_rotor_profiles[4] = _rotor_material
	_three_blade_material = _rotor_material.duplicate()
	_three_blade_material.set_shader_parameter("blades", 3.0)
	_lamp_mesh = QuadMesh.new()
	_lamp_mesh.size = Vector2(LAMP_SIZE, LAMP_SIZE)
	_disc_mesh = PlaneMesh.new()
	_disc_mesh.size = Vector2(2.0, 2.0)
	_disc_material = StandardMaterial3D.new()
	_disc_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_disc_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_disc_material.albedo_texture = WorldEffects._radial_texture()
	_disc_material.albedo_color = Color(0.9, 0.94, 0.96, 0.32)
	_disc_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_disc_material.render_priority = 1
	set_weather(0, WorldPresentation.DEFAULT_VISIBILITY_NM, {})
	set_time_of_day(Vector3(0.3, 0.6, 0.5).normalized(), 40.0)


## The chart box whose coast the polygons define; outside it the raster's land carries on.
func set_chart(charted: Rect2) -> void:
	if land != null and land.charted != charted:
		land.charted = charted
		land.reset()


## A hidden viewport no longer needs a model-specific texture.
func set_running(live: bool) -> void:
	if not live and _records.has(_focus_key):
		_clear_subject(_records[_focus_key])


func _clear_subject(rec: Dictionary) -> void:
	if not rec.has("shade_field"):
		return
	for mi: MeshInstance3D in rec.meshes:
		WorldMaterials.restore(mi)
	rec.erase("shade_field")


# --- Environment ---------------------------------------------------------------------------

## Sea state and visibility from the scenario. Cheap to call every frame; it only touches the
## renderer when something changed.
func set_weather(state: int, visibility_nm: float, env: Dictionary) -> void:
	var weather := weather_profile(env)
	var wind_kn := float(env.get("wind_kn", 8.0 + 4.0 * state))
	var wind := WorldPresentation.wind_direction(env)
	var key := [state, visibility_nm, wind_kn, wind, weather]
	if key == _weather_key:
		return
	_weather_key = key
	_sun_key = Vector2(INF, INF)  # cloud cover changes the direct and ambient light too
	sea_state = state
	_visibility_nm = visibility_nm
	cloud_cover = weather["cloud_cover"]
	rain_intensity = weather["rain_intensity"]
	cloud_base_m = weather["cloud_base_m"]
	_swell = WorldPresentation.swell_params(state)
	_wind = wind
	_wind2 = _wind.rotated(0.65)
	_sky_material.set_shader_parameter("cloud_cover", cloud_cover)
	# Cloud motion is angular. Nearby low banks cross the pane faster.
	var drift := _wind * maxf(0.0, wind_kn) * 0.5144 / maxf(cloud_base_m, 320.0)
	_sky_material.set_shader_parameter("cloud_wind", drift)
	_clouds.set_weather(cloud_cover, cloud_base_m, drift)
	_sky_material.set_shader_parameter("rain_intensity", maxf(rain_intensity, weather.snowfall * 0.66))
	_ocean_material.set_shader_parameter("sea_state", float(state))
	_ocean_material.set_shader_parameter("cloud_cover", cloud_cover)
	RenderingServer.global_shader_parameter_set("world_swell_a", _swell)
	RenderingServer.global_shader_parameter_set("world_swell_dir", Vector4(_wind.x, _wind.y, _wind2.x, _wind2.y))
	# Thin haze: the sea stays dark to the horizon as the old games drew it, and the weather still
	# closes it in when the visibility drops. The sea lights itself and keeps the environment's fog
	# off, so it takes its own share, which is nothing on a clear day; the sky is washed toward the
	# fog colour as the visibility falls, so the horizon softens instead of standing out sharp.
	_env.fog_density = haze_density(visibility_nm)
	RenderingServer.global_shader_parameter_set("world_haze_density", _env.fog_density)
	_env.fog_sky_affect = sky_murk(visibility_nm)
	_ocean_material.set_shader_parameter("fog_density", sea_fog_density(visibility_nm))
	effects.wind = Vector3(_wind.x, 0.0, _wind.y) * wind_kn * 0.51
	_polar.configure(weather.drift_ice, weather.snowfall, _wind * wind_kn * 0.51, cloud_base_m)


## Optional scenario weather: rainfall is only drawn when explicitly specified. Older scenarios
## receive a scattered cloud layer, with no rain inferred from rough water or poor visibility.
static func weather_profile(env: Dictionary) -> Dictionary:
	var rain := clampf(float(env.get("rain_intensity", 0.0)), 0.0, 1.0)
	var snow := clampf(float(env.get("snowfall", 0.0)), 0.0, 1.0)
	return {
		"cloud_cover": maxf(clampf(float(env.get("cloud_cover", 0.28)), 0.0, 1.0), maxf(rain * 0.85, snow * 0.97)),
		"snowfall": snow,
		"drift_ice": clampf(float(env.get("drift_ice", 0.0)), 0.0, 1.0),
		"rain_intensity": rain,
		"cloud_base_m": maxf(float(env.get("cloud_base_m", 1800.0)), 100.0),
	}


## A weather change can alter the light even while the simulation time and camera stay fixed.
func sunlight_needs_update() -> bool:
	return _sun_key == Vector2(INF, INF)


## Sky, sun, moon, ambient and haze for a solar elevation. Three palettes, night, twilight and
## day, are blended by elevation; cloud cover softens direct light without losing the hull's silhouette. Only
## touches the renderer when the sky has moved enough to matter.
func set_time_of_day(sun_dir: Vector3, elevation_deg: float, moon_dir := Vector3.DOWN, equator := Basis.IDENTITY) -> void:
	var key := Vector2(snappedf(elevation_deg, 0.05), snappedf(atan2(sun_dir.x, sun_dir.z), 0.002))
	var moon_key := moon_dir.snapped(Vector3.ONE * 0.0005)
	var star_key := Vector3(equator.x.x, equator.x.y, equator.y.z).snapped(Vector3.ONE * 0.0005)
	if key == _sun_key and moon_key == _moon_key and star_key == _star_key:
		return
	_sun_key = key
	_moon_key = moon_key
	_star_key = star_key
	var twilight := smoothstep(-14.0, -3.0, elevation_deg)
	var day := smoothstep(-3.0, 10.0, elevation_deg)
	var pal: Array[Color] = []
	for i in DAY.size():
		pal.append((NIGHT[i] as Color).lerp(TWILIGHT[i], twilight).lerp(DAY[i], day))
	var overcast := smoothstep(0.35, 1.0, cloud_cover)
	var sunrise := twilight * (1.0 - smoothstep(1.0, 14.0, elevation_deg))
	var top: Color = pal[0].lerp(Color("4c6078"), overcast * day * 0.74)
	var horizon: Color = pal[1].lerp(Color("929eae"), overcast * 0.55 * twilight)
	var dawn_light := Color("ffb778") * sunrise * (1.0 - overcast * 0.45)
	_sky_material.set_shader_parameter("dawn_light", dawn_light)
	_ocean_material.set_shader_parameter("dawn_light", dawn_light)
	_sky_material.set_shader_parameter("top_color", top)
	_sky_material.set_shader_parameter("horizon_color", horizon)
	_sky_material.set_shader_parameter("zenith_color", pal[2])
	_sky_material.set_shader_parameter("haze_color", pal[3])
	_sky_material.set_shader_parameter("cloud_light", horizon.lerp(Color("f5f7fd"), 0.65 * twilight) * (1.0 - 0.18 * rain_intensity))
	_sky_material.set_shader_parameter("cloud_shadow", Color("111d30").lerp(Color("374359"), twilight).lerp(Color("647a92"), day) * (1.0 - rain_intensity * 0.28))
	daylight = 0.08 + 0.42 * twilight + 0.5 * day
	# At sunrise and sunset the far sea takes the colour of the sky well above the glow. Left at its
	# daytime blue it went to brown mud under an orange horizon.
	var sea_horizon := SEA_HORIZON.darkened(0.7 * (1.0 - daylight)).lerp(top.lerp(horizon, 0.18), 0.62 * sunrise)
	_sky_material.set_shader_parameter("below_color", sea_horizon)
	_ocean_material.set_shader_parameter("far_color", sea_horizon)
	# Bake the common horizon at a weather or lighting change. Looking along the
	# sun's bearing adds warm scattered light to the same base on every surface.
	var murk := _env.fog_sky_affect
	var rim: Color = horizon.lerp(pal[3], 0.22) + dawn_light * 0.058
	var skyline: Color = rim.lerp(pal[4], murk * 0.88)
	var glow := dawn_light * (0.15 * (1.0 - murk)) + Color("fff0dc") * (0.07 * day * (1.0 - murk))
	var far_water: Color = sea_horizon.lerp(pal[4], 1.0 - exp(-WorldMeshes.OCEAN_FAR_M * sea_fog_density(_visibility_nm)))
	for material: ShaderMaterial in [_sky_material, _ocean_material]:
		material.set_shader_parameter("sun_dir", sun_dir)
		material.set_shader_parameter("skyline_color", skyline)
		material.set_shader_parameter("skyline_glow", glow)
	_sky_material.set_shader_parameter("sky_murk", murk)
	_sky_material.set_shader_parameter("fog_color", pal[4])
	_sky_material.set_shader_parameter("rim_water", far_water)
	land.set_atmosphere(skyline, glow, sun_dir, haze_density(_visibility_nm), far_water)
	var sun_up := smoothstep(-1.0, 6.0, elevation_deg)
	var sun_color := Color(1.0, 0.76, 0.56).lerp(Color(1.0, 0.97, 0.92), clampf(elevation_deg / 14.0, 0.0, 1.0))
	_sky_material.set_shader_parameter("sun_color", sun_color)
	_sky_material.set_shader_parameter("sun_visible", smoothstep(-2.0, 0.5, elevation_deg))
	_sky_material.set_shader_parameter("sun_glow", lerpf(0.55, 0.22, day))
	_sky_material.set_shader_parameter("stars", 0.8 * (1.0 - twilight))
	_clouds.set_light()
	_sun.light_color = sun_color
	var direct_light := 1.0 - overcast * 0.79
	_sun.light_energy = 1.15 * sun_up * direct_light
	_sun_up = sun_up
	_apply_shadows()
	if sun_dir.length_squared() > 1e-6:
		var up := Vector3.UP if absf(sun_dir.y) < 0.999 else Vector3.FORWARD
		_sun.look_at_from_position(sun_dir * 1000.0, Vector3.ZERO, up)
	# All three views of the moon share one direction. Let the cloud layers
	# occlude the disc locally and soften the light on the hull and waves.
	var fraction := LunarSky.fraction(sun_dir, moon_dir)
	var visible := smoothstep(-0.004, 0.055, moon_dir.y) * (1.0 - smoothstep(-6.0, 8.0, elevation_deg))
	visible *= smoothstep(0.002, 0.025, fraction)
	var tint := Color("ffcf9f").lerp(Color("d6e6ff"), smoothstep(0.0, 0.22, moon_dir.y))
	var moonlight := visible * fraction * fraction * (1.0 - 0.97 * overcast) * (1.0 - murk * 0.85)
	_sky_material.set_shader_parameter("star_frame", equator)
	_sky_material.set_shader_parameter("moon_visible", visible)
	_ocean_material.set_shader_parameter("moon_strength", moonlight)
	for material: ShaderMaterial in [_sky_material, _ocean_material]:
		material.set_shader_parameter("moon_dir", moon_dir)
		material.set_shader_parameter("moon_color", tint)
	_moon.light_color = tint
	_moon.light_energy = 0.15 * moonlight
	if moonlight > 0.0:
		var lunar_up := Vector3.UP if absf(moon_dir.y) < 0.999 else Vector3.FORWARD
		_moon.look_at_from_position(moon_dir * 1000.0, Vector3.ZERO, lunar_up)
	_env.ambient_light_color = Color(0.10, 0.11, 0.20).lerp(Color(0.44, 0.40, 0.60), twilight).lerp(Color(0.57, 0.64, 0.72), day)
	_env.ambient_light_energy = 0.28 + 0.14 * twilight + 0.16 * day
	_env.fog_light_color = pal[4]
	_env.fog_light_energy = 1.0
	_ocean_material.set_shader_parameter("fog_color", pal[4])
	effects.daylight = daylight
	# The hull finishes' hemisphere: the sky's light from above, the sea's dark bounce from below,
	# and the horizon for what a glancing reflection sees. See world_hull.gdshader.
	RenderingServer.global_shader_parameter_set("world_sky_color", horizon.lerp(top, 0.32).lerp(Color("c3d1e5"), 0.18 + 0.27 * twilight))
	RenderingServer.global_shader_parameter_set("world_sea_color", Color("233554").lerp(Color("384e68"), twilight).lerp(Color("4c677a"), day))
	RenderingServer.global_shader_parameter_set("world_horizon_color", horizon)
	RenderingServer.global_shader_parameter_set("world_ambient", 0.40 + 0.23 * twilight + 0.22 * day + overcast * 0.10)
	# Shift the weak reflected sky light on the hull to the brighter body.
	var lunar_fill := 0.24 * moonlight * (1.0 - twilight)
	var source := sun_dir * (twilight * direct_light) + moon_dir * lunar_fill
	var toward := source.normalized() if source.length_squared() > 0.0000001 else sun_dir
	RenderingServer.global_shader_parameter_set("world_sun_dir", Vector4(toward.x, toward.y, toward.z, source.length()))
	RenderingServer.global_shader_parameter_set("world_daylight", daylight)
	_lamps_lit = daylight < LAMPS_BELOW_DAYLIGHT
	land.set_daylight(daylight)
	_ocean_material.set_shader_parameter("sky_top", top)
	_ocean_material.set_shader_parameter("sky_horizon", horizon)
	_ocean_material.set_shader_parameter("sun_color", sun_color)
	_ocean_material.set_shader_parameter("sun_strength", smoothstep(-1.5, 5.0, elevation_deg) * direct_light)
	_ocean_material.set_shader_parameter("daylight", daylight)


## Sun shadows on or off: WorldView asks for them when the pane is big enough to show them.
func set_shadows(on: bool) -> void:
	shadows_allowed = on
	_apply_shadows()


func _apply_shadows() -> void:
	_sun.shadow_enabled = shadows_allowed and _sun_up > 0.1


## The environment's fog per metre for a visibility: a thin haze that hulls, land and smoke fade
## into with distance.
static func haze_density(visibility_nm: float) -> float:
	return 0.45 / (maxf(visibility_nm, 0.1) * WorldPresentation.NM_TO_M)


## The sea's own fog per metre: none at a clear day's visibility or better, rising toward the
## environment's haze as the weather closes in.
static func sea_fog_density(visibility_nm: float) -> float:
	return maxf(haze_density(visibility_nm) - haze_density(WorldPresentation.DEFAULT_VISIBILITY_NM), 0.0)


## How far the sky is washed toward the fog colour: none on a clear day, most of the way in fog.
static func sky_murk(visibility_nm: float) -> float:
	return clampf(1.0 - visibility_nm / WorldPresentation.DEFAULT_VISIBILITY_NM, 0.0, 0.9)


func _origin_offset() -> Vector2:
	var m := origin_nm * WorldPresentation.NM_TO_M
	return Vector2(fposmod(m.x, ORIGIN_WRAP_M), fposmod(-m.y, ORIGIN_WRAP_M))


## Height of the water at a point in origin-relative metres, from the same swell as the shader.
func swell_at(p: Vector3) -> float:
	if sea_state <= 0:
		return 0.0
	var off := _origin_offset()
	return WorldPresentation.swell_height(Vector2(p.x + off.x, p.z + off.y), weather_time, _swell, _wind, _wind2)


## Height of the ground under a point in origin-relative metres, 0 at sea. Errs high, for the
## camera's clearance.
func ground_at(p: Vector3) -> float:
	if land == null:
		return 0.0
	var c := WorldCamera.to_chart(p, origin_nm)
	return land.height_at(Vector2(c.x, c.y))


# --- Entities ------------------------------------------------------------------------------

## Syncs the pool with this frame's entries. `entries` are WorldPresentation dictionaries; the
## ones missing since last frame are retired, which for a unit that has just died means sinking,
## and for a round means leaving its smoke behind.
func update(delta: float, entries: Array, focus_key: String) -> void:
	anim += delta
	weather_time = sim_now + lead_s
	if not _prop_seeded:
		prop_phase = fmod(weather_time * PROPELLER_RAD_S, TAU)
		_dome_phase = fmod(weather_time * DOME_RAD_S, TAU)
		_prop_seeded = true
	elif not paused:
		var step := delta * clampf(time_rate, 0.0, 1.0)
		prop_phase = fmod(prop_phase + step * PROPELLER_RAD_S, TAU)
		_dome_phase = fmod(_dome_phase + step * DOME_RAD_S, TAU)
	for count: int in _rotor_profiles:
		_rotor_profiles[count].set_shader_parameter("phase", prop_phase)
	_sky_material.set_shader_parameter("weather_time", weather_time)
	if _sea_ship and (focus_key != _focus_key or not subject_detail or not _records.has(focus_key)):
		_shade_sea(Vector3.ZERO, 0.0, 0.0, 0.0, 0.0, 0.0)
	_focus_key = focus_key
	if not allow_dive or dive.key != focus_key:
		dive.leave(camera)
	effects.origin_nm = origin_nm
	effects.rate = 0.0 if paused else clampf(time_rate, 1.0, WorldEffects.MAX_RATE)
	# The effects' clock as it will stand once this frame's tick has run, so that a falling model,
	# the fire on it and the camera following it are all at one place.
	_fall_now = effects.now() + delta * effects.rate
	land.update(origin_nm)
	var wanted: Dictionary = {}
	# Low aircraft need this frame's deck position, even if the observer
	# asked for the aircraft before the ship or the origin just moved.
	var airborne: Array[Dictionary] = []
	for e: Dictionary in entries:
		wanted[e["key"]] = true
		if e["domain"] == "air" and e["kind"] == "own" and (e["height_m"] < 300.0 or Field.departing(e.get("unit"))):
			airborne.append(e)
		else:
			_apply_entry(e, focus_key)
	for key in _records.keys():
		if not wanted.has(key):
			_retire(key)
	# Use this frame's own visible flights only. Reserve their landing
	# circles before parking aircraft on the same moving deck.
	var landings := _flight_deck.circles(airborne, _records)
	var work := {}
	for e: Dictionary in airborne:
		_apply_entry(e, focus_key, landings)
		var service: Dictionary = _records[e.key].get("pickup", {})
		if service.get("working", false) and (e.key == focus_key or "u:%d" % service.ship.id == focus_key):
			work = service
	rescue.update(work, lead_s, daylight * (1.0 - 0.5 * rain_intensity))
	for key in _flagged.keys():
		if not wanted.has(key):
			_flagged.erase(key)
	var apron_light := 1.0 - smoothstep(0.18, LAMPS_BELOW_DAYLIGHT, daylight)
	_flight_deck.update(_records, focus_key, prop_phase, flight_cycle_s + lead_s, _lamps_lit, landings, apron_light)
	_carry_riders()
	effects.tick(delta)
	_warm = true
	_settling = false


## The next update follows a jump of the floating origin; see `_settling`.
func settle() -> void:
	_settling = true


func _fit_ocean() -> void:
	var mesh := WorldMeshes.ocean(camera)
	if _ocean.mesh != mesh:
		_ocean.mesh = mesh


## After the camera has been placed for the frame: the sea follows it, and the ribbons and glows
## that face it are rebuilt.
func camera_moved() -> void:
	if camera == null:
		return
	rescue.camera_moved(camera)
	var eye := camera.global_position
	_ocean.position = Vector3(eye.x, 0.0, eye.z)
	_fit_ocean()
	_clouds.place(eye, origin_nm, weather_time)
	_polar.place(eye, origin_nm, weather_time, daylight, _records, dive.key != "")
	_ocean_material.set_shader_parameter("coast_window", land.coast_window())
	RenderingServer.global_shader_parameter_set("world_origin_offset", _origin_offset())
	RenderingServer.global_shader_parameter_set("world_swell_time", weather_time)
	if _sun.shadow_enabled:
		_fit_shadows(eye)
	effects.eye = eye
	effects.draw_trails()


## Shadows reach from the eye just past the subject and no further, so the shadow map is spent on
## what the camera is looking at.
func _fit_shadows(eye: Vector3) -> void:
	var rec: Dictionary = _records.get(_focus_key, {})
	var reach := 600.0
	if not rec.is_empty() and rec.get("root") != null:
		var length := float(rec["entry"]["length_m"])
		reach = eye.distance_to((rec["root"] as Node3D).position) + length * SHADOW_REACH * 0.5
	reach = clampf(reach, 150.0, 3000.0)
	if absf(reach - _sun.directional_shadow_max_distance) > reach * 0.1:
		_sun.directional_shadow_max_distance = reach


## Launches, aircraft leaving or reaching a deck: things the Action camera may cut to, since the
## last call. Each is {kind, at: Vector3 chart (nm, nm, m), key}; a launch of ours also carries
## `pursue` (a strike round, followed to the end of its run) and `label` (the weapon's name).
func take_events() -> Array[Dictionary]:
	var out := _events
	_events = []
	return out


func _model_for(e: Dictionary) -> String:
	if e["kind"] == "buoy":
		return "marker:buoy"
	if e["kind"] == "weapon" and e.get("gun", false):
		return "marker:tracer"
	var model: String = e["model"]
	if model != "":
		if not _model_exists.has(model):
			_model_exists[model] = ResourceLoader.exists("res://assets/models/%s.glb" % model)
		if _model_exists[model]:
			return model
	if e["kind"] == "weapon":
		return "marker:weapon"
	var domain: String = e["domain"]
	return "marker:" + (domain if domain in ["surface", "air", "subsurface"] else "surface")


## Where to draw an entry: what the simulation last said, carried on along its course for the
## part of a tick that has passed since, so nothing moves in quarter-second hops. Only things
## drawn at truth (ours, sighted, rounds) are carried on; a plotted contact stays on its plot.
func _render_position(e: Dictionary) -> Vector2:
	var pos: Vector2 = e["position"]
	if lead_s <= 0.0 or not e["has_heading"]:
		return pos
	var speed_nm_s := 0.0
	match e["kind"]:
		"own", "visual":
			var u: Unit = e.get("unit")
			speed_nm_s = u.speed_kn / 3600.0 if u != null else 0.0
		"weapon":
			speed_nm_s = Geo.knots_to_nm_per_s(float(e.get("speed_kn", 0.0)))
	return pos + Geo.heading_to_vector(e["heading_deg"]) * speed_nm_s * lead_s


## Prefer the authored waterplane. A taller mast must not add to a
## model's draught. Early models lack this metadata and use the old fit.
static func surface_lift(model_id: String, height_units: float, scale: float) -> float:
	if LightPoints.WATERLINES.has(model_id):
		return -float(LightPoints.WATERLINES[model_id]) * scale
	return WorldPresentation.hull_lift_m(height_units, scale)


func _apply_entry(e: Dictionary, focus_key: String, landings: Dictionary = {}) -> void:
	var key: String = e["key"]
	var model_id := _model_for(e)
	var rec: Dictionary = _records.get(key, {})
	var fresh := rec.is_empty()
	if fresh:
		rec = {"key": key, "model_id": "", "ring": null, "disc": null, "bow": null, "wake": null, "fire": null, "plume": null, "glow": null, "dying_since": -1.0, "tint": "", "way": -2, "lamps_on": false}
		_records[key] = rec
	if rec["model_id"] != model_id:
		if rec["model_id"] != "":
			_release_model(rec)
		var acquired := _models.acquire(model_id, _entities)
		rec["model_id"] = model_id
		rec["root"] = acquired["node"]
		rec["bounds"] = acquired["bounds"]
		rec["meshes"] = acquired["meshes"]
		rec["tint"] = ""
		rec["lamps_on"] = false
		_fit_out(rec, e)
	rec["entry"] = e
	rec["dying_since"] = -1.0
	var root: Node3D = rec["root"]
	var bounds: AABB = rec["bounds"]
	var length: float = e["length_m"]
	var domain: String = e["domain"]
	var scale := WorldPresentation.model_scale(length, bounds.size.x if domain == "air" else WorldPresentation.MODEL_UNITS)
	var height_units := bounds.size.y
	rec["height_m"] = height_units * scale
	var unit: Unit = e.get("unit")
	var pos := _render_position(e)
	var height: float = e.height_m
	var climb := 0.0  # a strike round's nose, up or down its path
	var w: Weapon = e.get("weapon")
	if w != null and not w.is_interceptor() and not e.get("torpedo", false) and not e.get("gun", false):
		var here := _round_place(e, w, pos, lead_s)
		var then := _round_place(e, w, pos + Geo.heading_to_vector(e["heading_deg"]) * w.speed_nm_per_s() * 0.1, lead_s + 0.1)
		pos = Vector2(here.x, here.y)
		height = here.z
		climb = atan2(then.z - here.z, maxf(pos.distance_to(Vector2(then.x, then.y)) * WorldPresentation.NM_TO_M, 0.01))
	var recovering: bool = domain == "air" and e.kind == "own" and unit != null and unit.flight_state == Unit.FlightState.RECOVERING
	if recovering:
		var sample := AircraftPose.approach(unit, _records, flight_cycle_s + lead_s)
		pos = Vector2(sample.x, sample.y)
		height = sample.z
	rec["nm"] = pos
	rec["drawn_m"] = height
	var base := WorldPresentation.to_world(pos, origin_nm, height)
	var heading: float = e["heading_deg"] if e["has_heading"] else 0.0
	var yaw := WorldPresentation.heading_to_yaw(heading)
	var pitch := 0.0
	var roll := 0.0
	var lift := 0.0
	var landing_clearance := -INF
	var field_lift := 0.0
	root.visible = true
	root.scale = Vector3.ONE * scale
	match domain:
		"surface":
			lift = surface_lift(model_id, height_units, scale)
			HullMarks.paint(root, model_id, e)
			var motion := _sea_motion(base, heading, length, scale)
			lift += motion.x
			pitch = motion.y
			roll = motion.z
			if unit != null:
				# Flooding settles a hull and lists it toward the side taking water.
				roll += deg_to_rad(13.0) * unit.flooding * (1.0 if unit.id % 2 == 0 else -1.0)
				pitch += deg_to_rad(2.5) * unit.flooding
				lift -= unit.flooding * rec["height_m"] * 0.12
		"land":
			lift = -bounds.position.y * scale + _ground_under(key, pos, _footprint_m(bounds, scale))
		"air":
			var flying: bool = unit != null and unit.in_flight() and e["kind"] in ["own", "visual"]
			var pose: AircraftPose = rec.get("pose")
			if flying:
				if e["kind"] == "own":
					var profile := Field.climb_profile(unit, _records, base.y, flight_cycle_s)
					base.y = profile.x
					field_lift = profile.y
				if pose == null:
					pose = AircraftPose.new()
					rec["pose"] = pose
				if recovering:
					pose.sample(unit, heading, base.y, sim_now + lead_s, 0.0, paused, true)
				else:
					pose.sample(unit, heading, base.y, sim_now, lead_s, paused, e["kind"] == "own")
					base.y = maxf(0.0, base.y + pose.climb * lead_s)
				roll = pose.bank
				pitch = pose.pitch
			else:
				rec.erase("pose")
			AircraftPose.animate(root, prop_phase, pose.gear if flying else 0.0, flying,
				pose.nacelle if flying else 0.0, _dome_phase)
			if flying and e["kind"] == "own" and base.y < 300.0:
				var low := bounds.position.y
				if pose.gear >= 1.0 and pose.nacelle >= 1.0:
					low = AircraftPose.standing_bottom(root)
				landing_clearance = -low * scale
		"subsurface":
			if e["kind"] == "own" and unit != null:
				var depth := -float(e["height_m"])
				var sea := _sea_motion(base, heading, length, scale) if depth < 12.0 else Vector3.ZERO
				var motion := DiveObserver.attitude(rec, depth, sim_now, unit.speed_kn, sea)
				lift = motion.x
				pitch = motion.y
				roll = motion.z
			else:
				rec.erase("dive")
		"buoy":
			lift = swell_at(base) - 0.2 * scale
		"weapon":
			if e.get("torpedo", false):
				lift = 0.0
			else:
				pitch = climb
	root.position = base + Vector3(0.0, lift, 0.0)
	root.rotation = Vector3(roll, yaw, pitch)
	rec.erase("pickup")
	if is_finite(landing_clearance):
		AircraftPose.settle(unit, _records, root, landing_clearance, landings, flight_cycle_s + lead_s, pos)
		if unit.rescue_ship != null:
			var service := Rescue.align(unit, root, _records, landings)
			if not service.is_empty():
				rec["pickup"] = service
	if field_lift != 0.0:
		root.position.y += field_lift
	if domain == "surface":
		# The model is centred on all its visible parts. On carriers the
		# landing area overhangs one side, so centre the hull itself on course.
		if LightPoints.FLIGHT_DECKS.has(model_id):
			var origin: Vector4 = LightPoints.FLIGHT_DECKS[model_id]
			root.position -= root.basis * Vector3(origin.x, 0.0, origin.z)
		var fly: bool = key == focus_key and unit != null and e["kind"] == "own"
		HullMarks.ensign(root, model_id, fly, effects.wind, unit.speed_kn if fly else 0.0)
	rec["anchor"] = root.position + Vector3(0.0, rec["height_m"] * 0.5 + 2.0, 0.0)
	WorldFittings.apply(root, e, bounds, scale)
	if key == focus_key:
		if allow_dive and DiveObserver.eligible(e):
			dive.enter(camera, rec)
		else:
			dive.leave(camera)
	_apply_look(rec, e, focus_key)
	_apply_way(rec, e, root, yaw, length, scale)
	_apply_lamps(rec, e)
	if fresh and e["kind"] == "weapon":
		_on_new_round(rec, e)
	_apply_trails(rec, e, base, heading, length)
	_apply_emitters(rec, e, root.position, heading)
	if e["kind"] == "own" and domain == "air":
		_air_events(rec, e, fresh)


## The single-rotor disc is fixed to the body, so its streaks follow the
## same phase as the blades. Twin sweeps ride on their own rotating hubs.
func _rotor_blur(model_id: String) -> ShaderMaterial:
	var count := 4
	match model_id:
		"deu_uas_skeldar":
			count = 2
		"rn_helo_merlin_hm2", "rn_aew_crowsnest", "cw90_hh3f", "cw90_sh3h", "pla_helo_z20f":
			count = 5
		"pla_aew_z18j", "pla_helo_z18f":
			count = 6
		"usn_mh53e", "usmc_ch53k":
			count = 7
	if not _rotor_profiles.has(count):
		var material := _rotor_material.duplicate() as ShaderMaterial
		material.set_shader_parameter("blades", float(count))
		material.set_shader_parameter("phase", prop_phase)
		_rotor_profiles[count] = material
	return _rotor_profiles[count]


## A model just taken from the pool for this record: whether its finishes meet the sea, and the
## fittings that go with the model wherever it is used (a rotor disc, navigation lights). The
## fittings are children of the model's node, so they stay with it in the pool.
func _fit_out(rec: Dictionary, e: Dictionary) -> void:
	var domain: String = e["domain"]
	var way := 0 if domain in ["surface", "subsurface"] else WorldMaterials.ALOFT
	rec["way"] = way
	for mi: MeshInstance3D in rec["meshes"]:
		if mi.has_meta("finish"):
			WorldMaterials.set_way(mi, way)
	var root: Node3D = rec["root"]
	var bounds: AABB = rec["bounds"]
	if rec["model_id"].begins_with("marker:"):
		return
	if domain == "land" and root.get_node_or_null("Plinth") == null:
		var plinth := MeshInstance3D.new()
		plinth.name = "Plinth"
		var scale := WorldPresentation.model_scale(float(e["length_m"]))
		var span := Vector2(bounds.size.x, bounds.size.z) * scale
		span += (span * 0.02).min(Vector2(4.0, 4.0))
		plinth.mesh = WorldMeshes.plinth(span)
		var site := DataDB.platform(rec["model_id"])
		var airfield := site != null and site.flight_facility() == "airfield"
		plinth.material_override = WorldMaterials.material_for("field_turf" if airfield else "earth", "")
		# Just under the model's lowest face, so a pad modelled as a single sheet does not flicker.
		plinth.position = Vector3(bounds.get_center().x, bounds.position.y - 0.05 / scale, bounds.get_center().z)
		plinth.scale = Vector3(span.x, PLINTH_DEPTH_M, span.y) / scale
		root.add_child(plinth)
	if domain == "air" and not root.has_meta("propellers"):
		root.rotation_order = EULER_ORDER_YZX
		AircraftPose.prepare(root)
		root.set_meta("jet_outlets", WorldModels.jet_outlets(rec["model_id"], rec["meshes"]))
		var spec := DataDB.platform(rec["model_id"])
		if not root.get_meta("tilt_rotors", []).is_empty() or root.get_meta("rotors", []).size() > 1:
			AircraftPose.add_sweeps(root, _rotor_mesh, _three_blade_material)
		elif spec != null and spec.can_hover:
			var disc := MeshInstance3D.new()
			disc.name = "Rotor"
			disc.mesh = _rotor_mesh
			disc.material_override = _rotor_blur(rec.model_id)
			disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var plane := WorldModels.rotor_plane(rec["model_id"], rec["meshes"], bounds)
			disc.position = Vector3(plane.x, plane.y + 0.02, plane.z)
			disc.scale = Vector3.ONE * plane.w
			root.add_child(disc)
			root.set_meta("rotor_disc", disc)
	if domain in ["surface", "air"] and not root.has_meta("lamps"):
		root.set_meta("lamps", _lamps_for(root, rec["model_id"], domain))
	# A pooled model can come back as a different flight. The unit key, not
	# the allocation order, fixes the beacon phase on both sides of a reload.
	if root.has_meta("beacon"):
		var beacon := root.get_meta("beacon") as MeshInstance3D
		beacon.material_override = _lamp_material("beacon", LAMP_ALL_ROUND, str(rec.key).hash() % BEACON_PHASES)


## Each light sits on a fixed point of the imported geometry. Deck width,
## the mast and the wingtips can all be far off the center of the bounding box.
func _lamps_for(root: Node3D, model_id: String, domain: String) -> Array:
	var fixed: Array = LightPoints.ANCHORS.get(model_id, [])
	if fixed.is_empty():
		return []
	var spots: Array = []
	if domain == "surface":
		spots = [
			["white", fixed[0], LAMP_MASTHEAD],
			["red", fixed[1], LAMP_PORT],
			["green", fixed[2], LAMP_STARBOARD],
			["white", fixed[3], LAMP_STERN],
		]
	else:
		spots = [
			["red", fixed[1]],
			["green", fixed[2]],
			["white", fixed[3]],
			["beacon", fixed[0]],
		]
	var lamps: Array = []
	for spot: Array in spots:
		var lamp := MeshInstance3D.new()
		lamp.mesh = _lamp_mesh
		var arc: Vector4 = spot[2] if spot.size() > 2 else LAMP_ALL_ROUND
		if spot[0] == "beacon":
			root.set_meta("beacon", lamp)
		else:
			lamp.material_override = _lamp_material(spot[0], arc, 0)
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.position = spot[1]
		lamp.visible = false
		root.add_child(lamp)
		lamps.append(lamp)
	return lamps


## One material per kind of lamp, arc and beacon phase, shared by every model that shows it.
func _lamp_material(kind: String, arc: Vector4, phase: int) -> ShaderMaterial:
	var key := "%s/%s/%d" % [kind, arc, phase]
	if _lamp_materials.has(key):
		return _lamp_materials[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/ui/world_light.gdshader")
	m.set_shader_parameter("color", LAMP_KINDS[kind][0])
	m.set_shader_parameter("flash_period", LAMP_KINDS[kind][1])
	m.set_shader_parameter("phase", float(phase) / BEACON_PHASES)
	m.set_shader_parameter("arc", arc)
	m.render_priority = 3
	_lamp_materials[key] = m
	return m


## The hull's way through the water: its speed to the finishes (for the bow's spray) and the bow
## wave on the water around it.
func _apply_way(rec: Dictionary, e: Dictionary, root: Node3D, yaw: float, length: float, scale: float) -> void:
	var unit: Unit = e.get("unit")
	var domain: String = e["domain"]
	var speed := unit.speed_kn * 0.5144 if unit != null else 0.0
	if domain in ["surface", "subsurface"]:
		var way := WorldMaterials.way_for(speed)
		var shade: bool = subject_detail and e.key == _focus_key and e.kind == "own" \
				and rec.tint == "" and not rec.model_id.begins_with("marker:")
		if way != int(rec["way"]) or shade != rec.has("shade_field"):
			# Keep the texture alive while changing between speed bands.
			if shade and not rec.has("shade_field"):
				rec["shade_field"] = WorldMaterials.hull_shade(rec.model_id)
			elif not shade:
				rec.erase("shade_field")
			rec["way"] = way
			for mi: MeshInstance3D in rec["meshes"]:
				if mi.has_meta("finish"):
					WorldMaterials.set_way(mi, way, rec["tint"] == "")
			if shade:
				WorldMaterials.shade_subject(rec.shade_field, rec.meshes)
	var bow: MeshInstance3D = rec["bow"]
	# The ship in close-up still shades the water while stopped. A symbol
	# or unobserved report never gets a wake or a model-shaped shadow.
	var close_up: bool = subject_detail and e.key == _focus_key
	var surface: bool = domain == "surface" and unit != null and e.kind in ["own", "visual"] and not rec.model_id.begins_with("marker:")
	if close_up and not surface:
		_shade_sea(Vector3.ZERO, 0.0, 0.0, 0.0, 0.0, 0.0)
	if not surface or (speed <= 0.3 and not close_up):
		if bow != null:
			bow.visible = false
		return
	var bounds: AABB = rec["bounds"]
	var beam := minf(bounds.size.z * scale, length * 0.14)
	var centre := root.position
	if LightPoints.WATER_CONTACT.has(rec.model_id):
		var wet: Vector3 = LightPoints.WATER_CONTACT[rec.model_id] * scale
		# The same centreline and aft end carry through to the wake strip.
		var deck: Vector4 = LightPoints.FLIGHT_DECKS.get(rec.model_id, Vector4.ZERO)
		centre += root.basis * Vector3(deck.x, 0.0, deck.z)
		var across := float(LightPoints.WATER_SECTIONS[rec.model_id][0]) * scale
		centre += Basis(Vector3.UP, yaw) * Vector3((wet.x + wet.y) * 0.5, 0.0, across)
		beam = wet.z
		length = wet.y - wet.x
	if close_up:
		# A flight deck is open from end to end; any other ship has a block of upperworks amidships.
		var solid := 0.24 if LightPoints.FLIGHT_DECKS.has(rec.model_id) else 0.5
		_shade_sea(centre, yaw, length, beam, bounds.end.y * scale, solid)
	if bow == null:
		bow = MeshInstance3D.new()
		bow.mesh = _bow_mesh
		bow.material_override = _bow_material.duplicate()  # its own: beam and speed are the hull's
		bow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bow.extra_cull_margin = 8.0
		_entities.add_child(bow)
		rec["bow"] = bow
		rec["bow_beam"] = -1.0
		rec["bow_speed"] = -1.0
	var bow_material := bow.material_override as ShaderMaterial
	if rec.get("bow_id", "") != rec.model_id:
		rec["bow_id"] = rec.model_id
		var plane := _waterplane(rec.model_id)
		rec["wash"] = plane.get("wash", Vector2.ZERO)
		bow_material.set_shader_parameter("hull_sections", plane.get("texture"))
		bow_material.set_shader_parameter("stem_offset", plane.get("stem", -1.0))
	if not is_equal_approx(float(rec["bow_beam"]), beam):
		rec["bow_beam"] = beam
		bow_material.set_shader_parameter("hull_beam", beam)
	if absf(speed - float(rec["bow_speed"])) > 0.2:
		rec["bow_speed"] = speed
		bow_material.set_shader_parameter("hull_speed", speed)
	bow.visible = true
	bow.position = Vector3(centre.x, 0.0, centre.z)
	bow.rotation = Vector3(0.0, yaw, 0.0)
	bow.scale = Vector3(length * 1.5, 1.0, length * 0.5 + beam * 3.0)


## Hands the sea the ship in close-up, whose shadow and reflection it draws. A length of nothing clears it.
func _shade_sea(centre: Vector3, yaw: float, length: float, beam: float, height: float, solid: float) -> void:
	var ahead := Basis(Vector3.UP, yaw) * Vector3.RIGHT
	_ocean_material.set_shader_parameter("hull_place", Vector4(centre.x, centre.z, ahead.x, ahead.z))
	_ocean_material.set_shader_parameter("hull_size", Vector4(length * 0.5, beam * 0.5, height, solid))
	_sea_ship = length > 0.0


## The art bake has already sliced the mesh. Only a few hundred bytes
## are unpacked once, even with many identical ships in view.
func _waterplane(id: String) -> Dictionary:
	if not LightPoints.WATER_SECTIONS.has(id):
		return {}
	if not _waterplanes.has(id):
		var data: PackedByteArray = LightPoints.WATER_SECTIONS[id][1].hex_decode()
		var image := Image.create_from_data(data.size() / 3, 1, false, Image.FORMAT_RGB8, data)
		# Two hulls have separate stems. A single bow, including the
		# forward end of a trimaran, makes one wave on the centreline.
		var stem := (data[-3] + data[-2]) / 1020.0 if data[-2] > 0 else 0.0
		var wash := Vector2.ZERO
		if data[1] > 0 and data[2] == 0:
			wash = Vector2(data[0] + data[1], data[0] - data[1]) / 1020.0
		_waterplanes[id] = {"texture": ImageTexture.create_from_image(image), "stem": stem, "wash": wash}
	return _waterplanes[id]


## Navigation lights come on as the light goes, on ours and on anything sighted.
func _apply_lamps(rec: Dictionary, e: Dictionary) -> void:
	var root: Node3D = rec["root"]
	var lamps: Array = root.get_meta("lamps", [])
	if lamps.is_empty():
		return
	var want: bool = _lamps_lit and e["kind"] in ["own", "visual"] and rec["dying_since"] < 0.0
	var unit: Unit = e.get("unit")
	if want and unit != null and e["domain"] == "air" and not unit.in_flight():
		want = false
	if want == rec["lamps_on"]:
		return
	rec["lamps_on"] = want
	for lamp: MeshInstance3D in lamps:
		lamp.visible = want


## Ground height under an installation, worked out once for each place it stands: the highest
## ground under its footprint (`reach_m` from its centre), so no corner of the site is buried, and
## its plinth fills down to the rest. An installation does not move, but its plot does as the fix
## improves, and the model must stand on the ground where it is now drawn.
func _ground_under(key: String, pos: Vector2, reach_m := 0.0) -> float:
	var known: Array = _ground.get(key, [])
	if not known.is_empty() and known[0] == pos and (known[2] == reach_m or reach_m == 0.0):
		return known[1]
	var h := _ground_at_site(pos)
	var r := reach_m / WorldPresentation.NM_TO_M
	if r > 0.0:
		for d: Vector2 in [Vector2(r, r), Vector2(-r, r), Vector2(r, -r), Vector2(-r, -r)]:
			h = maxf(h, _ground_at_site(pos + d * 0.7071))
	_ground[key] = [pos, h, reach_m]
	return h


func _ground_at_site(pos: Vector2) -> float:
	var inland := Terrain.distance_to_land_nm(pos)
	var l := Terrain.land_at(pos)
	if l != null:
		inland = l.distance_to_shore_nm(pos)
	var h := land.height_at(pos, inland * WorldPresentation.NM_TO_M) if land != null else WorldLand.BASE_M
	return maxf(h, WorldLand.BASE_M)


## Half the diagonal of a model's footprint, in metres.
static func _footprint_m(bounds: AABB, scale: float) -> float:
	return Vector2(bounds.size.x, bounds.size.z).length() * 0.5 * scale


## Heave, pitch and roll from the swell under a hull. Big ships answer the sea less.
func _sea_motion(base: Vector3, heading: float, length: float, _scale: float) -> Vector3:
	if sea_state <= 0:
		return Vector3.ZERO
	var fwd := WorldPresentation.heading_vector(heading)
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	var half := length * 0.5
	var beam := maxf(length * 0.12, 4.0)
	var h_c := swell_at(base)
	var h_bow := swell_at(base + fwd * half)
	var h_stern := swell_at(base - fwd * half)
	var h_stbd := swell_at(base + side * beam)
	var h_port := swell_at(base - side * beam)
	var response := clampf(140.0 / maxf(length, 20.0), 0.25, 1.0)
	var pitch := atan2(h_bow - h_stern, length) * response
	var roll := atan2(h_stbd - h_port, beam * 2.0) * response * 1.4
	return Vector3(h_c, pitch, roll)


## Where a strike round of ours or theirs is drawn, in chart coordinates, `ahead_s` past the last
## tick; `pos` is where the simulation has it then. A round leaving a vertical cell on a ship that
## is on the view rises out of that ship before it gathers way, and one coming down over land comes
## down on the ground there.
func _round_place(e: Dictionary, w: Weapon, pos: Vector2, ahead_s: float) -> Vector3:
	var height := WorldPresentation.weapon_height_m(w, ahead_s)
	var way := WorldPresentation.cell_way(w, ahead_s)
	if way < 1.0:
		var cell := _launcher_place(w, e)
		if cell != Vector3.INF:
			return Vector3(lerpf(cell.x, pos.x, way), lerpf(cell.y, pos.y, way), maxf(height, cell.z * (1.0 - way)))
	elif height < PLUNGE_CLEAR_M and w.spec.type == "asm" and w.spec.profile in ["high", "ballistic"]:
		var ground := ground_at(WorldPresentation.to_world(pos, origin_nm, 0.0))
		if ground > 0.0:
			height = maxf(height, ground + WorldPresentation.TERMINAL_HEIGHT_M)
	return Vector3(pos.x, pos.y, height)


## The place on its launcher a round leaves from, in chart coordinates; Vector3.INF when the launcher
## is not on the view as itself (ours, or sighted). A strike round comes from the cells forward of the
## bridge; everything else is put amidships.
func _launcher_place(w: Weapon, e: Dictionary) -> Vector3:
	if w == null or w.shooter == null:
		return Vector3.INF
	var srec: Dictionary = _records.get("u:%d" % w.shooter.id, {})
	if srec.is_empty() or srec.get("root") == null or not (srec["entry"]["kind"] in ["own", "visual"]):
		return Vector3.INF
	var sroot: Node3D = srec["root"]
	var sentry: Dictionary = srec["entry"]
	var slen: float = sentry["length_m"]
	var at := sroot.position + Vector3(0.0, 0.0 if sentry["domain"] == "air" else float(srec["height_m"]) * 0.12, 0.0)
	if e.get("gun", false):
		at += WorldPresentation.heading_vector(float(e["heading_deg"])) * slen * 0.3
	elif w.spec.type == "asm" and WorldPresentation.cell_launched(w) and sentry["domain"] == "surface":
		at += WorldPresentation.heading_vector(float(sentry["heading_deg"])) * slen * 0.22
	return WorldCamera.to_chart(at, origin_nm)


## Tint, translucency and the ring on the water for a contact drawn from the plot.
func _apply_look(rec: Dictionary, e: Dictionary, _focus_key: String) -> void:
	var kind: String = e["kind"]
	var color: Color = e["color"]
	var under := float(e["height_m"]) < -0.5
	var tint := ""
	if kind == "own" and under and dive.key != rec["key"]:
		tint = "ghost:%s" % Color(0.55, 0.75, 0.95).to_html(false)
	elif kind == "plotted" and under:
		tint = "ghost:%s" % color.to_html(false)
	elif kind == "plotted" and rec["model_id"].begins_with("marker:"):
		tint = "marker:%s" % color.to_html(false)
	elif kind == "plotted" and e["domain"] == "land":
		# An installation's finishes are earthworks, hardstand and drab vehicles, nothing a navy
		# paints, so it keeps them and reads as an emplacement on its ground; tinted, its pad turned
		# into a pale slab on the hillside. The ring and the caption say it is the plot's.
		tint = ""
	elif kind == "plotted":
		# A subdued class representation; identity stays on the plot and uncertainty ring.
		# Bright faction-painted hulls read like damage or light emitted by the target itself.
		tint = "tint:7f99aa"
	elif kind == "weapon" and under:
		tint = "ghost:%s" % Color(0.7, 0.85, 0.95).to_html(false)
	elif rec["model_id"] == "marker:tracer":
		tint = "glow:%s" % Color(1.0, 0.78, 0.4).to_html(false)
	elif rec["model_id"].begins_with("marker:") and kind != "buoy":
		tint = "marker:%s" % color.to_html(false)
	if tint != rec["tint"]:
		_set_tint(rec, tint)
	# A plotted contact is an estimate; the ring on the water says how good one.
	var ring: MeshInstance3D = rec["ring"]
	var report: ThreatReport = e.get("report")
	if kind == "plotted" or report != null:
		if ring == null:
			ring = MeshInstance3D.new()
			ring.mesh = _ring_mesh
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_entities.add_child(ring)
			rec["ring"] = ring
		var radius: float = maxf(float(e["length_m"]) * 0.8, 24.0)
		var track: Track = e.get("track")
		if track != null:
			radius = clampf(maxf(radius, track.position_error_nm * WorldPresentation.NM_TO_M), radius, 3.0 * WorldPresentation.NM_TO_M)
		if report != null:
			radius = clampf(report.error_at(sim_now) * WorldPresentation.NM_TO_M, radius, 3.0 * WorldPresentation.NM_TO_M)
		var root: Node3D = rec["root"]
		var at := Vector3(root.position.x, 0.0, root.position.z)
		if e["domain"] == "land":
			# Laid on the ground, not the sea under it, and drawn over the hills it crosses.
			ring.material_override = _flat_material("ring:%s:0.45:over" % color.to_html(false), Color(color, 0.45), true)
			ring.position = Vector3(at.x, _ground_under(rec["key"], rec["nm"]) + 1.0, at.z)
		else:
			ring.material_override = _flat_material("ring:%s:0.45" % color.to_html(false), Color(color, 0.45), false)
			ring.position = Vector3(at.x, swell_at(at) + 0.6, at.z)
		ring.scale = Vector3.ONE * radius
		ring.visible = true
	elif ring != null:
		ring.visible = false


func _set_tint(rec: Dictionary, tint: String) -> void:
	rec["tint"] = tint
	var meshes: Array = rec["meshes"]
	var material: Material = null
	if tint != "":
		var kind := tint.get_slice(":", 0)
		var color := Color.html(tint.get_slice(":", 1))
		match kind:
			"ghost":
				material = _tint_material(tint, Color(color, 0.42), true)
			"tint":
				material = _tint_material(tint, Color(color, 0.72), false)
			"marker":
				material = _tint_material(tint, Color(color, 0.55), false)
			"glow":
				material = _flat_material(tint, Color(color, 0.95), false)
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		if material == null and mi.has_meta("finish"):
			WorldMaterials.restore(mi)
			continue
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, material)


## The look of a model shown as something other than itself: a plotted contact in its identity
## colour, or (`xray`) something under the water seen through it. See world_tint.gdshaderinc.
func _tint_material(key: String, color: Color, xray: bool) -> ShaderMaterial:
	if _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/ui/world_xray.gdshader" if xray else "res://scripts/ui/world_tint.gdshader")
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("sweep", 1.0 if xray else 0.0)
	m.render_priority = 3 if xray else 0
	_materials[key] = m
	return m


func _flat_material(key: String, color: Color, ghost: bool) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.emission_enabled = true
	m.emission = Color(color, 1.0)
	m.emission_energy_multiplier = 0.35
	m.roughness = 0.6
	if ghost:
		m.no_depth_test = true
		m.render_priority = 3
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if key.begins_with("ring:"):
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if key.begins_with("glow:"):
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_materials[key] = m
	return m


# --- Launches and flight deck events -------------------------------------------------------

## A round seen for the first time. If it has only just left its launcher and the launcher is on
## the view (ours, or sighted), the launch is drawn there: a cloud of white smoke for a missile,
## a muzzle flash for a gun, a splash for a torpedo, and the trail starts at the launcher. Our own
## launches are offered to the Action camera whether or not the launcher is in view.
func _on_new_round(rec: Dictionary, e: Dictionary) -> void:
	var w: Weapon = e.get("weapon")
	if w == null or not _warm or w.shooter == null:
		return
	if w.time_alive_s > FRESH_LAUNCH_S * maxf(time_rate, 1.0) + 0.5:
		return
	var gun: bool = e.get("gun", false)
	var nm: Vector2 = rec["nm"]
	if e["own"] and not gun:
		# A strike round is pursued to the end of its run; a torpedo or an interceptor is not.
		var pursue: bool = not e.get("torpedo", false) and not e.get("interceptor", false)
		_events.append({"kind": "launch", "at": Vector3(nm.x, nm.y, float(e["height_m"])), "key": e["key"], "pursue": pursue, "label": w.spec.display_name})
	var shooter_key := "u:%d" % w.shooter.id
	var at_nm := _launcher_place(w, e)
	if at_nm == Vector3.INF:
		return
	var sentry: Dictionary = _records[shooter_key]["entry"]
	var slen: float = sentry["length_m"]
	var aloft: bool = sentry["domain"] == "air"
	var last: float = _launch_clock.get(shooter_key, -INF)
	if gun:
		_gun_burst(e)
		return
	if e.get("torpedo", false):
		effects.burst("miss", Vector2(at_nm.x, at_nm.y), 0.0, 0.5)
		return
	if anim - last >= LAUNCH_COOLDOWN_S:
		effects.launch_puff(Vector2(at_nm.x, at_nm.y), at_nm.z, clampf(slen / 140.0, 0.35, 1.4) if not aloft else 0.35)
		_launch_clock[shooter_key] = anim
	# The smoke starts at the launcher; a vertical launch climbs before it turns.
	var seed := PackedVector3Array([at_nm])
	var height := float(rec["drawn_m"])
	if WorldPresentation.cell_launched(w):
		# The climb it has made since it left the cell, which at a high clock rate may be all of it.
		var flown := w.time_alive_s + lead_s
		var out := WorldPresentation.cell_way(w, lead_s) * flown
		var t := SimClock.TICK_DT * 0.5
		while t < flown and t <= WorldPresentation.CELL_BOOST_S:
			var gone := WorldPresentation.cell_way(w, t - w.time_alive_s) * t / out
			seed.append(Vector3(lerpf(at_nm.x, nm.x, gone), lerpf(at_nm.y, nm.y, gone), maxf(at_nm.z, WorldPresentation.weapon_height_m(w, t - w.time_alive_s))))
			t += SimClock.TICK_DT * 0.5
	elif not aloft and (w.is_interceptor() or float(e["height_m"]) > 40.0):
		seed.append(at_nm + Vector3(0.0, 0.0, 70.0))
	effects.trail_extend(e["key"], nm, height, _trail_spacing(e), seed)


## Muzzle flashes for as long as a gun's rounds are fresh: a close-in weapon's burst flickers at
## the mount. Only for a launcher that is on the view.
func _gun_burst(e: Dictionary) -> void:
	var w: Weapon = e.get("weapon")
	if w == null or w.shooter == null or w.time_alive_s > GUN_BURST_S:
		return
	var shooter_key := "u:%d" % w.shooter.id
	var srec: Dictionary = _records.get(shooter_key, {})
	if srec.is_empty() or srec.get("root") == null or not (srec["entry"]["kind"] in ["own", "visual"]):
		return
	if anim - float(_launch_clock.get(shooter_key + ":gun", -INF)) < GUN_COOLDOWN_S:
		return
	_launch_clock[shooter_key + ":gun"] = anim
	var sroot: Node3D = srec["root"]
	var slen: float = srec["entry"]["length_m"]
	var toward := WorldPresentation.heading_vector(float(e["heading_deg"]))
	var at := sroot.position + Vector3(0.0, float(srec["height_m"]) * 0.12, 0.0) + toward * slen * 0.3
	var at_nm := WorldCamera.to_chart(at, origin_nm)
	effects.gun_flash(Vector2(at_nm.x, at_nm.y), at_nm.z, clampf(slen / 120.0, 0.5, 1.5))


## An aircraft of ours leaving the deck or coming back to it, for the Action camera.
func _air_events(rec: Dictionary, e: Dictionary, fresh: bool) -> void:
	var u: Unit = e.get("unit")
	var seen: String = _flagged.get(e["key"], "")
	if u == null or seen == "recovery":
		return
	var base: Unit = u.recovery_base if u.recovery_base != null else u.home
	if base == null or not base.alive:
		return
	var d := u.position.distance_to(base.position)
	var nm: Vector2 = rec["nm"]
	# A sortie whose launch was shown still has its recovery to show.
	if seen == "" and fresh and _warm and not _settling and d <= AIR_LAUNCH_NM and u.flight_state == Unit.FlightState.AIRBORNE:
		_flagged[e["key"]] = "launch"
		_events.append({"kind": "air_launch", "at": Vector3(nm.x, nm.y, float(e["height_m"])), "key": e["key"]})
	elif u.flight_state == Unit.FlightState.RECOVERING and d <= RECOVERY_WATCH_NM:
		_flagged[e["key"]] = "recovery"
		# Redrawn after the view jumped away and back, a recovery already under way is not news.
		if not (fresh and _settling):
			_events.append({"kind": "recovery", "at": Vector3(base.position.x, base.position.y, 20.0), "key": ""})


# --- Wakes and trails ----------------------------------------------------------------------

## Wakes, periscope feathers and torpedo tracks on the water; smoke trails for rounds in the air.
func _apply_trails(rec: Dictionary, e: Dictionary, base: Vector3, heading: float, length: float) -> void:
	var key: String = e["key"]
	var kind: String = e["kind"]
	var unit: Unit = e.get("unit")
	var moving := false
	var beam := 4.0
	var spread := 0.0
	var life := WAKE_LIFE_S
	var churn := 1.0
	var spacing_nm := maxf(length * 0.35, 12.0) / WorldPresentation.NM_TO_M
	if unit != null and (kind == "own" or kind == "visual"):
		if e["domain"] == "surface" and unit.speed_kn > 0.5:
			moving = true
			beam = maxf(float(rec.get("bow_beam", length * 0.11)), 3.0)
			churn = smoothstep(0.5, 13.0, unit.speed_kn)
			spread = KELVIN_SPREAD * lerpf(0.40, 1.0, smoothstep(1.0, 18.0, unit.speed_kn))
		elif e["domain"] == "subsurface" and unit.at_periscope_depth() and unit.speed_kn > 1.0:
			moving = true
			beam = 1.2
			spread = 0.006
			life = 60.0
			spacing_nm = 20.0 / WorldPresentation.NM_TO_M
	elif kind == "weapon" and e.get("torpedo", false):
		moving = true
		beam = 2.5
		spread = 0.005
		life = 45.0
		spacing_nm = 30.0 / WorldPresentation.NM_TO_M
	var pos: Vector2 = rec["nm"]
	if moving:
		if not _trails.has(key):
			_seed_trail(key, pos, heading, _speed_kn(e), spacing_nm)
		_sample_trail(rec, pos, spacing_nm)
		var forward := WorldPresentation.heading_vector(heading)
		var stern := base - forward * (length * 0.46)
		if LightPoints.WATER_CONTACT.has(rec.model_id):
			var aft: float = LightPoints.WATER_CONTACT[rec.model_id].x
			var across: float = LightPoints.WATER_SECTIONS[rec.model_id][0]
			stern = base + (forward * aft + forward.cross(Vector3.UP) * across) * (rec.root as Node3D).scale.x
		stern.y = 0.0
		var wash: Vector2 = rec.get("wash", Vector2.ZERO) if e.domain == "surface" else Vector2.ZERO
		var t0 := Time.get_ticks_usec()
		_build_wake(rec, stern, -forward, beam, spread, life, churn, wash)
		Debug.time_add("world/wakes", Time.get_ticks_usec() - t0)
	elif rec["wake"] != null:
		(rec["wake"] as MeshInstance3D).visible = false
		# A stopped or no longer observed hull must not trail a line back to
		# a previous position if it is subsequently seen moving elsewhere.
		_trails.erase(key)
	if _burns(e):
		effects.trail_extend(key, pos, float(rec["drawn_m"]), _trail_spacing(e))
	elif kind == "weapon" and e.get("gun", false) and _warm:
		_gun_burst(e)


func _trail_spacing(e: Dictionary) -> float:
	var w: Weapon = e.get("weapon")
	if w != null and w.time_alive_s < WorldPresentation.CELL_BOOST_S and WorldPresentation.cell_launched(w):
		return 10.0  # it is slow and turning, and wide samples would show as corners
	return clampf(_speed_kn(e) * 0.5144 * 0.12, 25.0, 140.0)


func _sample_trail(rec: Dictionary, pos: Vector2, spacing_nm: float) -> void:
	var key: String = rec["key"]
	var trail: Array = _trails.get(key, [])
	if trail.is_empty() or Vector2(trail[-1].x, trail[-1].y).distance_to(pos) >= spacing_nm:
		trail.append(Vector3(pos.x, pos.y, sim_now))
		rec.erase("paused_wake")
		while trail.size() > WAKE_SAMPLES:
			trail.pop_front()
	_trails[key] = trail


func _speed_kn(e: Dictionary) -> float:
	var unit: Unit = e.get("unit")
	if unit != null:
		return unit.speed_kn
	return float(e.get("speed_kn", 0.0))


## The view often opens on something that has been under way for an hour. A wake laid straight
## back along the heading stands in for the history nobody recorded, and real samples replace it.
func _seed_trail(key: String, pos: Vector2, heading: float, speed_kn: float, spacing_nm: float) -> void:
	var trail: Array = []
	var back := Geo.heading_to_vector(heading)
	var per_sample := spacing_nm / maxf(speed_kn / 3600.0, 1.0e-4)
	for i in range(WAKE_SAMPLES - 2, 0, -1):
		trail.append(Vector3(pos.x - back.x * spacing_nm * i, pos.y - back.y * spacing_nm * i, sim_now - per_sample * i))
	_trails[key] = trail


func _acquire_strip(material: Material) -> MeshInstance3D:
	var mi: MeshInstance3D
	if not _strip_pool.is_empty():
		mi = _strip_pool.pop_back()
	else:
		mi = MeshInstance3D.new()
		mi.mesh = ImmediateMesh.new()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 4000.0
		_entities.add_child(mi)
	mi.material_override = material
	mi.visible = true
	return mi


func _release_strip(mi: MeshInstance3D) -> void:
	if mi == null:
		return
	(mi.mesh as ImmediateMesh).clear_surfaces()
	mi.visible = false
	_strip_pool.append(mi)


## A strip from the stern back along the sampled track, widening as a Kelvin wake does and
## fading with distance and age. `astern` is the unit vector aft. The foam itself is the wake
## shader's business.
func _build_wake(rec: Dictionary, stern: Vector3, astern: Vector3, beam: float, spread: float, life: float, churn: float, wash: Vector2) -> void:
	var trail: Array = _trails.get(rec["key"], [])
	var mi: MeshInstance3D = rec["wake"]
	if mi == null:
		mi = _acquire_strip(_wake_material)
		rec["wake"] = mi
	var eye := camera.global_position if camera != null else Vector3.ZERO
	if paused:
		# Only horizontal eye position changes wake detail. The shader still animates the foam and swell.
		var pose := [sim_now, origin_nm, stern, astern, beam, spread, life, churn, wash, daylight, Vector2(eye.x, eye.z)]
		if mi.visible and rec.get("paused_wake") == pose:
			return
		rec["paused_wake"] = pose
	else:
		rec.erase("paused_wake")
	var im := mi.mesh as ImmediateMesh
	im.clear_surfaces()
	# Packed arrays and the origin subtracted here rather than through WorldPresentation.to_world
	# (the same Vector2 arithmetic, so the same metres): every moving hull in view rebuilds its
	# strip every frame, and at fleet scale that is a few dozen strips a frame.
	var points := PackedVector3Array([stern])
	var times := PackedFloat64Array([sim_now])
	var last := stern
	for i in range(trail.size() - 1, -1, -1):
		var s: Vector3 = trail[i]
		var d := (Vector2(s.x, s.y) - origin_nm) * WorldPresentation.NM_TO_M
		var w := Vector3(d.x, 0.0, -d.y)
		if w.distance_to(last) < 1.0 or (points.size() == 1 and (w - stern).dot(astern) < 1.0):
			continue  # too close, or a sample still under the hull, ahead of the stern
		points.append(w)
		times.append(s.z)
		last = w
	var count := points.size()
	if count < 2:
		mi.visible = false
		return
	# Laid flat and lifted onto the swell by the wake shader, so near the eye no stretch between
	# two vertices may be long enough to cut through a crest.
	var dense := PackedVector3Array([points[0]])
	var dense_t := PackedFloat64Array([times[0]])
	for i in range(1, count):
		var a := points[i - 1]
		var b := points[i]
		var steps := 1
		if minf(Vector2(a.x - eye.x, a.z - eye.z).length(), Vector2(b.x - eye.x, b.z - eye.z).length()) < WAKE_DETAIL_M:
			steps = clampi(ceili(a.distance_to(b) / WAKE_SEGMENT_M), 1, 48)
		if steps == 1:
			# The whole stretch at once: the same interpolation as below, at its end.
			dense.append(a.lerp(b, 1.0))
			dense_t.append(lerpf(times[i - 1], times[i], 1.0))
			continue
		for k in range(1, steps + 1):
			var f := float(k) / float(steps)
			dense.append(a.lerp(b, f))
			dense_t.append(lerpf(times[i - 1], times[i], f))
	points = dense
	times = dense_t
	count = points.size()
	var dists := PackedFloat64Array()
	dists.resize(count)
	dists[0] = 0.0
	for i in range(1, count):
		dists[i] = dists[i - 1] + points[i].distance_to(points[i - 1])
	var total: float = dists[count - 1]
	if total < 2.0:
		mi.visible = false
		return
	mi.visible = true
	var shade := 0.45 + 0.55 * daylight
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	# The mesh keeps the last normal and colour set for the vertices that follow, so the one
	# normal is set once and each colour once for its pair of vertices.
	im.surface_set_normal(Vector3.UP)
	for j in count:
		var p := points[j]
		var ahead := points[maxi(j - 1, 0)]
		var behind := points[mini(j + 1, count - 1)]
		var dir := (behind - ahead)
		dir.y = 0.0
		dir = dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
		var side := Vector3(-dir.z, 0.0, dir.x)
		var d := dists[j]
		var hw := beam * 0.6 + d * spread
		var fade := pow(1.0 - d / total, 1.3) * clampf(1.0 - (sim_now - times[j]) / life, 0.0, 1.0)
		# Two bow waves need two channels of wash. Carry their offset and
		# half-width in beams, keeping the one shared material and strip.
		im.surface_set_color(Color(wash.x, wash.y, shade, fade * churn * 0.92))
		im.surface_set_uv(Vector2(0.0, d))
		im.surface_set_uv2(Vector2(-hw, beam))
		im.surface_add_vertex(Vector3(p.x - side.x * hw, 0.0, p.z - side.z * hw))
		im.surface_set_uv(Vector2(1.0, d))
		im.surface_set_uv2(Vector2(hw, beam))
		im.surface_add_vertex(Vector3(p.x + side.x * hw, 0.0, p.z + side.z * hw))
	im.surface_end()


# --- Emitters ------------------------------------------------------------------------------

static func _burns(e: Dictionary) -> bool:
	if e["kind"] != "weapon" or e.get("torpedo", false) or e.get("gun", false):
		return false
	var r: ThreatReport = e.get("report")
	return r == null or (r.source == "visual" and r.active())



## Fire and black smoke aboard, a missile's exhaust, an aircraft's engine glow and the downwash
## under a hovering helicopter.
func _apply_emitters(rec: Dictionary, e: Dictionary, at: Vector3, heading: float) -> void:
	var unit: Unit = e.get("unit")
	var kind: String = e["kind"]
	var length: float = e["length_m"]
	var fwd := WorldPresentation.heading_vector(heading)
	var speed_mps := 0.0
	if unit != null:
		speed_mps = unit.speed_kn * 0.5144
	else:
		speed_mps = float(e.get("speed_kn", 0.0)) * 0.5144
	var velocity := fwd * speed_mps
	var eye := camera.global_position if camera != null else Vector3.ZERO
	var burning: bool = unit != null and unit.fire > 0.0 and (kind == "own" or kind == "visual") and e["domain"] != "air"
	if burning:
		if rec["fire"] == null:
			rec["fire"] = effects.acquire_fire()
		effects.drive_fire(rec["fire"], at + Vector3(0.0, rec["height_m"] * 0.18, 0.0) - fwd * length * 0.1, velocity, unit.fire, length)
	elif rec["fire"] != null and rec["dying_since"] < 0.0:
		effects.release_fire(rec["fire"])
		rec["fire"] = null
	# Smoke and flame are drawn for what is seen to burn: our own rounds, and one a lookout has in sight.
	if _burns(e):
		if rec["plume"] == null:
			rec["plume"] = effects.acquire_plume()
		var nozzle := at - fwd * length * 0.5
		effects.drive_plume(rec["plume"], nozzle, velocity, eye.distance_to(nozzle))
	elif rec["plume"] != null:
		effects.release_plume(rec["plume"])
		rec["plume"] = null
	if rec.has("pose"):
		var root: Node3D = rec["root"]
		var outlets: PackedVector3Array = root.get_meta("jet_outlets", PackedVector3Array())
		var pipe := root.transform
		if root.has_meta("exhaust_pivot"):
			pipe *= (root.get_meta("exhaust_pivot") as Node3D).transform
		for i in outlets.size():
			var field := "glow" if i == 0 else "second_glow"
			if rec.get(field) == null:
				rec[field] = effects.acquire_glow()
			var tail := pipe * outlets[i]
			var glow: MeshInstance3D = rec[field]
			var aft := -pipe.basis.x.normalized().dot(tail.direction_to(eye))
			glow.visible = aft > 0.0
			if glow.visible:
				var size := length * 0.047 * lerpf(1.25, 0.52, daylight) * smoothstep(0.0, 0.65, aft)
				effects.drive_glow(glow, tail, size, eye.distance_to(tail))
	elif rec["glow"] != null:
		_release_jet_lights(rec)
	var disc: MeshInstance3D = rec["disc"]
	if unit != null and unit.is_hovering():
		if disc == null:
			disc = MeshInstance3D.new()
			disc.mesh = _disc_mesh
			disc.material_override = _disc_material
			disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_entities.add_child(disc)
			rec["disc"] = disc
		var sea := Vector3(at.x, 0.0, at.z)
		disc.position = Vector3(sea.x, swell_at(sea) + 0.4, sea.z)
		var pulse := 1.0 + 0.08 * sin(weather_time * 5.0)
		disc.scale = Vector3.ONE * maxf(length * 1.6, 10.0) * pulse
		disc.visible = true
	elif disc != null:
		disc.visible = false


# --- Retirement ----------------------------------------------------------------------------

## An entry that has gone. A unit that died on screen sinks or falls first; everything else,
## including a track that dropped and a round that hit, goes at once, a round leaving its smoke.
func _retire(key: String) -> void:
	if key == dive.key:
		dive.leave(camera)
	var rec: Dictionary = _records[key]
	_clear_subject(rec)
	var e: Dictionary = rec["entry"]
	var unit: Unit = e.get("unit")
	if unit != null and not unit.alive and not unit.departed and e["kind"] in ["own", "visual"]:
		if rec["dying_since"] < 0.0:
			rec["dying_since"] = anim
		if _animate_dying(rec, e, unit):
			return
	_release(key)


## An aircraft that has been lost, from where it was hit to the sea (or the ground) under the end of
## its fall. It runs on effect time, so a pause holds it with the smoke it is trailing.
func _begin_fall(key: String, at: Vector3, heading: float) -> void:
	if _falls.has(key):
		return
	var duration := _fall_duration(at.z)
	var end := Vector2(at.x, at.y) + Geo.heading_to_vector(heading) * FALL_CARRY_M * duration / WorldPresentation.FALL_DURATION_S / WorldPresentation.NM_TO_M
	_falls[key] = {"at": at, "end": end, "heading": heading, "duration": duration, "born": _fall_now, "ground": minf(ground_at(WorldPresentation.to_world(end, origin_nm, 0.0)), at.z)}


## Seconds an aircraft takes to come down: a dead weight's fall from low, and no longer than the eye
## will wait for from high up.
static func _fall_duration(height_m: float) -> float:
	return clampf(sqrt(maxf(height_m, 0.0) / 4.9), 1.0, WorldPresentation.FALL_DURATION_S)


func _fall_progress(fall: Dictionary) -> float:
	return clampf((_fall_now - float(fall["born"])) / float(fall["duration"]), 0.0, 1.0)


## A falling aircraft's place, in chart coordinates.
func _fall_place(fall: Dictionary) -> Vector3:
	var p := _fall_progress(fall)
	var at: Vector3 = fall["at"]
	var nm := Vector2(at.x, at.y).lerp(fall["end"], p)
	return Vector3(nm.x, nm.y, at.z - (at.z - float(fall["ground"])) * p * p)


## Moves what the effects are attached to: aircraft on fire that fly on, and those falling. A fall
## that has reached the bottom ends here, in a splash or on the ground.
func _carry_riders() -> void:
	for key: String in _falls.keys():
		var fall: Dictionary = _falls[key]
		var p := _fall_progress(fall)
		var place := _fall_place(fall)
		if p >= 1.0:
			_falls.erase(key)
			effects.riders.erase(key)
			if float(fall["ground"]) > 0.0:
				effects.burst("hit", fall["end"], place.z + 3.0, 0.7, WorldEffects.LAND)
			else:
				effects.burst("splash", fall["end"], 0.0, 1.5)
			continue
		var sink := 2.0 * p * (float((fall["at"] as Vector3).z) - float(fall["ground"])) / float(fall["duration"])
		effects.riders[key] = {"at": place, "velocity": WorldPresentation.heading_vector(fall["heading"]) * FALL_CARRY_M / WorldPresentation.FALL_DURATION_S + Vector3.DOWN * sink}
	for key: String in effects.riders.keys():
		if _falls.has(key):
			continue
		var rec: Dictionary = _records.get(key, {})
		if rec.is_empty() or rec.get("root") == null or effects.now() >= float(effects.riders[key].get("until", INF)):
			effects.riders.erase(key)
			continue
		var e: Dictionary = rec["entry"]
		effects.riders[key]["at"] = WorldCamera.to_chart((rec["root"] as Node3D).position, origin_nm)
		effects.riders[key]["velocity"] = WorldPresentation.heading_vector(float(e["heading_deg"])) * _speed_kn(e) * 0.5144


## Returns true while the animation still runs. A ship settles by the stern, lists and goes down
## with its fire still burning; an aircraft tumbles into the sea.
func _animate_dying(rec: Dictionary, e: Dictionary, unit: Unit) -> bool:
	var root: Node3D = rec["root"]
	var aircraft: bool = e["domain"] == "air"
	var p := (anim - float(rec["dying_since"])) / WorldPresentation.SINK_DURATION_S
	var nm: Vector2 = rec.get("nm", e["position"])
	if aircraft:
		var key: String = rec["key"]
		if not rec.has("falling"):
			rec["falling"] = true
			_begin_fall(key, Vector3(nm.x, nm.y, float(rec.get("drawn_m", e["height_m"]))), float(e["heading_deg"]))
		if not _falls.has(key):
			return false
		p = _fall_progress(_falls[key])
	elif p >= 1.0:
		var sea := WorldPresentation.to_world(nm, origin_nm, 0.0)
		effects.burst("splash", nm, 0.0, 2.2)
		effects.burst("miss", nm + Geo.heading_to_vector(float(e["heading_deg"])) * 0.02, swell_at(sea), 1.4)
		return false
	var base := WorldPresentation.to_world(nm, origin_nm, float(e["height_m"]))
	var heading: float = e["heading_deg"] if e["has_heading"] else 0.0
	var yaw := WorldPresentation.heading_to_yaw(heading)
	var sign := 1.0 if unit.id % 2 == 0 else -1.0
	root.visible = true
	if aircraft:
		root.position = WorldCamera.to_world(_fall_place(_falls[rec["key"]]), origin_nm)
		root.rotation = Vector3(sign * p * TAU * 1.5, yaw, deg_to_rad(-25.0) * p)
	else:
		var ease := p * p * (3.0 - 2.0 * p)
		var height: float = rec["height_m"]
		var lift := surface_lift(rec["model_id"], rec["bounds"].size.y, root.scale.x) - height * 0.85 * p * p
		root.position = base + Vector3(0.0, lift + swell_at(base), 0.0)
		root.rotation = Vector3(sign * deg_to_rad(38.0) * ease, yaw, deg_to_rad(-11.0) * ease)
		if rec["fire"] == null:
			rec["fire"] = effects.acquire_fire()
		effects.drive_fire(rec["fire"], root.position + Vector3(0.0, height * 0.15 * (1.0 - p), 0.0), Vector3.ZERO, maxf(0.95 - p, 0.1), float(e["length_m"]))
	if rec["ring"] != null:
		(rec["ring"] as MeshInstance3D).visible = false
	if rec["wake"] != null:
		(rec["wake"] as MeshInstance3D).visible = false
	if rec["bow"] != null:
		(rec["bow"] as MeshInstance3D).visible = false
	if rec["lamps_on"]:
		_apply_lamps(rec, e)
	_release_jet_lights(rec)
	return true


func _release(key: String) -> void:
	var rec: Dictionary = _records[key]
	_release_model(rec)
	for field in ["ring", "disc", "bow"]:
		var node: Node3D = rec[field]
		if node != null:
			node.queue_free()
	_release_strip(rec["wake"])
	if rec["fire"] != null:
		effects.release_fire(rec["fire"])
	if rec["plume"] != null:
		effects.release_plume(rec["plume"])
	effects.trail_release(key)
	_records.erase(key)
	_trails.erase(key)
	_ground.erase(key)


func _release_jet_lights(rec: Dictionary) -> void:
	if rec["glow"] != null:
		effects.release_glow(rec["glow"])
		rec["glow"] = null
	if rec.get("second_glow") != null:
		effects.release_glow(rec["second_glow"])
		rec.erase("second_glow")


## Hands a record's model back to the pool, untinted.
func _release_model(rec: Dictionary) -> void:
	if rec["key"] == dive.key:
		dive.leave(camera)
	var node: Node3D = rec.get("root")
	if node == null:
		return
	if rec["tint"] != "":
		_set_tint(rec, "")
	_clear_subject(rec)
	for lamp: MeshInstance3D in node.get_meta("lamps", []):
		lamp.visible = false
	rec.erase("pose")
	_release_jet_lights(rec)
	HullMarks.clear_hull(node)
	_models.release(rec["model_id"], node)
	rec["root"] = null


# --- Queries -------------------------------------------------------------------------------

## Where to put a label for each shown entity: {key, world, label, sublabel, color, kind, distance_m}.
func anchors() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key in _records:
		if dive.key != "" and key != dive.key:
			continue
		var rec: Dictionary = _records[key]
		if rec["dying_since"] >= 0.0 or rec.get("root") == null:
			continue
		var e: Dictionary = rec["entry"]
		if String(e["label"]).is_empty():
			continue
		var root: Node3D = rec["root"]
		out.append({"key": key, "world": rec["anchor"], "label": e["label"], "sublabel": e["sublabel"], "color": e["color"], "kind": e["kind"], "distance_m": root.position.length()})
	return out


## True while the view holds something for this key, alive or going down.
func has_record(key: String) -> bool:
	return _records.has(key)


## True while the entity with this key is going down: sinking, or falling into the sea.
func is_dying(key: String) -> bool:
	var rec: Dictionary = _records.get(key, {})
	return not rec.is_empty() and float(rec["dying_since"]) >= 0.0


## The world frame of an entity for the camera: position (a little above its middle), model
## length, height, heading, domain and speed. {} when it is not on the view.
func focus_frame(key: String, fit_model := false) -> Dictionary:
	var rec: Dictionary = _records.get(key, {})
	if rec.is_empty() or rec.get("root") == null:
		return {}
	var e: Dictionary = rec["entry"]
	var root: Node3D = rec["root"]
	var height: float = rec["height_m"]
	var frame := {"position": root.position + Vector3(0.0, height * (0.08 if key == dive.key else 0.22), 0.0), "length": float(e["length_m"]), "height": height, "heading": float(e["heading_deg"]) if e["has_heading"] else 0.0, "domain": e["domain"], "speed_mps": _speed_kn(e) * 0.5144}
	if fit_model and e["domain"] in ["surface", "land"]:
		# Use the displayed model, including its roll and pitch. A length
		# alone misses tall masts in shallow panes, especially from astern.
		if not root.has_meta("view_corners"):
			var box: AABB = rec.bounds
			var plinth := root.get_node_or_null("Plinth") as MeshInstance3D
			if plinth != null:
				box = box.merge(plinth.transform * plinth.get_aabb())
			var corners: Array[Vector3] = []
			for i in 8:
				corners.append(box.get_endpoint(i))
			root.set_meta("view_corners", corners)
		frame["position"] = root.position
		frame["attitude"] = root.basis
		frame["model_corners"] = root.get_meta("view_corners")
	if e["kind"] == "own" and e["domain"] in ["air", "subsurface"]:
		frame["live"] = e.get("unit") != null
		frame["detail"] = e["sublabel"]
		if frame["live"] and key == dive.key:
			frame["position"] = root.position
			frame["hull_outline"] = LightPoints.DIVE_HULLS.get(rec.model_id, [])
			frame["attitude"] = root.basis
			var angle := root.rotation.z
			if absf(angle) > 0.024:
				frame["detail"] += "  ·  Descending" if angle < 0.0 else "  ·  Ascending"
	if e["domain"] == "air":
		var bounds: AABB = rec["bounds"]
		frame["length"] = maxf(float(e["length_m"]), bounds.size.z * root.scale.x)
		if frame.get("live", false) and LightPoints.AIRFRAMES.has(rec.model_id):
			frame["position"] = root.position
			frame["airframe"] = LightPoints.AIRFRAMES[rec.model_id]
			if rec.has("pickup"):
				frame["pickup"] = rec.pickup
			frame["attitude"] = root.basis
	# A camera on a tiny airframe at deck level otherwise places its eye inside the host's hull.
	# Use only our aircraft's own already-rendered home/recovery ship; plotted contacts never
	# acquire this extra context and no hostile home or location is consulted.
	if e["kind"] == "own" and e["domain"] == "air":
		var aircraft: Unit = e.get("unit")
		var host := AircraftPose.nearby_base(aircraft) if aircraft != null else null
		if host != null and host.alive and not host.departed and host.faction == aircraft.faction:
			var deck: Dictionary = _records.get("u:%d" % host.id, {})
			var shown: Dictionary = deck.get("entry", {})
			if deck.get("root") != null and shown.get("unit") == host and shown.get("kind") == "own" and shown.get("domain") == "surface":
				frame["own_deck"] = {"position": (deck["root"] as Node3D).position, "length": float(deck["entry"]["length_m"]), "height": float(deck["height_m"])}
	return frame


## Follow Flight uses one specific visible airframe, even when another
## aircraft is next to launch. Until we draw it, keep the ordinary host view.
func follow_frame(key: String, flight: Unit, subject: Dictionary) -> Dictionary:
	if flight == null or not flight.alive or flight.departed or subject.is_empty():
		return subject
	var rec: Dictionary = _records.get(key, {})
	var entry: Dictionary = rec.get("entry", {})
	if entry.get("kind") != "own":
		return subject
	if flight.in_flight() and entry.get("unit") == flight and subject.has("airframe"):
		if subject.has("own_deck"):
			var base := AircraftPose.nearby_base(flight)
			# Keep the orbit steady as a hover turns in place over a pad.
			if not flight.spec.can_hover:
				var nose: Vector3 = subject.attitude.x
				subject["heading"] = rad_to_deg(atan2(nose.x, -nose.z))
			_flight_sightline(subject, _records["u:%d" % base.id])
		subject["follow_flight"] = true
		return subject
	if flight.flight_state != Unit.FlightState.LAUNCHING or not _flight_deck.visible or not _flight_deck.parked.has(flight):
		return subject
	var base := _flight_deck.ship
	if base == null or flight.home != base or entry.get("unit") != base or base.faction != flight.faction or not base.alive or base.departed:
		return subject
	var node: Node3D = _flight_deck.parked[flight].node
	if not node.visible or not LightPoints.AIRFRAMES.has(flight.spec.id):
		return subject
	var pose := _flight_deck.transform * node.transform
	var frame := {
		"position": pose.origin, "attitude": pose.basis, "domain": "air",
		"length": flight.spec.length_m, "heading": rad_to_deg(atan2(pose.basis.x.x, -pose.basis.x.z)),
		"live": true, "follow_flight": true, "airframe": LightPoints.AIRFRAMES[flight.spec.id],
		"detail": "%s  ·  Launching" % flight.callsign,
	}
	if entry.get("domain") == "surface":
		frame["own_deck"] = {"position": (rec.root as Node3D).position, "length": float(entry.length_m), "height": float(rec.height_m)}
		_flight_sightline(frame, rec)
	return frame


## Raise a Follow Flight eye only on the obstructed side of a visible
## friendly ship. The required slope falls as the flight climbs or moves
## away. A continuous slope avoids camera jumps as a mast passes the lens.
static func _flight_sightline(frame: Dictionary, deck: Dictionary) -> void:
	var hull: Node3D = deck.root
	var length := float(deck.entry.length_m)
	var toward: Vector3 = hull.position - frame.position
	var span := Vector3(toward.x, 0, toward.z)
	var near := 1.0 - smoothstep(length * 0.48, length * 0.95, span.length())
	var top: Vector3 = hull.transform * Vector3(0.0, deck.bounds.end.y, 0.0)
	var rise := maxf(0.0, top.y - float(frame.position.y))
	if near == 0.0 or rise == 0.0:
		return
	if LightPoints.FLIGHT_DECKS.has(deck.model_id):
		# A flat-top's island is to starboard of its operating lane.
		var side := hull.basis.z.normalized()
		var gap := maxf(8.0, length * 0.045 + toward.dot(side))
		frame["deck_slope"] = side * (near * rise / gap)
	elif LightPoints.HELIPADS.has(deck.model_id):
		# For the end pad on an escort it is the inboard arc instead.
		frame["deck_slope"] = span.normalized() * (near * rise / maxf(8.0, span.length() * 0.5))


## Pick from the drawn models, including unlabelled hulls that can obscure a held contact.
## A direct hit wins over the small cursor allowance; overlapping hits resolve front to back.
func pick_entry(screen: Vector2, display_scale := Vector2.ONE, aboard := "") -> Dictionary:
	if camera == null or not camera.get_viewport().get_visible_rect().has_point(screen):
		return {}
	var eye := camera.project_ray_origin(screen)
	var direction := camera.project_ray_normal(screen)
	var best: Dictionary = {}
	var best_gap := INF
	var best_depth := INF
	var best_point := Vector3.ZERO
	for rec: Dictionary in _records.values():
		if dive.key != "" and rec["key"] != dive.key:
			continue
		var root: Node3D = rec.get("root")
		if root == null or not root.is_visible_in_tree():
			continue
		var bounds: AABB = rec["bounds"]
		var xf := root.global_transform
		var inverse := xf.affine_inverse()
		var hit = bounds.intersects_ray(inverse * eye, inverse.basis * direction)
		if rec["key"] == aboard:
			# The eye is inside the ship's box. Only an actual piece of
			# the ship should obscure another model across the water.
			var hull_hit := _aboard_hit(rec, inverse, eye, direction)
			if hull_hit.is_empty():
				continue
			hit = hull_hit.position
		var point := xf * (Vector3(hit) if hit != null else bounds.get_center())
		if not camera.is_position_in_frustum(point):
			continue
		var gap := 0.0
		if hit == null:
			var kind: String = rec["entry"]["kind"]
			if kind not in ["own", "visual", "plotted"]:
				continue
			gap = ((camera.unproject_position(point) - screen) * display_scale).length()
			if gap > (30.0 if kind == "own" else 10.0):
				continue
		var depth := eye.distance_squared_to(point)
		if gap < best_gap or (is_equal_approx(gap, best_gap) and depth < best_depth):
			best = rec
			best_gap = gap
			best_depth = depth
			best_point = point
	if best.is_empty() or float(best["dying_since"]) >= 0 or (dive.key == "" and _land_hides_pick(eye, best_point)):
		return {}
	return best["entry"]


## Build one local hull on the first pick from a ship. The authored hull
## is rigid. Its transform can change without rebuilding the triangles.
static func _aboard_hit(rec: Dictionary, inverse: Transform3D, eye: Vector3, direction: Vector3) -> Dictionary:
	if not rec.has("pick_hull"):
		var faces := PackedVector3Array()
		for part: MeshInstance3D in rec["meshes"]:
			if part.mesh != null and part.is_visible_in_tree():
				faces.append_array((inverse * part.global_transform) * part.mesh.get_faces())
		var hull := TriangleMesh.new()
		if faces.is_empty() or not hull.create_from_faces(faces):
			return {}
		rec["pick_hull"] = hull
	var hull: TriangleMesh = rec["pick_hull"]
	return hull.intersect_ray(inverse * eye, (inverse.basis * direction).normalized())


## Sample the same presentation height field that the pane draws. The sea remains transparent
## to the schematic submerged contacts the pane deliberately renders through it.
func _land_hides_pick(eye: Vector3, point: Vector3) -> bool:
	if land == null:
		return false
	var steps := maxi(2, ceili(eye.distance_to(point) / 100.0))
	for i in range(1, steps):
		var p := eye.lerp(point, float(i) / steps)
		var ground := ground_at(p)
		if ground > 0.0 and ground > p.y:
			return true
	return false


# --- Effects and reset ---------------------------------------------------------------------

## The key effects ride on for a struck aircraft: its own, or, for one known only from the plot, a
## key apart from its marker's, which stays on the plot while what fell off it goes down.
static func fall_key(struck: Dictionary) -> String:
	return ("fall:" if struck["kind"] == "plotted" else "") + String(struck["key"])


## True for an entry that is flying, as opposed to afloat, ashore or on a deck.
static func aloft(struck: Dictionary) -> bool:
	return struck.get("domain", "") == "air" and float(struck.get("height_m", 0.0)) > 1.0


## Draws an aircraft that was lost before the view ever showed it, so that a camera sent to the
## place finds it falling. The next `update` finds it missing from the entries and takes it from here.
func stage_loss(struck: Dictionary) -> void:
	var key: String = struck["key"]
	if _records.has(key) or not struck["kind"] in ["own", "visual"]:
		return
	_flagged[key] = "recovery"  # it is not an aircraft just off a deck
	_apply_entry(struck, _focus_key)


## The frame of what an event happened to, for a camera to hold on: a falling aircraft, else the
## entity with this key.
func shot_frame(key: String) -> Dictionary:
	if not _falls.has(key):
		return focus_frame(key)
	var at := WorldCamera.to_world(_fall_place(_falls[key]), origin_nm)
	return {"position": at, "length": 18.0, "height": 5.0, "heading": float(_falls[key]["heading"]), "domain": "air", "speed_mps": 0.0}


## A simulation event at a chart position. `height_m` places an airburst; below zero means the
## surface, or wherever `struck`, the entry of what it happened to, is drawn. Returns the height it
## was drawn at.
func add_effect(pos_nm: Vector2, kind: String, _own: bool, height_m := -1.0, struck: Dictionary = {}) -> float:
	var h := height_m
	if h < 0.0 and aloft(struck):
		return _hit_aloft(pos_nm, kind, struck)
	if h < 0.0 and struck.get("domain", "") == "land" and kind in ["hit", "destroyed", "miss"]:
		h = _ground_under(struck["key"], pos_nm) + (9.0 if kind != "miss" else 0.0)
		effects.burst(kind, pos_nm, h, 1.0, WorldEffects.LAND)
		return h
	if h < 0.0:
		match kind:
			"intercept":
				h = 250.0
			"decoy":
				h = 60.0
			"launch":
				h = 14.0
			"hit", "destroyed":
				h = 9.0
			_:
				h = 0.0
	if h < 1.0:
		h += swell_at(WorldPresentation.to_world(pos_nm, origin_nm, 0.0))
	var scale := 1.0
	if kind == "intercept" and height_m > WorldCamera.HIGH_INTERCEPT_M:
		scale = 2.5
	effects.burst(kind, pos_nm, h, scale)
	return h


## A hit on, a miss of or the loss of something flying: at the height it is drawn at, and going on
## with it from there. One that is lost falls, whether or not the view has its model.
func _hit_aloft(pos_nm: Vector2, kind: String, struck: Dictionary) -> float:
	var rec: Dictionary = _records.get(struck["key"], {})
	var h := float(struck["height_m"])
	if struck["kind"] != "plotted" and rec.get("root") != null:
		h = (rec["root"] as Node3D).position.y
	if not kind in ["hit", "destroyed"]:
		effects.burst(kind, pos_nm, h, 1.0, WorldEffects.AIR)
		return h
	var at := Vector3(pos_nm.x, pos_nm.y, h)
	var rider := String(struck["key"])
	var scale := clampf(float(struck["length_m"]) / 24.0, 0.5, 1.2)
	if kind == "destroyed":
		rider = fall_key(struck)
		_begin_fall(rider, at, float(struck["heading_deg"]))
	if not effects.riders.has(rider):
		effects.riders[rider] = {"at": at, "velocity": Vector3.ZERO, "until": effects.now() + BURN_S}
	if kind == "destroyed":
		effects.burn(rider, WorldPresentation.FALL_DURATION_S + 1.0, scale * 1.4, maxf(WorldEffects.BLAZE_TRAIL_M, h / 130.0))
	elif struck["kind"] != "plotted":
		# A plotted marker goes from fix to fix; smoke behind it would be drawn in jumps.
		effects.burn(rider, BURN_S, scale)
	effects.burst(kind, pos_nm, h, scale, WorldEffects.AIR, rider)
	return h


func reset() -> void:
	_falls.clear()
	_fall_now = effects.now()
	_flight_deck.clear()
	rescue.clear()
	if _polar != null:
		_polar.hide()
	weather_time = 0.0
	prop_phase = 0.0
	_dome_phase = 0.0
	_prop_seeded = false
	for key in _records.keys():
		_release(key)
	effects.reset()
	_trails.clear()
	_ground.clear()
	_events.clear()
	_launch_clock.clear()
	_flagged.clear()
	_warm = false
	_settling = false
	if land != null:
		land.reset()

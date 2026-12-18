shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx, ambient_light_disabled;

// The fleet's finishes in the world view. The models carry flat colours named for what each surface
// is (naval_paint, deck_non_skid, antifouling, rubber, airframe ...); WorldMaterials hands each one
// to this shader with a `finish` that says how it should age and catch the light:
//
//  - painted steel shows its plating seams and the rust and grime that run down from scuppers
//    and fittings, more on some navies' hulls than others;
//  - decks are mottled non-skid, glazing is dark glass that mirrors the sky, airframes have panel
//    lines and a lighter underside, a submarine's rubber tiles show their grid close to;
//  - wherever a hull meets the sea (the swell is the ocean's own, from world_swell.gdshaderinc) it
//    is wet and dark above the water and edged with foam, and at speed the bow throws spray.
//
// The sun is the renderer's own light, so shadows fall as usual. The ambient is not: the
// environment's flat lavender ambient washed every face to the same pale grey, so it is turned off
// here and replaced by a hemisphere, the sky above and the dark sea below, with the sky mirrored in
// the glossy surfaces at a grazing angle. Every detail is sized in metres and fades out before it
// can alias, so a frigate filling the view and a carrier on the horizon both read cleanly.

#include "res://scripts/ui/world_swell.gdshaderinc"
#include "res://scripts/ui/world_dive_light.gdshaderinc"

const int PAINT = 0;
const int DECK = 1;
const int BOTTOM = 2;
const int GLASS = 3;
const int AIRFRAME = 4;
const int ANECHOIC = 5;
const int METAL = 6;
const int MARKING = 7;
const int FITTING = 8;
const int ORDNANCE = 9;
const int GROUND = 10;
const int CANOPY = 11;
const int FIELD_LIGHT = 12;
const int PAVEMENT = 13;
const int APRON = 14;
const float SUN_RESPONSE = 0.78;
const float SKY_AZIMUTH_CONTRAST = 0.42;

uniform vec3 albedo : source_color = vec3(0.5);
uniform float roughness : hint_range(0.0, 1.0) = 0.6;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform int finish = 0;
uniform float weathering : hint_range(0.0, 1.0) = 0.4;

global uniform vec4 world_sky_color;      // ambient from above
global uniform vec4 world_sea_color;      // ambient from below: the sea's dark bounce
global uniform vec4 world_horizon_color;  // what a grazing reflection sees
global uniform float world_daylight;
global uniform float world_ambient;       // the hemisphere's strength for the time of day
global uniform vec4 world_sun_dir;        // xyz toward the sun (or the moon at night), w how far it is up

// 1 for a hull in the water (waterline, wetness, bow spray), 0 for anything aloft or ashore.
// Material uniforms, not instance uniforms: WorldMaterials keeps one variant per band of speed
// (see WAY_BANDS), because each instance with instance uniforms takes sixteen slots of a buffer
// that WebGL holds to 4096, and a carrier group's meshes, lights and bow waves would exhaust it.
uniform float at_sea = 0.0;
uniform bool submarine_finish = false;
// Metres per second through the water, for the bow's spray.
uniform float hull_speed = 0.0;

// Local occlusion in a sheet of horizontal slices. It travels with the
// ship at every heading, even in the small pane without sun shadows.
uniform sampler2D contact_field : hint_default_black, filter_linear, repeat_disable;
uniform bool shade_model = false;

varying vec3 v_local;   // model space in metres: +X to the bow, +Y up, +Z to starboard
varying vec3 v_world;
varying vec3 v_body_normal;
varying float v_half_length;

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	v_local = VERTEX * s;
	v_body_normal = NORMAL;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_half_length = 5.0 * s;  // every model is normalised to ten units along its longest axis
}

// An anti-aliased line every `spacing` metres along `coord`, `width` metres wide, gone before it
// is too fine for the pixel.
float seam(float coord, float spacing, float width) {
	float d = abs(fract(coord / spacing + 0.5) - 0.5) * spacing;
	float fw = max(fwidth(coord), 1e-4);
	float line = 1.0 - smoothstep(width, width + fw * 1.5, d);
	return line * (1.0 - smoothstep(spacing * 0.06, spacing * 0.2, fw));
}

float contact_shade(vec3 point, vec3 outward) {
	vec2 layout_size = vec2(8.0, 12.0);
	vec2 slice = vec2(textureSize(contact_field, 0)) / layout_size;
	float scale = (slice.x - 10.0) * 0.1;
	vec3 p = point * scale + outward * 1.65;
	float plane = clamp(p.y + 47.5, 0.0, 94.999);
	vec2 pixel = clamp(0.5 + p.xz / slice, vec2(0.5) / slice, 1.0 - vec2(0.5) / slice);
	vec2 planes = floor(plane) + vec2(0.0, 1.0);
	vec2 column = mod(planes, layout_size.x);
	vec2 row = floor(planes / layout_size.x);
	float low = texture(contact_field, (pixel + vec2(column.x, row.x)) / layout_size).r;
	float high = texture(contact_field, (pixel + vec2(column.y, row.y)) / layout_size).r;
	float occlusion = mix(low, high, fract(plane));
	return clamp((occlusion - 0.20) * 1.22, 0.0, 1.0);
}

void fragment() {
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 base = albedo;
	float rough = roughness;
	float metal = metallic;
	float vertical = 1.0 - smoothstep(0.35, 0.75, abs(nw.y));
	float side = v_local.x + v_local.z;

	if (finish == PAINT || finish == BOTTOM) {
		// Strakes and butts of the shell plating.
		float plates = max(seam(v_local.y, 2.4, 0.035), seam(v_local.x, 7.2, 0.035)) * vertical;
		base *= 1.0 - 0.058 * plates;
		// Grime and rust running down from scuppers and fittings.
		float run = world_noise(vec2(side * 1.6, v_local.y * 0.085));
		float run2 = world_noise(vec2((v_local.x - v_local.z) * 0.55 + 11.0, v_local.y * 0.03));
		float streak = smoothstep(0.58, 0.95, run) * (0.45 + 0.55 * run2) * vertical;
		base *= 1.0 - 0.24 * streak * weathering;
		base = mix(base, vec3(0.19, 0.085, 0.04), smoothstep(0.86, 1.0, run) * run2 * vertical * weathering * 0.5);
		// Patchy repainting on the horizontal faces.
		float touch_up = world_noise(v_local.xz * 0.16 + 3.0);
		base *= 1.0 + (touch_up - 0.5) * 0.12 * (1.0 - vertical);
	} else if (finish == DECK) {
		float mottle = world_noise(v_local.xz * 0.3) * 0.6 + world_noise(v_local.xz * 1.9 + 7.0) * 0.4;
		base *= 0.84 + 0.3 * mottle;
		// Tyre and exhaust wear down the middle of a flight deck long enough to land jets on.
		float lane = 1.0 - smoothstep(0.0, v_half_length * 0.09, abs(v_local.z));
		base *= 1.0 - 0.18 * lane * world_noise(vec2(v_local.x * 0.08, v_local.z * 0.6)) * smoothstep(80.0, 120.0, v_half_length);
	} else if (finish == AIRFRAME) {
		// The paint and removable panels follow the aircraft through a bank.
		float upper = smoothstep(-0.55, 0.48, normalize(v_body_normal).y);
		float across = mix(v_local.y, abs(v_local.z), smoothstep(0.15, 0.8, abs(v_body_normal.y)));
		vec2 panel = vec2(v_local.x + across * 0.28, across) / vec2(1.42, 0.93);
		float lines = max(seam(panel.x, 1.0, 0.012), seam(panel.y, 1.0, 0.014));
		float resolved = 1.0 - smoothstep(0.12, 0.55, max(fwidth(panel.x), fwidth(panel.y)));
		float repaint = (world_hash(floor(panel + 0.5)) - 0.5) * resolved;
		base *= mix(1.22, 0.93, upper) * (1.0 + 0.04 * repaint - 0.05 * lines * resolved);
		base *= 1.0 - 0.13 * (1.0 - smoothstep(-0.48, -0.25, v_local.x / max(v_half_length * 2.0, 1.0))) * world_noise(v_local.xz * 1.4);
		rough = clamp(rough + 0.10 * repaint, 0.0, 1.0);
	} else if (finish == ANECHOIC && submarine_finish) {
		// Stagger the transverse joints. Running the second coordinate around the hull
		// keeps the courses continuous as the camera travels from the flank to the crown.
		float around = atan(v_local.y, v_local.z + 0.0001) * max(0.8, v_half_length * 0.082);
		float course = floor(around / 0.64 + 0.5);
		vec2 tile = vec2(v_local.x / 0.94 + mod(course, 2.0) * 0.5, around / 0.64);
		float joints = max(seam(tile.x, 1.0, 0.024), seam(tile.y, 1.0, 0.022));
		float resolved = 1.0 - smoothstep(0.16, 0.6, max(fwidth(v_local.x / 0.94), fwidth(tile.y)));
		float tile_value = (world_hash(floor(tile + 0.5)) - 0.5) * resolved;
		base *= 1.0 + tile_value * 0.19 - joints * 0.17;
		rough = clamp(rough + 0.12 * tile_value + 0.08 * joints, 0.0, 1.0);
	} else if (finish == MARKING) {
		// Sample along the painted face. A deck projection on a vertical hospital hull
		// stretched each fleck into a full-height stripe, especially on white paint.
		vec2 paint_uv = vec2(side, mix(v_local.z, v_local.y, vertical)) * 1.5;
		float footprint = max(fwidth(paint_uv.x), fwidth(paint_uv.y));
		float grain = (world_noise(paint_uv) - 0.5) * (1.0 - smoothstep(0.25, 0.85, footprint));
		base *= 0.98 + 0.06 * grain;
	} else if (finish == PAVEMENT) {
		// Coarse patches of resurfacing and faint parallel tyre wear fade
		// together when the camera pulls back to show the whole field.
		vec2 strip = v_local.xz;
		float resurfaced = world_noise(strip * vec2(0.004, 0.067));
		float wear = world_noise(strip * vec2(0.012, 0.19));
		float visible = 1.0 - smoothstep(1.0, 5.0, fwidth(strip.y));
		base *= 0.82 + resurfaced * 0.31 + (wear - 0.5) * visible * 0.24;
		// Strands of rubber collect in small ribbons along the strip.
		float ribbon = world_noise(strip * vec2(0.004, 1.75));
		float rubber = (1.0 - smoothstep(2.0, 10.5, abs(strip.y - 132.0)));
		rubber *= smoothstep(130.0, 660.0, abs(strip.x)) * (1.0 - smoothstep(880.0, 1110.0, abs(strip.x)));
		base *= 1.0 - 0.36 * rubber * smoothstep(0.24, 0.76, ribbon) * visible;
	} else if (finish == APRON) {
		// Concrete panels. Scale and filter in metres to keep the detail
		// still as the floating origin moves past a tethered aircraft.
		vec2 p = v_local.xz;
		float fw = length(fwidth(p));
		float joint = max(seam(p.x, 7.0, 0.027), seam(p.y, 7.0, 0.027));
		float slab = world_hash(floor(p / 7.0 + 0.5)) - 0.5;
		float aggregate = (world_noise(p * 1.7) - 0.5) * (1.0 - smoothstep(0.16, 0.75, fw));
		float stain = world_noise(p * vec2(0.16, 0.048));
		base *= 0.91 + 0.15 * stain - 0.25 * joint + 0.105 * aggregate;
		base *= 1.0 + 0.105 * slab * (1.0 - smoothstep(0.8, 4.5, fw));
		rough = clamp(rough - 0.16 * stain + 0.075 * joint, 0.0, 1.0);
	} else if (finish == GROUND) {
		// Ground and the verge under it use the same texture scale, even on
		// the long, narrow meshes that support runways. Filter distant grain.
		vec2 soil = v_world.xz + world_origin_offset;
		float broad = world_noise(soil * 0.007);
		float grain = 1.0 - smoothstep(0.5, 8.0, length(fwidth(soil)));
		base *= 0.78 + 0.32 * broad + grain * (world_noise(soil * 0.24) - 0.5) * 0.24;
	}

	// Where the hull meets the sea: wet and dark above it, foam lapping along it, spray at the bow.
	bool underwater = submarine_finish && CAMERA_POSITION_WORLD.y < -0.4;
	if (at_sea > 0.5 && !underwater) {
		float h = v_world.y - world_sea_height(v_world, CAMERA_POSITION_WORLD);
		float fore = smoothstep(0.55, 0.98, v_local.x / max(v_half_length, 1.0));
		float speed = clamp(hull_speed / 14.0, 0.0, 1.0);
		float spray_h = 0.5 + fore * speed * (1.2 + 0.03 * v_half_length);
		float wet = 1.0 - smoothstep(0.0, 1.0 + spray_h, h);
		base *= mix(1.0, 0.6, wet);
		rough = mix(rough, 0.2, wet * 0.85);
		float lap = world_noise(vec2(v_local.x * 0.7 - world_swell_time * (0.8 + 2.0 * speed), world_swell_time * 0.35 + v_local.z * 0.7));
		float top = 0.18 + 0.4 * lap + spray_h * 0.55;
		float foam = smoothstep(-0.3, 0.0, h) * (1.0 - smoothstep(top * 0.55, top, h));
		foam *= 0.5 + 0.5 * world_noise(vec2(v_local.x * 2.3 + world_swell_time * 1.5, v_local.y * 5.0 - world_swell_time * 2.0));
		base = mix(base, vec3(0.8, 0.84, 0.88), clamp(foam, 0.0, 1.0) * 0.9);
		rough = mix(rough, 0.95, foam);
	}

	// The sun is the renderer's; a haze-grey deck in full sun burned out to white under it at the
	// strength the sea and the land were tuned for, so the finishes take a little less of it.
	// Sunlit steel keeps a grey midtone distinct from white lettering.
	// Ease off the direct term only. Shaded plates retain their sky fill.
	float paint_sun = finish == PAINT && at_sea > 0.5 ? 0.79 : 1.0;
	ALBEDO = base * SUN_RESPONSE * paint_sun;
	ROUGHNESS = rough;
	METALLIC = metal;

	// The hemisphere: the sky above, the sea below, a vertical face half of each.
	vec3 hemi = mix(world_sea_color.rgb, world_sky_color.rgb, clamp(nw.y * 0.5 + 0.5, 0.0, 1.0));
	// The sky is not one colour all the way round: it is brightest about the sun and darkest
	// opposite it. A hemisphere that only knows up from down lit every bulkhead on the shadowed
	// side alike, and a ship seen against the light went flat. Faces turned toward the sun's
	// quarter take more of the sky and faces turned away take less, so the shadowed side keeps
	// its shape. Overhead and underneath are left as they were.
	vec2 face = nw.xz;
	vec2 sunward = world_sun_dir.xz;
	float turned = dot(face, sunward) / max(length(sunward), 1e-4);
	hemi *= 1.0 + SKY_AZIMUTH_CONTRAST * turned * world_sun_dir.w;
	vec3 lit = base * hemi * world_ambient * (1.0 - 0.85 * metal);
	// Preserve the curve of a hull in shadow. At dusk the sky still fills
	// the deck, and a little cool bounce reaches the side away from the moon.
	float fill = 1.0 - smoothstep(0.38, 0.98, world_daylight);
	float sky_fill = clamp(0.74 + 0.39 * nw.y, 0.3, 1.0);
	// Keep the waterline legible against the wake before moonrise too.
	// This is diffuse sky fill only on a hull above the surface.
	float night = underwater ? 0.0 : at_sea * (1.0 - smoothstep(0.08, 0.44, world_daylight));
	vec3 bounce = mix(vec3(0.14, 0.18, 0.245), vec3(0.265, 0.318, 0.405), night);
	lit += base * bounce * fill * sky_fill * (1.0 - 0.7 * metal);
	// The sky mirrored at a grazing angle, by what a reflection off this face would see.
	vec3 r = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz);
	vec3 seen = mix(world_sea_color.rgb * 0.6, world_horizon_color.rgb, smoothstep(-0.12, 0.04, r.y));
	seen = mix(seen, world_sky_color.rgb, smoothstep(0.1, 0.7, r.y));
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = 0.04 + 0.96 * pow(1.0 - ndv, 5.0);
	float gloss = (1.0 - rough) * (1.0 - rough);
	vec3 tint = mix(vec3(1.0), base, metal);
	float strength = mix(fresnel, 0.6 + 0.4 * fresnel, metal) * gloss;
	if (finish == GLASS) {
		// A forward-facing window still picks up some horizon light at normal incidence.
		strength = mix(0.105, 0.82, pow(1.0 - ndv, 3.5));
		tint = vec3(0.78, 0.94, 1.0);
	} else if (finish == CANOPY) {
		// A curved dielectric presents a dark view into the cockpit head-on. Off-axis
		// it picks up the bright cloud deck, a thin horizon, then the blue sky overhead.
		float grazing = pow(1.0 - ndv, 2.3);
		float bright_band = exp(-abs(r.y - 0.11) * 6.0);
		float skyward = smoothstep(-0.08, 0.48, r.y);
		vec3 overhead = mix(world_horizon_color.rgb, world_sky_color.rgb, skyward);
		seen = mix(world_sea_color.rgb * 0.28, overhead, smoothstep(-0.075, 0.12, r.y));
		seen *= 0.78 + 0.52 * bright_band;
		strength = mix(0.22, 0.39, skyward) + 0.48 * grazing;
		vec3 coating = base / max(max(base.r, base.g), max(base.b, 0.001));
		tint = mix(mix(vec3(1.0), coating, 0.57), vec3(0.82, 0.94, 1.0), grazing);
	}
	EMISSION = lit + seen * tint * strength * world_ambient * 1.25;
	// Thin sky reflection where the surface turns away from the eye. Deck
	// paint and windows keep a little colour after the direct sun is gone.
	float rim = pow(1.0 - ndv, 3.0) * (0.27 + 0.73 * sky_fill);
	EMISSION += vec3(0.055, 0.084, 0.113) * rim * (0.64 + 0.36 * fill);
	if (finish == APRON) {
		float spill = 1.0 - smoothstep(0.0, 159.0, abs(v_local.z + 187.0));
		EMISSION += base * vec3(0.54, 0.39, 0.20) * fill * spill * spill;
	}
	if (finish == FIELD_LIGHT) {
		// The fixtures are part of the model and share a material by colour.
		// Give their small silhouettes a luminous core as the sun goes down.
		EMISSION += base * (1.4 - 1.24 * smoothstep(0.35, 0.91, world_daylight));
	}
	if (finish == GLASS && at_sea > 0.5) {
		// A few warm cabin windows among cool reflections. Work in model
		// space so the same windows stay lit while the ship turns and rolls.
		vec2 cabin = floor(vec2(side, v_local.y) / vec2(3.8, 2.7));
		float dusk = 1.0 - smoothstep(0.32, 0.69, world_daylight);
		float room = smoothstep(0.38, 0.82, world_hash(cabin));
		vec3 inside = mix(vec3(0.038, 0.091, 0.128), vec3(0.69, 0.48, 0.25), room);
		EMISSION += inside * dusk * smoothstep(0.0, 0.25, ndv);
	}
	if (underwater) {
		vec3 sun = dive_sun(world_sun_dir.xyz);
		float depth = max(-v_world.y, 0.0);
		float direct = exp(-depth * 0.027) * world_daylight;
		float upper = smoothstep(-0.25, 0.95, nw.y);
		float incidence = max(dot(nw, sun), 0.0);
		float rim = pow(1.0 - ndv, 3.3);
		vec2 point = v_world.xz + world_origin_offset + depth * sun.xz / sun.y;
		float clock = mod(world_swell_time, 4096.0);
		float bands = world_noise(point * 0.116 + clock * vec2(0.041, -0.035));
		float caustic = dive_caustics(point, clock) * direct * (0.32 + 0.68 * bands);
		// Soft sky fill on the rubber, a narrow highlight around the crown
		// and a faint blue edge from light scattered back under the keel.
		vec3 fill_water = mix(vec3(0.16, 0.30, 0.46), vec3(0.69, 0.97, 1.08), upper);
		float sheen = exp(-abs(r.y - 0.62) * 6.5) * upper;
		ALBEDO = base * vec3(0.18, 0.36, 0.49);
		EMISSION = base * fill_water * (0.74 + 0.59 * incidence + 0.44 * direct * bands);
		EMISSION += vec3(0.16, 0.39, 0.44) * (0.42 * sheen + 0.16 * upper + caustic * incidence);
		EMISSION += vec3(0.26, 0.66, 0.79) * rim * (0.39 + upper * 0.57 + incidence * 0.38);
		// More water between viewer and stern softens distant fittings.
		float haze = 1.0 - exp(-0.0026 * length(VERTEX));
		EMISSION = mix(EMISSION, vec3(0.025, 0.177, 0.26), haze);
		EMISSION *= mix(0.60, 1.0, world_daylight);
	}
	if (shade_model) {
		float shade = contact_shade(v_local * (5.0 / v_half_length), normalize(v_body_normal));
		ALBEDO *= 1.0 - 0.38 * shade;
		EMISSION *= 1.0 - 0.69 * shade;
	}
}

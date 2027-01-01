shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, unshaded, fog_disabled;

#include "res://scripts/ui/world_swell.gdshaderinc"
#include "res://scripts/ui/world_horizon.gdshaderinc"

// The sea under the world view: deep and dark, glinting where the sun catches it and paling to
// the sky's lavender at a grazing angle, as the late-1990s fleet-command games painted it, with
// the waves a modern renderer can afford. Two long swell trains move the surface itself (the
// same trains WorldPresentation.swell_height evaluates, so hulls and wakes ride the same water);
// five short wind-wave trains and three octaves of noise give it its normals, faded out with
// distance before they alias. Lighting is done here by hand so the palette holds exactly, and so
// is the weather: the environment's fog is kept off so a clear day stays dark to the horizon, and
// the sea closes into the fog colour by its own `fog_density`, which WorldScene raises only when
// the visibility drops below a clear day's. Nothing here needs a texture beyond the coast mask, a
// compute pass or anything the GL Compatibility renderer and the browser lack.

uniform vec3 deep_color : source_color = vec3(0.021, 0.085, 0.148);
uniform vec3 body_color : source_color = vec3(0.094, 0.321, 0.391);   // a wave face toward the light
uniform vec3 sky_top : source_color = vec3(0.408, 0.361, 0.855);
uniform vec3 sky_horizon : source_color = vec3(0.616, 0.600, 0.800);
uniform vec3 foam_color : source_color = vec3(0.86, 0.89, 0.93);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.86);
uniform float sun_strength : hint_range(0.0, 1.0) = 1.0; // 0 at night
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
uniform vec3 moon_color : source_color = vec3(0.84, 0.90, 1.0);
uniform float moon_strength = 0.0;
uniform float daylight : hint_range(0.0, 1.0) = 1.0;
uniform float reflect_strength = 0.61;
uniform vec3 dawn_light : source_color = vec3(0.0);
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.28;
uniform vec3 far_color : source_color = vec3(0.105, 0.172, 0.227);
uniform float haze_m = 30000.0;                                       // distance over which it gets there
uniform float fog_density = 0.0;                                      // per metre; 0 in clear weather
uniform vec3 fog_color : source_color = vec3(0.576, 0.561, 0.745);   // the environment's fog colour
uniform float sea_state : hint_range(0.0, 6.0) = 2.0;    // Detection.sea_state
// The ship in close-up, for her shadow and her reflection: xz of her middle and her heading, then her
// half length, half beam, height and the share of that height her upperworks make a solid block of.
uniform vec4 hull_place = vec4(0.0, 0.0, 1.0, 0.0);
uniform vec4 hull_size = vec4(0.0);
uniform sampler2D coast_mask : filter_linear, repeat_disable;
uniform vec3 coast_window = vec3(0.0, 0.0, -1.0);        // x, z of the mask's centre, half size (m); < 0: none

varying vec3 v_world;
varying float v_dist;

// A wind facet is the sum of three compact bumps on an equilateral grid.
// Take the slope analytically. Square value noise has a zero slope along
// every cell boundary, which prints a checkerboard into the reflected sky.
vec3 surface_bump(vec2 cell, vec2 offset) {
	float seed = world_hash(cell);
	vec2 axis = vec2(seed, fract(seed * 4096.0)) - 0.5;
	axis *= inversesqrt(max(0.00001, dot(axis, axis)));
	float r = max(0.5 - dot(offset, offset), 0.0);
	float projection = dot(axis, offset);
	float r3 = r * r * r;
	return vec3(r * projection, axis * r - 8.0 * projection * offset) * r3;
}

vec3 sea_surface(vec2 p) {
	// Shear the lattice, then choose the nearer of the two diagonal
	// neighbours. The bump and its slope both vanish at the far edge.
	const float skew = 0.36602540;
	const float unskew = 0.21132487;
	vec2 origin = floor(p + (p.x + p.y) * skew);
	vec2 d = p - origin + (origin.x + origin.y) * unskew;
	vec2 next = d.x > d.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
	vec3 v = surface_bump(origin, d);
	v += surface_bump(origin + next, d - next + unskew);
	v += surface_bump(origin + vec2(1.0), d - 1.0 + 2.0 * unskew);
	// Map height to 0..1 and keep an independent slope scale for shading.
	return vec3(0.5 + 39.0 * v.x, 19.0 * v.yz);
}

vec2 swell_grad(vec2 p, float t) {
	float k1 = 6.2831853 / max(world_swell_a.y, 1.0);
	float k2 = 6.2831853 / max(world_swell_a.w, 1.0);
	float w1 = sqrt(9.81 * k1);
	float w2 = sqrt(9.81 * k2);
	return world_swell_a.x * k1 * cos(dot(p, world_swell_dir.xy) * k1 - w1 * t) * world_swell_dir.xy + world_swell_a.z * k2 * cos(dot(p, world_swell_dir.zw) * k2 - w2 * t + 1.7) * world_swell_dir.zw;
}

// One wind-wave train: its slope (d height / d x, d height / d z), faded once the wave is too
// short for the pixel footprint.
vec2 wave(vec2 p, float t, vec2 dir, float len, float amp, float footprint, inout float crest) {
	// Gone by the time a pixel spans half a wavelength: held any longer, a train seen at a low angle
	// beats against the pixel rows and lays bands across the middle distance.
	float fade = 1.0 - smoothstep(len * 0.12, len * 0.5, footprint);
	if (fade == 0.0) {
		return vec2(0.0);
	}
	float k = 6.2831853 / len;
	float w = sqrt(9.81 * k);
	float ph = dot(p, dir) * k - w * t;
	crest += amp * sin(ph) * fade / len;
	return amp * k * cos(ph) * dir * fade;
}

// How much of a ray from the water, in the ship's own plan (x ahead, y abeam) and climbing `rise` a
// unit of its length, is stopped by a block standing on the water.
float block(vec2 at, vec2 ray, float rise, vec2 half_size, float height) {
	vec2 safe = mix(vec2(-1.0), vec2(1.0), step(0.0, ray)) * max(abs(ray), vec2(1e-4));
	vec2 a = (-half_size - at) / safe;
	vec2 b = (half_size - at) / safe;
	float enter = max(max(min(a.x, b.x), min(a.y, b.y)), 0.0);
	float leave = min(max(a.x, b.x), max(a.y, b.y));
	float through = smoothstep(0.0, half_size.y * 0.7, leave - enter);
	return through * (1.0 - smoothstep(height * 0.65, height * 1.15, rise * enter));
}

// Her hull, full in the middle and aft and fine toward the bow, and her upperworks amidships.
float ship_stops(vec2 at, vec3 ray) {
	vec2 ahead = hull_place.zw;
	vec2 plan = vec2(dot(ray.xz, ahead), dot(ray.xz, vec2(-ahead.y, ahead.x)));
	float deck = hull_size.z * 0.24;
	float hull = block(at + vec2(hull_size.x * 0.2, 0.0), plan, ray.y, hull_size.xy * vec2(0.77, 0.88), deck);
	hull = max(hull, block(at, plan, ray.y, hull_size.xy * vec2(0.95, 0.36), deck));
	float upper = block(at, plan, ray.y, hull_size.xy * vec2(0.42, 0.62), hull_size.z * hull_size.w);
	return max(hull, upper);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float lift = world_sea_height(w, CAMERA_POSITION_WORLD);
	VERTEX.y += lift;
	v_world = vec3(w.x, w.y + lift, w.z);
	v_dist = distance(w.xz, CAMERA_POSITION_WORLD.xz);
}

void fragment() {
	float t = world_swell_time;
	vec2 p = v_world.xz + world_origin_offset;
	vec3 to_eye = CAMERA_POSITION_WORLD - v_world;
	float dist = length(to_eye);
	vec3 view_dir = to_eye / max(dist, 1e-4);
	// How many metres one pixel covers here, roughly: what the waves may resolve.
	float footprint = max(max(length(dFdx(v_world.xz)), length(dFdy(v_world.xz))), 0.02);
	float s = clamp(sea_state, 0.0, 6.0);
	float amp = 0.024 + 0.060 * s;
	vec2 wind = world_swell_dir.xy;
	vec2 side = vec2(-wind.y, wind.x);
	// Patches of rough water and streaks of wind deflect the smaller crests.
	// Their phase must vary too. From an aircraft a field of uninterrupted
	// sine waves reads as long stationary bars.
	vec2 along = vec2(dot(p, wind), dot(p, side));
	vec3 broad = sea_surface(p * 0.0018 - wind * t * 0.003);
	vec3 gust = sea_surface(along * vec2(0.009, 0.004) - vec2(t * 0.009, 0.0) + broad.yz * 0.4);
	float broad_patch = broad.x;
	float slick = broad.x * 0.58 + gust.x * 0.42;
	vec2 chop_pos = p + wind * (broad.x - 0.5) * 73.0 + side * (gust.x - 0.5) * 30.0;
	amp *= mix(0.30, 1.21, slick);
	float crest = 0.0;
	vec2 g = vec2(0.0);
	float swell_fade = 1.0 - smoothstep(1500.0, 5000.0, v_dist);
	float swell_detail = 1.0 - smoothstep(6.0, 26.0, footprint);
	if (swell_fade > 0.0 && swell_detail > 0.0) {
		g = swell_grad(p, t) * swell_fade * swell_detail;
	}
	g += wave(chop_pos, t, normalize(wind + side * 0.2), 41.0, amp * 1.5, footprint, crest);
	g += wave(chop_pos, t * 1.03, normalize(wind + side * 0.9), 23.0, amp * 0.9, footprint, crest);
	g += wave(chop_pos, t * 0.97, normalize(wind - side * 0.75), 13.7, amp * 0.55, footprint, crest);
	g += wave(chop_pos, t * 1.05, normalize(wind + side * 2.1), 7.9, amp * 0.3, footprint, crest);
	g += wave(chop_pos, t * 0.93, normalize(wind - side * 1.6), 4.3, amp * 0.16, footprint, crest);
	// The long, broken faces run across the wind. Carry the finer ripples
	// over them, dropping each scale before a pixel spans half a facet.
	float far = smoothstep(2500.0, haze_m, v_dist);
	float ridge_fade = 1.0 - smoothstep(2.0, 14.0, footprint);
	float chop_fade = 1.0 - smoothstep(0.48, 2.85, footprint);
	float ripple_fade = 1.0 - smoothstep(0.07, 0.77, footprint);
	// Moonlight still uses the chop height after its slope has faded.
	// Ridge colour lasts slightly farther than the slope of a ridge.
	bool moon_glints = moon_strength > 0.0 && far < 1.0;
	vec3 ridges = vec3(0.0);
	vec3 chop = vec3(0.0);
	if (ridge_fade > 0.0 || moon_glints) {
		ridges = sea_surface(along * vec2(0.052, 0.025) - vec2(t * 0.166, 0.0) + gust.yz * 0.5);
		vec2 slope = (wind * ridges.y + side * ridges.z * 0.57);
		g += slope * (0.022 + 0.041 * s) * (1.0 - smoothstep(2.8, 13.0, footprint));
		if (chop_fade > 0.0 || moon_glints) {
			chop = sea_surface(p * 0.203 - wind * t * 0.32 + slope * 0.57);
			g += chop.yz * (0.031 + 0.034 * s) * chop_fade;
		}
		if (ripple_fade > 0.0) {
			vec2 ripples = sea_surface(along * vec2(0.71, 0.31) - vec2(t * 0.77, 0.0) + chop.yz * 0.27).yz;
			g += (wind * ripples.x + side * ripples.y * 0.50) * (0.037 + 0.024 * s) * ripple_fade;
		}
	}
	// A grazing pixel averages many facets. Keep the broad colour of the wind patches as the
	// individual wave faces merge, especially in the small observer pane.
	float facet_detail = 1.0 - 0.71 * smoothstep(2.0, 17.0, footprint);
	// A rougher wind patch raises short, lacy crests on the lit side of the swell.
	float windward = clamp(dot(g, wind) * -1.4 + 0.50, 0.0, 1.0);
	float rough = clamp(0.61 + 0.63 * slick + 0.23 * windward, 0.0, 1.42);
	g *= rough;
	g *= facet_detail;
	crest *= facet_detail;
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
	// Far away the surface smooths into one dark sheet up to a crisp horizon.
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), far * 0.75));
	float ndv = clamp(dot(n, view_dir), 0.0, 1.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - ndv, 5.0);
	vec3 r = reflect(-view_dir, n);
	// A steep facet can reflect a neighbouring trough. Folding that ray up into
	// the sky puts a bright outline on the shaded side of each ripple.
	float sky_visibility = smoothstep(-0.18, 0.19, r.y);
	r.y = max(r.y, 0.0);
	// The ship in close-up stands between this water and part of the sky, and perhaps the sun.
	float mirrored = 0.0;
	float shaded = 0.0;
	if (hull_size.x > 0.0) {
		vec2 off = v_world.xz - hull_place.xy;
		vec2 at = vec2(dot(off, hull_place.zw), dot(off, vec2(-hull_place.w, hull_place.z)));
		if (max(abs(at.x), abs(at.y)) < hull_size.x + hull_size.z * 9.0) {
			mirrored = ship_stops(at, normalize(vec3(r.x, r.y + 0.05, r.z)));
			shaded = ship_stops(at, normalize(sun_dir)) * smoothstep(0.01, 0.06, sun_dir.y) * sun_strength;
		}
	}
	float overcast = smoothstep(0.2, 0.95, cloud_cover);
	// The faces that can be seen from low down lean toward the eye and mirror the sky well above the
	// horizon. It only tells at sunrise and sunset, when the two are different colours.
	float resolved = 1.0 - smoothstep(1.5, 20.0, footprint);
	float lean = 0.34 * dawn_light.r * (1.0 - 0.6 * resolved);
	vec3 sky = mix(sky_horizon, sky_top, smoothstep(0.0, 0.48, r.y + lean) * (1.0 - 0.7 * overcast));
	vec3 sd = normalize(sun_dir);
	// Low sun reflected in the rough faces and the strip of distant horizon.
	float amber = 0.12 + 0.22 * pow(max(dot(r, sd), 0.0), 3.0);
	sky += dawn_light * amber * exp(-r.y * 12.0);
	float lit = clamp(dot(n, sd) * 0.5 + 0.5, 0.0, 1.0);
	float peak = crest * 3.1 + (ridges.x - 0.5) * 0.30 * ridge_fade;
	float face = clamp(lit * 0.51 + 0.017 + peak + (slick - 0.5) * 0.53, 0.04, 1.0);
	vec3 water = mix(deep_color, body_color, face) * (0.27 + 0.73 * daylight);
	// Light passing through the crest colours its face before it breaks. A
	// backlit sea picks up this diffuse green on steep faces, even between glints.
	float backlight = max(dot(-view_dir.xz, sd.xz), 0.0);
	float crest_light = smoothstep(0.08, 0.34, peak) * backlight * (1.0 - far);
	water += body_color * vec3(0.08, 0.30, 0.19) * crest_light * sun_strength;
	// Seen from the air, bright lanes of water separate the shadows of
	// cloud banks. Reuse the wind field and attenuate fine wave contrast.
	float air_view = smoothstep(150.0, 1050.0, CAMERA_POSITION_WORLD.y);
	float penumbra = 0.0;
	if (air_view > 0.0) {
		vec2 bank = p * 0.00039 - wind * t * 0.002;
		float cover = sea_surface(bank + 0.10 * broad.yz).x * 0.72 + broad_patch * 0.28;
		penumbra = smoothstep(0.27, 0.76, cover);
	}
	water = mix(water, mix(deep_color, body_color, 0.30 + 0.39 * slick) * (0.27 + 0.73 * daylight), air_view * 0.5);
	water *= 1.0 - air_view * penumbra * 0.58 * cloud_cover;
	// Shadow on the sea is soft: most of its colour is light scattered back from below.
	water *= 1.0 - 0.42 * shaded;
	sky = mix(sky, vec3(0.11, 0.13, 0.15) * (0.25 + 0.75 * daylight), mirrored);
	vec3 reflection = mix(water * 0.83, sky * (0.36 + 0.46 * daylight), sky_visibility);
	vec3 col = mix(water, reflection, clamp(fresnel * reflect_strength * (1.0 - far * 0.55) + 0.20 * mirrored, 0.0, 1.0));
	col = mix(col, far_color, far);
	// Sunlight: a broad sheen on the sun's side and hard glints where a facet catches it.
	float rs = clamp(dot(r, sd), 0.0, 1.0);
	float sheen = pow(rs, 24.0) * 0.12 + pow(rs, 180.0) * 0.35;
	// The specular lobe broadens as fine waves fall below pixel size. Otherwise
	// flat, distant normals create a second sun just under the horizon.
	float glint = pow(rs, mix(110.0, 950.0, resolved)) * mix(0.08, 1.55, resolved) * (1.0 - far);
	float sparkle = smoothstep(0.67, 0.94, chop.x) * pow(rs, 50.0) * 0.65 * chop_fade;
	float clear_of_ship = (1.0 - mirrored) * (1.0 - shaded);
	col += sun_color * (sheen * (0.4 + 0.6 * resolved) + glint + sparkle) * sun_strength * sky_visibility * clear_of_ship;
	// A low sun lays a path of light all the way to the horizon. Out there a pixel holds thousands of
	// facets, so what counts is the share of them tilted to throw the sun this way: the slope each
	// would need, against how steep the sea is.
	float low_sun = exp(-max(sd.y, 0.0) * 5.0);
	vec3 facet = normalize(view_dir + sd);
	float tilt2 = (1.0 - facet.y * facet.y) / max(facet.y * facet.y, 1e-3);
	float path = exp(-tilt2 / (0.010 + 0.007 * s)) * low_sun;
	path *= mix(0.16, 0.85, 1.0 - resolved) * (0.45 + 1.1 * slick);
	col += (sun_color + dawn_light * 0.35) * path * sun_strength * clear_of_ship;
	// A narrow silver path moves across the existing wave faces. The
	// glints soften as the small waves become too distant to resolve.
	if (moon_glints) {
		float lunar = clamp(dot(r, moon_dir), 0.0, 1.0);
		float mist = pow(lunar, 65.0) * 0.048;
		float silver = pow(lunar, mix(220.0, 1650.0, resolved));
		float flicker = mix(0.10, 0.79, resolved) * (0.46 + 0.84 * chop.x);
		col += moon_color * (mist + silver * flicker) * moon_strength * sky_visibility * (1.0 - far);
	}
	// Whitecaps on the steep crests, from sea state 2 up, broken into foam that the wind draws out
	// in streaks rather than round blotches, which is how they looked from a camera above a boat.
	// Air entrained on a steepening face is brightest just below the crest.
	// Use the same ridges and wave trains as the normals so the foam travels
	// with the waves. Subpixel streaks fade into their average.
	float breaker = length(g) + peak * 0.87 + (chop.x - 0.5) * chop_fade * 0.35 + (windward - 0.5) * 0.08;
	float cap = smoothstep(0.39 - 0.019 * s, 0.67 - 0.012 * s, breaker);
	float streaks = 0.45;
	if (chop_fade > 0.0) {
		float strips = world_noise(along * vec2(0.32, 0.86) - vec2(t * 0.54, 0.0) + ridges.yz * 0.64 + chop.yz);
		// Fine cat's paws break up the last smooth metre of a nearby facet.
		if (footprint < 0.46) {
			float capillary = (strips - 0.5) * (1.0 - smoothstep(0.05, 0.46, footprint));
			col *= 1.0 + capillary * (0.11 + 0.053 * s) * rough;
		}
		streaks = mix(0.45, smoothstep(0.31, 0.73, 0.60 * strips + 0.40 * chop.x), chop_fade);
	}
	float combs = smoothstep(-0.12, 0.12, peak + (slick - 0.5) * 0.21);
	cap *= smoothstep(1.5, 4.4, s) * (1.0 - far) * (0.06 + 0.94 * streaks) * (0.22 + 0.78 * combs);
	col = mix(col, foam_color * (0.18 + 0.82 * daylight), cap * 0.78);
	// Surf where the sea meets the chart's coast.
	if (coast_window.z > 0.0 && far < 1.0) {
		vec2 cuv = (v_world.xz - coast_window.xy) / (2.0 * coast_window.z) + 0.5;
		if (cuv.x > 0.0 && cuv.y > 0.0 && cuv.x < 1.0 && cuv.y < 1.0) {
			float m = textureLod(coast_mask, cuv, 0.0).r;
			float shoal = smoothstep(0.0, 0.25, m);
			col = mix(col, col * 1.35 + vec3(0.02, 0.05, 0.05) * daylight, shoal * 0.5 * (1.0 - far));
			if (m > 0.03) {
				float surf = smoothstep(0.03, 0.4, m) * (0.55 + 0.45 * world_noise(p * 0.08 + vec2(t * 0.25, 0.0)));
				col = mix(col, foam_color * (0.3 + 0.7 * daylight), surf * 0.75 * (1.0 - far));
			}
		}
	}
	// Poor visibility: the sea fades into the murk with distance, as everything else on the view does.
	col = mix(col, fog_color, 1.0 - exp(-dist * fog_density));
	// Continue the same angular falloff as the sky below an aircraft, even
	// in rain. The sheen and foam have to fade with the rest of the surface.
	float aerial = world_horizon_weight(view_dir.y, air_view);
	// The glow lies close along the horizon at sunrise. Spread over dark water it only makes mud.
	aerial *= mix(1.0, aerial, 0.85 * dawn_light.r * (1.0 - air_view));
	ALBEDO = mix(col, world_skyline(-view_dir), aerial);
}

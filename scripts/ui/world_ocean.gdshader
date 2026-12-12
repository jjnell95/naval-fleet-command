shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, unshaded, fog_disabled;

#include "res://scripts/ui/world_swell.gdshaderinc"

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
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);          // toward the sun, world space
uniform float sun_strength : hint_range(0.0, 1.0) = 1.0; // 0 at night
uniform float daylight : hint_range(0.0, 1.0) = 1.0;
uniform float reflect_strength = 0.61;
uniform vec3 dawn_light : source_color = vec3(0.0);
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.28;
uniform vec3 far_color : source_color = vec3(0.105, 0.172, 0.227);
uniform float haze_m = 30000.0;                                       // distance over which it gets there
uniform float fog_density = 0.0;                                      // per metre; 0 in clear weather
uniform float horizon_haze : hint_range(0.0, 1.0) = 0.8;              // how far the last degrees pale toward the sky
uniform vec3 fog_color : source_color = vec3(0.576, 0.561, 0.745);   // the environment's fog colour
uniform float sea_state : hint_range(0.0, 6.0) = 2.0;    // Detection.sea_state
uniform sampler2D coast_mask : filter_linear, repeat_disable;
uniform vec3 coast_window = vec3(0.0, 0.0, -1.0);        // x, z of the mask's centre, half size (m); < 0: none

varying vec3 v_world;
varying float v_dist;

// Value noise and its analytic gradient: vec3(value, d/dx, d/dy). One lookup of four corners
// instead of four lookups, which matters at every pixel of the sea.
vec3 vnoise_d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 du = 6.0 * f * (1.0 - f);
	float a = world_hash(i);
	float b = world_hash(i + vec2(1.0, 0.0));
	float c = world_hash(i + vec2(0.0, 1.0));
	float d = world_hash(i + vec2(1.0, 1.0));
	float k1 = b - a;
	float k2 = c - a;
	float k3 = a - b - c + d;
	return vec3(a + k1 * u.x + k2 * u.y + k3 * u.x * u.y, du * vec2(k1 + k3 * u.y, k2 + k3 * u.x));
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
	float k = 6.2831853 / len;
	float w = sqrt(9.81 * k);
	float ph = dot(p, dir) * k - w * t;
	// Gone by the time a pixel spans half a wavelength: held any longer, a train seen at a low angle
	// beats against the pixel rows and lays bands across the middle distance.
	float fade = 1.0 - smoothstep(len * 0.12, len * 0.5, footprint);
	crest += amp * sin(ph) * fade / len;
	return amp * k * cos(ph) * dir * fade;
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
	float amp = 0.024 + 0.067 * s;
	vec2 wind = world_swell_dir.xy;
	vec2 side = vec2(-wind.y, wind.x);
	// Let the short trains bend through the same two wind patches that colour the water.
	// This breaks up parallel stripes without adding noise samples or moving the hull swell.
	float broad_patch = world_noise(p * 0.0024 - wind * t * 0.004);
	float local_patch = world_noise(p * 0.009 - side * t * 0.01);
	float slick = broad_patch * 0.65 + local_patch * 0.35;
	vec2 chop_pos = p + wind * (broad_patch - 0.5) * 70.0 + side * (local_patch - 0.5) * 36.0;
	amp *= mix(0.63, 1.44, slick);
	float crest = 0.0;
	vec2 g = swell_grad(p, world_swell_time) * (1.0 - smoothstep(1500.0, 5000.0, v_dist)) * (1.0 - smoothstep(6.0, 26.0, footprint));
	g += wave(chop_pos, t, normalize(wind + side * 0.2), 41.0, amp * 1.5, footprint, crest);
	g += wave(chop_pos, t * 1.03, normalize(wind + side * 0.9), 23.0, amp * 0.9, footprint, crest);
	g += wave(chop_pos, t * 0.97, normalize(wind - side * 0.75), 13.7, amp * 0.55, footprint, crest);
	g += wave(chop_pos, t * 1.05, normalize(wind + side * 2.1), 7.9, amp * 0.3, footprint, crest);
	g += wave(chop_pos, t * 0.93, normalize(wind - side * 1.6), 4.3, amp * 0.16, footprint, crest);
	// Three octaves of drifting noise break up the regularity: cat's paws and chop.
	float chop_fade = 1.0 - smoothstep(0.6, 4.0, footprint);
	vec3 ridges = vnoise_d(p * 0.075 - wind * t * 0.20);
	g += ridges.yz * (0.02 + 0.037 * s) * (1.0 - smoothstep(3.0, 18.0, footprint));
	vec3 chop = vnoise_d(p * 0.24 - wind * t * 0.35 + ridges.yz * 0.30);
	g += chop.yz * (0.042 + 0.049 * s) * chop_fade;
	g += vnoise_d(p * 0.9 - wind * t * 0.8 + 11.0).yz * 0.9 * (0.05 + 0.03 * s) * (1.0 - smoothstep(0.08, 0.7, footprint));
	// A grazing pixel averages many facets. Keep the broad colour of the wind patches as the
	// individual wave faces merge, especially in the small observer pane.
	float facet_detail = 1.0 - 0.69 * smoothstep(2.0, 17.0, footprint);
	g *= facet_detail;
	crest *= facet_detail;
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
	// Far away the surface smooths into one dark sheet up to a crisp horizon.
	float far = smoothstep(2500.0, haze_m, v_dist);
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), far * 0.75));
	float ndv = clamp(dot(n, view_dir), 0.0, 1.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - ndv, 5.0);
	vec3 r = reflect(-view_dir, n);
	// A steep facet can reflect a neighbouring trough. Folding that ray up into
	// the sky puts a bright outline on the shaded side of each ripple.
	float sky_visibility = smoothstep(-0.17, 0.045, r.y);
	r.y = max(r.y, 0.0);
	float overcast = smoothstep(0.2, 0.95, cloud_cover);
	vec3 sky = mix(sky_horizon, sky_top, smoothstep(0.0, 0.48, r.y) * (1.0 - 0.7 * overcast));
	vec3 sd = normalize(sun_dir);
	// Low sun reflected in the rough faces and the strip of distant horizon.
	float amber = 0.12 + 0.22 * pow(max(dot(r, sd), 0.0), 3.0);
	sky += dawn_light * amber * exp(-r.y * 12.0);
	float lit = clamp(dot(n, sd) * 0.5 + 0.5, 0.0, 1.0);
	float peak = crest * 7.0 + (ridges.x - 0.5) * 0.50;
	float face = clamp(lit * 0.62 - 0.10 + peak + (slick - 0.5) * 0.63, 0.0, 1.0);
	vec3 water = mix(deep_color, body_color, face) * (0.27 + 0.73 * daylight);
	// Light passing through the crest colours its face before it breaks. A
	// backlit sea picks up this diffuse green on steep faces, even between glints.
	float backlight = max(dot(-view_dir.xz, sd.xz), 0.0);
	float crest_light = smoothstep(0.08, 0.34, peak) * backlight * (1.0 - far);
	water += body_color * vec3(0.08, 0.30, 0.19) * crest_light * sun_strength;
	// Seen from the air, bright lanes of water separate the shadows of
	// cloud banks. Reuse the wind field and attenuate fine wave contrast.
	float air_view = smoothstep(150.0, 1050.0, CAMERA_POSITION_WORLD.y);
	float penumbra = smoothstep(0.38,0.82, 0.78 * broad_patch + 0.22 * local_patch);
	water = mix(water, mix(deep_color, body_color, 0.42 + 0.2 * slick) * (0.27 + 0.73 * daylight), air_view * 0.32);
	water *= 1.0 - air_view * penumbra * 0.42 * cloud_cover;
	vec3 reflection = mix(water * 0.67, sky * (0.42 + 0.47 * daylight), sky_visibility);
	vec3 col = mix(water, reflection, clamp(fresnel * reflect_strength * (1.0 - far * 0.55), 0.0, 1.0));
	col = mix(col, far_color, far);
	// Aerial perspective. At a grazing angle the sea is a mirror of the sky just above the horizon,
	// and miles of air lie in between: the last few degrees pale toward the horizon's own colour, so
	// the sea meets the sky in a soft line and not a cut-out edge. It goes by the angle of the sight
	// line, not by distance, because from a masthead the last thirty miles are a few pixels deep.
	// The near and middle sea keep their dark.
	float aerial = pow(1.0 - clamp(view_dir.y, 0.0, 1.0), mix(24.0, 16.0, air_view));
	col = mix(col, (sky_horizon + dawn_light * amber) * 0.92, aerial * mix(horizon_haze, 1.0, air_view));
	// Sunlight: a broad sheen on the sun's side and hard glints where a facet catches it.
	float rs = clamp(dot(r, sd), 0.0, 1.0);
	float sheen = pow(rs, 24.0) * 0.12 + pow(rs, 180.0) * 0.35;
	// The specular lobe broadens as fine waves fall below pixel size. Otherwise
	// flat, distant normals create a second sun just under the horizon.
	float resolved = 1.0 - smoothstep(1.5, 20.0, footprint);
	float glint = pow(rs, mix(110.0, 950.0, resolved)) * mix(0.08, 1.55, resolved) * (1.0 - far);
	float sparkle = smoothstep(0.67, 0.94, chop.x) * pow(rs, 50.0) * 0.65 * chop_fade;
	col += sun_color * (sheen * (0.4 + 0.6 * resolved) + glint + sparkle) * sun_strength * sky_visibility;
	// Whitecaps on the steep crests, from sea state 2 up, broken into foam that the wind draws out
	// in streaks rather than round blotches, which is how they looked from a camera above a boat.
	// Air entrained on a steepening face is brightest just below the crest.
	// Use the same ridges and wave trains as the normals so the foam travels
	// with the waves. Subpixel streaks fade into their average.
	float breaker = length(g) + peak * 1.1 + (chop.x - 0.5) * chop_fade * 0.27;
	float cap = smoothstep(0.59 - 0.052 * s, 0.90 - 0.052 * s, breaker);
	vec2 along = vec2(dot(p, wind), dot(p, side));
	float strips = world_noise(along * vec2(0.06, 0.5) - vec2(t * 0.4, 0.0));
	float streaks = mix(0.58, smoothstep(0.25, 0.75, 0.66 * strips + 0.34 * chop.x), chop_fade);
	cap *= smoothstep(1.4, 3.9, s) * (1.0 - far) * (0.35 + 0.65 * streaks);
	col = mix(col, foam_color * (0.18 + 0.82 * daylight), cap * 0.78);
	// Surf where the sea meets the chart's coast.
	if (coast_window.z > 0.0) {
		vec2 cuv = (v_world.xz - coast_window.xy) / (2.0 * coast_window.z) + 0.5;
		if (cuv.x > 0.0 && cuv.y > 0.0 && cuv.x < 1.0 && cuv.y < 1.0) {
			float m = textureLod(coast_mask, cuv, 0.0).r;
			float surf = smoothstep(0.03, 0.4, m) * (0.55 + 0.45 * world_noise(p * 0.08 + vec2(t * 0.25, 0.0)));
			float shoal = smoothstep(0.0, 0.25, m);
			col = mix(col, col * 1.35 + vec3(0.02, 0.05, 0.05) * daylight, shoal * 0.5 * (1.0 - far));
			col = mix(col, foam_color * (0.3 + 0.7 * daylight), surf * 0.75 * (1.0 - far));
		}
	}
	// Poor visibility: the sea fades into the murk with distance, as everything else on the view does.
	col = mix(col, fog_color, 1.0 - exp(-dist * fog_density));
	ALBEDO = col;
}

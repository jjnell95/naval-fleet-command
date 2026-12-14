shader_type sky;
render_mode use_debanding, disable_fog;

#include "res://scripts/ui/world_horizon.gdshaderinc"

// The world view's sky, in the manner of the 1990s fleet-command games: violet-blue overhead
// fading to pale lavender at the horizon, a thin band of haze on the horizon itself and a soft
// sun. The gradient does most of its work in the first twenty degrees above the horizon, which is
// all a camera tethered low over a ship ever sees. WorldScene sets the colours by time of day.

uniform vec3 top_color : source_color = vec3(0.408, 0.361, 0.855);      // #685CDA
uniform vec3 horizon_color : source_color = vec3(0.616, 0.600, 0.800);  // #9D99CC
uniform vec3 zenith_color : source_color = vec3(0.30, 0.26, 0.74);
uniform vec3 haze_color : source_color = vec3(0.70, 0.68, 0.84);
uniform vec3 below_color : source_color = vec3(0.12, 0.13, 0.19);
uniform float gradient_top = 0.2;    // sin(elevation) where the top colour is reached
uniform float haze_strength = 0.3;
uniform vec3 sun_color : source_color = vec3(1.0, 0.96, 0.88);
uniform vec3 fog_color : source_color = vec3(0.6, 0.68, 0.74);
uniform vec3 rim_water : source_color = vec3(0.12, 0.13, 0.19);
uniform float sky_murk = 0.0;
uniform float sun_size_deg = 0.48;
uniform vec3 dawn_light : source_color = vec3(0.0);
uniform float sun_glow = 0.28;
uniform float sun_visible = 1.0;
uniform float stars = 0.0;
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.28;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec2 cloud_wind = vec2(0.002, 0.0);
uniform float weather_time = 0.0;
uniform vec3 cloud_light : source_color = vec3(0.9, 0.92, 0.95);
uniform vec3 cloud_shadow : source_color = vec3(0.4, 0.45, 0.54);

float hash31(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

// Value and horizontal gradient, so the sun lights the actual bank shape.
vec3 cloud_sample(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 df = 6.0 * f * (1.0 - f);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash31(vec3(cell, 0.0));
	float b = hash31(vec3(cell + vec2(1.0, 0.0), 0.0));
	float c = hash31(vec3(cell + vec2(0.0, 1.0), 0.0));
	float e = hash31(vec3(cell + vec2(1.0), 0.0));
	return vec3(mix(mix(a, b, f.x), mix(c, e, f.x), f.y),
		df * vec2(mix(b - a, e - c, f.y), mix(c - a, e - b, f.x)));
}

vec3 cloud_field(vec2 p) {
	mat2 turn = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	vec3 broad = cloud_sample(p);
	p = turn * p * 2.07 + vec2(19.0, 7.0);
	vec3 middle = cloud_sample(p);
	p = turn * p * 2.13 + vec2(43.0, 13.0);
	vec3 small = cloud_sample(p);
	p = turn * p * 2.04 + vec2(12.0, 38.0);
	float billow = cloud_sample(p).x;
	float wisp = cloud_sample(turn * p * 2.1).x;
	// Small folds light the outer billows without turning the thick bases to noise.
	float density = broad.x * 0.46 + middle.x * 0.245 + small.x * 0.15 + billow * 0.095 + wisp * 0.05;
	vec2 folds = transpose(turn) * (middle.yz * 0.48 + transpose(turn) * small.yz * 0.29);
	return vec3(density, broad.yz * 0.46 + folds);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float y = d.y;
	vec3 skyline = world_skyline(d);
	float high_angle = max(y, 0.0);
	float g = smoothstep(0.0, gradient_top, high_angle);
	g = mix(g, 1.0 - exp(-high_angle * 7.5), 0.50);
	vec3 col = mix(horizon_color, top_color, g);
	col = mix(col, zenith_color, smoothstep(gradient_top, 1.0, high_angle) * 0.66);
	col = mix(col, haze_color, exp(-high_angle * 42.0) * haze_strength);
	vec3 s = normalize(sun_dir);
	float cs = clamp(dot(d, s), -1.0, 1.0);
	float disc = smoothstep(cos(radians(sun_size_deg)), cos(radians(sun_size_deg * 0.6)), cs);
	float halo = pow(max(cs, 0.0), 6000.0) * 0.9 + pow(max(cs, 0.0), 120.0) * 0.22 + pow(max(cs, 0.0), 14.0) * sun_glow;
	// The horizon brightens first around the rising or setting sun.
	float solar_side = pow(max(cs, 0.0), 3.0);
	col += dawn_light * (0.075 + 0.12 * solar_side) * exp(-abs(y) * 13.0);
	col = mix(skyline, col, smoothstep(0.0, 0.053, y));
	col += sun_color * (disc * 1.55 + halo * 0.43) * sun_visible * smoothstep(0.0, 0.012, y);
	if (stars > 0.0 && y > 0.0) {
		// Isotropic points on a repeating spherical grid. A soft core avoids
		// square stars and hot pixels winking as the camera pans.
		vec2 uv = vec2(atan(d.x, d.z) * 130.38, asin(clamp(y, 0.0, 1.0)) * 133.0);
		vec2 cell = floor(uv);
		float seed = hash31(vec3(cell, 0.17));
		vec2 offset = vec2(hash31(vec3(cell, 2.0)), hash31(vec3(cell, 3.0)));
		vec2 q = (fract(uv) - 0.22 - 0.56 * offset) * vec2(max(0.3, length(d.xz)), 1.0);
		float star = smoothstep(0.965, 0.999, seed) * exp(-dot(q, q) * 125.0);
		col += vec3(0.86, 0.93, 1.0) * (star * stars * smoothstep(0.008, 0.17, y));
	}
	// Looking through a high veil and a lower, faster bank. Project onto a curved
	// layer to compress the bases at the horizon without sampling through infinity.
	if (y > 0.0 && cloud_cover > 0.0) {
		vec2 ray = d.xz / (y + sqrt(y * y + 0.048));
		vec2 drift = cloud_wind * weather_time;
		vec2 p = ray * 4.8 - 2.4 * drift;
		vec3 upper = cloud_sample(ray * vec2(2.5, 6.2) - drift * 0.6);
		float high = upper.x;
		float feather = cloud_sample(ray * vec2(5.1, 14.5) + upper.yz * 0.20 - drift).x;
		float veil = smoothstep(0.31, 0.86, high * 0.65 + feather * 0.35) * cloud_cover;
		col = mix(col, cloud_light, veil * smoothstep(0.015, 0.13, y) * 0.41);
		vec3 bank = cloud_field(p + 0.45 * vec2(high, feather) + upper.yz * 0.12);
		float field = bank.x;
		float cover = smoothstep(0.0, 0.18, cloud_cover);
		float base = 0.738 - cloud_cover * 0.49 - rain_intensity * 0.06;
		float density = smoothstep(base - 0.067, base + 0.088, field);
		density *= smoothstep(0.005, 0.084, y) * cover;
		// Dense, rain-filled bases receive little light. The thin sunward edges
		// and cloud gaps receive the same warm low sun as the water.
		float depth = smoothstep(base, base + 0.23, field);
		float rim = 1.0 - depth;
		vec2 toward_sun = s.xz / max(length(s.xz), 0.25);
		float sunward_face = clamp(-dot(bank.yz, toward_sun) * 1.8, -1.0, 1.0);
		float light = 0.69 - depth * 0.21 - cloud_cover * 0.28 - rain_intensity * 0.25;
		light += sunward_face * (0.14 + 0.20 * rim) * sun_visible + (high - 0.5) * 0.23;
		light += (feather - 0.5) * (0.27 - depth * 0.14);
		light = clamp(light, 0.0, 1.0);
		vec3 cloud = mix(cloud_shadow, cloud_light, light);
		cloud += sun_color * rim * pow(max(cs, 0.0), 18.0) * 0.18 * sun_visible;
		cloud += dawn_light * (0.035 + 0.20 * solar_side) * (0.45 + rim) * exp(-y * 4.0);
		// The low rain shelf softens where the falling water meets the haze.
		float curtain = rain_intensity * smoothstep(0.40, 0.84, high) * (1.0 - smoothstep(0.01, 0.23, y));
		col = mix(col, fog_color, curtain * smoothstep(0.0, 0.06, y) * 0.42);
		// The most distant banks lose contrast through the long slant path.
		cloud = mix(cloud, horizon_color, exp(-y * 12.0) * 0.47);
		col = mix(col, cloud, density * 0.985);
	}
	// Godot's default sky fog has a different falloff from the water. The
	// same weather controls the upper sky here and is already in the skyline.
	col = mix(col, fog_color, sky_murk * smoothstep(0.0, 0.053, y) * (0.86 - 0.54 * high_angle));
	if (y < 0.0) {
		vec3 distant = sky_murk > 0.0 ? rim_water : below_color;
		col = mix(distant, skyline, world_horizon_weight(-y, 1.0));
	}
	COLOR = col;
}

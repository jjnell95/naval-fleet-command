shader_type sky;
render_mode use_debanding, disable_fog;

#include "res://scripts/ui/world_horizon.gdshaderinc"
#include "res://scripts/ui/world_cloud_field.gdshaderinc"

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
uniform mat3 star_frame = mat3(1.0);
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
uniform vec3 moon_color : source_color = vec3(0.84, 0.90, 1.0);
uniform float moon_visible = 0.0;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec3 cloud_light : source_color = vec3(0.9, 0.92, 0.95);
uniform vec3 cloud_shadow : source_color = vec3(0.4, 0.45, 0.54);

float hash31(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

// Stop the perspective compression near the horizon. Distant clouds
// need to retain a visible top instead of flattening into thin strips.
vec4 cloud_bank(vec2 ray, vec2 offset, vec3 sun, float height, float front) {
	vec2 outward = ray / max(0.001, length(ray));
	vec2 sun_path = sun.xz * 0.024 / (0.60 + max(0.0, sun.y));
	vec2 p = ray + offset;
	float base = 0.741 - 0.486 * cloud_cover - 0.06 * rain_intensity;
	vec3 high = textureLod(cloud_field, p * 3.0, 0.45).rgb;
	p += (high.gb - 0.5) * 0.017;
	vec3 bank = textureLod(cloud_field, p, 0.0).rgb;
	float density = mass(bank) + (high.b - 0.5) * 0.11;
	float alpha = smoothstep(base - 0.065, base + 0.064, density);
	float thick = smoothstep(base - 0.055, base + 0.20, density);
	vec3 above = textureLod(cloud_field, p - outward * 0.027, 0.85).rgb;
	float exposed = mass(above);
	float up = smoothstep(-0.12, 0.15, density - exposed);
	float approach = mass(textureLod(cloud_field, p + sun_path, 0.60).rgb);
	float direct = clamp((density - approach) * 4.0, -1.0, 1.0);
	float folds = 0.42 * (bank.g - 0.5) + 0.22 * (high.g - 0.5);
	float shade = 0.22 * cloud_cover + 0.41 * rain_intensity;
	float light = 0.58 - shade - thick * 0.31 + up * 0.51 + folds;
	light += direct * 0.34 * sun_visible;
	vec3 cloud = mix(cloud_shadow, cloud_light, clamp(light, 0.0, 1.0));
	cloud += sun_color * (1.0 - thick) * pow(front, 17.0) * 0.34 * sun_visible;
	cloud += dawn_light * (0.03 + 0.19 * front * front) * (1.0 - thick + up) * exp(-height * 3.5);
	return vec4(cloud * alpha, alpha);
}

// Project each sight line onto a sphere of mean lunar angular radius.
// The outward normal of the visible face points back at the observer.
// Its dot product with the sun draws the terminator at any latitude.
vec3 moon_disc(vec3 sky_color, vec3 ray, vec3 sun, float pixel) {
	float facing = clamp(dot(ray, moon_dir), -1.0, 1.0);
	if (facing < 0.90) {
		return sky_color;
	}
	float fraction = 0.5 - 0.5 * dot(moon_dir, sun);
	float glow = fraction * fraction * moon_visible;
	float radius = 0.00452;
	vec3 tangent = (ray - moon_dir * facing) / radius;
	float r2 = dot(tangent, tangent);
	float rim = smoothstep(0.0, 0.028, ray.y);
	float scatter = 0.19 / (1.0 + 0.38 * r2) + 0.080 * exp(-0.0014 * r2);
	vec3 backdrop = sky_color + moon_color * (glow * scatter * rim);
	if (r2 > 3.0) {
		return backdrop;
	}
	float aa = clamp(pixel / radius, 0.025, 0.65);
	float mask = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, sqrt(r2));
	float depth = sqrt(max(0.0, 1.0 - r2));
	vec3 normal = tangent - moon_dir * depth;
	float direct = dot(normal, sun);
	float lit = smoothstep(-aa, aa, direct);
	// Subtle variations in the rock stay fixed to the disc as the camera
	// turns. Earthshine on the dark portion is strongest at a crescent.
	vec3 stone = textureLod(cloud_field, (star_frame * normal).xy * 0.084 + 0.35, 1.4).rgb;
	float albedo = clamp(0.76 + stone.r * 0.37 + stone.g * 0.12, 0.72, 1.07);
	float earthshine = 0.021 + 0.055 * (1.0 - fraction);
	float light = mix(earthshine, 0.68 + 0.38 * max(direct, 0.0), lit);
	vec3 disc = moon_color * albedo * light;
	return mix(backdrop, disc, mask * moon_visible * rim);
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
		// The grid turns with sidereal time. The pole stays fixed above the
		// observer's north or south horizon as the rest of the sky turns.
		vec3 eq = star_frame * d;
		vec2 uv = vec2(atan(eq.y, eq.x) * 130.38, asin(clamp(eq.z, -1.0, 1.0)) * 133.0);
		vec2 cell = floor(uv);
		float seed = hash31(vec3(cell, 0.17));
		vec2 offset = vec2(hash31(vec3(cell, 2.0)), hash31(vec3(cell, 3.0)));
		vec2 q = (fract(uv) - 0.22 - 0.56 * offset) * vec2(max(0.3, length(eq.xy)), 1.0);
		float star = smoothstep(0.965, 0.999, seed) * exp(-dot(q, q) * 125.0);
		col += vec3(0.86, 0.93, 1.0) * (star * stars * smoothstep(0.008, 0.17, y));
	}
	// Stars fall behind the disc. Both are behind the moving clouds.
	if (moon_visible > 0.0) {
		col = moon_disc(col, d, s, 0.45 * length(fwidth(d)));
	}
	// Project through a curved layer to compress the bases near the horizon.
	// Wrap an integral number of tiles so the moving bank stays precise after
	// many hours, including after a save and reload.
	if (y > 0.0 && cloud_cover > 0.0) {
		vec2 ray = 0.398 * d.xz / (y + 0.40);
		vec2 offset = cloud_offset();
		vec2 stretch = vec2(ray.x + 0.22 * ray.y, ray.y);
		vec3 cirrus = textureLod(cloud_field, stretch * vec2(0.46, 1.31) + offset * 0.25, 0.45).rgb;
		float veil = smoothstep(0.27, 0.76, dot(cirrus, vec3(0.55, 0.15, 0.3))) * cloud_cover;
		col = mix(col, cloud_light, veil * smoothstep(0.0, 0.15, y) * (0.48 - 0.25 * above_cloud));
		vec4 bank = cloud_bank(ray, offset, s, y, max(cs, 0.0));
		// Air scatters the light of the distant banks. A grey curtain
		// hangs between the lower cloud and the water in a rain shower.
		float curtain = rain_intensity * (1.0 - above_cloud) * smoothstep(0.34, 0.76, cirrus.r) * exp(-y * 8.0);
		col = mix(col, fog_color, curtain * smoothstep(0.0, 0.06, y) * 0.48);
		bank.rgb = mix(bank.rgb, horizon_color * bank.a, exp(-y * 13.5) * 0.79);
		float fade = (1.0 - above_cloud) * smoothstep(0.003, 0.057, y) * smoothstep(0.0, 0.18, cloud_cover);
		col = col * (1.0 - fade * bank.a) + fade * bank.rgb;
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

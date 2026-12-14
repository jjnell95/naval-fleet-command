shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, cull_disabled;
#include "res://scripts/ui/world_swell.gdshaderinc"

// Draw only behind the focused boat. The light shafts, overhead swell and
// seabed are sampled along the actual world ray as the observer orbits.
global uniform float world_daylight;
global uniform vec4 world_sun_dir;
uniform vec2 chart_offset;
uniform float bottom_m;
uniform vec3 lamp_axis;
uniform vec3 lamp_left;
uniform vec3 lamp_right;
varying vec3 direction;

void vertex() {
	POSITION = vec4(VERTEX.xy, CLIP_SPACE_FAR, 1.0);
	vec3 near_point = (INV_PROJECTION_MATRIX * vec4(VERTEX.xy, 1.0, 1.0)).xyz;
	direction = mat3(INV_VIEW_MATRIX) * near_point;
}

float billow(vec2 p) {
	mat2 rot = mat2(vec2(1.61, 1.24), vec2(-1.24, 1.61));
	return world_noise(p) * 0.55 + world_noise(rot * p) * 0.28 + world_noise(rot * rot * p) * 0.17;
}

// Closest approach between the view ray and a short work light beam.
// Attenuate the light that passes through the water on both paths.
float shaft_light(vec3 eye, vec3 ray, vec3 source, float limit) {
	vec3 delta = eye - source;
	float facing = dot(ray, lamp_axis);
	float t = (dot(delta, lamp_axis) - dot(delta, ray) * facing) / max(0.002, 1.0 - facing * facing);
	float along = clamp(t, 0.0, 22.0);
	float eye_dist = dot(ray, lamp_axis * along - delta);
	vec3 miss = delta + ray * eye_dist - lamp_axis * along;
	float width = 0.135 + along * 0.195;
	float power = exp(-dot(miss, miss) / (width * width)) * exp(-0.026 * max(0.0, eye_dist));
	power *= smoothstep(0.0, 0.5, eye_dist) * (1.0 - smoothstep(limit - 0.5, limit, eye_dist));
	return power * exp(-along * 0.124) * (1.0 - smoothstep(14.0, 22.0, along));
}

float pool_light(vec3 p, vec3 source) {
	vec3 delta = p - source;
	float along = dot(delta, lamp_axis);
	vec3 offset = delta - lamp_axis * along;
	float width = 0.45 + 0.22 * max(along, 0.0);
	return smoothstep(0.0, 1.0, along) * exp(-dot(offset, offset) / (width * width) - 0.060 * max(0.0, along));
}

void fragment() {
	vec3 ray = normalize(direction);
	float depth = max(0.8, -CAMERA_POSITION_WORLD.y);
	float clock = mod(world_swell_time, 4096.0);
	vec2 pos = CAMERA_POSITION_WORLD.xz + chart_offset;
	vec3 sun = normalize(vec3(world_sun_dir.x, 1.7, world_sun_dir.z));
	float light = (0.24 + 0.76 * world_daylight) * (0.32 + 0.68 * exp(-depth * 0.006));
	float sunward = max(dot(sun, ray), 0.0);
	float up = smoothstep(-0.42, 0.38, ray.y);
	vec3 c = mix(vec3(0.009,0.042,0.089), vec3(0.050,0.31,0.405), up);
	c += vec3(0.07,0.26,0.27) * sunward * sunward;
	// Integrate broad and narrow shafts on planes parallel to the sun. The
	// neighbouring planes sample the same advected light pattern.
	vec2 drift = sun.xz / sun.y;
	vec2 q = (pos + depth * drift) * 0.023 + vec2(clock * 0.013, clock * 0.008);
	vec2 projected = (ray.xz - ray.y * drift) * 0.023;
	float shaft = 0.0;
	for (int i = 0; i < 6; i++) {
		vec2 plane = q + (40.0 + 22.0 * float(i)) * projected;
		float field = world_noise(plane * 1.15) * 0.68 + world_noise(plane * 3.65 - clock * 0.014) * 0.32;
		shaft += smoothstep(0.44,0.79,field);
	}
	// The azimuth around the refracted sun is constant along a shaft.
	// Break that fan into penumbras which drift with the overhead waves.
	vec3 tangent = normalize(cross(sun, vec3(0.0,0.0,1.0)));
	vec3 bitangent = cross(sun, tangent);
	vec2 radial = vec2(dot(ray,tangent), dot(ray,bitangent));
	radial /= max(length(radial), 0.001);
	vec2 fan = radial * 34.0 + q * 0.12;
	float streaks = world_noise(fan) * 0.7 + world_noise(fan * 2.4 + clock * 0.022) * 0.3;
	float rays = smoothstep(0.33,0.85,streaks) * (0.35 + 0.65 * shaft / 6.0);
	c += vec3(0.115,0.24,0.26) * (0.16 + up) * (shaft * 0.16667 - 0.30);
	if (ray.y > 0.012) {
		float path = depth / ray.y;
		vec2 uv = (pos + ray.xz * path) * vec2(0.062,0.16);
		float a = billow(uv + vec2(0.0,clock * 0.15));
		float b = billow(uv * 2.8 + vec2(clock * 0.21,a * 3.0));
		float glint = pow(clamp(a * 0.64 + b * 0.6, 0.0, 1.0), 6.0);
		float window = smoothstep(0.52,0.84,ray.y + (a - 0.5) * 0.26);
		vec3 surface = vec3(0.035,0.26,0.32) + vec3(0.36,0.60,0.61) * (a + glint);
		surface += window * (0.15 + 0.4 * pow(sunward, 20.0));
		c = mix(c, surface, exp(-path * 0.006) * smoothstep(0.012,0.21,ray.y));
	}
	c += vec3(0.11,0.26,0.30) * rays * smoothstep(-0.26,0.43,ray.y) * exp(-0.004 * depth);
	bool working = dot(lamp_axis, lamp_axis) > 0.5;
	float limit = ray.y > 0.01 ? depth / ray.y : 10000.0;
	vec3 lamps = vec3(0.0);
	if (bottom_m > depth && ray.y < -0.01) {
		float path = (depth - bottom_m) / ray.y;
		vec2 floor_pos = pos + path * ray.xz;
		float rock = billow(floor_pos * 0.026);
		float sand = 0.55 + 0.45 * sin(floor_pos.x * 2.35 + rock * 26.0 + floor_pos.y * 0.28);
		vec3 floor_color = mix(vec3(0.025,0.116,0.135),vec3(0.22,0.35,0.32),rock);
		floor_color *= 0.86 + 0.14 * sand + 0.18 * world_noise(floor_pos * 1.8);
		c = mix(c, floor_color, exp(-path * 0.011));
		limit = path;
		if (working && path < 95.0) {
			vec3 point = CAMERA_POSITION_WORLD + path * ray;
			float pool = pool_light(point, lamp_left) + pool_light(point, lamp_right);
			lamps += pool * exp(-path * 0.026) * floor_color * vec3(1.54, 1.39, 1.18);
		}
	}
	c += vec3(0.18,0.28,0.23) * pow(sunward, 12.0);
	// Subtle screen dither avoids large stepped bands on the web renderer.
	c *= light * (1.0 - 0.17 * dot(SCREEN_UV - 0.5, SCREEN_UV - 0.5));
	if (working) {
		float glow = shaft_light(CAMERA_POSITION_WORLD, ray, lamp_left, limit) + shaft_light(CAMERA_POSITION_WORLD, ray, lamp_right, limit);
		c += lamps + vec3(0.25, 0.40, 0.45) * glow;
	}
	c += (world_hash(floor(FRAGCOORD.xy)) - 0.5) * 0.006;
	ALBEDO = c;
}

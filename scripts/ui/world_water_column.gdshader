shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, cull_disabled;
#include "res://scripts/ui/world_swell.gdshaderinc"

// Draw only behind the focused boat. The light shafts, overhead swell and
// seabed are sampled along the actual world ray as the observer orbits.
global uniform float world_daylight;
global uniform vec4 world_sun_dir;
uniform vec2 chart_offset;
uniform float bottom_m;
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
	if (bottom_m > depth && ray.y < -0.01) {
		float path = (depth - bottom_m) / ray.y;
		vec2 floor_pos = pos + path * ray.xz;
		float rock = billow(floor_pos * 0.026);
		float sand = 0.55 + 0.45 * sin(floor_pos.x * 2.35 + rock * 26.0 + floor_pos.y * 0.28);
		vec3 floor_color = mix(vec3(0.025,0.116,0.135),vec3(0.22,0.35,0.32),rock);
		floor_color *= 0.86 + 0.14 * sand + 0.18 * world_noise(floor_pos * 1.8);
		c = mix(c, floor_color, exp(-path * 0.011));
	}
	c += vec3(0.18,0.28,0.23) * pow(sunward, 12.0);
	// Subtle screen dither avoids large stepped bands on the web renderer.
	c *= light * (1.0 - 0.17 * dot(SCREEN_UV - 0.5, SCREEN_UV - 0.5));
	c += (world_hash(floor(FRAGCOORD.xy)) - 0.5) * 0.006;
	ALBEDO = c;
}

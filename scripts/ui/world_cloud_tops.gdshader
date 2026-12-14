shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, fog_disabled, cull_back;

// A softly lit broken layer below a high camera. Gaps show the real chart
// coast, sea and moving ships. The plane participates in depth testing.
#include "res://scripts/ui/world_cloud_field.gdshaderinc"

uniform float cloud_scale = 0.00005;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float sun_visible = 1.0;
uniform vec3 cloud_light : source_color = vec3(0.9, 0.92, 0.95);
uniform vec3 cloud_shadow : source_color = vec3(0.4, 0.45, 0.54);
uniform vec3 dawn_light : source_color = vec3(0.0);
uniform vec3 horizon_color : source_color = vec3(0.65, 0.8, 0.9);

varying vec3 relative;

void vertex() {
	relative = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
}

void fragment() {
	float distance_m = length(relative);
	float down = -relative.y / max(1.0, distance_m);
	vec2 offset = cloud_offset();
	vec2 uv = relative.xz * cloud_scale + offset;
	// A second, diagonal weather pattern groups the billows. Both components
	// repeat after four tiles, so a wrap never changes the cloud overhead.
	mat2 turn = mat2(vec2(0.50, 0.25), vec2(-0.25, 0.50));
	vec3 group = texture(cloud_field, turn * uv).rgb;
	vec2 p = uv + (group.gb - 0.5) * 0.05;
	vec3 bank = texture(cloud_field, p).rgb;
	vec3 small = texture(cloud_field, p * 3.0).rgb;
	float base = 0.746 - 0.49 * cloud_cover;
	float field = 0.74 * mass(bank) + 0.26 * group.r + (small.g - 0.50) * 0.15;
	float body = smoothstep(base - 0.072, base + 0.056, field);
	float depth = smoothstep(base - 0.031, base + 0.18, field);
	vec2 path = sun_dir.xz * 0.018;
	float shade = mass(texture(cloud_field, p + path).rgb);
	float direct = clamp((mass(bank) - shade) * 3.2, -0.9, 0.9);
	float light = 0.41 + 0.36 * depth + 0.26 * direct * sun_visible;
	light += (bank.g - 0.5) * 0.44 + (small.g - 0.5) * 0.15;
	vec3 cloud = mix(cloud_shadow, cloud_light, clamp(light, 0.0, 1.0));
	cloud += dawn_light * (0.12 + 0.13 * direct);
	cloud = mix(cloud, horizon_color, 1.0 - exp(-distance_m * 0.000024));
	float clear = smoothstep(0.06, 0.27, down) * (1.0 - smoothstep(26000.0, 85000.0, distance_m));
	ALBEDO = cloud;
	ALPHA = body * clear * above_cloud * smoothstep(0.0, 0.18, cloud_cover) * 0.94;
}

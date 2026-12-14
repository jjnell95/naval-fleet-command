shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

#include "res://scripts/ui/world_swell.gdshaderinc"
global uniform float world_daylight;

varying vec4 spray;

void vertex() {
	float id = VERTEX.x;
	float drops = VERTEX.y;
	float t = INSTANCE_CUSTOM.x * 10.0;
	float magnitude = INSTANCE_CUSTOM.y;
	float seed = INSTANCE_CUSTOM.z * 315.0;
	float scatter = world_hash(vec2(id, floor(seed)));
	float power = world_hash(vec2(id, floor(seed) + 9.0));
	float angle = id * 2.39996 + seed;
	vec2 outward = vec2(cos(angle), sin(angle));
	float u = UV.y;
	float age = max(0.0, t - power * 0.12);
	float rise = (10.0 + 13.7 * power) * sqrt(magnitude);
	float lateral = (1.55 + scatter * 8.4) * magnitude;
	float h = 0.0;
	VERTEX = vec3(0.0);
	if (age < 4.9 && drops > 0.5) {
		// Different speeds give a fan of separate trajectories. Trails
		// fall back along the direction of motion after the crest.
		rise *= 0.62 + 0.53 * world_hash(vec2(id, floor(seed) + 2.0));
		lateral *= 1.53;
		h = rise * age - 4.905 * age * age;
		vec3 velocity = vec3(outward.x * lateral, rise - 9.81 * age, outward.y * lateral);
		VERTEX.xz = outward * lateral * age;
		VERTEX += (UV.y - 0.5) * velocity * 0.072;
		VERTEX += INV_VIEW_MATRIX[0].xyz * ((UV.x - 0.5) * (0.11 + scatter * 0.29));
	} else if (age < 3.2 && drops < 0.5) {
		float distance_out = 0.5 + lateral * age * (0.12 + 0.88 * u * u);
		h = rise * u * age - 4.905 * age * age;
		float width = (0.6 + 2.9 * (1.0 - u) + scatter * 1.15) * (0.44 + min(age, 1.6));
		float break_up = sin(15.0 * u + angle) * 0.29 * age;
		VERTEX.xz = outward * distance_out + ((UV.x - 0.5) * width * magnitude + break_up) * vec2(-outward.y, outward.x);
	}
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += world_sea_height(w, CAMERA_POSITION_WORLD) + h;
	spray = vec4(age, id + seed, h, drops);
}

void fragment() {
	float age = spray.x;
	vec2 p = vec2(UV.x * 3.3 + spray.y * 3.0, UV.y * 12.0 - age * 1.4);
	float rough = world_noise(p);
	float drops = world_noise(p * vec2(4.2, 3.3) + rough * 1.95);
	float side = abs(UV.x * 2.0 - 1.0);
	float soft = 1.0 - smoothstep(0.12, 1.0, side + (rough - 0.5) * 0.54);
	float water = smoothstep(0.12, 0.78, 0.52 * rough + 0.48 * drops + (1.0 - UV.y) * 0.32);
	float haze = (1.0 - smoothstep(0.72, 1.0, UV.y)) * (1.0 - smoothstep(0.75, 3.2, age));
	float alpha = soft * water * haze * smoothstep(0.0, 0.16, age) * smoothstep(-0.28, 0.5, spray.z);
	ALBEDO = mix(vec3(0.52, 0.69, 0.78), vec3(0.98, 0.99, 1.0), 0.32 + 0.38 * rough + 0.3 * UV.y) * (0.26 + world_daylight * 0.74);
	if (spray.w > 0.5) {
		vec2 q = UV * 2.0 - 1.0;
		float bead = 1.0 - smoothstep(0.07, 1.0, dot(q, q));
		alpha = bead * smoothstep(0.0, 0.21, age) * (1.0 - smoothstep(1.5, 4.9, age)) * smoothstep(0.0, 0.8, spray.z);
	}
	ALPHA = alpha * 0.87;
}

shader_type spatial;
render_mode cull_disabled;
#include "res://scripts/ui/world_swell.gdshaderinc"

uniform float extent;
uniform vec2 offset_m;
// xy is a displayed hull's centre. zw points to its bow.
uniform vec4 hulls[4];
varying vec2 pattern;
varying float edge;
varying float frost;

// Clear an open lead through the passing ice. The pressure ridge forms
// beside the hull, then tapers off in the wake. Move the whole piece as
// one, so the shape does not shear as it slides around the bow.
vec2 clear_channel(vec2 p, float r, vec4 hull) {
	float half_length = length(hull.zw);
	if (half_length > 0.01) {
		vec2 axis = hull.zw / half_length;
		vec2 side = vec2(-axis.y, axis.x);
		vec2 delta = p - hull.xy;
		float along = dot(delta, axis);
		float across = dot(delta, side);
		float reach = half_length + 1.4 * r;
		float ramp = smoothstep(-4.0 * reach, -1.08 * reach, along) * (1.0 - smoothstep(reach, reach * 1.8, along));
		float gap = (half_length * 0.27 + r * 1.31) * ramp;
		float push = gap * (1.0 - smoothstep(0.0, gap * 2.0 + 0.01, abs(across)));
		p += side * (across < 0.0 ? -push : push);
	}
	return p;
}

void vertex() {
	vec2 point = INSTANCE_CUSTOM.xy * extent - offset_m;
	float key = INSTANCE_CUSTOM.w;
	float radius = INSTANCE_CUSTOM.z * extent * 0.015;
	vec2 eye = CAMERA_POSITION_WORLD.xz;
	vec2 local = mod(point - eye + 0.5 * extent, extent) - 0.5 * extent;
	float fade = 1.0 - smoothstep(0.30 * extent, 0.48 * extent, length(local));
	radius *= fade;
	vec2 centre = local + eye;
	for (int i = 0; i < 4; i++) {
		centre = clear_channel(centre, radius, hulls[i]);
	}
	vec2 ray = VERTEX.xz;
	float phi = key * 6.2831853;
	vec2 direction = ray / max(length(ray), 0.0001);
	float rough = world_hash(floor(direction * 12.0 + 470.0 * key));
	float distortion = (0.64 + rough * 0.54) * (0.96 + 0.07 * direction.x);
	vec2 span = ray * distortion * vec2(1.0, 0.52 + 0.42 * fract(key * 13.0));
	span = vec2(dot(span, vec2(cos(phi), -sin(phi))), dot(span, vec2(sin(phi), cos(phi))));
	vec2 at = centre + span * radius;
	float surface = world_sea_height(vec3(at.x, 0.0, at.y), CAMERA_POSITION_WORLD);
	float height = (0.074 + sqrt(radius) * 0.165) * (0.78 + 0.44 * rough);
	edge = VERTEX.y;
	frost = 0.65 + 0.35 * fract(key * 81.0);
	pattern = span * radius + key * 512.0;
	VERTEX = vec3(at.x - eye.x, surface + height * edge - (1.0 - fade) * 0.18, at.y - eye.y);
}

void fragment() {
	// View space derivatives yield a separate normal on each fractured face.
	vec3 facet = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(facet, VIEW) < 0.0 ? -facet : facet;
	float cover = world_noise(pattern * 0.84) * 0.68 + world_noise(pattern * 3.4) * 0.32;
	float cap = smoothstep(0.62, 0.93, edge + 0.14 * (cover - 0.5));
	vec3 base = mix(vec3(0.07, 0.28, 0.35), vec3(0.47, 0.78, 0.86), smoothstep(-0.25, 0.66, edge));
	ALBEDO = mix(base, vec3(0.84, 0.93, 0.97), cap) * (0.80 + 0.27 * cover) * frost;
	ROUGHNESS = 0.45 + cap * 0.40;
	SPECULAR = 0.28;
}

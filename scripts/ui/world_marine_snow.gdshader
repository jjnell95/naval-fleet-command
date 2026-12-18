shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform vec2 chart_offset;
uniform float clock_s;
uniform vec3 hull_origin;
uniform vec3 hull_axis;
uniform float speed_mps;
uniform float bubbles;
varying float brightness;
varying float bubble;

// Near particles have real parallax and are occluded by the boat. Wrap at the
// back of the viewing volume only after fading each fleck out at the boundary.
void vertex() {
	bubble = 0.0;
	vec3 p = INSTANCE_CUSTOM.xyz * 145.0;
	vec3 centre = CAMERA_POSITION_WORLD + vec3(chart_offset.x, 0.0, chart_offset.y);
	vec3 current = vec3(0.06, -0.032, 0.024) * clock_s;
	vec3 local = mod(p + current - centre + 72.5, 145.0) - 72.5;
	float d = length(local);
	float radius = mix(0.042,0.24,INSTANCE_CUSTOM.w * INSTANCE_CUSTOM.w);
	brightness = smoothstep(2.0,10.0,d) * (1.0 - smoothstep(28.0,72.0,d));
	brightness *= mix(0.10,0.48,INSTANCE_CUSTOM.y) * smoothstep(0.0,1.0,-local.y - centre.y);
	// A thin wake of entrained air rises off the sail, then disperses. The
	// current and the trail use mission time, so pausing freezes both.
	if (INSTANCE_ID < 320) {
		float age = fract(clock_s * 0.114 + INSTANCE_CUSTOM.x);
		vec3 crosswise = normalize(cross(hull_axis, vec3(0.0,1.0,0.0)));
		vec3 source = hull_origin + hull_axis * (0.10 + 0.07 * INSTANCE_CUSTOM.w);
		source.y += length(hull_axis) * 0.079;
		vec3 offset = vec3(0.0, (9.0 + 10.0 * INSTANCE_CUSTOM.w) * age, 0.0);
		offset -= normalize(hull_axis) * (age * speed_mps * 8.75);
		offset += crosswise * (INSTANCE_CUSTOM.z - 0.5) * (3.0 + age * 8.0);
		offset.xz += (INSTANCE_CUSTOM.yz - 0.5) * (3.0 + 7.0 * age);
		local = source + offset - CAMERA_POSITION_WORLD;
		brightness = bubbles * smoothstep(0.0,0.06,age) * (1.0 - smoothstep(0.18,0.92,age));
		brightness *= 0.55 * smoothstep(0.0,1.0,-local.y - centre.y);
		radius = mix(0.12,0.52,INSTANCE_CUSTOM.y);
		bubble = 1.0;
	} else if (INSTANCE_ID < 960) {
		// Flecks in the swirling propulsor wash. Scale the source to the
		// hull and advect it aft with the boat's actual speed and attitude.
		// At depth mostly suspended particles trace the flow, not bubbles.
		float span = length(hull_axis);
		vec3 forward = hull_axis / max(span, 0.001);
		vec3 side = normalize(cross(forward, vec3(0.0,1.0,0.0)));
		vec3 above = cross(side, forward);
		float age = fract(clock_s * 0.18 + INSTANCE_CUSTOM.x);
		float phase = age * 13.0 + INSTANCE_CUSTOM.y * TAU;
		float spread = min(span, 116.0) * (0.015 + 0.046 * age) * sqrt(INSTANCE_CUSTOM.z);
		vec3 spiral = (side * cos(phase) + above * sin(phase)) * spread;
		vec3 trail = hull_origin - forward * (span * 0.49 + speed_mps * 6.6 * age);
		local = trail + spiral - CAMERA_POSITION_WORLD;
		float way = smoothstep(1.0, 7.0, speed_mps);
		brightness = way * smoothstep(0.0,0.065,age) * (1.0 - smoothstep(0.12,0.96,age));
		brightness *= (0.12 + 0.48 * smoothstep(-66.0,-8.0,hull_origin.y)) * smoothstep(0.0,1.0,-local.y - centre.y);
		radius = mix(0.09,0.54,INSTANCE_CUSTOM.w) * min(1.0, span / 58.0);
	}
	vec3 corner = mat3(INV_VIEW_MATRIX) * (VERTEX * radius);
	POSITION = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * (local + corner),1.0);
}
void fragment() {
	float r = length(UV - 0.5);
	ALBEDO = vec3(0.71,0.94,0.98);
	float soft = 1.0 - smoothstep(0.04,0.5,r);
	float ring = 1.0 - smoothstep(0.01,0.145,abs(r - 0.31));
	float sparkle = 1.0 - smoothstep(0.0,0.19,length(UV - vec2(0.39,0.31)));
	ALPHA = brightness * mix(soft, 0.24 * soft + 0.63 * ring + 0.85 * sparkle, bubble);
}

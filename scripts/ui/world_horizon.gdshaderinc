// The water disc has a finite radius. From an aircraft the sky fills the
// gap from its rim to eye level. Both shaders continue the same curve there.
// The coast takes its haze from the same direction on that horizon.
uniform vec3 skyline_color : source_color = vec3(0.66, 0.74, 0.84);
uniform vec3 skyline_glow : source_color = vec3(0.0);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);

vec3 world_skyline(vec3 ray) {
	float facing = clamp(dot(ray, sun_dir), 0.0, 1.0);
	return skyline_color + skyline_glow * (facing * facing * facing);
}

// A long path through the atmosphere at grazing angles, with a softer
// transition at altitude. Looking straight down never picks up horizon haze.
float world_horizon_weight(float down, float aloft) {
	float tilt = max(down, 0.0);
	// From a low deck the distant sea has a much firmer edge. At altitude
	// continue the gentler curve through the visible rim of the ocean mesh.
	float path = exp2(-mix(52.0, 22.0, aloft) * tilt);
	float waterline = exp2(-tilt * 370.0);
	return mix(path, waterline, 0.51 * (1.0 - aloft)) * (1.0 - smoothstep(0.2, 0.54, tilt));
}

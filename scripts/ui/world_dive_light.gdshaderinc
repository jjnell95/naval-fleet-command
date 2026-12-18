// Project the same moving wave fronts down the refracted sun vector onto
// both hull and seabed. The patterns stay put during a camera orbit.
vec3 dive_sun(vec3 sky) {
	return normalize(vec3(sky.x, 1.7, sky.z));
}

float dive_caustics(vec2 surface, float clock) {
	// Two crossing swells warp a finer set of ripples. Intersections
	// focus more light than a single crest, with no texture lookup.
	vec2 p = surface * 0.68;
	vec2 warp = sin(p.yx * 0.81 + clock * vec2(0.54, -0.46));
	p += 0.83 * warp + 0.46 * sin(p * 1.36 + warp.yx + clock * 0.67);
	vec3 wave = sin(vec3(p, p.x - p.y) * vec3(1.9, 2.2, 1.58) + clock * vec3(0.38, -0.28, 0.46));
	vec2 focus = abs(wave.xy + 0.53 * wave.z + 0.37 * warp);
	vec2 line = 1.0 - smoothstep(vec2(0.0), vec2(0.24), focus);
	return 0.64 * (line.x + line.y) + 0.36 * line.x * line.y;
}

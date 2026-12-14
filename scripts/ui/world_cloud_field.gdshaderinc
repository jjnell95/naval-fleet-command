// Red groups the banks, green rounds their tops and blue erodes the edges.
uniform sampler2D cloud_field : filter_linear_mipmap, repeat_enable;
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.28;
uniform vec2 cloud_wind = vec2(0.002, 0.0);
uniform float weather_time = 0.0;
uniform float above_cloud = 0.0;
uniform vec2 cloud_origin = vec2(0.0);

float mass(vec3 sample_rgb) {
	return dot(sample_rgb, vec3(0.64, 0.26, 0.10));
}

vec2 cloud_offset() {
	return vec2(0.176, 0.812) + cloud_origin - mod(cloud_wind * weather_time * 0.091, 4.0);
}

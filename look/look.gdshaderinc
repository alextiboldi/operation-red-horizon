// What every surface in the game shares: the light that comes from the sky, what a shiny surface shows of that sky, and
// what rain and snow do. There's one sky and no captured reflections, so all of it is worked out from a few colours.
// ClimateView keeps those up to date. They're linear, not sRGB.

// Light from above and from below.
global uniform vec3 look_sky;
global uniform vec3 look_ground;
// What a mirror would show: overhead, at the horizon, and around the sun or moon.
global uniform vec3 look_top;
global uniform vec3 look_horizon;
global uniform vec3 look_glow;
global uniform vec3 look_to_light;
// From 0 to 1: rain, lying snow, how much the camera is under a roof, and whether there's time for fine detail.
global uniform float look_wet;
global uniform float look_snow;
global uniform float look_indoors;
global uniform float look_detail;
// 1 while the picture shows who's warm.
global uniform float look_heat;

// Two slopes, a roughness, and big blotches in alpha. See tools/blender/textures.py.
uniform sampler2D grain : hint_default_white, filter_linear_mipmap, repeat_enable;

vec3 light_from_sky(vec3 normal, float indoors) {
	vec3 light = mix(look_ground, look_sky, normal.y * 0.5 + 0.5);
	// The haze around the sun is a light of its own.
	light += look_glow * 0.16 * max(dot(normal, look_to_light) * 0.6 + 0.4, 0.0);
	return light * mix(1.0, 0.42, indoors);
}

vec3 mirrored(vec3 way, float rough, float indoors) {
	float soft = 0.03 + rough * 0.6;
	vec3 sky = mix(look_horizon, look_top, smoothstep(0.0, 0.3 + rough * 0.6, way.y));
	sky += look_glow * pow(max(dot(way, look_to_light), 0.0), mix(36.0, 3.0, rough)) * (1.0 - rough * 0.6);
	sky = mix(look_ground * 0.6, sky, smoothstep(-soft, soft, way.y));
	return sky * mix(1.0, 0.14, indoors);
}

// Close to a camera that's under a roof, everything counts as indoors.
float near_indoors(float away_m) {
	return look_indoors * (1.0 - smoothstep(7.0, 16.0, away_m));
}

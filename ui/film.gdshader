shader_type canvas_item;
// Lies over the picture while someone plays: darker corners, a little grain, and red edges that beat once health is low.
// It only adds to the picture and never reads it, so it costs next to nothing. In a cloud of smoke, or after a flash,
// there's nothing else.

// From 0, unhurt, to 1.
uniform float hurt = 0.0;
// Right after a hit, from 1 to 0.
uniform float hit = 0.0;
// How much smoke there is around the camera, from 0 to 1.
uniform float smoke = 0.0;
// How much of a flash there still is in the eyes, from 0 to 1.
uniform float white = 0.0;
// The same light that falls on the smoke itself, see look/look.gdshaderinc.
global uniform vec3 look_sky;
global uniform vec3 look_ground;

float grain(vec2 at) {
	return fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 at = (UV - 0.5) * vec2(1.5, 1.25);
	float corner = smoothstep(0.38, 1.05, length(at));
	float beat = 0.72 + 0.28 * pow(0.5 + 0.5 * sin(TIME * 6.6), 3.0);
	float blood = smoothstep(0.34, 0.95, length(at)) * max(hurt * beat, hit);
	float speck = grain(floor(FRAGCOORD.xy) + floor(TIME * 18.0) * 7.31) - 0.5;
	// How much each of the three covers, and then all of them together.
	vec3 share = vec3(corner * 0.5, blood * 0.75, abs(speck) * 0.05);
	vec3 color = vec3(0.42, 0.02, 0.0) * share.y + vec3(step(0.0, speck)) * share.z;
	COLOR = vec4(color / max(share.x + share.y + share.z, 0.001), min(share.x + share.y + share.z, 0.92));
	// Underneath all of that.
	vec2 drift = UV * vec2(5.0, 3.0) + vec2(TIME * 0.05, TIME * -0.03);
	float cloudy = 0.5 + 0.25 * sin(drift.x + sin(drift.y * 1.7 + TIME * 0.2)) + 0.25 * sin(drift.y * 2.3 + sin(drift.x * 1.3 - TIME * 0.15));
	vec3 grey = pow((look_sky * (0.6 + 0.35 * cloudy) + look_ground * 0.4) * 0.87, vec3(1.0 / 2.2));
	COLOR.rgb = mix(grey, COLOR.rgb, COLOR.a / max(COLOR.a + smoke * (1.0 - COLOR.a), 0.001));
	COLOR.a += smoke * (1.0 - COLOR.a) * 0.97;
	// A little less than white, which would hurt in a dark room. What they looked at stays there longest.
	float burnt = smoothstep(0.0, 1.0, white * 1.4 - length(at) * 0.4 * (1.0 - white));
	COLOR = mix(COLOR, vec4(0.88, 0.9, 0.9, 1.0), burnt);
}

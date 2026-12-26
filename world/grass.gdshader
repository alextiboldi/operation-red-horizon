shader_type spatial;
render_mode cull_disabled, specular_disabled, shadows_disabled;
// Blades that sway in the wind, and sink into the ground far away instead of vanishing at once.
// COLOR.a is how far up its blade a corner is, NORMAL which side of it, and UV.x how wide the blade is there.

#include "res://look/look.gdshaderinc"

uniform float gone_m = 44.0;
uniform float whole_m = 26.0;
uniform float wind = 0.09;

varying float away;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float up = COLOR.a;
	float gust = sin(TIME * 1.7 + at.x * 0.5 + at.z * 0.3) + 0.5 * sin(TIME * 3.1 + at.x * 1.3);
	away = distance(at, CAMERA_POSITION_WORLD);
	float gone = max(smoothstep(whole_m, gone_m, away), look_heat);
	VERTEX += NORMAL * UV.x * (1.0 + away * 0.12) * (1.0 - gone);
	VERTEX.x += gust * wind * up * up;
	VERTEX.y -= up * gone * 1.2;
}

void fragment() {
	float up = COLOR.a;
	ALBEDO = pow(COLOR.rgb, vec3(1.25));
	// Lit like the ground it grows from, whichever side of a blade shows. Its tips also catch a low sun.
	vec3 facing = normalize(vec3(0.0, 1.0, 0.0) + look_to_light * up);
	NORMAL = normalize((VIEW_MATRIX * vec4(facing, 0.0)).xyz);
	IRRADIANCE = vec4(light_from_sky(vec3(0.0, 1.0, 0.0), near_indoors(away)), 1.0);
	ROUGHNESS = 1.0;
}

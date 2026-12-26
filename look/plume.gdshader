shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Smoke and steam that keep rising from one spot. Every copy is one puff, and all of it is worked out in here from the
// time. The copy's matrix says where it starts and how far it rises. INSTANCE_CUSTOM: when it starts, how wide it is, how
// dark it is, and how much of it there is.
#include "res://look/look.gdshaderinc"

uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;

varying flat vec2 picture;
varying flat float left;
varying flat float away;
varying flat vec3 how;

void vertex() {
	vec3 from = MODEL_MATRIX[3].xyz;
	float high = length(MODEL_MATRIX[1].xyz);
	// Big ones take longer.
	float t = fract(TIME / (3.0 + high * 0.9) + INSTANCE_CUSTOM.x);
	float random = fract(INSTANCE_CUSTOM.x * 7.31);
	how = vec3(random, INSTANCE_CUSTOM.zw);
	picture = vec2(floor(random * 3.0), 1.0);
	left = 1.0 - t;
	vec3 at = from + vec3(0.32 * t * t + 0.05 * t * sin(t * 9.0 + random * 40.0), t, 0.1 * t * t + 0.05 * t * cos(t * 8.0 + random * 50.0)) * high;
	away = distance(CAMERA_POSITION_WORLD, at);
	float size = INSTANCE_CUSTOM.y * (0.5 + 2.6 * sqrt(t)) * (0.75 + 0.5 * fract(random * 5.0)) * step(0.5, look_detail);
	// Not all the way around, because it's lit from above.
	float turn = (random - 0.5) * 1.2 + t * (random - 0.5) * 1.4;
	vec2 corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * size;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(at, 1.0) + vec4(corner, 0.0, 0.0));
}

void fragment() {
	vec4 there = texture(sheet, (picture + clamp(UV, 0.004, 0.996)) / 4.0);
	float ragged = texture(grain, UV * 0.3 + how.x * 7.0).a;
	float cover = there.a * smoothstep(0.0, 0.4, there.a * (0.5 + ragged) - (1.0 - left) * 0.8) * min((1.0 - left) * 7.0, 1.0) * left * left;
	vec3 light = look_sky * (0.6 + 0.55 * there.r) + look_glow * there.r * 0.5;
	// Steam is brighter than the sky behind it, but goggles would make it blinding.
	vec3 color = min(mix(vec3(2.0 - 1.25 * smoothstep(0.0, 0.3, how.y)), vec3(0.09), how.y) * light, vec3(0.8));
	// Fire below lights the first bit of thick smoke.
	color += vec3(1.0, 0.25, 0.05) * there.r * how.y * pow(left, 14.0) * 1.6;
	color = mix(look_horizon, color, exp(-away * 0.005));
	ALPHA = cover * how.z * smoothstep(1.5, 6.0, away) * (1.0 - look_heat);
	ALBEDO = color * ALPHA;
}

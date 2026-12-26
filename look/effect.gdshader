shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Whatever doesn't last: flashes, fire, smoke, dust, sparks and holes. All of it comes from one sheet of 4 x 4 pictures, see
// effects() in tools/blender/textures.py. COLOR.a is how much is left of it, and COLOR.r a random number.
#include "res://look/look.gdshaderinc"

uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;
// The first of its pictures, and how many there are to pick from.
uniform float first = 4.0;
uniform float pictures = 1.0;
// What burns shines this much. Smoke doesn't, and takes its light from the sky.
uniform float heat = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
// How much of what's behind it disappears.
uniform float hides = 1.0;
// It lies on something, instead of facing the camera.
uniform bool is_flat = false;
// How far it turns while it lasts, and how much it falls apart.
uniform float turns = 0.0;
// Which way up it starts: anything goes for sparks, but smoke is lit from above.
uniform float tilts = 6.3;
uniform float dissolves = 1.0;
// How evenly light falls on it. Thin smoke has neither dark spots nor bright ones.
uniform float even = 0.0;
// It gets thin over so many metres above the ground, or its pictures would end in a straight line there. COLOR.g is how far
// the ground is below the middle.
uniform float lifts = 0.0;
// It shines white, instead of like fire.
uniform bool is_white = false;

varying flat vec2 picture;
varying flat float left;
varying flat float random;
varying flat float away;
varying float above;

void vertex() {
	random = COLOR.r;
	left = COLOR.a;
	float which = first + min(floor(random * pictures), pictures - 1.0);
	picture = vec2(mod(which, 4.0), floor(which / 4.0));
	vec3 middle = MODEL_MATRIX[3].xyz;
	away = distance(CAMERA_POSITION_WORLD, middle);
	if (!is_flat) {
		float turn = (fract(random * 17.0) - 0.5) * tilts + turns * (1.0 - left) * (random > 0.5 ? 1.0 : -1.0);
		vec2 at = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * length(MODEL_MATRIX[0].xyz);
		POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(middle, 1.0) + vec4(at, 0.0, 0.0));
		above = COLOR.g + dot(at, vec2(INV_VIEW_MATRIX[0].y, INV_VIEW_MATRIX[1].y));
	}
}

void fragment() {
	vec4 there = texture(sheet, (picture + clamp(UV, 0.004, 0.996)) / 4.0);
	float ragged = texture(grain, UV * 0.3 + random * 7.0).a;
	float thin = there.a * (0.5 + ragged) - (1.0 - left) * dissolves;
	float cover = there.a * smoothstep(0.0, 0.3, thin) * min(left * 3.0, 1.0);
	if (lifts > 0.0) {
		cover *= smoothstep(0.0, lifts, above + (ragged - 0.5) * lifts);
	}
	if (heat > 0.0) {
		// From dark red over orange to nearly white.
		float hot = there.r * mix(1.0, left, 0.6);
		vec3 fire = is_white ? vec3(hot) : vec3(hot * 1.5, hot * hot * 0.95, hot * hot * hot * 0.6);
		ALBEDO = fire * tint * heat * cover;
		ALPHA = cover * hides * (1.0 - 0.7 * hot);
	} else {
		float lit = mix(there.r, 0.6, even);
		vec3 light = look_sky * (0.35 + lit) + look_glow * lit * 0.6 + look_ground * 0.4;
		vec3 color = tint * mix(lit, 1.0, is_flat ? 0.0 : 0.35) * light;
		color = mix(look_horizon, color, exp(-away * 0.005));
		ALPHA = cover * hides * (1.0 - look_heat);
		ALBEDO = color * ALPHA;
	}
}

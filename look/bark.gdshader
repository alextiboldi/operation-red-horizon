shader_type spatial;
render_mode cull_disabled;
// Dead trees, thorns and what's left of their leaves. Bark has a UV.x above 0, and cut-outs from look/leaves.webp are
// below it. COLOR.a is how far the wind moves a corner.
#include "res://look/look.gdshaderinc"

uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 tint;
varying float is_leaf;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 root = MODEL_MATRIX[3].xyz;
	float gust = sin(TIME * 0.9 + root.x * 0.31 + root.z * 0.23) + 0.5 * sin(TIME * 2.3 + root.x) + 0.25 * sin(TIME * 5.1 + at.y * 3.0 + at.x * 2.0);
	VERTEX.xz += vec2(0.8, 0.35) * gust * COLOR.a * 0.14;
	tint = pow(COLOR.rgb, vec3(2.2));
	is_leaf = step(UV.x, -0.0001);
}

void fragment() {
	vec4 rough_bark = texture(grain, UV * vec2(1.0, 0.22));
	vec4 fine = texture(grain, UV * vec2(3.0, 0.9));
	vec4 shred = texture(leaves, UV);
	float is_cut_out = step(0.5, is_leaf);
	vec2 slope = ((rough_bark.rg * 2.0 - 1.0) * 2.6 + (fine.rg * 2.0 - 1.0) * 1.1) * (1.0 - is_cut_out);
	vec3 normal = normalize((FRONT_FACING ? NORMAL : -NORMAL) + (TANGENT * slope.x - BINORMAL * slope.y));
	vec3 facing = normalize((INV_VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	float cracks = smoothstep(0.3, 0.62, rough_bark.b * 0.6 + fine.b * 0.4);
	vec3 color = tint * mix(vec3(mix(0.4, 1.3, cracks)), shred.rgb * 1.5, is_cut_out);
	// Leaves are as cold as the air, so a thermal sight looks right through them.
	ALPHA = mix(1.0, shred.a * (1.0 - look_heat), is_cut_out);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	float snow = look_snow * smoothstep(0.1, 0.5, facing.y + (fine.b - 0.5) * 0.4);
	color = mix(color, vec3(0.5, 0.56, 0.64), snow);
	NORMAL = normal;
	ALBEDO = color * (1.0 - 0.35 * look_wet);
	ROUGHNESS = mix(0.92, 0.45, look_wet);
	// Light comes through thin leaves.
	BACKLIGHT = color * 0.6 * is_cut_out;
	IRRADIANCE = vec4(light_from_sky(facing, 0.0), 1.0);
	RADIANCE = vec4(light_from_sky(facing, 0.0) * 0.5, 1.0);
}

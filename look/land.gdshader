shader_type spatial;
// The ground. Its corners carry a tint, and how much rock, road, mud and other soil there is.
#include "res://look/look.gdshaderinc"

uniform sampler2DArray paint : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray relief : filter_linear_mipmap_anisotropic, repeat_enable;
// The layer that lies everywhere, and the one that shows through it here and there: 0 ash, 1 rock, 2 road, 3 snow, 4 mud.
uniform float base = 0.0;
uniform float other = 4.0;

varying vec3 world;
varying vec3 tint;
varying vec4 also;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tint = pow(COLOR.rgb, vec3(2.2));
	also = vec4(UV, UV2);
}

void fragment() {
	vec3 face = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float away = length(VERTEX);
	vec4 big = texture(grain, world.xz * 0.017);
	vec4 mid = texture(grain, world.zx * 0.094);
	float ragged = (mid.a - 0.5) * 0.75 + (big.b - 0.5) * 0.35;

	// The strongest of what lies on the base.
	float layer = 1.0;
	float most = also.x;
	if (also.y > most) { most = also.y; layer = 2.0; }
	if (also.z > most) { most = also.z; layer = 4.0; }
	if (also.w > most) { most = also.w; layer = other; }
	float over = smoothstep(0.36, 0.64, most + ragged);

	// Rock is painted on from the side, where it's steep. Mind the seams: these are the true slopes of both ways to look.
	bool is_steep = layer == 1.0 && face.y < 0.8;
	bool from_x = abs(face.x) > abs(face.z);
	vec2 top = world.xz;
	vec2 side = from_x ? vec2(world.z, -world.y) : vec2(world.x, -world.y);
	vec3 dx = dFdx(world);
	vec3 dy = dFdy(world);
	vec2 side_dx = from_x ? vec2(dx.z, -dx.y) : vec2(dx.x, -dx.y);
	vec2 side_dy = from_x ? vec2(dy.z, -dy.y) : vec2(dy.x, -dy.y);
	vec2 at = is_steep ? side : top;
	// Mountains far away would show the same few metres of rock over and over.
	float wide = is_steep && away + ragged * 70.0 > 80.0 ? 17.0 : 4.0;
	vec4 coat = textureGrad(paint, vec3(top / 3.4, base), dx.xz / 3.4, dy.xz / 3.4);
	vec4 shape = textureGrad(relief, vec3(top / 3.4, base), dx.xz / 3.4, dy.xz / 3.4);
	vec4 coat_2 = textureGrad(paint, vec3(at / wide, layer), (is_steep ? side_dx : dx.xz) / wide, (is_steep ? side_dy : dy.xz) / wide);
	vec4 shape_2 = textureGrad(relief, vec3(at / wide, layer), (is_steep ? side_dx : dx.xz) / wide, (is_steep ? side_dy : dy.xz) / wide);

	vec2 slope = shape.rg * 2.0 - 1.0;
	vec2 slope_2 = shape_2.rg * 2.0 - 1.0;
	vec3 bend = vec3(slope.x, 0.0, slope.y);
	vec3 bend_2 = is_steep ? (from_x ? vec3(0.0, -slope_2.y, slope_2.x) : vec3(slope_2.x, -slope_2.y, 0.0)) : vec3(slope_2.x, 0.0, slope_2.y);
	vec3 color = mix(coat.rgb * tint, coat_2.rgb * mix(vec3(1.0), tint, 0.5), over);
	float rough = mix(shape.b, shape_2.b, over);
	bend = mix(bend, bend_2, over);
	color *= 0.62 + 0.42 * big.a + 0.36 * mid.a;

	// Water stands in the low places of roads and mud all year round, and everywhere when it rains.
	float level = smoothstep(0.965, 0.992, face.y);
	float trodden = max(also.y, also.z);
	float holds = trodden * 0.2 + look_wet * 0.17 - 0.07 - base * 0.02 - 0.12 * (1.0 - trodden) * (1.0 - look_wet);
	float pool = level * smoothstep(0.58, 0.68, big.a * 0.45 + mid.a * 0.5 + holds);
	float damp = level * smoothstep(0.5, 0.66, big.a * 0.45 + mid.a * 0.5 + holds);
	float wet = max(damp * 0.8, look_wet * (1.0 - look_snow));
	color *= 1.0 - 0.45 * wet;
	rough = mix(rough, 0.3, wet * 0.6);
	color = mix(color, color * 0.55, pool);
	rough = mix(rough, mix(0.03, 0.2, look_snow), pool);
	bend *= 1.0 - pool;
	if (look_detail > 0.5 && look_wet > 0.02) {
		// Rings where drops fall.
		vec2 cell = floor(top * 3.0);
		vec2 in_cell = fract(top * 3.0) - 0.5;
		float when = fract(TIME * 1.3 + fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453));
		float ring = length(in_cell) - when * 0.45;
		bend.xz += pool * look_wet * normalize(in_cell + 0.0001) * sin(clamp(ring * 40.0, -3.14, 3.14)) * (1.0 - when) * 0.3 * (1.0 - smoothstep(8.0, 20.0, away));
	}

	vec3 facing = normalize(face + bend);
	vec3 looking = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float indoors = near_indoors(away);
	NORMAL = normalize((VIEW_MATRIX * vec4(facing, 0.0)).xyz);
	ALBEDO = color;
	ROUGHNESS = rough;
	IRRADIANCE = vec4(light_from_sky(facing, indoors), 1.0);
	vec3 mirror = mirrored(reflect(-looking, facing), rough, indoors);
	RADIANCE = vec4(mirror, 1.0);
	// More than water really does, or the puddles are holes in the ground at night.
	EMISSION = mirror * pool * 0.22;
}

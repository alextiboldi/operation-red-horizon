// Buildings, machines, weapons and people. The colour of a corner is its paint, and its alpha says which layer of the
// kit it's made of: 0.05 for each layer, and 0.5 more for what's indoors. Without an alpha it's concrete.
// UV2 is only there on walls: how far a corner is from the middle of its face, in metres. That's how their edges get
// round and chipped without a single extra triangle.
#include "res://look/look.gdshaderinc"

uniform sampler2DArray paint : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray relief : filter_linear_mipmap_anisotropic, repeat_enable;
// How much of the weather gets to it.
uniform float exposed = 1.0;
uniform float glows = 2.6;
// How well somebody looks after it: 1 is without dirt and bare spots.
uniform float clean = 0.0;
// Light from behind that catches the edges of people, so they stand out from what's behind them, and a bit from
// everywhere for their black suits.
uniform float rim = 0.0;
// 1 for people, who are the only ones that a thermal sight shows in this red. ui/night_vision.gdshader makes it white.
uniform float warmth = 0.0;
// How far around the camera it can't be seen, and from where on it's whole. The hands on a weapon at the eye have to be.
uniform vec2 fades_m = vec2(0.24, 0.27);

const float BEVEL_M = 0.022;

varying flat float layer;
varying flat float inside;
varying flat vec2 half_size;
varying vec3 tint;
varying vec3 world;

void vertex() {
	float code = floor(COLOR.a * 20.0 + 0.5);
	float is_plain = step(19.5, code);
	inside = step(9.5, code) * (1.0 - is_plain);
	layer = (code - 10.0 * inside) * (1.0 - is_plain);
	tint = pow(COLOR.rgb, vec3(2.2));
	half_size = abs(UV2);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float away = length(VERTEX);
#ifdef FADES
	float dither = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
	if (smoothstep(fades_m.x, fades_m.y, away) <= dither) {
		discard;
	}
#endif
	vec4 coat = texture(paint, vec3(UV, layer));
	vec4 shape = texture(relief, vec3(UV, layer));
	float light = clamp(shape.a * 2.0 - 1.0, 0.0, 1.0);
	float metal = clamp((shape.a - 0.2) / 0.3, 0.0, 1.0) * (1.0 - step(0.53, shape.a));
	float is_wall = step(0.001, half_size.x);
	vec4 big = texture(grain, vec2(world.x + world.z * 0.71, world.y + world.z * 0.37) * 0.043);
	// Someone has painted over the worst here and there, or a long wall would show the same spots over and over.
	float painted = clamp(coat.a * 2.0 - 1.0, 0.0, 1.0);
	float anew = is_wall * step(layer, 5.5) * (1.0 - smoothstep(0.42, 0.64, big.b)) * 0.85;
	coat.rgb = mix(coat.rgb, vec3(0.74), anew * (1.0 - painted));
	painted = max(painted, anew);
	// The textures are a bit darker than white, which this makes up for.
	vec3 color = coat.rgb * mix(vec3(1.0), tint * 1.45, max(painted, clean * (1.0 - step(6.5, layer) * step(layer, 8.5))));
	float rough = shape.b;
	vec2 slope = shape.rg * 2.0 - 1.0;
	float open = 1.0;
	vec3 face = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);

	if (is_wall > 0.5) {
		// Metres to the nearest edges. Faces without edges are huge.
		vec2 edge = half_size - abs(UV2) + step(500.0, half_size) * 100.0;
		float nearest = min(edge.x, edge.y);
		slope += sign(UV2) * (1.0 - smoothstep(0.0, BEVEL_M, edge)) * 0.75;
		float chipped = smoothstep(0.62, 0.76, big.b * 0.5 + (1.0 - smoothstep(0.0, 0.07, nearest)) * 0.42 + shape.b * 0.12);
		// Bare edges are brighter than the paint, but on black armour they aren't white.
		color = mix(color, coat.rgb * (0.17 + 0.42 * min(max(tint.r, max(tint.g, tint.b)) * 3.0, 1.0)), chipped * 0.75);
		// Darker where two walls or a wall and the floor meet, and dirtier close to the ground.
		float upright = 1.0 - smoothstep(0.3, 0.6, abs(face.y));
		float low = half_size.y - UV2.y;
		open = mix(1.0, mix(0.52, 1.0, smoothstep(0.0, 0.55, low)), upright);
		open *= mix(1.0, mix(0.6, 1.0, smoothstep(0.0, 0.9, nearest)), inside);
		float dirt = upright * (1.0 - smoothstep(0.1, 1.3, low + (big.b - 0.5) * 1.2));
		color *= 1.0 - dirt * 0.4;
		// No two panels are alike.
		color *= 0.72 + 0.56 * big.a;
		rough = clamp(rough + (big.b - 0.5) * 0.24, 0.05, 1.0);
	}
	if (look_detail > 0.5) {
		vec4 fine = texture(grain, UV * mix(3.0, 7.0, is_wall));
		slope += (fine.rg * 2.0 - 1.0) * 0.55;
		rough = clamp(rough + (fine.b - 0.5) * 0.2, 0.05, 1.0);
	}
	float indoors = max(inside, near_indoors(away));

	// Rain makes things dark and shiny, stands on what's flat, and snow lies on it.
	float weather = exposed * (1.0 - indoors);
	float flat_ = smoothstep(0.75, 0.97, face.y);
	float wet = look_wet * weather;
	float pool = wet * flat_ * is_wall * smoothstep(0.5, 0.58, big.a);
	color *= 1.0 - 0.42 * wet * (1.0 - metal) * (1.0 - light);
	rough = mix(rough, 0.16, wet * (0.35 + 0.3 * flat_));
	rough = mix(rough, 0.04, pool);
	slope *= 1.0 - pool;
	float snow = look_snow * weather * smoothstep(0.42, 0.66, face.y + (big.b - 0.5) * 0.7);
	color = mix(color, vec3(0.5, 0.56, 0.64), snow);
	rough = mix(rough, 0.75, snow);
	metal *= 1.0 - snow;

	vec3 normal = normalize(TANGENT * slope.x - BINORMAL * slope.y + NORMAL * sqrt(max(1.0 - dot(slope, slope), 0.04)));
	vec3 facing = normalize((INV_VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	vec3 looking = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);

	NORMAL = normal;
	ALBEDO = color * (1.0 - light * 0.7);
	METALLIC = metal;
	ROUGHNESS = rough;
	EMISSION = tint * light * glows * (1.0 - snow) + rim * (1.0 - 0.7 * indoors) * ((look_horizon + look_sky * 0.16) * pow(1.0 - max(dot(normal, VIEW), 0.0), 2.6) + (look_sky * 0.3 + 0.3) * (min(color, vec3(0.08)) + 0.06) * 2.6);
	IRRADIANCE = vec4(light_from_sky(facing, indoors) * open, 1.0);
	RADIANCE = vec4(mirrored(reflect(-looking, facing), rough, indoors) * open, 1.0);
	if (look_heat * warmth > 0.5) {
		ALBEDO = vec3(0.0);
		METALLIC = 0.0;
		SPECULAR = 0.0;
		ROUGHNESS = 1.0;
		EMISSION = vec3(0.3 + 0.7 * max(dot(normal, VIEW), 0.0), 0.0, 0.0);
		RADIANCE = vec4(0.0, 0.0, 0.0, 1.0);
	}
}

shader_type canvas_item;
// What a weapon hangs in front of in the gunsmith: a lit wall behind glass, with a scale below it.

uniform vec2 size_px = vec2(600.0, 240.0);
// How many metres fit into the width.
uniform float wide_m = 1.55;

const vec3 INK = vec3(0.027, 0.035, 0.043);
const vec3 STEEL = vec3(0.3, 0.35, 0.37);
const vec3 BONE = vec3(0.91, 0.93, 0.9);
const vec3 SIGNAL = vec3(1.0, 0.27, 0.15);
const float CUT_PX = 22.0;

void fragment() {
	vec2 at = UV * size_px;
	vec2 from_end = size_px - at;
	// The same cut corners as every panel has.
	float corner = min(from_end.x + at.y, at.x + from_end.y) - CUT_PX;
	float edge = min(min(min(at.x, at.y), min(from_end.x, from_end.y)), corner * 0.7071);
	vec2 middle = (UV - vec2(0.5, 0.46)) * vec2(1.9, 1.7);
	float light = exp(-dot(middle, middle) * 1.7);
	vec3 color = mix(INK, STEEL, light * 0.85);
	vec2 cell = abs(fract((at - size_px * 0.5) / 28.0) - 0.5) * 28.0;
	color += BONE * 0.035 * light * step(13.4, max(cell.x, cell.y));
	// A line for every 10 cm, and a longer one for every half metre.
	float metres = (UV.x - 0.5) * wide_m;
	float to_line = abs(fract(metres * 10.0 + 0.5) - 0.5) / 10.0 * size_px.x / wide_m;
	float is_long = step(abs(fract(metres * 2.0 + 0.5) - 0.5), 0.02);
	float ruler = step(to_line, 0.6) * step(from_end.y - 12.0, mix(5.0, 11.0, is_long)) * step(12.0, from_end.y);
	color = mix(color, mix(BONE, SIGNAL, is_long), ruler * 0.6 * smoothstep(0.5, 0.42, abs(UV.x - 0.5)));
	color = mix(color, BONE, (1.0 - smoothstep(0.6, 1.4, edge)) * 0.2);
	COLOR = vec4(color, 0.94 * smoothstep(0.0, 1.0, edge));
}

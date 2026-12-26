shader_type canvas_item;
// The border region from a satellite: contour lines, the city's lights, and the side that Red Horizon holds.

uniform vec2 size = vec2(800.0, 600.0);

const vec3 PALE = vec3(0.62, 0.9, 0.86);
const vec3 RED = vec3(1.0, 0.27, 0.15);

float chance(vec2 at) {
	return fract(sin(dot(at, vec2(127.1, 311.7))) * 43758.5453);
}

float smooth_noise(vec2 at) {
	vec2 cell = floor(at);
	vec2 part = fract(at);
	part = part * part * (3.0 - 2.0 * part);
	return mix(mix(chance(cell), chance(cell + vec2(1.0, 0.0)), part.x),
			mix(chance(cell + vec2(0.0, 1.0)), chance(cell + vec2(1.0, 1.0)), part.x), part.y);
}

float height(vec2 at) {
	// Mountains in the north, a valley through the south.
	float high = 0.0;
	float share = 0.5;
	vec2 place = at * 3.2 + vec2(3.7, 1.9);
	for (int i = 0; i < 4; i++) {
		high += smooth_noise(place) * share;
		place = place * 2.03 + vec2(11.3, 7.1);
		share *= 0.5;
	}
	return high + 0.55 * exp(-9.0 * (at.y - 0.12) * (at.y - 0.12)) - 0.22 * exp(-40.0 * pow(at.y - 0.78 - 0.08 * sin(at.x * 5.0), 2.0));
}

float line(float value, float thickness) {
	float wide = fwidth(value);
	return 1.0 - smoothstep(0.0, wide * thickness, abs(fract(value - 0.5) - 0.5));
}

// Streets and lit blocks, denser toward the middle of the city.
float city(vec2 at, vec2 middle, float reach) {
	float near = 1.0 - smoothstep(0.0, reach, length((at - middle) * vec2(1.0, 1.35)) + 0.12 * (smooth_noise(at * 9.0) - 0.5));
	vec2 turned = mat2(vec2(0.94, 0.34), vec2(-0.34, 0.94)) * at * 74.0;
	vec2 part = abs(fract(turned) - 0.5);
	float block = step(max(part.x, part.y), 0.34);
	float lit = step(1.0 - near * 0.85, chance(floor(turned)));
	float avenue = max(line(turned.x / 8.0, 1.4), line(turned.y / 8.0, 1.4)) * smoothstep(0.1, 0.5, near);
	return block * lit * (0.35 + 0.65 * chance(floor(turned) + 9.0)) + avenue * 0.6;
}

void fragment() {
	vec2 at = UV * vec2(size.x / size.y, 1.0);
	float high = height(at);
	float slope = height(at + vec2(0.004, 0.004)) - high;
	vec3 color = mix(vec3(0.02, 0.032, 0.038), vec3(0.085, 0.115, 0.115), smoothstep(0.2, 1.05, high));
	color *= 1.0 - clamp(slope * 14.0, -0.45, 0.45);
	color += PALE * (0.06 * line(high * 22.0, 1.3) + 0.11 * line(high * 4.4, 1.6));
	// Theirs begins at a front that wanders from north to south.
	float front = UV.x - 0.33 - 0.07 * sin(UV.y * 7.0) - 0.1 * (smooth_noise(at * 4.0) - 0.5);
	float theirs = smoothstep(0.0, 0.02, front);
	float hatch = smoothstep(0.42, 0.5, abs(fract((UV.x * size.x + UV.y * size.y) / 11.0) - 0.5));
	color += RED * (0.07 + 0.1 * hatch) * theirs;
	float lights = city(at, vec2(size.x / size.y * 0.8, 0.52), 0.42) + city(at, vec2(size.x / size.y * 0.52, 0.93), 0.24);
	color += mix(PALE, vec3(1.0, 0.45, 0.2), theirs) * lights * 0.42;
	color += RED * (1.0 - smoothstep(0.0, fwidth(front) * 2.2, abs(front)));
	color += RED * 0.22 * exp(-abs(front) * 26.0);
	// A sweep that passes every few seconds.
	float sweep = fract(TIME * 0.07) * 1.4 - 0.2;
	color += PALE * 0.09 * exp(-max(sweep - UV.x, 0.0) * 22.0) * step(UV.x, sweep);
	vec2 grid = abs(fract(UV * vec2(8.0, 6.0) + 0.5) - 0.5) / fwidth(UV * vec2(8.0, 6.0));
	color += PALE * 0.08 * (1.0 - smoothstep(0.0, 1.0, min(grid.x, grid.y)));
	float edge = max(abs(UV.x - 0.5), abs(UV.y - 0.5)) * 2.0;
	color *= 1.0 - 0.45 * smoothstep(0.7, 1.0, edge);
	COLOR = vec4(color, 1.0);
}

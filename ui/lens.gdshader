shader_type canvas_item;
// What frames the view through digital binoculars, 0, a drone's camera, 1, a scope, 2, or a scope that doesn't magnify, 3.

uniform float kind = 0.0;
uniform vec2 size = vec2(1280.0, 720.0);
// What a jammer leaves of the picture: 0 is all of it, and 1 next to nothing.
uniform float noise = 0.0;

const vec3 INK = vec3(0.01, 0.014, 0.018);
const vec3 PALE = vec3(0.72, 0.95, 0.9);

// 1 inside a line of this width.
float line(float off, float wide) {
	return 1.0 - smoothstep(wide * 0.5, wide * 0.5 + 1.2 / size.y, abs(off));
}

// Four corners of a frame that's this large from its middle.
float corners(vec2 at, vec2 half_size, float arm) {
	vec2 off = abs(at);
	float pixel = 1.6 / size.y;
	float sides = line(off.x - half_size.x, pixel) * step(half_size.y - arm, off.y) * step(off.y, half_size.y);
	float ends = line(off.y - half_size.y, pixel) * step(half_size.x - arm, off.x) * step(off.x, half_size.x);
	return max(sides, ends);
}

float random(vec2 at) {
	return fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 at = (UV - 0.5) * size / size.y;
	float pixel = 1.0 / size.y;
	vec2 off = abs(at);
	float dark = 0.0;
	float bright = 0.0;
	if (kind < 1.5) {
		bool is_drone = kind > 0.5;
		// Binoculars have a mask of their own shape: a wide window with its corners cut off.
		vec2 window = vec2(0.68, 0.4);
		float outside = max(max(off.x - window.x, off.y - window.y), (off.x + off.y - window.x - window.y + 0.12) * 0.707);
		dark = is_drone ? smoothstep(0.5, 1.05, length(at)) * 0.8 : smoothstep(-0.012, 0.004, outside);
		dark = max(dark, 0.07 * step(0.5, fract(UV.y * size.y / 3.0)));
		float inside = 1.0 - smoothstep(-0.02, -0.012, outside) * (is_drone ? 0.0 : 1.0);
		bright = corners(at, is_drone ? vec2(0.44, 0.3) : vec2(0.13, 0.1), is_drone ? 0.05 : 0.024) * 0.85;
		// What's in the middle, with a gap to see through.
		bright = max(bright, max(line(at.y, pixel * 1.4) * step(0.012, off.x) * step(off.x, 0.032), line(at.x, pixel * 1.4) * step(0.012, off.y) * step(off.y, 0.032)));
		// A scale along the lower edge.
		float notch = abs(fract(at.x * 40.0) - 0.5) / 40.0;
		bool is_tenth = mod(floor(at.x * 40.0), 5.0) < 0.5;
		bright = max(bright, line(notch, pixel * 1.4) * step(off.x, 0.32) * step(0.335, at.y) * step(at.y, is_tenth ? 0.355 : 0.345) * 0.7);
		bright *= inside;
	} else if (kind > 2.5) {
		// With both eyes open, there's nothing around the glass but a thin ring.
		dark = max(1.0 - smoothstep(0.006, 0.01, abs(length(at) - 0.3)), smoothstep(0.27, 0.3, length(at)) * step(length(at), 0.3) * 0.4) * 0.8;
		bright = max(1.0 - smoothstep(0.0035, 0.005, length(at)), line(length(at) - 0.03, pixel * 1.8) * step(0.012, min(off.x, off.y)) * 0.8);
	} else {
		// Thin lines that cross on the target, and thick posts that lead the eye there.
		float thin = max(line(at.x, pixel * 1.3) * step(off.y, 0.2), line(at.y, pixel * 1.3) * step(off.x, 0.2)) * step(0.006, length(at));
		float posts = max(line(at.x, 0.007) * step(0.2, off.y), line(at.y, 0.007) * step(0.2, off.x));
		// Marks below the middle, for a target that's further away than the sights are set to.
		float marks = step(off.x, 0.012) * line(mod(at.y, 0.05) - 0.025, pixel * 1.3) * step(0.02, at.y) * step(at.y, 0.18);
		float rim = smoothstep(0.455, 0.465, length(at));
		float shadow = smoothstep(0.34, 0.46, length(at)) * 0.6;
		dark = max(max(max(thin, posts), marks) * 0.92, max(rim, shadow));
		// The middle glows, and so does a thin ring around the glass.
		bright = max(1.0 - smoothstep(0.0022, 0.0034, length(at)), line(length(at) - 0.452, pixel * 1.6) * 0.25);
	}
	if (noise > 0.0) {
		// Grain that's different 20 times a second, and rows that are torn right across for a moment. The whole picture never gets
		// brighter or darker at once, because that would flicker.
		float moment = mod(floor(TIME * 20.0), 61.0);
		float grain = random(floor(UV * size / 3.0) + moment * vec2(3.0, 7.0));
		float row = random(vec2(floor(UV.y * 48.0), floor(moment / 3.0)));
		float lost = noise * mix(0.55, 0.95, max(step(1.0 - noise * 0.5, row), noise * noise));
		dark = max(dark, lost);
		bright = max(bright * (1.0 - lost), grain * grain * lost * 0.55);
	}
	vec3 paint = kind > 1.5 ? mix(vec3(1.0, 0.24, 0.12), PALE, step(0.1, length(at))) : PALE;
	COLOR = vec4(mix(INK, paint, bright), max(dark, bright));
}

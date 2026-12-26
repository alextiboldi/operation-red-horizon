shader_type canvas_item;
// Darkens the picture behind a menu: all of it at 1, and only the left side at 0.

uniform float whole : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float side = 0.88 * (1.0 - smoothstep(0.02, 0.66, UV.x));
	float low = 0.5 * smoothstep(0.72, 1.0, UV.y);
	float corner = 0.4 * smoothstep(0.5, 1.1, length((UV - 0.5) * vec2(1.5, 1.2)));
	float lines = 0.05 * step(0.5, fract(FRAGCOORD.y / 4.0));
	COLOR = vec4(0.02, 0.027, 0.034, mix(max(max(side, low), corner), 0.76 + lines + corner * 0.4, whole));
}

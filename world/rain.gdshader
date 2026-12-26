shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Streaks in a box around the camera, or flakes. The box moves along, but the drops stay where they are in the world.

uniform vec3 box = vec3(26.0, 16.0, 26.0);
uniform float speed = 15.0;
uniform float amount = 1.0;
uniform float snow = 0.0;
uniform float wind = 0.0;
// Ash instead of snow: small, dark, and some of it still glowing.
uniform float embers = 0.0;
uniform vec3 color : source_color = vec3(0.72, 0.78, 0.84);

varying float strength;
varying float heat;

void vertex() {
	vec3 drop = MODEL_MATRIX[3].xyz * box;
	float own = 0.85 + 0.3 * INSTANCE_CUSTOM.x;
	drop.y -= TIME * mix(speed, mix(1.5, 0.35, embers), snow) * own;
	// Flakes drift with the wind, and swing as they fall.
	drop.xz += snow * (TIME * wind * vec2(5.0, 1.6) * own + 0.35 * sin(vec2(1.1, 0.9) * TIME + 40.0 * INSTANCE_CUSTOM.xy));
	vec3 at = mod(drop - CAMERA_POSITION_WORLD, box) - box * 0.5;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), at + vec3(0.001)));
	vec3 streak = side * VERTEX.x * 0.011 + vec3(0.06, 1.0, 0.03) * VERTEX.y * 0.55;
	vec3 flake = (side * VERTEX.x + vec3(0.0, VERTEX.y, 0.0)) * mix(0.045, 0.026, embers) * own;
	vec3 corner = at + mix(streak, flake, snow);
	strength = step(INSTANCE_CUSTOM.y, amount) * (1.0 - smoothstep(6.0, 13.0, length(at))) * smoothstep(0.4, 1.4, length(at));
	heat = embers * step(0.86, fract(INSTANCE_CUSTOM.x * 7.0)) * (0.6 + 0.4 * sin(TIME * 5.0 + INSTANCE_CUSTOM.x * 60.0));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(corner + CAMERA_POSITION_WORLD, 1.0);
}

void fragment() {
	ALBEDO = mix(color, vec3(3.6, 0.9, 0.16), heat);
	ALPHA = strength * mix(0.34, 0.9 * (1.0 - smoothstep(0.25, 0.5, length(UV - 0.5))), snow);
}

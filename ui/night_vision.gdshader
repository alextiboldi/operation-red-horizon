shader_type canvas_item;
// Turns the picture into what goggles show that fuse two sensors: pale light for everything there is, and orange for
// whatever glows red or warm by itself. Or into what a thermal sight shows: people are white, and everything else is dim.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform bool is_thermal = false;

float grain(vec2 at) {
	return fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 seen = textureLod(screen, SCREEN_UV, 0.0).rgb;
	vec2 next = SCREEN_PIXEL_SIZE * 1.5;
	vec3 across = textureLod(screen, SCREEN_UV + vec2(next.x, 0.0), 0.0).rgb;
	vec3 below = textureLod(screen, SCREEN_UV + vec2(0.0, next.y), 0.0).rgb;
	const vec3 WEIGHTS = vec3(0.3, 0.55, 0.15);
	float light = dot(seen, WEIGHTS);
	float warm = clamp((seen.r - max(seen.g, seen.b) * 1.25) * 2.6, 0.0, 1.0);
	float hot = clamp((seen.r - max(seen.g, seen.b)) * 1.4, 0.0, 1.0);
	float rims = (abs(light - dot(across, WEIGHTS)) + abs(light - dot(below, WEIGHTS))) * 1.1;
	light = pow(light, 0.78) * 1.2 + rims;
	light += (grain(floor(FRAGCOORD.xy / 2.0) + floor(TIME * 24.0)) - 0.5) * 0.06;
	vec2 at = (UV - 0.5) * vec2(1.35, 1.0);
	float rim = 1.0 - smoothstep(0.42, 0.78, length(at)) * 0.85;
	rim *= 0.965 + 0.035 * sin(FRAGCOORD.y * 1.6);
	vec3 pale = mix(vec3(0.1, 0.42, 0.44), vec3(0.86, 1.0, 0.95), clamp(light, 0.0, 1.0));
	COLOR = vec4(mix(pale * light, vec3(1.0, 0.45, 0.12) * (light + 0.25), warm) * rim, 1.0);
	if (is_thermal) {
		COLOR.rgb = mix(vec3(0.05, 0.06, 0.08) + vec3(0.2, 0.23, 0.27) * light, vec3(1.0, 0.97, 0.92) * (0.35 + 0.65 * hot), smoothstep(0.08, 0.3, hot)) * rim;
	}
}

shader_type canvas_item;
// The photo of a level as a satellite's map: cold colors, edges that stand out, and a grid.

// How many metres are shown, and what's in the middle.
uniform float wide_m = 220.0;
uniform vec2 middle_m = vec2(0.0);
// Which part of the photo that is: where it starts, and how much of it.
uniform vec3 part = vec3(0.0, 0.0, 1.0);

const vec3 WEIGHTS = vec3(0.35, 0.5, 0.15);

void fragment() {
	vec2 next = TEXTURE_PIXEL_SIZE * 1.5;
	vec2 at = part.xy + UV * part.z;
	float light = dot(texture(TEXTURE, at).rgb, WEIGHTS);
	float slope = dot(texture(TEXTURE, at + next).rgb - texture(TEXTURE, at - next).rgb, WEIGHTS);
	float rim = abs(light - dot(texture(TEXTURE, at + vec2(next.x, 0.0)).rgb, WEIGHTS)) + abs(light - dot(texture(TEXTURE, at + vec2(0.0, next.y)).rgb, WEIGHTS));
	light = clamp(light * 1.5 - 0.06 + slope * 0.5, 0.0, 1.0);
	vec3 color = mix(vec3(0.02, 0.035, 0.042), vec3(0.2, 0.33, 0.34), smoothstep(0.0, 0.5, light));
	color = mix(color, vec3(0.72, 0.82, 0.78), smoothstep(0.42, 1.0, light));
	color += vec3(0.4, 0.75, 0.7) * smoothstep(0.03, 0.22, rim) * 0.35;
	// Every 20 m a thin line, and every 100 m from the middle a stronger one.
	vec2 metres = (UV - 0.5) * wide_m + middle_m;
	vec2 fine = fwidth(metres);
	vec2 thin = 1.0 - smoothstep(vec2(0.0), fine * 1.1, abs(fract(metres / 20.0 + 0.5) - 0.5) * 20.0);
	vec2 thick = 1.0 - smoothstep(vec2(0.0), fine * 1.4, abs(fract(metres / 100.0 + 0.5) - 0.5) * 100.0);
	color += vec3(0.62, 0.9, 0.86) * (max(thin.x, thin.y) * 0.07 + max(thick.x, thick.y) * 0.13);
	float edge = max(abs(UV.x - 0.5), abs(UV.y - 0.5)) * 2.0;
	COLOR = vec4(color * 0.72 * (1.0 - 0.4 * smoothstep(0.7, 1.0, edge)), 1.0);
}

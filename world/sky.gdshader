shader_type sky;
// Smog in two layers that drift over each other, a sun or moon that barely gets through, stars where there's a hole in
// it, and the city on the horizon.

uniform vec3 top : source_color = vec3(0.35, 0.26, 0.23);
uniform vec3 horizon : source_color = vec3(0.74, 0.44, 0.27);
uniform vec3 glow : source_color = vec3(1.0, 0.8, 0.55);
// What the city's lights do to the smog above it.
uniform vec3 city : source_color = vec3(1.0, 0.42, 0.2);
uniform vec3 to_light = vec3(0.3, 0.8, 0.5);
uniform float disc = 1.0;
uniform float stars = 0.0;
uniform float clouds = 0.35;
// How much the lights of the city show, from 0 to 1, and how much haze is between here and there.
uniform float lights = 0.3;
uniform float veil = 0.5;
uniform float row = 0.0;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
// Four strips, one below the other. Red: how much light falls on it, green: windows, blue: how near it is, alpha: how
// much of the sky it hides.
uniform sampler2D skyline : repeat_enable, filter_linear;

// Lights that cross the sky in two lanes, one each way.
float traffic(vec3 way) {
	float slope = way.y / max(length(way.xz), 0.001);
	float all = 0.0;
	for (int lane = 0; lane < 2; lane++) {
		float along = atan(way.x, -way.z) / TAU * 90.0 + TIME * (lane == 0 ? 0.045 : -0.03);
		float who = fract(sin((floor(along) + float(lane) * 57.0) * 12.9898) * 43758.5453);
		vec2 off = vec2((fract(along) - 0.5) / 90.0 * TAU, slope - 0.2 - 0.1 * float(lane) - 0.05 * who);
		all += step(0.72, who) * exp(-dot(off, off) * 700000.0) * (0.6 + 0.4 * sin(TIME * 5.0 + who * 60.0));
	}
	return all;
}

void sky() {
	float up = EYEDIR.y;
	vec3 color = mix(horizon, top, pow(clamp(up, 0.0, 1.0), 0.6));
	float toward = max(dot(EYEDIR, normalize(to_light)), 0.0);
	color += glow * (0.5 * pow(toward, 5.0) * (1.0 - clamp(up * 1.3, 0.0, 1.0)) + 0.22 * pow(toward, 28.0));
	color += city * lights * 0.22 * exp(-max(up, 0.0) * 9.0);
	if (up > 0.0) {
		vec2 at = EYEDIR.xz / (up + 0.16);
		float low = textureLod(grain, at * 0.045 + TIME * vec2(0.0011, 0.0004), 2.0).a;
		float high = textureLod(grain, at * vec2(0.11, 0.17) + low * 0.12 - TIME * vec2(0.0007, 0.0012), 1.0).a;
		float smog = smoothstep(0.62 - clouds * 0.3, 1.05, low * 0.75 + high * 0.55) * clamp(up * 5.0, 0.0, 1.0);
		vec3 belly = mix(horizon * 0.82, glow, 0.3 * toward) + city * lights * 0.12 * (1.0 - clamp(up * 1.5, 0.0, 1.0));
		color = mix(color, mix(top * 0.7, belly, 0.35 + 0.65 * high), smog * 0.85);
		vec3 cell = floor(EYEDIR * 170.0);
		float twinkle = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		color += stars * step(0.9985, twinkle) * (1.0 - smog) * 0.45 * clamp(up * 3.0, 0.0, 1.0);
	}
	color = mix(color, glow * 1.7, disc * smoothstep(0.9990, 0.9995, toward) * 0.8);
	// The strips reach from a bit below the horizon up to a slope of 0.42.
	float high_up = (up / max(length(EYEDIR.xz), 0.001) + 0.03) / 0.45;
	if (high_up < 1.0) {
		vec2 spot = vec2(atan(EYEDIR.x, -EYEDIR.z) / TAU, (row + 1.0 - clamp(high_up, 0.004, 0.996)) * 0.25);
		vec4 there = textureLod(skyline, spot, 0.0);
		vec3 wall = mix(top * 0.16, horizon * 0.75 + glow * pow(toward, 3.0) * 0.5, there.r);
		// Smog lies thicker at its feet, and in front of what's further away.
		float hidden = clamp(veil * (1.25 - there.b * 0.75) + (1.0 - clamp(high_up * 2.6, 0.0, 1.0)) * 0.55, 0.0, 1.0);
		wall = mix(wall, color, hidden) + city * there.g * (0.25 + 1.6 * lights) * (1.0 - hidden * 0.8);
		color = mix(color, wall, there.a);
	}
	if (high_up < 1.0) {
		color += (city * 0.5 + 0.5) * traffic(EYEDIR) * (0.1 + lights) * (1.0 - veil * 0.8) * 2.0;
	}
	COLOR = color;
}

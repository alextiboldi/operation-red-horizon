shader_type spatial;
render_mode unshaded, shadows_disabled;
// Something that only shines: a lamp's glass, hot steel, a light on a mast.

uniform vec3 color : source_color = vec3(1.0);
uniform float energy = 3.2;
uniform float blinks = 0.0;

void fragment() {
	ALBEDO = color * energy * mix(1.0, smoothstep(0.62, 0.66, fract(TIME * 0.55)) + 0.05, blinks);
}

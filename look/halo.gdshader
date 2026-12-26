shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// What a light does to the haze around it: a round glow that always faces the camera, or a beam. COLOR is the light's
// colour, and its alpha is 0 for the glow. In a beam it's how much is left of it there.

global uniform float look_wet;
uniform float strength = 0.5;

varying float is_beam;
varying float seen;
// Of a beam: which way its side faces there, and where the eye is from there.
varying vec3 side;
varying vec3 to_eye;

void vertex() {
	is_beam = step(0.001, COLOR.a + UV2.x);
	if (is_beam < 0.5) {
		vec3 middle = MODEL_MATRIX[3].xyz;
		vec3 toward = normalize(CAMERA_POSITION_WORLD - middle);
		vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), toward));
		// A bit closer than the lamp, so it isn't cut in half by the wall it hangs on.
		vec3 at = middle + toward * 0.35 + right * VERTEX.x + cross(toward, right) * VERTEX.y;
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
		seen = smoothstep(0.6, 3.0, distance(CAMERA_POSITION_WORLD, middle)) * (1.0 - smoothstep(60.0, 110.0, distance(CAMERA_POSITION_WORLD, middle)));
	} else {
		vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		// A shader that places some of its corners by hand has to place all of them.
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
		// UV.x is how wide the beam is there. With that, what's between two corners points straight away from its middle.
		side = (MODEL_MATRIX * vec4(NORMAL * UV.x, 0.0)).xyz;
		to_eye = CAMERA_POSITION_WORLD - at;
		seen = smoothstep(0.5, 5.0, length(to_eye)) * COLOR.a;
	}
}

void fragment() {
	float here = 1.0;
	if (is_beam < 0.5) {
		float out_ = clamp(1.0 - length(UV - 0.5) * 2.0, 0.0, 1.0);
		here = out_ * out_ * 0.45 + pow(out_, 9.0) * 2.0;
	} else {
		// Thick in the middle, and nothing at its sides.
		here = pow(abs(dot(normalize(side), normalize(to_eye))), 2.0);
	}
	ALBEDO = COLOR.rgb * here * seen * strength * (1.0 + look_wet * 0.6);
}

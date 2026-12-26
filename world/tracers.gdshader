shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Lines of light. A copy's z axis goes from one end to the other, and the shader turns its flat side to the camera.

uniform float thick_m = 0.03;

void vertex() {
	vec3 along = MODEL_MATRIX[2].xyz;
	vec3 at = MODEL_MATRIX[3].xyz + along * VERTEX.z;
	vec3 aside = normalize(cross(along, CAMERA_POSITION_WORLD - at));
	// Far away it would be thinner than a pixel.
	float wide = max(thick_m, distance(CAMERA_POSITION_WORLD, at) * 0.0013);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at + aside * VERTEX.x * wide, 1.0);
}

void fragment() {
	float middle = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = (COLOR.rgb * middle + vec3(pow(middle, 4.0))) * COLOR.a * UV.y * 3.0;
}

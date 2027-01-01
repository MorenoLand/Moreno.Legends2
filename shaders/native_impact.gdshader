shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform float sorting_bias = 0.0;
void vertex() {
	vec3 side = INV_VIEW_MATRIX[0].xyz; vec3 up = INV_VIEW_MATRIX[1].xyz; vec3 back = INV_VIEW_MATRIX[2].xyz;
	if (dot(EYE_OFFSET, EYE_OFFSET) > 0.0) {
		vec3 toward = normalize(INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz);
		if (abs(toward.y) < 0.995) { back = toward; side = normalize(cross(vec3(0.0, 1.0, 0.0), back)); up = cross(back, side); }
	}
	mat4 billboard = VIEW_MATRIX * mat4(vec4(side, 0.0), vec4(up, 0.0), vec4(back, 0.0), MODEL_MATRIX[3]);
	vec4 view_vertex = billboard * vec4(VERTEX, 1.0);
	vec4 clip = PROJECTION_MATRIX * view_vertex;
	vec4 center = VIEW_MATRIX * MODEL_MATRIX[3];
	vec4 sorted = PROJECTION_MATRIX * vec4(center.xy, -max(0.001, -center.z - sorting_bias), 1.0);
	clip.z = sorted.z / sorted.w * clip.w;
	POSITION = clip;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = 1.0;
}

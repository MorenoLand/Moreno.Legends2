shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D strip : source_color, filter_nearest, repeat_disable;
uniform float shade = 1.0;
instance uniform float frame = 0.0;
void vertex() {
	vec3 side = INV_VIEW_MATRIX[0].xyz; vec3 up = INV_VIEW_MATRIX[1].xyz; vec3 back = INV_VIEW_MATRIX[2].xyz;
	if (dot(EYE_OFFSET, EYE_OFFSET) > 0.0) {
		vec3 toward = normalize(INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz);
		if (abs(toward.y) < 0.995) { back = toward; side = normalize(cross(vec3(0.0, 1.0, 0.0), back)); up = cross(back, side); }
	}
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(side, 0.0), vec4(up, 0.0), vec4(back, 0.0), MODEL_MATRIX[3]);
}
void fragment() {
	vec4 pixel = texture(strip, vec2((UV.x + frame) / 8.0, UV.y));
	if (pixel.a <= 0.0) { discard; }
	ALBEDO = pixel.rgb * shade;
}

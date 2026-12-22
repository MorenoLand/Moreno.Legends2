shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D strip : source_color, filter_nearest, repeat_disable;
uniform float shade = 1.0;
instance uniform float frame = 0.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec4 pixel = texture(strip, vec2((UV.x + frame) / 8.0, UV.y));
	if (pixel.a <= 0.0) { discard; }
	ALBEDO = pixel.rgb * shade;
}

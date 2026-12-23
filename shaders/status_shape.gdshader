shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D strip : filter_nearest, repeat_disable;
uniform bool textured = false;
void fragment() {
	vec3 shade = COLOR.rgb;
	if (textured) { vec4 pixel = texture(strip, UV); if (pixel.a <= 0.0) { discard; } shade = pixel.rgb * COLOR.rgb * 255.0 / 128.0; }
	ALBEDO = pow(min(shade, vec3(1.0)), vec3(2.2));
}

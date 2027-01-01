shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_always, shadows_disabled, fog_disabled, skip_vertex_transform;
uniform sampler2D page : source_color, filter_nearest, repeat_disable;
uniform vec2 origin;
uniform float depth;
void vertex() { vec4 clip = PROJECTION_MATRIX * vec4(0.0, 0.0, -depth, 1.0); POSITION = vec4(VERTEX.xy * clip.w, clip.z, clip.w); }
void fragment() {
	float factor = VIEWPORT_SIZE.y / 240.0; vec2 screen = vec2((FRAGCOORD.x - (VIEWPORT_SIZE.x - 320.0 * factor) * 0.5) / factor, FRAGCOORD.y / factor);
	if (dot(EYE_OFFSET, EYE_OFFSET) > 0.0 || (CAMERA_VISIBLE_LAYERS & 1048576u) != 0u) {
		vec4 point = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0); vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * (point.xyz / point.w - EYE_OFFSET));
		screen = vec2(160.0, 120.0) + vec2(atan(ray.x, -ray.z), -asin(clamp(ray.y, -1.0, 1.0))) * 2432.0 / TAU;
	}
	screen -= origin; vec2 cell = floor(screen / 128.0); vec2 texel = screen - cell * 128.0;
	ALBEDO = texelFetch(page, ivec2(int(mod(cell.y, 2.0)) * 128 + int(texel.x), 128 + int(texel.y)), 0).rgb;
}

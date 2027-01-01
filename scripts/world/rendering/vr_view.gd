extends Object
## What the headset changes for world drawing: the viewpoint, billboards that turn to the head without its roll, and a dome behind the world for the pictures the flat game draws on canvas layers.
const SKY_SHADER := "shader_type spatial; render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform, %s; uniform sampler2D page: filter_nearest, repeat_disable; uniform bool textured = false; uniform float reach = 700.0; void vertex() { VERTEX = (VIEW_MATRIX * vec4(normalize(VERTEX) * reach, 0.0)).xyz; } void fragment() { vec4 pixel = textured ? texture(page, UV) : vec4(1.0); if (pixel.a < 0.5) { discard; } ALBEDO = min(pixel.rgb * COLOR.rgb, vec3(1.0)); ALPHA = COLOR.a; }"
const SKY_BLEND := ["blend_mix", "blend_add", "blend_sub"]
static var sky_shaders: Dictionary = {}
## The world is seen in the headset; during a full 2D picture (screen_only) the canvas keeps everything.
static func immersed() -> bool: return VR.active and not VR.screen_only
static func camera(node: Node) -> Camera3D:
	return VR.view_camera() if VR.active and node.get_viewport() == node.get_tree().root else node.get_viewport().get_camera_3d()
static func facing(view: Camera3D, point: Vector3) -> Basis:
	if not VR.active or view != VR.head: return view.global_basis
	var forward := point - view.global_position
	if forward.length_squared() < 0.0001 or absf(forward.normalized().y) > 0.995: return view.global_basis.orthonormalized()
	return Basis.looking_at(forward, Vector3.UP)
## Whether the player can see the point: the middle of the headset's field of view stands for the original frame.
static func sees(point: Vector3) -> bool:
	var view := VR.view_camera(); return view == null or (-view.global_basis.z).normalized().dot((point - view.global_position).normalized()) > 0.7
static func upright(sprite: Node3D) -> void:
	sprite.add_child(preload("res://scripts/world/rendering/vr_billboard.gd").new())
static func sky_surface(parent: Node, priority: int, blend: int, texture: Texture2D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new(); var material := ShaderMaterial.new(); material.render_priority = priority; node.material_override = material; set_sky_blend(node, blend); set_sky_texture(node, texture)
	node.top_level = true; node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; node.custom_aabb = AABB(Vector3.ONE * -1e6, Vector3.ONE * 2e6); parent.add_child(node); return node
static func set_sky_blend(node: MeshInstance3D, blend: int) -> void:
	if not sky_shaders.has(blend): var shader := Shader.new(); shader.code = SKY_SHADER % SKY_BLEND[blend]; sky_shaders[blend] = shader
	var material := node.material_override as ShaderMaterial
	if material.shader != sky_shaders[blend]: material.shader = sky_shaders[blend]
static func set_sky_texture(node: MeshInstance3D, texture: Texture2D) -> void:
	var material := node.material_override as ShaderMaterial; material.set_shader_parameter("textured", texture != null); material.set_shader_parameter("page", texture)
static func direction(yaw: float, elevation: float) -> Vector3: return Vector3(sin(yaw) * cos(elevation), sin(elevation), -cos(yaw) * cos(elevation))

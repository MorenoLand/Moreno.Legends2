extends Node3D
## The weather of NativeWeather in the headset: flakes that fall through the room around the head with the record's wind, and the tiled field as a shell fixed to the world.
const View := preload("res://scripts/world/rendering/vr_view.gd")
const BOX := 8.0
const DENSITY := 5
const FLAKE := "shader_type spatial; render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform; uniform sampler2D page: filter_nearest, repeat_disable; uniform vec3 drift; uniform float box; varying float shade; void vertex() { vec3 eye = INV_VIEW_MATRIX[3].xyz; vec3 offset = mod(MODEL_MATRIX[3].xyz + drift - eye, vec3(box)) - vec3(box * 0.5); float range = length(offset); vec3 back = -offset / max(range, 0.001); vec3 side = abs(back.y) > 0.995 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), back)); vec3 up = cross(back, side); shade = (64.0 + min(range * 32.0, 127.0)) / 128.0 * (1.0 - smoothstep(box * 0.4, box * 0.5, range)); VERTEX = (VIEW_MATRIX * vec4(eye + offset + (side * VERTEX.x + up * VERTEX.y) * step(0.35, range), 1.0)).xyz; } void fragment() { vec4 pixel = texture(page, UV); ALBEDO = pow(min(pixel.rgb * pixel.a * shade, vec3(1.0)), vec3(2.2)); }"
## One turn of the shell holds 19 tiles of 128 pixels, close to the 384 pixels per radian of the original frame.
const FIELD := "shader_type spatial; render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform; uniform sampler2D page: filter_nearest, repeat_enable; uniform vec2 scroll; uniform vec2 flip = vec2(1.0); uniform float base; uniform float amplitude; varying vec3 ray; void vertex() { ray = VERTEX; VERTEX = (VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz; } void fragment() { vec3 way = normalize(ray); float yaw = atan(way.x, -way.z); vec2 pixel = vec2(yaw, -asin(clamp(way.y, -1.0, 1.0))) * 2432.0 / TAU + scroll; vec4 texel = textureLod(page, pixel * flip / 128.0, 0.0); float shade = (base + sin(yaw + (scroll.x + pixel.y) * TAU / 4096.0) * amplitude) / 128.0 * (1.0 - smoothstep(0.7, 0.97, abs(way.y))); ALBEDO = pow(min(texel.rgb * texel.a * shade, vec3(1.0)), vec3(2.2)); }"
var weather: Control
var flakes: Array[MultiMeshInstance3D] = []
var shells: Array[MeshInstance3D] = []
var drifts: Array[Vector3] = []
var bound: Array = []
func configure(source: Control) -> void: weather = source; top_level = true; process_mode = Node.PROCESS_MODE_PAUSABLE
func _material(code: String, texture: Texture2D) -> ShaderMaterial:
	var material := ShaderMaterial.new(); var shader := Shader.new(); shader.code = code; material.shader = shader; material.set_shader_parameter("page", texture); return material
func _rebuild() -> void:
	for node in get_children(): node.queue_free()
	flakes.clear(); shells.clear(); drifts.clear(); bound = [weather.emitters, weather.fields, weather.emitters.size(), weather.fields.size(), weather.bound_stage, weather.bound_area]
	for emitter: Dictionary in weather.emitters if weather.texture != null else []:
		var quad := QuadMesh.new(); quad.size = Vector2.ONE * 0.018; var multimesh := MultiMesh.new(); multimesh.transform_format = MultiMesh.TRANSFORM_3D; multimesh.mesh = quad; multimesh.instance_count = (emitter["points"] as Array).size() * DENSITY
		for index in multimesh.instance_count: multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY, Vector3(randf(), randf(), randf()) * BOX))
		var node := MultiMeshInstance3D.new(); node.multimesh = multimesh; node.material_override = _material(FLAKE, weather.texture); (node.material_override as ShaderMaterial).set_shader_parameter("box", BOX); _add(node); flakes.append(node); drifts.append(Vector3.ZERO)
	for field: Dictionary in weather.fields:
		var sphere := SphereMesh.new(); sphere.radius = 5.0; sphere.height = 10.0; var node := MeshInstance3D.new(); node.mesh = sphere; var material := _material(FIELD, field["texture"]); node.material_override = material; var descriptor: Array = field["profile"]["descriptor"]; var parameter := int(field["profile"]["parameter"])
		material.set_shader_parameter("base", float(descriptor[0])); material.set_shader_parameter("amplitude", float(descriptor[1])); material.set_shader_parameter("flip", Vector2(-1.0 if parameter & 1 else 1.0, -1.0 if parameter & 2 else 1.0)); _add(node); shells.append(node)
func _add(node: GeometryInstance3D) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; node.custom_aabb = AABB(Vector3.ONE * -1e6, Vector3.ONE * 2e6); add_child(node)
func _process(delta: float) -> void:
	visible = View.immersed() and weather.is_visible_in_tree()
	if not visible: return
	if bound.is_empty() or not is_same(bound[0], weather.emitters) or bound.slice(2) != [weather.emitters.size(), weather.fields.size(), weather.bound_stage, weather.bound_area]: _rebuild()
	for index in flakes.size():
		var emitter: Dictionary = weather.emitters[index]; var wind: Array = emitter["record"]["wind_raw"]; var points: Array = emitter["points"]
		drifts[index] = (drifts[index] + Vector3(-float(wind[0]), -float(wind[1]), float(wind[2])) / 256.0 * float(weather.manifest["tick_rate"]) * delta).posmod(BOX)
		(flakes[index].material_override as ShaderMaterial).set_shader_parameter("drift", drifts[index]); flakes[index].multimesh.visible_instance_count = (points.size() - points.count(null)) * DENSITY
	for index in shells.size():
		var scroll: Vector2i = weather.fields[index]["scroll"]; (shells[index].material_override as ShaderMaterial).set_shader_parameter("scroll", Vector2(scroll) / 16.0)

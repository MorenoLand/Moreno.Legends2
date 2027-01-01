extends MeshInstance3D
## Curved floating screen that shows the root viewport's 2D picture in the headset.
const LAYER := 1 << 17
const SEGMENTS := 32
const PLAY_WIDTH := 2.2
const PLAY_DISTANCE := 2.5
const FULL_WIDTH := 3.6
const FULL_DISTANCE := 3.0
var source: Viewport
var shape := Vector3.ZERO
func setup(viewport: Viewport) -> void:
	source = viewport; layers = LAYER; cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mesh = ArrayMesh.new()
	var material := StandardMaterial3D.new(); material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; material.blend_mode = BaseMaterial3D.BLEND_MODE_PREMULT_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED; material.no_depth_test = true; material.disable_fog = true; material.texture_repeat = false; material.render_priority = 126
	material.albedo_texture = source.get_texture(); material_override = material; refresh(false)
func refresh(full: bool) -> void:
	var size := source.get_visible_rect().size
	if size.x < 1.0 or size.y < 1.0: return
	var width := FULL_WIDTH if full else PLAY_WIDTH; var next := Vector3(width, width * size.y / size.x, FULL_DISTANCE if full else PLAY_DISTANCE)
	if next.is_equal_approx(shape): return
	shape = next; _build()
func _build() -> void:
	var points := PackedVector3Array(); var uvs := PackedVector2Array(); var indices := PackedInt32Array(); var arrays: Array = []; arrays.resize(Mesh.ARRAY_MAX)
	for column: int in SEGMENTS + 1:
		var part := float(column) / SEGMENTS; var angle := (part - 0.5) * shape.x / shape.z; var edge := Vector3(sin(angle), 0.0, -cos(angle)) * shape.z; var half := Vector3.UP * shape.y * 0.5; var first := column * 2
		points.append(edge + half); points.append(edge - half); uvs.append(Vector2(part, 0.0)); uvs.append(Vector2(part, 1.0))
		if column < SEGMENTS: indices.append_array(PackedInt32Array([first, first + 2, first + 1, first + 1, first + 2, first + 3]))
	arrays[Mesh.ARRAY_VERTEX] = points; arrays[Mesh.ARRAY_TEX_UV] = uvs; arrays[Mesh.ARRAY_INDEX] = indices
	var surface := mesh as ArrayMesh; surface.clear_surfaces(); surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

extends MeshInstance3D
## The shock's arcs between joints (GAME 0x800D6590) with their flare (0x800D6EB4), and the jam's four swirling trails (0x800D7938), rebuilt once per tick in world space.
const ARC_JOINTS := [[2, 5], [3, 12], [6, 9], [11, 14], [10, 13], [11, 14], [4, 10], [7, 13]]
const FLARE_JOINTS := [2, 4, 5, 7, 10, 11, 13, 14]
const TRAIL_JOINTS := [3, 6, 10, 13]
const HISTORY := 16
const ARC_SHADE := Color8(0xE0, 0xE0, 0xE0)
const CORNERS := [Vector2(0, 1), Vector2(0, 0), Vector2(1, 1), Vector2(1, 0)]
const JUMP := 4.0
var shapes := ImmediateMesh.new()
var arc_material := ShaderMaterial.new()
var plain_material := ShaderMaterial.new()
var phases: Array[int] = []
var trails: Array[Dictionary] = []
var right := Vector3.RIGHT
var down := Vector3.DOWN
func configure(strip: String) -> void:
	for material: ShaderMaterial in [arc_material, plain_material]: material.shader = preload("res://shaders/status_shape.gdshader")
	arc_material.set_shader_parameter("textured", true); arc_material.set_shader_parameter("strip", load(strip))
	mesh = shapes; cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; top_level = true; extra_cull_margin = 4.0
	for slot in 2 * ARC_JOINTS.size(): phases.append(randi() & 63)
func draw(skeleton: Skeleton3D, lit: Array[int], flare: bool, jam: bool, frame: int) -> void:
	shapes.clear_surfaces(); global_transform = Transform3D.IDENTITY
	var camera: Camera3D = preload("res://scripts/world/rendering/vr_view.gd").camera(self)
	if skeleton == null or camera == null: trails.clear(); return
	var turn: Basis = preload("res://scripts/world/rendering/vr_view.gd").facing(camera, skeleton.global_position); right = turn.x; down = -turn.y
	if not lit.is_empty():
		shapes.surface_begin(Mesh.PRIMITIVE_TRIANGLES, arc_material)
		for arc in lit: _arc(arc, _joint(skeleton, ARC_JOINTS[arc][0]), _joint(skeleton, ARC_JOINTS[arc][1]))
		shapes.surface_end()
	_age_trails(skeleton, jam)
	var long := trails.any(func(trail: Dictionary) -> bool: return int(trail["count"]) > 1)
	if not flare and not long: return
	shapes.surface_begin(Mesh.PRIMITIVE_TRIANGLES, plain_material)
	if flare: _flare(_joint(skeleton, FLARE_JOINTS[randi() & 7]))
	for trail in trails: _trail(trail, frame)
	shapes.surface_end()
func _joint(skeleton: Skeleton3D, joint: int) -> Vector3: return (skeleton.global_transform * skeleton.get_bone_global_pose(joint)).origin
func _turn(angle: int) -> Vector3: return right * cos(angle * TAU / 64.0) + down * sin(angle * TAU / 64.0)
func _quad(points: Array, shades: Array) -> void:
	for corner: int in [0, 1, 2, 1, 2, 3]: shapes.surface_set_color(shades[corner]); shapes.surface_set_uv(CORNERS[corner]); shapes.surface_add_vertex(points[corner])
func _arc(arc: int, from: Vector3, to: Vector3) -> void:
	for slot in [2 * arc, 2 * arc + 1]: phases[slot] = phases[slot] - 8 + (randi() & 15) & 255
	var start := phases[2 * arc]; var end := phases[2 * arc + 1]; var gap := to - from
	var half := Vector2(gap.dot(right), gap.dot(down)).length() * 0.5; var reach := []
	for index in 3: reach.append(half * ((randi() & 15) + 4) / 16.0)
	var near := [from + _turn(start - 2) * reach[0], from + _turn(start + 2) * reach[0]]; var far := [to + _turn(end - 2) * reach[1], to + _turn(end + 2) * reach[1]]
	var span: Vector3 = far[0] - near[0]; var across := ((randi() & 3) + 2) / 8.0; var along := ((randi() & 3) + 2) / 8.0
	var bend: Vector3 = near[0] + span * across + down * span.dot(down) * (along - across); var middle := [bend + _turn(start - 16) * half * 0.25, bend + _turn(start + 16) * half * 0.25]
	var plain := [ARC_SHADE, ARC_SHADE, ARC_SHADE, ARC_SHADE]
	_quad([from + _turn(start - 8) * reach[2] / 32.0, from + _turn(start + 8) * reach[2] / 32.0, near[0], near[1]], [Color.BLACK, Color.BLACK, ARC_SHADE, ARC_SHADE])
	_quad([near[0], near[1], middle[0], middle[1]], plain); _quad([middle[0], middle[1], far[0], far[1]], plain)
	_quad([far[0], far[1], to + _turn(end - 8) * reach[2] / 32.0, to + _turn(end + 8) * reach[2] / 32.0], [ARC_SHADE, ARC_SHADE, Color.BLACK, Color.BLACK])
func _flare(at: Vector3) -> void:
	var centre := at + Vector3((randi() & 31) - 16, (randi() & 31) - 16, (randi() & 31) - 16) / 256.0; var size := ((randi() & 15) + 8) * 4; var width := size >> 5
	for side in 2: _quad([centre + _turn(32 * side - 16) * width / 256.0, centre + _turn(32 * side) * size / 256.0, centre, centre + _turn(32 * side + 16) * width / 256.0], [Color.BLACK, Color8(0x40, 0x20, 0), Color.WHITE, Color.BLACK])
func _age_trails(skeleton: Skeleton3D, jam: bool) -> void:
	if jam and trails.is_empty():
		for joint: int in TRAIL_JOINTS: trails.append({"joint": joint, "count": 0, "rise": 10 + (randi() & 1), "phase": (2 * joint + (randi() & 3)) << 8, "points": []})
	for trail in trails:
		trail["count"] = mini(int(trail["count"]) + 1, HISTORY) if jam else int(trail["count"]) - 1
		if not jam: continue
		var points: Array = trail["points"]; var now := _joint(skeleton, int(trail["joint"]))
		if not points.is_empty() and now.distance_to(points[0]) > JUMP:
			var shift: Vector3 = now - points[0]
			for index in points.size(): points[index] += shift
		points.push_front(now)
		if points.size() > HISTORY: points.pop_back()
	trails = trails.filter(func(trail: Dictionary) -> bool: return int(trail["count"]) >= 0)
func _trail(trail: Dictionary, frame: int) -> void:
	var points: Array = trail["points"]; var count := mini(int(trail["count"]), points.size())
	if count < 2: return
	var before: Vector3 = points[0]; var before_width := 3.0
	for step in count - 1:
		var angle := (int(trail["phase"]) - (frame + (randi() & 1) + count - step << 8)) * TAU / 4096.0; var width := 3.0 * (step + 1)
		var next: Vector3 = points[step] + Vector3(-2.0 * step * cos(angle), step * int(trail["rise"]), 2.0 * step * sin(angle)) / 256.0
		var shade := Color8(8 * (count - step), 8 * (count - step), 0); var fade := Color8(8 * (count - step - 1), 8 * (count - step - 1), 0)
		for side: float in [-1.0, 1.0]: _quad([before + right * side * before_width / 256.0, before, next + right * side * width / 256.0, next], [Color.BLACK, shade, Color.BLACK, fade])
		before = next; before_width = width
